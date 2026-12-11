unit uEngineApi;

// ============================================================================
//  SCA.Engine - Public Facade (Phase 0)
// ============================================================================
//
// EINZIGE empfohlene Eintrittstuer fuer einen FREMD-Consumer (eigenes CLI,
// Build-Step, Editor-Lint, eingebettete GUI). Buendelt die ~8 Orchestrierungs-
// Schritte, die CLI/IDE/Form heute jeweils selbst zusammenstoepseln, hinter
// EINEM Aufruf:
//
//     Res := TAnalysisSession.Create.Run(Req);   // bzw. ScanRecursive(...)
//
// Minimal-Consumer (uses uEngineApi, uMethodd12;):
//
//     var Res: TScanResult;
//     begin
//       Res := ScanRecursive('C:\src', 'strict');
//       try
//         Res.WriteSarif('out.sarif');
//         // Res.Findings: TObjectList<TLeakFinding> zum Iterieren
//       finally
//         Res.Free;
//       end;
//     end;
//
// Konzept + Roadmap: Konzept_EngineApiSchnittstelle.md
//
// PHASE-0-GRENZEN (bewusst):
//   * Die Engine-Konfiguration laeuft intern noch ueber die globalen
//     Variablen in uSCAConsts/uLexer - die Facade KAPSELT sie nur (setzt
//     sie aus dem Request), entfernt sie nicht. Folge: weiterhin EIN Scan
//     pro Prozess (NICHT thread-safe). Mehrere TAnalysisSession-Instanzen
//     teilen denselben globalen State. Echte In-Process-Parallelitaet ist
//     Phase 3 (Konzept_D2_SingletonEntkopplung.md) - dann wandert der State
//     in die Session-Instanz; die hier definierte API-Form bleibt gleich.
//
// PROFIL-SEMANTIK:
//   * Req.Profile = ''          -> Direkt-Modus (ApplyRepoIni=False, so auch
//                                  ScanRecursive/AnalyzeSource): alle Detektoren
//                                  (Engine-Default, [] = kein Filter).
//                                  INI-Modus (ApplyRepoIni=True, wie der CLI):
//                                  [Rules] Profile der analyser.ini, ist auch
//                                  das leer, dann 'default'
//                                  (TRepoSettings.EffectiveProfileName).
//   * Req.Profile = 'default'   -> kuratiertes Default-Profil aus sca-rules.json
//   * Req.Profile = 'strict'/'security'/'bugs-only'/... -> benanntes Profil
//   * Unbekannter Name          -> alle Detektoren (TRuleCatalog.GetProfile,
//                                  ohne Fehler); pruefbar per IsKnownProfile.
//                                  Die Engine selbst bleibt dabei: ob ein
//                                  Tippfehler den Lauf abbricht, entscheidet
//                                  der Consumer. CLI und SCA.CLI.Demo brechen
//                                  seit 2026-11-04 VOR dem Scan ab.
//
// ============================================================================

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  uMethodd12, uSCAConsts, uIgnoreList,
  // Quellstellen-Dienst fuer Fremd-Konsumenten (Modul "Source Refactor"):
  // die Aliase unten reichen Typen weiter - Klassen, Records, die Enums
  // TNodeKind und TUsesSection und das Set TNodeKinds; deren Werte gehen
  // qualifiziert ueber den Alias (TNodeKind.nkAssign). Per eigenem uses
  // braucht der Konsument: ROLE_*, rv*/TRefactorValueType und
  // rf*/TRefactorFlags aus uRefactorInfo, SOURCE_PLACES_VERSION aus
  // uSourcePlaces.
  uAstNode, uAstSpans, uRefactorInfo, uSourcePlaces;

type
  // ---- Quellstellen-Dienst (Konzept_SourceRefactor_Quellstellen) -------
  // Der Konsument fragt Datei + Position ab und bekommt beschriebene
  // Stellen; der Dienst liest nur, meldet nichts und laeuft ausserhalb des
  // Scans. Vertragsversion: uSourcePlaces.SOURCE_PLACES_VERSION.
  TSourcePlaces    = uSourcePlaces.TSourcePlaces;
  TNodeRef         = uSourcePlaces.TNodeRef;
  TSourceLineRange = uSourcePlaces.TSourceLineRange;
  TUsesSection     = uSourcePlaces.TUsesSection;
  TNodeKinds       = uAstSpans.TNodeKinds;
  TNodeKind        = uAstNode.TNodeKind;   // Werte wie TNodeKind.nkAssign
  TRefactorInfo    = uRefactorInfo.TRefactorInfo;
  TRefactorSpan    = uRefactorInfo.TRefactorSpan;

const
  // Tool-Identitaet fuer SARIF tool.driver.name. Die Engine-Version kommt
  // aus uSCAConsts.SCA_VERSION.
  SCA_DEFAULT_TOOLNAME = 'StaticCodeAnalyser';

type
  // Was gescannt wird.
  TScanScope = (
    ssRecursive,    // Path = Wurzelordner, rekursiv
    ssSingleFile,   // Path = eine .pas-Datei
    ssFileList,     // Files = explizite Datei-Liste (Path = optionaler BaseDir)
    ssVcsChanged,   // nur per VCS geaenderte .pas/.dfm (Path = Repo, VcsRange optional)
    ssSource,       // Source = In-Memory-Quelltext (kein Datei-Pfad; Path = optionaler Logical-Name)
    // Scan-Scope-Variation (Konzept_ScanScope_2026-07-20):
    ssProject,      // Path = .dproj -> DCCReference-Dateiliste (uProjectFiles)
    ssProjectGroup  // Path = .groupproj -> Union aller Projekt-Listen
  );

  // TEST-FIXTURE-FILTER - Entscheidung UND Anwendung, an einer Stelle.
  //
  // WARUM HIER UND NICHT IM CONSUMER: das Praedikat
  // (TDetectorUtils.IsTestFixturePath) lag immer schon in der Engine, die
  // Entscheidung, es anzuwenden, aber ausschliesslich im CLI-Laeufer.
  // Gemessene Folge am Referenzkorpus: bei GLEICHER Konfiguration meldet
  // die Standalone-Form rund 262.000 Funde, die CLI rund 187.000 - ein
  // Viertel Unterschied, weil die GUI Testcode mitzaehlt. Das ist keine
  // Konsumenten-Drift by design (die haengt an der INI und ist
  // dokumentiert), sondern eine Engine-Entscheidung im falschen Projekt.
  //
  // DIESER SCHRITT AENDERT NICHTS AM VERHALTEN. Er holt die Regel in die
  // Engine, damit sie EINMAL existiert; WER sie anwendet, bleibt vorerst
  // wie gehabt (nur der CLI-Laeufer ruft sie). Ob EXE und Plugin
  // nachziehen sollen, ist eine Produktentscheidung - sie waere fuer
  // Anwender sichtbar und gehoert nicht in ein Refactoring.
  TFixtureFilter = record
  public
    // Filtert dieses Profil Fixture-Funde automatisch? Gilt nur, wenn der
    // Anwender es nicht explizit ueberschrieben hat.
    //   strict         -> nein (wer strict faehrt, will alles sehen)
    //   default        -> ja   (Fokus auf Produktionscode)
    //   selftest-quiet -> ja   (Dogfooding ohne Fixture-Rauschen)
    //   alles andere   -> nein (konservativ)
    class function AutoHidesFixtures(const AProfile: string): Boolean;
      static;

    // Entfernt Fixture-Funde aus AFindings und liefert deren Anzahl.
    // ABaseDir ist die Scanwurzel - sie verankert die Pfadmuster, damit
    // ein fremder Repo-Pfad, der zufaellig "/tests/" enthaelt, nicht
    // mitgefiltert wird.
    // fkFileReadError bleibt IMMER stehen: ein Lesefehler ist eine
    // Aussage ueber die Vollstaendigkeit des Laufs, kein Befund, den ein
    // Profil wegfiltern darf.
    // ADroppedFiles (optional) sammelt die betroffenen Dateinamen - der
    // CLI-Laeufer zeigt sie an, weil "*Demo.pas" und "*Sample.pas" auch
    // Namen sind, die ein Neuanwender fuer sein eigenes Projekt waehlt.
    class function Apply(AFindings: TObjectList<TLeakFinding>;
      const ABaseDir: string; ADroppedFiles: TStrings = nil): Integer;
      static;
  end;

  // Vollstaendige Scan-Anfrage. Statt globale Variablen zu setzen, fuellt der
  // Consumer dieses Record und uebergibt es an TAnalysisSession.Run.
  TScanRequest = record
  public
    Scope          : TScanScope;
    Path           : string;            // Wurzel (ssRecursive) / Datei (ssSingleFile) / BaseDir
    Files          : TArray<string>;    // fuer ssFileList
    Source         : string;            // ssSource: In-Memory-Quelltext (statt Path)
    VcsRange       : string;            // ssVcsChanged: '' = Auto (Working-Tree vs Base); sonst 'shaA..shaB'
    Profile        : string;            // Profilname; '' haengt am Modus (s. Header PROFIL-SEMANTIK)
    MinSeverity    : TLeakSeverity;     // Befunde unter dieser Schwelle werden verworfen
    MinConfidence  : TFindingConfidence;
    MaxFileBytes   : Integer;           // <= 0 -> Engine-Default (5 MB) beibehalten
    UsesCheck      : Boolean;           // teuren Unused-Uses-Detektor mitlaufen lassen
    AutoDiscover   : Boolean;           // Custom-Klassen waehrend des Scans entdecken
    IfdefDefines   : TArray<string>;    // {$IFDEF}-aware Parsing mit diesen Defines. Init setzt
                                        // DefaultIfdefDefines (Ein-Zweig-Default seit 05.09.2026);
                                        // leer/nil = Doppelzweig-Sicht (alle Branches parsen)
    IncludeDefines : Boolean;           // {$I}-Include-Dateien fuer ihre {$DEFINE}-Wirkung lesen
                                        // (mORMot2/Indy-Muster). Init setzt True (DEFAULT seit
                                        // 06.09.2026, Messlauf rw70b); False = Include-blind
                                        // (CLI --no-include-defines).
    Dialect        : TSourceDialect;    // Quelltext-Dialekt (Lazarus-Paket A2): dlFpc sammelt beim
                                        // Verzeichnis-Walk zusaetzlich *.pp ein. SCAN-SICHT wie
                                        // IfdefDefines - Run wendet sie IMMER an, auch bei
                                        // SkipConfig=True (ApplyIfdefView). Init setzt dlDelphi;
                                        // damit ist jeder Bestandslauf byte-identisch.
    CustomRulesPath: string;            // YAML mit Custom-Rules ('' = keine)
    BaselinePath   : string;            // Findings gegen diese Baseline-JSON filtern ('' = aus)
    WriteBaselinePath: string;          // aktuelle Findings als neue Baseline schreiben ('' = aus)
    ApplyRepoIni   : Boolean;           // true: analyser.ini laden + VOLL anwenden (8 Schwellen,
                                        // PathOverrides, Magic/Format-Listen, INI-Profil/Custom-Rules) wie der CLI.
                                        // Die Datei liegt IMMER unter %APPDATA%\StaticCodeAnalyser
                                        // (TRepoSettings.ResolvedConfigPath, wird angelegt, falls sie
                                        // fehlt) - nicht im Repo und nicht unter ConfigRoot/Path.
                                        // false (Default): nur die Felder dieses Requests, keine INI.
    MinSeverityName: string;            // nur im INI-Modus: Override fuer [Rules] MinSeverity
                                        // ('error'/'warning'/'hint'; '' = INI/Default belassen)
    ConfigRoot     : string;            // INI-Modus: Wurzel fuer PathOverrides-/Custom-Rules-
                                        // Aufloesung (ApplyDetectorThresholds), NICHT fuer den Ort
                                        // der analyser.ini (s. ApplyRepoIni). '' -> Path verwenden.
                                        // Noetig wenn Scan-Ziel != Config-Root (z.B. Single-File).
    SkipConfig     : Boolean;           // true: Run wendet KEINE Detektor-/Schwellen-Config an - der
                                        // Consumer hat den globalen State bereits selbst gesetzt
                                        // (z.B. IDE via TIDEAnalysisPrep.SetupForRun). Nur Scope->Scan->Baseline.
                                        // AUSNAHME seit 05.09.2026: die IFDEF-Sicht (IfdefDefines) wendet
                                        // Run IMMER an - sie ist Scan-Sicht, keine Config (ApplyIfdefView).
    // ssProject/ssProjectGroup/ssFileList (optional): Verzeichnis-Wurzel,
    // ueber die die Cross-Unit-Indizes (SymbolRef/Typ/DFM) gebaut werden,
    // waehrend die ANALYSE auf der Liste bleibt (Unused-FP-Vermeidung,
    // Konzept Par.5). Leer bei ssProject/ssProjectGroup = automatisch der
    // gemeinsame Wurzelpfad der aufgeloesten Liste (Index-Breiten-Parity
    // zum Verzeichnis-Scan); leer bei ssFileList = Index ueber die Liste.
    IndexRoot      : string;
    SingleFileProjectRoot: string;      // nur ssSingleFile: ProjectRoot fuer den projektweiten
                                        // Symbol-Referenz-Index (AnalyzeLeaks(File, ProjectRoot, UsesCheck)).
                                        // '' -> Single-File ohne Cross-Unit-Index (1-arg-Ueberladung).
    IgnoreList     : TIgnoreList;       // nur ssRecursive: Ignore-/Test-Filter waehrend des rekursiven
                                        // Scans (IDE reicht ihre FIgnoreList durch). nil -> kein Filter.
    // ssProject/ssProjectGroup: die Projektdatei-Familie SCA209-212 und
    // SCA214-217 (uProjectDesignerRefs) sowie SCA194/195 fuer DIESEN Lauf
    // auslassen. Sie liest
    // .dpr/.dproj/.pas/.dfm von der Platte; das IDE-Plugin setzt den
    // Schalter, wenn das Projekt in der IDE ungespeichert ist - dann
    // widerspraeche die Platte dem, was der Nutzer sieht, und die Funde
    // verschwaenden bzw. entstuenden erst beim Speichern
    // (Konzept_ProjektFormEintraege 4.5). SCA213 bleibt: er ist ein
    // gewoehnlicher Datei-Detektor jedes Scans. Init: False (EXE und CLI
    // setzen ihn nie).
    SkipProjectFileRules: Boolean;
    // Perf Stufe 2 (2026-07-25): Per-File-Parallelisierung des Scan-Main-
    // Loops (opt-in, Default False; CLI-Flag --parallel). Die Engine faellt
    // trotz True still auf seriell zurueck, wenn ein nicht parallel-sicherer
    // Modus aktiv ist (AutoDiscovery, Custom-Rules, --time-detectors) -
    // Gate + Global-State-Audit in uStaticAnalyzer2. Ergebnis-Reihenfolge
    // ist per deterministischem Merge identisch zum seriellen Lauf (SARIF-
    // Byte-Gate seriell vs. parallel ist der Beweis-Pfad).
    Parallel       : Boolean;
    // 0 = automatisch (TThread.ProcessorCount); nur mit Parallel=True.
    ParallelWorkers: Integer;
    Progress       : TProc<Integer, Integer>;  // (current, total); EAbort darin bricht ab.
                                        // Im Parallel-Modus wird der Callback erst in der
                                        // Merge-Phase (auf dem Aufrufer-Thread) nachgereicht.
    // Liefert ein Request mit sinnvollen Defaults (ssRecursive, alle Detektoren,
    // loseste Schwellen, Engine-Default-Limits; IFDEF-Ein-Zweig-Sicht
    // mit DefaultIfdefDefines).
    class function Init: TScanRequest; static;
    // Die vier Defines der Windows-Compiler-Sicht - seit dem
    // Produktentscheid vom 05.09.2026 der ENGINE-Default fuer jeden
    // Init-Request (vorher Doppelzweig-Parsing, Ein-Zweig nur opt-in).
    // Ein Zweig ist das, was ein Delphi-Compiler real uebersetzt; das
    // Doppelzweig-Parsing erzeugte bewiesene Phantom-Funde
    // (uPSRuntime-SCA001-Familie, ~15k Funde Korpusbewegung, E4-Messung).
    // Identisch mit dem Satz des frueheren selftest-quiet-Auto-Defaults
    // und der E4-/Septembermessungen - die Messbasis bleibt vergleichbar.
    // Doppelzweig-Sicht: IfdefDefines := nil (CLI: --no-ifdef-aware).
    class function DefaultIfdefDefines: TArray<string>; static;
  end;

  // Ergebnis eines Scans. Besitzt die Findings-Liste; mit .Free freigeben
  // (gibt die Findings mit frei, ausser nach ReleaseFindings).
  TScanResult = class
  private
    FFindings : TObjectList<TLeakFinding>;
    FBaseDir  : string;
    FProfile  : string;   // AD1: nur fuer den HTML-Meta-Block
    // Kohorten-Stempel der Evidenz-Politik (Gegenpruefungs-MINOR
    // 2026-08-26): der Politik-Zustand DES SCANS, der diese Funde erzeugt
    // hat. WriteSarif reicht ihn explizit an den Writer durch - damit
    // bleibt ein aelteres TScanResult auch dann konsistent, wenn spaeter
    // im selben Prozess mit anderer Politik gescannt wurde.
    FConfidenceProps : Boolean;
    function CountSeverity(ASev: TLeakSeverity): Integer;
  public
    // AProfile (AD1): Profilname des Laufs - nur Durchreiche an den
    // HTML-Report, damit dessen sca-meta sagt, mit welchem Regelsatz
    // die Zahlen entstanden sind.
    constructor Create(AFindings: TObjectList<TLeakFinding>; const ABaseDir: string;
      const AProfile: string = '');
    destructor  Destroy; override;

    // Export-Helfer (Version = SCA_VERSION, BaseDir = aus dem Scan).
    procedure WriteSarif(const AFileName: string;
                         const AToolName: string = SCA_DEFAULT_TOOLNAME);
    procedure WriteSonar(const AFileName: string);
    procedure WriteHtml (const AFileName: string);

    // Gibt die Ownership der Findings-Liste ab; danach besitzt sie der
    // Aufrufer (muss sie selbst freigeben). FFindings wird nil, Destroy
    // gibt dann nichts frei.
    function ReleaseFindings: TObjectList<TLeakFinding>;

    // Zaehler ueber die GEHALTENE Liste, bei jedem Aufruf frisch gezaehlt
    // (kein Zwischenstand): FindingCount = alle Funde einschliesslich
    // fkFileReadError; Error/Warning/HintCount = Funde mit genau dieser
    // Severity, wie sie nach den Post-Filtern des Scans (Evidenz-Politik,
    // Severity-Schwelle) im Fund steht - nicht die Katalog-Vorgabe. Nach
    // ReleaseFindings liefern alle vier 0.
    function FindingCount: Integer;
    function ErrorCount  : Integer;
    function WarningCount: Integer;
    function HintCount   : Integer;

    property Findings: TObjectList<TLeakFinding> read FFindings;
    property BaseDir : string                    read FBaseDir;
  end;

  // Eine Analyse-Sitzung. In Phase 0 zustandslos (delegiert an die globalen
  // Engine-Bausteine). Die Klasse existiert jetzt, damit Phase 3 den Cache-/
  // Index-State in die Instanz ziehen kann, OHNE die Aufruf-Form zu aendern.
  TAnalysisSession = class
  private
    procedure ApplyConfig(const Req: TScanRequest);
    // IFDEF-Sicht des Requests auf den globalen Lexer-State anwenden.
    // EIGENE Prozedur, weil sie - anders als ApplyConfig - auch bei
    // Req.SkipConfig=True laufen MUSS: SkipConfig-Konsumenten (Form,
    // IDE) bereiten Detektor-Schwellen selbst vor, die SCAN-SICHT
    // kommt aber aus dem Request. Ohne das liefe der Ein-Zweig-Default
    // (05.09.2026) an Form/IDE vorbei - Review-Blocker der Charge 13.
    procedure ApplyIfdefView(const Req: TScanRequest);
  public
    function Run(const Req: TScanRequest): TScanResult;
    // Prozessweiter Engine-Lock fuer Consumer, die eigene Config-Mutation
    // (globaler Detector-State) gegen laufende Scans serialisieren muessen
    // - z.B. TIDEAnalysisPrep.SetupForRun im IDE-Plugin. Der Lock ist
    // rekursiv: ein Halter, der danach Run aufruft, re-entert dessen
    // internes Enter problemlos. NIE ueber Synchronize/ProcessMessages
    // hinweg halten (Deadlock-Gefahr mit blockierten UI-Thread-Wartenden).
    // Der Lock selbst lebt seit 2026-10-14 in der Blatt-Unit uEngineLock
    // (Review Bereich C, Major 11) - diese drei Methoden reichen nur
    // durch, damit die Fremd-Konsumenten (IDE-Plugin) ihre Aufrufform
    // behalten.
    class procedure AcquireEngineLock; static;
    class procedure ReleaseEngineLock; static;
    // Nicht-blockierende Probe (Welle 1, 2026-07-20): fuer UI-Thread-
    // Aufrufer, die bei besetztem Lock skippen statt einfrieren muessen
    // (Silent-Scan vs. laufender Bulk-/Watch-Run). True = Lock gehalten,
    // Caller MUSS ReleaseEngineLock rufen.
    class function TryAcquireEngineLock: Boolean; static;
    /// <summary>G2-5-Hook: gibt die transienten Engine-Caches frei
    /// (heute: der prozessweite Datei-Text-Cache). Der CONSUMER ruft das
    /// an SEINEM letzten Punkt - Plugin nach Anzeige+Baseline, CLI nach
    /// den Report-Writes, EXE nach dem Export, und hinter "Reset all
    /// findings". Zu frueh kostet nur Warmstart (lazy Nachladen), nie
    /// Korrektheit; waehrend eines LAUFENDEN Scans nicht rufen.</summary>
    class procedure ReleaseTransientCaches; static;
  end;

// Bequemlichkeit: Ein-Zeilen-Rekursiv-Scan ohne explizite Session.
function ScanRecursive(const APath: string;
  const AProfile: string = ''): TScanResult;

// Bequemlichkeit: In-Memory-Scan eines Quelltext-Strings (kein Datei-Pfad).
// Fuer Editor-Lint/Embedding. Den logischen Datei-Namen kann man ueber die
// volle TScanRequest (ssSource + Path) setzen - dann tragen die Findings den.
function AnalyzeSource(const Source: string;
  const AProfile: string = ''): TScanResult;

// Ob AProfile ein Profil benennt, das der Regel-Katalog kennt (eingebaut
// oder eigenes, Gross-/Kleinschreibung egal, Leerraum aussen egal - wie
// TRuleCatalog.GetProfile). '' gilt als bekannt: es benennt kein Profil.
// Wozu: ein unbekannter Name ist KEIN Fehler, die Engine faehrt dann still
// alle Detektoren (GetProfile-Rueckfall). Ein Consumer, der Tippfehler
// melden will, fragt vorher hier - ohne selbst uRuleCatalog zu kennen.
// Eigene Profile aus profiles.json (%APPDATA%\StaticCodeAnalyser, Profil-
// Fenster) zaehlen mit: der Katalog laedt sie beim ersten Zugriff in
// dasselbe Dictionary, aus dem GetProfile aufloest (EnsureLoaded ->
// LoadUserProfiles) - auch im CLI-Lauf. Ebenso die Projekt-Profile aus
// <Wurzel>\.sca\profiles.json, sobald der Consumer die Wurzel gesetzt hat
// (TRuleCatalog.UseProjectRoot) - die CLI tut das vor ihrer Profilpruefung.
function IsKnownProfile(const AProfile: string): Boolean;

// Alle Profilnamen, die IsKnownProfile als bekannt nimmt (eingebaut und
// eigene), alphabetisch ohne Ruecksicht auf Gross-/Kleinschreibung. Fuer
// die Fehlermeldung eines Consumers ("bekannte Profile: ..."); der
// Katalog liefert Dictionary-Schluessel ohne feste Reihenfolge, und eine
// Meldung, die bei jedem Lauf anders sortiert ist, laesst sich weder
// lesen noch in einem Log vergleichen.
function KnownProfileNames: TArray<string>;

implementation

uses
  {$IFDEF MSWINDOWS}
  // Winapi.Windows bleibt unter Windows fuer unveraenderte Namensaufloesung
  // (FindClose-Falle, Delphi-Falle Nr. 4) - nicht entfernen; Diagnose ueber
  // uCrashDiag.DebugTrace.
  Winapi.Windows,
  {$ENDIF}
  System.IOUtils,
  System.Generics.Defaults,   // TIStringComparer - IsKnownProfile wie der Katalog
  uEngineLock,      // prozessweiter Engine-Lock (Blatt-Unit, Review C Major 11)
  uFileTextCache,   // ReleaseTransientCaches (G2-5-Hook)
  uStaticAnalyzer2, uRuleCatalog, uLexer, uCustomRuleDetector, uVcsChanges,
  uRepoSettings, uBaseline, uExportSARIF, uExportSonarGeneric, uExportHtml,
  uPathOverrides,   // TPathOverrides.Clear im Direkt-Modus (Config-Riegel 2026-07-04)
  uDetectorUtils,   // IsTestFixturePath (TFixtureFilter)
  uProjectFiles,    // ssProject/ssProjectGroup (Konzept_ScanScope_2026-07-20)
  uStaticFiles,     // TStaticFiles.ScanDialect - Dialekt-View-State (Lazarus A2)
  uNotIncludedInProject,   // SCA194 - verwaiste .pas/.dfm im Projektordner
  uProjectDesignerRefs,    // SCA209-217 - Designer-Eintraege in .dpr/.dproj
  uCrashDiag;              // IsFatalScanException (E3) - Baseline-Fangstellen

// Der Engine-Lock (frueher die Variable GEngineLock hier) liegt seit
// 2026-10-14 in uEngineLock - Vertrag und Begruendung dort. Hier bleibt nur
// die Durchreiche ueber TAnalysisSession.

function WriteTempSource(const ASrc: string): string;
// Schreibt ASrc in eine eindeutige Temp-.pas. GUID-Name (kollisionsfrei bei
// parallelen Sessions), .pas-Endung (Parser/Single-File-Pfad erwartet das).
var
  G : string;
begin
  G := TGUID.NewGuid.ToString;
  G := G.Replace('{', '').Replace('}', '').Replace('-', '');
  Result := TPath.Combine(TPath.GetTempPath, 'sca_src_' + G + '.pas');
  TFile.WriteAllText(Result, ASrc, TEncoding.UTF8);
end;

// Projekt-Scopes: die aufgeloeste Projektliste plus - wenn SCA201 im Profil
// ist - die Konfigurationsdateien unter ABaseDir (.dproj/.lpi nennen keine
// .ini; ignore.txt gilt). AnalyzeLeaksFromList trennt sie wieder heraus
// (Konfigurations-Durchlauf). AFiles selbst bleibt unveraendert - SCA194/
// SCA195 brauchen genau die Projektliste.
function AnalyzeProjectFiles(AFiles: TStringList;
  const ABaseDir, AIndexRoot: string;
  const AReq: TScanRequest): TObjectList<TLeakFinding>;
var
  ScanFiles : TStringList;
  Configs   : TStringList;
begin
  ScanFiles := TStringList.Create;
  try
    ScanFiles.AddStrings(AFiles);
    // EIN Gate fuer SCA201 (Review Bereich C, Minor): Profil UND
    // Mindestschwere entscheidet TStaticAnalyzer2.ConfigPassActive - die
    // Vorfassung prueften hier nur das Profil und sammelte .ini-Dateien
    // ein, die der Konfigurations-Durchlauf dann wegen der Schwere ohnehin
    // verwarf. Fundneutral: die Konfigurationsdateien gehen nur in
    // ScanFiles, SCA194/SCA195 sehen weiterhin AFiles.
    if (AFiles.Count > 0) and TStaticAnalyzer2.ConfigPassActive then
    begin
      Configs := TConfigFiles.Collect(ABaseDir, AReq.IgnoreList);
      try
        ScanFiles.AddStrings(Configs);
      finally
        Configs.Free;
      end;
    end;
    Result := TStaticAnalyzer2.AnalyzeLeaksFromList(ScanFiles, AReq.Progress,
      AReq.UsesCheck, AIndexRoot);
  finally
    ScanFiles.Free;
  end;
end;

{ TScanRequest }

class function TScanRequest.Init: TScanRequest;
begin
  Result.Scope           := ssRecursive;
  Result.Path            := '';
  Result.Files           := nil;
  Result.Source          := '';
  Result.VcsRange        := '';
  Result.Profile         := '';          // '' = alle Detektoren (Direkt-Modus, s. Header)
  Result.MinSeverity     := lsHint;      // loseste Schwelle -> alles
  Result.MinConfidence   := fcMedium;    // Engine-Default
  Result.MaxFileBytes    := 0;           // 0 -> Engine-Default (5 MB) belassen
  Result.UsesCheck       := False;
  Result.AutoDiscover    := False;
  Result.IfdefDefines    := DefaultIfdefDefines;
  Result.Dialect         := dlDelphi;   // Lazarus-Opt-in NUR explizit - ein anderer
                                        // Default bewegte sofort den Referenzlauf
  Result.IncludeDefines  := True;    // DEFAULT seit 06.09.2026 (Nico-GO nach
                                     // Messlauf rw70b: Errors 1.006->950, die
                                     // SCA166-Include-Blindheits-Familie faellt
                                     // von 74 auf 1; CLI-Opt-out --no-include-defines)
  Result.CustomRulesPath := '';
  Result.BaselinePath      := '';
  Result.WriteBaselinePath := '';
  Result.ApplyRepoIni      := False;
  Result.MinSeverityName   := '';
  Result.ConfigRoot        := '';
  Result.SkipConfig        := False;
  Result.IndexRoot := '';
  Result.SingleFileProjectRoot := '';
  Result.IgnoreList        := nil;
  Result.SkipProjectFileRules := False;
  Result.Parallel          := False;   // Perf Stufe 2: opt-in, Default AUS
  Result.ParallelWorkers   := 0;       // 0 = auto (ProcessorCount)
  Result.Progress        := nil;
end;

class function TScanRequest.DefaultIfdefDefines: TArray<string>;
begin
  Result := ['MSWINDOWS', 'WIN64', 'UNICODE', 'CONDITIONALEXPRESSIONS'];
end;

{ TScanResult }

constructor TScanResult.Create(AFindings: TObjectList<TLeakFinding>;
  const ABaseDir: string; const AProfile: string);
begin
  inherited Create;
  FFindings := AFindings;
  FBaseDir  := ABaseDir;
  FProfile  := AProfile;
end;

destructor TScanResult.Destroy;
begin
  FFindings.Free;   // nil-sicher (nach ReleaseFindings)
  inherited;
end;

function TScanResult.ReleaseFindings: TObjectList<TLeakFinding>;
begin
  Result    := FFindings;
  FFindings := nil;
end;

procedure TScanResult.WriteSarif(const AFileName, AToolName: string);
begin
  TSARIFWriter.WriteFile(AFileName, FFindings, FBaseDir, SCA_VERSION,
    AToolName, FConfidenceProps);
end;

procedure TScanResult.WriteSonar(const AFileName: string);
begin
  TSonarGenericWriter.WriteFile(AFileName, FFindings, FBaseDir);
end;

procedure TScanResult.WriteHtml(const AFileName: string);
begin
  // FBaseDir mitgeben: sonst zeigt der Report nur Basisdateinamen und
  // gleichnamige Units aus verschiedenen Ordnern sind nicht
  // unterscheidbar (Audit 2026-08-08).
  var Opts: THtmlReportOptions;   // Initialize: MaxRows = -1
  Opts.BaseDir := FBaseDir;
  Opts.Profile := FProfile;
  TExporterHtml.Run(FFindings, AFileName, Opts);
end;

function TScanResult.CountSeverity(ASev: TLeakSeverity): Integer;
var
  F: TLeakFinding;
begin
  Result := 0;
  if FFindings = nil then Exit;
  for F in FFindings do
    if F.Severity = ASev then Inc(Result);
end;

function TScanResult.FindingCount: Integer;
begin
  if FFindings = nil then Result := 0 else Result := FFindings.Count;
end;

function TScanResult.ErrorCount  : Integer; begin Result := CountSeverity(lsError);   end;
function TScanResult.WarningCount: Integer; begin Result := CountSeverity(lsWarning); end;
function TScanResult.HintCount   : Integer; begin Result := CountSeverity(lsHint);    end;

{ TAnalysisSession }

procedure TAnalysisSession.ApplyIfdefView(const Req: TScanRequest);
// Spiegelt Req.IfdefDefines in den globalen Lexer-State. Laeuft in Run
// VOR der SkipConfig-Weiche (unter dem Engine-Lock) - die Scan-SICHT ist
// Request-Eigenschaft, keine Detektor-Config: auch ein Consumer, der
// seine Schwellen selbst vorbereitet (SkipConfig=True), bekommt exakt
// die Sicht seines Requests, nicht den Zufallszustand des Vorlaufs.
var
  Def : string;
  EffDialekt : TSourceDialect;
begin
  // Effektiven Dialekt VOR dem Define-Block bestimmen - der
  // FPC-Define-Satz (unten) haengt daran.
  if (Req.Scope in [ssProject, ssProjectGroup])
     and (SameText(ExtractFileExt(Req.Path), '.lpi')
          or SameText(ExtractFileExt(Req.Path), '.lpk')
          or SameText(ExtractFileExt(Req.Path), '.lpg')) then
    EffDialekt := dlFpc
  else
    EffDialekt := Req.Dialect;

  LexerIfdefClear;
  if Length(Req.IfdefDefines) > 0 then
  begin
    gLexerIfdefSkipEnabled := True;
    for Def in Req.IfdefDefines do
      if Trim(Def) <> '' then
        LexerIfdefAddDefine(Trim(Def));
    // P5.7 (A6/C7, 2026-09-18): laeuft die Ein-Zweig-Sicht unter
    // dlFpc, gehoeren 'FPC' und 'LCL' in den Define-Satz - ohne sie
    // nimmt der Ein-Zweig-Lexer die {$IFDEF FPC}-Zweige NICHT, und
    // genau die sind unter diesem Dialekt die kompilierte Wahrheit.
    // BEWUSST NUR bei bereits aktiver Sicht (Req.IfdefDefines nicht
    // leer): der Doppelzweig-Default - und damit JEDER Referenzlauf -
    // bleibt unberuehrt; der Dialekt schaltet keine fremde Achse ein.
    // Widgetset-/CPU-/OS-Defines bleiben Sache des Nutzers (Kapitel-5-
    // Entscheid 4: alle Widgetsets scannen, keins vordefinieren).
    if EffDialekt = dlFpc then
    begin
      LexerIfdefAddDefine('FPC');
      LexerIfdefAddDefine('LCL');
    end;
  end
  else
    gLexerIfdefSkipEnabled := False;
  gLexerIncludeDefinesEnabled := Req.IncludeDefines;
  // Dialekt-Sicht (Lazarus A2): derselbe Vertrag wie die IFDEF-Sicht -
  // Request-Eigenschaft, laeuft auch bei SkipConfig=True. Konsument ist
  // die Dateisammlung (uStaticFiles.ScanRec), nicht der Lexer; deshalb
  // liegt der State dort und nicht in uLexer. Run sichert und
  // restauriert ihn zusammen mit den Lexer-Werten.
  //
  // A5 (2026-09-17): ein LAZARUS-PROJEKT-Scope (.lpi/.lpk/.lpg als
  // Scan-Ziel) ERZWINGT dlFpc - das ist KEIN dlAuto (das abgelehnte
  // Raten je Verzeichnis), sondern die deterministische Konsequenz
  // einer expliziten Nutzerangabe: eine Lazarus-Projektdatei IST FPC.
  // Ohne den Zwang liefe der .lpi-Scan mit Delphi-Sicht - keine
  // .lfm-Paarung, keine .pp-Schwestern, SCA129 mit falscher Praemisse.
  // (Berechnung seit C7 oben als EffDialekt - der Define-Satz braucht
  // denselben Wert.)
  TStaticFiles.ScanDialect := EffDialekt;
end;

procedure TAnalysisSession.ApplyConfig(const Req: TScanRequest);
var
  Settings : TRepoSettings;
begin
  // 0) Config-Riegel (2026-07-04, Audit Global-State): den kompletten
  //    uSCAConsts-Config-Satz auf Engine-Defaults zuruecksetzen, BEVOR der
  //    Request-Config-Satz aufgebaut wird. Ziel-Problem: Scan 1 (INI-Modus)
  //    setzt Schwellen/Listen, Scan 2 (Direkt-Modus) erbte sie bisher still.
  //    Hier beweisbar sicher, weil beide Zweige danach ihren kompletten
  //    Config-Satz neu etablieren:
  //      * INI-Modus: ApplyDetectorThresholds ueberschreibt alle von ihm
  //        gemanagten Schwellen/Filter/Listen ohnehin; die uebrigen Config-
  //        Globals (LeakyClasses/Excludes, AutoDiscover, GodHandler-/DbInUi-
  //        Caps, UIMax) setzt der einzige INI-Modus-Consumer (CLI) nie ->
  //        Reset == bisheriger Prozess-Default == neutral.
  //      * Direkt-Modus: dokumentierter Kontrakt "nur die Felder dieses
  //        Requests, nativer Engine-Default fuer den Rest" - der galt bisher
  //        nur fuer frische Prozesse, jetzt fuer jeden Run.
  //    Form/IDE laufen mit Req.SkipConfig=True an ApplyConfig komplett
  //    vorbei - deren SetupForRun-/ApplyDetectorConfig-Zustand (Register-
  //    ToLeakyClasses etc.) bleibt unangetastet. Laeuft unter dem Engine-Lock
  //    (Run klammert ApplyConfig).
  uSCAConsts.ResetEngineConfigDefaults;

  // 1) Detektor-/Schwellen-Config.
  if Req.ApplyRepoIni then
  begin
    // INI-Modus (wie CLI): repo-/prozessweite analyser.ini laden, Request-
    // Overrides drueberlegen, dann das VOLLE TRepoSettings anwenden -- die 8
    // Detector-Schwellen, PathOverrides, Magic/Format-Listen, INI-Profil und
    // INI-Custom-Rules. Leeres Profil -> 'default' (TRepoSettings-Semantik,
    // NICHT die ''=alle-Semantik des Direkt-Modus).
    Settings := TRepoSettings.Create;
    try
      // Leer mit Absicht (Lade-Robustheitsgrenze): eine defekte oder halb
      // geschriebene analyser.ini darf den Lauf nicht stoppen - der Scan
      // faehrt dann mit den Engine-Vorgaben, genau wie die CLI es immer tat.
      try Settings.Load; except end;
      if Req.Profile         <> '' then Settings.Profile     := Req.Profile;
      if Req.MinSeverityName <> '' then Settings.MinSeverity := Req.MinSeverityName;
      // BUGFIX 2026-07-15: [Detectors]/AutoDiscoverClasses aus der INI anwenden.
      // Vorher wurde die Einstellung im INI-Zweig NIE gesetzt: ResetEngineConfig-
      // Defaults (oben) stellt sie auf DEF_AUTO_DISCOVER_CLASSES=False und nur der
      // DIREKT-Zweig (Req.AutoDiscover) bzw. die GUI (uMainForm) setzten sie. Die in
      // uCustomClassDiscovery dokumentierte Aktivierung war damit im CLI-/INI-Pfad
      // WIRKUNGSLOS - dieselbe analyser.ini ergab in GUI und CLI unterschiedliche
      // SCA001-Ergebnisse (die GUI ehrte sie, die CLI verschluckte sie still).
      // Aufgedeckt durch die Recall-Messung (tools/recall_mutate.py): ohne Discovery
      // fand SCA001 nur 9/50 = 18 % injizierter Leaks - ausschliesslich RTL/VCL-
      // Klassen, jede Bibliotheks-Klasse (TAL*) war unsichtbar.
      // Kein Vereinheitlichen der 3 Config-Pfade: nur diese eine dokumentierte
      // Einstellung wirkt jetzt dort, wo sie laut Doku wirken soll.
      uSCAConsts.AutoDiscoverCustomClasses := Settings.AutoDiscoverClasses;
      // BUGFIX 2026-08-19: [Detectors] LeakyClasses/ExcludeLeakyClasses/
      // OwnershipSinks aus der INI anwenden. Vorher rief den Spiegel
      // (RegisterToLeakyClasses) nur die EXE und das IDE-Plugin - die
      // CLI las die Datei und liess die Listen wirkungslos; der
      // Vorlagentext in uRepoSettings gab das sogar offen zu. Dabei ist
      // die CLI laut Drift-Doku der autoritative Voll-Scan (CI): genau
      // dort MUESSEN die dokumentierten Listen gelten. Wie beim
      // AutoDiscover-Fix oben gilt: kein Vereinheitlichen der drei
      // Config-Pfade, nur dokumentierte Schluessel wirksam machen.
      // Reihenfolge: nach ResetEngineConfigDefaults (leert die Sinks,
      // setzt die Default-Leaky-Liste), vor den Schwellen - identisch
      // zur EXE-Kette Load -> Register -> Apply. Idempotent (Sorted+
      // dupIgnore bzw. Clear+Add), leere INI-Schluessel = No-op.
      Settings.RegisterToLeakyClasses;
      if Req.ConfigRoot <> '' then
        Settings.ApplyDetectorThresholds(Req.ConfigRoot)
      else
        Settings.ApplyDetectorThresholds(Req.Path);
    finally
      Settings.Free;
    end;
  end
  else
  begin
    // Direkt-Modus: nur die Felder dieses Requests, keine INI. '' = [] = kein
    // Filter = alle Detektoren (nativer Engine-Default); benanntes Profil via
    // Regel-Katalog.
    if Req.Profile <> '' then
      uSCAConsts.DetectorEnabledKinds := TRuleCatalog.GetProfile(Req.Profile)
    else
      uSCAConsts.DetectorEnabledKinds := [];
    uSCAConsts.DetectorMinSeverity  := Req.MinSeverity;
    uSCAConsts.FindingMinConfidence := Req.MinConfidence;
    if Req.MaxFileBytes > 0 then
      uSCAConsts.DetectorMaxFileBytes := Req.MaxFileBytes;
    uSCAConsts.AutoDiscoverCustomClasses := Req.AutoDiscover;
    // Direkt-Modus = keine INI: auch [PathOverrides] aus einem frueheren
    // INI-Lauf desselben Prozesses duerfen hier nicht nachwirken (Config-
    // Riegel 2026-07-04). Im INI-Zweig laedt ApplyDetectorThresholds die
    // Overrides ohnehin frisch.
    TPathOverrides.Clear;
  end;

  // 1b) Perf Stufe 2 (2026-07-25): Parallel-Flags - Request-Feld, KEIN
  //     INI-Setting; gilt fuer beide Modi. ResetEngineConfigDefaults (oben)
  //     hat beide bereits auf die Defaults gestellt, hier wird nur der
  //     explizite Request-Wunsch draufgelegt (Default False/0 = no-op).
  uSCAConsts.DetectorParallelScan    := Req.Parallel;
  uSCAConsts.DetectorParallelWorkers := Req.ParallelWorkers;

  // 2) {$IFDEF}-Sicht: seit dem Review-Blocker der Charge 13 NICHT mehr
  //    hier, sondern in ApplyIfdefView - Run wendet sie VOR der
  //    SkipConfig-Weiche an, damit sie auch Form/IDE erreicht.

  // 3) Custom-Rules: expliziter Request-Pfad gewinnt. Im INI-Modus hat
  //    ApplyDetectorThresholds evtl. schon INI-Custom-Rules geladen -- die
  //    NICHT wegclearen (nur ueberschreiben, wenn der Request einen Pfad nennt).
  if Req.CustomRulesPath <> '' then
    TCustomRuleDetector.LoadFromYaml(Req.CustomRulesPath)
  else if not Req.ApplyRepoIni then
    TCustomRuleDetector.ClearRules;
end;

function TAnalysisSession.Run(const Req: TScanRequest): TScanResult;

  // ssProject/ssProjectGroup: harter Aufloesungs-Fehler -> Ergebnis mit
  // genau einem fkFileReadError-Finding (Muster AnalyzeLeaksFromList.AddError;
  // Exit-Code-Pfad 4 wie bei jedem Read-Error).
  // Gemeinsamer Wurzelpfad der aufgeloesten Dateiliste - Basis fuer
  // relative Export-Pfade UND fuer den Default-IndexRoot. Reale .dproj
  // referenzieren via '..'-Includes regelmaessig Dateien AUSSERHALB des
  // .dproj-Verzeichnisses; das dproj-Dir waere dann ein falscher BaseDir
  // (Review-Gap, Konzept Par.8). Fallback: Verzeichnis der Projektdatei.
  function CommonRootOf(AFiles: TStringList; const AFallback: string): string;
  // Verifikations-Fix (2026-07-20): der fruehere 'Length<=3'-Break konnte
  // die LAUFWERKSWURZEL (oder das drive-relative 'C:') als Root liefern -
  // TryGetAllPasFiles haette dann das GESAMTE Laufwerk indiziert und
  // Cross-Drive-Listen bekaemen einen Root, der gar kein Prefix aller
  // Dateien ist. Jetzt: sauberer Aufstieg mit Fixpunkt-Erkennung, und ein
  // Ergebnis ist nur gueltig, wenn es UNTER der Laufwerkswurzel liegt und
  // Prefix ALLER Verzeichnisse ist - sonst Fallback (Projektdatei-Dir).
  var
    Root, Dir, Prev : string;
    i               : Integer;
  begin
    Result := ExtractFilePath(AFallback);
    if (AFiles = nil) or (AFiles.Count = 0) then Exit;
    Root := ExtractFilePath(AFiles[0]);
    for i := 1 to AFiles.Count - 1 do
    begin
      Dir := ExtractFilePath(AFiles[i]);
      while (Root <> '') and
            not SameText(Copy(Dir, 1, Length(Root)), Root) do
      begin
        Prev := Root;
        // eine Ebene hoch (Root endet immer mit Backslash)
        Root := ExtractFilePath(ExcludeTrailingPathDelimiter(Root));
        if SameText(Root, Prev) then
        begin
          Root := '';   // Fixpunkt (Wurzel/drive-relativ) - kein gemeinsamer Root
          Break;
        end;
      end;
      if Root = '' then Break;
    end;
    // Gueltig nur unterhalb der Laufwerkswurzel ('C:\' hat Laenge 3;
    // UNC-Wurzeln wie '\\srv\share\' akzeptieren wir ab einer Ebene tiefer).
    if (Root = '') or (Length(ExcludeTrailingPathDelimiter(Root)) <= 2) or
       (Length(Root) <= 3) then
      Exit;
    // Finaler Prefix-Check ueber ALLE (deckt den Abbruch-Pfad ab).
    for i := 0 to AFiles.Count - 1 do
      if not SameText(Copy(ExtractFilePath(AFiles[i]), 1, Length(Root)), Root) then
        Exit;
    Result := Root;
  end;

  function MakeSingleErrorList(const AMsg: string): TObjectList<TLeakFinding>;
  var
    F : TLeakFinding;
  begin
    Result := TObjectList<TLeakFinding>.Create(True);
    F            := TLeakFinding.Create;
    F.FileName   := '';
    F.MethodName := '';
    F.LineNumber := '0';
    F.MissingVar := AMsg;
    F.SetKind(fkFileReadError);
    Result.Add(F);
  end;

var
  Findings : TObjectList<TLeakFinding>;
  Files    : TStringList;
  Info     : string;
  BaseDir  : string;
  Warnings : TStringList;
  ProjList : TStringList;
  MemberProjs : TStringList;   // Gruppen-Member-.dproj (Review 2026-07-30)
  ProjErr  : string;
  W        : string;
  EffIndexRoot : string;
begin
  // Prozessweite Scan-Serialisierung gegen den nicht-thread-safen globalen
  // Engine-State (s. uEngineLock). Deckt ApplyConfig + Scan + Baseline ab.
  // Rekursiv -> ein Consumer, der den Lock bereits um SetupForRun+Run haelt,
  // re-entert hier problemlos. NIE ueber Synchronize/ProcessMessages hinweg
  // halten (Deadlock) - der Watch-Worker released daher vor Synchronize.
  // Lexer-Sicht des VORZUSTANDS sichern: Run hinterlaesst den globalen
  // IFDEF-State, wie er ihn vorfand. Ohne das kontaminierte der erste
  // Pipeline-Lauf im Prozess alle NACHFOLGENDEN Direktpfad-Nutzer
  // (TParser2/Detektor-Tests im residenten Testprozess: 6 rote
  // IFDEF-Fixture-Tests beim Charge-13-Bau, 06.09.). Produktiv ist das
  // Restore neutral - jeder Run setzt seine Sicht ohnehin selbst.
  // Deklaration mit neutralem Startwert VOR dem Lock; die eigentliche
  // Sicherung ist die ERSTE Aktion im try (Selbstfund SCA109 beim
  // Charge-13-Selbstscan: zwischen Enter und try darf nichts stehen,
  // sonst bleibt der Lock bei einer Exception haengen).
  var AlterIfdefSkip := False;
  var AlterInclDefines := False;
  var AlteIfdefDefines: TArray<string> := nil;
  var AlterDialekt := dlDelphi;
  uEngineLock.AcquireEngineLock;
  try
  AlterIfdefSkip   := gLexerIfdefSkipEnabled;
  AlterInclDefines := gLexerIncludeDefinesEnabled;
  AlterDialekt     := TStaticFiles.ScanDialect;
  if gLexerIfdefDefines <> nil then
    AlteIfdefDefines := gLexerIfdefDefines.ToStringArray;
  // Die IFDEF-Sicht IMMER anwenden - auch bei SkipConfig=True (Form/
  // IDE), sonst liefe der Ein-Zweig-Default an ihnen vorbei (Review-
  // Blocker Charge 13; Doku an ApplyIfdefView).
  ApplyIfdefView(Req);
  if not Req.SkipConfig then
    ApplyConfig(Req);

  case Req.Scope of
    ssSingleFile:
      begin
        // Mit ProjectRoot -> projektweiter Symbol-Index (Cross-Unit-Detektoren);
        // ohne -> reiner Single-File-Scan.
        if Req.SingleFileProjectRoot <> '' then
          Findings := TStaticAnalyzer2.AnalyzeLeaks(
                        Req.Path, Req.SingleFileProjectRoot, Req.UsesCheck)
        else
          Findings := TStaticAnalyzer2.AnalyzeLeaks(Req.Path, Req.UsesCheck);
        BaseDir  := ExtractFilePath(Req.Path);
      end;

    ssFileList:
      begin
        Files := TStringList.Create;
        try
          Files.AddStrings(Req.Files);
          // IndexRoot gilt auch fuer explizite Listen (--branch/--diff):
          // Cross-Unit-Index ueber das Superset, Analyse auf der Liste.
          Findings := TStaticAnalyzer2.AnalyzeLeaksFromList(
                        Files, Req.Progress, Req.UsesCheck, Req.IndexRoot);
        finally
          Files.Free;
        end;
        BaseDir := Req.Path;   // optionaler Basis-Root fuer relative Export-Pfade
      end;

    ssProject, ssProjectGroup:
      begin
        // Scan-Scope-Variation (Konzept_ScanScope_2026-07-20): Projektdatei
        // bzw. Projektgruppe -> explizite Dateiliste. Warnungen (fehlende
        // Referenzen, Makro-Includes) werden als Hint-artiges
        // fkFileReadError-Finding sichtbar gemacht; ein harter Parse-Fehler
        // liefert wie ueberall ein Fehler-Finding statt einer Exception.
        Files := TStringList.Create;
        Warnings := TStringList.Create;
        // Member-.dproj-Pfade der Gruppe (Review 2026-07-30): der SCA194/
        // 195-Detektor zieht daraus die .dpr/.dpk-uses-Wurzeln nach - bei
        // .groupproj existiert keine gleichnamige .dpr, und eine nur vom
        // Member-.dpr gezogene Unit bekaeme sonst 194 statt 195.
        MemberProjs := TStringList.Create;
        try
          // A5 (2026-09-17): Endungs-Dispatch (Konzept P4.5) - .lpi/
          // .lpk/.lpg sind die Lazarus-Pendants der .dproj-Schiene.
          // Der Dialekt ist fuer diese Scopes bereits in ApplyIfdefView
          // auf dlFpc erzwungen (Doku dort).
          if Req.Scope = ssProject then
          begin
            if SameText(ExtractFileExt(Req.Path), '.lpi') then
              ProjList := TProjectFiles.FromLpi(Req.Path, ProjErr, Warnings)
            else if SameText(ExtractFileExt(Req.Path), '.lpk') then
              ProjList := TProjectFiles.FromLpk(Req.Path, ProjErr, Warnings)
            else
              ProjList := TProjectFiles.FromDproj(Req.Path, ProjErr, Warnings);
          end
          else
          begin
            if SameText(ExtractFileExt(Req.Path), '.lpg') then
              ProjList := TProjectFiles.FromLpg(Req.Path, ProjErr,
                Warnings, MemberProjs)
            else
              ProjList := TProjectFiles.FromGroupproj(Req.Path, ProjErr,
                Warnings, MemberProjs);
          end;
          try
            Files.AddStrings(ProjList);
          finally
            ProjList.Free;
          end;
          // ignore.txt-Parity zum Verzeichnis-Walk (Review-Gap Par.8):
          // automatisch ermittelte Projektlisten respektieren Req.IgnoreList.
          if (Req.IgnoreList <> nil) and (Files.Count > 0) then
            for var fi := Files.Count - 1 downto 0 do
              if Req.IgnoreList.IsIgnored(Files[fi]) then
                Files.Delete(fi);
          BaseDir := CommonRootOf(Files, Req.Path);
          // Default-IndexRoot = CommonRoot (Review-Gap Par.8): sonst waeren
          // die Cross-Unit-Indizes SCHWAECHER als beim Verzeichnis-Scan
          // (DCCReference-Listen sind oft enger als der Quellbaum) -> neue
          // Unused-/Cross-Unit-FPs. Req.IndexRoot ueberschreibt.
          EffIndexRoot := Req.IndexRoot;
          if EffIndexRoot = '' then
            EffIndexRoot := BaseDir;
          if ProjErr <> '' then
            Findings := MakeSingleErrorList(ProjErr)
          else
          begin
            Findings := AnalyzeProjectFiles(Files, BaseDir, EffIndexRoot, Req);
            // SCA194 NotIncludedInProject + SCA195 UsedButNotInProject:
            // Dateien im Projektordner ohne .dproj-Referenz - 194 = tot,
            // 195 = per uses benutzt (nur nicht projektverwaltet). Scan-
            // uebergreifend (Projektliste vs. Platte), daher hier statt in
            // der gDetectors-Registry. Selbst-Gating auf Profile
            // (DetectorEnabledKinds) + MinSeverity, weil dieser Pfad den
            // ParseLeaks-Post-Filter nicht durchlaeuft; die PER-KIND-
            // Entscheidung faellt in Detect selbst - hier nur "mindestens
            // eines an". Walk-Root = Verzeichnis der Projekt-/Gruppendatei.
            // SkipProjectFileRules gilt auch hier (Nico 2026-12-11): eine
            // neu angelegte, noch ungespeicherte Unit stuende sonst als
            // 'nicht im Projekt' da, obwohl die IDE sie schon fuehrt.
            if (Files.Count > 0) and not Req.SkipProjectFileRules and
               ((uSCAConsts.DetectorEnabledKinds = []) or
                (fkNotIncludedInProject in uSCAConsts.DetectorEnabledKinds) or
                (fkUsedButNotInProject in uSCAConsts.DetectorEnabledKinds)) and
               (Ord(lsHint) <= Ord(uSCAConsts.DetectorMinSeverity)) then
              // Walk-Root = BaseDir (CommonRoot der AUFGELOESTEN Projektliste),
              // NICHT das .dproj-Verzeichnis (Real-World-Scan 2026-07-22:
              // reale Projekte legen die .dproj oft in packages\ und die Units
              // in ..\source\ - ein .dproj-Dir-Walk faende dann fast nichts).
              // BaseDir ist bereits GetFullPath-kanonisch (aus den Files
              // abgeleitet) -> loest zugleich die frueher noetige Req.Path-
              // Kanonisierung. Files.Count>0-Guard: bei leerer Projektliste
              // (0 DCCReferences) NICHT den ganzen Ordner als verwaist melden.
              // Req.Path = .dproj/.groupproj: Detect liest daraus die
              // gleichnamige .dpr/.dpk (uses- bzw. contains-Wurzel des
              // Kompilats); bei .groupproj kommen die Wurzeln stattdessen
              // aus den Member-.dproj (MemberProjs, Review 2026-07-30).
              TNotIncludedInProjectDetector.Detect(
                Files, BaseDir, Findings, Req.IgnoreList, Req.Path,
                MemberProjs);
            // SCA209-212/214-217 Projektdatei-Familie: Designer-Eintraege
            // der .dpr/.dpk gegen .dproj, .pas und .dfm (Konzept_Projekt-
            // FormEintraege, E1 nur Projekt-Scans). Wie SCA194 am Post-
            // Filter vorbei - Profil- und Schwellen-Gating je Fund in
            // Detect. Files.Count>0: ohne aufgeloeste Projektliste ist die
            // .dproj nicht lesbar gewesen, dann schweigt auch diese Familie.
            // SkipProjectFileRules: das Plugin hat ein ungespeichertes
            // Projekt erkannt - die Platte ist nicht der Stand der IDE.
            if (Files.Count > 0) and not Req.SkipProjectFileRules then
              TProjectDesignerRefsDetector.Detect(Req.Path, MemberProjs,
                Findings, Req.IgnoreList);
          end;
          // Warnungen (fehlende Referenzen, Makro-Skips) nicht als Findings
          // (fkFileReadError wuerde Exit-Code 4 erzwingen). v1: NUR Debug-
          // Kanal (OutputDebugString) - ein stderr-Kanal braeuchte einen
          // Warnings-Rueckgabeweg ueber TScanResult (Konzept par.9, offen).
          for W in Warnings do
            DebugTrace('SCA ProjectScope: ' + W);
        finally
          MemberProjs.Free;
          Warnings.Free;
          Files.Free;
        end;
      end;

    ssVcsChanged:
      begin
        // Im INI-Modus die analyser.ini an die VCS-Ermittlung reichen
        // (BaseBranch / Git-Exe / Ignore-Liste) - wie der CLI. Sonst nil
        // (Overload-Default = Auto-Verhalten).
        var VcsSettings: TRepoSettings := nil;
        if Req.ApplyRepoIni then
        begin
          VcsSettings := TRepoSettings.Create;
          // Leer mit Absicht: ohne lesbare INI laeuft die VCS-Ermittlung mit
          // ihren Vorgaben (nil-Verhalten der Overloads) weiter.
          try VcsSettings.Load; except end;
        end;
        try
          if Req.VcsRange <> '' then
            Files := TVcsChanges.GetChangedPasFilesDiff(Req.Path, Req.VcsRange, Info, VcsSettings, Req.Dialect)
          else
            Files := TVcsChanges.GetChangedPasFilesAuto(Req.Path, Info, VcsSettings, Req.Dialect);
          try
            if Files = nil then
              // VCS-Fehler (kein Repo, kein git, Range nicht aufloesbar).
              // Seit G7-1 (2026-08-25) ein REALER Pfad - vorher kam nie
              // nil (G2-4, toter Kontrakt). Leeres Ergebnis statt Crash;
              // Info traegt den Grund fuer den Consumer.
              Findings := TObjectList<TLeakFinding>.Create(True)
            else
              Findings := TStaticAnalyzer2.AnalyzeLeaksFromList(
                            Files, Req.Progress, Req.UsesCheck);
          finally
            Files.Free;   // nil ist fuer .Free unkritisch
          end;
        finally
          VcsSettings.Free;
        end;
        BaseDir := Req.Path;
      end;

    ssSource:
      begin
        // In-Memory: Quelltext in eine Temp-.pas schreiben und den (stabilen,
        // resident-sicheren) Single-File-Pfad fahren -> volle Per-File-
        // Pipeline (AST + source-line Detektoren + Suppression). NICHT der
        // rekursive Pfad (der haengt residente Hosts, siehe G3).
        var Fn := WriteTempSource(Req.Source);
        try
          Findings := TStaticAnalyzer2.AnalyzeLeaks(Fn, Req.UsesCheck);
        finally
          // Leer mit Absicht: eine liegengebliebene Temp-Datei ist kein
          // Grund, die fertigen Funde des In-Memory-Scans zu verwerfen.
          try TFile.Delete(Fn); except end;
        end;
        // Findings tragen den Temp-Pfad; auf den logischen Namen (Req.Path)
        // umstempeln, falls gesetzt (Editor-Lint: Buffer-Name).
        if Req.Path <> '' then
          for var Fnd in Findings do
            Fnd.FileName := Req.Path;
        BaseDir := ExtractFilePath(Req.Path);
      end;

  else
    // ssRecursive (Default)
    Findings := TStaticAnalyzer2.AnalyzeLeaksRecursive(
                  Req.Path, Req.Progress, Req.UsesCheck, Req.IgnoreList);
    BaseDir  := Req.Path;
  end;

  // Baseline (wie der CLI: nach dem Scan, vor Result/Export; Fehler nicht
  // fatal - ein kaputtes Baseline-File soll den Lauf nicht stoppen).
  // UEBERGANG (TBaselineScope Schritt-6-Teilumfang): die Facade kennt
  // weder Projektdatei noch Settings-Objekt, der Zuschnitt kommt deshalb
  // aus den Globals - Modus via ApplyRepoIni/ApplyDetectorThresholds,
  // Wurzel setzt der Host wie bisher. Faellt, sobald TScanRequest einen
  // expliziten Zuschnitt traegt.
  if (Req.BaselinePath <> '') or (Req.WriteBaselinePath <> '') then
  begin
    var BlScope := TBaselineScope.FromGlobals;
    // Ein kaputtes Baseline-File stoppt den Lauf nicht - erschoepfter
    // Stapel/Speicher schon (E3): das Ergebnis waere sonst still ungefiltert.
    // Die Funde gehoeren hier noch niemandem ausser dieser Routine.
    try
      if Req.BaselinePath <> '' then
        try
          TBaseline.Apply(Findings, Req.BaselinePath, BlScope);
        except
          if IsFatalScanException(ExceptObject) then raise;
        end;
      if Req.WriteBaselinePath <> '' then
        try
          TBaseline.Write(Findings, Req.WriteBaselinePath, BlScope);
        except
          if IsFatalScanException(ExceptObject) then raise;
        end;
    except
      FreeAndNil(Findings);
      raise;
    end;
  end;

  Result := TScanResult.Create(Findings, BaseDir, Req.Profile);
  // Kohorten-Stempel: uStaticAnalyzer2 hat ihn soeben fuer DIESEN Scan
  // gesetzt (unter dem Engine-Lock, also race-frei uebernehmbar).
  Result.FConfidenceProps := uSCAConsts.LastScanEvidenceTiering;
  finally
    // Lexer-Sicht des Vorzustands wiederherstellen (s. Sicherung oben).
    LexerIfdefClear;
    gLexerIfdefSkipEnabled      := AlterIfdefSkip;
    gLexerIncludeDefinesEnabled := AlterInclDefines;
    TStaticFiles.ScanDialect    := AlterDialekt;
    for var AltDef in AlteIfdefDefines do
      LexerIfdefAddDefine(AltDef);
    uEngineLock.ReleaseEngineLock;
  end;
end;

class procedure TAnalysisSession.ReleaseTransientCaches;
begin
  // Unter dem Engine-Lock, damit der Hook einem LAUFENDEN Scan nicht die
  // Cache-Waerme stiehlt. Um Speichersicherheit geht es seit 2026-10-14
  // nicht mehr: Clear gibt einen Eintrag nur frei, wenn ihn niemand mehr
  // haelt (Nutzerzaehler je Eintrag, s. TFileTextCache.Clear) - ein
  // Leser mit geliehenen Zeilen (AcquireLines, OwnedByCache=True) behaelt
  // sie bis zu seinem ReleaseLines, auch ueber ein fremdes Clear hinweg.
  //
  // TRY statt blockierendem Acquire: die Aufrufstellen liegen teils auf
  // dem UI-Thread ("Reset all findings" waehrend ein Worker scannt!).
  // Ist der Lock besetzt, wird das Release uebersprungen - verlustfrei:
  // der laufende Scan hat den Cache an seinem START ohnehin geleert,
  // und SEIN Abschluss ruft den Hook erneut.
  if TryAcquireEngineLock then
  try
    uFileTextCache.ReleaseTransientCaches;
  finally
    ReleaseEngineLock;
  end;
end;

class procedure TAnalysisSession.AcquireEngineLock;
begin
  uEngineLock.AcquireEngineLock;
end;

class procedure TAnalysisSession.ReleaseEngineLock;
begin
  uEngineLock.ReleaseEngineLock;
end;

class function TAnalysisSession.TryAcquireEngineLock: Boolean;
begin
  Result := uEngineLock.TryAcquireEngineLock;
end;

{ Convenience }

function ScanRecursive(const APath, AProfile: string): TScanResult;
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
begin
  Req := TScanRequest.Init;
  Req.Path    := APath;
  Req.Profile := AProfile;
  Ses := TAnalysisSession.Create;
  try
    Result := Ses.Run(Req);
  finally
    Ses.Free;
  end;
end;

function AnalyzeSource(const Source, AProfile: string): TScanResult;
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
begin
  Req := TScanRequest.Init;
  Req.Scope   := ssSource;
  Req.Source  := Source;
  Req.Profile := AProfile;
  Ses := TAnalysisSession.Create;
  try
    Result := Ses.Run(Req);
  finally
    Ses.Free;
  end;
end;

function IsKnownProfile(const AProfile: string): Boolean;
// Vergleich mit demselben Comparer wie das Profil-Dictionary des
// Katalogs (TIStringComparer.Ordinal) und demselben Trim wie GetProfile -
// sonst koennte ein Name hier "bekannt" heissen und dort auf alle
// Detektoren zurueckfallen.
// Equals ist an der Klasse protected - deshalb ueber das Interface.
var
  Lookup   : string;
  ProfName : string;
  Cmp      : IEqualityComparer<string>;
begin
  Lookup := Trim(AProfile);
  if Lookup = '' then Exit(True);
  Cmp := TIStringComparer.Ordinal;
  for ProfName in TRuleCatalog.ProfileNames do
    if Cmp.Equals(ProfName, Lookup) then Exit(True);
  Result := False;
end;

function VergleicheProfilnamen(List: TStringList; Index1, Index2: Integer): Integer;
// CompareText: ordinal und ohne Gross-/Kleinschreibung, wie der Katalog
// (TIStringComparer.Ordinal). NICHT TStringList.Sort - das vergleicht
// ueber das Gebietsschema (AnsiCompareText), und die Windows-Wortsortierung
// ueberspringt dabei Bindestriche: die Reihenfolge von 'bugs-only' und
// Co. hinge am Rechner.
begin
  Result := CompareText(List[Index1], List[Index2]);
end;

function KnownProfileNames: TArray<string>;
var
  Namen    : TStringList;
  ProfName : string;
begin
  Namen := TStringList.Create;
  try
    for ProfName in TRuleCatalog.ProfileNames do
      Namen.Add(ProfName);
    Namen.CustomSort(VergleicheProfilnamen);
    Result := Namen.ToStringArray;
  finally
    Namen.Free;
  end;
end;

{ TFixtureFilter }

class function TFixtureFilter.AutoHidesFixtures(
  const AProfile: string): Boolean;
// s. Deklaration. Die Liste ist bewusst kurz und explizit - ein
// "alles ausser strict"-Ansatz haette jedes neue Profil stillschweigend
// zum Filtern gebracht.
begin
  Result := SameText(AProfile, 'default') or
            SameText(AProfile, 'selftest-quiet');
end;

class function TFixtureFilter.Apply(AFindings: TObjectList<TLeakFinding>;
  const ABaseDir: string; ADroppedFiles: TStrings): Integer;
// s. Deklaration. Rueckwaerts durch die Liste, damit das Loeschen die
// noch nicht geprueften Indizes nicht verschiebt.
var
  i : Integer;
begin
  Result := 0;
  if not Assigned(AFindings) then Exit;
  for i := AFindings.Count - 1 downto 0 do
  begin
    // Lesefehler ueberleben jeden Profil-Filter - s. Deklaration.
    if AFindings[i].Kind = fkFileReadError then Continue;
    if not TDetectorUtils.IsTestFixturePath(AFindings[i].FileName,
         ABaseDir) then Continue;
    if Assigned(ADroppedFiles) then
    begin
      ADroppedFiles.Add(ExtractFileName(AFindings[i].FileName));
    end;
    AFindings.Delete(i);
    Inc(Result);
  end;
end;

end.
