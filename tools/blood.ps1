# Runs the Blood compiler for the wmicport package with the Visual Studio linker environment loaded.
# Usage: pwsh tools/blood.ps1 check | test | build -o <absolute path of exe>
# BLOOD_HOME names the folder that holds blood.exe (default C:\tools\blood\bin).
$root = Split-Path -Parent $PSScriptRoot
$vc = 'C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat'
cmd /c "set PATH=%PATH%;C:\Program Files (x86)\Microsoft Visual Studio\Installer&& `"$vc`" >nul && set" | ForEach-Object { if ($_ -match '^([^=]+)=(.*)$') { [Environment]::SetEnvironmentVariable($matches[1], $matches[2]) } }
$home_ = if ($env:BLOOD_HOME) { $env:BLOOD_HOME } else { 'C:\tools\blood\bin' }
$env:PATH = "$home_;$env:PATH"
Set-Location "$root\src\wmicport"
& blood @args 2>&1 | Out-String
"exit=$LASTEXITCODE"
