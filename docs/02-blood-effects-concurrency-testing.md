# Blood: services, concurrency, testing and performance, judged for a WMIC-replacement CLI

Date: 2026-12-26. Repo commit read: `4dec5f1704fe56d904932348c3d170e900495243`. Paths below are relative to the Blood repo root.

## How to read this

- **Nothing was executed.** No Blood compiler, build, test, install script or benchmark was run, and nothing was downloaded. "Verified" means read in source or docs, not observed running.
- Examples marked **repo** come from the repository. Examples marked **sketch** are mine and have never been compiled.
- **Coverage.** Guide docs for effects, concurrency, testing, perf, UI, packages, language, traps, FFI, the compiler workflow, `std/sys/README.md`, the `pkg/verify` README and `bench/README.md` were read in full or nearly so. The larger sources (`std/sys*.blood`, `pkg/verify/*.blood`, `std/tasks.blood`, test files) were sampled and searched, not read end to end. `pkg/log`, `pkg/metrics` and `pkg/schedule` were judged from their READMEs only. Under `docs/features`, only the start of `ownership-spec.md` was read.
- The Rust project was not inspected. Its size, corpus and test shape are taken from the task description.

## Verdict

1. Services are a good fit for a pluggable backend and for fakes. They are compile-time dependency injection, not resumable effect handlers.
2. A byte-exact harness can be written in Blood, but the stock `Process` fake cannot drive the raw-bytes runner. You need your own small service around it.
3. **32-bit exit statuses are lost.** `Exit.Code` holds a `u8`, and `main`, `std.os.exit` and `Process.exit` take a `u8`. A tool that must match wmic's exit status needs FFI on both sides.
4. There is no COM, WMI or WinRM support in the repo. The backend that matters is a C shim or hand-written FFI.
5. Keep the existing differential harness and point it at the Blood binary. It is the project's strongest asset and need not be ported first.
6. The language calls itself early pre-alpha with no compatibility before 1.0, and Windows is "experimental" (`README.md:20`, `docs/windows-bootstrap.md:3`).

---

## 1. Services and effects

### How it works

A function lists what it uses (`needs`) and what it can fail with (`fails`). A `service` is an interface, a `layer` implements it, and `provide` wires a layer in for a lexical block.

```blood
// repo: README.md, "Replace a service in a test"
fn page_size() -> u64 needs { std.sys.Fs } {
    let text = std.sys.Fs.read_text("page_size.txt") ?? ""
    std.num.parse_u64(text.trim()) ?? 25
}

test "read the page size from a file" {
    provide { std.sys.MemFs } {
        std.sys.write_text("page_size.txt", "50\n")?
        assert page_size() == 50
    }
}
```

Composition rules (`docs/guide/effects.md`):

- `fn f() -> U needs { S } fails { E }`. Errors propagate with `?`, default with `??`, and are handled with `try`/`catch`. A `catch` must be exhaustive.
- One `provide` sorts layer dependencies and drops stateful layers in reverse order.
- A wrapping layer (`layer S.Wrap: S needs { S }`) stacks over the base. A trailing `..` forwards the operations it does not override (`skills/blood/references/language.md:274`).
- Layers can take parameters (`layer File(move config: File.Config)`, `pkg/log/file.blood:972`), keep state, declare `fails`, and register cleanup.
- A `bundle` groups layers. `std.sys.Host` bundles the real host layers (`std/sys/host.blood:1136`).
- A service may name a default layer, so `main` need not `provide` it.

### Handlers and resumption

The README states that "The compiler resolves service calls at compile time." (`README.md:26`). A layer operation is an ordinary call that returns or fails. I found no `resume`, continuation or handler construct in the guides or skill references. Treat it as **static dependency injection plus typed errors**. You cannot write a generator, or a handler that re-runs the rest of a computation, with it.

Related limits:

- No `dyn` (`docs/guide/traps.md:41`). Layers are not values, so you cannot store "the current backend" in a struct. Choose it by branching around `provide`.
- Stored function types cannot declare `needs` (`docs/guide/ui.md:14`).

### Against Rust

| Point | Blood services | Rust trait plus generics or `dyn` |
|---|---|---|
| Fake injection | No generic parameter threaded through callers | Generic parameter or `Box<dyn>` |
| Hidden I/O | A function's host access shows in `needs` | Not tracked |
| Fresh fake state | Each `provide` starts fresh | Your convention |
| Runtime choice | Branch around `provide` | Store a `Box<dyn Backend>` |
| Call expectations (mockall style) | No mocking library seen; write fakes by hand | Mature crates |

### Ready-made test layers

`std.sys.MemFs`, `Clock.Test`, `Clock.Fixed`, `Env.Test`, `Env.Fixed`, `Stdio.Capture`, `Stdio.{Null,BrokenPipe,Full}`, `Process.Test` (`std/test/layers.blood`, `std/test/memfs.blood`, `std/sys/process.blood:550`). `Stdio.Capture` returns exact stdout bytes (`stdout_bytes()`), which suits formatter tests. `std/sim/` adds simulated disk, network, clock and environment.

`Process.Test` is minimal: every non-empty command returns exit 0 with empty output. It cannot be scripted.

## 2. Modelling a pluggable backend (WMI, WinRM, macOS)

Use one service, one layer per backend, plus a fake. This is a **sketch**, not compiled:

```blood
// sketch
namespace bwmic.cim

pub enum CimError { Query { hresult: u32 }, Transport { detail: str } }

pub service Cim default Cim.Wmi {
    fn query(namespace_path: str, wql: str) -> Vec<Row> fails { CimError };
}

pub layer Cim.Wmi: Cim { /* calls a C shim through `extern service` */ }
pub layer Cim.WinRm(move target: Target): Cim needs { std.sys.Net } { /* SOAP over HTTP */ }
pub layer Cim.MacOs: Cim needs { std.sys.Process } { /* sysctl, system_profiler */ }
pub layer Cim.Fake(move table: Table): Cim { /* canned rows or a canned HRESULT */ }

// selection at the root
if let_remote {
    provide { Cim.WinRm(move target) } { run(cli) }
} else {
    provide { Cim.Wmi } { run(cli) }
}
```

`let_remote` stands for your own condition. Check three things before committing:

- **WMI.** A search of `std`, `pkg` and `apps` found no `CoCreateInstance`, `IWbem`, WinRT activation or `combase` use. FFI supports `c_sources`, `libs` and `ffi.symbols` (`docs/guide/ffi.md`), and `pkg/ui/desktop` already ships a Windows C file. The practical route is a C shim over COM with a flat C ABI. A dependency using FFI needs `allow_ffi`.
- **COM and threads.** If the backend is used from `PoolTasks` workers, the shim has to initialise COM per thread and keep interface pointers from crossing apartments. This is my inference from COM rules, not something the repo addresses. Workers reach only `shareable` services (`docs/guide/concurrency.md`), so declare `Cim` `shareable` only if the layer is safe.
- **WinRM.** The repo has HTTP, TLS and XML packages. I did not find a WS-Management client, and did not confirm NTLM, Kerberos or SSPI support. Assume authentication is FFI work and verify before planning remote support.

An alternative is `<T: CimBackend>` trait bounds. Services are less noisy for something chosen once at startup.

### Fake COM-like behaviour

The fake layer can return rows, fail with a chosen `CimError`, and count calls through `std.sync.Shared<std.sync.Mutex<..>>` state, the same way `Stdio.Capture` does (`std/test/layers.blood:271`). It fakes your interface, not COM. The shim's own marshalling (VARIANT types, SAFEARRAY, BSTR) needs real Windows integration tests.

## 3. Process execution, exit codes, console

### Running children

| API | Output | Fakeable through `Process`? |
|---|---|---|
| `Process.run_status(cmd)` | `str`, decoded **lossily** from UTF-8 | Yes |
| `Process.run(cmd)` | same; non-zero exit fails `Nonzero` | Yes |
| `std.sys.run_bytes(cmd, limit)` | `BytesOutput` with exact `Vec<u8>` stdout and stderr | **No** |

`run_bytes` first checks `allows_native_spawn()` and fails `Denied` otherwise (`std/sys/process/spawn.blood:70-72`). The token behind that check is a `priv` operation that only `SystemProcess` answers (`std/sys.blood:524-528`). A custom or forwarding `Process` layer therefore cannot fake it, and even a logging wrapper around `Process` turns it off. `spawn_io` and the raw and batch runners are gated the same way.

So a byte-exact differential tool must not fake `Process`. Define its own service (**sketch**):

```blood
// sketch
pub service Runner {
    fn run(exe: str, args: Vec<str>) -> std.sys.BytesOutput fails { std.sys.IoError };
}
pub layer Runner.Live: Runner needs { std.sys.Process } {
    fn run(exe: str, args: Vec<str>) -> std.sys.BytesOutput fails { std.sys.IoError } {
        let cmd: std.sys.Command = std.sys.command(exe)
        for a in args { std.sys.arg(mut cmd, a) }
        std.sys.run_bytes(cmd, 0)?
    }
}
```

`BytesOutput` also carries `truncated`, `timed_out` and a per-command `spawn` error (`std/sys/process/spawn.blood:50`).

Windows details (`std/sys/process.blood:483-495`, `std/sys.blood:410-424`):

- Only `.exe` and `.com` launch directly. `.bat` and `.cmd` are refused.
- A child with no inherited stream starts with `CREATE_NO_WINDOW`, so it gets the system OEM code page, not your terminal's `chcp`. The doc says this for `run` and `run_status`; I assume, but did not trace, the same for `run_bytes`. Record goldens under the same conditions you replay them.
- `Command.raw_win_args` passes a raw command tail unescaped, useful for reproducing odd quoting.

### 32-bit exit statuses: the main blocker

- `std.sys.Exit.Code` is `{ code: u8 }` (`std/sys.blood:385-386`).
- On Windows, a code above 255 is reduced to its low byte, or to 1 when that byte is zero (`std/sys/win_process/argv_env.blood:35-66`). Some NTSTATUS values become `Signal` instead.
- So `0x8004100E` from a child reads as `14`.
- Your own process has the same limit: `std.os.exit(code: u8)` (`std/os.blood:395`), `Process.exit(code: u8)`, and `main() -> u8`. Uncaught failures exit 1 and traps exit 101 (`docs/guide/traps.md`).

If your 2,253 cases compare exit status (WMI errors commonly surface as HRESULTs), then:

- **Product binary:** bind `ExitProcess(u32)` through your own `extern service`. Std's own binding is private. Flush and clean up first; I infer `defer`s will not run.
- **Harness in Blood:** you would need your own `CreateProcessW`/`GetExitCodeProcess` wrapper. Keeping the existing harness avoids this entirely.

### Console and code pages

- Interactive console: valid UTF-8 goes through `WriteConsoleW`; invalid sequences go through `WriteFile` raw (`std/sys/pal/win/host/console_write.blood:1-8`).
- Redirected output goes through `Stdio.write_out([u8])`, which takes bytes, so UTF-16 or OEM output can be emitted as-is. I did not trace the full redirected path to rule out any translation; test it first.
- `std.utf16` converts UTF-8 and UTF-16. I found no OEM code page conversion (`MultiByteToWideChar`, CP437 or CP850 tables). That is FFI work.
- Arguments arrive parsed, as `Env.arg` / `arg_bytes` (`std/sys/host.blood:9-35`). WMIC grammar often depends on the raw command line. If yours does, bind `GetCommandLineW` yourself; I found no public raw-line accessor, though the search was limited.

## 4. Structured concurrency

```blood
// repo: README.md, "Race two requests"
test "the faster replica responds first" {
    provide { std.tasks.Tasks.Deterministic } {
        let source = race {
            { std.tasks.sleep(std.time.millis(40))?; "primary" },
            { std.tasks.sleep(std.time.millis(10))?; "replica" },
        }
        assert source == "replica"
    }
}
```

`scope`/`fork`/`join`, `all`, `race`, `race_ok`, `with_timeout`, cancel tokens, linear `Task` handles, bounded `Channel`, `Mutex`, `Atomic`, `Shared`, and `par_map` (order-preserving) (`docs/guide/concurrency.md`). `PoolTasks` is the real thread pool; `Tasks.Deterministic` is for tests.

For the CLI:

- `/node:a,b,c` fan-out maps to `par_map` or `scope(max_concurrency = N)`. `par_map` keeps output order.
- `/every:` and `/repeat:` map to `Clock.sleep`, testable with `Clock.Test`. `pkg/schedule` offers retry and backoff.
- **Cancellation is cooperative.** It wakes sleeps, channels and socket waits. A blocked C call, such as a COM query through your shim, is not listed as interruptible, and most C calls keep their thread. `with_timeout` around WMI would not stop the call. Use WMI's own timeouts.

**Determinism caveat.** Virtual time and seeded fiber scheduling work under `blood test --engine vm`. Natively, deterministic forks run inline, the first `race` arm can beat a shorter sleep, and `SimClock` skips sleeps (`docs/guide/concurrency.md:5`). Real services or C FFI push a test native, and the VM refuses it. Deterministic schedules cover your pure orchestration over fakes, not the WMI shim.

Against Rust: built-in scoped joins, cancellation and a seeded scheduler are conveniences over `tokio` or `std::thread::scope` plus `loom` or `turmoil`. For a CLI that mostly makes blocking COM calls, the gain is small.

## 5. Testing

### Unit tests

`test "name" { }` in `*_tests.blood` files, with attributes `@tag`, `@skip`, `@timeout`, `@target(os: ..)`. A test taking `(seed: u64)` runs seeds 0 to 7. `std.test.TempDir` gives scoped temporary directories. A native test's assertion failure is a trap, so **one failed assert ends that test**.

Tests with no host needs are cached by a verdict cache and skipped when nothing relevant changed (`pkg/verify/README.md`, "Allocation contract & caching"). `BLOOD_NO_VERDICT_CACHE=1` forces reruns. `BLOOD_TEST_TIMEOUT_MS` sets the default timeout (`compiler/drive/cli_parse.blood:1388`); I did not find its value.

Real tests read like this (**repo**, `std/sys/process_tests.blood:2780`):

```blood
test "prepare_raw_batch_for_windows isolates invalid UTF-8 and empty slots without dropping valid siblings" {
    let empty_batch: PreparedRawBatch = prepare_raw_batch_for_windows(Vec.new())
    assert empty_batch.window.len() == 0u64 && empty_batch.indices.len() == 0u64 && empty_batch.results.len() == 0u64
```

### Property and differential testing (`pkg/verify`)

```blood
// repo: docs/guide/testing.md
test "zigzag" {
    verify.property(seed: 494, trials: 200) { mut t =>
        let bits = t.draw<u64>()
        zigzag_decode(zigzag_encode(bits)) == bits
    }
}
```

Failures shrink and print a `bt1_` replay token. `verify.compare(options, gen, fast, full)` checks two functions against each other on generated input and shrinks the first divergence (`pkg/verify/compare.blood:102`).

Fit:

- Good for the WQL builder, alias and verb parser, and `/format:` renderers, against a small reference implementation.
- **Not** a corpus replayer: it generates inputs. It is documented as a pure driver, and shrinking would respawn processes many times. I did not check whether its closures may use host services.
- Rust has `proptest` for the same job.

### Model checking

`Model<S, A>` (`init`, `actions`, `step`, `check`) drives `explore` (exhaustive BFS), `liveness` under fairness, `conform` (replay every edge against your code through `Sut`), `refine`, and `linearizable`. Results distinguish `Proved`, `Bounded`, `Sampled`, `Violated` and `Unknown` (`pkg/verify/README.md`). `verify.breaks` checks that a planted bug is caught.

This is the clearest advantage over everyday Rust tooling, where the job is split between crates such as `stateright` and `loom`. For this project it is **marginal**: a WMIC CLI has little interacting state. Candidates are interactive-mode state (sticky global switches) and multi-node cancellation. A proof covers the model, and `conform` ties it to code only for the states explored.

`pkg/verify` is not in the directory list the Windows CI job runs under `bdev verify` (`.github/workflows/windows.yml:603`); that job does `check` it. I did not search other ways its tests might run on Windows.

### Golden files and differential testing

Built-in support is inline snapshots: `std.test.expect(got, "literal")`, rewritten by `blood test --update` (`std/asserts.blood:132-150`). I found no external golden-file library. You read files with `std.sys.Fs.read` and compare `Vec<u8>` yourself, which is simple.

Recommended harness shapes, in order of preference:

**A. Keep the current harness** (recommended). It tests the binary as a black box. Point it at the Blood `bwmic.exe`. No port, no `u8` problem in the harness, and Rust and Blood builds can be compared side by side.

**B. A Blood runner program** (**sketch**):

```blood
// sketch: collect every mismatch, then report
let failed: Vec<str> = Vec.new()
for case in cases {
    let want: Vec<u8> = std.sys.Fs.read(case.golden)?
    let got = Runner.run(case.exe, case.args.clone())?
    if !got.stdout.view_of().eq(want.view_of()) { failed.push(case.name.clone()) }
}
```

Limits: exit status is 8-bit, and a single test stops at its first assert, so accumulate as above. `par_map` or `std.sys.run_bytes_batch` can run cases concurrently.

**C. One seeded test per case** (`(seed: u64)` indexing the corpus, run with `--seeds 0:2253`). This may give per-case replay with `--seed`. It is my idea, unverified, and the default run covers only seeds 0 to 7.

Comparing against live `wmic.exe` output is host-dependent. Recorded goldens with normalisation rules for volatile fields travel better, and keep working where wmic is absent.

## 6. Logging, metrics, scheduling

- `pkg/log`: ring, stderr and rotating JSONL file sinks, filters, optional OTLP. Useful for `/trace`-style diagnostics. The default `std.Log` layer discards (`std/log.blood:237`).
- `pkg/metrics`: Prometheus and OpenMetrics types. Not relevant to a one-shot CLI.
- `pkg/schedule`: retry, backoff, cron. Mildly useful for remote retries and `/every:`.

## 7. Performance tooling and claims

### Tools

`blood profile` (lines, callers, asm, allocations, live heap, remaining checks; `--save`/`--compare` exits 2 if instructions, allocations or copies rise), `blood bench` for `pub fn bench_*`, `--self-profile` for compile time, and `@budget(max_heap_allocs: ..)` (`docs/guide/perf.md`). Release builds keep overflow checks; the doc advises comparing with `rustc -C overflow-checks=yes` (`docs/guide/perf.md:36`). The default x86-64 target requires AVX2; set `BLOOD_CPU=x86-64` or `generic` for older machines. That matters for a tool run on old Windows fleets.

I did not check which `blood profile` features work on Windows.

### `bench/` methodology

Well designed on paper (`bench/README.md`):

- Fixed-seed synthetic corpora with SHA-256 recorded.
- A mandatory output-parity gate: no timing unless stdout and exit code match.
- ABBA interleaving, warmups, 95% bootstrap interval, a 2% effect floor, `Inconclusive` allowed.
- Rival versions can be locked.

The parity gate is worth copying into your own benchmarking.

Weaknesses for your purpose: rivals are Unix tools (`rg`, `fd`, `jq`, `wc`, `sort`), several flags are Linux-only (`taskset`, `LD_PRELOAD` counters), many suites are still `planned`, and nothing measures process startup, COM or WMI cost. A WMIC query is likely dominated by WMI latency (my inference), so language speed should barely matter.

### Claims and reproducibility

| Claim | Status |
|---|---|
| One-line check in "about 0.2 seconds" on 3.6M lines (`README.md:25`) | Vendor. No method or machine beside the claim. Not reproduced |
| Wasm module 25% to 27% smaller than Rust (`README.md:33`) | Vendor. Script and Rust source present, so reproducible in principle. Not reproduced |
| Wasm speed | Withheld by the vendor until measured again (`bench/wasm/README.md:9`) |
| CLI suite wins over system tools | Reproducible on Linux or macOS with the listed rivals. I quote no ratios: the JSON in the README is an example skeleton, and I ran nothing |
| Verdict caching skips unaffected tests | Documented; behaviour not observed |

## Gaps that affect this project

1. 8-bit exit statuses, both directions.
2. No WMI/COM, WinRT or WS-Man; no confirmed NTLM/Kerberos.
3. No OEM code page conversion.
4. Byte-exact runners cannot be faked through `Process`.
5. No external golden-file or mocking library seen.
6. VM determinism ends where FFI begins.
7. Pre-alpha, no compatibility before 1.0, Windows experimental.

## Implications for porting

**Does a full port pay off?** On this slice, not for product value. Services and built-in verification are attractive, but Rust already covers fakes, property tests and concurrency adequately, and your two hard requirements (WMI and exact 32-bit exit status) both fall to hand-written FFI in Blood.

**If you still try it, gate on a spike** (in this order, each a pass or fail):

1. Return `0x8004100E` from a Blood exe through `ExitProcess`.
2. Emit UTF-16LE and OEM bytes, redirected, and compare byte for byte.
3. One WQL query through a C shim, with COM errors surfaced as HRESULTs.
4. Run a slice of the 2,253 cases with the existing harness against that exe.

**What is worth taking even without a port:**

- The parity-gated benchmark rule: no timing for output that differs.
- `needs`-style discipline in Rust: one backend trait, no direct host calls elsewhere, fresh fakes per test.
- A small model-based test of interactive-mode state, using a Rust crate.

A Blood project that would gain more is one whose value lies in pure, stateful logic (a protocol or scheduler) that `verify` can explore without FFI.

## Confidence and evidence

"Yes" means read in the implementation or signature. "Doc only" means stated in docs or comments and not traced. "No" means inference or a search that found nothing.

| Claim | Source | Verified in code | Confidence |
|---|---|---|---|
| Services resolve at compile time | `README.md:26` | Doc only | High |
| No resumption or handlers | search of docs and skill references | No (absence) | Medium-high |
| Wrapping and `..` forwarding layers | `docs/guide/effects.md:21`, `skills/blood/references/language.md:274` | Doc only | High |
| Parameterised layers | `pkg/log/file.blood:972`, `std/sys/env.blood:500` | Yes | High |
| `Process.Test` returns empty success | `std/sys/process.blood:550` | Yes | High |
| `run_status` output is lossy `str` | `std/sys.blood:412-432` | Yes (type), doc (decode) | High |
| `run_bytes` returns exact bytes | `std/sys/process/spawn.blood:50-70` | Yes (signature) | High |
| `run_bytes` cannot be faked via `Process` | `std/sys/process/spawn.blood:71`, `std/sys.blood:528` | Yes | High |
| Exit code is `u8` | `std/sys.blood:386` | Yes | High |
| Windows codes above 255 are reduced | `std/sys/win_process/argv_env.blood:35-66` | Yes | High |
| Own exit status limited to `u8` | `std/os.blood:395`, `std/sys.blood:522` | Yes | High |
| `ExitProcess` via user FFI works | `docs/guide/ffi.md` | No (untested inference) | Medium |
| Hidden child console uses OEM code page | `std/sys.blood:416-424` | Doc only | Medium |
| Console writes use `WriteConsoleW` | `std/sys/pal/win/host/console_write.blood:3` | Doc only | High |
| No COM/WMI support | search of `std`, `pkg`, `apps` | No (absence) | High |
| No OEM conversion | search | No (absence) | Medium-high |
| Virtual time only under VM | `docs/guide/concurrency.md:5`, `std/tasks.blood:1936` | Doc plus layer comment | High |
| `compare` shrinks divergences | `pkg/verify/compare.blood:102` | Yes | High |
| Model checker verdict types | `pkg/verify/README.md:30` | Doc only | Medium-high |
| `conform` drives a `Sut` | `pkg/verify/conform.blood:13` | Yes (trait) | Medium-high |
| `expect` snapshots update in place | `std/asserts.blood:132-150` | Doc plus signature | Medium-high |
| Windows CI verifies `std/sys` | `.github/workflows/windows.yml:603` | Yes (config); CI results not seen | Medium |
| Benchmark parity gate | `bench/README.md` | Doc only | Medium |
| Performance figures | `README.md:25,33` | No | Low (vendor) |
