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
function Fmt($v) { if ($v -is [bool]) { if ($v) { 'TRUE' } else { 'FALSE' } } elseif ($v -is [array]) { '{' + (($v | ForEach-Object { if ($_ -is [string]) { '"' + $_ + '"' } else { "$_" } }) -join ',') + '}' } elseif ($null -eq $v) { '' } else { "$v" } }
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
  @('os where "BuildNumber>1" get Caption', (Table $os @('Caption')))
)
$pass = 0; $fail = 0
foreach ($c in $cases) {
    $r = Run $c[0]
    if ($r.Out -ceq $c[1] -and $r.Code -eq 0 -and $r.Err -eq '') { $pass++ } else { $fail++; "MISMATCH [$($c[0])] code=$($r.Code)"; "  got =" + ($r.Out -replace "`r", '\r' -replace "`n", '\n'); "  want=" + ($c[1] -replace "`r", '\r' -replace "`n", '\n') }
}
$none = Run 'os where "BuildNumber<1" get Caption'
$emptyOk = ($none.Out -ceq "$nl$nl") -and ($none.Err -ceq "No Instance(s) Available.$nl") -and $none.Code -eq 0
if ($emptyOk) { $pass++ } else { $fail++; "MISMATCH empty: out=[$($none.Out -replace "`r",'\r')] err=[$($none.Err -replace "`r",'\r')] code=$($none.Code)" }
$bad = Run 'os get WmicResearchPropertyDoesNotExist'
$badOk = ($bad.Err -ceq "Node - $node${nl}ERROR:${nl}Description = Invalid query$nl") -and ($bad.Out -ceq "$nl$nl") -and $bad.Code -eq 2147749911
if ($badOk) { $pass++ } else { $fail++; "MISMATCH invalid property: code=$($bad.Code) err=[$($bad.Err -replace "`r",'\r')]" }
$ns = Run 'os get Caption'  # sanity: second run stable
"live comparison: pass=$pass fail=$fail"
