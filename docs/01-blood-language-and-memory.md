# Blood: the language and memory model, judged for a WMIC port

Date: 2026-12-26. Blood snapshot: commit `4dec5f1` (dated 2026-12-26), release line `v0.0.23`. Paths are relative to the Blood repo unless they start with `wmicRS:`.

**Method.** Everything here comes from reading source and docs. No Blood compiler, build or test was run. "Verified in code" means I found the implementation or a test in the source that asserts the behaviour. It does not mean I saw it run.

## 1. Bottom line

- **The language can express this program.** It has enums, exhaustive `match`, structs, generics, traits, typed failures, a UTF-16 codec, raw pointers and C FFI.
- **It is very young.** The security policy says the ownership checker still accepts some unsafe programs (`.github/SECURITY.md:28`). Windows is experimental throughout `0.x` (`.github/SECURITY.md:33`). The releases page showed five releases, 0.0.19 to 0.0.23, between 22 and 25 December.
- **The hard part for WMIC is COM, not the language.** I found no COM, WMI or MSXML bindings in `std/` or `pkg/`. You would write them yourself. Blood's own Windows UI package does its COM work in C files (`pkg/ui/package.blood:51`, `pkg/ui/win/d3d12_win.c:153`).
- **The port is much smaller than 48k lines.** In wmicRS, 48k is 31k of source plus 17k of tests. The WinRM/NTLM/Kerberos backend (7.7k lines) is compiled only on non-Windows (`wmicRS: src/backend/mod.rs`, `#[cfg(not(windows))] pub mod wsman`). The macOS backend (7.1k) is macOS-only. A Windows-only port has about 15k lines of source in scope (my subtraction, not a measured build).

**My judgement for this slice:** do not port the production tool now. A bounded spike is reasonable (section 12).

## 2. What Blood says it is

Vendor claims, not verified:

- A native-compiling systems language with memory safety, no GC and no lifetime annotations (`README.md`; `releases/v0.0.19.md`).
- "A stupidly fast language for building anything" (`README.md`). I did not measure performance.
- Fast incremental checks on its own 3.6 million lines (`README.md`). Not measured.

Verified by reading: the compiler and `std` are written in Blood (`compiler/`, `std/`). Outside code maturity is unknown. The clone I read has a single commit, so I could not assess history, contributor count or churn from git.

## 3. Syntax tour

The snippets are taken or lightly condensed from repo material. I did not compile them.

### Files, namespaces, visibility

There are no imports. You write full dot paths (`std.sys.Fs.read_text`); a few prelude names such as `Vec`, `Option`, `Result` and `Map` resolve bare (`docs/guide/language.md:3`). Public names must be unique across packages (`skills/blood/references/language.md:57`). Today a bare item is public; `pub`/`priv` are recommended, and a private-by-default change is planned (`docs/guide/language.md:6`, `docs/guide/upgrading.md:61`).

### Structs, enums, match

From `skills/blood/examples/tour.blood:31-48`:

```blood
@derive(Copy)
pub enum Shape {
    Circle { r: u64 },
    Rect { w: u64, h: u64 },
    Empty,
}

pub fn area(s: Shape) -> u64 {
    match s {
        .Circle(r) => 3 * r * r,
        .Rect { w, h } => w * h,
        .Empty => 0,
    }
}
```

`match` must be exhaustive. There are no range or slice patterns, and `..` works only in braced patterns (`docs/guide/language.md:25`; `skills/blood/references/traps.md`, "Other omissions"). The missing slice patterns matter for a command parser.

### Loops

`for`, `while`, and a `loop` that carries typed state (`docs/guide/language.md:28-38`):

```blood
loop (i: u64 = 0, acc: u64 = 0) {
    if i > n { break acc }
    continue(i + 1, acc + i)
}
```

There is no guaranteed tail-call elimination (`skills/blood/references/traps.md:107`).

### Failures and effects

A signature states what it needs from the outside world and how it can fail (`docs/guide/language.md:44`):

```blood
fn write_line(path: str, line: str) needs { std.sys.Fs } fails { std.sys.IoError } {
    let fd = std.sys.Fs.open(path, std.sys.OpenHow.Truncate)?
    defer std.sys.Fs.close_quiet(move fd)
    std.sys.Fs.write_all(fd, line)?
}
```

(from `skills/blood/examples/defer.blood`)

### Services (dependency injection)

`service` declares an interface, `layer` implements it, `provide` wires it, and the compiler resolves calls at compile time (`README.md`; `skills/blood/references/language.md`, "Services"). This is the natural home for wmicRS's `Management`, `Transport`, `Confirmation` and `OutputSink` traits.

## 4. Type system

| Feature | What Blood has | Limits | Evidence |
|---|---|---|---|
| Integers, floats | `u8..u64`, `i8..i64`, `f32`, `f64` | No `usize`; no `as` | `docs/guide/language.md:16,41` |
| Structs | Field defaults, `..old` update | No inline self-reference; use `Vec`/`Box` | `docs/guide/language.md:18` |
| Enums | Payloads, exhaustive `match` | See patterns above | `docs/guide/language.md:20,25` |
| Refinement types | `type Percent = u64 where self <= 100` | Trap on violation; `Percent.check(n)` returns `Option` | `skills/blood/references/language.md:176-179`; `compiler/check/refine_tests.blood:125` |
| Contracts | `requires`, `ensures` | Runtime checks, not proofs | `.github/SECURITY.md:31`; `skills/blood/references/language.md:181` |
| Generics | On functions, types, impls, traits; arguments inferred | Plain `<T>` on fns excludes linear values | `docs/guide/language.md:41` |
| Traits | Traits, impls, default methods, `@derive` | No `dyn`, associated types or generic trait methods | `docs/guide/traps.md:41`; `compiler/check/dyn_trait_tests.blood:54` |
| Operators | `==`/ordering via `std.Eq`/`std.Ord` | No other operator overloading | `skills/blood/references/language.md:380-381` |
| Closures | Capturing closures passed straight to calls | Stored `fn` values cannot capture | `docs/guide/ownership.md:32`; `compiler/check/call_closure_infer_tests.blood:911` |
| Derives | `Copy, Eq, Ord, Hash, Show, Default, std.Json, cli.Command, abi.C` and others | Fixed set I saw; no user macros found | `skills/blood/references/language.md`, "Derives" |

Refinement types are narrower than the name may suggest. The checker proves the rule only for some cases (literals, or values guarded on the path, over an unsigned base); otherwise you write the trapping constructor or `check` (`skills/blood/references/language.md:176-179`).

## 5. Strings, bytes and Windows wide strings

This is the most encouraging area.

### Types

- `str` is owned UTF-8, 24 bytes, with up to 23 bytes stored inline (`docs/guide/ownership.md:36`).
- `view str` borrows; `[u8]` is a byte slice; `std.bytes.Bytes` is the growable buffer (`docs/guide/bytes.md:3`).
- `s[a..b]` traps (`utf8_boundary`) if it splits a character (`docs/guide/traps.md:21`).
- There is no `String`/`str` pair and no `OsString` (`docs/guide/traps.md:45`). `std.path.OsPath` covers paths.

### UTF-16

`std.utf16` provides:

| Function | Behaviour | Evidence |
|---|---|---|
| `utf8_to_utf16(s) -> Vec<u16>` | No NUL added | `std/utf16.blood:365` |
| `std.sys.utf8_to_utf16_nul(s)` | NUL-terminated for `*W` calls | `std/sys/pal/win/paths.blood:62` |
| `utf16_to_utf8_strict(units)` | Fails on a lone surrogate | `std/utf16.blood:654` |
| `utf16_to_utf8_lossy(units)` | Lone surrogate becomes U+FFFD | `std/utf16.blood:661` |
| `utf16_to_wtf8` / `wtf8_to_utf16` | Lossless round trip, including lone surrogates | `std/utf16.blood:702-755` |

So WMI's `BSTR` content can be carried without loss by holding it as `Vec<u16>` or as WTF-8 bytes. Converting it to `str` is either fallible or lossy.

One trap: `std.sys.utf16_slice_to_utf8` stops at the first NUL (`std/sys/pal/win/paths.blood:68-75`). A `BSTR` is length-prefixed and may contain NULs, so use `std.utf16.*` on an explicit slice.

### Command line and console

- On Windows, raw argument bytes are the WTF-8 of `GetCommandLineW()`, and lone surrogates survive (`std/rt/args.blood:8-9`; `std/os.blood:537`).
- wmicRS parses the **unsplit** command line (`wmicRS: src/platform/windows/entry.rs:9`). Blood's `args()` returns tokens. I found no public raw-command-line function, so you would declare `GetCommandLineW` yourself.
- Blood's standard output path handles Windows consoles with `WriteConsoleW` (`std/os/fd.blood:113`; `std/sys/pal/win/host.blood:280-298`). wmicRS's redirected-output encodings (`wmicRS: src/platform/windows/output.rs`) would still need to be reproduced by hand.
- Unicode helpers include full `lower`/`upper`, `eq_fold` and grapheme width (`std/text/case.blood:547,553`; `std/unicode.blood:178,369`). Whether these match Windows ordinal case-insensitive comparison is **not verified**. WMIC compatibility tests should check it.

## 6. Error handling

- A function declares `fails { E1, E2 }`; `fail .Variant { .. }` raises; `?` propagates; `??` supplies a default; `catch` handles (`docs/guide/effects.md`).
- A `catch` must cover every possible failure or end with a wildcard (`docs/guide/effects.md`).
- Several error types in one row need no wrapper enum. There is nothing like `From` conversion or `anyhow`; a catch-all arm over several types can only re-raise (`docs/guide/effects.md`, last bullet of the failures section).
- `try f()` turns a failure into a `Result`.
- **Traps are separate from failures.** Overflow, out-of-bounds, a broken contract or a bad UTF-8 slice ends the program (exit 101), and `defer` does not run (`docs/guide/traps.md:18`; `docs/guide/effects.md`, "defer and errdefer"). I found no equivalent of `catch_unwind`. For a CLI holding COM state, process exit releases it, but partial output can remain.

### Exit codes: a concrete gap

`main` returns `u8`, and `std.os.exit` takes `u8` (`std/os.blood:395`). wmicRS calls `ExitProcess` with a full 32-bit value on purpose, to expose the whole HRESULT (`wmicRS: src/platform/windows/entry.rs`, comment above the last line). A Blood port must declare `ExitProcess` through FFI and skip the normal return path. That is easy to do, but `std`'s exit-time handling would be bypassed; check that output is flushed.

## 7. Memory model

### The model in five rules

1. Every value has one owner. No GC and no hidden reference counts (`docs/blood-defaults.md`, "Memory").
2. A parameter is a read borrow unless marked `mut` or `move`, and you repeat the mark at the call: `f(mut x)` (`docs/guide/ownership.md:11-17`).
3. A **view** is a read-only borrow. You never write lifetimes; the checker infers which places a result may point into (`docs/features/ownership-spec.md:6-9`).
4. A loan ends at the holder's last use (rule 3).
5. A value is freed after its last use, not at the end of its block (`docs/guide/bytes.md:10`).

### What feels better than Rust (per the spec)

- A `mut` call conflicts only with the fields the callee actually changes (`docs/features/ownership-spec.md:55-60`; `docs/features/examples/ownership-spec/r5.blood`).
- A `mut` place may be left empty temporarily (rule 8).

The cost, stated by the spec: editing a function body can make a **caller** fail to check (`docs/features/ownership-spec.md:8-9`). In Rust the signature is the contract. On a 15k+ line program this makes some errors less local.

### Linear types instead of `Drop`

I found no user-defined `Drop` trait. Resources are `linear` types that the compiler forces you to consume (`linear_not_consumed`), usually with `defer` (`docs/guide/ownership.md:41-47`; `compiler/own/strict_tests.blood:414`).

wmicRS has many `Drop` guards (COM apartment, `VARIANT`, handles, privileges). In Blood each becomes a `linear struct` plus an explicit `defer release(move x)`. The compiler catches a forgotten release, which is good. But generics need `?Discard` to hold linear values, and collections need `push_linear`/`pop_linear`/`drain_with`. Expect friction.

### The FFI lifetime trap

Because values die after last use, a buffer whose address C still holds can be freed early. The documented fix is `defer keep(v)` (`docs/guide/ffi.md:13`). The checker does not track what C retains. This is the single most important rule for a COM port: every `BSTR`, `VARIANT` backing buffer and out-parameter needs review.

### Known gaps

| Gap | Status | Evidence |
|---|---|---|
| Checker "still accepts some unsafe programs" | Open, admitted by vendor | `.github/SECURITY.md:28` |
| `f(p, g(mut p))`: `f` may see the modified `p` | Listed as known issue in 0.0.19; I did not confirm whether it is fixed | `releases/v0.0.19.md:33` |
| "several memory-safety bugs" fixed | Fixed in 0.0.20 | `releases/v0.0.20.md:14` |
| Two soundness-type bugs (`#61`, `#276`) | Known in 0.0.20, reported fixed for 0.0.21 | `releases/v0.0.20.md:29-30` |
| Capturing closures cannot be stored | Designed, not built (rule 15) | `docs/features/ownership-spec.md:128-136` |
| Some `match move` cases still borrow | Documented quirk | `skills/blood/references/traps.md`, "match move" |

## 8. Integer overflow and traps

- `+ - *`, unary `-`, division by zero and oversized shifts trap in **both** debug and release builds (`skills/blood/references/language.md:438-442`; `compiler/llvm/crash_trace_tests.blood:442`). Rust wraps in release by default.
- `@overflow(wrap)` opts a function into wrapping.
- **Conversions never trap.** `to_u8()` and friends silently keep the low bits (`skills/blood/references/language.md:446-450`). This is Rust `as`, with no built-in `try_from` seen. Parsing WMIC numeric arguments needs explicit range checks.
- Parsing functions do fail properly: `std.num.parse_u64` can fail `Malformed` or `Overflow` (`skills/blood/SKILL.md`, std signatures).

## 9. What is missing compared with Rust

| Rust feature | Blood | Matters for wmicRS? |
|---|---|---|
| `dyn Trait` | None; use enum, generic, or service | Yes. wmicRS has dozens of `dyn` uses |
| Associated types, generic trait methods | None | Some |
| `macro_rules!`, proc macros | Not found; fixed derive set | Little (5 `macro_rules!`) |
| `async`/`await` | None; structured tasks instead (`docs/guide/concurrency.md`) | No. I found no `async fn` in wmicRS |
| `Drop` | None found; linear types | Yes |
| Stored capturing closures | None | Some |
| `as`, operator overloading | None | Minor |
| Iterator adapters | Partial; no `Map.iter()`/`Vec.iter()` (`docs/guide/traps.md:43`) | Code gets more verbose |
| `HashMap` with random seed | `std.Map` is unseeded; use `std.SecureMap` for untrusted keys (`docs/blood-defaults.md`, "Maps") | For remote-supplied property names, yes |
| `windows` crate | None found | **Critical** |
| crates.io | No central registry; Git tags (`docs/guide/packages.md`) | Small third-party pool |
| `serde_json` | `@derive(std.Json)` | Covered |

First-party packages are broad (regex, XML scanner, HTTP, TLS, SQLite and more, under `pkg/`). The XML package is a token scanner (`pkg/xml/README.md`), not a replacement for MSXML DOM and XSLT, which wmicRS uses for `/format` (`wmicRS: src/platform/windows/xslt.rs:56-117`).

### COM through FFI

It looks possible without C:

- `extern service` declares C functions (`docs/guide/ffi.md:9`).
- `@indirect` ops call a function address passed as the first argument (`compiler/check/foreign.blood:49-50`; used in `std/sys/darwin_tls_roots.blood:41-49` and `std/sys/pal/win/tls_roots.blood:237-257`). A vtable call can be built from this plus `std.ffi.Ptr.from_raw(..).read()` (`std/ffi/ptr.blood`, whose comment mentions a "COM vtable slot").
- It requires `std.Unsafe`, available to a local package that declares `ffi` (`.github/SECURITY.md:27`).

**Not verified:** passing `VARIANT` by value through `@indirect`, union layouts for `VARIANT`/`SAFEARRAY`, COM callbacks implemented in Blood, and apartment-threading behaviour with `PoolTasks`. These are the things a spike must prove. The alternative is a C shim, as `pkg/ui` does.

## 10. Stability and churn

- "no backward compatibility before 1.0" (`docs/guide/upgrading.md:3`; all five release notes).
- The repo's own contributor rule forbids deprecations and compatibility layers before 1.0 (`AGENTS.md:44`). Old APIs are deleted, not deprecated.
- Breaking changes appear in most releases: 0.0.20 raised the minimum checkout pin; 0.0.21 removed and renamed `std` and `pkg` APIs; 0.0.22 made cross-package `priv` reads an error; 0.0.23 raised the minimum pin again, moved caches, and moved the HTML builder (`releases/v0.0.20.md` to `v0.0.23.md`).
- `releases/migrations/to-0.0.24.blood` already holds 186 lines of renames for the next version.
- `blood rewrite --to` automates some migration, but it is Linux/macOS only; on Windows it exits 2 (`docs/guide/upgrading.md:46`). **A Windows developer cannot run automated migrations natively.**
- Windows installs do not support `blood toolchain install` or auto-download (`docs/guide/upgrading.md:14`).
- Windows CI built and ran a new program on 22 December; `pkg/ui`, the full test suites and the C ABI proofs had not been rerun since a store rewrite (`docs/windows-bootstrap.md:8-9`).

## 11. Learning curve and concept map

A Rust developer will find ownership familiar and can drop lifetimes. The new habits are: call-site `mut`/`move`, `needs`/`fails` rows, linear cleanup with `defer`, no imports, and fewer iterator tools. The diagnostics table is detailed (`skills/blood/references/errors.md`). I cannot measure ramp-up time. The toolchain is days old publicly, so expect little outside help.

| Rust | Blood | Note |
|---|---|---|
| `use a::b` | full path `a.b` | no imports |
| `String` / `&str` | `str` / `view str` | |
| `Vec<u8>` / `&[u8]` / `BytesMut` | `Vec<u8>` / `[u8]` / `std.bytes.Bytes` | |
| `OsString` (Windows) | `Vec<u16>` or WTF-8 bytes; `std.path.OsPath` | |
| `&T` / `&mut T` / `T` param | `x: T` / `mut x: T` / `move x: T` | |
| `&'a T` in a struct | `view T` field | origins inferred |
| `Box<T>`, `Arc<T>` | `Box<T>`, `std.sync.Shared<T>` (linear) | `Shared` must be released |
| `Rc<RefCell<T>>` | restructure | no equivalent for app code |
| `Arc<Mutex<T>>` | `Shared` with mutex | |
| `Result<T, E>` return | `-> T fails { E }` | `Result` also exists |
| `panic!` | trap | not catchable |
| `Option::unwrap_or` | `o ?? v` | |
| `if let` / `let else` | `if x is .Some(v)` / `let .Some(v) = x else` | |
| `impl Drop` | `linear struct` + `defer` | explicit |
| `trait` + generics | `trait` + generics | no associated types |
| `dyn Trait` | `service` + `layer`, or `enum` | |
| `x as u8` | `x.to_u8()` | truncates |
| `wrapping_add` / release wrap | `@overflow(wrap)` / trap by default | |
| `#[derive(..)]` | `@derive(..)` | fixed set |
| `#[cfg(windows)]` | `@target(os: "windows")` | |
| `extern "system"` | `extern service` | |
| `unsafe {}` | `needs { std.Unsafe }` | capability |
| `#[test]` | `test "name" { assert .. }` | |
| Cargo | `package.blood`, `blood pkg` | |

## 12. Implications for porting a 48k-line Rust CLI

### Scope

| Area in wmicRS | Lines (approx.) | Fit in Blood |
|---|---|---|
| Parser, alias, render, session | 10.7k | Good fit for the language. `dyn` seams and `Drop` need redesign |
| Windows backend and platform (COM, WMI, MSXML, console) | 2.8k | Hardest. Hand-written vtables or C shims |
| `wsman` (WinRM/NTLM/Kerberos) | 7.7k | Not built on Windows. Out of scope for a Windows port |
| macOS and Unix | 8.3k | Out of scope for a Windows port |
| Tests | 17.0k | Must be rewritten; many target `wsman` |

Counts are `wc -l` over `.rs` files. Shared backend files account for the rest of the source.

### Risks, highest first

1. **COM layer by hand.** No bindings or generator. A wrong vtable index or a buffer freed early is memory corruption the checker cannot see.
2. **Compiler soundness.** A vendor-admitted gap, in a compiler days into public release.
3. **Churn.** Breaking releases at a very fast pace, and migration tooling that does not run on Windows.
4. **Windows is second-class.** Experimental, with parts of CI not rerun.
5. **Fidelity.** Exit codes, raw command line, console encodings, case folding and XSLT output must be matched exactly.
6. **Redesign, not transliteration.** `dyn`, `Drop`, iterators and macros force structural change.

### What would actually be gained

For this program, little that I can show. Rust already provides memory safety, mature COM bindings and stable tooling. Blood's distinctive features (service injection for testing, checked overflow, lighter borrow annotations, fast incremental checks) are real designs, but none fixes a problem I know wmicRS to have. Speed claims are unmeasured, and a WMI tool is likely dominated by WMI itself (my inference).

### Suggested gate before any port

Build one spike on Windows and require all of these:

1. `CoInitializeEx`, `IWbemLocator::ConnectServer` and one `ExecQuery` through `@indirect`, with no C.
2. Read a `BSTR` and a `SAFEARRAY` property with non-ASCII and lone-surrogate content.
3. One MSXML XSLT transform, including a by-value `VARIANT` argument.
4. Exit with a full HRESULT and parse the raw command line.
5. Re-run it on the next Blood release and record what broke.

If 1 to 3 need C shims, the value of using Blood for this tool mostly disappears.

## 13. Confidence and evidence

"Code" = an implementation or asserting test was read. "Doc" = documentation only. Nothing was executed.

| # | Claim | Source (file:line) | Verified in code | Confidence |
|---|---|---|---|---|
| 1 | Ownership checker accepts some unsafe programs | `.github/SECURITY.md:28` | No (vendor admission) | High |
| 2 | Windows experimental in 0.x | `.github/SECURITY.md:33` | No | High |
| 3 | No `dyn` | `compiler/check/dyn_trait_tests.blood:54` | Yes | High |
| 4 | No associated types or generic trait methods | `docs/guide/traps.md:41` | No | Medium |
| 5 | Overflow traps by default | `compiler/llvm/crash_trace_tests.blood:442`; `skills/blood/references/language.md:438` | Yes (trap); Doc (release mode) | High |
| 6 | Integer conversions truncate | `skills/blood/references/language.md:446` | No | Medium-high |
| 7 | Refinement types trap; checker sometimes proves | `compiler/check/refine_tests.blood:125` | Yes | Medium-high |
| 8 | Capturing closures cannot be stored | `compiler/check/call_closure_infer_tests.blood:911`; `docs/features/ownership-spec.md:128` | Yes | High |
| 9 | Linear values must be consumed | `compiler/own/strict_tests.blood:414` | Yes | High |
| 10 | Live view blocks writes | `compiler/own/strict_tests.blood:246` | Yes | High |
| 11 | No user `Drop` | search of `std/`, `compiler/`, docs | Absence only | Medium |
| 12 | Values freed after last use | `docs/guide/bytes.md:10` | No | Medium |
| 13 | UTF-16 and WTF-8 codec | `std/utf16.blood:365,654,661,702-755` | Yes | High |
| 14 | Windows args preserve lone surrogates | `std/rt/args.blood:8` | Partly (read doc comment and helpers) | Medium |
| 15 | Console output uses `WriteConsoleW` | `std/sys/pal/win/host.blood:280`; `std/os/fd.blood:113` | Partly | Medium |
| 16 | Exit code limited to `u8` in `std` | `std/os.blood:395` | Yes | High |
| 17 | `@indirect` calls a raw function address | `compiler/check/foreign.blood:49`; `std/sys/darwin_tls_roots.blood:41` | Yes | High |
| 18 | COM vtable calls are practical from Blood | inferred from 17 | **No** | Low |
| 19 | No COM/WMI/MSXML bindings shipped | search of `std/`, `pkg/` | Absence only | Medium-high |
| 20 | `pkg/ui` uses C for Windows COM APIs | `pkg/ui/package.blood:51`; `pkg/ui/win/d3d12_win.c:153` | Yes | High |
| 21 | `blood rewrite` unavailable on Windows | `docs/guide/upgrading.md:46` | No | Medium-high |
| 22 | Breaking changes each release | `releases/v0.0.20.md` to `v0.0.23.md` | No (release notes) | High |
| 23 | Release dates 22 to 25 December | https://github.com/anomalyco/blood/releases (read 2026-12-26; page shows no year) | n/a | Medium |
| 24 | `wsman` is non-Windows only | `wmicRS: src/backend/mod.rs` | Yes | High |
| 25 | Incremental check speed, "stupidly fast" | `README.md` | No | Unverified |

### Not verified, stated plainly

- Whether any snippet or the compiler works on Windows 11.
- Compile speed, runtime speed, binary size, diagnostics quality.
- Current status of the `f(p, g(mut p))` issue and of the open issue tracker.
- Debugger support on Windows.
- Large parts of `std/` and `pkg/`, which I sampled by search and did not read in full.
