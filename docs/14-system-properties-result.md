# 14 System properties result: the `SYSTEM` view

Date: 2026-12-27. Blood `v0.0.23`, Windows x64. Follows [13 alias formats result](13-alias-formats-result.md).

## Bottom line

`wmic os list system` now prints the ten `__` system properties with their values. The live comparison against text built from `Get-CimClass` and `Get-CimInstance` matches byte for byte, twice. The live total is 21 of 21. All earlier suites pass.

## Change

- `wcom.blood`: `GetNames` now uses flag 0 (all names), not the non-system-only flag.
- `live.blood`: a property whose name starts with `__` is marked as a system property. The table and list output skip system properties unless a view or the command names them, as before.

## Checks

| Check | Result |
|---|---|
| `os list system /format:list`: `__PATH`, `__NAMESPACE`, `__SERVER`, `__DERIVATION`, `__PROPERTY_COUNT`, `__RELPATH`, `__DYNASTY`, `__SUPERCLASS`, `__CLASS`, `__GENUS` | exact |
| `os list system` as a table | columns in system-property order, values filled |
| `cpu list system` | error `0xACB3`, because the `cpu` alias has no `SYSTEM` view (same as the Rust rule) |
| Earlier live checks (20) and all reference suites | pass |

## Not covered

- A query that names a system property in `get` (for example `os get __DERIVATION`). The Microsoft capture `system-csv` shows other system columns empty and `;` as the array separator there. That path is not ported.
- Views whose columns are computed by the alias.
