# Release 0.9.19.2 — Project files that agree, filter injection, and a command line for Linux

🇩🇪 [Deutsche Fassung](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.19.2.md](docs/releases/v0.9.19.2.md)
([deutsch](docs/releases/v0.9.19.2_de.md)).

- **Project files that agree.** Eight new rules, SCA209-SCA217, check
  that the `.dpr`, the `.dproj` and the form files name the same forms,
  frames, ancestors and units, and that a form unit has its
  `{$R *.dfm}`. Most of them run in project and project-group scans
  only; SCA213 runs in every scan.
- **SCA218 DataSetFilterInjection.** A `TDataSet.Filter` built from
  unquoted input is reported, with reDelphix fixes: mask with
  `QuotedStr`, force a number, or copy a template to the clipboard.
- **`SCA.CLI.exe`:** the command line as a console program without VCL,
  for Win32 and Win64, in the release archive next to the standalone EXE.
- **Linux in a container.** The command line now builds for Linux x64
  and ships as a Docker image in the release asset
  `static-code-analyser-0.9.19.2-docker.tar.gz` (`docker load`). Since 2026-12-20 also on
  Docker Hub: `docker pull nrodear/static-code-analyser:0.9.19.2`, and
  as a plain binary without Docker in `StaticCodeAnalyser-v0.9.19.2-Linux64.zip`.
- **Less memory, honest aborts.** Large folder scans need much less
  memory. A scan that runs out of it ends with exit 99 and no report,
  instead of a partial result.
- **In the IDE:** fuzzy search and kept column widths in the main list,
  a file findings panel that matches it, DFM findings that open the DFM,
  and umlauts that fold again in every search box.
- **0.9.19.1 shipped without notes:** SCA206 and SCA207, SCA193 limited to
  look-alike letters, and profiles that come with the project. See the
  full release notes.

---

# Previously — Release 0.9.19 — Fixes at the finding, Lazarus in the scan, and a baseline that counts

🇩🇪 [Deutsche Fassung](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.19.md](docs/releases/v0.9.19.md)
([deutsch](docs/releases/v0.9.19_de.md)).

- **reDelphix: repair a finding where you read it.** This new feature
  of SCA offers quick-fixes for 96 rules in the light bulb and the finding's
  context menu, plus nine code actions at the caret, in English, German
  and French. Every action re-checks the editor buffer first and writes
  one undo step, never into a file. The Setup always installs it with the
  plugin, for Delphi 12 and for the 32-bit and 64-bit IDE of Delphi 13.
- **GetIt is suspended for 0.9.19: if you use GetIt, take the Setup.** The
  Setup now installs a set of four packages per IDE instead of one BPL,
  and that set cannot be installed through GetIt. Run the new Setup over
  v0.9.18: it removes the old plugin, also a GetIt install, and says so.
  Its folder goes to the front of the IDE's PATH setting; uninstalling
  removes only that entry. reDelphix comes along, so an installed plugin
  keeps its quick-fixes and `Ctrl+Alt+F`.
- **Sonar settings and the connection check are gone. SCA writes the
  file, `sonar-scanner` sends it. The switches `--sonar-test`,
  `--sonar-init`, `--sonar-host`, `--sonar-token`, `--sonar-project`,
  `--sonar-branch`, `--sonar-insecure` and `--sonar-config` are removed,
  so a pipeline call with one of them fails. `sonar-scan.ps1` and
  `sonar-upload.ps1` are gone too: call `sonar-scanner` yourself, see
  [sonarHowto.md](sonarHowto.md). `[Sonar]` and `[SonarTokens]` in
  `analyser.ini` are ignored and can be deleted.**
- **Lazarus and Free Pascal are a real scan target.** `--dialect=fpc` or
  `auto`, `.pp`/`.lpr` units, `.lfm` forms, `.lpi`/`.lpk`/`.lpg` as
  project scope, `[Scan] Dialect` in `analyser.ini`.
- **Baselines count.** Each entry covers at most one finding, and the
  CLI, GUI and IDE mark the same findings as new. **Breaking for CI
  gates:** findings that one entry used to hide show up as new.
- **A mistyped profile stops the run.** An unknown name in `--profile`
  or `[Rules] Profile` ends the CLI with exit 99 instead of silently
  running all rules. A custom profile must exist in the `profiles.json`
  of the account that runs the CLI, also on a build agent.
- **Seven new rules, 205 in total:** wrong `ParamByName` names, hardcoded
  IP addresses in code and `.ini` files, `not` and `and` before a
  comparison, a `for` loop one index too far, and a function name used
  in place of `Result`. SCA202, SCA203 and SCA205 can report Error.
- **Rules read more and claim less.** SCA001 gets the `proven-leak` level
  as its only Error, SCA007 really runs in the CLI, SCA125 reports for
  the first time, SCA005 and SCA059 check every `Format` call, and forms
  with `PopupMenu = dm.Pop` are no longer skipped. SCA108 drops to
  Warning, and SCA108 and SCA136 no longer claim more than the code can
  cause.
- **German and French throughout.** The long descriptions of all 205
  rules exist in German and French, the user interface was reviewed in
  both languages, fixed finding messages appear in the UI language (SARIF,
  reports and baselines keep the English text), and HTML reports are
  labelled in the language they were generated in.
- **Reports you can rely on.** SARIF URIs are valid URIs, CSV fields are
  safe against formula injection, report files are written atomically,
  and `--diff`/`--branch` always write the requested report.
- **Sonar export that fits the server.** Every issue matches a file and
  a line SonarQube knows, and capped findings are exported. The impact
  of a rule follows the findings of the run. Existing projects see
  issues appear and move.
- **In the IDE:** new installations open the overlay below the finding
  line (an existing `analyser.ini` from the template still says
  `OverlayPosition=sameline`; change it to `below`), and the action menu
  is half as wide with nothing lost.
- **CLI and custom rules:** a relative `--path` works with
  `--branch`/`--diff`, output redirected from cmd.exe reaches its
  target, and custom rules show their `fix-hint`.
- **Documentation follows the code.** README and manuals lost dead paths,
  keyboard shortcuts that no longer exist and outdated numbers, and the
  examples on the rule pages report what they show. The pre-commit hook
  and the MSBuild example let failing scans through: replace copied
  versions.

---

# Previously — Release 0.9.18 — Error means proven, a baseline that holds, and one findings report

🇩🇪 [Deutsche Fassung](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.18.md](docs/releases/v0.9.18.md)
([deutsch](docs/releases/v0.9.18_de.md)).

- **Error means proven.** Finding severity is now capped by the
  detector's confidence in that specific finding: only high-confidence
  findings report at `error`. On the reference corpus this cuts the
  error-tier false-positive rate from ~32 % to ~4 %. **Breaking for CI
  gates** that count old error totals — opt out with
  `[Rules] EvidenceTiering=0`.
- **The engine now parses what the compiler compiles.** Inactive
  `{$IFDEF}` branches are skipped and `{$I}` include files are read for
  their `{$DEFINE}` effect — by default. ~15,000 double-branch phantom
  findings disappear from the reference corpus. Opt-outs:
  `--no-ifdef-aware`, `--no-include-defines`, `--define`.
- **A baseline that holds.** The GUI and the IDE plugin now match on
  the context hash like the CLI; the match key carries file and rule,
  so one baseline entry can no longer silence findings across the whole
  scan (worst case measured: 38.6 % of the corpus — now 6.1 % with
  `PathInFingerprint`, 27.4 % without); re-tuning a metric threshold no
  longer changes finding identities; and `--write-baseline` writes
  JSON that strict parsers accept.
- **One HTML findings report instead of three**, at roughly half the
  size (computed from the emitted markup): the workbench page — search, chips, top lists, sortable
  columns, a side drawer with source excerpt and per-rule
  documentation, pinned headers, and a date-stamped file name
  (`sca_codereview_YYYY-MM-DD.html`). The CLI's `--report-html` is a
  different, unchanged report.
- **A rule catalog to hand out:** the detector info export writes a
  self-contained HTML page listing all 198 rules with docs, examples
  and config keys.
- **Over thirty rules report less noise** — each fix a claim the rule
  could not support, none a loosened threshold — and the parser no
  longer swallows the `else` of a `case` ending in an `if`.
- **CLI hardening:** a value on a boolean switch is now a parse error
  (`--full=false` used to turn the switch ON), and runs without a
  console no longer die on their first output line.
- **Rule-set profiles you can shape**, plus two new rules about
  interface GUIDs (missing GUID, duplicated GUID), plus a filter
  dropdown that no longer freezes after the first selection.

---

# Previously — Release 0.9.17 — Delphi 13, a report that renders again, and an INI that keeps its comments

🇩🇪 [Deutsche Fassung](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.17.md](docs/releases/v0.9.17.md)
([deutsch](docs/releases/v0.9.17_de.md)).

- **Delphi 13 is supported**, 32-bit and 64-bit IDE. Delphi 13 is the
  first version to ship a 64-bit IDE, and it will never load a 32-bit
  BPL - it gets its own build in its own folder, registered under
  *Known Packages x64*. Nothing is written that cannot be loaded: every
  entry checks first whether that IDE is really installed. Delphi 12
  stays 32-bit - it has no 64-bit IDE and ships `designide` for Win32
  only.
- **The HTML report renders again on large code bases.** It needed
  8.4 GB on the reference corpus and ran out of memory; it now needs
  62 MB. Two further silent failures of the same page are fixed with it.
- **`analyser.ini` keeps its comments.** Saving the options dialog used
  to erase the file's entire documentation. Four writers touch that
  file, not one; all four were changed.
- **An edited finding line drops its marker** - it is no longer painted
  over text it no longer matches. One display defect less, too: the
  overlay drew into the editor from a timer and produced a second,
  counter-moving caret.
- **Sonar export:** downgraded findings can be kept out of the report.
- **Encoding:** 743 files carried UTF-8 without a BOM and were read as
  ANSI. All of them have a BOM now, and a gate keeps it that way.

---

# Previously — Release 0.9.16 — A quiet clipboard, honest filters, and a text-only hint

🇩🇪 [Deutsche Version](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.16.md](docs/releases/v0.9.16.md)
([deutsch](docs/releases/v0.9.16_de.md)).

- **The clipboard belongs to you again.** Selecting a finding row no
  longer overwrites your clipboard by default. `[UI] ClipboardOnClick`
  chooses: nothing (default), a compact Jira mini issue, or the full
  Claude AI prompt as before. The deliberate gesture — *Copy AI prompt*
  in the right-click menu, now also in the IDE dock — always works and
  copies the row you clicked. The prompt's code snippet can no longer
  be stale after you fixed the file.
- **Filters tell the truth.** Scans start on "All"; the severity
  dropdown only offers entries with visible hits; and when *show only
  new findings* hides everything, the status line says
  `4 hidden by baseline` instead of looking broken. Colour scheme
  changes recolour existing marks immediately.
- **New: the text-only annotation hint.** Fourth entry in the marker
  colour scheme: one transparent line (badge + rule name, no background
  fill — selection stays visible behind it) permanently at the finding
  line, instead of the overlay window. Click the text to dismiss.
  Bright/Gray/Subtle keep the full overlay, unchanged.
- Plus the full export/Sonar audit: `--fail-on` no longer hides read
  errors, `--custom-rules` actually fires, baseline refreshes no longer
  destroy the baseline, JSON exports lost their BOM, and the release
  ZIP ships `rules/sca-rules.json` so the Sonar export is valid as
  shipped.

---

# Previously — Release 0.9.14 — A grey dark mode, and a safer IDE hand-off

🇩🇪 [Deutsche Version](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.14.md](docs/releases/v0.9.14.md)
([deutsch](docs/releases/v0.9.14_de.md)).

A small follow-up to 0.9.13, driven by what that release got wrong.

- **The dark mode is finally grey.** Two causes: the palette was one
  notch too dark (`#181818` reads as black), and — the real one — the
  background never came from the colour table at all. Under an active
  VCL style the form background is painted from the style's *bitmaps*,
  and those carry 109,171 opaque `#000000` pixels in stock Windows10
  Dark; the panels above keep the default `ParentBackground` and let
  it through. The style generator now lifts every one of those pixels
  to the chrome tone.
- **Opening a finding no longer types into your code.** The IDE route
  used to press Ctrl+G and type the line number; a busy IDE swallows
  the shortcut, and the digits landed as text in line 1 of the file.
  That path now only *opens* the file — instantly, and without
  claiming a line it did not jump to. Line jumps stay where they work:
  external editor (`%line%`), the `.dfm` viewer, and the IDE plugin.
- **"Apply quick fix" left the grid's right-click menu**; the action
  remains on <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>F</kbd>.

---

# Previously — Release 0.9.13 — The baseline finds its home

🇩🇪 [Deutsche Version](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.13.md](docs/releases/v0.9.13.md)
([deutsch](docs/releases/v0.9.13_de.md)).

A big release: baselines, a new rule, and the standalone EXE catching up.

- **Baselines live in a `.sca` folder now** next to the project/group,
  resolved identically by CLI, EXE and plugin; `--baseline-scan y`
  fails hard (exit 99) in CI when no baseline exists. The
  show-only-new toggle sits in both hamburger menus and offers to
  write a missing baseline on the spot. Opt-in
  `[Baseline] PathInFingerprint=1` disambiguates same-named files.
- **New rule SCA196 `ManagedResultUninit`**: `Result` read before
  first write for managed return types — the hidden-var-parameter trap
  W1035 never warns about. 49/49 corpus findings verified as real bugs.
- **`SCA040`/`SCA042` were dead in production** (ran before the
  event-binding build-up) — revived and corpus-hardened; a wave of
  detector FP fixes alongside (literal blanking in 16 detectors,
  DataModule false-swarm, loop mis-attribution, `SCA101` finally sees
  next-line branches).
- **The EXE catches up with the plugin**: keyboard triage with a
  byte-faithful file editor, tile filters, honest sorting, window
  persistence, external-editor support, crash diagnostics.
- **Dark mode is "SCA VSDark" now** — the VS Code Dark Modern palette
  instead of pitch-black Windows10 Dark.

---

# Previously — Release 0.9.12 — The panel keeps up

🇩🇪 [Deutsche Version](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.12.md](docs/releases/v0.9.12.md)
([deutsch](docs/releases/v0.9.12_de.md)).

A small release, one day after 0.9.11.

- **The file-scan panel follows the mouse now**: wheel and click navigate
  the editor with a 50 ms settle delay — before, the wheel moved the
  selection and the editor did not follow at all. The list itself stopped
  being sluggish (a COM call per drawn cell, now cached).
- **`SCA054` reports single-line routines again** — the v0.9.11 source
  check counted the signature as a use when it shared the line with
  `begin`. Baselines may gain a few findings back; those are real.
- **`WatchMode` can no longer stack workers**, and selecting a finding no
  longer writes the clipboard thirty times a second.
- **`package-release.ps1`** sweeps stale zips and its tag guard actually
  fires now.

---

# Previously — Release 0.9.11 — Repairs

🇩🇪 [Deutsche Version](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.11.md](docs/releases/v0.9.11.md)
([deutsch](docs/releases/v0.9.11_de.md)).

A fix release, one day after 0.9.10. No new rules, no new features.
Everything here is a false positive proven on the reference corpus, a
regression that crept in with 0.9.10, or a version number that had quietly
stopped being true.

- **Scrolling in the IDE plugin is quick again.** Three causes: the gutter
  bracket added in 0.9.10 asks for *every* line where the code area leaves
  early for unmarked ones; continuation lines are marks now, so a block over
  21 lines turns one marked line into twenty-one; and every scroll event
  forced a full repaint on top of the one the editor already performs — now
  coalesced through a 90 ms settle timer.
- **Every cell of the findings grid was painted twice** — the renderer draws
  everything itself, but `DefaultDrawing` was never switched off.
- **`SCA028` no longer reports two kinds of non-finding**: an event
  explicitly cleared with `nil`, and a handler that only *seems* missing
  because the ancestor class name exists in two units (skia4delphi carries
  `TfrmBase` in both its VCL and its FMX sample tree).
- **`SCA054` asks the source before claiming a parameter is never read.** The
  AST text it counted against is a lossy approximation — an index expression
  on an assignment's left side and arguments behind an `as` cast never appear
  in it.
- **`SCA099 IfElseBegin` joins the `style` profile**, where the other six
  convention rules already were.
- **The IDE plugin no longer announces itself as v0.9.8.**

---

# Previously — Release 0.9.10 — One finding per block, a quieter default

🇩🇪 [Deutsche Version](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.10.md](docs/releases/v0.9.10.md)
([deutsch](docs/releases/v0.9.10_de.md)).

A small release, tagged the same day as 0.9.9. **No rule gained or lost a
finding** — the reference corpus stays at exactly **560,964** across all
**141** rules that fire, checked rule by rule rather than on the total. What
changed is *how* findings are reported.

- **`SCA021` names the real line range** (`lines 513-533, 8 matched
  lines`). The message is part of the SARIF fingerprint, so every `SCA021`
  finding looks new against an existing baseline — **re-write your
  baseline**. That is also why this is a new version and not a re-publish
  of 0.9.9.
- **The `default` profile is quieter.** Six pure-convention rules — 45.4 %
  of all findings on the corpus, all of them correct — moved to a new
  `style` profile. `strict` still means everything.
- **The IDE draws the range bracket in the gutter**, and it is visible now:
  the cap grew rightwards from a right-aligned two-pixel bar, so it landed
  on top of itself and seven pixels outside the gutter.
- **A suppression marker inside a finding's range counts**, both as a match
  and as consumed — the migration step 0.9.9 asked for is gone.
- **`--parallel` says when it declined** instead of quietly going serial.
- **Two published numbers in the 0.9.9 notes were wrong** and are corrected:
  the error tier is **2,134**, not 2,172, and the rule roster grew **166 →
  195**, not 183 → 195.

---

# Previously — Release 0.9.9 — Fewer false positives, two project-scope rules

🇩🇪 [Deutsche Version](RELEASE_NOTES_de.md) · 🇫🇷 [Version française](RELEASE_NOTES_fr.md)

Full release notes: [docs/releases/v0.9.9.md](docs/releases/v0.9.9.md)
([deutsch](docs/releases/v0.9.9_de.md)).

This cycle the tool learned to report **less**. On the 12,800-file
reference corpus the finding count fell from **645,622 to 560,964 —
84,658 fewer (−13.1 %)**, with no true positive knowingly lost. The rule
roster grew from 166 to **195 rules**.

- **−84,658 findings**, in seven separately measured and gated increments.
- **`SCA194` / `SCA195`** — files that are not part of the project, and
  units the project compiles without listing. Both need a project-wide
  view, so they run only in a project or project-group scan.
- **Rule pages now state what a rule deliberately does *not* report.**
- **`SCA080` no longer flags `Break`** — following that hint turned search
  loops into full scans and `while True` loops into infinite ones.
- **The CLI states its active rule set on every run**, including where the
  profile came from. It used to stay silent when the profile came from
  `analyser.ini`, and an unexpected `ide-fast` there looks exactly like a
  broken build.

There is **no version 0.9.4** — it was skipped. v0.9.5 through v0.9.7 had
shipped without release notes; the CHANGELOG now covers them.

---

# Previously — Release 0.9.8

## 2026-06-08 / 2026-06-09 update — Hardening v3/v4 + FP-Reduction

- **DFM Resource-Wrapper format (`$FF $0A $00`) supported** — GExperts'
  83 DFMs went from 0 to 1.084 findings. JVCL DFM-coverage roughly doubled.
- **AST `Destroy` reentrancy bug** fixed — `EInvalidPointer`/SARIF SCA006
  on `gAstFileCache.Evict` after first file in a scan eliminated.
- **`uFixHint` Memoize-Cache** — fixes Win32 `EOutOfMemory` in the IDE
  plugin's `HighlightAllFindingsInFile` on large scans (≥100k findings).
- **scan.log Phase-Tracking + skip-log** — every `Analyseabbruch:`
  finding now reveals the last successful phase + current file; ignored /
  excluded files appear with a reason instead of disappearing silently.
- **FP-Reduction Sprint** — self-scan FPs in `SCA017 DebugOutput`,
  `SCA070 CommentedOutCode`, `SCA019 TodoComment` and `SCA005
  FormatMismatch` reduced by ~80% (67 → 12 across the three style
  detectors). Side-fix: `FreeAndNil(Self.Field)` with `Self.`-qualifier
  is now recognised as freeing.
- **Configuration** — `[Detectors] MaxLineLength` and `MaxCaseBranches`
  added.

## Earlier in 0.9.8 cycle

13 commits since v0.9.7. Phase 1 of
`Konzept_ScannerQualitaet.md` is complete
(6/6 quick-wins); Phase 4 has begun with the A.3-Minimal cross-unit
visibility check. A multi-persona review (Architecture + Security +
Performance) hardened the code along the way.

## Highlights

- **`--time-detectors` Markdown report** — per-detector cumulative
  wall-time + call count.
- **Test-fixture auto-detection** — findings from `uTest*.pas` /
  `*Sample.pas` / `*Demo.pas` / test/samples/demos/resources directories
  are filtered out in `default` and `selftest-quiet` profiles. Repo-root-
  anchored against silent-drop attacks.
- **SCA165 `UnusedSuppression`** — `// noinspection X` markers that
  never suppressed a finding are themselves flagged.
- **Golden-corpus FP-regression suite** — 5 historical FP reproducers,
  PowerShell runner, CI-ready exit code.
- **SARIF + Baseline `contextHash/v1`** — SHA256 over a whitespace-
  normalised ±3-line snippet. Baselines survive small refactors.
  Backward-compatible with legacy baselines.
- **Confidence audit (35 kinds → `fcMedium`)** — heuristic / metric /
  style / DFM-schema / no-data-flow-security kinds tagged. Per-kind
  justifications alongside the values in `KindDefaultConfidence`,
  [`SCA.Engine/sources/Common/uSCAConsts.pas`](SCA.Engine/sources/Common/uSCAConsts.pas).
- **A.3-Minimal: SCA052 cross-unit reactivated** — `gSymbolRefIndex`
  is now consulted for `fkUnusedPublicMember`. Spot-check shows 44 %
  of cross-unit methods correctly recognised; 56 % follow-up scope
  documented in `Konzept_ScannerQualitaet.md §A.3+`.

## Security hardening (multi-persona review)

- **`// noinspection All`** excludes security-critical kinds
  (`fkHardcodedSecret`, `fkSQLInjection`, `fkCommandInjection`,
  `fkDfmHardcodedDbCreds`, `fkDfmSqlFromUserInput`,
  `fkInsecureCryptoAlgorithm`, `fkUnusedSuppression`). Single-marker
  backdoor bypass mitigated.
- **`ParseMarkerLine`** uses `TDetectorUtils.ScanCodeLine` — string-/
  block-comment-context-aware. Markers inside string literals no longer
  treated as active.
- **Baseline JSON** hardened with `MAX_BASELINE_ENTRIES = 1_000_000`
  and `MAX_FINGERPRINT_LEN = 256` against OOM attacks.

## Performance

- **`gFileTextCache` lives through the post-scan phase** — Suppression,
  ContextHash and SARIF/baseline output reuse the warm cache instead
  of re-reading every file. Eliminates ~191k redundant `LoadFromFile`
  + UTF-8 validations per real-world scan.
- **`TFileTextCache` is mtime-aware** — stale entries auto-invalidate.
- **`uVisibilityCheck`** caches `AllUnitMethods` + memoises
  `DescendantsOf` per unit instead of per-public-member.

## Migration

No breaking changes. Existing baselines work as-is (matched via legacy
fingerprint); new baselines additionally carry `contextHash`. Detector
authors with `F.Confidence := xxx` after `SetKind` should migrate to
the new `SetKind(K, AConfidence)` overload — the old pattern still
works.

## Commit log

```
1e7e193  fix(cache):       mtime-aware cache-invalidation
2b723f7  fix(build):       IsTestFixturePath impl signature
120894a  fix(review):      9 review findings (Sec + Perf + API)
e18323d  refactor:         Clean-code fixes (DRY, SRP, naming)
3054630  fix(visibility):  A.3 OwnUnit path + roadmap update
0ab0bf4  feat(visibility): A.3-Minimal — gSymbolRefIndex for SCA052
a8c7c35  feat(confidence): A.1 audit — ~35 kinds as fcMedium
91ae2ec  feat(baseline):   C.2 SARIF contextHash + baseline match
7b957a8  test(corpus):     C.1 Golden-corpus + runner
c0234d7  feat(suppression):C.3 Unused-suppression tracking (SCA165)
57a0b06  feat(filter):     A.2 Test-fixture auto-detection
1b5a145  fix(perf):        gDetectorTimings in interface section
79b4f56  feat(cli):        --time-detectors flag
```
