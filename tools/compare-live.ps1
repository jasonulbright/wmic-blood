# Compares `wmicport.exe live` output with text built independently from Get-CimInstance.
param([string]$Exe, [string]$Assets)
$nl = "`r`r`n"
$node = $env:COMPUTERNAME
function Run($line) {
    $psi = [Diagnostics.ProcessStartInfo]::new($Exe)
    foreach ($a in @('live', $Assets, $line, $node)) { $psi.ArgumentList.Add($a) }
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.UseShellExecute = $false
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($psi); $o = $p.StandardOutput.ReadToEnd(); $e = $p.StandardError.ReadToEnd(); $p.WaitForExit()
    [pscustomobject]@{ Out = $o; Err = $e; Code = [BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$p.ExitCode), 0) }
}
function Fmt($v) { if ($v -is [datetime]) { [Management.ManagementDateTimeConverter]::ToDmtfDateTime($v) } elseif ($v -is [bool]) { if ($v) { 'TRUE' } else { 'FALSE' } } elseif ($v -is [array]) { '{' + (($v | ForEach-Object { if ($_ -is [string]) { '"' + $_ + '"' } else { "$_" } }) -join ',') + '}' } elseif ($null -eq $v) { '' } else { "$v" } }
function Table($objs, $cols) {
    $lines = [System.Collections.Generic.List[string[]]]::new()
    $lines.Add([string[]]$cols)
    foreach ($o in $objs) { $lines.Add([string[]]@($cols | ForEach-Object { (Fmt $o.$_) -replace "[`r`n]", '' })) }
    $w = for ($i = 0; $i -lt $cols.Count; $i++) { ($lines | ForEach-Object { $_[$i].Length } | Measure-Object -Maximum).Maximum + 2 }
    $t = ''
    foreach ($r in $lines) { for ($i = 0; $i -lt $cols.Count; $i++) { $t += $r[$i].PadRight($w[$i]) }; $t += $nl }
    $t + $nl
}
function ListOut($objs, $cols) { $t = "$nl$nl"; foreach ($o in $objs) { foreach ($c in $cols) { $t += "$c=" + (Fmt $o.$c) + $nl }; $t += "$nl$nl" }; $t + $nl }
function Csv($objs, $cols) { $t = "${nl}Node," + ($cols -join ',') + $nl; foreach ($o in $objs) { $t += $node + ',' + (($cols | ForEach-Object { (Fmt $o.$_) -replace '&', '&amp;' -replace '<', '&lt;' -replace '>', '&gt;' }) -join ',') + $nl }; $t }
# Alias views from the alias data, read here with ConvertFrom-Json (independent of the Blood loader).
$aliasData = Get-Content -Raw -Encoding UTF8 (Join-Path $Assets 'aliases.json') | ConvertFrom-Json
function ViewOracle($alias, $view) {
    $a = $aliasData | Where-Object { $_.FriendlyName -eq $alias }
    $f = $a.Formats | Where-Object { $_.Name -eq $view }
    $class = ($a.Target -split '\s+')[($a.Target -split '\s+' | ForEach-Object { $_.ToLower() }).IndexOf('from') + 1]
    $objs = @(Get-CimInstance $class)
    $cols = @($f.Properties | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Src = $(if ($_.Derivation) { $_.Derivation } else { $_.Name }) } } | Sort-Object { $_.Name.ToLowerInvariant() })
    $names = [string[]]@($cols | ForEach-Object { $_.Name })
    if ($objs.Count -eq 0) { return $null }
    $shaped = foreach ($o in $objs) { $h = [ordered]@{}; foreach ($c in $cols) { $h[$c.Name] = $o.($c.Src) }; [pscustomobject]$h }
    if ($f.Format -ieq 'list') { ListOut $shaped $names } else { Table $shaped $names }
}
$os = Get-CimInstance Win32_OperatingSystem
$cpu = @(Get-CimInstance Win32_Processor)
$disks = @(Get-CimInstance Win32_LogicalDisk)
$cases = @(
  @('os get Caption', (Table $os @('Caption'))),
  @('os get Version,Caption', (Table $os @('Caption', 'Version'))),
  @('os get Caption,BuildNumber,OSArchitecture', (Table $os @('BuildNumber', 'Caption', 'OSArchitecture'))),
  @('os get Caption /value', (ListOut $os @('Caption'))),
  @('os get Caption,BuildNumber /format:csv', (Csv $os @('BuildNumber', 'Caption'))),
  @('os get MUILanguages,Primary /value', (ListOut $os @('MUILanguages', 'Primary'))),
  @('os get MUILanguages,Primary', (Table $os @('MUILanguages', 'Primary'))),
  @('cpu get Name,NumberOfCores,MaxClockSpeed', (Table $cpu @('MaxClockSpeed', 'Name', 'NumberOfCores'))),
  @('logicaldisk get DeviceID,DriveType,FileSystem', (Table $disks @('DeviceID', 'DriveType', 'FileSystem'))),
  @('os where "BuildNumber>1" get Caption', (Table $os @('Caption'))),
  @('os get Caption,Version /format:list', (ListOut $os @('Caption', 'Version'))),
  @('os list brief', (ViewOracle 'os' 'BRIEF')),
  @('cpu list brief', (ViewOracle 'cpu' 'BRIEF')),
  @('diskdrive list brief', (ViewOracle 'diskdrive' 'BRIEF')),
  @('baseboard list brief', (ViewOracle 'baseboard' 'BRIEF')),
  @('bios list brief', (ViewOracle 'bios' 'BRIEF')),
  @('computersystem list brief', (ViewOracle 'computersystem' 'BRIEF'))
)
$pass = 0; $fail = 0
foreach ($c in $cases) {
    $r = Run $c[0]
    if ($r.Out -ceq $c[1] -and $r.Code -eq 0 -and $r.Err -eq '') { $pass++ } else { $fail++; "MISMATCH [$($c[0])] code=$($r.Code)"; "  got =" + ($r.Out -replace "`r", '\r' -replace "`n", '\n'); "  want=" + ($c[1] -replace "`r", '\r' -replace "`n", '\n') }
}
# Project the declared properties, including any the local provider lacks.
$schemaNames = (Get-CimClass Win32_OperatingSystem).CimClassProperties.Name
$osViews = ($aliasData | Where-Object FriendlyName -eq 'OS').Formats
foreach ($view in 'FULL','WRITEABLE') {
    $fields = ($osViews | Where-Object Name -eq $view).Properties.Derivation
    $missing = @($fields | Where-Object { $_ -and $_ -notin $schemaNames })
    $result = Run "os list $view"
    if ($missing.Count) {
        $blank = if ($view -eq 'FULL') { "$nl$nl$nl" } else { "$nl$nl" }
        $ok = $result.Code -eq 2147749911 -and $result.Err -ceq "Node - $node${nl}ERROR:${nl}Description = Invalid query$nl" -and $result.Out -ceq $blank
    } else {
        $stable = { param($text) ($text -split "`r`r`n" | Where-Object {
            $_ -and ($_ -split '=')[0] -notin 'FreePhysicalMemory','FreeVirtualMemory','FreeSpaceInPagingFiles','LocalDateTime','NumberOfProcesses','NumberOfUsers','SizeStoredInPagingFiles'
        }) -join "`n" }
        $want = ViewOracle 'os' $view
        $ok = $result.Code -eq 0 -and !$result.Err -and (& $stable $result.Out) -ceq (& $stable $want)
    }
    if ($ok) { $pass++ } else { $fail++; "MISMATCH os list $view code=$($result.Code)" }
}
# os list system: system properties built from CimClass and CimSystemProperties
$cls = Get-CimClass Win32_OperatingSystem
$chain = @(); $n = $cls.CimSuperClassName; while ($n) { $chain += $n; $n = (Get-CimClass $n).CimSuperClassName }
$query = [Management.ManagementObjectSearcher]::new('ROOT\CIMV2', 'SELECT __CLASS,__DERIVATION,__DYNASTY,__GENUS,__NAMESPACE,__PATH,__PROPERTY_COUNT,__RELPATH,__SERVER,__SUPERCLASS FROM Win32_OperatingSystem')
try {
    $system = @{}
    foreach ($item in $query.Get()) {
        foreach ($property in $item.SystemProperties) { $system[$property.Name] = $property.Value }
    }
} finally { $query.Dispose() }
$srv = $os.CimSystemProperties.ServerName
$sysExpect = "$nl$nl" + ((
  "__PATH=\\$srv\ROOT\CIMV2:Win32_OperatingSystem=@", '__NAMESPACE=ROOT\CIMV2', "__SERVER=$srv",
  ('__DERIVATION={' + (($chain | ForEach-Object { '"' + $_ + '"' }) -join ',') + '}'), "__PROPERTY_COUNT=$($system.__PROPERTY_COUNT)",
  '__RELPATH=Win32_OperatingSystem=@', "__DYNASTY=$($system.__DYNASTY)", "__SUPERCLASS=$($cls.CimSuperClassName)", '__CLASS=Win32_OperatingSystem', '__GENUS=2'
) -join $nl) + "$nl$nl$nl$nl"
$sys = Run 'os list system /format:list'
if ($sys.Code -eq 0 -and $sys.Out -ceq $sysExpect) { $pass++ } else { $fail++; "MISMATCH os list system /format:list"; "  got =" + ($sys.Out -replace "`r",'' -replace "`n",' | '); "  want=" + ($sysExpect -replace "`r",'' -replace "`n",' | ') }
$none = Run 'os where "BuildNumber<1" get Caption'
$emptyOk = ($none.Out -ceq "$nl$nl") -and ($none.Err -ceq "No Instance(s) Available.$nl") -and $none.Code -eq 0
if ($emptyOk) { $pass++ } else { $fail++; "MISMATCH empty: out=[$($none.Out -replace "`r",'\r')] err=[$($none.Err -replace "`r",'\r')] code=$($none.Code)" }
$bad = Run 'os get WmicResearchPropertyDoesNotExist'
$badOk = ($bad.Err -ceq "Node - $node${nl}ERROR:${nl}Description = Invalid query$nl") -and ($bad.Out -ceq "$nl$nl") -and $bad.Code -eq 2147749911
if ($badOk) { $pass++ } else { $fail++; "MISMATCH invalid property: code=$($bad.Code) err=[$($bad.Err -replace "`r",'\r')]" }
# Verbs: output against the Microsoft captures (host name swapped), then real writes checked through CIM.
$cap = Join-Path (Split-Path $Assets -Parent) 'tests\fixtures\method-reference'
# Alias connections preserve the namespace spelling in the metadata.
function CapText($id, $ext) { $f = Join-Path $cap "$id.$ext.bin"; if (Test-Path $f) { [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($f)) -replace 'DESKTOP-N4H9E7R', $node }  else { $null } }
$capCases = [ordered]@{
  'getowner-pid0' = 'process where ProcessId=0 call GetOwner'; 'getowner-empty' = 'process where ProcessId=4294967295 call GetOwner'
  'getowner-static' = 'class Win32_Process call GetOwner'; 'invalid-method' = 'os call WmicCompatMissingMethod'; 'call-missing-method' = 'process call'
}
foreach ($id in $capCases.Keys) {
    $r = Run $capCases[$id]
    $wantOut = CapText $id 'stdout'; $wantErr = CapText $id 'stderr'
    if ($r.Out -ceq $wantOut -and $r.Err -ceq $wantErr) { $pass++ } else { $fail++; "MISMATCH capture $id"; "  out got=" + ($r.Out -replace "`r",'\r') + " want=" + ($wantOut -replace "`r",'\r'); "  err got=" + ($r.Err -replace "`r",'\r') + " want=" + ($wantErr -replace "`r",'\r') }
}
$vn = 'WMICBLOOD_TEST_' + $PID; $me = "$env:USERDOMAIN\$env:USERNAME"
function EnvVal { (Get-CimInstance Win32_Environment -Filter "Name='$vn'" | Select-Object -First 1).VariableValue }
$c = Run "environment create name=`"$vn`",variablevalue=`"a`",username=`"$me`""
if ($c.Code -eq 0 -and $c.Out -ceq "Instance creation successful.$nl" -and (EnvVal) -ceq 'a') { $pass++ } else { $fail++; "MISMATCH environment create: code=$($c.Code) out=[$($c.Out)] err=[$($c.Err)]" }
$s = Run "environment where name=`"$vn`" set variablevalue=b"
if ($s.Code -eq 0 -and $s.Out -match "^Updating property\(s\) of '.*Win32_Environment\.Name=`"$vn`".*'$nl" -and $s.Out.EndsWith("Property(s) update successful.$nl") -and (EnvVal) -ceq 'b') { $pass++ } else { $fail++; "MISMATCH environment set: code=$($s.Code) out=[$($s.Out)]" }
$d = Run "environment where name=`"$vn`" delete"
if ($d.Code -eq 0 -and $d.Out -match "^Deleting instance .*Win32_Environment\.Name=`"$vn`".*$nl" -and $d.Out.EndsWith("Instance deletion successful.$nl") -and $null -eq (EnvVal)) { $pass++ } else { $fail++; "MISMATCH environment delete: code=$($d.Code) out=[$($d.Out)]" }
Get-CimInstance Win32_Environment -Filter "Name='$vn'" -ErrorAction SilentlyContinue | Remove-CimInstance -ErrorAction SilentlyContinue
$pc = Run 'process call create "ping -n 60 127.0.0.1"'
$procId = if ($pc.Out -match 'ProcessId = (\d+);') { [int]$Matches[1] } else { 0 }
$created = $pc.Code -eq 0 -and $pc.Out.StartsWith("Executing (Win32_Process)->Create()$nl" + "Method execution successful.$nl") -and $pc.Out -match 'ReturnValue = 0;' -and $procId -gt 0 -and (Get-Process -Id $procId -ErrorAction SilentlyContinue)
if ($created) { $pass++ } else { $fail++; "MISMATCH process call create: code=$($pc.Code) out=[$($pc.Out -replace "`r",'\r')]" }
if ($procId -gt 0) {
    $go = Run "process where ProcessId=$procId call GetOwner"
    if ($go.Code -eq 0 -and $go.Out -match "User = `"$([regex]::Escape($env:USERNAME))`";") { $pass++ } else { $fail++; "MISMATCH GetOwner of the new process: [$($go.Out -replace "`r",'\r')]" }
    $tk = Run "process where ProcessId=$procId call terminate"
    Start-Sleep -Milliseconds 300
    if ($tk.Code -eq 0 -and $tk.Out -match 'ReturnValue = 0;' -and -not (Get-Process -Id $procId -ErrorAction SilentlyContinue)) { $pass++ } else { $fail++; "MISMATCH terminate: [$($tk.Out -replace "`r",'\r')]"; Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue }
}
$ev = Run 'environment create name=1'
if ($ev.Code -eq 2147749896 -and $ev.Err -ceq "ERROR:${nl}Description = Invalid parameter$nl") { $pass++ } else { $fail++; "MISMATCH create with missing properties: code=$($ev.Code) err=[$($ev.Err -replace "`r",'\r')]" }

# Behaviours taken from the real WMIC.exe (report 18): each is also checked by tools/diff-real-wmic.py where WMIC is installed.
$realCases = @(
  @{ L = '/trace:off os /?'; Err = ''; Code = 0 },
  @{ L = '/user:Example context'; Err = 'Enter the password :'; Code = 0 },
  @{ L = '/user:Example /password:placeholder context'; Err = ''; Code = 0 },
  @{ L = '/node:.,example.invalid os get Caption'; Err = "Remote nodes are not supported.$nl"; Code = 47056 },
  @{ L = '/node:localhost process where ProcessId=4294967295 call GetOwner'; Err = "Explicit nodes require a local aggregate read.$nl"; Code = 47056 },
  @{ L = 'ＯＳ get Caption'; Out = ''; Err = "OS - Alias not found.$nl"; Code = 44135 },
  @{ L = 'class Win32_OperatingSystem get /format:rawxml'; OutLike = '*<CLASS NAME="Win32_OperatingSystem"*<METHOD *'; Err = ''; Code = 0 },
  @{ L = 'class Win32_OperatingSystem get /format:table'; Out = "$nl$nl"; Err = ''; Code = 0 },
  @{ L = 'alias OS where "FriendlyName=''CPU''" get FriendlyName'; Out = "$nl$nl"; Err = "Node - $node${nl}ERROR:${nl}Description = Invalid query$nl"; Code = 2147749911 },
  @{ L = '/role:root\WmicResearchMissingRole os get Caption'; Out = ''; Err = "ERROR:${nl}Description = Invalid namespace$nl"; Code = 2147749902 },
  @{ L = '/namespace:root\default os get Caption'; Code = 0; OutLike = 'Caption*Microsoft Windows*' },
  @{ L = 'path WmicCompatMissingClass get Name'; Out = ''; Err = "ERROR:${nl}Description = Not found$nl"; Code = 2147749890 },
  @{ L = 'class Win32_OperatingSystem list brief'; Out = ''; Err = "LIST verb is allowed only with <alias> name.$nl"; Code = 44007 },
  @{ L = 'class Win32_OperatingSystem get /value'; Out = "$nl$nl$nl"; Err = ''; Code = 0 },
  @{ L = 'os where "" get Caption'; Err = "Node - $node${nl}ERROR:${nl}Description = Invalid query$nl"; Code = 2147749911 },
  @{ L = 'os where get Caption'; Out = ''; Err = "Caption - Invalid alias verb.$nl"; Code = 44029 },
  @{ L = 'quit'; Out = ''; Err = ''; Code = 0 }
)
foreach ($k in $realCases) {
    $r = Run $k.L
    $ok = ($r.Code -eq $k.Code) -and (-not $k.ContainsKey('Out') -or $r.Out -ceq $k.Out) -and (-not $k.ContainsKey('Err') -or $r.Err -ceq $k.Err) -and (-not $k.ContainsKey('OutLike') -or $r.Out -like $k.OutLike)
    if ($ok) { $pass++ } else { $fail++; "MISMATCH real-wmic behaviour: $($k.L) code=$($r.Code) out=[$($r.Out -replace "`r",'\r')] err=[$($r.Err -replace "`r",'\r')]" }
}
$ns = Run 'os get Caption'
"live comparison: pass=$pass fail=$fail"

if ($fail -ne 0) { exit 1 }
