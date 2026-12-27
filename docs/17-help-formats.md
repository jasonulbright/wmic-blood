# Schema help and advanced formats, 2026-12-27

## Class and path help

All 40 class and path help captures match both streams and status. The audit now runs these through a dedicated help-only entry point. The other controller cases keep their previous test path. Live help uses WMI method enumeration, signature properties and qualifiers. No method runs during help.

## Advanced output formats

All 34 local commands in the 42-case format manifest matched the Rust build byte for byte in a separate run. The eight network stylesheet paths were excluded. Local parameterized XSLT runs through MSXML 6 with script, DTDs and document access disabled. Built-in XML, MOF, HTML, text and CSV views run in Blood. An initial projection regression in plain os list full was corrected.

### Scope

- The `live` command recognizes `/?` and `-?`. For `class` and `path` targets, it gets method signatures and access qualifiers before rendering help. It checks named arguments and preserves the diagnostic token. The separate `schema-help` mode rejects commands without a help switch. The audit uses it for 40 captured commands.
- The built-in formats include `mof`, `xml`, `rawxml`, `htable`, `hform`, CSV, table, list and their text aliases. WMI supplies CIM DTD 2.0 fragments. The XML envelope includes the original command, session settings, node and result or error. Password-bearing commands omit the command text. The named system property check includes the projected system columns and semicolon-separated CSV arrays.
- The MSXML 6 path loads a local UTF-8 stylesheet and accepts quoted name-value parameters. The targeted suite checks the default, an explicit parameter and rejection of the script fixture. The test never executes the reference script. The port does not support arbitrary chains of stylesheets, script, includes, imports or remote stylesheets. Only a leading raw XML stage can precede a second built-in format. Custom HTML sorting and nested object arrays need further work.
- A full list may include obsolete properties such as `QuantumLength` and `QuantumType`. An explicit format requests the fields from WMI. Without an explicit format, the port retains the existing full-row query for ordinary views. This preserves the plain-list regression test. The Rust build returns an invalid query for `os list full` on this host. This case is outside the 672-read set.

### Microsoft Learn references

- [Method enumeration](https://learn.microsoft.com/windows/win32/api/wbemcli/nf-wbemcli-iwbemclassobject-nextmethod), [method qualifiers](https://learn.microsoft.com/windows/win32/api/wbemcli/nf-wbemcli-iwbemclassobject-getmethodqualifierset) and [property qualifiers](https://learn.microsoft.com/windows/win32/api/wbemcli/nf-wbemcli-iwbemclassobject-getpropertyqualifierset).
- [IWbemObjectTextSrc GetText](https://learn.microsoft.com/windows/win32/api/wbemcli/nf-wbemcli-iwbemobjecttextsrc-gettext), [IWbemContext SetValue](https://learn.microsoft.com/windows/win32/api/wbemcli/nf-wbemcli-iwbemcontext-setvalue) and [GetLocalTime](https://learn.microsoft.com/windows/win32/api/sysinfoapi/nf-sysinfoapi-getlocaltime).
- [MSXML loadXML](https://learn.microsoft.com/dotnet/api/msxml.ixmldomdocument.loadxml) and [AllowDocumentFunction](https://learn.microsoft.com/en-us/previous-versions/windows/desktop/ms762664%28v%3Dvs.85%29). The native COM slot numbers come from the Windows SDK headers.

## Full parity rerun

The final run passes 17 unit tests, 1,036 selected checks, 28 renderer comparisons, 33 live checks, 70 Rust comparisons and six environment steps. Of 672 OS reads, 669 match exactly and three differ only in XML STARTTIME. Across 2,278 capture records, 1,182 match, nine differ, 1,023 need a provider and 64 are reserved for the shell or interactive suite.

Run `pwsh tools/test-all.ps1 -Audit` from the repository root. The pinned checkout is 133fe11. The audit compares status, stdout and stderr. The two inventories overlap with the regression tests. Do not add their totals.

| OS read format | Exact | Only STARTTIME differs | Other differences |
|---|---:|---:|---:|
| default | 136 | 0 | 0 |
| csv | 64 | 0 | 0 |
| hform | 40 | 0 | 0 |
| htable | 40 | 0 | 0 |
| mof | 64 | 0 | 0 |
| rawxml | 61 | 3 | 0 |
| table | 40 | 0 | 0 |
| texttable | 40 | 0 | 0 |
| texttablewsys | 40 | 0 | 0 |
| wmiclivalueformat | 40 | 0 | 0 |
| xml | 40 | 0 | 0 |
| value | 64 | 0 | 0 |

The two programs read the local clock separately. The comparison validates the timestamp syntax and masks only the first STARTTIME attribute in XML output. The raw count can change between runs. The inventory retains the raw result in `out/reads.json`.

| Microsoft capture group | Exact | Different | Provider | Shell |
|---|---:|---:|---:|---:|
| alias | 0 | 0 | 4 | 0 |
| class-verb-help | 8 | 0 | 0 | 0 |
| compatibility | 16 | 0 | 716 | 10 |
| connection | 3 | 1 | 9 | 0 |
| fallback | 0 | 0 | 11 | 0 |
| format | 3 | 0 | 39 | 0 |
| help | 344 | 0 | 0 | 0 |
| interactive | 0 | 0 | 0 | 46 |
| method-arguments | 66 | 3 | 37 | 0 |
| method | 3 | 0 | 10 | 0 |
| more-help | 10 | 0 | 0 | 0 |
| node-file | 0 | 2 | 0 | 0 |
| path-method | 29 | 0 | 33 | 0 |
| rea-25 | 134 | 1 | 96 | 6 |
| reference | 8 | 0 | 15 | 0 |
| schema | 12 | 0 | 19 | 0 |
| switch-help | 8 | 0 | 1 | 0 |
| switch-values | 286 | 0 | 0 | 0 |
| syntax | 9 | 0 | 10 | 0 |
| trace | 0 | 2 | 21 | 2 |
| type | 0 | 0 | 2 | 0 |
| write-help | 243 | 0 | 0 | 0 |

The capture inventory in `out/audit.json` reports 37 fewer differences than report 16. Live schema help resolves 32 and preserving the method name in alias diagnostics resolves five. The provider and shell columns are deferred cases. The local Rust comparison is a separate test.

| Remaining cases | Difference |
|---|---|
| auth-conflict | Credential prompt |
| extra-4, names-5, names-6, boundary-1 | Non-ASCII diagnostic text and console encoding |
| nodes-file-ascii, nodes-file-utf16 | Node file input |
| alias-unknown, help in the trace suite | Trace output |
