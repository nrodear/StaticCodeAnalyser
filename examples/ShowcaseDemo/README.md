# ShowcaseDemo - SCA findings and reDelphix code actions

A small VCL order manager (Delphi 12/13, Win32/Win64) that is written to be
**scanned, not shipped**: seven units with about 190-290 findings of the
Static Code Analyser (SCA), plus the load-test unit `uShowcaseMonster.pas`
(about 3,000 lines, not part of the video) with 108 more findings
(337 with `MinConfidence=low`) and 100 compiler hints and warnings that
all have an editor help. Every rule that Delphi code in a project can
show has at least one finding (all but SCA175, see the German script,
appendix B); DFM, project, configuration and encoding rules are shown only
where the form or the files already give a finding. For each of the 94
reDelphix quick fixes of the fix table, their 8 second entries and the 6
provider actions there is at least one finding where the action is offered,
and each of the 10 code actions without a finding has a spot. It is the
material for the demo video; the German script is [DREHBUCH.md](DREHBUCH.md).

The code compiles (warnings and hints are expected and part of the show),
but the bugs are real: the application is not meant to run against a
database.

## Files

| File | Content |
|---|---|
| `ShowcaseDemo.dpr` / `.dproj` | VCL application (Win32 + Win64) |
| `uOrderModel.pas` | customers, orders, items, export attributes, exporters, statistics |
| `uPriceCalculator.pas` | prices, discounts, taxes, vouchers, invoice and delivery note |
| `uOrderRepository.pas` | FireDAC data access, cache, export thread, night job, order service sync |
| `uLegacyImport.pas` | "old" CSV import (2006 style, UTF-8 with BOM: tabs, keyword case, Trojan Source characters, inline assembler, DOS records) |
| `uOrderForm.pas` / `.dfm` | main window (the DFM rules) |
| `uOrderStatus.pas` | order status texts - a unit without a header comment (SCA143) |
| `uOrderEvents.pas` | a placeholder unit that was never filled (SCA092) |
| `uShowcaseMonster.pas` | load test for the editor (light bulb, markers, scrolling): about 3,000 lines with 108 SCA findings (89 with an editor help) and 100 compiler messages with an editor help (H2443, H2164, W1035, H2219, H2077, W1010, W1000, W1036, W1050, W1057, W1058), the same on Win32 and Win64 |

## Open and scan

1. Open `ShowcaseDemo.dproj` in Delphi 12 or 13 (the IDE recreates the
   missing `ShowcaseDemo.res`). Build once if you like.
2. Analyser settings (`%APPDATA%\StaticCodeAnalyser\analyser.ini`):
   in `[Rules]` `Profile=strict` (IDE plugin: `IdeProfile=strict`),
   `MinSeverity=hint` (IDE plugin: `IdeMinSeverity=hint`) and
   **`MinConfidence=low`**; in `[Detectors]` **`UsesCheck=1`**. `strict`
   adds the convention rules that the `default` profile leaves out
   (SCA099, SCA101, SCA117, SCA126); `low` is needed for the formatting
   rules SCA061/063/064/069/076/079, which the engine reports with low
   confidence. The unused-uses check SCA007 is opt-in: the IDE plugin
   reports it only with `UsesCheck=1`, in every profile including
   `strict` (without it the IDE shows the 10 SCA007 findings less, 616
   instead of 626 - 280 instead of 289 without `uShowcaseMonster.pas` -
   and the SCA007 code actions have nothing to offer).
   The CLI switches it on by itself with `--profile strict`.
3. Scan the project or the folder. CLI equivalent (the CLI reads
   `MinConfidence` from the same ini):

   ```powershell
   StaticCodeAnalyser.d12.exe --path examples\ShowcaseDemo --full --profile strict --min-severity hint --report-html demo.html
   ```

Findings counted per profile and confidence floor (CLI run as above; the
IDE plugin shows the same with `UsesCheck=1`):

| Profile / MinConfidence | medium | low | without `uShowcaseMonster.pas` |
|---|---:|---:|---:|
| `default` | 300 | 591 | 197 / 259 |
| `default` with `UsesCheck=1` | 310 | 601 | 206 / 268 |
| `strict` (for the video) | 335 | 626 | 227 / 289 |

Measured 2026-12-18 (the last column 2026-12-11, unchanged); this
includes the two SCA218 findings in `uOrderForm.pas` (lines 215 and 224)
and one SCA164 for each of their routines, which nothing calls. With
`MinConfidence=low` `uShowcaseMonster.pas` adds 229 findings, mostly
unused or needlessly public members of its many small classes (SCA052 183,
SCA050 32, SCA148 9).

## Profile `showcase` - the rules a developer fixes

`strict` shows everything the engine can find, which is right for the
video but not for a first look at your own code. The project therefore
carries its own profile in `.sca\profiles.json`: **`showcase`, 30 rules**
that hold up on foreign code. They were picked by a measurement in
November 2026: up to 15 findings per rule, drawn from scans of about
24,000 open-source Delphi and Lazarus files, judged by the question
"would a developer change this?". A rule is in the profile when at most
30 % of its findings were false alarms, or when it fired so rarely that
the sample held no false alarm at all. Security and leak rules with many
false alarms on foreign code (SQL injection, memory leaks, empty
`except`, weak hashes) are left out on purpose - in the demo they are
real, on other code most of their findings are not.

The profile is read from the scan root, so it is there without any
setup when the scan starts at this folder or project:

```powershell
StaticCodeAnalyser.d12.exe --path examples\ShowcaseDemo --full --profile showcase --min-severity hint
```

In the IDE plugin it appears for the active project `ShowcaseDemo`.
With the factory settings (`MinConfidence=medium`, no `UsesCheck`) it
reports **50 findings** (9 errors, 12 warnings, 29 hints) from 22 of the
30 rules - 24 of them (7 errors, 10 warnings, 7 hints) in the seven demo
units, 26 in `uShowcaseMonster.pas`. The other eight stay silent here: SCA032/034 (DFM) and
SCA201 (`.ini`) have no spot in the demo, SCA134/135/163 report here
only with `MinConfidence=low`, SCA165 only checks suppressions of rules
that are active, and SCA175 has no example that compiles. To run the same selection on another project,
copy `.sca\profiles.json` next to that project.

## Reset

Every code action edits the sources. To start over:

```powershell
git checkout examples/ShowcaseDemo
```

## Notes

- The repository self-scan (`--path <repo>`, profile `strict`) sees the
  demo on purpose; refresh the local self-scan baseline after merging.
- Build output goes to `..\..\Output\ShowcaseDemo\`, so nothing lands in
  `examples\` (the release script zips that folder).
- Do not rename the folder or the files to `*Demo.pas`, `*Sample.pas`,
  `demos\`, `samples\` or `tests\`: the engine's fixture filter hides such
  files in the `default` profile.
