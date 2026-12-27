# 07. COM spike result: Blood can call WMI on Windows x64

Date: 2026-12-26. This report holds measurements from a real run. Reports 01 to 06 hold static analysis only. The source of both spike programs is in `07-spike-source/`.

## Result

**Pass.** A pure-Blood program, with no C file, called WMI through COM and printed the caption of the operating system. It printed `Microsoft Windows 11 Pro`. `Get-CimInstance Win32_OperatingSystem` printed the same text on the same machine.

This answers the question in [[raw/sources/2026-12-26-blood-lang-wmic-research/03-blood-ffi-and-windows|report 03]] for x64: Blood can reach WMI with `extern service` calls and `@indirect` vtable calls. Report 03 listed this as likely but unproven.

## Setup

| Item | Value |
|---|---|
| Blood | release `v0.0.23`, `blood-0.0.23-windows-x86_64.zip`, SHA-256 matched the published `SHA256SUMS.txt` (`5db3eb5c...a2869dc`) |
| Install method | zip unpacked into a scratch folder. The installer script was not run. PATH, registry and user settings were not changed. |
| Host | Windows 11 Pro x64, Visual Studio 2026 Community (MSVC 14.52, Windows SDK 10.0.26100), Intel Core Ultra 7 265K |
| Linker environment | `vcvars64.bat` loaded in the shell process. Clang and `lld-link` came from the Visual Studio LLVM component. |

## What was built

1. `hello`: the template from `blood new`. `blood test` passed (1 of 1). `blood run` printed the greeting.
2. `wmispike` (`07-spike-source/wmispike/main.blood`, 95 lines): `CoInitializeEx`, `CoInitializeSecurity`, `CoCreateInstance` for `WbemLocator`, `ConnectServer`, `CoSetProxyBlanket`, `ExecQuery` (`SELECT Caption FROM Win32_OperatingSystem`), `Next`, `Get`, then a read of the `BSTR` from a 24-byte `VARIANT`.
3. `exitspike` (`07-spike-source/exitspike/main.blood`): prints non-ASCII text, then calls `ExitProcess(0x80041010)`.

The first draft of `wmispike` passed `blood check` after two syntax fixes. It built and printed the correct caption on its first run. I checked the GUIDs against `WbemCli.h`. I checked the vtable slots by compiling a C program against the SDK header (`offsetof` on the vtable structs):

| Method | Slot |
|---|---|
| `IUnknown::Release` | 2 |
| `IWbemLocator::ConnectServer` | 3 |
| `IWbemServices::ExecQuery` | 20 |
| `IEnumWbemClassObject::Next` | 4 |
| `IWbemClassObject::Get` | 4 |
| `sizeof(VARIANT)` | 24 |

All values match the sketch in report 03.

## Measurements

| Check | Result |
|---|---|
| `wmispike.exe` size | 134,144 bytes |
| Machine type | x64, console subsystem, ASLR, high-entropy ASLR, NX |
| DLL imports | `ole32`, `OLEAUT32`, `KERNEL32`, `api-ms-win-core-synch`, UCRT `api-ms-win-crt-*` (runtime, environment, heap, stdio, string, math, locale), **`VCRUNTIME140.dll`** |
| Stdout bytes when redirected | `4D 69 63 ... 50 72 6F 0A`: UTF-8, LF line end, no BOM |
| Non-ASCII output (`é 日本 🙂`) | `C3 A9 20 E6 97 A5 E6 9C AC 20 F0 9F 99 82 0A`: correct UTF-8 |
| Exit status through `ExitProcess(0x80041010)` | `cmd` and `Process.ExitCode` both read `0x80041010`. The 32-bit status is intact. |
| Authenticode | `NotSigned`. Signing was not tested. |
| Mean time of 10 runs of the exe | 23.8 ms. Mean time of 10 `Get-CimInstance` calls in the same PowerShell session: 122.9 ms. Different mechanisms; read this as a rough sanity check, not a benchmark. |

## Findings

1. **COM from pure Blood works on x64.** No C shim was needed for one query.
2. **The 32-bit exit status works through FFI.** `std.os.exit` takes a `u8` ([[raw/sources/2026-12-26-blood-lang-wmic-research/02-blood-effects-concurrency-testing|report 02]]), so a wmic-style tool must call `ExitProcess` itself. The spike shows that works.
3. **The exe depends on `VCRUNTIME140.dll`.** Wmic ships with a statically linked runtime. A Blood build needs the Visual C++ runtime on the target, or a way to link the runtime statically. Report 03 said a static CRT cannot be selected from a package. This import list agrees. Not tested: a machine without the runtime.
4. **A relative `-o` path fails.** `blood build hello.main -o hello.exe` stopped with `native link failed ... errno 2`. The same command with an absolute path worked. The error text did not name the cause.
5. **A plain shell is not enough.** Without the Visual Studio environment, the linker cannot find `msvcrt.lib` and `vcruntime.lib`. The error message names the fix.
6. **Output is UTF-8 with LF.** Microsoft `wmic.exe` has its own measured encodings and CRLF output. A port needs its own output layer to match, as the Rust project has.
7. **Cannot compare with Microsoft `wmic.exe` here.** This Windows 11 install has no `wmic.exe`. A byte comparison against it was not possible.

## What this does not show

- Only one scalar string property was read. `VARIANT` arrays, `SAFEARRAY`, 64-bit integers stored as strings, embedded objects, method calls (`ExecMethod`), and error objects are not tested.
- Reference counting was not done. The program never called `Release`, and it ends at once.
- The 10-argument indirect call (`ConnectServer`) worked. Calls with more arguments are not tested.
- x86 Windows has no target in `docs/targets.md`. ARM64 Windows was not built. A machine without the VC++ runtime was not tested. Signing was not tested. Nothing ran in a loop or under load.
- The spike used raw `u64` for every pointer. That is easy to write and easy to get wrong. A real port needs typed wrappers, and Blood's `linear` types may help there. That is untested.

## Effect on the recommendation

The COM blocker in [[raw/sources/2026-12-26-blood-lang-wmic-research/06-alternatives-and-recommendation|report 06]] is lifted for x64: Blood reaches WMI. The other blockers stand: no x86 target, no tested ARM64 Windows run, a dynamic runtime dependency, an experimental platform, the missing XSLT and NTLM pieces for the non-Windows backend, and the licensing question on wmic. A port of the Windows x64 WMI backend is now a feasible experiment. A replacement for the shipping wmic is still not supported by the evidence.
