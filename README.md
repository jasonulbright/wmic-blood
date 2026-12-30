# wmic-blood

![WMIC on Blood. A retro computer displays a command prompt inside a red drop.](docs/images/wmic-on-blood.jpg)

A research port of the Windows WMIC command-line tool to the [Blood](https://blood-lang.org) programming language. The reference is [adamgell/wmic](https://github.com/adamgell/wmic) (`wmic-compat`, Rust). The reference output comes from Microsoft WMIC 10.0.26100.1.

**Verdict of the research:** do not replace the shipping wmic with a Blood build. Blood is pre-alpha (v0.0.23), Windows support is experimental, and there is no x86 Windows target. The pure-logic part of wmic ports without a blocker, and this repository is the proof. See [docs/06-alternatives-and-recommendation.md](docs/06-alternatives-and-recommendation.md).

## How close did Blood get?

In the [report 25 audit](docs/25-embedded-objects-encoding.md#full-audit), **2,155 of 2,278 cases (94.6%)** matched Microsoft WMIC exactly. A match required the same exit status and identical bytes on both stdout and stderr. All 64 shell cases matched.

![Each mark represents one of 123 differences. Timestamps account for 120, changing readings for two, and a blocked XSL script for one.](docs/images/audit-25.png)

The clock explains 120 of the 123 differences. Two readings changed between runs. In the last case, WMIC ran a script in a stylesheet. Blood disables those scripts by design.

The audit covers a fixed set of cases. [Separate input tests](docs/25-embedded-objects-encoding.md) found eight differences when a carriage return appeared inside a token. See [STATUS.md](STATUS.md) for coverage and limits.

## Where to look

| What | Where |
|---|---|
| Progress and numbers | [STATUS.md](STATUS.md) |
| All reports, in order | [docs/README.md](docs/README.md) |
| The Blood port | [src/wmicport/](src/wmicport/) |
| Earlier COM spikes | [spike/](spike/) |
| Scripts | [tools/](tools/) |

## Run it

The reference project has no license file. Its alias and help assets come from Microsoft metadata. This repository excludes those assets. `tools/fetch-reference.ps1` clones the reference into `.ref/`, which Git ignores.

1. Install the Blood toolchain (v0.0.23) to `C:\tools\blood`, or set `BLOOD_HOME` to the folder that holds `blood.exe`.
2. Install Visual Studio C++ build tools (the linker). `tools/blood.ps1` loads `vcvars64.bat`.
3. Fetch the reference: `pwsh tools/fetch-reference.ps1`
4. Build and test everything: `pwsh tools/test-all.ps1`

Single commands:

```powershell
pwsh tools/blood.ps1 check
pwsh tools/blood.ps1 test
pwsh tools/blood.ps1 build -o C:\projects\wmic-blood\out\wmicport.exe
.\out\wmicport.exe live .ref\wmic\assets "os get Caption,Version" $env:COMPUTERNAME
```

## Layout

```
docs/    reports 01-17 (research, spikes, port results)
src/     the Blood package "wmicport"
spike/   the first COM spikes (07, 08), kept for history
tools/   build, test, fetch and compare scripts
```

The Blood tests live under `src/wmicport/`. The reference-backed cases are run by the `help`, `session` and `render` modes of the executable. The live check is `tools/compare-live.ps1`.

## Differential against the real WMIC

`pwsh tools/test-all.ps1 -Real` runs 1,010 read-only command lines through Microsoft's `WMIC.exe` (the unsupported `wmic_dlc.zip` package, installed first) and through the port, and fails on unexplained differences. See the [original baseline](docs/18-real-wmic-differential.md) and [current audit](docs/21-provider-shell.md). Stage five trusted Microsoft stylesheets with `pwsh tools/stage-ms-xsl.ps1 -Source <directory>` for format retries. The script leaves Windows unchanged. After staging, run `py -B tools/check-ms-captures.py` to run 13 Microsoft checks independently of Rust.

## Parity audit

For an interactive session, run `& .\out\wmicport.exe shell .ref\wmic\assets '' $env:COMPUTERNAME .ref\ms-xsl` in PowerShell 7. Type `quit` to exit.

For the full suite, collect [object and encoding probes](docs/25-embedded-objects-encoding.md), [class and DNS results](docs/23-native-effects.md) with [both private adapters](docs/24-multi-adapter.md) and [native timing results](docs/22-native-timing.md) first. For all 2,278 rows, prepare the [private paired guest results](docs/21-provider-shell.md) for the current executable. Without them the audit lists the deferred rows separately. Stage the Microsoft stylesheets first, then run `pwsh tools/test-all.ps1 -Audit -Real` with Cargo and the Windows Python 3 launcher. The [latest audit report](docs/21-provider-shell.md) describes the comparisons and known gaps. Live tests create and remove a temporary user variable and a loopback ping process. The audit also checks interactive decisions against a second temporary user variable. It does not flush DNS or change a live class.

Use `/interactive:on` before a target to request confirmation. Class-level set and delete apply to the WMI schema. Use only a disposable class for write tests.

## Live schema help and formats

```powershell
$port = '.\out\wmicport.exe'
& $port live .ref\wmic\assets 'class Win32_OperatingSystem assoc /resultclass:Win32_ComputerSystem' $env:COMPUTERNAME .ref\ms-xsl
& $port live .ref\wmic\assets 'class Win32_Process call Create /?' $env:COMPUTERNAME
& $port live .ref\wmic\assets 'path Win32_OperatingSystem get Caption /?' $env:COMPUTERNAME
& $port live .ref\wmic\assets 'os get Caption,Version /format:rawxml' $env:COMPUTERNAME
& $port live .ref\wmic\assets 'os get Caption /format:".ref\wmic\tests\fixtures\xsl\parameters.xsl":"greeting=hello"' $env:COMPUTERNAME
```

Pass the staged stylesheet directory for native class association markup. Omitting it retains the earlier table view. The capture audit uses local loopback reads for node lists and compares the exact Windows caption. See the native report for coverage limits.

Use `/format:xml` for a colored HTML view and `/format:rawxml` for the XML document. The `mof` format produces WMIC-style HTML markup. The `htable` and `hform` formats produce a table and a form. Use a local UTF-8 stylesheet for custom transformations. The port disables scripts, imports and secondary documents.
