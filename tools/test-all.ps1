# Builds the executable and runs every check. Prints one line per suite.
# Needs: Blood toolchain (tools\blood.ps1), Visual Studio C++ tools, and .ref\wmic (tools\fetch-reference.ps1).
param([switch]$Audit, [switch]$Real)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$exe = Join-Path $root 'out\wmicport.exe'
New-Item -ItemType Directory -Force (Split-Path $exe) | Out-Null
$build = & pwsh -NoProfile -File "$PSScriptRoot\blood.ps1" build -o $exe
if ($build -notcontains 'exit=0' -or -not (Test-Path $exe)) { $build; throw 'build failed' }
"build: ok ($((Get-Item $exe).Length) bytes)"
$unit = & pwsh -NoProfile -File "$PSScriptRoot\blood.ps1" test
if ($unit -notcontains 'exit=0' -or -not ($unit -match 'failed=0 skipped=0 refused=0')) { $unit; throw 'unit tests failed' }
"unit tests: " + ($unit -match 'passed=' | Select-Object -First 1)
$ref = Join-Path $root '.ref\wmic'
function Test-ReferenceSuite {
    $result = & $exe @args
    $result | Select-Object -First 1
    if ($LASTEXITCODE -ne 0 -or -not ($result -match 'pass=[1-9][0-9]* fail=0|all 28 comparisons match')) {
        throw "Comparison failed for $args"
    }
}
Push-Location $ref
try {
    Test-ReferenceSuite help assets tests/fixtures help
    Test-ReferenceSuite help assets tests/fixtures write-help
    Test-ReferenceSuite session assets tests/fixtures switch-values interactive all
    Test-ReferenceSuite session assets tests/fixtures rea-25 process oracle
    Test-ReferenceSuite session assets tests/fixtures method-arguments process oracle
    Test-ReferenceSuite render assets tests/fixtures
} finally { Pop-Location }
"live (needs WMI on this machine):"
& pwsh -NoProfile -File "$PSScriptRoot\compare-live.ps1" -Exe $exe -Assets (Join-Path $ref 'assets')
if ($LASTEXITCODE -ne 0) { throw 'Live comparison failed' }
if ($Audit) {
    & cargo build --locked --manifest-path "$ref\Cargo.toml"
    if ($LASTEXITCODE -ne 0) { throw 'Rust build failed' }
    $scripts = @('parity.py', 'audit.py', 'audit-reads.py')
    foreach ($probe in 'timing', 'effects') {
        $native = Test-Path -LiteralPath "$root/.ref/paired/native-$probe.json"
        $blood = Test-Path -LiteralPath "$root/.ref/paired/blood-$probe.json"
        if ($native -and $blood) {
            $scripts += "check-$probe.py"
        } elseif ($native -or $blood) {
            throw "Incomplete $probe pair. See docs/README.md."
        } else {
            "Native $probe checks deferred. See docs/README.md."
        }
    }
    foreach ($script in $scripts) {
        & py -B "$PSScriptRoot\$script"
        if ($LASTEXITCODE -ne 0) { throw "$script failed" }
    }
}
if ($Real) {
    # Needs Microsoft's wmic_dlc package installed (see docs/18-real-wmic-differential.md). Unexplained differences fail the run.
    if (-not (Test-Path 'C:\Windows\System32\wbem\WMIC.exe')) { throw 'WMIC.exe is not installed; see docs/18-real-wmic-differential.md' }
    if (Test-Path "$root\.ref\ms-xsl\mof.xsl") {
        & py -B "$PSScriptRoot\check-ms-captures.py"
        if ($LASTEXITCODE -ne 0) { throw 'Microsoft capture comparison failed' }
    }
    & py -B "$PSScriptRoot\diff-real-wmic.py"
    if ($LASTEXITCODE -ne 0) { throw 'Differential against the real WMIC found unexplained differences' }
}
