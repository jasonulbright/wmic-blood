# 25. Embedded object arguments, scalar conversion and console encoding

## Native result on 2026-12-29

Microsoft WMIC on Windows 11 Enterprise Evaluation 25H2, build 26200.6584 (WMIC.exe SHA-256 `7C7F386B…DDA690`). Each case ran with redirected input and output in a disposable guest. Native WMIC and the Blood executable ran on the same guest. The case files are in `tools/probe-cases/`. The guest runner is `tools/guest-probe.ps1`. The host driver is `tools/probe-native.ps1`. `tools/compare-probe.py` compares the two result files.

### Object arguments

An object-typed input of a method (for example `ProcessStartupInformation` of `Win32_Process.Create`, or `Access` of `Win32_Share.Create`) accepts any text. WMIC does not apply the text. It still calls `Put` for the parameter, and `/trace:on` shows that call.

| Command kind | Native result for object-typed text | Blood now |
|---|---|---|
| `call` | Accepted. Parameter stays null. | Same |
| `create` | Accepted. Value ignored. | Same |
| `set` with text other than `null` | `Updating property(s)` then `Type mismatch.` (0x80020005, status -2147352571) | Same |
| `set` with `null` | Accepted | Same |

### Scalar conversion

WMIC converts argument text with the OLE function `VariantChangeType` from a BSTR. Blood now calls the same function.

| Input | Native result |
|---|---|
| `uint32`, `sint32`, `uint16` above 2147483647 | `Out of present range.` (0x8002000A) because the conversion uses VT_I4 |
| `x`, `0x10`, Arabic-Indic digits, fullwidth digits | `Type mismatch.` (0x80020005) |
| `1.5`, `1e3`, ` 7`, `+3` | Accepted |
| Empty text on a numeric input of a method | The parameter stays unset |
| `null` on a numeric input of a method | `Type mismatch.` |
| Boolean property: `TRUE`, `1`, `0`, `2` | Accepted. `x`, `yes` and empty text are rejected. |

### Console encoding

WMIC writes redirected output with the system OEM code page and reads redirected input with the same code page. It ignores the console code page that `chcp` sets. Characters without a mapping use the best-fit table of the system (ø becomes o, the euro sign and CJK become `?`, an emoji becomes `??`).

The guest ran with system locales that use OEM 437, 850, 866, 932 and 936. Each page ran 24 cases: CSV value output, the echo of a bad alias token, and shell input in the page, in cp1252 and in UTF-8 bytes. All 120 cases matched byte for byte, including stderr and exit codes. Pages 437 and 936 ran again on the final executable. Pages 850, 866 and 932 ran on the build before the shell input rewrite and have not run again.

The Blood executable has a UTF-8 manifest. For that reason `GetOEMCP` returns 65001 in the process. Blood reads the OEM code page from `HKLM\SYSTEM\CurrentControlSet\Control\Nls\CodePage\OEMCP`.

### Shell input lines

| Input | Native result |
|---|---|
| A line without LF | Read stops after 4093 bytes. The rest is the next line and gets its own prompt. |
| CR before LF | One CR is removed. |
| CR inside a line | Kept as text. |
| NUL or Ctrl+Z inside a line | The line ends there. |
| Ctrl+Z at the start of a line | The input ends. |
| Last line without LF | The line runs. |
| UTF-8 byte order mark | Not removed. Decoded as OEM text. |

Blood implements these rules. Its input matched native in 15 of 15 `long` cases. The `cr` set matched except where a CR stays inside a token (see the open items).

## What Blood does not match

The engine tokenizer treats CR as a blank. Native keeps CR as text in a token. Eight cases differ: `crA`, `crB`, `crD`, `crE`, `cr-lead`, `cr-trail`, `tabmix` (all in `cr.json`) and `crmid` (in `long2.json`). Output and status of every other case match.

These native behaviors are known and not implemented yet:

- A named value with a comma, even quoted, gives "Invalid named parameter list" (44508). A value that starts with `-` gives the same code.
- An empty positional value in `"a",,"x"` gives "Invalid format" (47054).
- `Path=` in `share call create Path=… Name=…` gives 47054 or 44508.
- `/interactive:on` after the method arguments gives "Invalid command." (44005). Blood gives 44124.
- A ValueMap violation (`Type="x"`) gives 47052 ("Value map does not contain the input value for this property."). Blood gives a type mismatch.
- `/trace:on` on a method call logs `GetNames` and one `Put` per parameter. Blood differs. `Result: 0` and `<null>` also differ.
- `set Bogus=x` gives -2147217406 natively. Blood gives 44517.
- `Win32_FolderRedirectionUserConfiguration set` gives "No Instance(s) Available." Blood gives a provider error.
- `Win32_ComputerSystem set AutomaticManagedPagefile=TRUE` succeeded natively and failed in Blood (-2147217407). The state of the guest can cause this.

The console path (`WriteConsoleW` and `ReadConsoleW` on a real console) follows the same rules as the redirected path and the Rust reference. It was not run against native WMIC on a console, because every probe used redirected streams.

## Guest staging

A new guest needs the files that servicing removes with WMIC. Copy WMIC.exe and `en-US\WMIC.exe.mui` out of the guest right after provisioning. Put `xsl-mappings.xml`, `rawxml.xsl`, `texttable.xsl` and `textvaluelist.xsl` in `System32\wbem`, and the five staged Microsoft sheets in `System32\wbem\en-US`. Do not put the five sheets in `System32\wbem` itself. Native then resolves `/format:csv.xsl` as a file and fails, as the original guest did.

## Full audit

`pwsh tools/test-all.ps1 -Audit -Real` passed on the rebuilt executable. All 27 unit tests passed. The 2,278-row inventory had 2,155 exact matches, 120 clock differences, two volatile readings and one scripted stylesheet rejection. All 64 shell rows matched. The timing and effect probes ran again on the same guest for both engines. Of 672 secondary reads, 662 were exact and ten differed only in the XML start time. All 13 independent Microsoft checks passed. The native and Blood results were captured on the new guest.

Two audit rows needed a fix in Blood. A fullwidth stylesheet name (`ＣＳＶ`) must still select `csv`. The earlier width folding of tokens was a side effect of the 437 conversion. It now applies to the stylesheet name only. The folding of diagnostic text moved into the capture comparison.

## Reproduction

1. Build the executable and provision the guest as in [report 21](21-provider-shell.md). Stage the guest as described above.
2. Run `pwsh tools/probe-native.ps1 -Cases tools/probe-cases/c8.json -Name c8 -PasswordFile <file> -Setup` for the first case file. Run the other files without `-Setup`.
3. Run `py -B tools/compare-probe.py c8` in the output directory.
4. For `genenc.py`, set the user variable `WmicEncTest` in the guest to the value that the script prints. Change the system locale, restart the guest and run `py -B tools/probe-cases/genenc.py enc<page> <python-codec>`.
