# Status

Updated 2026-12-27. Blood v0.0.23, Windows x64. Reference: wmic-compat commit `133fe11`.

## Results

| Area | Result | Report |
|---|---|---|
| Parser | 13 of 13 unit tests (translated from `tests/parser.rs`) | [09](docs/09-port-result.md) |
| Aliases and help | help 344 of 344, write-help 243 of 243, byte-exact | [09](docs/09-port-result.md) |
| Session layer (settings, CONTEXT, errors, exit status) | switch-values 286, rea-25 controller 99, method-arguments controller 64, all byte-exact | [10](docs/10-session-layer-result.md) |
| Renderers (table, list, csv, empty, query error) | 24 of 24 comparisons (28 since report 13) | [11](docs/11-renderer-result.md) |
| COM join (`alias get`) | 12 of 12 live checks against PowerShell | [12](docs/12-com-join-result.md) |
| Alias formats (`list brief`, `list full`, `/format:list`) | 28 render comparisons, 20 live comparisons | [13](docs/13-alias-formats-result.md) |

All 1,036 provider-free Microsoft WMIC reference cases match byte for byte.

## Not done

- System properties (`__CLASS` and others) and the `SYSTEM` view.
- Verbs `call`, `set`, `create`, `delete`, `assoc` over COM.
- XSL formats, MOF, `rawxml`.
- Float values, remote nodes, `/REPEAT`, `/EVERY`, output redirection, console code-page encoding.
- `/NODE:@file` node lists.

## Run the checks

`pwsh tools/test-all.ps1` (see [README.md](README.md)).
