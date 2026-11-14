unit uTestPreIndexSinglePass;

// E4 (Nico-Entscheid 2026-11-14, A' + M2): der Vorindex laeuft in EINEM
// Durchgang je Datei (TAnalyzeContext.BuildCrossUnitIndexes) statt in
// getrennten Builds je Index. Diese Fixture beweist die Inhaltsgleichheit:
// alter und neuer Weg im SELBEN Lauf auf denselben Dateien, verglichen ueber
// die Textauszuege der vier Indizes (DumpForTest) - auf Fixtures, die jede
// Builder-Regel und die Reihenfolge-Abhaengigkeit des SymbolRef-Index
// treffen, und auf den Quellen der Engine selbst. Dazu das Groessentor (M2),
// das Freigeben der Baeume und ein Ende-zu-Ende-Vergleich der Funde (alter
// Weg ueber den Testhaken GPreIndexLegacy).
//
// Was der Vergleich NICHT abdeckt: Dateien ueber MaxFileBytes - dort weicht
// der neue Weg ABSICHTLICH ab (M2, eigener Test).
//
// SCAN-LOG: die Engine-Laeufe schreiben und rotieren das Scan-Log in
// %APPDATA%\StaticCodeAnalyser - Setup lenkt APPDATA je Test um (wie
// uTestStaticFiles).

interface

uses
  DUnitX.TestFramework,
  Winapi.Windows,   // SetEnvironmentVariable (APPDATA-Umleitung) - VOR
                    // System.SysUtils, damit dessen gleichnamige Routinen
                    // (GetEnvironmentVariable u. a.) gewinnen
  System.SysUtils, System.Classes, System.Generics.Collections;

type
  [TestFixture]
  TTestPreIndexSinglePass = class
  private
    FDir        : string;
    // APPDATA-Umleitung (s. Unit-Kopf): Ziel, alter Wert, und ob Setup sie
    // gesetzt hat - nur dann stellt TearDown zurueck.
    FAppDataDir : string;
    FAppDataAlt : string;
    FAppDataSet : Boolean;
    function WriteFile(const AName, AText: string): string;
    // Die Fixture-Liste in fester Reihenfolge (s. Implementierung);
    // gehoert dem Aufrufer.
    function FixtureFiles: TStringList;
    procedure AssertSameDumps(AFiles: TStringList; const AWhat: string);
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;
    // Alter gegen neuen Weg, alle vier Indizes, auf den Fixtures.
    [Test] procedure Fixtures_SinglePassEqualsLegacy;
    // Dasselbe auf SCA.Engine\sources (rund 400 echte Units).
    [Test] procedure EngineSources_SinglePassEqualsLegacy;
    // Die eine Reihenfolge-Abhaengigkeit: ein bare Aufruf eines Members,
    // den erst eine SPAETERE Datei public deklariert, zaehlt trotzdem.
    [Test] procedure BareCallToLaterMember_IsIndexed;
    // M2: eine Datei ueber MaxFileBytes fehlt im neuen Weg in den Indizes
    // und im Cache; der alte Weg nahm sie auf.
    [Test] procedure OversizedFile_SkippedOnlyInSinglePass;
    // Baeume: Analyse-Dateien bleiben (unbegrenzt), reine Index-Dateien
    // werden nach dem Durchgang freigegeben.
    [Test] procedure Trees_KeptForAnalysisFiles_FreedForIndexOnly;
    // Ende zu Ende: dieselben Funde wie der alte Weg.
    [Test] procedure Scan_SinglePassFindingsEqualLegacy;
    // E4b (A'): das Budget behaelt die ERSTEN Analyse-Dateien, solange sie
    // passen - und danach keine mehr; 0 behaelt nichts.
    [Test] procedure Budget_KeepsOnlyTheFirstFilesThatFit;
    // Review m7: Budget und verschiedene Index-/Analyse-Listen zusammen -
    // reine Index-Dateien zaehlen nicht und bleiben nie, das Budget gilt
    // fuer die Analyse-Dateien in INDEX-Reihenfolge.
    [Test] procedure Budget_WithIndexOnlyFiles_CountsOnlyAnalysisFiles;
    // Standard je Bitbreite: 256 MB unter 32 Bit, unbegrenzt unter 64 Bit.
    [Test] procedure DefaultBudget_PerBitness;
    // Ende zu Ende mit Budget 0 - der Hauptlauf parst JEDE Datei neu,
    // seriell und parallel (AcquireWithParser): dieselben Funde.
    [Test] procedure Scan_BudgetZero_FindingsEqualLegacy_SerialAndParallel;
  end;

implementation

uses
  System.IOUtils,
  uSCAConsts, uMethodd12, uEngineApi,
  uStaticAnalyzer2,   // gParallelDeclineReason - lief der Parallelpfad wirklich?
  uAnalyzeContext, uAstFileCache,
  uDfmRepoIndex, uSymbolReferenceIndex, uTypeIndex, uInterfaceGuidIndex;

const
  APPDATA_VAR = 'APPDATA';

  // Form-Unit: Form-Klasse + globale Var (DfmRepo), Record/Enum/Alias
  // (TypeIndex), bare Aufruf LaterHelper (erst uLater deklariert ihn -
  // Reihenfolge!), dotted Aufrufe, Zuweisung, if/while-Bedingungen und
  // Argumente (SymbolRef).
  SRC_FORMA =
    'unit uFormA;'#13#10 +
    #13#10 +
    'interface'#13#10 +
    #13#10 +
    'uses'#13#10 +
    '  uObjB;'#13#10 +
    #13#10 +
    'type'#13#10 +
    '  TFormA = class(TForm)'#13#10 +
    '  private'#13#10 +
    '    FCaption2: string;'#13#10 +
    '  public'#13#10 +
    '    procedure DoIt;'#13#10 +
    '    property Caption2: string read FCaption2;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    '  TRecA = record'#13#10 +
    '    X: Integer;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    '  TColorA = (caRed, caBlue);'#13#10 +
    '  TAliasA = Integer;'#13#10 +
    #13#10 +
    'var'#13#10 +
    '  FormA: TFormA;'#13#10 +
    #13#10 +
    'implementation'#13#10 +
    #13#10 +
    'procedure TFormA.DoIt;'#13#10 +
    'var'#13#10 +
    '  O: TObjB;'#13#10 +
    'begin'#13#10 +
    '  LaterHelper;'#13#10 +
    '  O.Run;'#13#10 +
    '  FormA.Tag := O.Value;'#13#10 +
    '  if O.Flag then'#13#10 +
    '    ShowMessage(O.Summary(FormA.Caption2));'#13#10 +
    '  while O.Busy do'#13#10 +
    '    Inc(Counter);'#13#10 +
    '  WriteLn(''x.Name'');'#13#10 +
    'end;'#13#10 +
    #13#10 +
    'end.'#13#10;

  // Basisklasse mit public Members, Unterklasse (Elternkette), Record,
  // Interfaces mit GUID und Vorwaertsdeklaration, globale Var.
  SRC_OBJB =
    'unit uObjB;'#13#10 +
    #13#10 +
    'interface'#13#10 +
    #13#10 +
    'type'#13#10 +
    '  IFoo = interface;'#13#10 +
    #13#10 +
    '  IBar = interface'#13#10 +
    '    [''{11111111-2222-3333-4444-555555555555}'']'#13#10 +
    '    procedure Ping;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    '  IFoo = interface(IBar)'#13#10 +
    '    [''{AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE}'']'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    '  TBase = class'#13#10 +
    '  private'#13#10 +
    '    FValue: string;'#13#10 +
    '  public'#13#10 +
    '    function Run: Integer;'#13#10 +
    '    function Summary(const S: string): string;'#13#10 +
    '    function Flag: Boolean;'#13#10 +
    '    function Busy: Boolean;'#13#10 +
    '    property Value: string read FValue;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    '  TObjB = class(TBase)'#13#10 +
    '  published'#13#10 +
    '    procedure Click;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    '  TRecB = record'#13#10 +
    '    Y: Integer;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    'var'#13#10 +
    '  ObjB: TObjB;'#13#10 +
    #13#10 +
    'implementation'#13#10 +
    #13#10 +
    'function TBase.Run: Integer;'#13#10 +
    'begin'#13#10 +
    '  Result := 0;'#13#10 +
    'end;'#13#10 +
    #13#10 +
    'function TBase.Summary(const S: string): string;'#13#10 +
    'begin'#13#10 +
    '  Result := S;'#13#10 +
    'end;'#13#10 +
    #13#10 +
    'function TBase.Flag: Boolean;'#13#10 +
    'begin'#13#10 +
    '  Result := False;'#13#10 +
    'end;'#13#10 +
    #13#10 +
    'function TBase.Busy: Boolean;'#13#10 +
    'begin'#13#10 +
    '  Result := False;'#13#10 +
    'end;'#13#10 +
    #13#10 +
    'procedure TObjB.Click;'#13#10 +
    'begin'#13#10 +
    '  Run;'#13#10 +
    'end;'#13#10 +
    #13#10 +
    'end.'#13#10;

  // Homonyme: TObjB noch einmal (DfmRepo: mehrdeutig), TRecB als KLASSE
  // (TypeIndex: Kind-Kollision -> tkiUnknown), GUID von IBar doppelt.
  SRC_DUPE =
    'unit uDupe;'#13#10 +
    #13#10 +
    'interface'#13#10 +
    #13#10 +
    'type'#13#10 +
    '  TObjB = class'#13#10 +
    '  public'#13#10 +
    '    procedure Other;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    '  TRecB = class'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    '  IDup = interface'#13#10 +
    '    [''{11111111-2222-3333-4444-555555555555}'']'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    'implementation'#13#10 +
    #13#10 +
    'procedure TObjB.Other;'#13#10 +
    'begin'#13#10 +
    'end;'#13#10 +
    #13#10 +
    'end.'#13#10;

  // Deklariert LaterHelper public - NACH der Datei, die ihn bare aufruft
  // (uFormA ist sein EINZIGER Aufrufer). NeverCalled ruft niemand: SCA052
  // meldet es, LaterHelper nur dann, wenn der Index den bare Aufruf aus der
  // fruehen Datei verloren hat (Ende-zu-Ende-Vorbedingung).
  SRC_LATER =
    'unit uLater;'#13#10 +
    #13#10 +
    'interface'#13#10 +
    #13#10 +
    'type'#13#10 +
    '  TLater = class'#13#10 +
    '  public'#13#10 +
    '    procedure LaterHelper;'#13#10 +
    '    procedure NeverCalled;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    'implementation'#13#10 +
    #13#10 +
    'procedure TLater.LaterHelper;'#13#10 +
    'begin'#13#10 +
    'end;'#13#10 +
    #13#10 +
    'procedure TLater.NeverCalled;'#13#10 +
    'begin'#13#10 +
    'end;'#13#10 +
    #13#10 +
    'end.'#13#10;

  // Programmdatei: KEINE Unit (DfmRepo-Tor), existiert aber (SymbolRef-/
  // TypeIndex-Tor). Ruft LaterHelper bewusst NICHT - sonst haette die
  // Vorbedingung oben einen zweiten Aufrufer nach uLater.
  SRC_PROG =
    'program Prog;'#13#10 +
    #13#10 +
    'uses'#13#10 +
    '  uFormA in ''uFormA.pas'';'#13#10 +
    #13#10 +
    'type'#13#10 +
    '  TProgThing = class(TObject)'#13#10 +
    '  public'#13#10 +
    '    procedure Go;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    'procedure TProgThing.Go;'#13#10 +
    'begin'#13#10 +
    '  FormA.DoIt;'#13#10 +
    'end;'#13#10 +
    #13#10 +
    'begin'#13#10 +
    'end.'#13#10;

  // Header-Stub: interface-Methode ohne jeden Rumpf (DfmRepo S4).
  SRC_STUB =
    'unit uStub;'#13#10 +
    #13#10 +
    'interface'#13#10 +
    #13#10 +
    'type'#13#10 +
    '  TStubbed = class'#13#10 +
    '  public'#13#10 +
    '    procedure NeedsBody;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    'implementation'#13#10 +
    #13#10 +
    'end.'#13#10;

  // Kaputter Quelltext - wie ihn der Parser auch nimmt, beide Wege
  // muessen dasselbe daraus machen.
  SRC_BROKEN =
    'unit uBroken;'#13#10 +
    'interface'#13#10 +
    'type TX = class ( ;'#13#10 +
    'implementation'#13#10 +
    'procedure begin end end'#13#10;

  // Eine gewoehnliche Unit fuer den Groessentest.
  SRC_BIG_HEAD =
    'unit uBig;'#13#10 +
    #13#10 +
    'interface'#13#10 +
    #13#10 +
    'type'#13#10 +
    '  TBigOne = class'#13#10 +
    '  public'#13#10 +
    '    procedure Fat;'#13#10 +
    '  end;'#13#10 +
    #13#10 +
    'implementation'#13#10 +
    #13#10 +
    'procedure TBigOne.Fat;'#13#10 +
    'begin'#13#10;

type
  TIndexDumps = record
    Dfm  : string;
    Sym  : string;
    Typ  : string;
    Guid : string;
  end;

// Der alte Weg: getrennte Builds ueber einen gemeinsamen AST-Cache, wie
// ParseLeaks bis 2026-11-14 (BuildPreIndexesLegacy) - ohne Groessentor.
function LegacyDumps(AFiles: TStringList): TIndexDumps;
var
  Cache : TAstFileCache;
  D     : TDfmRepoIndex;
  S     : TSymbolReferenceIndex;
  T     : TTypeIndex;
  G     : TInterfaceGuidIndex;
begin
  Cache := TAstFileCache.Create;
  D := TDfmRepoIndex.Create;
  S := TSymbolReferenceIndex.Create;
  T := TTypeIndex.Create;
  G := TInterfaceGuidIndex.Create;
  try
    D.Build(AFiles, Cache);
    S.Build(AFiles, Cache);
    T.Build(AFiles, Cache);
    G.Build(AFiles);
    Result.Dfm  := D.DumpForTest;
    Result.Sym  := S.DumpForTest;
    Result.Typ  := T.DumpForTest;
    Result.Guid := G.DumpForTest;
  finally
    G.Free;
    T.Free;
    S.Free;
    D.Free;
    Cache.Free;
  end;
end;

// Ein Kontext wie in ParseLeaks, alle vier Indizes zugewiesen; MaxFileBytes
// aus dem Aufruf (ein frischer Kontext hat 0 - das Tor liesse nichts durch).
function NewSinglePassContext(AMaxFileBytes: Integer): TAnalyzeContext;
begin
  Result := TAnalyzeContext.Create;
  Result.SnapshotConfigFromGlobals;
  Result.Config.MaxFileBytes := AMaxFileBytes;
  Result.AstFileCache       := TAstFileCache.Create;
  Result.DfmRepoIndex       := TDfmRepoIndex.Create;
  Result.SymbolRefIndex     := TSymbolReferenceIndex.Create;
  Result.TypeIndex          := TTypeIndex.Create;
  Result.InterfaceGuidIndex := TInterfaceGuidIndex.Create;
end;

// Der neue Weg: ein Durchgang, Analyse-Liste = Index-Liste, unbegrenzt.
function SinglePassDumps(AFiles: TStringList): TIndexDumps;
var
  Ctx : TAnalyzeContext;
begin
  Ctx := NewSinglePassContext(MaxInt);
  try
    Ctx.BuildCrossUnitIndexes(AFiles, AFiles, -1);
    Ctx.InterfaceGuidIndex.Build(AFiles, Ctx.Config.MaxFileBytes);
    Assert.IsNotNull(Ctx.DfmRepoIndex, 'DfmRepoIndex darf nicht wegfallen');
    Assert.IsNotNull(Ctx.SymbolRefIndex, 'SymbolRefIndex darf nicht wegfallen');
    Assert.IsNotNull(Ctx.TypeIndex, 'TypeIndex darf nicht wegfallen');
    Result.Dfm  := Ctx.DfmRepoIndex.DumpForTest;
    Result.Sym  := Ctx.SymbolRefIndex.DumpForTest;
    Result.Typ  := Ctx.TypeIndex.DumpForTest;
    Result.Guid := Ctx.InterfaceGuidIndex.DumpForTest;
  finally
    Ctx.Free;   // gibt Indizes und Cache frei
  end;
end;

// Erste Zeile, in der sich zwei Auszuege unterscheiden - damit ein roter
// Test sagt, WO (ganze Auszuege waeren bei 400 Units unlesbar).
function FirstDiff(const A, B: string): string;
var
  LA, LB : TStringList;
  i      : Integer;
begin
  Result := '';
  LA := TStringList.Create;
  LB := TStringList.Create;
  try
    LA.Text := A;
    LB.Text := B;
    for i := 0 to LA.Count - 1 do
    begin
      if i >= LB.Count then
        Exit(Format('Zeile %d: alt "%s", neu fehlt', [i + 1, LA[i]]));
      if LA[i] <> LB[i] then
        Exit(Format('Zeile %d: alt "%s", neu "%s"', [i + 1, LA[i], LB[i]]));
    end;
    if LB.Count > LA.Count then
      Result := Format('Zeile %d: alt fehlt, neu "%s"',
        [LA.Count + 1, LB[LA.Count]]);
  finally
    LB.Free;
    LA.Free;
  end;
end;

// Kanonischer Text einer Fundliste fuer den Ende-zu-Ende-Vergleich - in
// Listenreihenfolge (der Hauptlauf geht in derselben Reihenfolge).
function FindingsText(AList: TObjectList<TLeakFinding>): string;
var
  SB : TStringBuilder;
  F  : TLeakFinding;
begin
  SB := TStringBuilder.Create;
  try
    for F in AList do
      SB.AppendFormat('%s|%s|%d|%s|%s', [F.FileName, F.LineNumber, Ord(F.Kind),
        F.MethodName, F.MissingVar]).AppendLine;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

// Gibt es einen Fund der Art AKind, dessen Meldung ASubText enthaelt?
function HasFinding(AList: TObjectList<TLeakFinding>; AKind: TFindingKind;
  const ASubText: string): Boolean;
var
  F : TLeakFinding;
begin
  Result := False;
  for F in AList do
    if (F.Kind = AKind) and (Pos(ASubText, F.MissingVar) > 0) then
      Exit(True);
end;

// Ende-zu-Ende-Vorbedingungen (Review m7): das Ergebnis haengt nachweislich
// an den Cross-Unit-Indizes - sonst faenge der Vergleich eine falsche
// Verdrahtung in ParseLeaks nicht.
//   * SCA198: IBar (uObjB) und IDup (uDupe) teilen eine GUID - GUID-Index.
//   * SCA052: TLater.NeverCalled ist tot, TLater.LaterHelper NICHT - sein
//     einziger Aufrufer ist der bare Aufruf in uFormA, VOR uLater gelesen.
//     Faellt der SymbolRef-Index oder seine Vormerkung aus, meldet SCA052
//     auch LaterHelper.
procedure AssertCrossUnitPreconditions(AList: TObjectList<TLeakFinding>);
begin
  Assert.IsTrue(HasFinding(AList, fkDuplicateInterfaceGuid, 'IBar'),
    'Vorbedingung: SCA198 fuer die geteilte GUID (GUID-Index)');
  Assert.IsTrue(HasFinding(AList, fkUnusedPublicMember, 'TLater.NeverCalled'),
    'Vorbedingung: SCA052 laeuft und meldet den toten Member');
  Assert.IsFalse(HasFinding(AList, fkUnusedPublicMember, 'TLater.LaterHelper'),
    'Vorbedingung: LaterHelper gilt dank SymbolRef-Index als benutzt');
end;

// Geschaetzte AST-Groesse einer Datei - dieselbe Rechnung wie das Budget.
function Est(const AFile: string): Int64;
begin
  Result := EstimatedAstBytes(TFile.GetSize(AFile));
end;

function RunFileList(const AFiles: TArray<string>;
  ALegacy: Boolean; AParallel: Boolean = False): TObjectList<TLeakFinding>;
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
begin
  GPreIndexLegacy := ALegacy;
  try
    Req := TScanRequest.Init;
    Req.Scope := ssFileList;
    Req.Files := AFiles;
    // SCA052 (UnusedPublicMember) ist fcLow - erst mit dieser Schwelle steht
    // der Cross-Unit-Fund der Vorbedingungen im Ergebnis.
    Req.MinConfidence := fcLow;
    if AParallel then
    begin
      Req.Parallel        := True;
      Req.ParallelWorkers := 2;
    end;
    Ses := TAnalysisSession.Create;
    try
      Res := Ses.Run(Req);
      try
        Result := Res.ReleaseFindings;
      finally
        Res.Free;
      end;
    finally
      Ses.Free;
    end;
  finally
    GPreIndexLegacy := False;
  end;
end;

{ TTestPreIndexSinglePass }

procedure TTestPreIndexSinglePass.Setup;
begin
  uSCAConsts.ResetEngineConfigDefaults;
  FDir := TPath.Combine(TPath.GetTempPath,
    'sca_preidx_' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  TDirectory.CreateDirectory(FDir);
  // Scan-Log umlenken (s. Unit-Kopf) - neben FDir, nicht darin.
  FAppDataDir := FDir + '_appdata';
  TDirectory.CreateDirectory(FAppDataDir);
  FAppDataAlt := GetEnvironmentVariable(APPDATA_VAR);
  FAppDataSet := SetEnvironmentVariable(APPDATA_VAR, PChar(FAppDataDir));
end;

procedure TTestPreIndexSinglePass.TearDown;
begin
  GPreIndexLegacy := False;
  GAstRetainBudgetOverride := -2;
  uSCAConsts.ResetEngineConfigDefaults;
  if FAppDataSet then
  begin
    if FAppDataAlt <> '' then
      SetEnvironmentVariable(APPDATA_VAR, PChar(FAppDataAlt))
    else
      SetEnvironmentVariable(APPDATA_VAR, nil);
    FAppDataSet := False;
  end;
  try
    if (FDir <> '') and TDirectory.Exists(FDir) then
      TDirectory.Delete(FDir, True);
    if (FAppDataDir <> '') and TDirectory.Exists(FAppDataDir) then
      TDirectory.Delete(FAppDataDir, True);
  // noinspection EmptyExcept
  // Aufraeumen ist Komfort - ein gesperrtes Log darf den Test nicht kippen.
  except
  end;
end;

function TTestPreIndexSinglePass.WriteFile(const AName, AText: string): string;
begin
  Result := TPath.Combine(FDir, AName);
  TFile.WriteAllText(Result, AText, TEncoding.UTF8);
end;

function TTestPreIndexSinglePass.FixtureFiles: TStringList;
// Reihenfolge zaehlt: uFormA ruft LaterHelper bare auf, BEVOR uLater ihn
// deklariert; Prog.dpr (keine Unit), eine fehlende, eine kaputte und eine
// leere Datei pruefen die Datei-Tore.
begin
  Result := TStringList.Create;
  Result.Add(WriteFile('uFormA.pas', SRC_FORMA));
  Result.Add(WriteFile('uObjB.pas', SRC_OBJB));
  Result.Add(WriteFile('uDupe.pas', SRC_DUPE));
  Result.Add(WriteFile('uLater.pas', SRC_LATER));
  Result.Add(WriteFile('Prog.dpr', SRC_PROG));
  Result.Add(WriteFile('uStub.pas', SRC_STUB));
  Result.Add(WriteFile('uBroken.pas', SRC_BROKEN));
  Result.Add(WriteFile('uEmpty.pas', ''));
  Result.Add(TPath.Combine(FDir, 'uMissing.pas'));   // nie angelegt
end;

procedure TTestPreIndexSinglePass.AssertSameDumps(AFiles: TStringList;
  const AWhat: string);
var
  Alt, Neu : TIndexDumps;
begin
  Alt := LegacyDumps(AFiles);
  Neu := SinglePassDumps(AFiles);
  Assert.IsTrue(Alt.Sym <> '', AWhat + ': der alte Weg fand Referenzen');
  Assert.AreEqual(Alt.Dfm, Neu.Dfm,
    AWhat + ', DfmRepoIndex: ' + FirstDiff(Alt.Dfm, Neu.Dfm));
  Assert.AreEqual(Alt.Sym, Neu.Sym,
    AWhat + ', SymbolRefIndex: ' + FirstDiff(Alt.Sym, Neu.Sym));
  Assert.AreEqual(Alt.Typ, Neu.Typ,
    AWhat + ', TypeIndex: ' + FirstDiff(Alt.Typ, Neu.Typ));
  Assert.AreEqual(Alt.Guid, Neu.Guid,
    AWhat + ', InterfaceGuidIndex: ' + FirstDiff(Alt.Guid, Neu.Guid));
end;

procedure TTestPreIndexSinglePass.Fixtures_SinglePassEqualsLegacy;
var
  Files : TStringList;
  Alt   : TIndexDumps;
begin
  Files := FixtureFiles;
  try
    AssertSameDumps(Files, 'Fixtures');
    // Vorbedingungen: die Fixtures treffen, was sie treffen sollen -
    // sonst waere die Gleichheit billig. Nachgerechnet an den Quelltexten
    // (Review M2): uDupe deklariert TObjB OHNE Elternliste NACH uObjB - der
    // TypeIndex entfernt die Kante tobjb=tbase dort ("letzte gewinnt"),
    // alt wie neu. Erhalten bleibt tforma=tform (nur uFormA). TRecB ist in
    // uObjB ein Record, in uDupe eine Klasse -> tkiUnknown (0).
    Alt := LegacyDumps(Files);
    Assert.IsTrue(Pos('ref laterhelper=', Alt.Sym) > 0,
      'Vorbedingung: der spaet deklarierte bare Aufruf ist im alten Index');
    Assert.IsTrue(Pos('ambig tobjb', Alt.Dfm) > 0,
      'Vorbedingung: TObjB ist mehrdeutig');
    Assert.IsTrue(Pos('var forma=', Alt.Dfm) > 0,
      'Vorbedingung: die Form-Variable ist erfasst');
    Assert.IsTrue(Pos('parent tforma=tform', Alt.Typ) > 0,
      'Vorbedingung: die Elternkante TFormA -> TForm ist erfasst');
    Assert.IsFalse(Pos('parent tobjb=', Alt.Typ) > 0,
      'Vorbedingung: die Kante von TObjB hat uDupe entfernt (letzte gewinnt)');
    Assert.IsTrue(Pos('kind trecb=0', Alt.Typ) > 0,
      'Vorbedingung: die Kind-Kollision Record/Klasse ergibt tkiUnknown');
    Assert.IsTrue(Pos('class tstubbed=', Alt.Dfm) > 0,
      'Vorbedingung: der Header-Stub ist als Klasse bekannt');
    Assert.IsFalse(Pos('decl tstubbed=', Alt.Dfm) > 0,
      'Vorbedingung: ... zaehlt aber nicht als sichtbare Deklaration (S4)');
    Assert.IsTrue(Pos('guid 11111111-2222-3333-4444-555555555555=', Alt.Guid) > 0,
      'Vorbedingung: die doppelte GUID ist erfasst');
  finally
    Files.Free;
  end;
end;

procedure TTestPreIndexSinglePass.EngineSources_SinglePassEqualsLegacy;
// Die Quellen der Engine als echter Korpus. Gesucht wird ab dem Ordner
// der Test-Exe aufwaerts (Output\Tests\<Plattform> <Konfiguration>\ liegt
// im Repo) - fehlt das Repo, ist das ein roter Test, kein stiller.
var
  Dir   : string;
  Files : TStringList;
  Arr   : TArray<string>;
  S     : string;
  i     : Integer;
begin
  Dir := ExtractFilePath(ParamStr(0));
  for i := 1 to 6 do
  begin
    if TDirectory.Exists(TPath.Combine(Dir, 'SCA.Engine\sources')) then
      Break;
    Dir := ExtractFilePath(ExcludeTrailingPathDelimiter(Dir));
  end;
  Dir := TPath.Combine(Dir, 'SCA.Engine\sources');
  Assert.IsTrue(TDirectory.Exists(Dir),
    'SCA.Engine\sources ab ' + ExtractFilePath(ParamStr(0)) + ' nicht gefunden');
  Arr := TDirectory.GetFiles(Dir, '*.pas', TSearchOption.soAllDirectories);
  TArray.Sort<string>(Arr);
  Files := TStringList.Create;
  try
    for S in Arr do
      Files.Add(S);
    Assert.IsTrue(Files.Count > 100,
      Format('Vorbedingung: ein echter Korpus (%d Units)', [Files.Count]));
    AssertSameDumps(Files, 'SCA.Engine\sources');
  finally
    Files.Free;
  end;
end;

procedure TTestPreIndexSinglePass.BareCallToLaterMember_IsIndexed;
var
  Files : TStringList;
  Ctx   : TAnalyzeContext;
  Later : string;
begin
  Files := TStringList.Create;
  Ctx := NewSinglePassContext(MaxInt);
  try
    Files.Add(WriteFile('uFormA.pas', SRC_FORMA));
    Later := WriteFile('uLater.pas', SRC_LATER);
    Files.Add(Later);
    Ctx.BuildCrossUnitIndexes(Files, Files, -1);
    Assert.IsTrue(Ctx.SymbolRefIndex.HasExternalRefs('laterhelper', Later),
      'LaterHelper wird aus uFormA bare gerufen - obwohl uLater ihn erst ' +
      'NACH uFormA public deklariert');
    Assert.IsFalse(Ctx.SymbolRefIndex.HasExternalRefs('inc', Later),
      'ein bare RTL-Aufruf ohne public Deklaration zaehlt nie');
  finally
    Ctx.Free;
    Files.Free;
  end;
end;

procedure TTestPreIndexSinglePass.OversizedFile_SkippedOnlyInSinglePass;
var
  Files : TStringList;
  Ctx   : TAnalyzeContext;
  Small : string;
  Big   : string;
  Body  : TStringBuilder;
  i     : Integer;
  Alt   : TIndexDumps;
begin
  Small := WriteFile('uObjB.pas', SRC_OBJB);
  Body := TStringBuilder.Create;
  try
    Body.Append(SRC_BIG_HEAD);
    for i := 1 to 400 do
      Body.Append('  Fat;'#13#10);
    Body.Append('end;'#13#10#13#10'end.'#13#10);
    Big := WriteFile('uBig.pas', Body.ToString);
  finally
    Body.Free;
  end;
  Assert.IsTrue(TFile.GetSize(Big) > TFile.GetSize(Small),
    'Vorbedingung: uBig ist groesser als uObjB');
  Files := TStringList.Create;
  // Tor genau zwischen den beiden Dateien.
  Ctx := NewSinglePassContext(Integer(TFile.GetSize(Small)));
  try
    Files.Add(Small);
    Files.Add(Big);
    Ctx.BuildCrossUnitIndexes(Files, Files, -1);
    Assert.AreEqual<Integer>(Ord(tkiUnknown), Ord(Ctx.TypeIndex.TypeKindOf('tbigone')),
      'die Datei ueber dem Tor ist nicht im Index');
    Assert.AreEqual<Integer>(Ord(tkiClass), Ord(Ctx.TypeIndex.TypeKindOf('tobjb')),
      'die Datei unter dem Tor ist im Index');
    Assert.AreEqual<Integer>(1, Ctx.AstFileCache.Count,
      'nur der Baum der kleinen Datei liegt im Cache');
    // Der alte Weg kannte kein Tor - das ist die beabsichtigte Abweichung.
    Alt := LegacyDumps(Files);
    Assert.IsTrue(Pos('kind tbigone=', Alt.Typ) > 0,
      'der alte Weg nahm die grosse Datei auf');
  finally
    Ctx.Free;
    Files.Free;
  end;
end;

procedure TTestPreIndexSinglePass.Trees_KeptForAnalysisFiles_FreedForIndexOnly;
var
  IndexFiles    : TStringList;
  AnalysisFiles : TStringList;
  Ctx           : TAnalyzeContext;
begin
  IndexFiles    := TStringList.Create;
  AnalysisFiles := TStringList.Create;
  Ctx := NewSinglePassContext(MaxInt);
  try
    IndexFiles.Add(WriteFile('uFormA.pas', SRC_FORMA));
    IndexFiles.Add(WriteFile('uObjB.pas', SRC_OBJB));
    IndexFiles.Add(WriteFile('uLater.pas', SRC_LATER));
    // Einzeldatei mit Projekt-Index: nur uObjB wird analysiert.
    AnalysisFiles.Add(IndexFiles[1]);
    Ctx.BuildCrossUnitIndexes(IndexFiles, AnalysisFiles, -1);
    Assert.AreEqual<Integer>(1, Ctx.AstFileCache.Count,
      'nur der Baum der Analyse-Datei bleibt - die anderen liest niemand mehr');
    Assert.IsTrue(Ctx.SymbolRefIndex.HasExternalRefs('laterhelper', IndexFiles[2]),
      'der Index kennt trotzdem alle drei Dateien');
  finally
    Ctx.Free;
    AnalysisFiles.Free;
    IndexFiles.Free;
  end;
  // Analyse-Liste = Index-Liste: alle geparsten Baeume bleiben (ohne Budget).
  IndexFiles := TStringList.Create;
  Ctx := NewSinglePassContext(MaxInt);
  try
    IndexFiles.Add(TPath.Combine(FDir, 'uFormA.pas'));
    IndexFiles.Add(TPath.Combine(FDir, 'uObjB.pas'));
    IndexFiles.Add(TPath.Combine(FDir, 'uLater.pas'));
    Ctx.BuildCrossUnitIndexes(IndexFiles, IndexFiles, -1);
    Assert.AreEqual<Integer>(3, Ctx.AstFileCache.Count,
      'ohne Budget bleiben alle Analyse-Baeume fuer den Hauptlauf');
  finally
    Ctx.Free;
    IndexFiles.Free;
  end;
end;

procedure TTestPreIndexSinglePass.Scan_SinglePassFindingsEqualLegacy;
var
  Files : TStringList;
  Arr   : TArray<string>;
  Alt   : TObjectList<TLeakFinding>;
  Neu   : TObjectList<TLeakFinding>;
  i     : Integer;
begin
  Files := FixtureFiles;
  try
    // Ohne die fehlende Datei: ssFileList meldet sie, das ist nicht der
    // Gegenstand. Prog.dpr bleibt drin (Analyse-Liste = Index-Liste).
    SetLength(Arr, Files.Count - 1);
    for i := 0 to Files.Count - 2 do
      Arr[i] := Files[i];
  finally
    Files.Free;
  end;
  Alt := RunFileList(Arr, True);
  try
    Neu := RunFileList(Arr, False);
    try
      Assert.IsTrue(Alt.Count > 0, 'Vorbedingung: die Fixtures haben Funde');
      AssertCrossUnitPreconditions(Alt);
      Assert.AreEqual(FindingsText(Alt), FindingsText(Neu),
        'dieselben Funde in derselben Reihenfolge: ' +
        FirstDiff(FindingsText(Alt), FindingsText(Neu)));
    finally
      Neu.Free;
    end;
  finally
    Alt.Free;
  end;
end;

procedure TTestPreIndexSinglePass.Budget_KeepsOnlyTheFirstFilesThatFit;
// A klein, B gross, C klein. Ein Budget fuer A + C behaelt NUR A: an B
// endet das Budget, und danach wird nichts mehr behalten (die ersten
// Dateien, nicht die kleinsten - der Hauptlauf geht in Listenreihenfolge
// und trifft die behaltenen zuerst). Welche Baeume im Cache liegen, zeigt
// Evict: nur ein vorhandener Eintrag senkt Count.
var
  Files   : TStringList;
  Ctx     : TAnalyzeContext;
  A, B, C : string;
  Body    : TStringBuilder;
  i       : Integer;
begin
  A := WriteFile('uLater.pas', SRC_LATER);
  Body := TStringBuilder.Create;
  try
    Body.Append(SRC_BIG_HEAD);
    for i := 1 to 400 do
      Body.Append('  Fat;'#13#10);
    Body.Append('end;'#13#10#13#10'end.'#13#10);
    B := WriteFile('uBig.pas', Body.ToString);
  finally
    Body.Free;
  end;
  C := WriteFile('uStub.pas', SRC_STUB);
  Assert.IsTrue(Est(B) > Est(C), 'Vorbedingung: B ist groesser als C');
  Files := TStringList.Create;
  try
    Files.Add(A);
    Files.Add(B);
    Files.Add(C);

    Ctx := NewSinglePassContext(MaxInt);
    try
      Ctx.BuildCrossUnitIndexes(Files, Files, Est(A) + Est(C));
      Assert.AreEqual<Integer>(1, Ctx.AstFileCache.Count,
        'an B endet das Budget - C passte noch, wird aber nicht behalten');
      Ctx.AstFileCache.Evict(A);
      Assert.AreEqual<Integer>(0, Ctx.AstFileCache.Count, 'behalten war A');
    finally
      Ctx.Free;
    end;

    Ctx := NewSinglePassContext(MaxInt);
    try
      Ctx.BuildCrossUnitIndexes(Files, Files, Est(A) + Est(B));
      Assert.AreEqual<Integer>(2, Ctx.AstFileCache.Count, 'A und B passen');
      Ctx.AstFileCache.Evict(A);
      Ctx.AstFileCache.Evict(B);
      Assert.AreEqual<Integer>(0, Ctx.AstFileCache.Count, 'behalten waren A und B');
    finally
      Ctx.Free;
    end;

    Ctx := NewSinglePassContext(MaxInt);
    try
      Ctx.BuildCrossUnitIndexes(Files, Files, 0);
      Assert.AreEqual<Integer>(0, Ctx.AstFileCache.Count, 'Budget 0 behaelt nichts');
      Assert.AreEqual<Integer>(Ord(tkiClass), Ord(Ctx.TypeIndex.TypeKindOf('tbigone')),
        'der Index ist trotzdem vollstaendig');
    finally
      Ctx.Free;
    end;
  finally
    Files.Free;
  end;
end;

procedure TTestPreIndexSinglePass.Budget_WithIndexOnlyFiles_CountsOnlyAnalysisFiles;
// Index A (klein, nur Index), B (gross), C (klein); analysiert werden B und C
// - eine EIGENE Liste, wie beim Einzeldatei-/Index-Wurzel-Scan.
//   * Budget = Est(B): B passt genau, an C endet das Budget, A bleibt nie
//     (niemand liest den Baum einer reinen Index-Datei).
//   * Budget knapp unter Est(B): schon B passt nicht - nichts bleibt, auch
//     nicht das kleine A.
var
  IndexFiles    : TStringList;
  AnalysisFiles : TStringList;
  Ctx           : TAnalyzeContext;
  A, B, C       : string;
  Body          : TStringBuilder;
  i             : Integer;
begin
  A := WriteFile('uLater.pas', SRC_LATER);
  Body := TStringBuilder.Create;
  try
    Body.Append(SRC_BIG_HEAD);
    for i := 1 to 400 do
      Body.Append('  Fat;'#13#10);
    Body.Append('end;'#13#10#13#10'end.'#13#10);
    B := WriteFile('uBig.pas', Body.ToString);
  finally
    Body.Free;
  end;
  C := WriteFile('uStub.pas', SRC_STUB);
  IndexFiles    := TStringList.Create;
  AnalysisFiles := TStringList.Create;
  try
    IndexFiles.Add(A);
    IndexFiles.Add(B);
    IndexFiles.Add(C);
    AnalysisFiles.Add(B);
    AnalysisFiles.Add(C);

    Ctx := NewSinglePassContext(MaxInt);
    try
      Ctx.BuildCrossUnitIndexes(IndexFiles, AnalysisFiles, Est(B));
      Assert.AreEqual<Integer>(1, Ctx.AstFileCache.Count,
        'nur B: A ist reine Index-Datei, an C endet das Budget');
      Ctx.AstFileCache.Evict(B);
      Assert.AreEqual<Integer>(0, Ctx.AstFileCache.Count, 'behalten war B');
      Assert.AreEqual<Integer>(Ord(tkiClass), Ord(Ctx.TypeIndex.TypeKindOf('tlater')),
        'die reine Index-Datei ist trotzdem im Index');
    finally
      Ctx.Free;
    end;

    Ctx := NewSinglePassContext(MaxInt);
    try
      Ctx.BuildCrossUnitIndexes(IndexFiles, AnalysisFiles, Est(B) - 1);
      Assert.AreEqual<Integer>(0, Ctx.AstFileCache.Count,
        'B passt nicht mehr - nichts bleibt, auch nicht das kleine A');
    finally
      Ctx.Free;
    end;
  finally
    AnalysisFiles.Free;
    IndexFiles.Free;
  end;
end;

procedure TTestPreIndexSinglePass.DefaultBudget_PerBitness;
begin
  GAstRetainBudgetOverride := -2;
  {$IFDEF CPU32BITS}
  Assert.AreEqual<Int64>(AST_RETAIN_BUDGET_32, DefaultAstRetainBudget,
    '32 Bit: 256 MB (E4b)');
  Assert.AreEqual<Int64>(Int64(256) * 1024 * 1024, AST_RETAIN_BUDGET_32);
  {$ELSE}
  Assert.AreEqual<Int64>(-1, DefaultAstRetainBudget,
    '64 Bit: unbegrenzt - alle Analyse-Baeume bleiben wie bisher');
  {$ENDIF}
  GAstRetainBudgetOverride := 0;
  try
    Assert.AreEqual<Int64>(0, DefaultAstRetainBudget, 'der Testhaken wirkt');
  finally
    GAstRetainBudgetOverride := -2;
  end;
end;

procedure TTestPreIndexSinglePass.Scan_BudgetZero_FindingsEqualLegacy_SerialAndParallel;
// Budget 0 = der 32-Bit-Weg fuer jede Datei: der Vorindex gibt jeden Baum
// frei, der Hauptlauf parst neu - seriell ueber Acquire (Cache-Parser),
// parallel ueber AcquireWithParser (Worker-Parser, ausserhalb des Locks).
// Beides muss dieselben Funde liefern wie der alte Weg, der jeden Baum
// behielt.
var
  Files : TStringList;
  Arr   : TArray<string>;
  Alt   : TObjectList<TLeakFinding>;
  Neu   : TObjectList<TLeakFinding>;
  Par   : TObjectList<TLeakFinding>;
  i     : Integer;
begin
  Files := FixtureFiles;
  try
    SetLength(Arr, Files.Count - 1);   // ohne die fehlende Datei
    for i := 0 to Files.Count - 2 do
      Arr[i] := Files[i];
  finally
    Files.Free;
  end;
  Alt := RunFileList(Arr, True);
  try
    GAstRetainBudgetOverride := 0;
    try
      Neu := RunFileList(Arr, False);
      try
        Assert.IsTrue(Alt.Count > 0, 'Vorbedingung: die Fixtures haben Funde');
        AssertCrossUnitPreconditions(Alt);
        Assert.AreEqual(FindingsText(Alt), FindingsText(Neu),
          'seriell, Budget 0: ' + FirstDiff(FindingsText(Alt), FindingsText(Neu)));
      finally
        Neu.Free;
      end;
      Par := RunFileList(Arr, False, True);
      try
        Assert.AreEqual<string>('', gParallelDeclineReason,
          'der Parallelpfad lief: ' + gParallelDeclineReason);
        Assert.AreEqual(FindingsText(Alt), FindingsText(Par),
          'parallel, Budget 0: ' + FirstDiff(FindingsText(Alt), FindingsText(Par)));
      finally
        Par.Free;
      end;
    finally
      GAstRetainBudgetOverride := -2;
    end;
  finally
    Alt.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestPreIndexSinglePass);

end.
