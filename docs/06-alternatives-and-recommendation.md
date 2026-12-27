# 06. If wmic is the wrong port, what is the right one?

Date: 2026-12-26. Synthesis of reports 01-05. Static research only: nothing was compiled, built or run, and the Blood toolchain was never installed.

## 1. Should wmic be ported to Blood?

**Not as a replacement for the shipping tool.** The Windows build is where wmic's value is, and that is where Blood is weakest.

| Question | Finding | Report |
|---|---|---|
| Can Blood express the program? | Yes: enums, match, traits, UTF-16, FFI. | [01](01-blood-language-and-memory.md) |
| Can Blood call WMI over COM? | Probably, via raw vtable calls or a C shim. No COM/WMI code exists in the repo, so it is unproven. | [03](03-blood-ffi-and-windows.md) |
| Can it match today's release matrix (x64, x86, ARM64, signed)? | No. No 32-bit x86 target; ARM64 Windows only cross-compiles. | [03](03-blood-ffi-and-windows.md) |
| Can it reproduce wmic's exit codes? | Not with std alone: exit statuses are `u8`, wmic returns 32-bit HRESULT-style statuses. FFI needed. | [02](02-blood-effects-concurrency-testing.md) |
| Does the stdlib cover the WinRM/macOS backend? | Partly. Missing: XSLT/XPath, XML tree, MD4, HMAC-MD5, RC4, Kerberos/GSS, TLS 1.2, channel binding. | [04](04-blood-stdlib-packages-tooling.md) |
| How big is the job? | About 15k lines of Rust in scope for Windows-only, 28k product lines overall; 33-48k Blood lines estimated for a full port (a judgment, not a measurement). | [05](05-wmic-project-analysis.md), [04](04-blood-stdlib-packages-tooling.md) |
| Is the language stable? | Self-declared pre-alpha, no compatibility before 1.0, five releases in four days, unaudited crypto/TLS, no outside PRs. | [01](01-blood-language-and-memory.md), [04](04-blood-stdlib-packages-tooling.md) |

What Blood would add: services make the backend seam and fakes tidy, refinement types suit CIM value ranges, and property tests suit the parser. Rust already has trait seams at exactly those places (`Management`, `OutputSink`, `InputSource`), so the gain is small.

**Blockers before any commitment**
1. wmic has no `LICENSE` file and `publish = false`; the alias and help assets derive from Microsoft metadata. Get the author's permission before translating. ([05](05-wmic-project-analysis.md))
2. Unresolved Defender detections are recorded in the project's own docs; a new binary from a young toolchain would face them again.
3. The spike below has not been run.

## 2. Where a port would be defensible

If you still want Blood in the picture, the order that limits risk, from report 05:

1. Reuse the existing differential corpus (2,278 captured cases; at least 1,036 need no WMI provider) as a black-box test against any new binary. This is the asset worth most and needs no port to keep.
2. Port parser, aliases, help and settings, then renderers, on a fake in-memory backend (about 10k Rust lines). Pure logic, no OS calls, no COM, no network.
3. Only then a real backend. COM is the smallest (about 2.3k Rust lines) and the only one with an oracle (Microsoft's wmic.exe).

Benefit of stopping after step 2 is mostly learning: you find out whether Blood's ownership checker, services and tests feel better than Rust for this code.

## 3. The spike that settles Windows

One x64 package that prints `Win32_OperatingSystem.Caption` over COM, then: dump its imports, compare redirected-output bytes with wmic.exe, and return a 32-bit exit status through FFI. The COM sketch in report 03 is untested, and its vtable slots and GUIDs came from memory, not the SDK headers. Installing the toolchain needs your approval and a read of the install scripts first. I did not do it.

## 4. Better candidates for real-world benefit

Judged against Blood's demonstrated strengths: fast text and byte processing (the repo's own `bgrep`, `bfd`, `bjq`), single static binaries on macOS and Linux, pure-logic parsers, deterministic tests with fakes, and library coverage for CSV, JSON, regex, diff, HTTP and TLS 1.3. Scores are my judgment.

| Rank | Candidate | Why it fits | Honest drawback | Evidence base |
|---|---|---|---|---|
| 1 | **Intune/Entra export diff and triage CLI** (new, small): read tenant exports (CSV/JSON from GraphKit or TenantPulse output), diff snapshots, flag drift | Pure logic over files; `pkg/csv`, `pkg/diff`, JSON and regex exist; one binary with no PowerShell on macOS and Linux CI runners | Greenfield, so no existing corpus; benefit depends on workflow | Package list in [04](04-blood-stdlib-packages-tooling.md); other repos only skimmed by name |
| 2 | **Headless CMTrace log triage CLI** built on the logic in `cmtraceopen-parser` | The parser crate is documented as pure Rust, no I/O, native plus wasm32; log scanning is Blood's best-showcased domain | A published, working Rust crate already exists. A rewrite buys speed, not capability, and only if profiling shows a need | Cargo.toml and file list only: 223 source files, 5.4 MB, depends on regex, quick-xml, aho-corasick. I did not read the code |
| 3 | **wmic macOS/Linux-facing pieces** (WinRM client, render core) | Blood is CI-tested on macOS and Linux; no COM involved | Needs NTLM primitives, TLS 1.2 and channel binding that Blood lacks, and the user base is small | [04](04-blood-stdlib-packages-tooling.md) |
| 4 | **Spike only**: the COM experiment in section 3 | Cheap, settles the one real unknown | Produces knowledge, not a product | [03](03-blood-ffi-and-windows.md) |

**Recommendation.** Do not port wmic now. If you want a Blood project with real benefit, start with candidate 1: it has no shipping artifact to regress, no Windows-only dependencies, and it exercises Blood where it is strongest. Run the spike in parallel only if the Windows question matters to you. Revisit a wmic port when Blood ships a tested x86 and ARM64 Windows story, a COM or Windows binding layer, and a 32-bit exit status.

## 5. What this research did not establish

- No Blood code was compiled or run, so every "works" is "documented or present in source".
- Performance claims (2.37x ripgrep and so on) are vendor numbers; none were reproduced.
- Candidates 1 and 2 are sized from file lists and manifests, not from reading the code.
- The Blood clone is shallow, so contributor count and churn are unknown beyond the release notes.
