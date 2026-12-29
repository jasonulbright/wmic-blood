# Run only in the disposable 25H2 guest. Runs the cases in C:\Replay\cases.json against one engine
# and stores raw status and stream bytes (base64) in C:\Replay\<engine>-probe.json.
param([Parameter(Mandatory)][ValidateSet('native','blood')]$Engine, [string]$Cases = 'C:\Replay\cases.json', [string]$Out)
$ErrorActionPreference = 'Stop'
Set-Location C:\Replay
$os = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
if ($env:COMPUTERNAME -ne 'WMIC25TEST' -or "$($os.CurrentBuild).$($os.UBR)" -ne '26200.6584' -or $null -eq $PSSenderInfo) { throw 'Unexpected guest or session' }
# Windows servicing removes WMIC from a new guest within minutes. Use the copy saved right after provisioning.
$saved = 'C:\Replay\native\WMIC.exe'
$exe = if ($Engine -eq 'blood') { 'C:\Replay\wmicport.exe' } elseif (Test-Path $saved) { $saved } else { "$env:windir\System32\wbem\WMIC.exe" }
if ($Engine -eq 'native' -and (Get-FileHash $exe).Hash -ne '7C7F386BB7C70263FD835DC58791B6DD73FC6617C27751B5503DBA8D0CDDA690') { throw 'Unexpected native build' }
if (!$Out) { $Out = "C:\Replay\$Engine-probe.json" }

function Invoke-Case($Case) {
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.WorkingDirectory = 'C:\Replay'
    $line = if ($Case.line) { [string]$Case.line } else { '' }
    $cmdArgs = if ($Engine -eq 'native') { $line }
        elseif ($Case.shell) { 'shell assets "" WMIC25TEST sheets' }
        else { 'live assets "' + $line.Replace('"','\"') + '" WMIC25TEST sheets' }
    if ($Case.cp) {
        # A console code page applies to a child that shares the console of cmd.exe.
        $info.FileName = "$env:windir\System32\cmd.exe"
        $info.Arguments = '/s /c "chcp ' + [int]$Case.cp + ' >nul & "' + $exe + '" ' + $cmdArgs + '"'
    } else {
        $info.FileName = $exe
        $info.Arguments = $cmdArgs
    }
    $info.UseShellExecute = $false
    $info.RedirectStandardInput = $info.RedirectStandardOutput = $info.RedirectStandardError = $true
    $p = [Diagnostics.Process]::Start($info)
    $out = [IO.MemoryStream]::new(); $err = [IO.MemoryStream]::new()
    try {
        $a = $p.StandardOutput.BaseStream.CopyToAsync($out)
        $b = $p.StandardError.BaseStream.CopyToAsync($err)
        if ($Case.stdin) { $bytes = [Convert]::FromBase64String($Case.stdin); $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length); $p.StandardInput.BaseStream.Flush() }
        $p.StandardInput.Close()
        $timeout = if ($Case.timeout) { [int]$Case.timeout } else { 20000 }
        if (!$p.WaitForExit($timeout)) { $p.Kill(); $p.WaitForExit(); $timedOut = $true } else { $timedOut = $false }
        $a.Wait(); $b.Wait()
        [ordered]@{id=$Case.id; line=$line; code=$p.ExitCode; timedOut=$timedOut
            stdout=[Convert]::ToBase64String($out.ToArray()); stderr=[Convert]::ToBase64String($err.ToArray())}
    } finally { if (!$p.HasExited) { $p.Kill(); $p.WaitForExit() }; $p.Dispose() }
}
$list = Get-Content -LiteralPath $Cases -Raw -Encoding UTF8 | ConvertFrom-Json
$results = foreach ($c in $list) { Invoke-Case $c }
[IO.File]::WriteAllText($Out, (ConvertTo-Json -InputObject @($results) -Depth 5), [Text.UTF8Encoding]::new($false))
