# 18. Differential against the real WMIC.exe

Date 2026-12-28. Blood v0.0.23, Windows 11 build 10.0.26300, x64. Reference: wmic-compat `133fe11`.

## Why

Until now the only outside oracle was a set of captures from another machine, plus PowerShell. The Microsoft package `wmic_dlc.zip` (the "temporary mitigation" download on Microsoft's WMIC removal page) puts a real `WMIC.exe` back on a machine. Microsoft describes it as unsupported and for troubleshooting only, so it is used here as an oracle and nothing in the port depends on it.

## Setup

1. Download `wmic_dlc.zip` from the link on Microsoft's page.
2. Run its `install.ps1` from an administrative PowerShell. It copies the files into `C:\Windows\System32\wbem` and compiles `cli.mof` and `cliegaliases.mof`.
3. `pwsh tools/test-all.ps1 -Real`, or `python tools/diff-real-wmic.py [limit]`.

`WMIC.exe` in the package is not Authenticode-signed. Its version string is 10.0.26100.1.

## What the harness does

`tools/diff-real-wmic.py` collects every command line in the Microsoft reference captures, drops anything that changes state, reaches another node, waits for input or loops, adds ten read-only `call`, `assoc` and `delete` forms, and runs each through the real `WMIC.exe` and through `wmicport.exe live`. It compares stdout, stderr and the exit status after replacing the host name and the XML start time. Details of every difference go to `.ref/diff-real-wmic.local.json` (git-ignored).

## Result

1,010 unique command lines:

| Outcome | Count |
|---|---|
| Exact on stdout, stderr and status | 783 |
| The real tool cannot answer: the package ships three XSL files (`rawxml`, `texttable`, `textvaluelist`) and the real tool answers 44210 "Invalid XSL format" for `csv`, `htable`, `mof` and the rest | 218 |
| Known, caused by this machine or by not-ported code (see below) | 8 |
| Open, unexplained | 1 |

Before this step the same run had 703 exact and 79 different out of 1,000.

## Port bugs the differential found and fixed

| Finding | Fix |
|---|---|
| `CONTEXT`, `quit`, `exit` and other no-target commands failed with "A target alias is required." (about 45 reference lines) | `run_live` now sends them through the session layer first |
| `/role:<other>` was ignored; the real tool answers `Invalid namespace` (0x8004100E) | role check before target resolution |
| `/namespace:` overrode the alias namespace; in the real tool the alias namespace wins | alias namespace always applies |
| `path X get` with a missing class printed `Invalid class` with a node line; the real tool prints `Not found` (0x80041002) without one | the class is fetched first |
| `class X list ...` and `path X list ...` worked; the real tool answers 44007 "LIST verb is allowed only with <alias> name." | rejected for non-alias targets |
| A bare alias (`os`) printed the `list` columns; the real tool behaves like `get` | list without an explicit verb becomes get |
| A trailing verb name (`alias OS SeeAlso`) was not run as `call` | handled as in the Rust code |
| `os where get Caption` lost the offending token in `Invalid alias verb.` | live parser errors now use the session diagnostics |
| `os where "" get Caption` succeeded; the real tool answers `Invalid query` | an empty condition stays in the query |
| `os list instance` printed one column; the real tool prints all system properties | list views that name a system property show the full system set |
| `alias os list brief` ignored the view when WMI returned embedded objects | the view columns are queried |
| `class X get /value` printed property names; the real tool prints none | class get yields an empty record |
| `assoc`: the real tool aligns each column across the records of one group (the first column also to the source path). The Rust reference does not, because its capture happens to have a longer associated path | columns aligned per group |

## Known differences (8)

| Case | Reason |
|---|---|
| `alias OS SeeAlso`, `alias OS where ... get FriendlyName`, `os list`, `os list full`, `os list writeable` | After `cli.mof` is installed the real tool queries the live `Msft_CliAlias` class, which has no provider on this machine, and answers `Invalid query`. The capture host used the built-in fallback, and so does the port |
| Full-width `ＯＳ get Caption` | The real tool converts the name through the console code page; the port prints UTF-8 (console encoding is not ported) |
| `os`, `os get` | Memory counters and the clock change between the two runs |

`alias OS call SeeAlso` is unchanged: the derivation `wmic Alias #__PATH assoc` comes straight from Microsoft's `cliegaliases.mof`, and the real tool's parser rejects the unquoted path.

## Open

`os assoc`: when the associated records belong to several classes, the real tool cuts the first associated row at 651 characters. The port prints the whole row. Single-class associations (`bios assoc /resultclass:Win32_ComputerSystem`) match exactly. The cause is not found.

## Checks

`pwsh tools/test-all.ps1` passes, including 41 live comparisons (33 before, plus 8 permanent checks of the behaviours above that need no installed WMIC). `-Real` runs the differential and fails on any unexplained difference.
