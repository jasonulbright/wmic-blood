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
| System properties (`SYSTEM` view) | 21 of 21 live comparisons | [14](docs/14-system-properties-result.md) |
| Verbs `call`, `set`, `create`, `delete` | 33 of 33 live comparisons (5 byte-exact against Microsoft captures, the rest read back through CIM) | [15](docs/15-verbs-result.md) |
| Derived verbs, associations, typed arrays and floats, class writes and confirmation | 15 unit tests, 31 targeted Rust comparisons and 6 environment steps pass | [16](docs/16-live-parity.md) |

All 1,036 selected provider-free checks pass. The expanded [audit](docs/16-live-parity.md) found 46 controller differences across 22 capture sets. The local Rust comparison matched 352 of 672 OS reads, including every default, table, value and CSV case.

## Not done

- `get` of a named system property (`os get __DERIVATION`).
- Native success tests for schema changes, live DNS cache flush, embedded object arguments and interactive shell sessions.
- Class and path help, trace output and other controller differences in report 16.
- XSL formats, MOF, `rawxml`.
- Exact float output, remote nodes, `/REPEAT`, `/EVERY`, output redirection, console code-page encoding.
- `/NODE:@file` node lists.

## Run the checks

`pwsh tools/test-all.ps1` (see [README.md](README.md)).
