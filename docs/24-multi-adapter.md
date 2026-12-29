# 24. Multi-adapter FlushDns and interactive class confirmation

## Native result on 2026-12-29

Microsoft WMIC on Windows 11 Enterprise Evaluation 25H2, build 26200.6584, launched ipconfig once per selected adapter configuration. Blood already behaved the same way. The executable SHA-256 remained unchanged after adding the tests.

| Selection | Configurations | Native launches | Blood launches | Cached test record after command |
|---|---:|---:|---:|---|
| Contradictory filter | 0 | 0 | 0 | Present |
| Lab interface | 1 | 1 | 1 | Absent |
| Both private interfaces | 2 | 2 | 2 | Absent |

The two-adapter command was `nicconfig where "Index=0 OR Index=2" call FlushDns` on this guest. Both engines returned status zero, empty stderr and exactly two copies of the complete single-adapter stdout, including the line breaks around each result. The cache is shared across interfaces. The process count establishes the two invocations independently of cache state. The test cannot attribute a distinct cache change to the second invocation.

## Reproduction

Follow [report 23](23-native-effects.md) on an isolated guest with two active network interfaces on the private switch. Run the updated `tools/guest-effects.ps1` separately for each engine with the same guest configuration. Copy the two effect files back and run `py -B tools/check-effects.py`. The earlier two-selection captures must be refreshed.

The probe determines the current indices through WMI and verifies the count for each filter. It seeds a new unique loopback DNS record before the two-adapter command. A temporary Win32_ProcessStartTrace subscription counts ipconfig processes by parent ID, including launches through cmd. It allows one second for event delivery after exit and disposes the subscription after each command. Late or missing events can fail the check. No event log or process list is exported. The original resolver settings are restored and verified.

## Isolated class tests

Both tests run the interactive write handler with in-memory WMI responses. The fake returns a full path distinct from the class name. SET must prompt with the path and write the expected Marker assignment to that path. DELETE must prompt and delete using the class name. Each negative answer ends after one prompt. Each positive answer must perform exactly one schema operation and stream the expected success message in that order. Both output buffers must be empty on return. These tests require neither COM nor a real schema change. The six live class cases remain in the guest replay.

## Full audit

All 25 unit tests, 1,036 selected controller checks, 28 renderer checks, 51 live checks, six shell and repeat checks, 70 targeted comparisons and the interactive environment cycle passed. The 2,278-row inventory had 2,154 exact matches, 123 changing readings and one intentional scripted stylesheet rejection. All 64 shell cases matched exactly. No rows were deferred.

Both timing probes and all nine effect comparisons passed. Five deliberately altered multi-adapter observations were rejected, covering an incorrect adapter count, a missing process start, a retained cache entry, a truncated output block and a repeated selector index. Of 672 secondary reads, 662 were byte-exact and ten differed only by XML start time. All 13 independent Microsoft checks passed.

The 26H2 differential returned 974 of 1,010 byte matches including retries and matching errors, 31 XML filename echoes, two volatile snapshots, two established conflicts with native WMIC and the script restriction. The full `pwsh tools/test-all.ps1 -Audit -Real` run exited zero.
