# 13 Alias formats result: `list brief`, `list full`, `/format:list`

Date: 2026-12-27. Blood `v0.0.23`, Windows x64. Reference: wmic-compat commit `133fe11`. Follows [12 COM join result](12-com-join-result.md). This is the first report written in the `wmic-blood` repository.

## Bottom line

Alias views now work end to end. `wmic os list brief`, `list full`, any alias `list <view>` and `/format:list` run over COM and print the WMIC layout. Checks: 28 of 28 render comparisons (4 new, three of them against Microsoft captures) and 20 of 20 live comparisons against text built independently in PowerShell. All earlier suites still pass.

## What changed

| File | Change |
|---|---|
| `alias.blood` | The loader now keeps each property's `Derivation` (the WMI property to read) and each format's kind (`TABLE` or `list`). |
| `render.blood` | A column is now a name and a source property. A list view prints the name and reads the source. The format kind of the alias view decides list or table when the command names a view. The empty-result text follows the same rule. |
| `live.blood` | `with_alias_view` picks the view (default `FULL`), sets the columns and the format kind, and fails with code `0xACB3` for a view the alias does not have. `live` accepts `list` as well as `get`. |
| `render_cases.blood` | Four new cases (below). The runner mode is now `render <assets-dir> <fixtures-dir>`. |
| `tools/compare-live.ps1` | Eight more live checks. |

Column order follows the Rust rule: system-property rank, then lowercase name. So `os list brief` prints `BuildNumber`, `Organization`, `RegisteredUser`, `SerialNumber`, `SystemDirectory`, `Version`.

## Results

| Check | Result |
|---|---|
| `os list brief` rendered from the record that the Microsoft capture shows, compared with the capture bytes | exact |
| `os get Caption,Version /format:list`, compared with the Microsoft capture | exact |
| `os get Caption,Version /format:csv`, compared with the Microsoft capture | exact |
| Unknown view `os list nosuchview` | code `0xACB3`, "Invalid format specified (or) format not applicable for this alias." |
| Live: `os get Caption,Version /format:list` | exact |
| Live: `list brief` for `os`, `cpu`, `diskdrive`, `baseboard`, `bios`, `computersystem` (view columns read from the alias data with `ConvertFrom-Json`, values from `Get-CimInstance`) | 6 of 6 exact |
| Live: `os list full`, all properties except 7 that change between two reads | exact, same order, same count |
| All earlier suites: parser 13, help 344, write-help 243, switch-values 286, rea-25 99, method-arguments 64, render, live | pass |

Total live comparisons: 20 of 20, run twice. Mutation check: one byte changed in `os-list-brief.stdout.bin`. The runner printed a mismatch with both texts. The byte was restored.

A first run of the live check showed two failures that were not port faults. A free-space counter on `logicaldisk` changed between the two reads, so that alias was replaced by `diskdrive` and `baseboard`. The `SYSTEM` view is a real gap (next section).

## Not covered

- **`SYSTEM` view and the `__` system properties** (`__CLASS`, `__PATH`, `__SERVER` and others). The COM layer reads non-system properties only. The columns print in the right order with empty values. Reading system properties needs a change in `wcom.blood` (the names flag of `GetNames`).
- Views whose properties are all computed by the alias (`Derivation` that is not a property name). The port reads the derivation as a property name only.
- `list` with `/every`, `/repeat` and redirection.
- The 7 volatile properties in `os list full` were excluded from the comparison, as noted above.
- The reference captured on ARM64. The live host is x64, so only the layout is compared, not values.

## Notes on the work

- The refactor from "a column is a name" to "a column is a name and a source" touched table, list and csv. The compiler found every place.
- The repository check script (`tools/test-all.ps1`) ran all suites from the repository after each change. The reference data stays outside git in `.ref/`.
- The `os list full` output contains the registered user's mail address (a property of the OS). Reports in this repository do not copy live values of that kind.

## Next

1. Read system properties in the COM layer, then run the `SYSTEM` view.
2. Verbs `call`, `set`, `create`, `delete` over COM.
3. XSL formats (open question Q-01 in the vault project page).
