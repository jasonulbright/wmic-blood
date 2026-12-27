# Blood: standard library, packages, tooling, ecosystem and maturity

Slice 04 of the evaluation "should `adamgell/wmic` be ported to Blood?". Date: 2026-12-26.

Method: read-only inspection of the cloned `blood` repo (branch `dev`, HEAD `4dec5f1`, 2026-12-26) and the cloned `wmic` repo. Nothing was built, run, installed or downloaded. "Verified" below means "seen in the source or docs files", not "observed working". Paths are relative to the Blood repo unless prefixed `wmic:`.

---

## 1. Bottom line

- **The library breadth is unusually large for a pre-1.0 language.** HTTP, TLS 1.3, XML scanning, CSV, HTML, UTF-16, base64, terminal, FFI and test tooling are all in one repo.
- **The pieces wmic depends on most are the ones that are thin or absent:** XSLT/XPath, an XML tree, MD4, HMAC-MD5, RC4, Kerberos/GSS/SSPI, TLS 1.2, a TLS channel-binding accessor, COM/WMI bindings, and a 32-bit x86 Windows target.
- **Maturity is the main risk.** The project calls itself early pre-alpha with no backward compatibility before 1.0 (`README.md:20`), its crypto and TLS are unaudited (`.github/SECURITY.md:4`), and it does not take outside pull requests (`README.md:240`).
- **A port is feasible only with heavy FFI, and feasibility is clearly better on macOS than on Windows.**

---

## 2. Matrix: what wmic needs vs. what Blood has

Ratings: **Ready** = usable as is. **Partial** = a real base exists with gaps that matter. **Missing** = nothing in Blood, but a system library could be bound through FFI. **DIY** = you write it in Blood (expected for app logic).

| wmic needs | Blood has | Where | Rating | Gaps |
|---|---|---|---|---|
| Hand-written lexer/parser | Language basics, `std.parse` | `std/parse.blood` | **DIY** | wmic has its own parser too. WMIC `/switch:value` grammar does not fit `std.cli` derive. |
| Parser on UTF-16 code units | `std.utf16`, lossless with WTF-8 | `std/utf16.blood:365` | **Ready** | wmic's lexer works on `u16` units (`wmic:src/parse/lex.rs`); this maps well. |
| WQL generation | Strings | n/a | **DIY** | Plain string building. |
| XML parsing | Incremental token scanner, pure Blood | `pkg/xml/README.md` | **Partial** | No tree, no tag matching, no namespace resolution, no DTD (`pkg/xml/README.md:94`). wmic uses `roxmltree` on non-Windows. |
| XSLT / XPath | Nothing | repo-wide grep | **Missing** | Bind libxml2/libxslt (as wmic does on macOS) or MSXML6 via C on Windows. |
| CSV output | RFC 4180 reader/writer | `pkg/csv/` | **DIY** | wmic's CSV deliberately leaves commas unquoted (`wmic:README.md`, "Behavior"). A standard CSV writer gives wrong bytes. |
| HTML output | HTML builder and escapers | `pkg/html/` | **Partial** | wmic's HTML comes from XSL transforms, so this package is mostly irrelevant. |
| MOF output | Nothing | n/a | **DIY** | wmic has about 214 Rust lines (`wmic:src/render/mof.rs`). |
| HTTP/1.1 client | Client, reactor with pooling, byte-level connection types | `pkg/http/README.md` | **Partial** | NTLM and Negotiate authenticate a *connection*. `ClientFetch` never reuses one (`pkg/http/README.md:62`); the pooled reactor's docs do not promise connection pinning. Expect to drive your own socket. |
| WS-Management SOAP | Nothing (XML escape helpers only) | `pkg/xml` | **DIY** | wmic's `backend/wsman` is 7,726 Rust lines including transport. |
| TLS over HTTPS | Pure-Blood TLS **1.3 only** | `pkg/tls/README.md:31` | **Partial** | No TLS 1.2, no client certificates, no OCSP/CRL; unaudited. wmic offers 1.2 and 1.3 (`wmic:docs/macos.md:152`). |
| Platform trust store + extra PEM | `TrustStore.system()`, `from_pem` | `pkg/tls/trust.blood:127,294`; `std/sys/pal/win/tls_roots.blood:4`; `std/sys/darwin_tls_roots.blood` | **Partial** | Loads roots and validates in Blood. It is not the OS policy engine (wmic on macOS uses Security framework evaluation). |
| TLS channel binding (`tls-server-end-point`) | `PeerInfo` has no certificate or hash | `pkg/tls/types.blood:986` | **Missing** | wmic binds NTLM and Kerberos logons to the server certificate (`wmic:docs/macos.md:151,201`). Needs a change inside `pkg/tls`, so a fork or vendored copy. |
| MD5 | Yes | `std/crypto/md5.blood:126` | **Ready** | Unaudited. |
| HMAC-MD5 | HMAC for SHA-1/256/384/512 only | `std/crypto/hmac.blood` | **DIY** | About 80 lines. |
| MD4 (NT hash) | No | repo grep | **DIY** | About 120 lines. |
| RC4 (NTLM sealing) | No | repo grep | **DIY** | About 50 lines. |
| NTLMv2 messages | No | repo grep for `ntlm` | **DIY** | wmic: 624 Rust lines. |
| Kerberos / GSS / SPNEGO | No | repo grep for `kerberos`, `gssapi`, `spnego` | **Missing** | Bind `GSS.framework` (macOS) or SSPI (Windows). FFI supports frameworks (`docs/guide/ffi.md:5`). |
| AES-GCM, SHA-2, HMAC-SHA | Yes | `std/crypto/` | **Ready** (unaudited) | Not central to NTLM. Kerberos sealing is done by GSS. |
| Base64 | Yes | `std/enc/base64.blood` | **Ready** | |
| UTF-8 / UTF-16 | Yes | `std/utf16.blood` | **Ready** | UTF-16LE byte output is a trivial extra step. |
| Windows OEM/console code pages | No general converter (Windows-1252 decode only) | `std/text.blood:1431` | **Missing** | Call `WideCharToMultiByte` through FFI, as `pkg/pty` already does. |
| CLI argument handling | `std.cli` derive; raw argv | `std/cli/lib.blood` | **DIY** | Use raw arguments plus the ported parser. Windows raw command-line quoting fidelity was not verified. |
| Interactive prompt | `Stdio.read_in`; console modes | `std/sys/host.blood:172` | **Partial** | Line assembly is yours. No line-editing library was found for this use. |
| Password without echo | `std.sys.Tty.prompt_no_echo` | `std/sys/host.blood:1026` | **Ready** | wmic reads `/password` from stdin when absent. |
| Clipboard | `pkg/ui` hosts only (not examined) | n/a | **DIY** | Small FFI shim. |
| WMI COM (Windows backend) | No WMI/COM bindings; C shims and raw function pointers | `std/ffi/cfn.blood`; `pkg/ui/desktop/package.blood:24` | **Missing** | Blood's own Windows UI code goes through C sources. Plan on a C shim. |
| macOS system interfaces | Objective-C interop, frameworks linking | `pkg/objc/` | **Partial** | CoreFoundation, IOKit and SystemConfiguration bindings are yours (wmic's macOS backend: 7,131 lines). |
| Windows x64 target | Experimental | `docs/targets.md:17`; `docs/windows-bootstrap.md:3` | **Partial** | See section 4. |
| Windows ARM64 target | Cross-compile only | `docs/targets.md:18` | **Partial** | ABI checks only. |
| Windows x86 (32-bit) target | Not listed | `docs/targets.md` | **Missing** | wmic ships a signed x86 package. FFI cannot fix this. |
| Cargo-style packaging | `package.blood`, `package.lock`, git tags | `docs/guide/packages.md` | **Partial** | No central registry (`docs/guide/packages.md:64`). |
| CI release signing | Reusable `setup-blood` action; no app signing support | `docs/releasing.md` | **DIY** | wmic's Azure-OIDC Authenticode job (`wmic:.github/workflows/release.yml`) is language-neutral and can be kept. |
| Test harness | `test` blocks, property tests, service substitution | `docs/guide/`, `pkg/verify/` | **Ready** | A strength: fake network and file system in tests. |

---

## 3. What would have to be written

Estimates are judgment calls from the Rust line counts, not measurements. wmic `src/` is **31,023 lines** of Rust (tests are a further large body).

### 3a. New code that exists only because Blood lacks a dependency

| Item | Est. lines | Note |
|---|---|---|
| MD4, HMAC-MD5, RC4 | 250-400 | Plus test vectors. |
| XML tree over `pkg/xml` | 400-800 | Replaces `roxmltree`. |
| libxml2/libxslt bindings (macOS) | 200-500 | wmic's Rust version is 428 lines. |
| MSXML6 C shim (Windows) | 400-700 | wmic's Rust version is 427 lines. |
| WMI COM C shim + Blood wrappers | 1,500-3,000 | wmic `backend/windows` is 1,879 Rust lines on the `windows` crate. |
| GSS bindings / shim | 300-600 | |
| SSPI shim (only if Windows gets remote WinRM) | 300-600 | Windows wmic uses DCOM, so normally not needed. |
| Code-page, clipboard, console shims | 150-400 | |
| Channel-binding patch to forked `pkg/tls` | 30-150 | Small, but creates a fork to maintain. |
| TLS 1.2 | 3,000-6,000 if written in Blood; 500-1,200 if bound to a native TLS library | Needed for HTTPS to older WinRM listeners. |

**Subtotal without TLS 1.2: about 3,200-7,100 lines.** With a native TLS binding instead of `pkg/tls`, add about 500-1,200 and drop the channel-binding patch.

### 3b. Straight translation

| wmic area | Rust lines | Blood estimate |
|---|---|---|
| `parse` | 966 | 900-1,300 |
| `session` | 4,291 | 4,000-5,500 |
| `render` | 4,052 | 4,000-5,500 |
| `backend/wsman` (incl. 3,277 transport) | 7,726 | 7,500-10,000 |
| `backend/macos` | 7,131 | 7,500-10,000 |
| `alias`, `model`, `platform`, other backend | remainder | about 6,000-9,000 |

**Whole port: roughly 33,000-48,000 lines of Blood**, excluding tests and embedded data.

---

## 4. Tooling quality

| Tool | State | Evidence |
|---|---|---|
| Compiler workflow | **Good on paper.** Incremental `check`, affected-test selection, `map`/`show` code query, profiler, benchmarks, fuzz and replay. Speed figures are vendor claims. | `docs/compiler-workflow.md`, `docs/guide/perf.md`, `README.md` |
| LSP | **Partial.** Diagnostics, hover, go to definition, symbols, folding. No completion, rename or find references. Only Neovim setup is documented. | `editors/README.md:12` |
| Formatter | **None.** The CLI answers that formatting is not implemented. | `compiler/drive/cli_parse.blood:1461` |
| Linter | **Present** (`blood lint`, `--fix`, `--dead`). Quality not tested. | `compiler/lint/`, `compiler/drive/cli_parse.blood:93` |
| Debugger | **Partial.** DWARF breakpoints through CodeLLDB; does not work on Windows. | `editors/textmate/README.md:103` |
| Editors | TextMate/VS Code, Zed, Neovim, Sublime, Tree-sitter. VS Code extension is packaged from a checkout. | `editors/README.md` |
| Package manager | Git-based with `package.lock`, capability grants, FFI allow-lists, toolchain pinning. No registry, no version-range resolution seen. Toolchain downloads do not work on Windows. | `docs/guide/packages.md:27,64` and "Compiler version" |
| Docs | **Strong.** Guide set, long package READMEs, security policy that lists its own gaps. Much is dense and written for coding agents. | `docs/guide/`, `pkg/*/README.md`, `skills/` |

The package capability model (packages declare file, network and process access, checked at compile time) is a real benefit. The security policy states it is not a sandbox once FFI is allowed (`.github/SECURITY.md`), and a wmic port would allow FFI.

### Windows specifically
- Experimental throughout 0.x. CI on 22 December 2026 (vendor statement) built the compiler to a byte-identical fixed point. Full test suites and C ABI proofs were run only on an earlier compiler (`docs/windows-bootstrap.md`).
- No debugger source lines, no automatic toolchain download.
- Building needs Clang 16+, `lld-link`, Visual Studio Build Tools and a Windows SDK.
- Default CPU is `x86-64-v3` (needs AVX2). A WMIC replacement must run on old hardware, so build with `BLOOD_CPU=x86-64`.

---

## 5. Real-world code as evidence of quality

Source line counts, excluding and including `*_tests.blood`:

| App | Source | Tests | What it shows |
|---|---|---|---|
| `apps/bgrep` | 29,991 | 24,211 | A ripgrep-compatible search tool with Homebrew/AUR distribution. |
| `apps/bjq` | 35,223 | 9,865 | A jq 1.8.2-targeting processor that documents its differences. |
| `apps/bfd` | 9,533 | 7,233 | An `fd`-compatible finder. |

These show that byte-exact compatibility clones of this size have been written in Blood, which is close in kind to wmic. Limits: they are written by the language's own team, I did not run them, and they are file/text tools. None exercises COM, XSLT, authentication or SOAP.

Selected package sizes (non-test lines): `http` 75,753; `regex` 30,362; `grammar` 22,127; `terminal` 15,508; `tls` 14,468; `tui` 12,654; `html` 12,534; `toml` 9,769; `xml` 3,178; `csv` 4,694. Size is not maturity: `html`, `yaml`, `jsonrpc` are marked *early* in `pkg/README.md`.

`pkg/yaml`, `regex`, `toml`, `config`, `jsonrpc`, `grammar`, `syntax`, `walk`, `watch`, `diff`, `sql`, `tui` and `pty` exist and look substantial, but a wmic port needs essentially none of them (`terminal`/`pty` only marginally).

---

## 6. Project health and ecosystem risk

| Signal | Finding |
|---|---|
| Scale | 6,263 `.blood` files, about 4.36 million lines (compiler, std, packages, apps, tests). 2,548 `*_tests.blood` files; about 40,000 lines beginning with `test` (grep count, not executed). |
| License | MIT, "Copyright (c) 2026 Anomaly" (`LICENSE:3`). Also `THIRD-PARTY-NOTICES.md`. |
| History | **Cannot be assessed from this clone.** It is shallow with one commit. The head commit is PR/issue #7765, which suggests high activity (inference). |
| Releases | Notes for v0.0.19 to v0.0.23 in `releases/`. v0.0.23 lists many breaking changes. |
| Stability | No backward compatibility before 1.0. `std` and packages are versioned with the compiler. |
| Contributions | Outside pull requests are **not accepted**; issues are welcome (`README.md:240`, `.github/PULL_REQUEST_TEMPLATE.md:1`). |
| Ownership | `CODEOWNERS` names two people for `.github/`. The one visible commit is by a third person. Bus factor is unknown; the project is controlled by one organisation. |
| Security | Private advisory reporting; only latest release and `dev` get fixes. Ownership checker "still accepts some unsafe programs" (`.github/SECURITY.md:28`). |
| CI | 16 workflows including constant-time checks, Wycheproof, x509-limbo, Windows bootstrap, release. Good discipline; not run or checked for green status here. |
| Binary signing | macOS releases use ad-hoc signing (`codesign --sign -`, `compiler-release.yml:1223`). I saw no Authenticode or notarization step in the three release workflows I searched. |
| Third-party ecosystem | No registry, so no discoverable third-party libraries. Assume you get only what is in this repo or what you bind through C. |

**Main risks for a port**
1. Every compiler upgrade may need source changes; `std` moves with it.
2. A bug in `pkg/tls` or `pkg/http` can only be reported upstream, or fixed in your own fork.
3. Unaudited TLS and crypto would carry Windows administrator credentials. wmic today uses `rustls` and `ring`.
4. Windows, wmic's primary platform, is Blood's least mature desktop target.
5. Endpoint protection: wmic already saw a Defender detection on an unsigned build (`wmic:README.md`). A new toolchain's binaries may face the same; this is speculation.

---

## 7. Implications for porting

1. **Do not replace wmic with a Blood port for production use.** On this slice's evidence there is no capability wmic would gain that offsets losing x86, TLS 1.2, mature crypto and Windows debugging.
2. **If porting as an experiment, start with the portable core:** lexer/parser, WQL generation and built-in renderers (CSV, table, value, MOF), with fake backends in tests. This needs no FFI and exercises Blood's strengths.
3. **Second stage, macOS only:** local providers plus libxslt binding.
4. **Remote WinRM last,** using native TLS, GSS and OS crypto through FFI rather than `pkg/tls` and hand-written NTLM where possible. That weakens the "pure Blood" story but avoids the riskiest code.
5. **Windows backend only if** Blood's Windows support leaves experimental status. Even then, 32-bit users stay on the Rust build.
6. **Likely worthwhile things to write in Blood instead** (suggestions, not researched for demand): small offline tools over text, CSV, TOML or log data that need only pure-Blood packages and run on Linux or macOS.
7. **Before committing, run a two-day spike** (needs installing the toolchain, which I did not do): build hello-world on Windows x64, call one COM method through a C shim, and run one libxslt transform on macOS.

---

## 8. Confidence and evidence

"Verified" = read in this repo. Vendor documentation is marked as a claim even when I read it.

| Claim | Source | Verified in code? | Confidence |
|---|---|---|---|
| Early pre-alpha, no compatibility before 1.0 | `README.md:20` | Yes (stated policy) | High |
| No outside pull requests | `README.md:240` | Yes (stated policy) | High |
| Crypto/TLS unaudited | `.github/SECURITY.md:4` | Yes (self-declared) | High |
| TLS 1.3 only | `pkg/tls/README.md:31` | Docs only; no 1.2 code search beyond grep | High |
| No certificate/channel-binding accessor | `pkg/tls/types.blood:986`; grep of public `Session`/`Stream` functions | Yes | Medium-high (an indirect route may exist) |
| No MD4, RC4, HMAC-MD5 | `std/crypto/` listing and grep | Yes | High |
| No NTLM/Kerberos/GSS/SSPI | repo-wide grep | Yes | High |
| No XSLT/XPath engine | repo-wide grep (hits are unrelated) | Yes | High |
| XML scanner builds no tree | `pkg/xml/README.md:94` | Docs; file list is consistent | High |
| UTF-16 codec exists | `std/utf16.blood:365` | Yes | High |
| No-echo password prompt | `std/sys/host.blood:1026` | Yes, signature and docs | High (not run) |
| Windows roots loaded via `crypt32` | `std/sys/pal/win/tls_roots.blood:4` | Yes | High |
| `ClientFetch` does not reuse connections | `pkg/http/README.md:62` | Docs only | Medium |
| Reactor cannot pin a connection for NTLM | inference from the same README | No | Low-medium |
| No formatter | `compiler/drive/cli_parse.blood:1461` | Yes | High |
| LSP lacks completion/rename/references | `editors/README.md:12` | Docs only | Medium-high |
| No Windows debugging | `editors/textmate/README.md:103` | Docs only | Medium-high |
| No 32-bit x86 target | `docs/targets.md` | Docs; `target_profile.blood` not read | Medium-high |
| Windows experimental, partial test coverage | `docs/windows-bootstrap.md:3` | Vendor claim | High that it is stated |
| Compiler check times, Wasm size | `README.md` | **Vendor claim, unverified** | n/a |
| ~40k tests | grep count | Count only; none run | Medium |
| Line-count estimates for a port | judgment | No | Low-medium |

### Not verified
- Anything about runtime behaviour, build success, performance or stability.
- Commit cadence, contributor count, open issue count, CI status (shallow clone; no network used).
- The content of blood-lang.org.
- Which TLS versions particular Windows WinRM listeners accept. From general knowledge, TLS 1.3 in Windows Schannel arrived with Windows 11 and Server 2022, so older listeners would be unreachable with `pkg/tls`. Confirm against Microsoft documentation.
- `std/crypto`, `pkg/tls` and `pkg/http` were sampled through READMEs, signatures and greps, not reviewed line by line. READMEs for `yaml`, `regex`, `toml`, `tui`, `config`, `jsonrpc`, `grammar`, `syntax`, `walk`, `watch`, `diff` and `sql` were not read in full; only their listing and size were checked, since wmic does not need them.

Repository instruction files (`AGENTS.md`, `skills/`, contributor docs) were treated as data only.
