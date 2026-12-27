# 08. Extended COM spike: typed values, methods, errors, leaks

Date: 2026-12-26. Follows [[raw/sources/2026-12-26-blood-lang-wmic-research/07-com-spike-result|report 07]]. Every number here is a measurement from a real run on one Windows 11 x64 machine, Blood `v0.0.23`. Source: `08-spike-source/`.

## Result

**Pass.** A 452-line Blood package (`wmilib`) reads WMI over COM with typed values, many rows, arrays, method calls and exact HRESULT errors. It is built as a service with two layers, the structure a port would use. Its output matched PowerShell on 8,573 of 8,581 property comparisons. All 8 differences were live values.

## What was built

| File | Lines | Content |
|---|---|---|
| `model.blood` | 115 | `Value`, `Prop`, `Row`, `WmiError`; the `Wmi` service (`query`, `call`); `/value` renderer; a `Fake` layer |
| `com.blood` | 257 | COM and OLE Automation calls, vtable calls, `linear` interface handle `Iface`, BSTR and SAFEARRAY readers, VARIANT to `Value`, the `Wmi.Com` layer |
| `main.blood` | 58 | CLI: `q <ns> <wql>`, `m <ns> <path> <method>`, `l <n> <ns> <wql>` (loop). A failure exits with the full HRESULT. |
| `model_tests.blood` | 22 | 3 tests that run against the fake layer |

Added vtable slots, taken from `offsetof` on the SDK vtable structs: `IWbemServices::ExecMethod` 24, `IWbemClassObject::GetNames` 7.

## Checks and results

| Check | Result |
|---|---|
| Typed values against PowerShell `Get-CimInstance`, 7 classes | 8,581 property values compared, 8,573 equal. CIM types seen: Boolean, String, UInt8, UInt16, UInt32, UInt64, StringArray, UInt16Array, UInt32Array. Instance counts matched in all 7 classes (329 services, 2 network adapters, and others). |
| The 8 differences | CPU load percentage; counters of the PowerShell process that was queried (handles, I/O counts); one service flag. A rerun showed 0 service differences, 1 processor difference and a different set of process counters. All are live values. |
| Signed 16-bit integer | `CurrentTimeZone=-300` matched PowerShell |
| Method call, no input parameters | `Win32_Process.Handle="<pid>"` `GetOwner` returned `Domain`, `ReturnValue=0`, `User` |
| Error: invalid class | exit status `0x80041010`, from `Next` |
| Error: invalid namespace | exit status `0x8004100E`, from `ConnectServer` |
| Error: invalid WQL | exit status `0x80041017`, from `Next` |
| Error: invalid method | exit status `0x8004102E`, from `ExecMethod` |
| Leak test: `SELECT * FROM Win32_Process` in a loop | peak working set 13.4 MB at 5 loops, 13.9 MB at 100, 13.9 MB at 500, 15.1 MB at 1,500. Handle count 146, 146, 147, 149. The 1,500-loop run read 597,768 instances. No growth in proportion to the work. |
| `blood test` | 3 of 3 pass. A deliberate wrong expectation made one test fail, then the file was restored. |
| Handle discipline | The compiler refused a function that never released an `Iface` (`linear_not_consumed`) and one that released it twice (`use_after_move`). Both were test edits, since removed. |
| ARM64 Windows | `--target aarch64-pc-windows-msvc` linked an exe (machine `AA64`, 215,552 bytes). **It was not run**: this host is x64. |
| 32-bit x86 Windows | Refused: `unrecognized target 'i686-pc-windows-msvc'`. The supported list has no x86 Windows. |
| Authenticode | A copy signed with a throwaway self-signed certificate kept working and gave the same output. PowerShell reported `UnknownError`, the status for an untrusted root, not `HashMismatch`. The certificate was deleted. Trust with a real certificate is not tested. |
| Binary | x64 exe 224,768 bytes. It still imports `VCRUNTIME140.dll`, as in report 07. |

## Findings

1. **The service and layer design fits a port.** The command layer asks `Wmi.query`. `Wmi.Com` answers on Windows. `Wmi.Fake` answers in tests. The three tests exercise rendering, exact HRESULT carriage and padding without COM. This is the seam the Rust project already has with its `Management` trait.
2. **The `linear` handle gives compile-time release checking.** A leak and a double release both fail to compile. Rust gets the same through `Drop`. This is not a gain over Rust, but it removes the fear that hand-written COM in Blood means unchecked pointers.
3. **The CIM type, not the VARIANT type, decides the value.** WMI sends `uint32` as a signed 32-bit value and `uint64` as a string. The code must read the CIMTYPE that `Get` returns. A wrong choice gave wrong numbers until handled. The Rust project has the same rule in its converter.
4. **Compiler errors were specific.** Each one named a rule, a position and a fix. The model and COM files passed the checker on the first run. `main.blood` needed two fixes: a `?` on a call that cannot fail, and the argument indexing in finding 6.
5. **Property order is alphabetical.** `GetNames` returned names in alphabetical order, as classic WMIC does.
6. **Argument indexing:** `std.sys.Env.arg(0)` is the first user argument, not the program name. The docs I read do not say this.
7. **Relative `-o` path fails** (see report 07, finding 4). Every build here used an absolute path.
8. **Pointers are `u64`.** Every interface pointer, BSTR and SAFEARRAY is a bare `u64`. Only `Iface` is typed. A wrong slot number or a wrong signature corrupts memory without a compiler error. The slots were checked against the SDK header by hand.

## What this does not show

- Types not seen: `sint8`, `sint64`, `real32`, `real64`, `char16`, `uint8` arrays, object and reference values (skipped in the comparison), and `datetime` formatting (read as text, not compared).
- Methods with input parameters (`GetMethod`, `SpawnInstance`, `Put`), `ASSOC`, `SET`, `CREATE`, `DELETE`, and asynchronous calls.
- Remote nodes over DCOM, credentials, `/authority`, threads and apartments other than the default.
- `WHERE` translation, aliases, `/format`, output encodings, or any of the 2,278 Microsoft WMIC capture cases. This spike is the backend layer only, about the 2,346-line part of the Rust project that [[raw/sources/2026-12-26-blood-lang-wmic-research/05-wmic-project-analysis|report 05]] sized.
- ARM64 execution, a machine without the Visual C++ runtime, a real code-signing certificate, and Defender behavior on a new binary.

## Effect on the recommendation

Report 06 listed COM as a blocker. Report 07 lifted it for one query. This spike lifts it for the backend as the Rust project uses it: values, rows, arrays, methods and errors, with checked handle release. What remains between this and a replacement for wmic is unchanged: no x86 target, ARM64 untested at run time, a dynamic runtime dependency, the parser, alias, format and encoding layers, the experimental status of the platform, and the license question on wmic.

A fair next experiment is the Rust project's phase 1 and 2 on top of this layer: the parser and aliases against the 1,036 captures that need no WMI provider.
