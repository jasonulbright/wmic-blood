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

All 1,036 selected provider-free checks pass. The [latest audit](docs/19-microsoft-parity.md) reports 1,186 exact capture matches, five differences and 1,087 deferred cases. All 672 Rust reads agree after accounting for XML start time. A separate targeted Rust association differs in padding. Microsoft WMIC is authoritative. Require native Windows evidence before dropping behavior based on the 26H2 troubleshooting package.

## Remaining work

- Live success tests for schema changes, live DNS cache flush, embedded object arguments and interactive shell sessions.
- Trace output, credential prompts, console encoding and node file lists.
- Arbitrary format chains, HTML sort parameters and nested object arrays. Custom XSLT is limited to local stylesheets without scripts or imports.
- Exact float output, remote nodes, `/REPEAT`, `/EVERY` and output redirection.

## Run the checks

Run `pwsh tools/test-all.ps1 -Audit -Real` for the full comparison. See [README.md](README.md).
