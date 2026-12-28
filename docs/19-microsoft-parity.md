# 19. Microsoft WMIC parity audit

2026-12-28. Microsoft WMIC is authoritative. Rust is a secondary comparison. The Windows 11 26H2 host runs the troubleshooting package. An absent class, provider, MOF or stylesheet here cannot justify dropping support. Require a reproduction on a Windows installation with native WMIC before removing behavior. The earlier 25H2 component-store copy supplies files only. It is not a native execution result.

## Reproduction

Use the prerequisites in the README. Stage trusted, locally obtained Microsoft files with `pwsh tools/stage-ms-xsl.ps1 -Source <directory>`. This copies five files to ignored `.ref/ms-xsl` and prints their SHA-256 hashes. This run used csv, hform, htable, mof and xml from the earlier 25H2 component-store snapshot (10.0.26100.8457). No installed components changed. Keep the files outside version control and the vault.

Run `pwsh tools/test-all.ps1 -Audit -Real`. For class MOF output pass the stylesheet directory as the final argument, for example

```powershell
& .\out\wmicport.exe live .ref\wmic\assets 'class Win32_OperatingSystem get' $env:COMPUTERNAME .ref\ms-xsl
```

The differential checks exit status and both byte streams. Eight paths from another machine are redirected to local test fixtures. A no-match delete uses a contradictory predicate so it cannot select an existing variable. The package can reject a format keyword even with the files in the working directory. If the captured command already rejected the format, compare that rejection directly. Only after an unexpected invalid-XSL error does the harness retry Microsoft WMIC with the explicit filename. For default class output this means adding /format:mof.xsl. These retries check output, leaving installed keyword lookup unverified. XML includes the command, so the added extension in that echo is reported separately. Machine names are no longer masked. Timeouts fail the run.

## 1,010 Microsoft comparisons

| Outcome | Count |
|---|---:|
| Direct byte match | 764 |
| Direct matching format rejection confirmed in captures | 10 |
| Byte match with a local fixture path | 7 |
| Byte match after explicit Microsoft stylesheet selection | 187 |
| Explicit XML filename in the echoed command, allowing a changed start time | 31 |
| Only XML start time changed | 7 |
| Only volatile OS values changed | 2 |
| SeeAlso conflicts with another Microsoft capture | 1 |
| Script execution intentionally disabled | 1 |

968 results matched byte for byte under their stated conditions, including matching errors. Of the 218 stylesheet retries, 187 matched exactly and 31 differed in the XML echo. No case timed out or lacked a stylesheet. The command set includes the safer no-match predicate and local fixture paths described above, so the original and current counts measure different conditions. This run cannot establish native 26H2 support.

## Findings

- For `os assoc`, the mixed group here has 74, 14 and then 21 cells per record. WMIC uses widths accumulated across the group and stops at the final schema's 21st column. This yields 651 characters plus two spaces on this host. The implementation has no character limit. The single-class checks remain in the differential.
- Class GET uses the class object and the WMI XML writer. The operating-system class produces 8,400 bytes of raw XML and 17,013 bytes of MOF markup on this host. The latter matches the explicit Microsoft stylesheet output. Class metadata no longer depends on enumerating instances.
- A quoted XSL parameter containing another equals sign ends at that sign. The parameters fixture now returns `hello:unused` as Microsoft does. Scripted stylesheets remain disabled in Blood.
- Report 18 attributed five differences to a missing provider. The collected evidence does not support that explanation. The full, default and writeable OS views include QuantumLength and QuantumType. Each property separately returns 0x80041017 on this host. The captured Microsoft schema suite also reports invalid query for these three views. Projecting the declared properties lets each provider decide. No properties were removed.
- The positional alias combined with WHERE now emits the node and error envelope. Full-width letters and soft hyphens in diagnostic tokens use the English console substitutions seen in the captured bytes. Parsing retains the original characters. This is partial console coverage.
- The two default OS reads change between launches. The audit compares the headers, row layout, stable cells, status and stderr. Only numeric counters and a correctly shaped local clock in named volatile columns may differ.
- Bare `alias OS SeeAlso` on this host reports an invalid query. The signed Microsoft 10.0.26100.1 alias-reference capture reports an unexpected switch, as Blood does. Preserve the derivation until a native host resolves the conflict. The capture identifies an executable version, which alone does not establish the host's support status.

## Microsoft capture cross-check

Run `py -B tools/check-ms-captures.py` after staging the stylesheets. Eight checks match the recorded exit status and both output streams with only the node name in the error prefix replaced. They cover the OS class definition, invalid class property selection, three OS views, SeeAlso, a conflicting WHERE clause and the full-width alias. In particular, the class MOF result also matches the signed capture independently of the 26H2 retry.

## Secondary checks

18 unit tests, 1,036 selected controller checks, 28 rendering checks and 46 live checks passed. The six-step interactive environment cycle passed. Across 2,278 capture records, 1,186 matched exactly, 1,023 require a provider, 64 require a shell and five differ (auth-conflict, two node-file cases and two trace cases). The four diagnostic differences from report 17 now match.

668 of 672 Rust reads matched byte for byte. Four differed only by the XML start time.

Of 70 targeted Rust checks, 69 agree under the existing clock rule. The remaining class association uses a source path one character longer than the result path. The test verifies the precise single-space padding delta on each line and the entire remainder. Microsoft WMIC here rejects the implicit stylesheet and rejects /format on ASSOC. Keep native class association verification open.

Microsoft Learn references used for this work include [WMIC verbs](https://learn.microsoft.com/windows/win32/wmisdk/wmic) and [IWbemObjectTextSrc::GetText](https://learn.microsoft.com/windows/win32/api/wbemcli/nf-wbemcli-iwbemobjecttextsrc-gettext). Measurements above come from the local tests and capture files.
