unit uTestEngineApi;

// Tests fuer die Engine-Facade uEngineApi (TScanRequest/TScanResult/
// TAnalysisSession). End-to-End ueber echte Temp-Dateien.
//
// WICHTIG: Diese Tests fahren BEWUSST nur den Single-File-Pfad (ssSingleFile
// -> TStaticAnalyzer2.AnalyzeLeaks). Den REKURSIVEN Pfad (AnalyzeLeaksRecursive
// + DFM-Repo-/Symbol-Index-Build) NICHT, weil er im RESIDENTEN TestInsight-
// Prozess die IDE destabilisiert (2026-06-26 reproduziert: Tests gruen, danach
// Debugger-Exception + IDE-Hang). Das deckt sich mit Konzept_EngineApiSchnittstelle.md
// (G3: Engine nicht abgesichert fuer residente/eingebettete Mehrfach-Laeufe).
// Der Single-File-Pfad ist suite-erprobt (uTestComboChecks ruft AnalyzeLeaks
// auf Temp-Dateien). Die Facade leitet ssRecursive nur 1:1 an die Engine weiter;
// Produktiv (CLI/IDE) ist der rekursive Pfad bereits massiv abgedeckt.
//
// SCAN-LOG (2026-11-15): jeder Engine-Lauf schreibt (ParseLeaks), kappt
// (CapScanLog) oder rotiert (Index-Walk) das Scan-Log
// %APPDATA%\StaticCodeAnalyser\StaticCodeAnalyser_scan.log. Setup lenkt
// APPDATA des Prozesses je Test in ein eigenes Temp-Verzeichnis um,
// TearDown stellt sie wieder her - wie uTestStaticFiles. Bis dahin standen
// nach jedem TestProject-Lauf die sca_engineapi_*- und sca_hook_*-Laeufe
// dieser Fixture (samt den ABBRUCH-Zeilen der Fehlerinjektion) im Scan-Log
// des Entwicklers.

interface

uses
  DUnitX.TestFramework,
  Winapi.Windows,   // SetEnvironmentVariable (APPDATA-Umleitung) - VOR
                    // System.SysUtils (implementation-uses), damit dessen
                    // gleichnamige Routinen (GetEnvironmentVariable u. a.)
                    // gewinnen
  uEngineApi, uIgnoreList;

type
  [TestFixture]
  TTestEngineApi = class
  private
    FDir: string;
    // APPDATA-Umleitung (s. Unit-Kopf): Ziel, alter Wert, und ob Setup sie
    // gesetzt hat - nur dann stellt TearDown zurueck.
    FAppDataDir : string;
    FAppDataAlt : string;
    FAppDataSet : Boolean;
    function RunSingle(const ASrc, AProfile: string): TScanResult;
    // IgnoreList-Facade-Tests (ssProject): 2 Bug-Units + minimale .dproj.
    function BuildIgnoreFixture: string;
    function RunProject(const ADproj: string; AIgnore: TIgnoreList): TScanResult;
    procedure ResetEngineGlobals;
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;

    [Test] procedure Init_HasSaneDefaults;
    // Ein-Zweig-Default (Produktentscheid 05.09.2026): Init traegt die
    // vier Windows-Defines; ein {$IFDEF LINUX}-Leak ist damit
    // unsichtbar, mit IfdefDefines=nil (Doppelzweig-Opt-out) sichtbar.
    // Beide Richtungen VOR dem Bau an der rw67-Exe verprobt
    // (c13_probe: Doppelzweig SCA001=1, Einzweig SCA001=0).
    [Test] procedure IfdefDefault_SingleBranchHidesInactiveLeak;
    [Test] procedure IfdefOptOut_DoubleBranchSeesInactiveLeak;
    // Review-Blocker Charge 13: Form/IDE laufen mit SkipConfig=True -
    // die IFDEF-Sicht muss TROTZDEM aus dem Request kommen
    // (ApplyIfdefView vor der SkipConfig-Weiche), sonst blieben genau
    // diese Konsumenten in der Doppelzweig-Sicht.
    [Test] procedure IfdefView_AppliesDespiteSkipConfig;
    // Include-Define-Tracking: {$I probe.inc} mit {$DEFINE FROMINC}
    // macht den {$IFDEF FROMINC}-Zweig sichtbar. Seit 06.09.2026 ist
    // das DEFAULT (Nico-GO nach Messlauf rw70b: Errors 1.006->950);
    // der Default-Test ist ohne den Init-Flip ROT. Opt-out
    // (IncludeDefines=False, CLI --no-include-defines) stellt die
    // Include-blinde Sicht her - an der rw69/rw70-Exe verprobt
    // (c14_probe: 0 Funde).
    [Test] procedure IncludeDefines_OptIn_SeesIncDefinedBranch;
    [Test] procedure IncludeDefines_Default_SeesIncDefinedBranch;
    [Test] procedure IncludeDefines_OptOut_IgnoresInclude;
    // TFixtureFilter (2026-08-29): die Regel lag bis dahin im
    // CLI-Laeufer, jetzt in der Engine - hier ihr Vertrag.
    [Test] procedure FixtureFilter_AutoHidesOnlyKnownProfiles;
    [Test] procedure FixtureFilter_DropsFixturesKeepsProduction;
    [Test] procedure FixtureFilter_ReadErrorSurvivesFilter;
    [Test] procedure FixtureFilter_BaseDirAnchorsThePattern;
    // IsKnownProfile (2026-11-04): SCA.CLI.Demo lief mit einem
    // vertippten Profil still mit allen Detektoren weiter.
    [Test] procedure IsKnownProfile_UnknownNameIsFalse;
    // KnownProfileNames (2026-11-04): Liste fuer die Fehlermeldung von
    // CLI und SCA.CLI.Demo, wenn ein unbekanntes Profil abbricht.
    [Test] procedure KnownProfileNames_SortedAndAllKnown;
    // Upstream-Befund 6 (GITLAK, 28.08.)
    [Test] procedure IgnoreList_BrokenMaskDoesNotKillTheScan;
    // Gate-Trefferzaehlung (Review "viele Bedingungen im Core", 29.08.)
    [Test] procedure GateStats_OffByDefault_CostsNothing;
    [Test] procedure GateStats_CountsAndPassesThrough;
    [Test] procedure FindingAliases_MessageLineRuleId;
    [Test] procedure AnalyzeContext_DestroyFreesOwnedOnly;
    [Test] procedure AnalyzeSource_FindsBugInMemory;
    [Test] procedure AnalyzeSource_StampsVirtualName;
    [Test] procedure SingleFile_FindsSqlInjection;
    [Test] procedure NamedProfile_NarrowsOrEqualToAll;
    [Test] procedure WriteSarif_ProducesNonEmptyFile;
    [Test] procedure ReleaseFindings_TransfersOwnership;
    [Test] procedure Baseline_FiltersKnownFindings;
    [Test] procedure ResetEngineConfigDefaults_ClearsBaselineFingerprintMode;
    [Test] procedure SkipConfig_RespectsPresetConfig;
    [Test] procedure IgnoreList_NilDefault_ScansAllProjectFiles;
    [Test] procedure IgnoreList_SkipsMatchingFile;
    // Konzept_ProjektFormEintraege 4.5: das IDE-Plugin laesst die
    // Projektdatei-Familie SCA209-212/214-217 bei ungespeichertem Projekt
    // aus (TScanRequest.SkipProjectFileRules). Positivkontrolle und
    // Schalter am selben Fixture (tests/fixtures/projectrefs/A1_frame).
    [Test] procedure ProjectFileRules_RunByDefault;
    [Test] procedure SkipProjectFileRules_SilencesTheFamily;
    // Nico 2026-12-11: der Schalter gilt auch fuer SCA194/195 - eine neue,
    // ungespeicherte Unit stuende sonst als 'nicht im Projekt' da.
    [Test] procedure SkipProjectFileRules_AlsoSilencesSca194And195;
    // G2-5-Hook (2026-08-25): der Vertrag "ReleaseTransientCaches leert
    // den prozessweiten Text-Cache" - gemessen ueber TransientCacheCount.
    // Faellt der Hook einem Refactoring zum Opfer, waechst das
    // 32-Bit-Plugin wieder auf das 1,3-GB-Plateau der Messreihe.
    [Test] procedure ReleaseTransientCaches_EmptiesTextCache;
    // P5.7: FPC-Define-Satz unter dlFpc (A6/C7)
    [Test] procedure FpcDialektErgaenztFpcDefine_LeakImFpcZweigSichtbar;
    [Test] procedure DelphiDialektErgaenztKeinFpcDefine;
    // E3 (2026-11-14): erschoepfter Speicher bricht den Scan ab, statt je
    // Detektor/Index/Datei als Fund gebucht zu werden. Fehlerinjektion ueber
    // uCrashDiag.GScanFaultHook (Single-File-Pfad, s. Unit-Kopf).
    [Test] procedure FatalScanException_StackAndMemoryOnly;
    [Test] procedure FaultOom_InDetector_AbortsScan;
    [Test] procedure FaultOom_InPreIndex_AbortsScan;
    [Test] procedure FaultOom_AtAstCacheAdd_AbortsScan;
    [Test] procedure AstCacheAddFailure_DoesNotLeakTree;
    // Review-Runde 2026-11-14 (M1): auch der Parallel-Pfad (--parallel,
    // TTask-Worker) bricht mit der echten Klasse ab. Listen-Pfad (ssFileList)
    // wie RunProject - der rekursive Pfad bleibt tabu (Unit-Kopf).
    [Test] procedure FaultOom_InParallelWorker_AbortsScan;
    // E4c (2026-11-14): eine gescheiterte Thread-Erzeugung ist fatal UND
    // zaehlt als Speicher - andere EThread bleiben gewoehnlich.
    [Test] procedure ThreadCreationFailure_IsFatalAndMemory;
    // ... und bricht den Parallel-Scan ab - auch in der echten RTL-Lage
    // (Review M1): der Task ist schon EINGEREIHT, wenn die Thread-Erzeugung
    // scheitert, und laeuft spaeter trotzdem an. Nach dem Ruecksprung darf
    // kein Worker mehr durchs E4c-Tor kommen (sonst griffe er auf
    // freigegebene Slots/Kontext/Cache zu).
    [Test] procedure FaultThreadCreation_AfterQueue_NoWorkerAfterAbort;
    // E4 (Review m7): Gegenstueck zu AstCacheAddFailure_DoesNotLeakTree
    // fuer den Parallel-Weg AcquireWithParser.
    [Test] procedure AcquireWithParserAddFailure_DoesNotLeakTree;
    // S2 (2026-12-16, Nico-Entscheid E2): Ausnahmen, die auf beschaedigten
    // Speicher deuten, sind fatal - eine AV auf hoher Zieladresse,
    // EInvalidPointer, EPrivilege. nil-Dereferenzen (Ziel < 64 KB) und eine
    // AV ohne ExceptionRecord bleiben gewoehnliche Detektorfehler.
    [Test] procedure MemoryCorruption_AvHighTargetIsFatal;
    [Test] procedure MemoryCorruption_AvNullRegionIsNotFatal;
    [Test] procedure MemoryCorruption_InvalidPointerAndPrivilegeAreFatal;
    [Test] procedure FaultAvHighTarget_InDetector_AbortsScan;
    [Test] procedure FaultAvNullTarget_InDetector_StaysReadError;
  end;

  // S1 (2026-12-16): die reine Entscheidungslogik des FailFast-Handlers
  // (uCrashDiag). Der Handler selbst wird NICHT ausgeloest - er beendete
  // den Testprozess.
  [TestFixture]
  TTestCrashFailFast = class
  public
    [Test] procedure CountsCode_OnlySystemErrorsWithoutStackOverflow;
    [Test] procedure AvalancheStep_FiresAfterLimitWithinWindow;
    [Test] procedure AvalancheStep_NewWindowResetsCount;
    [Test] procedure HeapManagerFault_InsideMemoryManagerOnly;
    [Test] procedure DisabledBy_SwitchValues;
    [Test] procedure BuildLine_HeapAndAvalanche;
  end;

implementation

// noinspection-file StrictUtf8FileRead
// Testdaten werden absichtlich streng als UTF-8 gelesen (SCA220 akzeptiert).

uses
  System.SysUtils, System.Classes,   // TStringList - AcquireLines-Probe (G2-5-Test)
  System.RTLConsts,   // SThreadCreateError - die echte Meldung von TThread.Create (E4c)
  System.SyncObjs,    // TInterlocked - Zaehler des E4c-Tor-Tests (Pool-Threads)
  System.Diagnostics, // TStopwatch - Frist im E4c-Tor-Test
  System.IOUtils, System.Generics.Collections,
  uParser2,           // TParser2 - AcquireWithParser-Lecktest
  uSCAConsts, uMethodd12,
  uAnalyzeContext, uAstFileCache, uFileTextCache, uSymbolReferenceIndex,
  uGateStats,   // Gate/GateHit/GateStatsReport
  uCrashDiag,   // IsFatalScanException, GScanFaultHook (E3-Tests)
  uStaticAnalyzer2,   // gParallelDeclineReason - lief der Parallel-Pfad wirklich?
  uTestProjectDesignerFacts;   // ProjectRefsFixtureRoot - SkipProjectFileRules-Tests

const
  // Garantiert MEHRERE Befunde, darunter einen, der auch unter der
  // Evidenz-Politik (K2 Stufe 1, uEvidenceTiering) lsError BLEIBT:
  //   * fkSQLInjection  - fcMedium seit jeher -> unter der Politik nur
  //     noch Warning (der alte Kommentar "fcHigh" war stale),
  //   * fkFormatMismatch - fcHigh + Katalog-Error ("%s %d" vs. 1 Arg,
  //     Muster aus uTestFormatMismatch) -> traegt die ErrorCount>=1-
  //     Zusicherungen dieser Fixture politik-fest.
  BUG_SRC =
    'unit SampleBug;'#13#10 +
    'interface'#13#10 +
    'implementation'#13#10 +
    'procedure Run(const UserId: string);'#13#10 +
    'begin'#13#10 +
    '  Query.SQL.Text := ''SELECT * FROM users WHERE id='' + UserId;'#13#10 +
    '  ShowMessage(Format(''%s ist %d Jahre alt'', [UserId]));'#13#10 +
    'end;'#13#10 +
    'end.';

// ---- E3-Fehlerinjektion ---------------------------------------------------

var
  // Stelle (SCAN_FAULT_*), an der RaiseOomAtFaultPoint wirft; '' = nie.
  GFaultAt : string = '';

procedure RaiseOomAtFaultPoint(const AWhere: string);
// Der Test-Haken: wirft an GFaultAt die ECHTE Ausnahme der RTL.
// OutOfMemoryError wirft das vorgefertigte EOutOfMemory-Objekt - ein eigenes
// Exemplar (EOutOfMemory.Create) gaebe EHeapException nie frei.
begin
  if AWhere = GFaultAt then
    OutOfMemoryError;
end;

// ---- S2: synthetische Zugriffsverletzungen ---------------------------------

const
  AV_TARGET_HIGH = NativeUInt($7FFE1234);   // Zeiger in den Adressraum
  STATUS_AV      = Cardinal($C0000005);

function NewAvWithTarget(var ARec: System.TExceptionRecord; ATarget: NativeUInt;
  AParams: Cardinal): EAccessViolation;
// Eine EAccessViolation, wie die RTL sie aus einer Hardware-Ausnahme baut:
// mit ExceptionRecord, ExceptionInformation[1] = Zieladresse. ARec muss die
// Ausnahme ueberleben (der Satz wird nur verwiesen, nie freigegeben).
begin
  FillChar(ARec, SizeOf(ARec), 0);
  ARec.ExceptionCode := STATUS_AV;
  ARec.NumberParameters := AParams;
  ARec.ExceptionInformation[0] := 0;   // Lesezugriff
  ARec.ExceptionInformation[1] := ATarget;
  Result := EAccessViolation.Create('Test-AV');
  {$WARN SYMBOL_PLATFORM OFF}
  Result.ExceptionRecord := @ARec;
  {$WARN SYMBOL_PLATFORM ON}
end;

var
  // Satz und Ziel der Hook-AV - global, weil die Ausnahme den Hook verlaesst.
  GAvHookRecord : System.TExceptionRecord;
  GAvHookTarget : NativeUInt = 0;

procedure RaiseAvAtFaultPoint(const AWhere: string);
begin
  if AWhere = GFaultAt then
    raise NewAvWithTarget(GAvHookRecord, GAvHookTarget, 2);
end;

var
  // E4c-Tor-Test (Review M1). Die Haken laufen auch auf Pool-Threads -
  // die Zaehler daher nur per Interlocked.
  GQueuedCalls  : Integer = 0;
  GWorkerEnter  : Integer = 0;
  GWorkerReject : Integer = 0;

procedure ThreadErrorAfterSecondQueue(const AWhere: string);
// Stellt die RTL-Lage nach (System.Threading, D13): der zweite Task ist
// schon EINGEREIHT (TThreadPool.QueueWorkItem), dann scheitert die Thread-
// Erzeugung (GrowWorkerPool) - mit der Meldung, die TThread.Create baut.
// Zaehlt dazu, wie viele Worker durch das E4c-Tor kommen und wie viele es
// geschlossen finden.
begin
  if AWhere = SCAN_FAULT_WORKER_ENTER then
    TInterlocked.Increment(GWorkerEnter)
  else if AWhere = SCAN_FAULT_WORKER_REJECT then
    TInterlocked.Increment(GWorkerReject)
  else if (AWhere = SCAN_FAULT_TASK_QUEUED)
          and (TInterlocked.Increment(GQueuedCalls) = 2) then
    raise EThread.CreateResFmt(@SThreadCreateError,
      ['Zur Verarbeitung dieses Befehls sind nicht genuegend Speicherressourcen verfuegbar']);
end;

// Belegte Bytes des Speichermanagers (klein + mittel + gross).
function AllocatedBytes: Int64;
var
  St : TMemoryManagerState;
  i  : Integer;
begin
  {$WARN SYMBOL_PLATFORM OFF}
  GetMemoryManagerState(St);
  {$WARN SYMBOL_PLATFORM ON}
  Result := Int64(St.TotalAllocatedMediumBlockSize)
    + Int64(St.TotalAllocatedLargeBlockSize);
  for i := Low(St.SmallBlockTypeStates) to High(St.SmallBlockTypeStates) do
    Result := Result + Int64(St.SmallBlockTypeStates[i].AllocatedBlockCount)
      * Int64(St.SmallBlockTypeStates[i].UseableBlockSize);
end;

// Eine Unit mit AProcs kleinen Routinen - gross genug, dass ein Baum sich in
// AllocatedBytes deutlich vom Rauschen abhebt.
function BigUnitSource(AProcs: Integer): string;
var
  SB : TStringBuilder;
  i  : Integer;
begin
  SB := TStringBuilder.Create;
  try
    SB.Append('unit BigUnit;'#13#10'interface'#13#10'implementation'#13#10);
    for i := 1 to AProcs do
      SB.Append(Format(
        'procedure P%d(A: Integer);'#13#10 +
        'var'#13#10 +
        '  B: Integer;'#13#10 +
        'begin'#13#10 +
        '  B := A + %d;'#13#10 +
        '  if B > 10 then'#13#10 +
        '    B := B * 2'#13#10 +
        '  else'#13#10 +
        '    B := B - 1;'#13#10 +
        'end;'#13#10, [i, i]));
    SB.Append('end.');
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

{ Helpers }

procedure TTestEngineApi.ResetEngineGlobals;
begin
  // Globale Engine-Konfiguration auf Engine-Default zuruecksetzen, damit diese
  // Fixture keine anderen kontaminiert (Phase-0-Facade teilt den Prozess-State).
  //
  // Bewusst der ZENTRALE Riegel statt einer handgepflegten Auswahl: die
  // Vorgaengerfassung listete drei Globals auf und verpasste dadurch die
  // beiden Baseline-Globals, die spaeter dazukamen. Ueber
  // ResetEngineConfigDefaults erbt die Fixture jedes kuenftige Global
  // automatisch.
  uSCAConsts.ResetEngineConfigDefaults;
end;

function TTestEngineApi.RunSingle(const ASrc, AProfile: string): TScanResult;
// Schreibt ASrc in eine Temp-Datei und scannt sie ueber die Facade
// (ssSingleFile). Caller gibt das Ergebnis frei.
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Fn  : string;
begin
  Fn := TPath.Combine(FDir, 'SampleBug.pas');
  TFile.WriteAllText(Fn, ASrc, TEncoding.UTF8);
  Req := TScanRequest.Init;
  Req.Scope   := ssSingleFile;
  Req.Path    := Fn;
  Req.Profile := AProfile;
  Ses := TAnalysisSession.Create;
  try
    Result := Ses.Run(Req);
  finally
    Ses.Free;
  end;
end;

function TTestEngineApi.BuildIgnoreFixture: string;
// Schreibt zwei Bug-Units (je ein garantierter lsError-Befund, Muster BUG_SRC)
// plus eine minimale .dproj, die BEIDE als DCCReference listet. Liefert den
// .dproj-Pfad. Namen bewusst OHNE Test-Schema (uTest*/_Test), damit der
// eingebaute SkipTests-Filter der TIgnoreList hier nie mitspielt.
const
  DPROJ_XML =
    '<?xml version="1.0" encoding="utf-8"?>'#13#10 +
    '<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">'#13#10 +
    '  <ItemGroup>'#13#10 +
    '    <DCCReference Include="KeptBug.pas"/>'#13#10 +
    '    <DCCReference Include="SkippedBug.pas"/>'#13#10 +
    '  </ItemGroup>'#13#10 +
    '</Project>'#13#10;

  function BugUnit(const AName: string): string;
  begin
    Result :=
      'unit ' + AName + ';'#13#10 +
      'interface'#13#10 +
      'implementation'#13#10 +
      'procedure Run(const UserId: string);'#13#10 +
      'begin'#13#10 +
      '  Query.SQL.Text := ''SELECT * FROM users WHERE id='' + UserId;'#13#10 +
      'end;'#13#10 +
      'end.';
  end;

begin
  TFile.WriteAllText(TPath.Combine(FDir, 'KeptBug.pas'),
    BugUnit('KeptBug'), TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FDir, 'SkippedBug.pas'),
    BugUnit('SkippedBug'), TEncoding.UTF8);
  Result := TPath.Combine(FDir, 'Fixture.dproj');
  TFile.WriteAllText(Result, DPROJ_XML, TEncoding.UTF8);
end;

function TTestEngineApi.RunProject(const ADproj: string;
  AIgnore: TIgnoreList): TScanResult;
// Facade-Scan ueber die Projektliste (ssProject). BEWUSST nicht ssRecursive:
// der rekursive Pfad ist im residenten Test-Prozess tabu (s. Unit-Header).
// Der Listen-Pfad wendet dieselbe Req.IgnoreList an (uEngineApi, ignore.txt-
// Parity zum Verzeichnis-Walk) und ist als IDE-Bulk-Produktionspfad erprobt;
// FromDproj laeuft bereits 12x pro Suite (COM-Guard-Kommentar uProjectFiles).
// Die Facade uebernimmt KEINE Ownership an AIgnore - Caller gibt frei.
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
begin
  Req := TScanRequest.Init;
  Req.Scope      := ssProject;
  Req.Path       := ADproj;
  Req.IgnoreList := AIgnore;   // nil = Init-Default = bisheriges Verhalten
  Ses := TAnalysisSession.Create;
  try
    Result := Ses.Run(Req);
  finally
    Ses.Free;
  end;
end;

const
  // Die Variable, aus der ScaConfigDir die Ablage des Scan-Logs bildet.
  APPDATA_VAR = 'APPDATA';

procedure TTestEngineApi.Setup;
begin
  ResetEngineGlobals;
  // Eigenes Verzeichnis JE LAUF (GUID), wie in den uebrigen acht Fixtures.
  // Der frueher feste Name 'sca_engineapi_test' war prozess-GETEILT: ein
  // zweiter oder haengengebliebener TestProject-Lauf (TestInsight ist
  // resident, s. Unit-Kopf) loeschte ihn in seinem TearDown mitten in
  // einen laufenden Test hinein. Folge waren zwei Phantom-Fehlschlaege
  // (2026-08-08): WriteSarif fand das Verzeichnis nicht mehr, und
  // Baseline_FiltersKnownFindings sah 4 statt 0 Funde, weil
  // TBaseline.Apply bei fehlender Datei still 0 liefert (uBaseline:234).
  FDir := TPath.Combine(TPath.GetTempPath,
    'sca_engineapi_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(FDir);
  // Scan-Log umlenken (s. Unit-Kopf) - NEBEN FDir, nicht darin: die
  // ssProject-Tests sammeln unterhalb ihrer Wurzel (Index-Walk, SCA194).
  FAppDataDir := FDir + '_appdata';
  TDirectory.CreateDirectory(FAppDataDir);
  FAppDataAlt := GetEnvironmentVariable(APPDATA_VAR);
  FAppDataSet := SetEnvironmentVariable(APPDATA_VAR, PChar(FAppDataDir));
end;

procedure TTestEngineApi.TearDown;
begin
  ResetEngineGlobals;
  if FAppDataSet then
  begin
    if FAppDataAlt <> '' then
      SetEnvironmentVariable(APPDATA_VAR, PChar(FAppDataAlt))
    else
      SetEnvironmentVariable(APPDATA_VAR, nil);
    FAppDataSet := False;
  end;
  if (FDir <> '') and TDirectory.Exists(FDir) then
    try TDirectory.Delete(FDir, True); except end;
  // Aufraeumen ist Komfort - ein gesperrtes Log darf den Test nicht rot
  // machen.
  if (FAppDataDir <> '') and TDirectory.Exists(FAppDataDir) then
    try TDirectory.Delete(FAppDataDir, True); except end;
end;

{ Tests }

procedure TTestEngineApi.Init_HasSaneDefaults;
var R: TScanRequest;
begin
  R := TScanRequest.Init;
  Assert.AreEqual<Integer>(Ord(ssRecursive), Ord(R.Scope), 'Default-Scope = ssRecursive');
  Assert.AreEqual<string>('', R.Profile, 'Default-Profil = '''' (alle Detektoren)');
  Assert.AreEqual<Integer>(Ord(lsHint), Ord(R.MinSeverity));
  Assert.AreEqual<Integer>(Ord(fcMedium), Ord(R.MinConfidence));
  Assert.IsFalse(R.UsesCheck);
  // Nur das IDE-Plugin setzt den Schalter (ungespeichertes Projekt) -
  // EXE und CLI pruefen die Projektdateien immer.
  Assert.IsFalse(R.SkipProjectFileRules,
    'Projektdatei-Pruefungen laufen per Vorgabe');
  // Ein-Zweig-Default (05.09.2026): Init traegt die Windows-Compiler-
  // Sicht. Vor dem Entscheid war das Feld nil - dieser Assert ist ohne
  // den Engine-Commit ROT.
  Assert.AreEqual<Integer>(4, Length(R.IfdefDefines),
    'Init traegt die vier Default-Defines');
  Assert.AreEqual<string>('MSWINDOWS', R.IfdefDefines[0]);
  // Lazarus A2: der Dialekt-Default MUSS dlDelphi sein - jeder andere
  // Wert bewegte SOFORT den Referenzlauf (752.457), weil dlFpc beim
  // Verzeichnis-Walk zusaetzlich *.pp einsammelt. Der Delphi-Korpus
  // enthaelt 9 .pp-Dateien.
  Assert.AreEqual<Integer>(Ord(dlDelphi), Ord(R.Dialect),
    'Dialekt-Default = dlDelphi, sonst bewegt sich der Referenzlauf');
end;

const
  // {$IFDEF LINUX}-Leak: in der Ein-Zweig-Sicht (LINUX nicht im
  // Default-Satz) ist der Zweig geskippt - kein Fund; die Doppelzweig-
  // Sicht parst ihn und meldet das Leak. EXAKT die an der rw67-Exe
  // verprobte c13_probe-Fixture (Doppelzweig 1 / Einzweig 0).
  IFDEF_LEAK_SRC =
    'unit ifdefprobe;'#13#10 +
    'interface'#13#10 +
    'implementation'#13#10 +
    'procedure TFoo.Bar;'#13#10 +
    'var'#13#10 +
    '  list: TStringList;'#13#10 +
    'begin'#13#10 +
    '{$IFDEF LINUX}'#13#10 +
    '  list := TStringList.Create;'#13#10 +
    '  list.Add(''leak only visible when LINUX branch is parsed'');'#13#10 +
    '{$ENDIF}'#13#10 +
    'end;'#13#10 +
    'end.';

function ZaehleMemoryLeaks(Res: TScanResult): Integer;
var F: TLeakFinding;
begin
  Result := 0;
  for F in Res.Findings do
    if F.Kind = fkMemoryLeak then Inc(Result);
end;

procedure TTestEngineApi.IfdefDefault_SingleBranchHidesInactiveLeak;
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
  Fn  : string;
begin
  Fn := TPath.Combine(FDir, 'ifdefprobe.pas');
  TFile.WriteAllText(Fn, IFDEF_LEAK_SRC, TEncoding.UTF8);
  Req := TScanRequest.Init;          // traegt den Ein-Zweig-Default
  Req.Scope := ssSingleFile;
  Req.Path  := Fn;
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try
      Assert.AreEqual<Integer>(0, ZaehleMemoryLeaks(Res),
        'LINUX-Zweig ist in der Ein-Zweig-Default-Sicht geskippt');
    finally Res.Free; end;
  finally Ses.Free; end;
end;

procedure TTestEngineApi.IfdefOptOut_DoubleBranchSeesInactiveLeak;
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
  Fn  : string;
begin
  Fn := TPath.Combine(FDir, 'ifdefprobe.pas');
  TFile.WriteAllText(Fn, IFDEF_LEAK_SRC, TEncoding.UTF8);
  Req := TScanRequest.Init;
  Req.IfdefDefines := nil;           // Doppelzweig-Opt-out
  Req.Scope := ssSingleFile;
  Req.Path  := Fn;
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try
      Assert.AreEqual<Integer>(1, ZaehleMemoryLeaks(Res),
        'Doppelzweig-Sicht parst den LINUX-Zweig und sieht das Leak');
    finally Res.Free; end;
  finally Ses.Free; end;
end;

const
  // Fixture des Include-Define-Trackings: die Haupt-Datei inkludiert
  // probe.inc (definiert FROMINC); das Leak liegt im {$IFDEF FROMINC}-
  // Zweig. Ein-Zweig-Default vorausgesetzt (Init): ohne Include-Lesen
  // ist FROMINC unbekannt -> Zweig geskippt -> 0 Funde (an der
  // rw69-Exe verprobt); mit Feature -> 1 fkMemoryLeak.
  INC_MAIN_SRC =
    'unit incprobe;'#13#10 +
    'interface'#13#10 +
    'implementation'#13#10 +
    '{$I probe.inc}'#13#10 +
    'procedure TFoo.Bar;'#13#10 +
    'var'#13#10 +
    '  list: TStringList;'#13#10 +
    'begin'#13#10 +
    '{$IFDEF FROMINC}'#13#10 +
    '  list := TStringList.Create;'#13#10 +
    '  list.Add(''leak only visible when probe.inc defines FROMINC'');'#13#10 +
    '{$ENDIF}'#13#10 +
    'end;'#13#10 +
    'end.';
  INC_FILE_SRC = '{$DEFINE FROMINC}';

procedure TTestEngineApi.IncludeDefines_OptIn_SeesIncDefinedBranch;
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
  Fn  : string;
begin
  Fn := TPath.Combine(FDir, 'incprobe.pas');
  TFile.WriteAllText(Fn, INC_MAIN_SRC, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FDir, 'probe.inc'), INC_FILE_SRC,
    TEncoding.UTF8);
  Req := TScanRequest.Init;          // Ein-Zweig-Default
  Req.IncludeDefines := True;        // Opt-in
  Req.Scope := ssSingleFile;
  Req.Path  := Fn;
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try
      Assert.AreEqual<Integer>(1, ZaehleMemoryLeaks(Res),
        'probe.inc definiert FROMINC - der Zweig samt Leak wird geparst');
    finally Res.Free; end;
  finally Ses.Free; end;
end;

procedure TTestEngineApi.IncludeDefines_Default_SeesIncDefinedBranch;
// Der Init-Default traegt das Feature seit 06.09.2026 - ohne den
// Flip in TScanRequest.Init ist dieser Test ROT (0 statt 1).
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
  Fn  : string;
begin
  Fn := TPath.Combine(FDir, 'incprobe.pas');
  TFile.WriteAllText(Fn, INC_MAIN_SRC, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FDir, 'probe.inc'), INC_FILE_SRC,
    TEncoding.UTF8);
  Req := TScanRequest.Init;          // Default: IncludeDefines=True
  Req.Scope := ssSingleFile;
  Req.Path  := Fn;
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try
      Assert.AreEqual<Integer>(1, ZaehleMemoryLeaks(Res),
        'Default liest probe.inc - FROMINC-Zweig samt Leak sichtbar');
    finally Res.Free; end;
  finally Ses.Free; end;
end;

procedure TTestEngineApi.IncludeDefines_OptOut_IgnoresInclude;
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
  Fn  : string;
begin
  Fn := TPath.Combine(FDir, 'incprobe.pas');
  TFile.WriteAllText(Fn, INC_MAIN_SRC, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FDir, 'probe.inc'), INC_FILE_SRC,
    TEncoding.UTF8);
  Req := TScanRequest.Init;
  Req.IncludeDefines := False;       // Opt-out (--no-include-defines)
  Req.Scope := ssSingleFile;
  Req.Path  := Fn;
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try
      Assert.AreEqual<Integer>(0, ZaehleMemoryLeaks(Res),
        'Opt-out scannt Include-blind (rw69/rw70-Exe-Probe)');
    finally Res.Free; end;
  finally Ses.Free; end;
end;

procedure TTestEngineApi.IfdefView_AppliesDespiteSkipConfig;
// Beweist den Review-Blocker-Fix der Charge 13: ein SkipConfig-Lauf
// bezieht seine IFDEF-Sicht aus dem REQUEST (ApplyIfdefView laeuft
// vor der SkipConfig-Weiche). Im alten Zustand (Wiring nur in
// ApplyConfig, von SkipConfig uebersprungen) saehe der Lauf den
// Prozess-Vorzustand - im Testprozess die Doppelzweig-Sicht - und
// faende das LINUX-Leak (1 statt 0). Der Opt-out-Vorlauf dokumentiert
// die Unabhaengigkeit von der Lauf-Reihenfolge; seit dem
// Lexer-State-Restore in Run (Bau-Rotlauf 06.09.: 6 kontaminierte
// IFDEF-Fixture-Tests) hinterlaesst er ohnehin keinen Zustand mehr.
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
  Fn  : string;
begin
  Fn := TPath.Combine(FDir, 'ifdefprobe.pas');
  TFile.WriteAllText(Fn, IFDEF_LEAK_SRC, TEncoding.UTF8);
  Ses := TAnalysisSession.Create;
  try
    // Vorlauf: Doppelzweig als Prozess-Zustand etablieren.
    Req := TScanRequest.Init;
    Req.IfdefDefines := nil;
    Req.Scope := ssSingleFile;
    Req.Path  := Fn;
    Res := Ses.Run(Req);
    Res.Free;
    // SkipConfig-Lauf mit Init-Default: die Sicht MUSS aus dem
    // Request kommen, nicht aus dem geerbten Global.
    Req := TScanRequest.Init;
    Req.Scope      := ssSingleFile;
    Req.Path       := Fn;
    Req.SkipConfig := True;
    Res := Ses.Run(Req);
    try
      Assert.AreEqual<Integer>(0, ZaehleMemoryLeaks(Res),
        'Ein-Zweig-Default wirkt auch bei SkipConfig=True (Form/IDE-Pfad)');
    finally Res.Free; end;
  finally Ses.Free; end;
end;

procedure TTestEngineApi.FindingAliases_MessageLineRuleId;
// Phase-1-Datengrenze: Message (Alias auf MissingVar, lesend+schreibend),
// LineInt (LineNumber als Integer), ResolvedRuleId (SCAxxx via Catalog).
var L: TLeakFinding;
begin
  L := TLeakFinding.Create;
  try
    L.MissingVar := 'leaked X';
    L.LineNumber := '42';
    L.SetKind(fkSQLInjection);
    Assert.AreEqual<string>('leaked X', L.Message, 'Message aliast MissingVar (lesend)');
    Assert.AreEqual<Integer>(42, L.LineInt, 'LineInt parst LineNumber');
    Assert.IsTrue(L.ResolvedRuleId.StartsWith('SCA'),
      'ResolvedRuleId loest die SCAxxx-ID ueber den Catalog auf');
    L.Message := 'updated';
    Assert.AreEqual<string>('updated', L.MissingVar, 'Message-Setter schreibt MissingVar');
  finally
    L.Free;
  end;
end;

procedure TTestEngineApi.AnalyzeContext_DestroyFreesOwnedOnly;
// Phase-3-Foundation (Konzept_D2): TAnalyzeContext.Destroy gibt die BESESSENEN
// Instanzen frei (AstFileCache/SymbolRefIndex/DfmRepoIndex), fasst aber die nur
// REFERENZIERTEN (FileTextCache/DetectorTimings) NICHT an.
var
  Ctx : TAnalyzeContext;
  Ftc : TFileTextCache;
begin
  // try/finally nachgezogen 2026-08-16: der Parser sieht diese Routine erst
  // seit dem Exit-/goto-Fix vollstaendig, und SCA002 hatte recht - warf eine
  // der Zuweisungen, leckten beide Objekte.
  Ftc := nil;
  Ctx := nil;
  try
    Ftc := TFileTextCache.Create;                        // separat besessen
    Ctx := TAnalyzeContext.Create;
    Ctx.AstFileCache   := TAstFileCache.Create;          // owned -> Destroy frees
    Ctx.SymbolRefIndex := TSymbolReferenceIndex.Create;  // owned -> Destroy frees
    Ctx.FileTextCache  := Ftc;                           // nur referenziert
    FreeAndNil(Ctx);     // Kern des Tests: darf nicht crashen, gibt nur die
                         // besessenen frei - und muss VOR Ftc.Free laufen
    Assert.Pass('Context-Destroy gibt nur besessene Instanzen frei');
  finally
    Ctx.Free;            // nur belegt, wenn eine Zuweisung oben warf
    Ftc.Free;            // kein Double-Free -> Ctx hat Ftc nicht angefasst
  end;
end;

procedure TTestEngineApi.AnalyzeSource_FindsBugInMemory;
// Phase 2: In-Memory-Scan eines Quelltext-Strings (ohne Datei-Pfad).
var Res: TScanResult;
begin
  Res := AnalyzeSource(BUG_SRC);
  try
    Assert.IsTrue(Res.FindingCount >= 1, 'In-Memory-Scan findet den Bug');
    Assert.IsTrue(Res.ErrorCount   >= 1,
      'FormatMismatch ist lsError+fcHigh - ueberlebt die Evidenz-Politik');
  finally Res.Free; end;
end;

procedure TTestEngineApi.AnalyzeSource_StampsVirtualName;
// ssSource + Path = logischer Name -> Findings tragen den (Editor-Lint).
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
begin
  Req := TScanRequest.Init;
  Req.Scope  := ssSource;
  Req.Source := BUG_SRC;
  Req.Path   := 'Virtual\Buffer.pas';
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try
      Assert.IsTrue(Res.FindingCount >= 1, 'In-Memory-Scan findet den Bug');
      Assert.AreEqual<string>('Virtual\Buffer.pas', Res.Findings[0].FileName,
        'logischer Name wird auf die Findings gestempelt');
    finally Res.Free; end;
  finally Ses.Free; end;
end;

procedure TTestEngineApi.SingleFile_FindsSqlInjection;
var Res: TScanResult;
begin
  Res := RunSingle(BUG_SRC, '');
  try
    Assert.IsTrue(Res.FindingCount >= 1, 'mind. ein Befund erwartet');
    Assert.IsTrue(Res.ErrorCount   >= 1,
      'FormatMismatch ist lsError+fcHigh - ueberlebt die Evidenz-Politik');
  finally Res.Free; end;
end;

procedure TTestEngineApi.NamedProfile_NarrowsOrEqualToAll;
var
  Res: TScanResult;
  CountAll, CountSec: Integer;
begin
  Res := RunSingle(BUG_SRC, '');            // alle Detektoren
  try CountAll := Res.FindingCount; finally Res.Free; end;

  Res := RunSingle(BUG_SRC, 'security');    // benanntes Profil = Teilmenge
  try CountSec := Res.FindingCount; finally Res.Free; end;

  // Ein benanntes Profil ist immer Teilmenge von "alle" -> beweist, dass
  // TRuleCatalog.GetProfile korrekt in den Filter verdrahtet ist.
  Assert.IsTrue(CountSec <= CountAll,
    Format('security (%d) darf nicht mehr finden als alle (%d)', [CountSec, CountAll]));
end;

procedure TTestEngineApi.WriteSarif_ProducesNonEmptyFile;
var
  Res     : TScanResult;
  SarifFn : string;
begin
  Res := RunSingle(BUG_SRC, '');
  try
    SarifFn := TPath.Combine(FDir, 'out.sarif');
    Res.WriteSarif(SarifFn);
    Assert.IsTrue(TFile.Exists(SarifFn), 'SARIF-Datei wurde geschrieben');
    Assert.IsTrue(TFile.GetSize(SarifFn) > 0, 'SARIF-Datei ist nicht leer');
  finally Res.Free; end;
end;

procedure TTestEngineApi.ReleaseFindings_TransfersOwnership;
var
  Res : TScanResult;
  L   : TObjectList<TLeakFinding>;
  N   : Integer;
begin
  Res := RunSingle(BUG_SRC, '');
  try
    N := Res.FindingCount;
    L := Res.ReleaseFindings;     // Ownership-Uebergabe
  finally
    Res.Free;                     // darf L NICHT mitfreigeben
  end;
  try
    Assert.IsNotNull(L, 'ReleaseFindings liefert die Liste');
    Assert.AreEqual<Integer>(N, L.Count, 'Liste nach Res.Free noch gueltig');
  finally
    L.Free;
  end;
end;

procedure TTestEngineApi.ResetEngineConfigDefaults_ClearsBaselineFingerprintMode;
// Regressionsnetz fuer den Reset-VERTRAG: ResetEngineConfigDefaults sagt
// zu, ALLE Scan-Konfigurations-Globals dieser Unit zurueckzusetzen. Die
// beiden Baseline-Globals fehlten dort (2026-08-08) - der Fingerprint
// haette sonst an Prozess-Restzustand gehangen. Faellt der naechste
// vergessene Global auf, faellt zuerst dieser Test.
begin
  uSCAConsts.BaselinePathFingerprint := True;
  uSCAConsts.BaselineFingerprintRoot := TPath.GetTempPath;   // irgendein Wert
  uSCAConsts.ResetEngineConfigDefaults;
  Assert.IsFalse(uSCAConsts.BaselinePathFingerprint,
    'Pfad-Modus faellt auf den Default zurueck');
  Assert.AreEqual<string>('', uSCAConsts.BaselineFingerprintRoot,
    'Fingerprint-Wurzel wird geleert');
end;

procedure TTestEngineApi.Baseline_FiltersKnownFindings;
// Phase-4-Vorbereitung: Run() filtert request-driven gegen eine Baseline
// (BaselinePath) und kann eine neue schreiben (WriteBaselinePath). 1. Lauf
// schreibt die Baseline aus den BUG-Findings; 2. Lauf mit derselben Baseline
// -> dieselben Findings sind "bekannt" -> 0 neue.
var
  Req        : TScanRequest;
  Ses        : TAnalysisSession;
  Res        : TScanResult;
  Fn, BaseFn : string;
  CountFresh : Integer;
begin
  Fn     := TPath.Combine(FDir, 'SampleBug.pas');
  BaseFn := TPath.Combine(FDir, 'base.json');
  TFile.WriteAllText(Fn, BUG_SRC, TEncoding.UTF8);

  // 1) Scan + Baseline schreiben
  Req := TScanRequest.Init;
  Req.Scope             := ssSingleFile;
  Req.Path              := Fn;
  Req.WriteBaselinePath := BaseFn;
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try CountFresh := Res.FindingCount; finally Res.Free; end;
  finally Ses.Free; end;
  Assert.IsTrue(CountFresh >= 1, 'Erst-Scan findet den Bug');
  Assert.IsTrue(TFile.Exists(BaseFn), 'Baseline-Datei wurde geschrieben');
  // INHALT pruefen, nicht nur die Existenz: eine leere Baseline und ein
  // Fingerprint-Mismatch sehen am Ende beide wie "0 gedroppt" aus. Ohne
  // diese Zusicherung kostete die Unterscheidung 2026-08-08 eine ganze
  // Diagnose-Runde.
  Assert.Contains(TFile.ReadAllText(BaseFn, TEncoding.UTF8), '"fingerprint"',
    'Baseline enthaelt Fingerprints (nicht leer geschrieben)');

  // 2) Scan mit Baseline -> bekannte Findings werden gefiltert
  Req := TScanRequest.Init;
  Req.Scope        := ssSingleFile;
  Req.Path         := Fn;
  Req.BaselinePath := BaseFn;
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try
      Assert.AreEqual<Integer>(0, Res.FindingCount,
        'alle Findings sind in der Baseline -> 0 neue');
    finally Res.Free; end;
  finally Ses.Free; end;
end;

procedure TTestEngineApi.SkipConfig_RespectsPresetConfig;
// Phase-4-Vorbereitung: Req.SkipConfig=true -> Run wendet KEINE Config an, der
// vom Consumer gesetzte globale Detektor-Filter bleibt stehen (IDE konfiguriert
// selbst via SetupForRun). Beweis: nur fkTodoComment aktiviert -> der SQL-Bug
// (BUG_SRC, kein TODO) wird NICHT gefunden. Ohne SkipConfig wuerde Run auf []
// (alle Detektoren) zuruecksetzen und den SQL-Bug finden.
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
  Fn  : string;
begin
  Fn := TPath.Combine(FDir, 'SampleBug.pas');
  TFile.WriteAllText(Fn, BUG_SRC, TEncoding.UTF8);
  uSCAConsts.DetectorEnabledKinds := [fkTodoComment];   // restriktiv, kein SQL
  Req := TScanRequest.Init;
  Req.Scope      := ssSingleFile;
  Req.Path       := Fn;
  Req.SkipConfig := True;                                // Config NICHT anfassen
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try
      Assert.AreEqual<Integer>(0, Res.FindingCount,
        'SkipConfig laesst [fkTodoComment]-Filter stehen -> SQL-Bug nicht gefunden');
    finally Res.Free; end;
  finally Ses.Free; end;
end;

procedure TTestEngineApi.IgnoreList_NilDefault_ScansAllProjectFiles;
// TP-Gegenprobe fuer das additive Facade-Feld Req.IgnoreList: Init liefert
// nil, und ein Request OHNE IgnoreList verhaelt sich unveraendert - BEIDE
// Projekt-Dateien werden gescannt und liefern ihren SQL-Injection-Befund.
var
  Res  : TScanResult;
  F    : TLeakFinding;
  Kept, Skipped : Integer;
begin
  Assert.IsNull(TScanRequest.Init.IgnoreList,
    'Init-Default = nil (kein Filter, bisheriges Verhalten)');
  Res := RunProject(BuildIgnoreFixture, nil);
  try
    Kept := 0; Skipped := 0;
    for F in Res.Findings do
    begin
      if F.FileName.EndsWith('KeptBug.pas', True)    then Inc(Kept);
      if F.FileName.EndsWith('SkippedBug.pas', True) then Inc(Skipped);
    end;
    Assert.IsTrue(Kept >= 1,    'KeptBug.pas liefert seinen Befund');
    Assert.IsTrue(Skipped >= 1, 'ohne IgnoreList wird SkippedBug.pas mitgescannt');
  finally
    Res.Free;
  end;
end;

procedure TTestEngineApi.IgnoreList_SkipsMatchingFile;
// Fix-Test: Req.IgnoreList wird an den Scan-Pfad durchgereicht - die
// gematchte Datei faellt KOMPLETT aus dem Ergebnis (auch kein SCA194-
// Orphan: der ssProject-Pfad reicht dieselbe Liste an Detect weiter).
// Die nicht gematchte Datei liefert weiterhin ihren Befund (Monotonie:
// der Filter unterdrueckt nur, er erzeugt nichts Neues).
var
  Res   : TScanResult;
  F     : TLeakFinding;
  Ign   : TIgnoreList;
  IgnFn : string;
  Kept, Skipped : Integer;
begin
  IgnFn := TPath.Combine(FDir, 'ignore.txt');
  TFile.WriteAllText(IgnFn, 'SkippedBug.pas'#13#10, TEncoding.UTF8);
  Ign := TIgnoreList.Create;
  try
    Ign.SkipTests := False;        // nur das explizite Muster soll wirken
    Ign.LoadFromFile(IgnFn);
    Res := RunProject(BuildIgnoreFixture, Ign);
    try
      Kept := 0; Skipped := 0;
      for F in Res.Findings do
      begin
        if F.FileName.EndsWith('KeptBug.pas', True)    then Inc(Kept);
        if F.FileName.EndsWith('SkippedBug.pas', True) then Inc(Skipped);
      end;
      Assert.IsTrue(Kept >= 1,
        'nicht gematchte Datei liefert weiterhin ihren Befund');
      Assert.AreEqual<Integer>(0, Skipped,
        'gematchte Datei wird uebersprungen - kein einziges Finding');
    finally
      Res.Free;
    end;
  finally
    Ign.Free;
  end;
end;

function ProjectFileFamilyCount(AFindings: TObjectList<TLeakFinding>): Integer;
// Funde der Projektdatei-Familie, die SkipProjectFileRules abschaltet -
// SCA213 (fkDfmResourceMissing) zaehlt bewusst NICHT mit: er ist ein
// Datei-Detektor und laeuft in jedem Scan weiter.
var
  F : TLeakFinding;
begin
  Result := 0;
  for F in AFindings do
    if F.Kind in [fkDprFormRefMissing, fkDprFormRefSuperfluous,
                  fkDprojDesignInfoMissing, fkDprojDesignInfoSuperfluous,
                  fkFrameUnitNotInProject, fkFormAncestorNotInProject,
                  fkDprDprojUnitListMismatch, fkCreateFormMismatch] then
      Inc(Result);
end;

function RunProjectRefsCase(const ACase: string; ASkip: Boolean): TScanResult;
// ssProject ueber ein Fixture-Projekt der Familie; ohne IgnoreList, damit
// der eingebaute Test-Filter (tests\-Pfad) nicht mitspielt.
var
  Root : string;
  Req  : TScanRequest;
  Ses  : TAnalysisSession;
begin
  Root := ProjectRefsFixtureRoot;
  Assert.IsTrue(Root <> '', 'tests/fixtures/projectrefs nicht gefunden');
  Req := TScanRequest.Init;
  Req.Scope := ssProject;
  Req.Path  := Root + PathDelim + ACase + PathDelim + 'Project1.dproj';
  Req.SkipProjectFileRules := ASkip;
  Ses := TAnalysisSession.Create;
  try
    Result := Ses.Run(Req);
  finally
    Ses.Free;
  end;
end;

procedure TTestEngineApi.ProjectFileRules_RunByDefault;
// Positivkontrolle: ohne den Schalter meldet A1_frame seinen SCA214 (der
// SCA209 derselben Zeile entfaellt, Nico 2026-12-11) - sonst bewiese der
// Schalter-Test unten nichts.
var
  Res : TScanResult;
  F   : TLeakFinding;
  N   : Integer;
begin
  Res := RunProjectRefsCase('A1_frame', False);
  try
    N := 0;
    for F in Res.Findings do
      if F.Kind = fkFrameUnitNotInProject then Inc(N);
    Assert.AreEqual<Integer>(1, N, 'SCA214 im A1_frame-Projekt');
  finally
    Res.Free;
  end;
end;

procedure TTestEngineApi.SkipProjectFileRules_SilencesTheFamily;
var
  Res : TScanResult;
begin
  Res := RunProjectRefsCase('A1_frame', True);
  try
    Assert.AreEqual<Integer>(0, ProjectFileFamilyCount(Res.Findings),
      'mit SkipProjectFileRules kein Fund der Familie SCA209-212/214-217');
  finally
    Res.Free;
  end;
end;

procedure TTestEngineApi.SkipProjectFileRules_AlsoSilencesSca194And195;
// C2_frame_out: Unit2 liegt im Projektordner, wird per uses gezogen, steht
// aber nicht im Projekt -> SCA195. Erst die Positivkontrolle ohne Schalter,
// dann derselbe Lauf mit Schalter.
  function OrphanCount(AFindings: TObjectList<TLeakFinding>): Integer;
  var
    F : TLeakFinding;
  begin
    Result := 0;
    for F in AFindings do
      if F.Kind in [fkNotIncludedInProject, fkUsedButNotInProject] then
        Inc(Result);
  end;
var
  Res : TScanResult;
begin
  Res := RunProjectRefsCase('C2_frame_out', False);
  try
    Assert.IsTrue(OrphanCount(Res.Findings) > 0,
      'Positivkontrolle: C2_frame_out meldet ohne Schalter SCA194/195');
  finally
    Res.Free;
  end;
  Res := RunProjectRefsCase('C2_frame_out', True);
  try
    Assert.AreEqual<Integer>(0, OrphanCount(Res.Findings),
      'mit SkipProjectFileRules kein SCA194/195');
  finally
    Res.Free;
  end;
end;

procedure TTestEngineApi.ReleaseTransientCaches_EmptiesTextCache;
// KEIN ssRecursive: der Unit-Kopf verbietet den rekursiven Pfad im
// residenten TestInsight-Prozess ausdruecklich (IDE-Hang, 2026-06-26
// reproduziert) - die Gegenpruefung hat den Verstoss gefangen (V3).
// Stattdessen ssSingleFile (der stabile Pfad dieser Datei), und der
// Cache wird DETERMINISTISCH ueber AcquireLines gefuellt statt ueber
// die Suppression-Phase, die nur bei Funden liest.
var
  Dir    : string;
  Datei  : string;
  Ses    : TAnalysisSession;
  Req    : TScanRequest;
  Res    : TScanResult;
  Lines  : TStringList;
  Cached : Boolean;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'sca_hook_' +
    TGuid.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
  try
    Datei := TPath.Combine(Dir, 'u.pas');
    TFile.WriteAllText(Datei,
      'unit u;'#13#10'interface'#13#10'implementation'#13#10 +
      'procedure P; begin end;'#13#10'end.');
    // Ein Single-File-Lauf stellt sicher, dass die Engine ihren
    // prozessweiten Cache angelegt hat (Scan-Start erzeugt ihn).
    Req := TScanRequest.Init;
    Req.Scope := ssSingleFile;
    Req.Path  := Datei;
    Ses := TAnalysisSession.Create;
    try
      Res := Ses.Run(Req);
      Res.Free;
    finally
      Ses.Free;
    end;
    // Cache nachweisbar fuellen: Acquire ueber den GLOBALEN Cache
    // (ACache=nil). OwnedByCache=True heisst, der Eintrag liegt drin.
    Lines := AcquireLines(Datei, Cached, nil);
    Assert.IsNotNull(Lines, 'Temp-Datei muss lesbar sein');
    ReleaseLines(Lines, Cached);
    Assert.IsTrue(Cached,
      'Vorbedingung: der Eintrag muss im PROZESSWEITEN Cache liegen - ' +
      'liegt er nicht, prueft der Test nichts (gFileTextCache fehlt?)');
    Assert.IsTrue(TransientCacheCount > 0, 'Vorbedingung: Cache gefuellt');
    TAnalysisSession.ReleaseTransientCaches;
    Assert.AreEqual<Integer>(0, TransientCacheCount,
      'der Hook muss den Cache leeren (G2-5)');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

{ ---- TFixtureFilter ---- }

// Zu den woertlichen C:-Pfaden in diesem Block: sie SIND die
// Testdaten - der Filter entscheidet allein anhand von Pfadsegmenten
// und der Scanwurzel, also muessen beide im Test stehen. Die Marker
// sind bewusst zeilengenau und nicht dateiweit: die uebrigen Tests
// dieser Unit fahren ueber ECHTE Temp-Dateien, dort waere ein
// hartkodierter Pfad ein echter Befund, den ein Dateimarker
// verdecken wuerde.

function MakeFindingFor(const AFile: string;
  AKind: TFindingKind): TLeakFinding;
// Minimaler Fund fuer die Filter-Tests: nur Datei und Art zaehlen, der
// Filter sieht nichts anderes an.
begin
  Result          := TLeakFinding.Create;
  Result.FileName := AFile;
  Result.SetKind(AKind);
end;


procedure TTestEngineApi.FixtureFilter_AutoHidesOnlyKnownProfiles;
// Die Profil-Liste ist ABSICHTLICH explizit. Ein
// "alles ausser strict"-Ansatz haette jedes kuenftige Profil
// stillschweigend zum Filtern gebracht - dieser Test faellt um, wenn
// jemand die Logik umdreht.
begin
  Assert.IsTrue(TFixtureFilter.AutoHidesFixtures('default'),
    'default filtert Fixtures automatisch');
  Assert.IsTrue(TFixtureFilter.AutoHidesFixtures('selftest-quiet'),
    'selftest-quiet ebenfalls (Dogfooding ohne Fixture-Rauschen)');
  Assert.IsFalse(TFixtureFilter.AutoHidesFixtures('strict'),
    'strict NICHT - wer strict faehrt, will alles sehen');
  Assert.IsFalse(TFixtureFilter.AutoHidesFixtures(''),
    'kein Profil -> nicht filtern');
  Assert.IsFalse(TFixtureFilter.AutoHidesFixtures('security'),
    'ein anderes Profil filtert nicht, solange es nicht gelistet ist');
end;

procedure TTestEngineApi.IsKnownProfile_UnknownNameIsFalse;
// Ein unbekannter Name ist fuer die Engine kein Fehler (GetProfile faellt
// auf alle Detektoren zurueck) - IsKnownProfile ist der einzige Weg, ihn
// ueber die Facade zu erkennen. Die Schreibweise muss dabei genauso egal
// sein wie im Katalog, sonst meldete ein Consumer 'DEFAULT' als Tippfehler,
// obwohl die Engine es als 'default' faehrt.
begin
  Assert.IsFalse(IsKnownProfile('gibt-es-nicht'),
    'unbekannter Name -> False (die Engine faehrt sonst still alle Detektoren)');
  Assert.IsTrue(IsKnownProfile('default'), 'eingebautes Profil');
  Assert.IsTrue(IsKnownProfile('Strict'),
    'Gross-/Kleinschreibung egal wie im Katalog');
  Assert.IsTrue(IsKnownProfile(' security '), 'aeusserer Leerraum egal wie GetProfile');
  Assert.IsTrue(IsKnownProfile(''), 'leer benennt kein Profil und ist kein Tippfehler');
end;

procedure TTestEngineApi.KnownProfileNames_SortedAndAllKnown;
// Die Liste steht in der Abbruchmeldung von CLI und Demo. Sie muss genau
// die Menge sein, die IsKnownProfile annimmt (sonst nennt die Meldung
// einen Namen, der gleich wieder abgewiesen wird), und sortiert - der
// Katalog liefert Dictionary-Schluessel in wechselnder Reihenfolge.
var
  Namen    : TArray<string>;
  i        : Integer;
  Gefunden : Boolean;
begin
  Namen := KnownProfileNames;
  Assert.IsTrue(Length(Namen) > 0, 'mindestens die eingebauten Profile');
  for i := 0 to High(Namen) do
    Assert.IsTrue(IsKnownProfile(Namen[i]), 'gelistet = bekannt: ' + Namen[i]);
  for i := 1 to High(Namen) do
    Assert.IsTrue(CompareText(Namen[i - 1], Namen[i]) <= 0,
      'aufsteigend ohne Ruecksicht auf Gross-/Kleinschreibung: ' +
      Namen[i - 1] + ' vor ' + Namen[i]);
  Gefunden := False;
  for i := 0 to High(Namen) do
    if Namen[i] = 'default' then Gefunden := True;
  Assert.IsTrue(Gefunden, 'default steht in der Liste');
end;

procedure TTestEngineApi.FixtureFilter_DropsFixturesKeepsProduction;
// Der Grundfall: ein Fund in uTestFoo.pas geht, einer in uFoo.pas
// bleibt. Zusaetzlich der Nebenzweck von ADroppedFiles - der
// CLI-Laeufer zeigt die Namen an, weil "*Demo.pas" auch ein Name ist,
// den ein Neuanwender fuer sein eigenes Projekt waehlt.
var
  F     : TObjectList<TLeakFinding>;
  Namen : TStringList;
  n     : Integer;
begin
  F     := TObjectList<TLeakFinding>.Create(True);
  Namen := TStringList.Create;
  try
    // noinspection HardcodedPath
    F.Add(MakeFindingFor('C:\repo\tests\uTestFoo.pas', fkMemoryLeak));
    // noinspection HardcodedPath
    F.Add(MakeFindingFor('C:\repo\src\uFoo.pas', fkMemoryLeak));
    // noinspection HardcodedPath
    n := TFixtureFilter.Apply(F, 'C:\repo', Namen);
    Assert.AreEqual<Integer>(1, n, 'genau der Fixture-Fund faellt');
    Assert.AreEqual<Integer>(1, F.Count, 'der Produktionsfund bleibt');
    Assert.AreEqual('uFoo.pas', ExtractFileName(F[0].FileName),
      'und zwar der richtige');
    Assert.AreEqual<Integer>(1, Namen.Count,
      'der gedroppte Dateiname wird gemeldet');
  finally
    Namen.Free;
    F.Free;
  end;
end;

procedure TTestEngineApi.FixtureFilter_ReadErrorSurvivesFilter;
// DIE REGEL, DIE BEIM UMBAU LEICHT VERLORENGEHT: ein Lesefehler ist
// eine Aussage ueber die VOLLSTAENDIGKEIT des Laufs, kein Befund - kein
// Profil darf ihn wegfiltern. Ohne diesen Test meldet ein Scan, der
// halbe Verzeichnisse nicht lesen konnte, stillschweigend "sauber".
var
  F : TObjectList<TLeakFinding>;
  n : Integer;
begin
  F := TObjectList<TLeakFinding>.Create(True);
  try
    F.Add(MakeFindingFor('C:\repo\tests\uTestFoo.pas', fkFileReadError));
    // noinspection HardcodedPath
    F.Add(MakeFindingFor('C:\repo\tests\uTestBar.pas', fkMemoryLeak));
    n := TFixtureFilter.Apply(F, 'C:\repo');
    Assert.AreEqual<Integer>(1, n, 'nur der normale Fund faellt');
    Assert.AreEqual<Integer>(1, F.Count, 'der Lesefehler bleibt stehen');
    Assert.AreEqual<Integer>(Ord(fkFileReadError), Ord(F[0].Kind),
      'und zwar er selbst, nicht der andere');
  finally
    F.Free;
  end;
end;

procedure TTestEngineApi.FixtureFilter_BaseDirAnchorsThePattern;
// Die Scanwurzel verankert die Muster. Liegt der Scan UNTERHALB eines
// Pfades, der zufaellig "tests" heisst, darf das nicht den ganzen Lauf
// wegfiltern - sonst meldet ein Scan von C:\tests\meinprojekt
// gar nichts.
var
  F : TObjectList<TLeakFinding>;
begin
  F := TObjectList<TLeakFinding>.Create(True);
  try
    // noinspection HardcodedPath
    F.Add(MakeFindingFor('C:\tests\meinprojekt\src\uFoo.pas',
      fkMemoryLeak));
    // noinspection HardcodedPath
    TFixtureFilter.Apply(F, 'C:\tests\meinprojekt');
    Assert.AreEqual<Integer>(1, F.Count,
      'das tests-Segment liegt OBERHALB der Scanwurzel und zaehlt nicht');
  finally
    F.Free;
  end;
end;

procedure TTestEngineApi.IgnoreList_BrokenMaskDoesNotKillTheScan;
// UPSTREAM-BEFUND 6 (GITLAK): System.Masks wirft EMaskException bei
// unabgeschlossenem [, leerem [], fuehrendem - in einer Menge und ab
// 31 Wildcards. IsIgnored laeuft je Datei UND je Verzeichnis im
// per-Eintrag-except des Verzeichnis-Walks - ein Muster wie
// Backup[1.pas liess damit jede .pas UND jede Rekursion ausfallen.
// Der Scan lief durch, meldete null Funde und endete mit Code 0:
// nichts unterschied "sauber" von "nicht angesehen".
const
  DATEI = 'C:\repo\uFoo.pas';
  ECHTE = 'C:\repo\uEcht.pas';
var
  Liste : TIgnoreList;
  Pfad  : string;
begin
  Pfad := TPath.Combine(TPath.GetTempPath, 'sca-ignore-broken.txt');
  Liste := TIgnoreList.Create;
  try
    TFile.WriteAllText(Pfad,
      'Backup[1.pas' + sLineBreak + 'uEcht.pas');
    Liste.LoadFromFile(Pfad);

    // Wirft der Aufruf, faellt der Test mit genau dieser Exception -
    // vor dem Fix war es EMaskException, und im Walk verschluckte sie
    // das per-Eintrag-except.
    Assert.IsFalse(Liste.IsIgnored(DATEI),
      'und es darf erst recht nicht ALLES treffen');
    Assert.IsTrue(Liste.IsIgnored(ECHTE),
      'das gueltige Muster daneben wirkt weiterhin');
  finally
    Liste.Free;
    if TFile.Exists(Pfad) then TFile.Delete(Pfad);
  end;
end;

procedure TTestEngineApi.GateStats_OffByDefault_CostsNothing;
// Der Normalbetrieb ist der wichtige Fall: ohne Dictionary darf nichts
// passieren und nichts kosten. Gate() muss seinen Wert trotzdem
// unveraendert durchreichen - sonst aendert die blosse Anwesenheit der
// Instrumentierung das Verhalten der Detektoren.
begin
  Assert.IsNull(gGateHits, 'Vorgabe ist AUS');
  GateHit('SCA001.Irgendwas');   // darf nicht werfen
  Assert.IsTrue(Gate('SCA001.A', True),
    'True kommt als True zurueck, auch ohne Zaehlung');
  Assert.IsFalse(Gate('SCA001.B', False),
    'und False als False');
  Assert.AreEqual('', GateStatsReport,
    'ohne Zaehlung gibt es keinen Bericht');
end;

// --- P5.7: FPC-Define-Satz unter dlFpc (A6/C7, 2026-09-18) ---

procedure TTestEngineApi.FpcDialektErgaenztFpcDefine_LeakImFpcZweigSichtbar;
// Ein-Zweig-Sicht mit fremdem Define (DUMMY) unter dlFpc: C7
// ergaenzt FPC/LCL automatisch - der {$IFDEF FPC}-Zweig ist die
// kompilierte Wahrheit dieses Dialekts. An der Exe gemessen:
// ohne C7 0 Leaks (dieser Test war ROT), mit explizitem
// --define FPC 1 (Kanalbeweis).
const FPC_ZWEIG_SRC =
  'unit t;'#13#10 +
  'interface'#13#10 +
  'implementation'#13#10 +
  'procedure Bar;'#13#10 +
  'var sl: TStringList;'#13#10 +
  'begin'#13#10 +
  '{$IFDEF FPC}'#13#10 +
  '  sl := TStringList.Create;'#13#10 +
  '  sl.Add(''x'');'#13#10 +
  '{$ENDIF}'#13#10 +
  'end;'#13#10 +
  'end.';
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
  Fn  : string;
begin
  Fn := TPath.Combine(FDir, 'c7probe.pas');
  TFile.WriteAllText(Fn, FPC_ZWEIG_SRC, TEncoding.UTF8);
  Req := TScanRequest.Init;
  Req.IfdefDefines := ['DUMMY'];   // Ein-Zweig-Sicht AKTIV, FPC fehlt
  Req.Dialect := dlFpc;
  Req.Scope := ssSingleFile;
  Req.Path  := Fn;
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try
      Assert.AreEqual<Integer>(1, ZaehleMemoryLeaks(Res),
        'dlFpc + aktive Ein-Zweig-Sicht sieht den FPC-Zweig');
    finally Res.Free; end;
  finally Ses.Free; end;
end;

procedure TTestEngineApi.DelphiDialektErgaenztKeinFpcDefine;
// DIE KLAMMER: unter dlDelphi wird NICHTS ergaenzt - der
// FPC-Zweig bleibt in der Ein-Zweig-Sicht uebersprungen.
const FPC_ZWEIG_SRC =
  'unit t;'#13#10 +
  'interface'#13#10 +
  'implementation'#13#10 +
  'procedure Bar;'#13#10 +
  'var sl: TStringList;'#13#10 +
  'begin'#13#10 +
  '{$IFDEF FPC}'#13#10 +
  '  sl := TStringList.Create;'#13#10 +
  '  sl.Add(''x'');'#13#10 +
  '{$ENDIF}'#13#10 +
  'end;'#13#10 +
  'end.';
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
  Fn  : string;
begin
  Fn := TPath.Combine(FDir, 'c7probe.pas');
  TFile.WriteAllText(Fn, FPC_ZWEIG_SRC, TEncoding.UTF8);
  Req := TScanRequest.Init;
  Req.IfdefDefines := ['DUMMY'];   // Ein-Zweig-Sicht AKTIV, FPC fehlt
  Req.Dialect := dlDelphi;
  Req.Scope := ssSingleFile;
  Req.Path  := Fn;
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
    try
      Assert.AreEqual<Integer>(0, ZaehleMemoryLeaks(Res),
        'dlDelphi laesst den Define-Satz unangetastet');
    finally Res.Free; end;
  finally Ses.Free; end;
end;


procedure TTestEngineApi.GateStats_CountsAndPassesThrough;
// Gezaehlt wird NUR der Treffer (Gate liefert True). Ein Gate, das nicht
// greift, darf nicht auftauchen - sonst waere die ganze Auswertung
// wertlos: der Zweck ist gerade, Gates mit NULL Treffern zu finden.
var
  Bericht : string;
begin
  gGateHits := TDictionary<string, Integer>.Create;
  try
    Gate('SCA001.Trifft', True);
    Gate('SCA001.Trifft', True);
    Gate('SCA001.TrifftNie', False);

    Assert.AreEqual<Integer>(1, gGateHits.Count,
      'nur das greifende Gate steht im Dictionary');
    Assert.AreEqual<Integer>(2, gGateHits['SCA001.Trifft'],
      'zweimal getroffen, zweimal gezaehlt');
    Assert.IsFalse(gGateHits.ContainsKey('SCA001.TrifftNie'),
      'ein Gate ohne Treffer wird NICHT angelegt');

    Bericht := GateStatsReport;
    Assert.IsTrue(Pos('SCA001.Trifft', Bericht) > 0,
      'der Bericht nennt das Gate');
    Assert.IsTrue(Pos('2', Bericht) > 0,
      'samt Trefferzahl');
  finally
    FreeAndNil(gGateHits);
  end;
  Assert.IsNull(gGateHits, 'danach wieder aus');
end;

procedure TTestEngineApi.FatalScanException_StackAndMemoryOnly;
// Vertrag des zentralen Helfers: genau Stapel und Speicher sind fatal.
// Das alte Muster (nur 'on EStackExhausted do raise') faellt am ersten
// Assert - EOutOfMemory wurde dort verschluckt.
var
  E    : Exception;
  Seen : Boolean;
begin
  // Seen (Review-Runde 2026-11-14, m11): ohne den Merker liefe der Test
  // still gruen, wenn OutOfMemoryError gar nicht wuerfe.
  Seen := False;
  try
    OutOfMemoryError;
  except
    on X: EOutOfMemory do
    begin
      Seen := True;
      Assert.IsTrue(IsFatalScanException(X), 'EOutOfMemory ist fatal');
    end;
  end;
  Assert.IsTrue(Seen, 'OutOfMemoryError hat geworfen');
  E := EStackExhausted.Create('Test');
  try
    Assert.IsTrue(IsFatalScanException(E), 'EStackExhausted ist fatal');
  finally
    E.Free;
  end;
  E := EAbort.Create('Test');
  try
    Assert.IsFalse(IsFatalScanException(E),
      'EAbort hat eigene Durchreichen und faellt nicht unter den Helfer');
  finally
    E.Free;
  end;
  E := EAccessViolation.Create('Test');
  try
    Assert.IsFalse(IsFatalScanException(E), 'eine AV kostet nur ihre Datei');
  finally
    E.Free;
  end;
  E := Exception.Create('Test');
  try
    Assert.IsFalse(IsFatalScanException(E), 'gewoehnliche Ausnahme');
  finally
    E.Free;
  end;
  Assert.IsFalse(IsFatalScanException(nil), 'nil');
end;

procedure TTestEngineApi.FaultOom_InDetector_AbortsScan;
// Alt: RunAllDetectors buchte EOutOfMemory je Detektor als 'Detector X
// failed: EOutOfMemory' und der Scan lieferte ein Ergebnis - WillRaise rot.
begin
  GFaultAt := SCAN_FAULT_DETECTOR;
  GScanFaultHook := RaiseOomAtFaultPoint;
  try
    Assert.WillRaise(
      procedure
      var
        R : TScanResult;
      begin
        R := RunSingle(BUG_SRC, '');
        R.Free;   // nur erreicht, wenn der Scan NICHT abbricht
      end, EOutOfMemory, 'EOutOfMemory im Detektor bricht den Scan ab');
  finally
    GScanFaultHook := nil;
    GFaultAt := '';
  end;
end;

procedure TTestEngineApi.FaultOom_InPreIndex_AbortsScan;
// Alt: der Wrapper um DfmRepoIndex.Build verschluckte alles ausser
// EStackExhausted - der Index fiel still weg, der Scan lief weiter.
begin
  GFaultAt := SCAN_FAULT_INDEX_BUILD;
  GScanFaultHook := RaiseOomAtFaultPoint;
  try
    Assert.WillRaise(
      procedure
      var
        R : TScanResult;
      begin
        R := RunSingle(BUG_SRC, '');
        R.Free;
      end, EOutOfMemory, 'EOutOfMemory im Pre-Index bricht den Scan ab');
  finally
    GScanFaultHook := nil;
    GFaultAt := '';
  end;
end;

procedure TTestEngineApi.FaultOom_AtAstCacheAdd_AbortsScan;
// Alt: der Pre-Index-Wrapper verschluckte den Wurf aus Acquire, der Main-
// Loop parste die Datei erneut und buchte den zweiten Wurf als
// 'Lesefehler: EOutOfMemory' - ein Ergebnis statt eines Abbruchs.
begin
  GFaultAt := SCAN_FAULT_AST_CACHE_ADD;
  GScanFaultHook := RaiseOomAtFaultPoint;
  try
    Assert.WillRaise(
      procedure
      var
        R : TScanResult;
      begin
        R := RunSingle(BUG_SRC, '');
        R.Free;
      end, EOutOfMemory, 'EOutOfMemory beim Cache-Add bricht den Scan ab');
  finally
    GScanFaultHook := nil;
    GFaultAt := '';
  end;
end;

procedure TTestEngineApi.AstCacheAddFailure_DoesNotLeakTree;
// Alt: wirft FCache.Add, gehoert der frisch geparste Baum niemandem - je
// fehlgeschlagenem Acquire ein ganzer AST als Leck (hier ROUNDS Baeume,
// also ein Vielfaches von Held). Jetzt gibt Acquire ihn frei.
const
  ROUNDS = 5;
var
  Fn         : string;
  Cache      : TAstFileCache;
  Before     : Int64;
  Held       : Int64;
  AfterFails : Int64;
  i          : Integer;
begin
  Fn := TPath.Combine(FDir, 'BigUnit.pas');
  TFile.WriteAllText(Fn, BigUnitSource(400), TEncoding.UTF8);
  // Groesse EINES Baums: was ein erfolgreiches Acquire im Cache haelt.
  Cache := TAstFileCache.Create;
  try
    Before := AllocatedBytes;
    Assert.IsNotNull(Cache.Acquire(Fn), 'Kontrolle: die Datei parst');
    Held := AllocatedBytes - Before;
  finally
    Cache.Free;
  end;
  Assert.IsTrue(Held > 100000,
    Format('Baum gross genug fuer die Messung (%d Byte)', [Held]));
  GFaultAt := SCAN_FAULT_AST_CACHE_ADD;
  GScanFaultHook := RaiseOomAtFaultPoint;
  Cache := TAstFileCache.Create;
  try
    Before := AllocatedBytes;
    for i := 1 to ROUNDS do
      try
        Cache.Acquire(Fn);
        Assert.Fail('Acquire haette werfen muessen');
      except
        on EOutOfMemory do ;   // erwartet - der Baum muss trotzdem frei sein
      end;
    AfterFails := AllocatedBytes - Before;
  finally
    GScanFaultHook := nil;
    GFaultAt := '';
    Cache.Free;
  end;
  Assert.IsTrue(AfterFails < Held div 2,
    Format('%d fehlgeschlagene Acquire hinterliessen %d Byte (ein Baum: %d)',
      [ROUNDS, AfterFails, Held]));
end;

procedure TTestEngineApi.FaultOom_InParallelWorker_AbortsScan;
// Alt: der Task-Fang machte jede Ausnahme zum Text, der Haupt-Thread warf
// nach dem Merge eine gewoehnliche Exception (bzw. buchte einen
// Analyseabbruch-Fund) - WillRaise(EOutOfMemory) rot. Jetzt merkt der Task
// die Klasse, und der Haupt-Thread wirft VOR dem Merge die echte.
// gParallelDeclineReason leer = das Gate liess parallel laufen; sonst
// pruefte der Test nur den seriellen Weg (FaultOom_InDetector_AbortsScan).
var
  Files : TArray<string>;
begin
  Files := [TPath.Combine(FDir, 'ParA.pas'), TPath.Combine(FDir, 'ParB.pas')];
  TFile.WriteAllText(Files[0],
    StringReplace(BUG_SRC, 'SampleBug', 'ParA', []), TEncoding.UTF8);
  TFile.WriteAllText(Files[1],
    StringReplace(BUG_SRC, 'SampleBug', 'ParB', []), TEncoding.UTF8);
  GFaultAt := SCAN_FAULT_DETECTOR;
  GScanFaultHook := RaiseOomAtFaultPoint;
  try
    Assert.WillRaise(
      procedure
      var
        Req : TScanRequest;
        Ses : TAnalysisSession;
        R   : TScanResult;
      begin
        Req := TScanRequest.Init;
        Req.Scope           := ssFileList;
        Req.Files           := Files;
        Req.Parallel        := True;
        Req.ParallelWorkers := 2;
        Ses := TAnalysisSession.Create;
        try
          R := Ses.Run(Req);
          R.Free;   // nur erreicht, wenn der Scan NICHT abbricht
        finally
          Ses.Free;
        end;
      end, EOutOfMemory, 'EOutOfMemory im Parallel-Worker bricht den Scan ab');
  finally
    GScanFaultHook := nil;
    GFaultAt := '';
  end;
  Assert.AreEqual<string>('', gParallelDeclineReason,
    'der Parallel-Pfad lief: ' + gParallelDeclineReason);
end;

procedure TTestEngineApi.ThreadCreationFailure_IsFatalAndMemory;
var
  E    : Exception;
  Seen : Boolean;
begin
  E := EThread.CreateResFmt(@SThreadCreateError, ['Test']);
  try
    Assert.IsTrue(IsThreadCreationFailure(E), 'die Meldung von TThread.Create');
    Assert.IsTrue(IsFatalScanException(E), 'ist fatal (E4c)');
    Assert.IsTrue(IsMemoryExhaustion(E), 'und zaehlt als Speicher');
  finally
    E.Free;
  end;
  // Fehlbedienung eines Threads ist ein Programmfehler, kein Speicher-Abbruch.
  E := EThread.Create('Cannot call Start on a running or suspended thread');
  try
    Assert.IsFalse(IsThreadCreationFailure(E), 'anderer EThread-Text');
    Assert.IsFalse(IsFatalScanException(E), 'nicht fatal');
    Assert.IsFalse(IsMemoryExhaustion(E), 'kein Speicher');
  finally
    E.Free;
  end;
  // EOutOfMemory zaehlt wie bisher; eine gewoehnliche Ausnahme nicht.
  Seen := False;
  try
    OutOfMemoryError;
  except
    on X: EOutOfMemory do
    begin
      Seen := True;
      Assert.IsTrue(IsMemoryExhaustion(X), 'EOutOfMemory ist Speicher');
    end;
  end;
  Assert.IsTrue(Seen, 'OutOfMemoryError hat geworfen');
  E := Exception.Create('Test');
  try
    Assert.IsFalse(IsMemoryExhaustion(E), 'gewoehnliche Ausnahme');
  finally
    E.Free;
  end;
  Assert.IsFalse(IsMemoryExhaustion(nil), 'nil');
end;

procedure TTestEngineApi.FaultThreadCreation_AfterQueue_NoWorkerAfterAbort;
// Zwei Worker. Der Haken wirft NACH dem zweiten TTask.Run - der Task ist da
// schon eingereiht, wie in der RTL, wenn GrowWorkerPool scheitert. Erwartet:
//   * der Scan bricht mit der EThread ab, Originaltext und als Speicher
//     erkannt (kein Ergebnis, kein Analyseabbruch-Fund);
//   * beide eingereihten Worker laufen frueher oder spaeter an - der eine
//     ggf. erst nach dem Ruecksprung, dann findet er das Tor zu;
//   * NACH dem Ruecksprung kommt kein Worker mehr durchs Tor. Vorher (ohne
//     Tor) lief ein solcher Worker auf freigegebenen Slots, Kontext und Cache.
var
  Files         : TArray<string>;
  Raised        : Boolean;
  EnterAtReturn : Integer;
  SW            : TStopwatch;
begin
  Files := [TPath.Combine(FDir, 'ThrA.pas'), TPath.Combine(FDir, 'ThrB.pas'),
            TPath.Combine(FDir, 'ThrC.pas')];
  TFile.WriteAllText(Files[0],
    StringReplace(BUG_SRC, 'SampleBug', 'ThrA', []), TEncoding.UTF8);
  TFile.WriteAllText(Files[1],
    StringReplace(BUG_SRC, 'SampleBug', 'ThrB', []), TEncoding.UTF8);
  TFile.WriteAllText(Files[2],
    StringReplace(BUG_SRC, 'SampleBug', 'ThrC', []), TEncoding.UTF8);
  GQueuedCalls  := 0;
  GWorkerEnter  := 0;
  GWorkerReject := 0;
  Raised        := False;
  EnterAtReturn := -1;
  GScanFaultHook := ThreadErrorAfterSecondQueue;
  try
    try
      var Req := TScanRequest.Init;
      Req.Scope           := ssFileList;
      Req.Files           := Files;
      Req.Parallel        := True;
      Req.ParallelWorkers := 2;
      var Ses := TAnalysisSession.Create;
      try
        Ses.Run(Req).Free;   // nur erreicht, wenn der Scan NICHT abbricht
      finally
        Ses.Free;
      end;
    except
      on E: EThread do
      begin
        Raised := True;
        // Stand BEIM Ruecksprung - danach darf keiner mehr durchs Tor.
        EnterAtReturn := TInterlocked.CompareExchange(GWorkerEnter, 0, 0);
        Assert.IsTrue(IsThreadCreationFailure(E),
          'die EThread kommt mit ihrem Originaltext an: ' + E.Message);
        Assert.IsTrue(IsMemoryExhaustion(E), 'und zaehlt als Speicher');
      end;
    end;
    Assert.IsTrue(Raised,
      'eine gescheiterte Thread-Erzeugung bricht den Scan ab');
    // Beide Tasks sind eingereiht und laufen an - durchs Tor oder abgewiesen.
    SW := TStopwatch.StartNew;
    while (TInterlocked.CompareExchange(GWorkerEnter, 0, 0)
           + TInterlocked.CompareExchange(GWorkerReject, 0, 0) < 2)
          and (SW.ElapsedMilliseconds < 10000) do
      TThread.Sleep(10);
    Assert.AreEqual<Integer>(2, GWorkerEnter + GWorkerReject,
      'beide eingereihten Worker liefen an');
    Assert.AreEqual<Integer>(EnterAtReturn, GWorkerEnter,
      'nach dem Abbruch kam kein Worker mehr durchs Tor');
  finally
    GScanFaultHook := nil;
  end;
  Assert.AreEqual<string>('', gParallelDeclineReason,
    'der Parallel-Pfad lief: ' + gParallelDeclineReason);
end;

procedure TTestEngineApi.AcquireWithParserAddFailure_DoesNotLeakTree;
// Wie AstCacheAddFailure_DoesNotLeakTree, nur ueber AcquireWithParser (der
// Weg der Parallel-Worker seit E4): wirft FCache.Add, gibt der Cache den
// frisch geparsten Baum frei, statt ihn als Leck liegen zu lassen.
const
  ROUNDS = 5;
var
  Fn         : string;
  Cache      : TAstFileCache;
  Parser     : TParser2;
  Before     : Int64;
  Held       : Int64;
  AfterFails : Int64;
  Fails      : Integer;
  i          : Integer;
begin
  Fn := TPath.Combine(FDir, 'BigUnitWp.pas');
  TFile.WriteAllText(Fn, BigUnitSource(400), TEncoding.UTF8);
  Parser := TParser2.Create;
  try
    // Groesse EINES Baums: was ein erfolgreicher Aufruf im Cache haelt.
    Cache := TAstFileCache.Create;
    try
      Before := AllocatedBytes;
      Assert.IsNotNull(Cache.AcquireWithParser(Fn, Parser), 'Kontrolle: die Datei parst');
      Held := AllocatedBytes - Before;
    finally
      Cache.Free;
    end;
    Assert.IsTrue(Held > 100000,
      Format('Baum gross genug fuer die Messung (%d Byte)', [Held]));
    GFaultAt := SCAN_FAULT_AST_CACHE_ADD;
    GScanFaultHook := RaiseOomAtFaultPoint;
    Fails := 0;
    Cache := TAstFileCache.Create;
    try
      Before := AllocatedBytes;
      for i := 1 to ROUNDS do
        try
          Cache.AcquireWithParser(Fn, Parser);
          Assert.Fail('AcquireWithParser haette werfen muessen');
        except
          // Erwartet - der Baum muss trotzdem frei sein. Assert.Fail oben
          // ist keine EOutOfMemory und geht durch.
          on EOutOfMemory do Inc(Fails);
        end;
      AfterFails := AllocatedBytes - Before;
    finally
      GScanFaultHook := nil;
      GFaultAt := '';
      Cache.Free;
    end;
    Assert.AreEqual<Integer>(ROUNDS, Fails, 'jeder Aufruf warf EOutOfMemory');
    Assert.IsTrue(AfterFails < Held div 2,
      Format('%d fehlgeschlagene AcquireWithParser hinterliessen %d Byte (ein Baum: %d)',
        [ROUNDS, AfterFails, Held]));
  finally
    Parser.Free;
  end;
end;

procedure TTestEngineApi.MemoryCorruption_AvHighTargetIsFatal;
var
  Rec : System.TExceptionRecord;
  E   : EAccessViolation;
begin
  E := NewAvWithTarget(Rec, AV_TARGET_HIGH, 2);
  try
    Assert.IsTrue(IsMemoryCorruptionFault(E), 'AV auf hoher Adresse');
    Assert.IsTrue(IsFatalScanException(E), 'ist fatal (S2)');
    Assert.IsFalse(IsMemoryExhaustion(E),
      'aber KEIN Speicher-erschoepft-Fall (eigene Meldung)');
  finally
    E.Free;
  end;
  // Grenze: genau 64 KB gilt schon als Zeiger in den Adressraum.
  E := NewAvWithTarget(Rec, $10000, 2);
  try
    Assert.IsTrue(IsFatalScanException(E), '$10000 ist die erste hohe Adresse');
  finally
    E.Free;
  end;
end;

procedure TTestEngineApi.MemoryCorruption_AvNullRegionIsNotFatal;
const
  NULL_TARGETS : array[0..2] of NativeUInt = (0, 8, $FFF0);
var
  Rec    : System.TExceptionRecord;
  E      : EAccessViolation;
  Target : NativeUInt;
begin
  for Target in NULL_TARGETS do
  begin
    E := NewAvWithTarget(Rec, Target, 2);
    try
      Assert.IsFalse(IsMemoryCorruptionFault(E),
        Format('nil-Dereferenz ($%x) ist kein Speicherschaden', [Target]));
      Assert.IsFalse(IsFatalScanException(E),
        Format('nil-Dereferenz ($%x) kostet nur ihre Datei', [Target]));
    finally
      E.Free;
    end;
  end;
  // Satz mit zu wenigen Parametern: Ziel nicht ermittelbar -> konservativ.
  E := NewAvWithTarget(Rec, AV_TARGET_HIGH, 1);
  try
    Assert.IsFalse(IsFatalScanException(E), 'ohne Zieladresse nicht fatal');
  finally
    E.Free;
  end;
  // Selbst erzeugte AV ohne Satz (wie im Bestandstest).
  E := EAccessViolation.Create('Test');
  try
    Assert.IsFalse(IsMemoryCorruptionFault(E), 'ohne ExceptionRecord');
    Assert.IsFalse(IsFatalScanException(E), 'ohne ExceptionRecord nicht fatal');
  finally
    E.Free;
  end;
  Assert.IsFalse(IsMemoryCorruptionFault(nil), 'nil');
end;

procedure TTestEngineApi.MemoryCorruption_InvalidPointerAndPrivilegeAreFatal;
var
  E    : Exception;
  Seen : Boolean;
begin
  // Das vorgefertigte EInvalidPointer-Objekt der RTL (wie OutOfMemoryError
  // im E3-Test) - ein eigenes Exemplar gaebe EHeapException nie frei.
  Seen := False;
  try
    System.Error(reInvalidPtr);
  except
    on X: EInvalidPointer do
    begin
      Seen := True;
      Assert.IsTrue(IsMemoryCorruptionFault(X), 'EInvalidPointer');
      Assert.IsTrue(IsFatalScanException(X), 'EInvalidPointer ist fatal');
      Assert.IsFalse(IsMemoryExhaustion(X), 'kein Speicher-erschoepft-Fall');
    end;
  end;
  Assert.IsTrue(Seen, 'System.Error(reInvalidPtr) hat geworfen');
  E := EPrivilege.Create('Test');
  try
    Assert.IsTrue(IsMemoryCorruptionFault(E), 'EPrivilege');
    Assert.IsTrue(IsFatalScanException(E), 'EPrivilege ist fatal');
  finally
    E.Free;
  end;
end;

procedure TTestEngineApi.FaultAvHighTarget_InDetector_AbortsScan;
// Alt: RunAllDetectors buchte die AV als 'Detector X failed: ...'-Lesefehler
// und rechnete auf dem unbekannten Speicherzustand weiter - WillRaise rot.
begin
  GFaultAt := SCAN_FAULT_DETECTOR;
  GAvHookTarget := AV_TARGET_HIGH;
  GScanFaultHook := RaiseAvAtFaultPoint;
  try
    Assert.WillRaise(
      procedure
      var
        R : TScanResult;
      begin
        R := RunSingle(BUG_SRC, '');
        R.Free;   // nur erreicht, wenn der Scan NICHT abbricht
      end, EAccessViolation, 'AV auf hoher Adresse im Detektor bricht ab');
  finally
    GScanFaultHook := nil;
    GFaultAt := '';
    GAvHookTarget := 0;
  end;
end;

procedure TTestEngineApi.FaultAvNullTarget_InDetector_StaysReadError;
// Gegenprobe: eine nil-Dereferenz im Detektor bleibt, was sie war - ein
// Lesefehler-Fund der Datei, der Scan liefert ein Ergebnis.
var
  R     : TScanResult;
  F     : TLeakFinding;
  Found : Boolean;
begin
  GFaultAt := SCAN_FAULT_DETECTOR;
  GAvHookTarget := 8;
  GScanFaultHook := RaiseAvAtFaultPoint;
  try
    R := RunSingle(BUG_SRC, '');
  finally
    GScanFaultHook := nil;
    GFaultAt := '';
    GAvHookTarget := 0;
  end;
  try
    Assert.IsNotNull(R, 'der Scan liefert ein Ergebnis');
    Found := False;
    for F in R.Findings do
      if (F.Kind = fkFileReadError) and
         (Pos('EAccessViolation', F.MissingVar) > 0) then
        Found := True;
    Assert.IsTrue(Found, 'die AV steht als Lesefehler-Fund im Ergebnis');
  finally
    R.Free;
  end;
end;

{ TTestCrashFailFast }

procedure TTestCrashFailFast.CountsCode_OnlySystemErrorsWithoutStackOverflow;
begin
  Assert.IsTrue(FailFastCountsCode($C0000005), 'Zugriffsverletzung');
  Assert.IsTrue(FailFastCountsCode($C000001D), 'ungueltiger Befehl');
  Assert.IsTrue(FailFastCountsCode($C0000096), 'privilegierter Befehl');
  Assert.IsFalse(FailFastCountsCode($C00000FD), 'Stapelueberlauf nie');
  Assert.IsFalse(FailFastCountsCode($0EEDFADE), 'Delphi-raise nie');
  Assert.IsFalse(FailFastCountsCode($E06D7363), 'C++-Ausnahme (Kunden-Bit)');
  Assert.IsFalse(FailFastCountsCode($80000003), 'Haltepunkt (Warnung)');
  Assert.IsFalse(FailFastCountsCode($40010006), 'OutputDebugString (Info)');
  Assert.IsFalse(FailFastCountsCode(0), 'Erfolg');
end;

procedure TTestCrashFailFast.AvalancheStep_FiresAfterLimitWithinWindow;
var
  State : TFailFastAvalanche;
  I     : Integer;
begin
  State := Default(TFailFastAvalanche);
  for I := 1 to FAILFAST_AVALANCHE_LIMIT do
    Assert.IsFalse(FailFastAvalancheStep(State, 5000 + UInt64(I)),
      Format('Ausnahme %d von %d loest nicht aus', [I, FAILFAST_AVALANCHE_LIMIT]));
  // Noch im Fenster (erste Ausnahme bei 5001, Fenster 1000 ms).
  Assert.IsTrue(FailFastAvalancheStep(State,
    5001 + FAILFAST_AVALANCHE_WINDOW_MS - 1),
    'die erste Ausnahme ueber dem Limit im Fenster loest aus');
end;

procedure TTestCrashFailFast.AvalancheStep_NewWindowResetsCount;
var
  State : TFailFastAvalanche;
  I     : Integer;
begin
  State := Default(TFailFastAvalanche);
  for I := 1 to FAILFAST_AVALANCHE_LIMIT do
    FailFastAvalancheStep(State, 1000);
  // Genau eine Fensterlaenge spaeter: neues Fenster, Zaehler wieder 1.
  Assert.IsFalse(FailFastAvalancheStep(State,
    1000 + FAILFAST_AVALANCHE_WINDOW_MS), 'neues Fenster loest nicht aus');
  Assert.AreEqual<Integer>(1, State.Count, 'Zaehler neu begonnen');
  Assert.AreEqual<UInt64>(1000 + FAILFAST_AVALANCHE_WINDOW_MS,
    State.WindowStart, 'Fenster beginnt bei der neuen Ausnahme');
  // Eine Lawine ueber laengere Zeit, aber langsamer als das Limit: nie.
  State := Default(TFailFastAvalanche);
  for I := 1 to 10 * FAILFAST_AVALANCHE_LIMIT do
    Assert.IsFalse(FailFastAvalancheStep(State, UInt64(I) * 25),
      'je 25 ms eine Ausnahme bleibt unter 50 je Sekunde');
end;

procedure TTestCrashFailFast.HeapManagerFault_InsideMemoryManagerOnly;
var
  MM : TMemoryManagerEx;
begin
  GetMemoryManager(MM);
  Assert.IsTrue(IsHeapManagerFault(@MM.GetMem), 'Einsprung GetMem');
  Assert.IsTrue(IsHeapManagerFault(PByte(@MM.GetMem) + 4),
    'Befehl in GetMem (wie System.SysGetMem+$5E im Dump)');
  Assert.IsTrue(IsHeapManagerFault(PByte(@MM.FreeMem) + 4), 'in FreeMem');
  Assert.IsTrue(IsHeapManagerFault(PByte(@MM.ReallocMem) + 4), 'in ReallocMem');
  Assert.IsFalse(IsHeapManagerFault(@CrashDiagModuleBase),
    'eine Routine ausserhalb der Speicherverwaltung');
  Assert.IsFalse(IsHeapManagerFault(@TTestCrashFailFast.DisabledBy_SwitchValues),
    'eine Testmethode');
  Assert.IsFalse(IsHeapManagerFault(nil), 'nil');
end;

procedure TTestCrashFailFast.DisabledBy_SwitchValues;
begin
  Assert.IsTrue(FailFastDisabledBy('1'), '1');
  Assert.IsTrue(FailFastDisabledBy(' on '), 'on (getrimmt)');
  Assert.IsTrue(FailFastDisabledBy('TRUE'), 'TRUE');
  Assert.IsTrue(FailFastDisabledBy('ja'), 'ja');
  Assert.IsFalse(FailFastDisabledBy(''), 'leer = Handler aktiv');
  Assert.IsFalse(FailFastDisabledBy('0'), '0');
  Assert.IsFalse(FailFastDisabledBy('off'), 'off');
  Assert.IsFalse(FailFastDisabledBy('vielleicht'), 'unbekannt = aktiv');
end;

procedure TTestCrashFailFast.BuildLine_HeapAndAvalanche;
var
  Line : TFailFastLine;
  Len  : Integer;
  Text : AnsiString;
  Hex  : string;
  Mod2 : string;
begin
  Hex := IntToHex(UInt64($1234), SizeOf(Pointer) * 2);
  Len := FailFastBuildLine(FAILFAST_REASON_HEAP, $C0000005, 'SCA.CLI.exe',
    $1234, Line);
  SetString(Text, PAnsiChar(@Line[0]), Len);
  Assert.AreEqual<string>('SCA fail-fast: hardware exception inside the ' +
    'memory manager (NT status $C0000005 at SCA.CLI.exe+$' + Hex + '). ' +
    'Memory is corrupted; the process ends now and Windows Error Reporting ' +
    'writes the crash dump. Please report it.'#13#10, string(Text),
    'Ausloeser 1, vollstaendige Zeile');
  Len := FailFastBuildLine(FAILFAST_REASON_AVALANCHE, $C000001D, nil, 0, Line);
  SetString(Text, PAnsiChar(@Line[0]), Len);
  Assert.IsTrue(Pos('more than 50 hardware exceptions within 1000 ms on one ' +
    'thread (NT status $C000001D at ?+$', string(Text)) > 0,
    'Ausloeser 2, ohne Modul: ' + string(Text));
  Mod2 := 'M' + #$00FC + 'll.dll';
  Len := FailFastBuildLine(FAILFAST_REASON_HEAP, $C0000005, PWideChar(Mod2),
    0, Line);
  SetString(Text, PAnsiChar(@Line[0]), Len);
  Assert.IsTrue(Pos(' at M?ll.dll+$', string(Text)) > 0,
    'Nicht-ASCII wird ?: ' + string(Text));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestEngineApi);
  TDUnitX.RegisterTestFixture(TTestCrashFailFast);

end.
