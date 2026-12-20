# Changelog

All notable changes to this project are documented here. Format
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [Unreleased]

### Added - Docker

- **Image on Docker Hub** - `docker pull ngerlach/static-code-analyser:0.9.19.2` (also `:latest`), the same image as the release asset `static-code-analyser-0.9.19.2-docker.tar.gz`. The composite action and the GitLab template default to `docker.io/ngerlach/static-code-analyser:latest` (before: `ghcr.io/nrodear/...`, where no image was ever published); `docker-publish.yml` pushes to Docker Hub with the secrets `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`. Guide: [docs/docker.md](docs/docker.md).

### Added - new rules

- **SCA219 IdeNotifierExceptionEscape (Warning, Bug; profiles default, strict, bugs-only)** - in units that use `ToolsAPI`, a method of a notifier class (IOTAIDENotifier, IOTACompileNotifier, INTAEditServicesNotifier, INTACodeEditorEvents and 30 more interfaces) that implements one of its events and contains a call, constructor, `as` cast or `raise` outside a catch-all try..except. An exception that leaves such a callback aborts the IDE operation; after a build Delphi 12 reports `[Fatal Error] No mapping for the Unicode character exists in the target multi-byte code page` for every project. try..finally alone does not count; empty bodies and plain assignments are not reported.
- **SCA220 StrictUtf8FileRead (Hint, Bug)** - `LoadFromFile`/`LoadFromStream`, `TFile.ReadAllText`/`ReadAllLines`, `TStreamReader.Create` or `TMemIniFile.Create` with `TEncoding.UTF8` outside try..except: `TEncoding.UTF8` raises `EEncodingError` for any UTF-16 or ANSI file. No editor help - reading without an encoding treats UTF-8 without BOM as ANSI, so no one-line replacement keeps the meaning.
- **What SCA219/SCA220 change for a CI gate** - both run in `default` and `strict` without configuration; SCA219 also runs in `bugs-only`. SCA219 adds Warnings only in IDE-plugin code (`--fail-on warning` can go from 0 to 1 there); SCA220 reports Hints only, `--fail-on warning` stays as before.

### Added - IDE plugin

- **Editor helps for Delphi compiler messages (UI element `CompilerMessages`, on by default; `Element.CompilerMessages=0` switches it off)** - after every compile the plugin reads the Build tab of the message view (clipboard saved and restored, excluded from the clipboard history), resolves the file names through the project modules and keeps the messages per file. At the reported line the light bulb and the editor context menu offer a reDelphiX fix: **H2443** adds the missing unit at the start of the uses clause of that section; **H2164** removes the unused local variable; **W1010** adds `reintroduce` (or `override` when the virtual base with the same signature is proven in the same file); **W1035/W1036** initialise `Result` or the variable at the start of the routine; **W1000** replaces the deprecated call when the replacement is unambiguous (otherwise a hint only); **H2219** removes the unused private method with its body; **W1050** switches to `CharInSet` (marked as changing behaviour); **H2077** removes an assignment of a literal; **W1057/W1058** make the string conversion explicit. `{$WARN ... OFF}` around the line is offered in the context menu only, for W1000, W1020, W1035, W1050, W1057 and W1058 (measured: it has no effect for W1010 and W1036, nor for W1035 in a local routine or anonymous method). Checked against real D13 messages of all name forms (qualified and generic names, property accessors, operators, for-in, `&`-escaped names, local routines, anonymous methods, `{$I}` in the routine).
- **Compiler messages never become findings** - they use their own channel: not in the findings list, SARIF, baseline, HTML or counts. The same edit offered by SCA and by the compiler appears once; different edits show their origin (dcc or SCA). A message whose line text no longer matches after editing shows as "outdated - compile again". Message texts are read in German and English; other IDE languages get only the fixes that need no argument from the text.
- **E2003 with units from DelphiCodeCompletion (`[UI] DpccKnowledge`, default `1`)** - with the `CompilerMessages` element on (default) and the dpcc plugin in the same 32-bit IDE, the light bulb on an E2003 line (undeclared identifier; German, English and French message texts) asks dpcc which units declare the identifier and offers to add one of them to the uses clause of the section - at most 5 entries in the order of dpcc, the short form only where dpcc allows it, a disabled rest entry for more. On an interface line, a unit that stands only in the implementation uses is moved to the interface uses instead. The plugin waits at most 250 ms per question and asks ahead after each compile; while dpcc is indexing, a disabled entry says so. The two plugins meet through a named component with a versioned interface (no package dependency); the copy of the dpcc contract is checked by the new gate `tools/dpcc_contract_gate.py` (SKIP without a dpcc checkout). Without dpcc, in the 64-bit IDE or with `DpccKnowledge=0` nothing changes.

### Changed - IDE plugin

- **The light bulb is always on and coloured like the finding markers (`[UI] EditorBulbAlways`, default `1`)** - with the painted bulb, every visible line whose finding or compiler message can have an editor help gets a bulb, not only the caret line. Whether a line qualifies is decided per rule or message number, once per file and scan/compile (no parsing while painting; the providers answer a new cheap question, `TFindingActions.RegisterHelpProbe` - reDelphiX: its fix recipes and dcc fix table); the menu checks precisely on click and says "No actions for this line" when nothing applies. Clicking the bulb of another line moves the caret to the start of that line and opens its menu. The bulb takes the colour of the most severe message with a help on its line - error, warning, hint; dcc E/F, W, H - in the selected editor colour scheme (default, gray, subtle; light/dark), also for `EditorBulbMode=window`; code actions without a message keep the yellow bulb at the caret line. Bulbs of other lines stay at the lines of the last scan or compile until the next one, like the context menu. `EditorBulbAlways=0` = caret line only, as before (IDE restart). Performance log: new event `bulb.map` (recomputing the bulb lines of a file).
- **The light bulb is painted instead of being a child window (`[UI] EditorBulbMode`, default `paint`)** - on a weak machine with onboard graphics, scrolling stuttered as long as the bulb was visible: moving its window cost up to 17 ms per scroll step, while the painted finding markers stayed smooth. The bulb is now painted into the gutter by the same editor notifier and paint round as the finding markers, at the same place, size and colours; scrolling carries it along with the line. Left or right click on it opens the bulb menu; in Delphi 12 the click also puts the caret on that line (the editor does not let a plugin swallow it), Delphi 13 swallows it. Alt+Enter and the editor context menu are unchanged. `EditorBulbMode=window` brings back the window (comparison, kill switch; IDE restart).
- **Editor performance log: two IDEs, deleted file** - every line carries `pid=`; the file is written in shared append mode, so a second IDE no longer loses lines; a deleted or rotated file gets the header again (`session=resume`). `tools/editor_perf_report.py` reports per IDE process (older logs without pid: by time base). New event `bulb.paint`; with the painted bulb, `bulb.place` measures the line repaint request.

---

## [v0.9.19.2] - 2026-12-18 - Project files that agree, filter injection, and a command line for Linux

### Added - new rules

- **SCA209-SCA212: project source, .dproj and form files must agree on the designer units (project and project-group scans only)** - the Delphi IDE learns from the designer comment of the uses entry in the .dpr (`Unit2 in 'Unit2.pas' {Frame2: TFrame}`) and from `<Form>`/`<DesignClass>` in the .dproj which units are forms, frames or data modules; the .dpr leads, the IDE rewrites the .dproj from it on save. **SCA209 DprFormRefMissing (Warning)** - the designer comment of a unit with a .dfm/.fmx is missing, or names the wrong root or kind (variants `missing`, `wrong-name`, `wrong-kind`). **SCA210 DprFormRefSuperfluous (Warning)** - a designer comment on a unit without a form file (phantom form). **SCA211 DprojDesignInfoMissing** - the .dproj entry lacks `<Form>`/`<DesignClass>` or names another root or form type while the .dpr is correct (variant `heals-on-save`, Hint - the IDE repairs it on the next save), or its `<DesignClass>` contradicts the unit (variant `disagrees`, Warning - the .dproj wins and the IDE opens the wrong designer). **SCA212 DprojDesignInfoSuperfluous (Hint)** - `<Form>`/`<FormType>`/`<DesignClass>` on a unit without a form file. Findings point at the line of the entry in the .dpr or .dproj, the message names the expected or superfluous line literally; no code actions. Directory and single-file scans are not affected. SCA208 stays a reserved number (the deferred rule "interface uses entry needed only by the implementation") and never reports.
- **What SCA209-SCA212 change for a CI gate** - they run in `default` and `strict`, but only with `--project`/`--project-group` (or a .dproj/.groupproj picked in the app or the IDE plugin). A project whose .dpr and .dproj have drifted apart gets new Warnings there: `--fail-on warning` can go from 0 to 1.
- **SCA213 DfmResourceMissing (Warning, Bug; every scan)** - a unit declares the root class of the .dfm/.fmx next to it but has no `{$R *.dfm}` / `{$R *.fmx}`: the program compiles, the designer opens the form, but creating it raises EResNotFound at run time. Text and binary form files are read; any form resource directive (also `{$R Unit5.dfm}`, `*.DFM`, inside `{$IFDEF}`) or an `{$I}` include keeps the rule silent, a directive in a comment does not.
- **SCA214-SCA217 (project and project-group scans only)** - **SCA214 FrameUnitNotInProject (Warning)**: a form embeds a frame (`inline` in the .dfm) whose unit is not in the project (`unit-missing`) or has no `{Frame2: TFrame}` entry in the .dpr (`no-frame-entry`) - the IDE cannot open the form. **SCA215 FormAncestorNotInProject (Warning)**: the same for the ancestor of an inherited form (`inherited` in the .dfm). **SCA216 DprDprojUnitListMismatch**: a unit only in the .dproj (`only-in-dproj`, Warning - the IDE drops it on the next save) or only in the .dpr (`only-in-dpr`, Hint - the IDE adds it). **SCA217 CreateFormMismatch (Warning, Bug)**: `Application.CreateForm` in the .dpr for a frame (`frame`) or for a form or data module without designer comment (`no-designer-entry`). Frames and ancestors from packages (not found in the project folders) are not reported. When a frame unit or the ancestor of an inherited form only lacks its `.dpr` comment, only SCA214/SCA215 report that line (same fix, and they name the consequence); SCA209 reports it only when SCA214/SCA215 are switched off in the profile.
- **What SCA213-SCA217 change for a CI gate** - all run in `default` and `strict`. SCA213 also runs in folder and single-file scans: a form unit without `{$R *.dfm}` gets a new Warning there, `--fail-on warning` can go from 0 to 1. SCA214-SCA217 need `--project`/`--project-group`.
- **SCA218 DataSetFilterInjection (Warning, Vulnerability; profiles default, strict, security)** - `DS.Filter := 'Name = ''' + Edit1.Text + ''''` on a TFDQuery, TFDMemTable, TClientDataSet, TADOQuery, TTable and other datasets: the filter is an expression the client evaluates, an apostrophe in the input breaks it and `x' OR Name<>'` widens it (CWE-943). Reported when a term of the concatenation or a `%s` argument of `Format` is not proven safe (QuotedStr, number/date producers, constants, sanitizers like SCA003; `#39`/`Chr(39)` count as quotes) and the receiver is proven a dataset: declaration in the unit (confidence high with a user-input token, else medium), `Filtered`/`FilterOptions`/`OnFilterRecord` on the same receiver (medium) or only filter grammar in the literal (low, hidden by default). `Filter := Edit1.Text` as a whole is not reported on the client side. Datasets without a filter are not reported: dbExpress (`TSQLDataSet`, `TSQLTable` - unidirectional, assigning `Filter` raises) and the FPC `TMemDataset` (drops the text); `TSQLQuery` is reported only in the FPC/Lazarus dialect (SQLDB filters locally, the dbExpress class of the same name raises). An operand in field-name position - no operator before it and a comparison (`=`, `<>`, `<`, `>`, `LIKE`, `IN`, `IS`) right after it, or inside `[..]`/`".."` - names the field, not a value, and is not reported; a variable before `AND`/`OR` without a comparison is a sub-filter and stays reported. Variant `server` (SARIF `properties.variant`): a TFDTable filter can reach the SQL WHERE (Live Data Window); its message names only `OnFilterRecord`, because in SQL QuotedStr is not enough on a server that also reads the backslash as an escape (MySQL). `FilterSQL` (Devart) and `ServerFilter` (FPC SQLDB) are now SQL targets of SCA003. reDelphix offers four helps at the finding: "Mask with QuotedStr" - for a value between `''` quotes and for a bare value after a comparison such as `'Name = ' + Obj.ToString` or `Format('Name = %s', [Obj.ToString])`, which becomes `QuotedStr(Obj.ToString)`; `#39`/`Chr(39)` and unclear forms are refused with a reason - and "Force a number: IntToStr(StrToInt(..))" for a bare value in a number position - both change behavior and never run from `Ctrl+Alt+F` - plus two templates copied to the clipboard: an `OnFilterRecord` handler (with a note that `StartsText`/`ContainsText`/`EndsText` ignore case, unlike `LIKE` without `foCaseInsensitive`) and a `Locate` call (with a `SetRange` hint where the dataset class has it: FireDAC, TClientDataSet, BDE TTable). For the `server` variant the order changes: the `OnFilterRecord` template comes first, "Mask with QuotedStr" follows with a note that QuotedStr only doubles quotes and a server that reads the backslash as an escape (MySQL) needs more. No help offers parameters: `TDataSet.Filter` is a plain string without a parameter channel. For the same reason the parameterized template of SCA003 is refused with a reason at `ServerFilter` and `FilterSQL`.
- **What SCA218 changes for a CI gate** - it runs in `default`, `strict` and `security` without any configuration change and reports Warning only: `--fail-on error` stays as before, `--fail-on warning` can go from 0 to 1. SCA003 can report new findings at `FilterSQL`/`ServerFilter` assignments.

### Added

- **Linux command line and Docker image** - `SCA.CLI\SCA.CLI.dproj` has Linux64 as a third platform (it needs a Delphi edition with the Linux compiler, Enterprise or Architect). The engine parts that depended on Windows have POSIX versions: path building and absolute-path checks; the configuration folder is `$XDG_CONFIG_HOME/StaticCodeAnalyser`, else `$HOME/.config/StaticCodeAnalyser` (Windows unchanged: `%APPDATA%\StaticCodeAnalyser`), and the rule catalogue search follows it; `.dproj`/`.groupproj`/`.lpi`/`.lpk` are read with OmniXML instead of MSXML; git and svn for `--branch`/`--diff` are started with `fork`/`execvp` and an argument list, without a shell, with the same 60-second inactivity timeout as on Windows; files without BOM that are not valid UTF-8 are read as Windows-1252 (on Windows still the active ANSI code page); file names are case-sensitive in the caches; the crash diagnostics are Windows-only; the stack check reads `getrlimit` and warns on stderr below 32 MB, and also for "unlimited" (glibc then gives new threads only 2 MB), suggesting `ulimit -s 32768` or `docker run --ulimit stack=33554432`; a recursive scan finds subfolders on POSIX (the search mask is `*`, not `*.*`). The Linux build is checked against the Win64 `SCA.CLI.exe`: `tools/linux/build-sca-cli-linux.ps1` builds it, runs `tools/linux/remote-smoke.sh` on a Linux host and compares every SARIF report with `tools/sarif_parity.py` (rule, severity, message, location, fingerprints; path separators and line endings normalised, tool version and timestamps ignored). The release ships the Linux command line as a Docker image in the asset `static-code-analyser-<V>-docker.tar.gz` (load it with `docker load`; tags `static-code-analyser:<V>` and `static-code-analyser:latest`): distroless Debian 12 (`gcr.io/distroless/cc-debian12:debug-nonroot`, about 40 MB, busybox shell for GitLab), uid 10001 without root, `/opt/sca/sca`, rule catalogue in `/opt/sca/rules`, `WORKDIR /src`, a configuration folder that is writable for any `--user`. The image is built from the Linux binary only after it reports the release version and passes the smoke test. The FAKE placeholder CLI that stood in for the Linux build during development is gone; `docker/Dockerfile` takes the Linux binary from `docker/bin/sca`. The GitHub Action `.github/actions/sca` (creates the folder of the SARIF target), the GitLab template `docker/gitlab-ci-sca.yml` and the workflow `docker-publish.yml` (registry publishing behind the parity gate) are in the repository; a registry image will follow. There is no Linux build of the standalone app or the IDE plugin. See `docs/docker.md`.
- **`SCA.CLI.exe` - the command line as a plain console program** - a new project `SCA.CLI\SCA.CLI.dproj` (Win32 and Win64) builds the command line without the user interface: the same switches, exit codes (0/1/2/3/4/99) and reports as the CLI mode of `StaticCodeAnalyser.d12.exe`, the same engine and rule catalogue, but a real console application that does not load the VCL - no hidden application window, no attaching to the parent console. Meant for build agents and scripts; it is also the first step towards a Linux command line in a container. The release archives `StaticCodeAnalyser-v<V>-Win32.zip` and `-Win64.zip` now carry it next to the standalone EXE; `tools\package-release.ps1` checks its version and patches its stack reserve to 32 MB like the standalone EXE (Delphi ignores `$MAXSTACKSIZE` here too). The standalone EXE and its CLI mode are unchanged. `--help` names the program it was started as (`ParamStr(0)`) instead of always `StaticCodeAnalyser.d12.exe`.
- **Tools: `tools/char_literal_gate.py` rejects AnsiChar character literals in our own Pascal code** (CI workflow `.github/workflows/char-literal.yml`, `--selftest`) - under `{$HIGHCHARUNICODE OFF}` (the Delphi default) `#128`..`#255` and two-digit `#$80`..`#$FF` are AnsiChar; next to a Char the compiler converts them through the ANSI code page, so `#128` is U+20AC (euro sign), not U+0080, and `if C < #128` held for every umlaut, Greek and Cyrillic letter. The gate scans tracked `.pas`/`.inc`/`.dpr` outside comments and strings (customer-code folders such as `examples/` excluded); a line where cp1252 is really meant carries `// char-literal-gate: ansi <reason>`. The existing two-digit literals in message texts, the HTML language list and tests (`#$FC`, `#$E7`, ...) are now four-digit (`#$00FC`) - the same characters on a cp1252 build machine, no longer dependent on the code page of the build.
- **IDE plugin: the main findings list searches like the file panel and remembers its column widths** - the search box of the main list now uses the fuzzy search of the file findings panel: the query is split at blanks, and every word must appear in one of the fields searched so far (file path, method, line, type, message, severity and the keywords of the rule), as a substring or as a close fuzzy match - `sqlinj` finds SQL injection findings, `savclk` finds `SaveClick`. Fuzzy matching looks at the file name only; a folder name filters as a substring, as before. The Rule column itself is not searched. Before, the whole query had to appear as one substring; every query that matched then still matches. Column widths you drag are kept for the next session (`[AnalyserGrid] GridColWidths` in `analyser.ini`, written right after each drag), and once you have dragged a column, resizing the window no longer resets the Type, Rule and Severity columns. Both lists now share one column definition. The standalone app keeps its substring search. Upper and lower case of umlauts and accented letters now count as the same letter in the fuzzy search too - in the main list, the file panel and the typeable filter combo.
- **IDE plugin: the file findings panel matches the main list** - it shows the columns File, Method, Line, Type, Rule and Severity with the same titles (Rule as the rule title, Severity as text; before: five columns, the rule name and E/W/H), the columns can be dragged and their widths are kept in `[FindingsPropertiesPanel] GridColWidths` (normalised to 96 DPI); until you drag, the Rule column takes the rest of the width. A filter box next to the severity combo (both share the space right of the buttons in halves) filters fuzzy over all six columns: every word must appear in one cell as a substring or a close fuzzy match, debounced like the search box of the main list.
- **Project-file findings open where you can read them** - in the IDE plugin a `.dpr`/`.dpk` finding opens the source of the loaded project (never File > Open, which would load a project); a double click or Enter on a `.dproj`/`.groupproj` finding, or on a `.dpr` without a loaded project, opens it in `[Editor] ExternalEditor`, otherwise in the program Windows uses for `.txt`, otherwise Notepad. The standalone app never passes project files to the Windows default handler (the IDE would load them as a project): it uses the external editor or its built-in text viewer with the line marked. Before a project or project-group scan the IDE plugin checks whether the project has unsaved changes; if so, it skips SCA209-SCA212, SCA214-SCA217 and SCA194/SCA195 (a new, unsaved unit would show as "not in the project") and says so in the status bar after the scan. SCA213 still runs. Suppression comments are not offered in `.dproj`/`.groupproj` files nor for findings of the project-file rules - they bypass the suppression filter.
- **reDelphix: quick fixes for rules that had none** - SCA198 DuplicateInterfaceGuid (a new GUID instead of the duplicate one), SCA050/SCA051/SCA107 (narrow `public` to strict private, private or protected - only when the member is the only member of its section, otherwise the change would hit its neighbours too), SCA143 MissingUnitHeader (an empty `//` line between `unit X;` and `interface`), SCA037 DfmTabOrderConflict (the next free `TabOrder` for the component in the `.dfm`), SCA184 DfmComponentUnused (deletes the component from the `.dfm`, only when it has no child components; collection items do not count as children), SCA028 DfmDeadEvent (deletes the `Event = Handler` line from the `.dfm` when the handler exists neither as declaration nor as implementation), and a second entry for SCA061 TabulationCharacter that replaces the tabs of every line of the file in one undo step (a line that cannot be changed safely is left out and does not block the others).

### Changed

- **Large folder scans need much less memory, above all in the 32-bit IDE plugin** - until now every file was parsed for the cross-unit indexes in several passes and every syntax tree stayed in memory until the main pass reached its file; after the main pass, the suppression check kept the text of every file with findings for the context hashes of the reports. On a corpus of 13,400 units (280 MB) a 32-bit scan held 1.2 GB of syntax trees plus up to 0.6 GB of file text at its peak - enough to fail in the 32-bit IDE. Now the indexes are built in one pass and each tree is released right after it unless the main pass still needs it: the 32-bit builds (IDE plugin in a 32-bit IDE, 32-bit CLI and standalone app) keep the trees of the first scanned files, up to about 256 MB, for the main pass and parse the rest again; the 64-bit builds keep the trees of all scanned files as before. Files that are only read for the indexes and not scanned themselves (for example with `--index-root`) no longer keep their tree in any build. The suppression check, the SARIF export and the baseline read the text of one file at a time and release it afterwards. Findings, fingerprints and context hashes stay the same. A 32-bit scan larger than that budget takes a little longer (each further file is parsed twice); scans of a normal project or project group stay below it. With "Show only findings new since the baseline" switched on, the IDE plugin and the standalone app now read each file with findings once more when they show the results of a scan, for the context hashes (before, the texts were still in memory): on a very large scan the window does not respond for a few seconds, and a file saved between the end of the scan and that moment is hashed with its new content.
- **`[Detectors] MaxFileMB` also applies to the cross-unit indexes** - a file above the limit was skipped by the scan but still read while building the indexes, where one huge generated file could exhaust memory and abort the whole run. Such a file is now skipped there too, so its declarations and references no longer count for the rules that look across units (for example unused public members - a member whose only caller is in such a file is now reported as unused -, unused DFM components, duplicate interface GUIDs). With the default of 5 MB this only affects generated files of that size.
- **A memory access fault that points to corrupted memory stops the scan (CLI, standalone app and IDE plugin)** - an access violation on an address of 64 KB or above, an invalid pointer operation (`EInvalidPointer`) or a privileged instruction (`EPrivilege`) in a detector, the parser or an index was booked as a read error of the file, and the scan went on in a memory state nobody knew. Now it aborts the scan like running out of memory: the CLI ends with exit 99, writes no report and asks on stderr to report the problem, with `SCA_CRASH_STACK=1` to log the stack; the standalone app shows the error and advises to restart and report it; the IDE plugin discards the partial result and advises to save the work and restart the IDE. An access violation below 64 KB (a nil pointer or a field of one) stays a read error of the file as before.
- **`SCA.CLI.exe` and `StaticCodeAnalyser.d12.exe` end at once when the heap is corrupted (Windows)** - a hardware exception inside the memory manager (GetMem/FreeMem/ReallocMem/AllocMem), or more than 50 hardware exceptions within one second on one thread, means the heap is broken. Before, every further exception needed the heap again: thousands of nested exceptions hid the first fault until the stack ran out, and the crash dump showed only the last one. The program now writes one line `SCA fail-fast: ...` with the NT status and the module-relative address to stderr and ends through `RaiseFailFastException`, so Windows Error Reporting writes the dump of the first fault (when LocalDumps are configured). `SCA_NO_FAILFAST=1` switches this off. The IDE plugin does not install it - in the IDE the process belongs to the IDE. It works next to `SCA_CRASH_STACK`.

### Fixed

- **Parser: a conditional expression keeps its `else`** - in `Result := if L then 1.0 else -1.0;` (Delphi 13) the right-hand side ended at the expression's own `else`, the rest of the statement was parsed out of step and the assignment was lost, so SCA121 reported the function as never assigning `Result`. Each `if` of a conditional expression now takes one `else`; the `else` of an enclosing if statement still ends the right-hand side. Also for inline-variable initialisers. Reported in GitHub issue #6 by @ijbranch.
- **Parser: a `while` condition no longer stops at the `do` of an anonymous method inside it** - in `while Go(procedure begin for var I := 0 to 1 do Hit; end) do` the condition ended at the inner `do`, and the statements after the loop went missing (false SCA121). Only a `do` outside a `begin..end` block ends the condition now. Reported in GitHub issue #7 by @ijbranch.
- **Standalone search finds umlauts in either case.** The search box of the standalone EXE folded the query with `LowerCase` (A-Z only), so a capital umlaut never matched; it now uses the same folding as the plugin's main grid (`uFuzzyMatch.FoldLowerStr`).
- **IDE plugin: the Severity column of the main findings list sorts on a header click** - like the other columns: a click sorts by severity (Error, Warning, Hint, Read Error), another click on the same header reverses the order, and findings of the same severity stay in file and line order (ascending, also when the severity order is reversed). The list still starts in that order after a scan, so the first click there shows the hints on top. Before, a click on that header did nothing - once you had sorted by another column, there was no way back to the severity order. In the plugin and in the standalone app the severity order no longer depends on the language of the user interface: with the French interface ("Erreur", "Avertissement", "Conseil") sorting by severity left the list in file order.
- **`--parallel` aborts cleanly when no worker thread can be created** - when the operating system could not create a worker thread (32-bit CLI, many workers with a large stack reserve each), the run ended with exit 4 and an "Analysis aborted" finding, while the workers already started kept running - and a worker whose thread could not be started was still run later by the thread pool, on data the aborted scan had already freed. Now no worker touches the scan after the abort: the workers already running stop after their current file, the scan waits for them, and a worker the pool runs later returns at once. The run is aborted like any other out-of-memory error: exit 99, no report; stderr and the scan log keep the original error text with the reason from Windows, and stderr suggests fewer `--parallel-workers` or a run without `--parallel`, besides narrowing `--path` or the 64-bit build.
- **A scan that runs out of memory is aborted instead of returning a partial result** - until now an out-of-memory error was booked per file as a read error (SCA006 "EOutOfMemory"), per rule as "Detector ... failed", or swallowed while building the cross-unit indexes, and the scan delivered whatever it had, partly unfiltered. Now the scan stops at the first such error - also with `--parallel`, while collecting the files of a folder and while reading form files - in the CLI, the standalone app and the IDE plugin alike (an exhausted stack is treated the same way, as before). The CLI ends with exit 99 and writes no report; stderr names the error and suggests narrowing `--path` (the 32-bit build also suggests running the 64-bit build). The standalone app (folder, single-file and branch scans) and the IDE plugin empty the findings list, show "Scan aborted" in it, and say in the status bar how many files the scan covered (no number for a single file) and that you can narrow the folder or use the 64-bit command line; hovering over the status bar shows the whole message. A live update in the IDE plugin that runs out of memory keeps the previous findings of its file and says so in the status bar, instead of showing "Analysing" until the window was closed.
- **IDE plugin: no pointer error after a failed folder scan** - when showing the results of a large scan failed for lack of memory, the findings list could keep pointing to findings that were already freed; the next repaint of the list (for example after picking another profile) ended with "Invalid pointer operation" until the window was closed. The list is now emptied before old findings are freed, and a failure while showing results leaves an empty list. A drawing error in the list or while setting the editor markers now resets the display with a note in the status bar instead of an error dialog per repaint (once - if drawing fails again, the list stays blank until the next filter change). A live update keeps the position in the list, as before.
- **IDE plugin: the status bar no longer reports "Opened" for a jump that did not happen** - after a double click or Enter in the main findings list it said `Opened: <file>  Line: <n>` even when the editor did not move - for example when you cancelled the IDE's question while it closed the form module for a DFM finding, or for a finding without a line. It now says `Not opened: <file>  Line: <n>` (`Not opened: <file>` for a finding without a line).
- **IDE plugin: a column dragged almost shut no longer discards the saved column widths** - the file findings panel stored a width below 12 px and then rejected the whole set at the next start, falling back to its default widths without a word. Saved widths are now kept between 12 and 4000 px (at 100 % scaling), in the panel and in the main list.
- **IDE plugin: a folder, project or group scan frees the previous results first** - the old findings, the editor markers and the cached file texts are released when such a scan starts instead of staying in memory until the new results arrive; in the 32-bit IDE that peak (old results plus the new scan) is what ran out of memory. Scans of a single file, silent scans and live updates keep their results as before.
- **Scan log keeps the previous run** - `StaticCodeAnalyser_scan.log` in `%APPDATA%\StaticCodeAnalyser` is no longer simply overwritten when a scan starts: the log of the previous scan is kept as `StaticCodeAnalyser_scan.prev.log`, so the record of an aborted scan survives the next one. Scans of a single file (current file, silent scans and live updates in the IDE plugin, a single file in the standalone app) add to the log instead of starting a new one - one summary line for their file search plus the lines of the file itself - so saving a file no longer pushes the record of an aborted folder scan aside; once the log passes 1 MB, the next such scan keeps it as `StaticCodeAnalyser_scan.prev.log` and starts a new one. With `--dialect=auto` the CLI starts one log per run (before, the file partition and the scan each started one, and the log of the previous run was lost); only a tree that mixes Delphi and Free Pascal files scanned with `--index-root` still starts one per pass.
- **reDelphix: deleting an unused routine (SCA164) keeps the blank line above it when the line before ends in a non-ASCII character** - the blank line above a routine goes with it only when the line before ends in an ASCII character (the removed range then starts on that character). The check compared with `#128`, which Delphi reads as the euro sign U+20AC, so a line ending in an umlaut, a Greek or a Cyrillic letter counted as ASCII. It now compares the character code with $80.
- **IDE plugin: closing a module from the finding navigation no longer drops edits in a UTF-8 file without BOM** - the plugin closes a module without the IDE's question only when every editor it lists as modified holds exactly the file on disk. For a file without BOM it accepted two readings: the bytes themselves and the bytes decoded with the ANSI code page. The Delphi IDE reads valid UTF-8 without BOM as UTF-8 (measured in RAD Studio 13), so a buffer that held the ANSI reading of such a file - for example umlauts typed or corrected to look like the garbled text - counted as unchanged, and the module was closed without asking: the edits were lost. Now only the reading of the IDE counts: a file without BOM that is valid UTF-8 (strict: no overlong forms, no surrogates, nothing above U+10FFFF, no truncated sequence) must match byte for byte; any other file without BOM is compared in the ANSI reading as before. Files with a UTF-8 or UTF-16 BOM are unchanged. When in doubt the IDE asks.
- **IDE plugin: a DFM finding opens the DFM** - from the main list and the file findings panel (single click, double click, Enter) a finding in a `.dfm` now shows the form file as text at the finding line. The IDE loads a `.dfm` as text only while its form module is closed: if the DFM is already open as text it is just shown, otherwise the form module of the unit is closed and the DFM opened, and the caret is set only when the editor really shows the `.dfm`. A `.pas` finding first closes a DFM that is still open as text on its own. Before, the caret often landed in the `.pas` with the line number of the DFM. "Scan only this file" from the editor context menu no longer jumps to the first finding.
- **IDE plugin: navigating to a finding no longer asks "Save?" when nobody typed** - the IDE changes a unit itself when its editor is brought to the front (for example, it adds units of the form to the `uses` clause). Closing the form module for a DFM finding asked every time. The plugin now remembers the state right after it showed the editor and closes the module without the question only when nothing else changed since; the files on disk stay unchanged.
- **IDE plugin: the mouse wheel in the file findings panel no longer opens every file on the way** - each notch of the wheel counted as a click and made the editor jump, loading a `.pas` or closing and opening a form module for a `.dfm`. The editor now follows once the wheel has rested for 350 ms.
- **IDE plugin: the light bulb follows the caret line when you scroll fast** - it stayed at its screen position while the caret line scrolled away.
- **Linux: form files, include files and file order as on Windows** - a unit finds its `.dfm`/`.fmx` and a `{$I}` directive its include file whatever the case of the name on disk (`ABOUT.PAS` next to `ABOUT.DFM`: 960 DFM findings were missing in the jvcl corpus), the readers of the cross-unit indexes read BOM-less non-UTF-8 files as Windows-1252 like the scan (SCA198 lost the interfaces of such files), and every folder is walked in the order NTFS returns on Windows; Linux names a form file as it is spelled on disk (`ABOUT.DFM`), Windows keeps the name built from the unit (`ABOUT.dfm`) - `tools/sarif_parity.py --fold-path-case` compares the two.
- **Same order in messages on Windows and Linux** - lists inside a message or report (the partner files of SCA198, the placeholders of SCA199, the names of the data-module split hint, the order of SCA194/195/184 findings, file lists in the HTML report and the findings workbench) were sorted by the collation of the platform, so Windows and Linux could differ in the message text and a baseline from one platform did not match the other; they now use the same platform-independent order (Windows output unchanged).

---

## [v0.9.19.1] - 2026-11-07 - Late additions to 0.9.19

### Added - new rules

- **SCA206 FormatterMarker (Hint, Code Smell; profiles default, strict, code-quality)** - the markers `{(*}` and `{*)}` switch the GExperts, CnWizards and JEDI Code Format formatters off and on again for the region between them. Reported are a marker with blanks or tabs inside (`{ (*}` - the formatters ignore it and format the region anyway), a `{(*}` that is never closed (the rest of the file is never formatted again), a `{*)}` without an open region, and a second `{(*}` inside an open region (the markers do not nest). Markers in strings, `//` and `(* *)` comments, the footnote column `{ (*) }` and `{(* ... *)}` comment blocks are not markers and are not reported. The compiled program never changes, and the Delphi IDE formatter (Ctrl+D) does not know the markers. A region left open to the end of the file on purpose is reported too - suppress it with `// noinspection FormatterMarker` on the line above the `{(*}`. reDelphix offers the quick fix "Write the formatter marker exactly" for a marker with blanks inside; an unpaired marker gets none - where the partner belongs only the author knows.
- **What the new rule changes for a CI gate** - SCA206 runs in `default` without any configuration change. It reports Hint only: `--fail-on warning` and `--fail-on error` are not affected, but on unchanged files that use the markers the graded exit code without `--fail-on`, and `--fail-on hint`, can go from 0 to 1.
- **SCA207 FragileNonAsciiIdentifier (Warning, Bug; profiles default, strict, bugs-only)** - an identifier with a non-ASCII letter (umlaut, accent, Cyrillic, Greek) in a file saved as UTF-8 WITHOUT BOM: the Delphi IDE and the Delphi formatter (Formatter.exe, Ctrl+D up to Delphi 12) read such a file as ANSI and insert blanks into the name, so the unit no longer compiles after formatting. Fix: save the file as UTF-8 with BOM, or use an ASCII name. Files with a BOM, UTF-16 and ANSI files are not reported in a Delphi scan; comments, string literals and directives never are. With `--dialect=fpc` every such identifier is an Error in every encoding - Free Pascal accepts only ASCII identifiers (in an ANSI file the message carries no name, its letters cannot be decoded for sure). One finding per distinct name and file, at its first occurrence. No quick fix yet. SCA185 still reports the missing BOM of the same file (string literals, the file as a whole).
- **What SCA207 changes for a CI gate** - it runs in `default` and `bugs-only` without any configuration change. In a Delphi scan it reports Warning only for UTF-8 files without BOM that use non-ASCII identifiers; with `--dialect=fpc` it reports Error, so `--fail-on error` can go from 0 to 1 on a Lazarus code base with non-ASCII identifiers. The public reference corpora (Delphi and Lazarus) contain no such identifier.

### Added

- **Profiles that come with the project** - SCA now also reads `<project root>\.sca\profiles.json` (same format as your own `profiles.json`) on every scan, in the CLI, the standalone app and the IDE plugin. The project root is the folder of `--path`, or the folder of `--project`, `--project-group` or `--file`; in the standalone app the scan path; in the IDE plugin the folder of the active project (or of the project group). Only the root itself is searched. A project profile passes the CLI profile check, so `--profile <name>` works on every machine and build agent without importing anything - before, such a name ended with exit 99. A built-in name stays reserved (ignored, with a warning); over your own profile of the same name the project wins for that project (with a note), yours is kept. A file that cannot be parsed costs only the project profiles, the scan runs on. The CLI prints the notes as `WARNING:` on stderr, also with `--quiet`, and without `--quiet` a line `Project profiles: <names> (from <file>)`; the standalone app and the plugin show the first one in the status bar and write all of them to the debug output. Project profiles are read, never written: the profile window lists them read-only with "- project", saving or deleting one is refused, and choosing one in the profile combo applies for the session only - it is not saved to `analyser.ini`, where the name would be unknown in other projects. The options page of the IDE plugin lists only built-in and your own profiles. The plugin runs `ide-fast` instead of all rules when `[Rules] IdeProfile` names a profile unknown in the current project (before, a mistyped name there ran all rules in a background save scan without the dock window). Without the file a scan runs exactly as before - no extra line, the same findings; only the exit-99 message for an unknown profile gains a line `Project profiles are read from: <file>`. See [docs/profiles.md](docs/profiles.md#profiles-that-come-with-the-project).
- **reDelphix: code action "Break the concatenations of the formatter-off region after each "+"" (editor context menu, no finding needed)** - for a region between `{(*}` and `{*)}` that the Delphi IDE formatter (Ctrl+D, up to Delphi 12 - it does not know the markers) pulled into one line. With the caret anywhere in an intact region (marker lines included) one entry breaks every string concatenation of the region in one undo step: after each `+` of the concatenation level that is followed by another operand on the same line, the line ends; the `+` stays at the end of the line, and the next operand starts the new line, indented like the first line of the statement plus two blanks (tabs stay tabs). Assignments (also inline `var`), constant declarations and one argument of a call (`SQL.Add(..)`, `raise E.Create(..)`) qualify when the concatenation holds a string or character literal; a `+` inside parentheses (`IntToStr(A + B)`), strings and comments stay, existing continuation lines keep their indentation. Same meaning - only line breaks and blanks between tokens change. Disabled with the reason: a multi-line string in the statement, a block comment or directive inside the concatenation, a `+` at the start of a line in the statement, a line that would be broken and holds another statement, a `noinspection`/`NOSONAR` comment that would move to another line. No entry outside a region, for a region with a malformed or unpaired marker (fix it first with "Write the formatter marker exactly"), or without a concatenation to break. The next Ctrl+D joins the lines again - only GExperts, CnWizards and JCF honour the markers. No new finding, no catalog or SARIF change.
- **Showcase demo: a finding for every rule that Delphi code can show** - `examples/ShowcaseDemo` gained code in its five units and two new units (`uOrderStatus` without a header comment, the empty placeholder `uOrderEvents`), both listed in the `.dpr` and `.dproj`. 55 rules that had no finding in the demo now have at least one real one, each with a comment that says what is wrong; only SCA175 stays without, because a closure that captures the variable of a `for` loop is expected not to compile in Delphi (E1019). DFM, project, configuration and encoding rules are not part of this. The quick fixes of SCA204 ("Write Result instead of GrossTotal") and SCA206 ("Write the formatter marker exactly") and the code action "Break the concatenations of the formatter-off region" now have a spot too, so every one of the 108 code actions at a finding and each of the 10 code actions without one can be shown; the German script `DREHBUCH.md` names all of them with file and line. Findings of the demo with `--full --min-severity hint`: profile `strict` 285 with `MinConfidence=low` and 223 with `medium` (was 214 and 164), `default` 255 and 193 (was 188 and 138), `default` with `UsesCheck=1` 264 and 202 (was 197 and 147). The repository self-scan sees the demo: in profile `strict` it gains about 59 findings with `MinConfidence=medium` and 71 with `low`, spread over 52 or 60 rules - refresh the local self-scan baseline after merging. The demo also carries its own profile `showcase` in `examples/ShowcaseDemo/.sca/profiles.json`, read automatically as a project profile: 30 rules whose findings developers change - picked by a fresh false-alarm measurement on about 24,000 open-source Delphi and Lazarus files (at most 30 % false alarms, or no false alarm in a rare rule's sample). In the demo it reports 24 findings with the factory settings; see the demo's README.

### Changed - rules

- **SCA193 SourceNonAsciiIdentifier reports only look-alike letters** - it now fires only for a Cyrillic or Greek letter from a fixed table of known homoglyphs (letters that look exactly like a Latin one, such as Cyrillic `о` U+043E or Greek `Μ` U+039C) - the same table the reDelphix quick fix uses. Umlauts, accented letters and other letters without a Latin twin are no longer reported: they deceive nobody, and where tools really break such a name SCA207 reports it with the name. Fewer SCA193 findings on code bases with umlaut or accented identifiers; the message text and the one-finding-per-file rule are unchanged. A remaining finding keeps its line - unless an umlaut name stood in the code before the first look-alike letter of the file; then it moves to the look-alike's line, and a baseline sees it as new once. The reference corpora move by 0 (their only SCA193 finding, pyscripter's Greek `Μask`, stays).

---

## [v0.9.19] - 2026-11-05 - Fixes at the finding, Lazarus in the scan, and a baseline that counts

### Upgrade notes

What can change on an existing setup, in one place. The details follow in the sections below. No project code has to change, but a CI gate can turn red on code that did not change.

- **Sonar settings and the connection check are gone. The switches `--sonar-test`, `--sonar-init`, `--sonar-host`, `--sonar-token`, `--sonar-project`, `--sonar-branch`, `--sonar-insecure` and `--sonar-config` are removed, so a pipeline call with one of them now fails with exit 99. `sonar-scan.ps1` and `sonar-upload.ps1` are gone too: write the report with `--sonar-export` and call `sonar-scanner` yourself, see [sonarHowto.md](sonarHowto.md). Existing `[Sonar]` and `[SonarTokens]` sections in `analyser.ini` are ignored and can be deleted.**
- **Setup: a package set replaces the single BPL, GetIt is suspended** - the Setup installs four BPLs per IDE (`SCA.Engine<290|370>`, `SCA.SharedUI<290|370>`, `StaticCodeAnalyser.IDE.d12`, `reDelphix.d12`) and puts its folder at the front of the IDE's PATH setting; uninstalling removes only that entry. Running it over v0.9.18 removes `StaticCodeAnalyser.Plugin.d12` from all three IDEs, a GetIt install included, with a message. It also replaces the registrations of your own build in the IDEs you tick, with a message. GetIt is suspended for this release: if you use GetIt, take the Setup.
- **Quick-fixes moved to reDelphix** - the four fixes built into v0.9.18 (SCA066, SCA072, SCA084, SCA085) moved to the new reDelphix package, together with the much larger set described below. The Setup always installs it with the plugin, for Delphi 12 and for the 32-bit and 64-bit IDE of Delphi 13. In an own build without it, `Ctrl+Alt+F` reports "Quick-Fix: the reDelphix package is not loaded"; the standalone GUI no longer has the shortcut, and "Copy AI prompt" no longer prepends a fixed line.
- **New findings on unchanged code** - SCA199, SCA200, SCA201, SCA202, SCA203 and SCA205 are on in the `default` profile, and SCA202, SCA203 and SCA205 can report Error. SCA125 reports for the first time. Rules that read more forms report new Error findings: SCA005, SCA026, SCA046, SCA048, SCA055, SCA120, SCA130, SCA175 and SCA177. SCA097 findings can swap between Error and Warning, and SCA003 and SCA139 gained new Warning findings (SCA003 reports Error only with `EvidenceTiering=0`). The parser now reads routines in `program` and `library` files and in scripts without an `implementation` section, which brings new Error findings above all of SCA121, the DFM parser reads forms with dotted references (`PopupMenu = dm.Pop`), and damaged UTF-8 files are analysed instead of skipped.
- **SCA007 in the CLI** - with `--profile strict` or `[Detectors] UsesCheck=1` the CLI now really runs SCA007: new findings, longer runs, possibly another exit code.
- **SCA001 levels move** - the new variant `proven-leak` reports as Error, `return-value-not-freed` drops from Warning to Hint. Fingerprints stay the same.
- **SCA114 drops to Hint, messages of SCA114 and SCA133 change** - `TThread.Destroy` ends the thread itself, so `FreeAndNil` without `Terminate` is a review hint, not a defect. SCA114 was effectively a Warning before: a file with only this finding now exits with 1 instead of 2, `--fail-on warning` no longer trips on it, the SARIF level goes from `warning` to `note`, and `MinSeverity=warning` hides it. The new messages change the fingerprints of both rules. Baselines with a `contextHash` still match while the code around the finding is unchanged; otherwise the finding shows up as new once, and HTML reports mark it as new.
- **SCA108 drops to Warning, messages of SCA108 and SCA136 change** - `Synchronize` in a destructor hangs only when the destructor runs in the worker itself (`FreeOnTerminate`) and the main thread does not run the call; in the main thread `Synchronize` calls the method directly. A file whose only Error was SCA108 now exits with 2 instead of 3, `--fail-on error` no longer trips on it, the SARIF level goes from `error` to `warning`, and `MinSeverity=error` hides it. The new messages change the fingerprints of both rules. Baselines with a `contextHash` still match while the code around the finding is unchanged; otherwise the finding shows up as new once, and HTML reports mark it as new.
- **Baselines** - the file format is unchanged, but each entry now covers one finding: findings that one entry used to hide show up as new. The method of a finding outside a routine is now empty, which changes its fingerprint; baselines with a `contextHash` still match while the lines around the finding are unchanged; baselines older than v0.9.8, or findings whose surrounding lines changed, show them as new. Reworded rule messages (see "Changed message texts") and merged SCA070 regions can show as new once; with a context hash they still match while the code around them is unchanged.
- **Scan scope** - a target named with `--file`, `--project` or `--project-group` below a path such as `tests/` or `demos/` is no longer filtered away, so it delivers findings and can change the exit code. CLI runs without `--dialect` now read `[Scan] Dialect` from `analyser.ini`: pass the switch in CI. A relative `[Baseline] File=` is resolved against the project first.
- **`--diff` and `--branch` without changes** - the requested reports are now written, empty, with exit code 0, and replace older files.
- **SARIF readers** - `artifactLocation.uri` is percent-encoded, absolute paths are `file://` URIs, and relative locations carry `uriBaseId: "SRCROOT"`. Fingerprints stay the same. Own scripts must decode the value and strip the scheme. Apart from that, SCA015 findings can move to an earlier line, which changes their SARIF fingerprint and baseline context hash.
- **JSON, CSV, HTML** - `--report-json` adds `ruleId`, `ruleID` stays and is deprecated. A CSV field that starts with `=`, `+`, `-`, `@`, tab or CR gets a leading apostrophe. HTML reports list the editor helps of each rule, `--html-no-editor-help` leaves them out. Readers of `--time-detectors` should expect the new format with a closing `Timing format: 2` line.
- **Sonar** - issues that were dropped before appear as new, issues of binary DFMs move to file level, and custom rules change name and impact. The impact severities BLOCKER and INFO need SonarQube 10.8 or later; SCA026, and SCA004 with a proven finding, carry BLOCKER. The impact of a rule follows the findings of the run and can change from run to run.
- **Code that uses the engine** - the runtime packages are now `SCA.Engine290.bpl` and `SCA.SharedUI290.bpl` under Delphi 12, `TExporterHtml.Run` takes `THtmlReportOptions`, and `uQuickFix`, `uSonarConfig`, `TSourceLineEdit.ReplaceLine` and `ReadLine` are gone.
- **stderr** - a self-built CLI with a stack reserve below 32 MB prints a warning on stderr, also with `--quiet`. Scripts that treat stderr as a failure will see it; release builds are not affected.
- **Unknown profile** - a CI run with a mistyped profile, in `--profile` or in `[Rules] Profile`, now aborts with exit 99 instead of silently running all detectors. The same applies to a custom profile that only exists in another account's `profiles.json`, such as on a build agent with its own service account: copy the file there or use a built-in profile.

### Removed
- **Sonar settings and the connection check** - SCA writes Sonar findings as a file and no longer talks to a server. Gone are the page Tools > Options > Third Party > Sonar Integration with its UI element `OptionsPageSonar`, the switches `--sonar-test`, `--sonar-init`, `--sonar-host`, `--sonar-token`, `--sonar-project`, `--sonar-branch`, `--sonar-insecure` and `--sonar-config` (`--sonar-export` and `--sonar-keep-downgraded` stay), the `[Sonar]` block of the `analyser.ini` template and the unit `uSonarConfig` with the token storage. The engine no longer uses an HTTP client.
- **`sonar-scan.ps1`, `sonar-upload.ps1` and `sonar-upload.cmd`** - `StaticCodeAnalyserForm/scripts/` is gone. Call `sonar-scanner` yourself.
- **`docs/sonar-setup.md` and `docs/sonar-config.md`** - [sonarHowto.md](sonarHowto.md) is now a short guide in three languages. Installation, scanner, tokens and quality gates are covered by the official Sonar documentation.

### Added
- **reDelphix: new SCA feature with its own IDE package, offers quick-fixes and refactorings at findings** (`reDelphix\reDelphix.d12.dpk`, always installed by the Setup for Delphi 12 and for the 32-bit and 64-bit IDE of Delphi 13) - the actions appear behind a separator in the context menu of a finding (dock grid and editor) and in a light bulb at the caret line of the editor (there only quick-fixes that can run and are fully proven: refactorings and the entries marked "not in the light bulb" stay in the menu; a disabled entry names its reason in brackets). Every quick-fix re-checks the finding against the current editor buffer; every action compares each range with the text the menu was built on before writing and writes in one undo step - never into a file. `reDelphix/QUICKFIXES.md` lists every quick-fix and refactoring at a finding with its menu texts (en/de/fr), effect, locks and an example; the code actions without a finding are described in `reDelphix/README.md`.
- **reDelphix: refactorings and helpers at a finding** - "Build Format() from concatenation" for SCA044 (compile rule: an operand of unknown type counts when the concatenation compiles; `System.SysUtils` is added to uses when missing), "Copy parameterized template to clipboard" for SCA003, "uses: X -> Scope.X" (one entry or all entries of a clause, context menu only), "Suppress here" and "Suppress in this file" (`// noinspection`), "Remove ineffective suppression marker" for SCA165 and "Show location".
- **reDelphix: quick-fixes for statements and declarations** - SCA075 remove `(TObject)`, SCA085 and SCA139 `FreeAndNil(X)`, SCA126 `Assigned()` instead of a comparison with nil, SCA074 the condition as the Assert message, SCA087 remove an empty visibility section, SCA066 remove empty parentheses, SCA072 drop a comparison with True/False, SCA084 drop a redundant comparison with nil, SCA007 remove a unit from uses (marked as a behavior change), SCA168 add an empty or a raising else branch to a case, SCA101/SCA099 put a branch in `begin..end`, SCA082 remove an extra semicolon, SCA071 move a unit keyword to column 1, SCA088 `begin` -> `initialization`, SCA123 remove the cast before `Free`, SCA020 mark an empty body as intentional or raise `ENotImplemented`, SCA120 raise a created but unraised exception, SCA122 `raise;` instead of `raise E;`, SCA117 insert a documentation skeleton, SCA197 insert a new GUID, SCA149 add `override;` or `reintroduce;`, SCA098 assign the condition directly, SCA080 remove a redundant `Exit`/`Continue`, SCA047 remove a self-assignment. Each one checks the finding against the buffer first and refuses with a reason where the text does not prove the change safe.
- **reDelphix.Test: build configuration `CI`** - a console runner without TestInsight that ends with exit code 1 when a test fails or the runner raises; since TestInsight moved to its own configuration, Debug and Release build the same console runner.
- **reDelphix: its texts follow the language of the SCA user interface; new `redelphix.ini`** - the menu texts and messages of the code actions are shown in en/de/fr like the SCA: `[UI] Language=auto` (default) takes the language the SCA has set (a change in the options applies at the next menu), before the first analyser window `analyser.ini [UI] Language`, otherwise English; `en`/`de`/`fr` fix it. The file lives next to `analyser.ini` (`%APPDATA%\StaticCodeAnalyser\redelphix.ini`), is created with a commented template on first use (a failed write never raises into a menu) and is re-read only when its file time changes. New engine function `uLocalization.TranslateTo(Lang, S)` translates into a given language without touching the active one (same .po cache); `tools/config_doc_gate.py` now also checks `redelphix.ini` (code, template, `reDelphix/README.md`).
- **reDelphix: quick-fix "Introduce local constant for N" for SCA014 (MagicNumber)** - writes `const MagicNr01 = N;` as an inline constant right before the statement with the if condition and replaces exactly that one literal of the condition (same planning as the code action "Introduce local constant for N", in one undo step; the name is written directly, no Sync Edit session opens); a branch without `begin` gets `begin..end`; the name is the first free `MagicNrNN` of the file - rename it by hand or with Refactor > Rename (Ctrl+Shift+E). Do not rename it in the IDE's Sync Edit mode: pressing Esc there damages the text. Same meaning as the literal. Refused for an ambiguous condition (the number twice), a literal on a continuation line of the condition, a stale line, the restrictions of the code action (`else if`, multi-line branch, directive, asm, initialization ...), files that FPC or a compiler before Delphi 10.3 builds (FPC switch or old version symbol in the unit or one of its includes - `jvcl.inc`, `VER320`, `CompilerVersion >= 33` ... -, an include not found next to the unit, a Lazarus project/package up to two directories above, `.pp`/`.lpr`, xEdit scripts, an old Delphi project in the same range - the nearest directory with Delphi project files decides: a `.dproj` with `ProjectVersion` below 18.5 or none, without `.dproj` a `.dof`/`.bdsproj`/`.bpr`/`.bpg` -, a network path or network drive, and the main block of a program/library).
- **reDelphix: quick-fix "Call inherited Create / inherited first in the constructor" for SCA096 (ConstructorWithoutInherited)** - inserts the call as the first statement of the body (own line, indented like the first statement; inline in a one-line `begin end;`). One entry per finding, the quick-fix picks the form: `inherited Create;` when `inherited Create` provably reaches TObject.Create: the class derives directly from TObject (`class`, `class(TObject)`, an unqualified interface declared at unit level as first entry - one nested in another class is not visible there) or from an ancestor without a constructor of its own (TPersistent, TInterfacedObject, TCustomAttribute - checked in the Delphi 23.0 and 37.0 sources; not when the unit declares that name itself) - same meaning, never a bare `inherited;` that would pass the constructor's own arguments; `inherited;` when the declaration carries `override` (marked as a behavior change: the overridden parent constructor now runs first). Refused for other ancestors without `override` (choosing the parent constructor is design), `override` with `overload`, delegation to another constructor (`CreateNew(AOwner)`, `Self.CreateEx`, or any constructor the class or an ancestor in the unit declares, e.g. an `OpenFrom` calling `OpenOptions`), an inherited method that is `abstract` in the unit, a `{$mode objfpc}`/`{$mode fpc}` file whose ancestor chain leaves the unit (FPC rejects `inherited` on an abstract method), a compiler directive in the ancestor list, blocked constructors (`raise`/`Assert(False)` first), any `inherited` in the routine text (comment, inactive branch), object/record/class helper, a class not (or twice) in the unit, `class constructor`, asm and directives between header and `begin`.
- **reDelphix: quick-fix "Call inherited last in the destructor" for SCA097 (DestructorWithoutInherited)** - `inherited;` as the last statement before the body's `end` (adds a missing `;` behind the last character of the previous statement, also behind a string literal); only with `override` on the declaration; marked as a behavior change unless the class derives directly from TObject (TObject.Destroy is empty). Refused when the body ends with Exit/raise/Halt/Abort/goto (also `System.Exit`, `System.Halt`, `SysUtils.Abort`) or contains Exit (also `System.Exit`)/goto at any depth, for a directive between the last statement and `end`, any `inherited` in the routine text, an abstract inherited destructor or an objfpc ancestor chain outside the unit (as SCA096), `class destructor` and asm.
- **reDelphix: quick-fix "Initialize Result with <value>" for SCA121 (RoutineResultUnassigned)** - `Result := <value>;` as the first statement, the value chosen from the return type T (taken from the header or, for an implementation header without signature, from the declaration in the class body): a literal where the type allows one (`False`, `0`, `''`, `#0`, `nil`, `[]`, `System.Low(T)` for a plain enumeration of the unit - qualified, so neither a member named like the first value nor any other `Low` in scope (a property or field of the class, an ancestor or a record, a unit variable) can hide it; `Default(T)` when the unit declares an identifier `System` itself; a type the unit declares itself at unit level counts by that declaration, a name it also declares inside another routine or a class body gets `Default(T)`), otherwise `Default(T)` (records, type parameters, unknown types); marked as a behavior change. `Default(T)` is refused in files with traces of compilers before Delphi 2009 (`jvcl.inc`, `jedi.inc`, `CnWizards.inc`, `IdCompilerDefines.inc`, `DELPHI2007_UP`, `VER150`, `CompilerVersion < 20` ...). Refused in files without an implementation section (xEdit/JvInterpreter scripts, includes - their interpreters lack `Default()`), FPC modes and `{$X-}` without `Result`, asm, directives between header and `begin`, an assignment to Result or the function name (or `Exit(value)`, also `System.Exit(value)`) anywhere in the body - also in an inactive `{$IFDEF}` branch - and return types that are not plain type identifiers or that the function declares again as a local type.
- **reDelphix: quick-fix "Initialize Result first: <statement>" for SCA196 (ManagedResultUninit)** - `Result := '';` (string family), `Result := nil;` (TArray/TBytes/dynamic arrays, interfaces of the unit or the Delphi sources) or `VarClear(Result);` (Variant, adding `System.Variants` to uses when missing) as the first statement of the function around the reported read; the function's name and return type must match the message. A type name the unit declares itself counts only by that declaration (`TBytes = array[0..3] of Byte` is refused); a declaration of the name inside a routine or class body refuses, since scope decides which one applies (also in an include file without a unit header). Refused for unproven types, `absolute Result` and asm.
- **reDelphix: quick-fix "Free X in a try/finally block" for SCA009 (MissingFinally) and SCA001 (MemoryLeak, variant freed-outside-finally only)** - keeps the creation, moves the lines up to the unconditional `X.Free`/`X.Destroy`/`FreeAndNil(X)` (also `SysUtils.FreeAndNil(X)`) of the same statement list one level deeper into `try` and the release (with a directly following `X := nil;` on its own line) into `finally`, `try`/`finally`/`end;` on their own lines; marked as a behavior change (Free now also runs on an exception and on Exit). Refused for a conditional, deeper or second release, a second assignment, nothing to protect, directives, labels/goto, asm, inline declarations at the level of the creation, multi-line strings, Break/Continue leaving the range, Exit when X is passed on (the jumps also as `System.Exit`/`System.Break`/`System.Continue`), X anywhere in a raise expression (also `RaiseOuterException(X)`), a release of X spelled differently (`TObject(X).Free`, `Self.X.Free`), X handed over without an exit - a direct argument of an add/insert/push/enqueue/register/attach/subscribe/put call (not InsertComponent/AddStrings), the whole right-hand side of an assignment to anything but a local variable (both also through a cast, parentheses or `as`: `List.Add(X as TObject)`, `FCurrent := TFoo(X)`), a method pointer `X.M` assigned to an `On..` event, `@X` - since the finally would free X while a holder still knows it, and an enclosing try whose handler names X; the message suffix "(try/except instead of try/finally)" only says that the method contains a try/except somewhere and does not restrict the quick-fix.
- **reDelphix: quick-fix "Release the lock X in a try/finally block" for SCA109 (LockWithoutTryFinally) and SCA153 (UnpairedLock)** - Lock/UnLock, Enter/Leave, Acquire/Release, BeginWrite/EndWrite, `TMonitor.Enter/Exit(O)` and `Enter/LeaveCriticalSection(CS)`; the quick-fix determines the release itself (same receiver or argument, compared as text - SCA153 accepts any `unlock`/`release` in a 200-character window, even of another object) and is refused for Exit (also `System.Exit`), an early or second release (also spelled differently: `Self.FLock.Leave`, `FLock.Release` after `Enter`, `LeaveCriticalSection(Self.FCS)`), a second lock of the same object, `TMonitor.Enter` with a timeout or `TMonitor.TryEnter` (a condition, own reason) and an enclosing handler releasing it.
- **reDelphix: quick-fix "Free the buffer X in a try/finally block" for SCA156 (GetMemWithoutFreeMem)** - `GetMem(P, N)`, `P := AllocMem(N)`, `var P := AllocMem(N)` and `P := GetMem(N)` with `FreeMem(P)` (a directly following `P := nil;` moves into `finally`); `System.GetMem`/`System.FreeMem` included; only for a local variable of the routine (after the `finally` a field, global or parameter would still know the freed buffer, and a finalization or destructor would free it twice); refused for ReallocMem, `Result`, a first argument that is not a plain identifier, an allocator qualified by anything but `System`, when P is changed in the range (also through a cast) or freed spelled differently, and when P is handed over without an exit like an object.
- **reDelphix: quick-fix "Delete unused routine X" for SCA164 (UnusedRoutine)** - deletes the free routine from its header to its `end;` together with nested routines, the comment/`///`/attribute lines directly above, one blank line and a `forward` declaration; offered only when the name occurs nowhere else as code in the file (inactive `{$IFDEF}` branches included), in no string literal and no directive, and refused for overloads, `export`/`public`/`external`, `{$L}`, `{$I}` in the implementation section and switch directives in the range.
- **reDelphix: quick-fix "Delete unused private method X" for SCA147 (UnusedPrivateMethod)** - deletes the declaration (with its `///` doc) and the implementation; refused outside `private`, for virtual/override/message/overload methods, attributes, `{$RTTI}`, interfaces declared in another unit, a sibling `.dfm`/`.fmx`/`.lfm` naming the method and any other use.
- **reDelphix: quick-fix "Delete commented-out code" for SCA070** - deletes exactly the region the finding covers (a `//` line, a comment behind code from its column, the content lines of a multi-line `{ }`/`(* *)`); the delimiters go only when the comment is empty afterwards, a directive, doc comment (`///`, `{*`, `(**`), file header comment, TODO/FIXME/HACK/XXX or `noinspection` in the range blocks it, and a Delphi 12 multi-line string is never taken for a comment.
- **reDelphix: quick-fix "Remove unused variable X" for SCA053** - removes the declaration (`X: T;` with its line, one name of `A, X, B: T`, the `var` keyword when the section becomes empty, an inline `var X: T;`) after checking that the name occurs nowhere else in the routine text, including nested routines, inactive `{$IFDEF}` branches and `asm`; `for var`, a local `resourcestring` section read as a variable, initializers, `absolute`, attributes, directives in the section and managed records (`class operator Initialize`) get no quick-fix.
- **reDelphix: twenty simple quick-fixes, one planner unit each (`reDelphix/source/uRdx*Fix.pas`)** - SCA002 add `raise;` to an empty except block, SCA159 add `raise;` to an empty `on` handler, SCA046 replace `to` with `downto` or swap the loop bounds, SCA060 replace a `goto` to the end of the routine with `Exit`, SCA061 replace the tabs of the line with spaces, SCA063 remove trailing whitespace, SCA064 write a keyword in lowercase, SCA065 replace `// NOSONAR` with a `noinspection All` marker above the line, SCA068 remove the trailing comma before `)`, SCA076 split a grouped declaration into one line per name, SCA077 replace an empty `with X.Add(T) do begin end;` by the call, SCA083 remove an empty `try`/`finally`, SCA093 remove the second (or first) of two identical `inherited` calls, SCA094 remove redundant inner parentheses, SCA115 `https://` instead of `http://`, SCA161 `NativeInt`/`NativeUInt` instead of 32-bit casts in a pointer subtraction, SCA179 add a reason to `[Ignore]`, SCA180 remove a duplicate attribute, SCA181 add a category name to `[Category]`, SCA183 remove the blank lines between an attribute and its element. The ones that change behaviour (SCA002, SCA046, SCA065, SCA093, SCA115, SCA159, SCA161) carry the "(changes behavior)" mark and never run from the keyboard shortcut; each refuses with a reason where the text reader cannot prove the edit (comments, strings, directives, a moved line). The `code-aktionen` profile (`reDelphix/data/profile-code-aktionen.json`) now enables all of them.
- **reDelphix: realworld probe of the code actions without the IDE** - the per-finding logic of the provider moved into the ToolsAPI-free unit `reDelphix/source/uRdxActionCore.pas` (`TRdxActionCore.Describe`: recipe, menu text, reason, kind, behaviour mark, variant and edits of every entry); the IDE provider and the new console tool `reDelphix/tools/probe/RdxActionProbe` (Win64) share it. The probe scans each file of a site list with the engine, takes the real finding (or, when the single-file scan does not produce it - findings that need the project index, such as the unused family -, rebuilds it from the SARIF fields the site list carries; column `Quelle` = scan/sarif) and writes one CSV row per entry - offered or not, reason, menu text, behaviour mark, and the affected lines before/after applying the edits the way the editor does. `reDelphix/tools/probe/sites_sample.py` draws a reproducible per-rule sample from a SARIF run (seed, at most 25 % per repository, files with identical content once, message/endLine/variant/confidence per site, the population per rule in `counts.tsv`, `--selftest`). No change to what the IDE offers.
- **Tools: `tools/gen-quickfix-doc.py` generates `reDelphix/QUICKFIXES.md` and keeps it current** (CI workflow `.github/workflows/quickfix-doc.yml`, `--selftest` and `--check`) - every quick-fix with its menu texts in en/de/fr, behaviour mark, locks and example; `--check` also fails when a rule with a quick-fix is missing from the `code-aktionen` profile, and stops when a unit outside the ones it reads sets the behaviour mark. The i18n workflow runs **`tools/po_placeholder_gate.py`** (format placeholders of msgid and msgstr must match in `i18n/*.po`). **`tools/compile_sanity_gate.py`** gained check 3c (reserved word as a field, variable or parameter name, also behind `const`/`var`/`out` and as an inline `var` - E2029) and 3d (generic type in `F := TGen<A>.Create` differs from the declared `F: TGen<B>` - E2010; a different generic head such as `TObjectList<T>` for `TList<T>` is accepted), a `--selftest` with mutants of both, and `--all` now covers `reDelphix`.
- **SARIF: `--sarif-editor-help` names the editor helps of each finding's rule (`properties.editorHelp`)** - optional, off by default (without the switch the SARIF is byte-identical to before; the GUI export menu and the IDE never write it). One entry per menu entry of a reDelphix code action as `id:effect:slug` on one line, e.g. `["SCA017:changes:put-debug-output-in-ifdef-debug","SCA017.2:changes:delete-debug-output"]`: `id` is the rule ID (`.2` for a second entry), `effect` `same` / `changes` (changes behaviour) / `depends` (depends on the finding) / `template` (SCA003, writes nothing into the source), `slug` names the English menu text. 104 entries on 96 rules; findings of rules without a help carry no such field, `tool.driver.rules[]` carries the same list. The CLI does not link reDelphix - the list is the new catalog field `editorHelps` in `rules/sca-rules.json` (schema, compiled-in fallback `uRuleCatalogData.inc`, `TRuleMeta.EditorHelps`; `editorHelp` stays, true exactly when the list is not empty), shown per rule in `docs/rules.md` ("Editor help"). `tools/gen-quickfix-doc.py --check` fails when the list differs from the reDelphix fix table, its second entries, behaviour marks and recipes; `tools/gen-rules-inc.py` and `tools/rules_doc_gate.py` check form and documentation.
- **HTML reports: the editor helps of each rule in the finding details and in the rule report** - on by default, `--html-no-editor-help` leaves them out (the report is then the one without them; `THtmlReportOptions.EditorHelp`, also used by `TScanResult.WriteHtml`). The rule report of the `--report-html` page gets a column "Editor helps" with the list of each rule (from `editorHelps` in the rule catalog): the id (`SCA017`, `SCA017.2`), the menu text read from the slug (`put-debug-output-in-ifdef-debug` -> "Put debug output in ifdef debug") and the effect, translated by the language switch of the page (en/de/fr). The details of a finding show the same list in one line "Editor helps: ..."; the list stands once per rule and a finding carries only a reference of about 40 bytes, so the report does not grow by the list with the number of findings. The workbench page of the GUI and the IDE (export menu "HTML report (all findings)...") shows the same list in the language of the page as the first line of the rule documentation in its drawer - once per rule, no extra byte per finding (`TFindingsWorkbenchExport.BuildHtml`/`Run` parameter `AEditorHelp`, default on; off gives the page byte for byte as before). Texts of both pages come from one table (`uWorkbenchI18n`), the list markup from `TExporterHtml.EditorHelpHtmlJeArt` and its style from `TWorkbenchStyle.EditorHilfenCss`. CSV, JSON and Sonar carry no editor helps; SARIF keeps the opt-in `--sarif-editor-help`.

### Changed
- **Rule texts in German and French: long descriptions for all 205 rules, one glossary for names and short descriptions** - the rule pages (`docs/rules/de`, `docs/rules/fr`) and the in-app rule help now show the long description in German and French instead of the note that it exists only in English; the translations are also compiled into EXE and plugin, so they show up without the loose `rules\sca-rules.<lang>.json` files. Names and short descriptions of both languages (rule list, help, German/French SARIF and HTML from the EXE and the plugin) follow the same glossary as the long texts: German "Abschnitt", "Fund", "Typecast", "Ausnahme", "Compiler-Schalter"; French "unité", "littéral de chaîne", "identificateur", "masquer", missing accents fixed; four short descriptions that still described an older English text (SCA003, SCA017, SCA018, SCA178) were brought in line. Finding messages, rule IDs and fingerprints are unchanged (SARIF fingerprints use the English text). Three English long descriptions were corrected along the way: SCA057 (the threshold of 3 is fixed, not configurable), SCA147 (no longer points to a 'Not reported' section that does not exist), SCA162 (SHAttered was an identical-prefix collision; chosen-prefix followed in 2020).
- **17 fixed finding messages are shown in the UI language in the standalone EXE and the IDE plugin; reports, SARIF and baselines keep the English text** - messages without a name or number in them (for example SCA097 "Destructor has no `inherited` call ...", the four "Length(...) ... is always True/False" forms, the `[Category]`/`[Ignore]`/`[TestFixture]` messages) now appear in German or French in the finding grid of the EXE, the IDE dock, editor hint and messages view, the hints of the finding action menu and the Jira/clipboard copy texts; the search box of the finding list finds both the English and the shown text, and sorting by message follows the shown text. The finding itself keeps the English sentence, because it is part of the baseline fingerprint and the SARIF line hash: CLI output, SARIF, JSON, CSV, Sonar, HTML reports, the LSP server and baselines are unchanged. Messages that carry names or numbers (most rules) stay English for now.
- **SCA114 is a review hint** - severity Hint instead of Error, impact LOW instead of HIGH, new name and texts. The old text promised an access violation and recommended `WaitFor`, which `TThread.Destroy` already does and which can hang on a thread that never started. The texts now say what to check: `Execute` and `Terminated`, the thread destructor, `FreeOnTerminate`.
- **SCA108 is a Warning with a new message** - severity Warning instead of Error, Sonar impact RELIABILITY MEDIUM instead of HIGH. The old message claimed a classic deadlock (the worker waits for the UI thread, which waits in `WaitFor` or `.Free`), but `TThread.WaitFor` in the main thread processes synchronize requests, and a destructor called from the main thread runs `Synchronize` directly. The message now states the one case that hangs and suggests `OnTerminate` or the end of `Execute`.
- **SCA136 no longer claims an unconditional leak** - the message said "partially-initialized fields leak on the exception path", but Delphi and FPC call the destructor of the half-built instance when a constructor raises, so the fields leak only if that destructor does not free them. The message now says so and names what the rule checked. The rule page no longer claims that the detector ignores the destructor: it reads the destructors of the class in the same unit and stays silent when they free every allocated field; freeing through a property, a helper method, an owner component or a destructor in another unit is not recognised.
- **Export menu: "Sonar: send selected as external issue" is now "Sonar: write selected as external issue"** - the entry writes files and sends nothing.
- **The "Method" of a finding is only filled in when the line lies inside a routine** (GUI grid, file panel, IDE dock and messages, CSV/JSON/HTML/workbench exports, copy texts, baseline files) - rules that report by line (comments, class declarations, encoding, layout ...) used to get the name of the last routine header ABOVE the line, even when the line was outside every routine: a comment between the `const` block and the first implementation showed the method whose interface declaration came last, a comment between two routines the earlier one, class declarations, `initialization`/`finalization` and the program block the routine before them. Now only a routine with a body whose lines (header to closing `end`) contain the finding gives its name; nested routines still count for the outer one. Findings reported on a form file (`.dfm`/`.lfm`, e.g. DfmDefaultName, DfmHardcodedCaption) no longer get a name from the routines of the `.pas`. In both cases the method is now empty (many rule-by-line findings; finding count, rule, line, message and SARIF are unchanged). Known limit: where the parser ends a routine too early (an anonymous method as an argument) or finds no end at all (a routine without a header), a finding in the body is reported without a method as well. **Baselines:** the method is part of the baseline fingerprint, so these findings get a new fingerprint. Baselines with a `contextHash` (written since v0.9.8) still match them as long as the lines around the finding are unchanged; older baselines show them once as new. Outside routines all findings of one rule in one file with the same message now share one fingerprint (as findings inside one routine always did); since baselines are now matched by count (next entry), each baseline entry still covers only one of them, so a new finding of the same rule and message there shows up as new.
- **Baselines are matched by count: each baseline entry covers at most one finding** (`--baseline` in the CLI, the engine API, the IDE silent run, the "only new findings" filter of the GUI and the IDE dock with its filter counts, and the "Load baseline" button of the HTML report) - the baseline fingerprint has no line in it, and until now a finding counted as known as soon as its fingerprint (or its context hash) appeared anywhere in the baseline file: ONE entry hid EVERY finding with that fingerprint, including findings added after the baseline was written. The file already holds one entry per finding (format unchanged, old and new files work both ways), and these entries now count: two entries with the same fingerprint cover two findings, a third one is new. Findings are matched in three passes, each entry used once: fingerprint and context hash both equal first (so an unchanged finding keeps its own entry), then the context hash alone (code unchanged, method renamed or message changed), then the fingerprint alone (code around it changed, or a baseline older than v0.9.8 without context hashes); within a pass the first free entry in file order wins. The findings are taken in a fixed order (file, line, rule, message, method) and not in the order of the list, so the CLI, the GUI, the IDE dock (also after a watch run) and the IDE silent run mark the same findings as new; in the context-hash pass findings whose fingerprint is not in the baseline at all go first, so a finding that can still be matched by its fingerprint does not take the only entry of one that cannot. The HTML report only knows fingerprints (no context hash): a finding whose fingerprint changed but whose code did not (method renamed) is new there and known in the CLI, as before. **Existing baselines:** where a file has more findings of one kind than the baseline has entries, the extra ones now show up as new - a CI gate can count more new findings without a code change; for this counting effect, these are exactly the findings that were hidden before. Nothing is hidden that was shown before. Findings can also show up as new for other reasons, such as a new fingerprint (previous entry) or a changed message. The HTML report counts the same way by fingerprint ("fixed" = entries that no finding used). `TBaselineSet.Contains` still answers the question for a single finding; lists go through `TBaselineSet.CoveredFlags`/`NewOnly` (new matcher class `TBaselineMatcher`).
- **IDE: the text-only finding hint is dismissed by a double click** - in the editor colour scheme "Text" (one-line hint, no window) a single click on the hint text no longer removes the finding; a double click on the same hint does (own check against the system double-click time and area, in case the editor reports no double click). Option text, `analyser.ini` comment and translations (de/fr) say so.
- **Finding action menu: half as wide, nothing lost** (light bulb, editor context menu and dock grid of the IDE plugin) - a finding header shows the rule id and the short rule name instead of the message; an action shows only its own text (a behaviour change keeps its "(changes behavior)" marker, a disabled entry adds the short reason in parentheses; no shortcut-column marks - under the IDE's VCL styles the tab was drawn as a wide gap); the full explanation and the finding message move into the item hint (status line). "Suppress here" / "Suppress in this file" of all findings move into one "Suppress" submenu at the end (grouped per finding under `SCAnnn  Kind`, the `// noinspection` marker in the hint; Ctrl+Alt+S still names it). Executable quick-fixes and code actions show the light bulb, "Suppress" an eye icon, the finding headers in the submenu the SCA owl.
- **Tools: `tools/rdx_i18n_gate.py` lists German texts in `reDelphix/source` that bypass `_()`** (allow list `tools/rdx_i18n_gate.allow`, `--report`, `--unit`, `--selftest`) - also single words, compounds such as `Formdateien`, German verb and noun endings, transcribed umlauts and `%d` with a capitalized noun - and every `_()` whose argument `tools/i18n_extract.py` cannot read (`_(AWhat)`, `_(Format(..))`). A German text made only of words it does not know stays silent, so a green gate is no proof. The gate does not run in CI.
- **reDelphix: the SQL template for SCA003 (SQLInjection) only parameterizes values ("Copy parameterized template to clipboard")** - an operand becomes a parameter only where SQL expects a VALUE (after `=`, `<>`, `<`, `>`, `LIKE`, `BETWEEN`/`AND`, as an element of `IN (..)`/`VALUES (..)`, after `LIMIT`/`OFFSET` only `IntToStr(x)` - MySQL would get a text `'10'`); an operand inside a SQL string turns the whole string into one parameter (`LIKE '%' + X + '%'` -> `LIKE :X` with value `'%' + X + '%'`; also `N'..'`, a PostgreSQL `::type` behind it stays), `IntToStr(x)`/`QuotedStr(x)` bind `x`. Refused with a reason (greyed out): DDL/DCL and procedural blocks (`BEGIN`, `DECLARE`, `EXECUTE BLOCK`) for the REST of the text, also behind `;` (procedure/trigger bodies; `CREATE TABLE ' + T + ..` - until now `CREATE TABLE :p1 (.., :p2)` with `// <Query>.ParamByName` pseudo code), table/column positions, a bare operand in a join condition (`ON a.id = ' + X`), operands glued to an identifier, a single operand or quoted string forming a whole `IN`/`VALUES` list, statements not starting with DML or a clause, a positional `?` in the text, chains without any SQL literal, calls that execute the text without a parameter channel. Constants proven in the source (untyped, visible - unit from the declaration on, a local one up to the end of its own routine, a class constant only in the methods of its class -, no other declaration of the name, not even an inline variable `var X := ..`/`for var X in ..`) are read for the judgement, but their NAME stays in the template (`'.. FROM ' + TBL + ' WHERE id = :Id'`; "only constants" -> no template); for `Q.SQL.Add(..)` the earlier `Q.SQL.Add` lines of the same routine up to `Q.SQL.Clear`/`Q.SQL.Text :=` are read too (statement kind, DDL lock; their placeholders and those of later lines are taken); parameter names come from the operand (`AColumnTypes` -> `:ColumnTypes`, collisions get 2, 3, at most 30 characters, an Oracle/SQL-92 word gets a `p` prefix such as `:pRows`, non-ASCII -> `:p1`); a proven ADO object (`TADOQuery`/`TADOCommand`/..., `Data.Win.ADODB` in uses) gets `X.Parameters.ParamByName`; `X.ExecSQL(..)` with FireDAC proven (FireDAC.Comp.Client in uses, X declared as TFDConnection) uses the overload `ExecSQL(SQL, [values])`, a string buffer gets `// bind parameters: ..` lines.
- **reDelphix: the SCA126/SCA084 quick-fixes (`X = nil` -> `not Assigned(X)`) now accept classes and interfaces of the Delphi RTL/VCL/FMX/Data sources as proven types** (generated list `uRdxRtlTypes.inc`, `tools/gen-rtl-types.py`; `var X: TBitmap = nil` is no longer misread as a declaration of `TBitmap`); a customer type from another unit still gets no quick-fix, since a function type there would be called by `= nil` but not by `Assigned()`.
- **CLI: a relative `[Baseline] File=` is resolved against the project
  first, then the working directory.** Until now the CLI took the
  value as written, i.e. relative to the directory the CLI was
  started from, while the GUI and the IDE plugin resolved it against
  the project (or group) directory. The CLI now uses the same rule as
  the other two hosts - the directory of the `.dproj`/`.groupproj`,
  otherwise the `--path` root - and falls back to the old behaviour
  only when the file does not exist there but does exist relative to
  the working directory; that fallback is announced with a
  `Baseline: ... using the working directory` line, so a CI job that
  relied on it keeps running and shows why. A file that exists in
  neither place stops the run with an error that lists both paths.
- **Suppressing a form-file finding (`.dfm`/`.lfm`) now writes the
  file-wide marker** `// noinspection-file <Rule>` into the sister
  unit instead of a per-line marker above the unit line whose number
  happened to match the form line. The per-line form was correct only
  until the next edit above it shifted the line numbers - the
  file-wide marker is not tied to a line, and it is the same marker
  the Claude prompt has recommended for form files. A second request
  for the same rule on the same form reports that the marker already
  exists instead of adding another one.
- **Test projects: `TESTINSIGHT` only in the new build configuration `TestInsight`** (`TestProject`, `reDelphix.Test`, `VarNameProject.Test`) - the define sat in the Base group (in `reDelphix.Test` in Debug and Release), so every IDE build ran through TestInsight, ignored the DUnitX switches `--run`, `--include` and `--exclude` and ended with exit code 0 without a TestInsight server. Debug and Release now build the console runner with NUnit XML and exit code 1 on a red test; choose the `TestInsight` configuration (a child of Debug) for the IDE test panel. TestInsight is no longer needed to build the tests.
- **Docs: the `strict` profile adds SCA007 only in the CLI** - `--profile strict` (or `[Rules] Profile=strict` in a CLI run) also runs SCA007 (unused uses) without `[Detectors] UsesCheck=1`; the standalone EXE and the IDE plugin treat `strict` like any other profile and need `UsesCheck=1` for SCA007. The profile guide and the README now say so.
- **Claude prompt: a custom rule's `fix-hint` appears under "Fix hint"** instead of "Rule description".
- **Test projects: `TestProject` and `VarNameProject.Test` fail a test without assertions in Debug and Release as well**, as `reDelphix.Test` and the TestInsight configuration already did. HowTo_Tests now recommends `--exit:Pause` as run parameter so the console window stays open after F9.
- **Translations: the editor marker colour scheme names are part of the translation template** - "Default (bright colors)", "Gray (neutral)" and "Subtle (muted colors)" were translated but missing from `i18n/template.pot`, so a `msgmerge` would have marked their translations obsolete. They are extracted again.

### Fixed
- **Rule pages match the detectors** - 16 bad examples that reported nothing now report, the good example of SCA019 no longer does, and thresholds and limits follow the code (SCA012 needs more than 50 lines and 30 statements, SCA013 more than 5 parameters, SCA015 three literals in one file, SCA049 a literal K of at least 2, SCA010 does not check `/`). Texts of SCA108, SCA136 and SCA158 described other failures than the code can cause. A new catalog field `defaultConfidence` marks 25 rules whose findings appear only with `[Rules] MinConfidence=low`; the rule pages say so. Rule texts no longer name internal documents.
- **Output redirected from cmd.exe arrived in the console** - `sca.exe ... > log.txt 2>&1`, `| findstr` and `> NUL` from cmd.exe left the file empty, because attaching to the parent console replaced the inherited handles. The analyser now keeps redirected stdout and stderr. Git Bash, PowerShell pipes and CI runners are unchanged. In PowerShell 5.1 use `| Out-File`, as `>` stays empty for GUI-subsystem programs.
- **`[PathOverrides]` examples in a new `analyser.ini`** - the commented examples now start with `**\`, the old relative patterns never matched because globs are compared with the full path. Existing files are not changed.
- **Docs checked against the code** - the reference, API, setup, build and test guides were corrected where they described other behaviour than the code has: button and menu tables, severity and threshold values, baseline refresh and paths, profile contents, boolean ini values (`1`/`0`, not `True`), where `analyser.ini` is read from, the Sonar coverage table. In the examples, the word rules of `profile-legacy-migration.yml` fire again (a `word` pattern is escaped, so `\b` in it matched nothing), and `pr-comment-bot.ps1` ends with exit code 0 when `gh` or `glab` is missing or fails, instead of reporting success or aborting.
- **Examples that did not work** - the pre-commit hook let commits through: PowerShell waits for the analyser, a GUI-subsystem program, and passes on its exit code only when its output is piped, so `pre-commit-sca.ps1` and the GitHub Actions example now pipe it through `Out-Host`, and the hook is installed through a small sh wrapper. MSBuild option A now copies the PropertyGroup, without it the gate never ran. `file-include` patterns in the custom-rule examples start with `**/` and use the block list, the flow form is ignored. The SVN hook is a Windows `pre-commit.cmd` that scans the files of the transaction.
- **Docs that did not match the code** - `[PathOverrides]` takes `drop:` and `severity:<level>:` with globs that start with `**\`, other lines are ignored silently. `--min-confidence` does not exist, it is `[Rules] MinConfidence` in `analyser.ini`. Building from source starts with `SCA.Engine` and `SCA.SharedUI`. The DUnitX runner selects tests with `--run:Unit.Class`, `--include`/`--exclude` filter categories. `SCA.CLI.Demo` has its own exit codes, not those of the CLI. The ShowcaseDemo script turns on `UsesCheck=1` for SCA007 in the IDE.
- **SCA133 and SCA140 texts** - SCA133 described a runtime access violation, but Delphi (E2145) and FPC reject a bare `raise;` outside a handler; the rule stays on Error. SCA140 named a limit of 3 `Exit` calls, the detector reports from 7 on; the examples now trigger accordingly.
- **Sonar export: the impact of a rule follows the findings of the run, not the default confidence of its kind** - Sonar has a severity per rule only, and the cap looked at the kind alone: a rule with default confidence high kept its full impact when the run had only unproven findings (SCA202, SCA203, SCA205 without evidence, SCA097, SCA166), and a rule with default confidence medium stayed capped despite a proven finding (SCA001 proven-leak, SCA004, SCA109, SCA121). Now the strongest finding of the rule in the export decides: one finding at full severity keeps the catalog impacts, otherwise they are capped (Warning to at most MEDIUM, Hint to at most LOW). Rule IDs and issue history stay, the impact of a rule can change from run to run; `[Rules] EvidenceTiering=0` behaves as before.
- **Sonar export: a read error after opening a file no longer moves its findings to file level** - `TFileStream.Read` reports a failed read as 0, so the file counted as readable with too few lines and every finding behind them lost its line. The line count now only applies if all bytes of the file were read; otherwise the finding is exported unchanged, as for a locked file.
- **IDE watch mode: the findings of the form file are replaced, not added again** - a watch run of a unit also delivers the findings of its `.dfm`/`.lfm` (DFM rules), but only the findings of the unit were removed before the new ones were added, so every save added another copy of the form findings to the dock. Now the old findings of the form file with the same name are removed as well. With the counting baseline match (see Changed) the extra copy would otherwise have shown up as a new finding under "only new findings".
- **Sonar Generic Issue export (`--sonar-export`): every issue now matches a file and a line SonarQube knows** (round-trip check 2026-10-29) - `filePath` takes its spelling from the disk, folders included (the engine builds a form file name from the unit name, so `ABOUT.DFM` was exported as `ABOUT.dfm` and Sonar dropped the issue as an unknown file: 960 issues in 48 files of the real-world corpus); an issue in a binary file (binary DFM, any file with a NUL byte) or on a line behind the end of the file is exported on file level without `textRange` (before, the scanner stopped with "N is not a valid line for pointer": 1,232 issues, 1,223 of them in binary DFMs), and `endLine` behind the end of the file is clamped to the last line; lines are counted like Sonar (CR, LF and CRLF). The issues no longer carry `engineId` (a field of the deprecated format; the engine stays on the rule). Custom rules (`--custom-rules`): a rule declared with `severity: hint` was missing from the export (its YAML severity was compared with the catalog placeholder), now it is there; every custom rule gets its own name ("User-defined custom rule PROJ001") and an impact from its YAML severity (error -> HIGH, warning -> MEDIUM, hint -> LOW) instead of the shared MAINTAINABILITY/MEDIUM; a path override that downgrades a custom-rule finding still keeps it out of the report unless `--sonar-keep-downgraded` is given. Findings capped by the evidence policy (confidence medium -> at most Warning) no longer count as downgraded and are exported (real-world corpus: +726, among them almost all of SCA001, SCA003, SCA004); only a user downgrade (`[PathOverrides]`) keeps a finding out. The strongest finding of a rule in the run decides its impact; SCA004 without a proven finding arrives as SECURITY/MEDIUM. UTF-16 files with BOM count as text, not binary. **What changes in an existing Sonar project:** issues that were dropped before (wrong spelling, hint custom rules, capped error rules) appear as new; issues of binary DFMs move to file level, and custom rules change name and impact. New tools `tools/sca_sonar_validate.py` (offline check of a report against the specification per server version and against the files under `--base-dir`; `--selftest`) and `tools/sca_sonar_reconcile.py` (compares a report with what the server imported, GET only, token from `SONAR_TOKEN`, follows no redirect; `--selftest`).
- **reDelphix: the SCA001 quick-fix "Free X in a try/finally block" is now also offered for files the findings dock does not show** - the light bulb and the editor context menu work on copies of the last silent scan of a file; the copy left out the leak variant, so the quick-fix was always refused there (with the reason "no quick fix for the variant ... - only for freed-outside-finally (Free present, but beside the finally)"). A finding is now copied in one place (`TLeakFinding.CopyFrom`/`Clone`) with all its fields, also by the dock's properties cache, whose copies lacked the detector severity saved before the evidence policy capped it. A test enumerates the fields by RTTI and fails when a new field is not copied. CLI, exports and baselines do not copy findings and are unchanged.
- **SCA139 (FreeWithoutNil) also reports a field `Free` that is the last call of a method; fewer false alarms on locals and globals** - the exemption "last call, nothing can use it afterwards" was wrong for fields: the object outlives the method, so `TearDown`, `Reset` or `FormClose` leave the field pointing at freed memory, and in a constructor Delphi calls the destructor on every exception, so `try ... except FA.Free; FB.Free; raise; end;` frees both fields twice (only `FA` was reported). The exemption now applies only to standalone routines that free a global as their last call (cleanup at program or script end) and not before a `raise`. In the same change the detector skips `const`/`constref` parameters (the modifier was part of the parsed name, so only parameters without modifier were skipped; `var`/`out` stay reported, the caller's variable dangles), inline and local constants (`const L = TList.Create;`), `BeforeDestruction`, `DoFree`, `FinalizeClass` and standalone `Finalize*` routines (cleanup at program or script end; a `Finalize` method stays reported - the object lives on). Reference corpus estimate: realworld +316, Lazarus +79; a sample of the additions held about 10 % false alarms. Rule text updated.
- **SCA164 (UnusedRoutine) no longer stalls a scan on an include path in a comment** - the detector reads the `{$I}` includes of the implementation section to find callers; it took them from the raw lines, so a `{$I \\server\share\defs.inc}` quoted in a `//` comment went to `FileExists` and waited about 21 s for the unreachable server on every scan of that file (one self-scan spent 20,959 of 21,302 ms in that file, `--time-detectors`). Include directives now count only in code (not in `//`, `{ }`, `(* *)` comments or string literals), and an absolute include target on a network path (UNC, network drive) is never read - unreadable means no evidence, the finding stays.
- **reDelphix: the SCA126/SCA084 quick-fixes and the `nil` value of SCA121/SCA196 also accept the classes and interfaces of the Delphi sources that are declared with a capitalized keyword** (`IDECommands = Interface`, `TIBXParams = Class` - about 100 declarations in ToolsAPI, IPPeerAPI, IBX, Indy and DataExplorer); `tools/gen-rtl-types.py` read `= interface`/`= class` case-sensitively, the generated list `uRdxRtlTypes.inc` now has 41,025 names (97 more).
- **reDelphix: a local long path (`\\?\C:\..`) is no longer taken for a network path by the include check of SCA164/SCA147, by SCA014 and by the project-unit index of "uses: X -> Scope.X"** - five places decided "is this file on the network?" with different rules. The include reader (SCA164 and SCA147 with an `{$I}` before `implementation`, all includes of SCA014), the project file check of SCA014 and the project-unit index took every path that starts with two backslashes for UNC and refused the quick-fix (or left the uses entry disabled) on a local long path, while the form-file check of SCA147 and the README already said local. One rule in the new unit `uRdxPaths` now serves all of them: UNC, also with `/` and as `\\?\UNC\..`, and network drives (GetDriveType, declared without `Winapi.Windows`). The reasons shown are unchanged with one exception: a file on a network drive written as `\\?\Z:\..` was refused by SCA014 before as well, but named the whole path; its drive check now strips the long-path prefix and names the drive ("network path Z: - the quick fix reads no project or include files there"), as for `Z:\..`.
- **reDelphix: the SCA085 quick-fix names a comment inside `X.Free;` as the reason it is not offered** (`X{owned}.Free;`, `X.{c}Free;`, `X.Free {c};` - the detector reads the line without comments and reports these forms) instead of "X.Free; is no longer at the reported place" right after a scan; the comment check sat behind a raw-text match and never fired.
- **reDelphix: the SCA014 quick-fix names the digit-separator false alarm** - for `if X > 200_000` (also `200_000.5`) the detector reports "200" (it reads `_000` as an identifier); the reason now says so and names the literal instead of "line moved? Analyse the file again", which sent the user into a rescan that found the same finding.
- **reDelphix: "Remove ineffective suppression marker" (SCA165) no longer undoes "Suppress here" on a comment line** - the core suppresses a finding on the next non-empty line after a marker (a `//` TODO or commented-out code line) but SCA165 only checks the next code line, so it reports such a marker as ineffective; the quick-fix offered to remove it (also via Ctrl+Alt+F) and the finding came back. The quick-fix is now refused when a `//` comment line before the code is the marker's target and the marker's kind can be reported on a comment line (TodoComment, CommentedOutCode, NoSonarMarker, the line rules TabulationCharacter/TooLongLine/TrailingWhitespace, CustomRule, the encoding rules SCA185-SCA193, UnusedSuppression) - also across blank lines, for a marker behind code and for the upper one of stacked markers. A marker of a code kind with an explanatory comment below it (`// noinspection ExceptionTooGeneral`, comment, `on E: Exception do`) only acts on the code line, so it is still removed when the core reports it; a line starting with `{`/`(*` is code for the core and keeps the quick-fix. The false SCA165 itself remains a core issue.
- **reDelphix: "Suppress here" on a `//` comment line extends the marker that already targets it, also across blank lines** - it used to insert a new line between that marker and its comment line, which un-suppressed the other finding there; a marker that cannot be extended (`All`, marker behind code) now refuses the quick-fix if one of its kinds can be reported on that comment line.
- **reDelphix: findings outside Pascal source (.dfm, .ini, .dproj) no longer make the menu read the whole file** - the finding menu and the light bulb read and decoded the file (up to 1.8 MB for a .dfm) in the IDE main thread only to show "reDelphix: nothing to offer"; now that entry comes without reading. An SCA165 on a `; noinspection` marker in an .ini no longer shows a disabled "Remove ineffective suppression marker" with the wrong reason "no marker in the line".
- **reDelphix: "uses: X -> Scope.X" looks up the project's own units once per finding instead of once per uses entry, and never on a network path** - it used to walk all modules and search paths of every project in the group for each uses entry, in the IDE main thread and also for the light bulb; now one index (`TRdxProjectUnits`, built when the first entry asks) answers every entry of the file - a menu with several findings on uses lines builds it once per finding. Search-path directories and the unit's own directory on a UNC path or a network drive are not read; the entries are disabled with that reason instead of risking a seconds-long stall. The search path is now read from every level of the active configuration and platform - the configuration and its parents down to Base, each for all platforms and for the active one (`Base_Win32` included) - plus the inherited value of the platform configuration, so a path set on the platform level is found whether or not the IDE's inherited value includes `Base_Win32` (not verified in the IDE).
- **docs/configuration.md: an empty or unknown `[UI] Language` means English** (all three language versions) - the page said "system locale", but the code never reads the locale; the analyser.ini template already said so.
- **README and manuals follow the code** (README, `HowTo_Build`, `HowTo_Tests`, `DETECTORS`, `BRANCH_CHANGES`, `API.md`, configuration, CI examples) - dead paths and project names are gone, as are keyboard shortcuts and settings pages that no longer exist; rule and test counts match the catalog and the test project, the Delphi 13 build and the name of the executable in the release ZIP are right, the suppression marker is `// noinspection` everywhere, and the README and the installer document say how reDelphix gets installed.
- **reDelphix: the SCA053 quick-fix ("Remove unused variable X") no longer offers itself where the name can be used without appearing as code** - an `{$I}` include, a directive naming the variable or an `asm` block in its scope (`[ebp-4]` reaches the variable by stack offset), an FPC macro `{$DEFINE M := X}` in the file; nor for a `var X: T;` line inside an open parenthesis, which is a parameter of a procedural type or nested routine, not a variable. The end of the scope is now read by the shared routine reader: `End` used as a named argument (`Range(start := 0, End := 0)`) ended it early before, so a use behind it went unseen.
- **reDelphix: the SCA164 quick-fix ("Delete unused routine X") reads the `{$I}` files before `implementation` next to the unit** and is refused when one names the routine or cannot be found (it may declare it in the interface - E2065 after the deletion); includes in the unit header before `interface`/`uses` can only hold directives and are skipped. It is also refused for FPC modifiers in brackets (`procedure X; [public, alias: 'X_C'];`), names global FPC operators correctly, counts a call spelled with different umlaut case as a use, and leaves comment lines above the routine in place unless they name it - section headings, `// noinspection-file` and TODO no longer go with it.
- **reDelphix: the SCA147 quick-fix ("Delete unused private method X") checks interfaces like the detector** - `class(IForeign)` with the interface as the first entry, foreign ancestors of local interfaces, and `IInterface`/`IDispatch` members as method names refuse the quick-fix; comments above the implementation and umlaut spellings as for SCA164.
- **reDelphix: the SCA066 quick-fix ("Remove the empty parentheses") is refused for a name the unit declares as a property, also behind a path** (`Dlg.RefProc()`) - whether Delphi calls a property of a procedural type without `()` is not proven (FPC does, Delphi 12 is untested), and behind a path the quick-fix checked nothing before. A same-named method of another class loses its quick-fix too. The reason for event-like names (`OnIdle()`, `FOnChange()`) no longer claims that Delphi does not call a method reference without `()`; it says that a field is called and a property is unproven.
- **reDelphix: the SCA168 quick-fix ("Add an empty else branch", "Add an else branch that raises an exception") checks that the `case` is a statement** - a stale finding line on the variant part of a record put the `else` into the type declaration, which does not compile. Also refused: a `case` without any enclosing block (an include fragment) and an open `(` before the `case` with a compiler directive in between (a branch may leave it open).
- **reDelphix: the SCA122 quick-fix ("Use raise; to keep the original stack trace") is refused when the `on` variable is assigned between handler and `raise`** (`E := EWrapped.Create(..); raise E;` - `raise;` would re-raise the original object, not the new one).
- **reDelphix: SCA126 and SCA084 read a type nested in a generic class by its own name** (`TList<Integer>.TEmptyFunc` -> `TEmptyFunc`, not the outer `TList`) - the RTL list proved the outer class, so a nested procedural type could pass as a class and `F = nil` (a call) became `not Assigned(F)`; a field of such a type is read the same way.
- **reDelphix: the declaration lookups of the quick-fix planners read only the lines that name the word** (declared routine/property/type, field type, `class operator Assign`) - each one read every token of the file, about 0.1 s per lookup on 30,000 lines in the IDE main thread, several per finding. Now a few milliseconds for most names, one-letter names and the type parameter `T` included, and in no measured case slower than before (a field lookup for a name declared in hundreds of type bodies still walks those bodies); the answers are the same.
- **reDelphix: safer SCA053, SCA070, SCA164, SCA147 and SCA014 quick-fixes** - SCA053 no longer takes `End`/`Until` used as a named argument (`Doc.Range(Start := 0, End := 1)`) for the end of an inline variable's block: a use behind it went unseen, the quick-fix deleted a used declaration and a field or global of the same name silently took over the use; a use only in the `until` condition now counts too. A `// noinspection` marker behind a deleted line or above it (own line, behind the code above, above a routine header or `forward` declaration) refuses the quick-fix for SCA164/SCA147 and above the declaration for SCA053 - after the deletion it would have silently suppressed the findings of the next line; behind an SCA053 declaration the marker now stays as its own line. SCA147 reads the includes before `implementation` like SCA164 (a descendant class there may use the method as a property accessor - E2003 after the deletion). Include files are never read on a network path (UNC or network drive; an unreachable server stalled every menu in the IDE main thread for 9-16 s), `{$I \file.inc}` is looked up on the unit's drive instead of the IDE's current drive. SCA014: a blank line between the branch line and the statement no longer makes every click fail with "reopen the menu", and `End := 1` as a named argument no longer hides the main block of a program. SCA070 at the end of a file behind an emoji starts on the first half of the surrogate pair (every click failed before).
- **`--time-detectors` no longer loses sub-millisecond detector calls** - the per-detector table summed whole milliseconds per call, truncated, so every call under 1 ms counted 0 and on large corpora the table showed only about half of the real detector time. The engine now sums timer ticks per call and converts once for the output: `Total ms` with three and `Avg ms` with four decimals, numbers always with a decimal point (before: the locale's separator in `Avg ms` and `% Scan`), ties ordered by name, and a closing line `Timing format: 2 (...)` so readers can tell the formats apart. Columns, heading and the `Total:` line keep their wording; the scan log's `(langsam!)` line keeps whole milliseconds and its 500 ms threshold. New `tools/perf_ab.py` (A/B of two executables with sweep and leave-one-out per detector unit, reads both formats and refuses per-detector verdicts across them) and `tools/perf_rdx/` (reDelphix timing per finding with FPC, no Delphi build).
- **Standalone: a read-only `analyser.ini` is reported, and the theme and DFM-target choices are written like every other setting** - the dialect switch said "Dialect set to ..." even when `analyser.ini` could not be written (the single-key writer swallowed the write error and reported success); it now shows "analyser.ini is not writable". The light/dark choice (`[UI] Theme`) and the double-click target for .dfm findings (`[Editor] DfmTarget`) went through the Windows profile API, which reads the UTF-8 file as ANSI; both now use the comment-preserving writer of all other settings, and a missing `analyser.ini` is first created from the documented template.
- **Saving a setting no longer wipes an `analyser.ini` that could not be loaded** - the comment-preserving writer started from an empty list when loading failed, so the next save rewrote the file with only the keys just written. An older ANSI file without BOM (a hand-edited path with an umlaut) failed this way on every save; it is now read as ANSI, like the settings reader does, and written back as UTF-8 with BOM with all content kept. A file that exists but is locked or not readable is no longer written at all; the dialect and DFM-target choices then report "not writable".
- **Custom rules: `fix-hint` is shown** - the field was read from `analyser-rules.yml` and then dropped, so every custom-rule finding showed the same generic sentence. The text of `fix-hint` now replaces that sentence wherever a finding shows its hint: HTML report ("Note on this finding") and findings report, HTML-escaped in both, help panel and editor hint of the plugin, Jira text (single finding and list), clipboard text and Claude prompt. Rules without `fix-hint` keep the generic sentence. The text is not translated and leading or trailing blanks and line breaks are removed. SARIF, CSV, JSON and the Sonar export still carry only `message`. Findings, messages and fingerprints are unchanged.
- **CLI: a drive-relative `--path C:sub` is now made absolute** - it counted as absolute because it starts with a drive letter, so `--branch`/`--diff` searched for the repository from a relative path. Only `C:\...`, `C:/...`, UNC paths and paths starting with a separator are kept as written.
- **Custom rules: a `fix-hint` with line breaks is shown on one line** - a `\n` inside the quoted value reached the hint unchanged and broke the indentation of the clipboard text; every line break now becomes a single space.
- **IDE plugin: remaining fixed-language texts now follow the UI language** - the status line after "Ignore list..." was German in every language, the watch-mode status ("[watch] updated ...") and the severity tags of the multi-finding hover summary ("[ERROR]", "READ ERROR", "(unnamed)") stayed English, and the dock window title "Static Code Analysis", the "Plugin Open Error" dialog title and the Messages header line were never translated. All of them go through the translation now (the dock title and the View menu entry use the same text; the Tools menu entry keeps the product name, because the plugin has no relabelling pass on a language change).
- **HTML report: labels default to the language the report was generated in** - the report picked its label language from the browser and fell back to German, while the rule texts are baked in the language of the generating application (English for the CLI). The default is now the generation language (de, en or fr, otherwise en); a language chosen in the report itself still wins. The browser language is no longer used.
- **HTML report: German wording** - real umlauts instead of transliterations ("schließen", "Lösung", "zählt", "Prioritäten"), "Schweregrad" instead of "Severity", "Fund"/"Funde" instead of "Befund"/"Befunde" and impersonal phrasing in the German labels and in the German text shown before the script runs; the same umlaut fix in the "Close details" label of the HTML findings pages.
- **HTML report: French wording follows the house rules** - "résultat" instead of "détection"/"occurrence" for a finding, "sévérité" instead of "gravité", "Quick-Fix", a normal space instead of a non-breaking space before ":" and ";", and a straight apostrophe; the HTML findings and catalogue pages say "Masquer un résultat" (instead of "Supprimer une occurrence") for suppressing a finding, use « » for quoted prose and drop the space before "...".
- **HTML report: the last German-only texts are translated** - the tooltips and labels of the Theme and Baseline save/load buttons, the "Quick-Wins" filter option, the QF tooltip, the quick-wins heading and the "occurrences" count in the copied sprint list, and the screen-reader labels of the details drawer, its close button and the severity chart now switch with the report language like every other label.
- **UI translations reviewed, German and French** - every entry of `i18n/de.po` and `i18n/fr.po` was checked against the English text. German: "finding" is now consistently "Fund", "Analyse the file again" reads "Datei erneut analysieren", Sonar types (Vulnerability, Security Hotspot, Code Duplication) stay English as in the grid, severities read Fehler/Warnung/Hinweis, replacement umlauts (ae/oe/ue/ss) and informal "du" forms are gone, and about 60 wrong, half-English or ungrammatical messages were corrected (223 entries). French: consistent terminology (finding = "résultat", quick fix = "Quick-Fix", unit = "unité", cast = "transtypage", overload = "surcharge", severity = "sévérité", baseline = "référence"), Sonar issue types kept in English like the grid (Bug, Vulnerability, Security Hotspot, Code Duplication; tile "Bugs"), uniform typography (space before ";", straight apostrophes, no non-breaking spaces, "..." without space, « » instead of straight double quotes in prose), and about 20 mistranslations corrected.
- **`BRANCH_CHANGES` no longer recommends GetIt** - the install paragraph and the setup table of all three languages named the GetIt local package as a way to install the plugin. GetIt is suspended for 0.9.19; the setup is the way.

### Added - reDelphix, later quick-fixes

- **reDelphix: quick-fixes that remove code without effect** - SCA011 "Delete the unreachable code: N line(s)" deletes the statements behind an unconditional `Exit`, `raise`, `Break` or `Continue` up to the end of their statement list, whole lines only (the menu text names the count, since such code is often parked on purpose); SCA150 "Remove the always-true condition" resolves `if Length(X) >= 0 then` to its then branch (the always-false form stays with the author); SCA125 "Remove the empty override X" deletes an override that only passes on to its ancestor, declaration and implementation in one step, when the ancestor stands in the same file, so its visibility is proven; SCA079 "Merge with the previous const/var section" drops the keyword of the second of two equal `const` or `var` sections. None of them changes behaviour; each refuses with a reason where the text does not prove the edit (`reDelphix/QUICKFIXES.md` lists the locks).
- **reDelphix: quick-fixes that rewrite a statement** - SCA018 "Turn the last if into a guard clause with Exit" makes `if not A then Exit;` of the last `if A then begin .. end` of a routine and moves the block out one level (same meaning); SCA204 "Write Result instead of X" replaces an assignment to the function name by `Result :=` (same meaning, refused where the file has no `Result`, such as the FPC modes without it); SCA131 "Replace IfThen with if..then..else" turns `X := IfThen(C, A, B);` into a real `if` (changes behaviour: only the matching branch runs from now on).
- **reDelphix: quick-fixes for debug output and assertions** - SCA017 "Put the debug output in {$IFDEF DEBUG}" and "Delete the debug output" for `WriteLn`, `ShowMessage`, `ShowMessagePos` and `OutputDebugString` statements (both change behaviour: the output and the evaluation of its arguments go away in a release build, or in every build); SCA169 "Evaluate the condition outside Assert" turns `Assert(C, M);` into `if not (C) then Assert(False, M);` (changes behaviour: the condition now also runs without assertions).
- **reDelphix: quick-fixes for exceptions, threads and random numbers** - SCA127 "Raise EArgumentException instead (wrong argument)" and "Raise EInvalidOpException instead (invalid state)" replace the class name in `raise Exception.Create(..)` and add `System.SysUtils` when missing (both change behaviour: `on` handlers of that class now catch it, `E.ClassName` differs); SCA113 "Use X.Start instead of Resume" only when X was created suspended right before in the same routine (same meaning); SCA167 "Call Randomize in the initialization section" adds the call, and the section when the unit has none (changes behaviour: a repeatable sequence is gone).
- **reDelphix: quick-fixes for locale-dependent formatting** - SCA128 and SCA059 "Pass FormatSettings explicitly" appends the global `FormatSettings` to each locale-dependent RTL call of the line (`StrToDate`, `FloatToStr`, `FormatDateTime` ...) or to the `Format` call (same meaning, the overload without it reads the same variable); "Pass TFormatSettings.Invariant" passes the fixed format for files, SQL and logs (changes behaviour). The second entry is refused where the invariant format would break the code: a literal in the statement that does not fit it, a result shown on screen, a value evaluated together with another one in the routine, a class with its own format settings, a file that sets the global `FormatSettings` itself; a call of the same family elsewhere in the routine is named in the hint so that both change together.
- **reDelphix: quick-fixes for arithmetic and loop bounds** - all three change behaviour: SCA137 "Cast X to Int64 before multiplying" when the target is proven 64-bit and both operands `Integer` or `Cardinal`; SCA144 "Use SameValue instead of the exact comparison" (`IsZero` against a zero) when the operands are proven floats, adding `System.Math` when missing and refused for guards against an exact value such as a division check; SCA203 "Let the loop run 0 to L.Count - 1" changes exactly one place in the header of a `for` loop that runs one index past the end, as the detector's message says (`High(A)`, `1 to Length(S)` for a string).
- **reDelphix: quick-fixes for memory and ownership** - both change behaviour: SCA154 "Use SizeOf(X) instead of the pointer size" in `Move`, `FillChar`, `CopyMemory` and `ZeroMemory` when the call provably touches a single element; SCA174 "Use TObjectList<T> so the list frees its items" for a local `TList<T>` that takes freshly created objects, only when nothing else frees or keeps an item.
- **reDelphix: quick-fixes for routine signatures** - SCA054 "Prefix parameter X with "_" (intentionally unused)" renames the parameter in the implementation, every declaration and the `<param>` documentation; SCA170 "Declare parameter X as const" for unit-local routines that never write the parameter; SCA148 "Make X a static class method" for a method without any reference to its object, in a class that derives directly from TObject in the same file (same meaning for all three); SCA086 "Replace "out" with "var" for X" in declaration and implementation, same meaning for plain types, marked as a behaviour change only for managed or unknown types.
- **reDelphix: renaming quick-fixes** - one undo step, none changes behaviour: SCA106 "Write the method name as X" in the headers of declaration and implementation; SCA118 "Rename the exception class to X" with every use in the file, for a class only that file can see; SCA119 "Rename the constant to X" to UPPER_SNAKE_CASE with every use in the routine; SCA193 "Write the name in ASCII letters: X" replaces Cyrillic and Greek look-alike letters of a name at all its uses in the unit. Comments keep the old name; each is refused where the text leaves a reference open, such as a directive naming the old name.
- **reDelphix: quick-fixes for database code** - all change behaviour: SCA111 and SCA112 "Move Q.ParamByName('id') before the loop" and "Move Q.FieldByName('Amount') before the loop" put an inline variable (`var PrmId := ..`, `var FldAmount := ..`) in front of the loop and replace each same call inside it, so a missing parameter or field now raises even when the loop never runs; SCA199 "Use parameter name "X" from the SQL" corrects a `ParamByName` name that is exactly one typo away from a single SQL placeholder.
- **reDelphix: quick-fixes for digits and invisible characters** - none changes behaviour: SCA069 "Group the digits with "_"" for files that only Delphi 11 or newer builds; SCA188 "Remove bidi control characters (as #$ code in strings)" and SCA192 "Remove invisible characters (as #$ code in strings)" treat all such characters of the line in one step: deleted in a comment, written as `#$xxxx` in a string literal so that its value stays the same.

### Added - reDelphix, code actions without a finding

- **reDelphix: code actions at the caret, also on a line without a finding** - the editor context menu gets a flat section below the finding actions with the disabled header "Code actions". An entry appears only when the caret stands on a candidate, enabled or greyed out with its reason in the hint; otherwise nothing is added. These actions never appear in the light bulb and never run from a key, they work on the editor buffer of a Pascal file and write in one undo step. An action with the same menu text as a quick-fix of the line is shown once. `[UI] Element.EditorContextActions=0` in `analyser.ini` removes the section after an IDE restart. The actions come from the reDelphix package.
- **reDelphix: "Introduce local constant for N", "Free X in a try/finally block" and "Build Format() from concatenation" without a finding** - "Introduce local constant for N" on a number literal writes `const MagicNr01 = N;` as an inline constant right before the statement and replaces only that literal, with the planning and locks of the SCA014 quick-fix, without a dialog or Sync Edit; a trivial literal (0, 1, 2, -1, 10, 100, powers of two up to 1024) or a file that cannot take an inline constant at all gets no entry. "Free X in a try/finally block" on a line `X := T.Create..;` or `var X := T.Create..;` with X a local variable works like the SCA009 quick-fix, needs the unconditional release in the same statement list and carries "(changes behavior)". "Build Format() from concatenation" on a `+` chain of an assignment or of the only argument of a call, already at one `+`, with at least two literals or a literal and a conversion to string (`IntToStr`, `FloatToStr`, `x.ToString` ...), with the rewrite rule of SCA044; `System.SysUtils` comes along when missing.
- **reDelphix: code actions on conditions** - "Invert the if (swap then and else)" on `if` or `then` of an if with else; "Turn the last if into a guard clause with Exit" on `if` or `then` of the last `if A then begin .. end` of a routine, like the SCA018 quick-fix; "Apply De Morgan to "and"" (or "or") on `and`, `or` or `not (..)` in a condition of if, while or until; "Swap the sides of "<"" on a comparison operator in a condition or on the right side of an assignment (`A < B` becomes `B > A`), refused when a side calls a routine; "Split the if at "and"" on a top-level `and` of an if without else; "Merge with the inner if (and)" on `if` or `then` of an if whose then branch is an if. All keep the meaning; splitting and merging rely on short-circuit evaluation and are refused under `{$B+}`.

### Changed - reDelphix

- **reDelphix: quick-fixes respect the compilers a file is built with, not only the file itself** - realworld tests showed fixes writing language the project's compiler does not know. Fixes that need a newer language or RTL feature now refuse when, depending on the fix, the unit, one of its include files, or a project or package next to it points to an older compiler or to FPC, and the reason names the switch or the file: inline `const`/`var` (SCA014, SCA111, SCA112) and `TFormatSettings.Invariant` (SCA128, SCA059) from Delphi 10.3, digit separators (SCA069) from Delphi 11, the global `FormatSettings` from Delphi XE, `TThread.Start` (SCA113) from Delphi 2010, the exception classes of SCA127 and the raising entries of SCA020 and SCA168 from Delphi 2009, `Math.IsZero`/`SameValue` (SCA144) from Delphi 6. Evidence counts both ways: a project of the unit from that version on, or a form in the unit that only a newer Delphi compiles (an inline variable, a scoped unit name in uses), disproves a mere library include, so ordinary projects keep their quick-fixes. Project files and includes are read once per menu and never on a network path; there the fix is refused.
- **reDelphix: a quick-fix without full proof stays in the menu and leaves the light bulb** - it is still in the editor context menu and the dock grid with a hint that starts with "not in the light bulb", but it is no longer offered at the caret and never runs from Ctrl+Alt+F. This applies to SCA007 (the file uses a name that cannot be assigned to another unit of the uses clauses, or the entry stands in a branch the IDE did not parse), SCA086 (a managed type the routine does not set first) and "Add an else branch that raises an exception" of SCA168 (not proven that every value has a branch). The raising entry of SCA168 is refused when the `case` does not select on an enumeration or its target already gets a value before it.
- **reDelphix: hints and refusal reasons follow the language of the SCA too** - every text of the package is now translated, not only the menu texts: hints of the entries, reasons of greyed-out entries and messages appear in en, de or fr, composed reasons included.
- **reDelphix: quick-fixes that make code raise leave intended silence alone** - SCA159 adds no `raise;` where a release follows the `try..except`, in a destructor, behind a `try` that only frees, or in a function that reports failure through its result; SCA020 "Raise ENotImplemented in the empty body" is refused for hooks (`virtual`, `dynamic`, `override`, `message`), interface methods, callbacks and routines passed as values, and setters, whose callers expect an empty body to do nothing; SCA120 "Raise the exception" is refused when a comment on or above the line already talks about the raise.
- **reDelphix: FreeAndNil quick-fixes (SCA085, SCA139) prove more and refuse more** - a variable now also counts as proven from the text, including a variable in the interface of a unit next to the file; `System.SysUtils` is not added when the file already calls `FreeAndNil`. New locks: a descendant of the old Open Tools API classes (their own `Free` calls `Release`), a comment naming `FreeAndNil` on the nil line, a branch for compilers before Delphi 5, a pointer type by naming convention.
- **reDelphix: adding a unit to uses reads the text of the clause as well** - for every quick-fix that needs a unit (`System.SysUtils`, `System.Math`, `System.Variants`): no second entry when the IDE did not see the first, no new clause or entry inside an `{$IFDEF}` branch; a unit in uses only under a condition counts when the branch covers the edit, otherwise the reason says so instead of "missing in uses".
- **reDelphix: SCA115 and SCA161 refuse where the code is meant that way** - SCA115 changes no URL in test code, where a test often compares the address literally (a test folder alone does not count); SCA161 keeps its casts inside a bit-width switch (`{$IFDEF WIN64}` ...) and when the difference is cut back to 32 bit afterwards.
- **reDelphix: tabs, commented-out code and unused routines after the realworld tests** - SCA061 takes the tab width from the neighbouring lines and then the file instead of a fixed 2 (the hint names width and source), also replaces tabs in comments and refuses only when two widths would give different lines; SCA070 deletes whole comments only and accepts more forms as code (inner comments, `case` branches, wrapped statements, anonymous methods), a line starting with `*` or `<PRE>` and a comment right behind `unit X;` count as documentation; SCA164 also reads the includes of the implementation section, and SCA164 and SCA147 are refused in files with JEDI preprocessor directives; SCA007 is refused in a unit made only of uses clauses, whose list compiles the units of a package.
- **reDelphix: faster finding menu in large units** - all findings of a menu and the code actions at the caret share one code view per text instead of building their own per finding; project files and includes are looked at once per menu, the file marker check reads a text once, and SCA007 looks up the names of a unit in a hash table.

### Added - Lazarus and Free Pascal

- **Lazarus and Free Pascal: `--dialect` selects the source dialect** - `--dialect=delphi` (default), `--dialect=fpc` or `--dialect=auto`, in the engine API `TScanRequest.Dialect`. `fpc` also collects `*.pp` units and `*.lpr` programs in a directory scan, pairs `.lfm` form files with their units, adds `FPC` and `LCL` to the one-branch define set and skips the Delphi-only rules. `.inc` files stay out of the scan: they are fragments of their host unit, not units. An unknown value is a parse error, not a silent fallback to `delphi`. Without the switch and without `[Scan] Dialect` the dialect stays `delphi`, and `.pp`, `.lpr` and `.lfm` files are ignored as before.
- **`--dialect=auto` decides per file in `--path` scans** - the first folder upwards from a file that holds project files decides: `.dpr`/`.dproj` means delphi, `.lpi`/`.lpk` means fpc, both in one folder means delphi. A file without a project file up to the scan root takes the verdict of the root, which searches on up to the drive root and otherwise means delphi. A mixed tree runs both groups of files and merges the findings into one list, so reports, baseline and exit code see one result; a line on stderr gives the file counts. Other scopes (`--file`, `--project`, `--branch`, `--diff`) decide once.
- **`[Scan] Dialect` in `analyser.ini`** - `delphi` or `fpc` sets the dialect when no `--dialect` is given; the switch always wins, and so does a Lazarus project scope. The CLI also accepts `auto`, but without the file partition of `--dialect=auto`: the whole run gets one dialect. The standalone GUI does not know `auto` and reads it as `delphi`. New `analyser.ini` files carry the key in a commented `[Scan]` section. **What changes:** CLI runs without `--dialect` now depend on this key.
- **Lazarus project files as scan scope** - `--project` accepts `.lpi` and `.lpk`, `--project-group` accepts `.lpg`, and each forces the fpc dialect for that run. From an `.lpi` only units marked `IsPartOfProject` count (both list formats Lazarus writes), from an `.lpk` the package files, from an `.lpg` the union of its targets without duplicates; `.pas`, `.pp` and `.lpr` entries are scanned.
- **`.lfm` form files** - under fpc the DFM rules also read the Lazarus form of a unit, next to a `.pas` or a `.pp`, except SCA041, which is skipped there; a `.dfm` beside the same unit takes precedence. Event handlers named only in the `.lfm` count as used for SCA147, and `noinspection` markers of the sister unit apply to its form findings: `Ctrl+Alt+S` and the AI prompt put the marker for an `.lfm` finding into the sister `.pas` or `.pp`, never into the form, and refuse with a reason when there is no unit. Under delphi an `.lfm` stays unpaired during a scan.
- **Everything around a scan knows the fpc endings** - under fpc `.lpi`, `.lpk` and `.lpr` mark the project root for the cross-unit index of a single-file scan, `--branch` and `--diff` pick up changed `.pp` and `.lpr` files and bring in the unit of a changed `.lfm`, the encoding rules SCA185-SCA193 read `.pp` and `.lpr`, and the test-fixture name masks include both endings.
- **FPC defines in the one-branch view** - under fpc `FPC` and `LCL` join the define set, so `{$IFDEF FPC}` branches are read as FPC compiles them. Widgetset, CPU and OS defines are not added; pass them with `--define`.
- **FPC class kinds and type helpers in the parser** - `objcclass`, `objccategory`, `objcprotocol` and `cppclass` (also with `external [name '...']`) are classes for every AST rule, and `type helper for X` is read like `record helper`. Before, such a declaration ended the type section and the classes behind it were missing from the AST. **What changes:** the parser does not depend on the dialect, so findings move in files with these forms in every run.
- **Lazarus `{%H-}` marker** - the marker binds to the symbol behind it: SCA053 stays silent for the marked declaration (`var {%H-}a, b` covers only `a`) and SCA166 does not count the marked occurrence as the first read. Other rules on the same line still report.
- **Rules under `--dialect=fpc`** - SCA041 (input control on a form) and SCA129 (string to 8-bit cast) are skipped, since their premise is a Delphi one: LCL forms place inputs directly, FPC `string` is 8-bit. SCA185 (UTF-8 without BOM) is skipped, BOM-less UTF-8 being the FPC norm; SCA189 stays. SCA190 (UTF-16 source) becomes an Error at high confidence with its own text ("does not compile"), the Delphi result stays Hint. SCA043 no longer reports a `.lfm` whose `OnClick` is the bound Action's `OnExecute`, as the Lazarus IDE stores it (any dialect). SCA194 accepts a `.lpr` as host of a form file and never reports the `.lpr` itself, and SCA195 takes it as a uses root of `.lpi` scans. The texts of SCA185, SCA186, SCA191, SCA194 and SCA195 no longer treat Delphi as the only compiler.
- **Standalone GUI knows the dialect** - each run reads `[Scan] Dialect`, the rule-set indicator in the status bar shows `Dialect=fpc`, and a right-click on the status bar switches the dialect for the next run. The path field accepts `.lpi`, `.lpk` and `.lpg`, and the file viewer and the grouping of form findings treat `.lfm` like `.dfm`.
- **The IDE plugin stays Delphi-only by design** - Lazarus users scan with the CLI or the standalone GUI; the dock has no dialect setting.

### Added - new rules

- **SCA199 ParamNameMismatch (Warning, Bug; profiles default, strict, ide-fast, bugs-only)** - `Q.ParamByName('x')` on a query whose SQL has no `:x` (a "parameter not found" at run time), and `:y` in the SQL of a query the routine creates when the routine binds its other parameters but never `y`. The compiler cannot see the link between `SQL` and `ParamByName`. The rule judges per routine and query variable and only when it knows the whole SQL from literals in that routine, so SQL from a DFM, a query handed to other code and stored procedures stay silent. It reads the placeholder forms of FireDAC, BDE, dbExpress, UniDAC, Zeos, ADO and Direct Oracle Access, including `:@name` and quoted names. reDelphix offers the placeholder name from the SQL as a quick-fix.
- **SCA200 HardcodedIpAddress (Warning, Security Hotspot, CWE-547; profiles default, strict, security)** - an IPv4 or IPv6 address in a string literal: private, shared and public addresses in any RFC 4291 form, with zone, brackets, port or embedded IPv4. Loopback, unspecified, broadcast, netmasks, link-local, documentation and benchmark ranges, multicast, reserved space, OIDs, version numbers and test units are not reported. An address in an `http://` URL is reported by SCA115 as well, since the two rules name different problems.
- **SCA201 HardcodedIpInConfig (Hint, Security Hotspot, CWE-547; profiles default, strict, security)** - the same addresses as values in `.ini` files of the scanned tree, with SCA200's grammar and exclusions. `analyser.ini`, platform output folders such as `Win32` below the scanned root, comment lines, section headers, prose keys and version keys are skipped. `.ini` files never enter the Pascal pipeline; suppression, evidence policy, path overrides and confidence apply as usual. New suppression markers for these files: `; noinspection HardcodedIpInConfig` (or `#`) on its own line directly above the value, or `; noinspection-file HardcodedIpInConfig`. The GUI, the rule info and the Claude prompt propose this form. A folder that holds only `.ini` files is now scanned instead of ending with "no .pas files".
- **SCA202 ComparisonPrecedence (Error with type evidence, otherwise Warning; Bug, CWE-783; profiles default, strict, bugs-only)** - `not`, `and`, `or` and `xor` bind tighter than comparisons, so `if not List.Count > 0`, `not Key in [...]`, `not Result = mrOk` and `A = True or B = False` compile and test something else. Bit tests such as `F and M = 0`, comparisons of Boolean operands behind `not`, comments, strings and asm are not reported. No quick-fix.
- **SCA203 LoopPastHighBound (Error with a proven type, otherwise Warning; Bug, CWE-193, CWE-125; profiles default, strict, bugs-only)** - a `for` loop whose bound lies one index past the end (`0 to X.Count`, `0 to Length(A)`, `Low(A) to Length(A)`, `0 to High(A) + 1`, for strings `0 to Length(S)` and `1 to Length(S) + 1`) while the body indexes the same collection with the unshifted loop variable. It is an Error only when the collection is a known list, array or string declared in the unit and the body neither leaves the pass before the access nor grows the collection nor contains an anonymous method. reDelphix offers the corrected bound.
- **SCA204 FunctionNameAsResult (Hint, Code Smell; profiles strict, style, not default)** - `GetCount := FItems.Count;` sets the result through the function name, the old Pascal form. Reported only where `Result` exists: not under `{$X-}` and not in the FPC modes without it. reDelphix offers the replacement `Result :=`.
- **SCA205 FunctionNameRecursion (Error, in unclear cases Warning; Bug, CWE-674; profiles default, strict, bugs-only)** - `Total := Total + X;` inside function `Total` recurses in Delphi instead of adding to the result, usually until the stack overflows. Reported in functions that also assign to their own name and have no required parameter, only in Delphi mode (Delphi, or FPC with `{$mode delphi}` / `{$mode delphiunicode}`; objfpc and fpc modes read the result there). A body with deliberate recursion (`Name()`, `Self.Name`) gives a Warning.
- **What the new rules change for a CI gate** - the `default` profile takes every rule except a named list, so SCA199, SCA200, SCA201, SCA202, SCA203 and SCA205 run without any configuration change. **What changes:** SCA202, SCA203 and SCA205 can add Error findings to code that did not change; a gate on errors can fail after the update.

### Added - CLI, exports and API

- **`--html-max-rows <n>`** - row budget of the `--report-html` table: 20,000 by default, `0` = unlimited, an unreadable value keeps the default. A banner names the findings left out, and the summary still counts all of them.
- **CLI warns about a small stack reserve** - below 32 MB in the running executable, a line on stderr (also with `--quiet`) says that deep recursive walks can overflow, end up as read errors and lose findings, and names `tools\patch-stack-size.ps1`. Release builds are patched; the warning concerns self-built executables, and an unreadable header stays silent.
- **`--report-json`: `ruleId`** - each entry now carries the rule id as `ruleId`, the spelling of SARIF and the Sonar export. `ruleID` stays with the same value and is deprecated.
- **SARIF: named root for relative paths** - with a base directory (`--base-dir`, in the CLI `--path` by default) `runs[0].originalUriBaseIds.SRCROOT` names the root as a `file://` URI with a trailing slash, and every relative location carries `uriBaseId: "SRCROOT"`, in `results` and in the invocation diagnostics. Without a base directory no `uriBaseId` is written. Fingerprints do not change.
- **Crash diagnostics: `SCA_CRASH_STACK`** - with this environment variable (`1` = `<exe>.crashstack.log` next to the executable, any other value = a file path) the analyser writes place, file, exception and stack frames of the exceptions it catches during a scan to that file, never into a finding message. Without the variable nothing is hooked. `StaticCodeAnalyser.d12.dproj` now writes a detailed map, and `tools/map_resolve.py` resolves the frames against it.
- **Engine API: source places service `TSourcePlaces`** (`uSourcePlaces`, `uEngineApi`, API.md section 3.8) - describes statements, `+` chains, calls, `uses` entries, identifiers, conditional ranges and declared types of a file or an editor buffer on request. It only reads: no scan runs, no finding or export is touched, and no detector uses it.
- **Engine API: extension point "actions at a finding"** (`uFindingActions`, `TFindingActions.Register`, `RegisterContext`, `Unregister`) - another package registers a method that returns actions for a finding or, with `RegisterContext`, for an editor position without a finding. The plugin shows them in the dock grid, in the editor context menu and in the light bulb. Registering does not touch findings, SARIF or baselines; an action declares its kind with `TFindingActionKind` (`fakUnset` never runs from a key).
- **Rule catalog: `anchor` and `fixMode`** - optional fields per rule in `rules/sca-rules.json` and in the compiled-in fallback: what the findings anchor on, and whether a rewrite may act on them (`none`, `assisted`, `auto`). `fixMode: none` also turns `editorHelp` off.
- **`examples/ShowcaseDemo`** - a small VCL project written to be scanned: for 92 of the 93 quick-fixes of the reDelphix fix table (all but SCA204), their 8 second entries and the 6 provider actions it holds at least one finding where the action is offered. `README.md` describes the setup; the code compiles, its bugs are real, and it is not meant to run.

### Changed - engine, parser and exports

- **SCA007 (UnusedUses) now runs in the CLI** - the CLI never passed the setting on, so `[Detectors] UsesCheck=1` had no effect there and `--profile strict` delivered no SCA007 findings. It now runs when the key is set or the effective profile is `strict`; other profiles stay opt-in. **What changes:** CI jobs with `strict` or `UsesCheck=1` report new SCA007 findings, take longer, and can change their exit code. Baselines show these findings as new.
- **Test-fixture filter with `--file`, `--project` and `--project-group`** - a target named on the command line that lies under a path such as `tests/` or `demos/` was filtered away completely, because the pattern was matched against the absolute path. The patterns now count only below the directory of the named target, as with `--path` on the same directory. **What changes:** sample and demo projects that looked clean deliver their findings, and the exit code can change.
- **SARIF: `artifactLocation.uri` is a valid URI** - `%`, space, `#` and `?` are percent-encoded, and an absolute path becomes a `file://` URI (`file:///C:/x`, `file://server/share/x`), which is the normal case for files outside the base directory in `--project` and `--project-group`. `partialFingerprints` keep using the raw path, so code scanning alerts do not reopen. **What changes:** scripts that read `uri` must decode it and strip the scheme; `examples/ci/pr-comment-bot.ps1` and `tools/check-golden-corpus.ps1` already do.
- **Parser: routines of `program` and `library` files reach the analysis** - in such files, and in fragments and scripts without `interface`/`implementation` sections, top-level routines were skipped token by token, so every AST rule was blind there. They are parsed now; the main block stays unparsed, like `initialization` bodies. **What changes:** new findings in `program` and `library` files, also in `.lpr` files.
- **Parser: members named like standard routines** - `Buffer.Write(M)`, `Msg.Result := 42`, also `Read`, `Exit`, `Break` and `Continue` behind a dot, now keep the whole chain with its arguments and its assignment; before, the statement was cut at the dot.
- **Parser: anonymous methods with a declaration section** - `X := procedure var L: T; begin .. end;` (also `var X := ..` and with local routines or a local `record` type) used to end at the first `;`, and the body ran on as statements of the surrounding routine. The body now stays part of the right-hand side, as for every other anonymous method. **What changes:** findings from such bodies move to the assignment line or disappear from the surrounding routine.
- **Parser: unclosed argument lists stop in time** - an `end` without an open block or a section keyword ends the argument scan, so an unclosed parenthesis in a faulty source no longer swallows the rest of the unit.
- **Parser: `strict private` and `strict protected` no longer add a phantom field** - each such section counted as one untyped field. SCA138 (GodClass) and other rules that count fields see the real number.
- **Parser: string literals stay literals everywhere** - `Exit(..)` arguments, `for` headers, `raise .. at` and parameter defaults now store a literal in source form, as all other places do. The text of a literal no longer reads as code, so a parameter that appears only in such a string is reported by SCA054. An apostrophe inside a string of an `if` condition no longer misleads the rules that read the condition (MagicNumber, NilComparison).
- **Reference index reads more member accesses** - `Obj . Member` and members behind `]`, `)` and `^` (`A[i].Count`, `P^.Next`, `Foo(x).Count`) count as uses. SCA050, SCA051, SCA052, SCA107 and SCA184 report fewer members as unused or too public.
- **Top-level argument splitting respects square brackets** - a set or array literal in an argument is no longer split at its inner commas, which removes false alarms of SCA131 and SCA125.
- **DFM parser: qualified property values** - a reference to a component of another module or a frame (`PopupMenu = dm.Pop`, `Images = dmShared.Images`) ended the value at the first identifier, the parser then failed, and all DFM and form-binding findings of that form were lost without a message. The whole path is now read, for `.dfm` and `.lfm`, also as a parent form or a frame. **What changes:** forms with such values deliver their findings for the first time (SCA024, SCA025, SCA029, SCA030, SCA031, SCA039-SCA042, SCA057, SCA184).
- **Damaged source files are read instead of skipped** - a file with a UTF-8 BOM and an invalid byte used to give an empty tree in the parser and no text for the file rules, and an overlong UTF-8 sequence passed the encoding check. The check is now strict, and such a file is read with the default code page. **What changes:** these files get findings for the first time.
- **Built-in quick-fixes moved to reDelphix** - the engine no longer changes user source (`uQuickFix` is gone, as are `TSourceLineEdit.ReplaceLine` and `ReadLine`; `InsertLineAbove` stays for `Ctrl+Alt+S`). In the IDE plugin `Ctrl+Alt+F` runs the first available action of the registered provider and `Ctrl+Alt+S` its suppress entry, with a buffer check and one undo step; without a provider `Ctrl+Alt+F` reports "Quick-Fix: the reDelphix package is not loaded", and `Ctrl+Alt+S` inserts the marker line as before. The standalone GUI no longer has `Ctrl+Alt+F`. "Copy AI prompt" no longer prepends a quick-fix block, so GUI and plugin copy the same prompt, and the "QF" badge and the "Quick-Wins" filter of the HTML report read the catalog field `editorHelp`.
- **`TExporterHtml.Run` takes `THtmlReportOptions`** - `Run(Findings, FileName, Options)` with `BaseDir`, `Profile`, `MaxRows` and more replaces the parameter list. `TExporter.ExportHtml` and `TExporter.DefaultHtmlFileName` had no callers and are gone. **What changes:** code that calls these directly must be adapted.
- **Report files are written atomically** - CSV, JSON, HTML, SARIF, Sonar and the rule catalog export go to `<target>.sca-tmp` first and replace the target by a final rename. An aborted run leaves the old file or none, never half a report, and a failed swap is reported. `profiles.json` is written the same way.
- **Less repeated work per scan** - constant regular expressions are compiled once per worker thread instead of once per call or file, record lists avoid a type lookup per creation, expensive rules (among them SCA001, SCA048, SCA057 and SCA166) check cheaply first and share per-file data, `[Detectors] CognitiveLimit` is read once per scan, word patterns of custom rules are compiled once per rule, and whole-word searches are no longer quadratic. Findings and output are unchanged.

### Changed - rule by rule

- **SCA001 (MemoryLeak): new variant `proven-leak`, the only one reported as Error** - since v0.9.18 the evidence policy held every SCA001 finding at Warning. A never-freed object now becomes `proven-leak` (high confidence, Error) when the variable has no way out of the method: it is no call argument, no right-hand side of an assignment, the constructor gets no argument that could be an owner, its type is no interface, it has no `absolute` alias, no `On..` event is assigned on it and no constructor of its class in the unit registers `Self`. All other never-freed findings stay Warning, `freed-outside-finally` stays Warning and `return-value-not-freed` drops from Warning to Hint (SARIF `note`). The variant is in `properties.variant` and in the fix hint, not in the message. **What changes:** this split moves no finding in or out and baseline fingerprints stay the same, but levels move: a gate on errors can fail on code that passed before, and a gate on warnings counts fewer.
- **SCA001 (MemoryLeak): fewer false alarms where ownership is visible in the unit** - no finding when `Supports(X, IID, Intf)` binds the object to an interface (`SysUtils.Supports` included, a method of another object not); when a function in the same file keeps the object it returns (stored in a field or indexed structure, `Result.Parent` set, created with an owner); when a callee of the same file stores or frees the parameter, now also for multi-parameter routines through the argument's position; for `Result.Member := X`; for `Container[Key] := X` and `Objects[I] := X` on a field or inherited property, while a local array keeps the finding; for `X.DisposeOf` in a nested routine or `finally`. `freed-outside-finally` is dropped when the allocation sits in or directly before a `try..except` whose handler swallows everything and the `Free` follows behind it, also after an `end` cascade and other plain `Free` lines; a selective `on` handler, a `raise`, `Abort`, `Exit`, `Break` or `Continue` in the path keeps the finding. For field leaks a nested class's destructor no longer stands in for the outer class's destructor. Direction: fewer findings.
- **SCA001 (MemoryLeak) and SCA009 (MissingFinally): more real leaks** - field leaks from the second and later overloaded constructors are reported, and nested classes are now checked against their own `TOuter.TInner.Create/Destroy` (ambiguous class names stay silent). Two wrong suppressions are gone: a name like `DataAsString` no longer counts as the cast `Data as ...`, and a local of the callee that starts with `f` no longer counts as a field. `T.Created` and a literal `'T.Create'` no longer prove a factory. FPC types join the default `LeakyClasses`: `TFPList`, `TFPObjectList`, the FPHash containers, the `fgl` generic bases, `TLazIntfImage` and `TFPMemoryImage`, for both rules and in every dialect. SCA009 no longer lets `list` match `FreeAndNil(listbox)` or `list.FreeInstance`. With `[Detectors] AutoDiscoverClasses`, `TFoo.Create` in a string literal no longer counts as an instantiation. Direction: more findings.
- **SCA007 (UnusedUses): better evidence in both directions** - Fewer: statements in routine bodies now count as a use (`TFieldDataLink.Create`, `Application.HelpCommand` in a nested routine); the identifier lists know the visible exports of the common units including re-exports (`mrOk`, `crHourGlass`, `TImageList`, `CM_*`, `akLeft`, `fsBold`, `TShiftState`, `TStream`, `TDataModule`, `CSIDL_*`, `InRange`, `TInterlocked`, `caFree`, `Variant`, `TFieldDataLink`, `TStyleManager`, `TCustomStyleServices`), and misspelled entries that could never match are corrected; a unit outside the RTL namespaces no longer falls back to the list of the same short name, so a third-party `Vendor.FMX.StdCtrls` is not judged by `StdCtrls`. More: a word in a string literal is no evidence any more, and uses clauses no longer feed the search text, so `uses FMX.Controls.Presentation` does not cover `FMX.Controls`. **What changes:** in the GUI and the IDE, where the rule always ran, findings move in both directions, mostly down.
- **SCA184 (DfmComponentUnused): a class counts as the project's own only where the form can see it** - a declaration of `TLabel` anywhere in the scan (Pascal Script headers, unrelated interposers) silenced the rule for that class in every repository of a collective scan. Now the declaring unit must be the form's own unit or in one of its uses clauses, read from all conditional branches, and a header stub with an empty implementation does not count; an `{$I}` in the implementation clears the stub verdict. Findings are low confidence, so they show only with `[Rules] MinConfidence=low`. Direction: more findings there, nothing at the default confidence. SCA184 also drops a few components that are only used as `Obj.Member` in call arguments (see SCA052).
- **SCA125 (InheritedMethodEmpty) reports for the first time** - the detector looked for `override` on the implementation header, which Delphi code never repeats, so it found nothing on valid code. It now reads the declaration in the class. Reported is an implementation whose only statement passes through to the ancestor (`inherited;`, `inherited Name;`, `inherited Name(p1, p2)` with the parameters unchanged and in order, `Result := inherited ...`), when the declaration is unique and carries `override` and no other directive, attribute or default parameter. An override that widens the visibility of an ancestor method in the same unit is not reported; when the ancestor is outside the unit, public overrides other than well-known root methods get low confidence. **What changes:** new Hint findings on existing code; a baseline shows them as new.
- **SCA139 (FreeWithoutNil): more forms count as safe** - `FX.Free; FX := nil;` on one line is no longer reported, a `Free` inside `while X <> nil do` or `while Assigned(X) do` on the same receiver is not reported, and locals of an anonymous method with a `var` section no longer look like fields. Direction: fewer findings.
- **SCA010 (DivByZero): reads more guards and more divisions** - Fewer: a one-line guard `if n <> 0 then x := t div n`, a `for` bound that proves the divisor (`for v := 0 to n - 1`, `to Pred(n)`, `for v := 1 to n` with `n` unchanged in the body; the `n - 1` forms only for signed types), and `x div 01` or `x div 0777`, which are no division by zero. More: a zero assignment on the same line as the division counts again. New at low confidence: `(a + b - 1) div b`, `Abs(a) div b` and `Arr[0] div b`, a divisor behind `)`, `]` or `^`, and an identifier divisor behind a skipped number operand. These show only with `[Rules] MinConfidence=low` and then as Hint; `div 0` in that position stays an Error at high confidence. Findings of the old forms keep their confidence.
- **SCA026 (DfmHardcodedDbCreds): passwords in `Params.Strings` and more connection classes** - a plaintext `Password=`, `Pwd=` or `User_Password=` item with a non-empty value in the string list of a connection is now reported, on the item's line, as the rule text always promised. New classes: `TJvUIBDataBase` and the Lazarus SQLdb connections (`TSQLConnector`, `TIBConnection`, `TPQConnection`, the `TMySQLnnConnection` family, `TSQLite3Connection`, `TODBCConnection`, `TMSSQLConnection`, `TSybaseConnection`, `TOracleConnection`). A component with the password in both places gets two findings. **What changes:** new Error findings in forms that did not change.
- **SCA052 (UnusedPublicMember): members used in call arguments count** - `ShowMessage(Obj.Name)`, `raise E.Create(Obj.Text)`, `inherited Foo(Obj.X)` and each link of `A.B.C.D` were missing from the cross-unit index, so used members were reported as dead API. Text inside a string literal no longer counts. The same index serves SCA184. Direction: fewer findings, a few new ones where only a string named the member. The rule runs per scanned set, so a collective scan of many repositories shows less of it than a single repository.
- **SCA054 (UnusedParameter): literals are not a use, the whole body is read** - More: a parameter whose name appears only in a string literal is reported, also in `Exit(..)`, a `for` head, `raise .. at` and a default value, and a routine whose first parameter is a `TObjectList<T>` or similar no longer passes as an event handler (only the exact type `TObject` does). Fewer: the body now ends at the routine's own `end`, so uses in an `until` condition, in inactive `{$IFDEF}` branches at the end and in continuation lines count; a second `absolute` alias on one line is seen. Direction: both, mostly fewer.
- **SCA070 (CommentedOutCode): one finding per continuous comment** - reported lines now merge across comment-only lines (prose or empty comment lines), so one commented-out routine with notes in it is one region. An empty line and a compiler directive at the start of a line end the region. A code line that holds only a string literal can bridge two blocks; this limit is accepted, since a stricter check split real blocks. **What changes:** fewer findings; a merged region has a new line count in its message and so a new fingerprint, and shows as new once in a baseline.
- **SCA080 (RedundantJump): `Exit;` before the `end` of a routine in the middle of a unit** - only the last routine before `end.` was reported, and adding an `initialization` section silenced that too. A single `end;` followed by a routine or section header now counts as the end of the body; `var`, `const`, `type` and `label` do not (inline declarations), and `Exit` in a loop stays silent. Direction: more findings, all `Exit`. A trailing `Continue;` with code behind the loop stays unreported.
- **SCA166 (UninitVar): object constructors, Unicode names, nested routines** - Fewer: `ras.Construct;` and `rgba.ConstrDbl(..)` of Turbo Pascal `object` types count as initialization (`constr...` joins the init verbs); the ASCII fragment of an identifier with a non-ASCII letter is no variable. More: a variable name in a comment or string literal of a nested routine no longer hides a real finding. Direction: fewer in code with `object` types, otherwise few.
- **SCA018 and SCA176: findings carry the nesting chain** - the path of constructs to the deepest point (`if -> for -> while -> if`) is a new field next to the message; the IDE overlay and hint show it, and the SCA176 hint adds the call chain of the "after" example. For SCA018 the number of links is the reported depth; for SCA176 it shows the deepest path, not the score. Message, SARIF and fingerprints are unchanged, and no finding moves.
- **SCA006 (FileReadError): the message of a failed analysis is stable across runs and builds** - it carried the load address of the module, different in every run, and a build-dependent relative address, so the same failure was a new finding each time. A thrown exception now gives class and message only; a real crash (access violation, stack overflow) keeps the module-relative address and the image size. **What changes:** the message is now the same in every run. SCA006 never enters a baseline; a failed file always counts as new.
- **SCA025 (DfmHardcodedCaption): captions the code replaces at start are no longer reported** - a caption in the DFM is skipped when `Comp.Prop := ...` sets it in an init context (constructor, `FormCreate`, `FormShow`, `Loaded`, `AfterConstruction`, the form's bound `OnCreate`/`OnShow` handler, or one call level below) and the value does not use the old text. A caption equal to the component or class name is a designer default and drops to low confidence (`[Rules] MinConfidence=low` brings it back). `resourcestring` blocks end by whole word, and the one-line form counts. A `class procedure` behind `FormCreate` no longer counts as init code, which brings back a few findings. Direction: fewer findings.
- **SCA147 (UnusedPrivateMethod), SCA106, SCA013, SCA138, SCA141: foreign API and hidden code** - SCA147 stays silent for a whole unit with a code `{$I}` in its implementation section, since the callers may sit in the include (`{$I+}`, `{$I %MACRO%}`, `.lrs` and includes in the interface part do not count), and now sees `TFoo = class(IForeign)`, where the only parent entry is an interface. FPC bindings (`objcclass`, `objccategory`, `objcprotocol`, `cppclass`) describe a foreign API: SCA013, SCA138, SCA141 and SCA147 skip such a type and report its neighbours, SCA106 skips the whole file. Direction: fewer findings, mostly in LCL-style sources.
- **Event handlers are recognised by the exact type `TObject`** - a first parameter `TObjectList<T>` or `TObjectDictionary<..>` made SCA106 and SCA148 take a method for an event handler and skip it. Now only `Sender: TObject`-style signatures pass. Direction: more findings.
- **SCA003, SCA004, SCA016, SCA115, SCA178, SCA188, SCA192: security rules** - SCA003 now judges the first term of a concatenation (`Edit1.Text + ' ORDER BY 1'`; the accumulator `X := X + '...'` stays silent), a parenthesized term (`+ (Sender as TEdit).Text`; a parenthesized literal stays safe) and the bare target `Q.SQL := ...`. These are new findings, Warning under the evidence policy (Error only with `EvidenceTiering=0`). Its "Fix n/5" score no longer counts `+` inside SQL text. SCA004 no longer reports a connection string without a password in a `const`, and finds a keyword at its second occurrence in a name (`FTokenizerToken`). SCA016 now reads `const` bindings and field initializers, the usual place of a path. SCA115 applies its XML namespace list to the host only, so `schemas` or `xmlns` in a path or query no longer hide a URL; a namespace URI on a foreign host with the marker only in the path is now reported. SCA178 no longer takes a `+` inside a path literal for a concatenation. SCA188 and SCA192 stay silent in a file the same detector rates as ANSI, where the bytes are no such characters; UTF-8 without BOM stays checked.
- **SCA109, SCA153, SCA154, SCA174, SCA175, SCA177: concurrency and memory rules** - SCA109 now reaches `TMonitor.Enter/TryEnter` with `TMonitor.Exit`, and `FLock.ReleaseHandle` no longer passes for a release, so that finding stays Error instead of falling to a low-confidence Hint. SCA153 and SCA154 no longer skip files whose only trace is `FLocker.Lock;`, an unqualified `EnterCriticalSection(..)` or `CopyMemory(.., SizeOf(PByte))`, and a `Lock` with arguments (a mapped graphics buffer) is no lock. Direction: more SCA153 findings. SCA174 compares case-insensitively (`tlist<TFoo>.create`). SCA175 no longer treats `Synchronize` in a string as a real call, which can add findings. SCA177 ignores accesses before a late `FreeOnTerminate := True` and now also reports a write (`T.OnTerminate := ..`) after `Start`.
- **SCA135, SCA149, SCA048, SCA050, SCA107: class relations** - SCA135 and SCA149 skipped every subclass with an interface in its parent list (`class(TBase, IThing)`); they check it now, also for generic and qualified parents. SCA048 finds its own constructors of nested classes and no longer mixes a nested class's bodies into the outer class. SCA050 and SCA107 no longer count a nested class's own methods as outside callers, so a finding moves from SCA050 to SCA107 at the same place (both low confidence). Direction: more SCA135, SCA149, SCA048 findings.
- **SCA040, SCA039, SCA033, SCA056: form rules** - SCA040 also counts reads of another form's members (`x := Form2.Edit1.Text`), low confidence as before. SCA039 recognises a DataModule by its class chain and not by a name ending in `DataModule`, so `TdmMain`, `TDM` and `TDataModule1` no longer get "move to a TDataModule"; without a resolvable `.pas` the name test remains. SCA033 no longer reports reading `qFind.SQL.Text` in a diagnostic call such as `ShowMessage`. SCA056 accepts a detail query with named parameters and `MasterSource` as FireDAC documents it. Direction: fewer findings, except SCA040.
- **SCA046 and SCA110-SCA112: more of the code is read** - SCA046 (reversed `for` range) ran only on files that contain `downto`, the word the bug leaves out; it now runs on every file with `for `, and reads `do` at the end of a line (the usual layout) and tab separators. It compares literal bounds, as its text now says. SCA110, SCA111 and SCA112 close a loop at its matching `end` or `until` by depth: `Append(` and `Friends.Add` no longer cut a range or open a phantom one into the next routine, and a `repeat` no longer ends at `WaitUntilReady`. Direction: more findings in long loop bodies, a few fewer from phantom ranges.
- **Multi-line comments no longer count as code** - rules that read lines lost track of a block comment, or stopped at the first hit and missed a comment opened behind it. Fixed for SCA045, SCA060, SCA066, SCA076, SCA082 and SCA046 (a comment opened behind a finding no longer turns the next lines into findings) and for SCA019, SCA049, SCA079, SCA085, SCA087, SCA095, SCA152 and SCA182 (text in `{ }`, `(* *)` or behind a closing `}`). SCA049 no longer loses the rest of the file after an apostrophe in a comment, and finds both compact hits in `Length(s)-2+Length(t)-3`. SCA066 reports both empty lists in `A(); B();`. SCA019 still finds a marker in a second comment of the line. Direction: fewer findings, a few new ones behind a stray apostrophe.
- **SCA005 (FormatMismatch) and SCA059 (FormatLocaleHint): every `Format` call of a statement is checked** - only the first call of an assignment or call statement was read: `S := Format(..) + Format(..)`, a `Format` inside the arguments of another one, and above all the body of an anonymous method, which is one statement for the parser. Since the body of an anonymous method with a `var` section stays with its assignment (see the parser entry above), this also hid findings that v0.9.18 reported, such as a second `Format` with no placeholder but one argument in a delphimvcframework exception handler. A first call whose format string cannot be read (a variable) no longer ends the check either. The finding stays on the line of the statement - for an anonymous method the line of the assignment that holds it. **What changes:** new findings only (realworld corpus: SCA005 +3 Error, SCA059 +1 Hint, Lazarus corpus none); existing findings keep line, message and fingerprint.
- **More findings: forms the rules could not read** - SCA005 reads `Format(..)` inside `LogFormat(..)` and no longer counts a later `Items[0]` as the argument array. SCA055 sees parenthesized tautologies (`if (x = x) then`) and every `and`/`or`/`xor` of a line, not only the first; these are Error findings. SCA078 reads `on Exception do` and qualified class names. SCA084 reads the mirror form `(X <> nil) and Assigned(X)`. SCA120 knows the `CreateFmt` family and a parenless `EFoo.Create;`, new Error findings. SCA126 reads `nil = x`. SCA128 no longer takes the word `FormatSettings` inside a literal for the argument. SCA130 reads casts in argument position and every cast of a statement. SCA131 reads `IfThen` inside another call. SCA146 sees `const`, `var` and `out` parameters, which were invisible. SCA158 no longer takes `flags=0` for a guard on `s`. SCA171 counts `{$R-}`, `{$Q-}`, `{$B-}` and their `+` forms: a bare short form is reported, a long `OFF` closed by a short `+` is not. SCA069 reports the left bound of `10000..MAX`. SCA092 reports a unit whose only content is a comment. SCA103 checks `strict private` and `strict protected` fields. SCA137 registers every name of `Total, Sum: Int64`, which adds findings and removes false Errors where such a variable is a 64-bit operand.
- **Fewer false alarms: forms that were misread** - SCA013 reports a class method once, on its declaration, and two same-named methods of different types separately. SCA014 no longer reports the integer part of `3.5` or `3e6`. SCA020 no longer takes `//` inside a `{ }` block for an intent comment, which adds findings for commented-out bodies, and reads past an `end` in comment prose. SCA021 ignores comment lines when it rates a block as branching boilerplate. SCA059 ignores brackets in string literals, in both directions. SCA069 exempts binary literals like hex. SCA074 ignores commas in comments, which adds findings. SCA076 no longer reports `vaOne, vaTwo: DoIt;` case labels. SCA079 no longer reports inline `var X := 1;`. SCA092 no longer advises deleting a unit that works in `initialization`/`finalization` or has a `{$I}`. SCA095 treats `strict private` and `strict protected` as sections of their own. SCA098 skips an `else` behind `;`, which belongs to a `case` or `except`. SCA100 reads type sections only, so `CR = ^M` is no pointer alias. SCA103 skips the middle lines of multi-line headers and typed class constants. SCA104 accepts `RPoint`-style records. SCA105 counts a forward and a full interface declaration once. SCA119 skips typed constants the routine assigns (once-guards). SCA136 skips locals and parameters of the constructor that start with `F`. SCA144 reads every entry of a `const` block as a binding. SCA146 skips event handler signatures. SCA156 accepts a nested block before `FreeMem` in `finally`. SCA160 knows `TFileName` and `TCaption` as strings. SCA170 reports on the implementation only. SCA179 no longer reads `A[Ignore]` as an attribute. SCA196 accepts the separator idiom `if i > 0 then Result := Result + .. else Result := ..`.
- **SCA015 (DuplicateString): the finding sits on the first occurrence** - with a first occurrence in a call and a later one in an assignment, the finding pointed at the later line. The anchor is now the earliest line and the list of sites is sorted. **What changes:** no finding appears or disappears, but some move to an earlier line, which changes their SARIF fingerprint and their baseline context hash.
- **SCA097 (DestructorWithoutInherited): a nested destructor is judged by its own class** - `TOuter.TInner.Destroy` took the parent of `TOuter`, so the Error/Warning decision fell on the wrong class in both directions. **What changes:** count unchanged, but such findings can swap between Error and Warning.
- **SCA023 (CustomRule)** - file globs (`file-include`, `file-exclude`) match case-insensitively, as Windows paths do, so an exclude no longer misses by spelling. A YAML file that fails while loading leaves an empty rule set, not the first rules of the file. Word patterns are compiled once per rule.
- **Changed message texts: each one is a new fingerprint** - SCA043 said the Action wins; the VCL does the opposite, and the old advice changed behaviour when followed. It now reads "ambiguous wiring: the explicit OnClick overrides the Action's OnExecute (TControl.Click) - remove one of the two". SCA051 says "used only within the class and its subclasses" instead of "by subclasses only". SCA185, SCA186, SCA191, SCA194 and SCA195 are worded for both compilers. SCA167 no longer repeats the arguments in `Random(a, b)(...)`. SCA057 keeps the first letter of file names with a capital `U` (`TUnit4DataModule`, not `Tnit4DataModule`). SCA003 changes its score text where SQL contained `+`. SCA198 names only the file when the path used `/`. SCA151 keeps blanks inside literals, so `Exit(' ')` is no longer equal to `Exit('')`. **What changes:** in a CI baseline without context hashes these findings show as new once; with a context hash they still match while the code around them is unchanged.
- **Rule texts follow the behaviour** - SCA017 no longer promises `Write` (the rule knows `WriteLn`), SCA046 says literal bounds, SCA094 says the inner parentheses are dropped, SCA161 recommends `NativeUInt`, with `PtrUInt` as the FPC name, SCA125, SCA139 and SCA001 describe their new behaviour. This changes the `rules` block of SARIF, not the findings.

### Fixed - engine, CLI and exports

- **`--diff` and `--branch` without changes write the requested reports** - with no changed unit the run ended before any report, so a pipeline found no file, or the report of the previous run. All requested formats (SARIF, HTML, CSV, JSON, Sonar) are now written with no findings, exit code 0; a report that cannot be written is a tool error. Without `--report-*` nothing changes.
- **CSV: fields that Excel would run as a formula** (CWE-1236) - a field that starts with `=`, `+`, `-`, `@`, tab or CR gets a leading apostrophe. CSV quoting does not protect against this, and a crafted file name in scanned code was enough. Other fields stay byte-identical.
- **HTML report names the rule profile** - the `sca-meta` block always carried an empty `profile`. It now holds the profile of the run in the CLI, GUI and plugin; empty means the run named no profile, so the profile `default` ran. The report of a `--diff`/`--branch` run without changes knows only a profile given with `--profile`.
- **HTML report: attribute values** - `data-sort` and `data-line` hold a number whatever the line field contains, and `data-search` no longer stores a literal `<br>`, so the text search also finds what stands behind a line break.
- **Jira export follows the UI language** - the detail part was always German (severity names, line abbreviation, "Vorher"/"Nachher") while the table above it was translated.
- **SARIF: `helpUri` only when it is complete** - a catalog without `informationUri` produced a relative reference where SARIF wants an absolute URI; the field is now left out. The shipped catalog is not affected.
- **"Copy AI prompt": code fences** - the fence length follows the content, so three backticks in the source no longer close the block early.
- **File text cache survives parallel readers** - entries count their readers, so clearing the cache during a mass scan no longer frees lines another thread still reads, as "Write baseline" did in the IDE.
- **Rule catalog under a lock** - "Reload" in the profile viewer during a scan no longer pulls the catalog away from readers; catalog, profiles and overlays share one monitor.
- **Crash and abort handling** - a stack overflow always leaves the analysis and frees the result list, instead of ending as an "Analyseabbruch" finding, also in a resident host; `EAbort` is passed on in every entry point; an exception in a progress callback other than `EAbort` no longer ends the scan.
- **Inserting a marker line is atomic and refuses UTF-32** - `Ctrl+Alt+S` could leave an empty source file after an abort during the write, and a UTF-32 file got a UTF-16 line. The file is now replaced by a final rename, and a UTF-32 file is refused with a reason.
- **Long declaration lists no longer overflow the regex stack** - a very long list of names in one line behind an attribute could overflow the stack of a thread with the default size, as in the IDE. The list part of the pattern now runs without recursion, with the same matches.
- **Finding messages are never cut inside a character** - shortened texts no longer end on half a surrogate pair.
- **The rule catalog is read as UTF-8, `profiles.json` is written safely** - a catalog file without BOM was read as ANSI and garbled non-ASCII text; invalid UTF-8 still falls back to ANSI instead of failing. User profiles are written through a temp file per process, and a failed move no longer leaves `profiles.json.tmp` behind.
- **CLI: a relative `--path` no longer ends `--branch` and `--diff` with exit 99** - the search for `.git`/`.svn` walked up the path as written, so `--path .` from a subfolder of the repository (or `--path src` from its root) found no repository. The CLI now makes a relative `--path` absolute against the working directory first; absolute paths are passed on unchanged. Console lines that echo the path show the absolute path.
- **CLI start line counts the rules that run** - with no profile given (neither `--profile` nor `[Rules] Profile`), `Rule-set: ... N rules active` counted all 205 rules, while the engine ran the `default` profile (197 rules). The count now follows the same rule as the engine. `--help` lists `selftest-quiet` and no longer speaks of six convention rules (`style` holds eight).
- **`analyser.ini` template: `EnableDetectorReviewFilter` example takes effect** - the commented example read `=true`, which the ini reader takes as `0`, so uncommenting it switched nothing on. It now reads `=1`. Existing files are not changed.
- **CLI: an unknown profile ends the run with exit 99** - a profile name the catalog does not know, from `--profile` or from `[Rules] Profile` in `analyser.ini`, silently ran all 205 rules, with whatever exit code they produced. The CLI now stops before the scan with exit 99, also with `--quiet`, and writes no report. The message on stderr names the profile, where it came from, the known profiles and where custom profiles are read from (`profiles.json`). Your own profiles count as known; case and surrounding blanks do not matter, as before.
- **`SCA.CLI.Demo` stops on an unknown profile** - a mistyped profile ran all detectors and the report showed the name as if it had applied. The demo now lists the known profiles and exits with `2`, its code for a call error, without scanning. The engine API has `IsKnownProfile` and `KnownProfileNames` for this check; the engine itself still runs all detectors for an unknown name.

### Fixed - rule crashes and stalls

- **Rules can no longer overflow the stack on long lists and long string literals** - regular expressions used one recursion level per repetition, which a 1 MB thread stack (the IDE plugin, worker threads) could not carry on generated code. Fixed for long comma lists in declarations (SCA144, SCA110, SCA160, SCA161), long lists or number tables behind a name and function headers with many bracket pairs (SCA113, SCA114), string literals with thousands of doubled apostrophes (SCA152) and long dotted number literals (SCA004). Results are identical, only the crash is gone.
- **SCA164 (UnusedRoutine) no longer aborts on an include path it cannot parse** - an `{$I ...}` pattern with invalid path characters, for example inside a string literal of a code generator, made the detector fail for that file and appear as an SCA006 finding. The path is now checked without raising; the file is analysed and those SCA006 findings go away.

### Changed - IDE plugin

- **Editor overlay opens below the finding line** - the default of `OverlayPosition` is now `below`: the overlay starts one line under the finding, at the start of the line and in full code width, and the finding line stays readable. `sameline` keeps the old form, and an `analyser.ini` that already names the key keeps its value: a file created from the template of an earlier version still says `OverlayPosition=sameline`; change it to `below`.
- **Overlay level 1 as a breadcrumb** - for rules with a nesting chain (SCA018, SCA176) the one-line hint reads `Badge > Rule > Chain`, for example `if > for > while` (with angle separators). All other rules keep the short form.
- **Overlay level 2 shows a Before/After chain** - where the example of a rule consists of extracted routines, the panel shows `Before while -> if -> case` and `After ProcessOrder() -> ShipItem()` instead of the multi-line code block; the labels are translated.
- **Overlay width and frame** - both levels are capped at 100 characters of the editor font and at the visible editor, and the level-2 panel has a complete frame in the severity color.
- **Kill switches for the new elements** - `[UI] Element.EditorBulb=0` turns the light bulb off and `[UI] Element.EditorContextActions=0` the "Code actions" section of the editor context menu, each after an IDE restart.
- **Lazarus as an external editor** - the `analyser.ini` template and `docs/configuration.md` carry a Lazarus example for `[Editor] ExternalEditor`. The args must be `%file%` alone: Lazarus cannot jump to a line, and it reads `%file%:%line%` as a file name.
- **Light bulb and editor context menu read one source per file** - the findings of a line come from an index per file, so a line change no longer walks all dock findings, and from the newer of dock and silent scan (silent scans are kept for up to eight files, so switching tabs shows no old lines). The entries work in `.dpr`, `.dpk` and `.inc` files and stay away from the text view of a `.dfm`. An error in a provider never hides the IDE's own menu; its text stands in the status line together with the result. The bulb follows its editor through a theme change or docking, and its polling rests without a provider or with an inactive IDE.
- **`Ctrl+Alt+S` with a provider loaded** - a configuration or form finding without a provider action takes the marker path of the plugin. In the plugin and the standalone GUI the status line names the unit when the marker went to the sister unit.

### Fixed - IDE plugin

- **Caret blinks steadily** - moving the mouse over the editor caused repeated full repaints, and each one restarted the blink phase. The hit cache is now refilled once per view state.
- **Escape in filter combo boxes** - pressing Escape while browsing an open list keeps the previous selection and starts no filter run. Also in the standalone GUI.
- **Toolbar labels fit in German** - "Analysieren" and "Schweregrad:" are no longer clipped, and the profile and severity labels no longer touch the control before them.

### Installer and packages

- **Runtime packages carry the RTL suffix** - `SCA.Engine` and `SCA.SharedUI` now build as `SCA.Engine290.bpl` and `SCA.SharedUI290.bpl` under Delphi 12 (`370` under Delphi 13). Both Bpl folders are on the PATH and runtime packages resolve over it, so Delphi 12 could load the Delphi 13 build and fail at IDE start. The design-time packages keep their names, because the IDE loads them by full path. **What changes:** code that uses the engine as a runtime package loads `SCA.Engine290.bpl`, and the old `SCA.Engine.bpl` and `SCA.SharedUI.bpl` in the Delphi 12 Bpl folder can be deleted.
- **The Setup ships the package set** - four BPLs per target instead of the single `StaticCodeAnalyser.Plugin.d12.bpl`, with reDelphix always included, on all three targets (Delphi 12 Win32, Delphi 13 Win32 and Win64). `{app}\bpl\<target>` goes to the front of the IDE's PATH override (`HKCU\Software\Embarcadero\BDS\<version>\Environment Variables\PATH`), a value shared with other tools: only this segment is added and removed. An update removes the monolith's registrations on all three targets, GetIt's `%Macro%` value names included, and its file in the Setup folder, and reports it. **What changes:** release and dev build now use the same packages, `StaticCodeAnalyser.Plugin.d12` is no longer part of a release.
- **GetIt is suspended for this release** - the manifest actions cannot express the load path of the runtime packages. `package-release.ps1` creates no GetIt artifacts by default.
- **`package-release.ps1` checks the package set** - before anything is created it runs the new `tools/package_set_gate.py` and `stale_artifacts_check.py --release` and checks each of the 12 BPLs for presence, VERSIONINFO and PE machine; it lists all findings before it stops. `-DryRun` runs only these checks.
- **All four packages target Win32 and Win64 and carry the release version** - `SCA.SharedUI`, `StaticCodeAnalyser.IDE.d12` and `reDelphix.d12` gained the Win64 platform (the design-time packages under Delphi 13 only, a `{$MESSAGE FATAL}` stops the attempt under Delphi 12), and VERSIONINFO is set for both platforms; reDelphix no longer has a version of its own.
- **Release archive** - the docs and scripts zip now also holds `examples/ShowcaseDemo`, because it packs `examples\` completely. It takes the release notes of the version it packs, where it always held those of v0.9.17, and adds `reDelphix/QUICKFIXES.md`, `reDelphix/README.md` and what the README and the release notes link to: the older release notes, the configuration and profile pages, the images of the README and `LICENSE`.

---

## [v0.9.18] - 2026-09-10 - Error means proven, a baseline that holds, and one findings report

### Added - the findings workbench

- **One HTML findings report.** Next to the original HTML report the
  GUI's export menu had gained a second, workbench-based one — and a
  third variant existed briefly during development, distinguished only
  by a version number in the caption. What remains is
  the **workbench report**: health rating, stat tiles and two top lists
  ("where does it hurt?") first, then search, file and rule dropdowns
  and type/severity/confidence chips, then the findings table. A click
  on a finding opens a **side drawer** with the source excerpt, the
  location and the documentation of exactly that rule - the rule
  documentation is stored **once per rule**, not once per finding.
  Page header, filter bar and column row pin below one another while
  the page scrolls, and there is deliberately only **one scroller**:
  the page scrolls until the pinned parts latch, then the list runs
  underneath them. The CLI's `--report-html` is a different, unchanged
  report - `EXPORTS.md` explains which one serves what.
- **Roughly half the size.** Two per-finding payloads carried nothing
  a reader could not already see: the source excerpt shipped as
  finished markup (~835 bytes of scaffolding per finding - now stored
  as raw text, the scaffolding is built once in the page script when
  the drawer opens, character-identical to before), and every row
  carried a lowercased copy of itself as a search blob (~225 bytes -
  now the search reads the visible row; what is *not* visible, the
  technical kind name, CWE and tags, is stored once per rule). About
  990 bytes saved per finding, computed from the emitted markup.
- **Date-stamped default file name:** `sca_codereview_YYYY-MM-DD.html`
  instead of a fixed name that made every export overwrite the
  previous one. Built by the shared name helper, so a pinned
  `SCA_REPORT_TIMESTAMP` and the Windows-forbidden-character rules
  come along for free.
- **Readable form controls in the dark theme.** Form elements do not
  inherit text color; the search box was black-on-dark. One rule in
  the shared design system now gives inputs, selects, buttons and
  textareas the page's font and ink, plus a visible placeholder.
- **No theme flash on load.** The stored theme is applied by a tiny
  head script before first paint (whitelisted values, try/catch), so
  the page no longer renders light and then switches.


### Changed
- **CLI: a value on a boolean switch is now a parse error** instead of
  being silently discarded. `--full=false` used to switch `--full`
  **ON** - the `=` was split off for every argument, including the
  ~20 switches that take no value, and the value was dropped without
  a word. The caller got the exact opposite of what they wrote, and
  the run reported success. Affected switches (unchanged in the
  `--switch` form): `--full`, `--quiet`, `--branch`, `--parallel`,
  `--gate-stats`, `--time-detectors`, `--ifdef-aware`,
  `--no-ifdef-aware`, `--include-defines`, `--no-include-defines`,
  `--hide-test-fixtures`, `--show-test-fixtures`, the `--sonar-init`
  / `--sonar-test` / `--sonar-keep-downgraded` / `--sonar-insecure`
  family, `--help` and `--version`. Switches that take a value keep
  accepting both `--key=value` and `--key value`.

### Fixed
- **CLI without a console no longer dies on its first output line.**
  Started from a service, the task scheduler or another GUI process,
  `Output`/`ErrOutput` were left unbound - and an unbound text file
  makes every `WriteLn` raise `EInOutError` under `{$I+}`. The same
  applied when only *one* of the two streams was redirected (a parent
  without a console piping stdout but not stderr): the other stream
  stayed unbound. Both streams are now always bound - to their
  redirect, to the console, or to the null device - so exit codes
  survive even where no output can be shown.
- CSV and JSON export wrote Windows path separators in the `File`
  column / `file` field while SARIF wrote forward slashes for the
  same finding, so CI scripts joining the two artifacts matched
  nothing. Both now honour the documented forward-slash contract.
- Single-file exports mixed findings from same-named units in
  different folders (common in Delphi project groups) - the file
  comparison only looked at the base name.
- The HTML report timestamp no longer depends on the build machine's
  locale (the `:` in the pattern was replaced by the system time
  separator, although `generatedAt` is declared machine-readable),
  and a `SCA_REPORT_TIMESTAMP` in ISO form no longer breaks the
  default file name (a `:` opens an alternate data stream on Windows,
  which made the report silently disappear).
- HTML report: the full-text search box lowercased its per-row search
  index ASCII-only while the query is lowercased Unicode-aware - words
  containing an uppercase umlaut (localized rule names, method names)
  could not be found under any spelling. The index is now lowered
  Unicode-aware, matching the query side. (Later in this release the
  per-row index was removed altogether - the search now reads the
  visible row and lowers once, in the browser, so the two sides can
  no longer diverge by construction.)

### Added
- **Detector info export** (burger menu -> Export -> "Detector info
  (rule catalog, HTML)..."): a self-contained, offline HTML page
  listing every detector - sortable columns (SCA id, name,
  noinspection token, type, severity, confidence, default-profile
  on/off, tags), a full-content search box (descriptions and code
  samples included) and an expandable detail row per rule with the
  full description, before/after code from the catalog, CWE, config
  key and detector unit. Default save location is the config folder
  next to `analyser.ini`. The page itself is German for now (rule
  long texts fall back to English where no translation exists);
  EN/FR pages are on the backlog.
- **Single-branch `{$IFDEF}` view and include-define tracking are the
  defaults.** The engine now parses what a Windows compiler would
  compile: inactive conditional branches are skipped (defines
  `MSWINDOWS,WIN64,UNICODE,CONDITIONALEXPRESSIONS`), and `{$I}`
  include files are read for their `{$DEFINE}` effect, so libraries
  that keep their symbols in include files (mORMot, Indy, JVCL) are
  seen the way the compiler sees them. On the reference corpus this
  removes ~15,000 double-branch phantom findings and cuts the error
  tier below both legacy views. Opt-outs: `--no-ifdef-aware`
  (parse all branches), `--no-include-defines` (ignore includes),
  `--define X[,Y]` (replace the default define set).
- HTML report: a collapsible **rule report** listing every rule that
  fired - findings, error/warning/hint split, confidence split and
  share of the total, one row per rule. On a large corpus the finding
  table has hundreds of thousands of rows; this block answers "what
  does this scan actually report" at a glance. Costs one line per rule
  regardless of finding count.

### Changed
- SCA025 (DfmHardcodedCaption) gained three gates from its AQL
  rejection (11 % FP): symbol-font glyph captions, resourcestring-
  replaced placeholders, and forms under a runtime DFM translator
  (gnugettext family, Dev-Cpp MultiLangSupport, cnwizards CnLangMgr)
  are no longer reported - the translator gate matches identifiers
  at word boundaries, so a form that merely *mentions* dxgettext in
  a control name keeps its findings. Fully counted on the corpus:
  -1,379 of 26,358.
- SCA029 (DfmOrphanHandler) counts collection-item event bindings
  (`item ... OnAction = Foo` - WebModule actions, plugin command
  lists) as references (-31 false orphans).
- SCA070 reports one finding per commented-out BLOCK (region
  granularity, 14,867 -> 10,317); SCA017 honours its documented
  test-path skip; SCA143 exempts test units; comma-separated and
  keyword-named fields are real fields for the parser now, and its
  phantom fields (message/dynamic directive leaks) are gone.
- **Baseline filter in the GUI and the IDE plugin now matches on the
  context hash as well**, not just on the legacy fingerprint - the same
  either/or rule the CLI (`--baseline`) has applied since v0.9.8. The
  legacy fingerprint hashes the finding's detail text, and the four
  metric rules write their score *and their threshold* into it
  (`Cyclomatic complexity 11 (limit: 10)`). Re-tuning `CyclomaticMax`,
  or any detector change that shifts a score, therefore changed the
  *identity* of those findings and made "show only new findings"
  surface them again although no line of code had moved - 37,987
  findings (4.8 %) on the reference corpus. That is the exposure; the
  parser fix further down this release is a worked example of it
  actually happening. It changed the score in the message of **105
  findings** whose source code it did not touch. All 105 keep their
  context hash and are therefore still matched; on the legacy
  fingerprint alone, all 105 would have resurfaced as new. Baselines
  already carry the context hash in every entry; the display filter
  simply discarded it while loading. Nothing to migrate: existing
  baseline files start working better the moment you update. **Note that the filter gets
  more tolerant** - a finding shown as "new" today can be hidden from
  now on; that is the intent. Limits, deliberately: baselines written
  before v0.9.8 carry no context hash and behave exactly as before,
  findings whose source file cannot be read fall back to the
  fingerprint, and enabling the baseline *after* a scan leaves the
  filter on the fingerprint alone until the next scan - the hashes are
  computed once during the scan, while the file contents are still in
  memory, precisely so the editor path never reads a file per finding.
  What the context hash *is* deserves one more sentence, because it cuts
  both ways: it hashes the three lines of code above and below the
  finding, so it identifies a **code window, not a finding**. Change
  that window and the hash stops helping - you notice, the finding shows
  up as new. But textually identical windows **share** the hash, and you
  do not notice that one: it hides things. Which is why the match key
  carries the file and the rule as well (see the next entry), so the
  tolerance stays inside one file and one rule.
- **Baseline matching no longer treats a bare context hash as an
  identity** (`--baseline` on the CLI included). This is a **behaviour
  change on an existing feature**, and a correction of a defect that has
  been live since v0.9.8, not a side effect of the new display filter.
  The context hash covers only the seven normalised source lines around
  a finding - no path, no rule. Any baseline entry therefore suppressed
  *every* finding in the whole scan whose window was textually
  identical. Counted on the reference corpus: 782,832 findings carry
  only 480,268 distinct hashes; 148,292 hashes are shared by more than
  one finding (57.5 % of all findings), 105,806 of those **across
  files** (44.0 %) and 42,589 **across rules** (17.3 %). A single
  baseline entry could suppress 302,564 findings (38.59 %), 239,018 of
  them (30.48 %) in a *different* file - one boilerplate header line
  covered 486 findings, one window covered 1,779. The key now carries
  the file and the rule. How far that gets you depends on
  `[Baseline] PathInFingerprint`: with it **on**, the file token is the
  relative path and the number drops to 47,933 (6.11 %); with it
  **off** - the default - the token is the bare file name, so
  same-named files in different trees still share a key, and the number
  is 214,545 (27.41 %), of which 173,544 (22.17 %) sit in a foreign
  file. That residue is not new exposure: the legacy fingerprint carries
  the very same bare-name token and never drew that border either.
  Measured against it, this change adds 14,015 newly suppressible
  findings (1.79 %), 4,277 of them (0.55 %) across files. Turn
  `PathInFingerprint` on if you need the sharp border.
  **What you will see:** findings can now *appear* that a baseline used
  to hide, so a CI gate counting "new since baseline" may report more.
  Nothing is hidden that was not hidden before. Second consequence: the
  context hash now carries the file token, so it no longer bridges a
  change of `[Baseline] PathInFingerprint`. Flip that switch and the
  whole baseline stops matching instead of half-matching - `--baseline`
  says so in its mismatch warning; re-write the baseline in the mode you
  now use.
- **The score and the threshold of the four metric rules are no longer
  part of the baseline fingerprint.** Read this entry on its own; it is
  *not* the parser fix further down, and the two must not be added up.
  The parser fix changes 105 fingerprints as a side effect. This change
  changes **37,990** of them on purpose - 361 times as many - and the
  point of listing them separately is that you can tell afterwards which
  change did what. SCA022, SCA018, SCA176 and SCA012 write their
  measured value *and the configured limit* into the message
  (`Cyclomatic complexity 11 (limit: 10)`), and the fingerprint hashes
  the message. `CyclomaticMax` and `DeepNestingMaxDepth` are documented
  knobs in `analyser.ini` that `docs/configuration.md` invites you to
  tune - and tuning one changed the *identity* of every finding of that
  rule without changing a single finding. On the reference corpus that
  is 37,990 findings, **4.85 %**, whose baseline entry hung on a config
  value. For these four rules the fingerprint now replaces runs of
  digits with a placeholder before hashing, so score and limit drop out
  of the identity while everything else about the message keeps
  separating findings. **A side effect worth more than the headline:**
  SCA018 wrote the *line number* into its message (`Depth 8 (if from
  line 1456, limit: 4)`) and thereby broke the promise the baseline
  makes at the top of its own source - that a finding's line is
  deliberately kept out of the fingerprint so that inserting a line
  above it does not move every finding in the file. All 3,707 SCA018
  findings on the corpus - the entire rule - lost their baseline
  assignment on a pure line shift. They no longer do; the keyword
  (`if`/`for`/`while`/`repeat`/`case`) carries no digits and keeps
  telling two findings apart. SCA021 (DuplicateBlock, 9,150 findings)
  carries the same break and is **deliberately not** included: there the
  line numbers are the only thing separating two duplicate groups in one
  file. **Deliberately not applied globally**, and please do not
  "clean this up" later: normalising every rule would merge 140,703
  identities on the corpus in path mode and 114,577 in the default mode
  (both counted; an *estimated* ~120,700 of them, ~15 % of all findings,
  survive a per-method correction - that last one is an estimate, not a
  count), 94,254 in SCA101
  alone, whose message differs only in a column number - one baseline
  entry would silence every single-statement branch in a file, invisibly.
  **Four other rules print a documented threshold into their message and
  are NOT covered by this** - re-tune `LongParamListMaxParams` (SCA013),
  `MaxCaseBranches` (SCA091), `MaxLineLength` (SCA062) or
  `DuplicateBlockMinLines` (SCA021) and every finding of that rule gets a
  new *fingerprint*; on a baseline older than v0.9.8, or where the code
  within three lines of the finding changed as well, those findings
  surface once as new. Otherwise the context hash still matches them - a
  re-tuned threshold changes the message, not the line and not the
  surrounding code - so **do not re-write the baseline just because you
  turned one of those knobs**; `docs/configuration.md` now has the table
  and the same caveat. They are excluded on the numbers: including SCA013
  would cost 455 of its 10,099 identities (4.5 %, nine times the path-mode
  rate below, because overloads differ in exactly the parameter count that
  would be dropped) and SCA091 621 of 1,944 (31.9 %, because it records no
  method name and its message is otherwise identical everywhere). In the
  default mode the SCA013 gap closes to 4.4 % against 3.8 % and the case
  rests on the structural reason rather than on the rate.
  **What it costs here, measured:** **183 to 185** findings lose their
  separate identity (SCA022 61, SCA176 60, SCA018 33-35, SCA012 29) -
  0.49 % of the four rules, 0.024 % of the corpus. Each
  rule reports at most one finding per method, so the only findings that
  can collide are **same-named methods in one file**: overloads, or the
  same name in two classes of one unit. Accept one of those into a
  baseline and its twin is accepted with it. **Those numbers hold in path
  mode** (`PathInFingerprint=1`); in the default mode the file token is
  the bare file name, same-named files in different folders share it, and
  the cost is about **1,450 findings, 3.8 %** of the four rules (measured
  per repository - the corpus carries four copies of some JVCL units).
  Same distinction the source makes for the 6.11 % of the context-hash
  key. (The spread of the first number is the method-name heuristic used
  to count it: the name is not in the SARIF, it has to be read back from
  the source. Three independent counts gave 222, 185 and 183. The 222 came
  from a regex that stopped at the `<` in `procedure TFoo<T>.Bar` and so
  merged every method of a generic class - simply wrong. The other two
  replicate the parser's own naming rule and differ only in that the 183
  reads **comment- and literal-stripped** code, which is what anyone
  re-counting this must do: on raw lines, prose counts as method headers -
  `you` out of a `MessageDlg` text and `to` out of the comment "Just a
  simple procedure to increase ..." each threw two real methods into one
  bucket. The argument that needs no name model at all: the assumption-free
  bound - every finding of one rule in one file assumed to sit in one
  method - is 20,194 against 140,703 for the global variant, a factor of
  7; in the default mode 18,346 against 114,577, a factor of 6.)
  **One-time invalidation:**
  every existing baseline entry of these four rules gets a new
  fingerprint. On baselines written by v0.9.8 or later this is invisible
  - the context hash matches them anyway, on the CLI and, as of this
  release, in the GUI and the IDE plugin too (first entry above).
  Baselines **older than v0.9.8 carry no context hash**, and there you
  will see it: those findings surface once as new. Fix: re-write the
  baseline (`--write-baseline`, or "Write baseline" in the GUI and the
  plugin) - noting that a re-write accepts *all* current findings, not
  only the previously accepted ones.
- **Evidence tiering ("error = proven")**: finding severity is now
  capped by the detector's confidence in that specific finding - only
  high-confidence findings appear at `error` level, medium-confidence
  findings appear at `warning` at most, low-confidence at `hint`. On
  the reference corpus this cuts the error-tier false-positive rate
  from ~32 % to ~4 %. Explicit per-path severity overrides
  (`[PathOverrides]` with `severity:error`) still win over the cap.
  **Breaking for CI gates** that count on the old error totals
  (`--fail-on error` no longer fails on capped findings - that is the
  point); opt out with `[Rules] EvidenceTiering=0` in `analyser.ini`
  to restore the previous behaviour. Note that the Sonar export drops
  downgraded findings by default (`--sonar-keep-downgraded` keeps
  them).
- **SCA001 (MemoryLeak) demoted to medium confidence**: the 2026-08-15
  full-corpus audit measured a 62-78 % false-positive rate; under the
  evidence tiering policy SCA001 therefore reports as `warning` until
  per-evidence-path re-promotion lands. The findings themselves are
  unchanged and still visible in the default profile.
- SARIF results now carry `properties.confidence` (`low`/`medium`/
  `high`) while evidence tiering is active, so CI consumers can see
  why a catalog-error rule reports at `warning`. With
  `EvidenceTiering=0` the SARIF output is byte-identical to before.
- **SCA008 (NilDeref) demoted to medium confidence**: a corpus autopsy
  measured 44 false positives among 48 findings while every one of them
  carried high confidence - untenable for a bug-tier rule under the
  evidence policy. The rule still reports (it finds real access
  violations), but it leaves the error tier. Severity is unchanged
  (the catalog default is already `warning`).
- **SCA173 (VariantTypeMisuse) demoted to medium confidence**: after
  the in-loop gate below, the measured residual false-positive rate is
  ~12.5 %; the rule stays visible in the default profile (deliberately
  not low confidence).
- **SCA086 (AvoidOut) demoted to low confidence**: after the ABI
  gates below, the remaining corpus findings are dominated by vendored
  third-party code where `out` is the vendor's API decision; the rule
  stays available as opt-in below the default profile threshold.
- **Per-finding evidence for SCA121 and SCA109**: findings that pass
  all source gates now carry high confidence and return to the error
  tier (corpus: 101 SCA121 + 35 SCA109 verified true positives moved
  back to `error`); SCA109 findings whose lock IS released in an
  adjacent or enclosing `finally` are graded low instead (the
  "no enclosing try..finally" claim does not hold there).

### Fixed
- **Filter dropdown froze after the first selection** (standalone
  and IDE plugin): on a mouse selection Windows sends `CBN_CLOSEUP`
  *before* `CBN_SELCHANGE`, so the edit-text echo re-armed the fuzzy
  debounce timer after the commit had stopped it; the deferred
  filter then silently shrank the list to the selected entry and the
  tag gate swallowed every re-selection. The shared fuzzy helper now
  recognises the selection echo and never commits section
  separators.
- **The baseline file `--write-baseline` produced was not valid JSON**
  whenever a finding's message quoted a control character from the
  scanned source. RFC 8259 requires `U+0000`-`U+001F` to be escaped;
  Delphi's `TJSONValue.Format` - the pretty printer the writer used -
  passes them through raw, because it calls `ToChars` with an empty
  option set that is hard-wired in the RTL. Detectors quote source text,
  and the lexer resolves character literals into real characters, so
  `PasswordChar := #0` or a DFM string holding `#0#4` puts a raw
  `0x00` into the message and from there into the file. On the
  reference corpus that hit **3 of 783,104 entries** - and made all
  **371 MB** unreadable for every strict parser: `python json.load`,
  `jq` and `JSON.parse` abort at the first such line, not at the entry.
  An error rate of 0.00038 % with a failure rate of 100 %.
  **What was not affected**, and this is the important half: our own
  readers. Delphi's JSON parser is more tolerant than the specification
  and accepts bytes below `0x20` without complaint, so `--baseline`,
  the GUI filter and the IDE plugin kept filtering correctly - no CI
  gate ever went wrongly green, and nothing needs to be re-baselined.
  What broke was every *foreign* tool: baseline differs, merge helpers,
  counting scripts. **Fixed in a shared formatter** (`uJsonFormat`) that
  keeps the RTL's indentation but hands every value *and every pair
  name* to the RTL with `EncodeBelow32` - the same mechanism the
  SonarQube export has used since it hit this defect on 2026-08-05, and
  the SARIF emitter since 2026-08-06. Both had fixed their own exit and
  left this one standing. **Output is byte-identical** for any tree
  without control characters, so regenerating a baseline changes only
  the entries that were broken; fingerprints are unaffected either way,
  because they hash the finding's detail before serialisation and the
  escape sequence reads back as exactly the character it replaced.
  Existing baselines - including old ones with raw control bytes - keep
  working unchanged; there is no migration. This is a pre-existing
  defect, present since the baseline unit's first commit on 2026-05-18,
  and unrelated to the baseline work elsewhere in this release; it
  merely surfaced while verifying it. Two smaller repairs travel with
  it: the user profile writer (`profiles.json`) used the same call and
  has profile *names* as pair names, and the HTML report's **"load
  baseline"** button no longer swallows a parse error - it caught the
  exception and returned without a word, so the user picked a file,
  nothing happened, and every finding stayed marked "new". It now says
  the file could not be read. The guard test that both sibling exports
  had, and the baseline did not, exists now.
- SCA018 (DeepNesting) no longer counts an `if … else if … else if`
  chain as nested code. The parser attaches the else branch below the
  `if`, which already carries the raised depth, so every chain link
  added another level - although a chain is one multi-armed branch,
  not n-fold nesting (the same reasoning `case` already gets). An
  `else` with its own `begin` block keeps counting. Corpus: about 39 %
  of the rule's findings drop; note that surviving findings may move to
  a different line, because the rule reports the deepest spot in a
  method.
- SCA054 (UnusedParameter) stops reporting four cases where the claim
  "never read" is simply untrue or the signature is not the author's
  choice: VCL/FMX message handlers (the compiler requires exactly one
  var parameter), parameters aliased via `absolute`, parameters marked
  with the FPC suppression comment `{%H-}`, and a phantom `constref`
  parameter that does not exist at all.
- SCA089 (PublicField) stays silent for `published` sections - where a
  public field is the prescribed form for DFM component binding - and
  for declaration lines containing `=` (nested type aliases and typed
  constants).
- SCA115 (HttpInsteadOfHttps) no longer reports plain-text URLs that
  never reach the network: test-vector literals inside unit-test
  fixtures (recognised by framework marker *and* fixture declaration,
  not by path), OpenAPI metadata fields such as `TermsOfService` or
  `LicenseUrl`, literals handed straight to a display or log sink,
  and hosts consisting only of format placeholders (`http://%s:%d/`).
  A URL nested inside a real fetch call keeps firing even when the
  result is only displayed. Corpus: 176 -> about 87 findings.
- SCA118 (ExceptionName) evaluates only the direct base class instead
  of scanning the whole ancestor list for the substring "Exception".
  Interface declarations from JNI/Java bindings, unrelated types that
  merely contain the word, and established prefixes such as `Edws*`
  or `E7Zip` no longer produce findings. Corpus: 86 -> 22.
- SCA008 (NilDeref) gained five gates from its autopsy: indexed
  targets (the AST cannot tell `a[i]` from `a[j]`), value types where
  `nil` is a value rather than a pointer (dynamic arrays,
  `Nullable<T>`), guards routed through a boolean helper variable,
  `while` conditions guarding their own body, and nil tests in the
  same branch as the assignment.
- SCA071 (UnitLevelKeywordIndent) now tracks comment state across
  lines. It previously skipped a comment only when the opener sat at
  the start of the same line, so documentation headers, English prose
  and `@longcode` sample units inside multi-line blocks were read as
  code - one documentation block could produce a dozen findings.
  Comment and string contents are blanked length-preservingly, so
  reported columns stay correct. Corpus: roughly 200 findings drop to
  about 30, and one genuine finding that the missing state had hidden
  (`uses` behind a compiler directive) now appears.
- SCA016 (HardcodedPath) gained three gates: path literals handed to a
  local `Test*` helper inside a test unit are test vectors, the mORMot
  `CheckEqual` assertion family joins the existing assertion list, and
  OS-fixed namespace roots (`\\wsl$\`, `\\wsl.localhost\`, `\\tsclient`)
  are not environment-dependent hardcoding. Admin shares such as
  `\\server\c$` keep firing. Corpus: 134 -> 26 findings.
- SCA088 (LegacyInitializationSection) replaces its line-based backward
  scan with a token walk over comment- and string-stripped text, and
  only analyses files that actually start with `unit` - a `program` or
  `library` main block cannot contain an initialization section at all.
  One-line `begin … end;` bodies no longer unbalance the depth count
  and `begin`/`end` inside block comments no longer count as code.
  Corpus: 168 -> 21 findings, and the rule now also catches legacy
  sections the old scan missed (for example `end .` written with a
  space before the dot).
- SCA151 (ConstantReturn) no longer claims a constant return value when
  the function actually mutates `Result` in some other way: passing it
  as a var/out argument, filling it via `SetLength`/`SetString`,
  `Inc`/`Dec`, indexed writes (`Result[i] := …`), using it as a `for`
  loop variable, or reading it in a condition. `Exit(<literal>)` is now
  counted as a return value as well, and identifiers that merely look
  like hex numbers are no longer treated as literals. Corpus:
  180 -> 48 findings.
- SCA017 (DebugOutput) no longer reports `WriteLn(F, …)` on a
  `Text`/`TextFile` handle - that is file or printer I/O, not a
  forgotten console trace. Handles are recognised from local, parameter
  and field declarations as well as from `AssignFile`/`Rewrite`/
  `Append` calls; the standard handles `Output`, `ErrOutput` and
  `Input` keep firing. Console appenders of logging frameworks
  (file name containing `logger`/`appender`) are also exempt, where the
  advice "use a logger" would be circular. Corpus: about 990 findings
  removed, roughly a quarter of the rule's volume.
- SCA072 (RedundantBoolean) learned four gates from the corpus
  autopsy: `=` inside `[...]` attribute blocks is a named argument
  (bracket balance carries across lines), comparisons on declared
  `(Ole)Variant` identifiers are coercion intent (scope-checked
  against the declaring routine), visibility-prefixed section heads
  (`protected const`) and `type` sections count as declaration
  context, and a bare `Boolean` type name on a wrapped declaration
  line is not an operand. Corpus: 725 -> 400 findings, one documented
  true-positive trade-off inside index brackets.
- SCA173 (VariantTypeMisuse) now requires the Variant to actually be
  USED inside a loop of the method (word-boundary match over the loop
  subtrees) instead of flagging every Variant in any method that
  contains a loop; methods with nested routines stay conservatively
  reported (their bodies are opaque to the AST). Corpus: 613 -> 332
  findings with zero true-positive loss in the audited sample.
- SCA001 (MemoryLeak) no longer flags anonymous-method literals
  (`X := procedure ... end` - reference-counted closures), borrowed
  `...GetValue(..).AsObject` RTTI chains (the record constructor
  allocates nothing), or threads whose own constructor in the same
  unit sets `FreeOnTerminate := True` (unambiguous constructor
  required; overloads keep reporting). 19 corpus findings removed,
  all verified false positives.
- SCA086 (AvoidOut) no longer flags `out` parameters whose signature
  is fixed from outside: declarations carrying an ABI directive
  (`stdcall`, `safecall`, `cdecl`, `external`, `varargs`, `dispid`,
  `winapi`), procedural types (`= function(...)` / `: procedure(...)`),
  untyped `out` (the `QueryInterface`/`Supports` pattern - untyped
  parameters are not finalized, so the rule's rationale does not
  apply), `override` declarations bound by the base-class contract,
  and the same-named implementation twin of a gated declaration
  (previously every method counted twice). On the reference corpus
  this removes over a third of the rule's findings, all verified
  false positives.
- SCA089 (PublicField) rebuilt its section tracking on a stateful
  comment/string stripper: multi-line signature continuations, block
  comments spanning lines, GPL headers containing "published", and
  `record`/`object` value types (public fields are the idiom there)
  no longer produce findings; FPC `public name '...'` export
  directives no longer switch visibility mid-implementation. Corpus:
  8,234 -> ~4,200 findings, sampled drops all false positives.
- SCA123 (CastAndFree) recognises pointer-idiom operands
  (`List[i]`, `.Objects[i]`, `.Pop`, `.Data` and friends) where the
  cast is the only way to name the object being freed - the rule now
  targets redundant casts on class-typed operands only. Corpus:
  604 -> 146 findings.
- SCA003 (SQLInjection) learned six safe-pattern conventions from the
  full-corpus audit (96 % false-positive rate): ORM metadata by naming
  convention (`SqlTable*`, `*TableName`, `*FieldName(s)`, `Props`/
  `fTableMap` receivers), transparent helpers (`IfThen`, `Implode`,
  `Trim`, `UpperCase`, ... are safe when all their string arguments
  are), RQL/SQL translator callees (`*ByRQL`, `Compile*`, `Parse*`)
  on builder receivers, quoter properties (`.QuotedName` etc.),
  `*SQLClause*` builder classes, and concatenation inside the bound
  parameter array of `Exec*('literal sql', [...])`. Real injections -
  raw parameters glued into SQL - keep firing; each convention ships
  with a true-positive guard test.
- **Parser: the `else` of a `case` is no longer swallowed by an `if` in
  the last arm.** `case X of ... 3: if C then Foo; else Bar; end;` is
  legal Pascal - the `;` after `Foo` terminates the `if`, so the `else`
  belongs to the `case`. The parser checked for `else` unconditionally
  and did not know whether the then-statement had already consumed its
  own semicolon, so it attached the arm to the `if` instead. Two things
  followed: the `case` looked like it had no `else` branch at all, and
  where the else body held more than one statement, everything from the
  second statement on was dropped from the syntax tree - invisible to
  every rule. Measured on the reference corpus (784,056 findings):
  **SCA168 (DefaultCaseInCaseStatement) 9,730 -> 9,582, minus 148
  findings**, every one of them a rule claiming "case statement without
  else" about a `case` that plainly has one. Eight files were verified
  to hold a multi-statement else body; the statements recovered there
  produced four new findings (2x SCA176, 1x SCA012, 1x SCA022). SCA018
  ends one finding lower (3,708 -> 3,707): one method loses its finding
  because the phantom branch had been inflating its depth by a level,
  and in one other method the reported deepest spot moves to a
  different line at unchanged depth - which a comparison keyed on file
  and line shows as a drop plus an add. 105 further findings keep their
  place and change only the number in their message - the metric rules
  count the recovered `else` arm as the branch it always was. SCA166
  and SCA008 did not move at all. The self-scan of this repository has
  five such sites, all with a single-statement else body: SCA168
  87 -> 82, nothing else.
- Parser: context keywords (`read`, `Result`, ...) are now accepted
  as variable names in local `var` sections. Previously the TYPE name
  became a phantom variable and SCA166 reported "integer/PPyObject is
  read but never assigned" on the routine signature line.
- **SCA106 (MethodName) stops reporting dual-mode C binding headers.**
  A line such as `{$IFDEF SK_STATIC_LIBRARY}function {$ENDIF}sk4d_foo
  {$IFNDEF SK_STATIC_LIBRARY}: function {$ENDIF}(...): x; cdecl;` is a
  *variable* of a procedural type in the default build, not a method
  header - the naming convention for methods does not apply to it. The
  rule reads the parsed signature preprocessor-blind, so the return
  type came out beginning with the keyword `function` or `procedure`,
  which is not a valid return type and is the fingerprint of exactly
  this construction. Corpus: **SCA106 11,192 -> 10,386, minus 806
  findings** - all 806 in a single generated binding unit
  (`skia4delphi/Source/System.Skia.API.pas`), which leaves the rule's
  file list entirely. Handwritten headers are untouched.
- SCA008 (NilDeref) treats two different arms of the same `case` as
  mutually exclusive, the way it already did for the two branches of an
  `if`. Without this the parser fix above would have traded a parser
  defect for false positives: the swallowed `else` used to look like
  the else branch of the arm's `if`, which is what suppressed the
  finding. The exclusion does not apply when the `case` sits inside a
  loop - a later pass can then see what an earlier one assigned.
  Corpus: SCA008 unchanged at 30 findings across the parser fix, which
  is the point of shipping both together.
- SCA166: the same-file out-parameter index no longer lets a shorter
  overload erase the `out` flag of a longer one (JclSysUtils
  `IntToStr(Value; out FirstDigitPos)` pattern).
- SCA109: `inc(x)`/`dec(x)` between lock acquire and release are
  recognised as non-throwing intrinsics (no more false positive on
  plain counter updates under a lock).
- SARIF export now stamps the evidence-tiering state at SCAN time and
  carries it with the finding cohort - toggling the ini between scan
  and export can no longer mix `level` values and
  `properties.confidence` from two different policy states.

---

### Rule-set profiles you can shape, and two rules about interface GUIDs

#### Added

- **Two rules about interface GUIDs.** `SCA197 InterfaceWithoutGuid`
  flags an interface declared without one: without a GUID the type
  exists only at compile time, and neither `Supports()` nor
  `QueryInterface()` can ask for it. `SCA198 DuplicateInterfaceGuid`
  catches the more expensive case - the same GUID on two interfaces,
  which is what happens when a new interface is written by copying the
  previous one. That code compiles cleanly and then hands back the
  wrong interface at run time, with nothing in the toolchain warning
  about it.

  SCA198 needs to see more than one file, so it is backed by a
  scan-wide index built from the same file list that is analysed - the
  scope follows the selection, whether that is a directory, a `.dproj`
  or a `.groupproj`. The message names the other declarations with file
  and line, because finding the twin is the actual work. In single-file
  mode the comparison is limited to that file: "unique in the project"
  is not a claim one file can support.

  Both are lexical, not AST-based. The parser discards the GUID - it
  runs through the same branch that skips member attributes - so there
  is no trace of it in the tree.

  SCA198 does not report two sites that declare the interface under the
  SAME name: that is one declaration reached twice through the tree - a
  vendored library, a submodule, a backup folder - and telling anyone to
  regenerate the GUID there would make the two copies incompatible. On a
  27-project, 13,268-file corpus that shape accounted for 1,505 of 1,705
  raw findings. Of what remains, roughly a third are real copy-paste
  mistakes (`IDirect3DTexture8` and `IDirect3DVolumeTexture8` share a
  GUID in one DirectX port) and the rest are libraries that renamed an
  interface and kept its GUID on purpose (JCL's `IList` / `IJclList`,
  JVCL's Filler family, ToolsAPI's `IOTAModule50`). That ratio is why
  SCA198 ships as a Warning and not an Error, and both cases are written
  down in the rule's `exceptions`.

- **A window for rule-set profiles**, in the standalone app and in the
  IDE plugin, from the burger menu. It lists the rules of each profile
  with their kind token, severity and type, and it lets you build your
  own: copy a built-in profile, add and remove rules, save. Built-in
  profiles stay read-only, and a name already used by one is refused -
  otherwise the same profile name would mean different things on
  different machines.

  Your profiles live in `profiles.json` next to `analyser.ini`. The
  **engine** reads that file, so a profile built in the window also
  works with `--profile <name>` on the command line and appears in the
  plugin.

- **Both rule lists sort and search.** Click a column header to sort by
  it, click again to reverse; the ID is always the secondary key, so
  the order is the same between two runs over the same content. The
  search field narrows the list across all five columns at once. In the
  rule picker the ticks survive the filter - search, tick, search
  again, and the footer counts all of them.

- **Import...** takes over a `profiles.json` from anywhere - a
  colleague, a project directory, a share - without copying it into
  `%APPDATA%` first. It reads both shapes (the full file and the bare
  map), shows what would happen before writing anything, and skips
  names that belong to built-in profiles.

- **Reload** re-reads `profiles.json` during the session. The file used
  to be read once per program start, so a profile written by hand only
  appeared after a restart of the application or the IDE.

#### Fixed

- `--diff` and `--branch` treated a failed git/svn call as "nothing
  changed" and exited 0. On a shallow clone - the GitHub Actions default
  of `fetch-depth: 1` - `git diff origin/main..HEAD` fails with exit 128,
  and the pipeline went green without a single file scanned. A VCS
  failure now prints the reason on stderr (regardless of `--quiet`) and
  exits 99; exit 0 is reserved for a genuinely empty diff. The engine-level
  contract (nil = error, empty list = no changes) had been documented on
  `GetChangedPasFilesDiff` all along - the implementation just never
  honoured it.

- The fallback rule catalogue reported every rule as `Warning`. It read
  the finding type from `KIND_META` but hard-coded the severity, and in
  the IDE plugin the fallback is the normal path - so the plugin showed
  a different severity than the standalone for the same rule.

- The quality tile in the standalone started at `0` and only turned
  into a grade after the first scan, while the plugin showed the grade
  from the start.

- The `EDITOR_ACCENT` colour table only enforced completeness on one of
  its two axes. It was declared over the subrange `ecsGray..ecsSubtle`,
  so adding a colour scheme left the declaration valid and the lookup
  read past the end of the table - silently, without range checking. It
  now indexes the whole enum, at the price of one dead row. Reported
  from a downstream fork; thank you.


### A false-positive pass over the real-world corpus

The first full false-positive audit of the rule set (all 142 active rules,
3162 verdicts read at source across a 24-repository corpus) turned into a
round of fixes. Eight rules report less now, and none of them because a
threshold was loosened -- each one was making a claim it could not support.
Corpus effect: 801,270 findings to 800,909. That net figure hides the real
movement: 516 findings removed across 9 rules, 155 added across 11, because
several parser fixes recovered routine bodies the parser had been dropping.

Numbers below are per-rule counts on that corpus, not projections.

#### Changed -- rules that stopped claiming what they could not prove

- **SCA047 `SelfAssignment` compares storage locations instead of text**
  (134 to 22 findings). It used to flag any assignment whose two sides
  spelled the same, which made every `Foo := Foo` a finding regardless of
  what the names resolved to -- a property with a setter, a parameter
  shadowing a field, two different instances. It now resolves the
  assignment target and reports only when it can prove both sides name the
  same slot; when it cannot, it stays silent. All 54 sampled findings that
  the audit had rated false are gone.
- **SCA011 `DeadCode` understands a conditionally compiled terminator**
  (132 to 59). Code after `Exit` is unreachable -- unless the `Exit` sits
  inside `{$IFDEF}` and the build that matters does not compile it. The
  detector now tracks conditional ranges and does not call the following
  statements dead when the terminator itself is conditional.
- **SCA153 `UnpairedLock` stops its lookahead at the routine boundary**
  (255 to 189). The window that searched for the matching release ran past
  the `end;` of the routine and found the release of the *symmetric
  neighbour* -- `TOSLock.Lock` was paired with `TOSLock.UnLock`, and the
  wrapper pair was reported as an unprotected lock. The window is now
  clamped at the next routine header.
- **SCA132 `ExceptionTooGeneral` reads the calling convention from the
  declaration** (1275 to 1170). A routine exported with a foreign ABI
  (`stdcall`/`cdecl` callbacks) *must* catch broadly -- letting a Delphi
  exception cross a foreign frame is undefined behaviour. The detector
  already exempted those, but only when the convention appeared on the
  implementation header; when it was declared on the class member and
  omitted at the implementation, the exemption was missed.
- **SCA129 `UnicodeToAnsiCast` no longer flags `UTF8String(...)`**
  (523 to 480). The rule is about casts that silently drop characters
  outside the active code page. `UTF8String` encodes the full Unicode
  range -- the cast is lossless, so there is nothing to warn about.
- **SCA115 `HttpInsteadOfHttps` parses the host and exempts reserved
  documentation addresses** (193 to 169). Host extraction used to be
  prefix matching, so a URL whose *path* contained a second scheme
  confused it; and `example.com`, `example.org` and the RFC-reserved
  documentation ranges are not endpoints anyone can be attacked through.
  Private RFC1918 addresses are still reported -- a plaintext endpoint on
  the local network is a real exposure.
- **SCA001 `MemoryLeak` recognises three more ways a field is released**
  (788 to 742). A field handed to an interface-typed sink is released by
  reference counting; a field created with an owner reached through an
  expression (`Create(Self.Owner)`, not just the six literal spellings the
  old check knew) is freed by that owner; and a field released through its
  property alias (`property Items read FItems` plus `Items.Free`) is
  released, even though the destructor never spells the field name. Each
  of the 38 findings the last gate removed was verified at source.
- **SCA121 `RoutineResultUnassigned` gained accuracy without being touched**
  (126 to 101). It benefits from the parser fixes below: routines whose
  bodies were being dropped are now parsed, so the assignment to `Result`
  is visible. `SCA054 UnusedParameter` improved the same way (13,974 to
  13,952).

#### Removed

- **`ofmDfmFallbackPas` is gone -- it described a code path that never
  existed.** The enum value, a comparison against it, an unreachable
  `case` branch and two maintained translations all served a fallback
  that `OpenFileAtLine` never took: the routine only ever returns
  `ofmRegular` or `ofmDfmAsText`. The v0.9.1 entry below promises that a
  modified companion `.pas` "falls back to opening the `.pas` with a
  status-bar hint"; that is not what the code does and never was.

  What actually happens, stated plainly because users should know:
  double-clicking a `.dfm` finding closes the companion `.pas` through
  `CloseModule(True)` -- **save-if-dirty**. A modified `.pas` is therefore
  saved without asking and its tab closed. No data is lost, but a
  half-finished edit lands on disk. That behaviour stays: an explicit
  `Modified` check is unreliable under Delphi 12 (reasoning sits at
  `SafeCloseModule`), and the fallback that was supposed to cover the case
  was never written. It is now documented at the declaration instead of
  contradicted.

#### Fixed -- parser

- **`Exit(...)` arguments are scanned bracket-balanced.** An `Exit` whose
  argument contained a `;` inside brackets ended the scan early and the
  parser lost the rest of the routine.
- **`raise ... at <address>` is consumed as part of the raise.** The `at`
  clause used to be left behind as a statement of its own.
- **`goto` and labels no longer derail the statement parser**, including
  the case where a label is named after a keyword (`label Exit;` lexes as
  the `Exit` token, not an identifier).
- **`Break` and `Continue` are accepted as identifiers** where the code
  uses them as names rather than as statements.

Together these recovered routine bodies the parser had been discarding.
That is where the 155 added findings come from -- rules whose metrics are
computed from the body see the whole body again: `SCA014 MagicNumber` +52,
`SCA012 LongMethod` +28, `SCA018 DeepNesting` +21, `SCA176
CognitiveComplexity` +16, `SCA022 CyclomaticComplexity` +15. Every added
finding was checked against recomputable metrics (line counts, nesting
depth, complexity) and matched.

#### Internal

- **`uAstSpans`** collects the "greatest line number in this subtree"
  computation that had been copied into seven detectors; five of them now
  call the shared primitive. The AST walk is iterative rather than
  recursive, so deeply nested files no longer risk the stack. Findings are
  byte-identical across the corpus before and after.

---

## [0.9.17] - Delphi 13

### Added
- Delphi 13 support in the installer: three targets - `bpl\d12`
  (Delphi 12, 32-bit), `bpl\d13` (Delphi 13, 32-bit) and `bpl\d13x64`
  (Delphi 13, 64-bit IDE, registered under *Known Packages x64*).
  Every file and registry entry is guarded by a check for that IDE, so
  nothing is written into a branch that cannot load it.
- Sonar export can keep downgraded findings out of the report.

### Fixed
- The HTML report needed 8.4 GB on the reference corpus and ran out of
  memory; it now needs 62 MB. Two further silent failures of the same
  page are fixed with it.
- `analyser.ini` keeps its comments, ordering and commented-out
  examples. Four writers touch that file; all four were changed.
- Editing the line a finding sits on removes the marker instead of
  leaving it over text it no longer matches.
- The annotation overlay no longer paints from a timer, which was
  producing a second, counter-moving caret.
- 743 source and documentation files carried UTF-8 without a BOM and
  were read as ANSI by the compiler, the IDE editor and PowerShell.
- Rule selection in the UI shows rule ID and token only.

### Notes
- Delphi 12 remains 32-bit. It has no 64-bit IDE and ships `designide`
  for Win32 only; a Win64 build of the plugin is not possible there and
  now fails with a readable message instead of `E2202`.

---

## [v0.9.16] - 2026-08-13 - A quiet clipboard, honest filters, and a text-only hint

> Note: v0.9.15 was published for a few hours on the same day and then
> withdrawn — its source archive still carried the platform mismatch
> fixed below, so building the plugin from it failed by-the-book.
> v0.9.16 is the same release with that fix included.

### Removed

- **`uSonarPull` is gone.** The pull-mode engine shipped with v0.9.1 as
  "complete, UI binding deferred" and the binding never came — for a year
  it had no caller anywhere, was never even linked into the CLI, and yet
  was compiled into every released BPL as an outbound HTTP client that
  sends a bearer token, without the TLS handling its sibling
  `uSonarConfig` has. Dead code is one thing; a dead egress path in a
  tool whose whole point is that your source never leaves the machine is
  another. It stays in the git history for whoever picks the feature up,
  and the roadmap in `docs/sonar-setup.md` no longer ticks it off as
  shipped.
- **`[Sonar] SourceMapping`** (and the invented `sonar.sourceMapping`
  property) is gone. It was read from two sources and consumed by
  nothing; path rewriting is what `--base-dir` does, and every export
  honours it. An existing INI entry is simply ignored.

### Changed

- **The filter combos reset to "All" after every scan** (user
  decision). A filter left over from the previous run read like "hardly
  any findings" when in truth the old filter was still applied. The
  reduction of both combos to entries with hits now also counts against
  the baseline-visible set, so the dropdown never advertises a severity
  whose grid view would be empty.
- **The status line says when the baseline hides findings.** With *show
  only new findings* active, "0 / 4 findings" looked like a broken
  filter; it now reads "0 / 4 findings - 4 hidden by baseline". The
  tiles keep counting the full set (user decision - the health score
  stays comparable across runs).
- **Marker colour scheme changes apply immediately.** Selecting
  *Gray*/*Subtle*/*Default* recolours the existing editor marks on
  saving the options; previously the choice only took effect at the
  next scan and looked like a dead switch.
- **`docs/sonar-coverage.md` understated the tool by 16 percentage
  points.** The summary claimed 138 checks while its own table has 144
  rows, and fifteen rows said "not implemented" (or "partial") for checks
  that have had a dedicated detector for a while — `uCastAndFree`,
  `uMissingRaise`, `uUninitVar`, `uCognitiveComplexity` and others. The
  corrected figure is **61 %**, not "~45 %". Every pendant named in the
  table was verified to exist. The file also now says in its first
  paragraph what "coverage" means here — a comparison of *rule sets*
  against the Sonar-Delphi plugin, not test coverage, which comes from
  DelphiCodeCoverage and the plugin's own `sonar.delphi.coverage.*`
  properties and is outside what a static analyser can produce.
- **Read errors are no longer exported as Sonar issues, and SARIF now
  reports them as run diagnostics.** A file the analyser could not read
  says something about how *complete* the run was, not about the source —
  but the Sonar export listed it as an INFO issue in the dashboard, where
  nobody can act on it, and SARIF had it only as a result among the real
  findings. The Sonar export now skips them entirely (issue *and* rule
  entry, so no orphan rule is registered); SARIF keeps the result and
  additionally emits `runs[].invocations[].toolExecutionNotifications`,
  which is the place the specification provides. `executionSuccessful`
  stays `true` — one unreadable file must not paint an entire Code
  Scanning run as failed. Console output, HTML report, health score and
  the traffic light are deliberately unchanged. Note for anyone diffing
  reports: every SARIF file grows by the `invocations` block, so
  byte-comparisons against stored baselines will differ from here on;
  compare per rule instead.
- **`--fail-on` no longer hides read errors.** This changes exit codes in
  CI. The tiers outrank each other (errors > warnings > hints > read
  errors), so exit 4 only ever appeared when a run found *nothing else* —
  in any real repository a single hint outranked the unreadable file, and
  `--fail-on warning` then reduced that to 0. The result was a green
  pipeline for a scan that never saw part of the tree. Where the policy
  would now return 0 and the run hit read errors, it returns 4 instead.
  `--fail-on none` still returns 0: it means "never fail" and is the one
  documented way to opt out. Pipelines that scan a tree containing locked
  or unreadable files can turn red where they were green — that is the
  point. The exit-code path had no test at all until now; it has fifteen.
- **`--parallel` is now documented as defective and warns when used.**
  It was advertised — in `--help` and both READMEs — as producing output
  byte-identical to a serial run. That claim was wrong and had never been
  measured: the test behind it only covered the merge step, never a real
  scan. Eleven detectors share unit-global `TRegEx` instances, and a
  `TRegEx` wraps one shared engine object whose subject and offsets are
  mutated per match. Measured: five serial runs gave one identical SARIF
  hash, thirteen parallel runs gave thirteen different results — 40 real
  findings lost, three error-severity findings invented.
  `--parallel-workers 1` reproduces the serial output byte-for-byte,
  which pins the cause on concurrency. There is nothing to trade off:
  parallel is *slower* (24.3 s serial vs 27.7–41 s across 2…28 workers),
  so the switch now prints a warning instead of quietly producing
  unreliable results. The clean repair — one `TRegEx` per call — is
  recorded in the README.

### Added

- **Text-only annotation hint.** The editor marker colour scheme gets a
  fourth entry, *Text (one-line hint, no window)*: instead of the
  overlay window, one transparent line — badge + rule name, drawn with
  no background fill, so selection and line highlight stay visible
  behind it — sits permanently at every finding's anchor line, replacing
  the mini-infobar. Click the text to dismiss the finding (the same
  action the overlay's close glyph performs); description and fix
  example remain in the findings panel. The window overlay stays the
  default and is unchanged; the choice persists as
  `[UI] OverlayTextOnly` and takes effect on saving the options. Long
  titles are not truncated into fragments: measured on the self-scan
  corpus (median title 96 characters), the majority would never fit, so
  the hint deliberately shows the short form and leaves the full title
  to the panel.
- **What a click copies is now your choice — and the default is
  nothing.** `[UI] ClipboardOnClick` controls what selecting a finding
  row puts into the clipboard: `1` leaves the clipboard alone (the new
  default), `2` copies a compact Jira mini issue (headline plus five
  fact bullets), `3` copies the full Claude AI prompt as before. A tool
  whose point is that your source never leaves the machine should not
  push code excerpts into a clipboard that Windows history or cloud
  sync may forward. The deliberate gesture stays: *Copy AI prompt* in
  the grid context menu — new in the IDE dock, which previously had no
  menu at all — always copies, in every mode, and right-clicking now
  selects the row you actually clicked.
- **`--report-csv` and `--report-json`.** Both writers existed, but only
  the GUI could reach them — the two formats one reaches for in a script
  (Excel, ticket automation) were the only ones that could not be
  scripted. They honour `--base-dir` like every other CLI export, so a CI
  artifact does not carry machine-specific absolute paths. The JSON
  export lost its UTF-8 BOM in the process, for the same reason as the
  other JSON outputs; the CSV keeps it, because that is how Excel
  recognises UTF-8.
- **`--baseline-path-fingerprint y|n`** puts the file's relative path into
  the baseline fingerprint instead of just its name. The opt-in existed,
  but only in `analyser.ini` — that is, everywhere except CI, which is
  exactly where the damage happens: by default two units with the same
  name in different folders share one identity, so accepting a finding in
  one folder silently accepts it in all the others. Measured on a
  purpose-built corpus: a four-entry baseline written from `alpha\`
  suppressed *every* finding in `beta\`, including an SQL injection nobody
  had reviewed. Default stays `n` for compatibility; switching it on
  changes fingerprints, so write a fresh baseline.

### Fixed

- **Building the plugin from a fresh checkout failed with `F2613`.**
  `SCA.Engine` was the only project of the BPL chain committed with a
  Win64 platform default while `SCA.SharedUI` and the plugin are Win32:
  following the build guide, the engine built Win64, no fresh Win32
  `.dcp` ever appeared, and the plugin linked against a stale one from
  the Studio `Dcp` folder. The committed default is Win32 now, matching
  the package chain (the EXE and the tests compile the engine from
  source and are unaffected), and `HowTo_Build` warns that every
  project keeps its *own* active platform.
- **The copied AI prompt could show stale code.** The snippet cache
  behind the prompt was keyed by path alone and lived for the whole
  process: click a finding, fix the file, rescan, click again — the
  prompt still carried the old lines with the marker on the wrong one.
  Every cache slot now validates the file's timestamp and size.
- **Grid rebuilds and header clicks no longer touch the clipboard.**
  Shrinking the result list clamped the selection and fired the copy
  path for a row nobody clicked (IDE dock); in the EXE, a sort click on
  the header armed the copy timer for the previously selected row. Both
  paths are guarded, and a copy timer armed before a rebuild is
  disarmed with it.
- **Re-selecting the same filter after a scan did nothing.** The
  searchable combo's commit memory still held the pre-scan selection,
  so choosing it again was swallowed as "no change" — the combo showed
  the filter, the grid ignored it. The memory now follows the display
  through every programmatic change, including the stat-tile shortcuts.
- **A locked clipboard (RDP, clipboard managers) threw an error dialog
  from the two Jira/plain-text export handlers** — the only two not
  wrapped like their siblings. They report to the status bar now.
- **Five live translations fell out of the template.** The i18n
  extractor could not see `_(CONST_ARRAY[i])` call sites, so
  regenerating the template dropped msgids that are still on screen
  (theme menu, DFM open-with menu). The extractor resolves string-array
  constants now.
- **`--sonar-init` wrote a template that `sonar-scanner` refuses.** The
  two placeholders `<your-project-key>` / `<your-project-name>` are not
  valid Sonar keys, so the very first scanner run after the documented
  setup failed. The key is now derived from the folder name and sanitised
  to the characters Sonar accepts, the file carries a "CHECK THEM" note,
  and it explains where the server URL and token belong (the environment,
  not a file that ends up in the repository). Overwrite protection is
  tightened as well: an existing `sonar-project.properties` already made
  the tool write a `.sample`, but a hand-edited `.sample` was then
  overwritten without a word. Identical content is now a no-op, differing
  content aborts with exit 99.
- **A plaintext token in `analyser.ini` was accepted silently.** Entries
  written by the non-Windows fallback carry a `PT:` prefix and are plain
  Base64; they are read on *every* platform, so bringing such an INI to a
  Windows machine gave a working setup that looked DPAPI-protected and
  was not. `--sonar-test` now warns on stderr, the source line reads
  `PLAINTEXT`, and the IDE options page replaces its DPAPI hint with a
  warning. The DPAPI wording was overstated everywhere and is corrected:
  it binds the file to one Windows account, it does not protect against
  programs running *as* that account.
- **`SONAR_ORGANIZATION` was collected from three sources and used
  nowhere.** SonarCloud is multi-tenant and needs the organization key at
  the project endpoint; without it `--sonar-test` reported "project not
  found" for a project that exists. The health check now passes it, and
  `--sonar-init` writes it into the template.
- **`--sonar-branch` had no effect at all.** It was parsed, validated,
  resolved and documented as "override the branch name", but no consumer
  ever read it — the Generic Issue Format has no branch field. Rather
  than remove a switch that scripts may already pass (unknown switches
  are a hard error, so removing it would break them), it now goes where
  Sonar actually reads a branch: `sonar.branch.name` in the
  `--sonar-init` template. The help text says so.
- **`--sonar-config` worked by accident.** The path reached the resolver
  through a parameter while the matching record field was never read, so
  any future caller filling only the record would have been ignored
  without a word. The field is now the documented fallback.
- **The HTML report showed only base file names.** Two units called
  `uSame.pas` in different folders appeared as the same entry, and the
  folder names did not occur anywhere in the report — findings were
  indistinguishable and the per-file ranking merged them. The report now
  receives the scan root and shows paths relative to it, the same way
  SARIF and the Sonar export already did.
- **The example GitHub Actions workflow uploaded a baseline-filtered
  SARIF to Code Scanning.** GitHub keeps the alert state itself, so a
  filtered report makes it close every alert the baseline removed — the
  whole accepted backlog turns into "fixed" in a single run. The
  workflow now uploads the complete report and keeps the baseline for
  the exit-code gate, in a step of its own. Two further errors in that
  example are corrected: it claimed the first run would create the
  baseline (it never passed `--write-baseline`, and a missing baseline is
  a hard error since this release), and `--base-dir .` was missing, which
  Code Scanning needs for repo-relative paths.
- **The display filter in the EXE and the plugin could hide a read
  error.** "Show only new findings" matched read errors against the
  baseline, while the CLI has always refused to — an older or
  hand-edited baseline containing such a fingerprint therefore made an
  unreadable file disappear from the grid. A run that could not read
  files must never look complete.
- **"Baseline written: … (N findings)" reported the wrong number.** Read
  errors are deliberately not baseline-able — an I/O failure is a
  statement about the completeness of the run, not an acceptable finding
  — so the writer skips them. All five call sites (CLI, EXE twice, IDE
  plugin twice) nevertheless printed the *unfiltered* count: the message
  claimed 5 where the file held 4. `TBaseline.Write` now returns what it
  actually wrote and the callers report that.
- **`--custom-rules` loaded rules that never fired.** The run reported
  "Loaded N custom rule(s)" and then produced zero findings from them —
  a project that maintains its own rules got a green gate with no check
  behind it. The CLI loaded the YAML up front but left the path out of
  the scan request; the configuration step that follows clears custom
  rules whenever `analyser.ini` has no `[Detectors] CustomRulesFile`, so
  the freshly loaded rules were deleted before the scan. The path now
  travels with the request and is (re)loaded after the configuration
  step. This also fixes the precedence: the explicit switch now wins over
  the INI instead of losing to it. Reproduced with 2 rules × 4 matches =
  8 expected findings; covered by a new end-to-end test — the existing
  tests all called the detector directly and could never have seen it.
- **`--baseline` accepted a SARIF report without a word and filtered
  nothing.** The wrong file parses as JSON, carries no fingerprints, and
  the gate then reports the whole backlog as new. The file is now checked
  for baseline structure before the scan and rejected with a message that
  names the likely mix-up.
- **JSON exports no longer carry a UTF-8 BOM.** RFC 8259 §8.1 forbids the
  preamble for JSON interchange, and it is exactly the consuming chain
  that trips over it: Node's `JSON.parse` fails on the BOM, and
  `github/codeql-action/upload-sarif` reads through Node. SARIF, the
  Sonar report and the baseline are written without it; existing
  baselines *with* a BOM stay readable.
- **The Sonar health check failed a correct least-privilege token.**
  Stage 5 calls `/api/projects/search`, which requires *Administer
  System*; an ordinary project-scoped token gets 403. The fallback to
  `/api/components/show` then returned 200 — proving the token *can* see
  the project — and the check still reported failure with exit 99,
  sending the operator to grant a permission that was already in place.
  A successful `components/show` now counts as success.
- **The health check judged responses by substring, not by JSON.**
  `{"valid": true}` with one space failed where `{"valid":true}`
  succeeded — semantically identical answers, opposite verdicts. Any
  proxy that re-serialises the response flipped the result. All three
  stages parse the JSON now.
- **The Sonar export was rejected by SonarQube in the shipped state.**
  The release ZIP contained only the EXE. Without `rules/sca-rules.json`
  beside it the rule catalog falls back to a built-in stub, and that
  stub emitted the legacy `type` field instead of `cleanCodeAttribute`
  + `impacts` — which makes SonarQube discard the **entire** report
  (verified against the real scanner-engine validators: 10.7 reports
  *missing mandatory field 'cleanCodeAttribute'*, 2025.x *missing
  mandatory field 'severity'*). The run looked successful, the file was
  written, and the dashboard stayed empty. Two changes: the fallback now
  emits the same MQR fields as the normal path, derived from the rule's
  finding type and default severity — and the release archive ships
  `rules/sca-rules.json` next to the EXE, verified by the packaging
  script itself.
- **Refreshing a baseline destroyed it.** `--baseline old
  --write-baseline new` wrote only the findings that had *survived* the
  filter, because the filter mutates the list in place and the snapshot
  ran afterwards. Measured: a 226-entry baseline became 0 entries, and
  the next build reported the whole backlog as new. The snapshot is
  taken before the filter now — a baseline is a picture of the current
  state, not of the difference.
- **`--write-baseline b.json` (a bare file name) failed to write.** The
  caller called `ForceDirectories` on the empty directory part.
- **`--sonar-insecure` did not accept self-signed certificates.** It only
  set the TLS protocol list — which has nothing to do with certificate
  trust — and in doing so re-enabled the deprecated TLS 1.1. It now
  installs the certificate-validation callback it always promised, and
  leaves protocol selection at the platform default.
- **A `sonar-project.properties` inside the scanned repository could
  redirect your token.** That file supplied `sonar.host.url` and
  outranked the user's own configuration, so `--sonar-test` in a cloned
  foreign repository sent the token — from the environment or the
  encrypted INI — to whatever host the repository named. `sonar.token`
  was already deliberately ignored there; the same reasoning now applies
  to the host. A hint tells you when a repository-supplied host was
  ignored.
- **Release archives used non-conformant entry names.** PowerShell's
  `Compress-Archive` writes backslashes into ZIP entries, so
  `rules/sca-rules.json` would have unpacked as a single oddly-named
  file on Linux and macOS. The archive is now built with explicit
  forward-slash entry names.

## [v0.9.14] - 2026-08-08 - A grey dark mode, and a safer IDE hand-off

### Changed

- **"Apply quick fix" left the result grid's right-click menu** (user
  decision). The action itself stays available as
  <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>F</kbd>, matching the plugin.
- **"SCA VSDark" palette v2 — one notch lighter, and the REAL cause of
  the black background fixed.** v0.9.13 shipped the literal VS Code
  values; chrome `#181818` reads as plain black on real monitors.
  Chrome is now `#252526`, widgets `#2D2D30`, borders `#3C3C3C`;
  content stays `#1F1F1F`. More importantly, a systematic audit traced
  the black to the style's **bitmaps** rather than its colour table:
  the form background is painted from bitmap data, and the stock
  Windows10 Dark bitmaps carry 109,171 opaque `#000000` pixels. The
  chrome panels sit on top of it with the VCL default
  `ParentBackground`, so they never fill with their own colour and
  that black showed through no matter which palette was configured.
  The style generator therefore lifts every opaque black pixel in the
  style bitmaps to the chrome tone (verified by counting them back to
  zero), and `cl3DDkShadow` — the grid header separator — moves from
  black to the border tone.

### Fixed

- **`--report-sarif` into a not-yet-existing folder aborted the run.**
  Writing `build/reports/sca.sarif` on a fresh CI checkout failed with
  a tool error and no report, while the sibling `--write-baseline`
  created the folder happily. Both writers create their target
  directory now — the SARIF writer and `TBaseline.Write`, whose own
  contract had promised to create the `.sca` folder while leaving the
  work to its callers (three did it, the fourth would have crashed).
- **A second scan in the same process could inherit the first one's
  baseline fingerprint mode.** `ResetEngineConfigDefaults` promises to
  reset every scan-configuration global, but the two added by the
  `PathInFingerprint` opt-in were missing from it. A fingerprint is
  supposed to be a pure function of the finding; via that gap it also
  depended on process history, which could silently invalidate a whole
  baseline. Both globals are reset now, and a regression test fails
  if the next one gets forgotten.

### Removed

- **The EXE's Delphi-IDE line jump — it could type the line number
  into your code.** Opening a finding sent Ctrl+G and then the digits
  after a fixed wait; a busy IDE (file still loading, LSP indexing)
  swallows the shortcut, and "300" plus Enter arrived as *text in line
  1 of the just-opened file*. The IDE offers no external line switch
  and keystroke simulation cannot be made reliable against a busy IDE,
  so the IDE path now only **opens** the file — instantly, without the
  ~1.6 s UI freeze the keystroke chain needed — and the status line
  says "Opened in Delphi IDE" without claiming a line it did not jump
  to. Line jumps remain where they actually work: the external editor
  (`%line%` in `[Editor]`), the built-in `.dfm` viewer — and the IDE
  plugin, whose ToolsAPI navigation was never affected.

## [v0.9.13] - 2026-08-08 - The baseline finds its home

### Added

- **Opt-in `[Baseline] PathInFingerprint=1`.** Baseline fingerprints
  then include the normalized relative path instead of just the file
  name, so same-named files in different folders no longer share
  accepted findings. Costs: baselines must be rewritten once, folder
  refactorings invalidate entries, and the scan scope must stay
  constant; a `pathFingerprint` marker in the JSON makes mode
  mismatches visible as a warning instead of silently matching
  nothing. Byte-identical file copies still match via the
  contextHash stage (by design).
- **Baseline files in a `.sca` folder + `--baseline-scan y|n`.** The
  baseline now has a canonical home next to the project file:
  `<dir>/.sca/<ProjectName>.baseline.json` (group and projects can
  share one folder; a project falls back to the parent `.sca` of its
  group). `--baseline-scan y` resolves the file via `--baseline` >
  `[Baseline] File=` (analyser.ini) > the `.sca` default location and
  FAILS HARD (exit 99) when no file exists - a typo in CI must not
  silently report "everything is new". An explicitly given
  `--baseline <file>` that is missing is now a hard error too
  (previously a silent no-op). `--write-baseline auto` writes to the
  `.sca` default location and creates the folder. The `.sca` folder
  is excluded from directory scans. The in-app "show only new
  findings" display filter stays fail-open by design.

- **New rule SCA196 `ManagedResultUninit` (Warning, Bug).** For managed
  return types (string family, dynamic arrays, `Variant`, interfaces)
  `Result` is a hidden var parameter aliasing the caller's target
  variable including its OLD content - the compiler hint W1035 stays
  silent for exactly these types. SCA196 reports the first `Result`
  READ before the first write (`Result := Result + [x]` collectors,
  `Result[i] :=` without `SetLength`, `Result.Add(...)`,
  `Exit(Result + ...)`). Corpus-validated across three measurement
  rounds (2171 → 105 → 51 findings after two FP-fix rounds); all 49
  unique corpus sites adversarially verified as real bugs (100%
  precision), hence shipped at medium confidence (visible in the
  default profile). Where SCA196 fires, SCA121 stays silent for the
  same function. Localized fix hint with before/after example (en/de/fr).

- **Light/dark theme for the standalone EXE.** Follows the Windows app
  theme by default (`[UI] Theme=system`), switchable in the hamburger
  menu under *Appearance* or via the INI key. The dark style ships
  embedded in the EXE — no VCL-style project option involved; a Windows
  theme switch takes effect immediately, no restart. Custom-painted
  surfaces (stat tiles, help panel) resolve their system colours against
  the active style, because Windows dark mode does *not* change the
  classic system colours.
- **Result-grid sorting in the standalone EXE.** Click a column header
  to sort, click again to reverse; the header shows an honest arrow.
  *Severity* sorts by rank (Error > Warning > Hint).
- **Analysable crash diagnostics** (`uCrashDiag`): caught crashes now
  report the exception class, the NT status code (distinguishing a real
  access violation from an exhausted stack) and a module-*relative*
  address that survives ASLR and resolves against a map file — the RTL
  message alone had neither.
- **`[Editor]` in `analyser.ini` — open findings in the editor of your
  choice.** `ExternalEditor` plus an `ExternalEditorArgs` template with
  `%file%`, `%line%`, `%col%` and `%dir%`. Templates for VS Code,
  Notepad++, Sublime Text, UltraEdit and IntelliJ/Rider ship commented
  out in the file. Standalone EXE only — the IDE plugin navigates through
  the ToolsAPI and never needed this.
  A value containing a space is quoted automatically unless the
  placeholder already sits inside quotes, and substitution runs in a
  single left-to-right pass so an inserted path that happens to look like
  a placeholder is not expanded a second time.
- **`.dfm` findings can open in the Delphi IDE** (`[Editor] DfmTarget`,
  default `ide`; also in the hamburger menu under **Open findings with**).
  Honest limitation: the IDE shows a `.dfm` in the form designer depending
  on how the extension is registered, and no route to a line number exists
  there — the built-in viewer stays available as `viewer` and is used
  automatically when no handler responds.
- **Keyboard triage in the standalone EXE**: <kbd>Enter</kbd> opens the
  finding, <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>S</kbd> inserts the
  `// noinspection` marker above the finding line and
  <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>F</kbd> applies the quick-fix —
  the IDE plugin's keys. Unlike the plugin (which edits the IDE buffer,
  undoable with Ctrl+Z) the EXE writes to the file itself, so both paths
  run through a byte-faithful line editor: encoding (UTF-8 with/without
  BOM, UTF-16, ANSI), line endings (CRLF/LF, even mixed) and a missing
  trailing newline are preserved exactly, enforced by a round-trip probe
  that refuses to write rather than damage a file. Multi-row selection
  is enabled (`goRangeSelect`) — "Sonar: send selected" now works on a
  range, as its code always intended.
- **Live language switch for most of the EXE**: the filter row, grid
  headers, analyse buttons and the hamburger menu now re-caption
  immediately on language change; the language menu shows native names
  (*Deutsch / English / Français*). Tiles and help panel still need a
  restart — the hint says so.
- **"Opening in Delphi IDE…"** status plus busy cursor before the
  IDE-open path blocks the UI for its ~1.6 s keystroke navigation.
- **The stat tiles are filters now, like the plugin's**: click *Errors*,
  *Warnings*, *Hints*, *Read errors*, *Cyclomatic*, *Bugs*, *Security* or
  *Duplicates* to filter the grid; *Quality* resets everything — in the
  EXE including the search box, so "show everything" really does.
- **SARIF in the export menu.** The engine always could; only the CLI
  used it. Same scope as Sonar/HTML: all findings, not the filtered view.
  Every export entry now states its scope in the caption ("JSON (filtered
  view)", "SARIF (all findings)") — previously only HTML did, which made
  the count difference between two exports of the same run inexplicable.
- **Baseline workflow in the standalone EXE** (plugin parity): *Write
  baseline from current scan…* saves the unfiltered findings as a
  baseline JSON — the same format the CLI (`--write-baseline`), the
  plugin and the HTML report exchange — and *Show only new findings*
  hides everything whose fingerprint is already in the configured
  baseline. Fail-open: a missing or broken baseline file hides nothing.
  The toggle now resolves the `.sca` default location on its own — no
  hand-written `[Baseline] File=` needed: enabling it without any
  baseline offers to write one to the `.sca` standard path (probed
  locations listed), *Write baseline* pre-fills that path, and the
  IDE plugin got the same hamburger toggle wired to the ACTIVE
  project/group; the plugin's silent mode (editor markers while
  typing) honours the `.sca` baseline too.
- **Right-click menu on the result grid**: Open, Copy AI prompt, Insert
  suppression marker, Apply quick fix — the discoverable form of the
  keyboard shortcuts.
- **The window remembers itself**: size, position, maximised state and
  column widths survive a restart (clamped to a visible monitor, so an
  unplugged second screen cannot restore the window out of sight). The
  detail column fills the remaining width like the plugin's does, and a
  minimum window size stops the filter row from collapsing.

### Changed

- **The embedded dark style is now "SCA VSDark"** — the VS Code *Dark
  Modern* palette (chrome `#181818`, content `#1F1F1F`, widgets
  `#252526`, inputs `#313131`, text `#CCCCCC`) instead of the stock
  *Windows10 Dark*, which literally sets `clBlack` for window, panel,
  grid, edit and menu. The style is generated reproducibly from the
  Redist original by `tools/make_scadark_style.py`; palette and file
  format are documented in `styles/README.md`.
- **`SCA040 DfmCrossFormCoupling` and `SCA042 DfmGodHandler` hardened
  after their revival** (see Fixed): SCA040 no longer counts local
  variables, parameters or fields that shadow a form name and anchors
  its findings in the `.pas` (demoted to low confidence until the
  next corpus round confirms precision); SCA042 stays silent when all
  bindings of a handler share one component class and one event type —
  a uniform, parameterised bundling is a pattern, not a god handler
  (corpus: −71 %).
- The status bar follows the plugin's three-channel scheme: the finding
  count is **persistent** in its own panel (it used to be wiped by the
  next event message), scan progress has its own, events keep the third.
- Splitter positions the user drags are respected — every window resize
  used to force the help panel back to one third and the before/after
  split back to 50/50 (this also fixes the IDE plugin).
- CSV/JSON export dialogs ask before overwriting and open in the scanned
  directory, matching HTML/Sonar; default file names are now
  `sca-findings.*` instead of the hard-coded German `analyse-befunde.*`.

### Fixed

- **Two DFM rules were dead in production.** `SCA040
  DfmCrossFormCoupling` and `SCA042 DfmGodHandler` ran *before* the
  event-binding repository was populated and had reported zero
  findings on every real scan since their introduction; both moved
  behind the binding build-up. Found by a systematic always-zero
  audit across all detectors.
- **`SCA032 DfmCircularDataSource` crashed on duplicate component
  names** (`TDictionary.Add` on the second `DataSource1`); edges are
  merged now.
- **`SCA034/SCA035 DfmRequiredField` reported a false-positive swarm
  on DataModules**: fields defined on a DataModule looked unbound from
  every form that uses them (single-file view); DataModule roots are
  skipped.
- **`SCA091 CaseStatementSize` counted string literals**: an embedded
  SQL `CASE … END` inside a Pascal string produced phantom branches.
  Literals are blanked before matching — and the same
  literal-stripping pass was rolled out to **15 further detectors**
  (comments/strings can no longer fake code constructs for them;
  self-scan alone dropped `ClassPerFile` from 519 to 27).
- **`SCA110–112 PerfHotspots` mis-attributed single-statement loops**:
  a `for … do stmt;` without `begin` swallowed the *following*
  statement into the loop body.
- **`SCA101 BeginEndRequired` missed the most common formatting**:
  a branch on the line *after* `if cond then` was invisible to the
  rule; continuation lines are checked now.
- **Every arrow-key step overwrote the system clipboard** (~30 writes/s
  on a held key — the VCL fires the click event on keyboard navigation
  too), and a clipboard locked by another process threw an unhandled
  exception mid-triage. Copying is debounced now (120 ms, one copy after
  the selection settles) and a locked clipboard is skipped silently.
- **Sorting or filtering hijacked the help panel and the clipboard**:
  the grid rebuild fired a click event for a row nobody clicked. The
  panel now deliberately follows the selection after a rebuild — without
  touching the clipboard.
- **In a read-only install folder (Program Files) every analyse click
  failed before the scan started** — the recent-paths INI lives next to
  the EXE and was written without a guard, ahead of the analysis call.
- **A second analyse click during a running scan nested a second run
  inside the first** (buttons stayed enabled while the progress callback
  pumps messages); the window close button was ignored during a scan.
  Analyse buttons are disabled during a run and the callback honours
  application shutdown.
- **Cancelling left a frozen "File 123 / 500" in the status bar and
  said nothing**; the 20,000-file limit silently discarded the scan with
  its message hidden *under* the progress bar. Cancel now reports
  "Analysis cancelled.", and the limit explains the way out (pick a
  subfolder, use the ignore list) in a dialog.
- **The progress bar covered the very texts the scan writes** (it
  spanned the whole status bar); it sits in a fixed area next to Cancel
  now, DPI-scaled.
- **Language mixing**: the filter-row captions were never translated
  (always English); the severity dropdown's hints and the DFM viewer's
  error were hard German (in any language). All routed through the
  catalogs now. The Sonar export dialog got its missing title and a
  translatable filter.
- **Theme switching at runtime was broken in all three paths** (found by
  review against the VCL source, all in unbuilt code): the second dark
  activation re-read an already-consumed resource stream and silently
  fell back to *light*; in a light-started session dark was never
  activatable (VCL style auto-discovery registered the embedded resource
  first, our load then failed forever on the duplicate name); in a
  dark-started session the first switch to light threw an unhandled
  `EDuplicateStyleException` at the user. Auto-discovery is now off and
  switching goes by style *name* through the VCL instance cache.
- **Sorting sorted by the wrong column.** The EXE passed its 5-column
  index straight to the sorter, which maps the 6-column plugin layout:
  clicking *Severity* sorted alphabetically by message text — with the
  arrow sitting on *Severity*. Rank sorting was unreachable. Indexes are
  mapped now.
- **Double-clicking the header row opened the selected finding** (1.2 s
  freeze plus keystrokes towards the IDE) instead of just toggling the
  sort twice.
- **An external editor with non-ASCII characters in its path was never
  startable.** The quick INI readers went through the Windows profile
  API, which reads the UTF-8 file as ANSI; the full settings loader read
  the same file correctly. Both now use the same BOM-aware path. Also:
  clicking the already-active *DFM findings* choice no longer rewrites
  the INI (which used to plant a bare, undocumented `[Editor]` section
  into pre-existing files), and a read-only `analyser.ini` now reports
  the failed save in the status bar instead of losing the choice
  silently.
- **SARIF export wrote raw control characters** — the same defect fixed
  for the Sonar export in v0.9.12: one finding message quoting e.g. `#0`
  from scanned code made the whole file unreadable for strict JSON
  parsers. Control characters without a short escape now leave as
  `\u00XX`.
- **Crash diagnostics attributed foreign addresses to the own module.**
  `uCrashDiag` checked only the lower image bound; an address in ntdll,
  a BPL or the heap was printed as "module-relative" to the own EXE —
  exactly the misattribution the unit was built to avoid. The upper
  bound (`SizeOfImage` from the own PE header) is checked now.
- **Double-click did nothing for every finding of a project scan.** When
  the scan target is a `.dproj`/`.groupproj`, the path was rebuilt against
  the *file* rather than its directory, producing `…\My.dproj\src\u.pas`
  and a "File not found" for every row.
- **The IDE navigation could type into the wrong window.** After
  `SetForegroundWindow` the return value went unchecked; Windows refuses
  the foreground switch regularly, and the routine then sent
  <kbd>Ctrl</kbd>+<kbd>G</kbd> and digits into whatever the user had in
  front of them. The foreground is now verified before any keystroke.
- **Line numbers were mistyped on non-QWERTY layouts.** `VkKeyScan(c) and
  $FF` discarded the shift-state byte, so on AZERTY the digits of the line
  number arrived as punctuation. Characters are now sent as Unicode,
  independent of the keyboard layout.
- **Failure to open was reported as success.** `ShellExecute`'s result was
  never checked at any of six call sites and it raises no exception, so the
  surrounding `try/except` was inert and the status bar claimed the file
  had been opened either way. The finding path now uses `ShellExecuteEx`
  with the program and its arguments passed separately — the shape our own
  `SCA163 CommandInjection` fix hint recommends — and reports what actually
  happened.
- **Rapid double-clicks stacked up.** The IDE path blocks the main thread
  for 1200 ms and then pumps messages, so queued clicks came back out and
  ran into each other. The handler is now re-entrancy guarded.
- **The Appearance menu was never translated.** Its captions reached the
  `.po` catalogues but not the embedded copy, so a German UI showed them in
  English.

---

## [v0.9.12] - 2026-08-04 - The panel keeps up

A small release: the file-scan panel in the IDE follows the mouse now, one
genuine detector defect found by reviewing our own week, and two guards that
close known traps. One rule may report slightly *more* than before — see
below, that is the fix working.

### Fixed

- **`SCA054 UnusedParameter` silently swallowed findings on single-line
  routines.** The source check added in v0.9.11 scans from the line of the
  `begin` token — but took the *whole* line. When the signature shares that
  line (`procedure TFoo.Bar(Sender: TObject); begin end;`), the parameter's
  own declaration counted as a use and the finding vanished. Well hidden:
  the defect only ever *suppressed*, so neither the self-scan nor the
  corpus anchor could see it, and every fixture had `begin` on its own
  line. The start line is now cut at the `begin` token (whole-word, so an
  identifier like `BeginUpdate` is not a cut point). **Expect `SCA054` to
  rise slightly on existing baselines — those are real findings coming
  back, exclusively on single-line routines.** **Measured: +4 on the
  reference corpus, every one verified in the source — single-line NIF
  handlers in TES5Edit whose parameters genuinely are not read. No other
  rule moved.**

- **The file-scan panel list was sluggish.** The renderer asked the IDE's
  theming service for style objects *per drawn cell* — a COM call, roughly
  300 per frame. Same disease the main grid had already fixed; the panel
  was the outlier. Now a one-slot cache, invalidated on theme change — and
  the theme-change handler order was corrected so the repaint happens
  *after* the cache reset, not before (that one was a review catch on the
  fix itself).

- **`WatchMode` can no longer stack workers.** `SpawnAnalyzer` spawned
  unconditionally; the generation counter only discards *late* results.
  When triggers arrive faster than an analysis finishes, the worker list
  grew — the unit header itself called it "endless loop possible" and made
  the guard a precondition for ever enabling watch by default. Now at most
  one watch worker runs; a trigger that arrives meanwhile re-arms the edit
  debounce timer instead of being dropped. Both debounce handlers clear
  their pending slot *before* spawning — the guard uses that slot as its
  retry seat, and clearing afterwards would have wiped the re-arm, making
  the guard silently ineffective.

- **Selecting a finding no longer writes the clipboard thirty times a
  second.** `GridSelectCell` ran a system-wide clipboard write, an
  `Application.ProcessMessages` and — when a quick-fix provider exists — a
  full source-file read on *every* selection change. The copy is debounced
  (120 ms, the resting row wins), and with it the `ProcessMessages` and its
  re-entrancy dance disappear entirely.

- **`package-release.ps1` hardened twice.** Zips of *other* versions
  survived every run and the documented `gh release create ... *.zip`
  follow-up would have attached them to the next release — the exact
  wrong-artifact class the script was built against; the output directory
  is now swept first. And the tag guard was dead code (PowerShell 5.1
  turns redirected native stderr into terminating errors before the
  `throw`); it now decides on the exit code.

### Changed

- **Mouse and wheel navigation in the file-scan panel follows the finding
  with a 50 ms settle delay.** Before, a click jumped instantly and the
  wheel moved the selection *without the editor following at all*. All
  three input paths now share one debounced navigator: mouse and wheel at
  50 ms, keyboard unchanged at 80 ms. Spinning the wheel fast collapses to
  a single editor jump on the resting row; re-clicking the same row
  re-centres the editor.

- **Self-scan baseline ratcheted** to the current state (0/654/2785,
  `ClassPerFile` 522) — justified fixture suppressions made the numbers
  better; tightening means future regressions surface earlier.

- **Custom-rule docs stop claiming target filters exist.** The `target`
  key is parsed and then ignored; the unit header said the opposite. The
  comments now state the truth (and the example file no longer dates the
  roadmap to "v0.9.0").

---

## [v0.9.11] - 2026-08-03 - Repairs

A fix release. Everything here is either a false positive that was proven on
the reference corpus, a regression that crept in with v0.9.10, or a version
number that had quietly stopped being true. No new rules, no new features.

On the 13,355-file reference corpus the finding count goes **560,964 →
560,073 (−891)**. Exactly two rules move — `SCA028` by −2 and `SCA054` by
−889 — and **nothing is added**: not one new finding, not one new message
shape. The other 139 rules are untouched.

### Fixed — findings that were wrong

- **`SCA028 DfmDeadEvent`: an event bound to `nil` is not a missing
  handler.** `OnCustomDrawItem = nil` says the opposite — the event is
  deliberately cleared. It was collected as a binding anyway and reported as
  a handler that could not be found. Filtered at the source, because four
  detectors share that event list and none of them wants a `nil` binding.
  Corpus reach counted beforehand: exactly one occurrence.

- **`SCA028`: an ancestor resolved from an ambiguous class name proves
  nothing.** `TfrmSplashScreen` inherits from `TfrmBase` — and skia4delphi
  carries `TfrmBase` *twice*, once under `Samples/Demo/VCL` and once under
  `.../FMX`. Only the VCL one declares the handler. The class index kept the
  first hit and dropped the rest silently, so the VCL form was bound against
  the FMX base and the handler merely *appeared* to be missing. The index now
  records which class names live in more than one unit, the binder marks
  bindings reached through such a name, and the rule stays quiet for them: a
  chain can run formally all the way up to a framework root and still be a
  stranger's.

  Not fixed, and documented as a known limit: a property whose name starts
  with `On` need not be an event. `TJvUIBQuery.OnError = etmStayIn` assigns an
  *enum*, not a method. In DFM text the two are indistinguishable — bare
  identifiers — and a spelling heuristic is out, because enum literals
  (`etmStayIn`) and IDE-generated handlers (`btnOkClick`) have exactly the
  same shape.

- **`SCA054 UnusedParameter` claimed absence it could not see.** The body it
  counts against is assembled from the name and type text of AST nodes, which
  is a *lossy* approximation of the source: the index expression on the left
  of an assignment and the arguments behind an `as` cast never appear in it.
  Both reproduced on the built analyser — `SystemPath[Kind] := 'x'` reported
  `Kind`, `(Obj as TOther).M(Index, 1)` reported `Index`. Before claiming a
  parameter is never read, the rule now asks the source, exactly as it has
  done since 2026-07-18 for routines the parser discards. Strings and
  comments are stripped first: a name in a comment is still not a use.

  Measured on the reference corpus: **14,859 → 13,970 findings (−889,
  −6.0 %)**, **zero added**, and apart from `SCA028` not one of the other 141
  rules moved. Eight drops were sampled and read in the source; every one is
  a genuine read in the two predicted shapes — `FList[Index] := Item` and
  `(FParent as TJvVisualId3v2).FTreeView.Width := Value`.

### Fixed — regressions from v0.9.10

- **Scrolling in the IDE plugin had become sluggish.** Three causes, all in
  the per-line paint path:

  *The gutter bracket asks for every line.* `PaintLine` checks
  `ShouldHighlight` first and leaves immediately for unmarked lines;
  `PaintGutter`, added in v0.9.10, calls the lookup directly. Every visible
  line began paying, marked or not.

  *Continuation lines are marks now.* Since findings span whole blocks, a
  `DuplicateBlock` over 21 lines turns one marked line into twenty-one — and
  marked lines run the expensive branch. In a duplicate-heavy file nearly
  every visible line carries the full cost.

  *Every scroll event forced a full repaint.* `EditorScrolled` invalidated all
  lines immediately, on top of the repaint the editor already performs. One
  mouse-wheel notch delivers several scroll events. The call itself is
  necessary — the editor *blits* moved lines, so the per-line callback never
  fires for them — but it is now coalesced through a 90 ms settle timer that
  fires once, when the movement stops.

  Path normalisation is memoised as well: it was three string allocations per
  call, several times per visible line.

- **Every cell of the findings grid was painted twice.** The renderer draws
  background, selection and text itself, for header and cells alike, but
  `DefaultDrawing` was never switched off — so the grid painted each cell in
  full first and the renderer painted over it. Roughly 300 redundant cell
  paints per frame at six columns and fifty rows. The panel grid had it right
  from the start; the main grid was the outlier.

### Fixed — version numbers that had stopped being true

- **The IDE plugin announced itself as v0.9.8** in its window title —
  hardcoded, two releases behind. The installer script carried the same stale
  number.
- **Six places carry the version**, not four: the two constants, the rule
  catalogue's `tool.version`, the two `.dproj` version blocks, the plugin
  title and the installer. They are now listed in the installer script so the
  next bump has them in one place.

### Changed

- **`SCA099 IfElseBegin` moved to the `style` profile.** The analysis
  behind the profile split named *seven* pure-convention rules; v0.9.10
  shipped with six. `IfElseBegin` — asymmetric `begin..end` between the
  `if` and the `else` branch — was left behind for no stated reason. It
  is the same shape as `BeginEndRequired`, which did move: a Code Smell
  at Hint severity about how the source is written, not about what it
  does. On the reference corpus it is **14,982 findings, 2.7 %**, so
  `default` now shows 4.9 % less than before. `style` covers exactly the
  seven; `strict` is unaffected and still means everything.

---

## [v0.9.10] - 2026-08-02 - One finding per block, a quieter default

Changes since **v0.9.9**, tagged the same day. No rule gained or lost a
finding: the reference corpus stays at **560,964** across all **141** rules,
verified rule by rule rather than on the total — a swap between two rules
would leave the sum untouched. Exactly one message shape changed, the
`SCA021` text below.

What moves is *how* findings are reported, not which ones. That is also why
this is a new version rather than a re-publish of v0.9.9: the `SCA021`
message is part of the SARIF fingerprint, so the same version number would
have meant two tools that hash differently.

### Breaking for baselines

- **`SCA021` message now names the real line range** (`Code block (lines
  513-533, 8 matched lines) appears 2x in file`). The old text counted
  normalised lines while the marked region counts source lines, so the two
  could never agree. The SARIF fingerprint hashes the message, so every
  `SCA021` finding gets a new fingerprint and shows up once as *new* in
  existing baselines — re-write the baseline after updating. No other rule
  affected, finding count unchanged.
- **`default` profile no longer includes six pure-convention rules**
  (`PublicMemberWithoutDoc`, `NilComparison`, `BeginEndRequired`,
  `WithStatement`, `ClassPerFile`, `DfmHardcodedCaption`) — together 45.4 %
  of all findings on the reference corpus. They moved to the new `style`
  profile; `strict` still means everything.

### Performance

- **Suppression skips files without a single marker.** Building the
  suppression map ran the comment state machine over every line of every
  file, including the overwhelming majority that contain no
  `// noinspection` at all. A cheap allocation-free scan for the token now
  decides first. Findings are unaffected by construction — a file with no
  marker has nothing to suppress.

  Measured on the reference corpus (13,355 files, quiet machine, warm
  cache): **4m14s / 4m20s** with the fast path against **4m32s** without —
  roughly **−5 %** wall clock. Read that as a direction, not as a figure:
  the two runs with the fast path differ by 5.6s between themselves, and
  only a single run of the previous build is available for comparison, so
  its own spread is unknown. Two things argue the effect is real rather
  than noise: the gap is about 2.7× the observed run-to-run spread, and the
  newer build also writes 222 KB *more* SARIF (the longer `SCA021`
  message), which pushes the other way. Note also that this corpus contains
  no suppression markers at all, so every file takes the fast path — this
  is the best case, not a typical one. Both runs produced byte-identical
  reports.

- **`--parallel` now says when it declined.** Per-file parallel scanning is
  opt-in and falls back to serial whenever the run cannot be made
  deterministic — auto-discovery, custom rules, `--time-detectors`. That
  fallback was *silent*, and it cost a measurement: a corpus run was
  started with `--parallel`, `AutoDiscoverClasses=1` was set in
  `analyser.ini`, the scan went serial, and nothing said so. It only came
  out because the parallel path does not write the per-file lines that
  turned up in the scan log. The reason now goes to stderr and into the
  log. No change to results or to when the fallback happens — only to
  whether you are told. `--parallel` is also documented in both READMEs
  for the first time, including the honest figure: **~3 %** on the
  reference corpus, because the expensive phase (parse + index build) is
  serial and runs *before* the parallel main loop.

### Editor

- **The bracket is drawn in the gutter too**, not only in the code area, so
  a finding's extent stays visible when the marked lines scroll behind
  other decorations. This is the one part of the feature that touches new
  IDE surface: the plugin previously registered no gutter painting at all.

### Fixed

- **A suppression marker inside a finding's range now counts.** A finding
  anchored at line *L* only ever matched markers registered for exactly
  *L*. Once `DuplicateBlock` began covering a line *range*, that was too
  narrow in both directions: a marker the user had placed in the middle of
  the block no longer silenced the finding, and `SCA165 UnusedSuppression`
  then reported that very marker as pointless. Both the match and the
  consumed-check now span the finding's range. Single-line findings run the
  loop exactly once, so the ordinary case stays a single dictionary lookup.

- **The standalone app's search box filtered on every keystroke.** Each
  character triggered a full pass over all findings — the same defect the
  rule-filter combo had, only older and never noticed because it predates
  the large corpora. Now debounced, like the plugin.

- **An empty result could look like a clean scan.** Files matching a test
  fixture pattern (`*Demo.pas`, `*Test*.pas`, …) are filtered out by
  default, so a first-time user analysing a file that happens to be named
  `Demo.pas` got “0 findings” and no hint why. The filter now names the
  files it dropped and says how to keep them
  (`--show-test-fixtures`). Found by walking the download-to-first-scan
  path as a new user, which had never actually been done.

- **The bracket in the gutter grew in the wrong direction.** The cap is
  drawn from its rectangle's left edge rightwards — correct in the code
  area, where the stripe is left-aligned, but the gutter bar is
  right-aligned and two pixels wide. The cap therefore covered exactly the
  two pixels already filled in the same colour and put its remaining seven
  outside the assigned rectangle, so the gutter showed a bare bar and never
  a bracket. The cap now gets its own rectangle drawn leftwards from the
  right edge, and `DrawSpanCap` clamps horizontally as well as vertically —
  the gutter is narrower than the cap as soon as line numbers are turned
  off.

- **The `default` profile was complete again in the fallback path.** When
  `rules/sca-rules.json` cannot be read, the catalogue falls back to a
  second, code-level profile list. That list still granted `default` every
  rule, so a user without the rules file would have silently got the old,
  noisier default — the exact thing the profile change set out to prevent.
  `default` is now built there as *all kinds minus `style`*, so a newly
  added rule cannot fall through.

---

## [v0.9.9] - 2026-08-02 - Fewer false positives, two project-scope rules

Changes since **v0.9.8**. Rule roster grows from 166 to **195 rules**
(`SCA001`–`SCA195`), +29; DFM rules 22 → **23**. Beyond the new detectors, this
cycle was dominated by a measured false-positive campaign: on the
12.8k-file reference corpus the finding count dropped **645,622 → 560,964
(−84,658, −13.1 %)**. The error tier now stands at **2,134** findings plus
one unreadable file.

> An earlier draft of this entry put the error tier at 2,172 and compared it
> against 2,255 for v0.9.8. Both figures were counted by matching `"level"`
> across the whole SARIF — but the `tool.driver.rules` block carries one
> `level` per *rule definition*, and the catalogue holds exactly 37 rules
> whose default severity is Error. 2,135 results + 37 definitions = 2,172.
> The v0.9.8 figure was measured the same inflated way; its corpus baseline
> is no longer on disk, so it cannot be restated on the correct basis and is
> dropped here rather than silently re-anchored. The total finding counts
> were never affected — those were counted per result, not per level.

### Performance

- **`SCA166 UninitVar` was quadratic in file size.** It ran a full-file
  scan per candidate variable; the comment at the call site claimed it ran
  only for emit candidates, which was not true — the deciding branches sit
  below it. Moved into the two emit branches. Share of detector CPU
  **36.9 % → 7.9 %**, 8.43 → 0.73 ms per file, rank 1 → 3; **−86 %**
  attributable to the fix after factoring out machine variance against
  unchanged detectors. Findings byte-identical, all 141 rules unchanged.

### Searchable rule filter

- **The rule filter combo is searchable.** It holds roughly 200 entries —
  every rule as `SCAxxx  KindName`. Typing `sqlinj` finds `SCA003`:
  characters must occur in order but need not be adjacent; word starts and
  CamelCase boundaries rank first. The filter is applied when the list
  closes, not while arrowing through it, so a single keypress no longer
  costs a full pass over all findings. Standalone app and IDE plugin.
- Known behaviour, not a defect: Windows hides the mouse pointer while you
  type in a text field and restores it on the next mouse movement
  (*Pointer Options → Hide pointer while typing*).

### Findings can span more than one line

A `DuplicateBlock` is a **block**; it was reported as a single line, and the
reader had to guess where the duplication ended. Findings now carry a line
range, and the IDE editor marks every line of it.

- **`SCA021 DuplicateBlock`: one finding per duplicated block.** The sliding
  window walks the block line by line, so a K-line duplication used to
  produce K−7 findings stacked on top of each other — the guard that was
  supposed to prevent this keyed on the start line, which is unique per
  window, so it could never fire. One class declaration in the reference
  corpus carried **18 hints on top of each other**. Windows of the *same*
  duplication are now merged into one finding covering the whole block:
  corpus **41,306 → 9,148 (−32,158)**, and no other rule moved.

  "Same duplication" is decided by the *occurrence signature* — the
  distances between the copies — not by line overlap. Two different
  duplications whose first occurrences happen to overlap stay two findings;
  merging them geometrically would have hidden one group's partner site
  entirely and mis-reported the multiplicity (a 10×-duplicated block
  announced as "2x").

- **SARIF `region.endLine`** is written for multi-line findings. Absent
  means single-line, as the format specifies.

- **The IDE editor marks the whole range,** with a bracket: a cap on the
  first line of the block and one on the last. Continuation lines carry the
  stripe so the extent is visible, but they are **not findings**: no badge,
  no hover overlay, no entry in any list. The finding stays anchored at its
  first line, and the findings list still shows one entry.
- **Overlapping duplications draw one bracket, not several.** About a
  quarter of all `SCA021` findings overlap another one; without that rule
  the stripes stack into a column from which no line can be attributed to
  a finding. The suppressed ones keep their anchor and info bar — nothing
  disappears from the report.

#### Migration note

If you silenced one of these cascades with **line-bound**
`// noinspection DuplicateBlock` comments, the markers on the swallowed
lines are no longer consumed and will be reported as
`SCA165 UnusedSuppression`. One marker on the block's first line replaces
them. File-wide `// noinspection-file` markers are unaffected.

> **Fixed in v0.9.10** — a marker anywhere inside a finding's range now
> both silences it and counts as consumed, so this migration step is no
> longer needed. It is left standing here because it is what v0.9.9 does.

### Added

- **Rule pages document what a rule deliberately does *not* report.** The
  rule catalogue gained an optional `exceptions` field (case, mechanism,
  optional snippet); `tools/gen-rules-docs.py` renders it as a
  *“Not reported (by design)”* section on every affected rule page. Without
  it a user cannot tell *“the rule found nothing”* from *“the rule has a
  gate for exactly this case”* — the most common question after a
  false-positive campaign. Deliberate false negatives are documented too,
  so nobody later hunts a bug that is a design decision.

- **`gen-rules-docs.py` validates the catalogue against its own schema**
  when `jsonschema` is installed (`--no-schema-check` opts out). The schema
  had never been executed; the first run found a `shortDescription` of 208
  characters against a documented limit of 200.

- **`SCA194` / `SCA195` — project-membership rules.** Both need a view no
  single-file check has: they compare the set of files on disk and the set
  of units actually reached by `uses` against what the project file lists,
  so they only run in a project or project-group scan.
  - `SCA194 NotIncludedInProject` — a `.pas`/`.dfm` lies in the project
    tree but no `.dproj`/`.groupproj` references it. Typically a leftover
    that is still edited, still greps as a hit, and is never compiled.
  - `SCA195 UsedButNotInProject` — the mirror case, and the more dangerous
    one: the unit *is* pulled in via `uses` and compiles through the search
    path, but is missing from the project file. It builds on the machine
    where the path happens to be set and fails everywhere else. Resolution
    follows `uses` transitively from the `.dpr` root and walks **both**
    branches of an `{$IFDEF}` — a unit used only in the inactive branch is
    still a project member.

- **`SCA185`–`SCA192` — file-encoding & Unicode-safety detector family**
  (`uSourceEncoding.pas`): whole-file, byte-level checks that read the raw
  bytes (the encoding truth the text cache discards after decoding).
  - `SCA185 SourceUtf8NoBom` — UTF-8 without BOM + non-ASCII → the Delphi
    compiler reads it as ANSI (`GetACP`) → runtime mojibake. Confidence is
    set by lexing the file (`TLexer`): non-ASCII in a **string literal or
    code** → `fcMedium` (real mojibake risk, shown by default); non-ASCII
    **only in comments** → `fcLow` (the compiler discards comments; opt-in).
  - `SCA186 SourceInvalidUtf8` — malformed UTF-8 under a UTF-8 BOM
    (overlong / surrogate / out-of-range), via a strict RFC-3629 validator.
  - `SCA187 SourceControlChar` — NUL / disallowed control byte.
  - `SCA188 SourceBidiOverride` — **Trojan Source** (CVE-2021-42574,
    CWE-1007): bidirectional override/isolate control chars that make code
    read differently than it compiles. Fires even in clean UTF-8+BOM.
  - `SCA189 SourceAnsiNonAscii` — 8-bit/ANSI source (no BOM, not valid
    UTF-8) → code-page-dependent, non-portable.
  - `SCA190 SourceUtf16` — UTF-16 source (compiles, tooling friction).
  - `SCA191 SourceUtf32` — UTF-32/UCS-4 source → compiler fatal error
    `F2438`.
  - `SCA192 SourceInvisibleChar` — invisible / zero-width chars
    (U+200B–200D, U+2060, mid-file U+FEFF; CWE-1007).
  - `SCA193 SourceNonAsciiIdentifier` — non-ASCII character in an
    identifier: the homoglyph / confusable vector of Trojan Source
    (CVE-2021-42694, CWE-1007) — e.g. a Cyrillic U+043E that looks like
    Latin `o`. Detected via `TLexer` (identifier/code tokens), only when
    the file has non-ASCII at all (no lexing cost for pure-ASCII files);
    fires even in correctly-encoded UTF-8+BOM. `fcMedium` (a legitimate
    Unicode identifier is possible).
  - Ships with 32 unit tests (`uTestSourceEncoding.pas`) and German help
    texts (`de.po`). Scope: `.pas/.dpr/.dpk/.inc`.
- **IDE plugin — baseline filter ("show only new findings")**: point the
  editor at a baseline JSON and the grid + editor markers hide the legacy
  backlog, showing only findings new since the baseline. Uses the shared
  `TBaseline` fingerprint, so the file is interchangeable with the CLI
  `--write-baseline` and the HTML-export baseline. New dock-menu action
  *"Write baseline from current scan"* and a *Baseline* section in
  Tools ▸ Options. Non-destructive (the full finding set + export are
  unaffected); fail-open (a missing/broken baseline hides nothing).

- **SCA184 `DfmComponentUnused`** — new DFM detector: flags a component
  declared in a `.dfm` that is never referenced — not in the form's own
  code, not from another unit via the global form variable
  (`Form1.Comp`, resolved through the repo-wide symbol index), and not by
  another component inside the DFM (`DataSource=`, `Action=`, …). Likely
  dead after refactoring. Ships at `fcLow` (opt-in via
  `--min-confidence low`); emits nothing without the cross-unit symbol
  index. Persistent `TField`s, embedded frames and `FindComponent`-by-name
  units are deliberately skipped in v1.
- **CLI stdout/stderr redirect support** — `sca.exe … > log.txt` and
  pipes now land in the redirect target (previously bound to `CONOUT$`,
  which ignored redirects). Works even without a parent console (CI
  runners / mintty, where output was previously lost). The redirect path
  gets a 64 KB output buffer.

### Changed

- **False-positive campaign — 84,658 fewer findings on the reference
  corpus (−13.1 %), no true positive lost.** Seven increments, each built on
  its own branch, measured in a single corpus run against the previous
  baseline, and released only after sampling the dropped findings. Every
  increment held the same anchors: **zero added findings**, no rule outside
  the increment moved, and the error tier only moved where intended.

  | Increment | Rules | Effect |
  |---|---|---|
  | Ownership transfer via `out` parameters | `SCA001` | −493 |
  | Hint-tier gates | `SCA155`, `SCA073`, `SCA147`, `SCA080` | −17,577 |
  | Declaration & reference visibility | `SCA119`, `SCA132`, `SCA020`, `SCA053`, `SCA164` | −10,531 |
  | Duplicate reporting & interface contracts | `SCA106`, `SCA070`, `SCA054`, `SCA001` | −20,455 |
  | Parser: attributes in parameter position | `SCA054`, `SCA013` | −41 |
  | Declaration boilerplate | `SCA021` | −3,403 |
  | One finding per duplicated block | `SCA021` | −32,158 |

  The recurring theme is that a rule must not fire where the language
  *forces* the repetition or where the call simply is not visible by name:
  message handlers and interface implementations are dispatched without
  ever naming the method, `Exit` inside a loop is an early return rather
  than a no-op, `Break` is never a no-op, published-property lists and
  parameter lists cannot be extracted into a method, and a declaration plus
  its implementation is one identifier, not two findings.

- **`SCA080 RedundantJump` no longer scans `Break`.** Unlike `Continue`,
  `Break` at the end of a loop body suppresses the remaining iterations —
  following the old hint turned search loops into full scans and
  `while True` loops into infinite ones. `Break` is only redundant in
  `repeat … Break; until True`, which does not occur anywhere in the
  reference corpus.

- **`SCA106 MethodName` reports once per method.** The declaration and its
  implementation are one identifier and one rename; they were reported
  twice. Findings for equally-named methods in *different* classes are
  unaffected.

- **`SCA020 EmptyMethod` accepts an intent comment.** The rule's own advice
  is to make the intent explicit by assert, exception *or comment* — a body
  that carries one has already followed it. Compiler directives and
  commented-out code do not count.

- **Performance** — full-profile corpus scan ~263 s → **~230 s** (12.8k
  files) via a per-scan strip cache (~17 detectors share one strip
  result), a single-pass token pre-filter (was ~82 full-text scans per
  file), stat-per-scan-generation in the file-text cache, and
  loop-invariant hoists in the heaviest detectors (`uCanBeClassMethod`
  O(n²)→set lookup, `uUninitVar`, `uVisibilityCheck`,
  `uSymbolReferenceIndex`, `uUseAfterFree`). The **SARIF export now
  streams** per finding instead of building the whole JSON DOM in memory.
  IDE-plugin hot paths trimmed (scroll-invalidate, search filter, sort).
- **False-positive reduction (real-world corpus, bugs-only profile)** —
  `SCA003` (SQL injection), `SCA008` (nil-deref), `SCA001` (leak),
  `SCA004` (hard-coded secret) hardened: **−29 % false positives** on the
  reference corpus with **all 37 verified true-positives preserved**.
  Includes an ORM / SQL-builder gate (mORMot `:(%):` inline-binding,
  quoting-helper calls, ORM meta-paths).
- **SCA166 `UninitVar`** — a method call on a record-typed local
  (`match.Prepare(…)`; `Self` is passed as `var`) now counts as
  initialisation, fixing a systematic false positive on mORMot
  record-with-methods. Records are distinguished from classes via the AST,
  so a genuine "method on an uninitialised class instance" bug still flags.

### Fixed

- **Regex cache grew without bound in the IDE plugin.** The per-thread
  cache key assumed pool threads are reused — true for the CLI, but the
  IDE's bulk-scan worker starts fresh threads per scan whose ids never
  return, while their compiled regex instances stayed. Now capped.

- **Size guard for an external `.po` came too late.** The file was fully
  loaded into memory and only then compared against the limit; the guard
  existed but never took effect. The file size now decides before a single
  byte is copied.

- **Embedded translation was never selected for case-differing language
  codes.** The generated dispatcher compared case-sensitively while the
  caller normalises, so a `PT.po` would have been silently ignored —
  falling back to English without any error.

- **`i18n_extract.py` harvested constants from expressions.** Any
  `NAME = <literal>` counted, including mid-expression comparisons, so
  `Found := Ext = '.pas';` produced a “constant” named `Ext`. A real
  declaration opens its line; a comparison does not.

- **Attributes in parameter position produced phantom parameters.** For
  `procedure Post(const [MVCFromBody] P: TPerson)` the parser emitted a
  second `nkParam` named after the attribute. Sixteen rules read `nkParam`;
  the visible effect was `SCA054` reporting the attribute name as an unused
  parameter, and `SCA013` both over- and under-counting parameters.

- **Self-scan is free of error-tier findings.** All thirteen were either
  test fixtures that carry the anti-pattern on purpose or false positives
  of the tool's own rules; both are now suppressed with a stated reason.

- **Mojibake in own German user-facing strings** (surfaced by the new
  `SCA185`): two engine units were saved as UTF-8 **without** a BOM and held
  non-ASCII string literals, so the compiler read them as ANSI → garbled
  output. Added a UTF-8 BOM to fix the rendered text:
  `uSQLInjectionScore.pas` (the "Rückgabewert der Funktion…" fix suggestion)
  and `uStaticAnalyzer2.pas` (the "Datei zu groß … Analyse übersprungen"
  file-too-large message). Also BOM-stamped 10 test fixtures that carried
  non-ASCII test data without a BOM.
- **UnusedSuppression** — stale `// noinspection` markers in
  finding-free files are now reported; the finding points at the `.pas`
  host line for DFM findings; a file-wide + per-line marker covering the
  same finding no longer mis-reports the per-line marker. An unreadable
  marker-host file now emits a diagnostic finding instead of silently
  disabling all suppressions for that file.
- **Parser** — a `type` / `const` / `var` section between top-level
  routine implementations no longer truncates the rest of the file's AST;
  `{$IFDEF}`-nested method bodies (Synapse `blcksock`-style) no longer
  absorb the following methods.
- **Build hygiene** — Engine source search-paths removed from the package
  consumers (`SCA.SharedUI` / IDE plugin), main `.res` files untracked
  (regenerated per build), sample fixtures dropped from the shipped
  standalone EXE; Delphi 11 compilation restored (`uCompatSet` shim).

## [v0.9.8] - 2026-06-10 - Phase 1-4 + Hardening v3 + v4 + FP-Reduction Sprint (since v0.9.7)

### 2026-06-09 — FP-Reduction + Diagnostics Pass

**Detector False-Positive reduction** on self-scan (67 → 12 FPs, −82%):
- **SCA017 DebugOutput** — String-literal contents (`'WriteLn(...)'` in UI-hint
  templates) no longer flagged as real debug calls. New `IsInsideStringLiteral`
  helper counts bare apostrophes before the match position.
- **SCA070 CommentedOutCode** — Inline-doc comments after code and doc-block
  starts (look-ahead on next line) skipped. Reduced from 45 to 9 FPs (−80%).
- **SCA019 TodoComment** — Detector-source mentions like `'TODO'` in quotes,
  `TODO / FIXME / HACK / XXX` slash-lists and `(TODO)` in parens skipped.
  Reduced from 13 to 3 FPs (−77%); remaining 3 are real backlog markers.
- **SCA005 FormatMismatch** — empty-resolved const identifiers
  (`Format(IDENT, [arg])` where IDENT resolves to empty) no longer reported
  as `0 placeholders, 1 arguments`.

**Bug fixes:**
- **FieldLeak detector** — `FreeAndNil(Self.Field)` with `Self.`-qualifier
  was not recognised as freeing, producing false leak reports in code that
  consistently uses Self-qualified field access.
- **TEMP DIAG audit-block** in `uUseAfterFree.pas` (73-line CFG-dump that
  wrote `sca-cfg-debug.log`) removed — leftover from hardening sprint.

**Diagnostics:**
- **scan.log Phase-Tracking** — outer handler in `ParseLeaks` now records
  the last successful phase + current file before any uncaught exception
  is re-raised. Replaces "Analyseabbruch: ..." mystery findings with a clear
  trail (`=== ABBRUCH: EXClass: msg / letzte Phase: X / aktuelles File: Y`).
- **scan.log skip-log** — files/directories skipped by ignore-list,
  default-exclude (`__history`/`Win32`) or symlink detection now appear in
  `StaticCodeAnalyser_scan.log` with a clear reason. Previously a black box.

**Configuration:**
- `[Detectors] MaxLineLength=N` (default 120) for `uTooLongLine`.
- `[Detectors] MaxCaseBranches=N` (default 10) for `uCaseStatementSize`.

### 2026-06-08 — DFM Resource-Wrapper Support + Stack-Hardening v3/v4

**Critical:**
- **DFM Resource-Wrapper format `$FF $0A $00`** is now supported. GExperts
  and JVCL ship binary DFMs in the `$FF $0A $00 [ResName] [pad] TPF0 ...`
  wrapper layout — previously these were silently misinterpreted as text
  and produced 0 DFM-findings. GExperts: 0 → 1.084 DFM-findings;
  JVCL DFM-findings doubled on real-world scans.
- **AST `Destroy` reentrancy double-free** (Hardening v4 follow-up): the
  iterative `TAstNode.Destroy` collected descendants into `AllDesc` and
  freed them, but each `Cur.Free` re-entered the same destructor and
  re-freed nodes via its own DFS. Manifested as `EInvalidPointer` in
  `gAstFileCache.Evict` after the first file in a scan.

**Performance:**
- **`uFixHint` Memoize-Cache** keyed by `(Kind, Severity)` — the IDE plugin's
  `HighlightAllFindingsInFile` called `FixHint()` per finding, allocating
  ~3 KB of UI-hint strings each. On a 165k-finding scan that crossed the
  Win32 user-space limit and produced `EOutOfMemory`. Cache has ≤166 unique
  slots; downstream `Entries[]`-arrays share ref-counted strings.

**Detector UI Hints:**
- Added `fkUninitVar` and `fkUnusedSuppression` to `uFixHint` (Before/After
  code snippets). 165/165 kinds now have UI-hint coverage.



13 commits since v0.9.7 (released 2026-06-01). Phase 1 of
`Konzept_ScannerQualitaet.md` is complete
(6/6 quick-wins); Phase 4 has begun with the A.3-Minimal cross-unit
visibility check. A subsequent multi-persona review hardened the code
on Security, Performance, and API dimensions.

Full release notes: [docs/releases/v0.9.8.md](docs/releases/v0.9.8.md)
([deutsch](docs/releases/v0.9.8_de.md)).

### Added

- **`--time-detectors` CLI flag** — emits a Markdown table with per-detector
  cumulative wall-time and call count after a scan. Drives data-based
  optimisation choices.
- **Test-fixture auto-detection** (`uDetectorUtils.IsTestFixturePath`) —
  filters findings from `uTest*.pas` / `*Sample.pas` / `*Demo.pas`,
  test/samples/demos/resources directories and known fixture files. Auto-on
  for `default` and `selftest-quiet` profiles, off for `strict`. Manual
  overrides via `--hide-test-fixtures` / `--show-test-fixtures`.
- **SCA165 `UnusedSuppression`** — emits a hint when a `// noinspection X`
  marker did not suppress any finding (detector improved → marker obsolete).
- **SCA166 `UninitVar` (MVP)** — local variable read before being
  assigned. Conservative single-method-scope detector
  ([`uUninitVar.pas`](SCA.Engine/sources/Detectors/uUninitVar.pas))
  with three-class call model (READ_ALLOWLIST: `WriteLn`/`Length`/…,
  WRITE_ALLOWLIST: `ReadLn`/`FillChar`/…, UNKNOWN-calls: pessimistic-
  write). Method-boundary scan + `_`-prefix + managed-type skip + hard
  caps against pathological methods. Full path-sensitivity (if-else
  sibling-write, CFG, symbol table) deferred to Phase 2-4 per
  `Konzept_SCA166_UninitVar.md`.
  Closes the long-standing DETECTORS.md slot #16 (UninitVar) with a
  conservative MVP; slot stays `🟡 partial` until full flow analysis.
- **Golden-corpus regression tests** in `tests/golden-corpus/fp-reproducers/`
  — 5 historical FP reproducer `.pas` files (one per Round-1..13 fix) plus
  `expected.json` and `tools/check-golden-corpus.ps1` PowerShell runner.
- **SARIF `partialFingerprints.contextHash/v1`** — SHA256 over a
  whitespace-normalised ±3-line snippet around the finding. Stable against
  re-indent, line drift and method renames (when method header lies outside
  the radius). Survives baseline diffs that the legacy fingerprint would
  miss.
- **Baseline matches via `contextHash` OR legacy fingerprint** — old
  baselines remain valid; new ones survive small refactors.
- **`KindDefaultConfidence` in `uSCAConsts`** — ~35 heuristic /
  metric-based / DFM-schema kinds tagged as `fcMedium`. `TLeakFinding.SetKind`
  applies the default automatically. `--min-confidence high` now blends
  out heuristic findings without losing structural-bug coverage.
  Audit table: the live map is `KindDefaultConfidence` in
  [`SCA.Engine/sources/Common/uSCAConsts.pas`](SCA.Engine/sources/Common/uSCAConsts.pas).
- **`TLeakFinding.SetKind(K, AConfidence)`** overload — explicit
  Confidence-passing instead of the order-fragile post-`SetKind` overwrite.
  `uCommandInjection` migrated.
- **A.3-Minimal: `gSymbolRefIndex` reactivated** for `fkUnusedPublicMember`
  (SCA052) — cross-unit caller lookup, no more dead-public-API false
  positives for symbols actually called via `obj.Method(args)`. Audit shows
  44% of known cross-unit methods now correctly recognised; remaining 56%
  documented as A.3+ follow-up (nkRef + class-function-call index limits).

### Changed

- **`gFileTextCache` lives through the post-scan phase** — Suppression,
  ContextHash and SARIF/baseline output reuse the warm cache instead of
  re-reading every file. Eliminates ~191k redundant `LoadFromFile` +
  UTF-8 validations per real-world scan.
- **`TFileTextCache` is now mtime-aware** — stale cache entries are
  invalidated on next `GetLines` if the file's `FileAge` no longer matches.
- **`uSuppression.BuildMap` / `BuildMarkers` use `AcquireLines`** — second
  call for the same file is a cache hit instead of a duplicate read.
- **`uSuppression.ApplyToFindings` split** into three methods
  (`ApplyToFindings` orchestrator + `RemoveSuppressedFindings` +
  `EmitUnusedSuppressionFindings`).
- **`uVisibilityCheck`** caches `AllUnitMethods` (`FindAll(nkMethod)`)
  and memoises `DescendantsOf(ClassLow)` once per `AnalyzeUnit` — previously
  re-walked the tree per public member, costing up to `O(members × methods)`.
- **`uFindingFingerprint.Normalize`** extracted inner whitespace-collapse
  into `CollapseWhitespace(Line, Sb)` and reuses a single TStringBuilder
  per call instead of allocating per snippet line.
- **`TryLoadLinesWithFallback` in `uFileTextCache`** — single source of
  truth for the 3-step encoding fallback (default → UTF-8 → Unicode).
  Removed duplicate in `uSuppression`.

### Security

- **`// noinspection All` excludes security-critical kinds**
  (`fkHardcodedSecret`, `fkSQLInjection`, `fkCommandInjection`,
  `fkDfmHardcodedDbCreds`, `fkDfmSqlFromUserInput`,
  `fkInsecureCryptoAlgorithm`, `fkUnusedSuppression`). These must be
  named explicitly. Prevents a single `All` marker from hiding a backdoor.
- **`ParseMarkerLine` routes through `TDetectorUtils.ScanCodeLine`** —
  string-/block-comment-context-aware. A marker inside a string literal
  (`Log('// noinspection All // ' + Payload);`) is no longer treated as
  active. Scan state is carried per file across lines.
- **`IsTestFixturePath` repo-root-anchored** — optional `BaseDir` parameter
  matches path components only inside the scan root. Stops external paths
  like `D:\projects\company-tests\src\auth.pas` from being silently filtered.
- **Baseline JSON hardened** with `MAX_BASELINE_ENTRIES = 1_000_000`
  and `MAX_FINGERPRINT_LEN = 256`. Mitigates OOM attacks via tampered
  baseline files. Warning to `ErrOutput` on truncation.

### Fixed

- **`gDetectorTimings` moved to INTERFACE section** of `uStaticAnalyzer2`
  — was unit-private so `uConsoleRunner` could not see it; `--time-detectors`
  built but never wrote the report.
- **Latent memory leak in `gAstFileCache` + `gFileTextCache`** on repeated
  scans (IDE plugin re-runs) — caches are now freed before re-create.
- **`uVisibilityCheck` `OwnUnit` path mismatch** — `ExtractFileName`
  compared "name.pas" against full-path entries in `gSymbolRefIndex`, so
  self-references were always counted as external. Now passes full path.
- **`Baseline.Apply` skips `ContextHash` computation** when the loaded
  baseline contains no `contextHash` entries (legacy file). Saves
  ~191k SHA256 + file-read operations on legacy baselines.

### Documentation

- New: `Konzept_ScannerQualitaet.md` —
  4-axis quality roadmap (Precision / Recall / Tooling / Architecture)
  with 4 prioritised phases.
- New: `docs/ConfidenceAudit.md` (internal, not shipped) — per-kind
  default-confidence table with justifications. The values themselves
  live in `KindDefaultConfidence` in
  [`SCA.Engine/sources/Common/uSCAConsts.pas`](SCA.Engine/sources/Common/uSCAConsts.pas).
- New: [`tests/golden-corpus/README.md`](tests/golden-corpus/README.md) —
  FP-regression-test workflow + how to add new reproducers.
- Updated: A.3 entry in `Konzept_ScannerQualitaet.md` marks the minimal
  step done and documents the 3 index limitations (nkRef, class-function-
  call, bare-call) as A.3+ follow-up.

---

## [v0.9.7] - 2026-06-01 - Regex cache round 11

### Changed

- **Module-level regex cache extended to seven more detectors** (round 11 of
  the performance work). Patterns were recompiled per file; they are now
  compiled once per process.

### Fixed

- **`uFloatEquality` failed to compile after the round-11 change** — the
  inserted `var` broke an open `const` block (E2029/E2003).
- **Four missing finding-kind filters** added, closing the gap found by the
  filter audit.

---

## [v0.9.6] - 2026-05-31 - Self-test FP reduction + `selftest-quiet`

The tool was pointed at its own source and the results were triaged in
seven rounds. This release is almost entirely about not reporting things
that are not defects.

### Added

- **`selftest-quiet` profile and profile negation syntax.** A profile entry
  may now start with `!` to remove a kind from an inherited set, which is
  what makes a "everything except the eleven style rules" profile
  expressible at all.

### Fixed

- `SCA001 MemoryLeak` recognises the acquire/release pool pattern (~60).
- `SCA078` accepts field, indexed and dereferenced `Result` assignments; a
  plain `Result :=` was the only form understood before.
- `uExceptionTooGeneral` skips a legitimate top-level handler (~40).
- `uMethodName` skips DFM event handlers — the name is dictated by the form
  designer, not the developer (~8).
- `uTypeName` skips exception classes, whose `E`-prefix is the convention
  the rule was flagging (~4).
- `uLockWithoutTryFinally` no longer treats method headers and cache calls
  as lock acquisitions.
- `uUnusedLocal` handles nested procedures; `FreeWithoutNil` handles locals.

### Changed

- Regex patterns moved to a module-level cache instead of being recompiled
  for every file.

---

## [v0.9.5] - 2026-05-31 - `SCA162`–`SCA164`, confidence model, branding

Version **0.9.4 was skipped** — there is no such tag or release; the
version went straight from 0.9.3 to 0.9.5.

### Added

- **`SCA162 InsecureCryptoAlgorithm`**, **`SCA163 CommandInjection`**,
  **`SCA164 UnusedRoutine`**.
- **Finding confidence model** plus a central comment/string scanner, so
  detectors stop re-implementing "is this position inside a literal".
- **IDE integration** — Tools-menu entry via the canonical `INTAServices`
  pattern, and a menu command to clear all hover annotations.
- **Standalone UI aligned with the IDE plugin** (hamburger menu, Segoe UI,
  theming).
- **Application branding** — icon and image resources, including a
  float-mode icon for the dockable form.

### Changed

- **Lazy per-node `FindAll` cache** — removes roughly 140 redundant tree
  walks per file.
- **Detector post-filter O(n²) → O(n)**, and the grid stays usable at
  150k findings.
- **`.gitattributes` enforces CRLF for Delphi sources.** Mixed line endings
  had been produced by tooling that wrote files in text mode.

### Fixed

- Several detectors did not walk `nkAssign.TypeRef` and therefore missed
  everything on the right-hand side of an assignment
  (`CharToCharPointerCast`, `DateFormatSettings`, `IfThenShortCircuit`).
- Parser: `#$hh` hex character literals; the `while` condition is retained
  in `TypeRef`.
- SQL detector merges adjacent Pascal string literals before checking for
  `WHERE`, and no longer trips over English messages.
- 195 missing German translations backfilled, with a CI lock against
  regression.

---

## [0.9.3] - 2026-05-27

Polish release. No new detectors (count stays at 161). Focus on
IDE-plugin theme reliability in docked-mode, file encoding correctness,
and annotation-overlay usability.

Full release notes: [docs/releases/v0.9.3.md](docs/releases/v0.9.3.md)
([deutsch](docs/releases/v0.9.3_de.md)).

### Added

- IDE-plugin splash-screen entry + About-Box registration via standard
  ToolsAPI splash/about services.
- Visible 1 px per-tile border in the Sonar stats row, theme-aware via
  `ActiveStyleServices.GetSystemColor(clBtnShadow)`.
- `Konzept_DockedThemeRefresh.md` documenting the docked-mode theme
  diagnostic trail and the combined fix.
- `Konzept_ProjektAufteilung.md` outlining the planned project split
  (Engine / SharedUI / Standalone+CLI / IDE-Plugin / Tests).
- Regression test `StringEqualityWithFloatVarNameElsewhere_NotReported`
  for the FloatEquality string-compare false-positive.

### Changed

- **IDE-plugin theme apply pipeline** rewritten as a per-Descendant
  5-step walker (`ApplyTheme` → preserve `StyleElements - [seClient]`
  → resolve `Color`/`Font.Color` to concrete RGB → bind `StyleName` to
  the IDE style → `Invalidate` / grid `Repaint`). Fixes docked-mode
  theme refresh on tiles, toolbar panels, help-panel caption, memos.
- **`uIDETheme.TIDEThemeImpl.ApplyRecursive`** split into four named
  helpers: `ApplyStyleHookPreserveSeClient`, `ResolveDescendantColors`,
  `BindToIdeStyle`, `TriggerRepaint`.
- **`uFileTextCache.LoadFileSmart`** does three-stage encoding
  detection (BOM-sniff → strict-UTF-8 validation → Windows-1252
  fallback). Replaces the lenient `LoadFromFile(file, TEncoding.UTF8)`
  pattern that silently substituted invalid bytes.
- **Multi-finding annotation overlay** keeps each finding's
  description in an indented bullet list (was title-only summary).
  Fix-hint still suppressed for multi-mark.
- **`IDE_SEPARATOR`** color changed from `cl3DDkShadow` to
  `clBtnShadow` — visible in Dark themes (the old value collapsed
  onto `clBtnFace`).
- **`STATS_PANEL_HEIGHT`** 51 → 53 (Sonar stats row 2 px taller).
- **`FTileScore`** caption shortened from "Code Quality" to "Quality"
  (tile label + tooltip title; status-bar score line keeps the long
  form).
- **IDE-plugin toolbar** reduced from 4 rows to 3 (Path /
  Filter+Search / Stats); less-used actions moved into a hamburger
  menu.
- **`EngineSCA/`** folder renamed to `SCA.Engine/`.

### Fixed

- **Docked-mode IDE-theme refresh** affected only the grid; tiles,
  toolbar, help-panel caption and memos stayed in the previous theme.
- **`uFileTextCache`** silently produced mojibake on ANSI files with
  German umlauts in the unit header (`TEncoding.UTF8` decoded invalid
  bytes to U+FFFD instead of falling back to Windows-1252).
- **FloatEquality detector** reported `aValue = ''` (string compare)
  as a float-equality bug when another function in the same file had
  `aValue: Double` as a parameter. Stripped string content now uses
  `~` as marker so the regex can't bridge across an empty literal.
- **Theme-switch second-pass bug** — concrete RGB values were written
  back after first apply, so the next theme switch had no
  `clSystemColor` bit to resolve. Per-control original-color cache
  (`FOrigColors`) preserves the original identifier.

### Performance

- **~80× faster IDE theme switch** via cold/warm Apply split
  (per-Descendant `ApplyTheme` only on first apply; subsequent switches
  reuse registered style hooks). Full switch dropped from ~2 s of
  broadcast repaints to under ~25 ms.

---

## [0.9.2] - 2026-05-22

mORMot-cluster + Sonar-50 expansion + standalone progress +
i18n completeness. Detector count grows from 59 to **161 kinds**
(across ~130 detector classes — `uVisibilityCheck` emits 4 kinds,
`uDfmAnalysisRunner` emits 22).

Full release notes: [docs/releases/v0.9.2.md](docs/releases/v0.9.2.md)
([deutsch](docs/releases/v0.9.2_de.md)).

### Added

- **9 mORMot-cluster detectors** (SCA153-161): UnpairedLock,
  MoveSizeOfPointer, WithMultipleTargets, GetMemWithoutFreeMem,
  SetLengthAppendInLoop, PointerArithmeticOnString, EmptyOnHandler,
  StringFromPointer, PointerSubtraction.
- **SCA138-152 Sonar-50 expansion** filling Maintainability +
  Code-Smell slots: GodClass, FreeWithoutNil, MultipleExit,
  LargeClass, UnsortedUses, MissingUnitHeader, FloatEquality,
  ExceptInDestructor, BooleanParam, UnusedPrivateMethod,
  CanBeClassMethod, MissingOverride, BoolAlwaysTrue, ConstantReturn,
  HardcodedString.
- **Standalone GUI**: progress bar, Cancel button, MAX_SCAN_FILES
  scan-runaway protection (was IDE-only).
- **IDE-plugin keyboard shortcuts** are user-configurable (cnpack-
  style: press key combo, store in INI). Master toggle to disable all
  shortcuts. Settings dialog scrollable.

### Changed

- **Translation completeness: 161 / 161** finding-hint descriptions
  covered in both DE translation stores (GDeMap + i18n/de.po), all 82
  combo-labels translated.

---

## [0.9.1] - 2026-05-16

SonarQube-Integration release. Production-ready external-issues push
to SonarQube / SonarCloud, plus a major rule-catalog expansion and a
severity single-source refactor. Detector count grows from 41 to **59**
(21 Pascal + 20 DFM + 18 newer Pascal / visibility / SQL / format
detectors).

Full release notes: [docs/releases/v0.9.1.md](docs/releases/v0.9.1.md)
([deutsch](docs/releases/v0.9.1_de.md)).

### Added

#### SonarQube integration (Phase 0 + A + B + C + D per `todo-sonar.md`)

- **`uSonarConfig`** — 4-source config resolver (CLI > Env >
  `sonar-project.properties` > User-INI), DPAPI-encrypted token storage
  on Windows (plaintext+Base64 fallback on non-Windows for CI), each
  field tracks its source for diagnostics.
- **Health-check** — `--sonar-test` runs DNS → `/api/system/status` →
  token validation → project access in stages, renders an ASCII
  checklist. 403 disambiguation via `/api/components/show` distinguishes
  "project not found" from "no Browse permission".
- **Generic Issue Format export** — new unit `uExportSonarGeneric`,
  CLI flag `--sonar-export <file>`. Emits MQR fields
  (`cleanCodeAttribute` + `impacts`) per rule from the catalog; falls
  back to legacy `type` when the catalog isn't loaded so Sonar always
  accepts the JSON.
- **Project-template** — `--sonar-init` writes a `sonar-project.properties`
  template into the project root (or `.sample` if one exists).
- **IDE plugin Tools > Options > "Sonar Integration"** page
  (`uIDESonarOptions`) —
  Host / Project / Token / Branch / Insecure-TLS toggle, "Test
  Connection" button runs the same multi-stage check as the CLI,
  "Detect from project" reads `sonar-project.properties` of the active
  IDE project, token storage via DPAPI.
- **Send-to-Sonar context menus** in the findings list — bulk export
  (all findings, mirrors `--sonar-export`) plus per-issue export to
  `<repo>\.sonar\external\<severity>-<file>-L<line>-<hash>.json` for
  `sonar.externalIssuesReportPaths` pickup.
- **Pull-mode engine** `uSonarPull` — `GET /api/issues/search`, 5-min
  LRU cache, dedup-matcher for SCA-kind ↔ Sonar-rule name overlap.
  (UI binding into the findings grid deferred to a later release.)
- **PowerShell push helpers** under
  `StaticCodeAnalyserForm/scripts/`:
  `sonar-scan.ps1` (analysis + JSON), `sonar-upload.ps1` (DPAPI-decrypt
  + scanner) with `-DryRun` and `-DisableDelphi` switches for the
  SonarDelphi/communitydelphi sensor-crash case.

#### Rule-Catalog: 22 → 59 rules

- 37 new rule entries documented in [rules/sca-rules.json](rules/sca-rules.json)
  with full metadata (Name, ShortDescription, FullDescription, examples,
  tags, CWE, OWASP, configKey, detectorUnit). All 20 DFM detectors plus
  18 newer Pascal/visibility/SQL/format detectors: `ConcatToFormat`,
  `WithStatement`, `ReversedForRange`, `SelfAssignment`,
  `VirtualCallInCtor`, `LengthUnderflow`, `CanBePrivate`,
  `CanBeProtected`, `UnusedPublicMember`, `UnusedLocalVar`,
  `UnusedParameter`, `TautologicalBoolExpr`, `DfmMasterDetailUnlinked`,
  `DfmDataModuleSplitHint`, `SqlDangerousStatement`, `FormatLocaleHint`,
  `CustomRule`.
- **MQR mapping** per rule — `cleanCodeAttribute` (14-value taxonomy)
  + `impacts` (`softwareQuality` × `severity`) populated for all 59
  rules. Schema [rules/sca-rules.schema.json](rules/sca-rules.schema.json)
  extended; catalog version bumped 1.1 → 1.3.
- **Regenerated [docs/rules.md](docs/rules.md)** with the full 59-rule
  table and per-rule sections.

#### Detector quality

- `--sonar-export` plus `--sonar-test` plus `--sonar-init` plus seven
  per-flag overrides (`--sonar-host`, `--sonar-token`,
  `--sonar-project`, `--sonar-branch`, `--sonar-insecure`,
  `--sonar-config`).
- New drift tests `JsonSeverityMatchesKindMeta`,
  `EveryFindingKindHasRichMetadata`, `EveryFindingKindHasMqrMapping`
  in `uTestRuleCatalog` plus the full `uTestSonarConfig` and
  `uTestExportSonarGeneric` test fixtures.

### Changed

- **Severity is now single-source via `TLeakFinding.SetKind(K)`**
  ([uMethodd12](SCA.Engine/sources/Common/uMethodd12.pas)) —
  the new method sets Kind + pulls Severity from `KIND_META`. 58
  detector emit sites refactored from the two-line
  `F.Severity := lsXxx; F.Kind := fkXxx;` pattern; three detectors
  with context-dependent severity (`uLeakDetector2`, `uDivByZero`,
  `uCustomRuleDetector`) keep their manual assignment.
  `TFindingKindMeta.DefaultSeverity` is the new SOT in `KIND_META`.
- **Catalog lookup** ([uRuleCatalog.FindJsonFile](SCA.Engine/sources/Common/uRuleCatalog.pas))
  walks up to **8 directory levels** from the EXE/BPL dir (was 3) —
  fixes catalog-not-found from deep test runners and arbitrary scan
  working directories.
- **INI handling** — `TIniFile` → `TMemIniFile` in `uSonarConfig` and
  `uIDESonarOptions` so UTF-8-BOM files (Notepad default) parse
  correctly. `StoreToken` calls `Ini.UpdateFile` to persist.

### Fixed

- **Severity-drift** — `fkNilDeref` was emitting `lsError`, catalog
  said Warning → now Warning. `fkUnusedUses` was emitting `lsWarning`,
  catalog said Hint → now Hint. No existing test asserted the wrong
  values; SARIF export was already using the catalog values.
- **IDE plugin theme adoption** — Tools>Options frames now call
  `IOTAIDEThemingServices.ApplyTheme` in `FrameCreated` so they
  respect the active IDE theme (was falling back to VCL-default white).
  Shared one-shot helper `ApplyIDETheme` in
  `uIDEThemeIntegration`.
- **IDE plugin Options page i18n** — `GetArea` returns empty string
  (was `'Third Party'`) so the page lands under the localized
  "Fremdhersteller" / "Third Party" node instead of creating a second
  English-named root.
- **Options-page layout** — Frame total height fits the 520-px IDE
  pane (Connectivity-Memo no longer clipped at the bottom), labels
  use `AutoSize=False` to stay DPI-stable, DPAPI help label uses 8pt
  in a non-clipped 40-px box, memo background `clWindow` not `clBtnFace`.
- **Build** — `.dpr` contains-list updated with the new Sonar units
  (Standalone EXE refused to compile without it), `.dfm` resource
  added for `TSonarOptionsFrame` (VCL streaming needs it even for
  programmatically built frames), operator-precedence fix in
  `Pos(...)>0`-or-chains.
- **Health-check** — DNS-only stage no longer hangs, 403 case shows
  whether the project is missing or the token lacks Browse.

### Docs

- New: [sonarHowto.md](sonarHowto.md) + [sonarHowto_de.md](sonarHowto_de.md)
  (standalone-only walkthrough), `docs/sonar-setup.md`
  (full guide), `docs/sonar-config.md` (resolver
  reference), `StaticCodeAnalyserForm/scripts/README.md`
  + `README_de.md` (scripts reference with troubleshooting table).
- All Sonar-relevant READMEs gained a "Tested with: SonarQube Community
  Build 26.5+, sits alongside Sonar Way" compatibility block.

---

## [0.9.0] - 2026-05-14

Workflow-focused release: Silent-Mode (single-file analysis from the
editor right-click + `Ctrl+Alt+A` hotkey), Rule-Set Profiles
(`ide-fast`/`default`/`strict`/`security`/`bugs-only`/`code-quality`/
`dfm-only`), Tools>Options page in the IDE, multi-file marker
storage, IDE-overlay polish, 10 new Pascal detectors with i18n, and
UI parity between Standalone form and IDE plugin.

Full release notes: [docs/releases/v0.9.0.md](docs/releases/v0.9.0.md)
([deutsch](docs/releases/v0.9.0_de.md)).

This entry retroactively documents the `v0.9.0` tag (created
2026-05-14) which was not landed in the changelog at release time.

---

## [0.8.0] - 2026-05-12

Big tagged release bundling four years of structural work: **DFM
scanner with 20 form-file detectors**, **headless CLI mode**,
**rule catalog**, **SARIF v2.1.0 export**, **IDE plugin polish**,
and **Win64 readiness** for the standalone EXE.

Detector count grows from 21 to **41 total** (21 Pascal + 20 DFM).

### Added

#### DFM scanner

- **20 DFM detectors** across six clusters (Dead-Wiring, Data-Access,
  Security, Layering, UI/UX, Naming). Each comes with a before/after
  fix hint and DUnitX tests. See [DETECTORS.md](DETECTORS.md).
- **DFM parsing infrastructure**: own lexer (`uDfmLexer`), parser
  (`uDfmParser`), component graph (`uComponentGraph`), plus
  binary-DFM reader (`uDfmBinaryReader`) for TPF0-prefixed files
  that used to be silently skipped.
- **Typed property accessors** on `TPropValue` + `TComponentNode`
  (`GetBoolean / GetInteger / GetString / GetIdent /
  SetPropertyContains`), default-aware to mirror VCL serialisation
  semantics.
- **FormBinder** (`uFormBinder`) couples DFM graph to Pascal AST.
  `BindWithParents` walks the class inheritance chain so detectors
  see inherited members.
- **Repo-wide form index** (`TDfmRepoIndex`) for cross-unit lookups:
  "which class lives in which `.pas`", "which form owns this
  datasource".
- **Frame resolver** (`uDfmFrameResolver`) loads a frame's
  components on demand for cross-frame analyses.
- **`.dfm`-aware VCS diff**: branch changes on a `.dfm` queue the
  companion `.pas` for analysis (and vice versa).
- **HTML report** groups `.pas` + `.dfm` with the same basename
  under one dropdown entry.
- **IDE plugin — DFM finding opens DFM as text** in the Code
  Editor via the Close-and-Reopen pattern (DFMCheck/GExperts-
  style). When the companion `.pas` is modified, falls back to
  opening the `.pas` with a status-bar hint that Alt+F12 toggles
  to the DFM source. Return enum `TOpenFileMode`
  (`ofmRegular` / `ofmDfmAsText` / `ofmDfmFallbackPas`) drives the
  status text.
- **Standalone EXE — modal DFM text viewer** on double-click.
- **Smarter double-click on DFM findings** in the standalone grid.
- **WatchMode** now triggers re-analysis on `.dfm` saves and edits
  (companion-aware: `.dfm`-as-text changes are mapped to the
  watched `.pas`).
- **Demo resources** under `resources/`:
  - `uOrderForm.{pas,dfm}`: `TADOQuery` + `TFields` + `TDBEdit`
    chain with intentional smells.
  - `uCustomerForm.{pas,dfm}`: `TFDQuery` → `TDataSetProvider` →
    `TClientDataSet` → `TDataSource`.

#### Headless CLI + Rule Catalog + SARIF

- **Headless CLI mode** (`{$APPTYPE CONSOLE}` dispatch) —
  `analyser.d12.exe --path X --full|--branch|--file Y
  --report-sarif sca.sarif` runs the same engine as the IDE plugin
  without RAD Studio. Exit-code mapping
  (0 clean / 1 hints / 2 warnings / 3 errors / 4 read errors /
  99 tool error) drops into CI pipelines and pre-commit hooks.
- **Rule catalog** (`rules/sca-rules.json`) — single source of
  truth for all 22 Pascal-AST detector rules (`SCA001`–`SCA022`)
  with stable IDs, severity, type, tags, CWE, OWASP refs, fix
  examples. Loader `uRuleCatalog` + JSON schema for editor
  autocomplete and CI validation.
- **SARIF v2.1.0 export** — natively consumed by GitHub Code
  Scanning, Azure DevOps, VS Code, SonarCloud. Findings appear as
  PR inline annotations; `partialFingerprints` deduplicate across
  commits.
- **GitHub Actions workflow template** in
  `.github/workflows/sca.yml` — `sca` (full project on push/PR,
  SARIF upload) + `sca-pr-changes` (branch diff, fail-on-error
  for PRs).
- **`docs/rules.md`** consolidated Markdown rule reference,
  referenced by SARIF `helpUri`.

#### IDE plugin polish

- **Three-tier responsive layout** for the docked window
  (Narrow/Medium/Full breakpoints at 500/700 px).
- **Hamburger menu** absorbs all toolbar actions in narrow mode.
- **Single-file live watch** (📄 Current file) — Save 300 ms /
  Edit 1000 ms debounced background re-analysis.
- **Hover-hint overlay** for finding lines, multi-line wrap.
- **Sonar-style stat tiles** above the grid.
- **Theme tracking** via `IOTAIDEThemingServices` +
  `INTAIDEThemingServicesNotifier` notifier.

#### Other

- **Standalone EXE compiles cleanly for Win64** —
  `analyser.d12.dproj` lists `Win32 + Win64` in its `<Platforms>`
  block. No code changes required for a 64-bit build.

### Changed

- `uIDEEditorIntegration.OpenFileAtLine` returns `TOpenFileMode`
  instead of `Boolean`. Third-party callers (unlikely outside this
  repo) need to update.
- `SafeCloseModule` uses `CloseModule(True)` (save-if-dirty)
  unconditionally — the `Modified` flag is unreliable in Delphi 12
  immediately after `OpenFile` and was blocking Close-and-Reopen.
- README + README-de rewritten to highlight 41 detectors + DFM
  scanner; added "Related projects and alternatives" and SEO
  "Keywords" / "Schlagwörter" sections.
- Toolbar buttons (`☰` hamburger, `...` browse) now sit flush
  against the right panel edge (removed 6 px right padding).

### Fixed

- `TEditSource Refcount = 2` error during IDE destroy after rapid
  DFM↔PAS click sequences. Cause: implicit interface references
  kept the source alive past IDE-internal destroy ordering. Fix:
  explicit `:= nil` on the `IOTAModule` reference in
  `SafeCloseModule`.
- DFM-finding line off-by-one in the standalone modal viewer.
- `TDictionary<string, Cardinal>` var-parameter type mismatch in
  `uExportHtml` (inline-var was inferred as `Integer`).
- `Classes.ObjectBinaryToText` qualifier dropped — `System.Classes`
  doesn't expose a `Classes`-only alias on Delphi 12; unqualified
  call resolves correctly through the `uses` chain.
- **Win64 readiness**: `uDfmTextViewer.StartPos` is now `LRESULT`
  with an explicit `Integer(...)` cast at the `SelStart` assignment
  site — eliminates `W1057 implicit truncation` warning on Win64
  builds.

---

## [0.7.2] - 2026-02-15

### Added

- Hover-overlay description as multi-line wrap text.

### Changed

- IDE plugin docked layout: hamburger menu fully absorbs all
  actions in narrow mode.

---

## [0.7.1] - 2026-01-20

### Added

- IDE hover-hint overlay on finding lines.

### Fixed

- IDE plugin: first docking reliably switches into compact layout.
- Three detectors received false-positive reduction work.

### Changed

- Central three-tier responsive layout for the IDE plugin.
- FormatMismatch fixes.

---

## [0.7.0] - 2025-12-15

### Added

- Docked-mode UI: two breakpoints (700/400) with sub-panel width
  shrinking; hamburger menu; SearchEdit shrinks in docked mode.
- DPI scaling + extracted layout constants.

---

## [0.6.x and earlier]

Initial release stream — Sonar-style classification, 21 Pascal
detectors, Git+SVN branch-changes mode, dxgettext localisation,
HTML/CSV/JSON export, Claude AI prompt copy, theme-aware
rendering. See `git log` for granular history before the changelog
was introduced.

---

## Conventions

- **MAJOR.MINOR.PATCH** follows SemVer for the public API of the
  IDE plugin (BPL exports) and the standalone CLI (flags + exit
  codes). Detector additions are **MINOR** bumps; behaviour or
  signature changes that break either are **MAJOR**.
- The pre-1.0 line is still allowed to break public surface in
  MINOR bumps when the change is necessary — every such case is
  called out under **Changed** with a migration note.
- Each entry is grouped under **Added / Changed / Fixed / Removed
  / Deprecated / Security** so a reader can scan one section.
- Dates are absolute (`YYYY-MM-DD`) so relative phrasing like
  "last week" doesn't drift.
