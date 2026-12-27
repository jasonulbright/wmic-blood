# Builds the executable and runs every check. Prints one line per suite.
# Needs: Blood toolchain (tools\blood.ps1), Visual Studio C++ tools, and .ref\wmic (tools\fetch-reference.ps1).
$root = Split-Path -Parent $PSScriptRoot
$exe = Join-Path $root 'out\wmicport.exe'
New-Item -ItemType Directory -Force (Split-Path $exe) | Out-Null
$build = & pwsh -NoProfile -File "$PSScriptRoot\blood.ps1" build -o $exe
if (-not (Test-Path $exe)) { $build; throw 'build failed' }
"build: ok ($((Get-Item $exe).Length) bytes)"
"unit tests: " + ((& pwsh -NoProfile -File "$PSScriptRoot\blood.ps1" test) -match 'passed=' | Select-Object -First 1)
$ref = Join-Path $root '.ref\wmic'
Push-Location $ref
try {
    & $exe help assets tests/fixtures help | Select-Object -First 1
    & $exe help assets tests/fixtures write-help | Select-Object -First 1
    & $exe session assets tests/fixtures switch-values interactive all | Select-Object -First 1
    & $exe session assets tests/fixtures rea-25 process oracle | Select-Object -First 1
    & $exe session assets tests/fixtures method-arguments process oracle | Select-Object -First 1
    & $exe render assets tests/fixtures
} finally { Pop-Location }
"live (needs WMI on this machine):"
& pwsh -NoProfile -File "$PSScriptRoot\compare-live.ps1" -Exe $exe -Assets (Join-Path $ref 'assets')
