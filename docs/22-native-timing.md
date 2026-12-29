# 22. Interactive writes and large intervals

## Findings on 2026-12-28

While WMIC waited for the second answer, SET had changed only the first value and printed its success line. DELETE had removed only the first value and printed both the path and the success line. The original port had the same intermediate state but buffered output until the last answer. Interactive writes now send each completed result immediately. A failed output write stops processing before another target is confirmed. A fake provider test simulates that failure on the second DELETE result. It asserts a write fault (0x8007001D), an empty buffered result and no third prompt. The failure code is a port convention. The guest probes measured successful writes. Non-interactive writes still accumulate their results.

The intervals above the unsigned 32-bit millisecond boundary agreed with multiplication modulo 2^32. The previous port already truncated to 32 bits. The conversion is now explicit and has a unit test. Clamping would cause a multi-day wait for values where native WMIC quickly returns a second table.

| EVERY seconds | Converted milliseconds | Native elapsed ms | Blood elapsed ms |
|---:|---:|---:|---:|
| 0 | 0 | 14 | 20 |
| 1 | 1,000 | 1,549 | 1,036 |
| 4,294,967 | 4,294,967,000 | stopped at 3,208 | stopped at 3,204 |
| 4,294,968 | 704 | 1,066 | 736 |
| 4,294,969 | 1,704 | 1,892 | 1,727 |
| 536,870,912 | 0 | 226 | 21 |

The elapsed values include the second query and process exit. Both engines returned two headers and status zero for every completed case. Only the stopped case returned one header. Both engines produced the same prompts, intermediate states, first success messages and complete results after replacing temporary variable names.

## Measurement

Use the disposable Windows 11 Enterprise 25H2 guest from [report 21](21-provider-shell.md). The timing probe runs before the full replay with the same pinned WMIC executable. It uses separate pipes for stdout, stderr and stdin. A completed process capture alone cannot show when a line reached the caller.

For each of SET and DELETE, create two unique temporary user environment variables. Start an asynchronous read of stdout, confirm the first target and read the second prompt. Hold the second answer for up to 700 ms while checking stdout. Read both user values before confirming the second target, then check the exit status, both values and cleanup. The probe removes its own variables in a finally block.

For each interval, request two Caption tables. Start the stopwatch at the first header, read the rest asynchronously and bound the second wait at 3.2 seconds. Count the headers. A bounded observation establishes a lower bound for a long wait. It cannot establish its full duration.

## Reproduction

Follow report 21 to set up the guest, including the current executable, and record its build. Inside the engine loop, immediately before the provider and shell loop, add these commands. Run the native timing and replay passes promptly on the freshly provisioned guest. Servicing can remove WMIC during the session.

```powershell
Invoke-Command -Session $session -FilePath tools/guest-timing.ps1 -ArgumentList $engine
Copy-Item -FromSession $session -Path "C:\Replay\$engine-timing.json" -Destination .ref/paired
```

Run `py -B tools/check-timing.py` to recheck saved measurements. The full audit checks for the two timing JSON files separately from the earlier replay files. If both are missing it reports a deferral. A partial pair fails the audit. Both engine hashes must match. The comparison replaces only the generated variable names, identifying them by prompt order. It verifies both prompts, the first success message before the second answer, the complete result, final status and values. The time window allows 100 ms of scheduling variation below the requested delay and less than 650 ms of overhead. The below-boundary process must still be waiting with one table at the cutoff.

## Parameter ordering

The isolated Blood test builds a method with inputs A, C, E, F and G and output-only parameters B, D and Z in scrambled source order. B enters the input list at zero-based index 2 and D at index 4. Z appends. The expected sequence is A, C, B, E, D, F, G, Z. The test checks direction and type for every entry. The existing shared IN/OUT case and live method help comparisons remain in place.

## Verification

The new probes supplement the original inventory. All 23 unit tests, 1,036 selected controller checks, 28 rendering checks, 51 live checks, six shell and repeat regressions, 70 targeted comparisons and the interactive environment cycle passed. The 2,278-row inventory had 2,154 exact matches, 120 XML clock changes, two OS snapshots with changing values, one VM memory change and the intentional scripted XSL rejection. The 64 shell cases matched exactly. No rows were deferred.

The complete `pwsh tools/test-all.ps1 -Audit -Real` run exited 0. Of 672 secondary reads, 664 were exact and eight differed only by XML start time. The 13 Microsoft checks passed. The 26H2 differential had 972 exact results including retries and matching errors, 31 stylesheet filename echoes, two XML clock changes, two changing snapshots, the same two conflicts with native 25H2 and one blocked script.
