# 18. Static analysis of Microsoft WMIC.exe

Date: 2026-12-28. Subject: `WMIC.exe` 10.0.26100.5074 (SHA-256 `7c7f386bb7c70263fd835dc58791b6dd73fc6617c27751b5503dba8d0cdda690`) with the alias data 10.0.26100.8457, copied from the component store of a Windows 11 25H2 lab machine (build 26200.9974). Tool: REA 6.8.0 with Ghidra 12.1.4. 986 functions decompiled, 0 failures. No symbols were loaded, so functions have addresses only.

Each item below is read from the code. No item was observed at run time.

## Alias data

- The 81 alias names in `cliegaliases.mof` equal the 81 names in the reference `aliases.json`.
- Verbs (152), parameters (233), formats (426) and qualifiers (1907) have equal counts. Properties: 3445 instances in the MOF text, 3444 in the reference. The difference is not traced.
- The reference `rawxml.xsl` is not the Microsoft file.

## Behaviour

| Area | Code reading | Function | Port |
|---|---|---|---|
| Write to a file | When standard output is a disk file, the file position is not 0 and the buffer starts with the UTF-16LE byte order mark, the mark is not written. The reported byte count still includes it. | `0x14003f200` | No mark handling found. Affects appended and redirected output. |
| Narrow text | Conversions in both directions use the ANSI code page (code page 0). | `0x14003f2d4`, `0x14003f398` | Not checked. |
| Password prompt | Shown when `/USER` is given without a password: `Enter the password :`. Input is read one character at a time with echo off. Each character prints `*`. Backspace erases one character. The limit is 63 characters; further input prints a bell. Enter ends the input and prints a line break. | `0x140033640`, `0x1400393f4` | Credential prompts are remaining work in `STATUS.md`. |
| `/FAILFAST` | Accepts `ON`, `OFF` or a positive integer. The integer turns the mode on and is the ping timeout in milliseconds. | `0x14002f274` | The port handles the number. |
| `/FAILFAST` ping | Only when the mode is on and the node is not `.`. ICMP echo of 32 bytes (`a` to `w`, repeated), TTL 128, IPv4 or IPv6. A failure gives `RPC Server not available.` | `0x1400362a0`, `0x140036a50` | Not checked. |
| `/EVERY` stop | A helper thread looks for a key press every 500 milliseconds. | `0x14003b640` | `/EVERY` and `/REPEAT` are remaining work. |

## Where the source files are

`wmic.exe` was not present in `System32\wbem` on the lab machines. DC01 and CM01 (build 26100.33296) report the `WMIC~~~~` capability as not present. CLIENT01 reports it installed, and the files exist only in the component store (`WinSxS`).

The binaries and the decompiler output are not kept in this repository.
