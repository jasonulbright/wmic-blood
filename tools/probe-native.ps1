# Host driver for the guest probes. Runs a case file against native WMIC and the Blood port in the paired VM.
# Usage: pwsh tools/probe-native.ps1 -Cases tools/probe-cases/c8.json -Name c8 -PasswordFile <file outside the repo> [-Setup]
# Then:  py -B tools/compare-probe.py <Name>   (reads <Name>-native.json and <Name>-blood.json from -OutDir)
# The Administrator password stays in a file outside the repository. The script never prints it.
param(
    [Parameter(Mandatory)][string]$Cases,
    [Parameter(Mandatory)][string]$PasswordFile,
    [string]$Name = 'probe',
    [string]$OutDir = (Get-Location).Path,
    [string]$VMName = 'WMIC25TEST',
    [string[]]$Engines = @('native', 'blood'),
    [switch]$Setup
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$pw = (Get-Content -LiteralPath $PasswordFile -Raw).Trim()
$cred = [pscredential]::new('Administrator', (ConvertTo-SecureString -AsPlainText -Force -String $pw))
$s = New-PSSession -VMName $VMName -Credential $cred
try {
    if ($Setup) {
        Invoke-Command $s { New-Item C:\Replay, C:\Replay\assets, C:\Replay\sheets, C:\Replay\native\en-US -ItemType Directory -Force | Out-Null }
        Copy-Item "$repo\.ref\wmic\assets\aliases.json", "$repo\.ref\wmic\assets\help-en-US.json" -Destination C:\Replay\assets -ToSession $s
        Copy-Item "$repo\.ref\ms-xsl\*.xsl" -Destination C:\Replay\sheets -ToSession $s
        Copy-Item "$repo\.ref\native-25h2\WMIC.exe" -Destination C:\Replay\native -ToSession $s
        Copy-Item "$repo\.ref\native-25h2\en-US\WMIC.exe.mui" -Destination C:\Replay\native\en-US -ToSession $s
    }
    Copy-Item "$repo\tools\guest-probe.ps1" -Destination C:\Replay -ToSession $s
    Copy-Item $Cases -Destination C:\Replay\cases.json -ToSession $s
    foreach ($e in $Engines) {
        if ($e -eq 'blood') { Copy-Item "$repo\out\wmicport.exe" -Destination C:\Replay -ToSession $s }
        Invoke-Command $s -FilePath "$repo\tools\guest-probe.ps1" -ArgumentList $e
        Copy-Item -FromSession $s -Path "C:\Replay\$e-probe.json" -Destination (Join-Path $OutDir "$Name-$e.json")
    }
} finally { Remove-PSSession $s }
