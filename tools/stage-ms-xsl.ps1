# Stage local Microsoft stylesheets for the optional Windows differential.
param([Parameter(Mandatory)][string]$Source)
$ErrorActionPreference = 'Stop'
$sourceFolder = (Resolve-Path -LiteralPath $Source).ProviderPath
if ($sourceFolder.StartsWith('\\')) { throw 'Supply a trusted local directory.' }
$dest = Join-Path $PSScriptRoot '..\.ref\ms-xsl'
$names = 'csv.xsl','hform.xsl','htable.xsl','mof.xsl','xml.xsl'
foreach ($name in $names) {
    $file = Join-Path $sourceFolder $name
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing $name" }
}
New-Item -ItemType Directory -Force -Path $dest | Out-Null
foreach ($name in $names) {
    $path = Join-Path $dest $name
    Copy-Item -LiteralPath (Join-Path $sourceFolder $name) -Destination $path
    Get-FileHash -LiteralPath $path
}
