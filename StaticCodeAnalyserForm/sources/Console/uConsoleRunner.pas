unit uConsoleRunner;

// Headless CLI-Mode fuer StaticCodeAnalyser.d12.exe. Nicht-interaktiv, fuer
// CI/CD-Pipelines (GitHub Actions, GitLab CI, Jenkins, lokale
// Pre-Commit-Hooks).
//
// Aufruf-Beispiele:
//   StaticCodeAnalyser.d12.exe --path D:\repo --full --report-sarif sca.sarif
//   StaticCodeAnalyser.d12.exe --path D:\repo --branch --report-sarif sca.sarif
//   StaticCodeAnalyser.d12.exe --file MeineUnit.pas --quiet
//   StaticCodeAnalyser.d12.exe --help
//
// Exit-Code-Konvention (klassisch fuer SCA-Tools):
//   0  = keine Findings (clean)
//   1  = nur Hints
//   2  = mindestens 1 Warning (keine Errors)
//   3  = mindestens 1 Error
//   4  = mindestens 1 Read-Error (Parser-/IO-Fehler)
//   99 = Tool-Fehler (Args ungueltig, Pfad fehlt, unbekanntes Profil,
//        VCS-Fehler bei --diff/--branch, Speicher erschoepft, ...)
//
// Die Rangleiter 1-3 gewinnt gegen 4: ein Lauf mit Errors UND Lesefehlern
// meldet 3. --fail-on darf einen Lauf mit Lesefehlern aber nicht auf 0
// druecken - herabgestuft wird dort auf 4 statt auf 0, sonst meldet die
// Pipeline gruen fuer einen Scan, der Teile des Baums nie gesehen hat.
// Einzige Ausnahme: --fail-on none bedeutet ausdruecklich "nie scheitern"
// und bleibt 0 (Nutzerentscheid 2026-08-08).
//
// Ist der Aufrufer in einem reinen Console-Kontext entstanden (kein
// Terminal angehaengt), schreibt der Runner trotzdem ueber WriteLn -
// fuer Pipe-Redirection und Log-Files reicht das.

interface

uses
  System.Classes, System.SysUtils, System.Generics.Collections,
  uSCAConsts,   // TSourceDialect (AutoDialektFuerDatei, D5)
  uMethodd12;

type
  // Ergebnis des CLI-Runs - der Caller (.dpr) ruebergibt das an Halt().
  TCliExitCode = (
    cecClean        = 0,
    cecHints        = 1,
    cecWarnings     = 2,
    cecErrors       = 3,
    cecReadErrors   = 4,
    cecToolError    = 99
  );

  // Geparste Args. Public damit Tests die Parse-Logik isoliert ansprechen
  // koennen (kein Run-Side-Effect).
  TCliArgs = record
    Help          : Boolean;        // --help / -h / -?
    ShowVersion   : Boolean;        // --version
    Path          : string;         // --path <dir>
    SingleFile    : string;         // --file <path>
    // ---- Scan-Scope-Variation (Konzept_ScanScope_2026-07-20) ----
    ProjectFile   : string;         // --project <file.dproj>        DCCReference-Liste
    GroupFile     : string;         // --project-group <file.groupproj>  Union aller Projekte
    IndexRoot     : string;         // --index-root <dir>  Cross-Unit-Index-Superset
                                    //   (mit --project/--project-group/--branch/--diff)
    Full          : Boolean;        // --full      (rekursiv ab Path)
    Branch        : Boolean;        // --branch    (nur VCS-geaenderte)
    Diff          : string;         // --diff <sha1>..<sha2>  PR-Review-Mode
    ReportSarif   : string;         // --report-sarif <out.sarif>
    // --sarif-editor-help: properties.editorHelp im SARIF (Editorhilfen
    // der Regel aus dem Katalog, Nico 2026-10-28). Voreinstellung AUS -
    // ohne den Schalter bleibt das SARIF byte-gleich zum Stand davor.
    SarifEditorHelp : Boolean;
    ReportHtml    : string;         // --report-html  <out.html>  Self-contained Code-Review-Report
    HtmlMaxRows   : string;         // --html-max-rows <n>  Zeilendeckel des HTML-Berichts
                                    //   leer = Voreinstellung (20.000), 0 = unbegrenzt
    // --html-no-editor-help: der HTML-Bericht zeigt die Editorhilfen der
    // Regeln NICHT (Nico 2026-10-29: Voreinstellung AN, s.
    // THtmlReportOptions.EditorHelp - der Schalter schaltet ab).
    HtmlNoEditorHelp : Boolean;
    // CSV und JSON gab es bis 2026-08-08 NUR im GUI-Exportmenue -
    // ausgerechnet die zwei Formate, zu denen man in einem Skript
    // greift (Excel, Ticket-Automatisierung), waren die einzigen, die
    // man nicht skripten konnte. Die Writer existierten laengst.
    ReportCsv     : string;         // --report-csv   <out.csv>
    ReportJson    : string;         // --report-json  <out.json>
    Quiet         : Boolean;        // --quiet
    BaseDir       : string;         // --base-dir <dir>  (fuer relative Pfade
                                    //   im SARIF; default = Path)
    CustomRules   : string;         // --custom-rules <analyser-rules.yml>
    Profile       : string;         // --profile <name>         (siehe sca-rules.json)
    Dialect       : string;         // --dialect delphi|fpc     ('' = nicht angegeben ->
                                    // Engine-Default dlDelphi; String statt Enum, damit
                                    // 'nicht angegeben' von 'explizit delphi' unter-
                                    // scheidbar bleibt - Profile-Muster, wichtig sobald
                                    // in A6 der ini-Schluessel dazukommt)
    MinSeverity   : string;         // --min-severity hint|warning|error
    // ---- Baseline / CI-Exit-Codes ----
    Baseline      : string;         // --baseline <file.json>     filter known findings
    WriteBaseline : string;         // --write-baseline <file.json|auto>  snapshot for future runs
    BaselineScan  : string;         // --baseline-scan y|n  (.sca-Aufloesung + harter Fehler)
    // --baseline-path-fingerprint y|n: Relativpfad statt blossem Dateinamen
    // im Fingerprint. Bis 2026-08-08 gab es das NUR in der analyser.ini und
    // damit nicht in CI - obwohl genau dort der Schaden entsteht: eine
    // Baseline aus einem Unterordner unterdrueckt gleichnamige Units in
    // ALLEN anderen Ordnern mit (nachgemessen: 4-Eintrag-Baseline aus
    // alpha\ verschluckte samtliche Funde in beta\, inklusive einer
    // SQL-Injection, die nie jemand geprueft hatte).
    BaselinePathFp : string;
    FailOn        : string;         // --fail-on=error|warning|hint|none  (default: graded)
    // ---- Sonar-Export ----
    SonarExport   : string;         // --sonar-export <out.json>  Generic Issue Format
    // --sonar-keep-downgraded: herabgestufte Funde trotzdem exportieren.
    // Voreinstellung False - Begruendung im Kopf von uExportSonarGeneric,
    // kurz: Sonar kennt keine Severity je Fund, ein herabgestufter Fund
    // kaeme dort in voller Katalog-Schwere an und risse das Quality Gate.
    SonarKeepDowngraded : Boolean;
    // ---- Perf Stufe 2 (2026-07-25) ----
    Parallel      : Boolean;        // --parallel                 Per-File-Parallelisierung (opt-in;
                                    //   faellt bei AutoDiscovery/Custom-Rules/--time-detectors still
                                    //   auf seriell zurueck - Gate in uStaticAnalyzer2)
    ParallelWorkers : string;       // --parallel-workers <n>     Worker-Anzahl (0/leer = auto)
    // ---- Perf-Diagnostik ----
    TimeDetectors : Boolean;        // --time-detectors           pro-Detektor-Timing-Tabelle nach Scan
    GateStats : Boolean;            // --gate-stats               Trefferzahl je FP-Gate nach Scan
    TimeDetectorsOut : string;      // --time-detectors-out <file> schreibt die Markdown-Tabelle in
                                    //   die angegebene Datei (zusaetzlich zu/statt stdout). Pflicht
                                    //   wenn man die Tabelle als Datei archivieren will (stdout-Pipes
                                    //   funktionieren seit 2026-07-05 ebenfalls, s. dpr-Redirect-Support).
    // ---- Telemetrie (C.5) ----
    TelemetryCsv  : string;         // --telemetry-csv <file>     suppression-marker-hits als CSV ausgeben
    // ---- Findings-Filter ----
    HideTestFixtures : Boolean;     // --hide-test-fixtures       drop findings aus uTest*/Sample/Demo-Files
    HideTestExplicit : Boolean;     // True wenn HideTestFixtures vom User explizit gesetzt wurde
                                    //   (Auto-Default je nach Profile sonst).
    // ---- A.5 IFDEF-Awareness (Phase 1b-Wiring) ----
    IfdefAware    : Boolean;        // --ifdef-aware              explizite Form des Ein-Zweig-
                                    //   Defaults (seit 05.09.2026 ohnehin an; dokumentierender No-Op)
                                    //   wo X NICHT im IfdefDefines-Set steht
    NoIfdefAware  : Boolean;        // --no-ifdef-aware           Doppelzweig-Sicht: alle Branches
                                    //   parsen (Opt-Out vom Ein-Zweig-Default; gewinnt immer)
    IfdefDefines  : string;         // --define X[,Y,Z]           Comma-separated Defines
                                    //   (mehrfach --define X erlaubt - akkumuliert)
    InclDefines   : Boolean;        // --include-defines          explizite Form des Defaults
                                    //   (seit 06.09.2026 ohnehin an; dokumentierender No-Op)
    NoInclDefines : Boolean;        // --no-include-defines       Include-blind scannen
                                    //   (Opt-Out vom Default; gewinnt immer)
    ParseError    : string;         // nicht-leer wenn Args invalid
  end;

  TConsoleRunner = class
  public
    // Parsing-Layer - testbar ohne IO. ParamStr/ParamCount-Wrapper:
    // die Tests koennen ein eigenes string-Array uebergeben.
    class function ParseArgs(const Args: array of string): TCliArgs; static;
    class function ParseSysArgs: TCliArgs; static;

    // Run-Layer. Liefert den Exit-Code fuer Halt(). KEINE Exceptions
    // nach aussen - alles wird auf stderr geloggt + Exit-Code gesetzt.
    class function Run(const Args: TCliArgs): Integer; static;

    // Hauptentry vom .dpr - kombiniert Parse + Run, fuer den haeufigen
    // Fall ohne Test-Mocks.
    class function RunFromCmdLine: Integer; static;

    // Die beiden folgenden sind public, damit Tests sie ohne einen
    // kompletten Run mit echten Dateien pruefen koennen. Der Exit-Code
    // ist die Schnittstelle zur CI - er gehoert unter Test.
    class function CalcExitCode(const Findings: TObjectList<TLeakFinding>): Integer; static;
    // Gemeinsame Severity-Klassifikation fuer WriteSummary + CalcExitCode
    // (2026-07-04 dedupliziert). fkFileReadError zaehlt IMMER als ReadError,
    // unabhaengig von seiner Severity - nie in Errors/Warnings/Hints.
    class procedure CountBySeverity(const Findings: TObjectList<TLeakFinding>;
      out Errors, Warnings, Hints, ReadErrors: Integer); static;
    // Zusatzzeile zur 'Tool error'-Meldung auf stderr fuer eine Ausnahme der
    // Klasse AClass ('' = keine). Public fuer die Tests (Review-Runde
    // 2026-11-14, m13): beim Speicher-Abbruch der Ausweg - je Bitbreite,
    // der 64-Bit-Build empfahl bis dahin sich selbst.
    class function ToolErrorHint(AClass: TClass): string; static;
    // E4c (Review m4, 2026-11-14): zweite Zusatzzeile, wenn der Abbruch eine
    // gescheiterte Thread-Erzeugung des Parallelpfads war - dort ist der
    // naechste Ausweg, weniger Worker zu nehmen ('' sonst). Public fuer die
    // Tests.
    class function ParallelThreadHint(E: TObject; AParallel: Boolean): string; static;
    // S2 (2026-12-16): Zusatzzeile, wenn der Abbruch auf beschaedigten
    // Speicher deutet (uCrashDiag.IsMemoryCorruptionFault: AV auf hoher
    // Adresse, ungueltiger Zeiger, privilegierter Befehl) - KEIN Speicher-
    // erschoepft-Hinweis, sondern Bitte um Meldung samt SCA_CRASH_STACK
    // ('' sonst). Public fuer die Tests.
    class function MemoryCorruptionHint(E: TObject): string; static;
  private
    class procedure WriteHelp; static;
    class procedure WriteVersion; static;
    // Die Zusatzzeilen zur 'Tool error'-Meldung auf stderr (ToolErrorHint,
    // ParallelThreadHint, MemoryCorruptionHint).
    class procedure WriteToolErrorHints(E: Exception; AParallel: Boolean); static;
    class procedure WriteSummary(const Findings: TObjectList<TLeakFinding>;
      Quiet: Boolean); static;
  end;

// Exit-Code-Politik von --fail-on. In der interface-Sektion, damit die
// Tests sie ohne Run-Seiteneffekt aufrufen koennen.
//   Raw        - der Code aus CalcExitCode (Rangleiter 0-4)
//   FailOn     - der Wert von --fail-on
//   ReadErrors - Anzahl der Dateien, die der Lauf nicht lesen konnte.
//                Bewusst die Zahl und kein Boolean: am Aufrufer steht dann
//                der Zaehler aus CountBySeverity statt eines nichtssagenden
//                True/False.
function ApplyFailOnPolicy(Raw: Integer; const FailOn: string;
  ReadErrors: Integer): Integer;

// Scanwurzel fuer den Test-Fixture-Filter - Blocker-Fix (Audit
// Fundbewegend 2026-09-15, Posten 1): in --file/--project/
// --project-group ist Args.Path per Exklusivitaetsregel leer, und ohne
// Anker prueft IsTestFixturePath den ABSOLUTEN Pfad als Substring - ein
// explizit benanntes Ziel unter .../tests/... wurde damit komplett
// leergefiltert (Minimalpaar an der Exe: --path 5 Funde, --file 0).
// Der Anker ist das Verzeichnis des benannten Ziels; Fixture-Muster
// zaehlen nur UNTERHALB - exakt die --path-Semantik auf dasselbe
// Verzeichnis. --diff/--branch/--vcs behalten mit '' das dokumentierte
// Alt-Verhalten (Repo-CWD-Laeufe, nicht Teil des vermessenen Postens).
// In der interface-Sektion aus demselben Grund wie ApplyFailOnPolicy:
// testbar ohne Run-Seiteneffekt.
function FixtureFilterAnker(const Args: TCliArgs): string;

// Projektwurzel fuer die Projekt-Profile (<Wurzel>\.sca\profiles.json,
// Nico-Entscheid 2026-11-07): --path, sonst der Ordner von --project,
// --project-group bzw. --file - dieselbe Kaskade wie FixtureFilterAnker
// (--diff und --branch verlangen --path, ParseArgs). Ohne Scan-Ziel ''
// = keine Projekt-Profile. Run
// reicht das Ergebnis vor der ProfilPruefung an TRuleCatalog.
// UseProjectRoot weiter - ein Projekt-Profil muss bekannt sein, bevor
// die Pruefung einen unbekannten Namen mit Exit 99 abweist. In der
// interface-Sektion aus demselben Grund wie ApplyFailOnPolicy: testbar
// ohne Run.
function ProjektProfilWurzel(const Args: TCliArgs): string;

// Verzeichnis, gegen das [Baseline] File= aufgeloest wird (Vertrag an der
// Implementierung). AProjOrGroup ist die Gruppe, sonst das Projekt des
// Laufs. In der interface-Sektion aus demselben Grund wie
// ApplyFailOnPolicy: die Wirts-Regel "Projekt, sonst Scan-Wurzel, sonst
// leer" ist testbar ohne Run (Review Woche G02-07).
function BaselineConfigDir(const Args: TCliArgs;
  const AProjOrGroup: string): string;

// Stack-Reserve aus dem PE-Header von AExePath in MB; 0 wenn die Datei
// kein lesbarer PE ist. Steht im Interface, damit der Wachposten
// testbar bleibt (gleiche Begruendung wie bei ApplyFailOnPolicy) - der
// Vertrag ist an synthetischen PE32- und PE32+-Koepfen gepinnt.
function PeStackReserveMB(const AExePath: string): Integer;

// Ob der Lauf den opt-in UnusedUses-Detektor (SCA007) faehrt.
// Recall-Fix 2026-09-19 (G13-Befund 15.09., Kette im Kopf von
// uUnusedUses): der CLI setzte Req.UsesCheck NIE - damit war der
// ini-Schalter [Detectors] UsesCheck dort wirkungslos (Doku verspricht
// ihn an vier Stellen), und das Profil 'strict' ("alle + opt-in
// Detektoren", uRepoSettings) lieferte SCA007 trotzdem nie.
//   AIniUsesCheck - Settings.UsesCheck ([Detectors] UsesCheck)
//   AProfil       - das EFFEKTIVE Profil (Settings.Profile traegt zum
//                   Aufrufzeitpunkt bereits die --profile-Praezedenz)
// In der interface-Sektion aus demselben Grund wie ApplyFailOnPolicy:
// testbar ohne Run-Seiteneffekt.
function EffektiverUsesCheck(AIniUsesCheck: Boolean;
  const AProfil: string): Boolean;

// Zahl der Regeln, die die Engine fuer das Profil AProfil faehrt - die
// Zahl der Startzeile "Rule-set: ... N rules active". AProfil ist
// Settings.Profile (INI-Wert, von --profile ueberschrieben); leer heisst
// dort 'default' (TRepoSettings.EffectiveProfileName, dieselbe Regel wie
// ApplyDetectorThresholds). Bis 2026-11-04 zaehlte die Zeile
// TRuleCatalog.GetProfile('') = AllKinds: 205 statt der 197, die
// tatsaechlich liefen. Unbekannte Namen zaehlen wie in der Engine
// AllKinds (die Startzeile erreicht der CLI mit einem unbekannten Namen
// seit 2026-11-04 nicht mehr, s. ProfilPruefung). Ohne UsesCheck-Gate
// und Konfidenzfilter - die Zeile nennt das Profil, nicht die Fundmenge. In der interface-Sektion aus
// demselben Grund wie ApplyFailOnPolicy: testbar ohne Run.
function AktiveRegelAnzahl(const AProfil: string): Integer;

// Pruefung des effektiven Profils VOR dem Scan (Nico-Entscheid
// 2026-11-04). Bis dahin lief ein vertipptes Profil - aus --profile wie
// aus [Rules] Profile der analyser.ini - STILL mit allen Detektoren
// (TRuleCatalog.GetProfile faellt auf AllKinds zurueck): ein CI-Lauf mit
// '--profile secuirty' fuhr 205 Regeln statt der Sicherheitsregeln und
// meldete einen anderen Exit-Code, ohne dass irgendwo ein Fehler stand.
// Jetzt ist das ein Aufruffehler wie '--fail-on warnings' oder eine
// fehlende --baseline: Exit 99, Meldung auf stderr, kein Bericht.
//   AProfil  - Settings.Profile NACH der --profile-Praezedenz
//   AQuelle  - woher der Name kam, fuer die Meldung ('--profile' bzw. die
//              analyser.ini mit Pfad)
//   AMeldung - '' bei bekanntem Profil, sonst die Zeilen fuer stderr
//              (Name, Quelle, bekannte Profile, Ablage von profiles.json,
//              mit gesetzter Projektwurzel auch die der Projektdatei)
// Liefert 0 (weiter) oder 99 (cecToolError, Abbruch). Bekannt heisst:
// IsKnownProfile der Facade - eingebaute UND eigene Profile aus
// profiles.json UND die Projekt-Profile der Wurzel, die Run vorher an
// TRuleCatalog.UseProjectRoot gibt; Gross-/Kleinschreibung und aeusserer Leerraum egal, ''
// bekannt (leer heisst 'default', TRepoSettings.EffectiveProfileName).
// In der interface-Sektion aus demselben Grund wie ApplyFailOnPolicy:
// testbar ohne Run, der die echte analyser.ini unter %APPDATA% laedt.
function ProfilPruefung(const AProfil, AQuelle: string;
  out AMeldung: string): Integer;

// dlAuto V2 (D5, 2026-09-19; Zuschnitt Konzept_DlAutoV2): Dialekt-
// Verdikt fuer EINE Datei - Aufwaertssuche vom Dateiverzeichnis bis
// einschliesslich AWurzel, die erste Ebene mit Projektdateien
// entscheidet (Tie-Break Delphi wie in ErmittleAutoDialekt, aber OHNE
// je-Datei-stderr - den Mischbaum-Hinweis gibt die Wurzel-Aufloesung
// einmal); ohne Fund gilt AWurzelVerdikt. Der Wurzel-Fallback ist die
// Antwort auf den Messbefund der V2-Vermessung: im Lazarus-Baum haben
// 45 % der Dateien KEINE Projektdatei aufwaerts (lcl/, components/).
// ADirCache memoisiert das Verdikt je Verzeichnis (ein Korpus-Lauf
// fragt zehntausende Dateien in wenigen tausend Verzeichnissen).
// In der interface-Sektion: testbar ohne Run (Temp-Baum-Harness).
function AutoDialektFuerDatei(const ADateiPfad, AWurzel: string;
  AWurzelVerdikt: TSourceDialect;
  ADirCache: TDictionary<string, TSourceDialect>): TSourceDialect;

// Zeilen der --time-detectors-Tabelle (Markdown), Timing-Format 2 (seit
// 2026-10-25). ATimings = gDetectorTimings: je Detektor (Summe Ticks,
// Aufrufe); AFrequency = Ticks je Sekunde (TStopwatch.Frequency). Spalten
// wie Format 1, Zahlen jetzt mit Punkt (invariant, frueher ganze ms bzw.
// Landes-Dezimalzeichen): Total ms 3, Avg ms 4 Nachkommastellen. Am Ende
// die Kennzeile 'Timing format: 2 ...' fuer Leser (tools/perf_ab.py).
// Sortiert nach Ticks absteigend, bei Gleichstand nach Name.
// nil/leer -> leere Liste. Reine Funktion (Tests: uTestDetectorTimings);
// der Aufrufer gibt die Liste frei.
function BuildDetectorTimingsLines(
  ATimings: TDictionary<string, TPair<Int64, Integer>>;
  AFrequency: Int64): TStringList;

implementation

// noinspection-file BeginEndRequired, CanBeClassMethod, ConsecutiveSection, DebugOutput, ExceptOnException, GroupedDeclaration, IfElseBegin, InsecureCryptoAlgorithm, NestedRoutine, StringConcatInLoop, TooLongLine, UnsortedUses, UnusedLocalVar, UnusedPublicMember
// DebugOutput: WriteLn IST das CLI-Output-Medium dieses Console-Runners (by design).
// InsecureCryptoAlgorithm: 'sha1..sha2' im Hilfetext ist ein Git-Ref-Beispiel, keine Krypto.
// CLI-Top-Level: outer except E: Exception fuer "non-zero exit + error msg"
// statt Crash mit stack-trace. Idiomatisch fuer Console-Apps.

uses
  System.IOUtils, System.Math,
  System.Generics.Defaults,           // TComparer fuer Detector-Timings-Sort
  System.Diagnostics,                 // TStopwatch.Frequency (Detector-Timings in Ticks)
  uStaticAnalyzer2, uVcsChanges, uRepoSettings, uEngineApi,   // uSCAConsts seit D5 im interface-uses
  uStaticFiles,                       // ScanDialect/TryGetAllPasFiles (dlAuto V2, D5)
  uExportSARIF, uExportHtml, uExport, uCustomRuleDetector,
  uExportSonarGeneric,
  uDetectorUtils,                     // TDetectorUtils.IsTestFixturePath
  uRuleCatalog,                       // TRuleCatalog.GetProfile fuer die Startzeile
  uBaseline,
  uSuppressionTelemetry,              // C.5 Telemetrie
  uGateStats,                         // --gate-stats: gGateHits / GateStatsReport
  uCrashDiag,                         // IsMemoryExhaustion (E4c), IsMemoryCorruptionFault (S2) - Hinweise
  uLexer;                             // A.5 Phase 1b-Wiring: gLexerIfdefSkipEnabled etc.

// Liest die Stack-Reserve aus dem PE-Header von AExePath (in MB),
// 0 wenn der Header nicht lesbar ist. Der Wachposten ruft sie mit
// ParamStr(0); der Parameter existiert, damit sie testbar ist.
//
// WARUM DAS HIER STEHT (Messung 2026-09-12): Delphi ignoriert
// $MAXSTACKSIZE und <DCC_MaxStackSize>; die Reserve muss nach JEDEM
// Build per tools/patch-stack-size.ps1 gesetzt werden. Passiert das
// nicht, sprengen die rekursiven AST-Walks bei tief verschachteltem
// Real-World-Code den 1-MB-Default - und der Ausfall wird als
// DATEI-LESEFEHLER verbucht, der Lauf sieht erfolgreich aus.
//
// Gemessen an mORMot2 (dieselbe Binaerdatei, nur das PE-Feld anders):
//   1 MB : 62 Errors / 2390 Warnings / 25611 Hints / 1 Read Error
//  32 MB : 117 Errors / 4503 Warnings / 45294 Hints / 0 Read Errors
// Der ungepatchte Lauf verliert also rund 44 % der Funde. Genau so ist
// 2026-08-02 v0.9.10 ungepatcht ins Release gegangen - der Patch stand
// nirgends im Ablauf, nur im Gedaechtnis. Diese Warnung macht ihn
// sichtbar, bevor jemand einer stillen Messung traut.
function PeStackReserveMB(const AExePath: string): Integer;
const
  // Offset der SizeOfStackReserve im Optional-Header, identisch fuer
  // PE32 und PE32+ (nur die Breite unterscheidet sich) - dieselbe
  // Rechnung wie in tools/patch-stack-size.ps1.
  OPT_HEADER_OFFSET   = $18;
  STACK_RESERVE_DELTA = $48;
  MAGIC_PE32PLUS      = $20B;
var
  Stream : TFileStream;
  PeOfs  : Integer;
  Magic  : Word;
  R32    : Cardinal;
  R64    : UInt64;
begin
  // Kein Default-0 vorweg: der if/else unten belegt Result auf jedem
  // Erfolgspfad, der except-Zweig auf jedem Fehlerpfad. Ein
  // vorgezogenes 'Result := 0' waere toter Code - der Compiler sagt
  // das auch (H2077, dcc64-Lauf 2026-09-13).
  try
    Stream := TFileStream.Create(AExePath, fmOpenRead or fmShareDenyNone);
    try
      Stream.Position := $3C;
      Stream.ReadBuffer(PeOfs, SizeOf(PeOfs));
      Stream.Position := PeOfs + OPT_HEADER_OFFSET;
      Stream.ReadBuffer(Magic, SizeOf(Magic));
      Stream.Position := PeOfs + OPT_HEADER_OFFSET + STACK_RESERVE_DELTA;
      if Magic = MAGIC_PE32PLUS then
      begin
        Stream.ReadBuffer(R64, SizeOf(R64));
        Result := Integer(R64 div (1024 * 1024));
      end
      else
      begin
        Stream.ReadBuffer(R32, SizeOf(R32));
        Result := Integer(R32 div (1024 * 1024));
      end;
    finally
      Stream.Free;
    end;
  // Breit mit Absicht: das hier ist eine DIAGNOSE. Ein gesperrter,
  // verschobener oder exotisch gelayouteter PE-Header darf den
  // Analyse-Lauf nicht kosten - im Zweifel schweigt der Wachposten
  // (Result = 0 unterdrueckt die Warnung) statt zu stoeren.
  except
    // noinspection ExceptionTooGeneral
    on E: Exception do
      Result := 0;
  end;
end;

// Warnt auf stderr, wenn die Reserve unter der Projektschwelle liegt.
// stderr BEWUSST auch bei --quiet: --quiet unterdrueckt Funde, nicht
// die Aussage 'dieser Lauf ist moeglicherweise unvollstaendig'.
{$IFDEF MSWINDOWS}
procedure WarnBeiKleinemStack;
const
  MIN_STACK_MB = 32;
var
  MB : Integer;
begin
  MB := PeStackReserveMB(ParamStr(0));
  if (MB <= 0) or (MB >= MIN_STACK_MB) then Exit;
  WriteLn(ErrOutput, Format(
    'WARNING: stack reserve is %d MB (expected >= %d MB). Deep recursive ' +
    'walks can overflow and are booked as read errors - findings may be ' +
    'MISSING without an obvious failure.', [MB, MIN_STACK_MB]));
  WriteLn(ErrOutput,
    '         Fix: tools\patch-stack-size.ps1 "<this exe>"  ' +
    '(the patch is reset by every build).');
end;
{$ELSE}
// POSIX (Linux-CLI, 2026-11-29): kein PE-Header - die Grenze ist das
// Soft-Limit RLIMIT_STACK (ulimit -s). Endlich gesetzt nimmt glibc es auch
// als Standard-Stack neuer Threads, die TTask-Worker erben es also. Bei
// "unlimited" bekommen neue Threads dagegen nur ARCH_STACK_DEFAULT_SIZE
// (x86-64: 2 MiB) - Delphi setzt unter POSIX keine eigene Groesse
// (BeginThread mit nil-Attribut). Dann ebenfalls warnen (Review m1).
//
// Posix.SysResource gibt es in der Delphi-RTL nicht (Review M1) - die
// Deklaration steht hier, im Layout von Linux x86-64 (rlim_t = unsigned
// long, 64 Bit; RLIMIT_STACK = 3). VORBEHALT: ungeprueft; fuer andere
// POSIX-Ziele (macOS) gelten andere Werte.
type
  TScaRLimit = record
    rlim_cur : UInt64;
    rlim_max : UInt64;
  end;

const
  SCA_RLIMIT_STACK  = 3;
  SCA_RLIM_INFINITY = UInt64($FFFFFFFFFFFFFFFF);

function sca_getrlimit(AResource: Integer; var ALim: TScaRLimit): Integer; cdecl;
  external 'libc.so.6' name 'getrlimit';

procedure WarnBeiKleinemStack;
const
  MIN_STACK_MB = 32;
var
  Lim : TScaRLimit;
  MB  : Int64;
begin
  if sca_getrlimit(SCA_RLIMIT_STACK, Lim) <> 0 then Exit;
  if Lim.rlim_cur = SCA_RLIM_INFINITY then
  begin
    WriteLn(ErrOutput,
      'WARNING: stack limit is "unlimited" - new threads then get only 2 MB, ' +
      'so --parallel workers can overflow and findings may be MISSING ' +
      'without an obvious failure.');
    WriteLn(ErrOutput,
      '         Fix: ulimit -s 32768  (Docker: --ulimit stack=33554432).');
    Exit;
  end;
  MB := Int64(Lim.rlim_cur div (1024 * 1024));
  if MB >= MIN_STACK_MB then Exit;
  WriteLn(ErrOutput, Format(
    'WARNING: stack reserve is %d MB (expected >= %d MB). Deep recursive ' +
    'walks can overflow and are booked as read errors - findings may be ' +
    'MISSING without an obvious failure.', [MB, MIN_STACK_MB]));
  WriteLn(ErrOutput,
    '         Fix: ulimit -s 32768  (Docker: --ulimit stack=33554432).');
end;
{$ENDIF}

const
  // Bis zu so vielen gefilterten Dateien werden die Namen genannt; darueber
  // nur die Anzahl. Sechs passen in eine Zeile, ohne die Ausgabe zu
  // sprengen - mehr liest ohnehin niemand.
  MAX_NAMED_FIXTURE_FILES = 6;

  // SCA_VERSION kommt aus uSCAConsts (Single-Source-of-Truth). Bis 0.9.8
  // stand hier eine zweite, hart kodierte Kopie: ein Versionssprung in
  // uSCAConsts liess die CLI weiter die alte Nummer melden - in --version,
  // im Banner UND im SARIF-Tool-Block.
  SCA_TOOLNAME = 'StaticCodeAnalyser';

{ ---- Args-Parser ---- }

// Schalter, die KEINEN Wert nehmen.
//
// WOZU: die '='-Zerlegung in ParseArgs laeuft ueber ALLE Argumente, auch
// ueber die reinen Boolean-Schalter. '--full=false' wurde bis 08.09. in
// '--full' und ein stillschweigend verworfenes 'false' zerlegt - der
// Schalter ging also auf TRUE. Der Aufrufer bekam exakt das Gegenteil
// dessen, was er geschrieben hat, ohne jeden Hinweis (Modul-Codereview,
// MAJOR). Mit dieser Liste wird daraus ein Parse-Fehler.
//
// VOLLZAEHLIGKEIT: die Liste ist nicht abgetippt, sondern maschinell aus
// dem if-else-Baum unten gezogen (alle Zweige ohne GetValue-Aufruf).
// tools/cli_schalter_gate.py wiederholt diese Ableitung und schlaegt an,
// sobald ein neuer Boolean-Schalter dazukommt, ohne hier einzutragen -
// sonst waere die Liste in drei Monaten wieder unvollstaendig.
const
  CLI_SCHALTER_OHNE_WERT: array[0..19] of string = (
    '--branch', '--full', '--gate-stats', '--help', '--hide-test-fixtures',
    '--html-no-editor-help', '--ifdef-aware', '--include-defines', '--no-ifdef-aware',
    '--no-include-defines', '--parallel', '--quiet', '--sarif-editor-help',
    '--show-test-fixtures', '--sonar-keep-downgraded',
    '--time-detectors', '--version', '-?', '-h', '/?');

function IstSchalterOhneWert(const AName: string): Boolean;
var
  S : string;
begin
  for S in CLI_SCHALTER_OHNE_WERT do
    if AName = S then
      Exit(True);
  Result := False;
end;

class function TConsoleRunner.ParseArgs(const Args: array of string): TCliArgs;
// Akzeptiert sowohl "--key value" als auch "--key=value".
//
// Boolean-Switches haben kein Value - und ein Value daran ist seit dem
// 08.09. ein harter Parse-Fehler, kein stilles Verwerfen mehr. Welche
// Switches das sind und warum, steht an CLI_SCHALTER_OHNE_WERT direkt
// ueber dieser Routine.
var
  i      : Integer;
  A, V   : string;
  EqPos  : Integer;
  // HasVal (outer) wird im outer-Body initialisiert bevor GetValue
  // aufgerufen wird; FP des Nested-Closure-Pattern.
  HasVal : Boolean;
  Errored: Boolean;

  // Holt den Value-String fuer den aktuellen Switch und schreibt ihn in
  // Target. Liefert True bei Erfolg; bei Fehlschlag werden ParseError +
  // Errored-Flag gesetzt. Caller bricht ueber Errored ab.
  procedure GetValue(var Target: string; const SwitchName: string);
  begin
    if HasVal then begin Target := V; Exit; end;
    // i (outer) wird im outer-Body in der Switch-Schleife initialisiert
    // bevor GetValue aufgerufen wird; FP des Nested-Closure-Pattern.
    if i + 1 > High(Args) then
    begin
      Result.ParseError := Format('%s braucht einen Wert', [SwitchName]);
      Errored := True;
      Exit;
    end;
    Inc(i);
    Target := Args[i];
  end;

begin
  // Defaults: alle Felder sind Zero-Value (False / '' / 0) - Default()
  // initialisiert den kompletten Record, inkl. der Felder die der alte
  // explizite Block nicht abdeckte (Diff, FailOn, IfdefAware, ...).
  // 2026-07-04 konsolidiert; Nicht-Zero-Defaults gibt es hier keine.
  Result  := Default(TCliArgs);
  Errored := False;

  i := Low(Args);
  while (i <= High(Args)) and not Errored do
  begin
    A := Args[i];
    EqPos := Pos('=', A);
    if EqPos > 0 then
    begin
      V := Copy(A, EqPos + 1, MaxInt);
      A := Copy(A, 1, EqPos - 1);
      HasVal := True;
    end
    else
    begin
      V := '';
      HasVal := False;
    end;

    // Muss VOR dem Schalter-Baum stehen: sonst haette der Zweig den Wert
    // laengst verschluckt und den Schalter gesetzt. Siehe die Begruendung
    // an CLI_SCHALTER_OHNE_WERT.
    if HasVal and IstSchalterOhneWert(A) then
    begin
      Result.ParseError := Format(
        '%s nimmt keinen Wert (geschrieben: %s=%s). Der Schalter wirkt '
        + 'allein durch seine Anwesenheit.', [A, A, V]);
      Errored := True;
    end
    else if (A = '--help') or (A = '-h') or (A = '-?') or (A = '/?') then
      Result.Help := True
    else if A = '--version' then
      Result.ShowVersion := True
    else if A = '--full' then
      Result.Full := True
    else if A = '--branch' then
      Result.Branch := True
    else if A = '--diff' then
      GetValue(Result.Diff, '--diff')
    else if A = '--quiet' then
      Result.Quiet := True
    else if A = '--path' then
      GetValue(Result.Path, '--path')
    else if A = '--file' then
      GetValue(Result.SingleFile, '--file')
    else if A = '--project' then
      GetValue(Result.ProjectFile, '--project')
    else if A = '--project-group' then
      GetValue(Result.GroupFile, '--project-group')
    else if A = '--index-root' then
      GetValue(Result.IndexRoot, '--index-root')
    else if A = '--report-sarif' then
      GetValue(Result.ReportSarif, '--report-sarif')
    else if A = '--sarif-editor-help' then
      Result.SarifEditorHelp := True
    else if A = '--report-html' then
      GetValue(Result.ReportHtml, '--report-html')
    else if A = '--html-max-rows' then
      GetValue(Result.HtmlMaxRows, '--html-max-rows')
    else if A = '--html-no-editor-help' then
      Result.HtmlNoEditorHelp := True
    else if A = '--report-csv' then
      GetValue(Result.ReportCsv, '--report-csv')
    else if A = '--report-json' then
      GetValue(Result.ReportJson, '--report-json')
    else if A = '--base-dir' then
      GetValue(Result.BaseDir, '--base-dir')
    else if A = '--custom-rules' then
      GetValue(Result.CustomRules, '--custom-rules')
    else if A = '--profile' then
    begin
      GetValue(Result.Profile, '--profile');
      // Getrimmt wie der INI-Wert (Load): ' ' hiesse sonst weder leer
      // (= default) noch unbekannt - GetProfile trimmt und lieferte alle
      // Kinds, die Profilpruefung liess es als leer durch.
      Result.Profile := Trim(Result.Profile);
    end
    // Wert-Schalter (GetValue!) - darf NICHT in CLI_SCHALTER_OHNE_WERT,
    // sonst wird '--dialect=fpc' hart abgelehnt. Wertpruefung strom-
    // abwaerts im Konsistenz-Block (Muster --fail-on).
    else if A = '--dialect' then
      GetValue(Result.Dialect, '--dialect')
    else if A = '--min-severity' then
      GetValue(Result.MinSeverity, '--min-severity')
    // Baseline + CI-Exit-Codes
    else if A = '--baseline' then
      GetValue(Result.Baseline, '--baseline')
    else if A = '--write-baseline' then
      GetValue(Result.WriteBaseline, '--write-baseline')
    else if A = '--baseline-scan' then
      GetValue(Result.BaselineScan, '--baseline-scan')
    else if A = '--baseline-path-fingerprint' then
      GetValue(Result.BaselinePathFp, '--baseline-path-fingerprint')
    // Hier stand bis 08.09. ein zusaetzlicher Zweig auf
    // A.StartsWith('--fail-on='), der UNERREICHBAR war: das '=' ist zu
    // diesem Zeitpunkt laengst abgetrennt, A heisst also schon
    // '--fail-on'. Er suggerierte eine Sonderbehandlung der '='-Form
    // (LowerCase), die es nie gab. Ohne Wirkung war das trotzdem: die
    // Normalisierung passiert stromabwaerts in ApplyFailOnPolicy und in
    // der Wertpruefung, beide ueber LowerCase(Trim(...)).
    else if A = '--fail-on' then
      GetValue(Result.FailOn, '--fail-on')
    // Sonar-Export
    else if A = '--sonar-export' then
      GetValue(Result.SonarExport, '--sonar-export')
    else if A = '--sonar-keep-downgraded' then
      Result.SonarKeepDowngraded := True
    else if A = '--parallel' then
      Result.Parallel := True
    else if A = '--parallel-workers' then
      GetValue(Result.ParallelWorkers, '--parallel-workers')
    else if A = '--gate-stats' then
      Result.GateStats := True
    else if A = '--time-detectors' then
      Result.TimeDetectors := True
    else if A = '--time-detectors-out' then
    begin
      GetValue(Result.TimeDetectorsOut, '--time-detectors-out');
      Result.TimeDetectors := True;  // Out impliziert Aktivierung
    end
    else if A = '--telemetry-csv' then
      GetValue(Result.TelemetryCsv, '--telemetry-csv')
    else if A = '--hide-test-fixtures' then
    begin
      Result.HideTestFixtures := True;
      Result.HideTestExplicit := True;
    end
    else if A = '--show-test-fixtures' then
    begin
      Result.HideTestFixtures := False;
      Result.HideTestExplicit := True;
    end
    else if A = '--ifdef-aware' then
      Result.IfdefAware := True
    else if A = '--no-ifdef-aware' then
      Result.NoIfdefAware := True
    else if A = '--include-defines' then
      Result.InclDefines := True
    else if A = '--no-include-defines' then
      Result.NoInclDefines := True
    else if A = '--define' then
    begin
      var DefVal := '';
      GetValue(DefVal, '--define');
      if Result.IfdefDefines = '' then
        Result.IfdefDefines := DefVal
      else
        Result.IfdefDefines := Result.IfdefDefines + ',' + DefVal;
    end
    else
    begin
      Result.ParseError := Format('Unbekannter Switch: %s', [A]);
      Errored := True;
    end;
    Inc(i);
  end;
  if Errored then Exit;

  // --dialect: Wertemenge HART pruefen, bevor irgendetwas laeuft. Ein
  // Tippfehler, der still auf den Delphi-Default faellt, waere der
  // wirkungslose Schalter aus der SCA007-Lehre - das CI glaubte dann,
  // es scanne Lazarus, und scannt nichts davon.
  if (Result.Dialect <> '') and
     not (SameText(Result.Dialect, 'delphi') or
          SameText(Result.Dialect, 'fpc') or
          SameText(Result.Dialect, 'auto')) then
  begin
    Result.ParseError := Format(
      'Ungueltiger Wert fuer --dialect: "%s". Gueltig: delphi, fpc, auto',
      [Result.Dialect]);
    Exit;
  end;

  // Konsistenz-Pruefung: genau eine Eingabe-Quelle muss gesetzt sein.
  var SourceCount := 0;
  if Result.Path <> ''        then Inc(SourceCount);
  if Result.SingleFile <> ''  then Inc(SourceCount);
  if Result.ProjectFile <> '' then Inc(SourceCount);
  if Result.GroupFile <> ''   then Inc(SourceCount);
  if (SourceCount = 0) and not Result.Help and not Result.ShowVersion then
  begin
    Result.ParseError :=
      'Keine Eingabe-Quelle: --path, --file, --project oder --project-group angeben';
    Exit;
  end;
  if SourceCount > 1 then
  begin
    Result.ParseError :=
      '--path, --file, --project und --project-group sind exklusiv';
    Exit;
  end;

  // Ein relativer --path wird HIER absolut, vor jedem Verbraucher.
  // TVcsChanges.DetectRepo sucht .git/.svn, indem es mit ExtractFilePath
  // Ordner fuer Ordner nach oben geht - rein lexikalisch. Aus '.' wird
  // dabei sofort '', die Suche endet im Startordner: '--path . --branch'
  // aus einem Unterordner des Repos fand kein Repository und endete mit
  // Exit 99, '--path src --branch' sogar in der Repo-Wurzel (der Elternteil
  // von 'src' ist lexikalisch ''). Dasselbe Wort landet auch in BaseDir
  // (Vorgabe unten), im Baseline-Wurzelordner und im Fixture-Anker; dort
  // wird es teils nachtraeglich expandiert, teils nicht. Eine Stelle hier
  // statt Flicken in jedem Verbraucher. Absolute Pfade bleiben Zeichen
  // fuer Zeichen, wie sie geschrieben sind (kein Normalisieren von '..'
  // oder '/'), damit sich fuer sie nichts aendert. --file/--project/
  // --project-group laufen nie durch DetectRepo (--branch und --diff
  // verlangen --path) und bleiben unberuehrt.
  // "Verwurzelt" = fuehrender Trenner (deckt auch UNC '\\server\share'
  // ab) oder Laufwerk MIT folgendem Trenner ('C:\', 'C:/'). Nicht
  // ExtractFileDrive <> '': das liefert auch fuer den laufwerksrelativen
  // Pfad 'C:sub' 'C:', der Pfad blieb dann relativ zum Arbeitsverzeichnis
  // von C: und DetectRepo scheiterte wie bei 'src'. 'C:sub' und 'C:'
  // gehen deshalb durch ExpandFileName (GetFullPathName loest sie gegen
  // das Arbeitsverzeichnis jenes Laufwerks auf). Bewusst nicht
  // TPath.IsPathRooted: das wirft bei einem ungueltigen Zeichen im Pfad,
  // und ParseArgs meldet Fehler nur ueber ParseError - den falschen Pfad
  // meldet weiter die Existenzpruefung in Run.
  if (Result.Path <> '') and
     not CharInSet(Result.Path[1], ['\', '/']) and
     not ((Length(Result.Path) >= 3) and (Result.Path[2] = ':') and
          CharInSet(Result.Path[3], ['\', '/'])) then
    Result.Path := ExpandFileName(Result.Path);

  // --index-root nur dort, wo ein Listen-Scope existiert (Projekt/Gruppe/
  // Branch/Diff); bei --path ist der Index ohnehin der ganze Baum.
  if (Result.IndexRoot <> '') and (Result.ProjectFile = '') and
     (Result.GroupFile = '') and not Result.Branch and (Result.Diff = '') then
  begin
    Result.ParseError :=
      '--index-root braucht --project, --project-group, --branch oder --diff';
    Exit;
  end;
  if (Result.IndexRoot <> '') and not DirectoryExists(Result.IndexRoot) then
  begin
    Result.ParseError := Format(
      '--index-root Verzeichnis nicht gefunden: %s', [Result.IndexRoot]);
    Exit;
  end;

  // --branch braucht --path (Branch-Diff laeuft per Repo-Root)
  if Result.Branch and (Result.Path = '') then
  begin
    Result.ParseError := '--branch braucht --path';
    Exit;
  end;

  // --diff braucht --path (analog --branch, Repo-Root-Resolver)
  if (Result.Diff <> '') and (Result.Path = '') then
  begin
    Result.ParseError := '--diff braucht --path';
    Exit;
  end;
  // --diff und --branch schliessen sich aus (--diff = committed-only,
  // --branch = committed + working-tree, beides Git aber unterschiedliche
  // Filter-Strategien).
  if (Result.Diff <> '') and Result.Branch then
  begin
    Result.ParseError := '--diff und --branch sind exklusiv';
    Exit;
  end;

  // --full / --branch sind exklusiv; ohne beide bei --path = Default --full
  if Result.Full and Result.Branch then
  begin
    Result.ParseError := '--full und --branch sind exklusiv';
    Exit;
  end;
  if (Result.Path <> '') and not Result.Full and not Result.Branch then
    Result.Full := True;

  // BaseDir defaulten auf Path bzw. Dir der SingleFile. Fuer --project/
  // --project-group bleibt er leer - dort liefert der Engine-Dispatch den
  // gemeinsamen Wurzelpfad der aufgeloesten Liste (CommonRoot) als BaseDir,
  // was '..'-Includes ausserhalb des Projektverzeichnisses korrekt abdeckt.
  if Result.BaseDir = '' then
  begin
    if Result.Path <> '' then
      Result.BaseDir := Result.Path
    else if Result.SingleFile <> '' then
      Result.BaseDir := ExtractFilePath(Result.SingleFile);
  end;
end;

class function TConsoleRunner.ParseSysArgs: TCliArgs;
var
  Args : TArray<string>;
  i    : Integer;
begin
  SetLength(Args, ParamCount);
  for i := 1 to ParamCount do
    Args[i - 1] := ParamStr(i);
  Result := ParseArgs(Args);
end;

{ ---- Help / Version ---- }

class procedure TConsoleRunner.WriteHelp;
// Programmname aus ParamStr(0) statt fest 'StaticCodeAnalyser.d12.exe'
// (2026-11-29): dieselbe Hilfe kommt aus der GUI-Exe, aus SCA.CLI.exe und
// aus der Linux-CLI 'SCA.CLI' - jede nennt ihren eigenen Namen.
var
  Prog : string;
begin
  Prog := ExtractFileName(ParamStr(0));
  WriteLn(SCA_TOOLNAME, ' v', SCA_VERSION, ' - Headless CLI');
  WriteLn('');
  WriteLn('Usage:');
  WriteLn('  ' + Prog + ' --path <dir> [--full|--branch]');
  WriteLn('      [--report-sarif <file>]');
  WriteLn('  ' + Prog + ' --file <path.pas> [--report-sarif <file>]');
  WriteLn('');
  WriteLn('  Switches with a value accept both --key=value and --key value.');
  WriteLn('  Switches without one (--full, --quiet, ...) reject a value:');
  WriteLn('  "--full=false" is a parse error, not a way to turn --full off.');
  WriteLn('');
  WriteLn('Input:');
  WriteLn('  --path <dir>          Project root, recursive scan (default mode = --full)');
  WriteLn('  --file <pas>          Single .pas file');
  WriteLn('  --project <dproj|lpi|lpk>');
  WriteLn('                        Scan the project''s file list (DCCReference for');
  WriteLn('                        .dproj; Lazarus Units/Files for .lpi/.lpk - the');
  WriteLn('                        Lazarus forms imply --dialect=fpc). Search-path');
  WriteLn('                        units are NOT included - the list is exactly');
  WriteLn('                        what the project file references.');
  WriteLn('  --project-group <groupproj|lpg>');
  WriteLn('                        Scan all projects of the group (deduplicated)');
  WriteLn('  --index-root <dir>    Build the cross-unit index over this directory');
  WriteLn('                        while analysing only the file list (default for');
  WriteLn('                        --project/--project-group: common root of the');
  WriteLn('                        resolved list). Also valid with --branch/--diff.');
  WriteLn('');
  WriteLn('Scope (mit --path):');
  WriteLn('  --full                Recursive (default if neither flag set)');
  WriteLn('  --branch              Only VCS-changed files (Git/SVN auto-detected)');
  WriteLn('  --diff <range>        Only files changed between two Git refs.');
  WriteLn('                        Range syntax: sha1..sha2 / branchA..branchB');
  WriteLn('                        / sha1...sha2 (common-ancestor diff).');
  WriteLn('                        Use case: PR review - "what changed in this MR?".');
  WriteLn('');
  WriteLn('Output:');
  WriteLn('  --report-sarif <file> Write SARIF v2.1.0 report to <file>');
  WriteLn('  --sarif-editor-help   SARIF: name the editor helps (reDelphix code');
  WriteLn('                        actions) of each finding''s rule in');
  WriteLn('                        properties.editorHelp, "id:effect:slug"');
  WriteLn('                        (default off: SARIF unchanged)');
  WriteLn('  --report-html  <file> Write self-contained HTML Code-Review report');
  WriteLn('  --html-max-rows <n>   Row budget of the HTML table (default 20000,');
  WriteLn('                        0 = unlimited). Findings beyond the budget');
  WriteLn('                        are named by a banner; the summary still');
  WriteLn('                        counts all of them.');
  WriteLn('  --html-no-editor-help HTML: leave out the editor helps (reDelphix');
  WriteLn('                        code actions) of the rules - shown by');
  WriteLn('                        default in the finding details and in the');
  WriteLn('                        rule report');
  WriteLn('  --report-csv   <file> Write findings as CSV (UTF-8 with BOM, so');
  WriteLn('                        Excel reads it correctly)');
  WriteLn('  --report-json  <file> Write findings as JSON array');
  WriteLn('                        (filter/sort/snippets, no external assets)');
  WriteLn('  --base-dir <dir>      Make file paths in report relative to <dir>');
  WriteLn('                        (default = --path)');
  WriteLn('  --quiet               Suppress per-finding stdout output');
  WriteLn('');
  WriteLn('Custom rules:');
  WriteLn('  --custom-rules <yml>  Load project-specific rules from YAML file');
  WriteLn('                        (regex/substring/word patterns, see');
  WriteLn('                         examples/analyser-rules.yml)');
  WriteLn('');
  WriteLn('Rule-set:');
  WriteLn('  --profile <name>      Bundled or custom profile from rules/sca-rules.json');
  WriteLn('                        (default, strict, ide-fast, security,');
  WriteLn('                         bugs-only, code-quality, style, dfm-only,');
  WriteLn('                         selftest-quiet)');
  WriteLn('                        default = everything EXCEPT the pure');
  WriteLn('                        convention rules, those are in style.');
  WriteLn('                        strict = really everything.');
  WriteLn('                        Overrides [Rules] Profile in analyser.ini.');
  WriteLn('                        Neither this nor [Rules] Profile: default.');
  WriteLn('                        An unknown name (here or in [Rules] Profile)');
  WriteLn('                        is a tool error (exit 99), the scan does not');
  WriteLn('                        start. Custom profiles from profiles.json count,');
  WriteLn('                        and so do project profiles from');
  WriteLn('                        <root>\.sca\profiles.json (root: --path, or');
  WriteLn('                        the folder of --project/--project-group/--file).');
  WriteLn('  --min-severity <lvl>  hint|warning|error - skip detectors below');
  WriteLn('                        this severity threshold.');
  WriteLn('                        Overrides [Rules] MinSeverity in analyser.ini.');
  WriteLn('  --dialect <d>         delphi|fpc|auto - source dialect of the scanned');
  WriteLn('                        tree. auto (V2 since 2026-09-19) resolves PER');
  WriteLn('                        FILE for --path scans: the first folder upwards');
  WriteLn('                        with project files decides (tie picks delphi);');
  WriteLn('                        files without one inherit the scan-root verdict.');
  WriteLn('                        A mixed tree runs both partitions and merges the');
  WriteLn('                        findings (hint on stderr). Other scopes resolve');
  WriteLn('                        once at the root as before. fpc additionally');
  WriteLn('                        collects *.pp units (Lazarus / Free Pascal).');
  WriteLn('                        Default: delphi (unchanged runs), or [Scan]');
  WriteLn('                        Dialect=... from analyser.ini when the switch');
  WriteLn('                        is omitted (the switch always wins).');
  WriteLn('');
  WriteLn('CI / Baseline:');
  WriteLn('  --baseline <file>     Drop findings whose fingerprint matches a known');
  WriteLn('                        entry in <file> (JSON, written by --write-baseline).');
  WriteLn('                        Only NEW findings remain in output / exit code.');
  WriteLn('  --write-baseline <f>  Write current findings to <f> for future --baseline.');
  WriteLn('                        <f> = auto: write to the .sca default location');
  WriteLn('                        (<dir-of-project>\.sca\<name>.baseline.json).');
  WriteLn('  --baseline-scan y|n   y: resolve the baseline via --baseline, then');
  WriteLn('                        [Baseline] File= (analyser.ini), then the .sca');
  WriteLn('                        folder next to --project/--project-group (or');
  WriteLn('                        <path>\.sca\sca.baseline.json). HARD error');
  WriteLn('                        (exit 99) if requested and no file exists.');
  WriteLn('                        Resolves only - writes nothing.');
  WriteLn('  --baseline-path-fingerprint y|n');
  WriteLn('                        y: the fingerprint uses the file''s RELATIVE');
  WriteLn('                        PATH instead of just its name. Default n');
  WriteLn('                        (compatible). Use y when the same unit name');
  WriteLn('                        exists in several folders - otherwise one');
  WriteLn('                        accepted finding silently suppresses the');
  WriteLn('                        same-named unit everywhere else. Changing');
  WriteLn('                        this invalidates existing baselines: write');
  WriteLn('                        a fresh one. Overrides [Baseline]');
  WriteLn('                        PathInFingerprint in analyser.ini.');
  WriteLn('  --fail-on <lvl>       Exit-code policy: error|warning|hint|none|graded.');
  WriteLn('                        Default (=graded): use the tiered exit codes below.');
  WriteLn('                        ''none''    - exit 0 even with findings present.');
  WriteLn('                        ''hint''    - exit non-zero on any finding (= graded).');
  WriteLn('                        ''warning'' - only warnings + errors fail the build.');
  WriteLn('                        ''error''   - only errors fail the build.');
  WriteLn('                        A run that could not READ every file never');
  WriteLn('                        reports success: where the policy would');
  WriteLn('                        otherwise return 0, exit 4 is returned.');
  WriteLn('                        Example, 1 read error + 2 hints: graded -> 1,');
  WriteLn('                        warning -> 4, error -> 4, none -> 0.');
  WriteLn('                        Only ''none'' silences a read error.');
  WriteLn('');
  WriteLn('Sonar export (see sonarHowto.md):');
  WriteLn('  --sonar-export <file> Write Sonar Generic Issue Format JSON');
  WriteLn('                        (consume via sonar.externalIssuesReportPaths)');
  WriteLn('  --sonar-keep-downgraded  Also export findings whose severity a');
  WriteLn('                        path override ([PathOverrides]) downgraded');
  WriteLn('                        (findings capped by the evidence policy are');
  WriteLn('                        always exported). Off by default: Sonar has no');
  WriteLn('                        per-finding severity, so they would arrive');
  WriteLn('                        at full catalog severity and break the gate.');
  WriteLn('');
  WriteLn('Performance:');
  WriteLn('  --parallel            Per-File-Parallelscan. Seit 2026-08-20 thread-');
  WriteLn('                        sicher und DETERMINISTISCH: die elf Detektoren');
  WriteLn('                        mit unit-globalen TRegEx-Instanzen nutzen den');
  WriteLn('                        Thread-ID-Cache; Beweis 5 serielle + 5 parallele');
  WriteLn('                        Laeufe = EIN SARIF-Hash (vorher: 13 Laeufe =');
  WriteLn('                        13 Ergebnisse). ABER: kein Tempogewinn, die');
  WriteLn('                        serielle Vorphase (Parsen, Indizes) dominiert');
  WriteLn('                        (gemessen 5,9s vs 5,9s). Opt-in fuer Perf-');
  WriteLn('                        Experimente; fuer normale Laeufe unnoetig.');
  WriteLn('  --parallel-workers <n>');
  WriteLn('                        Worker-Anzahl fuer --parallel (0/weggelassen =');
  WriteLn('                        automatisch: CPU-Kerne, gedeckelt auf Dateianzahl).');
  WriteLn('');
  WriteLn('Perf-Diagnostik:');
  WriteLn('  --gate-stats          Trefferzahl je FP-Gate nach dem Scan. Zeigt,');
  WriteLn('                        welche Gates GREIFEN - ein Gate mit null');
  WriteLn('                        Treffern ueber einen grossen Korpus ist ein');
  WriteLn('                        Loeschkandidat. Erzwingt seriellen Lauf.');
  WriteLn('  --time-detectors      Aggregiert per-Detektor TotalMs + CallCount');
  WriteLn('                        ueber den Scan. Markdown-Tabelle am Ende');
  WriteLn('                        (ms mit Nachkommastellen, aus Zeitgeber-');
  WriteLn('                        Ticks je Aufruf summiert). Identifiziert');
  WriteLn('                        Hot-Path-Detektoren fuer gezielte Optimierung.');
  WriteLn('  --time-detectors-out <file>');
  WriteLn('                        Schreibt die Markdown-Tabelle in die angegebene Datei');
  WriteLn('                        (impliziert --time-detectors). Praktisch zum');
  WriteLn('                        Archivieren; stdout-Pipes funktionieren ebenfalls.');
  WriteLn('  --telemetry-csv <file> Pro suppressed Finding eine CSV-Zeile.');
  WriteLn('                        Spalten: timestamp_iso, kind, filename,');
  WriteLn('                        finding_line, marker_line. Aggregierbar');
  WriteLn('                        ueber Runs fuer "Noise-Ranking pro');
  WriteLn('                        Detektor" (Konzept C.5).');
  WriteLn('');
  WriteLn('Findings-Filter:');
  WriteLn('  --hide-test-fixtures  Findings aus uTest*/Sample/Demo-Files ausblenden.');
  WriteLn('                        Auto-On bei --profile default/selftest-quiet,');
  WriteLn('                        Auto-Off bei --profile strict.');
  WriteLn('                        Explizit setzbar via --hide- / --show-test-fixtures.');
  WriteLn('  --show-test-fixtures  Komplement: behaelt Test-Fixture-Findings');
  WriteLn('                        auch bei default-Profile.');
  WriteLn('');
  WriteLn('Conditional-Compilation (A.5):');
  WriteLn('  --ifdef-aware         Ein-Zweig-Sicht: Lexer ueberspringt {$IFDEF X}-');
  WriteLn('                        Branches, wo X NICHT im Define-Set steht.');
  WriteLn('                        Seit 2026-09-05 DEFAULT fuer alle Laeufe');
  WriteLn('                        (Defines: MSWINDOWS,WIN64,UNICODE,CONDITIONALEXPRESSIONS);');
  WriteLn('                        das Flag bleibt als explizite Form erhalten.');
  WriteLn('  --no-ifdef-aware      Doppelzweig-Sicht: ALLE Branches parsen (Opt-Out).');
  WriteLn('  --define <X>[,Y,Z]    ERSETZT den Default-Define-Satz. Mehrfach moeglich.');
  WriteLn('  --include-defines     {$I}-Includes fuer ihre {$DEFINE}-Wirkung lesen.');
  WriteLn('                        Seit 2026-09-06 DEFAULT; Flag bleibt als explizite Form.');
  WriteLn('  --no-include-defines  Include-blind scannen (Opt-Out).');
  WriteLn('                        Beispiel: --define MSWINDOWS,WIN32,UNICODE');
  WriteLn('');
  WriteLn('Other:');
  WriteLn('  --help, -h, -?, /?    Show this help');
  WriteLn('  --version             Print version and exit');
  WriteLn('');
  WriteLn('Exit codes:');
  WriteLn('   0 = clean');
  WriteLn('   1 = hints only');
  WriteLn('   2 = warnings present');
  WriteLn('   3 = errors present');
  WriteLn('   4 = read errors (parser/IO), no higher tier reached');
  WriteLn('  99 = tool error (bad args, missing path, unknown profile, VCS failure');
  WriteLn('       in --diff/--branch, scan out of memory, ...)');
  WriteLn('');
  WriteLn('  The tiers outrank each other in that order: a run with errors AND');
  WriteLn('  read errors exits 3, not 4. --fail-on lowers a suppressed tier to');
  WriteLn('  0 - but a run that hit read errors lowers to 4 instead, so an');
  WriteLn('  incomplete scan is never reported as success. --fail-on none is');
  WriteLn('  the one exception and always exits 0. Tool errors (99) are decided');
  WriteLn('  before --fail-on is consulted and cannot be lowered at all.');
  WriteLn('');
  WriteLn('Switch syntax: both "--key value" and "--key=value" are accepted.');
end;

class procedure TConsoleRunner.WriteVersion;
begin
  WriteLn(SCA_TOOLNAME, ' v', SCA_VERSION);
end;

{ ---- Per-Detector-Timing-Tabelle ---- }

function BuildDetectorTimingsLines(
  ATimings: TDictionary<string, TPair<Int64, Integer>>;
  AFrequency: Int64): TStringList;
// Kommentar zum Format an der Deklaration (interface). Warum Ticks: bis
// 2026-10-25 kamen hier je Aufruf abgeschnittene ganze ms an - ein Aufruf
// unter 1 ms zaehlte 0, die Tabelle zeigte auf grossen Korpora nur rund die
// Haelfte der Detektorzeit. Warum invariant: die Tabelle wird maschinell
// gelesen (tools/perf_ab.py), ein Landes-Komma waere dort ein Tausender-
// trenner oder ein Spaltenbruch.
var
  Pairs       : TArray<TPair<string, TPair<Int64, Integer>>>;
  TotalTicks  : Int64;
  i           : Integer;
  Acc         : TPair<Int64, Integer>;
  Ms, Avg, Pct: Double;
  Inv         : TFormatSettings;
begin
  Result := TStringList.Create;
  if (ATimings = nil) or (ATimings.Count = 0) then Exit;

  try
    Inv := TFormatSettings.Invariant;
    // Snapshot in Array kopieren damit wir sortieren koennen.
    Pairs := ATimings.ToArray;
    // Sortieren nach Ticks absteigend, Gleichstand nach Name (deterministisch).
    TArray.Sort<TPair<string, TPair<Int64, Integer>>>(Pairs,
      TComparer<TPair<string, TPair<Int64, Integer>>>.Construct(
        function(const L, R: TPair<string, TPair<Int64, Integer>>): Integer
        begin
          Result := CompareValue(R.Value.Key, L.Value.Key);
          if Result = 0 then
            Result := CompareStr(L.Key, R.Key);
        end));

    TotalTicks := 0;
    for i := 0 to High(Pairs) do
      Inc(TotalTicks, Pairs[i].Value.Key);

    Result.Add('');
    Result.Add('## Per-Detector Timing');
    Result.Add('');
    Result.Add('| Rank | Detector | Total ms | Calls | Avg ms | % Scan |');
    Result.Add('|---:|---|---:|---:|---:|---:|');
    for i := 0 to High(Pairs) do
    begin
      Acc := Pairs[i].Value;
      Ms  := DetectorTicksToMs(Acc.Key, AFrequency);
      if Acc.Value > 0 then
        Avg := Ms / Acc.Value
      else
        Avg := 0;
      if TotalTicks > 0 then
        Pct := (Acc.Key * 100.0) / TotalTicks
      else
        Pct := 0;
      Result.Add(Format('| %d | %s | %.3f | %d | %.4f | %.1f%% |',
        [i + 1, Pairs[i].Key, Ms, Acc.Value, Avg, Pct], Inv));
    end;
    Result.Add('');
    Result.Add(Format('Total: %.3f ms over %d detectors',
      [DetectorTicksToMs(TotalTicks, AFrequency), Length(Pairs)], Inv));
    Result.Add('Timing format: 2 (ticks summed per call, ms with decimal point)');
  except
    Result.Free;
    raise;
  end;
end;

procedure WriteDetectorTimingsMarkdown(const AOutFile: string = '');
// Schreibt die Tabelle aus BuildDetectorTimingsLines (Daten: gDetectorTimings,
// befuellt durch das AOnTime-Lambda in ParseLeaks) auf stdout und optional
// als UTF-8 in AOutFile (Archiv-Komfort; stdout-Pipes gehen seit dem
// dpr-Redirect-Support 2026-07-05 ebenfalls).
var
  Lines : TStringList;
  i     : Integer;
begin
  if (gDetectorTimings = nil) or (gDetectorTimings.Count = 0) then Exit;

  // Zeilen einmal aufbauen (single source of truth) - danach BEIDE Pfade:
  // WriteLn auf stdout/CONOUT$ + optional File-Save.
  Lines := BuildDetectorTimingsLines(gDetectorTimings, TStopwatch.Frequency);
  try
    // stdout-Pfad: Konsole ODER Redirect-Ziel (dpr bindet umgeleitete
    // Streams seit 2026-07-05 an ihre Std-Handles).
    for i := 0 to Lines.Count - 1 do
      WriteLn(Lines[i]);

    // File-Pfad: explizit gewuenschte Zusatz-Datei.
    if AOutFile <> '' then
    begin
      try
        Lines.SaveToFile(AOutFile, TEncoding.UTF8);
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
          WriteLn(ErrOutput, 'Could not write timings to ', AOutFile,
                  ': ', E.Message);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

{ ---- Run ---- }

// Uebersetzt den validierten --dialect-String in den Engine-Typ. EINE
// Stelle fuer alle Konsumenten im Runner (Req.Dialect UND die
// VCS-Filter, die VOR Run laufen und den View-State nicht sehen).
// '' und 'delphi' -> dlDelphi; die Wertemenge hat ParseArgs bereits
// hart geprueft.
//
// INI-FALLBACK [Scan] Dialect=delphi|fpc (A6, 2026-09-18): greift NUR
// wenn --dialect NICHT angegeben wurde (Args.Dialect='' ist der
// Explizit-Sentinel aus ParseArgs - dieselbe Mechanik wie --profile).
// Die Praezedenz liegt damit am REQUEST-BAU, nicht in der Apply-Kette:
// ApplyConfig laeuft NACH ApplyIfdefView, ein ini-Spiegel dort haette
// den bereits angewendeten Request-Wert ueberschrieben (dokumentierte
// Reihenfolge-Falle, Konzept Abschnitt 0 Punkt 5). Ein unbekannter
// ini-Wert (auch 'auto') faellt still auf dlDelphi - die ini ist kein
// Kommando-Kanal mit Fehlerdialog; die harte Validierung gehoert dem
// CLI-Schalter.
function ErmittleAutoDialekt(const AStartPfad: string): TSourceDialect;
// --dialect=auto (A6/C2, V1-ZUSCHNITT - autonome Entscheidung
// 2026-09-18): Aufloesung EINMAL an der SCAN-WURZEL, aufwaerts bis
// zur Laufwerkswurzel; die erste Ebene mit Projektdateien entscheidet.
// Tie-Break bei BEIDEN Arten auf derselben Ebene: DELPHI gewinnt
// (die konservative Wahl der Konzept-Messung - 895 statt 1.994
// umgeschaltete Dateien) plus stderr-Hinweis, explizit zu waehlen.
// Ohne Fund: dlDelphi (44,6 % der Korpusdateien haben keine
// Projektdatei aufwaerts - der Default darf nicht raten).
//
// BEWUSSTE V1-GRENZE (im Hilfetext dokumentiert): das Konzept misst
// die Erkennung JE VERZEICHNIS - der Dialekt ist aber globaler
// View-State (TStaticFiles.ScanDialect), eine per-Datei-Sicht waere
// ein Architektur-Umbau an jeder Konsumstelle. Fuer Mischbaeume
// (CEF4Delphi: Delphi- UND Lazarus-Demos) gilt: Wurzel entscheidet,
// Hinweis empfiehlt den expliziten Schalter je Teilbaum.
var
  Dir, Vorher : string;
  HatDelphi, HatLaz : Boolean;

  function Existiert(const AMaske: string): Boolean;
  var SR: TSearchRec;
  begin
    Result := FindFirst(TPath.Combine(Dir, AMaske), faAnyFile, SR) = 0;
    if Result then FindClose(SR);
  end;

begin
  Result := dlDelphi;
  if AStartPfad = '' then Exit;
  if TFile.Exists(AStartPfad) then
    Dir := ExtractFilePath(TPath.GetFullPath(AStartPfad))
  else
    Dir := IncludeTrailingPathDelimiter(TPath.GetFullPath(AStartPfad));
  Vorher := '';
  while (Dir <> '') and (Dir <> Vorher) do
  begin
    HatDelphi := Existiert('*.dpr') or Existiert('*.dproj');
    HatLaz    := Existiert('*.lpi') or Existiert('*.lpk');
    if HatDelphi and HatLaz then
    begin
      WriteLn(ErrOutput,
        'Hinweis: --dialect=auto fand Delphi- UND Lazarus-Projekt' +
        'dateien in ' + ExcludeTrailingPathDelimiter(Dir) +
        ' - nutze delphi (Tie-Break). Fuer Mischbaeume --dialect ' +
        'explizit setzen.');
      Exit(dlDelphi);
    end;
    if HatLaz then Exit(dlFpc);
    if HatDelphi then Exit(dlDelphi);
    Vorher := Dir;
    Dir := ExtractFilePath(ExcludeTrailingPathDelimiter(Dir));
  end;
end;

function AutoDialektFuerDatei(const ADateiPfad, AWurzel: string;
  AWurzelVerdikt: TSourceDialect;
  ADirCache: TDictionary<string, TSourceDialect>): TSourceDialect;
// Vertrag siehe interface. Dieselbe Ebenen-Logik wie
// ErmittleAutoDialekt, nur (a) nach OBEN durch AWurzel begrenzt,
// (b) mit Verdikt-Cache je Verzeichnis und (c) ohne stderr.
var
  Dir, Wurzel, Vorher : string;
  Kette               : TStringList;
  HatDelphi, HatLaz   : Boolean;
  i                   : Integer;

  function Existiert(const AMaske: string): Boolean;
  var SR: TSearchRec;
  begin
    Result := FindFirst(TPath.Combine(Dir, AMaske), faAnyFile, SR) = 0;
    if Result then FindClose(SR);
  end;

begin
  Result := AWurzelVerdikt;
  if ADateiPfad = '' then Exit;
  Dir    := IncludeTrailingPathDelimiter(
              ExtractFilePath(TPath.GetFullPath(ADateiPfad)));
  Wurzel := IncludeTrailingPathDelimiter(TPath.GetFullPath(AWurzel));
  Kette  := TStringList.Create;
  try
    Vorher := '';
    while (Dir <> '') and (Dir <> Vorher) do
    begin
      if Assigned(ADirCache) and ADirCache.TryGetValue(Dir, Result) then
        Break;
      Kette.Add(Dir);
      HatDelphi := Existiert('*.dpr') or Existiert('*.dproj');
      HatLaz    := Existiert('*.lpi') or Existiert('*.lpk');
      if HatDelphi then begin Result := dlDelphi; Break; end;  // inkl. Tie-Break
      if HatLaz    then begin Result := dlFpc;    Break; end;
      // Wurzel war die letzte gepruefte Ebene - darueber entscheidet
      // nur noch das Wurzelverdikt (Result traegt es schon).
      if SameText(Dir, Wurzel) then Break;
      Vorher := Dir;
      Dir := ExtractFilePath(ExcludeTrailingPathDelimiter(Dir));
    end;
    // Kaskaden-Cache: jedes besuchte Verzeichnis erbt das Verdikt.
    if Assigned(ADirCache) then
      for i := 0 to Kette.Count - 1 do
        ADirCache.AddOrSetValue(Kette[i], Result);
  finally
    Kette.Free;
  end;
end;

function BaselineConfigDir(const Args: TCliArgs;
  const AProjOrGroup: string): string;
// Verzeichnis, gegen das [Baseline] File= aufgeloest wird: das des
// Projekts bzw. der Gruppe, sonst die Scan-Wurzel - dieselbe Regel wie EXE
// und Plugin (TBaseline.ResolveConfigured). Bis 2026-10-14 ging der Wert
// roh durch, also relativ zum Arbeitsverzeichnis des Aufrufers; das bleibt
// als Rueckfall, wenn die Datei projektrelativ nicht existiert
// (ResolveConfiguredWithFallback, Gegen-Review Welle 1, Major 4). Leer
// (Datei-Modus ohne Projekt): der Pfad bleibt relativ wie bisher.
begin
  if AProjOrGroup <> '' then
    Result := ExtractFileDir(AProjOrGroup)
  else
    Result := Args.Path;
end;

function AutoBasisPfad(const Args: TCliArgs): string;
// Der Pfad, an dem die Auto-Aufloesung ansetzt - je nach Modus.
begin
  if Args.Path <> '' then Exit(Args.Path);
  if Args.ProjectFile <> '' then Exit(Args.ProjectFile);
  if Args.GroupFile <> '' then Exit(Args.GroupFile);
  if Args.SingleFile <> '' then Exit(Args.SingleFile);
  Result := GetCurrentDir;   // --diff/--branch arbeiten im Repo-CWD
end;

procedure PartitioniereAutoV2(const Args: TCliArgs; var Req: TScanRequest;
  var AlleDateien: TStringList; var ZweiteFiles: TArray<string>);
// dlAuto V2 (D5): Partitionsschritt des Doppellaufs - Enumeration
// unter dlFpc-Sicht (Obermengen-Endungen, try/finally-restauriert),
// Verdikt je Datei via AutoDialektFuerDatei, dann eine von drei
// Ausgaengen: (a) Mischbaum -> Req wird der delphi-ssFileList-Lauf,
// ZweiteFiles traegt die fpc-Partition, AlleDateien bleibt fuer den
// Merge; (b) einheitlicher Baum -> Req.Dialect wird das bestaetigte
// Verdikt, ssRecursive bleibt; (c) Enumeration fehlgeschlagen ->
// V1-Verhalten (Wurzelverdikt steht schon in Req.Dialect), Hinweis
// auf stderr. Eigene Routine statt inline in Run: der Block hat der
// Schachtelung dort eine Tiefe zu viel gegeben (SCA018, Selbstscan
// der D-Charge) - dieselbe Begruendung wie bei den Invocations der
// SARIF-Emitter.
var
  AltDialekt : TSourceDialect;
  EnumErr    : string;
  DirCache   : TDictionary<string, TSourceDialect>;
  PartDelphi : TStringList;
  PartFpc    : TStringList;
  Configs    : TStringList;
  Datei      : string;
begin
  AltDialekt := TStaticFiles.ScanDialect;
  EnumErr    := '';
  // SCA201: Konfigurationsdateien aus demselben Lauf. Im Mischbaum gehen
  // sie in den delphi-Teillauf (Req.Files, AnalyzeLeaksFromList trennt sie
  // heraus) und ans Ende von AlleDateien (Merge-Reihenfolge); der fpc-
  // Teillauf bekommt keine - sonst gaebe es jeden Fund zweimal.
  Configs := TStringList.Create;
  try
    // Obermengen-Endungen: unter dlFpc sammelt IsUnitLikeFile
    // .pas UND .pp/.lpr - die Partition entscheidet je Datei.
    // slmAppendLog (Review-Runde 2026-11-14, NEW-5): die Partition haengt
    // eine Summenzeile an; das neue Log beginnt der Hauptlauf (ssRecursive)
    // bzw. im Mischbaum StartNewScanLog unten. Bis dahin begannen Partition
    // UND Hauptlauf je ein neues Log - das Log des vorigen Laufs war weg.
    TStaticFiles.ScanDialect := dlFpc;
    try
      AlleDateien := TStaticFiles.TryGetAllPasFiles(Args.Path, EnumErr, nil,
        nil, Configs, slmAppendLog);
    finally
      TStaticFiles.ScanDialect := AltDialekt;
    end;
    if (EnumErr <> '') or (AlleDateien = nil) or (AlleDateien.Count = 0) then
    begin
      FreeAndNil(AlleDateien);
      if EnumErr <> '' then
        WriteLn(ErrOutput,
          'Hinweis: --dialect=auto ohne Datei-Partition (' +
          EnumErr + ') - Wurzelverdikt gilt fuer den ganzen Baum.');
      Exit;
    end;

    DirCache   := TDictionary<string, TSourceDialect>.Create;
    PartDelphi := TStringList.Create;
    PartFpc    := TStringList.Create;
    try
      for Datei in AlleDateien do
        if AutoDialektFuerDatei(Datei, Args.Path,
             Req.Dialect, DirCache) = dlFpc then
          PartFpc.Add(Datei)
        else
          PartDelphi.Add(Datei);
      if (PartDelphi.Count > 0) and (PartFpc.Count > 0) then
      begin
        WriteLn(ErrOutput, Format(
          'Hinweis: --dialect=auto V2 - Mischbaum: %d Dateien ' +
          'delphi, %d fpc (Doppellauf).',
          [PartDelphi.Count, PartFpc.Count]));
        PartDelphi.AddStrings(Configs);
        AlleDateien.AddStrings(Configs);
        // Die beiden Listen-Laeufe beginnen kein neues Scan-Log, solange sie
        // keinen Index-Walk haben (AnalyzeLeaksFromList walkt nur einen
        // vorhandenen IndexRoot) - dann beginnt es hier, sonst wuchse es mit
        // jedem Mischbaum-Lauf ohne Grenze (NEW-5).
        if (Args.IndexRoot = '') or not DirectoryExists(Args.IndexRoot) then
          TStaticFiles.StartNewScanLog;
        Req.Scope     := ssFileList;
        Req.Files     := PartDelphi.ToStringArray;
        Req.Dialect   := dlDelphi;
        Req.IndexRoot := Args.IndexRoot;
        ZweiteFiles   := PartFpc.ToStringArray;
      end
      else
      begin
        // Einheitlicher Baum: EIN ssRecursive-Lauf mit dem per-Datei
        // bestaetigten Verdikt (praeziser als V1, gleiche Mechanik).
        if PartFpc.Count > 0 then Req.Dialect := dlFpc
        else                      Req.Dialect := dlDelphi;
        FreeAndNil(AlleDateien);
      end;
    finally
      PartDelphi.Free;
      PartFpc.Free;
      DirCache.Free;
    end;
  finally
    Configs.Free;
  end;
end;

function FixtureFilterAnker(const Args: TCliArgs): string;
// Vertrag siehe interface. Dieselbe Kaskade wie AutoBasisPfad, aber
// mit ZWEI bewussten Abweichungen: Datei-Modi liefern das VERZEICHNIS
// (IsTestFixturePath erwartet als Anker eine Wurzel, keine Datei),
// und der Fehlwert ist '' statt GetCurrentDir - er heisst "kein
// Anker", und der Filter behaelt dann sein dokumentiertes
// Alt-Verhalten, statt still am Zufalls-CWD zu haengen.
begin
  if Args.Path <> '' then Exit(Args.Path);
  if Args.ProjectFile <> '' then Exit(ExtractFileDir(Args.ProjectFile));
  if Args.GroupFile <> '' then Exit(ExtractFileDir(Args.GroupFile));
  if Args.SingleFile <> '' then Exit(ExtractFileDir(Args.SingleFile));
  Result := '';
end;

function ProjektProfilWurzel(const Args: TCliArgs): string;
// Vertrag siehe interface. Eigener Name statt FixtureFilterAnker direkt:
// die beiden Fragen ("wo ist die Projektwurzel", "wogegen prueft der
// Fixture-Filter") haben heute dieselbe Antwort, aber nicht aus
// demselben Grund - aendert sich eine, soll die andere nicht still
// mitwandern.
begin
  Result := FixtureFilterAnker(Args);
end;

function CliDialekt(const Args: TCliArgs): TSourceDialect;
var
  IniWert : string;
begin
  if SameText(Args.Dialect, 'fpc') then
    Exit(dlFpc);
  if SameText(Args.Dialect, 'auto') then
    Exit(ErmittleAutoDialekt(AutoBasisPfad(Args)));
  if Args.Dialect = '' then
  begin
    IniWert := TRepoSettings.QuickReadStr('Scan', 'Dialect', '');
    if SameText(IniWert, 'fpc') then
      Exit(dlFpc);
    // ini-'auto' ist erlaubt, seit auto implementiert ist (C2) -
    // gleiche Aufloesung wie der Schalter.
    if SameText(IniWert, 'auto') then
      Exit(ErmittleAutoDialekt(AutoBasisPfad(Args)));
  end;
  Result := dlDelphi;
end;

function SarifOptionenVon(const Args: TCliArgs): TSarifOptions;
// Zuschnitt des SARIF-Exports: Konfidenz wie bisher aus dem Scan-Stempel
// (DefaultOptions liest ihn HIER, zur Export-Zeit), properties.editorHelp
// nur mit --sarif-editor-help (Nico 2026-10-28, Voreinstellung aus).
begin
  Result := TSARIFWriter.DefaultOptions;
  Result.EditorHelp := Args.SarifEditorHelp;
end;

function HtmlZeilenBudget(const Args: TCliArgs): Integer;
// AD3 (29.09.): --html-max-rows. Vorher war der Deckel des
// HTML-Berichts (HTML_MAX_ROWS_DEFAULT = 20.000) per CLI nicht
// erreichbar - AMaxRows existierte als Parameter, aber kein Schalter
// reichte ihn durch. Konvention wie in TExporterHtml.Run:
//   -1 = Voreinstellung, 0 = unbegrenzt, n > 0 = genau n Zeilen.
// Ein unlesbarer Wert faellt auf die Voreinstellung zurueck (nicht auf
// 0): ein Tippfehler darf keinen GB-Bericht ausloesen.
begin
  if Trim(Args.HtmlMaxRows) = '' then
    Exit(-1);
  Result := StrToIntDef(Trim(Args.HtmlMaxRows), -1);
  if Result < 0 then
    Result := -1;
end;

class function TConsoleRunner.Run(const Args: TCliArgs): Integer;
var
  Findings  : TObjectList<TLeakFinding>;
  Files     : TStringList;
  RepoInfo  : string;
  Settings  : TRepoSettings;
  // dlAuto V2 (D5): Zustand des Partitions-Doppellaufs. Alle drei
  // werden im nil-Vorspann initialisiert und im grossen finally
  // freigegeben - derselbe Lebenszyklus wie Findings/Files.
  AutoAlleDateien : TStringList;
  AutoZweiteFiles : TArray<string>;
  FindingsFpc     : TObjectList<TLeakFinding>;

  function SchreibeLeereBerichte: Integer;
  // --diff/--branch ohne geaenderte Dateien: die angeforderten Berichte
  // trotzdem schreiben, nur eben leer.
  //
  // WARUM (Voll-Review, umgesetzt 2026-09-15): bis hierher stieg der
  // Lauf mit cecClean aus, BEVOR irgendein Report entstand. Fuer eine
  // Pipeline ist das die schlechtere von zwei Welten - sie findet
  // entweder gar nichts (und bricht) oder, schlimmer, den Report des
  // VORIGEN Laufs und meldet dessen Befunde als aktuell.
  //
  // Dass es ein Defekt und keine Absicht ist, zeigt der Vergleich mit
  // dem Nachbarfall: ein Scan auf ein LEERES VERZEICHNIS schreibt die
  // Berichte sehr wohl (an der Exe geprueft - out.sarif 269 KB,
  // out.csv 253 Bytes). Dieselbe Lage, zwei Verhalten.
  //
  // Die Writer vertragen eine leere Liste; das ist keine Annahme,
  // sondern durch ExportCsvUndJson_VertragenNil und denselben
  // Leerverzeichnis-Lauf belegt.
  //
  // FOLGEARBEIT, bewusst nicht hier: der Bericht-Block im Hauptpfad
  // fuehrt dieselben fuenf Writer noch einmal, samt gleichfoermigem
  // try/except. Ihn und diese Funktion auf einen gemeinsamen Helfer zu
  // ziehen waere richtig, ist aber ein Umbau von rund hundert Zeilen
  // im kritischsten CLI-Pfad - eigener Commit, eigener Bau.
  var
    Leer : TObjectList<TLeakFinding>;
  begin
    Result := Integer(cecClean);
    if (Args.ReportSarif = '') and (Args.ReportHtml = '') and
       (Args.ReportCsv = '') and (Args.ReportJson = '') and
       (Args.SonarExport = '') then
      Exit;
    Leer := TObjectList<TLeakFinding>.Create(True);
    try
      try
        if Args.ReportSarif <> '' then
        begin
          TSARIFWriter.WriteFile(Args.ReportSarif, Leer, Args.BaseDir,
                                 SCA_VERSION, SCA_TOOLNAME,
                                 SarifOptionenVon(Args));
          if not Args.Quiet then
            WriteLn('SARIF report written (no findings): ', Args.ReportSarif);
        end;
        if Args.ReportHtml <> '' then
        begin
          // AD1: hier steht nur Args.Profile zur Verfuegung - dieser
          // Frueh-Ausstieg laeuft VOR dem Settings.Load (s.u.), ein
          // reines INI-Profil ist also noch nicht aufgeloest. Fuer den
          // Null-Fund-Bericht ist das tragbar; der Normalpfad unten
          // schreibt das effektive Profil.
          var LeerOpts: THtmlReportOptions;
          LeerOpts.BaseDir := Args.BaseDir;
          LeerOpts.MaxRows := HtmlZeilenBudget(Args);
          LeerOpts.Profile := Args.Profile;
          LeerOpts.EditorHelp := not Args.HtmlNoEditorHelp;
          TExporterHtml.Run(Leer, Args.ReportHtml, LeerOpts);
          if not Args.Quiet then
            WriteLn('HTML report written (no findings): ', Args.ReportHtml);
        end;
        if Args.ReportCsv <> '' then
        begin
          TExporter.ExportCsv(Leer, Args.ReportCsv, Args.BaseDir);
          if not Args.Quiet then
            WriteLn('CSV report written (no findings): ', Args.ReportCsv);
        end;
        if Args.ReportJson <> '' then
        begin
          TExporter.ExportJson(Leer, Args.ReportJson, Args.BaseDir);
          if not Args.Quiet then
            WriteLn('JSON report written (no findings): ', Args.ReportJson);
        end;
        if Args.SonarExport <> '' then
        begin
          // AKeepDowngraded wie im Hauptpfad durchreichen, auch wenn es
          // bei null Funden nichts bewirkt - der Aufruf soll sich nicht
          // vom Normalfall unterscheiden. Rueckgabewert (Zahl der
          // Funde ausserhalb der BaseDir) ist hier immer 0.
          TSonarGenericWriter.WriteFile(Args.SonarExport, Leer, Args.BaseDir,
                                        Args.SonarKeepDowngraded);
          if not Args.Quiet then
            WriteLn('Sonar report written (no findings): ', Args.SonarExport);
        end;
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
        begin
          // Gleiche Wertung wie im Hauptpfad: ein angeforderter, aber
          // nicht geschriebener Bericht ist ein Werkzeugfehler.
          WriteLn(ErrOutput, 'Report write error: ', E.Message);
          Result := Integer(cecToolError);
        end;
      end;
    finally
      Leer.Free;
    end;
  end;

begin
  // Sofort-Exits
  if Args.ParseError <> '' then
  begin
    WriteLn(ErrOutput, 'Error: ', Args.ParseError);
    WriteLn(ErrOutput, 'Try --help for usage.');
    Exit(Integer(cecToolError));
  end;
  if Args.Help    then begin WriteHelp;    Exit(Integer(cecClean)); end;
  if Args.ShowVersion then begin WriteVersion; Exit(Integer(cecClean)); end;

  // Wachposten VOR dem ersten Scan - s. WarnBeiKleinemStack.
  WarnBeiKleinemStack;

  // A.5 Phase 1b-Wiring: IFDEF-Awareness. Seit dem Produktentscheid vom
  // 05.09.2026 ist die Ein-Zweig-Sicht ENGINE-Default (TScanRequest.Init
  // traegt DefaultIfdefDefines) - der fruehere selftest-quiet-Sonderfall
  // ist damit hinfaellig. Hier bleibt: --define ersetzt den Default-Satz,
  // --no-ifdef-aware stellt die Doppelzweig-Sicht her (Req.IfdefDefines
  // wird dann unten EXPLIZIT geleert - der Init-Default muss aktiv
  // zurueckgenommen werden), und die Meldung sagt an, was effektiv gilt.
  var EffectiveIfdefAware   : Boolean := not Args.NoIfdefAware;
  var EffectiveIfdefDefines : string  := Args.IfdefDefines;
  if EffectiveIfdefAware and (EffectiveIfdefDefines = '') then
    EffectiveIfdefDefines := string.Join(',', TScanRequest.DefaultIfdefDefines);

  // Die effektiven IFDEF-Defines wandern weiter unten als Request-Feld in
  // uEngineApi.Run (das setzt den Lexer-State) - hier nur noch die Meldung.
  if EffectiveIfdefAware and (not Args.Quiet) then
    WriteLn(Format('IFDEF-Awareness aktiv: %d Define(s).',
      [Length(EffectiveIfdefDefines.Split([',', ';']))]));

  // Pfad-Validierung
  if (Args.Path <> '') and not TDirectory.Exists(Args.Path) then
  begin
    WriteLn(ErrOutput, 'Error: Pfad existiert nicht: ', Args.Path);
    Exit(Integer(cecToolError));
  end;
  if (Args.SingleFile <> '') and not TFile.Exists(Args.SingleFile) then
  begin
    WriteLn(ErrOutput, 'Error: Datei existiert nicht: ', Args.SingleFile);
    Exit(Integer(cecToolError));
  end;

  Findings := nil;
  Files    := nil;
  Settings := nil;
  AutoAlleDateien := nil;
  AutoZweiteFiles := nil;
  FindingsFpc     := nil;
  try
    // Custom-Rules laden BEVOR die Analyse startet (uStaticAnalyzer2
    // ruft TCustomRuleDetector.AnalyzeFile pro Datei auf - HasRules-Check
    // sorgt dafuer dass ohne --custom-rules nichts passiert).
    if Args.CustomRules <> '' then
    begin
      if not TFile.Exists(Args.CustomRules) then
      begin
        WriteLn(ErrOutput, 'Error: Custom-Rules-Datei existiert nicht: ',
                Args.CustomRules);
        Exit(Integer(cecToolError));
      end;
      try
        TCustomRuleDetector.LoadFromYaml(Args.CustomRules);
        if not Args.Quiet then
          WriteLn(Format('Loaded %d custom rule(s) from %s',
            [TCustomRuleDetector.RuleCount, Args.CustomRules]));
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
        begin
          WriteLn(ErrOutput, 'Custom rules error: ', E.Message);
          Exit(Integer(cecToolError));
        end;
      end;
    end
    else
      // Sicherheitshalber Reset - falls vorheriger CLI-Run im selben Prozess
      // Rules zurueckgelassen hat (relevant wenn Tests den Runner mehrfach
      // aufrufen).
      TCustomRuleDetector.ClearRules;

    // Settings BEVOR jeder Analyse laden + anwenden, damit [Rules]
    // Profile/MinSeverity aus der INI greifen UND --profile / --min-severity
    // sie ueberschreiben koennen. Vor V0.9.0 lief CLI komplett ohne
    // INI-Anwendung - daher liefen immer alle Detektoren.
    Settings := TRepoSettings.Create;
    try
      Settings.Load;
    except
      // NICHT stumm weiterfahren: eine gesperrte oder beschaedigte
      // analyser.ini hiess vorher Werksdefaults ohne jeden Hinweis -
      // "Rule-set: Profile= (Default)" statt des konfigurierten
      // strict-Profils, und ein voellig anderer Exit-Code als gestern
      // (G7-3). Der Lauf faehrt weiter (CLI-Schalter koennen die INI
      // ersetzen), aber der Grund steht auf stderr.
      // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
      on E: Exception do
        WriteLn(ErrOutput,
          'WARNING: analyser.ini konnte nicht gelesen werden - ' +
          'Defaults aktiv: ', E.Message);
    end;
    // Herkunft merken, BEVOR die CLI-Argumente drueberschreiben - nur so
    // laesst sich unten sagen, woher das Profil wirklich kommt.
    var ProfileFromIni : string := Settings.Profile;
    if Args.Profile     <> '' then Settings.Profile     := Args.Profile;
    if Args.MinSeverity <> '' then Settings.MinSeverity := Args.MinSeverity;

    // Projekt-Profile (<Wurzel>\.sca\profiles.json) VOR der Profilpruefung
    // laden - sonst wiese sie ein Profil, das das Projekt mitbringt, als
    // unbekannt ab. Der Katalog behaelt die Wurzel fuer den ganzen Lauf;
    // die Engine (ApplyDetectorThresholds) loest das Profil spaeter aus
    // demselben Stand auf. Ohne Datei bleibt alles wie vorher: keine
    // Zeile, kein Hinweis. Hinweise (kaputte Datei, Namenskollision)
    // gehen wie jede Warnung auf stderr, auch mit --quiet.
    TRuleCatalog.UseProjectRoot(ProjektProfilWurzel(Args));
    for var Hinweis in TRuleCatalog.ProjectProfileNotes do
      WriteLn(ErrOutput, 'WARNING: ', Hinweis);
    if not Args.Quiet then
    begin
      var ProjektNamen : TArray<string> := nil;
      for var ProfName in KnownProfileNames do
        if TRuleCatalog.IsProjectProfile(ProfName) then
          ProjektNamen := ProjektNamen + [ProfName];
      if Length(ProjektNamen) > 0 then
        WriteLn(Format('Project profiles: %s (from %s)',
          [string.Join(', ', ProjektNamen),
           TRuleCatalog.ProjectProfilesFileFor(TRuleCatalog.ProjectRoot)]));
    end;

    // Unbekanntes Profil = Aufruffehler (s. ProfilPruefung). HIER, direkt
    // nach dem Zusammenfuehren von Schalter und ini: weiter oben ist das
    // ini-Profil noch nicht gelesen, weiter unten beginnt schon die
    // Baseline- und Report-Arbeit. Gilt auch fuer --quiet - Fehler gehen immer auf
    // stderr.
    begin
      var ProfilQuelle  : string;
      var ProfilMeldung : string;
      if Args.Profile <> '' then
        ProfilQuelle := '--profile'
      else
        ProfilQuelle := '[Rules] Profile in ' +
          TRepoSettings.ResolvedConfigPath;
      if ProfilPruefung(Settings.Profile, ProfilQuelle, ProfilMeldung) <>
         Integer(cecClean) then
      begin
        WriteLn(ErrOutput, ProfilMeldung);
        Exit(Integer(cecToolError));
      end;
    end;

    // ---- Baseline-Scan-Aufloesung (Konzept_BaselineSca Inkrement 2) ----
    // Praezedenz: --baseline <file> > [Baseline] File= > .sca-Standardort.
    // FRUEH und HART: bei --baseline-scan y ohne existierende Datei bricht
    // der Lauf VOR dem Scan mit cecToolError ab - in CI darf ein
    // Tippfehler nicht lautlos 'alles ist neu' melden. (Der Anzeige-
    // Filter TBaselineSet in EXE/Plugin bleibt bewusst fail-open.)
    var EffBaseline      : string := Args.Baseline;
    var EffWriteBaseline : string := Args.WriteBaseline;
    var BlProjOrGroup    : string := Args.GroupFile;
    if BlProjOrGroup = '' then BlProjOrGroup := Args.ProjectFile;
    // --fail-on: unbekannter Wert wird ABGELEHNT statt wortlos auf
    // 'graded' zu fallen - dieselbe Haerte wie --baseline-scan darunter.
    // Ein CI-Autor, der '--fail-on=warnings' (Plural!) tippt, bekam
    // vorher kommentarlos das Default-Verhalten und wunderte sich ueber
    // Exit-Codes (G7-6). Der Hilfetext nennt genau diese fuenf Werte.
    //
    // Mit derselben Normalisierung pruefen, die ApplyFailOnPolicy seit
    // jeher anwendet (LowerCase+Trim): '--fail-on Error' war immer
    // gueltig und muss es bleiben - die Leerzeichen-Form laeuft roh
    // durch den Parser (finales Review, R2). LOKAL normalisiert, nicht
    // ins Feld zurueck: Args ist ein const-Parameter (E2064), und die
    // Policy normalisiert ihre Eingabe ohnehin selbst noch einmal.
    var FailOnNorm := LowerCase(Trim(Args.FailOn));
    if (FailOnNorm <> '') and (FailOnNorm <> 'graded') and
       (FailOnNorm <> 'none') and (FailOnNorm <> 'error') and
       (FailOnNorm <> 'warning') and (FailOnNorm <> 'hint') then
    begin
      WriteLn(ErrOutput,
        'Error: --fail-on erwartet error|warning|hint|none|graded, ',
        'bekommen: ', Args.FailOn);
      Exit(Integer(cecToolError));
    end;
    var WantBaselineScan : Boolean :=
      SameText(Args.BaselineScan, 'y') or SameText(Args.BaselineScan, 'yes')
      or (Args.BaselineScan = '1');
    if (Args.BaselineScan <> '') and (not WantBaselineScan) and
       not (SameText(Args.BaselineScan, 'n') or
            SameText(Args.BaselineScan, 'no') or (Args.BaselineScan = '0')) then
    begin
      WriteLn(ErrOutput,
        'Error: --baseline-scan erwartet y|n, bekommen: ', Args.BaselineScan);
      Exit(Integer(cecToolError));
    end;
    // Fingerprint-Modus aus dem CLI-Schalter. NUR pruefen und merken -
    // gesetzt wird er unmittelbar vor Write bzw. Apply (s. u.).
    //
    // Warum nicht hier: TAnalysisSession.ApplyConfig ruft
    // ResetEngineConfigDefaults, und dort werden die beiden
    // Baseline-Globals seit 2026-08-08 bewusst zurueckgesetzt (damit ein
    // zweiter Scan im selben Prozess nichts erbt). Ein hier gesetzter
    // Wert waere also beim Scan wieder weg - genau die Falle, in die
    // schon --custom-rules gelaufen ist. Nachgemessen: die Baseline trug
    // trotz '--baseline-path-fingerprint y' weiterhin
    // "pathFingerprint": false.
    var CliPathFp     : Boolean := False;
    var HasCliPathFp  : Boolean := Args.BaselinePathFp <> '';
    if HasCliPathFp then
    begin
      if SameText(Args.BaselinePathFp, 'y') or
         SameText(Args.BaselinePathFp, 'yes') or
         (Args.BaselinePathFp = '1') then
      begin
        CliPathFp := True;
      end
      else if SameText(Args.BaselinePathFp, 'n') or
              SameText(Args.BaselinePathFp, 'no') or
              (Args.BaselinePathFp = '0') then
      begin
        CliPathFp := False;
      end
      else
      begin
        WriteLn(ErrOutput,
          'Error: --baseline-path-fingerprint erwartet y|n, bekommen: ',
          Args.BaselinePathFp);
        Exit(Integer(cecToolError));
      end;
    end;
    if WantBaselineScan then
    begin
      var Probed := TStringList.Create;
      try
        // Der ebenfalls gepruefte CWD-Kandidat des Rueckfalls - die
        // Fehlerliste unten nennt ihn mit, sonst saehe ein CI-Autor, der bis
        // 2026-10-14 CWD-relativ arbeitete, nicht, dass auch sein alter Ort
        // leer war (Review Woche G02-08).
        var CwdCandidate := '';
        if EffBaseline = '' then
        begin
          // Projektrelativ wie EXE und Plugin; existiert die Datei dort
          // nicht, der alte CLI-Weg (relativ zum Arbeitsverzeichnis) -
          // CI-Aufrufe aus einem anderen CWD brachen sonst still
          // (Gegen-Review Welle 1, Major 4). Der Rueckfall wird genannt -
          // mit dem Ort des ersten Versuchs: ohne Projekt (--path) ist das
          // die Scan-Wurzel, nicht "das Projekt" (BaselineConfigDir).
          var UsedCwd: Boolean;
          EffBaseline := TBaseline.ResolveConfiguredWithFallback(
            Settings.BaselineFile, BaselineConfigDir(Args, BlProjOrGroup),
            GetCurrentDir, UsedCwd);
          if not UsedCwd then
            CwdCandidate := TBaseline.ResolveConfigured(Settings.BaselineFile,
              GetCurrentDir);
          if UsedCwd and not Args.Quiet then
          begin
            if BlProjOrGroup <> '' then
              WriteLn('Baseline: [Baseline] File= not found beside the ' +
                'project - using the working directory: ', EffBaseline)
            else
              WriteLn('Baseline: [Baseline] File= not found under the ' +
                'scan root - using the working directory: ', EffBaseline);
          end;
        end;
        if EffBaseline = '' then
          EffBaseline := TBaseline.ResolveBaselinePath(
            BlProjOrGroup, Args.Path, Probed)
        else
        begin
          Probed.Add(EffBaseline);
          // Derselbe Ort (absoluter Eintrag, kein Projekt) steht nur einmal.
          if (CwdCandidate <> '') and not SameText(
               ExpandFileName(CwdCandidate), ExpandFileName(EffBaseline)) then
            Probed.Add(CwdCandidate);
        end;
        if (EffBaseline = '') or not FileExists(EffBaseline) then
        begin
          WriteLn(ErrOutput, 'Error: baseline scan requested but no ' +
            'baseline file found - looked for:');
          for var ProbedLine in Probed do
            WriteLn(ErrOutput, '  ', ProbedLine);
          Exit(Integer(cecToolError));
        end;
        if not Args.Quiet then
          WriteLn('Baseline: ', EffBaseline);
      finally
        Probed.Free;
      end;
    end
    else if (EffBaseline <> '') and not FileExists(EffBaseline) then
    begin
      // Explizit angegebene, fehlende Baseline war frueher ein stiller
      // No-op ('leer laden' -> 0 Drops) - jetzt harter Fehler.
      WriteLn(ErrOutput, 'Error: --baseline file not found: ', EffBaseline);
      Exit(Integer(cecToolError));
    end;
    // Format pruefen, BEVOR gescannt wird: eine verwechselte Datei (typisch
    // ein SARIF-Report) parst zwar als JSON, traegt aber keine Fingerprints -
    // Apply filterte daraufhin nichts und das Gate meldete den kompletten
    // Bestand als neu. Ein falsch-gruenes bzw. falsch-rotes Gate ist der
    // teuerste Zustand fuer ein CI-Werkzeug (Audit 2026-08-08).
    if EffBaseline <> '' then
    begin
      var BlReason : string;
      if not TBaseline.IsBaselineFile(EffBaseline, BlReason) then
      begin
        WriteLn(ErrOutput, 'Error: --baseline is not a baseline file: ',
          EffBaseline);
        WriteLn(ErrOutput, '       ', BlReason);
        Exit(Integer(cecToolError));
      end;
    end;
    // '--write-baseline auto' -> .sca-Standardziel des Scan-Ziels.
    if SameText(EffWriteBaseline, 'auto') then
    begin
      EffWriteBaseline := TBaseline.DefaultBaselineTarget(
        BlProjOrGroup, Args.Path);
      if EffWriteBaseline = '' then
      begin
        WriteLn(ErrOutput, 'Error: --write-baseline auto braucht ' +
          '--project/--project-group oder --path');
        Exit(Integer(cecToolError));
      end;
    end;
    // ApplyDetectorThresholds (volle Config-Anwendung) macht jetzt
    // uEngineApi.Run via Req.ApplyRepoIni mit denselben Overrides; Settings
    // hier bleibt nur fuer Profile-Read (Fixture-Default + Message unten).
    // Das aktive Regelset IMMER nennen (ausser --quiet). Bis 0.9.8 erschien
    // diese Zeile nur, wenn --profile oder --min-severity explizit uebergeben
    // wurden - kam das Profil aus der analyser.ini, schwieg die CLI. Ein
    // 'ide-fast' in der INI liefert fuer Hinweis-Regeln NULL Funde, und der
    // Aufrufer sieht als einzige Erklaerung eine leere Ergebnisliste. Genau
    // dieser Fall hat in der Entwicklung eine Fehldiagnose ('Binary kaputt')
    // ausgeloest; er ist die haeufigste Support-Frage, die aus einer einzigen
    // Ausgabezeile beantwortbar ist.
    if not Args.Quiet then
    begin
      var ProfileSrc  : string;
      var SeveritySrc : string;
      // Herkunft NICHT am Wert festmachen, sondern daran, ob die INI
      // ueberhaupt existiert. Vorher stand auf einem frischen Rechner
      // 'analyser.ini' in der Zeile, obwohl keine da war - beim
      // Erste-Minuten-Durchlauf 2026-08-02 aufgefallen. Wer dem Hinweis
      // folgt und die Datei sucht, findet nichts.
      var HasIni : Boolean := FileExists(TRepoSettings.ResolvedConfigPath);
      if Args.Profile <> '' then ProfileSrc := '--profile'
      else if HasIni and (ProfileFromIni <> '') then ProfileSrc := 'analyser.ini'
      else ProfileSrc := 'Default';
      if Args.MinSeverity <> '' then SeveritySrc := '--min-severity'
      else if HasIni then SeveritySrc := 'analyser.ini/Default'
      else SeveritySrc := 'Default';
      // Zahl ueber dieselbe Leer-Regel wie die Engine (s. AktiveRegelAnzahl).
      WriteLn(Format('Rule-set: Profile=%s (%s), MinSeverity=%s (%s), %d rules active',
        [Settings.Profile, ProfileSrc, Settings.MinSeverity, SeveritySrc,
         AktiveRegelAnzahl(Settings.Profile)]));
    end;

    // Per-Detector-Timing aktivieren wenn --time-detectors angefordert.
    // Engine-internes AOnTime-Lambda erkennt das nil-vs-Assigned und
    // summiert pro Detektor ueber den gesamten Scan.
    if Args.TimeDetectors then
      gDetectorTimings := TDictionary<string, TPair<Int64, Integer>>.Create;

    // Trefferzaehlung je FP-Gate (--gate-stats). Zweck ist die
    // GEGENrichtung zur ueblichen Frage: nicht welches Gate viel faengt,
    // sondern welches gar nichts mehr tut - ein Gate mit null Treffern
    // ueber den Referenzkorpus ist ein belegbarer Loeschkandidat statt
    // einer Vermutung. uGateStats zaehlt ungeschuetzt, deshalb gilt wie
    // bei den Timings: seriell.
    if Args.GateStats then
      gGateHits := TDictionary<string, Integer>.Create;

    // C.5 Telemetrie: pro suppressed Finding eine CSV-Zeile sammeln,
    // wenn --telemetry-csv <file> aktiv ist. uSuppression appendet
    // wenn gSuppressionTelemetry assigned ist.
    if Args.TelemetryCsv <> '' then
      gSuppressionTelemetry := TSuppressionTelemetry.Create;

    // Test-Fixture-Auto-Default je nach Profile (wenn vom User nicht
    // explizit per --hide-/--show-test-fixtures ueberschrieben):
    //   * strict         -> AUS (User will alles sehen)
    //   * default        -> AN  (Production-Code-Focus)
    //   * selftest-quiet -> AN  (Dogfooding ohne Fixture-Noise)
    //   * andere/custom  -> AUS (konservativer Default)
    var EffectiveHideTestFixtures: Boolean;
    if Args.HideTestExplicit then
      EffectiveHideTestFixtures := Args.HideTestFixtures
    else
      EffectiveHideTestFixtures :=
        TFixtureFilter.AutoHidesFixtures(Settings.Profile);

    try
      // Request fuer die Engine-Facade bauen. Config kommt aus der repo-INI
      // (Req.ApplyRepoIni) mit denselben Arg-Overrides wie zuvor; ConfigRoot =
      // Args.Path, weil das Scan-Ziel davon abweichen kann (Single-File).
      // IFDEF-Defines + Profil/Severity wandern als Request-Felder statt als
      // globaler State. Scope-Wahl + VCS-Enumeration + Early-Exit bleiben hier
      // CLI-Policy; die Datei-Liste geht via ssFileList an Run.
      var Req := TScanRequest.Init;
      Req.ApplyRepoIni    := True;
      Req.ConfigRoot      := Args.Path;
      Req.Profile         := Args.Profile;
      Req.MinSeverityName := Args.MinSeverity;
      // Dialekt (Lazarus A2/A3): eine Uebersetzungsstelle fuer Request
      // und VCS-Filter - s. CliDialekt.
      Req.Dialect := CliDialekt(Args);
      // Opt-in UnusedUses/SCA007 (Recall-Fix 2026-09-19): bis hierher
      // wurde das Feld NIE gesetzt - Init-Default False, und
      // uStaticAnalyzer2 gatet den Detektor darauf. Der ini-Schalter
      // und die strict-Zusage ("alle + opt-in") greifen erst mit
      // dieser Zeile auch im CLI. Settings.Profile traegt an dieser
      // Stelle bereits die --profile-Praezedenz.
      Req.UsesCheck := EffektiverUsesCheck(Settings.UsesCheck,
        Settings.Profile);
      // Perf Stufe 2 (2026-07-25): opt-in Per-File-Parallelisierung.
      // Gate-Rueckfall auf seriell (AutoDiscovery/Custom-Rules/Timings)
      // entscheidet die Engine selbst (uStaticAnalyzer2).
      //
      // 2026-08-08: Der Modus ist DEFEKT (s. Hilfetext). Wer ihn trotzdem
      // setzt, bekommt eine unuebersehbare Warnung auf stderr - still
      // falsche Ergebnisse sind fuer ein CI-Werkzeug der teuerste
      // Seit 2026-08-20 ist der Modus thread-sicher und deterministisch
      // (Thread-ID-Regex-Cache in den elf betroffenen Detektoren; Beweis:
      // 5 serielle + 5 parallele Laeufe = EIN SARIF-Hash). Der fruehere
      // DEFEKT-Warnblock ist damit Geschichte - was bleibt, ist der
      // fehlende Tempogewinn, und DEN sagt der Hinweis ehrlich an.
      if Args.Parallel then
      begin
        WriteLn(ErrOutput, '');
        WriteLn(ErrOutput, 'Hinweis: --parallel ist seit 2026-08-20 deterministisch (Ergebnis');
        WriteLn(ErrOutput, '         byte-identisch zum seriellen Lauf), bringt aber KEINEN');
        WriteLn(ErrOutput, '         Tempogewinn - die serielle Vorphase dominiert die Wandzeit.');
        WriteLn(ErrOutput, '');
      end;
      Req.Parallel        := Args.Parallel;
      Req.ParallelWorkers := StrToIntDef(Args.ParallelWorkers, 0);
      if not EffectiveIfdefAware then
        // Doppelzweig-Sicht: der Init-Default (DefaultIfdefDefines)
        // muss AKTIV geleert werden, sonst bliebe er stehen.
        Req.IfdefDefines := nil
      else if EffectiveIfdefDefines <> '' then
        Req.IfdefDefines := EffectiveIfdefDefines.Split([',', ';']);
      // Init-Default ist True; nur der Opt-out muss aktiv leeren.
      if Args.NoInclDefines then
        Req.IncludeDefines := False;
      // Custom-Rules: der Pfad MUSS in den Request. Der CLI laedt die YAML
      // zwar schon oben (fuer die Frueh-Validierung und die Meldung
      // "Loaded N custom rule(s)"), aber danach ruft
      // TAnalysisSession.ApplyConfig ueber ApplyRepoIni die
      // ApplyDetectorThresholds - und deren else-Zweig ruft ClearRules,
      // sobald in der analyser.ini kein [Detectors] CustomRulesFile steht
      // (uRepoSettings:1608). Bis 2026-08-08 blieb Req.CustomRulesPath
      // deshalb leer, die frisch geladenen Regeln wurden geloescht, und
      // der Lauf meldete "Loaded 2 custom rule(s)" bei null Funden -
      // reproduziert mit 2 Regeln x 4 Treffern = 8 erwarteten Funden.
      // Mit gesetztem Pfad laedt ApplyConfig sie NACH dem INI-Schritt neu
      // (uEngineApi:419) - das repariert zugleich die Praezedenz: der
      // explizite Schalter gewinnt jetzt gegen die INI, nicht umgekehrt.
      Req.CustomRulesPath := Args.CustomRules;

      // Diff-Mode A<->B: nur zwischen Commits geaenderte Dateien (PR-Review).
      if Args.Diff <> '' then
      begin
        Files := TVcsChanges.GetChangedPasFilesDiff(Args.Path, Args.Diff, RepoInfo, Settings,
          CliDialekt(Args));
        // nil und leer sind zwei WELTEN (G7-1): nil heisst, git konnte die
        // Frage nicht beantworten - kein Repo, kein git, Range nicht
        // aufloesbar (Shallow-Clone ohne gefetchte Base ist der GitHub-
        // Actions-DEFAULT). Das als "nichts geaendert" mit Exit 0 zu
        // werten machte jede Pipeline gruen, die gar nichts gescannt hat.
        // Auf stderr und OHNE Quiet-Ruecksicht: Fehler haben in --quiet
        // nichts zu suchen ausser ihrer Meldung.
        if Files = nil then
        begin
          WriteLn(ErrOutput, 'ERROR: --diff ', Args.Diff, ': ', RepoInfo);
          Exit(Integer(cecToolError));
        end;
        if Files.Count = 0 then
        begin
          if not Args.Quiet then
            WriteLn('No .pas files differ in range ', Args.Diff, '. ', RepoInfo);
          // Berichte trotzdem schreiben - s. SchreibeLeereBerichte.
          Exit(SchreibeLeereBerichte);
        end;
        if not Args.Quiet then
          WriteLn(RepoInfo);
        Req.Scope := ssFileList;
        Req.Files := Files.ToStringArray;
        Req.Path  := Args.Path;
        Req.IndexRoot := Args.IndexRoot;
      end
      // Branch-Mode: VCS-geaenderte Dateien ermitteln, dann analysieren
      else if Args.Branch then
      begin
        Files := TVcsChanges.GetChangedPasFilesAuto(Args.Path, RepoInfo, Settings,
          CliDialekt(Args));
        // s. --diff oben: nil = VCS-Fehler, leer = ehrlich nichts geaendert.
        if Files = nil then
        begin
          WriteLn(ErrOutput, 'ERROR: --branch: ', RepoInfo);
          Exit(Integer(cecToolError));
        end;
        if Files.Count = 0 then
        begin
          if not Args.Quiet then
            WriteLn('No VCS-changed .pas files found. ', RepoInfo);
          // Berichte trotzdem schreiben - s. SchreibeLeereBerichte.
          Exit(SchreibeLeereBerichte);
        end;
        if not Args.Quiet then
          WriteLn(Format('Analyzing %d changed file(s). %s', [Files.Count, RepoInfo]));
        Req.Scope := ssFileList;
        Req.Files := Files.ToStringArray;
        Req.Path  := Args.Path;
        Req.IndexRoot := Args.IndexRoot;
      end
      // Projekt-Mode (Scan-Scope-Konzept 2026-07-20): .dproj-Dateiliste
      else if Args.ProjectFile <> '' then
      begin
        if not Args.Quiet then
          WriteLn('Analyzing project: ', Args.ProjectFile);
        Req.Scope     := ssProject;
        Req.Path      := Args.ProjectFile;
        Req.IndexRoot := Args.IndexRoot;
      end
      // Projektgruppen-Mode: .groupproj -> Union aller Projekt-Listen
      else if Args.GroupFile <> '' then
      begin
        if not Args.Quiet then
          WriteLn('Analyzing project group: ', Args.GroupFile);
        Req.Scope     := ssProjectGroup;
        Req.Path      := Args.GroupFile;
        Req.IndexRoot := Args.IndexRoot;
      end
      // Single-File-Mode
      else if Args.SingleFile <> '' then
      begin
        if not Args.Quiet then
          WriteLn('Analyzing: ', Args.SingleFile);
        Req.Scope := ssSingleFile;
        Req.Path  := Args.SingleFile;
      end
      // Full-Recursive-Mode
      else
      begin
        if not Args.Quiet then
          WriteLn('Analyzing recursively: ', Args.Path);
        Req.Scope := ssRecursive;
        Req.Path  := Args.Path;

        // dlAuto V2 (D5, 2026-09-19; Zuschnitt Konzept_DlAutoV2,
        // Option A - Partitions-Doppellauf im CLI, KEIN per-File-
        // View-State in der Engine): --dialect=auto klassifiziert
        // jede Datei einzeln (AutoDialektFuerDatei) statt nur die
        // Wurzel. In Mischbaeumen (9 der 28 Korpus-Repos!) laeuft
        // die fpc-Partition als EIGENER ssFileList-Lauf mit dlFpc;
        // die Findings werden unten in Enumerationsreihenfolge
        // gemergt, alles Nachgelagerte sieht EINE Liste.
        // Nur ssRecursive: --file hat genau eine Datei (V1-Aufwaerts
        // reicht), --project erzwingt den Dialekt per Scope (A5),
        // --diff/--vcs bleiben dokumentiert V1.
        if SameText(Args.Dialect, 'auto') then
          PartitioniereAutoV2(Args, Req, AutoAlleDateien, AutoZweiteFiles);
      end;

      // Zentraler Engine-Aufruf (ersetzt die bisher 3x duplizierte
      // Orchestrierung - jetzt eine Facade fuer CLI/IDE/Form).
      var Ses := TAnalysisSession.Create;
      try
        var Res := Ses.Run(Req);
        try
          Findings := Res.ReleaseFindings;   // Ownership -> CLI (finally gibt frei)
        finally
          Res.Free;
        end;
      finally
        Ses.Free;
      end;

      // dlAuto V2, zweiter Teillauf (fpc-Partition) + deterministischer
      // Merge. Die Nachverarbeitung (Fixture-Filter, Baseline, Reports,
      // Exit-Code) laeuft danach unveraendert auf der EINEN Liste.
      if Length(AutoZweiteFiles) > 0 then
      begin
        var Req2 := Req;                    // Record-Kopie: Profil/Defines/... identisch
        Req2.Files   := AutoZweiteFiles;
        Req2.Dialect := dlFpc;
        var Ses2 := TAnalysisSession.Create;
        try
          var Res2 := Ses2.Run(Req2);
          try
            FindingsFpc := Res2.ReleaseFindings;
          finally
            Res2.Free;
          end;
        finally
          Ses2.Free;
        end;
        // Merge in GESAMT-Enumerationsreihenfolge (AutoAlleDateien),
        // innerhalb einer Datei stabil - zwei auto-Laeufe hinterein-
        // ander liefern damit identische Reihenfolge (Determinismus-
        // Zusage des Konzepts).
        var NachDatei := TDictionary<string, TList<TLeakFinding>>.Create;
        var Gemerged  := TObjectList<TLeakFinding>.Create(True);
        try
          for var Quelle in [Findings, FindingsFpc] do
            for var Fnd in Quelle do
            begin
              var Liste: TList<TLeakFinding>;
              if not NachDatei.TryGetValue(Fnd.FileName, Liste) then
              begin
                Liste := TList<TLeakFinding>.Create;
                NachDatei.Add(Fnd.FileName, Liste);
              end;
              Liste.Add(Fnd);
            end;
          // Ownership wandert Fund fuer Fund nach Gemerged.
          Findings.OwnsObjects    := False;
          FindingsFpc.OwnsObjects := False;
          for var Datei in AutoAlleDateien do
          begin
            var Liste: TList<TLeakFinding>;
            if NachDatei.TryGetValue(Datei, Liste) then
            begin
              for var Fnd in Liste do
                Gemerged.Add(Fnd);
              Liste.Clear;
            end;
          end;
          // Sicherheitsnetz: Funde ausserhalb der Enumerationsliste
          // (darf es bei ssFileList nicht geben - die Konfigurations-
          // dateien von SCA201 stehen am Ende von AutoAlleDateien) haengen
          // hinten an, statt zu leaken oder still zu verschwinden.
          for var Paar in NachDatei do
            for var Fnd in Paar.Value do
              Gemerged.Add(Fnd);
          FreeAndNil(Findings);
          FreeAndNil(FindingsFpc);
          Findings := Gemerged;
          Gemerged := nil;
        finally
          for var Paar in NachDatei do
            Paar.Value.Free;
          NachDatei.Free;
          Gemerged.Free;
        end;
      end;
      FreeAndNil(AutoAlleDateien);

      // --parallel angenommen, aber seriell gelaufen? Das sagen. Der
      // Rueckfall ist Absicht (Determinismus geht vor Tempo), aber
      // schweigend war er eine Falle: der Aufrufer glaubt, parallel zu
      // messen, und misst seriell. Auf ErrOutput, damit --quiet-Pipelines,
      // die stdout weiterverarbeiten, die Warnung trotzdem sehen.
      if Args.Parallel and (gParallelDeclineReason <> '') then
      begin
        // Erst stdout leeren. Gehen beide Stroeme in dasselbe Terminal,
        // zerreissen sie sich sonst mitten im Wort - beobachtet:
        // "...ueber die DateireihenSummary: 0 Error(s)...folge und ist".
        // Der Inhalt stimmt, lesbar ist es nicht.
        Flush(Output);
        WriteLn(ErrOutput,
          'Hinweis: --parallel war gesetzt, der Scan lief aber seriell - '
          + gParallelDeclineReason + '.');
        Flush(ErrOutput);
      end;
    except
      // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
      on E: Exception do
      begin
        WriteLn(ErrOutput, 'Tool error: ', E.ClassName, ': ', E.Message);
        // E3 (2026-11-14): erschoepfter Speicher bricht den Scan in der
        // Engine ab, statt ein lueckenhaftes Ergebnis (SCA006 je Datei) zu
        // liefern - Exit 99, kein Bericht. Der Ausweg gehoert zur Meldung
        // (ToolErrorHint, je Bitbreite). E4c (2026-11-14, Review m4): eine
        // gescheiterte Thread-Erzeugung ist derselbe Speicher-Abbruch; die
        // Engine reicht die EThread unveraendert durch, damit ihr Text
        // (Windows-Fehler) oben in der 'Tool error'-Zeile steht. Bei
        // --parallel kommt der naehere Ausweg dazu: weniger Worker.
        WriteToolErrorHints(E, Args.Parallel);
        Exit(Integer(cecToolError));
      end;
    end;

    if Findings = nil then
      Findings := TObjectList<TLeakFinding>.Create(True);

    // ---- Test-Fixture-Filter (vor Baseline + Output) ----
    // Findings aus uTest*/Sample/Demo-Files droppen wenn Profile dies
    // verlangt (Auto-Default) bzw. --hide-test-fixtures explizit gesetzt.
    // fkFileReadError bleibt drin (Diagnostic-Befund), kein Profile-Filter.
    if EffectiveHideTestFixtures then
    begin
      // Betroffene DATEIEN mitfuehren, nicht nur zaehlen - siehe die
      // Ausgabe unten.
      var DroppedFiles := TStringList.Create;
      try
        DroppedFiles.Sorted := True;
        DroppedFiles.Duplicates := dupIgnore;
        // Die Schleife lag frueher hier - Praedikat,
        // Lesefehler-Ausnahme und Pfad-Anchoring ueber die Scanwurzel
        // sind jetzt TFixtureFilter.Apply in der Engine. Verhalten
        // unveraendert; der Punkt war, dass EXE und Plugin dieselbe
        // Regel rufen KOENNEN, statt dass sie nur hier existiert.
        //
        // Anker via FixtureFilterAnker statt Args.Path (Blocker-Fix,
        // s. Deklaration): --file/--project/--project-group haben
        // KEIN Args.Path, und ohne Anker warf der Filter explizit
        // benannte Ziele unter .../tests/... komplett weg.
        var FixtureDropped := TFixtureFilter.Apply(Findings,
          FixtureFilterAnker(Args), DroppedFiles);

        // ERSTE-MINUTEN-FALLE (Durchlauf 2026-08-02): der Filter greift bei
        // Profil 'default' automatisch, und zu den Mustern gehoeren
        // '*Demo.pas', '*Sample.pas' und 'MeineUnit.pas'. Das sind Namen aus
        // UNSEREM Korpus, aber auch genau die, die ein Neuanwender beim
        // Ausprobieren vergibt. Wer seine erste Datei 'Demo.pas' nennt,
        // bekam bisher 'Summary: 0 findings' und eine Zeile, die weder die
        // Datei nannte noch sagte, wie man sie sichtbar macht - und schloss
        // daraus, das Werkzeug funktioniere nicht.
        //
        // Jetzt: die betroffenen Dateien werden genannt, und wenn NICHTS
        // uebrig bleibt, steht die Abhilfe direkt daneben.
        if (not Args.Quiet) and (FixtureDropped > 0) then
        begin
          var Names := DroppedFiles.CommaText;
          if DroppedFiles.Count > MAX_NAMED_FIXTURE_FILES then
            Names := Format('%d Dateien', [DroppedFiles.Count]);
          WriteLn(Format('Test-fixture filter: %d findings dropped in %s',
                         [FixtureDropped, Names]));
          if Findings.Count = 0 then
            WriteLn('  -> nichts uebrig. Wenn das eigener Code ist: '
                  + '--show-test-fixtures');
        end;
      finally
        DroppedFiles.Free;
      end;
    end;

    // ---- Zuschnitt des Baseline-Fingerprints (TBaselineScope) ----
    // EINMAL gebaut, fuer Snapshot UND Filter: Modus aus der INI
    // ([Baseline] PathInFingerprint, via ApplyDetectorThresholds in der
    // Globalen) bzw. aus dem CLI-Override, Wurzel nach der Regel in
    // ForProject. Ein halb gesetzter Zuschnitt (Modus ja, Wurzel leer -
    // Befund A) ist hier damit nicht mehr konstruierbar.
    var BlScope := TBaselineScope.ByFileName;
    if (EffWriteBaseline <> '') or (EffBaseline <> '') then
    begin
      if HasCliPathFp then
      begin
        uSCAConsts.BaselinePathFingerprint := CliPathFp;
      end;
      if uSCAConsts.BaselinePathFingerprint then
      begin
        BlScope := TBaselineScope.ForProject(BlProjOrGroup, Args.Path);
      end;
      // GRENZE (Schritt-6-Teilumfang): die Globale Wurzel wird weiter
      // gesetzt, weil der HTML-Export unten seinen Fingerprint noch ueber
      // die parameterlose TBaseline.Fingerprint-Fassung (FromGlobals)
      // zieht. Faellt, sobald TExporterHtml.Run einen Zuschnitt traegt.
      uSCAConsts.BaselineFingerprintRoot :=
        TBaselineScope.RootForProject(BlProjOrGroup, Args.Path);
    end;

    // ---- Snapshot fuer kuenftige Baseline ----
    // MUSS vor dem Baseline-FILTER laufen: TBaseline.Apply veraendert die
    // Findings-Liste destruktiv. Bis 2026-08-08 stand dieser Block
    // dahinter, weshalb '--baseline alt --write-baseline neu' - das
    // naheliegende Auffrischen, das sogar in der eigenen CI-Doku stand -
    // nur die NEUEN Funde in die Baseline schrieb. Nachgemessen: aus 226
    // Eintraegen wurden 0, und der naechste Build meldete den gesamten
    // Altbestand erneut. Eine Baseline ist ein Abbild des IST-Zustands,
    // nicht der Differenz.
    if EffWriteBaseline <> '' then
    begin
      try
        // Kein ForceDirectories mehr hier: TBaseline.Write legt das
        // Zielverzeichnis selbst an (und vertraegt anders als der
        // Aufruf hier einen blossen Dateinamen ohne Verzeichnisanteil).
        // Die GESCHRIEBENE Anzahl melden, nicht Findings.Count: Lesefehler
        // sind nicht baseline-faehig und werden von Write uebersprungen.
        var BlWritten := TBaseline.Write(Findings, EffWriteBaseline, BlScope);
        if not Args.Quiet then
          WriteLn(Format('Baseline written: %s (%d findings)',
            [EffWriteBaseline, BlWritten]));
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
        begin
          // Ein nicht geschriebener Snapshot ist ein Werkzeugfehler: der
          // naechste Lauf haette sonst still die falsche Vergleichsbasis.
          WriteLn(ErrOutput, 'Baseline write error: ', E.Message);
          Exit(Integer(cecToolError));
        end;
      end;
    end;

    // ---- Baseline-Filter (vor Output / Exit-Code) ----
    if EffBaseline <> '' then
    begin
      try
        // Zuschnitt BlScope, s.o. - derselbe Wert wie beim Snapshot,
        // damit Schreiben und Lesen nicht auseinanderlaufen koennen.
        var BlWarnings := TStringList.Create;
        var Dropped : Integer;
        try
          Dropped := TBaseline.Apply(Findings, EffBaseline, BlScope,
            BlWarnings);
          for var BlWarn in BlWarnings do
            WriteLn(ErrOutput, 'Baseline warning: ', BlWarn);
        finally
          BlWarnings.Free;
        end;
        if (not Args.Quiet) and (Dropped > 0) then
          WriteLn(Format('Baseline filtered: %d known findings dropped (%s)',
            [Dropped, EffBaseline]));
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
          WriteLn(ErrOutput, 'Baseline read warning: ', E.Message);
        // Baseline-Fehler ist nicht fatal - Lauf geht ohne Filter weiter
      end;
    end;

    // SARIF-Output (wenn angefordert)
    if Args.ReportSarif <> '' then
    begin
      try
        TSARIFWriter.WriteFile(Args.ReportSarif, Findings, Args.BaseDir,
                               SCA_VERSION, SCA_TOOLNAME,
                               SarifOptionenVon(Args));
        if not Args.Quiet then
          WriteLn('SARIF report written: ', Args.ReportSarif);
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
        begin
          WriteLn(ErrOutput, 'SARIF write error: ', E.Message);
          Exit(Integer(cecToolError));
        end;
      end;
    end;

    // HTML Code-Review-Report (wenn angefordert). Wiederverwendet TExporterHtml
    // aus der GUI-Pfad, daher self-contained mit Filter/Sort/Snippets.
    if Args.ReportHtml <> '' then
    begin
      try
        // SourceFile = leer -> kein Snippet-Embed, weil das vollstaendige
        // Repo gescannt wurde; Findings tragen pro Item ihren eigenen FileName.
        // Args.BaseDir defaultet auf Args.Path (s. Arg-Parsing) - damit
        // stehen im Report Relativpfade statt blosser Dateinamen.
        // AD1: Settings.Profile ist das EFFEKTIVE Profil (Args.Profile
        // hat es oben ueberschrieben, sonst steht der INI-Wert drin) -
        // genau das gehoert in den sca-meta-Block.
        var HtmlOpts: THtmlReportOptions;
        HtmlOpts.BaseDir := Args.BaseDir;
        HtmlOpts.MaxRows := HtmlZeilenBudget(Args);
        HtmlOpts.Profile := Settings.Profile;
        // Editorhilfen: Voreinstellung an, --html-no-editor-help schaltet ab.
        HtmlOpts.EditorHelp := not Args.HtmlNoEditorHelp;
        TExporterHtml.Run(Findings, Args.ReportHtml, HtmlOpts);
        if not Args.Quiet then
          WriteLn('HTML report written: ', Args.ReportHtml);
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
        begin
          WriteLn(ErrOutput, 'HTML write error: ', E.Message);
          Exit(Integer(cecToolError));
        end;
      end;
    end;

    // CSV-Output (Excel, Pivot, schnelles Auszaehlen).
    if Args.ReportCsv <> '' then
    begin
      try
        TExporter.ExportCsv(Findings, Args.ReportCsv, Args.BaseDir);
        if not Args.Quiet then
          WriteLn('CSV report written: ', Args.ReportCsv);
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
        begin
          WriteLn(ErrOutput, 'CSV write error: ', E.Message);
          Exit(Integer(cecToolError));
        end;
      end;
    end;

    // JSON-Output (eigene Skripte, Ticket-Automatisierung).
    if Args.ReportJson <> '' then
    begin
      try
        TExporter.ExportJson(Findings, Args.ReportJson, Args.BaseDir);
        if not Args.Quiet then
          WriteLn('JSON report written: ', Args.ReportJson);
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
        begin
          WriteLn(ErrOutput, 'JSON write error: ', E.Message);
          Exit(Integer(cecToolError));
        end;
      end;
    end;

    // Sonar Generic Issue Format (P1 - todo-sonar.md)
    if Args.SonarExport <> '' then
    begin
      try
        var OutsideBase := TSonarGenericWriter.WriteFile(
          Args.SonarExport, Findings, Args.BaseDir,
          Args.SonarKeepDowngraded);
        if not Args.Quiet then
          WriteLn('Sonar Generic report written: ', Args.SonarExport);
        // Pfade ausserhalb von --base-dir bleiben absolut, und Sonar wirft
        // solche Issues still als "unknown files" weg. Ohne Hinweis sieht
        // man im Dashboard nur, dass Funde fehlen - nicht warum.
        if OutsideBase > 0 then
        begin
          WriteLn(ErrOutput, Format(
            'WARNING: %d issue(s) point outside --base-dir and keep an ' +
            'absolute path.', [OutsideBase]));
          WriteLn(ErrOutput,
            '         SonarQube discards those as "unknown files". Set ' +
            '--base-dir to the same root the scanner uses.');
        end;
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
        begin
          WriteLn(ErrOutput, 'Sonar export error: ', E.Message);
          Exit(Integer(cecToolError));
        end;
      end;
    end;

    WriteSummary(Findings, Args.Quiet);
    // Per-Detector-Timing-Tabelle wenn --time-detectors aktiv. NACH dem
    // Summary damit Quiet-Mode-User die Tabelle bekommen waehrend die
    // Finding-Auflistung weiter unterdrueckt bleibt.
    if Args.TimeDetectors and Assigned(gDetectorTimings) then
      WriteDetectorTimingsMarkdown(Args.TimeDetectorsOut);
    // Gate-Trefferzahlen. Ein Schalter, der wortlos nichts tut, ist
    // schlimmer als einer, der fehlt - deshalb sagt die Ausgabe auch
    // dann etwas, wenn kein einziges Gate gegriffen hat.
    if Args.GateStats and Assigned(gGateHits) then
    begin
      WriteLn;
      WriteLn('Gate hits (FP gates that actually fired):');
      if gGateHits.Count = 0 then
        WriteLn('  none - no gate fired during this scan')
      else
        Write(GateStatsReport);
    end;
    // C.5 Telemetrie: CSV schreiben wenn aktiviert.
    if (Args.TelemetryCsv <> '') and Assigned(gSuppressionTelemetry) then
    begin
      try
        gSuppressionTelemetry.SaveCsv(Args.TelemetryCsv, False);
        if not Args.Quiet then
          WriteLn(Format('Telemetry: %d suppression-hits written to %s',
            [gSuppressionTelemetry.Count, Args.TelemetryCsv]));
      except
        // noinspection ExceptionTooGeneral (CLI-Action-Grenze: Top-Level-Report auf stderr)
        on E: Exception do
          WriteLn(ErrOutput, 'Telemetry write error: ', E.Message);
      end;
    end;
    Result := CalcExitCode(Findings);
    // Lesefehler-Flag NEBEN dem Raw-Code: ApplyFailOnPolicy sieht sonst nur
    // die Spitze der Rangleiter (z.B. 1 = Hints) und wuerde den Lauf auf 0
    // druecken, obwohl Dateien ungelesen blieben. Dieselbe Quelle wie die
    // Summary-Zeile - Exit-Code und Ausgabe koennen nicht auseinanderlaufen.
    var CntE, CntW, CntH, CntRe: Integer;
    CountBySeverity(Findings, CntE, CntW, CntH, CntRe);
    // --fail-on User-Policy ggf. anwenden (Default: graded = Raw beibehalten)
    Result := ApplyFailOnPolicy(Result, Args.FailOn, CntRe);
  finally
    FreeAndNil(gDetectorTimings);
    FreeAndNil(gGateHits);
    if Assigned(gSuppressionTelemetry) then
      FreeAndNil(gSuppressionTelemetry);
    Findings.Free;
    Files.Free;
    FindingsFpc.Free;        // dlAuto V2: nur im Exception-Fall noch belegt
    AutoAlleDateien.Free;    // dlAuto V2: dito
    // G2-5-Hook: alle Reports und ContextHashes sind geschrieben - ab
    // hier ist der Text-Cache totes Gewicht. Im Einmal-Prozess der CLI
    // fast symbolisch, aber derselbe Vertrag wie bei den residenten
    // Consumern, und Tests/eingebettete Nutzer von Run profitieren.
    TAnalysisSession.ReleaseTransientCaches;
    Settings.Free;
  end;
end;

class function TConsoleRunner.RunFromCmdLine: Integer;
begin
  Result := Run(ParseSysArgs);
end;

{ ---- Output ---- }

class procedure TConsoleRunner.CountBySeverity(
  const Findings: TObjectList<TLeakFinding>;
  out Errors, Warnings, Hints, ReadErrors: Integer);
// Klassifikations-Kern von WriteSummary + CalcExitCode. Sonderfall:
// fkFileReadError landet ausschliesslich in ReadErrors - seine Severity
// wird bewusst ignoriert (Exit-Code 4 = I/O-Problem, siehe Unit-Header).
var
  F : TLeakFinding;
begin
  Errors     := 0;
  Warnings   := 0;
  Hints      := 0;
  ReadErrors := 0;
  for F in Findings do
  begin
    if F.Kind = fkFileReadError then Inc(ReadErrors)
    else case F.Severity of
      lsError   : Inc(Errors);
      lsWarning : Inc(Warnings);
      lsHint    : Inc(Hints);
    else
      ; // TLeakSeverity kennt exakt lsError/lsWarning/lsHint - alle Werte
        // sind oben abgedeckt. Der leere else-Zweig ist nur da, um SCA168
        // (DefaultCaseInCaseStatement) zu bedienen, das die Vollstaendigkeit
        // des case nicht prueft; am Verhalten aendert er nichts.
    end;
  end;
end;

class function TConsoleRunner.ToolErrorHint(AClass: TClass): string;
begin
  Result := '';
  if Assigned(AClass) and AClass.InheritsFrom(EOutOfMemory) then
    {$IFDEF CPU32BITS}
    Result := 'The scan ran out of memory and was aborted; no report was ' +
      'written. Narrow --path, or run the 64-bit build.';
    {$ELSE}
    // Der 64-Bit-Build hat keinen groesseren Bruder - nur Eingrenzen hilft.
    Result := 'The scan ran out of memory and was aborted; no report was ' +
      'written. Narrow --path.';
    {$ENDIF}
end;

class function TConsoleRunner.ParallelThreadHint(E: TObject;
  AParallel: Boolean): string;
begin
  Result := '';
  if AParallel and IsThreadCreationFailure(E) then
    Result := 'With --parallel every worker reserves its own stack: use ' +
      'fewer --parallel-workers, or run without --parallel (it is not ' +
      'faster on large trees).';
end;

class procedure TConsoleRunner.WriteToolErrorHints(E: Exception;
  AParallel: Boolean);
// Der Ausweg je Bitbreite (ToolErrorHint) - eine gescheiterte Thread-
// Erzeugung zaehlt dabei als Speicher (E4c, IsMemoryExhaustion) -, bei
// --parallel dazu der naehere Ausweg, weniger Worker (ParallelThreadHint).
var
  Hint : string;
begin
  if IsMemoryExhaustion(E) then
    Hint := ToolErrorHint(EOutOfMemory)
  else
    Hint := ToolErrorHint(E.ClassType);
  if Hint <> '' then
    WriteLn(ErrOutput, Hint);
  Hint := ParallelThreadHint(E, AParallel);
  if Hint <> '' then
    WriteLn(ErrOutput, Hint);
  Hint := MemoryCorruptionHint(E);
  if Hint <> '' then
    WriteLn(ErrOutput, Hint);
end;

class function TConsoleRunner.MemoryCorruptionHint(E: TObject): string;
begin
  Result := '';
  if IsMemoryCorruptionFault(E) then
    Result := 'The scan was aborted after a memory access fault that ' +
      'points to corrupted memory; no report was written. Please report ' +
      'it - set SCA_CRASH_STACK=1 and run again to log the stack.';
end;

class procedure TConsoleRunner.WriteSummary(
  const Findings: TObjectList<TLeakFinding>; Quiet: Boolean);
var
  F             : TLeakFinding;
  CntErr        : Integer;
  CntWarn       : Integer;
  CntHint       : Integer;
  CntFileErr    : Integer;
begin
  CountBySeverity(Findings, CntErr, CntWarn, CntHint, CntFileErr);

  if not Quiet then
  begin
    WriteLn('');
    for F in Findings do
      WriteLn(Format('%s  %s:%s  %s  %s',
        [F.SeverityText, F.FileName, F.LineNumber,
         KindName(F.Kind), F.MissingVar]));
    WriteLn('');
  end;

  WriteLn(Format('Summary: %d Error(s), %d Warning(s), %d Hint(s), %d Read Error(s)',
    [CntErr, CntWarn, CntHint, CntFileErr]));
end;

class function TConsoleRunner.CalcExitCode(
  const Findings: TObjectList<TLeakFinding>): Integer;
var
  CntErr     : Integer;
  CntWarn    : Integer;
  CntHint    : Integer;
  CntFileErr : Integer;
begin
  CountBySeverity(Findings, CntErr, CntWarn, CntHint, CntFileErr);
  // Reihenfolge: Errors > Warnings > Hints > FileErrors > Clean
  if CntErr     > 0 then Exit(Integer(cecErrors));
  if CntWarn    > 0 then Exit(Integer(cecWarnings));
  if CntHint    > 0 then Exit(Integer(cecHints));
  if CntFileErr > 0 then Exit(Integer(cecReadErrors));
  Result := Integer(cecClean);
end;

function ApplyFailOnPolicy(Raw: Integer; const FailOn: string;
  ReadErrors: Integer): Integer;
// Schliesst Exit-Codes auf 0 zurueck wenn die User-Policy die Severity
// nicht eskalieren will. Werte (case-insensitive):
//   ''/'graded' - Default-Verhalten (Raw uebernehmen)
//   'none'      - immer 0
//   'hint'      - >= cecHints exit non-zero (= aktuelles Default)
//   'warning'   - nur >= cecWarnings exit non-zero
//   'error'     - nur >= cecErrors  exit non-zero
//
// ReadErrors > 0: mindestens eine Datei war nicht lesbar (fkFileReadError).
// Eine Herabstufung darf daraus nicht 0 machen - sonst meldet die Pipeline
// gruen fuer einen Scan, der Teile des Baums nie gesehen hat. Statt 0 kommt
// dann cecReadErrors (4).
// Warum das Flag ueberhaupt noetig ist: CalcExitCode kollabiert vier Zaehler
// auf EINEN Rang. Ab da ist "es gab Lesefehler" nur noch am Raw-Code
// erkennbar, wenn sonst gar nichts gefunden wurde - in jedem realen Repo
// gewinnt ein Hint, und der Lesefehler war unsichtbar (2026-08-08 gemessen).
// Ausnahme: 'none' heisst ausdruecklich "nie scheitern" und bleibt 0.
var
  L          : string;
  Suppressed : Integer;   // was ein herabgestufter Lauf zurueckgibt
begin
  L := LowerCase(Trim(FailOn));
  if (L = '') or (L = 'graded') then Exit(Raw);
  if L = 'none' then Exit(0);
  // Tool-Fehler bleibt immer nicht-null
  if Raw = Integer(cecToolError) then Exit(Raw);
  // Read-Errors muessen sichtbar bleiben (nicht-null) in allen Modi ausser 'none'
  if Raw = Integer(cecReadErrors) then Exit(Raw);

  if ReadErrors > 0 then Suppressed := Integer(cecReadErrors)
  else                   Suppressed := Integer(cecClean);

  if L = 'error' then
  begin
    if Raw = Integer(cecErrors) then Exit(Raw)
    else                              Exit(Suppressed);
  end;
  if L = 'warning' then
  begin
    if Raw >= Integer(cecWarnings) then Exit(Raw)
    else                                Exit(Suppressed);
  end;
  if L = 'hint' then
  begin
    if Raw >= Integer(cecHints) then Exit(Raw)
    else                             Exit(Suppressed);
  end;
  // Unbekannter Wert -> Default
  Result := Raw;
end;

function EffektiverUsesCheck(AIniUsesCheck: Boolean;
  const AProfil: string): Boolean;
// Vertrag siehe interface. 'strict' haengt hier bewusst am NAMEN und
// nicht an TRuleCatalog.GetProfile: strict ist als AllKinds definiert,
// eine Kind-Mengen-Pruefung koennte den opt-in-Charakter also gar
// nicht ausdruecken - genau deshalb existiert das UsesCheck-Gate in
// uStaticAnalyzer2 als EIGENER Schalter neben dem Profil.
begin
  Result := AIniUsesCheck or SameText(AProfil, 'strict');
end;

function AktiveRegelAnzahl(const AProfil: string): Integer;
// Vertrag siehe interface. GetProfile laedt den Katalog beim ersten Aufruf.
var
  Aktiv : TFindingKinds;
begin
  Aktiv := TRuleCatalog.GetProfile(
    TRepoSettings.EffectiveProfileName(AProfil));
  Result := 0;
  for var K := Low(TFindingKind) to High(TFindingKind) do
    if K in Aktiv then Inc(Result);
end;

function ProfilPruefung(const AProfil, AQuelle: string;
  out AMeldung: string): Integer;
// Vertrag siehe interface. Die Liste der bekannten Profile steht in der
// Meldung, weil der haeufigste Fall ein Tippfehler ist und die richtige
// Schreibweise dann eine Zeile tiefer steht. Die Zeile mit der Ablage von
// profiles.json zielt auf CI: ein eigenes Profil liegt unter %APPDATA%
// DES Kontos, das es angelegt hat - ein Build-Dienst mit eigenem Konto
// kennt es nicht, und genau dort laeuft die Pipeline. Die Zeile mit der
// Projektdatei steht nur mit gesetzter Projektwurzel da (Run setzt sie
// vorher): sie ist die Abhilfe fuer genau diesen Build-Dienst - ein
// Profil in der Projektdatei kennt jedes Konto.
var
  Projektzeile : string;
begin
  AMeldung := '';
  if IsKnownProfile(AProfil) then
    Exit(Integer(cecClean));
  Projektzeile := '';
  if TRuleCatalog.ProjectRoot <> '' then
    Projektzeile := 'Project profiles are read from: ' +
      TRuleCatalog.ProjectProfilesFileFor(TRuleCatalog.ProjectRoot) +
      sLineBreak;
  AMeldung :=
    Format('Error: unknown profile "%s" (from %s).', [AProfil, AQuelle]) +
    sLineBreak +
    'Known profiles: ' + string.Join(', ', KnownProfileNames) + sLineBreak +
    'Custom profiles are read from: ' + TRuleCatalog.UserProfilesFilePath +
    sLineBreak + Projektzeile +
    'The scan was not started (an unknown profile used to run all rules).';
  Result := Integer(cecToolError);
end;

end.
