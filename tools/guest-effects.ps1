# PowerShell Direct only, in the disposable private 25H2 guest from report 21.
param([Parameter(Mandatory)][ValidateSet('native','blood')]$Engine)
$ErrorActionPreference = 'Stop'
Set-Location C:\Replay
$os = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
if ($env:COMPUTERNAME -ne 'WMIC25TEST' -or "$($os.CurrentBuild).$($os.UBR)" -ne '26200.6584' -or
    $null -eq $PSSenderInfo) { throw 'Unexpected guest or session' }
$exe = if ($Engine -eq 'native') { "$env:windir\System32\wbem\WMIC.exe" } else { 'C:\Replay\wmicport.exe' }
$binary = (Get-FileHash $exe).Hash
if ($Engine -eq 'native' -and $binary -ne '7C7F386BB7C70263FD835DC58791B6DD73FC6617C27751B5503DBA8D0CDDA690') {
    throw 'Unexpected native build'
}

function Invoke-Effect([string]$Line, [string]$Reply = '', $Watcher = $null) {
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $exe
    $info.WorkingDirectory = 'C:\Replay'
    $info.Arguments = if ($Engine -eq 'native') { $Line } else {
        'live assets "' + $Line.Replace('"','\"') + '" WMIC25TEST sheets'
    }
    $info.UseShellExecute = $false
    $info.RedirectStandardInput = $info.RedirectStandardOutput = $info.RedirectStandardError = $true
    $p = [Diagnostics.Process]::Start($info)
    $out = [IO.MemoryStream]::new()
    $err = [IO.MemoryStream]::new()
    try {
        $a = $p.StandardOutput.BaseStream.CopyToAsync($out)
        $b = $p.StandardError.BaseStream.CopyToAsync($err)
        if ($Reply) { $p.StandardInput.WriteLine($Reply) }
        $p.StandardInput.Close()
        if (!$p.WaitForExit(15000)) { throw "Timed out running $Line" }
        $a.Wait()
        $b.Wait()
        $resultRow = [ordered]@{line=$Line; reply=$Reply; code=$p.ExitCode
            stdout=[Convert]::ToBase64String($out.ToArray())
            stderr=[Convert]::ToBase64String($err.ToArray())}
        if ($Watcher) {
            # Allow asynchronous process-start events to arrive after the child exits.
            Start-Sleep -Milliseconds 1000
            $resultRow.launches = $Watcher.CountFor($p.Id)
        }
        $resultRow
    } finally {
        if (!$p.HasExited) { $p.Kill(); $p.WaitForExit() }
        $p.Dispose()
        $out.Dispose()
        $err.Dispose()
    }
}

$className = 'WmicBloodDisposable23'
# Avoid PowerShell's WMI adapter looking up properties on an already deleted class.
if (!('DisposableSchema23' -as [type])) {
    Add-Type -ReferencedAssemblies System.Management -TypeDefinition @"
using System.Management;
using System.Collections.Generic;

// Count only ipconfig processes started by this invocation, directly or via cmd.
public sealed class FlushWatch24 : System.IDisposable {
    readonly ManagementEventWatcher watcher = new ManagementEventWatcher(
        "SELECT * FROM Win32_ProcessStartTrace WHERE ProcessName='ipconfig.exe' OR ProcessName='cmd.exe'");
    readonly Dictionary<int,int> commands = new Dictionary<int,int>();
    readonly List<int> parents = new List<int>();
    public FlushWatch24() {
        watcher.EventArrived += OnStart;
        try { watcher.Start(); } catch { watcher.Dispose(); throw; }
    }
    void OnStart(object sender, EventArrivedEventArgs e) {
        using (var ev = e.NewEvent) {
            int parent = System.Convert.ToInt32(ev["ParentProcessID"]);
            lock (parents) {
                if (string.Equals((string)ev["ProcessName"], "cmd.exe", System.StringComparison.OrdinalIgnoreCase))
                    commands[System.Convert.ToInt32(ev["ProcessID"])] = parent;
                else parents.Add(parent);
            }
        }
    }
    public int CountFor(int root) {
        int count = 0;
        lock (parents) {
            foreach (int parent in parents) {
                int ancestor;
                if (parent == root || (commands.TryGetValue(parent, out ancestor) && ancestor == root))
                    count++;
            }
        }
        return count;
    }
    public void Dispose() {
        try { watcher.Stop(); } finally { watcher.Dispose(); }
    }
}

public static class DisposableSchema23 {
    const string path = @"root\cimv2:$className";
    public static void Create() {
        using (var c = new ManagementClass()) {
            c["__CLASS"] = "$className";
            c.Properties.Add("Marker", "original", CimType.String);
            c.Put(new PutOptions {Type = PutType.CreateOnly});
        }
    }
    public static string Read() {
        using (var c = new ManagementClass(path)) {
            try { c.Get(); }
            catch (ManagementException ex) {
                if (ex.ErrorCode == ManagementStatus.InvalidClass || ex.ErrorCode == ManagementStatus.NotFound)
                    return "absent";
                throw;
            }
            return (string)c.Properties["Marker"].Value;
        }
    }
    public static void Cleanup() {
        using (var c = new ManagementClass(path)) { c.Delete(); }
    }
}
"@
}

function Test-ClassEffects([bool]$Prompt) {
    [DisposableSchema23]::Create()
    try {
        if ([DisposableSchema23]::Read() -cne 'original') { throw 'Initial marker missing' }
        $prefix = if ($Prompt) { '/interactive:on ' } else { '' }
        $answers = if ($Prompt) { 'n','y' } else { '' }
        foreach ($verb in 'set Marker=changed','delete') {
            foreach ($answer in $answers) {
                $row = Invoke-Effect "${prefix}class $className $verb" $answer
                $row.marker = [DisposableSchema23]::Read()
                $row
            }
        }
    } finally {
        if ([DisposableSchema23]::Read() -ne 'absent') { [DisposableSchema23]::Cleanup() }
        if ([DisposableSchema23]::Read() -ne 'absent') { throw 'Test class cleanup failed' }
    }
}

function Test-CacheRecord {
    $entries = @(Get-DnsClientCache | Where-Object { $_.Entry -eq $record -or $_.RecordName -eq $record })
    if (!$entries.Count) { return $false }
    if ($entries.Data -notcontains '192.0.2.23') { throw 'Unexpected cached data' }
    return $true
}

function Add-CacheRecord {
    # One exact A question on loopback. Never forward requests or serve another name.
    $endpoint = [Net.IPEndPoint]::new([Net.IPAddress]::Loopback,53)
    $udp = [Net.Sockets.UdpClient]::new($endpoint)
    $job = $null
    try {
        $job = Start-Job -ArgumentList $record -ScriptBlock {
            param($Name)
            Resolve-DnsName -Name "$Name." -DnsOnly -NoHostsFile -Type A -ErrorAction Stop
        }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $wire = foreach ($label in $record.Split('.')) {
            $label.Length
            [Text.Encoding]::ASCII.GetBytes($label)
        }
        $expected = [byte[]]($wire + @(0,0,1,0,1))
        while ($clock.ElapsedMilliseconds -lt 12000) {
            $task = $udp.ReceiveAsync()
            if (!$task.Wait(12000)) { break }
            $query = $task.Result.Buffer
            $last = 11 + $expected.Length
            if ($query.Length -le $last -or $query[4] -ne 0 -or $query[5] -ne 1) { continue }
            $question = $query[12..$last]
            if ([Text.Encoding]::ASCII.GetString($question) -ine [Text.Encoding]::ASCII.GetString($expected)) { continue }
            # Echo transaction ID and question, then one A record, TTL 300 seconds.
            $packet = [byte[]]($query[0..1] + @(129,128,0,1,0,1,0,0,0,0) + $question +
                @(192,12,0,1,0,1,0,0,1,44,0,4,192,0,2,23))
            $null = $udp.Send($packet,$packet.Length,$task.Result.RemoteEndPoint)
            if (Wait-Job $job -Timeout 3) { break }
        }
        if ($job.State -ne 'Completed') { throw "Local DNS lookup failed ($($job.State))" }
        $answers = @(Receive-Job $job)
        if ($answers.IPAddress -notcontains '192.0.2.23' -or !(Test-CacheRecord)) { throw 'No positive cache entry' }
    } finally {
        $udp.Dispose()
        if ($job) { Remove-Job $job -Force }
    }
}

function Test-DnsEffects {
    # PowerShell Direct can become ready before the lab interface.
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        $adapters = @(Get-NetIPAddress -IPAddress '192.168.231.15' -AddressState Preferred -ErrorAction SilentlyContinue)
        if ($adapters.Count -eq 1) { break }
        Start-Sleep -Seconds 1
    }
    if ($adapters.Count -ne 1) { throw 'Expected one guest lab address' }
    $ifIndex = $adapters[0].InterfaceIndex
    $configs = @(Get-CimInstance Win32_NetworkAdapterConfiguration -Filter "InterfaceIndex=$ifIndex")
    if ($configs.Count -ne 1) { throw 'Expected one adapter configuration' }
    $index = [uint32]$configs[0].Index
    $other = @(Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and $_.ifIndex -ne $ifIndex })
    if ($other.Count -ne 1) { throw 'Expected a second active private interface' }
    $peer = @(Get-CimInstance Win32_NetworkAdapterConfiguration -Filter "InterfaceIndex=$($other[0].ifIndex)")
    if ($peer.Count -ne 1 -or $peer[0].Index -eq $index) { throw 'Expected two distinct adapter indices' }
    $otherIndex = [uint32]$peer[0].Index
    $original = Get-DnsClientServerAddress -InterfaceIndex $ifIndex -AddressFamily IPv4
    $servers = @($original.ServerAddresses)
    if ($servers.Count -ne 1 -or $servers[0] -ne '192.168.231.1') { throw 'Unexpected lab resolver' }
    $record = 'wmic-' + [guid]::NewGuid().ToString('N') + '.test'
    try {
        $original | Set-DnsClientServerAddress -ServerAddresses '127.0.0.1'
        Add-CacheRecord
        foreach ($filter in 'Index=0 AND Index=1',"Index=$index","Index=$index OR Index=$otherIndex") {
            $matchesFound = @(Get-CimInstance Win32_NetworkAdapterConfiguration -Filter $filter)
            if ($matchesFound.Count -eq 2) {
                $record = 'wmic-' + [guid]::NewGuid().ToString('N') + '.test'
                Add-CacheRecord
            }
            if (!(Test-CacheRecord)) { throw 'Positive control lost' }
            $watcher = [FlushWatch24]::new()
            try {
                $row = Invoke-Effect "nicconfig where ""$filter"" call FlushDns" -Watcher $watcher
            } finally { $watcher.Dispose() }
            $row.selected = $matchesFound.Count
            $row.cached = Test-CacheRecord
            $row
        }
    } finally {
        $original | Set-DnsClientServerAddress -ServerAddresses $servers
        $restored = Get-DnsClientServerAddress -InterfaceIndex $ifIndex -AddressFamily IPv4
        if (($restored.ServerAddresses -join ',') -ne ($servers -join ',')) { throw 'Resolver restore failed' }
    }
}

$result = [ordered]@{binary=$binary}
foreach ($part in 'class','dns') {
    try {
        $result[$part] = if ($part -eq 'class') { @(Test-ClassEffects $true; Test-ClassEffects $false) } else { @(Test-DnsEffects) }
    } catch {
        $result[$part] = $_.Exception.Message + ' ' + $_.ScriptStackTrace
    }
}
$result | ConvertTo-Json -Depth 5 | Set-Content "C:\Replay\$Engine-effects.json" -Encoding UTF8
