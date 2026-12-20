# Static Code Analysis Tool for Delphi and Lazarus / Free Pascal

[![Spendier mir einen Kaffee](https://img.shields.io/badge/%E2%98%95_Spendier_mir_einen_Kaffee-paypal.me%2Fnrodear-0070BA?style=for-the-badge&logo=paypal&logoColor=white)](https://paypal.me/nrodear)

[![Lizenz: MIT](https://img.shields.io/badge/Lizenz-MIT-green.svg?style=flat)](LICENSE)
[![PayPal](https://img.shields.io/badge/PayPal-paypal.me%2Fnrodear-0070BA?style=flat&logo=paypal&logoColor=white)](https://paypal.me/nrodear)

> Wenn dir das Plugin bei deiner Delphi-Arbeit Zeit spart, freue ich mich über einen Kaffee. 🙏

---

**Statisches Code-Analyse-Tool** und **Linter** für **Delphi 12 (Athens)** und
**13 (Florence)** — als **IDE-Plugin** mit dockbarem Tool-Fenster plus
**eigenständige Windows-Anwendung**. Der Installer bedient die 32-Bit-IDE von
Delphi 12 und **beide** IDEs von Delphi 13, 32- und 64-Bit; die eigenständige
Anwendung gibt es als 32- und als 64-Bit-Build. **Lazarus-/Free-Pascal**-Projekte
scannen die eigenständige Anwendung und das CLI nativ — dieselbe Engine, dieselben
Regeln, dialektbewusst: `.lpi`/`.lpk`-Projekte, `.pp`/`.lpr`-Units und
`.lfm`-Formulare ([Details](#lazarus--free-pascal-fpc)).
AST-basierte Analyse mit **220 Regeln**: 196 Pascal-Checks für
Speicherlecks, SQL-Injection, Code-Smells, Sicherheitslücken,
Datei-Encoding & Unicode-Sicherheit (Trojan Source) und Code-Duplikate
(inklusive einer **Sonar-Delphi-kompatiblen** Teilmenge SCA060+),
**plus ein dedizierter DFM-Scanner mit 23 Checks** auf Basis eines eigenen DFM-Lexers
+ Parsers + Komponentengraph, verheiratet mit dem Pascal-AST — tote Event-Handler,
Klartext-DB-Credentials in Form-Dateien, zirkuläre Master-Detail-Verkettung,
Required-Felder ohne UI-Bindung, SQL aus `TEdit.Text`, Cross-Form-Kopplung und mehr.
Sonar-Style-Klassifikation mit Quality Score. Repo-weiter Form-Index für Cross-Unit-
Analyse. VCS-Diff-Modus behandelt `.dfm`-Änderungen als Trigger für die zugehörige
`.pas`. HTML-Report mit gruppiertem `.pas`+`.dfm`-Filter. IDE-Plugin öffnet
DFM-Befunde direkt als Text im Code-Editor. AI-fertiger Markdown-Fix-Prompt
per Kontextmenü in die Zwischenablage (automatische Kopie beim Klick ist
Opt-in). Open Source, MIT-lizenziert.

🇬🇧 [English version](README.md) · 🇫🇷 [Version française](README_fr.md)

![SCA in Aktion — Analyse, Befunde und Hover-Overlays direkt in der Delphi-IDE](docs/sca-demo.gif)

---

## Was dieses Plugin kann

In einem Satz: **Sonar-Funktionalität für Delphi-Projekte ohne Sonar-Setup,
direkt in der IDE, mit Claude-AI-Anbindung.**

| Fähigkeit | Wie genutzt |
|-----------|-------------|
| 🐛 **Bugs finden** | 196 Pascal-Regeln laufen über jede `.pas`-Datei (MemoryLeak, NilDeref, DivByZero, FormatMismatch, MissingRaise, RoutineResultUnassigned, CharToCharPointerCast, UnpairedLock, GetMemWithoutFreeMem, PointerArithmeticOnString, …) plus 23 DFM-Regeln über jede `.dfm` (tote Event-Handler, Klartext-DB-Credentials, zirkuläre Master-Detail-Verkettung, unbenutzte Komponenten, …) und eine Regel für `.ini`-Dateien — **insgesamt 218**, ausgeliefert von 165 Pipeline-Registrierungen |
| 🔐 **Sicherheitslücken** | SQLInjection (Score-basiert), HardcodedSecret, HardcodedPath, HardcodedIpAddress (auch in .ini-Dateien); **Unicode-Sicherheit** — Trojan Source / Bidirectional Override (CVE-2021-42574), unsichtbare / Zero-Width-Zeichen, BOM- / UTF-8-Encoding-Integrität |
| 🧹 **Code-Smells** | LongMethod, MagicNumber, EmptyExcept, MissingFinally, DeadCode, DuplicateString/Block |
| ⚡ **Inkrementell analysieren** | „Branch-Changes"-Button: nur die im Git-/SVN-Branch geänderten Dateien — 200 ms statt 60 s |
| 🤖 **Claude-AI-Prompt** | Copy AI prompt (Kontextmenü) → vollständiger Markdown-Block mit Code-Kontext + Vorher/Nachher in der Zwischenablage; Kopie beim Zeilen-Klick ist Opt-in via `[UI] ClipboardOnClick` |
| 📊 **Sonar-Style-Dashboard** | Stat-Tiles über dem Grid: Fehler / Warnungen / Hinweise / Bugs / Vulnerabilities / Codequalität als Letter-Grade **A–E** (Sonar-Stil; Rohscore + Breakdown im Tooltip) |
| 🎯 **Filtern & Sortieren** | Severity-Combo, Type-Combo, Live-Such-Edit, klickbare Spalten-Header |
| 📤 **Exportieren** | SARIF, Sonar Generic Issue, self-contained HTML-Report, CSV, JSON und Baseline-JSON aus CLI und GUI; Jira-Wiki-Markup und Clipboard aus der GUI — Formate, Workflows und Grenzen in [EXPORTS_de.md](EXPORTS_de.md) |
| 🔇 **Suppression** | `// noinspection MemoryLeak` pro Zeile + `ignore.txt` für ganze Dateien |
| 🌓 **Theme-aware** | Folgt automatisch dem aktiven IDE-Theme (Light/Dark/Mountain Mist/Carbon) |
| 💡 **Vorher/Nachher-Hilfe** | Pro Detektor ein Code-Beispiel "wie es falsch aussieht" + "wie es richtig aussieht" im Help-Panel |
| 🔧 **Code-Aktionen** | [reDelphix](#code-aktionen-redelphix), Teil des SCA: Quick-Fixes an Funden und Refactorings im Editor, immer mit dem IDE-Plugin installiert |

---

## Hauptfeatures

### 1. Statische Code-Analyse (220 Regeln — 196 Pascal + 23 DFM + 1 INI, Sonar-Taxonomie)

**Pascal-AST-Checks (~160)**: **Bugs** (MemoryLeak, NilDeref, DivByZero,
FormatMismatch, ReversedForRange, SelfAssignment, VirtualCallInCtor,
MissingRaise, RoutineResultUnassigned, ReRaiseException,
InstanceInvokedConstructor, CharToCharPointerCast, UnicodeToAnsiCast,
DateFormatSettings, IfThenShortCircuit, …), **Vulnerabilities**
(SQLInjection, HardcodedSecret, DisabledTlsVerification),
**Security Hotspots** (HardcodedPath, HttpInsteadOfHttps), **Code Smells**
(LongMethod, MagicNumber, DeadCode, EmptyExcept, MissingFinally,
CastAndFree, NilComparison, InheritedMethodEmpty, RaisingRawException,
~60 SonarDelphi-kompatible Naming-/Formatting-Checks SCA060-SCA131, …)
und **Code Duplication** (DuplicateString, DuplicateBlock).

**DFM-Checks (23)** auf Basis eines eigenen Form-Datei-Lexers +
Parsers + Komponentengraph, gekoppelt mit dem Pascal-AST via FormBinder:
tote Event-Handler, Klartext-DB-Credentials in Form-Dateien, zirkuläre
Master-Detail-Verkettung, Required-Felder ohne UI-Bindung, SQL aus
`TEdit.Text`, Cross-Form-Kopplung, doppelte Steuer-Hotkeys, nicht
übersetzte Caption-Strings und mehr. Repo-weiter Form-Index für
Cross-Unit-Analyse.

Jeder Befund kommt mit einer Vorher/Nachher-Lösung im Hilfe-Panel.

### 2. Inkrementelle VCS-basierte Analyse (Git + SVN)

Statt das ganze Projekt zu scannen genügt **ein Klick auf `Branch-Changes`**:
der Analyser holt sich via `git diff` bzw. `svn status` die im Branch
geänderten `.pas`-Dateien und analysiert nur diese. **~200 ms statt 60 s**
bei einem typischen Feature-Branch — ideal als Pre-Commit-Check.
Konfigurierbar via `analyser.ini`. Details: [BRANCH_CHANGES_de.md](BRANCH_CHANGES_de.md).

### 3. AI-Integration (Claude-Prompt per Klick)

Rechtsklick auf eine Befund-Zeile → **Copy AI prompt**: ein
**vollständiger Markdown-Prompt** landet in der Zwischenablage:
Befund-Metadaten, Code-Kontext (±5 Zeilen mit Marker auf der
Befund-Zeile), Vorher/Nachher-Lösung. **Strg+V im Claude-Chat** — und
Claude bekommt genug Kontext um den Fix konkret vorzuschlagen.

Die *automatische* Kopie beim einfachen Zeilen-Klick ist **ab Werk aus**
und über `[UI] ClipboardOnClick` in der `analyser.ini` steuerbar:
`1` = Zwischenablage nicht anfassen (Default), `2` = kompaktes
Jira-Mini-Issue (Headline + 5 Fakten), `3` = der volle Claude-Prompt bei
jedem Klick. Es verlässt nichts den Rechner — der Text landet
ausschließlich in der lokalen Zwischenablage.

---

## Anwendungsfälle nach Deployment-Variante

Die gleiche Analyse-Engine kommt in **drei Formen** — jede für einen
anderen Workflow. Wahl nach Rolle / Tageszeit:

| Anwendungsfall | IDE-Plugin | Standalone EXE (GUI) | CLI (dieselbe EXE) |
|---|:---:|:---:|:---:|
| **Inline-Review beim Coden** — Bug/Vuln-Marker neben der gerade geschriebenen Zeile | ✅ Live-Grid + 3 px Editor-Stripe + Hover-Overlay | — | — |
| **Quick-Fix für die aktuelle Zeile** — Patch-Vorschlag direkt anwenden | ✅ `Strg+Alt+F` oder Glühbirne, über [reDelphix](#code-aktionen-redelphix) | — | — |
| **Befund-Navigation per Tastatur** | ✅ Grid + Pfeiltasten, der Editor folgt | Grid + Pfeiltasten | — |
| **False-Positive auf dieser Zeile unterdrücken** | ✅ `Strg+Alt+S` fügt `// noinspection RuleName` ein | manuell | manuell |
| **Befund an Claude AI übergeben** — Markdown-Prompt mit Code-Kontext | ✅ Kontextmenü → Clipboard (oder Opt-in per Zeilen-Klick) | ✅ Kontextmenü → Clipboard (oder Opt-in per Zeilen-Klick) | — |
| **Nur Branch-Changes** — Dateien seit `main` / aktuellem SVN-Diff | ✅ ☰ → Branch-Änderungen analysieren | ✅ ⎇-Button | ✅ `--branch` oder `--diff <ref>` |
| **Projekt außerhalb von Delphi analysieren** (kein RAD installiert / Batch-Maschine) | — | ✅ Ordner wählen, **▶ Analyse** klicken | ✅ `StaticCodeAnalyser.d12.exe --path <ordner>` |
| **Als Pre-Commit-Hook ausführen** | — | — | ✅ `--min-severity error --quiet --fail-on error`, Exit-Code reflektiert Severity |
| **In CI / GitHub Actions ausführen** | — | — | ✅ `--report-sarif sca.sarif`, SARIF-Upload-Step |
| **Befunde nach SonarQube / SonarCloud bringen** (SCA schreibt die Datei, `sonar-scanner` trägt sie ein) | ✅ Export → Sonar | ✅ Export → Sonar | ✅ `--sonar-export sca-findings.json` — s. [EXPORTS_de.md](EXPORTS_de.md#workflow-3--sonarqube-dashboard) |
| **HTML-Report generieren** für Stakeholder / Jira-Anhang | ✅ Export → HTML | ✅ Export → HTML | ✅ `--report-html <Datei>` |
| **CSV- / JSON-Export** der Befunde | ✅ Export-Menü | ✅ Export-Menü | ✅ `--report-csv <Datei>`, `--report-json <Datei>` |
| **Jira-Export** der Befunde | ✅ Export-Menü | ✅ Export-Menü | — (nur GUI) |
| **Nightly Full-Repo-Scan** + Diff gegen Baseline | — | ✅ Task Scheduler | ✅ `cron` / `schtasks` |
| **Auto-Analyse beim Speichern** (Live-Watch) | ✅ opt-in, siehe [Live-Watch](#live-watch-nur-ide-plugin--%EF%B8%8F-riskant) | — | — |
| **Custom-Rules editieren** (YAML-Datei, `[Detectors] CustomRulesFile`) | ✅ `analyser.ini` editieren | ✅ `analyser.ini` editieren | ✅ `--custom-rules <yml>` oder `analyser.ini` |
| **Detektor-Schwellwerte konfigurieren** (`LongMethodMaxBodyLines`, …) | ✅ Einstellungen | ✅ Einstellungen | `analyser.ini` editieren |
| **UI-Sprache umschalten** (EN / DE / FR) | ✅ Tools → Options | ✅ Hamburger-Menü → Language | n/a (das CLI hat keine Sprachwahl) |
| **Rule-Set-Profil wählen** (`ide-fast`, `default`, `strict`) | ✅ Profile-Combo | ✅ Profile-Combo | ✅ `--profile <name>` |

### Welche Variante für welche Rolle

**Entwickler an der Tastatur** → IDE-Plugin. Engste Feedback-Schleife:
Inline-Marker, Jump-to-Line, Quick-Fix-in-place mit reDelphix,
Clipboard-an-Claude. Das Plugin nutzt die GLEICHE Engine + den
gleichen Regel-Katalog + die gleichen FixHints wie die anderen zwei.
Die Zahlen können trotzdem von CI abweichen: das Plugin startet mit dem
Profil `ide-fast`, und Projekt-Scans weichen bewusst ab (siehe
[Scan-Umfang](#scan-scope-ordner-projekt-oder-projektgruppe-cli)).

**Code-Reviewer / Tech-Lead ohne offene RAD-Studio-Instanz** →
Standalone-GUI. Gleiches Grid, gleicher Filter, gleiches Help-Panel
wie das Plugin, läuft aber auf einem Ordner mit `.pas`+`.dfm` ohne
laufende IDE. Nützlich für: Review auf einer anderen Maschine,
Overnight-Batch auf einem Build-Server ohne Delphi-Lizenz, EXE an
Nicht-Delphi-Engineer für einmaliges Audit weitergeben.

**CI-Pipeline / Pre-Commit-Hook / Scheduled Task** → CLI-Mode derselben
EXE. Keine GUI, der Exit-Code stuft das Ergebnis ein, `--fail-on <level>`
setzt die Schwelle (0 = sauber / unter Schwelle; die Stufen stehen unter
[CI/CD-Integration](#cicd-integration)). CLI-Exporte: SARIF
(`--report-sarif <file>`) für GitHub Code-Scanning / Azure Pipelines,
Sonar-Generic-JSON (`--sonar-export <file>`) für den SonarQube-Import,
ein HTML-Report (`--report-html <file>`), CSV (`--report-csv <file>`)
und JSON (`--report-json <file>`). AI-Prompt und Jira-Text gibt es nur
in der GUI. Branch-Changes-Filter (`--branch` für git-Branch vs `main`, oder
`--diff <ref>` für beliebige Basis) lässt PR-Builds nur das
analysieren, was der Diff betrifft.

**Alle drei Modi** lesen die gleiche `analyser.ini`, das gleiche
`rules/sca-rules.json`, die gleichen Suppression-Marker — und emittieren
die gleichen Finding-Kinds. Umschalten zwischen den Modi ist
kostenlos — ein im IDE unterdrückter Befund bleibt auch in CI unterdrückt.

---

## Quick-Start

1. Plugin **installieren** — zwei Wege, in empfohlener Reihenfolge:
   - **Setup-EXE** (empfohlen): `StaticCodeAnalyserSetup-<Version>.exe`
     von den GitHub-Releases herunterladen und ausführen.
     Per-User-Installation, keine Adminrechte nötig.

     Das Setup fragt, **in welche IDEs** installiert werden soll, und
     zeigt nur die, die es auf dem Rechner tatsächlich findet:

     | | installiert nach | registriert unter |
     |---|---|---|
     | Delphi 12 (32-Bit-IDE) | `bpl\d12` | `BDS\23.0\Known Packages` |
     | Delphi 13 (32-Bit-IDE) | `bpl\d13` | `BDS\37.0\Known Packages` |
     | Delphi 13 (64-Bit-IDE) | `bpl\d13x64` | `BDS\37.0\Known Packages x64` |

     Installiert wird nur das Angehakte, und wer eine zuvor installierte
     Version aushakt, wird sie auch los — Dateien, Registrierung und
     PATH-Eintrag. Jede angehakte IDE bekommt das Plugin, seine zwei
     Laufzeitpakete und
     [reDelphix](#code-aktionen-redelphix), das immer mit dem Plugin
     kommt. Damit die IDE die Laufzeitpakete
     findet, setzt das Setup seinen Ordner vorn in die PATH-Einstellung der
     IDE (**Tools > Optionen > IDE > Umgebungsvariablen**); bestehende
     Einträge bleiben, die Deinstallation nimmt nur diesen Ordner heraus. Das
     Setup prüft ausserdem, dass keine Delphi-IDE läuft, räumt
     kollidierende Registrierungen des Entwickler-Paketsatzes ab, bietet
     Sprachauswahl Deutsch/Englisch, zeigt die MIT-Lizenzseite und legt
     einen Startmenü-Eintrag zum Deinstallieren an.

     **Update von 0.9.18:** das neue Setup ausführen. Es entfernt das
     frühere Ein-BPL-Plugin (`StaticCodeAnalyser.Plugin.d12`) aus allen IDEs,
     auch eines aus GetIt, und meldet das.
   - **Selbstbau**: `StaticCodeAnalyser.d12.groupproj` öffnen und die
     Pakete einzeln in dieser Reihenfolge bauen: `SCA.Engine`,
     `SCA.SharedUI`, `StaticCodeAnalyser.IDE.d12`, `reDelphix.d12`
     (Rechtsklick → **Build**). Nicht „Build All“: die Gruppe enthält
     auch Testprojekte, die DUnitX brauchen. Alle vier für
     die Plattform der IDE bauen; Delphi 12 hat nur eine 32-Bit-IDE, also
     **Win32** (unter Win64 bricht das Plugin in Delphi 12 gewollt mit
     `F1054` ab). Danach `StaticCodeAnalyser.IDE.d12` und `reDelphix.d12`
     installieren (Rechtsklick → **Install**), nie `SCA.Engine` oder
     `SCA.SharedUI`. Ohne den Install-Schritt bleibt das Plugin nur
     kompiliert, taucht aber nicht im Menü der IDE auf. Vollständige
     Anleitung in [HowTo_Build_de.md](HowTo_Build_de.md), Abschnitt 5.

   **GetIt** ist für 0.9.19 ausgesetzt: der Paketsatz lässt sich über GetIt
   nicht installieren. Wer GetIt nutzt, nimmt das Setup.
2. In Delphi: **Ansicht → Static Code Analysis** (in deutscher Oberfläche **Statische Code-Analyse**) → dockbares Fenster erscheint
3. Projektpfad wählen → **▶ Analyse** klicken

Für inkrementelle Analyse nur der im Branch geänderten Dateien siehe
[BRANCH_CHANGES_de.md](BRANCH_CHANGES_de.md).

---

## Was ein Release enthält

Jedes Release auf der [Releases-Seite](https://github.com/nrodear/StaticCodeAnalyser/releases)
liefert fünf Artefakte:

| Artefakt | Was es ist |
|---|---|
| `StaticCodeAnalyserSetup-<V>.exe` | **Installer für das IDE-Plugin.** Per-User, keine Adminrechte. Wählt die Ziel-IDEs aus dem, was er vorfindet — Delphi 12 (32-Bit) sowie Delphi 13 (32- und 64-Bit) — und bringt reDelphix mit. |
| `StaticCodeAnalyser-v<V>-Win32.zip` | **Standalone-EXE, 32-Bit**, mit Regelkatalog, dazu `SCA.CLI.exe` — dieselbe Kommandozeile als reines Konsolenprogramm ohne Oberfläche. Stack-Reserve beider auf 32 MB gepatcht — nötig für tiefe Syntaxbäume in grossen Beständen. |
| `StaticCodeAnalyser-v<V>-Win64.zip` | **Standalone-EXE, 64-Bit**, dazu `SCA.CLI.exe` in 64 Bit. Für grosse Korpora die richtige Wahl; dort ist der Adressraum die entscheidende Grenze. |
| `StaticCodeAnalyser-v<V>-source.zip` | **Quelltext** zum Stand des Release-Tags. |
| `StaticCodeAnalyser-v<V>-docs-scripts.zip` | **Dokumentation und CI-Beispiele** — alle Anleitungen auf Deutsch, Englisch und Französisch, dazu `examples/` (GitHub-Actions-Workflow mit SARIF-Upload, pre-commit-Hook, PR-Kommentar-Bot, MSBuild-Target, Analyse-Profile). |

Plugin und Standalone-EXE teilen sich dieselbe Engine und denselben
Regelkatalog; sie unterscheiden sich nur in der Bedienung.

---

## Code-Aktionen: reDelphix

**reDelphix** ist das Feature des SCA, das dem IDE-Plugin Code-Aktionen
hinzufügt, als eigenes Entwurfszeitpaket.
An einem Fund bietet es Quick-Fixes an — für 98
der 220 Regeln, etwa `FreeAndNil(X)`, `try/finally` um eine Freigabe oder
`Format()` statt einer Verkettung — über eine Glühbirne an der
Caret-Zeile, das Kontextmenü des Funds (Editor und Fund-Grid) und
`Strg+Alt+F` im Grid. Ohne Fund bietet das Editor-Kontextmenü Refactorings
am Caret an, etwa ein `if` umkehren. Jede Aktion prüft zuerst den
aktuellen Editor-Puffer und schreibt nur in den Editor, als ein
Rückgängig-Schritt, nie in eine Datei. Eine Aktion, die das Verhalten
ändert, sagt das im Menütext und läuft nie über `Strg+Alt+F`.

**Das Setup installiert es.** reDelphix gehört zum IDE-Plugin: Jede IDE,
die das Setup bedient, bekommt es, auch die 64-Bit-IDE von Delphi 13, und
es lässt sich nicht abwählen. Die ZIPs enthalten es nicht.

Es lässt sich auch aus den Quellen bauen. Das braucht den Dev-Paketsatz
(`SCA.Engine`, `SCA.SharedUI`, `StaticCodeAnalyser.IDE.d12`), denn
reDelphix linkt gegen `SCA.Engine`. Eine Setup-Installation für diese IDE
vorher entfernen.

Die Schritte stehen in [HowTo_Build_de.md](HowTo_Build_de.md#53-redelphix-installieren-code-aktionen).
Ein eigener Bau läuft auch ohne das Paket: `Strg+Alt+F` meldet dann, dass
es nicht geladen ist, `Strg+Alt+S` setzt den Unterdrück-Marker
weiterhin.

Jede Aktion mit Menütexten, Wirkung, Sperren und Beispiel:
[reDelphix/QUICKFIXES.md](reDelphix/QUICKFIXES.md). Entwicklungsnotizen:
[reDelphix/README.md](reDelphix/README.md). Beide sind deutsch.

---

## Sonar-Integration

SCA-Findings können als **External Issues** für SonarQube / SonarCloud
exportiert werden (komplementär zu [SonarDelphi](https://github.com/integrated-application-development/sonar-delphi)
— unsere Findings sind mORMot-aware, decken DFM-Files ab und bringen
sonar-fremde Checks wie `TautologicalBoolExpr`, `ConcatToFormat`,
`WithStatement` mit).

```powershell
# Analyse + Generic Issue Format fuer sonar-scanner
StaticCodeAnalyser.d12.exe --path . --sonar-export sca.json --profile default
sonar-scanner   # liest via sonar.externalIssuesReportPaths
```

Jede Rule traegt SonarQube-MQR-Felder (`cleanCodeAttribute` + `impacts`)
damit Findings korrekt im MQR-Dashboard erscheinen.

> **Getestet mit**: SonarQube Community Build 26.5+ (Sonar 10+, MQR-Modus).
> SCA-Findings werden als External Issues über das Generic Issue Format
> importiert und stehen neben den built-in Findings des Default-Quality-
> Profile **Sonar Way** — kein Konflikt, kein Override. Funktioniert sowohl
> mit SonarQube Server als auch SonarCloud.

SCA schreibt nur die Datei. Kurzanleitung: [sonarHowto_de.md](sonarHowto_de.md);
Server, Scanner und Token beschreibt die offizielle Sonar-Dokumentation.

---

## Was wird erkannt (220 Regeln — 196 Pascal + 23 DFM + 1 INI)

Alle Befunde landen in einer der **5 Sonar-Kategorien**:

| Kategorie | Detektor | Schweregrad |
|-----------|----------|-------------|
| **Bug** | `MemoryLeak` (LeakDetector + FieldLeak) | Fehler / Warnung |
| | `NilDeref` (Nil-Dereferenzierung) | Warnung |
| | `DivByZero` (Division durch Null) | Fehler / Warnung |
| | `FormatMismatch` (Format/Argumente) | Fehler |
| **Vulnerability** | `SQLInjection` (Score-basiert) | Fehler |
| | `HardcodedSecret` (API-Keys, Passwörter) | Fehler |
| **Security Hotspot** | `HardcodedPath` (`C:\…`, `/etc/…`) | Warnung |
| **Code Smell** | `EmptyExcept` (silent swallow) | Warnung |
| | `MissingFinally` (Free außerhalb finally) | Warnung |
| | `DeadCode` (unerreichbar nach exit/raise) | Warnung |
| | `UnusedUses` (optional, default off) | Hinweis |
| | `LongMethod`, `LongParamList` | Hinweis |
| | `MagicNumber` (in if-Bedingungen) | Hinweis |
| | `DebugOutput` (`OutputDebugString` etc.) | Warnung |
| | `DeepNesting` | Hinweis |
| | `TodoComment` (TODO/FIXME/HACK) | Hinweis |
| | `EmptyMethod` | Hinweis |
| **Code Duplication** | `DuplicateString` (≥3 mal gleicher Literal) | Hinweis |
| | `DuplicateBlock` (≥ `DuplicateBlockMinLines`, default 8 Zeilen identischer Code) | Hinweis |
| **Lesefehler** | `FileReadError` (Parser hängt / Datei zu groß) | Fehler |

Pro Detektor gibt es ein **Vorher/Nachher-Code-Beispiel** im Hilfe-Panel.
**Copy AI prompt** (Kontextmenü) legt einen **Markdown-Block für Claude
AI** in die Zwischenablage; die automatische Kopie beim Zeilen-Klick ist
Opt-in über `[UI] ClipboardOnClick` (ab Werk aus).

Die **23 DFM-spezifischen Regeln** (DFM-DeadEventHandler,
DFM-HardcodedDBCredentials, DFM-CircularMasterDetail,
DFM-MissingRequiredFieldBinding, DFM-SQLFromTEditText …) und ihre
Fix-Hints: siehe [DETECTORS_de.md](DETECTORS_de.md).

Vollständiger Status der 50-Sonar-Pruefregeln: siehe [DETECTORS_de.md](DETECTORS_de.md).

---

## Bedienung

### Toolbar und ☰-Menü

Die Verzeichnis-Auswahl (`...`) sitzt rechts am Ende der Pfadzeile. Die
Toolbar, von links nach rechts:

| Button | IDE-Plugin | Standalone-EXE | Funktion |
|--------|:---:|:---:|----------|
| **▶ Analyse** | ✅ | ✅ | Rekursiver Scan — was analysiert wird (Ordner / Projekt / Gruppe), zeigt der Button-Hint |
| **📄 File** | ✅ | ✅ | Plugin: die im Editor offene `.pas`. EXE: eine `.pas`, gewählt im Dateidialog |
| **⊘** | ✅ | — | Editor-Marker in allen Dateien löschen (das Grid bleibt) |
| **⎇** | — | ✅ | Branch-Changes: nur via Git/SVN geänderte Dateien (siehe [BRANCH_CHANGES_de.md](BRANCH_CHANGES_de.md)) |
| **Profil** | ✅ | ✅ | Regelsatz-Profil für den nächsten Lauf (siehe _Filter_ unten) |
| **☰** | ✅ | ✅ | Öffnet das Menü unten |

Alles Weitere liegt im **☰-Menü**:

| Menüpunkt | IDE-Plugin | Standalone-EXE | Funktion |
|-----------|:---:|:---:|----------|
| **Branch-Änderungen analysieren** | ✅ | — (⎇-Button) | Nur via Git/SVN geänderte Dateien (siehe [BRANCH_CHANGES_de.md](BRANCH_CHANGES_de.md)) |
| **Analyse abbrechen** | ✅ | ✅ | Bricht eine laufende Analyse ab; die EXE zeigt während des Scans zusätzlich einen **Abbrechen**-Button in der Statusleiste |
| **Alle Markierungen loeschen**, **Alle Befunde zurücksetzen** | ✅ | — | Editor-Marker entfernen; der Reset leert zusätzlich die Grids |
| **Export...** | ✅ | ✅ | Exportformate, siehe _Export_ unten |
| **Baseline aus aktuellem Scan schreiben...**, **Nur neue Befunde zeigen (Baseline)** | ✅ | ✅ | Baseline schreiben, nur Funde zeigen, die nicht darin stehen |
| **Einstellungen...** | ✅ | ✅ | `analyser.ini` öffnen — VCS-Settings, Custom-LeakyClasses (siehe [BRANCH_CHANGES_de.md](BRANCH_CHANGES_de.md)) |
| **Ignore-Liste...** | ✅ | ✅ | `ignore.txt` öffnen — Datei-/Verzeichnis-Filter |
| **Regelsatz-Profile ...** | ✅ | ✅ | Die mitgelieferten Profile anzeigen |
| **Erscheinungsbild**, **Befunde öffnen mit**, **Sprache** | — | ✅ | Theme, Ziel beim Öffnen von Funden, UI-Sprache; im Plugin liefert die IDE das |

![SCA IDE-Plugin im Einsatz — Buttons, Grid, Hover-Overlays](docs/PlugInSca.gif)

### Einen Befund öffnen

Doppelklick auf eine Zeile im Ergebnis-Grid. Was dann passiert, steht in
`[Editor]` in der `analyser.ini` — bei jedem Doppelklick neu gelesen,
Änderungen wirken also sofort.

| `[Editor]`-Schlüssel | Bedeutung |
|----------------------|-----------|
| `ExternalEditor` | Voller Pfad zu einem Editor. Ist er gesetzt, übernimmt er **alle** Dateiarten — auch `.dfm` — und die Delphi-IDE wird nicht mehr angesprochen. Leer (Vorgabe) = aus. |
| `ExternalEditorArgs` | Argument-Vorlage. Platzhalter: `%file%`, `%line%`, `%col%`, `%dir%` sowie `%%` für ein wörtliches Prozentzeichen. Alles andere zwischen Prozentzeichen bleibt stehen. |
| `DfmTarget` | `ide` (Vorgabe) oder `viewer` — was ein `.dfm`-Befund öffnet, **wenn kein externer Editor eingetragen ist**. |

```ini
[Editor]
; Visual Studio Code
ExternalEditor=C:\Program Files\Microsoft VS Code\Code.exe
ExternalEditorArgs=-g "%file%:%line%"
```

Vorlagen für weitere Editoren stehen in der `analyser.ini` selbst
(Notepad++, Sublime Text, UltraEdit, IntelliJ/Rider). Werte mit
Leerzeichen werden automatisch in Anführungszeichen gesetzt, wenn der
Platzhalter nicht ohnehin schon in welchen steht — eine Vorlage ohne
Anführungszeichen funktioniert also trotzdem.

**Warum ein externer Editor sinnvoll sein kann.** Die Standalone-EXE
kann die Delphi-IDE nicht bitten, zu einer Zeile zu springen — RAD
Studio bietet dafür keinen Kommandozeilen-Schalter. Sie übergibt die
Datei an die Windows-Shell und simuliert danach <kbd>Strg</kbd>+<kbd>G</kbd>
und die Ziffern, was nur klappt, solange die IDE tatsächlich im
Vordergrund steht. Ein Editor, der die Zeilennummer als Argument
annimmt, trifft dagegen immer. (Das **IDE-Plugin** hat das Problem
nicht: es springt über die ToolsAPI direkt und ignoriert diese
Einstellungen vollständig.)

**`.dfm`-Befunde.** Die IDE öffnet eine `.dfm` je nach Registrierung der
Endung im Formular-Entwurf, und dorthin führt kein Weg zu einer
Zeilennummer. Der eingebaute Betrachter zeigt die Datei als Text und
springt zuverlässig zur Zeile, kann dafür aber nichts ändern. Die Wahl
trifft `DfmTarget` oder das Hamburger-Menü unter **Befunde öffnen mit**.
Antwortet gar kein Handler, wird ohnehin der Betrachter benutzt.

### Detektor-Konfiguration

In der Toolbar gibt es keine Toggle-Checkboxen mehr — alles optionale
Detektor-Verhalten wird über `analyser.ini` konfiguriert (siehe
_Konfigurations-Dateien_ unten). Datei via **☰ → Einstellungen...**
öffnen, anpassen, speichern, **▶ Analyse** klicken. Settings
werden bei jedem Lauf neu geladen, kein IDE-Neustart nötig.

### Stat-Cards

Eine Reihe Kacheln über dem Grid zählt die Befunde des letzten Laufs:

- **Fehler / Warnungen / Hinweise / Lesefehler**: nach Schweregrad. Ein
  Lesefehler zählt nur unter Lesefehler.
- **Bugs / Sicherheit / Duplikate**: nach Typ — Bug, Vulnerability, Code
  Duplication. Code Smells und Security Hotspots haben keine eigene
  Kachel; sie zählen in den Schweregrad-Kacheln und im Quality Score.
- **Komplexität**: Befunde der McCabe-Komplexitätsregel (SCA022),
  zusätzlich zu ihrem Schweregrad gezählt.

Ein Klick auf eine Kachel filtert das Grid auf diese Gruppe; ein Klick
auf die Qualitäts-Kachel setzt alle Filter zurück. In einem schmalen
Plugin-Fenster bleiben nur Fehler, Warnungen, Hinweise und Qualität
sichtbar.

Eine **Quality-Score-Kachel** daneben zeigt die Codequalität als
Letter-Grade **A–E** (Sonar-Stil); Rohscore und Breakdown stehen im
Tooltip der Kachel.

### Filter

- **Severity-/Type-Combo**: filtert das Grid auf eine Kategorie
- **Profile-Combo**: schaltet das aktive Rule-Set live um. Mitgeliefert:
  `ide-fast` (Plugin-Default — nur Bugs + Vulns), `default` (alles ausser
  den acht reinen Konventions-Regeln), `strict` (wirklich alles; SCA007
  nur mit `[Detectors] UsesCheck=1`, anders als in der CLI), `style`
  (genau diese acht), `security` (Vulns + Hotspots), `bugs-only`,
  `code-quality`, `dfm-only`. Profile leben in
  `rules/sca-rules.json` unter `profiles` und die Combo wird daraus
  gefüllt — eigene Profile dort eintragen, erscheinen automatisch.
  Auswahl wird in `[Rules] IdeProfile` persistiert und greift beim
  nächsten Analyse-Lauf.
- **Such-Edit** (`Datei / Methode / Befund filtern`): live-Filter, unscharf wie im
  Datei-Fund-Panel - jedes Wort muss in Pfad, Methode, Zeile, Typ, Meldung oder
  Schweregrad des Befunds stehen oder in den Schlüsselworten seiner Regel, als
  Teilstring oder knapp unscharf (`sqlinj` findet SQL-Injection; unscharf zählt
  der Dateiname, ein Ordnername filtert als Teilstring). Die Regel-Spalte selbst
  wird nicht durchsucht. Gezogene Spaltenbreiten bleiben bis zur nächsten Sitzung erhalten.

### Grid-Interaktion

| Aktion | Wirkung |
|--------|---------|
| **Klick auf Zeile** | Zeigt den Befund im Hilfe-Panel; wenn die Datei in der IDE offen ist, wird ein 3-px-roter Streifen am linken Rand der zugehörigen Zeile im Editor gezeichnet. Was in die Zwischenablage geht, steuert `[UI] ClipboardOnClick`: `1` = nichts (Default), `2` = Jira-Mini-Issue, `3` = Markdown-Prompt für Claude AI |
| **Rechtsklick → Copy AI prompt** | Kopiert den Claude-AI-Prompt — immer, unabhängig von `ClipboardOnClick` |
| **Doppelklick / Enter** | Datei in IDE öffnen, zur Befund-Zeile springen, Zeilen-Marker setzen |
| **Strg+Alt+F** | **Quick-Fix anwenden** — die erste verfügbare Code-Aktion des Pakets reDelphix, dieselbe wie in der Glühbirne (direkt über IOTAEditWriter nach Prüfung des Puffers, ein Strg+Z-Schritt). Mit „(ändert Verhalten)" gekennzeichnete Code-Aktionen laufen nur über Menü oder Glühbirne. Braucht reDelphix; die Statuszeile meldet das Ergebnis oder warum es keinen Quick-Fix gibt |
| **Strg+Alt+S** | **Unterdrück-Marker einfügen** über der Befund-Zeile: `// noinspection <RuleName>` (reDelphix ergänzt einen vorhandenen Marker um die Regel). Der nächste Analyse-Lauf filtert den Befund. Strg+Z nimmt ihn zurück |
| **Pfeiltasten, Bild auf/ab, Pos1/Ende** | Bewegen sich durchs Grid; sobald die Auswahl ruht, springt der Editor zum Befund |
| **Hover (Datei-Spalte)** | Tooltip mit vollem Datei-Pfad (100 ms Delay) |
| **Klick auf Spalten-Header** | Sortierung |
| **3-px-Indikatorleiste links** der Grid-Zeile | Severity-Akzent (rot/orange/grün/blau) |

Das **Hilfe-Panel** rechts mit den Vorher/Nachher-Code-Blöcken wird nur
im **Floating-Modus** angezeigt — wenn das IDE-Plugin-Fenster in eine
Side-Bar oder einen Tab gedockt ist, blendet sich das Panel aus und
das Grid bekommt die volle Breite (kommt innerhalb von ~250 ms nach
dem Loslösen wieder zurück).

![SCA IDE-Plugin in eine Seitenleiste gedockt — Hilfe-Panel ausgeblendet, Grid volle Breite](docs/PlugInDockedSca.gif)

### Export

**☰ → Export...** öffnet diese Einträge:

| Eintrag | Format | Inhalt |
|--------|--------|--------|
| **JSON** | `.json` | Die gefilterte Grid-Sicht als Array (so sagt es auch die Menü-Beschriftung) |
| **CSV** | `.csv` | Excel-tauglich (Semikolon-getrennt) |
| **HTML-Report** | `.html` | Self-contained Workbench-Bericht — Suche, Filter, Top-Listen, sortierbare Spalten, Seiten-Drawer mit Quellausschnitt und Regel-Doku. Dateinamen-Vorschlag `sca_codereview_JJJJ-MM-TT.html`. Siehe unten |
| **SARIF** | `.sarif` | Alle Befunde, für GitHub Code Scanning und andere SARIF-Leser |
| **Sonar** | `.json` | Alle Befunde als Sonar-Generic-Issue-Report für `sonar-scanner` |
| **Detector info** | `.html` | Der Regelkatalog als HTML-Seite |
| **Jira** | Clipboard | Wiki-Markup für Jira-Tickets (gefiltert auf Datei) |
| **Clipboard** | Clipboard | Plain-Text mit Vorher/Nachher (gefiltert auf Datei) |

#### Der HTML-Bericht

Einer statt einer wachsenden Familie: neben dem urspruenglichen
HTML-Report war ein zweiter, Workbench-basierter dazugekommen — und
eine dritte Variante existierte kurz waehrend der Entwicklung. Seit dem
2026-09-09 liefert die Oberflaeche genau einen, den
**Workbench-Bericht**.

Er beginnt mit der Bewertung, den Kacheln und zwei Top-Listen ("wo
drückt es?"), darunter Suche, die Dropdowns für Datei und Regel sowie
die Chips für Typ, Schweregrad und Konfidenz. Ein Klick auf einen Fund
öffnet einen **Seiten-Drawer** mit Quellausschnitt, Fundort und der
Dokumentation genau dieser Regel, samt den reDelphix-Code-Aktionen der
Regel (siehe [oben](#code-aktionen-redelphix)). Seitenkopf, Filterleiste und
Spaltenzeile rasten beim Scrollen untereinander ein — man sieht also
immer, wonach gefiltert wird und welche Spalte man liest.

Er ist **self-contained**: keine externen Dateien, kein CDN, nichts
verlässt den Rechner. Er öffnet sich von einem Dateishare oder aus
einem CI-Artefakt.

Bei dieser Menge zählt die Größe, und drei Dinge halten sie klein: die
Regel-Doku steht **einmal je Regel** statt einmal je Fund, der
Quellausschnitt liegt als reiner Text und wird erst beim Öffnen des
Drawers gebaut, und der Suchtext wird aus der Zeile gelesen statt ein
zweites Mal ausgeschrieben. Zusammen ist das rund die Hälfte dessen,
was derselbe Bericht vorher wog.

> `--report-html` der CLI ist ein **anderer** Bericht — siehe
> [EXPORTS_de.md](EXPORTS_de.md).

### File-Findings-Panel (Per-Datei-Dock)

Ein zweites dockbares Fenster, das sich auf die **aktuell aktive Editor-
Datei** konzentriert. Öffnen über **Ansicht → Static Code Analysis - File**.
Für seitliches Andocken neben dem Editor gedacht, damit die Befunde der
gerade bearbeiteten Datei immer sichtbar sind.

| Eigenschaft | Verhalten |
|---|---|
| **Trigger** | Scant die aktive Editor-Datei beim Öffnen und bei jedem Tab-Wechsel automatisch. Kein „Aktuelle Datei"-Klick nötig |
| **Live-Update** | Wenn der Watch-Mode aktiv ist, lösen Save/Edit den Re-Scan auch hier aus |
| **Grid-Spalten** | Method / Line / Type / Rule / Severity (Rule stretcht; Severity-Akzentbalken links neben jeder Zeile) |
| **Filter** | Combo mit *All severities* / *Errors only* / *Errors + Warnings* |
| **Sortierung** | Klick auf einen Spalten-Header sortiert (Toggle auf-/absteigend) |
| **Klick auf Zeile** | Springt zur Befund-Zeile im Editor (soft navigate, schließt/öffnet die Datei nicht) |
| **.pas + .dfm** | Werden als ein Scan-Ziel behandelt — Tab-Wechsel zwischen beiden lässt die Befunde sichtbar |
| **Positions-Memory** | Öffnet sich an der letzten Position (session-persistent via `analyser.ini`, sessionübergreifend via IDE Save Desktop). Fallback: zentriert über dem IDE-Hauptfenster, wenn nichts gespeichert oder Position off-screen |
| **Theme + Font** | Folgt dem aktiven IDE-Theme (hell/dunkel/Custom) und der Plugin-Schrift (Segoe UI 8) |

---

## Sprache / Lokalisierung

Die UI-Quellsprache ist **Englisch**; Deutsch und Französisch werden
mitgeliefert. UI-Strings sind mit `_('…')` aus `uLocalization.pas`
gewrappt, das sie mit einem eigenen kleinen Parser in den
`.po`-Übersetzungen nachschlägt. Es gibt keine Fremdbibliothek, und die
Übersetzungen sind einkompiliert: auch eine nackt kopierte EXE zeigt
Deutsch oder Französisch.

### Sprache umschalten

| Wo | Wie |
|----|-----|
| **IDE-Plugin** | **Tools → Options → Third Party → Static Code Analyser** |
| **Standalone-EXE** | Hamburger-Menü → **Language**. Filterzeile, Pfadzeile, Grid-Kopf und Analyse-Button wechseln sofort, die übrigen Beschriftungen nach einem Neustart |
| **`analyser.ini`** | `[UI] Language` = `en`, `de` oder `fr`. Leer oder unbekannt heißt Englisch; die System-Locale wird nicht gelesen |

### Wo die Übersetzungen liegen

| Pfad | Zweck |
|------|-------|
| `i18n/template.pot` | Quell-Template (Englisch) |
| `i18n/de.po` | Deutsche Übersetzung |
| `i18n/fr.po` | Französische Übersetzung |
| `i18n/en.po` | Englischer Identity-Baseline |
| `SCA.Engine/sources/Common/uLocalizationPo.inc` | Einkompilierte Kopie, aus den `.po`-Dateien erzeugt |

Die `.po`-Dateien sind Klartext und Git-freundlich; mit
[poEdit](https://poedit.net/) oder einem normalen Editor bearbeiten. Eine
`.po` in einem Ordner `i18n\` neben EXE oder BPL hat Vorrang vor der
einkompilierten Kopie, eine Übersetzung lässt sich so ohne Neubau
ausprobieren.

Die Übersetzungen selbst sind die `.po`-Dateien unter [i18n/](i18n/) —
das ist die einzige Quelle. Nach einer Änderung `python
tools/gen_po_inc.py` laufen lassen, um die einkompilierte Kopie neu zu
erzeugen, danach **Clean + Build**: die IDE verfolgt `.inc`-Abhängigkeiten
nicht zuverlässig und würde sonst den alten Text linken.

---

## Theme-Integration

### Standalone-EXE: Hell / Dunkel

Die EXE folgt standardmäßig dem **Windows-App-Thema** und lässt sich
über das Hamburger-Menü unter **Appearance** (*Wie Windows* / *Hell* /
*Dunkel*) oder in der `analyser.ini` festlegen:

```ini
[UI]
; system = Windows folgen (Vorgabe), light, dark
Theme=system
```

Alle Schluessel von `analyser.ini` - Schwellwerte, Profile, Baseline,
Oberflaeche - stehen mit ihrem Standardwert in der
[Konfigurationsreferenz](docs/configuration_de.md). Welche Regeln in
einem Profil stecken - und wie man ein eigenes schreibt - steht in der
[Scan-Profil-Anleitung](docs/profiles_de.md).

Der dunkle Style ist in die EXE eingebettet — kein VCL-Style-Haken in
den Projektoptionen beteiligt. Im Modus `system` wirkt ein
Windows-Themenwechsel sofort (die EXE hört auf den Broadcast), ohne
Neustart. Der Menüpunkt schreibt genau diesen INI-Schlüssel; die
Einstellung lässt sich also auch per verteilter `analyser.ini`
ausrollen.

### Sortierung im Ergebnis-Grid (EXE)

Klick auf einen Spaltenkopf sortiert, zweiter Klick kehrt um. Der Pfeil
im Kopf zeigt Spalte und Richtung. *Severity* sortiert nach Rang
(Error > Warning > Hint), nicht alphabetisch. Ein Doppelklick auf die
Kopfzeile kippt nur zweimal — er öffnet nie einen Befund.

### IDE-Plugin

Das Plugin folgt automatisch dem aktiven Delphi-IDE-Theme:

- **`StyleServices.GetSystemColor`** in Custom-Drawing (OnDrawCell, TTilePanel.Paint)
- **`clBtnFace`/`clWindow`/`clBtnText`** als Property-Werte (auto-themed via VCL Style)
- **`IOTAIDEThemingServices.ApplyTheme`** beim Frame-Hosting
- **`INTAIDEThemingServicesNotifier`** für Live-Theme-Wechsel
- **`CM_STYLECHANGED`** + **`SetParent`-Override** als zusätzliche Trigger

Severity-Hintergrundfarben werden zur Paint-Zeit aus der themed
`clWindow`-Basis + saturierten Akzentfarben gemischt — funktioniert in
jedem Theme ohne separate Light-/Dark-Tabellen.

**Bekannte Limitation**: Im Floating-Modus übernimmt das Plugin-Fenster
IDE-Theme-Wechsel zur Laufzeit nicht zuverlässig (kein offizieller Hook
in `INTACustomDockableForm` für Live-Reapply der Wrapper-Form). Workaround:
Plugin im Dock-Modus betreiben oder Fenster nach Theme-Wechsel schließen
und erneut öffnen.

---

## Scan-Scope: Ordner, Projekt oder Projektgruppe (CLI)

Neben dem rekursiven Ordner-Scan (`--path <dir>`) kann die CLI genau
das scannen, was eine Delphi-Projektdatei referenziert. Die
Eingabe-Flags `--path`, `--file`, `--project` und `--project-group`
schließen sich gegenseitig aus (ungültige Kombinationen beenden mit
Exit-Code 99):

- `--project <file.dproj>` — analysiert exakt die `.pas`-Dateien aus
  der `.dproj` (deren DCCReference-Liste). Units, die nur über
  Suchpfade erreichbar sind, sind **nicht** enthalten.
- `--project-group <file.groupproj>` — analysiert die Vereinigung
  aller Projekte der Gruppe, dedupliziert.
- `--index-root <dir>` — baut den Cross-Unit-Index (genutzt von der
  Unused-/Referenz-Detektor-Familie) über dieses Verzeichnis, während
  weiterhin nur die aufgelöste Dateiliste analysiert wird. Default:
  die gemeinsame Wurzel der aufgelösten Liste. Auch mit
  `--branch`/`--diff` kombinierbar.

```powershell
StaticCodeAnalyser.d12.exe --project D:\repo\MeineApp\MeineApp.dproj `
  --report-sarif sca.sarif
StaticCodeAnalyser.d12.exe --project-group D:\repo\Alle.groupproj `
  --report-sarif sca.sarif

# Nur das Projekt analysieren, aber das ganze Repo indizieren, damit
# "unused"-Urteile auch Nutzer ausserhalb des Projekts sehen:
StaticCodeAnalyser.d12.exe --project D:\repo\MeineApp\MeineApp.dproj `
  --index-root D:\repo
```

Zwei Dinge sollte man wissen:

- **IDE-Plugin und CLI können für das „gleiche" Projekt unterschiedliche
  Fundzahlen melden — by design.** Das Plugin liest den lebenden
  Projektzustand aus der ToolsAPI (inklusive ungespeicherter
  Mitgliedschafts-Änderungen), die CLI parst die `.dproj` auf der
  Platte; zusätzlich unterscheidet sich die Consumer-Konfiguration.
  Die Zahlen müssen nicht übereinstimmen — nicht gegeneinander tunen.
- **Baselines sind an den Scan-Scope gebunden.** Eine Baseline aus
  einem Ordner-Scan passt nicht zu einem Projekt-Scan (andere
  Dateimenge → andere Fingerprint-Menge). Pro Scope, auf den ein Gate
  läuft, eine eigene Baseline führen.

---

## Verwendung unter Git und SVN

Der Analyser erkennt das VCS-System **automatisch** anhand des Projekt-
Verzeichnisses (sucht nach `.git/` oder `.svn/`-Marker). Custom-Rules
und alle Detektor-Konfigurationen sind **VCS-agnostisch** — derselbe
Workflow funktioniert mit beiden Systemen.

### Auto-Detection

| Marker im Projekt-Pfad | Erkannt als | Genutzte CLI |
|---|---|---|
| `.git/` (oder Eltern-Pfad enthält `.git/`) | Git | `git diff` + `git status` |
| `.svn/` | SVN | `svn status` + `svn diff` |
| keiner | None | `--branch` deaktiviert, `--full` funktioniert |

Ein relativer `--path` wird zuerst gegen das Arbeitsverzeichnis absolut
gemacht, die Suche in den Eltern-Ordnern geht also auch mit ihm:
`--path . --branch` findet das Repository auch aus einem Unterordner.

Ausführbare CLI wird automatisch gesucht in: `PATH`, dann typische
Installations-Pfade (TortoiseGit, TortoiseSVN, Git for Windows, ...).
Override via `analyser.ini` möglich (siehe unten).

### Verwendung mit Git

**Plugin/GUI**: Projekt-Pfad auf den Git-Working-Tree zeigen, dann
**Branch-Changes** starten (Plugin: **☰ → Branch-Änderungen analysieren**,
Standalone-EXE: der **⎇**-Button). Der Analyser ermittelt:
- Geänderte `.pas`-Dateien zwischen `BaseBranch` und `HEAD` (committed)
- Plus uncommitted Working-Tree-Modifikationen (wenn `IncludeWorkingTree=1`)

**CLI**:
```powershell
StaticCodeAnalyser.d12.exe --path D:\meinGitRepo --branch `
  --report-sarif sca.sarif

# Optional: Rule-Set ueber Profile + Min-Severity einengen
StaticCodeAnalyser.d12.exe --path . --profile security --report-sarif sec.sarif
StaticCodeAnalyser.d12.exe --path . --profile bugs-only --min-severity warning
```

> **Erster Lauf: bei `0 findings` zuerst die Filter-Zeile lesen.** Mit dem
> Profil `default` blendet das Werkzeug Funde in Dateien aus, die nach
> Test-Fixtures aussehen — `uTest*.pas`, `*_Test.pas`, `*Sample.pas`,
> `*Demo.pas`, `MeineUnit.pas`. Wer seine erste Probedatei `Demo.pas`
> nennt, bekommt sie herausgefiltert. Der Scan nennt die betroffenen
> Dateien; `--show-test-fixtures` behält sie, `--profile strict` schaltet
> den Filter ganz ab.

Der Filter ist bei `--profile default` und `selftest-quiet` automatisch
an und bei jedem anderen Profil aus. Beide Schalter überstimmen das
Profil: `--show-test-fixtures` behält Fixture-Funde auch unter `default`,
`--hide-test-fixtures` wirft sie auch unter `strict` oder `security`
weg. Weil der Filter vor der Exit-Code-Berechnung greift, betrifft er
nicht nur die Anzeige, sondern auch CI.

### Bedingte Kompilierung (`{$IFDEF}`)

**Seit dem 05.09.2026 parst der Analyser standardmäßig EINEN Zweig** —
die Windows-Compiler-Sicht mit dem Define-Set `MSWINDOWS, WIN64,
UNICODE, CONDITIONALEXPRESSIONS`. Ein Zweig ist das, was ein
Delphi-Compiler real übersetzt; jeden `{$IFDEF}`-Zweig zu lesen (der
alte Default) war eine häufige Quelle merkwürdiger Funde —
Doppel-Deklarationen, tote Zweige. Drei Schalter steuern das Verhalten:

| Schalter | Wirkung |
|---|---|
| `--ifdef-aware` | Die explizite Form des Defaults — seit 05.09.2026 ein dokumentierender No-Op. |
| `--define X[,Y,Z]` | Ersetzt das Default-Define-Set durch dein eigenes. |
| `--no-ifdef-aware` | Opt-out: **alle** Zweige parsen (das Verhalten vor dem 05.09.2026). Gewinnt gegen `--ifdef-aware`, unabhängig von der Reihenfolge auf der Kommandozeile. |
| `--no-include-defines` | `{$I}`-Includes nicht auf ihre `{$DEFINE}`s lesen. Das Lesen ist seit 06.09.2026 der Default; `--include-defines` ist seine explizite Form. |

`--ifdef-aware` ohne `--define` läuft mit dem Default-Set oben — es
läuft **nicht** mit leerem Set. Nutzt dein Build andere Defines, gib
sie explizit an; der Fehlermodus eines falschen Sets ist keine
Meldung, sondern stumm fehlende Funde:

```powershell
StaticCodeAnalyser.d12.exe --path . --full `
  --define MSWINDOWS,WIN64,UNICODE,CONDITIONALEXPRESSIONS,MEIN_FEATURE
```

`--dialect=fpc` ergänzt die effektive Ein-Zweig-Sicht um die
FPC/LCL-Defines. `--dialect=auto` löst den Dialekt in einem rekursiven
`--path`-Scan je Datei auf: der erste Ordner aufwärts mit Projektdateien
entscheidet (bei Gleichstand delphi), Dateien ohne einen solchen erben
das Verdikt der Scan-Wurzel, und ein Mischbaum läuft in beiden Teilen und
führt die Funde zusammen. `--file`, `--branch` und `--diff` lösen einmal
an der Scan-Wurzel auf; `--project` mit einem Lazarus-Projekt erzwingt
fpc (siehe `--help`).

### Lazarus / Free Pascal (FPC)

Der Analyser scannt Lazarus-Projekte nativ — gleiche Engine, gleiche
Regeln, dialektbewusst:

| Was | Wie |
|---|---|
| **Dialekt-Schalter** | `--dialect fpc` — sammelt zusätzlich `*.pp`- und `*.lpr`-Units, paart `.lfm`-Formulardateien, parst die Ein-Zweig-Sicht mit den FPC/LCL-Defines und schaltet die drei Delphi-spezifischen Regeln unten ab. `--dialect auto` löst in einem rekursiven `--path`-Scan je Datei auf, sonst einmal an der Scan-Wurzel (siehe IFDEF-Abschnitt oben). |
| **Projekt-Scan** | `--project` nimmt `.lpi` / `.lpk` (und `--project-group` nimmt `.lpg`) und **erzwingt den fpc-Dialekt** für diesen Lauf. |
| **Default ohne Schalter** | `[Scan] Dialect=delphi\|fpc` in der `analyser.ini` (der Schalter gewinnt immer). Die GUI liest denselben Schlüssel und bietet einen Umschalter per **Rechtsklick auf die Statusleiste**; ein aktiver fpc-Dialekt erscheint als `Dialect=fpc` im Rule-Set-Indikator. |
| **Delphi-spezifische Regeln, unter fpc abgeschaltet** | `SCA041` (das VCL-Schichtmodell gilt nicht für LCL), `SCA129` (FPC-`string` ist 8-bit/UTF-8 — der Cast ist dort keine verlustbehaftete Verengung), `SCA185` (BOM-loses UTF-8 ist die Lazarus-**Norm**; die Prüfungen auf kaputtes UTF-8 und ANSI bleiben aktiv). Details auf den Regelseiten. |
| **IDE-Plugin** | Nur Delphi-IDE (bewusst) — Lazarus-Nutzer scannen per CLI oder Standalone-GUI. |

### Vollständige Schalter-Referenz

`StaticCodeAnalyser.d12.exe --help` (auch `-h`, `-?`, `/?`) druckt jeden
Schalter mit Erklärung und endet mit 0, ist also aus einem Skript heraus
gefahrlos. `--version` gibt nur die Version aus. Die Hilfe nennt jeden
Schalter — diese README erklärt die Schalter im Kontext einer
Aufgabe, der Hilfetext führt sie vollständig, auch Diagnosen wie
`--gate-stats` (Trefferzahl je False-Positive-Filter nach dem Scan).

`--profile <name>` akzeptiert jedes Profile aus `rules/sca-rules.json`
(mitgeliefert: `default`, `strict`, `style`, `ide-fast`, `security`,
`bugs-only`, `code-quality`, `dfm-only`). **`default` lässt bewusst acht
reine Konventions-Regeln weg** — Doku-Pflicht für public members,
`Assigned()` statt `<> nil`, `begin..end` bei einzeiligen Zweigen,
asymmetrisches `begin..end` um `if`/`else`, `with`, eine Klasse je Unit,
Klartext-Beschriftungen im DFM und der Funktionsname statt `Result`. Das
sind korrekte Funde, aber Konventionen — zusammen waren sie 48 % von
allem, was ein Neueinsteiger zu sehen bekam. `--profile style` schaltet genau diese ein,
`--profile strict` schaltet alles ein, auch SCA007 (EXE und IDE-Plugin
lassen SCA007 nur mit `[Detectors] UsesCheck=1` laufen). `--min-severity hint|warning|error` skippt
Detektoren unterhalb der Schwelle. Beide Flags ueberschreiben `[Rules]`
in `analyser.ini`.
Ein unbekannter Profilname, vertippt auf der Kommandozeile oder in
`[Rules] Profile`, beendet den Lauf vor dem Scan mit Exit 99; die Meldung
nennt die bekannten Profile. Eigene Profile aus dem Profil-Fenster
(`profiles.json`) gelten als bekannt.

**`analyser.ini`-Settings für Git**:
```ini
[Repo]
; leer = auto: origin/HEAD -> main -> master
BaseBranch=develop
; 1 = uncommitted Aenderungen mit, 0 = nur committed
IncludeWorkingTree=1

[Paths]
; leer = auto-Detection
GitExe=C:\custom\git\bin\git.exe
```

> **Kommentare gehören in eine eigene Zeile.** Ein `;` *hinter* einem
> Wert wird nicht abgeschnitten, sondern Teil des Werts.
> `BaseBranch=develop ; auto` fragt Git nach einem Branch, der wörtlich
> `develop ; auto` heißt.

### Verwendung mit SVN

**Plugin/GUI**: identisch zu Git — Working-Copy-Pfad wählen,
**Branch-Changes** starten (☰-Menü oder ⎇-Button, wie oben). Da SVN kein "echtes" Branch-Konzept im Working-Copy
hat, liefert der Branch-Mode hier:
- Alle uncommitted Änderungen (`svn status`-Output: M/A/R/D/?)
- Auf Wunsch erweitert um committed Differenzen seit BASE-Revision

Ideal als **Pre-Commit-Hook**: prüft genau das, was beim nächsten
`svn commit` ginge.

**CLI**:
```powershell
StaticCodeAnalyser.d12.exe --path D:\meinSvnWC --branch --report-sarif sca.sarif
```

**`analyser.ini`-Settings für SVN**:
```ini
[Repo]
; SVN: typisch trunk (informativ, da kein echter Diff)
BaseBranch=trunk
; uncommitted Änderungen mit
IncludeWorkingTree=1

[Paths]
; leer = auto: PATH + TortoiseSVN
SvnExe=C:\custom\svn\bin\svn.exe
```

**Auto-Detection-Pfade für SVN**:
1. `svn.exe` im PATH
2. `C:\Program Files\TortoiseSVN\bin\svn.exe`
3. `C:\Program Files (x86)\TortoiseSVN\bin\svn.exe`
4. `C:\Program Files\Subversion\bin\svn.exe`

### Custom-Rules unter beiden VCS

Die [Custom-Rule-Engine](examples/README.md) (YAML-Profile) ist
unabhängig vom VCS — sie liest nur Dateien. Empfohlener Workflow für
**beide** VCS-Systeme:

1. `analyser-rules.yml` (oder eines der Profile aus `examples/`) ins
   **Projekt-Wurzelverzeichnis** legen — Git/SVN versionieren die Datei mit
2. In `analyser.ini` referenzieren:
   ```ini
   [Detectors]
   ; relativ zum Projekt-Root
   CustomRulesFile=analyser-rules.yml
   ```
3. Plugin/GUI lädt automatisch beim nächsten Analyse-Lauf; auf der
   Kommandozeile nennt `--custom-rules <yml>` die Datei direkt

So pflegt jedes Projekt **sein eigenes Ruleset im Repo** — Team-shared,
versioniert, in Code-Reviews mitchangbar.

### CI/CD-Integration

**GitHub Actions** (Git): siehe Vorlage [`examples/ci/github-actions-sca.yml`](examples/ci/github-actions-sca.yml).
SARIF-Upload erscheint als Inline-Annotations im PR.

**GitLab CI / Jenkins / TeamCity / Azure DevOps**: identisches Muster —
Tool im Pipeline-Image bereitstellen,
`StaticCodeAnalyser.d12.exe --path . --branch --report-sarif sca.sarif`
aufrufen, Artefakt anhängen oder weiterverarbeiten (SARIF-Plugins für die
meisten CI-Systeme verfügbar).

**SVN-Pre-Commit-Hook** (Windows, auf dem Rechner mit dem Repository):

Der Analyser ist ein Windows-Programm, der Hook läuft also dort, wo das
Repository liegt, unter Windows. Er holt die hinzugefügten und geänderten
`.pas`/`.dfm`-Dateien der Transaktion über `svnlook`, scannt nur diese und
lehnt den Commit ab Exit-Code 3 ab.

```bat
@echo off
rem <Repository>\hooks\pre-commit.cmd
setlocal
set "REPOS=%~1"
set "TXN=%~2"

rem Anpassen. Jeden Pfad hier setzen, nicht auf die Hook-Umgebung bauen.
rem APPDATA bestimmt die analyser.ini, die der Hook nutzt.
set "SVNLOOK=C:\Program Files\TortoiseSVN\bin\svnlook.exe"
set "SCA=C:\Tools\SCA\StaticCodeAnalyser.d12.exe"
set "APPDATA=C:\Tools\SCA\hook"
set "WORK=C:\Tools\SCA\work\%TXN%"

rem Hinzugefügte und geänderte .pas/.dfm-Dateien der Transaktion kopieren.
set "FOUND="
for /f "tokens=1,*" %%A in ('""%SVNLOOK%" changed -t "%TXN%" "%REPOS%""') do (
  if /i not "%%A"=="D" call :copy "%%B"
)
if not defined FOUND exit /b 0

rem Die Funde trägt die CSV; vor 0.9.19 lässt sich die Ausgabe aus cmd nicht umleiten.
"%SCA%" --path "%WORK%\src" --full --quiet --fail-on error --report-csv "%WORK%\sca.csv"
set "RC=%ERRORLEVEL%"
if %RC% GEQ 3 if exist "%WORK%\sca.csv" type "%WORK%\sca.csv" 1>&2
rd /s /q "%WORK%"

rem SVN lehnt den Commit bei jedem Exit-Code ungleich 0 ab und zeigt nur stderr.
rem 3 = Errors, 4 = Lesefehler, 99 = Werkzeugfehler: blockieren. 0: durchlassen.
if %RC% GEQ 3 (
  echo SCA: Commit blockiert, Exit-Code %RC%. 1>&2
  exit /b 1
)
exit /b 0

:copy
set "P=%~1"
if /i not "%P:~-4%"==".pas" if /i not "%P:~-4%"==".dfm" exit /b 0
set "FOUND=1"
set "P=%P:/=\%"
for %%D in ("%WORK%\src\%P%") do if not exist "%%~dpD" mkdir "%%~dpD"
"%SVNLOOK%" cat -t "%TXN%" "%REPOS%" "%~1" > "%WORK%\src\%P%"
exit /b 0
```

- Geprüft mit einem lokalen `file://`-Repository (Kommandozeilenwerkzeuge
  von Subversion aus TortoiseSVN): Hints gehen durch, ein Error blockiert
  und zeigt die Funde, ein fehlendes Werkzeug blockiert ebenfalls.
  `--fail-on error` kam danach hinzu und ist nur an der EXE geprüft: ein
  Lesefehler neben Hints liefert 4 statt 1. Unter
  svnserve oder Apache läuft der Hook unter dem Dienstkonto; es braucht
  Lesezugriff auf das Werkzeug und Schreibzugriff auf `WORK` und `APPDATA`.
- Gescannt werden nur die committeten Dateien, nicht das übrige
  Repository. Funde, die von anderen Units abhängen, können vom vollen
  Scan abweichen.

Exit-Code-Mapping mit `--fail-on error`:
- 0 = keine Errors (Hints und Warnings zählen nicht) → commit erlaubt
- 3 = Errors → **commit blockiert**
- 4 = Read Errors (Dateien, die der Scan nicht lesen konnte), auch neben
  Hints oder Warnings → **commit blockiert**; ein Scan, der Dateien
  übersprungen hat, darf nicht wie ein sauberer aussehen
- 99 = Werkzeugfehler (ungültige Argumente, unbekanntes Profil, Report
  nicht schreibbar, dem Scan ging der Speicher aus oder er traf auf
  beschädigten Speicher - er bricht dann ab und schreibt keinen Report) → **commit blockiert**. Ein Scan, der gar nicht stattgefunden hat, darf
  nicht wie ein sauberer Scan aussehen; die `GEQ 3`-Regel oben fängt
  beide mit.

Ohne `--fail-on` ist der Exit-Code abgestuft (1 = Hints, 2 = Warnings,
3 = Errors) und meldet nur den höchsten Rang: ein Lesefehler neben einem
Hint liefert 1, und der Hook ließe ihn durch. Wer auch Warnings
blockieren will, schreibt `--fail-on warning` und `GEQ 2`; Warnings
liefern dann 2.

### Docker-Container

Die Kommandozeile gibt es auch als Linux-Container-Image (`docker/Dockerfile`, Delphi-Linux64-Bau von `SCA.CLI`), gedacht für CI-Pipelines. Es liegt auf Docker Hub als `nrodear/static-code-analyser` (`docker pull nrodear/static-code-analyser:<version>`), und jedes Release enthält es zusätzlich als `static-code-analyser-<version>-docker.tar.gz`; wie Teams es laden, in ihre Registry stellen und einführen: [docs/docker_de.md](docs/docker_de.md). Einzelheiten zum Image: `docker/README.md`.

```sh
docker pull nrodear/static-code-analyser:<version>
docker run --rm --ulimit stack=33554432 --user "$(id -u):$(id -g)" -e XDG_CONFIG_HOME=/tmp/.config   -v "$PWD:/src" nrodear/static-code-analyser:<version> --path /src --base-dir /src --report-sarif /src/sca.sarif
```

| Plattform | GUI (Standalone, IDE-Plugin) | Kommandozeile |
|---|---|---|
| Windows Win32 / Win64 | ja | ja (`StaticCodeAnalyser.d12.exe`, `SCA.CLI.exe`) |
| Linux x64 | nein | im Container, oder ohne Docker aus `StaticCodeAnalyser-v<version>-Linux64.zip` (Delphi-Linux64-Bau von `SCA.CLI`, für den Container gebaut) |

Exit-Codes, `--fail-on` und Baseline verhalten sich wie unter Windows; eine Baseline `.sca/<name>.baseline.json` im gescannten Repository greift auch im Container. Den Container mit `--ulimit stack=33554432` starten - mit dem Linux-Standard von 8 MB verliert ein Scan still Funde. Ein Release veröffentlicht das Image erst nach dem Paritäts-Tor: `docker-publish.yml` scannt `examples/ShowcaseDemo` mit der Win64-`SCA.CLI.exe` und mit dem Linux-Image und vergleicht die Funde mit `tools/sarif_parity.py` (Regel, Schweregrad, Meldung, Ort, Fingerprints; Pfadtrenner und Zeilenenden normalisiert). Jede Abweichung oder eine `--version`, die nicht zum Release-Tag passt, stoppt die Veröffentlichung. Der Image-Tag ist die Release-Version ohne `v` (dazu `latest`).

### `--parallel` — korrekt, aber ohne Nutzen

> **Korrigiert am 2026-09-15.** Hier stand bis heute „defekt, nicht
> benutzen". Das war seit dem 2026-08-20 überholt: der Schalter ist
> repariert, und dieser Abschnitt hat fast einen Monat lang vor einem
> behobenen Fehler gewarnt.

**Gemessen am 2026-09-15**, ein Repo mit 137 Quelldateien, vier Läufe
(einmal seriell, dreimal parallel): **ein einziger SARIF-Byte-Hash für
alle vier**, 9.086 Funde jeweils, im Multiset-Diff null Adds und null
Drops. Das Ergebnis ist deterministisch und identisch zum seriellen Lauf.

**Nur bringt es nichts.** Auf dem größten Einzelrepo des Testkorpus
(jvcl) gemessen, je zwei Läufe: seriell 95,5 s und 94,7 s, parallel
93,4 s und 93,3 s — rund 1,8 % und damit im Rauschen. Der Grund steht
weiter unten in der Architektur: ein guter Teil der Wandzeit ist die
*serielle Vor-Phase* (Parsen, Symbol- und Typindex), die der Schalter
gar nicht berührt. Die Hinweismeldung auf stderr sagt dasselbe.

Die Empfehlung bleibt also, ihn wegzulassen — aber aus einem anderen
Grund als bisher: nicht weil er schadet, sondern weil er nichts nützt.
Für Experimente setzt `--parallel-workers <n>` die Worker-Zahl (0 oder
weggelassen: die CPU-Kerne, gedeckelt auf die Dateianzahl).

<details>
<summary>Was einmal kaputt war (Historie, seit 2026-08-20 behoben)</summary>

Elf Detektoren teilten sich unit-globale `TRegEx`-Instanzen. Ein `TRegEx`
ist ein Record um **eine** geteilte Engine-Instanz, deren Subject und
Offsets bei jedem Match verändert werden — zwei Worker im selben Detektor
zerstörten sich gegenseitig den Zustand. Damals gemessen: fünf serielle
Läufe ergaben einen identischen SARIF-Hash, dreizehn parallele Läufe
**dreizehn verschiedene Ergebnisse**, mit 40 verlorenen echten Funden und
drei *erfundenen* Befunden der Stufe Error.

Die Lehre daran ist die ältere und die wichtigere: Die ursprüngliche
Zusage „byte-identisch" war nie gemessen worden — der Test dahinter
prüfte nur den Merge-Schritt, nie einen echten Scan. Deshalb stehen in
diesem Abschnitt jetzt Laufzahlen und Hashes statt einer Behauptung.

</details>

---

## Konfigurations-Dateien

Die meisten Einstellungen lassen sich im IDE-Plugin direkt über
**Tools > Optionen > Fremdhersteller > Static Code Analyser** pflegen
(Live-Preview, theme-aware):

![Tools > Optionen-Seite für Static Code Analyser in der Delphi-IDE](docs/OptionsSca.gif)

Dieselben Werte werden in die INI-Dateien unten persistiert — frei
wählbar, was bequemer ist. Alle in `%APPDATA%\StaticCodeAnalyser\`:

| Datei | Inhalt |
|-------|--------|
| `analyser.ini` | Alle Settings — VCS (BaseBranch, git/svn-Pfade), Detektor-Toggles (`UsesCheck`, `IncludeTests`, `AutoDiscoverClasses`), Custom-`LeakyClasses` / `ExcludeLeakyClasses`, Detektor-Schwellwerte, UI-Sprache. Wird beim ersten Start mit selbst-dokumentierten Kommentaren neben jeder Option angelegt |
| `ignore.txt` | Datei-/Verzeichnis-Patterns die NICHT analysiert werden |
| `recent.ini` | Zuletzt verwendete Projektpfade |
| `LeakyClassesDiscover.log` | Output von `AutoDiscoverClasses=1` — gefundene Klassen aufgeteilt in _instantiable_ (haben ctor/dtor oder `Create()`-Aufruf) und _static-only candidates_. Relevante manuell in `LeakyClasses=` von `analyser.ini` übernehmen |
| `StaticCodeAnalyser_scan.log` | Diagnose-Log: welche Datei wie lange gebraucht hat |

### Detektor-Schwellwerte (alle optional, in `[Detectors]`)

| Key | Default | Wirkung |
|-----|---------|---------|
| `LongMethodMaxBodyLines` | 50 | `LongMethod` greift wenn Body-Zeilen UND Statement-Anzahl beide über den Schwellen liegen |
| `LongMethodMaxStatements` | 30 | (sekundäre Schwelle für `LongMethod`) |
| `LongParamListMaxParams` | 5 | `> N` Parameter → Refactoring-Hinweis |
| `DeepNestingMaxDepth` | 4 | `> N` verschachtelte Kontroll-Strukturen |
| `CyclomaticMax` | 10 | McCabe-Komplexität `> N` pro Methode (zählt `if`, `case`-Arm, `for`/`while`/`repeat`, `on`-Handler, `and`/`or`/`xor`) |
| `DuplicateBlockMinLines` | 8 | minimale normalisierte Zeilen-Anzahl für Duplikat-Erkennung |
| `MaxFileMB` | 5 | größere Dateien werden übersprungen (OOM-Schutz bei generiertem Code) |
| `MaxLineLength` | 120 | `TooLongLine` schlägt an, wenn eine Zeile diese Laenge ueberschreitet |
| `MaxCaseBranches` | 10 | `CaseStatementSize` schlägt an, wenn ein `case` so viele Branches hat |
| `MagicNumberTrivials` | `0,1,2,-1,10,100` | Zahlen die NICHT als Magic-Number gemeldet werden |
| `UsesCheck` | 0 | `UnusedUses`-Detektor (default off — produziert ggf. false positives) |
| `IncludeTests` | 0 | `uTest*.pas`, `*_Tests.pas`, `TestProject*.dpr`, `/tests/`-Ordner mit-analysieren |
| `AutoDiscoverClasses` | 0 | Projekt-AST nach Custom-Klassen scannen die `Free` brauchen, automatisch zu `LeakyClasses` ergänzen |
| `LeakyClasses` | _(leer)_ | kommagetrennt — zusätzliche Klassen die getrackt werden sollen |
| `ExcludeLeakyClasses` | _(leer)_ | kommagetrennt — Klassen die NICHT getrackt werden sollen, auch wenn sie in den Defaults stehen |

### Live-Watch (nur IDE-Plugin) — ⚠️ RISKANT

Klick auf **📄 File** im IDE-Plugin aktiviert einen Single-File-Live-Watch
auf genau diese Datei: bei jedem Save (300 ms debounced) und Edit (1000 ms
debounced) laeuft die Analyse fuer DIESE Datei automatisch im Hintergrund-Thread.
Tab-Wechsel auf eine andere Datei aendert nichts; erneuter Klick auf
**📄 File** haengt den Watch um. Bulk-Pfade (**▶ Analyse**,
**Branch-Changes**) deaktivieren den Watch explizit. Es gibt kein INI-Flag dafuer.

> ⚠️ **Risiko Endlosschleife.** Ein Re-Entrancy-Guard lässt höchstens einen
> Watch-Worker zugleich zu, ein Generation-Counter verwirft _späte_
> Ergebnisse. Einen Watchdog und einen Hard-Cap gibt es noch nicht: hängt ein
> Worker, blockiert der Guard weitere Läufe, ohne es zu sagen. Zusätzlich
> kann (Delphi-versionsabhängig) ein Editor-Repaint nach einem Findings-Update
> wieder als `Modified` interpretiert werden — Edit-/Save-Pfad können sich
> dann gegenseitig nachtriggern.

---

## Suppression

Einzelne Befunde im Code unterdrücken:

```pascal
// noinspection MemoryLeak
list := TStringList.Create;

// noinspection NilDeref, DivByZero
DoSomethingRisky;

// noinspection All
// alle Pruefungen fuer die naechste Zeile
```

`// noinspection-file MemoryLeak, NilDeref` schaltet die genannten Regeln
in der ganzen Datei stumm; in einer `.ini`-Datei beginnen die Marker mit
`;`.

Der Name hinter `noinspection` ist der Kind-Name der Regel, wie er im
Profil-Fenster und in [DETECTORS_de.md](DETECTORS_de.md) steht (Single
source of truth ist `KIND_META` in `uSCAConsts.pas`). Gängige Namen:

`MemoryLeak`, `EmptyExcept`, `SQLInjection`, `HardcodedSecret`,
`FormatMismatch`, `FileReadError`, `UnusedUses`, `NilDeref`,
`MissingFinally`, `DivByZero`, `DeadCode`, `LongMethod`, `LongParamList`,
`MagicNumber`, `DuplicateString`, `HardcodedPath`, `DebugOutput`,
`DeepNesting`, `TodoComment`, `EmptyMethod`, `DuplicateBlock`, `All`.

`All` deckt `HardcodedSecret`, `SQLInjection`, `CommandInjection`,
`DfmHardcodedDbCreds`, `DfmSqlFromUserInput`, `InsecureCryptoAlgorithm` und
`UnusedSuppression` nicht ab: diese müssen ausdrücklich genannt werden.

---

## Ownership-Transfer (kein MemoryLeak-Befund)

Folgende Muster werden als Ownership-Übergabe erkannt:

| Muster | Bedeutung |
|--------|-----------|
| `Result := varName` | Funktion gibt Ownership an Aufrufer ab |
| `varName.Parent := winControl` | VCL: TWinControl gibt seine `Controls[]` frei |
| `varName := X.Add(...)` | Borrowed-Return — Item lebt in der `OwnsObjects`-Liste |
| `varName := X.AddChild(...)` | AST-/DOM-Tree: Child gehört dem Parent |
| `varName := X.AddNode(...)` | TTreeView etc. |
| `varName := X.AppendChild(...)` | XML-DOM / IXMLNode |
| `FField := varName` | Var-zu-Feld: Ownership verlässt Method-Scope |
| `FField := varName as ISomething` | Interface-Refcount hält das Objekt am Leben |
| `inherited Create(varName, …)` | Elternkonstruktor übernimmt |
| `TAnyClass.Create(varName, …)` | Anderer Konstruktor übernimmt |
| `Container.Add(varName)` | TObjectList o.ä. übernimmt |
| `Container.Add(key, varName)` | TObjectDictionary übernimmt |
| `Container.AddObject(text, varName)` | TStringList mit Objekten |
| `Container.Insert(i, varName)` | TList.Insert |
| `Container.Push(varName)` | TStack.Push |
| `Container.Enqueue(varName)` | TQueue.Enqueue |

Für **Klassen-Felder** kennt der FieldLeak-Detektor zusätzlich das
Standard-TComponent-Owner-Pattern als kein-Leak:

| Muster | Bedeutung |
|--------|-----------|
| `FField := X.Create(Self)` | TComponent-Owner: `inherited Destroy` ruft `DestroyComponents` |
| `FField := X.Create(AOwner)` | Owner aus Konstruktor-Parameter weitergereicht |
| `FField := X.Create(Owner)` | Owner aus existierendem Feld/Property |

---

## Architektur

```
StaticCodeAnalyserIDE/                 IDE-Expert-Paket; das Release
                                       liefert es als Paketsatz
                                       (SCA.Engine.dpk + SCA.SharedUI.dpk +
                                       StaticCodeAnalyser.IDE.d12.dpk +
                                       reDelphix.d12.dpk)
  uIDEExpert.pas                       Wizard-Registrierung (IOTAMenuWizard)
  uIDEAnalyserForm.pas                 Dockbares Fenster (TFrame) - Hauptshell:
                                       Filter, Stats-Grid, Sort, Export,
                                       Claude-Prompt-Copy, Lifecycle-Sentinel
  uIDELineHighlighter.pas              3 px roter Streifen im IDE-Editor-
                                       Gutter auf der Befund-Zeile
  uIDEMessages.pas                     Hand-off in den IDE-Messages-Tab
  uIDEWatchMode.pas                    Single-File-Live-Watch (Aktuelle Datei)
                                       Save 300 ms / Edit 1000 ms debounced
                                       ⚠️ riskant - s. README
  uIDEEditorIntegration.pas            ToolsAPI-Wrapper: aktuelle .pas-Datei,
                                       Project-Dir, OpenFileAtLine
  uIDEStatusBar.pas                    Drei-Panel-Statusleiste
                                       (Findings / Progress / Mode)
  uIDETheme.pas                        IDE-Theme-Notifier + ApplyTheme-Refresh
  uIDEAnalyseProgress.pas              Busy-State-Controller
                                       (Begin/EndRun, Cancel-Flag)

SCA.Engine/sources/                    Analyse-Engine (geteilt von Standalone, IDE-Plugin und CLI)
  Common/
    uSCAConsts.pas                     TFindingKind + KIND_META Single source
                                       of truth (Sonar-Kategorie-Mapping)
    uMethodd12.pas                     TLeakFinding-Record + Helpers
    uRegExMatches.pas                  Geteilte RegEx-Helpers
    uDetectorUtils.pas                 IsIdentChar, IsWholeWord-Helpers
    uCollectValues.pas                 AST-Literal-Wert-Sammlung

    uAnalyserTypes.pas                 TFindingSeverity-Enum + Konversion
    uLocalization.pas                  Übersetzung (_('…')), liest die .po

  Parsing/
    uLexer.pas                         Tokenizer, Watchdog (200k Token)
    uParser2.pas                       Recursive-Descent-Parser mit
                                       Forward-Progress-Garantie
    uAstNode.pas                       AST mit FindAll/FindFirst-Suche

  Infrastructure/
    uStaticAnalyzer2.pas               Orchestriert ~160 Pascal-Detektoren pro Datei
    uStaticFiles.pas                   Rekursiver Datei-Scan, Tick-Callback,
                                       Cancel-Support, Symlink-Schutz
    uIgnoreList.pas                    ignore.txt + Test-Filter
    uVcsChanges.pas                    Git/SVN-Diff via CreateProcess+Pipe
    uRepoSettings.pas                  analyser.ini (BaseBranch etc.)
    uSuppression.pas                   // noinspection-Marker
    uExport.pas                        JSON / CSV / Jira / Clipboard
    uExportHtml.pas                    HTML-Report der CLI
                                         (--report-html); zugleich Heimat
                                         der geteilten HTML-Helfer
    uFindingsWorkbenchExport.pas       Workbench-Fundbericht (GUI)
    uDetectorInfoExport.pas            Regelkatalog-Seite
    uWorkbenchStyle.pas                Geteiltes CSS + Kopf-Verhalten
                                         (JS) der Workbench-Seiten

  Output/
    uClaudePrompt.pas                  AI-Markdown-Prompt-Generator
    uFixHint.pas                       Vorher/Nachher pro Befund-Typ

  Detectors/
    uLeakDetector2.pas                 MemoryLeak (Local-Var, AST-basiert)
    uFieldLeak.pas                     Class-Field-Leak (Create/Destroy)
    uCodeSmells2.pas                   EmptyExcept
    uSQLInjection.pas                  + uSQLInjectionScore.pas (Scoring)
    uHardcodedSecret.pas, uHardcodedPath.pas
    uFormatMismatch.pas, uUnusedUses.pas
    uNilDeref.pas, uMissingFinally.pas
    uDivByZero.pas, uDeadCode.pas
    uLongMethod.pas, uLongParamList.pas
    uMagicNumbers.pas, uDuplicateString.pas
    uDuplicateBlock.pas
    uDebugOutput.pas, uDeepNesting.pas
    uTodoComment.pas, uEmptyMethod.pas
    uCustomClassDiscovery.pas          AutoDiscoverClasses-Helper
                                       (kein Detektor - speist LeakyClasses)

SCA.SharedUI/sources/                  UI-Teile, die EXE und IDE-Plugin teilen
  uAnalyserPalette.pas                 Zentrale Farb-Konstanten
  uAnalyserTheme.pas                   SeverityBg, SeverityAccent, BlendColor
  uFindingGridRenderer.pas             StringGrid-OnDrawCell-Logik
  uFindingFilter.pas                   Severity/Type/Search-Filter-Pipeline
  uExportMenu.pas                      Export-Dropdown (JSON/CSV/HTML/
                                       Sonar/Jira/Regelkatalog)
  uRecentPaths.pas                     recent.ini-Verwaltung
  uIDEStatsTiles.pas                   Sonar-Style Tile-Reihe Builder
  uIDEHelpPanel.pas                    Rechtes Help-Panel mit Vorher/Nachher,
                                       auto-hide im Docked-Modus

StaticCodeAnalyserForm/sources/        Standalone-Oberfläche
  UI/                                  Formulare, Optionsdialog, Panels
  Console/uConsoleRunner.pas           CLI (--path, --report-*, Exit-Codes)

reDelphix/                             IDE-Paket mit den Code-Aktionen,
                                       s. reDelphix/README.md
```

### Datenfluss

```
Datei → Lexer → Parser2 → AST (TAstNode)
                              │
                              ├── Detektoren nacheinander (try-except pro Detector)
                              │       jeder produziert TLeakFinding
                              │
                              └── TSuppression filtert noinspection-Markierungen
                                          │
                                          └── TObjectList<TLeakFinding>
                                                  │
                                                  └── PopulateFindings →
                                                      Stats-Cards + Grid + Export
```

---

## Performance

Bei einem typischen 1000-Unit-Repo:

| Phase | Pro File | 1000 Files |
|-------|----------|------------|
| Verzeichnis-Scan | — | 1-3 s |
| Lexer | ~5-15 ms | ~10 s |
| Parser2 | ~10-50 ms | ~30 s |
| ~160 Pascal-Detektoren | ~10-60 ms | ~50 s |
| DFM-Parser + 23 DFM-Detektoren (pro `.dfm`) | ~5-20 ms | ~5-10 s |
| Suppression-Sweep | — | <1 s |
| **Gesamt** | **~30-100 ms** | **~60-90 s** |

**Für inkrementelle Re-Scans nur Branch-Änderungen** statt Voll-Scan
benutzen — typisch 200 ms bis 3 s. Siehe [BRANCH_CHANGES_de.md](BRANCH_CHANGES_de.md).

### Robustheit

- **Watchdog**: 200k Token-Limit pro Datei → pathologische Inputs werden
  nach <1 s abgebrochen (statt zu hängen)
- **GuardAdvance**: Forward-Progress-Garantie in allen Outer-Parser-Loops
- **Real-world Delphi-Syntax-Abdeckung**: der Parser handhabt
  `interface`-Typdeklarationen, Generics (`TFoo<T>`, `function Get<T>: T;`),
  `packed record` / `packed class`, lokale `label`-Sektionen,
  `record helper for X` / `class helper for X` und IFDEF-konditionale
  Method-Header, ohne dabei Methodenrümpfe zu verlieren — wichtig für
  real-world Codebases (mORMot2 usw.).
- **`MaxFileMB` (default 5 MB)**: größere Files sofort als `FileError`
  gemeldet. Konfigurierbar in `analyser.ini`. Auch für die Cross-Unit-
  Indizes werden sie nicht gelesen - eine einzelne riesige generierte
  Datei kann den Speicher nicht mehr erschöpfen, bevor der Scan sie erreicht;
  ihre Deklarationen und Referenzen fehlen dann den Cross-Unit-Regeln.
- **Speicher bei großen Ordner-Scans**: die Cross-Unit-Indizes parsen jede
  Datei einmal und geben ihren Syntaxbaum sofort frei; die 32-Bit-Builds
  behalten die Bäume der ersten gescannten Dateien bis etwa 256 MB für den
  Hauptlauf und parsen den Rest neu, die 64-Bit-Builds die aller gescannten
  Dateien. Nur für die Indizes gelesene Dateien (etwa mit `--index-root`)
  behalten keinen. Dateitexte, die nach dem Scan gelesen werden, gehen
  Datei für Datei.
- **MAX_DEPTH = 32**: Symlink-Endlosschleifen-Schutz
- **Cancel jederzeit**: EAbort propagiert sauber durch alle Schichten
- **Pro-Detektor try/except**: ein abstürzender Detektor blockiert
  nicht die anderen 161

---

## Test-Projekte

```
StaticCodeAnalyserForm/tests/
  TestProject.dpr                      DUnitX-Runner
  uTest<Detektorname>.pas              eine Datei je Detektor, insgesamt
                                       284 Dateien — rund 5.770 Tests in
                                       rund 350 Fixtures (im Quelltext
                                       gezählt, nicht aus einem Lauf)
  uTestFindingHelper.pas               gemeinsamer Harness (FindingsOf /
                                       FindingsOfFile / FindingsViaPipeline)
  uTestTAstNode.pas                    AST-Helper-Tests
  uTestPerformance.pas                 Throughput-Benchmarks
                                       (Tokens/ms, Lines/ms)
```

Tests laufen mit DUnitX. Debug- und Release-Bau sind Konsolen-Runner und
erzeugen einen NUnit-XML-Report für CI; nur die Build-Konfiguration
`TestInsight` setzt `TESTINSIGHT`, siehe [HowTo_Tests_de.md](HowTo_Tests_de.md).

Den Harness bewusst wählen: `FindingsOf` treibt die AST-Detektoren,
`FindingsOfFile` ist Pflicht für Detektoren, die Quellzeilen lesen, und
`FindingsViaPipeline` läuft den vollen Produktionsweg samt Profil-,
Severity-, Suppression- und Confidence-Filter — das ist, was ein Nutzer
wirklich sieht.

---

## Voraussetzungen

- Delphi 12 (Athens), Versionen 12.0–12.3 (32-Bit-IDE, BDS 23.0), und
  Delphi 13 (Florence, BDS 37.0) mit **beiden** IDEs, 32- und 64-Bit.
  Delphi 12 hat keine 64-Bit-IDE — es liefert `designide` nur fuer
  Win32, dort laesst sich ein 64-Bit-Entwurfszeitpaket nicht einmal
  bauen. Delphi 11 und
  aelter werden nicht unterstuetzt.
- DUnitX (nur fuer die Testsuite, nicht fuer das Plugin selbst);
  TestInsight optional, nur fuer die Build-Konfiguration `TestInsight` der
  Testprojekte, siehe [HowTo_Tests_de.md](HowTo_Tests_de.md)
- Optional: Git for Windows oder TortoiseSVN **mit** CLI-Tools fuer das
  Branch-Changes-Feature

### Build-Ziele

| Ziel | Win32 | Win64 |
|------|-------|-------|
| **IDE-Plugin** (`StaticCodeAnalyser.IDE.d12.dpk`) | ✅ Pflicht | ✅ **nur unter Delphi 13** — ein Entwurfszeitpaket erbt die Bitness seiner IDE, und nur Delphi 13 hat eine 64-Bit-IDE. Unter Delphi 12 scheitert ein Win64-Bau am fehlenden `designide`; die `.dpk` faengt das mit einer verstaendlichen Meldung ab |
| **Standalone-EXE / CLI** (`StaticCodeAnalyser.d12.dproj`) | ✅ | ✅ |
| **Konsolen-CLI** (`SCA.CLI.dproj`, `SCA.CLI.exe`) | ✅ | ✅ |
| **Test-Suite** (`TestProject.dproj`) | ✅ | ✅ |
| **reDelphix** (`reDelphix.d12.dpk`) | ✅ | ✅ **nur unter Delphi 13**, wie das IDE-Plugin |

Die Standalone-EXE kompiliert sauber sowohl fuer `Win32` als auch
`Win64` — beide Ziele laufen durch dieselbe Detektor-Engine und
liefern dieselben SARIF-/JSON-/CSV-/HTML-Reports. `Win64` waehlst du,
wenn du einen groesseren Heap brauchst (relevant nur bei
Multi-GB-Scans).

`SCA.CLI.exe` ist die Kommandozeile ohne Oberflaeche: ein
Konsolenprogramm mit denselben Schaltern, Exit-Codes und Berichten
wie der CLI-Modus der Standalone-EXE, aber ohne die VCL zu laden.
Gedacht fuer Build-Agenten und Skripte. Wie die Standalone-EXE
braucht sie nach jedem Bau den Stack-Patch auf 32 MB
(`tools\patch-stack-size.ps1`; `tools\package-release.ps1` erledigt
das fuer Releases).

---

## Komponenten-Übersicht

| Komponente | Pfad | Zweck |
|------------|------|-------|
| **Standalone-EXE** | `StaticCodeAnalyserForm/StaticCodeAnalyser.d12.dproj` | Verzeichnis-/Datei-Scan außerhalb der IDE |
| **IDE-Plugin** | `StaticCodeAnalyserIDE/StaticCodeAnalyser.IDE.d12.dpk` (Paketsatz mit `SCA.Engine.dpk` + `SCA.SharedUI.dpk`, im Dev-Bau und im Release derselbe) | Hauptfeature: dockbares Tool-Fenster mit allen Funktionen |
| **reDelphix** | `reDelphix/reDelphix.d12.dpk` (Teil des Paketsatzes, immer mit dem Plugin installiert) | Quick-Fixes und Refactorings im Editor |

Standalone-EXE und IDE-Plugin nutzen die gemeinsame Analyse-Engine in `SCA.Engine/sources/`.

---

## Dokumentation

**[docs/index.md](docs/index.md) ist die Karte** der wichtigsten
Dokumente, gruppiert nach dem, was du gerade vorhast. Die
vier, die du am ehesten brauchst:

| Datei | Inhalt | Wann nachschlagen |
|-------|--------|-------------------|
| [README_de.md](README_de.md) | **Übersichts-Doku** — was das Plugin kann, wie es bedient wird, Architektur, Performance, Suppression, Theme-Integration | Erste Anlaufstelle |
| [EXPORTS_de.md](EXPORTS_de.md) | **Alle Export-Formate** — SARIF, Sonar, HTML, CSV, JSON, Baseline — mit dem Arbeitsablauf, den jedes bedient, und den zugehörigen CLI-Schaltern | Wenn die Funde *raus* sollen: CI-Gate, Code-Review, Ticketsystem, Tabelle |
| [DETECTORS_de.md](DETECTORS_de.md) | **Kanonische Detektor-Liste** — jede Regel mit Status (✅ implementiert / 🟡 teilweise / 🔲 offen), Beschreibung und zuständiger Unit | Wenn du wissen willst welche Regel implementiert ist, was sie genau prüft, oder welcher Detektor als nächstes drankommt |
| [BRANCH_CHANGES_de.md](BRANCH_CHANGES_de.md) | **VCS-/Branch-Changes-Feature** — wie der `Branch-Changes`-Button funktioniert, Git/SVN-Setup, Tortoise-Kompatibilität, `analyser.ini`-Konfiguration, Troubleshooting für Repo-Erkennung | Wenn der Branch-Changes-Button nicht macht was er soll, oder du das VCS-Setup feinjustieren willst |

Je Regel eine Seite (was ein Fund bedeutet und wie man ihn behebt) unter
[docs/rules/](docs/rules/index.md); der Katalog mit den Schweregraden ist
[docs/rules.md](docs/rules.md).

Konvention: `README_de.md` ist breit, die Spezial-Dateien sind tief. Wenn
eine Section in `README_de.md` zu groß wird, wandert sie in eine eigene
Datei (so wie es mit dem Branch-Changes-Teil passiert ist).

---

## Verwandte Projekte & Alternativen

Wer dieses Projekt evaluiert, schaut häufig parallel auf:

- **SonarQube / SonarLint** — breite Sprach-Abdeckung, aber
  **Delphi / Object Pascal wird nicht out-of-the-box unterstützt**.
  Dieses Projekt ist der naheliegendste "Sonar-Feel" für Delphi, ohne
  selbst ein Sonar-Plugin schreiben zu müssen. Gleiche fünf Kategorien
  (Bug / Vulnerability / Security Hotspot / Code Smell / Code
  Duplication), gleiche Quality-Score-Idee, SARIF-Export für GitHub
  Code Scanning.
- **FixInsight** (CodeHealer) — kommerziell, IDE-integriert. Dieses
  Projekt ist eine **freie, Open-Source-FixInsight-Alternative** mit
  vergleichbarer Pascal-Detektor-Abdeckung plus dediziertem DFM-Scanner,
  den FixInsight nicht mitliefert.
- **Pascal Analyzer (PAL)** — kommerziell. Überlappendes Detektor-Set,
  aber keine DFM-aware Checks, kein Claude-AI-Hand-off, kein SARIF.
- **DFMCheck / GExperts DFM-Check** — Single-Purpose-DFM-Linter. Die
  23 DFM-Detektoren in diesem Projekt sind eine Obermenge
  (graph-basierte Cross-Form-Analyse, Repo-weiter Form-Index,
  Pascal-AST-Kopplung).
- **DCC32-Hints/Warnings** — eingebaute Compiler-Diagnostik. Nützlich
  aber begrenzt auf syntaktische und trivial-semantische Checks; keine
  Taxonomie, keine AST-Queries, keine Security-Kategorie.

## Schlagwörter

Delphi statische Code-Analyse, Object Pascal Linter, RAD-Studio-Plugin,
Delphi 12 Athens, Delphi 13 Florence, Delphi-IDE-Plugin, ToolsAPI, DFM-Analyzer,
Formular-Datei-Linter, Pascal AST, SonarQube-Alternative für Delphi,
FixInsight-Alternative, Pascal-Analyzer-Alternative, Delphi
Speicherleck-Detektor, SQL-Injection-Detektor für Delphi, Hardcoded-
Secret-Scanner, Delphi Code-Smell, Delphi Code-Duplication, McCabe-
Komplexität Delphi, SARIF Delphi, Branch-Changes inkrementeller Scan,
Git-Diff Delphi, SVN-Diff Delphi, Claude-AI-Prompt, Delphi-Code-Review-
Automation, TADOQuery-Security, TFDQuery-Security, TClientDataSet-
Provider-Chain, TDataSetProvider-Audit, Master-Detail-Zirkel-Erkennung,
tote Event-Handler erkennen, untranslated Caption Detektor, dxgettext-
Audit, TEdit.Text-SQL-Injection, hardcoded DB-Credentials in DFM,
Pascal Lint CI/CD, GitHub-Actions Delphi SARIF, Pre-Commit-Hook Delphi.

---

## Lizenz

Dieses Projekt steht unter der **MIT-Lizenz** — vollständiger Text in
[LICENSE](LICENSE).

```
Copyright (c) 2026 Nicolas Gerlach
```

Kurz zusammengefasst:

- ✅ Frei nutzbar, kopierbar, modifizierbar, mergen, weiterverteilen und sublizenzieren
- ✅ Auch für kommerzielle Nutzung freigegeben
- ✅ Keine Gewährleistung — Software wird „as is" bereitgestellt
- ℹ️ Copyright-Vermerk und Lizenztext müssen in Kopien oder wesentlichen
  Teilen der Software erhalten bleiben
- ⚠️ Ausgenommen: Der dunkle VCL-Style (`SCADark.vsf`, `sca_styles.RES`) ist ein
  geänderter Embarcadero-Style und bleibt unter den RAD-Studio-Lizenzbedingungen,
  siehe [LICENSE](LICENSE)

---

## Unterstützen

Spenden-Link steht oben am Anfang der README — danke!
