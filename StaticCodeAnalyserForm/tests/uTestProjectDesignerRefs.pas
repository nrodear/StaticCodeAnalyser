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
    [Test] procedure A1Frame_209_AtDprLine_Warning;
    [Test] procedure A2Extra_210_AtDprLine_Warning;
    [Test] procedure B1FrameDc_211HealsOnSave_IsHint;
    [Test] procedure B3Kind_211Disagrees_IsWarning;
    [Test] procedure B2Extra_212_IsHint;
    [Test] procedure KindGating_OnlyEnabledKindsEmitted;
    [Test] procedure MinSeverityWarning_DropsHealsOnSave;
    [Test] procedure Groupproj_EachMemberAnalysed;
    [Test] procedure NonDelphiProject_NoFindings;
    [Test] procedure IgnoredUnit_NoFindings;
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
  Assert.AreEqual<Integer>(ALine, F.Line, 'Zeile');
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

procedure TTestProjectDesignerRefs.A1Frame_209_AtDprLine_Warning;
var
  L : TObjectList<TLeakFinding>;
  F : TLeakFinding;
begin
  L := Run('A1_frame');
  try
    F := OneOf(L, fkDprFormRefMissing);
    CheckFinding(F, 'Project1.dpr', 6, lsWarning, 'missing');
    Assert.IsTrue(Pos('{Frame2: TFrame}', F.Message) > 0, F.Message);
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
    Members.Add(CaseProject('A1_frame'));
    Members.Add(CaseProject('B2_extra'));
    Members.Add(ChangeFileExt(CaseProject('base'), '.lpi'));
    TProjectDesignerRefsDetector.Detect(
      ExtractFilePath(ProjectRefsFixtureRoot) + 'Group.groupproj', Members, L);
    Assert.AreEqual<Integer>(1, CountKind(L, fkDprFormRefMissing), 'Member A1_frame');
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
    L := Run('A1_frame', Ign);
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

initialization
  TDUnitX.RegisterTestFixture(TTestProjectDesignerRefs);

end.
