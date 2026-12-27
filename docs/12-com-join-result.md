# 12 COM join result: `wmic os get Caption` end to end in Blood

Date: 2026-12-27. Blood `v0.0.23`, Windows x64. wmic-compat commit `133fe11`. Follows [11 renderer result](11-renderer-result.md) and [08 extended spike](08-extended-spike-result.md).

## Bottom line

One Blood executable now takes a WMIC command line, parses it, resolves the alias, queries WMI over COM and prints the result in WMIC's format. For `alias get`, the output matched text built independently from PowerShell `Get-CimInstance` in 12 of 12 checks, twice in a row. The earlier suites still pass: 1,036 provider-free cases, 24 render comparisons and 13 parser tests.

## What was built

| Blood file | Lines | Content |
|---|---|---|
| `live.blood` | 96 | the join: parse, settings, alias lookup, WQL build, query, convert, render, status |
| `wcom.blood`, `wmodel.blood` | 257, 115 | the COM layer of report 08, copied into the port package. Renames: `Prop` to `WProp`, `wide` to `wwide`, namespace `wmicport` |
| `package.blood` | | now carries the FFI list (ole32, oleaut32) of report 08 |
| `main.blood` | +15 | `live <assets-dir> "<command>" <node-name>` mode |

The whole package is 3,063 lines. The executable is 642,048 bytes. The COM layer stays behind the `Wmi` service, so a test can still use the fake layer.

## How a command runs

1. Parse `wmic <command>` with the ported parser (process mode).
2. Apply global switches with the ported settings code. The namespace comes from `/NAMESPACE` or the default `root\cimv2`.
3. Find the alias. Read its `Target` text from `aliases.json` and take the class after `from`.
4. Build `SELECT <properties or *> FROM <class> [WHERE <selector>]`.
5. Call `Wmi.query` (COM). Convert each value to the renderer's `Cim` type.
6. Render with the ported table, list or csv code. A failed query goes through the ported diagnostic. The exit status is the HRESULT.

## Checks (all against text built independently in PowerShell)

| Command | Result |
|---|---|
| `os get Caption` | exact |
| `os get Version,Caption` (columns sort to Caption, Version) | exact |
| `os get Caption,BuildNumber,OSArchitecture` | exact |
| `os get Caption /value` | exact |
| `os get Caption,BuildNumber /format:csv` | exact |
| `os get MUILanguages,Primary /value` (array and boolean) | exact |
| `os get MUILanguages,Primary` (table) | exact |
| `cpu get Name,NumberOfCores,MaxClockSpeed` | exact |
| `logicaldisk get DeviceID,DriveType,FileSystem` | exact |
| `os where "BuildNumber>1" get Caption` | exact |
| `os where "BuildNumber<1" get Caption` (no rows) | exact, with the `No Instance(s) Available.` line, status 0 |
| `os get WmicResearchPropertyDoesNotExist` | exact `Node - ... ERROR: Description = Invalid query`, status `0x80041017` |

Mutation check: the oracle was changed to expect one extra character. The comparison reported a mismatch with both texts. The oracle was not kept in that state.

Run time of one live command (`os get Caption,Version`): 73 to 78 ms of wall time, three runs, including start-up, the 1.7 MB alias file load and the COM call.

## A limit of this evidence

The comparison oracle is PowerShell, not Microsoft's `wmic.exe`. This host (Windows 11 build 10.0.26300) has no `WMIC.exe`. The layout rules were already proven byte for byte against Microsoft reference captures in report 11. This step shows that the live values fit those rules. It does not compare with a Microsoft WMIC run on this machine.

## What is not covered

- Verbs other than `get`: `list` (needs alias formats), `call`, `set`, `create`, `delete`, `assoc`. `live` returns an error for them.
- Alias display lists and views. `os list brief` needs the alias format properties, which the Blood alias loader reads but `live` does not apply.
- Real32 and Real64 text. Blood and Rust print floats in their own ways. No class tested here returned one.
- Remote nodes, credentials, `/FAILFAST`, `/REPEAT`, `/EVERY`, `/OUTPUT` and `/APPEND` redirection.
- XSL formats, MOF, `rawxml`.
- Output encoding. Output is UTF-8, not the console code page.
- The exit status is the full HRESULT. A POSIX shell shows only its low 8 bits, so use PowerShell `$LASTEXITCODE`.

## Findings

1. **The join was small.** The 96-line join needed no change in the ported parser, settings or renderers. The service seam from report 08 and the pure functions of reports 09 to 11 fit together as planned.
2. **Package merge is mostly renaming.** Two packages in one namespace clash on private names. Three words needed a rename.
3. **A `SELECT` list gives WMI's own "Invalid query" error** for an unknown property, with the right HRESULT. No separate property check is needed.
4. **The oracle needed care.** The first two PowerShell oracles had bugs of their own (a string split into characters, a hex literal read as a signed number). The Blood output was right each time. An independent oracle needs its own check.

## Next increment

1. Apply alias formats so `list brief`, `list full` and `/format:list` work: this needs `AFormat` properties in `live`, then compare with the `os-list-brief` capture layout.
2. Add a Rust-parity test: run the real `wmic-compat` binary on this host (if a build is allowed) and compare both programs byte for byte.
3. Decide about XSL formats (see report 11).

## Files

- Source: `12-com-join-source/` (the whole package, `compare-live.ps1`, build and fixture scripts).
- Run: `wmicport.exe live <assets-dir> "os get Caption" <node-name>`; compare: `pwsh compare-live.ps1 -Exe <exe> -Assets <assets-dir>`.
