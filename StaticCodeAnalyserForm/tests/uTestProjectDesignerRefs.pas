unit uTestProjectDesignerRefs;

// Tests fuer die Engine-Bruecke der Projektdatei-Familie (uProjectDesignerRefs):
// Regel -> Fundart, Schwere je Fund, SARIF-Variante, Selbst-Gating auf
// Profil und MinSeverity, Gruppen-Scan und Ignore-Liste.
// Die Regeln selbst prueft uTestProjectDesignerFacts (auch im FPC-Pruefstand);
// dieses Unit braucht uMethodd12/uSCAConsts und laeuft nur in Delphi.
// Fixtures: tests/fixtures/projectrefs (gen_fixtures.py).

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestProjectDesignerRefs = class
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure KindOfRule_Stage1Rules_Mapped;
    [Test] procedure Base_NoFindings;
    [Test] procedure A3Name_209_AtDprLine_Warning;
    [Test] procedure A1Frame_214WinsOver209;
    [Test] procedure A1Frame_214Off_209Stays;
    [Test] procedure A1Form_215WinsOver209;
    [Test] procedure A1Form_215Off_209Stays;
    [Test] procedure A2Extra_210_AtDprLine_Warning;
    [Test] procedure B1FrameDc_211HealsOnSave_IsHint;
    [Test] procedure B3Kind_211Disagrees_IsWarning;
    [Test] procedure B2Extra_212_IsHint;
    [Test] procedure KindGating_OnlyEnabledKindsEmitted;
    [Test] procedure MinSeverityWarning_DropsHealsOnSave;
    [Test] procedure Groupproj_EachMemberAnalysed;
    [Test] procedure NonDelphiProject_NoFindings;
    [Test] procedure IgnoredUnit_NoFindings;
    // --- Stufe 2: SCA213-217 ---
    [Test] procedure KindOfRule_Stage2Rules_Mapped;
    [Test] procedure C2_214_FrameUnitNotInProject;
    [Test] procedure C3_215_FormAncestorNotInProject;
    [Test] procedure C4DprojOnly_216_IsWarning;
    [Test] procedure C4DprOnly_216_IsHint;
    [Test] procedure C6_217_CreateFormForFrame;
    [Test] procedure ProjectPath_DoesNotReport213;
    [Test] procedure Detector213_C1Res_ReportsAtImplementation;
    [Test] procedure Detector213_Base_Silent;
    [Test] procedure Detector213_BinaryDfm_Reported;
  end;

implementation

uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.IOUtils,
  uMethodd12, uSCAConsts, uIgnoreList, uProjectDesignerFacts,
  uProjectDesignerRefs, uTestProjectDesignerFacts;

var
  GSavedKinds  : TFindingKinds;
  GSavedMinSev : TLeakSeverity;

function CaseProject(const ACase: string): string;
var
  Root : string;
begin
  Root := ProjectRefsFixtureRoot;
  Assert.IsTrue(Root <> '', 'tests/fixtures/projectrefs nicht gefunden');
  Result := Root + PathDelim + ACase + PathDelim + 'Project1.dproj';
end;

function Run(const ACase: string; AIgnore: TIgnoreList = nil): TObjectList<TLeakFinding>;
begin
  Result := TObjectList<TLeakFinding>.Create(True);
  TProjectDesignerRefsDetector.Detect(CaseProject(ACase), nil, Result, AIgnore);
end;

function CountKind(L: TObjectList<TLeakFinding>; AKind: TFindingKind): Integer;
var
  F : TLeakFinding;
begin
  Result := 0;
  for F in L do
    if F.Kind = AKind then Inc(Result);
end;

function OneOf(L: TObjectList<TLeakFinding>; AKind: TFindingKind): TLeakFinding;
var
  F : TLeakFinding;
begin
  Result := nil;
  Assert.AreEqual<Integer>(1, CountKind(L, AKind), 'genau ein Fund der Art');
  for F in L do
    if F.Kind = AKind then Exit(F);
end;

procedure CheckFinding(F: TLeakFinding; const AFile: string; ALine: Integer;
  ASev: TLeakSeverity; const AVariant: string);
begin
  Assert.AreEqual(AFile, ExtractFileName(F.FileName), 'Datei');
  Assert.AreEqual<Integer>(ALine, F.LineInt, 'Zeile');
  Assert.IsTrue(F.Severity = ASev, 'Schwere');
  Assert.AreEqual(AVariant, F.LeakVariant, 'Variante');
  // SARIF properties.variant liest FindingVariant, nicht LeakVariant direkt.
  Assert.AreEqual(AVariant, F.FindingVariant, 'FindingVariant');
end;

procedure TTestProjectDesignerRefs.Setup;
begin
  GSavedKinds := uSCAConsts.DetectorEnabledKinds;
  GSavedMinSev := uSCAConsts.DetectorMinSeverity;
  uSCAConsts.DetectorEnabledKinds := [];
  uSCAConsts.DetectorMinSeverity := lsHint;
end;

procedure TTestProjectDesignerRefs.TearDown;
begin
  uSCAConsts.DetectorEnabledKinds := GSavedKinds;
  uSCAConsts.DetectorMinSeverity := GSavedMinSev;
end;

procedure TTestProjectDesignerRefs.KindOfRule_Stage1Rules_Mapped;
var
  K : TFindingKind;
begin
  Assert.IsTrue(TProjectDesignerRefsDetector.KindOfRule(prDprEntry, K));
  Assert.IsTrue(K = fkDprFormRefMissing, '209');
  Assert.IsTrue(TProjectDesignerRefsDetector.KindOfRule(prDprSuperfluous, K));
  Assert.IsTrue(K = fkDprFormRefSuperfluous, '210');
  Assert.IsTrue(TProjectDesignerRefsDetector.KindOfRule(prDprojEntry, K));
  Assert.IsTrue(K = fkDprojDesignInfoMissing, '211');
  Assert.IsTrue(TProjectDesignerRefsDetector.KindOfRule(prDprojSuperfluous, K));
  Assert.IsTrue(K = fkDprojDesignInfoSuperfluous, '212');
  // Regel-ID = Ord + 1: SCA208 ist reserviert (fkUsesCanMoveToImpl).
  Assert.AreEqual<Integer>(208, Ord(fkDprFormRefMissing), 'SCA209 = Ord 208');
end;

procedure TTestProjectDesignerRefs.Base_NoFindings;
var
  L : TObjectList<TLeakFinding>;
begin
  L := Run('base');
  try
    Assert.AreEqual<Integer>(0, L.Count, 'konsistentes Projekt ohne Fund');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.A3Name_209_AtDprLine_Warning;
var
  L : TObjectList<TLeakFinding>;
  F : TLeakFinding;
begin
  // {FrameX: TFrame}: falscher Name, die Unit bleibt ein Frame - kein
  // SCA214, also steht SCA209 allein.
  L := Run('A3_name');
  try
    F := OneOf(L, fkDprFormRefMissing);
    CheckFinding(F, 'Project1.dpr', 6, lsWarning, F.LeakVariant);
    Assert.IsTrue(Pos('{Frame2: TFrame}', F.Message) > 0, F.Message);
    Assert.AreEqual<Integer>(0, CountKind(L, fkFrameUnitNotInProject), 'kein 214');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.A1Frame_214WinsOver209;
var
  L : TObjectList<TLeakFinding>;
begin
  // Frame-Unit ohne .dpr-Kommentar, Form1 bettet sie ein: SCA209 und
  // SCA214 stuenden auf derselben Zeile - SCA214 gewinnt (Nico 2026-12-11).
  L := Run('A1_frame');
  try
    CheckFinding(OneOf(L, fkFrameUnitNotInProject), 'Project1.dpr', 6,
      lsWarning, OneOf(L, fkFrameUnitNotInProject).LeakVariant);
    Assert.AreEqual<Integer>(0, CountKind(L, fkDprFormRefMissing), 'SCA209 entfaellt');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.A1Frame_214Off_209Stays;
var
  L : TObjectList<TLeakFinding>;
  F : TLeakFinding;
begin
  // Ist SCA214 im Profil aus, darf SCA209 nicht mitverschwinden.
  uSCAConsts.DetectorEnabledKinds := [fkDprFormRefMissing];
  L := Run('A1_frame');
  try
    F := OneOf(L, fkDprFormRefMissing);
    CheckFinding(F, 'Project1.dpr', 6, lsWarning, 'missing');
    Assert.IsTrue(Pos('{Frame2: TFrame}', F.Message) > 0, F.Message);
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.A1Form_215WinsOver209;
var
  L : TObjectList<TLeakFinding>;
begin
  // Vorfahren-Unit (Form5) ohne .dpr-Kommentar, Form6 erbt davon: SCA215
  // gewinnt wie SCA214 (Nico 2026-12-11).
  L := Run('A1_form');
  try
    CheckFinding(OneOf(L, fkFormAncestorNotInProject), 'Project1.dpr', 9,
      lsWarning, OneOf(L, fkFormAncestorNotInProject).LeakVariant);
    Assert.AreEqual<Integer>(0, CountKind(L, fkDprFormRefMissing), 'SCA209 entfaellt');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.A1Form_215Off_209Stays;
var
  L : TObjectList<TLeakFinding>;
  F : TLeakFinding;
begin
  // Ist SCA215 im Profil aus, darf SCA209 fuer Unit5 nicht mitverschwinden.
  uSCAConsts.DetectorEnabledKinds := [fkDprFormRefMissing];
  L := Run('A1_form');
  try
    F := OneOf(L, fkDprFormRefMissing);
    CheckFinding(F, 'Project1.dpr', 9, lsWarning, 'missing');
    Assert.IsTrue(Pos('{Form5}', F.Message) > 0, F.Message);
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.A2Extra_210_AtDprLine_Warning;
var
  L : TObjectList<TLeakFinding>;
begin
  L := Run('A2_extra');
  try
    CheckFinding(OneOf(L, fkDprFormRefSuperfluous), 'Project1.dpr', 8, lsWarning, '');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.B1FrameDc_211HealsOnSave_IsHint;
var
  L : TObjectList<TLeakFinding>;
begin
  L := Run('B1_frame_dc');
  try
    CheckFinding(OneOf(L, fkDprojDesignInfoMissing), 'Project1.dproj', 21, lsHint,
      'heals-on-save');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.B3Kind_211Disagrees_IsWarning;
var
  L : TObjectList<TLeakFinding>;
begin
  L := Run('B3_kind');
  try
    CheckFinding(OneOf(L, fkDprojDesignInfoMissing), 'Project1.dproj', 21, lsWarning,
      'disagrees');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.B2Extra_212_IsHint;
var
  L : TObjectList<TLeakFinding>;
begin
  L := Run('B2_extra');
  try
    CheckFinding(OneOf(L, fkDprojDesignInfoSuperfluous), 'Project1.dproj', 31, lsHint, '');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.KindGating_OnlyEnabledKindsEmitted;
var
  L : TObjectList<TLeakFinding>;
begin
  uSCAConsts.DetectorEnabledKinds := [fkDprojDesignInfoMissing];
  L := Run('A1_frame');
  try
    Assert.AreEqual<Integer>(0, CountKind(L, fkDprFormRefMissing),
      'abgewaehlte Regel meldet nicht');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.MinSeverityWarning_DropsHealsOnSave;
var
  L : TObjectList<TLeakFinding>;
begin
  uSCAConsts.DetectorMinSeverity := lsWarning;
  L := Run('B1_frame_dc');
  try
    Assert.AreEqual<Integer>(0, CountKind(L, fkDprojDesignInfoMissing),
      'Hint-Variante faellt unter die Schwelle');
  finally
    L.Free;
  end;
  L := Run('B3_kind');
  try
    Assert.AreEqual<Integer>(1, CountKind(L, fkDprojDesignInfoMissing),
      'Warning-Variante bleibt');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.Groupproj_EachMemberAnalysed;
var
  L       : TObjectList<TLeakFinding>;
  Members : TStringList;
begin
  Members := TStringList.Create;
  L := TObjectList<TLeakFinding>.Create(True);
  try
    Members.Add(CaseProject('A3_name'));
    Members.Add(CaseProject('B2_extra'));
    Members.Add(ChangeFileExt(CaseProject('base'), '.lpi'));
    TProjectDesignerRefsDetector.Detect(
      ExtractFilePath(ProjectRefsFixtureRoot) + 'Group.groupproj', Members, L);
    Assert.AreEqual<Integer>(1, CountKind(L, fkDprFormRefMissing), 'Member A3_name');
    Assert.AreEqual<Integer>(1, CountKind(L, fkDprojDesignInfoSuperfluous), 'Member B2_extra');
  finally
    L.Free;
    Members.Free;
  end;
end;

procedure TTestProjectDesignerRefs.NonDelphiProject_NoFindings;
var
  L : TObjectList<TLeakFinding>;
begin
  L := TObjectList<TLeakFinding>.Create(True);
  try
    TProjectDesignerRefsDetector.Detect(ChangeFileExt(CaseProject('A1_frame'), '.lpi'),
      nil, L);
    Assert.AreEqual<Integer>(0, L.Count, 'Lazarus-Pendant (C7) zurueckgestellt');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.IgnoredUnit_NoFindings;
var
  Ign : TIgnoreList;
  L   : TObjectList<TLeakFinding>;
  Cfg : string;
begin
  Cfg := TPath.Combine(TPath.GetTempPath, 'sca_projrefs_ignore.txt');
  TFile.WriteAllText(Cfg, 'Unit2.pas' + sLineBreak);
  Ign := TIgnoreList.Create;
  try
    // Die Fixtures liegen unter tests\ - der eingebaute Test-Filter wuerde
    // sonst jede Unit ausblenden und den Test aus falschem Grund gruen machen.
    Ign.SkipTests := False;
    Ign.LoadFromFile(Cfg);
    L := Run('A3_name', Ign);
    try
      Assert.AreEqual<Integer>(0, CountKind(L, fkDprFormRefMissing),
        'ignorierte Frame-Unit meldet nicht');
    finally
      L.Free;
    end;
  finally
    Ign.Free;
    System.SysUtils.DeleteFile(Cfg);
  end;
end;

// --- Stufe 2: SCA213-217 ----------------------------------------------------

procedure TTestProjectDesignerRefs.KindOfRule_Stage2Rules_Mapped;
var
  K : TFindingKind;
begin
  Assert.IsTrue(TProjectDesignerRefsDetector.KindOfRule(prResourceMissing, K));
  Assert.IsTrue(K = fkDfmResourceMissing, '213');
  Assert.IsTrue(TProjectDesignerRefsDetector.KindOfRule(prFrameUnit, K));
  Assert.IsTrue(K = fkFrameUnitNotInProject, '214');
  Assert.IsTrue(TProjectDesignerRefsDetector.KindOfRule(prAncestorUnit, K));
  Assert.IsTrue(K = fkFormAncestorNotInProject, '215');
  Assert.IsTrue(TProjectDesignerRefsDetector.KindOfRule(prUnitListMismatch, K));
  Assert.IsTrue(K = fkDprDprojUnitListMismatch, '216');
  Assert.IsTrue(TProjectDesignerRefsDetector.KindOfRule(prCreateForm, K));
  Assert.IsTrue(K = fkCreateFormMismatch, '217');
  Assert.AreEqual<Integer>(216, Ord(fkCreateFormMismatch), 'SCA217 = Ord 216');
end;

procedure TTestProjectDesignerRefs.C2_214_FrameUnitNotInProject;
var
  L : TObjectList<TLeakFinding>;
begin
  L := Run('C2_frame_out');
  try
    CheckFinding(OneOf(L, fkFrameUnitNotInProject), 'Project1.dpr', 5, lsWarning,
      'unit-missing');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.C3_215_FormAncestorNotInProject;
var
  L : TObjectList<TLeakFinding>;
begin
  L := Run('C3_ancestor_out');
  try
    CheckFinding(OneOf(L, fkFormAncestorNotInProject), 'Project1.dpr', 9, lsWarning,
      'unit-missing');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.C4DprojOnly_216_IsWarning;
var
  L : TObjectList<TLeakFinding>;
begin
  L := Run('C4_dproj_only');
  try
    CheckFinding(OneOf(L, fkDprDprojUnitListMismatch), 'Project1.dproj', 31, lsWarning,
      'only-in-dproj');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.C4DprOnly_216_IsHint;
var
  L : TObjectList<TLeakFinding>;
begin
  L := Run('C4_dpr_only');
  try
    CheckFinding(OneOf(L, fkDprDprojUnitListMismatch), 'Project1.dpr', 8, lsHint,
      'only-in-dpr');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.C6_217_CreateFormForFrame;
var
  L : TObjectList<TLeakFinding>;
  F : TLeakFinding;
begin
  L := Run('C6_frame_create');
  try
    F := OneOf(L, fkCreateFormMismatch);
    CheckFinding(F, 'Project1.dpr', 21, lsWarning, 'frame');
    Assert.IsTrue(KIND_META[F.Kind].FindingType = ftBug, 'Typ Bug');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.ProjectPath_DoesNotReport213;
var
  L : TObjectList<TLeakFinding>;
begin
  // SCA213 kommt aus dem Datei-Detektor (jeder Scan); der Projektpfad darf
  // ihn nicht ein zweites Mal melden.
  L := Run('C1_res');
  try
    Assert.AreEqual<Integer>(0, CountKind(L, fkDfmResourceMissing));
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.Detector213_C1Res_ReportsAtImplementation;
var
  L : TObjectList<TLeakFinding>;
  F : TLeakFinding;
begin
  L := TObjectList<TLeakFinding>.Create(True);
  try
    TDfmResourceMissingDetector.AnalyzeUnit(nil,
      ExtractFilePath(CaseProject('C1_res')) + 'Unit5.pas', L);
    F := OneOf(L, fkDfmResourceMissing);
    CheckFinding(F, 'Unit5.pas', 20, lsWarning, '');
    Assert.IsTrue(Pos('{$R *.dfm}', F.Message) > 0, F.Message);
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.Detector213_Base_Silent;
var
  L : TObjectList<TLeakFinding>;
  U : string;
begin
  L := TObjectList<TLeakFinding>.Create(True);
  try
    for U in TArray<string>.Create('Unit1.pas', 'Unit2.pas', 'Unit3.pas', 'Unit4.pas',
      'Unit5.pas', 'Unit6.pas') do
      TDfmResourceMissingDetector.AnalyzeUnit(nil,
        ExtractFilePath(CaseProject('base')) + U, L);
    Assert.AreEqual<Integer>(0, L.Count, 'alle Units binden ihre Formdatei ein');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerRefs.Detector213_BinaryDfm_Reported;
// Binaere DFM entsteht zur Laufzeit: .gitattributes normalisiert *.dfm auf
// CRLF und wuerde eine eingecheckte Binaerdatei zerstoeren.
const
  PAS_HEAD = 'unit UnitBin;'#13#10'interface'#13#10'uses Vcl.Forms;'#13#10 +
             'type'#13#10'  TFormBin = class(TForm)'#13#10'  end;'#13#10 +
             'implementation'#13#10;
var
  Dir, PasPath : string;
  Txt, Bin     : TMemoryStream;
  S            : TBytes;
  L            : TObjectList<TLeakFinding>;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'sca_projrefs_bin_' + IntToStr(Random(MaxInt)));
  TDirectory.CreateDirectory(Dir);
  Txt := TMemoryStream.Create;
  Bin := TMemoryStream.Create;
  L := TObjectList<TLeakFinding>.Create(True);
  try
    S := TEncoding.ASCII.GetBytes('object FormBin: TFormBin'#13#10 +
      '  Left = 0'#13#10'  Top = 0'#13#10'end'#13#10);
    Txt.WriteBuffer(S[0], Length(S));
    Txt.Position := 0;
    ObjectTextToBinary(Txt, Bin);
    Bin.SaveToFile(TPath.Combine(Dir, 'UnitBin.dfm'));
    PasPath := TPath.Combine(Dir, 'UnitBin.pas');
    TFile.WriteAllText(PasPath, PAS_HEAD + 'end.'#13#10);
    TDfmResourceMissingDetector.AnalyzeUnit(nil, PasPath, L);
    Assert.AreEqual<Integer>(1, CountKind(L, fkDfmResourceMissing), 'binaere DFM gelesen');
    L.Clear;
    // Zweites Paar unter eigenem Namen: der prozessweite Textcache soll
    // keine alte Fassung liefern koennen.
    Bin.SaveToFile(TPath.Combine(Dir, 'UnitBin2.dfm'));
    PasPath := TPath.Combine(Dir, 'UnitBin2.pas');
    TFile.WriteAllText(PasPath, PAS_HEAD + '{$R *.dfm}'#13#10'end.'#13#10);
    TDfmResourceMissingDetector.AnalyzeUnit(nil, PasPath, L);
    Assert.AreEqual<Integer>(0, CountKind(L, fkDfmResourceMissing), 'mit {$R *.dfm} still');
  finally
    L.Free;
    Bin.Free;
    Txt.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestProjectDesignerRefs);

end.
