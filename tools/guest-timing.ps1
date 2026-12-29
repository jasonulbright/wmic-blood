# Run only in the disposable 25H2 replay guest with the pinned executable.
param([Parameter(Mandatory)][ValidateSet('native','blood')]$Engine)
$ErrorActionPreference = 'Stop'
Set-Location C:\Replay
if ($env:COMPUTERNAME -ne 'WMIC25TEST') { throw 'Unexpected guest' }
$exe = if ($Engine -eq 'native') { "$env:windir\System32\wbem\WMIC.exe" } else { 'C:\Replay\wmicport.exe' }
$hash = (Get-FileHash $exe).Hash
if ($Engine -eq 'native' -and $hash -ne '7C7F386BB7C70263FD835DC58791B6DD73FC6617C27751B5503DBA8D0CDDA690') {
    throw 'Unexpected native build'
}

function Start-Probe([string]$Line) {
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $exe
    $info.WorkingDirectory = 'C:\Replay'
    $info.Arguments = if ($Engine -eq 'native') { $Line } else {
        'live assets "' + $Line.Replace('"','\"') + '" WMIC25TEST sheets'
    }
    $info.UseShellExecute = $false
    $info.RedirectStandardInput = $info.RedirectStandardOutput = $info.RedirectStandardError = $true
    [Diagnostics.Process]::Start($info)
}

function Close-Probe($Process) {
    if (!$Process.HasExited) { $Process.Kill(); $Process.WaitForExit() }
    $Process.Dispose()
}

function Read-Prompt($Process) {
    $buf = [char[]]::new(1)
    $text = ''
    while (!$text.EndsWith('? ')) {
        $read = $Process.StandardError.ReadAsync($buf,0,1)
        if (!$read.Wait(5000) -or !$read.Result -or $text.Length -ge 1024) { throw "No prompt after $text" }
        $text += $buf[0]
    }
    $text
}

$names = @('WmicTiming' + [guid]::NewGuid().ToString('N'))
$names += $names[0] + 'B'
function Assert-Target([string]$Prompt) {
    # Never answer yes for a target other than one of our two temporary variables.
    $owner = ($env:USERDOMAIN + '\\' + $env:USERNAME)
    foreach ($key in $names) {
        $path = 'Win32_Environment.Name="' + $key + '",UserName="' + $owner + '"'
        if ($Prompt.Contains($path)) { return }
    }
    throw 'Unexpected confirmation target'
}
function Get-Values {
    foreach ($key in $names) {
        $v = [Environment]::GetEnvironmentVariable($key,'User')
        if ($null -eq $v) { '-' } else { $v }
    }
}
if (((Get-Values) -join ',') -ne '-,-') { throw 'Name collision' }
$writes = foreach ($verb in 'set VariableValue=b','delete') {
    try {
        foreach ($key in $names) { [Environment]::SetEnvironmentVariable($key,'a','User') }
        $line = "/interactive:on environment where ""Name='$($names[0])' OR Name='$($names[1])'"" $verb"
        $p = Start-Probe $line
        try {
            $first = Read-Prompt $p
            Assert-Target $first
            $buf = [char[]]::new(1)
            $read = $p.StandardOutput.ReadAsync($buf,0,1)
            $p.StandardInput.WriteLine('y')
            $second = Read-Prompt $p
            Assert-Target $second
            if ($first -eq $second) { throw 'Repeated target' }
            $before = ''
            $clock = [Diagnostics.Stopwatch]::StartNew()
            while ($clock.ElapsedMilliseconds -lt 700 -and $read.Wait([int][Math]::Max(0L,700L-$clock.ElapsedMilliseconds))) {
                if (!$read.Result) { throw "Early EOF at $verb" }
                $before += $buf[0]
                $read = $p.StandardOutput.ReadAsync($buf,0,1)
                if ($before.EndsWith("successful.`r`r`n")) { break }
            }
            $early = $before.EndsWith("successful.`r`r`n")
            $mid = (Get-Values) -join ','
            $p.StandardInput.WriteLine('y')
            $p.StandardInput.Close()
            if (!$p.WaitForExit(5000) -or !$read.Wait(1000)) { throw "Stalled $verb" }
            $result = $before
            if ($read.Result) { $result += $buf[0] }
            $result += $p.StandardOutput.ReadToEnd()
            $err = $p.StandardError.ReadToEnd()
            [pscustomobject]@{verb=$verb; first=$first; second=$second; early=$early; before=$before; mid=$mid
                final=((Get-Values) -join ','); code=$p.ExitCode; result=$result; err=$err}
        } finally { Close-Probe $p }
    } finally {
        foreach ($key in $names) { [Environment]::SetEnvironmentVariable($key,$null,'User') }
        if (((Get-Values) -join ',') -ne '-,-') { throw 'Cleanup failed' }
    }
}
$intervals = foreach ($seconds in 0,1,4294967,4294968,4294969,536870912) {
    $p = Start-Probe "os get Caption /every:$seconds /repeat:2"
    try {
        $p.StandardInput.Close()
        $start = $p.StandardOutput.ReadLineAsync()
        if (!$start.Wait(5000) -or !$start.Result) { throw "Missing first row at $seconds" }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $rest = $p.StandardOutput.ReadToEndAsync()
        $done = $p.WaitForExit(3200)
        $elapsed = $clock.ElapsedMilliseconds
        if (!$done) { $p.Kill(); $p.WaitForExit() }
        [pscustomobject]@{seconds=$seconds; done=$done; ms=$elapsed; code=$p.ExitCode
            headers=([regex]::Matches($start.Result + $rest.Result,'Caption')).Count
            err=$p.StandardError.ReadToEnd()}
    } finally { Close-Probe $p }
}
[pscustomobject]@{binary=$hash; names=$names; writes=$writes; intervals=$intervals} |
    ConvertTo-Json -Depth 5 | Set-Content "C:\Replay\$Engine-timing.json" -Encoding UTF8
