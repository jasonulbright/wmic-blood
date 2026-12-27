# 05. wmic-compat: porting-oriented anatomy

Subject: `adamgell/wmic` ("wmic-compat"), a Rust replacement for Windows WMIC, at commit `133fe11`. Paths are relative to that repository. Analysed 2026-12-26.

**How this was measured.** Static reading plus `wc`, `grep` and small read-only counting scripts. Nothing was built or run, so pass rates quoted from the repo are the authors' claims, not ours. Some files were skimmed (macOS providers, WinRM, parts of `session/execute.rs`, `render/help.rs`).

## 1. Summary

- **Size:** 48,184 lines of Rust: 28,166 product code in `src/`, 2,857 inline test code in `src/`, 17,006 in `tests/`, 155 in `examples/`.
- **Portable core:** about 11,500 lines (parser, aliases, session, renderers). Platform and backends: about 16,600.
- **Best asset for a port:** captured Microsoft WMIC output, 2,278 cases with 2,957 `.bin` stream files. At least 1,036 cases are shown by the existing tests to need no WMI provider at all (§6).
- **Recommended first slice:** parser, aliases, help and settings, then renderers on a fake backend. No COM, no network.
- **Resolve before porting:**
  1. **No license.** No `LICENSE` file is tracked and `Cargo.toml` has no `license` field (`publish = false`). Ask the author before making a translation.
  2. **Microsoft-derived content.** `assets/aliases.json` is exported from Windows alias metadata (`tools/reference/export-aliases.ps1`), and help text and captures reproduce Microsoft output.
  3. **Defender.** An unsigned build was quarantined as `Trojan:Win32/Bearfoos.A!ml`, and scripted XSL as `Behavior:Win32/WmiFormatXslScripting.C`; both are unresolved (`docs/release-notes.md`, `docs/compatibility.md`).

## 2. Architecture

```
command line (UTF-16)
  -> parse::parse_command                  -> ParsedCommand
  -> alias::AliasStore::resolve            -> ResolvedRequest
  -> session::Session (settings, repeat, nodes, confirm, trace, output routing)
  -> backend::Management::execute          -> ManagementResult (CimValue / Record)
  -> render: command XML -> built-in or XSL transform -> RenderedOutput (UTF-16)
  -> OutputSink (console / pipe / file / clipboard)
```

The seams already exist as traits: `Management` and `Confirmation` (`src/backend/mod.rs`), `OutputSink` and `RepeatScheduler` (`src/session/execute.rs`), `InputSource` (`src/session/interactive.rs`), `RoleLoader` (`src/alias/mod.rs`). `Management::execute` is the only required method of the backend trait.

Every `GET`, `LIST` and `ASSOC` gets a `FormatSpec` (`session/presentation.rs::prepare`), so normal output goes through command XML (`render/xml.rs`) and then a transform:

| Platform | Built-in formats | User XSL |
|---|---|---|
| Windows | MSXML6 running embedded JScript (`assets/formats/renderers.js`) | MSXML6 |
| Non-Windows | Pure Rust renderers (`src/render/native/`) | libxslt on macOS; refused elsewhere |

**Port `render/native/`, not the JScript path.** `tests/formats_msxml_parity.rs` (12 tests, run in Windows CI) compares the Rust renderers with MSXML6. A port can use pure renderers on Windows too and keep MSXML only for user stylesheets, if at all. `render/{table,value,csv}.rs` are mostly the path for calls without a format context; `value::display_value` is still shared.

## 3. Module table

Lines are non-test product lines. "Test" is inline `#[cfg(test)]` code. "Pure" means portable logic.

### 3.1 Portable core

| Path | Lines (+test) | Responsibility | Dependencies | Nature |
|---|---:|---|---|---|
| `src/model/` | 468 (+11) | `WideText` (UTF-16), `CimValue`, `Record`, schema, errors, command types | serde; `CompareStringW`, `CompareStringOrdinal` on Windows | Pure, except the two comparators |
| `src/parse/` | 966 | UTF-16 lexer (272), command grammar (365), CALL arguments (126), `/FORMAT` (103), switches (86) | none | Pure |
| `src/alias/` | 1,217 (+200) | Alias store and resolution (559), in-memory WQL predicates (465), virtual `root\cli` (193) | serde_json, embedded assets | Pure |
| `src/backend/` contract (`mod`, `request`, `wql`, `convert`, `methods`, `write`) | 864 | Backend traits, request type, WQL assembly, CIM value conversion, method and property binding | serde | Pure |
| `src/session/` | 3,948 (+343) | See below | serde; some `cfg(windows)` calls | Mostly pure |
| `src/render/` (top level) | 2,534 | Help (726), dispatch (459), command XML (313), MOF (214), format pipeline (147), others | Windows: `platform::windows::{xslt,encoding}` | Pure apart from transform and code pages |
| `src/render/native/` | 1,518 | Mini DOM (646), markup/HTML (277), CIM values, XML view, table/CSV/list, rawxml | none | Pure |

`src/session/` by file: `execute.rs` 1,315 (orchestration; `execute_once` spans about 585 lines and is the densest unit to translate), `output.rs` 526 (`/OUTPUT`, `/APPEND`, `/RECORD`), `settings.rs` 362, `presentation.rs` 281, `repeat.rs` 122, `nodes.rs` 81, `interactive.rs` 68, `mod.rs` 18, and `trace.rs` + `trace_errors.rs` + `trace_query.rs` = 1,175 (imitates Microsoft's internal `/TRACE` log, including C++ source names and line numbers). **Defer trace emulation.**

Windows code leaks into the core in `model/wide.rs`, `render/{pipeline,encoding}.rs` and `session/{execute,nodes,output,presentation}.rs`. A port should route each through a service or platform trait.

### 3.2 Platform shell

| Path | Lines (+test) | Responsibility | OS / crate dependencies | Nature |
|---|---:|---|---|---|
| `src/backend/windows/` | 1,667 (+212) | WMI connect, query, assoc, methods, writes, schema, alias loading, ICMP ping, privileges, external verbs | `windows` crate: COM, WMI, OLE, Variant, IpHelper, Threading | FFI-bound |
| `src/platform/windows/` | 679 (+231) | Entry (`GetCommandLineW`, `ExitProcess`), console, output, code pages, MSXML host | Console, FileSystem, DataExchange, MSXML | FFI-bound |
| `src/backend/macos/` (root) | 1,453 | Class registry, query, selection, methods, writes over local providers | serde_json | Mostly pure |
| `src/backend/macos/providers/` | 2,230 (+419) | Builds Win32_* records | plist, libc | Mapping logic, mostly testable |
| `src/backend/macos/sys/` | 2,803 (+226) | sysctl, Mach, libproc, IOKit, CoreFoundation, SystemConfiguration, `launchctl` | libc, core-foundation, io-kit-sys | FFI-bound |
| `src/backend/wsman/` (root) | 3,688 (+761) | WS-Management client, SOAP, parsing, faults, paths, management, record | roxmltree, hmac | **Pure protocol logic** (compiled only on non-Windows) |
| `src/backend/wsman/transport/` | 2,903 (+374) | HTTP/1.1, framing, NTLMv2 (624), Kerberos (296), GSS (612), TLS (243) | md4, md-5, hmac, rc4, ring, rustls, GSS.framework | Protocol plus crypto and FFI |
| `src/backend/dispatch.rs` | 142 | Local versus remote routing (macOS) | none | Pure |
| `src/platform/unix/` | 560 (+80) | argv to Windows command line, signals, termios, output | libc | FFI plus pure quoting |
| `src/platform/macos/` | 497 | Entry, clipboard, libxml2/libxslt host | xml2, xslt | FFI-bound |
| `src/main.rs`, `lib.rs`, `platform/mod.rs` | 29 | Entry and module wiring | | |

Totals: core 11,525 (`model` 468, `parse` 966, `alias` 1,217, contract 864, `session` 3,948, `render` 4,052, `lib` 10). Windows adapter 2,346. macOS backend 6,486. WinRM 6,591. Unix/macOS shell 1,218. Sum: 28,166.

"Portable" here means by design, not by line-level proof. The WinRM stack is portable logic too, which would make about 18,000 lines OS-independent in principle, but it is a remote protocol client and not part of a minimal WMIC.

## 4. Dependencies and OS APIs

`Cargo.toml`: edition 2024, `rust-version = "1.98.1"`, `publish = false`, no `[features]` section, no `build.rs`. `Cargo.lock` lists 104 packages. `.cargo/config.toml` links the CRT statically for the three MSVC targets.

| Crate | Scope | Used for | Blood-side replacement (from a skim of the cloned Blood repo; verify) |
|---|---|---|---|
| `serde` (derive), `serde_json` | all | Alias, help, schema and translation JSON; model derives | `@derive` JSON exists |
| `windows` 0.62.2 (19 Win32 feature groups) | Windows | COM, WMI, MSXML, console, files, ICMP | Hand-written `extern service` and vtables |
| `libc` | unix | Signals, termios, spawn, sysctl, Mach | Partly in `std.sys` / `std.os`; rest hand-written |
| `md4`, `md-5`, `hmac`, `rc4` | non-Windows | NTLMv2 and message sealing | `std/crypto` has `md5` and HMAC-SHA; no MD4, RC4 or HMAC-MD5 found |
| `ring` | non-Windows | Certificate digest for channel binding | `std/crypto/sha*` |
| `rustls`, `rustls-platform-verifier` | non-Windows | HTTPS | `pkg/tls`, which Blood's README calls unaudited |
| `roxmltree` | non-Windows | Parsing SOAP replies | `pkg/xml` is a token scanner; a tree must be built on it |
| `core-foundation`, `io-kit-sys`, `plist` | macOS | Hardware and software inventory | FFI bindings and a plist reader to write |

Native libraries linked by hand: SystemConfiguration and GSS frameworks, `xml2`, `xslt`; `kernel32` and a runtime `LoadLibraryExW("msvcrt.dll")` for legacy `wcstoul` number parsing (`session/repeat.rs`).

**Windows API surface** (names found by grep):

| Area | Symbols |
|---|---|
| COM core | `CoInitializeEx`, `CoUninitialize`, `CoInitializeSecurity`, `CoCreateInstance(Ex)`, `CoSetProxyBlanket`, `CoQueryProxyBlanket`, `CoEnableCallCancellation`, `CoDisableCallCancellation`, `CoCancelCall` |
| WMI | `IWbemLocator`, `IWbemServices`, `IEnumWbemClassObject`, `IWbemClassObject`, `IWbemQualifierSet`, `IWbemContext`, `IWbemObjectSink`, `IWbemObjectTextSrc`, `IWbemStatusCodeText` |
| Automation | `VARIANT`, `BSTR`, `VariantClear`, `SafeArray{CreateVector,GetDim,GetLBound,GetUBound,GetElement,PutElement}` |
| MSXML6 | `FreeThreadedDOMDocument60`, `IXMLDOMDocument2`, `XSLTemplate60`, `IXSLTemplate`, `IXSLProcessor`, `AllowXsltScript` |
| Text | `CompareStringW`, `CompareStringOrdinal`, `WideCharToMultiByte`, `MultiByteToWideChar`, `GetACP`, `GetOEMCP` |
| Console, I/O, process | `GetStdHandle`, `GetConsoleMode`, `WriteConsoleW`, `ReadConsoleW`, `ReadConsoleInputW`, `SetConsoleCtrlHandler`, `WriteFile`, `ReadFile`, `GetFileType`, `CreateProcessW`, `GetCommandLineW`, `ExitProcess`, clipboard functions |
| Security, network | `OpenProcessToken`, `AdjustTokenPrivileges`, `IcmpCreateFile`, `IcmpSendEcho`, `Icmp6CreateFile`, `Icmp6SendEcho2` |

**GSS:** `gss_acquire_cred`, `gss_aapl_initial_cred`, `gss_init_sec_context`, `gss_wrap`, `gss_unwrap`, `gss_import_name`, `gss_display_status` and release functions, plus channel bindings. No SSPI: Windows uses DCOM.

**`unsafe`:** 313 occurrences of the word in `src/`, 91 of them in `backend/windows` and `platform/windows`. Others: `backend/macos/sys` 105, `platform/unix` 48, `platform/macos` 30, `wsman/transport` 20. `parse`, `alias`, `render` and `backend` contract files have none. `windows::` paths appear on 16 lines outside the Windows adapter directories.

## 5. Data and assets

| Asset | Size (bytes) | Content | Loaded by |
|---|---:|---|---|
| `assets/aliases.json` | 1,738,569 | 81 aliases, **426 views**, 152 verbs, 233 verb parameters, 3,444 view properties, 45 `PWhere` templates | `include_str!` in `alias/mod.rs` (`AliasStore::stock`, called by `Session::new`, so parsed at each start) and `alias/virtual_role.rs` |
| `assets/macos-schema.json` | 190,935 | 30 Win32 class schemas | `include_str!`, parsed once (`backend/macos/schema.rs`) |
| `assets/help-en-US.json` | 17,289 | en-US help message catalogue | `include_str!`, parsed once (`render/help.rs`) |
| `assets/formats/renderers.js` | 11,013 (180 lines) | JScript renderers for MSXML | `include_str!` spliced into a generated stylesheet (`render/builtin.rs`) |
| `assets/formats/rawxml.xsl` | 609 | Raw XML stylesheet | `include_str!` |
| `assets/alias-order.json` | 1,286 | Provider enumeration order | `virtual_role.rs` |
| `assets/translations.json` | 102 | `NoComma`, `BasicXml` tables | `session/presentation.rs` |

Alias namespaces: 76 `ROOT\CIMV2`, 4 `ROOT\CIMV2\TerminalServices`, 1 `ROOT\cli`. On Windows, live `root\cli` metadata is preferred and the bundle is the fallback for the default role (`backend/windows/aliases.rs`).

**Port note:** I found no documented `include_str!` equivalent in Blood (searched `docs/`, `std/core.blood`, `compiler/comptime`). Check this early; the fallback is to generate `.blood` constant tables from the JSON.

## 6. Test corpus

### 6.1 Inventory

2,278 committed oracle cases = 2,253 (the README figure) plus 25 later `trace` cases. Each suite has `tests/fixtures/<suite>-cases.json` (inputs) and `<suite>-reference/` (`capture.json` plus stdout and stderr `.bin` files). The fixtures are 3,052 files, 7.8 MB.

| Suite | Cases | Suite | Cases |
|---|---:|---|---:|
| compatibility | 742 | method | 13 |
| help | 344 | connection | 13 |
| switch-values | 286 | fallback | 11 |
| write-help | 243 | more-help | 10 |
| rea-25 | 237 | switch-help | 9 |
| method-arguments | 106 | class-verb-help | 8 |
| path-method | 62 | alias | 4 |
| interactive | 46 | node-file, type | 2 + 2 |
| format | 42 | | |
| schema | 31 | | |
| trace | 25 | | |
| reference | 23 | | |
| syntax | 19 | **Total** | **2,278** |

Also: 603 `#[test]` functions in `tests/`, 119 inline in `src/` (722, many platform-gated); the docs report 52 reference and 11 release Python tests.

### 6.2 How reference capture works

1. `tools/reference/capture.ps1` checks the executable's SHA-256 and, in `reference` mode, a valid Microsoft Windows signature.
2. A C# helper launches it with `CreateProcessW` and the exact UTF-16 command line, with separate stdout and stderr pipes and optional stdin bytes. It records the full DWORD exit status.
3. Only `read_only` cases are accepted, and password arguments are rejected.
4. The profile is recorded: executable hash and version, computer, identity, culture, ANSI/OEM code pages, directory. The committed reference is WMIC 10.0.26100.1 ARM64, computer `DESKTOP-N4H9E7R`, `SYSTEM`, `C:\`, en-US, 1252/437.
5. `tools/reference/run_corpus.py` stages a candidate on a Parallels VM (`parallels.py`), captures both, and compares. Exit codes: 0 match, 1 differences, 2 invalid evidence.
6. `compare.py` compares id, argument bytes, state, exit status, stdout and stderr. The only normalisations are the XML or HTML `STARTTIME` value, and only where the case declares them.

### 6.3 What can be reused against any implementation

`compare.py` does not care what produced the candidate capture. `capture.ps1 -Role candidate` runs any hashed `.exe`, with no Parallels needed. A Blood port therefore needs only a small local runner that replaces `parallels.py`.

| Tier | Cases | Needs | Evidence |
|---|---:|---|---|
| A. Provider-free, byte-exact | **1,036**: help 344, write-help 243, switch-values 286, rea-25 controller 99, method-arguments controller 64 | Parser, aliases, help, settings, diagnostics | `tests/help.rs` renders help from bundled aliases; `switch_values_reference.rs`, `rea_reference.rs`, `method_arguments.rs` use a backend that panics if called |
| B. Needs a schema or fake provider | part of the remaining 1,242: schema, method, path-method, class help | Canned `ClassSchema` and objects | Existing tests show the fake-backend pattern |
| C. Needs real WMI on the capture machine | most `compatibility`, `format`, `reference`, `connection` | Windows with matching data | Computer names, OS values and versions are machine-specific |

Rules for reusing tier A as black-box tests:
- Pass the recorded argument string as the raw command-line tail (Rust tests use `raw_arg`), not as a re-quoted argv.
- Set `COMPUTERNAME` to `profile.computer`; the Rust tool reads it from the environment (`platform/windows/entry.rs`), so a port should too.
- Launch with `CREATE_NO_WINDOW` so pipes use the OEM code page (comment in `tests/path_method_reference.rs`).
- Compare `CR CR LF` line endings exactly. The macOS build emits LF and UTF-8, so these byte comparisons apply as-is only to a Windows-profile output; on Linux or macOS compare at library level.
- On a machine with its own `root\cli`, help that reads live metadata could differ from the capture. The existing proof is at library level with bundled metadata.

The library tests prove tier A in-process. Only part of it has been run through the real executable by the authors: CI runs 99 `rea-25` controls, 286 switch values, 106 method-argument and 62 path-method cases against the CLI.

For tier C on another machine, recapture with `capture.ps1`. That needs a working original `WMIC.exe`, which Microsoft has deprecated (the captured help says so).

**Renderer vectors.** Captured `rawxml` envelopes are direct unit inputs: feed the XML to the port's renderer and compare with the captured table, CSV or list output. `tests/formats_portable.rs` (587 lines, 28 tests) already does this.

### 6.4 Rust test files (port as specifications)

| Files | Lines | Tests | Coverage | Reuse |
|---|---:|---:|---|---|
| `parser`, `parser_matrix`, `rea_cli_grammar` | 734 | 45 | Grammar | Translate; good first tests |
| `aliases`, `namespace_role`, `schema`, `writes`, `methods` | 1,680 | 68 | Resolution, roles, binding | Translate with fake backend |
| `help`, `rendering`, `formats`, `formats_portable`, `rea_formats` | 1,848 | 82 | Help and output goldens | Translate; golden files unchanged |
| `session`, `interactive`, `output`, `repeat_values`, `connections`, `backend_contract`, `conformance`, `trace` | 2,338 | 88 | Controller behaviour | Translate |
| `switch_values_reference`, `rea_reference`, `method_arguments`, `path_method_reference` | 574 | 7 | Captured oracles | Black-box capable |
| `formats_msxml_parity` | 541 | 12 | Rust vs MSXML6 | Windows only |
| `wsman_protocol`, `wsman_transport`, `remote_fidelity` | 5,376 | 165 | Remote protocol | With WinRM phase |
| `macos_*`, `platform_unix` | 3,890 | 136 | macOS and Unix | With macOS phase |

`tools/windows/*.ps1` holds controlled write, script, console and file-output harnesses (121 cases per architecture, per `docs/testing.md`). They compare with the original by running both, so they are reusable with a different candidate binary, on a test machine only.

## 7. Hard versus easy

| Item | Difficulty | Why |
|---|---|---|
| WMIC command-line grammar | **Medium-high** (small but intricate) | Works on UTF-16 units, permits unpaired surrogates, has `/node` scanning rules taken from native disassembly, quote and backslash parity, credential redaction |
| UTF-16 and locale comparison | **Medium-high** | `CompareStringW` flags `0x20001` (case and width insensitive) and ordinal comparison; the non-Windows fallback is an approximation. Blood has `std.utf16`, but its `str` is UTF-8, so keep `Vec<u16>` throughout |
| Legacy number parsing | Medium | `msvcrt` `wcstoul`, signed wrapping, legacy Unicode digit classes (`fixtures/legacy-wtol.json`). Blood has no `as` casts, so wrapping must be explicit |
| Lexer structure, alias lookup, WQL assembly | **Easy** | Pure functions with tests |
| Alias predicates | Easy | Self-contained tokenizer and recursive expression tree (`Box`, `Vec`) |
| Table, CSV, list, MOF, HTML renderers | **Easy to medium** | Pure Rust already; quirks are row and column limits (2,049 and 129), double-width characters, unquoted CSV commas |
| Help | Easy to medium | 726 lines, fully checked by goldens |
| Session controller | Medium | Large state machine; one very long function; exit codes are exact DWORDs |
| Output destinations and encodings | Medium | OEM code page on pipes, UTF-16LE with BOM to disk, UTF-8 records, GB18030 case |
| MSXML user stylesheets | **Hard** | COM automation and script-enabled XSL; MSXML-specific behaviour. Consider not porting it |
| COM, `VARIANT`, `SAFEARRAY` | **Hard** | Manual vtables, ownership of `BSTR` and arrays, apartment rules, per-interface proxy security (a real bug is recorded in `native-runtime-notes.md`), cancellation |
| NTLMv2, Kerberos, TLS channel binding | **Hard and security-sensitive** | New crypto primitives and hand-written protocol; live authenticated acceptance is limited in the source too |
| macOS inventory | Hard by volume | About 6,500 lines, mostly FFI; values have no reference oracle |
| `/TRACE` | Low value | Imitates internal C++ log lines |

## 8. Where Blood would help or hurt

Based on `README.md`, `docs/guide/{ffi,testing,language}.md`, `docs/windows-bootstrap.md` and `std/` in the cloned Blood repo. No Blood code was compiled.

**Likely help**
- **Services for backends.** `Management`, console, clock, file system and environment map onto services. A fake WMI provider in tests is `provide`, and a function's signature shows whether it can reach WMI. Alias help and `CONTEXT` could be shown by type to have no management access, which Rust checks here with a backend that panics. One difference: Blood resolves service calls at compile time, so `Dispatcher`'s runtime local/remote routing stays an ordinary branch.
- **Property tests with shrinking** (`verify.property`, tape tests) suit the parser: never traps on arbitrary UTF-16, never leaks a password into diagnostics, unquote and quote round trips, `quote_argument` yields one token. The Rust tree has no such dependency in `Cargo.toml`.
- **`linear` types** could force `VARIANT`, `BSTR`, `SAFEARRAY` and interface releases.
- **Capability grants** make the FFI surface explicit.

**Limited value**
- **Refinement types for CIM values:** fixed-width integers already cover the ranges. Possible uses are code sets (CIM type codes, code pages). Refinements **trap** on violation, while WMIC must return a specific error and exit code, so use `.check` returning `Option`, never a trapping constraint on user input.
- **Memory safety** gains little over Rust for the pure core, and Blood's README lists known ownership-checker gaps.

**Likely hurt**
- Early pre-alpha with no backward compatibility before 1.0.
- Windows support is "experimental"; the full test suites "passed on an earlier compiler" and were not rerun since a store rewrite. ARM64 is not run in CI. wmic-compat ships ARM64, x64 and x86; Blood documents no 32-bit x86 Windows target.
- No COM, WMI, MSXML or SSPI library found. `std.ffi.CFn.from_raw` and `@repr(C)` suggest COM vtables are possible, through `std.Unsafe` and hand-written declarations.
- Translation of 1:1 Rust idioms (`?` across error types, trait objects, closures that capture and are stored) needs redesign: the guide says stored closures cannot capture.

## 9. Phased port plan

Rust line counts are the source to be translated. As a **planning assumption with no measured basis**, expect Blood output of roughly 1.0 to 1.3 times that. No schedule is given.

| Phase | Scope | Rust source lines | Exit criterion |
|---|---|---:|---|
| 0. Spikes and harness | Local capture runner reusing `capture.ps1` and `compare.py`; spikes for embedding a 1.7 MB asset, raw command line via `GetCommandLineW`, DWORD exit status, one COM call to `IWbemLocator` | new, a few hundred | Each spike builds on the target OS |
| 1. Language core | `model`, `parse`, `alias` | 2,651 | Parser and alias tests translated; property tests clean |
| 2. Controller and help | `session` without trace, backend contract, help, diagnostics, output encoding | 4,483 | **Tier A: 1,036 cases byte-exact** |
| 3. Renderers on fake backend | Command XML, native renderers, pipeline, MOF, method/operation/association output | 3,206 | Portable format goldens pass; `rawxml` vectors pass |
| 4. First real backend | See options below | 2,346 to 6,733 | Live read-only queries |
| 5. Remaining backends | The other options | remainder | Per-backend acceptance |
| 6. Optional | `/TRACE`, user XSL, writes and methods acceptance | 1,175 for trace | Trace goldens |

Phases 1 to 3 are 10,340 lines. Adding trace gives the 11,525-line core (plus 10 in `lib.rs`).

| Backend option | Lines | For | Against |
|---|---:|---|---|
| Windows COM (`backend/windows` + `platform/windows`) | 2,346 | **Smallest**; only option with a real oracle; DCOM authentication is Windows's job | Blood on Windows is experimental; FFI-heavy |
| WinRM (`wsman`) | 6,591, plus 142 dispatch | Portable protocol; strong fixtures; works from macOS and Linux | New crypto, XML tree, TLS; security risk |
| macOS native (`backend/macos` + unix/macos shell) | 6,486 + 1,218 | Blood's best-supported platform family | No data oracle; large FFI surface |

**Ordering advice.** The assignment suggested macOS or WinRM first and Windows COM last. That order fits Blood's maturity. But if the goal is a Windows `wmic.exe`, Windows COM is less code and the only verifiable backend, so it should come first once the Phase 0 spike shows it is feasible. Delaying it would hide the largest risk until the end.

## 10. Minimal first slice

**Goal:** `wmic os get Caption,Version /format:csv` and `wmic os get /?` from a Blood executable, using canned data.

1. `model`: `WideText` as `Vec<u16>`; `CimValue`, `Record`, `ResolvedRequest`.
2. `parse`: lexer, command, switches, `/FORMAT`. Defer CALL argument typing.
3. `alias`: load stock aliases, resolve `GET` and `LIST`.
4. Help: covers 587 `help` and `write-help` cases early.
5. Controller: a reduced `execute_once` with settings and `CONTEXT` (286 switch-value cases); no repeat, multi-node, record or trace.
6. A `Management` service with a fake provider returning records from fixtures.
7. Renderers: `render/xml.rs`, then `native/{dom,cim,text,write}.rs` (table, CSV, list, rawxml).

**Seams to keep from day one**

| Service | Operations | Rust origin |
|---|---|---|
| `Management` | `execute`, `load_aliases`, `load_translation`, `reachable`, `launch_external` | `backend/mod.rs` |
| `Text` | case/width comparison, code-page encoding | `model/wide.rs`, `render/encoding.rs` |
| `Console` | write stream, read line or secret, key pressed, cancelled, clipboard | `OutputSink`, `InputSource`, `RepeatScheduler` |
| `Transform` | external stylesheet | `render/pipeline.rs` |
| Clock and environment | timestamps, computer and user names | `session/presentation.rs` |

**Keep unchanged:** `assets/*.json`, `tests/fixtures/**`, `compare.py`, `capture.ps1` (subject to the licence question).

**Decision points after the slice**
- If tier A is not reachable byte-for-byte, stop: the language or approach is costing more than it returns.
- If the COM spike fails, a Blood port can only be a macOS, Linux or WinRM tool, not a Windows WMIC replacement.

## 11. Open questions

- Licence and permission from the author.
- Whether Blood can embed large assets.
- Whether Blood's Windows target handles COM apartment threading alongside its own runtime.
- What benefit the port is meant to deliver: the Rust project already has no GC, a static binary and service-like trait seams. This report shows that a port is structurally possible, not that it is worthwhile.
