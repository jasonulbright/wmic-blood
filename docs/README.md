# Blood deep dive and the wmic port question

Date: 2026-12-26. Question: translate adamgell/wmic (the Rust WMIC replacement) into Blood (blood-lang.org) if research shows a benefit; otherwise find something worth porting.

**Answer: no, not now.** See the [recommendation](06-alternatives-and-recommendation.md).

| # | Report | Covers |
|---|---|---|
| 01 | [Language and memory model](01-blood-language-and-memory.md) | Syntax, types, UTF-16, ownership, known gaps, release churn, Rust-to-Blood mapping |
| 02 | [Services, concurrency, testing, performance](02-blood-effects-concurrency-testing.md) | `needs`/`provide` fakes, model checking, process capture, exit-code limits, benchmarks |
| 03 | [FFI and Windows](03-blood-ffi-and-windows.md) | COM feasibility, targets, toolchain, signing, spike plan |
| 04 | [Stdlib, packages, tooling, maturity](04-blood-stdlib-packages-tooling.md) | What wmic needs against what Blood has, ecosystem risk |
| 05 | [wmic anatomy](05-wmic-project-analysis.md) | Modules, dependencies, portable core, test corpus, phased plan, licensing flag |
| 06 | [Recommendation and alternatives](06-alternatives-and-recommendation.md) | Verdict, spike, ranked alternative ports |
| 07 | [COM spike result](07-com-spike-result.md) | Pure-Blood COM/WMI call on Windows x64 |
| 08 | [Extended spike result](08-extended-spike-result.md) | `wmilib`: typed values, methods, errors, fake layer, PowerShell comparison |
| 09 | [Port result](09-port-result.md) | Parser, aliases and help in Blood: 587 of 1,036 provider-free cases byte-exact |
| 10 | [Session layer result](10-session-layer-result.md) | Settings, CONTEXT, errors: all 1,036 provider-free cases byte-exact |
| 11 | [Renderer result](11-renderer-result.md) | Table, list, csv, empty output, query errors: 24 of 24 comparisons exact |
| 12 | [COM join result](12-com-join-result.md) | `wmic os get Caption` end to end in Blood over COM: 12 of 12 live checks exact |
| 13 | [Alias formats result](13-alias-formats-result.md) | `list brief`, `list full`, `/format:list` over COM: 28 render and 20 live comparisons exact |
| 14 | [System properties result](14-system-properties-result.md) | `os list system` over COM: 21 of 21 live comparisons exact |
| 15 | [Verbs result](15-verbs-result.md) | `call`, `set`, `create`, `delete` over COM: 33 of 33 live comparisons exact |
| 16 | [Live parity audit](16-live-parity.md) | Derived verbs, associations, arrays, floats, class writes, confirmation and a 22-suite inventory |
| 17 | [Schema help and advanced formats](17-help-formats.md) | Live schema help, XML, HTML, MOF, local XSLT and the updated audit |
| 18 | [Differential against the real WMIC](18-real-wmic-differential.md) | 1,010 read-only command lines through Microsoft's `WMIC.exe`: 783 exact, 13 port bugs fixed, 1 open |
| 19 | [Microsoft parity](19-microsoft-parity.md) | Mixed associations, 25H2 stylesheets, class output and the 26H2 evidence boundary |
| 20 | [Native Windows verification](20-native-wmic.md) | Pre-removal 25H2 measurements, class association MOF, SeeAlso, trace, context prompts and node files |
| 21 | [Provider and shell replay](21-provider-shell.md) | Native comparison of the 1,023 provider cases and 64 shell cases |
| 22 | [Native timing](22-native-timing.md) | Multi-target write confirmations, DWORD repeat intervals and method ordering |
| 23 | [Native class changes and FlushDns](23-native-effects.md) | Isolated live schema changes and DNS cache effects |
| 24 | [Multi-adapter FlushDns](24-multi-adapter.md) | Native child process counts, cache effects and isolated class confirmations |
| 25 | [Object arguments and encoding](25-embedded-objects-encoding.md) | Object-typed arguments, OLE scalar conversion, OEM code pages and shell input lines on native 25H2 |

Method for reports 01 to 06: five parallel readers over cloned copies of both repositories, then a synthesis. Reports 07 to 12 are measurements from builds and runs in this repository (see `../STATUS.md`).
