unit uStaticAnalyzer2;

interface

uses
  System.Generics.Collections, System.Generics.Defaults,
  System.SysUtils, System.Classes,
  uSCAConsts, uMethodd12, uIgnoreList;

type
  // Nebenlisten fuer TStaticAnalyzer2.ParseLeaks, beide optional und nicht
  // besessen. IndexFiles: Superset fuer die Cross-Unit-Indizes (nil = die
  // Analyse-Liste). ConfigFiles (SCA201): Konfigurationsdateien fuer den
  // Konfigurations-Durchlauf nach der Hauptschleife - sie stehen NIE in
  // Analyse- oder Index-Liste (die Pascal-Pipeline laese sie als Pascal).
  // ConfigRoot: Anker des Testpfad-Gates der Konfigurationsdateien, wenn
  // der Scan selbst keine Wurzel hat (Einzel-.ini mit Projektwurzel).
  TParseSideLists = record
    IndexFiles  : TStringList;
    ConfigFiles : TStringList;
    ConfigRoot  : string;
    class function Make(AIndexFiles: TStringList;
      AConfigFiles: TStringList = nil;
      const AConfigRoot: string = ''): TParseSideLists; static;
  end;

  TStaticAnalyzer2 = class
    // Uses-Haeufigkeit: liefert sortierte "N  UnitName"-Zeilen
    class function Analyze(const FileName: string): TStringList;
    class function AnalyzeRecursive(const Path: string): TStringList;

    // Speicherleck-Analyse (AST-basiert)
    class function AnalyzeLeaks(const FileName: string;
      AIncludeUsesCheck: Boolean = False): TObjectList<TLeakFinding>; overload;

    // Single-File-Analyse mit projektweitem Symbol-Reference-Index.
    // Hinweis: seit dem Visibility-Detektor-Refactor laufen
    // CanBeUnitPrivate/CanBeStrictPrivate/CanBeProtected/UnusedPublicMember
    // ohne den Index (single-file only). Die Overload bleibt erhalten weil
    // andere Konsumenten (DFM-Repo-Index, Tests) den projektweiten Scope
    // brauchen. ProjectRoot leer -> Fallback auf den simplen Single-File-Pfad.
    class function AnalyzeLeaks(const FileName: string;
      const ProjectRoot: string;
      AIncludeUsesCheck: Boolean = False): TObjectList<TLeakFinding>; overload;

    class function AnalyzeLeaksRecursive(const Path: string;
      AProgress: TProc<Integer, Integer> = nil;
      AIncludeUsesCheck: Boolean = False;
      AIgnore: TIgnoreList = nil): TObjectList<TLeakFinding>;

    // SCA201 in Profil UND Mindestschwere des Prozess-Zustands aktiv? Das
    // eine Gate fuer Aufrufer, die Konfigurationsdateien vorab sammeln
    // (uEngineApi.AnalyzeProjectFiles) - dieselbe Entscheidung wie im
    // Konfigurations-Durchlauf selbst (Review Bereich C, Minor).
    class function ConfigPassActive: Boolean; static;

    // Analysiert eine bereits ermittelte Datei-Liste (z.B. aus VCS-Diff).
    // Nimmt KEINE Ownership der Liste, kopiert sie intern.
    // AIndexRoot (Scan-Scope-Konzept 2026-07-20, optional): Verzeichnis fuer
    // den Cross-Unit-Index (SymbolRef/Typ/DFM) - Analyse bleibt auf AFiles,
    // der Index sieht das Superset (gleiche Mechanik wie ssSingleFile+
    // ProjectRoot). Leer/ungueltig -> Index ueber AFiles wie bisher.
    class function AnalyzeLeaksFromList(AFiles: TStringList;
      AProgress: TProc<Integer, Integer> = nil;
      AIncludeUsesCheck: Boolean = False;
      const AIndexRoot: string = ''): TObjectList<TLeakFinding>;

  private
    class procedure ParseFiles(FileList: TStringList; var Results: TStringList);
    // Eine Datei; AConfigRoot verankert das Testpfad-Gate, wenn die Datei
    // eine Konfigurationsdatei ist ('' = voller Pfad).
    class function AnalyzeOne(const FileName, AConfigRoot: string;
      AIncludeUsesCheck: Boolean): TObjectList<TLeakFinding>;
    class procedure ParseLeaks(FileList: TStringList;
      Results: TObjectList<TLeakFinding>;
      AProgress: TProc<Integer, Integer>;
      AIncludeUsesCheck: Boolean;
      const ASide: TParseSideLists);
  end;

var
  // Optional Per-Detector-Timing-Accumulator. Wenn von aussen
  // (CLI --time-detectors, IDE-Perf-Mode) gesetzt, summiert das
  // AOnTime-Lambda in ParseLeaks pro Scan TotalTicks + CallCount auf
  // (Key = Summe TStopwatch-TICKS, NICHT ms - s. AccumulateDetectorTicks).
  // Nil = kein Tracking (Default).
  // Lifecycle: Caller erzeugt, Lambda fuellt, Caller liest und gibt frei.
  // KEIN threadvar: Konsumenten (CLI uConsoleRunner / IDE) erzeugen, lesen und
  // freen dieses Dictionary AUSSERHALB des SCA.Engine-Package. Ein exportierter
  // Package-threadvar loest W1032 aus und funktioniert ueber die Package-Grenze
  // nicht (Caller-Thread-TLS-Slot != Engine-Thread-Slot) - dieselbe Lektion wie
  // beim DetectorEnabledKinds-threadvar-Revert. Caller-gesetzte, package-
  // exportierte Globals MUESSEN var bleiben.
  gDetectorTimings : TDictionary<string, TPair<Int64, Integer>>;

  // Warum ein angeforderter Parallel-Lauf NICHT parallel lief. Leer =
  // entweder nicht angefordert, oder es hat geklappt.
  //
  // Das Gate unten faellt bewusst still auf seriell zurueck, und genau das
  // hat am 2026-08-02 eine Messung am Referenzkorpus wertlos gemacht: der
  // Schalter --parallel war gesetzt, AutoDiscoverClasses=1 stand in der
  // analyser.ini, der Lauf war seriell - und nichts sagte es. Aufgefallen
  // ist es nur an den Pro-Datei-Zeilen im Scan-Log, die es im Parallel-Pfad
  // gar nicht gibt. Ein Schalter, der wortlos nichts tut, ist schlimmer als
  // einer, der fehlt.
  //
  // Bewusst ein var-Global wie gDetectorTimings daneben und aus demselben
  // Grund: der Konsument (CLI) liegt AUSSERHALB des SCA.Engine-Package,
  // ein exportierter threadvar traegt dort nicht.
  gParallelDeclineReason : string;

// Per-Detector-Timing (--time-detectors), reine Funktionen (Tests:
// uTestDetectorTimings). Bis 2026-10-25 summierte das AOnTime-Lambda je
// Aufruf Watch.ElapsedMilliseconds - ganze ms, abgeschnitten: ein Aufruf
// unter 1 ms zaehlte 0, auf grossen Korpora fehlte so rund die Haelfte der
// Detektorzeit, kleine Detektoren sprangen zwischen 0 und N ms. Jetzt wird
// in Ticks summiert und erst bei der Ausgabe in ms umgerechnet.
// ATimings = nil -> nichts zu tun (kein Tracking angefordert).
procedure AccumulateDetectorTicks(
  ATimings: TDictionary<string, TPair<Int64, Integer>>;
  const AName: string; AElapsedTicks: Int64);
// Ticks -> ms mit Nachkommastellen; AFrequency = TStopwatch.Frequency.
// AFrequency <= 0 liefert 0 (kein Zeitgeber, keine Division durch 0).
function DetectorTicksToMs(ATicks, AFrequency: Int64): Double;
// Ticks -> ganze ms, abgeschnitten - fuer die "langsam!"-Logzeile, deren
// Schwelle (> 500 ms) und Format ('%d ms') unveraendert bleiben.
function DetectorTicksToWholeMs(ATicks, AFrequency: Int64): Int64;

implementation

// noinspection-file BeginEndRequired, BooleanParam, ConsecutiveSection, DuplicateBlock, ExceptOnException, GroupedDeclaration, InsecureCryptoAlgorithm, MissingUnitHeader, MultipleExit, NestedRoutine, NestedTry, NilComparison, RaisingRawException, RedundantBoolean, RedundantJump, TodoComment, TooLongLine, UnsortedUses, UnusedParameter, UnusedRoutine
// InsecureCryptoAlgorithm: die Detektor-Registrierung enthaelt die Krypto-Pre-
// Filter-Keywords ['md5','sha1','des','rc4',...] - Self-Match, kein Einsatz.
// Detector-Run-Loop: outer except E: Exception fuer per-File-Crash-Recovery
// (eine kaputte Datei darf den ganzen Scan nicht reissen). Phase-Tracking
// im scan.log dokumentiert die Ursache.

uses
  uGateStats,   // gGateHits - Parallel-Gate, s. UseParallel
  {$IFDEF MSWINDOWS}
  // Winapi.Windows bleibt unter Windows fuer unveraenderte Namensaufloesung
  // (FindClose-Falle, Delphi-Falle Nr. 4) - nicht entfernen; Diagnose ueber
  // uCrashDiag.DebugTrace.
  Winapi.Windows,
  {$ENDIF}
  System.IOUtils, System.Diagnostics,
  // Perf Stufe 2 (2026-07-25): Per-File-Parallelisierung des Main-Loops.
  System.Threading, System.SyncObjs, uParallelScan,
  uStaticFiles, uParser2, uAstNode,
  uLeakDetector2, uCodeSmells2, uSQLInjection, uHardcodedSecret,
  uFormatMismatch, uConcatToFormat, uUnusedUses, uWithStatement,
  uGotoStatement, uTabulationCharacter, uTooLongLine, uTrailingWhitespace,
  uLowercaseKeyword, uNoSonarMarker, uEmptyArgumentList,
  uInlineAssembly, uTrailingCommaArgList, uDigitGrouping,
  uCommentedOutCode, uUnitLevelKeywordIndent, uRedundantBoolean,
  uEmptyInterface, uInterfaceGuid, uParamNameMismatch, uParamNameScan, uAssertMessage, uExplicitTObjectInheritance,
  uGroupedDeclaration, uEmptyBlock, uExceptOnException,
  uConsecutiveSection, uRedundantJump, uClassPerFile,
  uSuperfluousSemicolon, uEmptyFinallyBlock, uAssignedAndAssignedNil,
  uFreeAndNilHint, uAvoidOut, uEmptyVisibilitySection,
  uLegacyInitializationSection, uPublicField, uNestedTry,
  uCaseStatementSize, uEmptyFile, uSourceEncoding, uTwiceInheritedCalls,
  uRedundantParentheses, uConsecutiveVisibility,
  uConstructorWithoutInherited, uDestructorWithoutInherited, uRedundantConditional,
  uIfElseBegin, uPointerName,
  uBeginEndRequired, uNestedRoutines,
  uFieldName, uTypeName,
  uInterfaceName, uMethodName,
  uReversedForRange, uSelfAssignment, uVirtualCallInCtor, uLengthUnderflow,
  uVisibilityCheck,
  uUnusedLocal, uUnusedParameter, uTautologicalExpr,
  uComparisonPrecedence,   // SCA202 - not/and/or/xor vor Vergleichen
  uSqlDangerousStatement,
  uNilDeref, uMissingFinally, uDivByZero, uDeadCode,
  uLongMethod, uLongParamList, uMagicNumbers, uDuplicateString,
  uHardcodedPath, uDebugOutput, uDeepNesting,
  uHardcodedIpAddress,   // SCA200 - IP-Adressen in String-Literalen
  uHardcodedIpInConfig,  // SCA201 - IP-Adressen in .ini (Konfigurations-Durchlauf)
  uLoopPastHighBound,    // SCA203 - for-Schleife einen Index zu weit
  uFunctionNameResult,   // SCA204/SCA205 - Funktionsname statt Result
  uFormatterMarker,      // SCA206 - Formatter-Marker {(*} / {*)} kaputt oder ohne Partner
  uProjectDesignerRefs,  // SCA213 - Formular-Unit ohne {$R *.dfm} (SCA209-217 sonst ueber uEngineApi)
  uDataSetFilterInjection, // SCA218 - TDataSet.Filter aus unmaskierter Eingabe
  uIdeNotifierExceptionEscape, // SCA219 - Ausnahme verlaesst IDE-Notifier-Callback
  uStrictUtf8FileRead,   // SCA220 - Datei streng als UTF-8 gelesen ohne try..except
  uTodoComment, uEmptyMethod, uFieldLeak, uDuplicateBlock,
  uCyclomaticComplexity, uCustomRuleDetector,
  uDfmAnalysisRunner, uDfmRepoIndex, uSymbolReferenceIndex, uTypeIndex, uAstFileCache,
  uInterfaceGuidIndex,       // SCA198 - scan-weite GUID-Eindeutigkeit
  uCrashDiag,        // auswertbarer Fehlertext statt roher RTL-Meldung
  uDetectorUtils,    // CommonDirOf (ScanRootDir-Anker der tplFixtureDir-Gates)
  uFileTextCache, uAnalyzeContext,
  uSuppression, uCustomClassDiscovery, uPathOverrides, uConfidenceFilter,
  uEvidenceTiering,  // K2 Stufe 1 - Severity-Deckel nach Konfidenz (Post-Filter)
  uSynchronizeInDestructor, uLockWithoutTryFinally,
  uPerfHotspots, uConcurrencyExt, uRestHttpSecurity,
  uPublicMemberWithoutDoc, uNamingExt,  uRuleCatalog,
  uRoutineResultAssigned, uManagedResultUninit, uReRaiseException, uCastAndFree, uMissingRaise,
  uInstanceInvokedConstructor, uInheritedMethodEmpty, uNilComparison,
  uRaisingRawException, uDateFormatSettings, uUnicodeToAnsiCast,
  uCharToCharPointerCast, uIfThenShortCircuit,
  uExceptionTooGeneral, uRaiseOutsideExcept,
  uUseAfterFree, uAbstractNotImpl, uLeakInConstructor, uIntegerOverflow,
  uGodClass, uFreeWithoutNil, uMultipleExit, uLargeClass, uUnsortedUses,
  uMissingUnitHeader,
  uFloatEquality, uExceptInDestructor, uBooleanParam,
  uUnusedPrivateMethod, uCanBeClassMethod, uMissingOverride,
  uBoolAlwaysTrue, uConstantReturn, uHardcodedString,
  uUnpairedLock, uMoveSizeOfPointer, uWithMultipleTargets,
  uGetMemWithoutFreeMem, uSetLengthAppendInLoop, uPointerArithmeticOnString,
  uEmptyOnHandler, uStringFromPointer, uPointerSubtraction,
  uInsecureCryptoAlgorithm, uCommandInjection, uInsecureRandom,
  uDefaultCaseInCaseStatement, uAssertWithSideEffect, uConstStringParameter,
  uCompilerDirectiveScope, uBooleanPropertyNaming,
  uVariantTypeMisuse, uTObjectListWithoutOwnership, uAnonMethodCaptureLoopVar,
  uCognitiveComplexity, uThreadFreeOnTerminateWithRef, uPathTraversal,
  uAttributeIgnoreWithoutReason, uAttributeDuplicate,
  uAttributeCategoryWithoutString, uAttributeTestFixtureWithoutTests,
  uAttributeMisalignment,
  uUnusedRoutine, uUninitVar;

type
  // Run-Methode pro Detektor: einheitliche Signatur, damit alle in einem
  // Array iteriert werden koennen.
  TDetectorRun = reference to procedure(Root: TAstNode; const FileName: string;
    Results: TObjectList<TLeakFinding>; Ctx: TAnalyzeContext);
  // 3-Parameter-Variante (ohne Ctx) fuer Detektoren, deren AnalyzeUnit den
  // TAnalyzeContext nicht entgegennimmt. AddD3 in BuildAllDetectors adaptiert
  // sie GENAU EINMAL auf TDetectorRun - statt 68 identischer Inline-Closures
  // an den Registrierungs-Call-Sites (Boilerplate-Abbau 2026-07-04).
  TDetectorRun3 = reference to procedure(Root: TAstNode; const FileName: string;
    Results: TObjectList<TLeakFinding>);
  TDetectorEntry = record
    Name            : string;
    Kind            : TFindingKind;       // Anker-/Repraesentant-Kind fuer Profile-/Severity-Filter
    // [23] (Core-Audit 2026-07-17): weitere Kinds, die dieser EINE Detektor
    // emittiert (Multi-Kind-Detektoren, z.B. PerfHotspots = SCA110 + SCA111 +
    // SCA112). Bei Single-Kind-Detektoren leer ([]) -> Filter byte-identisch
    // zu vorher. Verhindert, dass ein Profil, das nur einen Neben-Kind
    // aktiviert, den ganzen Detektor am Anker-Kind vorbei skippt.
    ExtraKinds      : TFindingKinds;
    Run             : TDetectorRun;
    DefaultSeverity : TLeakSeverity;      // gecached aus TRuleCatalog -
                                          // Catalog-Lookup nur EINMAL beim
                                          // Build, nicht pro File
    // Pre-Filter-Tokens (lowercase). Wenn nicht-leer: vor dem Detector-
    // Run wird die lower-cased Datei nach einem dieser Tokens durchsucht;
    // findet keiner ein Vorkommen, wird der Detector geskippt.
    // Beispiel: 'shellexecute' fuer CommandInjection - 99% aller Files
    // haben das nicht und sparen den AST-Walk.
    // Sicherheitsregel: Tokens muessen NOTWENDIGE Substrings sein - nicht
    // hinreichend. False-Positives (Token vorhanden aber Detector findet
    // nichts) sind OK; False-Negatives (Token fehlt aber echte Treffer
    // werden geskippt) waeren Korrektheits-Regression.
    RequiredTokensLow : TArray<string>;
  end;
  // Callbacks fuer den Aufrufer (Logging / Fehler-Reporting), damit
  // RunAllDetectors selbst kein Wissen ueber LogStream/FileError-Liste hat.
  TDetectorTimeProc  = reference to procedure(const Name: string; ElapsedTicks: Int64);
  TDetectorErrorProc = reference to procedure(const Name, ErrMsg: string);

const
  // Headroom ueber dem aktuellen Detector-Count (~170). Verhindert das
  // O(n^2)-SetLength-Wachstum waehrend BuildAllDetectors; bei Erreichen
  // dieser Grenze gibt es spaeter eine Range-Exception statt eines stillen
  // O(n^2)-Pfades.
  DETECTOR_CAPACITY = 220;
  // Meldetext eines Detektor-Fehlers (fkFileReadError): Hauptlauf seriell
  // und parallel, Konfigurations-Durchlauf.
  DETECTOR_FAILED_FMT = 'Detector %s failed: %s';

var
  // Unit-globale Detector-Liste. Wird deterministisch in der unit-
  // initialization gebaut (s. Datei-Ende) und ist danach read-only fuer
  // die Programm-Laufzeit. Spart ~170 Closure-Allokationen pro Datei
  // (vorher wurde die Liste in RunAllDetectors pro File neu aufgebaut).
  // Audit 2026-07: vorher lazy beim ersten Scan mit Length()=0-Check -
  // ein Datenrennen sobald zwei Scans erstmals parallel starten
  // (SetLength-Trim macht Length<>0 bevor die Liste fertig ist).
  gDetectors : TArray<TDetectorEntry>;
  // Deduplizierte Liste ALLER Pre-Filter-Tokens (lowercase) aus allen
  // tagged Detektoren. Wird in BuildAllDetectors gefuellt. RunAllDetectors
  // baut pro File EIN Token-Presence-Set ueber genau diese Tokens (statt
  // pro Detector einzeln Pos zu rufen - der waere ~24x doppelt fuer
  // shared Tokens wie '.free' / 'tcriticalsection').
  gAllPrefilterTokensLow : TArray<string>;
  // Perf (2026-07-05): P4-token-prefilter - Erstzeichen-Index (CSR-Layout)
  // ueber gAllPrefilterTokensLow fuer den Single-Pass-Prefilter in
  // RunAllDetectors.EnsureTokenSet. Fuer ein Erstzeichen c stehen die
  // Token-Indizes in
  //   gPrefilterBucketTokens[gPrefilterBucketStart[Ord(c)] ..
  //                          gPrefilterBucketStart[Ord(c)+1] - 1].
  // Wird einmalig in BuildAllDetectors gebaut, danach read-only fuer die
  // Programm-Laufzeit (gleicher Lifecycle wie gDetectors). Leere Tokens
  // werden NICHT einsortiert (Pos(''...)=0 -> matchen nie, Semantik
  // erhalten); Tokens mit Erstzeichen > #255 (heute keine) laufen als
  // Fallback weiter ueber Pos (gPrefilterTokensWideFirst).
  gPrefilterBucketStart     : array[0..256] of Integer;
  gPrefilterBucketTokens    : TArray<Integer>;
  gPrefilterTokensWideFirst : TArray<Integer>;

procedure BuildAllDetectors; forward;

procedure EnsureDetectorsBuilt; inline;
// Seit dem initialization-Build nur noch Sicherheitsnetz (idempotent).
begin
  if Length(gDetectors) = 0 then BuildAllDetectors;
end;

function IsDetectorEnabled(const D: TDetectorEntry;
  AIncludeUsesCheck: Boolean; AContext: TAnalyzeContext): Boolean;
// Filter-Eval pro Scan-Aufruf. Wandert hierhin aus dem alten Add()-
// Helper, damit die Detector-Liste statisch gecached werden kann -
// Filter-State (DetectorEnabledKinds, DetectorMinSeverity,
// AIncludeUsesCheck) kann sich zwischen Scans aendern.
// TD-1 (2026-07-06): Kind-/Severity-Filter jetzt aus AContext.Config (via
// Cfg*-Helfer) statt direkt vom uSCAConsts-Global; AContext=nil faellt auf
// das Global zurueck (byte-identisch, da Config==Globals gesnapshottet ist).
var
  EnKinds : TFindingKinds;
begin
  // UnusedUses-Opt-out: laeuft nur bei explizit angeforderter Uses-Pruefung
  // (frueher: hartes Skip:=True nach dem Add, jetzt im Filter).
  if (D.Kind = fkUnusedUses) and not AIncludeUsesCheck then Exit(False);

  // DfmAnalysis-Adapter: laeuft immer, weil intern ~20 DFM-Detektor-Kinds
  // emittiert werden. Profile/Severity-Filter greift dann in der Post-
  // Filter-Schleife auf Finding-Ebene. Identifikation per Name weil der
  // Kind (fkDfmDefaultName) nur Repraesentant ist.
  if D.Name = 'DfmAnalysis' then Exit(True);

  // SourceEncoding-Adapter: EIN Detektor emittiert 10 Encoding-/Unicode-Sicherheit-
  // Kinds (SCA185-193: Utf8NoBom/InvalidUtf8/ControlChar/BidiOverride/AnsiNonAscii/
  // Utf16/Utf32/InvisibleChar/NonAsciiIdentifier; SCA207 FragileNonAsciiIdentifier).
  // Der Read (eigener ReadAllBytes, + optional EIN Lex-Durchgang und die S4-Code-
  // Sicht) wird nur getriggert wenn mind. EIN Kind aktiv
  // ist (Perf-Gate); die Post-Filter-Schleife dropt einzeln deaktivierte Kinds auf
  // Finding-Ebene. Kind (fkSourceUtf8NoBom) ist nur Repraesentant fuer AddD.
  if D.Name = 'SourceEncoding' then
  begin
    EnKinds := CfgEnabledKinds(AContext);
    Exit( (EnKinds = [])
          or (fkSourceUtf8NoBom in EnKinds)
          or (fkSourceInvalidUtf8 in EnKinds)
          or (fkSourceControlChar in EnKinds)
          or (fkSourceBidiOverride in EnKinds)
          or (fkSourceAnsiNonAscii in EnKinds)
          or (fkSourceUtf16 in EnKinds)
          or (fkSourceUtf32 in EnKinds)
          or (fkSourceInvisibleChar in EnKinds)
          or (fkSourceNonAsciiIdentifier in EnKinds)
          // SCA207 (2026-11-06): ohne diese Zeile liefe die Familie bei
          // einem Profil, das nur SCA207 fuehrt, gar nicht.
          or (fkFragileNonAsciiIdentifier in EnKinds) );
  end;

  // Profile-Whitelist: leere Menge = kein Filter, sonst muss Kind drin sein.
  // Einmal in ein Local lesen (Hot-Path: ~145 Detektoren x N Dateien).
  EnKinds := CfgEnabledKinds(AContext);
  // [23] (Core-Audit 2026-07-17): Multi-Kind-Detektoren nicht am Anker-Kind
  // vorbei skippen - der Detektor laeuft, wenn ANKER ODER ein Neben-Kind im
  // Profil aktiv ist. ExtraKinds ist bei Single-Kind-Detektoren [] -> die
  // Bedingung ist dann identisch zu vorher (D.ExtraKinds * EnKinds = []).
  if (EnKinds <> []) and not ((D.Kind in EnKinds) or (D.ExtraKinds * EnKinds <> [])) then
    Exit(False);

  // Severity-Schwellwert. lsError=0 < lsWarning=1 < lsHint=2 - groesserer
  // Ord = lockerer Schwellwert. Detector skippen wenn seine Default-
  // Severity strenger ist als der konfigurierte Min-Threshold.
  // [23]: Bei Multi-Kind-Detektoren zaehlt die STRENGSTE (kleinster Ord)
  // Severity ueber alle Kinds - so wird der Detektor nicht gedroppt, wenn
  // sein Anker-Kind zwar zu schwach, ein Neben-Kind aber streng genug ist
  // (z.B. Anker=Hint, Neben-Kind=Error). Die Post-Filter-Schleife verwirft
  // die zu-schwachen Kinds anschliessend pro Finding. Single-Kind: no-op.
  var SevOrd := Ord(D.DefaultSeverity);
  if D.ExtraKinds <> [] then
  begin
    var ek : TFindingKind;
    for ek := Low(TFindingKind) to High(TFindingKind) do
      if (ek in D.ExtraKinds) and
         (Ord(TRuleCatalog.GetRuleCanonical(ek).DefaultSeverity) < SevOrd) then
        SevOrd := Ord(TRuleCatalog.GetRuleCanonical(ek).DefaultSeverity);
  end;
  if SevOrd > Ord(CfgMinSeverity(AContext)) then Exit(False);

  Result := True;
end;

procedure BuildAllDetectors;
// Wird einmal pro Prozess-Lebenszeit aufgerufen (EnsureDetectorsBuilt).
// Allokiert das Detector-Array vor (DETECTOR_CAPACITY), trimmt am Ende
// auf die tatsaechliche Anzahl. Severity wird einmalig aus dem
// TRuleCatalog gezogen und gecached.
var
  Count : Integer;
  // Perf (2026-07-05): P4-token-prefilter - Zaehl-/Cursor-Array fuer den
  // Counting-Sort beim Aufbau des Erstzeichen-Index (s. Datei-Kopf,
  // gPrefilterBucketStart).
  CntPerFirst : array[0..255] of Integer;

  procedure AddD(const AName: string; AKind: TFindingKind; ARun: TDetectorRun);
  overload;
  begin
    // Count (outer-var von BuildAllDetectors) wird im outer-body initialisiert
    // bevor AddD aufgerufen wird; FP des Nested-Closure-Pattern.
    if Count >= Length(gDetectors) then
      raise Exception.CreateFmt(
        'BuildAllDetectors: DETECTOR_CAPACITY (%d) ueberschritten - ' +
        'Konstante erhoehen', [Length(gDetectors)]);
    gDetectors[Count].Name            := AName;
    gDetectors[Count].Kind            := AKind;
    gDetectors[Count].ExtraKinds      := [];   // [23]: Default Single-Kind (Multi-Kind opt-in nach dem AddD-Aufruf)
    gDetectors[Count].Run             := ARun;
    gDetectors[Count].DefaultSeverity := TRuleCatalog.GetRuleCanonical(AKind).DefaultSeverity;
    SetLength(gDetectors[Count].RequiredTokensLow, 0);
    Inc(Count);
  end;

  // Overload mit Pre-Filter-Tokens. AddD-Aufrufer liefern lowercase
  // Tokens; ist NOTWENDIGE Substring-Bedingung (s. Doku TDetectorEntry).
  procedure AddD(const AName: string; AKind: TFindingKind; ARun: TDetectorRun;
    const ARequiredTokensLow: array of string); overload;
  var
    i : Integer;
  begin
    AddD(AName, AKind, ARun);
    SetLength(gDetectors[Count - 1].RequiredTokensLow, Length(ARequiredTokensLow));
    for i := 0 to High(ARequiredTokensLow) do
      gDetectors[Count - 1].RequiredTokensLow[i] := ARequiredTokensLow[i];
  end;

  // Registrierung fuer 3-Parameter-Detektoren (AnalyzeUnit ohne Ctx):
  // kapselt die Ctx-verwerfende Adapter-Closure GENAU EINMAL - die
  // Call-Sites uebergeben die Methodenreferenz direkt (2026-07-04).
  // Die Closure captured nur ARun3 (eigener Parameter von AddD3, nicht
  // outer-frame) - kein E2555-Capture-Problem.
  procedure AddD3(const AName: string; AKind: TFindingKind; ARun3: TDetectorRun3);
  overload;
  begin
    AddD(AName, AKind,
      procedure(R: TAstNode; const F: string; L: TObjectList<TLeakFinding>;
        Ctx: TAnalyzeContext)
      begin
        ARun3(R, F, L);
      end);
  end;

  // Overload mit Pre-Filter-Tokens - identische Token-Semantik wie die
  // AddD-Token-Overload (Tokens auf den zuletzt registrierten Eintrag).
  procedure AddD3(const AName: string; AKind: TFindingKind; ARun3: TDetectorRun3;
    const ARequiredTokensLow: array of string); overload;
  var
    i : Integer;
  begin
    AddD3(AName, AKind, ARun3);
    SetLength(gDetectors[Count - 1].RequiredTokensLow, Length(ARequiredTokensLow));
    for i := 0 to High(ARequiredTokensLow) do
      gDetectors[Count - 1].RequiredTokensLow[i] := ARequiredTokensLow[i];
  end;

begin
  SetLength(gDetectors, DETECTOR_CAPACITY);
  Count := 0;

  AddD('Leak',             fkMemoryLeak,      TLeakDetector2.AnalyzeUnit);   // TD-1 2c: AContext-fuehrend (LeakyClasses aus Ctx)
  AddD3('EmptyExcept',     fkEmptyExcept,     TEmptyExceptDetector2.AnalyzeUnit);
  AddD3('SQLInjection',    fkSQLInjection,    TSQLInjectionDetector.AnalyzeUnit);
  AddD3('HardcodedSecret', fkHardcodedSecret, THardcodedSecretDetector.AnalyzeUnit);
  AddD3('FormatMismatch',  fkFormatMismatch,  TFormatMismatchDetector.AnalyzeUnit);
  AddD3('ConcatToFormat',  fkConcatToFormat,  TConcatToFormatDetector.AnalyzeUnit);
  AddD('WithStatement',   fkWithStatement,   TWithStatementDetector.AnalyzeUnit, ['with ']);
  AddD('GotoStatement',   fkGotoStatement,   TGotoStatementDetector.AnalyzeUnit, ['goto ']);
  AddD('TabulationCharacter', fkTabulationCharacter, TTabulationCharacterDetector.AnalyzeUnit);
  AddD('TooLongLine',     fkTooLongLine,     TTooLongLineDetector.AnalyzeUnit);
  AddD('TrailingWhitespace', fkTrailingWhitespace, TTrailingWhitespaceDetector.AnalyzeUnit);
  AddD('LowercaseKeyword', fkLowercaseKeyword, TLowercaseKeywordDetector.AnalyzeUnit);
  AddD('NoSonarMarker',   fkNoSonarMarker,   TNoSonarMarkerDetector.AnalyzeUnit, ['nosonar']);
  AddD('EmptyArgumentList',fkEmptyArgumentList,TEmptyArgumentListDetector.AnalyzeUnit);
  AddD('InlineAssembly',  fkInlineAssembly,  TInlineAssemblyDetector.AnalyzeUnit, ['asm']);
  AddD('TrailingCommaArgList',fkTrailingCommaArgList,TTrailingCommaArgListDetector.AnalyzeUnit);
  AddD('DigitGrouping',   fkDigitGrouping,   TDigitGroupingDetector.AnalyzeUnit);
  AddD('CommentedOutCode',fkCommentedOutCode,TCommentedOutCodeDetector.AnalyzeUnit);
  AddD('UnitLevelKeywordIndent',fkUnitLevelKeywordIndent,TUnitLevelKeywordIndentDetector.AnalyzeUnit);
  AddD('RedundantBoolean',fkRedundantBoolean,TRedundantBooleanDetector.AnalyzeUnit);
  AddD('EmptyInterface',  fkEmptyInterface,  TEmptyInterfaceDetector.AnalyzeUnit);
  // SCA197 + SCA198: eine Unit, zwei Kinds. Der Anker ist SCA197; ohne
  // ExtraKinds wuerde ein Profil, das NUR SCA198 fuehrt, den Detektor am
  // Anker vorbei ueberspringen (s. Kommentar bei PerfHotspots).
  // Kein Token-Prefilter: 'interface' steht in JEDER .pas (Unit-Sektion),
  // der Filter wuerde also nie filtern und nur kosten.
  AddD('InterfaceGuid',   fkInterfaceWithoutGuid,
       TInterfaceGuidDetector.AnalyzeUnit);
  gDetectors[Count - 1].ExtraKinds := [fkDuplicateInterfaceGuid];
  // SCA199: ParamByName-Namen gegen die :Platzhalter im SQL derselben Query.
  // Vorfilter: ohne einen dieser Parameterzugriffe kann die Regel nichts
  // melden - sie braucht mindestens einen. EINE Liste mit dem Detektor-
  // Vorfilter je Routine (PARAM_ACCESS_WORDS, uParamNameScan); die zweite
  // Kopie hier hatte SetComplexVariable/SetLongVariable verloren.
  AddD('ParamNameMismatch', fkParamNameMismatch,
       TParamNameMismatchDetector.AnalyzeUnit, PARAM_ACCESS_WORDS);
  AddD('AssertMessage',   fkAssertMessage,   TAssertMessageDetector.AnalyzeUnit);
  AddD('ExplicitTObjectInheritance',fkExplicitTObjectInheritance,TExplicitTObjectInheritanceDetector.AnalyzeUnit);
  AddD('GroupedDeclaration',fkGroupedDeclaration,TGroupedDeclarationDetector.AnalyzeUnit);
  AddD('EmptyBlock',      fkEmptyBlock,      TEmptyBlockDetector.AnalyzeUnit);
  AddD('ExceptOnException',fkExceptOnException,TExceptOnExceptionDetector.AnalyzeUnit);
  AddD('ConsecutiveSection',fkConsecutiveSection,TConsecutiveSectionDetector.AnalyzeUnit);
  AddD('RedundantJump',   fkRedundantJump,   TRedundantJumpDetector.AnalyzeUnit);
  AddD('ClassPerFile',    fkClassPerFile,    TClassPerFileDetector.AnalyzeUnit);
  AddD('SuperfluousSemicolon',fkSuperfluousSemicolon,TSuperfluousSemicolonDetector.AnalyzeUnit);
  AddD('EmptyFinallyBlock',fkEmptyFinallyBlock,TEmptyFinallyBlockDetector.AnalyzeUnit);
  AddD('AssignedAndAssignedNil',fkAssignedAndAssignedNil,TAssignedAndAssignedNilDetector.AnalyzeUnit);
  AddD('FreeAndNilHint',  fkFreeAndNilHint,  TFreeAndNilHintDetector.AnalyzeUnit);
  AddD('AvoidOut',        fkAvoidOut,        TAvoidOutDetector.AnalyzeUnit);
  AddD('EmptyVisibilitySection',fkEmptyVisibilitySection,TEmptyVisibilitySectionDetector.AnalyzeUnit);
  AddD('LegacyInitializationSection',fkLegacyInitializationSection,TLegacyInitializationSectionDetector.AnalyzeUnit);
  AddD('PublicField',     fkPublicField,     TPublicFieldDetector.AnalyzeUnit);
  AddD('NestedTry',       fkNestedTry,       TNestedTryDetector.AnalyzeUnit);
  AddD('CaseStatementSize',fkCaseStatementSize,TCaseStatementSizeDetector.AnalyzeUnit);
  AddD('EmptyFile',       fkEmptyFile,       TEmptyFileDetector.AnalyzeUnit);
  // SourceEncoding: EIN Eintrag, 10 Kinds (siehe IsDetectorEnabled-Sonderfall).
  // KEIN RequiredTokensLow - muss immer laufen (kein Token signalisiert Encoding).
  // Auch SCA207 (S4) braucht keinen: der Vorfilter vergleicht kleingeschriebene
  // ASCII-Token, ein Nicht-ASCII-Byte ist so nicht zu fassen; den Kurzschluss
  // macht Info.HasNonAscii (reine ASCII-Dateien kosten keine Code-Sicht).
  AddD('SourceEncoding',  fkSourceUtf8NoBom, TSourceEncodingDetector.AnalyzeUnit);
  AddD3('TwiceInheritedCalls',fkTwiceInheritedCalls,TTwiceInheritedCallsDetector.AnalyzeUnit);
  AddD('RedundantParentheses',fkRedundantParentheses,TRedundantParenthesesDetector.AnalyzeUnit);
  AddD('ConsecutiveVisibility',fkConsecutiveVisibility,TConsecutiveVisibilityDetector.AnalyzeUnit);
  AddD3('ConstructorWithoutInherited',fkConstructorWithoutInherited,TConstructorWithoutInheritedDetector.AnalyzeUnit);
  AddD('DestructorWithoutInherited',fkDestructorWithoutInherited,TDestructorWithoutInheritedDetector.AnalyzeUnit);
  AddD('RedundantConditional',fkRedundantConditional,TRedundantConditionalDetector.AnalyzeUnit);
  AddD('IfElseBegin',     fkIfElseBegin,     TIfElseBeginDetector.AnalyzeUnit);
  AddD('PointerName',     fkPointerName,     TPointerNameDetector.AnalyzeUnit);
  AddD('BeginEndRequired',fkBeginEndRequired,TBeginEndRequiredDetector.AnalyzeUnit);
  AddD('NestedRoutine',   fkNestedRoutine,   TNestedRoutinesDetector.AnalyzeUnit);
  AddD('FieldName',       fkFieldName,       TFieldNameDetector.AnalyzeUnit);
  AddD('TypeName',        fkTypeName,        TTypeNameDetector.AnalyzeUnit);
  AddD('InterfaceName',   fkInterfaceName,   TInterfaceNameDetector.AnalyzeUnit);
  // AContext-fuehrend seit dem tplFixtureDir-Anker (ScanRootDir)
  AddD('MethodName',       fkMethodName,      TMethodNameDetector.AnalyzeUnit);
  // PAKET 9008 UMGESETZT (2026-09-14): der Vorfilter war INVERTIERT.
  // Er verlangte 'downto' - also das Token der KORREKTEN Form. Die
  // Regel sucht aber 'for i := 10 to 1 do', den Fall, in dem jemand
  // downto VERGESSEN hat. Wer es vergisst, hat es womoeglich nirgends
  // im File stehen; genau dann wurde nicht gescannt.
  //
  // An der Exe belegt, Minimalpaar - einziger Unterschied ist eine
  // zweite, voellig unbeteiligte Schleife MIT downto:
  //     nur 'for i := 10 to 1 do'                    0 Funde
  //     dieselbe Datei plus 'for j := 5 downto 1 do' 1 Fund
  //
  // 91,2 % der .pas-Dateien (12.244 von 13.419) trugen kein 'downto'
  // und waren damit blind. KORPUSWIRKUNG TROTZDEM NULL: in denselben
  // 13.419 Dateien gibt es KEINE einzige Schleife dieser Form, weder in
  // den gescannten noch in den blinden. Der Fehler ist ein stiller
  // Nullzeilen-Bug, den dieser Korpus schlicht nicht enthaelt - die
  // Blindheit war real, ihr Ertrag hier ist leer.
  //
  // NEUES TOKEN 'for ': das Muster braucht eine Zaehlschleife, und
  // billiger laesst sich diese Regel nicht vorfiltern.
  //
  // NACH DEM BAU GEMESSEN (--time-detectors): der Detektor sieht jetzt
  // 8.964 Dateien statt 1.175, also +7.790. Er kostet dabei 1.196 ms
  // von 343 s Gesamtlauf - 0,35 %. Da das SEIN GESAMTAUFWAND ist, sind
  // die Mehrkosten der Erweiterung damit nach oben abgeschlossen.
  // 4.454 Dateien ohne 'for ' bleiben weiterhin uebersprungen.
  AddD('ReversedForRange',fkReversedForRange,TReversedForRangeDetector.AnalyzeUnit, ['for ']);
  AddD3('SelfAssignment',  fkSelfAssignment,  TSelfAssignmentDetector.AnalyzeUnit);
  AddD3('MissingRaise',    fkMissingRaise,    TMissingRaiseDetector.AnalyzeUnit);
  AddD3('RoutineResultUnassigned', fkRoutineResultUnassigned, TRoutineResultAssignedDetector.AnalyzeUnit);
  // SCA196: kein Token-Praefilter - das Gate ist der Return-Typ, nicht ein
  // Quelltext-Token ('result' stuende in praktisch jeder Datei).
  AddD3('ManagedResultUninit', fkManagedResultUninit, TManagedResultUninitDetector.AnalyzeUnit);
  AddD3('ReRaiseException', fkReRaiseException, TReRaiseExceptionDetector.AnalyzeUnit);
  AddD3('CastAndFree',     fkCastAndFree,     TCastAndFreeDetector.AnalyzeUnit);
  // Track C Opt-in (Runde 3): AContext-fuehrend (record-value-type-Gegenprobe
  // via CtxTypeIndex) -> AddD statt AddD3, damit der Ctx durchgereicht wird.
  AddD('InstanceInvokedConstructor', fkInstanceInvokedConstructor, TInstanceInvokedConstructorDetector.AnalyzeUnit);
  AddD('InheritedMethodEmpty', fkInheritedMethodEmpty, TInheritedMethodEmptyDetector.AnalyzeUnit, ['override']);  // Q14: liest Deklaration + Quelltext
  AddD3('NilComparison',   fkNilComparison,   TNilComparisonDetector.AnalyzeUnit);
  AddD3('RaisingRawException', fkRaisingRawException, TRaisingRawExceptionDetector.AnalyzeUnit);
  AddD3('DateFormatSettings', fkDateFormatSettings, TDateFormatSettingsDetector.AnalyzeUnit);
  AddD('UnicodeToAnsiCast', fkUnicodeToAnsiCast, TUnicodeToAnsiCastDetector.AnalyzeUnit);
  AddD3('CharToCharPointerCast', fkCharToCharPointerCast, TCharToCharPointerCastDetector.AnalyzeUnit);
  AddD3('IfThenShortCircuit', fkIfThenShortCircuit, TIfThenShortCircuitDetector.AnalyzeUnit);
  AddD('ExceptionTooGeneral', fkExceptionTooGeneral, TExceptionTooGeneralDetector.AnalyzeUnit);
  AddD3('RaiseOutsideExcept', fkRaiseOutsideExcept, TRaiseOutsideExceptDetector.AnalyzeUnit);
  AddD('UseAfterFree', fkUseAfterFree, TUseAfterFreeDetector.AnalyzeUnit, ['.free', 'freeandnil']);
  AddD3('AbstractNotImpl', fkAbstractNotImpl, TAbstractNotImplDetector.AnalyzeUnit);
  AddD3('LeakInConstructor', fkLeakInConstructor, TLeakInConstructorDetector.AnalyzeUnit);
  AddD('IntegerOverflow', fkIntegerOverflow, TIntegerOverflowDetector.AnalyzeUnit, ['int64']);
  AddD('GodClass', fkGodClass, TGodClassDetector.AnalyzeUnit);
  AddD3('FreeWithoutNil', fkFreeWithoutNil, TFreeWithoutNilDetector.AnalyzeUnit);
  AddD3('MultipleExit', fkMultipleExit, TMultipleExitDetector.AnalyzeUnit);
  AddD('LargeClass', fkLargeClass, TLargeClassDetector.AnalyzeUnit);
  AddD3('UnsortedUses', fkUnsortedUses, TUnsortedUsesDetector.AnalyzeUnit);
  AddD('MissingUnitHeader', fkMissingUnitHeader, TMissingUnitHeaderDetector.AnalyzeUnit);
  AddD('FloatEquality', fkFloatEquality, TFloatEqualityDetector.AnalyzeUnit, ['double', 'single', 'extended', 'currency', 'real']);
  AddD3('ExceptInDestructor', fkExceptInDestructor, TExceptInDestructorDetector.AnalyzeUnit);
  AddD3('BooleanParam', fkBooleanParam, TBooleanParamDetector.AnalyzeUnit);
  AddD('UnusedPrivateMethod', fkUnusedPrivateMethod, TUnusedPrivateMethodDetector.AnalyzeUnit);
  AddD3('CanBeClassMethod', fkCanBeClassMethod, TCanBeClassMethodDetector.AnalyzeUnit);
  AddD3('MissingOverride', fkMissingOverride, TMissingOverrideDetector.AnalyzeUnit);
  AddD('BoolAlwaysTrue', fkBoolAlwaysTrue, TBoolAlwaysTrueDetector.AnalyzeUnit);
  AddD3('ConstantReturn', fkConstantReturn, TConstantReturnDetector.AnalyzeUnit);
  AddD('HardcodedString', fkHardcodedString, THardcodedStringDetector.AnalyzeUnit);
  // PAKET 9016 UMGESETZT (2026-09-14): '.lock' ergaenzt. Der
  // Detektor-Regex fuehrt '.Lock' seit jeher, der Vorfilter nicht -
  // eine Datei, die nur diese Schreibweise benutzt, wurde nie
  // gescannt.
  //
  // VOLLZAEHLIG GEMESSEN statt gesampelt (51 ist ein kleines Los):
  // jede Korpusdatei mit '.lock' und ohne eines der bisherigen Token
  // bekam eine Kommentarzeile 'tcriticalsection' angehaengt, sonst
  // unveraendert, und wurde gescannt. Ergebnis: 51 Funde in 21
  // Dateien. Von Hand beurteilt:
  //   48 x '<etwas>Safe.Lock;' (mORMot TSynLocker) - echte Sperren,
  //        Stichprobe mormot.core.datetime.pas:1856 geoeffnet:
  //        'safe.Lock; time := newtimesys; safe.UnLock;' ohne
  //        try/finally, also genau der Bug der Regel
  //    3 x Direct3D-Puffer (jvcl D3DFont.pas) - KEIN Mutex; die faengt
  //        jetzt der Lock-mit-Argumenten-Guard im Detektor ab
  // Netto also +48 echte Funde.
  //
  // NACH DEM BAU BESTAETIGT: der Referenzlauf bewegt sich um exakt +48
  // (752.409 -> 752.457), SCA153 193 -> 241, null Drops, und keine der
  // 142 anderen Regeln ruehrt sich. Alle 48 Adds nachgeprueft: 13
  // Schreibweisen, ALLE argumentlos, kein 'Lock(' darunter - die drei
  // D3D-Puffer fehlen in der Liste, der Guard greift.
  //
  // ZWEITE LUECKE DERSELBEN LISTE, gefunden von der Kontroll-Fixture
  // zum Guard: 'EnterCriticalSection' (die Windows-API, ohne Punkt)
  // steht im Regex des Detektors, aber in keinem Token - '.enter'
  // verlangt den Punkt, 'tcriticalsection' das fuehrende t. Belegt mit
  // demselben Minimalpaar: dieselbe Routine meldet 0 ohne und 1 mit
  // einer Kommentarzeile 'tcriticalsection'. Korpus: 14 Dateien
  // betroffen, ERTRAG NULL - alle 14 benutzen die API korrekt mit
  // try/finally. Blindheit real, Ausbeute leer.
  AddD('UnpairedLock', fkUnpairedLock, TUnpairedLockDetector.AnalyzeUnit, ['tcriticalsection', 'tmonitor', '.enter', '.acquire', '.lock', 'entercriticalsection']);
  // PAKET 9010 UMGESETZT (2026-09-14): der Regex des Detektors fuehrt
  // VIER Verben (Move, FillChar, CopyMemory, ZeroMemory), der Vorfilter
  // fuehrte zwei. Eine Datei, die nur CopyMemory oder ZeroMemory
  // benutzt, wurde nie gescannt.
  //
  // An der Exe belegt, vier Sonden mit demselben Muster
  // 'SizeOf(PByte)' als Groessenargument:
  //     Move(...)        1 Fund      FillChar(...)   1 Fund
  //     CopyMemory(...)  0           ZeroMemory(...) 0
  // und dieselben zwei Nuller melden, sobald irgendwo im File eine
  // Kommentarzeile mit 'move(' steht - der Vorfilter war die einzige
  // Ursache.
  //
  // KORPUSWIRKUNG NULL, und das ist gemessen: kein einziger der 13.419
  // Dateien enthaelt das echte Muster in einer heute blinden Datei. Die
  // 17 Textstellen, die eine erste Nachbildung fand, sind allesamt
  // 'Anzahl * SizeOf(PTyp)' - also das Kopieren eines Zeiger-ARRAYS und
  // damit korrekt. Der blinde Fleck ist trotzdem real und jetzt zu.
  AddD('MoveSizeOfPointer', fkMoveSizeOfPointer, TMoveSizeOfPointerDetector.AnalyzeUnit, ['move(', 'fillchar(', 'copymemory(', 'zeromemory(']);
  AddD('WithMultipleTargets', fkWithMultipleTargets, TWithMultipleTargetsDetector.AnalyzeUnit);
  AddD('GetMemWithoutFreeMem', fkGetMemWithoutFreeMem, TGetMemWithoutFreeMemDetector.AnalyzeUnit, ['getmem', 'allocmem', 'reallocmem']);
  AddD('SetLengthAppendInLoop', fkSetLengthAppendInLoop, TSetLengthAppendInLoopDetector.AnalyzeUnit, ['setlength']);
  AddD('PointerArithmeticOnString', fkPointerArithmeticOnString, TPointerArithmeticOnStringDetector.AnalyzeUnit, ['pchar(', 'pansichar(', 'pwidechar(']);
  AddD('EmptyOnHandler', fkEmptyOnHandler, TEmptyOnHandlerDetector.AnalyzeUnit, ['except', 'on ']);
  AddD('StringFromPointer', fkStringFromPointer, TStringFromPointerDetector.AnalyzeUnit, ['pchar(', 'pansichar(', 'pwidechar(']);
  AddD('PointerSubtraction', fkPointerSubtraction, TPointerSubtractionDetector.AnalyzeUnit, ['cardinal(', 'integer(', 'nativeuint(', 'nativeint(', 'nativeint ', 'cardinal ']);
  // Security-Familie: schwache Krypto + Command-Injection.
  AddD3('InsecureCryptoAlgorithm', fkInsecureCryptoAlgorithm, TInsecureCryptoAlgorithmDetector.AnalyzeUnit, ['md5', 'sha1', 'des', 'rc4', 'crypto', 'hash']);
  AddD3('CommandInjection', fkCommandInjection, TCommandInjectionDetector.AnalyzeUnit, ['shellexecute', 'createprocess', 'winexec']);
  // SCA167 InsecureRandom: file-Pre-Filter auf 'random' (Substring) skippt
  // grosse Files die das Wort nicht enthalten.
  AddD('InsecureRandom', fkInsecureRandom, TInsecureRandomDetector.AnalyzeUnit, ['random']);   // P7-minimal: Ctx fuer Strip-Cache
  // SCA168 DefaultCaseInCaseStatement: brauchen nur nkCaseStmt; Pre-Filter 'case'.
  AddD3('DefaultCaseInCaseStatement', fkDefaultCaseInCaseStatement, TDefaultCaseInCaseStatementDetector.AnalyzeUnit, ['case ']);
  // SCA169 AssertWithSideEffect: Pre-Filter 'assert'.
  AddD3('AssertWithSideEffect', fkAssertWithSideEffect, TAssertWithSideEffectDetector.AnalyzeUnit, ['assert']);
  // SCA170 ConstStringParameter: kein Pre-Filter (jede Unit kann Methods haben).
  AddD3('ConstStringParameter', fkConstStringParameter, TConstStringParameterDetector.AnalyzeUnit);
  // SCA171 CompilerDirectiveScope: file-Pre-Filter auf '{$' (Substring).
  AddD('CompilerDirectiveScope', fkCompilerDirectiveScope, TCompilerDirectiveScopeDetector.AnalyzeUnit, ['{$']);
  // SCA172 BooleanPropertyNaming: file-Pre-Filter auf 'boolean'.
  AddD('BooleanPropertyNaming', fkBooleanPropertyNaming, TBooleanPropertyNamingDetector.AnalyzeUnit, ['boolean']);
  // SCA173 VariantTypeMisuse: Pre-Filter 'variant' damit Files ohne komplett geskippt werden.
  AddD3('VariantTypeMisuse', fkVariantTypeMisuse, TVariantTypeMisuseDetector.AnalyzeUnit, ['variant']);
  // SCA174 TObjectListWithoutOwnership: Pre-Filter 'tlist<' faengt Generic-Pattern.
  // Track C Opt-in (Runde 3): AContext-fuehrend (record-value-type-Gegenprobe via
  // CtxTypeIndex) -> AddD statt AddD3, damit der Ctx durchgereicht wird.
  AddD('TObjectListWithoutOwnership', fkTObjectListWithoutOwnership, TTObjectListWithoutOwnershipDetector.AnalyzeUnit, ['tlist<']);
  // SCA175 AnonMethodCaptureLoopVar: Pre-Filter 'procedure' (anonymous-Marker).
  AddD3('AnonMethodCaptureLoopVar', fkAnonMethodCaptureLoopVar, TAnonMethodCaptureLoopVarDetector.AnalyzeUnit, ['procedure']);
  // SCA176 CognitiveComplexity: kein Pre-Filter (jede Method gepruft).
  // Perf Q2: AContext-fuehrend (Schwelle einmal je Kontext statt ini je Datei).
  AddD('CognitiveComplexity', fkCognitiveComplexity, TCognitiveComplexityDetector.AnalyzeUnit);
  // SCA177 ThreadFreeOnTerminateWithRef: Pre-Filter 'freeonterminate'.
  AddD3('ThreadFreeOnTerminateWithRef', fkThreadFreeOnTerminateWithRef, TThreadFreeOnTerminateWithRefDetector.AnalyzeUnit, ['freeonterminate']);
  // SCA178 PathTraversal: Pre-Filter file-open-API tokens.
  AddD3('PathTraversal', fkPathTraversal, TPathTraversalDetector.AnalyzeUnit, ['tfilestream', 'tfile.', 'assignfile', 'fileopen', 'filecreate']);
  // SCA179-183 Attribute-Detector-Familie. Pre-Filter '[' faengt
  // Attribute-Syntax (jeder Detektor scannt file-text fuer Attribut-Patterns).
  AddD('AttributeIgnoreWithoutReason', fkAttributeIgnoreWithoutReason, TAttributeIgnoreWithoutReasonDetector.AnalyzeUnit, ['[ignore']);
  AddD('AttributeDuplicate', fkAttributeDuplicate, TAttributeDuplicateDetector.AnalyzeUnit, ['[']);
  AddD('AttributeCategoryWithoutString', fkAttributeCategoryWithoutString, TAttributeCategoryWithoutStringDetector.AnalyzeUnit, ['[category']);
  AddD('AttributeTestFixtureWithoutTests', fkAttributeTestFixtureWithoutTests, TAttributeTestFixtureWithoutTestsDetector.AnalyzeUnit, ['[testfixture']);
  AddD('AttributeMisalignment', fkAttributeMisalignment, TAttributeMisalignmentDetector.AnalyzeUnit, ['[']);
  // Dead-Code-Familie: standalone Routinen ohne Aufruf (analog SCA147 fuer
  // class-private Methoden, schliesst die Luecke top-level Routinen).
  AddD('UnusedRoutine', fkUnusedRoutine, TUnusedRoutineDetector.AnalyzeUnit);
  AddD3('VirtualCallInCtor',fkVirtualCallInCtor,TVirtualCallInCtorDetector.AnalyzeUnit);
  AddD('LengthUnderflow', fkLengthUnderflow, TLengthUnderflowDetector.AnalyzeUnit, ['length(', '.count', 'high(']);
  // VisibilityCheck emittiert vier Kinds (CanBeUnitPrivate, CanBeStrict-
  // Private, CanBeProtected, UnusedPublicMember) auf den
  // fkCanBeUnitPrivate-Anker im Profile-Filter.
  // Single-file-Modus (kein gSymbolRefIndex) - global scan abgeschaltet
  // weil zu viele False-Positives lieferte; siehe uVisibilityCheck.pas.
  AddD('VisibilityCheck',fkCanBeUnitPrivate, TVisibilityCheckDetector.AnalyzeUnit);
  // Concurrency-Detektor-Familie
  AddD3('SynchronizeInDestructor', fkSynchronizeInDestructor, TSynchronizeInDestructorDetector.AnalyzeUnit);
  AddD('LockWithoutTryFinally', fkLockWithoutTryFinally, TLockWithoutTryFinallyDetector.AnalyzeUnit, ['tcriticalsection', 'tmonitor', '.enter', '.acquire']);
  // Concurrency-Familie erweitert (SCA113-114): Thread-Lifecycle-Bugs
  AddD('ConcurrencyExt',     fkThreadResumeDeprecated, TConcurrencyExtDetector.AnalyzeUnit, ['tthread', '.synchronize', '.resume', '.queue', 'parambyname', 'fieldbyname']);
  // Performance-Hotspots (SCA110-112)
  AddD('PerfHotspots',       fkStringConcatInLoop,     TPerfHotspotsDetector.AnalyzeUnit);
  // [23] (Core-Audit 2026-07-17): PerfHotspots emittiert 3 Kinds - Anker
  // fkStringConcatInLoop (SCA110) + fkParamByNameInLoop (SCA111) +
  // fkFieldByNameInLoop (SCA112). Ohne diese Neben-Kinds skippt ein Profil,
  // das nur SCA111/112 aktiviert, den Detektor komplett am Anker vorbei.
  gDetectors[Count - 1].ExtraKinds := [fkParamByNameInLoop, fkFieldByNameInLoop];
  // REST/HTTP-Security (SCA115-116)
  AddD('RestHttpSecurity',   fkHttpInsteadOfHttps,     TRestHttpSecurityDetector.AnalyzeUnit, ['http://', 'https://', 'tls', 'ssl', 'thttp', 'idhttp', 'rest.client', '.securityprotocol']);
  // Doc-Luecken (SCA117)
  AddD('PublicMemberWithoutDoc', fkPublicMemberWithoutDoc, TPublicMemberWithoutDocDetector.AnalyzeUnit);
  // Naming-Familie erweitert (SCA118-119)
  AddD3('NamingExt',          fkExceptionName,          TNamingExtDetector.AnalyzeUnit);
  AddD('UnusedLocalVar', fkUnusedLocalVar,  TUnusedLocalDetector.AnalyzeUnit);
  // SCA166 UninitVar - lokale Variable die vor erstem Write gelesen wird.
  // Konservatives single-method-Modell (siehe Konzept_SCA166_UninitVar.md).
  AddD('UninitVar',      fkUninitVar,       TUninitVarDetector.AnalyzeUnit);
  AddD3('UnusedParameter',fkUnusedParameter, TUnusedParameterDetector.AnalyzeUnit);
  AddD('TautologicalBoolExpr',fkTautologicalBoolExpr, TTautologicalExprDetector.AnalyzeUnit);
  // SCA202 (2026-10-23): ohne Vorfilter-Token - 'or' steckt in jedem
  // 'for'/'procedure', ein Token waere keine NOTWENDIGE Bedingung.
  AddD('ComparisonPrecedence', fkComparisonPrecedence,
       TComparisonPrecedenceDetector.AnalyzeUnit);
  // AContext-fuehrend seit dem tplFixtureDir-Anker (ScanRootDir)
  AddD('SqlDangerousStatement', fkSqlDangerousStatement, TSqlDangerousStatementDetector.AnalyzeUnit);
  // UnusedUses: bleibt im Detector-Pool eingetragen; der per-Scan-Opt-out
  // (AIncludeUsesCheck=False) wird in IsDetectorEnabled() zur Laufzeit
  // ausgewertet. Frueher haerteres Skip:=True nach dem Add - jetzt
  // dynamisch, damit derselbe Detector-Cache fuer Scans mit und ohne
  // UsesCheck wiederverwendet werden kann.
  // Charge P1 (2026-10-25): AContext-fuehrend (Zeilen- und Strip-Cache des
  // Scans statt eines eigenen Strips je Datei) -> AddD statt AddD3.
  AddD('UnusedUses',       fkUnusedUses,      TUnusedUsesDetector.AnalyzeUnit);
  AddD3('NilDeref',        fkNilDeref,        TNilDerefDetector.AnalyzeUnit);
  AddD('MissingFinally',   fkMissingFinally,  TMissingFinallyDetector.AnalyzeUnit);   // TD-1 2c: AContext-fuehrend (LeakyClasses aus Ctx)
  AddD3('DivByZero',       fkDivByZero,       TDivByZeroDetector.AnalyzeUnit);
  AddD('DeadCode',         fkDeadCode,        TDeadCodeDetector.AnalyzeUnit);   // multi-line-Exit-Guard 2026-07-26: AContext-fuehrend (gestrippte Quellzeilen fuer Klammer-Balance)
  // TD-1 (2026-07-06): jetzt AContext-fuehrend (Schwellen aus Ctx.Config) -> AddD statt AddD3.
  AddD('LongMethod',      fkLongMethod,      TLongMethodDetector.AnalyzeUnit);
  AddD('LongParamList',   fkLongParamList,   TLongParamListDetector.AnalyzeUnit);
  AddD3('MagicNumber',     fkMagicNumber,     TMagicNumberDetector.AnalyzeUnit);
  AddD3('DuplicateString', fkDuplicateString, TDuplicateStringDetector.AnalyzeUnit);
  AddD('HardcodedPath',   fkHardcodedPath,   THardcodedPathDetector.AnalyzeUnit);
  // SCA200 (2026-10-09): ohne Vorfilter-Token - Ziffern, '.' und ':' stehen
  // in jeder Datei, ein Token waere keine NOTWENDIGE Bedingung (Regel bei
  // RequiredTokensLow). SCA201 steht NICHT hier: die .ini-Dateien laufen im
  // Konfigurations-Durchlauf von ParseLeaks (RunConfigPass).
  AddD('HardcodedIpAddress', fkHardcodedIpAddress,
       THardcodedIpAddressDetector.AnalyzeUnit);
  // SCA203 (Charge A3, 2026-10-23): jeder Kopf, den die Regel meldet, endet
  // auf '.Count', 'Length(..)' oder 'High(..) + 1' - eines der drei Woerter
  // steht dann in der Datei (NOTWENDIGE Bedingung).
  AddD('LoopPastHighBound', fkLoopPastHighBound,
       TLoopPastHighBoundDetector.AnalyzeUnit, ['count', 'length', 'high']);
  // SCA204 + SCA205 (Charge N / FN, 2026-10-25): eine Unit, zwei Kinds. Anker
  // SCA204 (Hint, nur strict/style); ohne ExtraKinds liefe der Detektor
  // unter default/bugs-only (die nur SCA205 fuehren) gar nicht - und die
  // Severity-Schwelle zaehlt die strengste der beiden (Error). Jeder Fund
  // steht im Rumpf einer Funktion: 'function' ist NOTWENDIG.
  AddD('FunctionNameResult', fkFunctionNameAsResult,
       TFunctionNameResultDetector.AnalyzeUnit, ['function']);
  gDetectors[Count - 1].ExtraKinds := [fkFunctionNameRecursion];
  // SCA206 (2026-11-06): beide Marker und jede Leerraum-Form enthalten '(*'
  // bzw. '*)' - NOTWENDIGE Bedingung. Bewusst nicht '(*}': dann fiele
  // '{(* }' durch den Vorfilter (Entscheid E4).
  AddD('FormatterMarker', fkFormatterMarker,
       TFormatterMarkerDetector.AnalyzeUnit, ['(*', '*)']);
  // SCA213 (2026-12-11): eine Formular-Unit deklariert ihre Wurzelklasse -
  // 'class' ist NOTWENDIG. Die Formdatei prueft der Detektor selbst (zwei
  // FileExists vor dem Lesen des Textes).
  AddD('DfmResourceMissing', fkDfmResourceMissing,
       TDfmResourceMissingDetector.AnalyzeUnit, ['class']);
  // SCA218 (2026-12-11): die Senke ist eine Zuweisung an '<X>.Filter' -
  // 'filter' ist NOTWENDIG.
  AddD3('DataSetFilterInjection', fkDataSetFilterInjection,
        TDataSetFilterInjectionDetector.AnalyzeUnit, ['filter']);
  // SCA219/SCA220 (2026-12-19, Konzept_SCA219_220): SCA219 laeuft nur in
  // Units mit ToolsAPI im uses - 'toolsapi' ist NOTWENDIG. SCA220 braucht
  // TEncoding.UTF8 bzw. TUTF8Encoding - 'utf8' ist NOTWENDIG.
  AddD3('IdeNotifierExceptionEscape', fkIdeNotifierExceptionEscape,
        TIdeNotifierExceptionEscapeDetector.AnalyzeUnit, ['toolsapi']);
  AddD3('StrictUtf8FileRead', fkStrictUtf8FileRead,
        TStrictUtf8FileReadDetector.AnalyzeUnit, ['utf8']);
  // Seit 2026-09-05 context-faehig (Scanwurzel fuers Geltungsbereich-
  // Gate) -> volle 4-Parameter-Registrierung statt AddD3-Adapter.
  AddD('DebugOutput',      fkDebugOutput,     TDebugOutputDetector.AnalyzeUnit);
  AddD('DeepNesting',     fkDeepNesting,     TDeepNestingDetector.AnalyzeUnit);   // TD-1: AContext-fuehrend
  AddD('TodoComment',     fkTodoComment,     TTodoCommentDetector.AnalyzeUnit, ['todo', 'fixme', 'hack', 'xxx']);
  AddD('EmptyMethod',      fkEmptyMethod,     TEmptyMethodDetector.AnalyzeUnit);   // AContext-fuehrend (Intent-Kommentar, 2026-08-01)
  // FieldLeak: gleicher Kind wie LeakDetector (fkMemoryLeak) - Profile-
  // Filter behandelt beide identisch.
  AddD('FieldLeak',        fkMemoryLeak,      TFieldLeakDetector.AnalyzeUnit);   // TD-1 2c: AContext-fuehrend (LeakyClasses aus Ctx)
  AddD('DuplicateBlock',  fkDuplicateBlock,  TDuplicateBlockDetector.AnalyzeUnit);
  AddD('CyclomaticComplexity', fkCyclomaticComplexity, TCyclomaticComplexityDetector.AnalyzeUnit);   // TD-1: AContext-fuehrend
  // DFM-Adapter: ruft intern ~20 DFM-Detektoren, jeder mit eigenem Kind.
  // Profile/Severity-Filter darf den Adapter NICHT skippen - die Filterung
  // passiert spaeter im Post-Filter auf Finding-Ebene. IsDetectorEnabled()
  // erkennt den Adapter am Name='DfmAnalysis' und liefert dort immer True.
  AddD('DfmAnalysis',     fkDfmDefaultName,  procedure(R: TAstNode; const F: string; L: TObjectList<TLeakFinding>; Ctx: TAnalyzeContext) begin TDfmAnalysisRunner.AnalyzePasFile(F, L, Ctx); end);

  // Array auf tatsaechliche Anzahl trimmen.
  SetLength(gDetectors, Count);

  // Deduplizierte Pre-Filter-Token-Liste aufbauen. RunAllDetectors macht
  // pro File EIN Token-Presence-Set ueber genau diese Tokens (statt
  // Pos pro Detector zu wiederholen - shared Tokens wie 'tcriticalsection'
  // werden sonst mehrmals gescannt).
  var Seen := TDictionary<string, Boolean>.Create;
  try
    for var i := 0 to High(gDetectors) do
      for var j := 0 to High(gDetectors[i].RequiredTokensLow) do
        if not Seen.ContainsKey(gDetectors[i].RequiredTokensLow[j]) then
          Seen.Add(gDetectors[i].RequiredTokensLow[j], True);
    SetLength(gAllPrefilterTokensLow, Seen.Count);
    var Idx : Integer := 0;
    for var Tok in Seen.Keys do
    begin
      gAllPrefilterTokensLow[Idx] := Tok;
      Inc(Idx);
    end;
  finally
    Seen.Free;
  end;

  // Perf (2026-07-05): P4-token-prefilter - Erstzeichen-Index (CSR) ueber
  // gAllPrefilterTokensLow aufbauen (Counting-Sort in zwei Durchlaeufen).
  // EnsureTokenSet vergleicht damit pro Textposition nur noch die Tokens,
  // deren Erstzeichen dem aktuellen Zeichen entspricht - EIN Durchlauf
  // ueber den File-Text statt ~82 einzelner Pos()-Scans.
  FillChar(CntPerFirst, SizeOf(CntPerFirst), 0);
  SetLength(gPrefilterTokensWideFirst, 0);
  for var t := 0 to High(gAllPrefilterTokensLow) do
    if gAllPrefilterTokensLow[t] <> '' then  // leere Tokens: Pos('')=0 -> nie Match
    begin
      var FirstOrd := Ord(gAllPrefilterTokensLow[t][1]);
      if FirstOrd <= 255 then
        Inc(CntPerFirst[FirstOrd])
      else
      begin
        // Erstzeichen ausserhalb Byte-Bereich: Pos-Fallback-Liste.
        SetLength(gPrefilterTokensWideFirst,
          Length(gPrefilterTokensWideFirst) + 1);
        gPrefilterTokensWideFirst[High(gPrefilterTokensWideFirst)] := t;
      end;
    end;
  gPrefilterBucketStart[0] := 0;
  for var c := 0 to 255 do
    gPrefilterBucketStart[c + 1] := gPrefilterBucketStart[c] + CntPerFirst[c];
  SetLength(gPrefilterBucketTokens, gPrefilterBucketStart[256]);
  // Zweiter Durchlauf: Token-Indizes einsortieren (CntPerFirst als Cursor
  // recycelt).
  FillChar(CntPerFirst, SizeOf(CntPerFirst), 0);
  for var t := 0 to High(gAllPrefilterTokensLow) do
    if gAllPrefilterTokensLow[t] <> '' then
    begin
      var FirstOrd := Ord(gAllPrefilterTokensLow[t][1]);
      if FirstOrd <= 255 then
      begin
        gPrefilterBucketTokens[gPrefilterBucketStart[FirstOrd] +
          CntPerFirst[FirstOrd]] := t;
        Inc(CntPerFirst[FirstOrd]);
      end;
    end;
end;

{ TParseSideLists }

class function TParseSideLists.Make(AIndexFiles: TStringList;
  AConfigFiles: TStringList; const AConfigRoot: string): TParseSideLists;
begin
  Result.IndexFiles := AIndexFiles;
  Result.ConfigFiles := AConfigFiles;
  Result.ConfigRoot := AConfigRoot;
end;

// SCA201 in Profil und Mindestschwere dieses Scans aktiv? Ersetzt fuer den
// Konfigurations-Durchlauf IsDetectorEnabled (kein gDetectors-Eintrag).
function ConfigPassEnabled(AContext: TAnalyzeContext): Boolean;
var
  EnKinds : TFindingKinds;
begin
  EnKinds := CfgEnabledKinds(AContext);
  if (EnKinds <> []) and not (fkHardcodedIpInConfig in EnKinds) then
    Exit(False);
  Result := Ord(TRuleCatalog.GetRuleCanonical(fkHardcodedIpInConfig).DefaultSeverity)
    <= Ord(CfgMinSeverity(AContext));
end;

class function TStaticAnalyzer2.ConfigPassActive: Boolean;
begin
  Result := ConfigPassEnabled(nil);
end;

// Der eine Baublock fuer einen fkFileReadError-Fund (Review Bereich C,
// Major 5: vorher elfmal woertlich im Code, zuletzt in
// ScanConfigFileGuarded). Kein Methodenname, Zeile 0: der Fund haengt an
// der Datei, nicht an einer Stelle. Auch aus anonymen Methoden heraus
// nutzbar (keine Capture-Grenzen, anders als die lokalen Helfer).
function NewFileErrorFinding(const AFileName, AMsg: string): TLeakFinding;
begin
  Result            := TLeakFinding.Create;
  Result.FileName   := AFileName;
  Result.MethodName := '';
  Result.LineNumber := '0';
  Result.MissingVar := AMsg;
  Result.SetKind(fkFileReadError);
end;

// Dateigroesse ohne Ausnahme (TFile.GetSize wirft bei einer verschwundenen
// Datei); -1 = nicht (mehr) da. Voll qualifiziert: Winapi.Windows steht
// in den uses HINTER System.SysUtils, sein FindClose(THandle) verdeckte
// sonst FindClose(TSearchRec) - E2010 im Bau 2026-10-09.
function ConfigFileSize(const AFile: string): Int64;
var
  SR : TSearchRec;
begin
  if System.SysUtils.FindFirst(AFile, faAnyFile, SR) <> 0 then
    Exit(-1);
  try
    Result := SR.Size;
  finally
    System.SysUtils.FindClose(SR);
  end;
end;

// Anker fuer das Testpfad-Gate der Konfigurationsdateien: die engste
// gemeinsame Wurzel aus Scanwurzel und Konfigurationsdateien. Die
// Scanwurzel allein (CommonDirOf der Units) liegt tiefer als eine .ini
// ausserhalb des Unit-Baums ('src' gegen 'tests') - das Gate saehe dann
// keine Segmente und meldete tests<Trenner>App.ini. Ctx.ScanRootDir bleibt
// unberuehrt, er verankert die Gates aller Pascal-Regeln. Ohne Scanwurzel
// (Einzel-.ini) bleibt es beim vollen Pfad wie ohne Kontext.
function ConfigAnchor(const AScanRoot: string; AConfigFiles: TStringList): string;
var
  All : TStringList;
begin
  if AScanRoot = '' then
    Exit('');
  All := TStringList.Create;
  try
    // ExtractFilePath eines Pfads mit Endtrenner ist der Pfad selbst.
    All.Add(IncludeTrailingPathDelimiter(AScanRoot));
    All.AddStrings(AConfigFiles);
    Result := TDetectorUtils.CommonDirOf(All);
  finally
    All.Free;
  end;
end;

// Eine Konfigurationsdatei: Funde, danach ihre ';'/'#'-Marker einsammeln,
// solange der Text im Cache liegt (Unused-Tracking wie im Hauptlauf).
// AcquireLines wirft nicht - eine unlesbare Datei liefert nil und kostet
// nur sich selbst (kein fkFileReadError und damit kein Exit-Code 4).
procedure ScanConfigFile(const AFile, AAnchor: string;
  Results: TObjectList<TLeakFinding>; AContext: TAnalyzeContext);
var
  Lines  : TStringList;
  Cached : Boolean;
begin
  Lines := AcquireLines(AFile, Cached, CtxFileTextCache(AContext));
  if Lines = nil then Exit;
  try
    THardcodedIpInConfigDetector.AnalyzeFile(AFile, Lines, Results, AAnchor);
  finally
    ReleaseLines(Lines, Cached);
  end;
  if Assigned(AContext) then
    try
      TSuppression.CollectMarkersForScan(AFile, AContext.SuppressionMarkers);
    except
      // Best-effort wie im Hauptlauf: ein Marker-Fehler degradiert nur das
      // Unused-Tracking dieser Datei - er darf nicht als "Detector failed"
      // von SCA201 erscheinen (Review Bereich C, Minor). Abbruch,
      // Stapelueberlauf und erschoepfter Speicher gehen durch.
      on EAbort do raise;
      // Best-effort wie der Hauptlauf (der Marker 'ExceptionTooGeneral'
      // entfiel 2026-11-14: der Fang reicht jetzt weiter und ist nicht mehr
      // zu allgemein - der Self-Scan meldete ihn als ungenutzt).
      on E: Exception do
        if IsFatalScanException(E) then raise;
    end;
end;

// ScanConfigFile mit dem Schutz des Hauptlaufs: eine unerwartete Ausnahme
// (Bereichs-/Ueberlaufpruefung, Speicher) kostet nur diese Datei und
// erscheint wie ein Detektor-Fehler; Abbruch und Stapelueberlauf gehen
// durch, die Post-Filter des Scans laufen weiter.
procedure ScanConfigFileGuarded(const AFile, AAnchor: string;
  Results: TObjectList<TLeakFinding>; AContext: TAnalyzeContext);
begin
  try
    ScanConfigFile(AFile, AAnchor, Results, AContext);
  except
    on EAbort do raise;
    // Bewusst die Wurzelklasse - derselbe Schutz wie RunAllDetectors im
    // Hauptlauf (Review 2026-10-09): ein Fehler kostet nur diese Datei.
    // Stapel und Speicher erschoepft: Abbruch (IsFatalScanException).
    on E: Exception do
    begin
      if IsFatalScanException(E) then raise;
      Results.Add(NewFileErrorFinding(AFile, Format(DETECTOR_FAILED_FMT,
        [KIND_META[fkHardcodedIpInConfig].Name, DescribeException(E)])));
    end;
  end;
end;

// Konfigurations-Durchlauf (SCA201 HardcodedIpInConfig, Konzept_HardcodedIp
// 5.2): die .ini-Dateien, die TConfigFiles neben den Units gesammelt hat.
// Laeuft nach der Hauptschleife, solange der Kontext lebt; die Funde gehen
// danach durch dieselben Post-Filter wie alle (Suppression, Evidenz,
// PathOverrides, Konfidenz). Bewusst OHNE FillMissingMethodNames - das
// setzte Methodennamen aus der zuletzt gescannten .pas ein.
procedure RunConfigPass(const ASide: TParseSideLists;
  Results: TObjectList<TLeakFinding>; AContext: TAnalyzeContext);
var
  Root   : string;
  Anchor : string;
  Size   : Int64;
  F      : string;
begin
  if (ASide.ConfigFiles = nil) or (ASide.ConfigFiles.Count = 0) then Exit;
  if not ConfigPassEnabled(AContext) then Exit;
  Root := CtxScanRoot(AContext);
  if Root = '' then
    Root := ASide.ConfigRoot;
  Anchor := ConfigAnchor(Root, ASide.ConfigFiles);
  for F in ASide.ConfigFiles do
  begin
    Size := ConfigFileSize(F);
    if (Size >= 0) and (Size <= CfgMaxFileBytes(AContext)) then
      ScanConfigFileGuarded(F, Anchor, Results, AContext);
  end;
  if Assigned(gFileTextCache) then
    gFileTextCache.Clear;
end;

// SCA201: Konfigurationsdateien einer fertigen Dateiliste (Projekt-Scopes,
// CLI-Doppellauf) gehen in den Konfigurations-Durchlauf, alles andere in
// die Analyse-Liste.
procedure SplitConfigFiles(AFiles, AUnits, AConfigs: TStringList);
var
  F : string;
begin
  for F in AFiles do
    if TConfigFiles.IsConfigFile(F) then
      AConfigs.Add(F)
    else
      AUnits.Add(F);
end;

procedure FillMissingMethodNames(Root: TAstNode; const FileName: string;
  Results: TObjectList<TLeakFinding>; FromIdx: Integer);
// Line-basierte Detektoren (AttributeDuplicate, TooLongLine, ...) setzen
// MethodName = '' weil sie keinen AST-Methodenknoten kennen. Damit das Grid
// (Haupt-Frame + File-Panel) trotzdem die einschliessende Methode zeigt,
// loesen wir hier zentral Zeile -> Methode auf: fuer jeden Befund ohne
// MethodName die Routine, deren Spanne [Line, EndLine] die Befund-Zeile
// enthaelt - also die mit der GROESSTEN Kopfzeile <= Befund-Zeile, sofern
// die Zeile nicht hinter ihrem Rumpf-Ende liegt.
//
// NUR ROUTINEN MIT RUMPF (EndLine > 0, gesetzt in uParser2.ParseMethodImpl).
// Bis 2026-10-30 zaehlte jeder nkMethod-Knoten mit, ohne Ende: eine Zeile
// ausserhalb jeder Routine bekam den Namen des letzten Kopfes davor.
// Beobachtet an examples\ShowcaseDemo\uLegacyImport.pas:40 (SCA188 in
// einem Kommentar zwischen const-Block und dem ersten Konstruktor) -
// 'ImportFile', weil die INTERFACE-Deklaration in Zeile 27 der letzte
// Kopf davor war. Ebenso falsch: Kommentare zwischen zwei Routinen (bei
// der vorigen), Klassen-Deklarationen, initialization/finalization und
// der Programm-Hauptblock (bei der letzten Routine). Ausserhalb jeder
// Routine bleibt MethodName jetzt leer.
//
// Geschachtelte Routinen stehen nicht im AST (uParser2 verwirft sie nach
// dem Parsen), ihre Zeilen liegen in der Spanne der aeusseren - Zuordnung
// zur aeusseren wie bisher. Kopfzeile, Deklarationsteil (var/const/label)
// und die Zeile des schliessenden 'end' gehoeren zur Routine.
//
// NUR FUNDE DIESER DATEI (FileName = die Datei, deren AST Root ist). Der
// DFM-Durchlauf (uDfmAnalysisRunner, ein Detektor dieses Laufs) meldet
// seine Funde auf der .dfm/.lfm, SCA194/195 auf fremden Units - deren
// Zeilennummern gehoeren nicht zu diesem AST. Bis 2026-10-30 bekamen sie
// trotzdem einen Namen aus der .pas (z.B. SCA025 auf Unit1.dfm:85 ->
// 'TForm1.btnNavHomePaint'); jetzt bleiben sie leer.
//
// FindAll(nkMethod) liefert eine eigene Kopie (Caller-owned) - Sortieren +
// Freigeben sind sicher. Greift nur wenn ueberhaupt ein leerer MethodName im
// neuen Befund-Bereich existiert (sonst kein Walk).
var
  Methods : TList<TAstNode>;
  i, Ln   : Integer;
  NeedFill: Boolean;

  function IsOwnEmpty(F: TLeakFinding): Boolean;
  begin
    Result := (F.MethodName = '') and (F.Kind <> fkFileReadError)
              and SameText(F.FileName, FileName);
  end;

  function MethodNameForLine(L: Integer): string;
  var lo, hi, mid, found: Integer;
  begin
    Result := '';
    lo := 0; hi := Methods.Count - 1; found := -1;
    while lo <= hi do
    begin
      mid := (lo + hi) div 2;
      if Methods[mid].Line <= L then begin found := mid; lo := mid + 1; end
      else hi := mid - 1;
    end;
    // Nur der Kandidat mit der groessten Kopfzeile wird geprueft, kein
    // Rueckwaertslauf: Spannen ueberlappen nur nach der IFDEF-Body-
    // Recovery des Parsers, und dort ist das Ende der aeusseren Routine
    // ohnehin unzuverlaessig - leer ist dann die ehrlichere Antwort.
    if (found >= 0) and (L <= Methods[found].EndLine) then
      Result := Methods[found].Name;
  end;

begin
  if (Root = nil) or (Results = nil) then Exit;
  NeedFill := False;
  for i := FromIdx to Results.Count - 1 do
    if IsOwnEmpty(Results[i]) then
    begin NeedFill := True; Break; end;
  if not NeedFill then Exit;

  Methods := Root.FindAll(nkMethod);
  try
    // namenlose raus, und alle ohne Rumpf-Spanne (Deklarationen,
    // forward/external, kopflose Routinen - s. Kopfkommentar)
    for i := Methods.Count - 1 downto 0 do
      if (Methods[i].Name = '') or (Methods[i].EndLine <= 0) then
        Methods.Delete(i);
    if Methods.Count = 0 then Exit;
    Methods.Sort(TComparer<TAstNode>.Construct(
      function(const A, B: TAstNode): Integer
      begin
        Result := A.Line - B.Line;
      end));
    for i := FromIdx to Results.Count - 1 do
    begin
      if not IsOwnEmpty(Results[i]) then Continue;
      Ln := StrToIntDef(Results[i].LineNumber, 0);
      if Ln > 0 then
        Results[i].MethodName := MethodNameForLine(Ln);
    end;
  finally
    Methods.Free;
  end;
end;

procedure AccumulateDetectorTicks(
  ATimings: TDictionary<string, TPair<Int64, Integer>>;
  const AName: string; AElapsedTicks: Int64);
var
  Acc: TPair<Int64, Integer>;
begin
  if ATimings = nil then
    Exit;
  if ATimings.TryGetValue(AName, Acc) then
    ATimings.AddOrSetValue(AName,
      TPair<Int64, Integer>.Create(Acc.Key + AElapsedTicks, Acc.Value + 1))
  else
    ATimings.Add(AName, TPair<Int64, Integer>.Create(AElapsedTicks, 1));
end;

function DetectorTicksToMs(ATicks, AFrequency: Int64): Double;
begin
  if AFrequency <= 0 then
    Exit(0);
  Result := (ATicks * 1000.0) / AFrequency;
end;

function DetectorTicksToWholeMs(ATicks, AFrequency: Int64): Int64;
begin
  if AFrequency <= 0 then
    Exit(0);
  Result := (ATicks * 1000) div AFrequency;
end;

const
  // Schwelle der "langsam!"-Logzeilen (Parse und Detektor), ganze ms.
  SLOW_LOG_MS = 500;

// E4 (Review m5): Logzeile nach dem Holen des Baums - ein Fehlgriff (geparst)
// mit Parse-Zeit und Slow-Warnung, ein Treffer als Cache-Zeit. Seriell und
// parallel dieselbe Zeile.
function ParseLogLine(AParsed: Boolean; AElapsedMs: Int64): string;
begin
  if not AParsed then
    Result := Format('  Acquire: %d ms (cache)', [AElapsedMs])
  else if AElapsedMs > SLOW_LOG_MS then
    Result := Format('  Parse: %d ms (langsam!)', [AElapsedMs])
  else
    Result := Format('  Parse: %d ms', [AElapsedMs]);
end;

procedure RunAllDetectors(Root: TAstNode; const FileName: string;
  Results: TObjectList<TLeakFinding>; AIncludeUsesCheck: Boolean;
  AContext: TAnalyzeContext;
  AOnTime: TDetectorTimeProc; AOnError: TDetectorErrorProc);
// Pro-File-Detector-Run. Detector-Liste ist global gecached
// (BuildAllDetectors) - hier nur noch Filter-Eval + Run pro Detector +
// Post-Filter auf Finding-Ebene.
//
// Perf-Hot-Path:
//   * PrevCount markiert den Stand von Results VOR den Detektoren. Der
//     Post-Filter iteriert nur Results[PrevCount..Count-1] (= die NEUEN
//     Findings dieses Files) statt der kumulativen Liste -> O(n) statt
//     O(n^2) ueber die Scan-Laufzeit. Bei 1000 Files mit je 100 Findings:
//     vorher ~50 Mio Filter-Iterations, jetzt ~100k.
//   * Watch wird nur instanziiert wenn AOnTime tatsaechlich assigned ist
//     (spart ~1 us QueryPerformanceCounter pro Detektor pro File).
var
  i, j       : Integer;
  Watch      : TStopwatch;
  PrevCount  : Integer;
  HasTimeCb  : Boolean;
  FilterActive : Boolean;
  Lines        : TStringList;
  Cached       : Boolean;
  TokenMatch   : Boolean;
  // Pro-File Token-Presence-Set: TRUE = Token im File vorhanden, FALSE = nicht.
  // Wird LAZY beim ersten Tagged-Detector aufgebaut (EinMAL pro File ueber
  // gAllPrefilterTokensLow). Detector-Check ist danach O(1) Hash-Lookup
  // pro Token statt teurem Pos pro Detector x Token.
  TokenPresent : TDictionary<string, Boolean>;
  TokenSetReady : Boolean;

  function EnsureTokenSet: Boolean;
  var
    SrcLow    : string;
    PSrc      : PChar;
    SrcLen    : Integer;
    p, b, k   : Integer;
    ChOrd     : Integer;
    TokIdx    : Integer;
    TokLen    : Integer;
    Remaining : Integer;
    FoundTok  : TArray<Boolean>;   // parallel zu gAllPrefilterTokensLow
  begin
    if TokenSetReady then Exit(TokenPresent.Count > 0);
    TokenSetReady := True;
    // Perf Stufe 2 (2026-07-25): Cache aus dem Context statt implizit dem
    // Prozess-Global. Seriell byte-identisch (Ctx.FileTextCache aliast das
    // Global; AContext=nil faellt in AcquireLines aufs Global zurueck).
    Lines := AcquireLines(FileName, Cached, CtxFileTextCache(AContext));
    if Lines = nil then Exit(False);
    try
      // Perf Charge P4 (2026-10-25): Ganztext ueber den Context-Slot -
      // SCA202 braucht denselben Text derselben Datei.
      SrcLow := LowerCase(TDetectorUtils.LinesTextCached(Lines, AContext,
        FileName));
    finally
      ReleaseLines(Lines, Cached);
    end;
    if SrcLow = '' then Exit(False);
    // Perf (2026-07-05): P4-token-prefilter - EIN Durchlauf ueber den
    // gelowerten Text statt eines eigenen Pos()-Scans pro Unique-Token
    // (~82 Full-Text-Scans pro File). An jeder Textposition werden nur
    // die Tokens verglichen, deren Erstzeichen dem aktuellen Zeichen
    // entspricht (Erstzeichen-Index aus BuildAllDetectors). Semantik
    // EXAKT wie vorher: reiner Substring-Match auf dem gelowerten Text
    // (kein Whole-Word) - das Ergebnis-Set ist identisch zu
    // Pos(Token, SrcLow) > 0 pro Token.
    SrcLen := Length(SrcLow);
    PSrc   := PChar(SrcLow);        // 0-basiert indiziert
    SetLength(FoundTok, Length(gAllPrefilterTokensLow));
    Remaining := Length(gPrefilterBucketTokens);  // Early-Exit wenn alle gefunden
    p := 0;
    while (p < SrcLen) and (Remaining > 0) do
    begin
      ChOrd := Ord(PSrc[p]);
      if ChOrd <= 255 then
        for b := gPrefilterBucketStart[ChOrd]
              to gPrefilterBucketStart[ChOrd + 1] - 1 do
        begin
          TokIdx := gPrefilterBucketTokens[b];
          if FoundTok[TokIdx] then Continue;
          TokLen := Length(gAllPrefilterTokensLow[TokIdx]);
          if (p + TokLen <= SrcLen) and
             CompareMem(@PSrc[p], Pointer(gAllPrefilterTokensLow[TokIdx]),
               TokLen * SizeOf(Char)) then
          begin
            FoundTok[TokIdx] := True;
            TokenPresent.AddOrSetValue(gAllPrefilterTokensLow[TokIdx], True);
            Dec(Remaining);
          end;
        end;
      Inc(p);
    end;
    // Fallback fuer Tokens mit Erstzeichen > #255 (heute keine): alte
    // Pos-Semantik unveraendert.
    for k := 0 to High(gPrefilterTokensWideFirst) do
      if Pos(gAllPrefilterTokensLow[gPrefilterTokensWideFirst[k]], SrcLow) > 0 then
        TokenPresent.AddOrSetValue(
          gAllPrefilterTokensLow[gPrefilterTokensWideFirst[k]], True);
    Result := TokenPresent.Count > 0;
  end;

begin
  EnsureDetectorsBuilt;

  HasTimeCb    := Assigned(AOnTime);
  FilterActive := (CfgEnabledKinds(AContext) <> []) or   // TD-1: per-Scan
                  (CfgMinSeverity(AContext) <> lsHint);
  PrevCount    := Results.Count;
  TokenSetReady := False;
  TokenPresent := TDictionary<string, Boolean>.Create;
  try

  for i := 0 to High(gDetectors) do
  begin
    if not IsDetectorEnabled(gDetectors[i], AIncludeUsesCheck, AContext) then Continue;

    // Pre-Filter via RequiredTokensLow. TokenPresent enthaelt nach
    // EnsureTokenSet genau die Tokens die im File vorkommen - O(1)
    // Hash-Lookup pro Detector-Token, kein wiederholtes Pos mehr.
    if Length(gDetectors[i].RequiredTokensLow) > 0 then
    begin
      EnsureTokenSet;  // Result irrelevant - leeres Set -> alle skipen
      TokenMatch := False;
      for j := 0 to High(gDetectors[i].RequiredTokensLow) do
        if TokenPresent.ContainsKey(gDetectors[i].RequiredTokensLow[j]) then
        begin
          TokenMatch := True;
          Break;
        end;
      if not TokenMatch then Continue;
    end;

    if HasTimeCb then
      Watch := TStopwatch.StartNew;
    try
      if Assigned(GScanFaultHook) then
        GScanFaultHook(SCAN_FAULT_DETECTOR);   // nur Tests (uCrashDiag)
      gDetectors[i].Run(Root, FileName, Results, AContext);
    except
      // User-Cancel (EAbort) muss durchgereicht werden, damit die
      // Schleife in AnalyzeLeaksRecursive abbricht. Ein generischer
      // Detektor-Fehler hingegen blockiert die anderen Detektoren nicht.
      on EAbort do raise;
      // Erschoepften Stapel ebenfalls durchreichen (2026-08-04): nach einem
      // abgefangenen Overflow ist die Guard-Page des Stapels weg (die RTL
      // stellt sie nicht wieder her), jeder weitere tiefe Abstieg
      // korrumpiert wortlos Speicher. Begruendung im Detail:
      // uAstFileCache.Acquire. Gilt fuer ALLE Verschluck-Stellen der
      // Scan-Schleife, auch kuenftige - und seit 2026-11-14 (E3) ebenso
      // fuer erschoepften Speicher: IsFatalScanException.
      on E: Exception do
      begin
        if IsFatalScanException(E) then raise;
        // Diagnose-Stapel (SCA_CRASH_STACK): Rahmen in die eigene Datei,
        // NIE in den Meldetext (Fund-Identitaet). Aus = sofort zurueck.
        CrashStackReport('Detektor ' + gDetectors[i].Name, FileName, E);
        if Assigned(AOnError) then
          // Stuerzt ein Detektor ab, ist die Exception-Klasse und die
          // modulrelative Adresse das Einzige, was ihn eingrenzt.
          AOnError(gDetectors[i].Name, DescribeException(E));
      end;
    end;
    if HasTimeCb then
      AOnTime(gDetectors[i].Name, Watch.ElapsedTicks);
  end;

  // ---- Post-Filter ----
  // Detector-Level-Skip ist nicht fein genug fuer Adapter, die intern
  // mehrere Kinds produzieren (DfmAnalysisRunner). Daher Findings noch
  // einmal durchgehen:
  //   * Kind nicht im Profile -> raus
  //   * Severity strenger als MinSeverity -> raus (Detector koennte ein
  //     Finding mit haerterer Severity erzeugen als KIND_META erlaubt;
  //     auch CustomRules tragen variable Severity).
  // fkFileReadError ist immer durchgelassen (Diagnose-Befund), unabhaengig
  // vom Profile.
  // PrevCount-Bound: nur die in diesem Aufruf neu hinzugekommenen Findings
  // werden geprueft - frueher angelegte sind bereits Filter-validiert.
  if FilterActive then
  begin
    // TD-1 (2026-07-06): Filter-Werte per-Scan aus AContext.Config, einmal
    // vor der Schleife lesen (byte-identisch - Config ist scan-konstant).
    var EnKinds := CfgEnabledKinds(AContext);
    var MinSev  := CfgMinSeverity(AContext);
    for i := Results.Count - 1 downto PrevCount do
    begin
      if Results[i].Kind = fkFileReadError then Continue;
      if (EnKinds <> []) and
         not (Results[i].Kind in EnKinds) then
      begin
        Results.Delete(i);
        Continue;
      end;
      if Ord(Results[i].Severity) > Ord(MinSev) then
        Results.Delete(i);
    end;
  end;

  // Einschliessende Methode fuer line-basierte Befunde (MethodName='')
  // nachtragen - zentral, damit Haupt-Grid UND File-Panel sie anzeigen.
  FillMissingMethodNames(Root, FileName, Results, PrevCount);

  finally
    TokenPresent.Free;
  end;
end;

// ============================================================================
//  Perf Stufe 2 (2026-07-25) - Per-File-Parallelisierung des Main-Loops
// ============================================================================
//
// Opt-in (uSCAConsts.DetectorParallelScan, Default AUS - CLI --parallel bzw.
// TScanRequest.Parallel). ParseLeaks schaltet zusaetzlich hart auf seriell
// zurueck, wenn ein nicht parallel-sicherer Modus aktiv ist (Gate-Kommentar
// in ParseLeaks). Determinismus: jeder Worker schreibt in den Slot SEINES
// Datei-Index; der Merge (uParallelScan.MergeSlotsDeterministic) laeuft
// strikt in Dateilisten-Reihenfolge -> SARIF bleibt byte-identisch zur
// seriellen Reihenfolge.
//
// Audit der globalen Zustaende (Pflichtliste Stufe 2, Stand 2026-07-25):
//   * gFileTextCache (G1)      -> TFileTextCache intern gelockt; Parallel-
//                                 Worker raeumen per RemoveFile (NICHT Clear,
//                                 das wuerde fremde Eintraege zerstoeren).
//   * TAstFileCache.FParser(G2)-> Cache intern gelockt, Miss-Parse unter dem
//                                 Lock (nach Pre-Indizes praktisch nur Hits).
//                                 Seit E4 (2026-11-14) parsen die Worker einen
//                                 Fehlgriff mit EIGENEM Parser ausserhalb des
//                                 Locks (AcquireWithParser) - der Vorindex
//                                 behaelt unter 32 Bit nur ein Budget.
//   * gDetectorTimings (G3)    -> Parallel-Modus deaktiviert (Gate: bei
//                                 --time-detectors laeuft der Scan seriell,
//                                 damit die Messwerte vergleichbar bleiben).
//   * TSymbolReferenceIndex    -> Query-Memo (FOwnUnitNorm) unter TMonitor;
//                                 restlicher Index-State nach Build read-only.
//   * TTypeIndex/TDfmRepoIndex -> nach Build read-only (reine TryGetValue-
//                                 Lookups), gemeinsam nutzbar ohne Lock.
//   * TRegExMatches.FCache     -> Cache-Key traegt jetzt die Thread-ID
//                                 (TRegEx-Instanzen sind nicht concurrent-
//                                 safe); Dictionary war bereits TMonitor-
//                                 serialisiert.
//   * TCustomRuleDetector      -> vorkompilierte PatternRegex-Instanzen sind
//                                 nicht concurrent-safe -> Gate: HasRules
//                                 erzwingt seriell.
//   * AutoDiscovery            -> kumulativ ueber die DATEIREIHENFOLGE
//                                 (Fund in Datei i wirkt auf Datei i+1) ->
//                                 prinzipiell nicht parallel-deterministisch,
//                                 Gate erzwingt seriell.
//   * Ctx.LeakyClasses         -> pro Worker-Kontext eine eigene Kopie der
//                                 Scan-Baseline (ohne AutoDiscovery konstant).
//   * TAnalyzeContext-Sharing  -> Worker-Kontexte LEIHEN die read-only-
//                                 Indizes des Master-Kontexts (vor Free
//                                 wieder ausgeklinkt); Strip-Caches und
//                                 SuppressionMarker sind worker-/slot-lokal.
//   * TRuleCatalog/uLexer-Keywords/gDetectors/Prefilter-Index/uLocalization
//                              -> beim Unit-/Config-Load gebaut, waehrend
//                                 des Scans read-only -> kein Schutz noetig.
//   * uFixHint/uSuppressionTelemetry/uBaseline/uPathOverrides/
//     uConfidenceFilter        -> laufen ausschliesslich in der seriellen
//                                 Post-Scan-Phase -> unveraendert.

procedure EvictSkippedAst(ACtx: TAnalyzeContext; const AFileName: string);
// E4 (2026-11-14): eine Datei, die der Hauptlauf ueberspringt (fehlt, zu
// gross, leer, Groesse nicht ermittelbar), gibt einen Vorindex-Baum sofort
// frei. Bis dahin lief das Evict nur im finally des analysierten Pfads -
// die Pre-Checks steigen VOR dem try aus, und der Baum blieb bis zum
// Scan-Ende im Cache (E4-Messung, Abschnitt 2). Ohne Eintrag ein No-op.
begin
  if Assigned(ACtx) and Assigned(ACtx.AstFileCache) then
    ACtx.AstFileCache.Evict(AFileName);
end;

procedure ProcessOneFileParallel(const AFileName: string;
  AFileIdx, ATotal: Integer; ASlot: TParallelFileSlot;
  AWorkerCtx: TAnalyzeContext; AParser: TParser2;
  AIncludeUsesCheck: Boolean; AHasLog: Boolean);
// Spiegelt den seriellen Per-File-Block aus ParseLeaks 1:1 (Pre-Checks,
// Acquire, Detektoren, Marker-Collection, Evict) - nur dass Findings/Log/
// Marker in den Slot dieses Datei-Index gepuffert werden statt direkt in
// die Master-Strukturen. Fehlertexte MUESSEN wortgleich zum seriellen Pfad
// bleiben (Byte-Gate). AutoDiscovery + CustomRules fehlen hier bewusst:
// beide sind per Parallel-Gate ausgeschlossen (s. Audit oben) - im
// Parallel-Modus waeren die Bloecke ohnehin garantierte No-ops.

  procedure SlotLog(const S: string);
  begin
    // Worker duerfen nicht in den (nicht thread-safen) TStreamWriter
    // schreiben - Zeilen werden gepuffert und beim Merge in Datei-
    // Reihenfolge ausgegeben. AHasLog spiegelt Assigned(LogStream).
    if AHasLog then ASlot.LogLines.Add(S);
  end;

  procedure AddSlotError(const AFile, AMsg: string);
  begin
    ASlot.Findings.Add(NewFileErrorFinding(AFile, AMsg));
  end;

var
  FileSize : Int64;
  Watch    : TStopwatch;
  Root     : TAstNode;
  FailMsg  : string;
  // E4 (Review m5): True, wenn AcquireWithParser hier parsen musste.
  ParsedNow : Boolean;
begin
  // ---- Pre-Checks: Reihenfolge + Texte identisch zum seriellen Loop ----
  if Trim(AFileName) = '' then
  begin
    AddSlotError('(leer)', 'Leerer Dateiname in der Liste');
    Exit;
  end;

  try
    if not TFile.Exists(AFileName) then
    begin
      AddSlotError(AFileName, 'Datei nicht gefunden');
      EvictSkippedAst(AWorkerCtx, AFileName);   // E4
      Exit;
    end;
  except
    // Guard-Page nach Overflow unwiederbringlich weg - s.
    // uAstFileCache.Acquire. NIE verschlucken.
    on E: Exception do
    begin
      if IsFatalScanException(E) then raise;
      AddSlotError(AFileName, 'Datei-Existenzpruefung fehlgeschlagen: ' + E.Message);
      EvictSkippedAst(AWorkerCtx, AFileName);   // E4
      Exit;
    end;
  end;

  try
    FileSize := TFile.GetSize(AFileName);
  except
    // Guard-Page nach Overflow unwiederbringlich weg - s.
    // uAstFileCache.Acquire. NIE verschlucken.
    on E: Exception do
    begin
      if IsFatalScanException(E) then raise;
      AddSlotError(AFileName, 'Dateigroesse nicht ermittelbar: ' + E.Message);
      EvictSkippedAst(AWorkerCtx, AFileName);   // E4
      Exit;
    end;
  end;

  if FileSize > AWorkerCtx.Config.MaxFileBytes then
  begin
    AddSlotError(AFileName, Format('Datei zu groß (%.1f MB) – Analyse übersprungen',
                                   [FileSize / (1024 * 1024)]));
    EvictSkippedAst(AWorkerCtx, AFileName);   // E4
    Exit;
  end;

  if FileSize = 0 then
  begin
    EvictSkippedAst(AWorkerCtx, AFileName);   // E4
    Exit;
  end;

  SlotLog(Format('[%d/%d] %s (%d KB)',
                 [AFileIdx + 1, ATotal, AFileName, FileSize div 1024]));
  Watch := TStopwatch.StartNew;

  try
    try
      // Parallel-Pfad laeuft NUR mit AstFileCache (Gate). Seit E4 behaelt
      // der Vorindex nicht mehr jeden Baum (unter 32 Bit nur ein Budget) -
      // ein Fehlgriff parst mit dem Parser DIESES Workers ausserhalb des
      // Cache-Locks (AcquireWithParser), sonst liefen die Worker beim
      // Neu-Parsen hintereinander.
      // (Kein 'Root := nil'-Vorinit: AcquireWithParser weist auf jedem
      //  Lese-Pfad zu oder der except-Zweig steigt via Exit aus - H2077-frei.)
      Root := AWorkerCtx.AstFileCache.AcquireWithParser(AFileName, AParser,
        ParsedNow);
    except
      // Guard-Page nach Overflow unwiederbringlich weg - s.
      // uAstFileCache.Acquire. NIE verschlucken.
      on E: Exception do
      begin
        if IsFatalScanException(E) then raise;
        CrashStackReport('Parser (parallel)', AFileName, E);
        SlotLog('  PARSER-FEHLER: ' + DescribeException(E));
        AddSlotError(AFileName, 'Lesefehler: ' + DescribeException(E));
        Exit;
      end;
    end;

    if Root = nil then
    begin
      FailMsg := AWorkerCtx.AstFileCache.GetFailMessage(AFileName);
      if FailMsg = '' then FailMsg := 'Parser lieferte kein Ergebnis';
      SlotLog('  PARSER-FEHLER: ' + FailMsg);
      AddSlotError(AFileName, FailMsg);
      Exit;
    end;

    // E4 (Review m5): Fehlgriff mit Parse-Zeit und Slow-Warning wie im
    // seriellen Pfad, Treffer als Cache-Zeit.
    if AHasLog then
      SlotLog(ParseLogLine(ParsedNow, Watch.ElapsedMilliseconds));

    // Capture-Locals fuer die AOnError-Closure (anonyme Methoden duerfen
    // keine nested procs referenzieren - gleiches Muster wie im seriellen
    // Loop, E2555).
    var CaptSlot   := ASlot;
    var CaptFile   := AFileName;
    var CaptHasLog := AHasLog;

    RunAllDetectors(Root, AFileName, ASlot.Findings, AIncludeUsesCheck,
      AWorkerCtx,
      // AOnTime = nil: per-Detektor-Timings + Slow-Detector-Logzeilen sind
      // im Parallel-Modus deaktiviert (G3; --time-detectors laeuft seriell).
      nil,
      procedure(const Name, ErrMsg: string)
      begin
        if CaptHasLog then
          CaptSlot.LogLines.Add(Format('  DETEKTOR %s FEHLER: %s',
            [Name, ErrMsg]));
        // Unit-Funktion statt des lokalen AddSlotError (Capture-Grenze).
        CaptSlot.Findings.Add(NewFileErrorFinding(CaptFile,
          Format(DETECTOR_FAILED_FMT, [Name, ErrMsg])));
      end);

    // Suppression-Marker JETZT einsammeln - der Dateitext liegt noch heiss
    // im (thread-safen) FileTextCache; das finally raeumt ihn gleich ab.
    // Ziel ist das SLOT-Dictionary: der Merge uebertraegt es in Datei-
    // Reihenfolge in Ctx.SuppressionMarkers (Determinismus der Unused-
    // Suppression-Emission, s. uParallelScan-Header).
    try
      TSuppression.CollectMarkersForScan(AFileName, ASlot.Markers);
    except
      on EAbort do raise;
      // Guard-Page nach Overflow unwiederbringlich weg - s.
      // uAstFileCache.Acquire. NIE verschlucken.
      on E: Exception do
        if IsFatalScanException(E) then raise;
    end;
  finally
    // Pendant zum seriellen finally: AST-Evict + Text-Cache-Entlastung.
    // RemoveFile statt Clear - ein Clear wuerde die Eintraege der ANDEREN
    // Worker zerstoeren (deren Lines-Referenzen waeren use-after-free).
    AWorkerCtx.AstFileCache.Evict(AFileName);
    if AWorkerCtx.FileTextCache <> nil then
      AWorkerCtx.FileTextCache.RemoveFile(AFileName);
  end;
end;

function FatalKindOf(E: TObject): Integer;
// Art eines fatalen Fehlers in einer Ausnahme, die aus einem Task entkam
// (Review-Runde 2026-11-14, NEW-3): 0 = keiner, 1 = Speicher, 2 = Stapel -
// dieselbe Kodierung wie FatalKind in RunParallelMainLoop. WaitForAll packt
// solche Wuerfe in EAggregateException; gesucht wird in den inneren.
var
  i : Integer;
begin
  Result := 0;
  if E is EAggregateException then
  begin
    for i := 0 to EAggregateException(E).Count - 1 do
    begin
      Result := FatalKindOf(EAggregateException(E).InnerExceptions[i]);
      if Result <> 0 then
        Exit;
    end;
  end
  else if IsFatalScanException(E) then
  begin
    // E4c: eine gescheiterte Thread-Erzeugung zaehlt als Speicher (der
    // Anwender sieht die Speicher-Meldung, nicht 'Stapel erschoepft').
    if IsMemoryExhaustion(E) then
      Result := 1
    else
      Result := 2;
  end;
end;

procedure RunParallelMainLoop(FileList: TStringList;
  Results: TObjectList<TLeakFinding>; MasterCtx: TAnalyzeContext;
  AIncludeUsesCheck: Boolean; AProgress: TProc<Integer, Integer>;
  LogStream: TStreamWriter);
// Ersetzt den seriellen ParseLeaks-Main-Loop, wenn das Parallel-Gate offen
// ist. Work-Stealing ueber einen Interlocked-Cursor; ein Worker-Kontext pro
// Thread (leiht die read-only-Indizes des Master-Kontexts); Ergebnis-Merge
// deterministisch in Dateilisten-Reihenfolge. Progress wird erst waehrend
// des Merges auf dem AUFRUFER-Thread nachgereicht (UI-Callbacks duerfen
// nicht aus Workern feuern); EAbort daraus bricht wie im seriellen Pfad
// den Scan ab.
var
  Slots       : TObjectList<TParallelFileSlot>;
  Tasks       : TArray<ITask>;
  Total       : Integer;
  WorkerCount : Integer;
  t           : Integer;
  NextIdx     : Integer;   // Interlocked-Cursor (Increment-1 = Datei-Index)
  CancelFlag  : Integer;   // 1 = Worker sollen stoppen
  AbortSeen   : Integer;   // 1 = EAbort in einem Worker
  FirstErr    : string;    // erste Nicht-EAbort-Worker-Exception
  ErrLock     : TCriticalSection;
  // E3 (Review-Runde 2026-11-14, M1): fatale Worker-Ausnahme - 0 keine,
  // 1 EOutOfMemory, 2 EStackExhausted. Nur per Interlocked gesetzt (keine
  // Allokation im Fangzweig, der Speicher ist ja gerade aus); der Haupt-
  // Thread wirft danach die ECHTE Klasse, VOR dem Merge.
  FatalKind   : Integer;
  // E4c-Tor (Review M1, 2026-11-14), beide nur per Interlocked: Gate 0 =
  // offen, 1 = zu (der Haupt-Thread bricht ab); Active = Worker, die gerade
  // im Rumpf sind. Gefangen im Closure-Rahmen - den haelt jeder eingereihte
  // Task am Leben, ein Worker darf beide also auch nach dem Ruecksprung
  // dieser Routine noch lesen (s. Worker-Rumpf).
  Gate        : Integer;
  Active      : Integer;
begin
  Total := FileList.Count;

  WorkerCount := MasterCtx.Config.ParallelWorkers;
  if WorkerCount <= 0 then
    WorkerCount := TThread.ProcessorCount;
  if WorkerCount > Total then WorkerCount := Total;
  if WorkerCount < 1 then WorkerCount := 1;

  Slots   := TObjectList<TParallelFileSlot>.Create(True);
  ErrLock := TCriticalSection.Create;
  try
    for t := 0 to Total - 1 do
      Slots.Add(TParallelFileSlot.Create);

    NextIdx    := 0;
    CancelFlag := 0;
    AbortSeen  := 0;
    FirstErr   := '';
    FatalKind  := 0;

    SetLength(Tasks, WorkerCount);
    Gate   := 0;
    Active := 0;
    // E4c: die Erzeugung jedes Workers ist geschuetzt (except unten). Die
    // for-Schleife ist bewusst nicht neu eingerueckt.
    try
    for t := 0 to WorkerCount - 1 do
    begin
      Tasks[t] := TTask.Run(
        procedure
        var
          WCtx    : TAnalyzeContext;
          WParser : TParser2;
          Idx     : Integer;
        begin
          // E4c-Tor (Review M1, 2026-11-14): ein Worker beruehrt geteilten
          // Zustand (MasterCtx, Slots, Cache, Indizes, FileList) NUR, solange
          // das Tor offen ist. Grund (System.Threading, D13): TThreadPool.
          // QueueWorkItem reiht den Task VOR GrowWorkerPool ein; scheitert
          // dort die Thread-Erzeugung, setzt TTask.Start nur Complete(False)
          // und wirft - der eingereihte Task laeuft spaeter TROTZDEM auf
          // einem schon laufenden Pool-Thread, auch nachdem diese Routine
          // Slots und Kontext freigegeben hat. Gate und Active liegen im
          // Closure-Rahmen, den der eingereihte Task am Leben haelt. Der
          // Haupt-Thread schliesst bei einem Erzeugungsfehler ZUERST das Tor
          // und wartet dann, bis Active = 0 ist. Beide Seiten nutzen
          // Interlocked-Operationen (volle Barrieren): entweder sieht der
          // Haupt-Thread diesen Worker in Active und wartet auf ihn, oder der
          // Worker sieht das geschlossene Tor und kehrt um, ohne etwas
          // anzufassen.
          TInterlocked.Increment(Active);
          try
            if TInterlocked.CompareExchange(Gate, 0, 0) <> 0 then
            begin
              if Assigned(GScanFaultHook) then
                GScanFaultHook(SCAN_FAULT_WORKER_REJECT);   // nur Tests
              Exit;
            end;
            if Assigned(GScanFaultHook) then
              GScanFaultHook(SCAN_FAULT_WORKER_ENTER);      // nur Tests

            // Worker-eigener Kontext: Config-Snapshot + LeakyClasses-Kopie;
            // Indizes/FileTextCache nur GELIEHEN (vor Free ausgeklinkt, sonst
            // wuerde TAnalyzeContext.Destroy die Master-Instanzen freigeben).
            // Strip-Caches (P1/P7) leben damit pro Worker - genau das macht
            // sie ohne Lock thread-sicher.
            // E4 (2026-11-14): dazu ein Worker-eigener Parser fuer die
            // Fehlgriffe im AST-Cache (AcquireWithParser). Getrennte TParser2-
            // Instanzen parsen schon heute nebeneinander (uFormBinder,
            // uDfmAnalysisRunner); globale Lexer-Zustaende werden waehrend des
            // Scans nur gelesen (Audit oben).
            WParser := nil;
            WCtx := TAnalyzeContext.Create;
            try
              WParser := TParser2.Create;
              WCtx.Config := MasterCtx.Config;
              if MasterCtx.LeakyClasses <> nil then
                WCtx.LeakyClasses.AddStrings(MasterCtx.LeakyClasses);
              WCtx.AstFileCache    := MasterCtx.AstFileCache;
              WCtx.SymbolRefIndex  := MasterCtx.SymbolRefIndex;
              WCtx.DfmRepoIndex    := MasterCtx.DfmRepoIndex;
              WCtx.TypeIndex       := MasterCtx.TypeIndex;
              WCtx.InterfaceGuidIndex := MasterCtx.InterfaceGuidIndex;
              WCtx.FileTextCache   := MasterCtx.FileTextCache;
              WCtx.ScanRootDir     := MasterCtx.ScanRootDir;
              WCtx.DetectorTimings := nil;   // G3: keine Timings im Parallel-Modus

              while CancelFlag = 0 do
              begin
                Idx := TInterlocked.Increment(NextIdx) - 1;
                if Idx >= Total then Break;
                try
                  ProcessOneFileParallel(FileList[Idx], Idx, Total, Slots[Idx],
                    WCtx, WParser, AIncludeUsesCheck, Assigned(LogStream));
                except
                  // Exceptions duerfen den Task NIE verlassen (WaitForAll
                  // wuerde sie als EAggregateException re-raisen). Stattdessen
                  // ersten Fehler merken + alle Worker stoppen; der Haupt-
                  // Thread re-raist nach dem Merge - gleiche Aussenwirkung
                  // wie der Abbruch des seriellen Loops.
                  on EAbort do
                  begin
                    TInterlocked.Exchange(AbortSeen, 1);
                    TInterlocked.Exchange(CancelFlag, 1);
                    Break;
                  end;
                  on E: Exception do
                  begin
                    // Fatal (E3): nur merken, WELCHE Klasse - als Text (unten)
                    // ginge sie verloren, und der Haupt-Thread warf bis
                    // 2026-11-14 eine gewoehnliche Exception: 'Analyseabbruch'-
                    // Fund, Bericht, Exit 3/4 statt Abbruch mit Exit 99.
                    if IsFatalScanException(E) then
                    begin
                      // E4c: Thread-Erzeugung gescheitert = Speicher.
                      if IsMemoryExhaustion(E) then
                        TInterlocked.CompareExchange(FatalKind, 1, 0)
                      else
                        TInterlocked.CompareExchange(FatalKind, 2, 0);
                      TInterlocked.Exchange(CancelFlag, 1);
                      Break;
                    end;
                    ErrLock.Enter;
                    try
                      if FirstErr = '' then
                        FirstErr := E.ClassName + ': ' + E.Message;
                    finally
                      ErrLock.Leave;
                    end;
                    TInterlocked.Exchange(CancelFlag, 1);
                    Break;
                  end;
                end;
              end;
            finally
              // Geliehene Referenzen ausklinken BEVOR der Kontext stirbt.
              WCtx.AstFileCache    := nil;
              WCtx.SymbolRefIndex  := nil;
              WCtx.DfmRepoIndex    := nil;
              WCtx.TypeIndex       := nil;
              WCtx.InterfaceGuidIndex := nil;
              WCtx.FileTextCache   := nil;
              WCtx.Free;
              WParser.Free;   // E4 - nil-sicher, falls schon Create warf
            end;
          finally
            TInterlocked.Decrement(Active);
          end;
        end);
      // Nur Tests: wirft der Haken hier, ist Task t schon EINGEREIHT - genau
      // die Lage nach einer gescheiterten Thread-Erzeugung in GrowWorkerPool.
      if Assigned(GScanFaultHook) then
        GScanFaultHook(SCAN_FAULT_TASK_QUEUED);
    end;
    except
      // E4c (Nico-Entscheid 2026-11-14, Review M1): die Erzeugung eines
      // Workers scheiterte - unter 32 Bit reicht der Adressraum fuer viele
      // Stapel-Reserven nicht (E4-Messung: 28 Worker x 32 MB). Bis dahin
      // lief diese Ausnahme ohne Fang aus der Routine, waehrend schon
      // gestartete UND eingereihte Worker weiter auf Slots und Kontext
      // zugriffen, die das finally gerade freigab; danach Exit 4 und ein
      // Lesefehler-Fund statt eines Abbruchs. Jetzt: Tor zu (kein Worker
      // faengt mehr an), laufende Worker stoppen nach ihrer Datei, und erst
      // wenn keiner mehr im Rumpf ist, geht die Ausnahme UNVERAENDERT weiter
      // - mit ihrem Originaltext (Windows-Fehler) in stderr und Scan-Log.
      // IsFatalScanException macht daraus den Abbruch (E3: Exit 99), der
      // CLI-Hinweis richtet sich nach IsMemoryExhaustion.
      on E: Exception do
      begin
        TInterlocked.Exchange(Gate, 1);
        TInterlocked.Exchange(CancelFlag, 1);
        while TInterlocked.CompareExchange(Active, 0, 0) <> 0 do
          TThread.Sleep(1);
        raise;
      end;
    end;

    try
      TTask.WaitForAll(Tasks);
    except
      // Ein Wurf, der doch aus einem Task entkam (EAggregateException): die
      // Task-Einrichtung (TAnalyzeContext.Create, LeakyClasses.AddStrings)
      // und ihr finally liegen AUSSERHALB des Datei-Fangs. Ist eine innere
      // Ausnahme fatal, geht sie wie die gemerkten unten mit ihrer echten
      // Klasse weiter - bis 2026-11-14 (Review-Runde, NEW-3) blieb
      // FatalKind 0 und der Speicher-Abbruch ging als gewoehnliche
      // Ausnahme weiter. Hinter einem schon gemerkten fatalen Fehler tritt
      // der Wurf zurueck. Alle Tasks sind hier fertig - eine einfache
      // Zuweisung genuegt.
      if FatalKind = 0 then
        FatalKind := FatalKindOf(ExceptObject);
      if FatalKind = 0 then raise;
    end;

    // E3: fataler Worker-Fehler VOR dem Merge - kein halbes Ergebnis in
    // Results (die Slots gibt das finally frei). EOutOfMemory: das
    // vorgefertigte Objekt der RTL. Stapel: ein FRISCHES Objekt im Haupt-
    // Thread statt des Worker-Objekts - dessen ExceptionRecord zeigt auf den
    // Stapel des Worker-Threads, und DescribeException liest ihn.
    case FatalKind of
      1: OutOfMemoryError;
      2: raise EStackExhausted.Create(
           'Stapel erschoepft in einem Parallel-Worker - Scan abgebrochen');
    else
      ; // 0: kein fataler Fehler - weiter zum Merge
    end;

    // ---- Deterministischer Merge in Dateilisten-Reihenfolge ----
    MergeSlotsDeterministic(Slots, Results, MasterCtx.SuppressionMarkers,
      procedure(S: string)
      begin
        // Gleiches Schreibmuster wie das serielle LogLine (Flush pro Zeile,
        // best-effort). LogStream=nil -> Sink wird nie gerufen, weil die
        // Worker dann gar keine Zeilen gepuffert haben; der Guard bleibt
        // trotzdem (defensiv).
        if Assigned(LogStream) then
          try LogStream.WriteLine(S); LogStream.Flush; except end;
      end,
      procedure(Index: Integer)
      begin
        // Progress nachgereicht auf dem Aufrufer-Thread (Semantik wie
        // SafeProgress: EAbort bricht ab, andere Callback-Fehler nicht).
        if Assigned(AProgress) then
          try
            AProgress(Index + 1, Total);
          except
            on EAbort do raise;
            on Exception do ;
          end;
      end);

    // Abbruch-Semantik des seriellen Pfads nachbilden: EAbort geht durch
    // (Caller raeumt auf), eine Worker-Exception wird als Scan-Abbruch
    // re-raist (Caller erzeugt sein 'Analyseabbruch: ...'-Finding).
    if AbortSeen <> 0 then
      Abort;
    if FirstErr <> '' then
      raise Exception.Create(FirstErr);
  finally
    Slots.Free;      // gibt nur frei, was der Merge nicht uebernommen hat
    ErrLock.Free;
  end;
end;

{ ---- Helfer fuer ParseFiles / ParseLeaks ---- }

// Vorkommen von AName in ACounts um eins erhoehen; ein neuer Name
// beginnt bei 1. Eigene Routine, damit die Zaehlung in ParseFiles nicht
// die fuenfte Ebene der Schleifen ist (SCA018).
procedure CountName(ACounts: TDictionary<string, Integer>;
  const AName: string);
begin
  if ACounts.ContainsKey(AName) then
    ACounts[AName] := ACounts[AName] + 1
  else
    ACounts.Add(AName, 1);
end;

// Entdeckte Klassen (Auto-Discovery in ParseLeaks) uebernehmen: jede
// Klasse aus AClasses, die nicht in AExcludes steht, an ARuntime (die
// per-Scan-LeakyClasses; nil fuer die Static-only-Gruppe, die keine
// Instanzen hat und keine Leak-Detektion braucht) und an ALog (die Liste
// fuer das .log). Beide Ziele und AExcludes sind nil-sicher - der Guard
// bleibt als Spiegel des alten Codes. Reihenfolge je Klasse: erst
// Laufzeit, dann Log.
procedure TakeDiscoveredClasses(const AClasses: TArray<string>;
  AExcludes, ARuntime, ALog: TStringList);
var
  Cls : string;
begin
  for Cls in AClasses do
  begin
    if Assigned(AExcludes) and (AExcludes.IndexOf(Cls) >= 0) then Continue;
    if Assigned(ARuntime) then
      ARuntime.Add(Cls);
    if Assigned(ALog) then
      ALog.Add(Cls);
  end;
end;

// E4 (2026-11-14): der Vorindex, wie er bis dahin lief - drei Builds
// nacheinander ueber den AST-Cache, jeder Baum bleibt bis zum Hauptlauf im
// Cache. Nur noch hinter dem Testhaken GPreIndexLegacy (Vergleichsweg des
// Inhaltsgleichheits-Tests); Rumpf unveraendert aus ParseLeaks gezogen.
procedure BuildPreIndexesLegacy(ACtx: TAnalyzeContext;
  AIndexFiles: TStringList; var ALastPhase: string);
begin
  ALastPhase := 'Pre-Index: DfmRepoIndex.Build';
  ACtx.DfmRepoIndex := TDfmRepoIndex.Create;
  try
    if Assigned(GScanFaultHook) then
      GScanFaultHook(SCAN_FAULT_INDEX_BUILD);   // nur Tests (uCrashDiag)
    ACtx.DfmRepoIndex.Build(AIndexFiles, ACtx.AstFileCache);
  except
    // Acquire re-raist EStackExhausted ausdruecklich - dieser Wrapper
    // darf ihn nicht eine Ebene hoeher wieder einfangen (Kontrakt
    // 2026-08-04, Regel unten in RunAllDetectors: gilt fuer ALLE
    // Verschluck-Stellen, auch kuenftige). Seit 2026-11-14 (E3) gilt
    // dasselbe fuer erschoepften Speicher: frueher fiel der Index dann
    // still weg und die Cross-Unit-Detektoren schwiegen, ohne Spur.
    if IsFatalScanException(ExceptObject) then raise;
    FreeAndNil(ACtx.DfmRepoIndex);   // ggf. nil (Build-Fehler) - ok
  end;

  // Symbol-Reference-Index. Konsumenten (Stand 2026-10-24): uVisibility-
  // Check NUR im fkUnusedPublicMember-Zweig (SCA052 schweigt, wenn eine
  // andere Unit des Index-Scopes den Member-Namen dotted benutzt) und
  // uDfmComponentUnused (SCA184, Regel U4). Die drei CanBe*-Varianten
  // (SCA050/051/107) laufen single-file und lesen ihn nicht.
  ALastPhase := 'Pre-Index: SymbolRefIndex.Build';
  ACtx.SymbolRefIndex := TSymbolReferenceIndex.Create;
  try
    if Assigned(GScanFaultHook) then
      GScanFaultHook(SCAN_FAULT_INDEX_BUILD);   // nur Tests (uCrashDiag)
    ACtx.SymbolRefIndex.Build(AIndexFiles, ACtx.AstFileCache);
  except
    // s. oben (Kontrakt 2026-08-04, E3)
    if IsFatalScanException(ExceptObject) then raise;
    FreeAndNil(ACtx.SymbolRefIndex);     // ggf. nil (Build-Fehler) - ok
  end;

  // Track C (Konzept_StrukturellePhase): Cross-Unit-Typ-Index. Baut aus
  // demselben AstFileCache (kein Doppel-Parse). Build-Fehler: FreeAndNil
  // hier -> Analyse laeuft ohne Typ-Index weiter.
  ALastPhase := 'Pre-Index: TypeIndex.Build';
  ACtx.TypeIndex := TTypeIndex.Create;
  try
    if Assigned(GScanFaultHook) then
      GScanFaultHook(SCAN_FAULT_INDEX_BUILD);   // nur Tests (uCrashDiag)
    ACtx.TypeIndex.Build(AIndexFiles, ACtx.AstFileCache);
  except
    // s. oben (Kontrakt 2026-08-04, E3)
    if IsFatalScanException(ExceptObject) then raise;
    FreeAndNil(ACtx.TypeIndex);          // ggf. nil (Build-Fehler) - ok
  end;
end;

// E4 (Nico-Entscheid 2026-11-14, A' + M2): DfmRepo-, SymbolRef- und
// TypeIndex in EINEM Durchgang je Datei (TAnalyzeContext.
// BuildCrossUnitIndexes); behalten werden unter 32 Bit nur die Baeume der
// ersten Analyse-Dateien bis 256 MB (E4b), unter 64 Bit alle - der
// Hauptlauf parst den Rest neu. Ein nicht-fataler Wurf INNERHALB eines Builders
// kostet dort nur diesen Index; ein Wurf ausserhalb (Acquire, Testhaken)
// haette frueher jeden der drei Builds getroffen - dann fallen hier alle
// drei weg. Stapel/Speicher erschoepft geht durch (E3).
procedure BuildPreIndexesSinglePass(ACtx: TAnalyzeContext;
  AIndexFiles, AAnalysisFiles: TStringList; var ALastPhase: string);
begin
  ALastPhase := 'Pre-Index: ein Durchgang (DfmRepo/SymbolRef/TypeIndex)';
  ACtx.DfmRepoIndex   := TDfmRepoIndex.Create;
  ACtx.SymbolRefIndex := TSymbolReferenceIndex.Create;
  ACtx.TypeIndex      := TTypeIndex.Create;
  try
    if Assigned(GScanFaultHook) then
      GScanFaultHook(SCAN_FAULT_INDEX_BUILD);   // nur Tests (uCrashDiag)
    // E4b: unter 32 Bit 256 MB geschaetzte AST-Groesse fuer die ersten
    // Analyse-Dateien, unter 64 Bit unbegrenzt (DefaultAstRetainBudget).
    ACtx.BuildCrossUnitIndexes(AIndexFiles, AAnalysisFiles,
      DefaultAstRetainBudget);
  except
    if IsFatalScanException(ExceptObject) then raise;
    FreeAndNil(ACtx.DfmRepoIndex);
    FreeAndNil(ACtx.SymbolRefIndex);
    FreeAndNil(ACtx.TypeIndex);
  end;
end;

{ Zaehlt uses-Items ueber alle Dateien und liefert Top-N sortiert. }

class procedure TStaticAnalyzer2.ParseFiles(FileList: TStringList;
  var Results: TStringList);
var
  Parser     : TParser2;
  NameCounts : TDictionary<string, Integer>;
  Root       : TAstNode;
  UsesList   : TList<TAstNode>;
  UsesNode   : TAstNode;
  Item       : TAstNode;
  FileName   : string;
  i          : Integer;
  Pairs      : TArray<TPair<string, Integer>>;
  Pair       : TPair<string, Integer>;
begin
  Parser     := TParser2.Create;
  NameCounts := TDictionary<string, Integer>.Create;
  try
    for i := 0 to FileList.Count - 1 do
    begin
      FileName := FileList[i];
      try
        Root := Parser.ParseFile(FileName);
      except
        // Guard-Page nach Overflow unwiederbringlich weg - s.
        // uAstFileCache.Acquire. NIE verschlucken.
        on E: Exception do
        begin
          if IsFatalScanException(E) then raise;
          Results.Add('ERROR ' + FileName + ': ' + E.Message);
          Continue;
        end;
      end;

      try
        // Alle uses-Klauseln im Baum finden (interface + implementation)
        UsesList := Root.FindAll(nkUses);
        try
          for UsesNode in UsesList do
            for Item in UsesNode.Children do
              if Item.Kind = nkUsesItem then
                CountName(NameCounts, Item.Name);
        finally
          UsesList.Free;
        end;
      finally
        Root.Free;
      end;
    end;

    // Absteigend nach Haeufigkeit sortieren
    Pairs := NameCounts.ToArray;
    TArray.Sort<TPair<string, Integer>>(Pairs,
      TComparer<TPair<string, Integer>>.Construct(
        function(const A, B: TPair<string, Integer>): Integer
        begin
          Result := B.Value - A.Value;
        end));

    for Pair in Pairs do
      Results.Add(Format('%d  %s', [Pair.Value, Pair.Key]));
  finally
    Parser.Free;
    NameCounts.Free;
  end;
end;

class procedure TStaticAnalyzer2.ParseLeaks(FileList: TStringList;
  Results: TObjectList<TLeakFinding>; AProgress: TProc<Integer, Integer>;
  AIncludeUsesCheck: Boolean; const ASide: TParseSideLists);
// MAX_FILE_BYTES kommt aus uSCAConsts.DetectorMaxFileBytes (analyser.ini ->
// MaxFileMB * 1024 * 1024). Default 5 MB.

  procedure AddFileError(const AFileName, AMsg: string);
  begin
    Results.Add(NewFileErrorFinding(AFileName, AMsg));
  end;

  procedure SafeProgress(Current, Total: Integer);
  begin
    if not Assigned(AProgress) then Exit;
    try
      AProgress(Current, Total);
    except
      on EAbort do raise; // User-Cancel muss durchgereicht werden!
      // Erschoepfter Stapel (Guard-Page weg, s. uAstFileCache.Acquire) und
      // erschoepfter Speicher (E3) NIE verschlucken - IsFatalScanException.
      // Ohne diesen else-Zweig reicht ein except-Block, der nur on-Handler
      // nennt, jede ANDERE Ausnahme weiter - der Kommentar behauptete bis
      // 2026-10-14 das Gegenteil (Review Bereich C, Major 9). Jetzt
      // wirklich verschluckt: eine Ausnahme im Fortschritts-Rueckruf des
      // Hosts darf den Scan nicht abreissen, sie kostet nur diese Anzeige.
      else if IsFatalScanException(ExceptObject) then raise;
    end;
  end;

var
  Parser    : TParser2;
  Root      : TAstNode;
  FileName  : string;
  FileSize  : Int64;
  i, Total  : Integer;
  LogPath   : string;
  LogStream : TStreamWriter;
  Watch     : TStopwatch;
  ElapsedMs : Int64;
  // Phase-Tracking fuer Crash-Diagnose. Wird an Schluesselstellen aktualisiert
  // und im Outer-Handler bei "Analyseabbruch: ..." mit-geloggt. Variable-
  // Assignment ist quasi-kostenlos; kein Logging im Happy-Path.
  LastPhase : string;
  LastFile  : string;
  // Phase-3-Foundation (Konzept_D2): besitzt die per-Scan-Instanzen
  // (AstFileCache/SymbolRefIndex/DfmRepoIndex). Globals bleiben Backward-
  // Compat-Aliase; der Context steuert nur den Lifecycle. Verhaltensneutral.
  Ctx : TAnalyzeContext;
  // UnusedSuppression (Audit_CodeReview #2, 2026-07-05): die im Main-Loop
  // pro Datei eingesammelten '// noinspection'-Marker. Der Context BESITZT
  // die Collection waehrend des Scans; im inneren finally (vor FreeAndNil(
  // Ctx)) wird sie per Ownership-Transfer hierher gerettet, weil die
  // Suppression-Phase (TSuppression.ApplyToFindings) erst NACH dem Context-
  // Teardown laeuft. Die aeusserste try-finally-Klammer unten gibt sie auf
  // JEDEM Pfad frei (auch beim Re-Raise aus dem Scan).
  PreMarkers : TObjectDictionary<string, TList<TSuppressionMarker>>;
  // Audit 2026-07-01 (Global-State): Snapshot der Caller/User/INI-konfigurierten
  // LeakyClasses VOR der Auto-Discovery. AutoDiscovery ergaenzt die GLOBALE
  // LeakyClasses waehrend des Scans; ohne Restore akkumulieren die auto-
  // entdeckten Klassen ueber wiederholte Scans (Server/IDE-Reuse) und
  // verfaelschen Folge-Scans. Im finally wird auf diesen Baseline restauriert.
  LeakySnapshot : TArray<string>;
  // TD-1 Inkrement 2b (2026-07-06): per-Scan-Filter-Werte fuer die Post-Filter-
  // Phase. Diese laeuft NACH FreeAndNil(Ctx) (Suppression/Confidence unten),
  // darum werden die Werte - wie PreMarkers - vorher aus dem Context gerettet.
  PostMinConf : TFindingConfidence;
  PostEnKinds : TFindingKinds;
  // K2 Stufe 1 (2026-08-26): Politik-Schalter, gleiches Snapshot-Muster.
  PostEvidTier : Boolean;
  // Gegenpruefung 2026-08-26: Severity-Schwelle fuer den Deckel-Nachzug.
  PostMinSev   : TLeakSeverity;
  // Perf Stufe 2 (2026-07-25): True wenn der Main-Loop parallel laeuft
  // (Gate-Auswertung s.u.; Default AUS, opt-in via DetectorParallelScan).
  UseParallel : Boolean;

  procedure LogLine(const S: string);
  begin
    if Assigned(LogStream) then
      try LogStream.WriteLine(S); LogStream.Flush; except end;
  end;

begin
  if (FileList = nil) or (Results = nil) then Exit;

  // Audit 2026-07-01 (Global-State): Baseline der Caller/User/INI-konfigurierten
  // LeakyClasses sichern (VOR jeder Auto-Discovery). Im finally wird darauf
  // zurueckgesetzt, damit die per-Scan auto-entdeckten Klassen nicht ueber
  // wiederholte Scans in der GLOBALEN LeakyClasses akkumulieren.
  if AutoDiscoverCustomClasses and Assigned(LeakyClasses) then
    LeakySnapshot := LeakyClasses.ToStringArray
  else
    LeakySnapshot := nil;

  // Log-Datei zur Diagnose: zeigt pro Datei welcher Schritt wie lange dauert.
  // Bei "App haengt" laesst sich daraus ablesen welche Datei der Uebeltaeter ist.
  LogStream := nil;
  // Selbe Log-Datei wie der Scan - liegt im %APPDATA%\StaticCodeAnalyser
  // Verzeichnis (gleiches wie ignore.txt).
  LogPath := TIgnoreList.LogFilePath;
  try
    if not DirectoryExists(TIgnoreList.ConfigDir) then
      ForceDirectories(TIgnoreList.ConfigDir);
  except
    // Best-effort: kein ConfigDir = kein Log, der Scan laeuft trotzdem.
  end;
  Parser := nil;
  LastPhase := 'init';
  LastFile  := '';
  PreMarkers := nil;
  // UnusedSuppression (Audit #2, 2026-07-05): aeusserste Klammer NUR fuer
  // PreMarkers - die Marker-Collection wechselt im inneren finally per
  // Ownership-Transfer vom Ctx hierher und muss auch dann freigegeben
  // werden, wenn der Scan per Re-Raise abbricht (die Post-Filter unten
  // laufen dann nie). Bewusst ohne Re-Indent des Bestands - gleiches
  // Muster wie der Outer-Diagnose-Try weiter unten.
  try
  // Eine gemeinsame try-finally klammer fuer LogStream UND Parser - so leakt
  // weder bei Parser-Create-OOM der LogStream noch umgekehrt.
  try
    try
      // Append-Modus, damit der Scan-Log nicht ueberschrieben wird
      LogStream := TStreamWriter.Create(LogPath, True, TEncoding.UTF8);
      LogLine('=== ParseLeaks gestartet: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now, TFormatSettings.Invariant)
              + ' (' + IntToStr(FileList.Count) + ' Dateien) ===');
    except
      LogStream := nil;
    end;

    Ctx := nil;   // defensiv: FreeAndNil(Ctx) im finally muss immer sicher sein

    // Outer-Diagnose-Try: bei Exception VOR re-raise die letzte Phase + das
    // aktuelle File ins Log schreiben. Sonst sieht der Caller-Outer-Handler
    // nur "Analyseabbruch: <Message>" ohne Kontext.
    try


    // AST-File-Cache: pro .pas einmal parsen, von beiden Pre-Indizes UND
    // dem Main-Loop wiederverwendet. Spart 2 von 3 Parser-Durchlaeufen pro
    // File (perf_analyse.md Hot-Spot A).
    // Phase-3 D.2.3: Context erzeugen, der die per-Scan-Instanzen
    // (AstFileCache/DfmRepoIndex/SymbolRefIndex) BESITZT und am Scan-Ende
    // freigibt. Keine Prozess-Globals mehr fuer diese drei -> jeder (auch
    // paralleler) Scan arbeitet auf eigenem State.
    Ctx := TAnalyzeContext.Create;
    // TD-1 (2026-07-06): skalare Scan-Config JETZT aus den uSCAConsts-Globals
    // in den Context snapshotten (Globals halten hier bereits die Scan-Config
    // aus ApplyConfig/SetupForRun). Ab hier lesen die migrierten Scan-Pfade
    // Schwellen/Filter/Flags aus Ctx.Config statt direkt vom Prozess-Global -
    // Voraussetzung fuer parallele Scans, byte-identisch weil Config==Globals.
    Ctx.SnapshotConfigFromGlobals;
    // Anker fuer die tplFixtureDir-Gates (Review 2026-08-06 Punkt 17):
    // engste gemeinsame Wurzel der Dateiliste. Bevorzugt die INDEX-
    // Liste - beim Einzeldatei-Scan mit ProjectRoot ueberspannt sie das
    // Projekt, waehrend die Analyse-Liste nur die eine Datei enthaelt
    // (deren eigenes Verzeichnis waere ein zu tiefer Anker und schaltete
    // das Gate faktisch ab).
    if (ASide.IndexFiles <> nil) and (ASide.IndexFiles.Count > 0) then
      Ctx.ScanRootDir := TDetectorUtils.CommonDirOf(ASide.IndexFiles)
    else
      Ctx.ScanRootDir := TDetectorUtils.CommonDirOf(FileList);
    // TD-1 Inkrement 2c (2026-07-06): LeakyClasses-Baseline in den Context
    // kopieren. Der Global haelt hier bereits die per-Scan-Baseline
    // (RegisterToLeakyClasses lief in ApplyConfig/SetupForRun VOR dem Scan);
    // ab jetzt haengt die AutoDiscovery ihre Funde an Ctx.LeakyClasses statt an
    // den Global (s.u.), und die Leak-Detektoren lesen via CtxLeakyClasses aus
    // dem Context. Byte-identisch: gleicher Inhalt + gleiche List-Settings wie
    // der Global, nur nicht mehr prozessweit geteilt. AddStrings auf die
    // sortierte Ziel-Liste uebernimmt den Inhalt (Reihenfolge egal, dupIgnore).
    if Assigned(LeakyClasses) then
      Ctx.LeakyClasses.AddStrings(LeakyClasses);

    Ctx.AstFileCache := TAstFileCache.Create;

    // File-Text-Cache: pro .pas einmal Lines.LoadFromFile, von den
    // File-Scan-Detektoren (Todo, With, Reversed, Length, Tautological,
    // DuplicateBlock, CustomRule) wiederverwendet (perf_analyse.md
    // Hot-Spot B).
    // Lifecycle-Fix 2026-07-04 (Audit Global-State): Clear + WIEDERVERWENDUNG
    // der einen Prozess-Instanz statt FreeAndNil + Re-Create. Das alte Muster
    // riss ein Use-after-free-Fenster fuer jeden Halter der ALTEN Referenz
    // auf (das Cache-OBJEKT wechselte die Identitaet bei jedem Scan-Start).
    // Clear ist hier sicher: das TObjectDictionary (doOwnsValues) gibt nur
    // die EINTRAEGE frei - saemtliche AcquireLines-Konsumenten (Detektoren,
    // uSuppression, uFindingFingerprint, uStaticAnalyzer2) nutzen die Lines
    // strikt transient (Acquire -> try/finally ReleaseLines) und halten
    // zwischen Scans keine Value-Referenzen; der Main-Loop cleart ohnehin
    // schon nach jedem File. Kein Leak: Clear raeumt dieselben Eintraege ab,
    // die vorher der Destructor abgeraeumt hat.
    if Assigned(gFileTextCache) then
      gFileTextCache.Clear                 // Instanz bleibt stabil - alte
                                           // Referenzen bleiben gueltig
    else
      gFileTextCache := TFileTextCache.Create;
    Ctx.FileTextCache := gFileTextCache;   // nur referenziert (lebt weiter)

    // Repo-weiten Index fuer Cross-Unit-Detektoren einmal pro Scan
    // aufbauen. Wenn das Build crasht (defekte .pas), schluckt der
    // Index das selbst - der Hauptanalyse-Pfad laeuft auch ohne Index
    // weiter, Cross-Unit-Detektoren schweigen dann mangels Daten.
    //
    // ASide.IndexFiles ist optional: wenn der Aufrufer einen breiteren
    // Projekt-Scope mitgibt (z.B. Single-File-Analyse mit ProjectRoot),
    // wird der Index aus dem groesseren Scope aufgebaut. Sonst Default:
    // Index = analysierte Files.
    var IndexFiles: TStringList := ASide.IndexFiles;
    if IndexFiles = nil then IndexFiles := FileList;

    // Dateizahl des Laufs VOR den Pre-Indizes melden (Review-Runde
    // 2026-11-14, M3): der erste Tick der Datei-Phase kam bisher erst aus dem
    // Main-Loop - der wahrscheinlichste Speicher-Abbruch liegt aber hier, und
    // Projekt-/Gruppen-/Listen-Laeufe haben keine Walk-Ticks. Alle
    // Fortschritts-Abnehmer (IDE-Runner, Watch, Standalone) vertragen
    // (0, Total): Marquee -> Normal, 'Datei 0 / N'. Semantik wie jeder Tick
    // (SafeProgress): EAbort und fatale Ausnahmen gehen durch.
    if FileList.Count > 0 then
      SafeProgress(0, FileList.Count);

    // Cross-Unit-Indizes DfmRepo/SymbolRef/Type. Seit E4 (Nico-Entscheid
    // 2026-11-14, A' + M2) in EINEM Durchgang je Datei, ohne alle Baeume bis
    // zum Hauptlauf zu behalten, und mit dem MaxFileBytes-Tor des Hauptlaufs
    // (Details an TAnalyzeContext.BuildCrossUnitIndexes). Der alte Weg -
    // drei Builds nacheinander, jeder Baum im Cache bis zum Hauptlauf -
    // bleibt hinter dem Testhaken GPreIndexLegacy als Vergleich.
    if GPreIndexLegacy then
      BuildPreIndexesLegacy(Ctx, IndexFiles, LastPhase)
    else
      BuildPreIndexesSinglePass(Ctx, IndexFiles, FileList, LastPhase);

    // SCA198 DuplicateInterfaceGuid: GUID -> Fundstellen, ueber ALLE
    // Index-Dateien. Lexikalisch (der Parser fuehrt die GUID nicht, s.
    // uInterfaceGuidIndex) und BEWUSST OHNE Text-Cache: Build liest jede
    // Datei selbst ueber TryLoadLinesWithFallback und gibt sie sofort frei
    // (Begruendung an uInterfaceGuidIndex.Build) - unabhaengig von
    // AstFileCache und FileTextCache. Bis 2026-11-14 stand hier "baut aus
    // dem FileTextCache"; das war nie so (E4-Messung). Faellt der Build aus,
    // meldet SCA197 weiter (fehlende GUIDs sind je Datei entscheidbar) und
    // SCA198 schweigt.
    LastPhase := 'Pre-Index: InterfaceGuidIndex.Build';
    Ctx.InterfaceGuidIndex := TInterfaceGuidIndex.Create;
    try
      if Assigned(GScanFaultHook) then
        GScanFaultHook(SCAN_FAULT_INDEX_BUILD);   // nur Tests (uCrashDiag)
      // E4/M2: dasselbe Groessentor wie der Hauptlauf; der Vergleichsweg
      // (GPreIndexLegacy) liest wie bisher jede Datei.
      if GPreIndexLegacy then
        Ctx.InterfaceGuidIndex.Build(IndexFiles)
      else
        Ctx.InterfaceGuidIndex.Build(IndexFiles, Ctx.Config.MaxFileBytes);
    except
      // Acquire re-raist EStackExhausted ausdruecklich - dieser Wrapper
      // darf ihn nicht eine Ebene hoeher wieder einfangen (Kontrakt
      // 2026-08-04, Regel unten in RunAllDetectors: gilt fuer ALLE
      // Verschluck-Stellen, auch kuenftige).
      if IsFatalScanException(ExceptObject) then raise;
      FreeAndNil(Ctx.InterfaceGuidIndex);
    end;

    Ctx.DetectorTimings := gDetectorTimings;    // nur referenziert (Caller-owned)

    LastPhase := 'Parser.Create + Main-Loop start';
    Parser := TParser2.Create;
    Total  := FileList.Count;

    // ---- Perf Stufe 2 (2026-07-25): Parallel-Gate -------------------------
    // Per-File-Parallelisierung nur wenn ALLE Bedingungen erfuellt sind;
    // sonst laeuft der (unveraenderte) serielle Loop unten - byte-identisch
    // zum Stand vor Stufe 2. Gruende pro Bedingung im Audit-Kommentar bei
    // RunParallelMainLoop:
    //   * ParallelScan: opt-in Flag (CLI --parallel / TScanRequest.Parallel).
    //   * Total > 1: Single-File/ssSource lohnt und braucht keinen Pool.
    //   * AstFileCache: der Parallel-Worker holt seinen Baum ueber den Cache
    //     (seit E4 mit eigenem Parser fuer Fehlgriffe: AcquireWithParser).
    //   * not AutoDiscover: Discovery wirkt kumulativ ueber die DATEI-
    //     REIHENFOLGE (Fund in Datei i beeinflusst Datei i+1) - parallel
    //     nicht deterministisch abbildbar.
    //   * not HasRules: vorkompilierte Custom-Rule-Regexe (TRegEx) sind
    //     nicht concurrent-safe.
    //   * DetectorTimings = nil: --time-detectors misst seriell (G3).
    UseParallel := Ctx.Config.ParallelScan
      and (Total > 1)
      and Assigned(Ctx.AstFileCache)
      and (not Ctx.Config.AutoDiscover)
      and (not TCustomRuleDetector.HasRules)
      and (Ctx.DetectorTimings = nil)
      // uGateStats zaehlt in ein ungeschuetztes Dictionary - wie die
      // Timings misst es bewusst seriell.
      and (gGateHits = nil);

    // Auskunft geben, wenn parallel gewuenscht war und es nicht dazu kam.
    // Reihenfolge = Gate-Reihenfolge oben; genannt wird die ERSTE zutreffende
    // Ursache, denn die muss der Aufrufer zuerst beseitigen. Einzige Quelle
    // der Wahrheit bleibt das Gate selbst - die Bedingungen werden hier
    // NICHT zweitausgewertet, sondern nur der Reihe nach befragt.
    gParallelDeclineReason := '';
    if Ctx.Config.ParallelScan and (not UseParallel) then
    begin
      if Total <= 1 then
        gParallelDeclineReason := 'nur eine Datei zu analysieren'
      else if not Assigned(Ctx.AstFileCache) then
        gParallelDeclineReason := 'kein AST-Cache aktiv'
      else if Ctx.Config.AutoDiscover then
        gParallelDeclineReason :=
          'AutoDiscoverClasses ist an - Discovery wirkt ueber die '
          + 'Dateireihenfolge und ist parallel nicht deterministisch '
          + '([Detectors] AutoDiscoverClasses=0 in der analyser.ini)'
      else if TCustomRuleDetector.HasRules then
        gParallelDeclineReason :=
          'Custom-Rules sind geladen - vorkompilierte Regexe sind nicht '
          + 'concurrent-safe'
      else if Ctx.DetectorTimings <> nil then
        gParallelDeclineReason := '--time-detectors misst bewusst seriell'
      else if gGateHits <> nil then
        gParallelDeclineReason := '--gate-stats zaehlt in ein '
          + 'ungeschuetztes Dictionary und misst deshalb seriell'
      else
        gParallelDeclineReason := 'Grund unbekannt - Gate-Bedingung ohne '
          + 'zugehoerige Erklaerung, bitte melden';
      LogLine('=== Parallel-Modus ABGELEHNT: ' + gParallelDeclineReason
              + ' - Lauf ist seriell ===');
    end;

    if UseParallel then
    begin
      LastPhase := Format('Parallel-Main-Loop (%d Dateien)', [Total]);
      LogLine(Format('=== Parallel-Modus aktiv (%d Dateien) ===', [Total]));
      RunParallelMainLoop(FileList, Results, Ctx, AIncludeUsesCheck,
        AProgress, LogStream);
    end
    else
    // Serieller Main-Loop - unveraendert (die for-Schleife ist das
    // else-Statement; bewusst kein Re-Indent des Bestands).
    for i := 0 to Total - 1 do
    begin
      SafeProgress(i + 1, Total);

      FileName := FileList[i];
      LastFile  := FileName;
      LastPhase := Format('File %d/%d: pre-check', [i + 1, Total]);

      // Leerer Dateiname -> ignorieren (defensiv)
      if Trim(FileName) = '' then
      begin
        AddFileError('(leer)', 'Leerer Dateiname in der Liste');
        Continue;
      end;

      // Datei-Existenz pruefen (mit Exception-Schutz - Race-Conditions)
      // E4: jeder Ausstieg vor dem try gibt einen Vorindex-Baum der Datei
      // frei (EvictSkippedAst) - das Evict im finally erreicht er nicht.
      try
        if not TFile.Exists(FileName) then
        begin
          AddFileError(FileName, 'Datei nicht gefunden');
          EvictSkippedAst(Ctx, FileName);
          Continue;
        end;
      except
        // Guard-Page nach Overflow unwiederbringlich weg - s.
        // uAstFileCache.Acquire. NIE verschlucken.
        on E: Exception do
        begin
          if IsFatalScanException(E) then raise;
          AddFileError(FileName, 'Datei-Existenzpruefung fehlgeschlagen: ' + E.Message);
          EvictSkippedAst(Ctx, FileName);
          Continue;
        end;
      end;

      // Datei-Groesse pruefen (Datei kann zwischen Exists und GetSize verschwinden)
      try
        FileSize := TFile.GetSize(FileName);
      except
        // Guard-Page nach Overflow unwiederbringlich weg - s.
        // uAstFileCache.Acquire. NIE verschlucken.
        on E: Exception do
        begin
          if IsFatalScanException(E) then raise;
          AddFileError(FileName, 'Dateigroesse nicht ermittelbar: ' + E.Message);
          EvictSkippedAst(Ctx, FileName);
          Continue;
        end;
      end;

      if FileSize > Ctx.Config.MaxFileBytes then   // TD-1: per-Scan statt Global
      begin
        AddFileError(FileName, Format('Datei zu groß (%.1f MB) – Analyse übersprungen',
                                     [FileSize / (1024 * 1024)]));
        EvictSkippedAst(Ctx, FileName);
        Continue;
      end;

      // Leere Dateien ueberspringen (nichts zu analysieren, kein Fehler)
      if FileSize = 0 then
      begin
        EvictSkippedAst(Ctx, FileName);
        Continue;
      end;

      // Datei einlesen und parsen
      LogLine(Format('[%d/%d] %s (%d KB)',
                     [i + 1, Total, FileName, FileSize div 1024]));
      Watch := TStopwatch.StartNew;

      Root := nil;
      // OwnsRoot=False wenn der Cache das Root besitzt (er freet es bei
      // Evict). True wenn lokal geparst -> nach AST-Verarbeitung selbst free.
      var OwnsRoot := False;
      // E4 (Review m5): True, wenn Acquire hier parsen musste (Fehlgriff) -
      // dann steht im Log eine Parse-Zeit, keine Cache-Zeit.
      var ParsedNow := False;
      LastPhase := Format('File %d/%d: Parse/Acquire', [i + 1, Total]);
      try
        try
          // Cache-Pfad bevorzugen: der Vorindex hat das Root schon erzeugt -
          // seit E4 nur noch fuer die Dateien im Budget (ein Fehlgriff parst
          // hier neu, im Cache, und das finally gibt ihn wieder frei).
          if Assigned(Ctx.AstFileCache) then
          begin
            Root := Ctx.AstFileCache.Acquire(FileName, ParsedNow);
            OwnsRoot := False;
          end
          else
          begin
            Root := Parser.ParseFile(FileName);
            OwnsRoot := True;
          end;
        except
          // Guard-Page nach Overflow unwiederbringlich weg - s.
          // uAstFileCache.Acquire. NIE verschlucken.
          on E: Exception do
          begin
            if IsFatalScanException(E) then raise;
            CrashStackReport('Parser', FileName, E);
            LogLine('  PARSER-FEHLER: ' + DescribeException(E));
            AddFileError(FileName, 'Lesefehler: ' + DescribeException(E));
            Continue;
          end;
        end;

        if Root = nil then
        begin
          // Bei Cache-Pfad ist die konkrete Parser-Exception in
          // gAstFileCache.FFailed hinterlegt - rausholen damit der Log
          // dieselbe Info enthaelt wie im Fallback-Pfad.
          var FailMsg := '';
          if Assigned(Ctx.AstFileCache) then
            FailMsg := Ctx.AstFileCache.GetFailMessage(FileName);
          if FailMsg = '' then FailMsg := 'Parser lieferte kein Ergebnis';
          LogLine('  PARSER-FEHLER: ' + FailMsg);
          AddFileError(FileName, FailMsg);
          Continue;
        end;

        ElapsedMs := Watch.ElapsedMilliseconds;
        // Bei einem Cache-Treffer ist das eine Lookup-Zeit (~0 ms); im
        // Fallback-Pfad und bei einem Fehlgriff (seit E4 unter 32 Bit ueber
        // dem Budget der Normalfall) echte Parse-Zeit - nur dort die
        // Slow-Warning (ParseLogLine; LogLine ohne LogStream ist ein No-op).
        if Assigned(LogStream) then
          LogLine(ParseLogLine(OwnsRoot or ParsedNow, ElapsedMs));

        // Detektoren ausfuehren - jeder einzeln geschuetzt, damit ein
        // fehlerhafter Detektor nicht alle anderen blockiert.
        // Vorher hardcoded 'for DetectorIdx := 0 to 20' + grosse case-Anweisung -
        // jetzt iterativ ueber RunAllDetectors-Helper. Hinzufuegen eines
        // Detektors -> nur ein Eintrag in der Helper-Funktion.
        // Closures captern LogStream/Results/FileName direkt, da nested procs
        // (LogLine/AddFileError) von anonymen Methoden nicht referenziert
        // werden duerfen (E2555).
        var CaptLogStream := LogStream;
        var CaptResults   := Results;
        var CaptFileName  := FileName;

        // Auto-Discovery: wenn aktiviert, vor dem MemoryLeak-Detektor das AST
        // nach Custom-Klassen scannen und LeakyClasses ergaenzen. Wirkt fuer
        // alle nachfolgenden Files in DIESEM Lauf - kumulativ, weil
        // Sorted+dupIgnore.
        // ExcludeLeakyClasses werden hier respektiert - sonst koennte
        // Discovery eine vom User explizit ausgeschlossene Klasse wieder
        // einschleusen.
        // Auto-Discovery: TCustomClassDiscovery teilt die gefundenen Klassen
        // in zwei Gruppen auf - "instantiable" (Konstruktor/Destruktor oder
        // Create-Aufruf in der Unit) und "static-only" (keine Instanziierungs-
        // Hinweise gefunden, vermutlich Utility-Klassen).
        //
        //  * Instantiable -> Runtime-LeakyClasses (Detektion in diesem Lauf)
        //                    + DiscoveredClasses (fuer .log)
        //  * StaticOnly   -> nur DiscoveredStaticClasses (.log, auskommentiert)
        //
        // Beide Gruppen respektieren LeakyClassExcludes. Die INI bleibt
        // unangetastet; der User entscheidet handisch welche Klasse er in
        // [Detectors] LeakyClasses uebernimmt.
        LastPhase := Format('File %d/%d: AutoDiscovery', [i + 1, Total]);
        if Ctx.Config.AutoDiscover then   // TD-1: per-Scan-Gate statt Global
        try
          var Instantiable : TArray<string>;
          var StaticOnly   : TArray<string>;
          TCustomClassDiscovery.DiscoverInUnit(Root, Instantiable, StaticOnly);

          // TD-1 Inkrement 2c: Discovery-Funde an die per-Scan-Kopie haengen
          // (nicht mehr an den Prozess-Global). Ctx.LeakyClasses existiert
          // immer (Constructor). Static-only bewusst NICHT in LeakyClasses
          // (nil) - die Schleifen selbst stehen in TakeDiscoveredClasses,
          // sonst waere der Ausschluss-Guard die fuenfte Ebene (SCA018).
          TakeDiscoveredClasses(Instantiable, LeakyClassExcludes,
            Ctx.LeakyClasses, DiscoveredClasses);
          TakeDiscoveredClasses(StaticOnly, LeakyClassExcludes,
            nil, DiscoveredStaticClasses);
        except
          // Audit 2026-07-01 (Error-Handling): Discovery-Fehler auf EINER Datei
          // darf nicht den GESAMTEN Scan abreissen (frueher: Exception
          // propagierte an der try/finally vorbei aus der File-Schleife).
          // Wie der RunAllDetectors-Fehlerpfad: als fkFileReadError melden +
          // weiter. User-Cancel (EAbort) bleibt durchgereicht.
          on EAbort do raise;
          // Guard-Page nach Overflow unwiederbringlich weg - s.
          // uAstFileCache.Acquire. NIE verschlucken; ebenso erschoepften
          // Speicher (IsFatalScanException, E3).
          on E: Exception do
          begin
            if IsFatalScanException(E) then raise;
            Results.Add(NewFileErrorFinding(FileName,
              'AutoDiscovery failed: ' + DescribeException(E)));
          end;
        end;

        // Custom-Rules (aus analyser-rules.yml) NACH den built-in
        // Detektoren - so liegen sie im Output sortierbar zusammen.
        // No-op wenn TCustomRuleDetector.LoadFromYaml nicht aufgerufen
        // wurde (HasRules = False).
        LastPhase := Format('File %d/%d: CustomRules', [i + 1, Total]);
        if TCustomRuleDetector.HasRules then
          try
            TCustomRuleDetector.AnalyzeFile(FileName, Results, Ctx);
          except
            // Audit 2026-07-01 (Error-Handling): eine fehlerhafte Custom-Rule
            // darf nicht den GESAMTEN Scan abreissen - als fkFileReadError
            // melden + weiter. EAbort bleibt durchgereicht.
            on EAbort do raise;
            // Guard-Page nach Overflow unwiederbringlich weg - s.
            // uAstFileCache.Acquire. NIE verschlucken; ebenso erschoepften
            // Speicher (IsFatalScanException, E3).
            on E: Exception do
            begin
              if IsFatalScanException(E) then raise;
              Results.Add(NewFileErrorFinding(FileName,
                'CustomRules failed: ' + DescribeException(E)));
            end;
          end;

        LastPhase := Format('File %d/%d: RunAllDetectors', [i + 1, Total]);
        RunAllDetectors(Root, FileName, Results, AIncludeUsesCheck, Ctx,
          procedure(const Name: string; ElapsedTicks: Int64)
          var
            SlowMs: Int64;
          begin
            // Logzeile unveraendert: ganze ms (abgeschnitten), Schwelle > 500.
            // Eigener Name: ParseLeaks hat selbst ein ElapsedMs (Parse-Zeit).
            SlowMs := DetectorTicksToWholeMs(ElapsedTicks, TStopwatch.Frequency);
            if (SlowMs > SLOW_LOG_MS) and Assigned(CaptLogStream) then
              try
                CaptLogStream.WriteLine(Format('  Detektor %s: %d ms (langsam!)',
                  [Name, SlowMs]));
                CaptLogStream.Flush;
              except end;
            // Per-Detector-Timing aggregieren wenn Accumulator vom Caller
            // bereitgestellt wurde (nil -> No-Op). Spart einem CLI-
            // Konsumenten den eigenen AOnTime-Pfad zu bauen.
            AccumulateDetectorTicks(gDetectorTimings, Name, ElapsedTicks);
          end,
          procedure(const Name, ErrMsg: string)
          begin
            if Assigned(CaptLogStream) then
              try
                CaptLogStream.WriteLine(Format('  DETEKTOR %s FEHLER: %s',
                  [Name, ErrMsg]));
                CaptLogStream.Flush;
              except end;
            // Unit-Funktion statt des lokalen AddFileError (Capture-Grenze).
            CaptResults.Add(NewFileErrorFinding(CaptFileName,
              Format(DETECTOR_FAILED_FMT, [Name, ErrMsg])));
          end);

        // UnusedSuppression Scan-Zeit-Collection (Audit #2a, 2026-07-05):
        // Marker dieser Datei JETZT einsammeln - der Dateitext liegt noch
        // heiss im gFileTextCache (das finally unten cleart ihn gleich).
        // Bewusst NUR fuer erfolgreich gescannte Dateien (nach RunAll-
        // Detectors): fuer Parse-Fehler-Dateien liefe kein Detektor, jeder
        // Marker waere trivial "unused" - das waere Rauschen, kein Signal.
        LastPhase := Format('File %d/%d: CollectSuppressionMarkers',
                            [i + 1, Total]);
        try
          TSuppression.CollectMarkersForScan(FileName, Ctx.SuppressionMarkers);
        except
          // Best-effort: ein Collection-Fehler degradiert nur das Unused-
          // Tracking dieser Datei, nicht den Scan. User-Cancel geht durch.
          on EAbort do raise;
          // Guard-Page nach Overflow unwiederbringlich weg - s.
          // uAstFileCache.Acquire. NIE verschlucken.
          on E: Exception do
            if IsFatalScanException(E) then raise;
        end;
      finally
        LastPhase := Format('File %d/%d: finally Root.Free/Evict', [i + 1, Total]);
        if OwnsRoot then
          Root.Free
        else if Assigned(Ctx.AstFileCache) then
          Ctx.AstFileCache.Evict(FileName);  // Memory-Peak bremsen
        LastPhase := Format('File %d/%d: finally gFileTextCache.Clear', [i + 1, Total]);
        // Text-Cache fuer die abgearbeitete Datei freigeben - die File-Scan-
        // Detektoren haben sie konsumiert, niemand brauchts mehr.
        if Assigned(gFileTextCache) then
          gFileTextCache.Clear;
      end;
    end;
    // SCA201: Konfigurationsdateien - nach den Units, vor dem Context-
    // Teardown, damit die Post-Filter unten auch diese Funde sehen.
    LastPhase := 'Konfigurations-Durchlauf (SCA201)';
    RunConfigPass(ASide, Results, Ctx);
    LastPhase := 'Main-Loop fertig, post-process';

    // Outer-Diagnose-Try Schliessung: bei Exception VOR re-raise die letzte
    // Phase + das aktuelle File ins Log schreiben. So sieht der Caller-Outer-
    // Handler (AnalyzeLeaksRecursive etc.) statt nur "Analyseabbruch: <msg>"
    // im scan.log einen klaren Trail "letzte Phase: ... aktuelles File: ...".
    except
      on EAbort do raise;
      on E: Exception do
      begin
        LogLine('');
        LogLine(Format('=== ABBRUCH: %s: %s ===',
                       [E.ClassName, E.Message]));
        LogLine(Format('=== letzte Phase: %s ===',  [LastPhase]));
        if LastFile <> '' then
          LogLine(Format('=== aktuelles File: %s ===', [LastFile]))
        else
          LogLine('=== aktuelles File: (n/a - Crash vor Main-Loop) ===');
        // Re-raise damit der Caller-Outer-Handler sein "Analyseabbruch: ..."
        // SARIF/UI-Finding wie bisher anlegt. Im scan.log steht jetzt der
        // Kontext direkt vor dieser Meldung.
        raise;
      end;
    end;
  finally
    // LogStream auch bei EAbort sauber schliessen, danach Parser.
    // Eine gemeinsame Klammer verhindert dass Parser-Create-OOM den LogStream
    // hinterlaesst oder umgekehrt.
    LogLine('=== ParseLeaks fertig: ' + FormatDateTime('hh:nn:ss', Now, TFormatSettings.Invariant) + ' ===');
    if Assigned(LogStream) then
      FreeAndNil(LogStream);
    Parser.Free;
    // Repo-Index nach dem Scan wieder freigeben - Cross-Unit-Detektoren
    // ausserhalb dieses Scans sollen nicht versehentlich stale Daten sehen.
    // Phase-3-Foundation: der Context besitzt AstFileCache/SymbolRefIndex/
    // DfmRepoIndex und gibt sie hier frei (gleiche 3 Instanzen, gleiche
    // Reihenfolge wie zuvor). Danach die Backward-Compat-Globals auf nil
    // setzen (zeigten auf die jetzt freigegebenen Instanzen). gFileTextCache
    // wird vom Context NICHT angefasst und lebt absichtlich weiter.
    // UnusedSuppression (Audit #2, 2026-07-05): die Marker-Collection
    // ueberlebt den Context - Ownership-Transfer ins lokale PreMarkers
    // (Suppression-Phase unten braucht sie; die aeusserste Klammer gibt
    // sie frei). Ctx.Destroy sieht nil und fasst nichts an.
    if Ctx <> nil then
    begin
      PreMarkers := Ctx.SuppressionMarkers;
      Ctx.SuppressionMarkers := nil;
    end;
    // TD-1 Inkrement 2b (2026-07-06): per-Scan-Filter-Werte VOR FreeAndNil(Ctx)
    // retten - die Post-Filter-Phase (Suppression/Confidence unten) laeuft nach
    // dem Context-Teardown, wuerde also sonst wieder die Prozess-Globals lesen.
    // Cfg*(Ctx) ist nil-sicher (Global-Fallback). Byte-identisch, weil der
    // Config-Snapshot == Global zur Scan-Zeit ist (Filter-Skalar mutiert nicht).
    PostMinConf := CfgMinConfidence(Ctx);
    PostEnKinds := CfgEnabledKinds(Ctx);
    // K2 Stufe 1: die Evidenz-Politik hat (noch) kein Ctx-Feld, der
    // Schalter ist ein reiner Prozess-Global - Snapshot trotzdem HIER,
    // damit er dieselbe Lebensregel traegt wie PostMinConf/PostEnKinds
    // (Post-Filter liest nie frische Globals nach dem Teardown).
    PostEvidTier := uSCAConsts.EvidenceTiering;
    // Kohorten-Stempel (Gegenpruefungs-MINOR 2026-08-26): der SARIF-
    // Export dieses Prozesses richtet sich nach dem Politik-Zustand DES
    // SCANS, nicht nach dem Live-Schalter zur Export-Zeit.
    uSCAConsts.LastScanEvidenceTiering := PostEvidTier;
    // Gegenpruefung 2026-08-26 (MAJOR): auch die Severity-Schwelle
    // snapshotten - der Deckel muss sie nachziehen, sonst unterlaufen
    // gedeckelte Funde einen error-only-Report (Details am Interface
    // von TEvidenceTiering.ApplyToFindings).
    PostMinSev := CfgMinSeverity(Ctx);
    FreeAndNil(Ctx);
    // Audit 2026-07-01 (Global-State): die in diesem Scan auto-entdeckten Klassen
    // wieder aus der GLOBALEN LeakyClasses entfernen -> zurueck auf die Caller-
    // Baseline. Verhindert Akkumulation ueber wiederholte Scans (Server/IDE-
    // Reuse) und damit Detektions-Drift in Folge-Scans.
    // TD-1 Inkrement 2c (2026-07-06): jetzt effektiv ein No-Op - seit die
    // AutoDiscovery in Ctx.LeakyClasses schreibt (s.o.), wird der Global
    // scan-zeit NICHT mehr mutiert; Clear+Re-Add stellt also dieselbe Baseline
    // wieder her. BEWUSST BELASSEN (minimiert Diff/Risiko ohne Build und bleibt
    // korrekt, falls je wieder etwas den Global scan-zeit anfasst).
    if AutoDiscoverCustomClasses and Assigned(LeakyClasses) then
    begin
      LeakyClasses.Clear;
      if LeakySnapshot <> nil then
        LeakyClasses.AddStrings(LeakySnapshot);
    end;
    // gFileTextCache (die Instanz) lebt weiter bis zur naechsten Scan-Start-
    // Phase bzw. dem finalization-Block - er bleibt der Weg der Nachlauf-
    // Leser (Unterdrueckung, contextHash fuer SARIF/Baseline): ohne ihn
    // laesen sie je FUND neu, 191k+ LoadFromFile + UTF-8-Validierungen
    // (gemessen +20-60 s je Realworld-Scan). Seit E4 C (2026-11-14) haelt er
    // den Text aber nicht mehr fuer alle Fund-Dateien vor: die Leser arbeiten
    // DATEI FUER DATEI und geben eine Datei frei, sobald sie mit ihr fertig
    // sind (uSuppression.SwitchTextHost, TFindingFingerprint.
    // PrefillContextHashMemo). Bis dahin haeufte die Unterdrueckung den Text
    // aller Fund-Dateien an (Realworld-Korpus ~0,6 GB, die Win32-Spitze des
    // ganzen Laufs). Jede Datei wird je Leser EINMAL gelesen, nicht je Fund;
    // jeder weitere Leser (SARIF, Baseline Apply/Write) liest sie neu.
  end;

  // Suppression-Kommentare auswerten und Befunde filtern. PreMarkers =
  // Scan-Zeit-Marker-Collection (Audit #2a): damit meldet die Unused-
  // Emission auch stale Marker in Dateien ohne (suppresste) Findings.
  // Das ENTFERNEN von Findings laeuft unveraendert ueber die lazy
  // BuildMap-Lookups - byte-identisch zum bisherigen Filter-Verhalten.
  try
    TSuppression.ApplyToFindings(Results, PreMarkers, @PostEnKinds);
  except
    // Suppression-Fehler duerfen das Ergebnis nicht zerstoeren - ausser
    // erschoepftem Stapel/Speicher (E3): dann ist der Lauf ein Abbruch.
    if IsFatalScanException(ExceptObject) then raise;
  end;

  // Evidenz-Politik (K2 Stufe 1, 2026-08-26): Severity-Deckel nach
  // Konfidenz - Error nur fuer fcHigh ("Error = bewiesen"). BEWUSST VOR
  // den PathOverrides, damit die explizite Nutzer-Hochstufung je Pfad
  // (poaSeverityError) das letzte Wort gegen die Politik behaelt;
  // Begruendung und Nebenwirkungen im Kopf von uEvidenceTiering.
  if PostEvidTier then
  try
    TEvidenceTiering.ApplyToFindings(Results, PostMinSev);
  except
    // Politik-Fehler duerfen das Ergebnis nicht zerstoeren (ausser E3)
    if IsFatalScanException(ExceptObject) then raise;
  end;

  // Path-Overrides anwenden (analyser.ini [PathOverrides]). Wird nach
  // uSuppression aufgerufen, sodass `// noinspection` Vorrang hat.
  try
    TPathOverrides.ApplyToFindings(Results);
  except
    // Path-Override-Fehler duerfen das Ergebnis nicht zerstoeren (ausser E3)
    if IsFatalScanException(ExceptObject) then raise;
  end;

  // Konfidenz-Schwellwert anwenden (PostMinConf = per-Scan-Snapshot von
  // FindingMinConfidence, vor FreeAndNil(Ctx) gerettet - TD-1 2b).
  // Verwirft heuristische Befunde unter der Schwelle (Default fcMedium ->
  // nur fcLow raus). Zuletzt in der Pipeline: Suppression/Path-Overrides
  // sollen unabhaengig von der Confidence greifen koennen.
  try
    TConfidenceFilter.ApplyToFindings(Results, PostMinConf);
  except
    // Filter-Fehler duerfen das Ergebnis nicht zerstoeren (ausser E3)
    if IsFatalScanException(ExceptObject) then raise;
  end;

  finally
    // PreMarkers-Klammer (s. Kommentar am Prozedur-Anfang): Scan-Zeit-
    // Marker-Collection auf jedem Pfad freigeben. nil-sicher.
    FreeAndNil(PreMarkers);
  end;
end;

class function TStaticAnalyzer2.AnalyzeLeaks(const FileName: string;
  AIncludeUsesCheck: Boolean): TObjectList<TLeakFinding>;
begin
  Result := AnalyzeOne(FileName, '', AIncludeUsesCheck);
end;

class function TStaticAnalyzer2.AnalyzeOne(const FileName, AConfigRoot: string;
  AIncludeUsesCheck: Boolean): TObjectList<TLeakFinding>;

  procedure AddError(const Msg: string);
  begin
    Result.Add(NewFileErrorFinding(FileName, Msg));
  end;

var
  FileList : TStringList;
  Configs  : TStringList;
begin
  // Einzeldatei-Scans haengen nur an das Scan-Log an - die Kappung haelt
  // es klein (Review-Runde 2026-11-14, NEW-1; s. TStaticFiles.CapScanLog).
  // VOR dem Result: reicht sie Stapel/Speicher weiter, bleibt nichts liegen.
  TStaticFiles.CapScanLog;
  Result := TObjectList<TLeakFinding>.Create(True);
  if Trim(FileName) = '' then
  begin
    AddError('Kein Dateiname angegeben');
    Exit;
  end;

  FileList := TStringList.Create;
  Configs  := TStringList.Create;
  try
    // Eine Konfigurationsdatei (SCA201) faehrt NUR den Konfigurations-
    // Durchlauf - als Pascal geparst ergaebe sie Lese- und Stil-Funde
    // (IDE "aktuelle Datei" auf einem .ini-Fund).
    if TConfigFiles.IsConfigFile(FileName) then
      Configs.Add(FileName)
    else
      FileList.Add(FileName);
    try
      ParseLeaks(FileList, Result, nil, AIncludeUsesCheck,
        TParseSideLists.Make(nil, Configs, AConfigRoot));
    except
      // Abbruch geht durch wie in AnalyzeLeaksRecursive/FromList, statt
      // als 'Analyseabbruch'-Fund zu enden (Review Woche G02-05). Heute
      // unerreichbar: ohne Progress-Callback wirft ParseLeaks kein
      // EAbort (einzige Quelle sind SafeProgress und der nachgereichte
      // Progress des Parallelpfads). Der Zweig haelt den Vertrag gleich,
      // falls hier einmal ein Callback ankommt.
      on EAbort do
      begin
        FreeAndNil(Result);
        raise;
      end;
      // Erschoepfter Stapel geht durch - uIDEAnalyseRunner verlaesst sich
      // darauf (Review Bereich C, Major 10); die Schutzseite ist nach
      // einem Ueberlauf unwiederbringlich weg. Result geht wie beim
      // EAbort-Zweig frei: der residente Wirt (IDE) lebt weiter, die
      // Liste mit allen bis dahin gesammelten Funden bliebe sonst liegen
      // (Review Woche G02-05).
      // Seit 2026-11-14 (E3) ebenso erschoepfter Speicher: kein
      // 'Analyseabbruch'-Fund mit einem halben, ungefilterten Ergebnis
      // mehr, sondern ein Abbruch - IsFatalScanException.
      on E: Exception do
      begin
        if IsFatalScanException(E) then
        begin
          FreeAndNil(Result);
          raise;
        end;
        // Wirft schon das Anhaengen der Meldung (Speicher), gehoert die
        // Liste niemandem mehr - freigeben statt liegen lassen.
        try
          AddError('Analyseabbruch: ' + DescribeException(E));
        except
          FreeAndNil(Result);
          raise;
        end;
      end;
    end;
  finally
    Configs.Free;
    FileList.Free;
  end;
end;

class function TStaticAnalyzer2.AnalyzeLeaks(const FileName: string;
  const ProjectRoot: string;
  AIncludeUsesCheck: Boolean): TObjectList<TLeakFinding>;
// Single-File-Findings + projektweit aufgebauter Symbol-Reference-Index.
// Hinweis: seit dem Visibility-Detektor-Refactor (single-file only) ist
// der projektweite Index fuer Visibility-Detektoren nicht mehr noetig;
// die Overload bleibt fuer andere Detektoren erhalten (DFM-Repo-Index,
// Cross-Unit-Symbol-Lookup, falls spaeter benoetigt).
//
// Wenn ProjectRoot leer ist oder das Verzeichnis nicht existiert, faellt
// die Routine auf den einfachen Single-File-Pfad zurueck (kein Index).

  procedure AddError(const Msg: string);
  begin
    Result.Add(NewFileErrorFinding(FileName, Msg));
  end;

var
  AnalyzeList : TStringList;
  IndexList   : TStringList;
  ScanErr     : string;
begin
  // Kappung VOR dem anhaengenden Index-Walk (Review-Runde 2026-11-14,
  // NEW-1): ueber 1 MB wird das Log zu .prev.log - die Silent-Scans laufen
  // bei jedem Tab-Wechsel und Speichern, ohne Grenze wuchs es um einige MB
  // am Tag. VOR dem Result (s. AnalyzeOne); die Rueckfaelle unten auf
  // AnalyzeOne kappen dort ein zweites Mal - folgenlos.
  TStaticFiles.CapScanLog;
  Result := TObjectList<TLeakFinding>.Create(True);
  if Trim(FileName) = '' then
  begin
    AddError('Kein Dateiname angegeben');
    Exit;
  end;

  // Eine Konfigurationsdatei (SCA201) braucht keinen Index, aber die
  // Projektwurzel als Anker ihres Testpfad-Gates - wie die Units ueber die
  // Index-Liste.
  if TConfigFiles.IsConfigFile(FileName) then
  begin
    Result.Free;
    Result := AnalyzeOne(FileName, Trim(ProjectRoot), AIncludeUsesCheck);
    Exit;
  end;

  // ProjectRoot leer oder ungueltig -> Fallback auf den klassischen
  // Single-File-Pfad ohne Cross-Unit-Index.
  if (Trim(ProjectRoot) = '') or (not DirectoryExists(ProjectRoot)) then
  begin
    Result.Free;
    Result := AnalyzeLeaks(FileName, AIncludeUsesCheck);
    Exit;
  end;

  AnalyzeList := TStringList.Create;
  IndexList   := nil;
  try
    AnalyzeList.Add(FileName);
    try
      // slmAppendLog (m8): der Index-Walk eines Einzeldatei-Scans haengt an
      // das Scan-Log an (eine Summenzeile), statt das Log des letzten
      // Ordner-Scans wegzuschieben - Silent/Watch laufen bei jedem Speichern.
      IndexList := TStaticFiles.TryGetAllPasFiles(ProjectRoot, ScanErr,
        nil, nil, nil, slmAppendLog);
    except
      // Ohne Index laeuft der Single-File-Scan weiter - ausser bei
      // erschoepftem Stapel/Speicher (E3). Dann geht auch die Ergebnisliste
      // frei - das finally unten kennt sie nicht (Review-Runde 2026-11-14).
      if IsFatalScanException(ExceptObject) then
      begin
        FreeAndNil(Result);
        raise;
      end;
      IndexList := nil;
    end;
    // Bei nil oder leerer IndexList faellt ParseLeaks intern auf
    // AnalyzeList zurueck - also identisches Verhalten zu Single-File.
    try
      ParseLeaks(AnalyzeList, Result, nil, AIncludeUsesCheck,
        TParseSideLists.Make(IndexList));
    except
      // Abbruch geht durch - wie in AnalyzeOne (dort die Begruendung,
      // warum der Zweig heute unerreichbar ist; Review Woche G02-05).
      on EAbort do
      begin
        FreeAndNil(Result);
        raise;
      end;
      // Erschoepfter Stapel geht durch - uIDEAnalyseRunner verlaesst sich
      // darauf (Review Bereich C, Major 10); die Schutzseite ist nach
      // einem Ueberlauf unwiederbringlich weg. Result geht wie beim
      // EAbort-Zweig frei: der residente Wirt (IDE) lebt weiter, die
      // Liste mit allen bis dahin gesammelten Funden bliebe sonst liegen
      // (Review Woche G02-05).
      // Seit 2026-11-14 (E3) ebenso erschoepfter Speicher: kein
      // 'Analyseabbruch'-Fund mit einem halben, ungefilterten Ergebnis
      // mehr, sondern ein Abbruch - IsFatalScanException.
      on E: Exception do
      begin
        if IsFatalScanException(E) then
        begin
          FreeAndNil(Result);
          raise;
        end;
        // Wirft schon das Anhaengen der Meldung (Speicher), gehoert die
        // Liste niemandem mehr - freigeben statt liegen lassen.
        try
          AddError('Analyseabbruch: ' + DescribeException(E));
        except
          FreeAndNil(Result);
          raise;
        end;
      end;
    end;
  finally
    IndexList.Free;
    AnalyzeList.Free;
  end;
end;

class function TStaticAnalyzer2.AnalyzeLeaksRecursive(const Path: string;
  AProgress: TProc<Integer, Integer>;
  AIncludeUsesCheck: Boolean;
  AIgnore: TIgnoreList): TObjectList<TLeakFinding>;

  procedure AddError(const Msg: string);
  begin
    Result.Add(NewFileErrorFinding(Path, Msg));
  end;

var
  FileList : TStringList;
  Configs  : TStringList;
  ScanErr  : string;
begin
  Result := TObjectList<TLeakFinding>.Create(True);

  if Trim(Path) = '' then
  begin
    AddError('Kein Pfad angegeben');
    Exit;
  end;

  if not DirectoryExists(Path) then
  begin
    AddError('Verzeichnis nicht gefunden: ' + Path);
    Exit;
  end;

  // Dateien sammeln. Den Progress-Callback nutzen wir auch hier mit
  // Total = -1 als Marker fuer "Scanne Verzeichnis" - der UI-Layer kann
  // dann einen Status-Text setzen und Application.ProcessMessages /
  // Abort-Check durchfuehren. Bei nicht uebergebenem Callback passiert
  // nichts.
  // SCA201: Konfigurationsdateien aus DEMSELBEN Verzeichnislauf, in eine
  // eigene Liste (nie in FileList).
  Configs := TStringList.Create;
  try
    FileList := TStaticFiles.TryGetAllPasFiles(Path, ScanErr,
      procedure(FilesFound: Integer)
      begin
        if Assigned(AProgress) then
          AProgress(FilesFound, -1);
      end,
      AIgnore, Configs);
  except
    on EAbort do
    begin
      // Abbruch bereits waehrend des Verzeichnis-Scans
      Configs.Free;
      FreeAndNil(Result);
      raise;
    end;
    on E: Exception do
    begin
      // Nicht-EAbort-Fehler im Verzeichnis-Scan: frueher propagierte er
      // ungefangen aus der Funktion -> die bereits erzeugte Result-Liste
      // leakte (kein umschliessendes try/finally). Jetzt als Finding melden
      // und die (nicht-leere) Liste sauber zurueckgeben.
      // Ausnahme seit 2026-11-14 (E3): erschoepfter Stapel/Speicher bricht
      // ab - Listen frei, weiterreichen (IsFatalScanException).
      // (FileList ist hier unassigned - Wurf VOR dem Return -> KEIN FileList.Free;
      //  das folgende ParseLeaks-try/finally wird per Exit bewusst uebersprungen.)
      Configs.Free;
      if IsFatalScanException(E) then
      begin
        FreeAndNil(Result);
        raise;
      end;
      try
        AddError('Verzeichnis-Scan fehlgeschlagen: ' + E.Message);
      except
        FreeAndNil(Result);
        raise;
      end;
      Exit;
    end;
  end;
  try
    if ScanErr <> '' then
      AddError('Verzeichnis-Scan: ' + ScanErr);

    // Ein Ordner nur mit Konfigurationsdateien (config/, deploy/) faehrt
    // den Konfigurations-Durchlauf wie eine einzelne .ini - sofern SCA201
    // in Profil und Mindestschwere laeuft; sonst bleibt der Hinweis.
    if (FileList.Count = 0)
       and ((Configs.Count = 0) or not ConfigPassEnabled(nil)) then
    begin
      // Kein Fehler, aber Hinweis fuer den Benutzer
      AddError('Keine .pas-Dateien im Verzeichnis gefunden');
      Exit;
    end;

    try
      ParseLeaks(FileList, Result, AProgress, AIncludeUsesCheck,
        TParseSideLists.Make(nil, Configs, Path));
    except
      on EAbort do
      begin
        // Benutzerseitiger Abbruch (z.B. ueber Cancel-Button im Progress-Callback).
        // Result-Liste freigeben, damit kein Leak entsteht, und EAbort weiter
        // hochreichen - der Aufrufer erkennt den Abbruch daran.
        FreeAndNil(Result);
        raise;
      end;
      // Erschoepfter Stapel geht durch - uIDEAnalyseRunner verlaesst sich
      // darauf (Review Bereich C, Major 10); die Schutzseite ist nach
      // einem Ueberlauf unwiederbringlich weg. Result geht wie beim
      // EAbort-Zweig frei: der residente Wirt (IDE) lebt weiter, die
      // Liste mit allen bis dahin gesammelten Funden bliebe sonst liegen
      // (Review Woche G02-05).
      // Seit 2026-11-14 (E3) ebenso erschoepfter Speicher: kein
      // 'Analyseabbruch'-Fund mit einem halben, ungefilterten Ergebnis
      // mehr, sondern ein Abbruch - IsFatalScanException.
      on E: Exception do
      begin
        if IsFatalScanException(E) then
        begin
          FreeAndNil(Result);
          raise;
        end;
        // Wirft schon das Anhaengen der Meldung (Speicher), gehoert die
        // Liste niemandem mehr - freigeben statt liegen lassen.
        try
          AddError('Analyseabbruch: ' + DescribeException(E));
        except
          FreeAndNil(Result);
          raise;
        end;
      end;
    end;
  finally
    FileList.Free;
    Configs.Free;
  end;
end;

class function TStaticAnalyzer2.AnalyzeLeaksFromList(AFiles: TStringList;
  AProgress: TProc<Integer, Integer>;
  AIncludeUsesCheck: Boolean; const AIndexRoot: string): TObjectList<TLeakFinding>;
// Analysiert eine vorgefertigte Datei-Liste (z.B. aus uVcsChanges).
// Eingangsliste wird kopiert - der Aufrufer behaelt seine Ownership.

  procedure AddError(const Msg: string);
  begin
    Result.Add(NewFileErrorFinding('', Msg));
  end;

var
  Copy      : TStringList;
  Configs   : TStringList;
  IndexList : TStringList;
  IndexErr  : string;
begin
  Result := TObjectList<TLeakFinding>.Create(True);
  if (AFiles = nil) or (AFiles.Count = 0) then
  begin
    AddError('Keine Dateien zu analysieren');
    Exit;
  end;

  Copy := TStringList.Create;
  Configs := TStringList.Create;
  IndexList := nil;   // VOR dem try - das finally ruft IndexList.Free
  try
    // Alles vor ParseLeaks in eigener Klammer (Review-Runde 2026-11-14):
    // TryGetAllPasFiles reicht erschoepften Stapel/Speicher jetzt durch (E3),
    // und das finally unten kennt die Ergebnisliste nicht - ohne diese
    // Klammer blieb sie liegen.
    try
      SplitConfigFiles(AFiles, Copy, Configs);
      // Optionales Index-Superset (Scan-Scope-Konzept 2026-07-20): Fehler bei
      // der Index-Sammlung sind NICHT fatal - dann faellt ParseLeaks intern
      // auf die Analyse-Liste zurueck (ASide.IndexFiles=nil).
      // Nur wenn es Units zu analysieren gibt: eine Liste nur aus .ini
      // braucht keinen Projektindex (Review Bereich C, Minor) - der
      // Konfigurations-Durchlauf verankert sich ueber AIndexRoot selbst.
      if (Copy.Count > 0) and (AIndexRoot <> '') and DirectoryExists(AIndexRoot) then
      begin
        IndexList := TStaticFiles.TryGetAllPasFiles(AIndexRoot, IndexErr);
        if IndexErr <> '' then
          DebugTrace('SCA IndexRoot: ' + IndexErr);
        if IndexList <> nil then
        begin
          // Union: Analyse-Dateien AUSSERHALB des IndexRoot gehoeren trotzdem
          // in den Index (z.B. '..'-Includes ausserhalb des Common-Root).
          IndexList.CaseSensitive := False;
          IndexList.Sorted := True;
          IndexList.Duplicates := dupIgnore;
          IndexList.AddStrings(Copy);
          if IndexList.Count = 0 then
            FreeAndNil(IndexList);
        end;
      end;
    except
      FreeAndNil(Result);
      raise;
    end;
    try
      ParseLeaks(Copy, Result, AProgress, AIncludeUsesCheck,
        TParseSideLists.Make(IndexList, Configs, AIndexRoot));
    except
      on EAbort do
      begin
        FreeAndNil(Result);
        raise;
      end;
      // Erschoepfter Stapel geht durch - uIDEAnalyseRunner verlaesst sich
      // darauf (Review Bereich C, Major 10); die Schutzseite ist nach
      // einem Ueberlauf unwiederbringlich weg. Result geht wie beim
      // EAbort-Zweig frei: der residente Wirt (IDE) lebt weiter, die
      // Liste mit allen bis dahin gesammelten Funden bliebe sonst liegen
      // (Review Woche G02-05).
      // Seit 2026-11-14 (E3) ebenso erschoepfter Speicher: kein
      // 'Analyseabbruch'-Fund mit einem halben, ungefilterten Ergebnis
      // mehr, sondern ein Abbruch - IsFatalScanException.
      on E: Exception do
      begin
        if IsFatalScanException(E) then
        begin
          FreeAndNil(Result);
          raise;
        end;
        // Wirft schon das Anhaengen der Meldung (Speicher), gehoert die
        // Liste niemandem mehr - freigeben statt liegen lassen.
        try
          AddError('Analyseabbruch: ' + DescribeException(E));
        except
          FreeAndNil(Result);
          raise;
        end;
      end;
    end;
  finally
    IndexList.Free;
    Configs.Free;
    Copy.Free;
  end;
end;

class function TStaticAnalyzer2.Analyze(const FileName: string): TStringList;
var
  FileList: TStringList;
begin
  Result   := TStringList.Create;
  FileList := TStringList.Create;
  try
    FileList.Add(FileName);
    ParseFiles(FileList, Result);
  finally
    FileList.Free;
  end;
end;

class function TStaticAnalyzer2.AnalyzeRecursive(const Path: string): TStringList;
var
  FileList: TStringList;
begin
  Result   := TStringList.Create;
  FileList := TStaticFiles.GetAllPasFilesRecursive(Path);
  try
    ParseFiles(FileList, Result);
  finally
    FileList.Free;
  end;
end;

initialization
  // Detector-Liste deterministisch beim Unit-Load bauen statt lazy beim
  // ersten Scan (Race-frei; Kosten einmalig ~150 Closure-Allokationen).
  // BuildAllDetectors liest keinen Config-State - Filter werden pro Scan
  // via IsDetectorEnabled ausgewertet - daher Init-Reihenfolge-unabhaengig.
  BuildAllDetectors;

end.
