# 15. Verbs over COM: call, set, create, delete

Date 2026-12-27. Blood v0.0.23, Windows 11 build 10.0.26300, x64. Reference: wmic-compat `133fe11`.

## What was built

| File | Change |
|---|---|
| `src/wmicport/verbs.blood` (new) | `run_call` and `run_write`: method binding, target selection, the "Executing", "Updating", "Deleting" and result text, error text |
| `src/wmicport/wcom.blood` | Six new vtable calls (GetObject 6, PutInstance 14, DeleteInstance 16 on `IWbemServices`; Put 5, SpawnInstance 15, GetMethod 19, GetObjectText 13 on `IWbemClassObject`; GetErrorCodeText 3 on `IWbemStatusCodeText`); typed VARIANT building; `method_info`, `invoke`, `put_instance`, `delete_instance`, `status_text` in the `Wmi.Com` layer |
| `src/wmicport/wmodel.blood` | `Arg`, `MethodInfo`, `WmiError.Input`; the five operations on the `Wmi` service and the `Fake` layer |
| `src/wmicport/alias.blood` | Alias verbs now carry `Derivation` and `VerbType` |
| `src/wmicport/live.blood` | Dispatch for the four verbs; alias, `path` and `class` targets |
| `tools/compare-live.ps1` | 12 new checks (see below) |

The slot numbers follow the SDK method order. The ones that were already proven (ExecQuery 20, ExecMethod 24) fit the same count, and every new call worked on the first live run.

## How it behaves

- `call`: finds the method on the class (unknown gives 0xABFD for an alias target, 0xABFC otherwise). A static method, or `class` mode, runs on the class name. Otherwise the instance paths come from `SELECT __PATH`. The input signature is spawned, each argument is put by the CIM type that WMI reports for that name, and `ExecMethod` runs. Output is the MOF text of the out parameters, which WMI already sorts and filters.
- `create`: GetObject(class), SpawnInstance, Put each `name=value`, PutInstance(flags 2).
- `set`: select paths, GetObject(path), Put, PutInstance(flags 1).
- `delete`: select paths, DeleteInstance.
- No matching instance prints "No Instance(s) Available." with status 0.
- Errors print `ERROR:` and `Description = <text>`. The text comes from WMI's own status-code text service, with a fallback table.
- Scalar CIM types are supported: string, datetime, reference, boolean, sint8/16/32/64, uint8/16/32/64. Arrays, floats and embedded objects are not.
- Only non-interactive mode. `/INTERACTIVE` returns 0xB7D0 "Interactive confirmation is not supported."

## Results

`pwsh tools/test-all.ps1` ends with `live comparison: pass=33 fail=0` (21 before this step). All earlier suites are unchanged: parser 13, help 344, write-help 243, switch-values 286, rea-25 99, method-arguments 64, render 28.

New live checks:

| Check | How it is verified |
|---|---|
| `getowner-pid0`, `getowner-empty`, `getowner-static`, `invalid-method`, `call-missing-method` | Byte for byte against the Microsoft captures (stdout, stderr). Two substitutions: the capture host name becomes this host, and the namespace case `ROOT\CIMV2` becomes the `root\cimv2` that this WMI returns |
| `environment create` | Output text, then `Get-CimInstance` reads the value back |
| `environment where name=.. set variablevalue=b` | Output text, then the value read back through CIM |
| `environment where name=.. delete` | Output text, then CIM finds no instance |
| `process call create "ping -n 60 127.0.0.1"` | Text, then `Get-Process` finds the new process |
| `process where ProcessId=<n> call GetOwner` | Out parameters contain this user |
| `process where ProcessId=<n> call terminate` | ReturnValue 0 and the process is gone |
| `environment create name=1` | Status 0x80041008 and "Invalid parameter" text |

The write checks use a throw-away user environment variable named with the test's process id and a ping process the test starts and ends. Both are removed even when a check fails. After the run no `WMICBLOOD*` variable and no ping process remained.

## Not done

- Interactive mode (`/INTERACTIVE`) and the confirmation prompt.
- Positional arguments for `set` and `create`, arrays, floats and embedded-object arguments.
- Verbs with `VerbType` 2 (derived commands such as `alias OS call SeeAlso`).
- `assoc`.
- The method-help path (`call /?`), already covered by the help layer without WMI.
- `set` and `delete` in `class` mode.
