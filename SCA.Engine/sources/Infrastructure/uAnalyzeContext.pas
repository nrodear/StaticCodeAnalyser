unit uAnalyzeContext;

// ============================================================================
//  Phase 3 / Konzept_D2 — Singleton-Entkopplung (Foundation D.2.1)
// ============================================================================
//
// Buendelt den PER-SCAN-State, der heute in 5 globalen Singletons liegt
// (gAstFileCache/gFileTextCache/gSymbolRefIndex/gDfmRepoIndex/gDetectorTimings),
// in EIN Objekt. Erster, verhaltensneutraler Schritt: TStaticAnalyzer2.ParseLeaks
// erzeugt einen TAnalyzeContext und laesst ihn die per-Scan-Instanzen BESITZEN.
// Die Globals bleiben vorerst als Backward-Compat-Aliase bestehen (die ~140
// Detektoren lesen sie noch direkt) - das eigentliche Threading des Context
// durch alle Detektor-Signaturen (D.2.3-5) + Multi-Instance-Sicherheit ist ein
// spaeterer, separater Schritt (siehe Konzept_D2_SingletonEntkopplung.md).
//
// Eigentums-Regeln (WICHTIG - exakt das heutige ParseLeaks-Verhalten):
//   * AstFileCache / SymbolRefIndex / DfmRepoIndex: per-Scan, vom Context
//     BESESSEN -> in Destroy freigegeben (Reihenfolge: Indizes vor dem
//     AST-Cache, den sie referenzieren koennten).
//   * FileTextCache: nur REFERENZIERT. Lebt ABSICHTLICH ueber das Scan-Ende
//     hinaus (Post-Scan-Suppression + Fingerprint/ContextHash nutzen ihn);
//     wird vom naechsten Scan-Start GECLEART (Instanz bleibt stabil, seit
//     2026-07-04 kein FreeAndNil+Re-Create mehr - kein Use-after-free-
//     Fenster) und erst in der unit-finalization freigegeben.
//     Der Context fasst ihn NICHT an.
//   * DetectorTimings: gehoert dem AUFRUFER (CLI --time-detectors). Nur
//     referenziert, NICHT freigegeben.

interface

uses
  System.SysUtils, System.Classes,      // System.Classes: TStringList (LeakyClasses-Klon, TD-1 2c)
  System.Generics.Collections, System.Generics.Defaults,
  uSCAConsts,        // TSuppressionMarker (UnusedSuppression-Collection, 2026-07-05)
  uAstFileCache, uFileTextCache, uSymbolReferenceIndex, uDfmRepoIndex,
  uTypeIndex, uInterfaceGuidIndex;

type
  // ==========================================================================
  //  TD-1 Thread-Safety (Inkrement 1, 2026-07-06) — Per-Scan-Skalar-Config
  // ==========================================================================
  // Snapshot der SKALAREN Scan-Konfiguration, die heute in Prozess-Globals in
  // uSCAConsts liegt (11 Schwellen + 3 Filter-Skalare + 2 Flags). Wird pro Scan
  // EINMAL aus den Globals gesnapshottet (ParseLeaks, direkt nach Context-
  // Create) und von den Scan-Pfaden aus IHREM Context gelesen - Voraussetzung
  // fuer parallele Scans, die sich nicht mehr denselben Prozess-Global teilen.
  // Byte-identisch, weil der Snapshot die Globals 1:1 kopiert solange (heute)
  // genau ein Scan zur Zeit laeuft. Die Globals BLEIBEN als Fallback fuer
  // AContext=nil (Tests/Single-File, s. Cfg*-Helfer unten).
  // Bewusst NUR Skalare: die Config-LISTEN (LeakyClasses/Excludes/... ) sind
  // AutoDiscover-mutiert und folgen in Inkrement 2.
  TEngineScalarConfig = record
    // --- 11 Detektor-Schwellen (Typen exakt wie die Globals in uSCAConsts) ---
    MaxBodyLines         : Integer;   // uLongMethod
    MaxStatements        : Integer;   // uLongMethod (sekundaere Schwelle)
    MaxNesting           : Integer;   // uDeepNesting
    MaxParams            : Integer;   // uLongParamList
    MaxCyclomatic        : Integer;   // uCyclomaticComplexity
    MaxLineLength        : Integer;   // uTooLongLine
    MaxCaseBranches      : Integer;   // uCaseStatementSize
    MaxLocalVars         : Integer;   // uUninitVar Hard-Cap
    MaxChildrenRecursive : Integer;   // uUninitVar Hard-Cap
    MinBlockLines        : Integer;   // uDuplicateBlock
    MaxFileBytes         : Integer;   // uStaticAnalyzer2 per-File-Size-Gate
    // --- 3 Filter-Skalare ---
    EnabledKinds         : TFindingKinds;      // Profile-Whitelist ([] = alle)
    MinSeverity          : TLeakSeverity;      // Severity-Schwelle
    MinConfidence        : TFindingConfidence; // Konfidenz-Schwelle (Read-Site
                                               // uConfidenceFilter = Inkrement 2)
    // --- 2 Flags ---
    AutoDiscover           : Boolean; // AutoDiscoverCustomClasses (Main-Loop-Gate)
    UIMaxDisplayedFindings : Integer; // UI-Grid-Cap (Read-Site UI = Inkrement 2)
    // --- Perf Stufe 2 (2026-07-25): Per-File-Parallelisierung ---
    ParallelScan           : Boolean; // DetectorParallelScan (opt-in, Default AUS)
    ParallelWorkers        : Integer; // DetectorParallelWorkers (0 = auto)
  end;

  // Perf (2026-07-05): P1-strip-cache - EIN Cache-Eintrag fuer den Output
  // von TDetectorUtils.StripStringsAndComments (gestrippter Ganztext +
  // Char->Quellzeile-Map), pro FillCh-Variante (aktuell genau 2: '~' / ' ').
  TStripCacheEntry = record
    FillCh  : Char;
    Code    : string;
    LineFor : TArray<Integer>;
  end;

  TAnalyzeContext = class
  private
    // Perf (2026-07-05): P1-strip-cache - per-Scan-Cache fuer gestrippte
    // Ganztexte. Der Main-Loop verarbeitet Datei fuer Datei und
    // RunAllDetectors laesst alle Detektoren nacheinander ueber DIESELBE
    // Datei laufen - deshalb wird bewusst NUR die AKTUELLE Datei gehalten
    // (Key-Vergleich, bei Datei-Wechsel ersetzen). So kollabieren ~16
    // Ganztext-Strips pro Datei auf 1 pro FillCh-Variante, ohne dass bei
    // 12k Dateien gestrippte Texte (~= Dateigroesse) akkumulieren.
    // Lifecycle: Eintraege sind managed Types -> sterben mit dem Context.
    FStripFile    : string;                    // Datei der Cache-Eintraege
    FStripEntries : TArray<TStripCacheEntry>;  // praktisch max. 2 Slots
    // Perf P7 (Konzept_Performance25, 2026-07-19): eigener Ein-Datei-Slot
    // fuer die Keep-Strings-Strip-Semantik (Strings verbatim, Kommentare
    // ersatzlos entfernt) - bewusst NICHT im FillCh-Entry-Array, weil es
    // eine ANDERE Funktion ist, kein anderes Fuellzeichen.
    FKeepStripFile : string;
    FKeepStripCode : string;
    FKeepStripMap  : TArray<Integer>;
    // Perf Charge P4 (2026-10-25): Ein-Datei-Slot fuer den Ganztext
    // (Lines.Text) - der Token-Vorfilter in RunAllDetectors und SCA202
    // bauten ihn je Datei getrennt neu. Gleiches Muster wie oben.
    FFullTextFile : string;
    FFullText     : string;
    // Perf Charge P4: Ein-Datei-Slot fuer das Ergebnis von
    // TDetectorUtils.CollectFpcBindingTypeNames (sortierte, eindeutige
    // Typnamen; leer ist ein gueltiges Ergebnis - der Treffer haengt nur
    // am Dateinamen). Bis zu vier Strukturregeln fragen je Datei.
    FFpcBindingFile  : string;
    FFpcBindingNames : TArray<string>;
    // Perf Charge Q3 (2026-10-25): Formdateien, die TDfmAnalysisRunner
    // in DIESEM Scan schon analysiert hat (Schluessel UpperCase = dieselbe
    // ASCII-Faltung wie SameText). Lazy angelegt, vom Context besessen.
    FDfmFormsSeen : TDictionary<string, Boolean>;
    // Perf Q2 (2026-10-25): Ein-Wert-Slot fuer [Detectors]
    // CognitiveLimit (SCA176). Der Detektor las den Wert bis dahin je
    // DATEI ueber TRepoSettings.QuickReadStr - und das legt jedes Mal
    // ein TMemIniFile an, laedt und zerlegt die ganze analyser.ini
    // (Profiler Q3: ~1,1 s CPU auf jvcl, schon in v0.9.18). Je Kontext
    // genuegt ein Lesen: der Kontext lebt einen Scan lang, und jeder
    // Parallel-Worker hat seinen eigenen (liest dann eben je Worker
    // einmal) - ohne Lock thread-sicher wie die Ein-Datei-Slots oben.
    FCognitiveLimitSet : Boolean;
    FCognitiveLimit    : Integer;
  public
    // TD-1 (2026-07-06): Per-Scan-Snapshot der skalaren Scan-Config (s.
    // TEngineScalarConfig). Value-Record - lebt/stirbt mit dem Context.
    // Wird von ParseLeaks DIREKT nach Create via SnapshotConfigFromGlobals aus
    // den uSCAConsts-Globals gefuellt; davor (und bei AContext=nil) lesen die
    // Cfg*-Helfer weiter das Prozess-Global.
    Config          : TEngineScalarConfig;
    // Engste gemeinsame Wurzel der gescannten Dateiliste (bevorzugt der
    // Index-Liste, die beim Einzeldatei-Scan mit ProjectRoot das ganze
    // Projekt ueberspannt). Anker fuer das tplFixtureDir-Gate der
    // Detektoren: nur Segmente UNTERHALB dieser Wurzel zaehlen als
    // Testverzeichnis. '' = kein Anker ableitbar (Cross-Drive,
    // Direktaufrufe ohne Kontext) - die Gates fallen dann auf das
    // dokumentierte unverankerte Alt-Verhalten zurueck.
    // noinspection PublicField
    // Oeffentliches Feld wie alle Scan-Bestandteile dieser Klasse
    // (Config, AstFileCache, ...) - der Kontext ist ein bewusst
    // feld-basierter per-Scan-Container, keine gekapselte Klasse.
    ScanRootDir     : string;
    // --- vom Context besessen (Destroy gibt frei) ---
    AstFileCache    : TAstFileCache;
    SymbolRefIndex  : TSymbolReferenceIndex;
    DfmRepoIndex    : TDfmRepoIndex;
    // Track C (Konzept_StrukturellePhase): Cross-Unit-Typ-Index (Typ-Kind +
    // Klassen-Elternkette). Additiv/inert - noch von keinem Detektor gelesen
    // (nil-Fallback via CtxTypeIndex). Wie SymbolRefIndex vom Context BESESSEN
    // -> in Destroy freigegeben (Indizes vor dem AstFileCache, den sie nutzen).
    TypeIndex       : TTypeIndex;
    // SCA198: GUID -> alle Interfaces, die sie tragen. Ohne diesen Index
    // kann kein Detektor "einmalig im Projekt" beantworten, denn er sieht
    // immer nur seine eine Datei. Wie die anderen Indizes vom Context
    // BESESSEN und vor dem AstFileCache freigegeben.
    InterfaceGuidIndex : TInterfaceGuidIndex;
    // TD-1 Inkrement 2c (2026-07-06): per-Scan-Kopie der scan-zeit-MUTIERTEN
    // Config-Liste LeakyClasses (uSCAConsts-Global). AutoDiscovery haengt die
    // waehrend des Scans entdeckten Klassen an DIESE Instanz statt an den
    // Prozess-Global -> parallele Scans teilen sich die Liste nicht mehr.
    // Die List-Settings MUESSEN 1:1 die des Globals sein (CaseSensitive=False/
    // Sorted/dupIgnore), sonst weichen IndexOf/Membership ab = Byte-Drift.
    // BESESSEN (Create/Destroy); gefuellt in ParseLeaks direkt nach
    // SnapshotConfigFromGlobals aus dem Global-Baseline. Die Scan-Leser
    // (uLeakDetector2/uFieldLeak/uMissingFinally ueber IsLeakyType) lesen via
    // CtxLeakyClasses mit Global-Fallback bei AContext=nil (Tests/Single-File).
    LeakyClasses    : TStringList;
    // UnusedSuppression (Audit_CodeReview #2, 2026-07-05): per-Scan-Collection
    // der '// noinspection'-Marker, eingesammelt im ParseLeaks-Main-Loop
    // solange der Dateitext noch heiss im FileTextCache liegt. Key = Marker-
    // HOST-Pfad (fuer .dfm-Findings die zugehoerige .pas), case-insensitiv
    // (Windows-Pfade). Dateien ohne Marker landen NICHT im Dictionary.
    // BESESSEN (Create/Destroy); ParseLeaks uebernimmt das Dictionary am
    // Scan-Ende per Ownership-Transfer (Feld -> nil) fuer die Post-Scan-
    // Suppression-Phase - Destroy ist dann nil-sicher.
    SuppressionMarkers : TObjectDictionary<string, TList<TSuppressionMarker>>;
    // --- nur referenziert (Destroy fasst sie NICHT an) ---
    FileTextCache   : TFileTextCache;
    DetectorTimings : TDictionary<string, TPair<Int64, Integer>>;

    // Perf (2026-07-05): P1-strip-cache - Lookup/Store fuer
    // TDetectorUtils.StripStringsAndCommentsCached. TryGet liefert nur bei
    // exaktem Key-Match (FileName UND FillCh) True; Put verwirft bei
    // Datei-Wechsel alle alten Eintraege (Speicher-Deckel, s.o.).
    function  TryGetStrippedText(const FileName: string; FillCh: Char;
      out Code: string; out LineFor: TArray<Integer>): Boolean;
    procedure PutStrippedText(const FileName: string; FillCh: Char;
      const Code: string; const LineFor: TArray<Integer>);

    // Perf P7 (2026-07-19): Lookup/Store fuer
    // TDetectorUtils.StripFileCommentsKeepStringsCached (Strings verbatim,
    // Kommentare ersatzlos weg). Ein-Datei-Slot wie der FillCh-Cache;
    // FileName='' wird nie gecacht (In-Memory-Pfade).
    function  TryGetKeepStringsText(const FileName: string;
      out Code: string; out LineFor: TArray<Integer>): Boolean;
    procedure PutKeepStringsText(const FileName: string;
      const Code: string; const LineFor: TArray<Integer>);

    // Perf Charge P4 (2026-10-25): Lookup/Store fuer
    // TDetectorUtils.LinesTextCached (Ganztext = Lines.Text). Ein-Datei-
    // Slot; FileName='' wird nie gecacht (In-Memory-Pfade).
    function  TryGetFullText(const FileName: string; out Text: string): Boolean;
    procedure PutFullText(const FileName, Text: string);

    // Perf Charge P4: Lookup/Store fuer
    // TDetectorUtils.CollectFpcBindingTypeNames. Ein-Datei-Slot;
    // FileName='' wird nie gecacht.
    function  TryGetFpcBindingNames(const FileName: string;
      out Names: TArray<string>): Boolean;
    procedure PutFpcBindingNames(const FileName: string;
      const Names: TArray<string>);

    // Perf Charge Q3 (2026-10-25): True beim ERSTEN Aufruf je Formdatei
    // (SameText-gleich) in diesem Context, danach False; merkt die Datei
    // dabei vor. TDfmAnalysisRunner begrenzt damit die Aggregat-Suche
    // des SCA057-Hints auf die eigenen Befunde - nur beim Erstbesuch kann
    // kein frueherer fkDfmDbInUiForm-Befund derselben Formdatei in der
    // Ergebnisliste stehen.
    function FirstDfmFormVisit(const DfmFileName: string): Boolean;

    // Perf Q2: Lookup/Store fuer [Detectors] CognitiveLimit (SCA176).
    // TryGet liefert False, bis Put einmal lief.
    function  TryGetCognitiveLimit(out ALimit: Integer): Boolean;
    procedure PutCognitiveLimit(ALimit: Integer);

    // TD-1 (2026-07-06): Kopiert die skalare Scan-Config 1:1 aus den uSCAConsts-
    // Prozess-Globals in Config. Aufruf in ParseLeaks DIREKT nach Create - zu
    // dem Zeitpunkt halten die Globals bereits die fuer diesen Scan gueltige
    // Config (ApplyConfig/SetupForRun lief davor), damit Config == Globals =
    // beweisbar byte-identisches Verhalten.
    procedure SnapshotConfigFromGlobals;

    // E4 (Nico-Entscheid 2026-11-14, A' + M2): baut DfmRepoIndex,
    // SymbolRefIndex und TypeIndex - soweit zugewiesen - in EINEM Durchgang
    // ueber AIndexFiles: jede Datei wird einmal geparst (AstFileCache.
    // Acquire), alle drei Builder bekommen denselben Baum, danach wird er
    // freigegeben (Evict) - ausser er gehoert zu einer Datei aus
    // AAnalysisFiles (nil oder dieselbe Liste = alle) und passt noch ins
    // Budget. Bis dahin liefen drei Builds nacheinander (SymbolRef sogar
    // zweimal) und ALLE Baeume blieben bis zum Hauptlauf im Cache: im
    // Realworld-Korpus 1,18 GB von 1,49 GB Win32-Spitze (E4-Messung).
    // ARetainBudget: Bytes geschaetzter AST-Groesse (EstimatedAstBytes), die
    // fuer die ERSTEN Analyse-Dateien behalten werden - der Hauptlauf geht in
    // derselben Reihenfolge und trifft sie zuerst; die uebrigen parst er neu.
    // -1 = unbegrenzt (alle Analyse-Dateien behalten, die heutige Wirkung).
    // Groessentor (M2): Dateien ueber Config.MaxFileBytes werden nicht
    // geparst - der Hauptlauf ueberspringt sie ohnehin; vorher konnte eine
    // einzige Riesendatei hier den Lauf abbrechen (E3).
    // Fehler: wirft ein BUILDER fuer eine Datei (nicht fatal), faellt DIESER
    // Index weg (nil) und die anderen laufen weiter - dieselbe Wirkung wie
    // der Fang um jedes einzelne Build in ParseLeaks. Ein nicht-fataler Wurf
    // AUSSERHALB der Builder (Acquire, Evict, Pfad-Normalisierung) bricht den
    // Durchgang ab; BuildPreIndexesSinglePass verwirft dann alle drei Indizes
    // - frueher haette derselbe Wurf jeden der drei Builds getroffen.
    // Praktisch kommt das nur ueber Testhaken vor. Stapel/Speicher
    // erschoepft geht durch (E3). Ohne Index-Liste oder AstFileCache wird
    // nichts geparst, BeginBuild/EndBuild laufen trotzdem (TypeIndex mit
    // RTL-Vorbelegung, SymbolRef abgeschlossen).
    // Budget-Grenzen (Review m9): geschaetzt wird aus der Groesse der Unit
    // allein - Include-Dateien ({$I}, die der Parser mitliest) und die
    // FindAll-Listen, die die Builder an die behaltenen Baeume haengen,
    // zaehlen nicht mit; real liegen die behaltenen Baeume also etwas ueber
    // dem Budget. Bei verschiedener Index- und Analyse-Liste gilt die
    // INDEX-Reihenfolge: trifft der Hauptlauf die behaltenen Dateien spaet,
    // liegen sie entsprechend lange.
    procedure BuildCrossUnitIndexes(AIndexFiles, AAnalysisFiles: TStringList;
      ARetainBudget: Int64);

    constructor Create;
    destructor Destroy; override;
  end;

var
  // E4-Testhaken - NUR fuer Tests, kein INI-Schluessel: True = Vorindex wie
  // bis 2026-11-14 (getrennte Builds je Index ueber den AST-Cache, alle
  // Baeume bleiben bis zum Hauptlauf). Haelt den alten Weg als Vergleich fuer
  // den Inhaltsgleichheits-Test lauffaehig; ob er spaeter entfaellt,
  // entscheidet Nico.
  GPreIndexLegacy : Boolean = False;
  // E4-Testhaken - NUR fuer Tests: ueberschreibt DefaultAstRetainBudget.
  // -2 = Standard je Bitbreite, -1 = unbegrenzt, >= 0 = Bytes. Damit laesst
  // sich der 32-Bit-Weg (Hauptlauf parst neu) auf jeder Plattform und mit
  // kleinen Fixtures pruefen.
  GAstRetainBudgetOverride : Int64 = -2;

const
  // E4b (Nico-Entscheid 2026-11-14): 256 MB geschaetzte AST-Groesse unter
  // 32 Bit - bei 4,2 Byte je Byte Quelltext rund 60 MB Quelltext, also
  // jeder uebliche Projekt- und Gruppen-Scan wie bisher (das eigene Repo:
  // 19,6 MB Quelltext ~ 82 MB AST); nur groessere parsen den Rest im
  // Hauptlauf neu (rund +6 % Laufzeit, nur dort). Zum Vergleich die
  // E4-Messung: 1,18 GB AST beim Realworld-Korpus, groesster freier
  // Adressblock danach 220 MB.
  AST_RETAIN_BUDGET_32 = Int64(256) * 1024 * 1024;

// E4b: das Budget, das ParseLeaks dem Vorindex mitgibt - unter 32 Bit
// AST_RETAIN_BUDGET_32, unter 64 Bit unbegrenzt (-1: alle Analyse-Baeume
// bleiben, wie bis dahin). Testhaken: GAstRetainBudgetOverride.
function DefaultAstRetainBudget: Int64;

// E4: geschaetzte AST-Groesse einer Quelldatei in Byte - der in der
// E4-Messung gefundene Faktor je Byte Quelltext (Win32 4,2; Win64 6,9;
// unabhaengig von der Dateigroesse). Grundlage des Budgets in
// BuildCrossUnitIndexes; oeffentlich, damit Tests das Budget treffen.
function EstimatedAstBytes(AFileSize: Int64): Int64;

// Helfer fuer die Detektor-Migration (D.2.3): liefert den per-Scan-FileText-
// Cache aus dem Context, oder nil wenn kein Context da ist (Tests/Single-File
// -> AcquireLines faellt dann auf das Prozess-Global zurueck). So bleibt der
// Detektor-Body ein Einzeiler: AcquireLines(FileName, Owned, CtxFileTextCache(AContext)).
function CtxFileTextCache(AContext: TAnalyzeContext): TFileTextCache;
// Analog fuer die Direkt-Global-Leser (D.2.3 Schritt 2): nil-sicherer Zugriff auf
// die per-Scan-Indizes. nil -> Detektor verhaelt sich wie Single-File-Modus
// (kein Cross-Unit-Index), exakt wie heute wenn das Global nil ist.
function CtxSymbolRefIndex(AContext: TAnalyzeContext): TSymbolReferenceIndex;
function CtxDfmRepoIndex(AContext: TAnalyzeContext): TDfmRepoIndex;
function CtxAstFileCache(AContext: TAnalyzeContext): TAstFileCache;
// Track C: Cross-Unit-Typ-Index. nil -> Detektor faellt auf Single-Unit-
// Verhalten zurueck (kein Cross-Unit-Typ-Wissen), exakt wie heute.
function CtxTypeIndex(AContext: TAnalyzeContext): TTypeIndex;
// SCA198: nil -> der Detektor vergleicht nur innerhalb der eigenen Datei.
// Eine Aussage ueber das Projekt waere ohne Projekt nicht gedeckt.
function CtxInterfaceGuidIndex(AContext: TAnalyzeContext): TInterfaceGuidIndex;

// TD-1 Inkrement 2c (2026-07-06): LeakyClasses-Leser mit Context-oder-Global-
// Fallback. ABWEICHEND von den Ctx*-Index-Helfern oben faellt dieser NICHT auf
// nil zurueck, sondern auf den uSCAConsts-Global: die scan-freien Aufrufer
// (Tests/Single-File, AContext=nil) erwarten die global konfigurierte Liste,
// exakt wie IsLeakyType sie bisher direkt gelesen hat. Innerhalb eines Scans
// liefert er Ctx.LeakyClasses (Baseline + AutoDiscovery-Adds) -> byte-identisch.
function CtxLeakyClasses(AContext: TAnalyzeContext): TStringList;

// Anker fuer die tplFixtureDir-Gates (Review 2026-08-06 Punkt 17):
// ScanRootDir des laufenden Scans, '' ohne Kontext (Tests/Direktaufrufe)
// bzw. wenn keine belastbare Wurzel ableitbar war - die Gates behalten
// dann das dokumentierte unverankerte Alt-Verhalten. Bewusst KEIN
// Global-Fallback: es gibt kein Prozess-Global fuer die Scanwurzel,
// und eines einzufuehren hiesse, den Global-Abbau (TD-1) umzukehren.
function CtxScanRoot(AContext: TAnalyzeContext): string;

// TD-1 (2026-07-06): Skalar-Config-Leser mit Context-oder-Global-Fallback.
// Jede Funktion liefert den Context-Wert wenn AContext<>nil, sonst das
// uSCAConsts-Prozess-Global. Da SnapshotConfigFromGlobals Config==Globals
// setzt (single-scan) liefern beide Pfade denselben Wert -> byte-identisch.
// AContext=nil (Tests/Single-File) faellt exakt auf das heutige Global-
// Verhalten zurueck. Explizit pro Wert statt generisch = am sichersten.
function CfgMaxBodyLines(AContext: TAnalyzeContext): Integer;
function CfgMaxStatements(AContext: TAnalyzeContext): Integer;
function CfgMaxNesting(AContext: TAnalyzeContext): Integer;
function CfgMaxParams(AContext: TAnalyzeContext): Integer;
function CfgMaxCyclomatic(AContext: TAnalyzeContext): Integer;
function CfgMaxLineLength(AContext: TAnalyzeContext): Integer;
function CfgMaxCaseBranches(AContext: TAnalyzeContext): Integer;
function CfgMaxLocalVars(AContext: TAnalyzeContext): Integer;
function CfgMaxChildrenRecursive(AContext: TAnalyzeContext): Integer;
function CfgMinBlockLines(AContext: TAnalyzeContext): Integer;
function CfgMaxFileBytes(AContext: TAnalyzeContext): Integer;
function CfgEnabledKinds(AContext: TAnalyzeContext): TFindingKinds;
function CfgMinSeverity(AContext: TAnalyzeContext): TLeakSeverity;
function CfgMinConfidence(AContext: TAnalyzeContext): TFindingConfidence;
function CfgAutoDiscover(AContext: TAnalyzeContext): Boolean;
function CfgUIMaxDisplayedFindings(AContext: TAnalyzeContext): Integer;

implementation

uses
  System.IOUtils,   // TFile.GetSize - Groessentor E4/M2 im Vorindex
  uAstNode,         // TAstNode (BuildCrossUnitIndexes)
  uStaticFiles,     // IsUnitLikeFile - das Datei-Tor des DfmRepoIndex
  uCrashDiag;       // IsFatalScanException (E3)

function DefaultAstRetainBudget: Int64;
begin
  if GAstRetainBudgetOverride >= -1 then
    Exit(GAstRetainBudgetOverride);
  {$IFDEF CPU32BITS}
  Result := AST_RETAIN_BUDGET_32;
  {$ELSE}
  Result := -1;
  {$ENDIF}
end;

function EstimatedAstBytes(AFileSize: Int64): Int64;
begin
  if AFileSize <= 0 then Exit(0);
  {$IFDEF CPU32BITS}
  Result := AFileSize * 42 div 10;
  {$ELSE}
  Result := AFileSize * 69 div 10;
  {$ENDIF}
end;

function CtxFileTextCache(AContext: TAnalyzeContext): TFileTextCache;
begin
  if AContext <> nil then
    Result := AContext.FileTextCache
  else
    Result := nil;
end;

function CtxSymbolRefIndex(AContext: TAnalyzeContext): TSymbolReferenceIndex;
begin
  if AContext <> nil then
    Result := AContext.SymbolRefIndex
  else
    Result := nil;
end;

function CtxDfmRepoIndex(AContext: TAnalyzeContext): TDfmRepoIndex;
begin
  if AContext <> nil then
    Result := AContext.DfmRepoIndex
  else
    Result := nil;
end;

function CtxAstFileCache(AContext: TAnalyzeContext): TAstFileCache;
begin
  if AContext <> nil then
    Result := AContext.AstFileCache
  else
    Result := nil;
end;

function CtxTypeIndex(AContext: TAnalyzeContext): TTypeIndex;
begin
  if AContext <> nil then
    Result := AContext.TypeIndex
  else
    Result := nil;
end;

function CtxInterfaceGuidIndex(AContext: TAnalyzeContext): TInterfaceGuidIndex;
begin
  if AContext <> nil then
    Result := AContext.InterfaceGuidIndex
  else
    Result := nil;
end;

function CtxLeakyClasses(AContext: TAnalyzeContext): TStringList;
begin
  // Global-Fallback (nicht nil), damit AContext=nil das bisherige Verhalten von
  // IsLeakyType erhaelt (liest direkt uSCAConsts.LeakyClasses). uSCAConsts ist
  // im interface-uses -> der Global ist hier sichtbar.
  if (AContext <> nil) and (AContext.LeakyClasses <> nil) then
    Result := AContext.LeakyClasses
  else
    Result := uSCAConsts.LeakyClasses;
end;

function CtxScanRoot(AContext: TAnalyzeContext): string;
begin
  if Assigned(AContext) then
    Result := AContext.ScanRootDir
  else
    Result := '';
end;

// --- TD-1 Skalar-Config-Leser (Context-oder-Global-Fallback) ---------------

function CfgMaxBodyLines(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MaxBodyLines
                     else Result := uSCAConsts.DetectorMaxBodyLines;
end;

function CfgMaxStatements(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MaxStatements
                     else Result := uSCAConsts.DetectorMaxStatements;
end;

function CfgMaxNesting(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MaxNesting
                     else Result := uSCAConsts.DetectorMaxNesting;
end;

function CfgMaxParams(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MaxParams
                     else Result := uSCAConsts.DetectorMaxParams;
end;

function CfgMaxCyclomatic(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MaxCyclomatic
                     else Result := uSCAConsts.DetectorMaxCyclomatic;
end;

function CfgMaxLineLength(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MaxLineLength
                     else Result := uSCAConsts.DetectorMaxLineLength;
end;

function CfgMaxCaseBranches(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MaxCaseBranches
                     else Result := uSCAConsts.DetectorMaxCaseBranches;
end;

function CfgMaxLocalVars(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MaxLocalVars
                     else Result := uSCAConsts.DetectorMaxLocalVars;
end;

function CfgMaxChildrenRecursive(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MaxChildrenRecursive
                     else Result := uSCAConsts.DetectorMaxChildrenRecursive;
end;

function CfgMinBlockLines(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MinBlockLines
                     else Result := uSCAConsts.DetectorMinBlockLines;
end;

function CfgMaxFileBytes(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.MaxFileBytes
                     else Result := uSCAConsts.DetectorMaxFileBytes;
end;

function CfgEnabledKinds(AContext: TAnalyzeContext): TFindingKinds;
begin
  if AContext <> nil then Result := AContext.Config.EnabledKinds
                     else Result := uSCAConsts.DetectorEnabledKinds;
end;

function CfgMinSeverity(AContext: TAnalyzeContext): TLeakSeverity;
begin
  if AContext <> nil then Result := AContext.Config.MinSeverity
                     else Result := uSCAConsts.DetectorMinSeverity;
end;

function CfgMinConfidence(AContext: TAnalyzeContext): TFindingConfidence;
begin
  if AContext <> nil then Result := AContext.Config.MinConfidence
                     else Result := uSCAConsts.FindingMinConfidence;
end;

function CfgAutoDiscover(AContext: TAnalyzeContext): Boolean;
begin
  if AContext <> nil then Result := AContext.Config.AutoDiscover
                     else Result := uSCAConsts.AutoDiscoverCustomClasses;
end;

function CfgUIMaxDisplayedFindings(AContext: TAnalyzeContext): Integer;
begin
  if AContext <> nil then Result := AContext.Config.UIMaxDisplayedFindings
                     else Result := uSCAConsts.UIMaxDisplayedFindings;
end;

function TAnalyzeContext.TryGetStrippedText(const FileName: string;
  FillCh: Char; out Code: string; out LineFor: TArray<Integer>): Boolean;
var
  i : Integer;
begin
  Result := False;
  // Anderer Dateiname -> Miss (der Aufrufer rechnet und ruft Put, das die
  // alten Eintraege ersetzt). Exakter String-Vergleich reicht: innerhalb
  // eines Scans bekommt jeder Detektor denselben FileName-String.
  if FStripFile <> FileName then Exit;
  for i := 0 to High(FStripEntries) do
    if FStripEntries[i].FillCh = FillCh then
    begin
      Code    := FStripEntries[i].Code;
      LineFor := FStripEntries[i].LineFor;
      Exit(True);
    end;
end;

procedure TAnalyzeContext.PutStrippedText(const FileName: string;
  FillCh: Char; const Code: string; const LineFor: TArray<Integer>);
var
  i, n : Integer;
begin
  if FStripFile <> FileName then
  begin
    // Datei-Wechsel: NUR die aktuelle Datei halten (siehe Klassen-Kommentar).
    FStripEntries := nil;
    FStripFile    := FileName;
  end;
  // Vorhandenen FillCh-Slot ueberschreiben (defensiv - Aufrufer fragt vor
  // dem Put via TryGet, praktisch kommt der Fall also nicht vor).
  for i := 0 to High(FStripEntries) do
    if FStripEntries[i].FillCh = FillCh then
    begin
      FStripEntries[i].Code    := Code;
      FStripEntries[i].LineFor := LineFor;
      Exit;
    end;
  n := Length(FStripEntries);
  SetLength(FStripEntries, n + 1);
  FStripEntries[n].FillCh  := FillCh;
  FStripEntries[n].Code    := Code;
  FStripEntries[n].LineFor := LineFor;
end;

function TAnalyzeContext.TryGetKeepStringsText(const FileName: string;
  out Code: string; out LineFor: TArray<Integer>): Boolean;
// Perf P7 (2026-07-19): siehe Interface-Kommentar. Exakter Key-Match auf den
// FileName (wie der FillCh-Cache: innerhalb eines Scans bekommt jeder
// Detektor denselben FileName-String); FileName='' cached nie.
begin
  Result := False;
  if (FileName = '') or (FKeepStripFile <> FileName) then Exit;
  Code    := FKeepStripCode;
  LineFor := FKeepStripMap;
  Result  := True;
end;

procedure TAnalyzeContext.PutKeepStringsText(const FileName: string;
  const Code: string; const LineFor: TArray<Integer>);
begin
  if FileName = '' then Exit;
  FKeepStripFile := FileName;
  FKeepStripCode := Code;
  FKeepStripMap  := LineFor;
end;

function TAnalyzeContext.TryGetFullText(const FileName: string;
  out Text: string): Boolean;
// Perf Charge P4: exakter Key-Match wie die Strip-Slots (innerhalb eines
// Scans bekommt jeder Detektor denselben FileName-String und der
// FileTextCache ist ein Snapshot); FileName='' cached nie.
begin
  Result := False;
  if (FileName = '') or (FFullTextFile <> FileName) then Exit;
  Text   := FFullText;
  Result := True;
end;

procedure TAnalyzeContext.PutFullText(const FileName, Text: string);
begin
  if FileName = '' then Exit;
  FFullTextFile := FileName;
  FFullText     := Text;
end;

function TAnalyzeContext.TryGetFpcBindingNames(const FileName: string;
  out Names: TArray<string>): Boolean;
begin
  Result := False;
  if (FileName = '') or (FFpcBindingFile <> FileName) then Exit;
  Names  := FFpcBindingNames;
  Result := True;
end;

procedure TAnalyzeContext.PutFpcBindingNames(const FileName: string;
  const Names: TArray<string>);
begin
  if FileName = '' then Exit;
  FFpcBindingFile  := FileName;
  FFpcBindingNames := Names;
end;

function TAnalyzeContext.FirstDfmFormVisit(const DfmFileName: string): Boolean;
var
  Key : string;
begin
  // UpperCase faltet wie SameText/CompareText nur ASCII - zwei Namen, die
  // SameText gleich nennt, bekommen hier denselben Schluessel.
  Key := UpperCase(DfmFileName);
  if not Assigned(FDfmFormsSeen) then
  begin
    FDfmFormsSeen := TDictionary<string, Boolean>.Create;
  end;
  Result := not FDfmFormsSeen.ContainsKey(Key);
  if Result then
  begin
    FDfmFormsSeen.Add(Key, True);
  end;
end;

function TAnalyzeContext.TryGetCognitiveLimit(out ALimit: Integer): Boolean;
begin
  ALimit := FCognitiveLimit;
  Result := FCognitiveLimitSet;
end;

procedure TAnalyzeContext.PutCognitiveLimit(ALimit: Integer);
begin
  FCognitiveLimit    := ALimit;
  FCognitiveLimitSet := True;
end;

procedure TAnalyzeContext.SnapshotConfigFromGlobals;
// TD-1 (2026-07-06): 1:1-Kopie ALLER 16 Skalar-Config-Globals aus uSCAConsts.
// Reihenfolge/Feldnamen spiegeln TEngineScalarConfig. Aufruf-Zeitpunkt (direkt
// nach Create in ParseLeaks) garantiert Config == Globals -> byte-identisch.
begin
  Config.MaxBodyLines          := uSCAConsts.DetectorMaxBodyLines;
  Config.MaxStatements         := uSCAConsts.DetectorMaxStatements;
  Config.MaxNesting            := uSCAConsts.DetectorMaxNesting;
  Config.MaxParams             := uSCAConsts.DetectorMaxParams;
  Config.MaxCyclomatic         := uSCAConsts.DetectorMaxCyclomatic;
  Config.MaxLineLength         := uSCAConsts.DetectorMaxLineLength;
  Config.MaxCaseBranches       := uSCAConsts.DetectorMaxCaseBranches;
  Config.MaxLocalVars          := uSCAConsts.DetectorMaxLocalVars;
  Config.MaxChildrenRecursive  := uSCAConsts.DetectorMaxChildrenRecursive;
  Config.MinBlockLines         := uSCAConsts.DetectorMinBlockLines;
  Config.MaxFileBytes          := uSCAConsts.DetectorMaxFileBytes;
  Config.EnabledKinds          := uSCAConsts.DetectorEnabledKinds;
  Config.MinSeverity           := uSCAConsts.DetectorMinSeverity;
  Config.MinConfidence         := uSCAConsts.FindingMinConfidence;
  Config.AutoDiscover          := uSCAConsts.AutoDiscoverCustomClasses;
  Config.UIMaxDisplayedFindings := uSCAConsts.UIMaxDisplayedFindings;
  // Perf Stufe 2 (2026-07-25): Parallel-Flags in den per-Scan-Snapshot.
  Config.ParallelScan          := uSCAConsts.DetectorParallelScan;
  Config.ParallelWorkers       := uSCAConsts.DetectorParallelWorkers;
end;

// ---- E4: Bausteine des Vorindex-Durchgangs (BuildCrossUnitIndexes) -------
// Bewusst Unit-Typen statt Methoden von TAnalyzeContext: jeder traegt genau
// eine Entscheidung des Durchgangs (Selbstscan 2026-11-14: am Stueck lag die
// Methode bei kognitiver Komplexitaet 57 und schob die Klasse ueber 500
// Zeilen).

type
  // Was der Durchgang ueber eine Datei wissen muss, bevor er sie parst. Die
  // Datei-Tore wie in den Einzel-Builds: DfmRepoIndex nimmt nur nicht-leere
  // IsUnitLikeFile-Namen (Build), SymbolRefIndex und TypeIndex nur
  // existierende Dateien (ScanUnitFor*).
  TPreIndexFile = record
    UnitLike  : Boolean;
    Exists    : Boolean;
    SizeKnown : Boolean;
    FileSize  : Int64;
    Wanted    : Boolean;   // False: kein Builder will sie, oder zu gross (M2)
  end;

  // Die drei Builder. Wirft einer fuer eine Datei (nicht fatal), faellt er
  // fuer den Rest des Durchgangs aus (xxxOk = False). Freigegeben wird sein
  // Index erst NACH dem Durchgang (BuildCrossUnitIndexes) - bis dahin haelt
  // ihn das Kontext-Feld, und ein fataler Wurf dazwischen gibt ihn ueber
  // BuildPreIndexesSinglePass frei.
  TPreIndexBuilders = record
    Dfm   : TDfmRepoIndex;
    Sym   : TSymbolReferenceIndex;
    Typ   : TTypeIndex;
    DfmOk : Boolean;
    SymOk : Boolean;
    TypOk : Boolean;
    procedure Start(ADfm: TDfmRepoIndex; ASym: TSymbolReferenceIndex;
      ATyp: TTypeIndex);
    // Reihenfolge der Builder-Aufrufe je Index = Dateilisten-Reihenfolge.
    procedure Feed(const AFileName: string; ARoot: TAstNode;
      const AFile: TPreIndexFile);
    procedure Finish;
  private
    procedure FeedDfm(const AFileName: string; ARoot: TAstNode);
    procedure FeedSym(const AFileName: string; ARoot: TAstNode);
    procedure FeedTyp(ARoot: TAstNode);
  end;

  // Welche Baeume fuer den Hauptlauf bleiben (E4 A'): nur die von Analyse-
  // Dateien, und unter einem Budget nur die ERSTEN, die hineinpassen - der
  // Hauptlauf geht in derselben Reihenfolge, trifft sie zuerst und gibt sie
  // gleich frei. Nach der ersten Datei, die nicht passt, keine mehr (Praefix).
  TAstRetainPolicy = record
    Analysis : TDictionary<string, Boolean>;   // nil = jede Index-Datei
    Limit    : Int64;                          // < 0 = ohne Budget
    Retained : Int64;
    Open     : Boolean;
    procedure Start(AIndexFiles, AAnalysisFiles: TStringList; ALimit: Int64);
    function Keep(const AFileName: string; const AFile: TPreIndexFile): Boolean;
    procedure Done;
  end;

function ProbePreIndexFile(const AFileName: string;
  AMaxBytes: Int64): TPreIndexFile;
begin
  Result.UnitLike  := (AFileName <> '') and TStaticFiles.IsUnitLikeFile(AFileName);
  Result.Exists    := (AFileName <> '') and FileExists(AFileName);
  Result.SizeKnown := False;
  Result.FileSize  := 0;
  Result.Wanted    := Result.UnitLike or Result.Exists;
  if not Result.Exists then Exit;
  try
    Result.FileSize  := TFile.GetSize(AFileName);
    Result.SizeKnown := True;
  except
    if IsFatalScanException(ExceptObject) then raise;
  end;
  // M2: dasselbe Tor wie der Hauptlauf. Ist die Groesse nicht ermittelbar,
  // entscheidet wie bisher der Parser.
  if Result.SizeKnown and (Result.FileSize > AMaxBytes) then
    Result.Wanted := False;
end;

procedure TPreIndexBuilders.Start(ADfm: TDfmRepoIndex;
  ASym: TSymbolReferenceIndex; ATyp: TTypeIndex);
begin
  Dfm   := ADfm;
  Sym   := ASym;
  Typ   := ATyp;
  DfmOk := Assigned(Dfm);
  SymOk := Assigned(Sym);
  TypOk := Assigned(Typ);
  if DfmOk then Dfm.BeginBuild;
  if SymOk then Sym.BeginBuild;
end;

procedure TPreIndexBuilders.Feed(const AFileName: string; ARoot: TAstNode;
  const AFile: TPreIndexFile);
begin
  if DfmOk and AFile.UnitLike then FeedDfm(AFileName, ARoot);
  if SymOk and AFile.Exists then FeedSym(AFileName, ARoot);
  if TypOk and AFile.Exists then FeedTyp(ARoot);
end;

procedure TPreIndexBuilders.FeedDfm(const AFileName: string; ARoot: TAstNode);
begin
  try
    Dfm.AddUnit(AFileName, ARoot);
  except
    if IsFatalScanException(ExceptObject) then raise;
    DfmOk := False;
  end;
end;

procedure TPreIndexBuilders.FeedSym(const AFileName: string; ARoot: TAstNode);
begin
  try
    Sym.AddUnit(AFileName, ARoot);
  except
    if IsFatalScanException(ExceptObject) then raise;
    SymOk := False;
  end;
end;

procedure TPreIndexBuilders.FeedTyp(ARoot: TAstNode);
begin
  try
    Typ.AddUnit(ARoot);
  except
    if IsFatalScanException(ExceptObject) then raise;
    TypOk := False;
  end;
end;

procedure TPreIndexBuilders.Finish;
begin
  if SymOk then Sym.EndBuild;
  if TypOk then Typ.EndBuild;
end;

procedure TAstRetainPolicy.Start(AIndexFiles, AAnalysisFiles: TStringList;
  ALimit: Int64);
var
  i : Integer;
begin
  Analysis := nil;
  Limit    := ALimit;
  Retained := 0;
  Open     := True;
  // Analyse-Dateien nur nachschlagen, wenn die Listen verschieden sind
  // (Einzeldatei mit Projekt-Index, Listen-Scan mit Index-Wurzel).
  // Schluessel wie im AST-Cache: kleingeschrieben, voller Pfad.
  if (not Assigned(AAnalysisFiles)) or (AAnalysisFiles = AIndexFiles) then
    Exit;
  Analysis := TDictionary<string, Boolean>.Create;
  for i := 0 to AAnalysisFiles.Count - 1 do
    Analysis.AddOrSetValue(LowerCase(ExpandFileName(AAnalysisFiles[i])), True);
end;

function TAstRetainPolicy.Keep(const AFileName: string;
  const AFile: TPreIndexFile): Boolean;
var
  Est : Int64;
begin
  // Nur der Hauptlauf liest den Baum noch - und nur fuer Analyse-Dateien;
  // eine reine Index-Datei braucht ihn nicht mehr (die DFM-Laeufe holen nur
  // die AKTUELLE Unit des Hauptlaufs aus dem Cache).
  Result := (not Assigned(Analysis)) or
            Analysis.ContainsKey(LowerCase(ExpandFileName(AFileName)));
  if (not Result) or (Limit < 0) then Exit;
  Result := Open and AFile.SizeKnown;
  if Result then
  begin
    Est    := EstimatedAstBytes(AFile.FileSize);
    Result := Retained + Est <= Limit;
    if Result then Inc(Retained, Est);
  end;
  if not Result then Open := False;
end;

procedure TAstRetainPolicy.Done;
begin
  FreeAndNil(Analysis);
end;

procedure TAnalyzeContext.BuildCrossUnitIndexes(AIndexFiles,
  AAnalysisFiles: TStringList; ARetainBudget: Int64);
// Geparst wird, wenn einer der Builder die Datei will - also genau die
// Dateien, die frueher ein Build geparst haette; eine fehlende .pas versucht
// Acquire wie frueher (Parse-Fehler vermerkt, Stapelbericht), eine leere wird
// geparst wie frueher.
var
  i        : Integer;
  FN       : string;
  Probe    : TPreIndexFile;
  Root     : TAstNode;
  Builders : TPreIndexBuilders;
  Policy   : TAstRetainPolicy;
  LastIdx  : Integer;
begin
  Builders.Start(DfmRepoIndex, SymbolRefIndex, TypeIndex);
  // Ohne Liste oder Cache wird nichts geparst - Begin/EndBuild laufen
  // trotzdem (Review m8: sonst fehlten TypeIndex die RTL-Seeds und dem
  // SymbolRef-Index der Abschluss).
  LastIdx := -1;
  if Assigned(AIndexFiles) and Assigned(AstFileCache) then
    LastIdx := AIndexFiles.Count - 1;
  Policy := Default(TAstRetainPolicy);
  try
    Policy.Start(AIndexFiles, AAnalysisFiles, ARetainBudget);
    for i := 0 to LastIdx do
    begin
      FN := AIndexFiles[i];
      Probe := ProbePreIndexFile(FN, Config.MaxFileBytes);
      if not Probe.Wanted then Continue;
      Root := AstFileCache.Acquire(FN);
      if not Assigned(Root) then Continue;   // Parse-Fehler: im Cache vermerkt
      Builders.Feed(FN, Root, Probe);
      if not Policy.Keep(FN, Probe) then
        AstFileCache.Evict(FN);
    end;
    Builders.Finish;
  finally
    Policy.Done;
  end;
  // Ein Index, dessen Builder gescheitert ist, faellt weg (s. Deklaration).
  if not Builders.DfmOk then FreeAndNil(DfmRepoIndex);
  if not Builders.SymOk then FreeAndNil(SymbolRefIndex);
  if not Builders.TypOk then FreeAndNil(TypeIndex);
end;

constructor TAnalyzeContext.Create;
begin
  inherited Create;
  // UnusedSuppression (Audit #2, 2026-07-05): Marker-Collection sofort
  // anlegen - der Main-Loop fuellt sie pro Datei (TSuppression.
  // CollectMarkersForScan). doOwnsValues: die TList<TSuppressionMarker>-
  // Werte sterben mit dem Dictionary. TIStringComparer.Ordinal: Pfad-Keys
  // case-insensitiv, damit z.B. ChangeFileExt-abgeleitete .dfm-Host-Pfade
  // nicht an Gross/Klein-Drift vorbeilaufen.
  SuppressionMarkers := TObjectDictionary<string, TList<TSuppressionMarker>>
    .Create([doOwnsValues], TIStringComparer.Ordinal);
  // TD-1 Inkrement 2c (2026-07-06): LeakyClasses-Klon. Settings MUESSEN 1:1
  // die des uSCAConsts-Globals sein (CreateEngineConfigLists) - sonst weichen
  // IndexOf/Add-Semantik (Case-Fold + Sortierung + Dup-Handling) ab und die
  // Membership-Pruefung driftet vom bisherigen Global-Verhalten weg.
  LeakyClasses := TStringList.Create;
  LeakyClasses.CaseSensitive := False;
  LeakyClasses.Sorted        := True;
  LeakyClasses.Duplicates    := dupIgnore;
end;

destructor TAnalyzeContext.Destroy;
begin
  // Reihenfolge wie bisher in ParseLeaks (Indizes vor AST-Cache).
  // FileTextCache + DetectorTimings bewusst NICHT freigeben.
  // SuppressionMarkers ist nil-sicher, wenn ParseLeaks das Dictionary per
  // Ownership-Transfer fuer die Post-Scan-Suppression uebernommen hat.
  FreeAndNil(SuppressionMarkers);
  // TD-1 Inkrement 2c: der LeakyClasses-Klon gehoert dem Context. Kein Bezug
  // zur Index/AST-Cache-Reihenfolge (er referenziert keine der Instanzen).
  FreeAndNil(LeakyClasses);
  FreeAndNil(FDfmFormsSeen);   // Perf Charge Q3: Formdatei-Vormerkung
  FreeAndNil(DfmRepoIndex);
  FreeAndNil(SymbolRefIndex);
  // Track C: TypeIndex vor dem AstFileCache freigeben (nutzt ihn in Build).
  FreeAndNil(TypeIndex);
  // SCA198: liest im Build ueber den FileTextCache, nicht ueber den AST -
  // die Reihenfolge ist hier unkritisch, bleibt aber bei den Indizes.
  FreeAndNil(InterfaceGuidIndex);
  FreeAndNil(AstFileCache);
  inherited;
end;

end.
