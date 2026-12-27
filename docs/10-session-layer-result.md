# 10 Session layer result: settings, CONTEXT, errors

Date: 2026-12-27. Blood `v0.0.23`, Windows x64. wmic-compat commit `133fe11`. Follows [09 port result](09-port-result.md).

## Bottom line

All 1,036 provider-free Microsoft WMIC reference cases now match byte for byte: status code, stdout and stderr. The 13 parser tests still pass.

| Suite | Cases | Byte-exact | Entry mode |
|---|---|---|---|
| help | 344 | 344 | interactive |
| write-help | 243 | 243 | interactive |
| switch-values | 286 | 286 | interactive |
| rea-25 (controller oracle) | 99 | 99 | process |
| method-arguments (controller oracle) | 64 | 64 | process |
| Total | 1,036 | 1,036 | |

No case needed a provider. The three new suites passed on the first run that built.

## What was added

| Blood file | Lines | Rust source |
|---|---|---|
| `settings.blood` | 314 | `session/settings.rs`, `session/nodes.rs`, CONTEXT text of `session/presentation.rs` |
| `session.blood` | 147 | the provider-free path of `session/execute.rs`, `validate_method_arguments`, `validate_named_arguments` |
| `main.blood` | +60 | `session` runner mode |

The Rust files for this layer total 2,039 lines (`settings` 362, `nodes` 81, `presentation` 281, `execute` 1,315). Most of `execute.rs` handles repeat, interactive mode, tracing, output redirection and provider calls. This port does not cover those parts.

The whole Blood package is 2,150 lines, which includes 137 lines of tests and the runner. The executable is 481,280 bytes.

## How it was checked

- The runner reads each suite's case file and `capture.json`. The local computer name comes from the capture profile, as in the Rust tests.
- Process-mode suites run `wmic <arguments>`. The switch-values suite runs the argument string alone.
- For each case the runner compares the exit status, the stdout bytes and the stderr bytes.
- Mutation check: one byte changed in the stderr file of case `extra-3`. The runner reported 63 pass and 1 mismatch, with the changed text shown. The byte was restored. The runner then reported 64 pass.
- The help and write-help suites were run again after the change: 344 and 243 pass.
- Measurement, three runs: the three session suites (449 cases) together take 354 to 359 ms of wall time, including three loads of the 1.7 MB alias file.

## Behaviors the cases cover

- All 17 global switches: value rules, reset with an empty value, repeated switches, a space around the colon, and fullwidth letters in values.
- `/FAILFAST` with the legacy `_wtol` number rules: Unicode digit sets, wrapping 32-bit arithmetic and a signed range check.
- `/NAMESPACE` and `/ROLE` path rules: leading `\\`, `..` as parent, a trailing separator, and keeping the stored spelling for an equal path.
- `/NODE` lists: quotes, commas, duplicates, and `.` or `localhost` mapped to the local name.
- CONTEXT output, including the `NODE(S)` and `[AUTHORITY` lines.
- Error text and status for parse errors, setting errors, unknown aliases and method-argument errors. A parse error shows its token only for the invalid-alias-verb code. A resolve error shows its token whenever it has one.
- Method-argument checks in UTF-16 sort order, so a fullwidth name sorts after an ASCII name.

## Differences from the Rust code

- `/NODE:@file` node lists are not supported. The port fails with code `0x80070002`. No reference case uses a file list.
- The password prompt and the redaction of the password value in error tokens are not ported. The token rule for a password switch inside the error input is kept.
- Interactive-session state (settings kept between commands), `/REPEAT`, `/EVERY`, trace output and output redirection are not ported.
- The "Invalid namespace" error (status `0x8004100E`) uses a management-style diagnostic in Rust. This port does not build it.
- A method-argument qualifier check reads the first qualifier value only. The Rust code accepts any value.
- Output stays a `str`. The code page encoder is not ported. All 1,036 expected outputs are ASCII.

## Blood notes from this step

- `namespace` is a keyword. A struct field with that name needs `r#namespace` or a new name.
- Four compiler diagnostics in the session layer: one keyword error and three borrow errors, each with a fix hint.
- A `Vec<u16>` is a good fit for Windows text. The `_wtol` port needed no unsafe code and no wrapping attribute: arithmetic is done in `u64` with a modulus.

## Limits of this result

- Provider-free cases only. No WMI call, no renderer and no format transform ran. A command that needs a provider returns a `needs_provider` flag in this port.
- The reference was captured on WMIC `10.0.26100.1` ARM64, en-US. This port ran on x64.
- The wmic repository has no LICENSE file. The port and its source stay private.

## Next increment

1. Port the renderers (format transforms, value, list, table, csv) and test against a fake provider (Tier B). The `wmilib` fake layer from [08 extended spike](08-extended-spike-result.md) is the base.
2. Join the port to the COM layer for one real command, for example `os get Caption`, and compare with the PowerShell value.
3. Port interactive mode, `/REPEAT` and `/EVERY`.

## Files

- Source: `10-session-source/wmicport/` (the whole Blood package, updated), `build-wmicport.ps1`, `restore-fixtures.py`.
- Run: `wmicport.exe session <assets-dir> <fixtures-dir> <suite> <interactive|process> <all|oracle>`.
