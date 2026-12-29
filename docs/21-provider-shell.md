# 21. Provider and shell replay

The original inventory had 1,191 executed controller and local checks. Its 1,023 provider rows and 64 shell rows are now a separate paired comparison with fresh Microsoft output. Historical fixture bytes remain unchanged.

## Results on 2026-12-28

| Comparison | Total | Byte-exact | Other results |
|---|---:|---:|---|
| Existing captures and local checks | 1,191 | 1,191 | None |
| Provider, same guest | 1,023 | 899 | 120 XML times, two OS snapshots, one dynamic VM memory cell and one blocked script |
| Shell, same guest | 64 | 64 | None |
| Combined | 2,278 | 2,154 | 123 changing values and one deliberate rejection |

All 2,278 rows ran. No timeouts or unclassified mismatches remain. The initial provider comparison had 890 exact rows, 119 timestamp changes and 14 other differences. A matching row requires identical process status, stdout and stderr. The comparator records differing channels before grouping results. For OS snapshots it checks column widths, number and timestamp shapes, and stable fields. The script fixture produces `script-ok` in Microsoft WMIC. Blood keeps script execution disabled and returns 44210. A change to either response fails this comparison.

## Environment and controls

The isolated Hyper-V guest uses Windows 11 Enterprise Evaluation 25H2, 26200.6584, with its original System32 WMIC. The executable hash is checked before each Microsoft run. The HomeLab differencing disk starts offline on a private switch. PowerShell Direct transfers the plan, the executable, the local test assets, the staged MOF stylesheet and the Visual C++ runtime. Each process receives its own redirected stdin. Both output pipes drain asynchronously. Results include the unsigned status and timeouts fail the audit.

The pinned manifest preserves case identities, arguments and input bytes. The old computer name is replaced by the guest name, the captured private address by loopback and the two UNC stylesheets by local test fixtures. The two shells with tracing and all repeated-command cases use the same pipes as the other tests. Microsoft and Blood can observe different times, memory allocations and process counts. The audit keeps those categories separate from byte matches.

## Provider work

- Validate named arguments against the class method signature before dispatch. Preserve the distinction between an unknown parameter, an output parameter, a missing method and a method without input parameters.
- Honor query impersonation on both the service and enumerator. Local aggregate and separate output use the same node validation.
- Parse decimal interval and repeat settings, including quoted values, wide digits, ordering, resets and invalid input. Bounded repeats query afresh and wait between results.
- Extend English trace rendering to provider reads, alias projection, method lookup and invocation. These messages reproduce WMIC diagnostics from metadata and execution state. They do not log arbitrary COM activity.

## Shell

Run `wmicport.exe shell <assets> "" <computer> <sheets>` for a prompt. A nonempty command argument selects one-shot execution. The shell defaults to confirmation enabled, reads UTF-8 lines, preserves settings, tracks warm alias lookups for trace output and returns the last status at EOF. QUIT or EXIT ends input immediately. The 64 cases include one-shot invocations and piped transcripts. All matched both redirected streams and process status. Console code-page conversion and password entry remain unverified.

## Reproducing the audit

1. Build with the repository toolchain, fetch the pinned reference and stage the five Microsoft sheets as in the README. Run `py -B tools/audit.py` to generate `out/inventory.json`. Without paired files this step reports deferrals. Run `py -B tools/prepare-replay.py` to generate the checked plan.
2. Use an isolated, disposable 26200.6584 VM named `WMIC25TEST` with the original WMIC still installed. Run under the built-in Administrator account. Use PowerShell Direct for the transfers. In a fresh `C:\Replay` directory place `.ref/paired/plan.json`, `out/wmicport.exe`, the x64 Visual C++ runtime and the two files from `.ref/wmic/tests/fixtures/xsl` named `parameters.xsl` and `script.xsl`. Under that directory put the reference alias and English help JSON files in `assets` and the staged Microsoft `mof.xsl` in `sheets`. The scripted fixture executes in native WMIC. Keep the VM disconnected.
3. With the PowerShell Direct session in `$session`, run the following from the repository. The guest script checks the guest name, plan digest and native executable digest. Capture both Microsoft groups before servicing removes WMIC.

```powershell
Invoke-Command -Session $session {
    $os = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    "$($os.CurrentBuild).$($os.UBR) $((Get-FileHash C:\Windows\System32\wbem\WMIC.exe).Hash)"
} | Set-Content .ref/paired/build.txt
foreach ($engine in 'native','blood') {
    foreach ($group in 'provider','shell') {
        Invoke-Command -Session $session -FilePath tools/guest-replay.ps1 -ArgumentList $engine,$group,$false
        Copy-Item -FromSession $session -Path "C:\Replay\$engine-$group.jsonl" -Destination .ref/paired
    }
}
py -B tools/paired.py
pwsh tools/test-all.ps1 -Audit -Real
```

For the current full suite, also run the [timing probes](22-native-timing.md) before the replay.

The paired checks reject stale Blood binaries by SHA-256, missing or duplicate IDs, timeouts and unexpected differences. Recopy the rebuilt executable and rerun both Blood groups after code changes. Use the same guest and assets for both engines. Keep raw streams and private fixture material under ignored directories. The combined report is `out/audit.json`. The two group reports identify differing streams separately.

## Authority

The unsupported 26H2 package differs from the native guest on two specific tests. For `class-schema-bad-namespace` it omits the leading blank line and node diagnostic. For `p19-02` it rejects the full-width CSV name. The 25H2 guest accepts that name. The secondary check verifies the local CSV bytes independently with the explicit ASCII Microsoft stylesheet. Both conflicts remain visible in the differential. Neither warrants dropping functionality.

## Full regression run

`pwsh tools/test-all.ps1 -Audit -Real` exited 0. All 20 unit, 1,036 selected controller, 28 rendering, 51 live, six shell and repeat, 70 targeted and 13 standalone Microsoft checks passed. The interactive environment cycle passed. The 672 secondary Rust reads had 663 exact matches and nine XML clock changes.

The 1,010-command 26H2 comparison yielded 967 byte matches including explicit stylesheet retries, relocated fixtures and matching errors. The remaining rows were 31 XML filename echoes, seven timestamp changes, two volatile OS snapshots, two documented conflicts with native Windows and the scripted XSL restriction. These additional suites overlap the main inventory and do not increase its denominator.

Bounded repeats stream each result. Indefinite polling, arbitrary remote endpoints and tracing outside the checked command paths remain outside this result.
