# Clones the reference project (adamgell/wmic, commit 133fe11) into .ref\wmic. The tests read its
# assets and captured Microsoft WMIC output. This repository does not copy them.
$root = Split-Path -Parent $PSScriptRoot
$dest = Join-Path $root '.ref\wmic'
if (-not (Test-Path $dest)) {
    git -c core.longpaths=true clone https://github.com/adamgell/wmic.git $dest
}
git -C $dest config core.longpaths true
git -C $dest checkout 133fe11 2>&1 | Select-Object -Last 1
$missing = (git -C $dest ls-files | Where-Object { -not (Test-Path (Join-Path $dest $_)) } | Measure-Object).Count
"files missing after checkout: $missing"
if ($missing -gt 0) { "Run: python -I tools\restore-fixtures.py <short destination> from inside $dest" }
