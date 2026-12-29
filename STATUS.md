# Status

Updated 2026-12-28. Blood v0.0.23, Windows x64. Reference: wmic-compat commit `133fe11`.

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
| Class and path help, advanced formats | 40 of 40 schema help captures, 70 targeted Rust comparisons and 17 unit tests pass | [17](docs/17-help-formats.md) |
| Historical differential against Microsoft's real `WMIC.exe` | 783 of 1,010 exact; 218 blocked by the package's missing XSL files; 8 known; 1 open (`os assoc`) | [18](docs/18-real-wmic-differential.md) |
| Microsoft audit with staged stylesheets | 968 of 1,010 byte matches including retries and expected errors, 40 clock, echo or counter differences, one capture conflict and one script restriction | [19](docs/19-microsoft-parity.md) |
| Native 25H2 verification and audit | 970/1,010 byte matches on the 26H2 differential, 39 timing or echo differences and one intentional script restriction. All 13 Microsoft checks passed. | [20](docs/20-native-wmic.md) |
| Provider and shell replay | 2,154 of 2,278 exact, 123 changing readings and one blocked script. All 64 shell rows exact. | [21](docs/21-provider-shell.md) |
| Interactive writes, large intervals and output parameter order | Both verbs stream per target. The interval conversion matches observed native wraparound. 23 unit tests passed. | [22](docs/22-native-timing.md) |
| Live class updates, class deletion and FlushDns | 6 class commands and 2 adapter selections matched status, both output streams and independently measured effects on native 25H2. | [23](docs/23-native-effects.md) |
| Two-adapter FlushDns and interactive schema confirmation | Zero, one and two launches verified. All nine live effect cases and 25 unit tests passed. | [24](docs/24-multi-adapter.md) |
| Object arguments, scalar conversion and console encoding | Matched native 25H2 on OEM 437, 850, 866, 932 and 936. 27 unit tests and the full audit passed. Eight CR cases differ. | [25](docs/25-embedded-objects-encoding.md) |

All 1,036 selected provider-free checks pass. The [inventory](docs/21-provider-shell.md) combines 1,191 matching captures with 1,023 provider and 64 shell replays on a native guest. Native Windows 11 build 26200.6584 resolves the SeeAlso and class association conflicts. Microsoft WMIC takes priority over Rust.

## Remaining work

- Broader coverage of schema types and provider-backed classes. CR as text in shell tokens and the parser differences in [report 25](docs/25-embedded-objects-encoding.md).
- Tracing beyond the tested alias, method and query paths, interactive credential prompts, a native check of console (not redirected) input and output, and remote node lists.
- Arbitrary format chains, HTML sort parameters and nested object arrays. Custom XSLT is limited to local stylesheets without scripts or imports.
- Exact float output, remote nodes, unbounded `/EVERY` and output redirection.

## Run the checks

Run `pwsh tools/test-all.ps1 -Audit -Real` for the full comparison. See [README.md](README.md).
