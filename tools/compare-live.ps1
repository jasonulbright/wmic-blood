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
# os list full: stable properties only (free memory, clocks and counters change between two reads)
$full = Run 'os list full'
$volatile = 'FreePhysicalMemory', 'FreeVirtualMemory', 'FreeSpaceInPagingFiles', 'LocalDateTime', 'NumberOfProcesses', 'NumberOfUsers', 'SizeStoredInPagingFiles'
$want = ViewOracle 'os' 'FULL'
$strip = { param($t) ($t -split "`r`r`n" | Where-Object { $_ -and (($_ -split '=')[0] -notin $volatile) }) -join "`n" }
if ($full.Code -eq 0 -and $full.Err -eq '' -and (& $strip $full.Out) -ceq (& $strip $want) -and $full.Out.StartsWith("$nl$nl")) { $pass++ } else { $fail++; "MISMATCH os list full"; "  got =" + ((& $strip $full.Out) -replace "`n",' | '); "  want=" + ((& $strip $want) -replace "`n",' | ') }
# os list system: system properties built from CimClass and CimSystemProperties
$cls = Get-CimClass Win32_OperatingSystem
$chain = @(); $n = $cls.CimSuperClassName; while ($n) { $chain += $n; $n = (Get-CimClass $n).CimSuperClassName }
$srv = $os.CimSystemProperties.ServerName
$sysExpect = "$nl$nl" + ((
  "__PATH=\\$srv\root\cimv2:Win32_OperatingSystem=@", '__NAMESPACE=root\cimv2', "__SERVER=$srv",
  ('__DERIVATION={' + (($chain | ForEach-Object { '"' + $_ + '"' }) -join ',') + '}'), "__PROPERTY_COUNT=$($cls.CimClassProperties.Count)",
  '__RELPATH=Win32_OperatingSystem=@', "__DYNASTY=$($chain[-1])", "__SUPERCLASS=$($cls.CimSuperClassName)", '__CLASS=Win32_OperatingSystem', '__GENUS=2'
) -join $nl) + "$nl$nl$nl$nl"
$sys = Run 'os list system /format:list'
if ($sys.Code -eq 0 -and $sys.Out -ceq $sysExpect) { $pass++ } else { $fail++; "MISMATCH os list system /format:list"; "  got =" + ($sys.Out -replace "`r",'' -replace "`n",' | '); "  want=" + ($sysExpect -replace "`r",'' -replace "`n",' | ') }
$none = Run 'os where "BuildNumber<1" get Caption'
$emptyOk = ($none.Out -ceq "$nl$nl") -and ($none.Err -ceq "No Instance(s) Available.$nl") -and $none.Code -eq 0
if ($emptyOk) { $pass++ } else { $fail++; "MISMATCH empty: out=[$($none.Out -replace "`r",'\r')] err=[$($none.Err -replace "`r",'\r')] code=$($none.Code)" }
$bad = Run 'os get WmicResearchPropertyDoesNotExist'
$badOk = ($bad.Err -ceq "Node - $node${nl}ERROR:${nl}Description = Invalid query$nl") -and ($bad.Out -ceq "$nl$nl") -and $bad.Code -eq 2147749911
if ($badOk) { $pass++ } else { $fail++; "MISMATCH invalid property: code=$($bad.Code) err=[$($bad.Err -replace "`r",'\r')]" }
$ns = Run 'os get Caption'  # sanity: second run stable
"live comparison: pass=$pass fail=$fail"
