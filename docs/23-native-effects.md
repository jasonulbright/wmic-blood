# 23. Live class changes and FlushDns

## Scope

Use the isolated Windows 11 Enterprise Evaluation 25H2 guest from [report 21](21-provider-shell.md) on a private Hyper-V switch. Only that disposable guest receives the class writes, the loopback DNS settings and the flush. The host audit works from captured evidence.

## Native behavior on 2026-12-28

All eight commands matched the native process status, stdout bytes, stderr bytes and resulting state. Both engines returned status zero for all eight, including the declined operations. Each ran against its own freshly created disposable class and positive DNS entry within the same guest. No production class, host class or host DNS setting was changed.

| Operation | Answer | Independently observed result |
|---|---|---|
| Class SET | N | Marker remained original |
| Class SET | Y | Marker changed from `original` to `changed` |
| Class DELETE | N | Class remained present with the changed marker |
| Class DELETE | Y | Class absent |
| Class SET, fresh fixture | no prompt | Marker changed from `original` to `changed` |
| Class DELETE | no prompt | Class absent |
| FlushDns, empty selection | no prompt | Positive A record remained cached |
| FlushDns, one matched adapter | no prompt | Positive A record removed |

Native SET prompts show the full object path. DELETE prompts show the class name. Both end in `(Y/N)?` with no trailing space. Successful class deletion prints only `Class deletion successful.` Instance confirmation and deletion keep their existing formats. The tests cover a writable string default on a static class with no instances. They do not establish behavior for provider-backed classes or classes with dependent objects. An empty adapter selection prints `No Instance(s) Available.` to stdout. For the selected adapter WMIC adds a CRLF before and after the output from ipconfig. These checks cover only the stock local alias, with one selected adapter or none.

## Effect checks

- Create a new static WMI class in `root\cimv2` using create-only semantics. A collision must leave the existing class untouched. Read the Marker default from a newly opened ManagementClass after each command. The negative answers must preserve the class. Verify disappearance before fallback cleanup.
- Select the guest lab adapter by interface index. Seed one positive A record for a unique .test name with a five-minute lifetime. A loopback-only responder returns the documentation address 192.0.2.23 and never forwards a query. Check the cache before each invocation. An empty selector result must leave the record present. A matching adapter must cause its removal. Restore the guest's original IPv4 resolver addresses and check them.
- Capture the process status and both redirected byte streams. Compare these separately from the independently measured effects. A success message alone cannot establish a successful write or cache flush.
## Reproduction

[Report 24](24-multi-adapter.md) extends this procedure to two active private interfaces and a third DNS case. Use that setup for current runs.

Use a fresh, disposable guest with the build, computer name, assets and native binary from report 21. Attach only private switches. The HomeLab guest has two interfaces. Select the test interface by its lab address 192.168.231.15, then look up the WMI adapter index. Use the built-in Administrator over PowerShell Direct. The test needs exclusive use of UDP port 53 on IPv4 loopback. The selected interface in this lab uses the static IPv4 resolver 192.168.231.1. The probe rejects other settings.

Run this block inside the engine loop from [report 21](21-provider-shell.md), before the [timing](22-native-timing.md) and transcript checks. Capture the Microsoft runs immediately after provisioning, before servicing can remove WMIC. Run both engines on the same guest.

```powershell
Invoke-Command -Session $session -FilePath tools/guest-effects.ps1 -ArgumentList $engine
Copy-Item -FromSession $session -Path "C:\Replay\$engine-effects.json" -Destination .ref/paired
```

Run `py -B tools/check-effects.py` to compare the pair. The full `pwsh tools/test-all.ps1 -Audit -Real` run checks both pairs independently. A missing pair is reported as deferred. A partial pair, an unexpected engine hash, a failed guest probe or a difference in the streams, process status or state fails the check. Do not reuse raw evidence from a different executable. Discard the VM and its differencing disk after verification.
## Regression results

The eight new cases supplement the 2,278-row inventory. In that inventory 2,154 matched exactly, 123 changed only with clocks or live system readings and one scripted stylesheet remained blocked. No cases were deferred. All 64 shell cases were exact. The 23 unit tests, 1,036 selected controller checks, 28 renderer checks, 51 live checks, six shell and repeat checks, 70 targeted checks, interactive environment cycle, guest timing tests and 13 Microsoft checks passed. Rust omits the empty-selection FlushDns message. The targeted comparison now uses the measured native result.

Of 672 secondary reads, 666 matched exactly and six differed only in XML start time.

The 1,010-command 26H2 comparison had 970 byte matches including retries and matching errors, 31 XML filename echoes, four clock changes, two volatile OS snapshots, two established conflicts with native 25H2 and one script restriction. The full audit exited zero.
