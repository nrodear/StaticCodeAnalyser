unit uCrashDiag;

// Auswertbarer Diagnosetext fuer abgefangene Exceptions.
//
// ANLASS (2026-08-04): im Voll-Korpus-Lauf riss genau eine Datei mit einer
// Zugriffsverletzung ab. Die festgehaltene Meldung war NICHT auswertbar:
//
//   'Zugriffsverletzung bei Adresse 0000000000D15F7A in Modul
//    'StaticCodeAnalyser.d12.exe'. Schreiben von Adresse 0000000000DD613C'
//
// Beide Schwaechen sitzen in der RTL (System.SysUtils, CreateAVObject):
//
//  1. Die Adresse ist ABSOLUT. Das Image wird per ASLR bei jedem Start
//     woanders geladen - im PE-Header steht $400000, gemessen wurde
//     $840000. Ohne die Basisadresse GENAU DIESES Laufs laesst sich die
//     Adresse gegen keine Map-Datei aufloesen. Sie ist wertlos.
//
//  2. Der Modulname ist unzuverlaessig. Die RTL nimmt
//     VirtualQuery(Adresse).AllocationBase als Modul-Handle; fuer
//     MEM_FREE-Regionen ist AllocationBase NULL, und
//     GetModuleFileName(NULL) liefert den Namen der EIGENEN Exe. Eine
//     Adresse, die in GAR KEINEM Modul liegt, wird dadurch faelschlich uns
//     zugeschrieben - man jagt einen Fehler im eigenen Code, den es dort
//     nicht gibt.
//
// Describe() haengt deshalb an:
//   * die Exception-KLASSE (die RTL-Message nennt sie nicht),
//   * bei EXTERNEN Exceptions die modulRELATIVE Adresse, gegen eine
//     Detailed-Map aufloesbar. Zwei Einschraenkungen, beide aus
//     Abnahmen gelernt: die absolute Modulbasis steht seit I3
//     (2026-09-20) nicht mehr im Text (ASLR - derselbe Fehler war in
//     zwei Laeufen zwei verschiedene FUNDE), und seit O1 (2026-09-21)
//     entfaellt die Adresse bei GEWORFENEN Exceptions ganz: sie ist
//     zwar je Build konstant, wandert aber mit jedem Neubau, und der
//     Text bildet als SCA006-Meldung die Identitaet eines Fundes.
//     Begruendung an ModuleRelative und in DescribeException,
//   * bei Hardware-Exceptions den NT-Statuscode. Der unterscheidet die
//     Ursachen, die dieselbe Meldung erzeugen koennen - vor allem
//     $C0000005 (echte Zugriffsverletzung) von $C00000FD (Stapel
//     erschoepft, z.B. zu tiefe Parser-Rekursion).
//
// Bewusst KEIN Stack-Trace IM MELDETEXT: der Text bildet die Identitaet
// eines SCA006-Fundes, eine Adressliste darin machte jeden Lauf zu neuen
// Funden. Modulrelative Adresse + Map-Datei leisten das fuer den einen
// Frame, der bei einem echten Absturz zaehlt.
//
// NACHTRAG 2026-10-25 - Diagnose-Stapel (SCA_CRASH_STACK): einer von 22
// Realworld-Volllaeufen (Win64 Release, seriell) lieferte zwei
// SCA006-Lesefehler mit EAccessViolation TIEF IN DER SPEICHERVERWALTUNG
// (DynArraySetLength mit newP=nil, TStringBuilder.Create mit VMT=0) -
// Opfer einer frueheren Heap-Korruption. Der eine Frame nennt dort nur
// den Ort, an dem das Opfer starb, nicht den Weg dorthin. Fuer solche
// Jagden gibt es den abschaltbaren Diagnose-Stapel (Abschnitt unten,
// CrashStackInstall): die Rahmen gehen in eine EIGENE Datei, nie in den
// Meldetext. Ohne die Umgebungsvariable ist er aus und kostet nichts.

interface

uses
  System.SysUtils,
  System.Classes;   // TStrings (LoadSourceLinesDefault)

type
  /// <summary>
  ///   Stapel erschoepft. Alias auf die RTL-Klasse, damit der
  ///   deprecated-Marker an EINER Stelle steht statt an jedem der 13
  ///   Fangpunkte, die einen Stack-Overflow nicht verschlucken duerfen.
  /// </summary>
  /// <remarks>
  ///   Delphi 12 markiert EStackOverflow als deprecated - vermutlich weil
  ///   ein erschoepfter Stapel nicht zuverlaessig behandelbar ist (Windows
  ///   stellt die Guard-Page nicht wieder her, und die RTL hat kein
  ///   Gegenstueck zu _resetstkoflw). GEWORFEN wird die Klasse aber
  ///   weiterhin: System.Internal.ExcUtils bildet ExceptMap[14]
  ///   (reStackOverflow) auf etStackOverflow ab, und System.pas setzt
  ///   STATUS_STACK_OVERFLOW ($C00000FD) auf genau diesen Code. Ein
  ///   Ausweichen auf eine andere Klasse waere heute also schlicht falsch.
  ///
  ///   Sollte die RTL die Klasse eines Tages entfernen, ist der Ersatz eine
  ///   Pruefung von EExternal.ExceptionRecord^.ExceptionCode gegen
  ///   $C00000FD - die Bausteine dafuer stehen in dieser Unit.
  /// </remarks>
  {$WARN SYMBOL_DEPRECATED OFF}
  EStackExhausted = EStackOverflow;
  {$WARN SYMBOL_DEPRECATED ON}

  /// <summary>
  ///   Fehlerinjektion fuer Tests: ein Test haengt eine Prozedur ein, die an
  ///   der benannten Stelle des Scan-Pfads (SCAN_FAULT_*) wirft. Im Produkt
  ///   bleibt der Haken nil; die Aufrufstellen pruefen nur Assigned, ohne
  ///   Allokation.
  /// </summary>
  TScanFaultHook = procedure(const AWhere: string);

const
  /// Stellen fuer GScanFaultHook (nur Tests).
  SCAN_FAULT_DETECTOR      = 'detector';      // je Detektor-Aufruf (RunAllDetectors)
  SCAN_FAULT_INDEX_BUILD   = 'index';         // vor jedem Pre-Index-Build (ParseLeaks)
  SCAN_FAULT_AST_CACHE_ADD = 'astcache.add';  // vor FCache.Add (TAstFileCache.Acquire)
  SCAN_FAULT_TASK_QUEUED   = 'task.queued';   // NACH jedem TTask.Run (RunParallelMainLoop)
  SCAN_FAULT_WORKER_ENTER  = 'worker.enter';  // Worker passiert das E4c-Tor
  SCAN_FAULT_WORKER_REJECT = 'worker.reject'; // Worker findet das E4c-Tor zu

var
  /// Test-Haken, s. TScanFaultHook. Nur aus Tests setzen und danach wieder
  /// auf nil - der Scan ruft ihn aus seinem eigenen Thread.
  GScanFaultHook : TScanFaultHook = nil;

// Entwickler-Diagnose ohne UI-/CLI-Kanal (2026-11-29, Linux-CLI): EINE
// Stelle statt OutputDebugString in jeder Unit. Windows: unveraendert
// OutputDebugString (Debugger/DebugView). POSIX: auf stderr, aber nur wenn
// SCA_DEBUG_TRACE gesetzt ist - sonst bliebe die CLI-Ausgabe dort nicht
// dieselbe wie unter Windows.
procedure DebugTrace(const AText: string);

// Plattform-Kleinhelfer der Linux-CLI (2026-11-29, Nico-Entscheide E5/E6).
// Windows: unveraendert (TEncoding.Default bzw. LowerCase).
// SourceAnsiEncoding: Codepage fuer BOM-lose Quellen, die kein gueltiges
//   UTF-8 sind. POSIX: fest CP-1252 - dieselbe Lesart wie unter einem
//   westeuropaeischen Windows, damit die Funde gleich bleiben (E5).
// FilePathKey: Schluessel fuer Datei-IDENTITAET (Caches). POSIX: der Pfad
//   selbst - das Dateisystem unterscheidet Gross/Klein (E6). Baseline-
//   und Unterdrueckungsschluessel bleiben normalisiert und nutzen das NICHT.
function SourceAnsiEncoding: TEncoding;
function FilePathKey(const APath: string): string;

// Quelltext lesen wie unter Windows (Win64-CLI, Delphi 13) OHNE
// Kodierungsangabe (Linux-Paritaet 2026-12-17). Unter POSIX ist
// TEncoding.Default UTF-8 und WIRFT bei jeder BOM-losen Datei mit einem
// einzigen Nicht-UTF-8-Byte - die Leser mit "Default -> UTF8 -> Unicode"-
// Kette (GUID-Index, SCA198) verloren so jvcl/tests/filler/source/
// JvFillIntf.pas und DirectShow9.pas ganz. Windows: unveraendert der alte
// RTL-Aufruf. Die *Portable-/Decode-Funktionen sind die POSIX-Lesart und
// auf ALLEN Plattformen uebersetzt, damit ein Windows-Test sie gegen die
// RTL pruefen kann (unter Windows ist SourceAnsiEncoding = Default).
//
// Zwei Lesarten, weil die RTL zwei hat:
//  - wie TStrings.LoadFromFile: BOM, sonst SourceAnsiEncoding
//    (DecodeSourceBytes, LoadSourceLines*);
//  - wie TFile.ReadAllText (Delphi 13): BOM, sonst UTF-8, wenn die Bytes
//    gueltiges UTF-8 sind, sonst SourceAnsiEncoding
//    (DecodeSourceBytesUtf8First, ReadSourceText*). Delphi 12 las hier
//    noch BOM-los als ANSI.
function DecodeSourceBytes(const ABytes: TBytes): string;
function DecodeSourceBytesUtf8First(const ABytes: TBytes): string;
function ReadSourceTextPortable(const AFileName: string): string;
function ReadSourceTextDefault(const AFileName: string): string;
procedure LoadSourceLinesPortable(ALines: TStrings; const AFileName: string);
procedure LoadSourceLinesDefault(ALines: TStrings; const AFileName: string);

type
  // Dateinamen unabhaengig von Gross/Klein finden (Linux-Paritaet
  // 2026-12-17). Unter Windows findet FileExists 'ABOUT.dfm' auch als
  // 'ABOUT.DFM'; unter Linux nicht - dort fehlten im jvcl-Korpus 960
  // DFM-Funde (JvDBExplorer, RxDBExplorer: ABOUT.PAS/ABOUT.DFM) und das
  // Include {$I HTMLHLP.INC} neben HtmlHlp.inc (SCA013 HtmlHlp.pas:704).
  //
  // Vergleich wie die NTFS-Kollation: je UTF-16-Einheit in Grossbuchstaben
  // gefaltet ('a'..'z' fest, sonst Char.ToUpper), dann ordinal. Gemessen
  // 2026-12-17: FindFirst liefert auf NTFS genau diese Reihenfolge
  // (D:\git-sca-realworld, 8.671 Verzeichnisse / 82.242 Eintraege, 0
  // Abweichungen).
  TPathCase = class
  public
    // Reihenfolge wie FindFirst auf NTFS; gleiche Faltung -> ordinal
    // (unter Linux koennen 'a.pas' und 'A.pas' nebeneinander liegen).
    class function CompareNames(const A, B: string): Integer; static;
    class function SameName(const A, B: string): Boolean; static;
    // Rein: der Eintrag aus AEntries, der AName ohne Ruecksicht auf
    // Gross/Klein trifft. Exakter Treffer gewinnt, sonst der ordinal
    // kleinste der passenden; '' wenn keiner passt.
    class function PickEntry(const AName: string;
      const AEntries: TArray<string>): string; static;
    // Rein, mit injizierbarem Dateisystem: AExists(Pfad) (Datei ODER
    // Verzeichnis, exakt) und AListDir(Verzeichnis) (Namen ohne Pfad,
    // leer wenn es nicht existiert). Erst exakt, sonst Verzeichnis lesen
    // und vergleichen - auch Verzeichnis-Segmente, Trenner '/' und '\'.
    // '' wenn nichts passt.
    class function ResolveWith(const APath: string;
      const AExists: TFunc<string, Boolean>;
      const AListDir: TFunc<string, TArray<string>>): string; static;
    // Der Pfad in der Schreibweise auf der Platte. Windows: APath
    // UNVERAENDERT (kein Plattenzugriff - das Dateisystem faltet selbst,
    // die Funde behalten die gebildete Schreibweise). POSIX: exakt, sonst
    // case-insensitiv aufgeloest ('\' gilt dort als Trenner); nicht
    // gefunden -> APath. Der Aufrufer prueft die Existenz wie bisher.
    class function OnDisk(const APath: string): string; static;
    // Die POSIX-Lesart von OnDisk auf dem echten Dateisystem - auf allen
    // Plattformen uebersetzt (unter Windows nur von Tests gerufen).
    // Unter Windows ist '\' Trenner wie '/'; unter POSIX wird '\' zu '/'.
    class function ResolveOnFileSystem(const APath: string): string; static;
    // Namen eines Verzeichnisses (ohne '.'/'..'), fuer OnDisk.
    class function ListDirNames(const ADir: string): TArray<string>; static;
  end;

// Prozess-ID fuer prozesseigene Nachbardateien (uRuleCatalog, Review M3).
// Windows: GetCurrentProcessId; POSIX: getpid.
function CurrentProcessId: Cardinal;

type
  // Feste CP-1252-Tabelle fuer die POSIX-Lesart BOM-loser Nicht-UTF-8-
  // Quellen (SourceAnsiEncoding, Review m3): TEncoding.GetEncoding(1252)
  // haengt unter Linux an ICU/iconv - das Ergebnis waere je nach Maschine
  // ein anderes oder eine Ausnahme. Bytes $80..$9F laut Windows-Tabelle
  // (die fuenf undefinierten wie dort auf U+0081 usw.), alle anderen
  // Bytes = gleicher Codepunkt. Rueckweg: nicht abbildbare Zeichen -> '?'
  // (Windows nimmt teils 'best fit', z. B. A-Makron -> 'A'). Auf ALLEN
  // Plattformen uebersetzt, damit ein Windows-Test sie gegen die
  // Systemtabelle pruefen kann.
  TScaCp1252Encoding = class(TEncoding)
  strict protected
    function GetByteCount(Chars: PChar; CharCount: Integer): Integer; overload; override;
    function GetBytes(Chars: PChar; CharCount: Integer; Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetCharCount(Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetChars(Bytes: PByte; ByteCount: Integer; Chars: PChar; CharCount: Integer): Integer; overload; override;
    function GetCodePage: Cardinal; override;
    function GetEncodingName: string; override;
  public
    constructor Create;
    function Clone: TEncoding; override;
    function GetMaxByteCount(CharCount: Integer): Integer; override;
    function GetMaxCharCount(ByteCount: Integer): Integer; override;
    function GetPreamble: TBytes; override;
  end;

/// <summary>
///   True fuer Ausnahmen, die kein Sammelfang des Scan-Pfads verschlucken
///   darf: ein erschoepfter Stapel (EStackExhausted - die Schutzseite fehlt
///   danach) und erschoepfter Speicher bzw. Adressraum (EOutOfMemory).
///   Beide brechen den Scan ab, statt je Datei, Detektor oder Index als
///   Fund oder stiller Ausfall gebucht zu werden (Nico-Entscheid E3,
///   2026-11-14): ein Lauf, dem der Speicher ausging, endet als Abbruch,
///   nicht als lueckenhaftes Ergebnis.
/// </summary>
/// <remarks>
///   Muster an der Fangstelle: 'on E: Exception do begin if
///   IsFatalScanException(E) then raise; ... end' bzw. im nackten except
///   'if IsFatalScanException(ExceptObject) then raise;'. EAbort ist KEIN
///   Fall hiervon - der Abbruch des Nutzers hat eigene Durchreichen.
///   Seit E4c (2026-11-14) ebenso eine gescheiterte Thread-Erzeugung
///   (IsThreadCreationFailure): ohne Speicher/Adressraum fuer den Stapel
///   eines Parallel-Workers lief der Lauf mit Exit 4 und einem
///   Lesefehler-Fund weiter statt mit Exit 99 abzubrechen (E4-Messung:
///   Win32, 28 Worker x 32 MB Stapel-Reserve).
///   Seit S2 (Nico-Entscheid E2, 2026-12-16) zusaetzlich jede Ausnahme, die
///   auf beschaedigten Speicher deutet (IsMemoryCorruptionFault): ein Lauf,
///   der danach weiterrechnet, rechnet auf unbekanntem Speicherzustand.
/// </remarks>
function IsFatalScanException(E: TObject): Boolean;

/// <summary>
///   S2 (2026-12-16): True fuer Ausnahmen, die auf beschaedigten Speicher
///   deuten - EInvalidPointer (Freigabe eines ungueltigen oder schon
///   freigegebenen Zeigers), EPrivilege (privilegierter Befehl: der
///   Befehlszeiger lief in Daten) und eine EAccessViolation, deren
///   ZIELadresse bei oder ueber 64 KB ($10000) liegt.
/// </summary>
/// <remarks>
///   Zugriffe UNTER 64 KB sind nil-Dereferenzen (nil bzw. nil + Feld-
///   Offset): ein gewoehnlicher Programmfehler, der Speicher ist heil - sie
///   bleiben ein Detektorfehler der Datei wie bisher. Eine AV auf einer
///   hohen Adresse dagegen liest oder schreibt durch einen Zeiger, der auf
///   freigegebenen oder ueberschriebenen Speicher zeigt (Anlass: Win64-
///   Dumps 2026-12-16, AV in System.SysGetMem auf schon kaputtem Heap).
///   Zieladresse unter Windows aus ExceptionRecord^.ExceptionInformation[1]
///   (nur mit ExceptionRecord und mindestens zwei Parametern), unter POSIX
///   aus EExternal.AccessAddress (die RTL fuehrt es als LongWord - auf
///   Linux64 sind das die unteren 32 Bit; eine hohe Adresse mit kleinem
///   Rest faellt dann konservativ durch). Ist die Adresse nicht
///   ermittelbar (selbst erzeugte EAccessViolation ohne Satz): False.
/// </remarks>
function IsMemoryCorruptionFault(E: TObject): Boolean;

/// <summary>
///   E4c (Nico-Entscheid 2026-11-14): True fuer die EThread, die
///   TThread.Create wirft, wenn das Betriebssystem keinen Thread anlegen
///   kann (CreateThread scheitert - im Scan praktisch immer am Speicher
///   bzw. Adressraum fuer die Stapel-Reserve). Erkannt an Klasse UND Text:
///   die RTL baut ihn aus SThreadCreateError ('Thread creation error: %s',
///   uebersetzt), verglichen wird mit DEMSELBEN Ressourcentext bis zum
///   Platzhalter. Andere EThread (Start/Suspend-Fehlbedienung) sind
///   Programmfehler und bleiben gewoehnliche Ausnahmen.
/// </summary>
/// <remarks>
///   Review m11: der Text verraet NICHT, warum CreateThread scheiterte -
///   JEDER Fehlschlag zaehlt hier (auch z. B. ERROR_ACCESS_DENIED in einer
///   eingeschraenkten Sandbox) und damit ueber IsMemoryExhaustion als
///   Speicherfall. Bewusst so: im Scan ist der Speicher/Adressraum der
///   einzige praktisch beobachtete Grund, die Folge ist in jedem Fall
///   dieselbe (Abbruch, Exit 99), und der Originaltext samt
///   Betriebssystem-Grund steht unveraendert in stderr und im Scan-Log -
///   nur der Hinweis "64 Bit / eingrenzen / weniger Worker" kann im
///   seltenen Nicht-Speicher-Fall daneben liegen.
/// </remarks>
function IsThreadCreationFailure(E: TObject): Boolean;

/// <summary>
///   E4c: True, wenn E erschoepften Speicher meldet - EOutOfMemory oder eine
///   gescheiterte Thread-Erzeugung. Danach richtet sich, WELCHE Meldung der
///   Anwender sieht (E2: Speicher-Abbruch mit Ausweg 64 Bit bzw. Eingrenzen)
///   - IsFatalScanException entscheidet nur, OB abgebrochen wird.
/// </summary>
function IsMemoryExhaustion(E: TObject): Boolean;

/// <summary>
///   Exception-Klasse und Meldung, bei EXTERNEN Exceptions zusaetzlich
///   NT-Statuscode und - soweit ermittelbar - die modulrelative
///   Fehleradresse. Eine im Code geworfene Exception bekommt KEINE
///   Adresse: sie wandert bei jedem Bau, und dieser Text bildet die
///   Identitaet eines SCA006-Fundes (s. Rumpf).
///   Nie leer, nie werfend: diese Funktion laeuft in Fehlerpfaden und
///   darf den Fehler nicht ersetzen.
/// </summary>
function DescribeException(E: Exception): string;

/// <summary>
///   Basisadresse des Moduls, gegen das DescribeException eine
///   Fehleradresse einordnet: das HInstance DIESER Unit, mit
///   Laufzeitpaketen also die SCA.Engine-BPL, nicht die Exe. Fuer Tests,
///   die kuenstliche Adressen relativ zu genau dieser Basis bauen; @Routine
///   zeigt mit Paketen auf einen Sprungstub der Exe und taugt dafuer nicht.
/// </summary>
function CrashDiagModuleBase: UIntPtr;

// ---------------------------------------------------------------------------
// Diagnose-Stapel (SCA_CRASH_STACK, 2026-10-25)
// ---------------------------------------------------------------------------
// Eingeschaltet nur, wenn die Standalone-Exe beim Start
// CrashStackInstallFromEnv ruft UND die Umgebungsvariable gesetzt ist
// (1 = Datei <Exe ohne Endung>.crashstack.log neben der Exe, sonst ein
// Dateipfad). Dann haengen zwei Haken:
//
//  * Exception.GetExceptionStackInfoProc (System.SysUtils). Die RTL ruft
//    ihn in Exception.RaisingException: bei einem raise VOR dem
//    eigentlichen Ausloesen, bei einer Hardware-Ausnahme (AV) beim
//    Erzeugen des Exception-Objekts - in beiden Faellen noch auf dem
//    Stapel des Fehlers. Der Haken haelt bis zu 62 Ruecksprungadressen
//    fest (RtlCaptureStackBackTrace; auf Win64 tabellengestuetzt und
//    damit auch durch den Ausnahme-Dispatcher hindurch vollstaendig).
//    Speicher kommt vom Prozess-Heap des Betriebssystems, NICHT vom
//    Delphi-Speichermanager - genau der kann im Jagdfall kaputt sein.
//  * ein Vectored Exception Handler als Rueckfall. Fuer EHeapException
//    (EOutOfMemory, EInvalidPointer - z.B. ein von FastMM-FullDebugMode
//    erkannter Blockschaden) ruft die RTL den Haken absichtlich NICHT
//    (EHeapException.RaisingException); der VEH merkt sich die Rahmen
//    der LETZTEN Ausnahme je Thread.
//
// CrashStackReport schreibt an den Fangpunkten (Detektor, Parser,
// Top-Level der CLI) Ort, Datei, DescribeException und die Rahmen als
// 'Modul+$RVA' in die Diagnosedatei. tools/map_resolve.py loest sie gegen
// die Detailed-Map (DCC_MapFile=3) zu Unit/Routine/Zeile auf.
//
// Grenzen: Win32 laeuft der Stapelgang ueber die EBP-Kette - ohne
// Stack-Frames (Release) bricht er frueh ab; massgeblich ist Win64. Bei
// erschoepftem Stapel ($C00000FD) wird nichts erfasst - der Unwinder
// braucht selbst Stapel, ein Doppelfehler beendete den Prozess.

const
  /// Umgebungsvariable, die den Diagnose-Stapel einschaltet.
  CRASH_STACK_ENV = 'SCA_CRASH_STACK';

/// <summary>
///   Pfad der Diagnosedatei zu einem Wert von SCA_CRASH_STACK. Leer, '0',
///   'off', 'false', 'nein' -> '' (aus). '1', 'on', 'true', 'ja' ->
///   AExeName mit Endung '.crashstack.log'. Jeder andere Wert ist selbst
///   der Dateipfad (unveraendert, nicht expandiert). Rein, ohne Seiteneffekt.
/// </summary>
function CrashStackLogPathFor(const AEnvValue, AExeName: string): string;

/// <summary>
///   Eine Rahmenzeile: '  ' + ALabel + ' $' + absolute Adresse (volle
///   Zeigerbreite) + ' ' + AModule + '+$' + RVA. Ohne Modul (AModule leer
///   oder Adresse unter AModuleBase) steht ' ?' statt Modul+RVA. Rein.
/// </summary>
function FormatStackFrame(const ALabel: string; AAddr: UIntPtr;
  const AModule: string; AModuleBase: UIntPtr): string;

/// <summary>
///   Haengt die Haken ein und schreibt den Kopf (Exe, Modulbasis,
///   Bildgroesse) in ALogFile. Zweiter Aufruf ohne Uninstall: wirkungslos.
///   Nur beim Start aufrufen - nicht threadsicher gegen laufende Scans.
/// </summary>
procedure CrashStackInstall(const ALogFile: string);

/// <summary>
///   Liest SCA_CRASH_STACK und ruft bei gesetztem Wert CrashStackInstall.
///   Ergebnis: der (expandierte) Pfad der Diagnosedatei, '' wenn aus.
/// </summary>
function CrashStackInstallFromEnv: string;

/// <summary>
///   Haengt den Erfassungs-Haken und den VEH wieder aus. Text- und
///   Aufraeum-Haken bleiben: Exception-Objekte aus der aktiven Zeit
///   tragen noch einen Block dieser Unit und muessen ihn freigeben koennen.
/// </summary>
procedure CrashStackUninstall;

function CrashStackActive: Boolean;

/// <summary>
///   Die beim Ausloesen von E erfassten Ruecksprungadressen; leer, wenn E
///   keinen Block dieser Unit traegt (Diagnose aus, EHeapException, nil).
/// </summary>
function CrashStackFrames(E: Exception): TArray<Pointer>;

/// <summary>
///   Ausloeseadresse aus dem Block von E (ExceptionAddress des Satzes:
///   bei einer AV der fehlerhafte Befehl, bei raise die raise-Stelle);
///   nil ohne Block.
/// </summary>
function CrashStackFault(E: Exception): Pointer;

/// <summary>
///   Schreibt Ort, Datei, DescribeException(E) und die Rahmen in die
///   Diagnosedatei. Ohne aktiven Diagnose-Stapel sofort zurueck. Nie
///   werfend, threadsicher. Im except-Block aufrufen (ExceptAddr).
/// </summary>
procedure CrashStackReport(const AWhere, AFileName: string; E: Exception);

// ---------------------------------------------------------------------------
// FailFast bei Heap-Korruption (S1, 2026-12-16)
// ---------------------------------------------------------------------------
// ANLASS: Win64-Dumps eines sporadischen CLI-Absturzes. Der Heap war schon
// kaputt; ein Detektor warf eine AV, RunAllDetectors fing sie, und
// DescribeException brauchte Speicher -> AV in System.SysGetMem+$5E. Jede
// neue Ausnahme braucht wieder Heap (Exception-Objekt, Meldetext): 6130
// verschachtelte Ausnahmen bis zum Stapelende, am Ende ein nichtssagendes
// $C0000005 - der Dump zeigte den LETZTEN Fehler, nicht den ersten.
//
// Abhilfe: ein IMMER installierter Vectored Exception Handler (getrennt vom
// Diagnose-Stapel oben, beide arbeiten nebeneinander), der den Prozess beim
// ERSTEN Anzeichen beendet - eine Zeile auf stderr, dann
// RaiseFailFastException: Windows Error Reporting schreibt den Dump genau
// dieses Fehlers (LocalDumps), kein Handler des Programms laeuft mehr.
// Ausloeser:
//   1. eine Hardware-Ausnahme (NT-Status mit Schwere 'Fehler') IN der
//      Speicherverwaltung selbst (GetMem/FreeMem/ReallocMem/AllocMem des
//      installierten Speichermanagers bzw. System.Sys*) - dort gibt es
//      keinen harmlosen Fall, der Heap ist kaputt (IsHeapManagerFault);
//   2. eine Lawine: mehr als FAILFAST_AVALANCHE_LIMIT Hardware-Ausnahmen
//      auf EINEM Thread innerhalb von FAILFAST_AVALANCHE_WINDOW_MS
//      (FailFastAvalancheStep) - die Verschachtelung oben, auch wenn ihr
//      Ort nicht in der Speicherverwaltung liegt.
// Nie: Stapelueberlauf ($C00000FD - s. Diagnose-Stapel), Delphi-raise
// ($0EEDFADE, Schwere 0), Software-Codes mit Kunden-Bit (C++ $E06D7363).
//
// Nur SCA.CLI.exe und StaticCodeAnalyser.d12.exe installieren ihn (Nico-
// Entscheid E1), NICHT das IDE-Plugin: in bds.exe gehoert der Prozess der
// IDE. Abschaltbar fuer Notfaelle mit SCA_NO_FAILFAST=1. Der Handler
// benutzt KEINEN Delphi-Heap (kein string, kein Format, kein Exception-
// Objekt): die Zeile entsteht in einem Puffer auf dem Stapel.

const
  /// Umgebungsvariable, die den FailFast-Handler abschaltet (1/on/true/ja).
  FAILFAST_DISABLE_ENV         = 'SCA_NO_FAILFAST';
  FAILFAST_AVALANCHE_LIMIT     = 50;     // Ausnahmen je Thread ...
  FAILFAST_AVALANCHE_WINDOW_MS = 1000;   // ... innerhalb dieses Fensters
  FAILFAST_REASON_HEAP         = 1;      // Ausloeser 1 (Speicherverwaltung)
  FAILFAST_REASON_AVALANCHE    = 2;      // Ausloeser 2 (Lawine)
  FAILFAST_LINE_MAX            = 512;

type
  /// Zaehlerstand der Lawinen-Erkennung (je Thread eine Instanz).
  TFailFastAvalanche = record
    WindowStart : UInt64;    // Zeit (ms) der ersten Ausnahme im Fenster
    Count       : Integer;   // Ausnahmen seit WindowStart
  end;

  /// Zeilenpuffer des Handlers (ASCII, ohne Heap).
  TFailFastLine = array[0..FAILFAST_LINE_MAX - 1] of AnsiChar;

/// <summary>
///   True fuer NT-Statuscodes, die der FailFast-Handler zaehlt bzw.
///   prueft: Schwere 'Fehler' ($C...) ohne Kunden-Bit, ausser
///   STATUS_STACK_OVERFLOW. Rein.
/// </summary>
function FailFastCountsCode(ACode: Cardinal): Boolean;

/// <summary>
///   Ein Schritt der Lawinen-Erkennung zur Zeit ANowMs (Millisekunden,
///   monoton - im Handler GetTickCount64, in Tests frei gewaehlt). Liegt
///   ANowMs nicht mehr im Fenster der ersten gezaehlten Ausnahme, beginnt
///   ein neues. True, sobald es mehr als FAILFAST_AVALANCHE_LIMIT
///   Ausnahmen enthaelt. Rein, ohne Heap.
/// </summary>
function FailFastAvalancheStep(var AState: TFailFastAvalanche;
  ANowMs: UInt64): Boolean;

/// <summary>
///   True, wenn AAddr (Adresse des fehlerhaften Befehls) in einer Routine
///   der Speicherverwaltung liegt: GetMem/FreeMem/ReallocMem/AllocMem des
///   installierten Speichermanagers und System.SysGetMem/SysFreeMem/
///   SysReallocMem/SysAllocMem. Win64 genau ueber die Unwind-Tabelle
///   (RtlLookupFunctionEntry: Beginn der Routine, die AAddr enthaelt), Win32
///   genaehert (Fenster von $400 Byte ab dem Einsprung, s. Rumpf). POSIX:
///   immer False. Ohne Heap.
/// </summary>
function IsHeapManagerFault(AAddr: Pointer): Boolean;

/// <summary>
///   True, wenn ein Wert von SCA_NO_FAILFAST den Handler abschaltet ('1',
///   'on', 'true', 'ja'; Gross/Klein egal). Rein.
/// </summary>
function FailFastDisabledBy(const AEnvValue: string): Boolean;

/// <summary>
///   Baut die stderr-Zeile des Handlers in ALine (ASCII, mit CRLF) und
///   liefert ihre Laenge. AModuleName: Dateiname des Moduls (nil = '?'),
///   Nicht-ASCII-Zeichen werden '?'. Rein, ohne Heap.
/// </summary>
function FailFastBuildLine(AReason: Integer; ACode: Cardinal;
  AModuleName: PWideChar; ARva: UIntPtr; var ALine: TFailFastLine): Integer;

/// <summary>
///   Installiert den FailFast-Handler (nur Windows; idempotent).
/// </summary>
procedure FailFastInstall;

/// <summary>
///   Installiert den Handler, ausser SCA_NO_FAILFAST schaltet ihn ab.
///   True = installiert. POSIX: False.
/// </summary>
function FailFastInstallFromEnv: Boolean;

procedure FailFastUninstall;

function FailFastActive: Boolean;

implementation

uses
  // EThread (System.Classes, seit 2026-12-17 im interface-uses) und
  // SThreadCreateError (IsThreadCreationFailure, E4c) - VOR
  // Winapi.Windows, damit dessen Bezeichner hier weiter gewinnen.
  // System.IOUtils: TFile.ReadAllBytes/ReadAllText (ReadSourceText*);
  // System.Character: Char.ToUpper (TPathCase).
  System.RTLConsts, System.IOUtils, System.Character
  {$IFDEF MSWINDOWS},{$ENDIF}
  // PImageDosHeader/PImageNtHeaders + Signaturen (OwnImageSize). Die
  // Unit ist ohnehin Windows-gebunden (ExceptionRecord ist 'platform').
  // POSIX (Linux-CLI): ohne Winapi; Diagnose-Stapel dort aus.
  {$IFDEF MSWINDOWS}Winapi.Windows{$ENDIF};

// Groesse des eigenen Moduls aus dem eigenen PE-Header. Kein API-Call,
// keine Allokation - nur zwei Lesezugriffe auf garantiert gemappte
// Seiten des eigenen Images; im Crash-Kontext genau richtig.
function OwnImageSize: UIntPtr;
{$IFDEF MSWINDOWS}
var
  Dos : PImageDosHeader;
  Nt  : PImageNtHeaders;
begin
  Dos := PImageDosHeader(HInstance);
  if Dos^.e_magic <> IMAGE_DOS_SIGNATURE then Exit(0);
  Nt := PImageNtHeaders(UIntPtr(HInstance) + UIntPtr(Dos^._lfanew));
  if Nt^.Signature <> IMAGE_NT_SIGNATURE then Exit(0);
  Result := Nt^.OptionalHeader.SizeOfImage;
end;
{$ELSE}
begin
  // POSIX: kein PE-Header - Bildgroesse unbekannt (AddressInfo nennt dann
  // nur die modulrelative Adresse).
  Result := 0;
end;
{$ENDIF}

function AddressInfo(AAddr: Pointer): string;
var
  Base : UIntPtr;
  Addr : UIntPtr;
  Size : UIntPtr;
begin
  Result := '';
  if not Assigned(AAddr) then Exit;
  Base := UIntPtr(HInstance);
  Addr := UIntPtr(AAddr);
  Size := OwnImageSize;
  // Ausserhalb von [Base, Base+SizeOfImage) kann die Adresse nicht zu
  // DIESEM Modul gehoeren. Die erste Fassung pruefte nur die
  // UNTERGRENZE - eine Adresse in ntdll oder einer BPL (laedt oberhalb)
  // wurde als 'modulrelativ' ZUM EIGENEN MODUL ausgegeben: exakt die
  // Fehlattribution, die diese Unit der RTL vorwirft. Basis trotzdem
  // nennen - der Leser sieht sofort, dass eine RTL-Modulangabe nicht
  // stimmen kann.
  // I3 (2026-09-20): Die Modulbasis steht NICHT MEHR im Text. Sie ist
  // die einzige laufabhaengige Zahl hier (ASLR laedt das Modul bei
  // jedem Start woandershin), und dieser Text wird zum MELDETEXT eines
  // Fundes: SCA006 traegt ihn eins zu eins. Zahlen im Meldetext sind
  // Teil der Fund-Identitaet - mit der Basis darin war derselbe Fehler
  // in zwei Laeufen zwei verschiedene Funde. Beleg: die G-Abnahme
  // (20.09.) zeigte drei SCA006-Funde als Drop+Add-Paar, allein weil
  // '$370000' zu '$960000' geworden war; Baselines und Byte-A/B
  // konnten diese Funde nie halten.
  //
  // Der DIAGNOSTISCHE Wert bleibt: aufloesbar gegen eine Detailed-Map
  // ist ohnehin nur die modulRELATIVE Adresse, und die steht weiter da
  // (ebenso die Bildgroesse - auch sie ist je Build konstant).
  // NACHTRAG O1 (2026-09-21): "je Build konstant" hat sich als zu
  // schwach erwiesen - ueber zwei Builds wandert auch sie, und die
  // N-Abnahme zeigte dadurch 2 Drops + 2 Adds je Lazarus-Lauf. Diese
  // Funktion ist unveraendert, aber ihr Aufrufer ruft sie nur noch
  // fuer EExternal; bei geworfenen Exceptions gibt es gar keine
  // Adresse mehr im Text. Fuer die
  // beiden Ausserhalb-Faelle gibt es keine deterministische Zahl: die
  // Adresse gehoert dann einem FREMDEN Modul, dessen Lage ebenfalls
  // ASLR bestimmt. Dort zaehlt die Aussage, nicht der Zahlenwert.
  if Addr < Base then
    Result := ' [Adresse liegt DARUNTER (unter der Modulbasis) - nicht dieses Modul]'
  else if (Size > 0) and (Addr >= Base + Size) then
    Result := Format(' [Bildgroesse $%x, Adresse liegt DARUEBER - nicht dieses Modul]',
                     [Size])
  else
    Result := Format(' [modulrelativ $%x]', [Addr - Base]);
end;

// EExternal.ExceptionRecord ist als 'platform' markiert (Windows-only).
// Der Bestand klammert solche Zugriffe mit dem WARN-Schalter - hier
// genauso, statt die Warnung projektweit abzuschalten.
function StatusInfo(E: Exception): string;
begin
  Result := '';
  if not (E is EExternal) then Exit;
  {$IFDEF MSWINDOWS}
  {$WARN SYMBOL_PLATFORM OFF}
  if not Assigned(EExternal(E).ExceptionRecord) then Exit;
  Result := Format(' [NT-Status $%.8x]',
                   [EExternal(E).ExceptionRecord^.ExceptionCode]);
  {$WARN SYMBOL_PLATFORM ON}
  {$ENDIF}
end;

function FaultAddress(E: Exception): Pointer;
begin
  // Bei Hardware-Exceptions ist die Adresse im ExceptionRecord die des
  // fehlerhaften Befehls - genau die, die auch in der RTL-Message steht.
  // Sonst die Ausloeseadresse des laufenden Handlers; ausserhalb eines
  // except-Blocks liefert ExceptAddr nil, was AddressInfo abfaengt.
  {$IFDEF MSWINDOWS}
  {$WARN SYMBOL_PLATFORM OFF}
  if (E is EExternal) and Assigned(EExternal(E).ExceptionRecord) then
    Result := EExternal(E).ExceptionRecord^.ExceptionAddress
  else
    Result := ExceptAddr;
  {$WARN SYMBOL_PLATFORM ON}
  {$ELSE}
  Result := ExceptAddr;
  {$ENDIF}
end;

function CrashDiagModuleBase: UIntPtr;
begin
  Result := UIntPtr(HInstance);
end;

{$IFNDEF MSWINDOWS}
var
  GAnsi1252  : TEncoding = nil;   // in initialization angelegt
  GTraceLock : TObject = nil;     // serialisiert DebugTrace (Review m9)

// getpid selbst deklariert statt Posix.Unistd in den uses: die Unit bringt
// viele kurze Namen mit (sleep, pipe, ...), die sonst die Namensaufloesung
// des gemeinsamen Codes hier veraendern koennten. VORBEHALT: ungeprueft.
function sca_getpid: Integer; cdecl; external 'libc.so.6' name 'getpid';
{$ENDIF}

procedure DebugTrace(const AText: string);
begin
  {$IFDEF MSWINDOWS}
  OutputDebugString(PChar(AText));
  {$ELSE}
  if System.SysUtils.GetEnvironmentVariable('SCA_DEBUG_TRACE') = '' then
    Exit;
  // Scan-Worker schreiben parallel - ohne Sperre verschraenken sich die
  // Zeilen auf stderr (Review m9).
  if GTraceLock = nil then
    WriteLn(ErrOutput, AText)
  else
  begin
    TMonitor.Enter(GTraceLock);
    try
      WriteLn(ErrOutput, AText);
    finally
      TMonitor.Exit(GTraceLock);
    end;
  end;
  {$ENDIF}
end;

function SourceAnsiEncoding: TEncoding;
begin
  {$IFDEF MSWINDOWS}
  Result := TEncoding.Default;
  {$ELSE}
  Result := GAnsi1252;
  {$ENDIF}
end;

function FilePathKey(const APath: string): string;
begin
  {$IFDEF MSWINDOWS}
  Result := LowerCase(APath);
  {$ELSE}
  Result := APath;
  {$ENDIF}
end;

function DecodeSourceBytes(const ABytes: TBytes): string;
// Dieselben zwei Schritte wie TStrings.LoadFromStream(.., nil) und
// TFile.ReadAllText ohne Kodierung: GetBufferEncoding erkennt die BOM
// (UTF-8, UTF-16 LE/BE) und liefert sonst den Default - hier
// SourceAnsiEncoding statt TEncoding.Default. Eine UTF-8-BOM mit
// kaputtem Inhalt wirft EEncodingError wie die RTL-Aufrufe.
var
  Enc    : TEncoding;
  BomLen : Integer;
begin
  Enc := nil;
  BomLen := TEncoding.GetBufferEncoding(ABytes, Enc, SourceAnsiEncoding);
  Result := Enc.GetString(ABytes, BomLen, Length(ABytes) - BomLen);
end;

function DecodeSourceBytesUtf8First(const ABytes: TBytes): string;
// TFile.DoReadAllText (Delphi 13): Default der BOM-Suche ist UTF-8; sind
// die Bytes ohne BOM kein gueltiges UTF-8, dann ANSI - hier
// SourceAnsiEncoding.
var
  Enc    : TEncoding;
  BomLen : Integer;
begin
  Enc := nil;
  BomLen := TEncoding.GetBufferEncoding(ABytes, Enc, TEncoding.UTF8);
  if (BomLen = 0) and (Enc = TEncoding.UTF8) and
     not Enc.IsBufferValid(ABytes) then
    Enc := SourceAnsiEncoding;
  Result := Enc.GetString(ABytes, BomLen, Length(ABytes) - BomLen);
end;

function ReadSourceTextPortable(const AFileName: string): string;
begin
  Result := DecodeSourceBytesUtf8First(TFile.ReadAllBytes(AFileName));
end;

procedure LoadSourceLinesPortable(ALines: TStrings; const AFileName: string);
begin
  ALines.Text := DecodeSourceBytes(TFile.ReadAllBytes(AFileName));
end;

function ReadSourceTextDefault(const AFileName: string): string;
begin
  {$IFDEF MSWINDOWS}
  Result := TFile.ReadAllText(AFileName);
  {$ELSE}
  Result := ReadSourceTextPortable(AFileName);
  {$ENDIF}
end;

procedure LoadSourceLinesDefault(ALines: TStrings; const AFileName: string);
begin
  {$IFDEF MSWINDOWS}
  ALines.LoadFromFile(AFileName);
  {$ELSE}
  LoadSourceLinesPortable(ALines, AFileName);
  {$ENDIF}
end;

{ TPathCase }

function FoldUnit(C: Char): Word; inline;
// Eine UTF-16-Einheit gefaltet wie die NTFS-Upcase-Tabelle. ASCII fest
// (Ord(C) < $80 - nie gegen Char-Literale >= #128 vergleichen), der Rest
// ueber Char.ToUpper; Surrogate bleiben, wie sie sind.
begin
  if (C >= 'a') and (C <= 'z') then
    Result := Ord(C) - 32
  else if (Ord(C) < $80) or ((Ord(C) >= $D800) and (Ord(C) <= $DFFF)) then
    Result := Ord(C)
  else
    Result := Ord(C.ToUpper);
end;

class function TPathCase.CompareNames(const A, B: string): Integer;
var
  i, N   : Integer;
  FA, FB : Word;
begin
  N := Length(A);
  if Length(B) < N then N := Length(B);
  for i := 1 to N do
  begin
    FA := FoldUnit(A[i]);
    FB := FoldUnit(B[i]);
    if FA <> FB then
      Exit(Integer(FA) - Integer(FB));
  end;
  Result := Length(A) - Length(B);
  if Result = 0 then
    Result := CompareStr(A, B);
end;

class function TPathCase.SameName(const A, B: string): Boolean;
var
  i : Integer;
begin
  if Length(A) <> Length(B) then Exit(False);
  for i := 1 to Length(A) do
    if FoldUnit(A[i]) <> FoldUnit(B[i]) then Exit(False);
  Result := True;
end;

class function TPathCase.PickEntry(const AName: string;
  const AEntries: TArray<string>): string;
var
  E : string;
begin
  Result := '';
  if AName = '' then Exit;
  for E in AEntries do
  begin
    if E = AName then Exit(E);
    if SameName(E, AName) and ((Result = '') or (CompareStr(E, Result) < 0)) then
      Result := E;
  end;
end;

class function TPathCase.ResolveWith(const APath: string;
  const AExists: TFunc<string, Boolean>;
  const AListDir: TFunc<string, TArray<string>>): string;
var
  P       : Integer;
  Dir     : string;
  Name    : string;
  RealDir : string;
  Hit     : string;
begin
  Result := '';
  if APath = '' then Exit;
  if AExists(APath) then Exit(APath);
  P := LastDelimiter('/\', APath);
  // Kein Verzeichnisteil oder Wurzel ('/x'): nichts weiter aufzuloesen.
  if P <= 1 then Exit;
  Dir  := Copy(APath, 1, P - 1);
  Name := Copy(APath, P + 1, MaxInt);
  if Name = '' then Exit;
  // Verzeichnis selbst exakt da? Sonst rekursiv aufloesen - jede Ebene
  // kuerzt den Pfad, die Rekursion endet an der Wurzel.
  if AExists(Dir) then
    RealDir := Dir
  else
    RealDir := ResolveWith(Dir, AExists, AListDir);
  if RealDir = '' then Exit;
  Hit := PickEntry(Name, AListDir(RealDir));
  if Hit = '' then Exit;
  Result := RealDir + APath[P] + Hit;
end;

class function TPathCase.ListDirNames(const ADir: string): TArray<string>;
// '*' statt '*.*' (POSIX: '*.*' trifft nur Namen MIT Punkt, L19).
var
  SR    : TSearchRec;
  Names : TStringList;
begin
  Result := nil;
  Names := TStringList.Create;
  try
    if FindFirst(IncludeTrailingPathDelimiter(ADir) + '*', faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Name <> '.') and (SR.Name <> '..') then
          Names.Add(SR.Name);
      until FindNext(SR) <> 0;
    finally
      System.SysUtils.FindClose(SR);   // nicht Winapi.Windows.FindClose(THandle)
    end;
    Result := Names.ToStringArray;
  finally
    Names.Free;
  end;
end;

class function TPathCase.ResolveOnFileSystem(const APath: string): string;
var
  P : string;
begin
  Result := APath;
  if APath = '' then Exit;
  {$IFDEF MSWINDOWS}
  P := APath;
  {$ELSE}
  P := StringReplace(APath, '\', '/', [rfReplaceAll]);
  {$ENDIF}
  P := ResolveWith(P,
    function(S: string): Boolean
    begin
      Result := FileExists(S) or DirectoryExists(S);
    end,
    function(S: string): TArray<string>
    begin
      Result := TPathCase.ListDirNames(S);
    end);
  if P <> '' then
    Result := P;
end;

class function TPathCase.OnDisk(const APath: string): string;
begin
  {$IFDEF MSWINDOWS}
  Result := APath;
  {$ELSE}
  Result := ResolveOnFileSystem(APath);
  {$ENDIF}
end;

function CurrentProcessId: Cardinal;
begin
  {$IFDEF MSWINDOWS}
  Result := GetCurrentProcessId;
  {$ELSE}
  Result := Cardinal(sca_getpid);
  {$ENDIF}
end;

{ TScaCp1252Encoding }

const
  // Windows-1252, Bytes $80..$9F; die undefinierten 81/8D/8F/90/9D wie
  // unter Windows auf denselben C1-Codepunkt.
  CP1252_HIGH : array[$80..$9F] of Word = (
    $20AC, $0081, $201A, $0192, $201E, $2026, $2020, $2021,
    $02C6, $2030, $0160, $2039, $0152, $008D, $017D, $008F,
    $0090, $2018, $2019, $201C, $201D, $2022, $2013, $2014,
    $02DC, $2122, $0161, $203A, $0153, $009D, $017E, $0178);

function Cp1252ByteToChar(AByte: Byte): Char;
begin
  if (AByte >= $80) and (AByte <= $9F) then
    Result := Char(CP1252_HIGH[AByte])
  else
    Result := Char(Word(AByte));
end;

function Cp1252CharToByte(AChar: Char): Byte;
var
  B : Byte;
begin
  // Ord vergleichen, nie Zeichenliterale ab #128 (HIGHCHARUNICODE OFF).
  if (Ord(AChar) < $80) or ((Ord(AChar) >= $A0) and (Ord(AChar) <= $FF)) then
    Exit(Byte(Ord(AChar)));
  for B := Low(CP1252_HIGH) to High(CP1252_HIGH) do
    if CP1252_HIGH[B] = Ord(AChar) then
      Exit(B);
  Result := Ord('?');
end;

constructor TScaCp1252Encoding.Create;
begin
  inherited Create;
  FIsSingleByte := True;
  FMaxCharSize  := 1;
end;

function TScaCp1252Encoding.Clone: TEncoding;
begin
  Result := TScaCp1252Encoding.Create;
end;

function TScaCp1252Encoding.GetByteCount(Chars: PChar; CharCount: Integer): Integer;
begin
  Result := CharCount;
end;

function TScaCp1252Encoding.GetBytes(Chars: PChar; CharCount: Integer;
  Bytes: PByte; ByteCount: Integer): Integer;
var
  i : Integer;
begin
  Result := CharCount;
  if Result > ByteCount then
    Result := ByteCount;
  for i := 0 to Result - 1 do
    Bytes[i] := Cp1252CharToByte(Chars[i]);
end;

function TScaCp1252Encoding.GetCharCount(Bytes: PByte; ByteCount: Integer): Integer;
begin
  Result := ByteCount;
end;

function TScaCp1252Encoding.GetChars(Bytes: PByte; ByteCount: Integer;
  Chars: PChar; CharCount: Integer): Integer;
var
  i : Integer;
begin
  Result := ByteCount;
  if Result > CharCount then
    Result := CharCount;
  for i := 0 to Result - 1 do
    Chars[i] := Cp1252ByteToChar(Bytes[i]);
end;

function TScaCp1252Encoding.GetCodePage: Cardinal;
begin
  Result := 1252;
end;

function TScaCp1252Encoding.GetEncodingName: string;
begin
  Result := 'windows-1252';
end;

function TScaCp1252Encoding.GetMaxByteCount(CharCount: Integer): Integer;
begin
  Result := CharCount + 1;
end;

function TScaCp1252Encoding.GetMaxCharCount(ByteCount: Integer): Integer;
begin
  Result := ByteCount;
end;

function TScaCp1252Encoding.GetPreamble: TBytes;
begin
  Result := nil;
end;

function IsFatalScanException(E: TObject): Boolean;
begin
  // Beide Klassen stammen von Exception ab; 'is' ist nil-sicher (nil -> False).
  Result := (E is EStackExhausted) or (E is EOutOfMemory)
    or IsThreadCreationFailure(E)    // E4c
    or IsMemoryCorruptionFault(E);   // S2
end;

const
  // Unterste 64 KB: unter Windows nie gemappt (Null-Seiten-Schutz), unter
  // Linux per vm.mmap_min_addr ebenso. Ein Zugriff darunter ist nil bzw.
  // nil + Feld-Offset, kein Zeiger in beschaedigten Speicher.
  AV_NULL_REGION_END = UIntPtr($10000);

// Zieladresse einer Zugriffsverletzung (gelesen/geschrieben/ausgefuehrt);
// False, wenn sie sich nicht ermitteln laesst.
function AccessViolationTarget(E: TObject; out AAddr: UIntPtr): Boolean;
begin
  Result := False;
  AAddr := 0;
  if not (E is EAccessViolation) then Exit;
  {$IFDEF MSWINDOWS}
  {$WARN SYMBOL_PLATFORM OFF}
  // ExceptionInformation[0] = Zugriffsart, [1] = Zieladresse (AV und
  // In-Page-Fehler gleich). Eine im Code erzeugte EAccessViolation hat
  // keinen Satz.
  if not Assigned(EExternal(E).ExceptionRecord) then Exit;
  if EExternal(E).ExceptionRecord^.NumberParameters < 2 then Exit;
  AAddr := UIntPtr(EExternal(E).ExceptionRecord^.ExceptionInformation[1]);
  Result := True;
  {$WARN SYMBOL_PLATFORM ON}
  {$ELSE}
  {$IF defined(LINUX) or defined(MACOS) or defined(ANDROID)}
  {$WARN SYMBOL_PLATFORM OFF}
  AAddr := UIntPtr(EExternal(E).AccessAddress);
  Result := True;
  {$WARN SYMBOL_PLATFORM ON}
  {$IFEND}
  {$ENDIF}
end;

function IsMemoryCorruptionFault(E: TObject): Boolean;
var
  Target : UIntPtr;
begin
  if (E is EInvalidPointer) or (E is EPrivilege) then
    Exit(True);
  Result := AccessViolationTarget(E, Target)
    and (Target >= AV_NULL_REGION_END);
end;

function IsThreadCreationFailure(E: TObject): Boolean;
var
  Fmt : string;
  P   : Integer;
begin
  Result := False;
  if not (E is EThread) then Exit;
  // Ressourcentext zur Laufzeit lesen: dieselbe (ggf. uebersetzte) Fassung,
  // mit der TThread.Create die Meldung baut. Nur der Teil VOR dem
  // Platzhalter ist fest - dahinter steht SysErrorMessage(GetLastError).
  Fmt := SThreadCreateError;
  P := Pos('%', Fmt);
  if P <= 1 then Exit;   // unerwartete Ressource: lieber nicht raten
  Result := Copy(Exception(E).Message, 1, P - 1) = Copy(Fmt, 1, P - 1);
end;

function IsMemoryExhaustion(E: TObject): Boolean;
begin
  Result := (E is EOutOfMemory) or IsThreadCreationFailure(E);
end;

function DescribeException(E: Exception): string;
begin
  if not Assigned(E) then
    Exit('Unbekannter Fehler (keine Exception-Instanz)');
  // Bewusst ein nacktes except ohne Filter: ein Fehler BEIM Beschreiben des
  // Fehlers darf den Fehlerpfad nicht sprengen, und die neue Exception
  // interessiert hier nicht - nur dass die urspruengliche Meldung
  // durchkommt. Genau der Fall, fuer den ein pauschaler Fang richtig ist.
  try
    // O1 (2026-09-21): Adresse NUR bei EExternal - dieselbe Grenze,
    // die StatusInfo schon zieht.
    //
    // I3 hat die ASLR-Basis aus dem Text genommen und die
    // modulRELATIVE Adresse mit der Begruendung "je Build konstant"
    // stehen lassen. Genau da liegt der Rest: je Build konstant ist
    // eben NICHT ueber Builds stabil. Der Text ist der MELDETEXT
    // eines Fundes (SCA006) und bildet dessen Identitaet - mit einer
    // Zahl darin, die jeder Neubau verschiebt, gilt derselbe Befund
    // nach jedem Bau als neu. GEMESSEN an der N-Abnahme (21.09.):
    // beide Lazarus-Laeufe trugen 2 Drops + 2 Adds, Datei und Zeile
    // identisch, allein weil $514152 zu $514202 geworden war.
    //
    // Warum die Unterscheidung nach EExternal die richtige ist:
    // bei einem Absturz (AV, Stack Overflow) ist die Adresse das
    // EINZIGE, was die Stelle eingrenzt - dort bleibt sie. Bei einer
    // im Code GEWORFENEN Exception nennt die Meldung die Ursache
    // bereits ("Parser-Watchdog: ueber 200000 Token-Aufrufe"), und
    // ExceptAddr zeigt nur auf die raise-Zeile. Am Korpus gemessen
    // stammt JEDER Fund mit Adresse aus genau diesem Fall - kein
    // einziger echter Absturz.
    if E is EExternal then
      Result := Format('%s: %s%s%s',
                       [E.ClassName, E.Message,
                        StatusInfo(E), AddressInfo(FaultAddress(E))])
    else
      Result := Format('%s: %s', [E.ClassName, E.Message]);
  except
    Result := E.ClassName + ': ' + E.Message;
  end;
end;

// ===========================================================================
// Diagnose-Stapel (SCA_CRASH_STACK) - Begruendung im Interface-Abschnitt
// ===========================================================================

{$IFDEF MSWINDOWS}
const
  CS_MAGIC          = Cardinal($53434153);   // 'SCAS' - Block dieser Unit
  CS_MAX_FRAMES     = 62;                    // Win7+: Skip+Capture beliebig
  CS_STACK_OVERFLOW = Cardinal($C00000FD);   // STATUS_STACK_OVERFLOW
  CS_DELPHI_RAISE   = Cardinal($0EEDFADE);   // System.cDelphiException
  CS_SEVERITY_ERROR = Cardinal($C0000000);   // NT-Status, Schwere 'Fehler'
  // GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS / _UNCHANGED_REFCOUNT
  CS_MODULE_FROM_ADDRESS   = $00000004;
  CS_MODULE_UNCHANGED_REF  = $00000002;
  CS_FILE_APPEND_DATA      = $00000004;
  CS_EXCEPTION_CONTINUE_SEARCH = 0;
  {$IFDEF CPUX64}
  CS_PLATFORM = 'Win64';
  {$ELSE}
  CS_PLATFORM = 'Win32';
  {$ENDIF}

type
  PCrashStackInfo = ^TCrashStackInfo;
  TCrashStackInfo = record
    Magic  : Cardinal;
    Code   : Cardinal;   // ExceptionCode des Satzes ($0EEDFADE = raise)
    Fault  : Pointer;    // ExceptionAddress des Satzes
    Count  : Integer;
    Frames : array[0..CS_MAX_FRAMES - 1] of Pointer;
  end;

  // Eigene Fassung statt System/Winapi.Windows.TExceptionPointers: beide
  // Units deklarieren den Namen, mit verschiedenen Satztypen dahinter.
  PCsExceptionPointers = ^TCsExceptionPointers;
  TCsExceptionPointers = record
    ExceptionRecord : System.PExceptionRecord;
    ContextRecord   : Pointer;
  end;

  TCsVectoredHandler = function(AInfo: PCsExceptionPointers): Integer; stdcall;

// Keine dieser vier steht in Winapi.Windows (D12 nachgesehen); kaeme eine
// dazu, verdeckt die eigene Deklaration sie hier ohne Konflikt.
function RtlCaptureStackBackTrace(FramesToSkip, FramesToCapture: DWORD;
  BackTrace: Pointer; BackTraceHash: PDWORD): Word; stdcall;
  external kernel32 name 'RtlCaptureStackBackTrace';
function GetModuleHandleExW(dwFlags: DWORD; lpModuleName: Pointer;
  var phModule: HMODULE): BOOL; stdcall;
  external kernel32 name 'GetModuleHandleExW';
function AddVectoredExceptionHandler(First: ULONG;
  Handler: TCsVectoredHandler): Pointer; stdcall;
  external kernel32 name 'AddVectoredExceptionHandler';
function RemoveVectoredExceptionHandler(Handle: Pointer): ULONG; stdcall;
  external kernel32 name 'RemoveVectoredExceptionHandler';

var
  GCsInstalled     : Boolean = False;
  GCsHooked        : Boolean = False;   // Text-/Aufraeum-Haken (bleiben)
  GCsLogFile       : string  = '';
  GCsVeh           : Pointer = nil;
  GCsWriteFailures : Integer = 0;       // nur fuer den Debugger
  GCsLock          : TRTLCriticalSection;
  GCsPrevGetInfo   : function (P: System.PExceptionRecord): Pointer = nil;
  GCsPrevGetString : function (Info: Pointer): string = nil;
  GCsPrevCleanUp   : procedure (Info: Pointer) = nil;

threadvar
  // Rueckfall des VEH: Rahmen der letzten Ausnahme DIESES Threads.
  GCsLastRaise: TCrashStackInfo;
{$ENDIF}

// Schalterwerte der Umgebungsvariablen (SCA_CRASH_STACK, SCA_NO_FAILFAST);
// V ist bereits getrimmt.
function EnvSwitchOff(const V: string): Boolean;
begin
  Result := (V = '') or (V = '0') or SameText(V, 'off')
    or SameText(V, 'false') or SameText(V, 'nein');
end;

function EnvSwitchOn(const V: string): Boolean;
begin
  Result := (V = '1') or SameText(V, 'on') or SameText(V, 'true')
    or SameText(V, 'ja');
end;

function CrashStackLogPathFor(const AEnvValue, AExeName: string): string;
var
  V : string;
begin
  V := Trim(AEnvValue);
  if EnvSwitchOff(V) then
    Exit('');
  if EnvSwitchOn(V) then
    Exit(ChangeFileExt(AExeName, '.crashstack.log'));
  Result := V;
end;

// ===========================================================================
// FailFast (S1) - reine Entscheidungslogik, plattformunabhaengig testbar.
// Begruendung im Interface-Abschnitt. Nichts hier darf Heap anfassen: die
// Funktionen laufen im Vectored Exception Handler auf kaputtem Heap.
// ===========================================================================

const
  FF_SEVERITY_MASK   = Cardinal($E0000000);   // Schwere (2 Bit) + Kunden-Bit
  FF_SEVERITY_ERROR  = Cardinal($C0000000);   // Schwere 'Fehler', System-Code
  FF_STACK_OVERFLOW  = Cardinal($C00000FD);   // STATUS_STACK_OVERFLOW

function FailFastCountsCode(ACode: Cardinal): Boolean;
begin
  // Kunden-Bit (Bit 29) aus: C++-Ausnahmen ($E06D7363) tragen ebenfalls
  // Schwere 'Fehler', sind aber geworfene Software-Ausnahmen. Delphi-raise
  // ($0EEDFADE) und Informations-Codes (OutputDebugString, Threadnamen)
  // haben Schwere 0 bzw. 1 und fallen ohnehin heraus. Stapelueberlauf nie:
  // dort fehlt der Stapel fuer jede weitere Arbeit, der Schutzmechanismus
  // der RTL (EStackExhausted) behandelt ihn.
  Result := ((ACode and FF_SEVERITY_MASK) = FF_SEVERITY_ERROR)
    and (ACode <> FF_STACK_OVERFLOW);
end;

function FailFastAvalancheStep(var AState: TFailFastAvalanche;
  ANowMs: UInt64): Boolean;
begin
  // Festes Fenster ab der ersten gezaehlten Ausnahme. ANowMs < WindowStart
  // (darf mit GetTickCount64 nicht vorkommen) ergibt durch die
  // vorzeichenlose Subtraktion einen grossen Abstand -> neues Fenster.
  if (AState.Count = 0)
     or (ANowMs - AState.WindowStart >= FAILFAST_AVALANCHE_WINDOW_MS) then
  begin
    AState.WindowStart := ANowMs;
    AState.Count := 0;
  end;
  Inc(AState.Count);
  Result := AState.Count > FAILFAST_AVALANCHE_LIMIT;
end;

function FailFastDisabledBy(const AEnvValue: string): Boolean;
begin
  Result := EnvSwitchOn(Trim(AEnvValue));
end;

// Zeilenbau ohne Heap: Text, Hex- und Dezimalzahlen direkt in den Puffer.
// Laeuft der Puffer voll, wird still abgeschnitten (Platz fuer CRLF bleibt).

procedure FfPutText(var ALine: TFailFastLine; var N: Integer; AText: PAnsiChar);
begin
  if not Assigned(AText) then Exit;
  while (AText^ <> #0) and (N < FAILFAST_LINE_MAX - 2) do
  begin
    ALine[N] := AText^;
    Inc(N);
    Inc(AText);
  end;
end;

procedure FfPutHex(var ALine: TFailFastLine; var N: Integer; AValue: UInt64;
  ADigits: Integer);
const
  HEX_DIGITS : array[0..15] of AnsiChar = '0123456789ABCDEF';
var
  I : Integer;
begin
  for I := ADigits - 1 downto 0 do
    if N < FAILFAST_LINE_MAX - 2 then
    begin
      ALine[N] := HEX_DIGITS[Integer((AValue shr (I * 4)) and $F)];
      Inc(N);
    end;
end;

procedure FfPutDec(var ALine: TFailFastLine; var N: Integer; AValue: Cardinal);
var
  Digits : array[0..9] of AnsiChar;
  Count  : Integer;
begin
  Count := 0;
  repeat
    Digits[Count] := AnsiChar(Ord('0') + AValue mod 10);
    AValue := AValue div 10;
    Inc(Count);
  until AValue = 0;
  while (Count > 0) and (N < FAILFAST_LINE_MAX - 2) do
  begin
    Dec(Count);
    ALine[N] := Digits[Count];
    Inc(N);
  end;
end;

procedure FfPutWide(var ALine: TFailFastLine; var N: Integer; AText: PWideChar);
begin
  if not Assigned(AText) or (AText^ = #0) then
  begin
    if N < FAILFAST_LINE_MAX - 2 then
    begin
      ALine[N] := '?';
      Inc(N);
    end;
    Exit;
  end;
  while (AText^ <> #0) and (N < FAILFAST_LINE_MAX - 2) do
  begin
    if Ord(AText^) < $80 then
      ALine[N] := AnsiChar(Ord(AText^))
    else
      ALine[N] := '?';
    Inc(N);
    Inc(AText);
  end;
end;

function FailFastBuildLine(AReason: Integer; ACode: Cardinal;
  AModuleName: PWideChar; ARva: UIntPtr; var ALine: TFailFastLine): Integer;
var
  N : Integer;
begin
  N := 0;
  FfPutText(ALine, N, 'SCA fail-fast: ');
  if AReason = FAILFAST_REASON_HEAP then
    FfPutText(ALine, N, 'hardware exception inside the memory manager')
  else
  begin
    FfPutText(ALine, N, 'more than ');
    FfPutDec(ALine, N, FAILFAST_AVALANCHE_LIMIT);
    FfPutText(ALine, N, ' hardware exceptions within ');
    FfPutDec(ALine, N, FAILFAST_AVALANCHE_WINDOW_MS);
    FfPutText(ALine, N, ' ms on one thread');
  end;
  FfPutText(ALine, N, ' (NT status $');
  FfPutHex(ALine, N, ACode, 8);
  FfPutText(ALine, N, ' at ');
  FfPutWide(ALine, N, AModuleName);
  FfPutText(ALine, N, '+$');
  FfPutHex(ALine, N, UInt64(ARva), SizeOf(Pointer) * 2);
  FfPutText(ALine, N, '). Memory is corrupted; the process ends now and ' +
    'Windows Error Reporting writes the crash dump. Please report it.');
  ALine[N] := #13;
  ALine[N + 1] := #10;
  Result := N + 2;
end;

function FormatStackFrame(const ALabel: string; AAddr: UIntPtr;
  const AModule: string; AModuleBase: UIntPtr): string;
begin
  Result := '  ' + ALabel + ' $' + IntToHex(UInt64(AAddr), SizeOf(Pointer) * 2);
  if (AModule <> '') and (AAddr >= AModuleBase) then
    Result := Result + ' ' + AModule + '+$' + IntToHex(UInt64(AAddr - AModuleBase), 1)
  else
    Result := Result + ' ?';
end;

{$IFDEF MSWINDOWS}
function IsOwnInfo(AInfo: Pointer): Boolean;
begin
  // Ein fremder Block (anderer Anbieter vor uns) ist mindestens 4 Byte
  // gross - das Lesen der Marke ist also in jedem Fall zulaessig.
  Result := Assigned(AInfo) and (PCrashStackInfo(AInfo)^.Magic = CS_MAGIC);
end;

// Rahmen 0 waere diese Routine selbst - uebersprungen. Kein Delphi-Heap,
// keine Strings: laeuft mitten im Ausnahme-Dispatch.
procedure CaptureInto(var AInfo: TCrashStackInfo; P: System.PExceptionRecord);
begin
  AInfo.Magic := CS_MAGIC;
  if Assigned(P) then
  begin
    AInfo.Code  := P^.ExceptionCode;
    AInfo.Fault := P^.ExceptionAddress;
  end
  else
  begin
    AInfo.Code  := 0;
    AInfo.Fault := nil;
  end;
  AInfo.Count := RtlCaptureStackBackTrace(1, CS_MAX_FRAMES, @AInfo.Frames[0], nil);
end;

function CsGetStackInfo(P: System.PExceptionRecord): Pointer;
var
  Info : PCrashStackInfo;
  Obj  : TObject;
begin
  Result := nil;
  if Assigned(P) then
  begin
    if P^.ExceptionCode = CS_STACK_OVERFLOW then Exit;
    // Ein SCHON EINMAL geworfenes Objekt wird erneut geworfen ('raise E'
    // nach AcquireExceptionObject - so reicht ein Thread seine Ausnahme
    // weiter). Die RTL ruft dann RaisingException ein zweites Mal, und
    // Exception.SetStackInfo (D12) ueberschreibt den Block OHNE Freigabe:
    // der erste Block leckte, und an seine Stelle traete der Stapel der
    // Weitergabe statt der des Ursprungs - der einzige, der bei der Jagd
    // zaehlt. Vorhandenen Block zurueckgeben; die RTL setzt denselben
    // Zeiger wieder ein. Nur bei Delphi-Saetzen: dort steht das Objekt im
    // Satz, bei OS-Saetzen liegt an der Stelle die Fehleradresse.
    // ('raise;' allein ist unkritisch - _RaiseAgain ruft den Haken nicht.)
    if P^.ExceptionCode = CS_DELPHI_RAISE then
    begin
      Obj := TObject(P^.ExceptObject);
      if (Obj is Exception) and IsOwnInfo(Exception(Obj).StackInfo) then
        Exit(Exception(Obj).StackInfo);
    end;
  end;
  Info := HeapAlloc(GetProcessHeap, 0, SizeOf(TCrashStackInfo));
  if Info = nil then Exit;
  CaptureInto(Info^, P);
  Result := Info;
end;

procedure CsCleanUpStackInfo(Info: Pointer);
begin
  if Info = nil then Exit;
  if IsOwnInfo(Info) then
  begin
    PCrashStackInfo(Info)^.Magic := 0;
    HeapFree(GetProcessHeap, 0, Info);
  end
  else if Assigned(GCsPrevCleanUp) then
    GCsPrevCleanUp(Info);
end;

function ModuleOf(AAddr: Pointer; out ABase: UIntPtr): string;
var
  H   : HMODULE;
  Buf : array[0..MAX_PATH] of Char;
  N   : DWORD;
begin
  Result := '';
  ABase := 0;
  if AAddr = nil then Exit;
  H := 0;
  if not GetModuleHandleExW(CS_MODULE_FROM_ADDRESS or CS_MODULE_UNCHANGED_REF,
                            AAddr, H) then
    Exit;
  N := GetModuleFileName(H, @Buf[0], Length(Buf));
  if N = 0 then Exit;
  SetString(Result, PChar(@Buf[0]), N);
  Result := ExtractFileName(Result);
  ABase := UIntPtr(H);
end;

function FrameLine(const ALabel: string; AAddr: Pointer): string;
var
  Base : UIntPtr;
  Name : string;
begin
  Name := ModuleOf(AAddr, Base);
  Result := FormatStackFrame(ALabel, UIntPtr(AAddr), Name, Base);
end;

function FramesText(const AInfo: TCrashStackInfo; const ASource: string): string;
var
  i, N : Integer;
  SB   : TStringBuilder;
begin
  N := AInfo.Count;
  if N > CS_MAX_FRAMES then N := CS_MAX_FRAMES;
  if N < 0 then N := 0;
  SB := TStringBuilder.Create;
  try
    SB.Append(FrameLine('Ausloeser', AInfo.Fault))
      .Append(Format(' (Code $%.8x)', [AInfo.Code])).Append(sLineBreak)
      .Append(Format('Stapel (%s, %d Rahmen):', [ASource, N])).Append(sLineBreak);
    for i := 0 to N - 1 do
      SB.Append(FrameLine(Format('#%.2d', [i]), AInfo.Frames[i])).Append(sLineBreak);
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function CsGetStackInfoString(Info: Pointer): string;
begin
  if IsOwnInfo(Info) then
    Result := FramesText(PCrashStackInfo(Info)^, 'beim Ausloesen erfasst')
  else if Assigned(GCsPrevGetString) then
    Result := GCsPrevGetString(Info)
  else
    Result := '';
end;

function CsVectoredHandler(AInfo: PCsExceptionPointers): Integer; stdcall;
var
  Code : Cardinal;
  Slot : PCrashStackInfo;
begin
  Result := CS_EXCEPTION_CONTINUE_SEARCH;
  if (AInfo = nil) or (AInfo^.ExceptionRecord = nil) then Exit;
  Code := AInfo^.ExceptionRecord^.ExceptionCode;
  // Delphi-raise und NT-Fehler (AV & Co.); Stapel-Ueberlauf nie (s. o.),
  // Informations-Codes (OutputDebugString, Threadnamen) nie.
  if (Code = CS_DELPHI_RAISE) or
     (((Code and CS_SEVERITY_ERROR) = CS_SEVERITY_ERROR) and
      (Code <> CS_STACK_OVERFLOW)) then
  begin
    // Ueber die Adresse statt als var-Parameter: @threadvar liefert die
    // Instanz des laufenden Threads.
    Slot := @GCsLastRaise;
    CaptureInto(Slot^, AInfo^.ExceptionRecord);
  end;
end;

procedure CsAppend(const AText: string);
var
  H       : THandle;
  Bytes   : TBytes;
  Written : DWORD;
begin
  if GCsLogFile = '' then Exit;
  Bytes := TEncoding.UTF8.GetBytes(AText);
  EnterCriticalSection(GCsLock);
  try
    // Je Eintrag oeffnen und schliessen: stirbt der Prozess danach hart,
    // steht der Eintrag schon auf der Platte.
    H := CreateFile(PChar(GCsLogFile), CS_FILE_APPEND_DATA,
                    FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_ALWAYS,
                    FILE_ATTRIBUTE_NORMAL, 0);
    if H = INVALID_HANDLE_VALUE then
    begin
      AtomicIncrement(GCsWriteFailures);
      Exit;
    end;
    try
      if (Length(Bytes) > 0) and
         not WriteFile(H, Bytes[0], Length(Bytes), Written, nil) then
        AtomicIncrement(GCsWriteFailures);
    finally
      CloseHandle(H);
    end;
  finally
    LeaveCriticalSection(GCsLock);
  end;
end;

function Stamp: string;
begin
  // Invariant: ':' ist in FormatDateTime der LANDES-Zeittrenner; die
  // Diagnosedatei soll ueberall gleich aussehen (av_stress.py liest sie).
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now, TFormatSettings.Invariant);
end;

procedure CrashStackInstall(const ALogFile: string);
var
  Base : UIntPtr;
  Name : string;
begin
  if GCsInstalled then Exit;
  GCsLogFile := ALogFile;
  // Aufraeumen und Text ZUERST und nur einmal: ab dem Moment, in dem der
  // Erfassungs-Haken haengt, muss jeder Block auch freigegeben werden.
  if not GCsHooked then
  begin
    GCsPrevCleanUp   := Exception.CleanUpStackInfoProc;
    GCsPrevGetString := Exception.GetStackInfoStringProc;
    Exception.CleanUpStackInfoProc   := CsCleanUpStackInfo;
    Exception.GetStackInfoStringProc := CsGetStackInfoString;
    GCsHooked := True;
  end;
  GCsPrevGetInfo := Exception.GetExceptionStackInfoProc;
  Exception.GetExceptionStackInfoProc := CsGetStackInfo;
  GCsVeh := AddVectoredExceptionHandler(0, CsVectoredHandler);
  GCsInstalled := True;
  Name := ModuleOf(Pointer(HInstance), Base);
  CsAppend(Format('=== SCA_CRASH_STACK aktiv %s PID %d ===', [Stamp, GetCurrentProcessId])
           + sLineBreak
           + 'Exe    : ' + ParamStr(0) + sLineBreak
           + Format('Modul  : %s Basis $%s Bildgroesse $%x (%s)',
                    [Name, IntToHex(UInt64(Base), SizeOf(Pointer) * 2),
                     UInt64(OwnImageSize), CS_PLATFORM]) + sLineBreak
           + 'Aufloesen: python -I tools\map_resolve.py <Exe-Pfad ohne Endung>.map --log <diese Datei>'
           + sLineBreak + sLineBreak);
end;

function CrashStackInstallFromEnv: string;
begin
  // Qualifiziert: Winapi.Windows.GetEnvironmentVariable (API-Fassung)
  // verdeckt in diesem Implementationsteil die SysUtils-Funktion.
  Result := CrashStackLogPathFor(
              System.SysUtils.GetEnvironmentVariable(CRASH_STACK_ENV),
              ParamStr(0));
  if Result = '' then Exit;
  Result := ExpandFileName(Result);
  CrashStackInstall(Result);
end;

procedure CrashStackUninstall;
begin
  if not GCsInstalled then Exit;
  GCsInstalled := False;
  if GCsVeh <> nil then
  begin
    RemoveVectoredExceptionHandler(GCsVeh);
    GCsVeh := nil;
  end;
  Exception.GetExceptionStackInfoProc := GCsPrevGetInfo;
  GCsPrevGetInfo := nil;
  GCsLogFile := '';
end;

function CrashStackActive: Boolean;
begin
  Result := GCsInstalled;
end;

function CrashStackFrames(E: Exception): TArray<Pointer>;
var
  Info : PCrashStackInfo;
  i, N : Integer;
begin
  Result := nil;
  if not Assigned(E) or not IsOwnInfo(E.StackInfo) then Exit;
  Info := PCrashStackInfo(E.StackInfo);
  N := Info^.Count;
  if N > CS_MAX_FRAMES then N := CS_MAX_FRAMES;
  if N <= 0 then Exit;
  SetLength(Result, N);
  for i := 0 to N - 1 do
    Result[i] := Info^.Frames[i];
end;

function CrashStackFault(E: Exception): Pointer;
begin
  Result := nil;
  if Assigned(E) and IsOwnInfo(E.StackInfo) then
    Result := PCrashStackInfo(E.StackInfo)^.Fault;
end;

procedure CrashStackReport(const AWhere, AFileName: string; E: Exception);
var
  S     : string;
  Local : TCrashStackInfo;
begin
  if not GCsInstalled then Exit;
  // Fehlerpfad: ein Fehler BEIM Protokollieren darf den urspruenglichen
  // nicht ersetzen (gleiche Begruendung wie in DescribeException).
  try
    S := Format('=== %s Thread %d ===', [Stamp, GetCurrentThreadId]) + sLineBreak
         + 'Ort    : ' + AWhere + sLineBreak
         + 'Datei  : ' + AFileName + sLineBreak
         + 'Fehler : ' + DescribeException(E) + sLineBreak;
    if Assigned(E) and IsOwnInfo(E.StackInfo) then
      S := S + FramesText(PCrashStackInfo(E.StackInfo)^, 'beim Ausloesen erfasst')
    else
    begin
      // Kopie zuerst: jede weitere Ausnahme dieses Threads (auch eine
      // intern abgefangene) ueberschriebe den VEH-Satz waehrend des Lesens.
      Local := GCsLastRaise;
      if (Local.Magic = CS_MAGIC) and (Local.Count > 0) then
      begin
        if Assigned(E) and (Local.Fault = FaultAddress(E)) then
          S := S + FramesText(Local, 'VEH, letzte Ausnahme im Thread, '
                                   + 'Ausloeseadresse stimmt ueberein')
        else
          S := S + FramesText(Local, 'VEH, letzte Ausnahme im Thread - '
                                   + 'Zuordnung NICHT gesichert');
      end
      else
        S := S + 'Stapel : keiner erfasst' + sLineBreak;
    end;
    CsAppend(S + sLineBreak);
  except
    AtomicIncrement(GCsWriteFailures);
  end;
end;

// ===========================================================================
// FailFast (S1) - Handler und Installation (Windows). Begruendung im
// Interface-Abschnitt. Alles ab FfVectoredHandler laeuft auf moeglicherweise
// kaputtem Delphi-Heap: kein string, kein Format, kein Exception-Objekt,
// keine dynamischen Arrays - nur Stapelpuffer, globale Felder und API.
// ===========================================================================

const
  FF_MAX_HEAP_ENTRIES = 8;
  // Win32 hat keine Unwind-Tabelle (.pdata), aus der sich der Beginn der
  // Routine zu einer Adresse ablesen liesse. Naeherung: ein Fenster ab dem
  // Einsprung. $400 Byte decken GetMem/FreeMem/ReallocMem der RTL-
  // Speicherverwaltung ab (die Dumps zeigen Fehler bei +$5E); was im
  // Fenster hinter einer kurzen Routine folgt, gehoert in System meist
  // ebenfalls zur Speicherverwaltung (getmem.inc). Ein Fehlgriff kostet hoechstens
  // einen FailFast statt eines Lesefehler-Fundes auf ohnehin beschaedigtem
  // Speicher.
  FF_WIN32_WINDOW     = UIntPtr($400);

type
  TFfModulePath = array[0..MAX_PATH] of WideChar;
  TFfRaiseFailFast = procedure(AExceptionRecord: System.PExceptionRecord;
    AContextRecord: Pointer; AFlags: DWORD); stdcall;

{$IFDEF CPUX64}
  PFfRuntimeFunction = ^TFfRuntimeFunction;
  TFfRuntimeFunction = record
    BeginAddress : DWORD;   // RVA des Routinenbeginns
    EndAddress   : DWORD;
    UnwindData   : DWORD;
  end;

// Nicht in Winapi.Windows (D12 nachgesehen). Sucht in der Unwind-Tabelle
// des Moduls, ohne Speicher anzufordern.
function FfRtlLookupFunctionEntry(ControlPc: UInt64; var ImageBase: UInt64;
  HistoryTable: Pointer): PFfRuntimeFunction; stdcall;
  external 'ntdll.dll' name 'RtlLookupFunctionEntry';
{$ENDIF}

var
  GFfVeh           : Pointer = nil;
  GFfFired         : Integer = 0;   // 1 = ein Thread beendet bereits
  GFfRaiseFailFast : TFfRaiseFailFast = nil;
  GFfHeapEntries   : array[0..FF_MAX_HEAP_ENTRIES - 1] of Pointer;
  GFfHeapCount     : Integer = 0;

threadvar
  // Lawinen-Zaehler je Thread. In der Exe (ohne Laufzeitpakete) liegt er im
  // statischen TLS-Block - der Zugriff fordert keinen Speicher an.
  GFfAvalanche : TFailFastAvalanche;

// Mit Laufzeitpaketen zeigt @Routine auf einen Sprungstub ('jmp [Import]',
// FF 25) des importierenden Moduls - die Fehleradresse liegt aber in der
// Routine selbst. Den Stub einmal aufloesen.
function FfFollowJump(P: PByte): Pointer;
begin
  Result := P;
  if not Assigned(P) or (P[0] <> $FF) or (P[1] <> $25) then Exit;
  {$IFDEF CPUX64}
  Result := PPointer(P + 6 + PInteger(P + 2)^)^;   // RIP-relativ
  {$ELSE}
  Result := PPointer(PCardinal(P + 2)^)^;          // absolut
  {$ENDIF}
end;

procedure FfAddHeapEntry(P: Pointer);
var
  I : Integer;
begin
  P := FfFollowJump(P);
  if not Assigned(P) or (GFfHeapCount >= FF_MAX_HEAP_ENTRIES) then Exit;
  for I := 0 to GFfHeapCount - 1 do
    if GFfHeapEntries[I] = P then Exit;
  GFfHeapEntries[GFfHeapCount] := P;
  Inc(GFfHeapCount);
end;

// Einsprungadressen der Speicherverwaltung: die des INSTALLIERTEN Managers
// (Standard: System.Sys*; im Diagnosebau FastMM4) und die der RTL-eigenen.
// Zur Installation und - fuer Tests - beim ersten IsHeapManagerFault.
procedure FfCollectHeapEntries;
var
  MM : TMemoryManagerEx;
begin
  GFfHeapCount := 0;
  GetMemoryManager(MM);
  FfAddHeapEntry(@MM.GetMem);
  FfAddHeapEntry(@MM.FreeMem);
  FfAddHeapEntry(@MM.ReallocMem);
  FfAddHeapEntry(@MM.AllocMem);
  FfAddHeapEntry(@System.SysGetMem);
  FfAddHeapEntry(@System.SysFreeMem);
  FfAddHeapEntry(@System.SysReallocMem);
  FfAddHeapEntry(@System.SysAllocMem);
end;

function IsHeapManagerFault(AAddr: Pointer): Boolean;
var
  A     : UIntPtr;
  I     : Integer;
  {$IFDEF CPUX64}
  Fn    : PFfRuntimeFunction;
  Base  : UInt64;
  Start : UIntPtr;
  {$ENDIF}
begin
  Result := False;
  if not Assigned(AAddr) then Exit;
  if GFfHeapCount = 0 then
    FfCollectHeapEntries;
  A := UIntPtr(AAddr);
  {$IFDEF CPUX64}
  // Genau: Beginn der Routine, die A enthaelt, gegen die Einspruenge.
  Base := 0;
  Fn := FfRtlLookupFunctionEntry(UInt64(A), Base, nil);
  if Assigned(Fn) then
  begin
    Start := UIntPtr(Base + Fn^.BeginAddress);
    for I := 0 to GFfHeapCount - 1 do
      if UIntPtr(GFfHeapEntries[I]) = Start then
        Exit(True);
    Exit;
  end;
  // Ohne Tabelleneintrag (Code ausserhalb eines Moduls): Naeherung wie Win32.
  {$ENDIF}
  for I := 0 to GFfHeapCount - 1 do
    if (A >= UIntPtr(GFfHeapEntries[I]))
       and (A - UIntPtr(GFfHeapEntries[I]) < FF_WIN32_WINDOW) then
      Exit(True);
end;

// Dateiname (ohne Ordner) des Moduls, das AAddr enthaelt, in APath, und
// die modulrelative Adresse. Ohne Modul: ANameOut = nil, ARva = AAddr.
procedure FfModuleOf(AAddr: UIntPtr; var APath: TFfModulePath;
  out ANameOut: PWideChar; out ARva: UIntPtr);
var
  Module : HMODULE;
  P      : PWideChar;
begin
  ANameOut := nil;
  ARva := AAddr;
  Module := 0;
  if not GetModuleHandleExW(CS_MODULE_FROM_ADDRESS or CS_MODULE_UNCHANGED_REF,
                            Pointer(AAddr), Module) or (Module = 0) then
    Exit;
  ARva := AAddr - UIntPtr(Module);
  if GetModuleFileNameW(Module, @APath[0], Length(APath)) = 0 then Exit;
  APath[High(APath)] := #0;
  ANameOut := @APath[0];
  P := ANameOut;
  while P^ <> #0 do
  begin
    if (P^ = '\') or (P^ = '/') then
      ANameOut := P + 1;
    Inc(P);
  end;
end;

// Zeile auf stderr, dann RaiseFailFastException: WER schreibt den Dump
// dieses (ersten) Fehlers. Kehrt nicht zurueck.
procedure FfTerminate(AInfo: PCsExceptionPointers; AReason: Integer);
var
  Line    : TFailFastLine;
  Len     : Integer;
  Err     : THandle;
  Written : DWORD;
  Path    : TFfModulePath;
  Name    : PWideChar;
  Rva     : UIntPtr;
  Code    : Cardinal;
begin
  // Nur der erste Thread schreibt und beendet; ein zweiter wartet darauf,
  // statt auf demselben kaputten Heap weiterzurechnen.
  if AtomicCmpExchange(GFfFired, 1, 0) <> 0 then
  begin
    Sleep(INFINITE);
    Exit;
  end;
  Code := AInfo^.ExceptionRecord^.ExceptionCode;
  FfModuleOf(UIntPtr(AInfo^.ExceptionRecord^.ExceptionAddress), Path, Name, Rva);
  Len := FailFastBuildLine(AReason, Code, Name, Rva, Line);
  Err := GetStdHandle(STD_ERROR_HANDLE);
  if (Err <> 0) and (Err <> INVALID_HANDLE_VALUE) then
    WriteFile(Err, Line[0], DWORD(Len), Written, nil);
  if Assigned(GFfRaiseFailFast) then
    GFfRaiseFailFast(AInfo^.ExceptionRecord, AInfo^.ContextRecord, 0);
  // RaiseFailFastException kehrt nicht zurueck; fehlt es (vor Windows 7):
  TerminateProcess(GetCurrentProcess, Code);
end;

function FfVectoredHandler(AInfo: PCsExceptionPointers): Integer; stdcall;
var
  Slot : ^TFailFastAvalanche;
begin
  Result := CS_EXCEPTION_CONTINUE_SEARCH;
  if not Assigned(AInfo) or not Assigned(AInfo^.ExceptionRecord) then Exit;
  if not FailFastCountsCode(AInfo^.ExceptionRecord^.ExceptionCode) then Exit;
  if IsHeapManagerFault(AInfo^.ExceptionRecord^.ExceptionAddress) then
    FfTerminate(AInfo, FAILFAST_REASON_HEAP);
  // Ueber die Adresse: @threadvar liefert die Instanz dieses Threads.
  Slot := @GFfAvalanche;
  if FailFastAvalancheStep(Slot^, GetTickCount64) then
    FfTerminate(AInfo, FAILFAST_REASON_AVALANCHE);
end;

procedure FailFastInstall;
var
  Kernel : HMODULE;
begin
  if Assigned(GFfVeh) then Exit;
  FfCollectHeapEntries;
  // Dynamisch: RaiseFailFastException gibt es erst ab Windows 7.
  Kernel := GetModuleHandle(kernel32);
  if Kernel <> 0 then
    @GFfRaiseFailFast := GetProcAddress(Kernel, 'RaiseFailFastException');
  // First = 1: vor dem Diagnose-Stapel (CsVectoredHandler, First = 0) und
  // vor allem, was den Heap noch einmal anfasst. Beide bleiben aktiv; die
  // Reihenfolge ihrer Installation ist gleichgueltig.
  GFfVeh := AddVectoredExceptionHandler(1, FfVectoredHandler);
end;

function FailFastInstallFromEnv: Boolean;
begin
  // Qualifiziert wie in CrashStackInstallFromEnv (Winapi-Fassung verdeckt).
  if FailFastDisabledBy(
       System.SysUtils.GetEnvironmentVariable(FAILFAST_DISABLE_ENV)) then
    Exit(False);
  FailFastInstall;
  Result := Assigned(GFfVeh);
end;

procedure FailFastUninstall;
begin
  if not Assigned(GFfVeh) then Exit;
  RemoveVectoredExceptionHandler(GFfVeh);
  GFfVeh := nil;
end;

function FailFastActive: Boolean;
begin
  Result := Assigned(GFfVeh);
end;

{$ELSE}
// POSIX (Linux-CLI, 2026-11-29): kein Vektor-Handler und kein
// RtlCaptureStackBackTrace - der Diagnose-Stapel ist dort aus,
// SCA_CRASH_STACK wird ignoriert. Die Schnittstelle bleibt gleich.
procedure CrashStackInstall(const ALogFile: string);
begin
end;

function CrashStackInstallFromEnv: string;
begin
  Result := '';
end;

procedure CrashStackUninstall;
begin
end;

function CrashStackActive: Boolean;
begin
  Result := False;
end;

function CrashStackFrames(E: Exception): TArray<Pointer>;
begin
  Result := nil;
end;

function CrashStackFault(E: Exception): Pointer;
begin
  Result := nil;
end;

procedure CrashStackReport(const AWhere, AFileName: string; E: Exception);
begin
end;

// FailFast (S1) ist Windows-only (Vectored Exception Handler, WER).
function IsHeapManagerFault(AAddr: Pointer): Boolean;
begin
  Result := False;
end;

procedure FailFastInstall;
begin
end;

function FailFastInstallFromEnv: Boolean;
begin
  Result := False;
end;

procedure FailFastUninstall;
begin
end;

function FailFastActive: Boolean;
begin
  Result := False;
end;
{$ENDIF}

initialization
  {$IFDEF MSWINDOWS}
  InitializeCriticalSection(GCsLock);
  {$ELSE}
  GAnsi1252  := TScaCp1252Encoding.Create;
  GTraceLock := TObject.Create;
  {$ENDIF}

finalization
  {$IFDEF MSWINDOWS}
  FailFastUninstall;
  CrashStackUninstall;
  // Liegt die Unit in einem Paket (Engine-BPL), waeren die Haken nach dem
  // Entladen tote Zeiger. Noch lebende Bloecke bleiben dann liegen - beim
  // Beenden harmlos, sie stammen vom Prozess-Heap.
  if GCsHooked then
  begin
    Exception.CleanUpStackInfoProc   := GCsPrevCleanUp;
    Exception.GetStackInfoStringProc := GCsPrevGetString;
    GCsHooked := False;
  end;
  DeleteCriticalSection(GCsLock);
  {$ELSE}
  FreeAndNil(GAnsi1252);
  FreeAndNil(GTraceLock);
  {$ENDIF}

end.
