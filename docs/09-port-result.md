# 09 Port result: wmic parser, aliases and help in Blood

Date: 2026-12-27. Blood `v0.0.23`, Windows x64. wmic-compat commit `133fe11`.

## Bottom line

A Blood port of the wmic parser, the alias store and the help renderer matches Microsoft WMIC output byte for byte on 587 of the 1,036 provider-free reference cases. All 13 translated parser tests pass. No case that the port handles fails.

| Suite | Cases | Byte-exact |
|---|---|---|
| help | 344 | 344 |
| write-help | 243 | 243 |
| switch-values (CONTEXT, settings) | 286 | not ported |
| rea-25 controller | 99 | not ported |
| method-arguments controller | 64 | not ported |
| Total provider-free | 1,036 | 587 |

The 449 cases that remain need the session layer: global settings, CONTEXT text, error output and exit status. That layer is the next increment.

The earlier verdict in [06 recommendation](06-alternatives-and-recommendation.md) stands: do not replace the shipping wmic. This result shows that the pure-logic part of wmic ports to Blood without a blocker.

## What was ported

| Blood file | Lines | Rust source |
|---|---|---|
| `lex.blood` | 260 | `parse/lex.rs` |
| `command.blood` | 248 | `parse/command.rs` |
| `call.blood` | 92 | `parse/call.rs` |
| `format.blood` | 76 | `parse/format.rs` |
| `switches.blood` | 57 | `parse/switches.rs` |
| `alias.blood` | 99 | `alias/mod.rs` (store and lookup) |
| `help.blood` | 450 | `render/help.rs` (schema = none paths) |
| `model.blood`, `wide.blood`, `main.blood` | 48, 71, 59 | `model/*`, runner |
| `parser_tests.blood` | 137 | `tests/parser.rs` (13 tests) |

Product code is 1,460 lines of Blood. The matching Rust modules are 2,537 lines. The two counts do not compare one to one. The Rust files also hold serde derives, Windows API calls and schema paths that this port leaves out.

Text is a `Vec<u16>` of UTF-16 units, as in the Rust `WideText`. A test keeps an unpaired surrogate (`0xD800`) through the parser.

## How it was checked

- The runner reads `help-cases.json` and `write-help-cases.json`, parses each argument string in interactive mode, renders help, and compares the text with the captured Microsoft `stdout.bin` file.
- The runner reads `assets/aliases.json` (1,738,569 bytes) and `assets/help-en-US.json` at run time with `std.json`. Blood has no documented file embed in the standard library, so the data stays outside the executable.
- Mutation check: one byte changed in `help-get-os.stdout.bin`. The runner reported 343 pass and 1 mismatch. The byte was restored. The runner then reported 344 pass.
- Measurement, three runs each, wall time including the JSON load: 344 help cases in 136 to 147 ms. 243 write-help cases in 114 to 120 ms. The executable is 383,488 bytes.

## Differences from the Rust code

- Command words compare with ASCII case folding, soft hyphen removal and fullwidth narrowing. The Rust code calls `CompareStringW` on Windows. A command word with a non-ASCII letter can compare differently.
- Help output is a `str`, not UTF-16. The code page 1252 encoder is not ported. All 587 expected outputs are ASCII, so the comparison holds.
- `/FORMAT` values are validated for their error codes only. No transform object is built.
- The credential-redacted `command_line` field is not kept. The error token for an input that holds a password switch is cleared, as in Rust.
- Help paths that need a provider schema (`schema = Some`) are not ported.
- Only 13 of the Rust parser tests were translated. `parser_matrix.rs` and `rea_cli_grammar.rs` are not translated.

## What Blood did well and badly in this port

- The compiler gave 14 diagnostics over the whole port, plus 1 in a test. Each carried a hint with the fix. All were borrow, typing or missing-method errors. The parser and the help renderer had no logic error that the compiler or the tests found after these fixes.
- The 13 parser tests passed on the first run, except one test that needed a literal type. The 344 help cases passed on the first run that could read the data files.
- Every function parameter is a read borrow. A value that the function keeps or passes on needs `.clone()`. The port has many `.clone()` calls on `Vec<u16>` arguments. This is the main readability cost against the Rust code.
- `str` has no `.slice()` method. Use `s[a..b]`.
- `Vec.insert` can fail with `NotFound`, so a plain insertion needs a `try`.
- `std.json.Value.get` clones the subtree it returns. The port converts the alias data to its own structs once at load.
- Tuple patterns in `match` and `if let` chains were not tried. The port uses `is` tests and nested `if`.

## Environment finding

Git on Windows could not write 358 of the 3,425 tracked fixture and asset files into the clone. The scratch path is longer than the Windows path limit, and git reported "Filename too long". The Rust test suite would fail on the same files at this path. The files were restored from the git object store into a short path with `restore-fixtures.py`. The case count in this report comes from the full set of 344 and 243 files.

## Limits of this result

- Provider-free cases only. No WMI call and no renderer was ported.
- The reference was captured on WMIC `10.0.26100.1` ARM64, en-US, code pages 1252 and 437. This port ran on x64.
- The port does not run as a `wmic.exe` replacement. It has the `help` runner mode only.
- The wmic repository has no LICENSE file, and its alias and help assets derive from Microsoft metadata. This port and its source stay private.

## Next increment

1. Port `session/settings.rs` and the CONTEXT text. Target: the 286 switch-value cases.
2. Port error emission and exit status. Target: the 99 rea-25 and the 64 method-argument controller cases.
3. Port the renderers against a fake provider (Tier B). The `wmilib` fake layer from [08 extended spike](08-extended-spike-result.md) is the base.

## Files

- Source: `09-port-source/wmicport/` (Blood package), `build-wmicport.ps1`, `restore-fixtures.py`.
- Run: `wmicport.exe help <assets-dir> <fixtures-dir> <suite>`, where suite is `help` or `write-help`.
