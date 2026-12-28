# Live parity audit, 2026-12-27

Blood v0.0.23 on Windows x64. Compare both streams as bytes and the process status against the local debug build of wmic-compat 133fe11. See tools/parity.py.

## Derived verbs

Three reference checks pass. SeeAlso expands the absolute path and preserves the child parser error and parent success. The external branch permits only the stock FlushDns command through GetSystemDirectoryW and _wspawnl. The test selects no adapter to preserve the DNS cache.

## Associations

Five additional byte comparisons pass. One returned a disk partition with all three filters. Other cases cover SchemaOnly, no sources, no matches and the CLI namespace. Microsoft Learn references include Schema associations and IWbemServices GetObject.

## Array and real inputs

The native tests pass. Native conversion tests cover real32 and real64 bits, string arrays with quoted commas, empty arrays, primitive element types and invalid input. See Microsoft Learn SafeArrayCreateVector and SafeArrayPutElement. Embedded objects remain outside this port.

## Bare class operations

Class set uses IWbemServices PutClass with update only. Class delete uses DeleteClass. Both missing class comparisons return 0x80041002. The fake backend verifies a single target for each success path. No live schema was changed. The session lacks administrator rights.

## Interactive confirmation

The tests cover one and two targets, method name case, failure, help, EOF, approval and refusal. The test reads the user registry value after each accept and decline and checks cleanup. Confirmation uses GetStdHandle and ReadFile. A question mark repeats the prompt with the reference diagnostic. EOF declines.

## Parity audit

The controller audit covers 2,278 records in 22 capture sets. It finds 1,145 exact results and 46 differences. It defers 1,023 provider cases and 64 shell or interactive cases. A separate run matches 352 of 672 OS reads against Rust. All 320 differences involve output formats. The 31 targeted Rust cases, six interactive environment steps, 15 unit tests, 1,036 selected fixture checks, 28 renderer checks and 33 live checks pass.

## Reproduce the audit

Run `pwsh tools/test-all.ps1 -Audit` on Windows x64 with the pinned reference checkout, Cargo, the Python launcher and the Blood build prerequisites. The regression suites and targeted parity tests fail the command on a failed comparison. The two inventories report known differences without failing the run. Counts overlap across suites. Do not add them.

### Microsoft capture inventory

`tools/audit.py` reads every capture manifest. The Blood audit mode only runs the command controller. It cannot issue a WMI request. It checks the process status and both streams as bytes without host or encoding substitutions. The shell column reserves the interactive suite and empty command lines. Provider includes commands that require the live backend. Neither column counts as a match or a failure. See `out/audit.json` for each case ID and the fields that differ.

| Capture set | Exact | Different | Provider | Shell |
|---|---:|---:|---:|---:|
| alias | 0 | 0 | 4 | 0 |
| class-verb-help | 3 | 5 | 0 | 0 |
| compatibility | 16 | 0 | 716 | 10 |
| connection | 3 | 1 | 9 | 0 |
| fallback | 0 | 0 | 11 | 0 |
| format | 3 | 0 | 39 | 0 |
| help | 344 | 0 | 0 | 0 |
| interactive | 0 | 0 | 0 | 46 |
| method-arguments | 64 | 5 | 37 | 0 |
| method | 3 | 0 | 10 | 0 |
| more-help | 8 | 2 | 0 | 0 |
| node-file | 0 | 2 | 0 | 0 |
| path-method | 5 | 24 | 33 | 0 |
| rea-25 | 132 | 3 | 96 | 6 |
| reference | 8 | 0 | 15 | 0 |
| schema | 10 | 2 | 19 | 0 |
| switch-help | 8 | 0 | 1 | 0 |
| switch-values | 286 | 0 | 0 | 0 |
| syntax | 9 | 0 | 10 | 0 |
| trace | 0 | 2 | 21 | 2 |
| type | 0 | 0 | 2 | 0 |
| write-help | 243 | 0 | 0 | 0 |
| Total | 1145 | 46 | 1023 | 64 |

The largest gap is path and class method help. The other differences include schema help, error text for non-ASCII arguments, trace output, connection settings and node files. The original 1,036 checks cover a selected subset. In particular, the older help tests only compare stdout.

### Live comparison with Rust

`tools/audit-reads.py` runs a restricted set of local OS queries from the compatibility manifest against both programs on the same host. It compares process status and both streams. It never executes the fixture collection as a script. See `out/reads.json` for per-case differences.

| Output | Exact | Different |
|---|---:|---:|
| default | 136 | 0 |
| csv | 64 | 0 |
| hform | 0 | 40 |
| htable | 0 | 40 |
| mof | 18 | 46 |
| rawxml | 0 | 64 |
| table | 40 | 0 |
| texttable | 10 | 30 |
| texttablewsys | 10 | 30 |
| wmiclivalueformat | 10 | 30 |
| xml | 0 | 40 |
| value | 64 | 0 |
| Total | 352 | 320 |

All 304 default, table, value and CSV cases match. Some other formats match only because a query fails or returns no rows. These matches do not establish format support.

The audit identified four corrections. Repeated property names produce one column. An instance path in a read query survives in the WQL source. Alias connections preserve the metadata namespace case. A SYSTEM view projects the named fields. A separate ManagementObjectSearcher query confirms the projected property count and dynasty. This supersedes the full-class expectation in report 14 and removes the namespace substitution in report 15.

### Limits

- The port accepts the stock derived commands. It limits child commands to reads and external execution to the system copy of ipconfig with the fixed FlushDns argument. It does not implement arbitrary external templates or a missing-namespace virtual alias provider.
- The array tests exercise native Automation memory and conversion. They do not prove acceptance of every type by every provider. Embedded objects and locale-specific number formats need separate tests.
- Class updates and deletion change schema. Successful native schema writes still need a disposable WMI class in a writable test namespace. The tests use a fake for success, a randomized missing class for errors and an invalid property for validation.
- Confirmation is per target. The command shell, remote nodes, output redirection, named system-property rendering and the other gaps in STATUS.md remain separate work.

### Microsoft Learn references

The implementation uses [schema associations](https://learn.microsoft.com/windows/win32/wmisdk/schema-associations), [GetObject](https://learn.microsoft.com/windows/win32/api/wbemcli/nf-wbemcli-iwbemservices-getobject), [PutClass](https://learn.microsoft.com/windows/win32/api/wbemcli/nf-wbemcli-iwbemservices-putclass), [DeleteClass](https://learn.microsoft.com/windows/win32/api/wbemcli/nf-wbemcli-iwbemservices-deleteclass), [SafeArrayCreateVector](https://learn.microsoft.com/windows/win32/api/oleauto/nf-oleauto-safearraycreatevector), [SafeArrayPutElement](https://learn.microsoft.com/windows/win32/api/oleauto/nf-oleauto-safearrayputelement), [GetStdHandle](https://learn.microsoft.com/windows/console/getstdhandle) and [ReadFile](https://learn.microsoft.com/windows/win32/api/fileapi/nf-fileapi-readfile).
