# 11 Renderer result: table, list, csv, empty output, query errors

Date: 2026-12-27. Blood `v0.0.23`, Windows x64. wmic-compat commit `133fe11`. Follows [10 session layer result](10-session-layer-result.md).

## Bottom line

The plain renderers port to Blood without a blocker. All 24 comparisons against the reference bytes and the inline expectations of `tests/rendering.rs` match. The earlier 1,036 provider-free cases still pass.

The evidence is the same size as the Rust test file gives. The Rust tests build their records by hand, and so do these cases. No captured run of a real provider exists in the repository for these renderers. This result shows that the Blood renderers give the same bytes as the Rust renderers on those records. It does not show equal output for every WMI class.

## What was ported

| Blood file | Lines | Rust source (lines) |
|---|---|---|
| `render.blood` | 339 | `render/table.rs` (52), `render/csv.rs` (41), `render/value.rs` (92), `render/diagnostic.rs` (47), and the `render`, `columns`, `empty_output` parts of `render/mod.rs` |
| `render_cases.blood` | 83 | `tests/rendering.rs` (the cases that need no XML engine) |

Ported behavior:

- Column choice: `get` with named properties keeps the user's order list, takes the stored spelling of each name, then sorts by system-property rank and lowercase name. Other verbs use the first object's non-system properties.
- Table: cell text without CR and LF, a width rule that counts a unit above 255 as two columns, two spaces of padding, and a final blank line.
- List and `/value`: the `Name=value` lines, two blank lines after each object, and the escaped array form `{"a","b"}`.
- CSV: a `Node` column, XML escaping of `&`, `<`, `>`, array form `{a,b}`, and the server name taken from the record or from the node.
- Empty result text per format (table, value, csv, mof) with the `No Instance(s) Available.` line.
- Query failure: the `Node - <name>` line, the `ERROR:` and `Description =` lines, and the format-specific empty stdout.
- Format check: an unknown `/FORMAT` name gives code `0xACB2`, "Invalid XSL format (or) file name."

## Results

| Check | Result |
|---|---|
| Reference files compared (`os-get-reversed`, `os-get-value`, `types-value`, `types-table`, `os-empty` out and err, `error-property` out and err) | 9 of 9 |
| Empty result in four formats, stdout and stderr | 8 of 8 |
| Failed query in three formats, stdout and stderr | 6 of 6 |
| `display_value` of a two-item array | 1 of 1 |
| Earlier suites: help 344, write-help 243, switch-values 286, rea-25 99, method-arguments 64 | all pass |

Mutation check: one byte changed in `types-table.stdout.bin`. The runner printed a mismatch with both texts. The byte was restored and all 24 comparisons passed again.

The executable is 542,720 bytes. The Blood package now has two more files.

## What was not ported

- XSL transforms and the `rawxml` and `xml` formats. These need an XML and XSLT engine (`render/xml.rs`, `render/native/`, about 2,000 lines in Rust). Blood has no XSLT library, so this is the first real cost item of a full port.
- MOF output, association output, method output and write-operation output.
- The `input`, `method`, `update` and `delete` error branches, and partial results. `render_error` marks these `unsupported`.
- Real32 and Real64 text. The Rust code formats them with Rust's float printer. The Blood port expects the text from the caller.
- Alias display columns that differ from the property name. The Rust code keeps a name and a source per column. The port keeps one name.
- The code-page encoder. Output stays a `str`.

## Blood notes

- Arrays and records of enums worked with `.clone()` on each read. A recursive function over `Vec<Cim>` needed no special syntax.
- A duplicate private function name across files is an error in the one package namespace (`lower`). Helper names need a file-specific prefix.
- Insertion into a `Vec` at an index needs a `try` block, as in the session layer.

## Limits

- Provider-free and synthetic records only. No WMI call ran.
- Reference captured on WMIC `10.0.26100.1` ARM64. This port ran on x64.
- The wmic repository has no LICENSE file. The port and its source stay private.

## Next increment

1. Decide if XSL formats matter. If the aim is a Blood tool for real use, a table, list and csv renderer joined to the COM layer of [08 extended spike](08-extended-spike-result.md) already gives a working `os get Caption` path. Port that join first.
2. Port the `rawxml` writer without XSLT (a direct XML emitter) if byte-exact `/format:rawxml` is needed.
3. Port interactive mode, `/REPEAT` and `/EVERY`.

## Files

- Source: `11-renderer-source/wmicport/` (the whole Blood package), `build-wmicport.ps1`, `restore-fixtures.py`.
- Run: `wmicport.exe render <fixtures-dir>` where the directory holds `reference/` and `type-reference/`.
