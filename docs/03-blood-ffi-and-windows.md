# Blood FFI and Windows support: can it host the `wmic` WMI backend?

Research slice 03. Blood repo at commit `4dec5f1` (2026-12-26). Paths are relative to the Blood repo unless prefixed `wmic/`. Nothing was built or run: "verified in code" below means I read it in the source, not that I saw it work.

## Verdict

| Question | Answer |
|---|---|
| Can Blood call WMI over COM? | **Very likely yes on x64.** The needed FFI pieces exist. No WMI or general COM call from Blood code exists in the repo, so it is unproven. |
| Port the Windows WMI backend to Blood (x64)? | **Conditional GO: run the spike in section 10 first.** |
| Drop-in replacement matching `wmic` releases (signed x64, x86, ARM64, static CRT)? | **NO-GO today.** There is no 32-bit x86 target, ARM64 is not tested in CI, and a static CRT cannot be selected from a package. |

The port would be hand-written COM plumbing on an experimental platform. It is possible, but it gives up what `windows-rs` provides for free. This slice finds no FFI or Windows reason to prefer Blood over Rust for this program.

## 1. Platform status

Vendor claims (`docs/windows-bootstrap.md`, `docs/targets.md`), not independently verified:

- `x86_64-pc-windows-msvc` is experimental in `0.x`. The compiler runs natively, with no MinGW or POSIX layer.
- On 22 December 2026 CI built the compiler on Windows until two stages matched, installed it, and built and tested a new program.
- Desktop UI, full test suites and C ABI proofs "Passed on an earlier compiler", and have not been re-run since the compiler's store was rewritten. This is the largest maturity risk.
- `aarch64-pc-windows-msvc` cross-compiles. One laptop run is reported (GitHub issue 3610, not fetched). Not run in CI.
- Release notes `releases/v0.0.21.md` to `v0.0.23.md` list a `blood-<ver>-windows-x86_64.zip` with a SHA-256. I did not download it.

In code:

- `.github/workflows/windows.yml` has `windows-2025` jobs and an ARM64 step that only emits objects and checks the COFF machine type `0xAA64` (line 737). I did not check CI run history.
- `TargetArch` is `Aarch64`, `X86_64`, `Wasm32` only (`compiler/codegen/target_profile.blood:209`). **There is no i686 Windows target.** `wmic` ships x86 packages (`wmic/README.md`, `wmic/.cargo/config.toml`).

### What a developer needs

Per `docs/windows-bootstrap.md`:

- 64-bit Windows 10 or 11.
- Clang 16 or newer plus `lld-link.exe`. Windows uses `clang.exe`, not an in-process LLVM.
- Visual Studio Build Tools with the C++ workload and a Windows SDK. ARM64 needs the extra ARM64 component.
- PowerShell 7 for packaging and ABI scripts.
- LF line endings and no symlinks, if building from a checkout.

Building the compiler from source needs a machine that already runs Blood (macOS, Linux or WSL2) to emit IR for Windows. Installing a release ZIP avoids that.

The CPU default on x86-64 is `x86-64-v3` (AVX2). A WMIC replacement must run on old and virtual machines, so build with `BLOOD_CPU=x86-64` (`docs/blood-defaults.md`).

### Install scripts (read, not run)

- `tools/install/install.ps1`: per-user install to `%LOCALAPPDATA%\Programs\Blood`. It downloads from GitHub Releases over HTTPS, checks SHA-256 against `SHA256SUMS.txt` before extracting, smoke-runs `blood.exe --version`, edits the user `PATH` in `HKCU\Environment` and broadcasts the change. `-NoPathUpdate` skips the `PATH` edit.
- `tools/install/package-windows.ps1`: builds the release ZIP (`bin/`, `std-store/`, licences, uninstaller) and updates `SHA256SUMS.txt`.
- `tools/install/uninstall.ps1`: removes installed files and the user `PATH` entry. Its header says it keeps `%LOCALAPPDATA%\blood` (caches, keys) by default (header and searches only).
- `tools/install/install.sh`: the POSIX equivalent, installing to `~/.blood`.
- `tools/verify/windows-abi/`: builds an EXE and a DLL, checks PE machine and imports, and runs a C caller.

The checksum comes from the same release as the archive, so it detects corruption, not a compromised release. I saw no Authenticode verification.

## 2. How foreign code is declared

Sources: `docs/guide/ffi.md`, `compiler/check/foreign.blood`, `std/ffi/*`.

### Packages and permissions

```
Package {
    name: "..."
    ffi: Ffi {
        symbols: ["CoCreateInstance", "Sys*", "@indirect"]   // "*" never matches "@indirect"
        windows: Link { libs: ["ole32", "oleaut32"] }
    }
}
```

`Link` fields: `c_sources`, `include_dirs`, `c_flags`, `libs`, `lib_dirs`, `frameworks`, `ld_flags`. External dependencies that use FFI need `allow_ffi: true`. Raw pointer operations need the `std.Unsafe` capability, which only a local package with `ffi` can provide (`std/ffi/ptr.blood`).

### Declarations

| Need | Blood form | Notes |
|---|---|---|
| Foreign function | `extern service S { fn op(a: u32) -> i32 = "Sym"; }` | Called as `S.op(..)` inside `provide { S }`. Per-OS gating with `@target(os: "windows")`. |
| Indirect call (function pointer) | `@indirect fn op(fp: u64, ...) -> R;` | First parameter must be `u64`. Variadic not allowed (`foreign.blood:187-189`). |
| Variadic | `...` after a fixed parameter | Only promoted types. Not needed here. |
| Out-parameter | `mut x: u64`, `mut s: S` | Crosses as a pointer. `T**` is `mut out: u64`. |
| Struct by pointer | `s: S` is `const S *`; `mut s: S` is `S *` | `S` must be flat `@repr(C)`. |
| Struct by value | `move s: S` | Win64 rule: 1, 2, 4, 8 bytes in a register, else by hidden pointer (`compiler/codegen/cabi.blood:893`). |
| Union | `@repr(C, union)` | |
| Array parameter | `[T]` is `(ptr, size_t)`; `@ptr x: [T]` is `T *` | Win32 APIs almost always need `@ptr`. Fixed arrays cannot be parameters, but can be struct fields. |
| Nullable pointer | `Option<Handle>` | Handle is `@repr(transparent) struct H { priv raw: u64 }`. |
| Typed pointer | `std.ffi.Ptr<T>`, `MutPtr<T>` | `from_raw`, `read`, `read_at`, `write`, `add` need `std.Unsafe`. Not allowed inside `mut @repr(C)` out-structs; use `u64` (`std/sys/pal/win/kernel.blood:117`). |
| C function pointer | `std.ffi.CFn<F>` | Obtained with `@c_symbol`, or `from_raw`. |
| Callback into Blood | `@c_fn("name")`, or a `fn` parameter with `std.ffi.Ctx` | |
| Export from Blood | `@export("f")` | `--emit cdylib` with `--emit-header`. |
| C string | `std.ffi.CStr`, `c"..."` | 8-bit only. |

**Calling convention.** There is no `stdcall` or other convention annotation that I found. On x64 and ARM64 Windows there is one C convention, so this does not matter. It would on x86, which does not exist here.

**Lifetime trap.** A Blood buffer is freed after its last use, even if C still holds its address (`docs/guide/ffi.md:13`). Use `defer keep(v)`.

**`fails { std.os.Errno }` is wrong for HRESULTs.** It reports `errno`. Take the `i32` and test `< 0` yourself. The Win32 layer in `std` uses `GetLastError`, never `_errno` (`std/sys/pal/win/kernel.blood:16`).

**Symbol conflicts (inferred risk).** `std` keeps one declaration per Win32 symbol to avoid "conflicting shard record" errors (`kernel.blood:132`). A user declaration of the same symbol (`WriteFile`, `GetCommandLineW`, `memcpy`) with a different shape may collide.

## 3. Calling COM from Blood

No compiler support for COM is needed. A COM call is: read the vtable pointer, read slot *n*, call it indirectly with `this` first.

Evidence the parts work:

- `std.ffi.Ptr.from_raw` documents "a COM vtable slot" as a use (`std/ffi/ptr.blood:49`).
- `pkg/jni` does exactly this double dereference plus `@indirect` for the JNI function table, with no C sources (`pkg/jni/jni.blood:252-300`). Its tests that I saw cover null and NUL rejection with fake pointers, not a real dispatch.
- `std` uses `@indirect` on Windows for `ntdll` and `crypt32` functions (`std/sys/pal/win/fs.blood:358`, `tls_roots.blood:237`).
- A compiler test asserts Blood lays out `VARIANT` as C does (24 bytes), checked with clang for four targets including `x86_64-pc-windows-msvc` (`compiler/llvm/repr_layout_tests.blood:202,288`). It is a test-local model, not a shipped type.

The repo has **no** `IUnknown`, `HRESULT` helper library, `BSTR`, `VARIANT`, `SAFEARRAY` or `IWbem*` bindings for Blood. A search for those names in `.blood` and `.md` files found only test helpers, ConPTY HRESULT mapping and C code in UI tests.

### Sketch (UNTESTED, never compiled)

Vtable slot numbers, signatures and GUIDs are from my knowledge of `wbemcli.h`, not from either repo. Check them against the SDK header.

```blood
namespace wmispike;

@derive(Copy) @repr(C)
struct Guid { d1: u32, d2: u16, d3: u16, d4: [u8; 8] }

@target(os: "windows")
extern service Com {
    fn co_initialize_ex(reserved: u64, model: u32) -> i32 = "CoInitializeEx";
    fn co_initialize_security(sd: u64, n: i32, svcs: u64, r1: u64, authn: u32, imp: u32,
                              list: u64, caps: u32, r3: u64) -> i32 = "CoInitializeSecurity";
    fn co_create_instance(clsid: Guid, outer: u64, ctx: u32, iid: Guid, mut out: u64) -> i32
        = "CoCreateInstance";
    fn co_set_proxy_blanket(p: u64, authn: u32, authz: u32, name: u64, level: u32, imp: u32,
                            auth: u64, caps: u32) -> i32 = "CoSetProxyBlanket";
    fn co_uninitialize() = "CoUninitialize";
    fn sys_alloc_string(@ptr s: [u16]) -> u64 = "SysAllocString";
    fn sys_free_string(b: u64) = "SysFreeString";
}

extern service Vt {
    // IUnknown::Release, slot 2
    @indirect fn release(fp: u64, this: u64) -> u32;
    // IWbemLocator::ConnectServer, slot 3
    @indirect fn connect_server(fp: u64, this: u64, ns: u64, user: u64, pw: u64, locale: u64,
                                flags: i32, authority: u64, ctx: u64, mut svc: u64) -> i32;
    // IWbemServices::ExecQuery, slot 20
    @indirect fn exec_query(fp: u64, this: u64, lang: u64, query: u64, flags: i32, ctx: u64,
                            mut rows: u64) -> i32;
    // IEnumWbemClassObject::Next, slot 4 (count = 1)
    @indirect fn next(fp: u64, this: u64, timeout: i32, count: u32, mut obj: u64,
                      mut got: u32) -> i32;
    // IWbemClassObject::Get, slot 4
    @indirect fn get(fp: u64, this: u64, @ptr name: [u16], flags: i32, mut val: Variant,
                     type_out: u64, flavor_out: u64) -> i32;
}

@derive(Copy) @repr(C)
struct Variant { vt: u16, r1: u16, r2: u16, r3: u16, data: u64, extra: u64 }   // 24 bytes

fn slot(obj: u64, n: u64) -> u64 needs { std.Unsafe } {
    let vtbl: u64 = std.ffi.Ptr.from_raw<u64>(obj).read()
    std.ffi.Ptr.from_raw<u64>(vtbl).read_at(n)
}

fn wide(s: str) -> Vec<u16> {
    let w = std.utf16.utf8_to_utf16(s)
    w.push(0u16)
    w
}

// Call shape, from inside main:
// provide { std.Unsafe } { provide { Com, Vt } {
//     let mut loc: u64 = 0
//     let hr = Com.co_create_instance(CLSID_WBEM_LOCATOR, 0u64, 1u32, IID_IWBEM_LOCATOR, mut loc)
//     ... test hr < 0i32 after every call ...
//     let ns = Com.sys_alloc_string(wide("ROOT\\CIMV2"))
//     let mut svc: u64 = 0
//     Vt.connect_server(slot(loc, 3u64), loc, ns, 0u64, 0u64, 0u64, 0i32, 0u64, 0u64, mut svc)
// } }
```

```
CLSID_WbemLocator {4590F811-1D3A-11D0-891F-00AA004B2E24}
IID_IWbemLocator  {DC12A687-737F-11CF-884D-00AA004B2E24}
```

Points to prove by compiling:

- Whether a bare `u64` is accepted everywhere a pointer or `BSTR` is meant. The ABI is the same on 64-bit.
- Whether `linear struct` wrappers can enforce `Release`. `docs/guide/ownership.md` says `linear` values are consumed once and `defer` unwinds in reverse, which fits COM.
- Whether 9 and 10 argument indirect calls lower correctly. The repo's ABI proof exercises 7.

### Alternative: a C shim through `c_sources`

A package can compile C with the build and call it through `extern service`. This is how the first-party Windows UI works: `pkg/ui/package.blood:52-55` compiles `win/*.c` with `-DCOBJMACROS`, and `pkg/ui/desktop/win/desktop_win.c:864` calls `CoCreateInstance`.

| | Pure Blood `@indirect` | C shim |
|---|---|---|
| Slot numbers | Hand-maintained; a mistake is memory corruption | Compiler and SDK headers get them right |
| `VARIANT`/`SAFEARRAY` | Hand-declared | Native |
| Code is in Blood | All of it | COM layer is C |
| Risk | Higher, unproven | Lower |

If most of the COM layer ends up in C, the "port to Blood" is largely a Blood front end over a C backend. Note that `docs/windows-bootstrap.md` says "no C shims" about the runtime; the UI package does use them.

The `c_flags` allowlist (`compiler/drive_core/workspace/manifest/parse.blood:557`) admits `-D`, `-I`, `-std=`, `-O`, `-W`, `-U` and a few others.

## 4. UTF-16

- `std.utf16.utf8_to_utf16(s) -> Vec<u16>` (`std/utf16.blood:365`); add the NUL yourself.
- `std.utf16.utf16_to_utf8_strict` and `utf16_to_utf8_lossy` (`std/utf16.blood:654-661`).
- `std.sys.utf8_to_utf16_nul` and `std.sys.utf16_slice_to_utf8` (`std/sys/pal/win/paths.blood:62,70`).
- Do not use `std.sys.to_win32_wide_path` for WQL or names; it rewrites path separators.
- Reading a `BSTR` means `SysStringLen` plus a `Ptr<u16>.read_at` loop.
- `WideText` in `wmic` keeps raw UTF-16. Blood `str` is UTF-8, so the port must carry `Vec<u16>` or use the WTF-8 rules in `std/rt/args.blood` to keep lone surrogates.

## 5. Linking, binary shape and signing

- System DLLs are linked by import library: `libs: ["ole32", "oleaut32"]`. `LoadLibraryExW`/`GetProcAddress` plus `@indirect` also works.
- Every Windows link adds `-fms-runtime-lib=dll`, `/NODEFAULTLIB:libcmt` and `-lvcruntime` (`compiler/drive_core/link_policy.blood:1508-1534`). `ld_flags` on Windows allows only `/SUBSYSTEM:WINDOWS` and `/DELAYLOAD:` besides `-L` and similar (`parse.blood:533`).
- **Consequence (inferred):** executables will probably import `VCRUNTIME140.dll`, which is not part of a clean Windows install. `wmic` builds with `+crt-static`. The repo's import check does not forbid `vcruntime`. The spike must dump the imports.
- **Exe size:** unknown. The proof script prints it (`run_proof_windows.ps1:218`) but I found no recorded number.
- **Embedded files:** `wmic` embeds JSON and XSL with `include_str!`. I found no equivalent in Blood. The likely workaround is a generator that writes them as `const` byte literals. **Unverified.**
- **PE resources:** Blood writes icon, version info and manifest itself (`compiler/drive_core/toolchain/win_res.blood`). Package fields cover icon, product, description, company and copyright.
- **The manifest is forced.** It sets `asInvoker` and `activeCodePage` UTF-8 (`win_res.blood:464-489`). The code can opt out if a `.res` or `/MANIFEST` flag is supplied, but the package allowlist blocks `/MANIFEST`. UTF-8 as the process code page may change `wmic`'s redirected-output bytes, which it converts through code pages. **Test this against the reference corpus.**
- **Signing:** output is a normal PE from `lld-link` with `/Brepro`, so `signtool` should work. **Unverified.** The repo has no Windows signing step that I found.
- **Exit code:** `std.os.exit` takes `u8` (`std/os.blood:395`). `wmic` returns a full HRESULT through `ExitProcess` (`wmic/src/platform/windows/entry.rs`). Declare `ExitProcess` yourself, after releasing resources.
- **Command line:** `wmic` parses raw `GetCommandLineW`. Blood's own declaration is internal to `std.rt`, so declare it again (see the symbol conflict risk).

## 6. The `pkg/abi`, `std/bind`, `pkg/objc`, `pkg/jni` packages

- `pkg/abi` goes from Blood types to C declarations and headers. It does **not** import C headers or Windows metadata.
- `std/bind` is **not** a binding generator. It is `bind.Pack`, a binary serialisation format (`compiler/bind_spec.blood`).
- `pkg/objc` is a hand-written Objective-C runtime binding for Apple. It is not relevant to Windows.
- `pkg/jni` is a hand-written vtable binding, and the best template for a COM package.

**There is no bindgen or `.winmd` consumer.** Every Win32 and COM declaration is written by hand.

## 7. `std.sys` on Windows

| Area | Windows support |
|---|---|
| Files, directories, locks, stat | `std/sys/pal/win/fs*` |
| Network, DNS, TLS roots | `std/sys/pal/win/net*`, `tls_roots.blood` |
| Processes and pipes | `std/sys/win_process/` |
| Console output | `WriteConsoleW` for consoles (`std/sys/pal/win/host/console_write.blood`) |
| Ctrl handlers, signals | `std/sys/pal/win/signals.blood` |
| File watching | `std/sys/pal/watch/windows.blood` |
| Threads, memory, traps | `std/rt/win32.blood` |
| Pseudo-terminal | `pkg/pty/win_conpty.blood` |
| Clipboard | Only inside the UI packages' C code; no console-level API |
| WMI, registry, COM | None |

`darwin_tls_roots.blood` is macOS only. `advise`, `caps` and `clotmon` in `std/sys` were not checked for Windows behaviour.

## 8. Compared with `windows-rs`

The Rust tool uses `windows` 0.62.2 with `Win32_System_Wmi`, `Win32_System_Com`, `Win32_System_Ole`, `Win32_Data_Xml_MsXml` and more (`wmic/Cargo.toml`). The `windows-rs` column is general knowledge of that crate.

| Capability | `windows-rs` | Blood |
|---|---|---|
| Declarations | Generated from Microsoft metadata | Hand-written |
| COM calls | Typed methods on interfaces | Slot number plus `@indirect` |
| `AddRef`/`Release` | Automatic on clone and drop | Manual; `linear`/`defer` can help |
| `BSTR`, `VARIANT` | Library types with cleanup | Hand-built |
| HRESULT | `Result<T>` | Check `i32` by hand |
| Implement COM interfaces | `#[implement]` | Build a `@repr(C)` table of `CFn` |
| Targets | x86, x64, ARM64 | x64; ARM64 cross-compile |
| Static CRT | `+crt-static` | Not selectable |

Scale: the Windows-specific code is about 1,900 lines in `wmic/src/backend/windows` and 900 in `wmic/src/platform/windows`. It uses, at least, `IWbemLocator`, `IWbemServices`, `IEnumWbemClassObject`, `IWbemClassObject`, `IWbemContext`, `IWbemQualifierSet`, `IWbemObjectTextSrc`, `IWbemStatusCodeText` and `IXMLDOMDocument2`, plus `SAFEARRAY` functions, call cancellation and console APIs. `IWbemObjectSink` appears only in an error string, so no COM implementation is needed.

MSXML is the awkward part: `IXMLDOMDocument2` derives from `IDispatch`, has a long vtable (easy to miscount), and `load` takes a `VARIANT` by value. That favours a C shim for the XSLT step.

## 9. Blockers and risks

**Blockers for full parity**

1. No 32-bit x86 target.
2. Static CRT cannot be selected from a package.
3. ARM64 Windows is cross-compile only and not run in CI.

**Risks for an x64 port**

4. Windows is experimental; several Windows suites have not been re-run since a major compiler change.
5. No WMI or COM bindings; wrong slot numbers or layouts fail as memory corruption at run time.
6. Forced UTF-8 manifest may break byte-exact output.
7. Possible duplicate-symbol clashes with `std` declarations.
8. COM apartments are per thread. `wmic` uses a thread in `query.rs` and cancels calls. Initialise COM on each thread that uses it; `PoolTasks` thread affinity is unverified.
9. No compile-time file embedding found.
10. `std.os.exit` is limited to `u8`.
11. No 32/64-bit choice and no `stdcall`, relevant only if x86 is ever added.
12. Pre-1.0 language with stated zero backward compatibility (`AGENTS.md`), so bindings may break between releases.
13. The toolchain depends on Visual Studio Build Tools and LLVM on every build machine.

## 10. Minimum spike

**Goal:** `spike.exe` prints the `Caption` of `Win32_OperatingSystem`. One package, pure Blood, x64.

1. Install a released Windows toolchain (needs your approval; not done here), Clang 16+ and VS Build Tools.
2. `blood new`, `blood test`, `blood build` a hello program. This settles toolchain health.
3. Add the `ffi` block and the sketch: `CoInitializeEx` (MTA = 0), `CoInitializeSecurity` (authn-svc count -1, authn level 0, impersonation 3), `CoCreateInstance`, `ConnectServer`, `CoSetProxyBlanket` (10, 0, null, 3, 3, null, 0), `ExecQuery` (flags `0x30`), `Next`, `Get`.
4. Read the returned `VT_BSTR`, convert to UTF-8, print, release everything.
5. Then: `blood build -o spike.exe`; dump imports (`llvm-objdump -p`); record size; sign with a test certificate and verify; redirect output to a file and compare bytes with the Rust tool.

| Result | Meaning |
|---|---|
| Caption prints, no crash over repeated runs | COM is feasible; GO for x64 |
| Fails in the checker on `@indirect` or out-parameters | Retry with a C shim |
| Crashes with correct slots and layouts | Compiler ABI bug; NO-GO until fixed |
| `VCRUNTIME140.dll` imported | Parity needs a compiler change or a redistributable |

A second small step, for parity: call `IXMLDOMDocument2::load`/`transformNode` with one embedded XSL file and compare bytes.

## 11. Confidence and evidence

"Yes" means read in source. Nothing was executed.

| # | Claim | Source | Verified in code | Confidence |
|---|---|---|---|---|
| 1 | Windows x64 is experimental | `docs/windows-bootstrap.md:3` | Vendor statement | High |
| 2 | CI bootstrapped on Windows 22 Dec 2026 | `docs/windows-bootstrap.md:8` | No (workflow exists; run history not checked) | Medium |
| 3 | No x86 target | `compiler/codegen/target_profile.blood:209` | Yes | High |
| 4 | ARM64 CI only checks object emission | `.github/workflows/windows.yml:737` | Yes (that step) | High |
| 5 | `@indirect` calls a `u64` function pointer | `compiler/check/foreign.blood:187` | Yes | High |
| 6 | Raw vtable reads possible | `std/ffi/ptr.blood:49`; `pkg/jni/jni.blood:285` | Yes | High |
| 7 | Out-parameters via `mut` | `std/sys/pal/win/kernel.blood`; `docs/guide/ffi.md:12` | Yes | High |
| 8 | Win64 struct passing rule | `compiler/codegen/cabi.blood:893` | Yes | High |
| 9 | `VARIANT` layout matches clang | `compiler/llvm/repr_layout_tests.blood:202` | Yes (test read, not run) | Medium |
| 10 | Public UTF-16 conversion | `std/utf16.blood:365` | Yes | High |
| 11 | C sources can use COM | `pkg/ui/package.blood:52`; `desktop_win.c:864` | Yes | High |
| 12 | COM from pure Blood works end to end | none | **No** | Unknown |
| 13 | Dynamic CRT forced | `compiler/drive_core/link_policy.blood:1531` | Yes | High |
| 14 | Exe needs `VCRUNTIME140.dll` | inferred from 13 | No | Medium |
| 15 | UTF-8 manifest embedded by default | `compiler/drive_core/toolchain/win_res.blood:483` | Yes | High |
| 16 | Manifest changes `wmic` output bytes | inferred | No | Low |
| 17 | Output is signable | general PE knowledge | No | Medium |
| 18 | `std.os.exit` takes `u8` | `std/os.blood:395` | Yes | High |
| 19 | No binding generator for Windows | searches; `std/bind`, `pkg/abi` | Yes (absence by search) | Medium |
| 20 | No compile-time file embedding | search | Absence by search only | Low to medium |

## Not verified

- Anything requiring execution: compile success of the sketch, exe size, imports, signing, output bytes, speed.
- GitHub CI results and issue 3610.
- Whether the latest release ZIP installs on your machine.
- WMI vtable indices and GUIDs against the SDK header.
- Full contents of the long install and workflow scripts; I read headers and searched them.
