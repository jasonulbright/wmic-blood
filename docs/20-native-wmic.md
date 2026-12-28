# 20. Native WMIC and capture audit

On 2026-12-28 the HomeLab module created a private Hyper-V guest from the cached Windows 11 Enterprise Evaluation image. Windows 11 25H2 build 26200.6584 ran its own System32 WMIC, file version 10.0.26100.1, SHA-256 `7C7F386BB7C70263FD835DC58791B6DD73FC6617C27751B5503DBA8D0CDDA690`. The CLI namespace returned 81 aliases. No package, XSL or MOF was added to the guest. PowerShell Direct captured raw process pipes. The VM, private switch and differencing disk were removed. Existing guests stayed up.

[Microsoft's removal notice](https://support.microsoft.com/en-us/servicing/os/windows/docs/2025/09/windows-management-instrumentation-command-line-wmic-removal-from-windows) explains why the later 25H2 guest with build 26200.9974 was unsuitable despite the capability listing.

## Native results

- Both `alias OS SeeAlso` and `alias OS call SeeAlso` emitted a framed child query error with the node name, 10 bytes on stdout, 59 on stderr, parent status 0. This agrees with the local troubleshooting package. It supersedes the older ARM64 capture for the live behavior. The original capture remains intact.
- `class Win32_OperatingSystem assoc /resultclass:Win32_ComputerSystem` returned 22,141 bytes, no stderr and status 0. MOF markup contains the source class with just its path and the related class with system properties, declarations and methods. The path table in Rust does not represent native class formatting. With the staged Microsoft mof.xsl, Blood matches the entire native output after replacing the machine name. The test pins a digest of the normalized bytes. Use the stylesheet directory as the last live argument as described in [report 19](19-microsoft-parity.md).
- Native class GET matched 17,013 bytes. Native OS LIST FULL confirmed the invalid query. Both trace stderr streams matched the existing signed captures byte for byte.

## Native evidence

The command interpreter used the default root\cli role and root\cimv2 namespace. The guest name was WMIC25TEST. The hashes below cover raw redirected bytes before replacing the machine name. Status is the unsigned exit code. A dash denotes an empty stream.

| Arguments | Status | Out bytes | Err bytes | SHA-256 of stdout | SHA-256 of stderr |
|---|---:|---:|---:|---|---|
| `alias OS SeeAlso` | 0 | 10 | 59 | cb19e49a9a787468871727da9c1081c8ba71269dbc989716fd7db06c6e0417ee | bc0d5888977b56e69bb848ab3d0a608e1fcbc5acaa548a241250b071a7ef1fe7 |
| `alias OS call SeeAlso` | 0 | 10 | 59 | cb19e49a9a787468871727da9c1081c8ba71269dbc989716fd7db06c6e0417ee | bc0d5888977b56e69bb848ab3d0a608e1fcbc5acaa548a241250b071a7ef1fe7 |
| `class Win32_OperatingSystem assoc /resultclass:Win32_ComputerSystem` | 0 | 22141 | 0 | e5addc9e2aa57a663d6d201a92cc2388bf513c7a5c605dfa5ca38a6cd2dde8e1 | - |
| `class Win32_OperatingSystem get` | 0 | 17013 | 0 | 5d2d70229074c9c1ace533bd202f7424a34b141d7d0e6bbfa1b0c3765704ab83 | - |
| `os list full` | 2147749911 | 9 | 59 | 2d61ca26da9fe9643453e5225905b211d7168acbe009701e7a700f3c012d7d41 | bc0d5888977b56e69bb848ab3d0a608e1fcbc5acaa548a241250b071a7ef1fe7 |
| `os get Caption` | 0 | 97 | 0 | c3f79e083835540e164a0b70274e3e19f39db0087d654c430633025c254349ca | - |
| `/trace:on os /?` | 0 | 422 | 5091 | 0f33420f5c18f19d0f8e58bf5d561c149877ff9690beec31844405012301c991 | 017fd18fdf6a11fc002c0a7f5e374dd5ac83c1a0006e4f830ad8ac47012ac388 |
| `/trace:on WmicTraceMissingAlias get Name` | 44135 | 0 | 884 | - | 85d25d6846ebdf55eb2bdc851e2e30cdb4fe67bf8a6c2bc4523611f67e720945 |

## Five capture differences

- CONTEXT with a user and no supplied password emits the exact prompt on stderr without a newline. This models a redirected noninteractive run. It does not read a password or implement remote authentication.
- Alias help and failed alias resolution emit the English alias metadata trace when tracing is on. The port builds the lines from alias definitions, requested name, namespace, locale and format order. It does not instrument general COM calls. The test compares the entire stream, including the distinct CRLF trace and CRCRLF diagnostic endings.
- The local reader accepts ASCII, UTF-8 and BOM-marked UTF-16LE node files. Local aggregate GET and LIST requests validate every target before querying. The audit stages both node files with the captured private IP replaced by loopback, preserving the original encodings, line endings and two separate addresses. A local query runs for each address. Output comparisons use the original bytes and depend on the provider returning the captured Windows caption. The checks establish local aggregation only. Remote targets and explicit-node writes remain unsupported.

## Full rerun

Run `pwsh tools/test-all.ps1 -Audit -Real` after staging the Microsoft stylesheets. On 2026-12-28 this passed 19 unit tests, 1,036 selected controller checks, 28 render checks, 51 live checks and 13 Microsoft regression checks. These suites overlap.

| Capture inventory | Count |
|---|---:|
| Matching status and both streams | 1,191 |
| Different among executed captures | 0 |
| Deferred to providers | 1,023 |
| Deferred to interactive shell | 64 |
| Total | 2,278 |

The separate 1,010-command differential ran on the 26H2 troubleshooting package under the [report 19](19-microsoft-parity.md) conditions. The eight native probes above ran on 25H2. They are different datasets.

| Microsoft differential | Count |
|---|---:|
| Direct byte matches | 766 |
| Matching captured format rejections | 10 |
| Byte matches with relocated local fixtures | 7 |
| Byte matches with explicit Microsoft stylesheet | 187 |
| XML echoes the added filename extension, allowing clock change | 31 |
| Only XML timestamp changed | 6 |
| Only OS counters or time changed | 2 |
| Scripted XSL intentionally rejected | 1 |

That is 970 byte matches including retries and matching errors. Timing varies by run. All 70 targeted checks passed. Three use the native expectation over Rust (class association and two SeeAlso invocations, including the equivalent WHERE selection). The guest directly measured the bare and CALL forms. The six-step interactive environment test passed. Of 672 secondary Rust reads, 668 matched exactly and four differed only in XML start time.
