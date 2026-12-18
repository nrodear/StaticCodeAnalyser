unit uTestBulbLineMap;

// Tests fuer uBulbLineMap: welche Zeile eine Gluehbirne bekommt ("immer
// an", E2) und in welcher Farbe (E1, Schema der Fundmarken) - Entscheide
// Nico 2026-12-18.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestBulbLineMap = class
  public
    [Test] procedure Rank_ErrorBeatsWarningBeatsHint;
    [Test] procedure CompilerNumber_LetterGivesSeverity;
    [Test] procedure Note_KeepsStrongerSeverity;
    [Test] procedure Note_IgnoresLineBelowOne;
    [Test] procedure Build_OnlyProbedFindingsAndMessages;
    [Test] procedure Build_StrongestPerLine_FindingAndMessage;
    [Test] procedure Build_NilProbes_Empty;
    [Test] procedure Changed_NewGoneAndRecolouredLines;
    [Test] procedure Changed_NilMapsCountAsEmpty;
    [Test] procedure CaretSeverity_PrefersHelpedOverStronger;
    [Test] procedure CaretSeverity_NoProbeAnswer_StrongestOfAll;
    [Test] procedure CaretSeverity_StaleMessageIgnored;
    [Test] procedure FillColor_SchemeAccentOrDefault;
    [Test] procedure Combine_SpotAndMap;
  end;

implementation

uses
  System.SysUtils, System.UITypes,
  uMethodd12, uSCAConsts, uAnalyserTypes, uAnalyserTheme,
  uCompilerMessageParse, uFindingActions, uBulbLineMap;

const
  DEFAULT_YELLOW = TColor($0040C8FF);

function MakeFinding(ALine: Integer; AKind: TFindingKind;
  ASeverity: TLeakSeverity): TLeakFinding;
begin
  Result := TLeakFinding.Create;
  Result.FileName   := 'C:\p\uA.pas';
  Result.LineNumber := IntToStr(ALine);
  Result.Kind       := AKind;
  Result.Severity   := ASeverity;
end;

function MakeMsg(ALine: Integer; const ANumber: string): TCompilerMessage;
begin
  Result := Default(TCompilerMessage);
  Result.FileName := 'uA.pas';
  Result.Line     := ALine;
  Result.Number   := ANumber;
end;

function MakeRef(const ANumber: string; AStale: Boolean): TCompilerMessageRef;
begin
  Result := Default(TCompilerMessageRef);
  Result.FileName := 'C:\p\uA.pas';
  Result.Line     := 5;
  Result.Number   := ANumber;
  Result.Stale    := AStale;
end;

procedure FreeAll(const AFindings: array of TLeakFinding);
var
  F : TLeakFinding;
begin
  for F in AFindings do
    F.Free;
end;

procedure TTestBulbLineMap.Rank_ErrorBeatsWarningBeatsHint;
begin
  Assert.IsTrue(BulbSeverityRank(fsError) > BulbSeverityRank(fsWarning));
  Assert.IsTrue(BulbSeverityRank(fsWarning) > BulbSeverityRank(fsHint));
  Assert.IsTrue(BulbSeverityRank(fsHint) > BulbSeverityRank(fsUnknown));
  Assert.AreEqual<Integer>(0, BulbSeverityRank(fsFileError), 'Lesefehler: keine Farbe');
  Assert.IsTrue(StrongerBulbSeverity(fsHint, fsError) = fsError);
  Assert.IsTrue(StrongerBulbSeverity(fsWarning, fsHint) = fsWarning);
  Assert.IsTrue(StrongerBulbSeverity(fsUnknown, fsHint) = fsHint);
end;

procedure TTestBulbLineMap.CompilerNumber_LetterGivesSeverity;
begin
  Assert.IsTrue(CompilerNumberSeverity('E2003') = fsError);
  Assert.IsTrue(CompilerNumberSeverity('F2613') = fsError);
  Assert.IsTrue(CompilerNumberSeverity('W1000') = fsWarning);
  Assert.IsTrue(CompilerNumberSeverity('h2443') = fsHint, 'Gross/Klein egal');
  Assert.IsTrue(CompilerNumberSeverity('X1') = fsUnknown);
  Assert.IsTrue(CompilerNumberSeverity('') = fsUnknown);
end;

procedure TTestBulbLineMap.Note_KeepsStrongerSeverity;
var
  M : TBulbLineMap;
  S : TFindingSeverity;
begin
  M := TBulbLineMap.Create;
  try
    M.Note(7, fsHint);
    M.Note(7, fsError);
    M.Note(7, fsWarning);
    Assert.IsTrue(M.TryGet(7, S));
    Assert.IsTrue(S = fsError, 'die staerkste bleibt');
    Assert.AreEqual<Integer>(1, M.Count);
    Assert.IsFalse(M.Contains(8));
  finally
    M.Free;
  end;
end;

procedure TTestBulbLineMap.Note_IgnoresLineBelowOne;
var
  M : TBulbLineMap;
begin
  M := TBulbLineMap.Create;
  try
    M.Note(0, fsError);
    M.Note(-3, fsError);
    Assert.AreEqual<Integer>(0, M.Count);
  finally
    M.Free;
  end;
end;

procedure TTestBulbLineMap.Build_OnlyProbedFindingsAndMessages;
var
  A, B : TLeakFinding;
  M    : TBulbLineMap;
  S    : TFindingSeverity;
begin
  A := MakeFinding(3, fkEmptyExcept, lsWarning);
  B := MakeFinding(4, fkUnusedLocalVar, lsHint);
  M := BuildBulbLineMap([A, B, nil],
    [MakeMsg(10, 'W1000'), MakeMsg(11, 'H2443'), MakeMsg(0, 'W1000')],
    function(const F: TLeakFinding): Boolean
    begin
      Result := F.Kind = fkEmptyExcept;
    end,
    function(const N: string): Boolean
    begin
      Result := N = 'H2443';
    end);
  try
    Assert.AreEqual<Integer>(2, M.Count, 'Zeile 3 (Fund) und 11 (Meldung)');
    Assert.IsTrue(M.TryGet(3, S) and (S = fsWarning));
    Assert.IsFalse(M.Contains(4), 'Fund ohne Hilfe');
    Assert.IsFalse(M.Contains(10), 'Meldung ohne Hilfe');
    Assert.IsTrue(M.TryGet(11, S) and (S = fsHint));
  finally
    M.Free;
    FreeAll([A, B]);
  end;
end;

procedure TTestBulbLineMap.Build_StrongestPerLine_FindingAndMessage;
var
  A : TLeakFinding;
  M : TBulbLineMap;
  S : TFindingSeverity;
begin
  // SCA-Hinweis und dcc-Warnung auf derselben Zeile: Warnung (E1).
  A := MakeFinding(5, fkUnusedLocalVar, lsHint);
  M := BuildBulbLineMap([A], [MakeMsg(5, 'W1035')],
    function(const F: TLeakFinding): Boolean begin Result := True; end,
    function(const N: string): Boolean begin Result := True; end);
  try
    Assert.IsTrue(M.TryGet(5, S));
    Assert.IsTrue(S = fsWarning);
  finally
    M.Free;
    A.Free;
  end;
end;

procedure TTestBulbLineMap.Build_NilProbes_Empty;
var
  A : TLeakFinding;
  M : TBulbLineMap;
begin
  A := MakeFinding(5, fkEmptyExcept, lsError);
  M := BuildBulbLineMap([A], [MakeMsg(6, 'W1000')], nil, nil);
  try
    Assert.AreEqual<Integer>(0, M.Count, 'ohne Vorab-Frage keine Birne');
  finally
    M.Free;
    A.Free;
  end;
end;

procedure TTestBulbLineMap.Changed_NewGoneAndRecolouredLines;
var
  O, N : TBulbLineMap;
  C    : TArray<Integer>;
begin
  O := TBulbLineMap.Create;
  N := TBulbLineMap.Create;
  try
    O.Note(1, fsHint);      // bleibt gleich
    O.Note(2, fsHint);      // wird Fehler
    O.Note(3, fsWarning);   // faellt weg
    N.Note(1, fsHint);
    N.Note(2, fsError);
    N.Note(9, fsHint);      // neu
    C := ChangedBulbLines(O, N);
    Assert.AreEqual<Integer>(3, Length(C));
    Assert.AreEqual<Integer>(2, C[0]);
    Assert.AreEqual<Integer>(3, C[1]);
    Assert.AreEqual<Integer>(9, C[2]);
    Assert.AreEqual<Integer>(0, Length(ChangedBulbLines(O, O)), 'gleich: nichts');
  finally
    O.Free;
    N.Free;
  end;
end;

procedure TTestBulbLineMap.Changed_NilMapsCountAsEmpty;
var
  N : TBulbLineMap;
  C : TArray<Integer>;
begin
  N := TBulbLineMap.Create;
  try
    N.Note(4, fsHint);
    N.Note(2, fsHint);
    C := ChangedBulbLines(nil, N);
    Assert.AreEqual<Integer>(2, Length(C));
    Assert.AreEqual<Integer>(2, C[0], 'aufsteigend');
    Assert.AreEqual<Integer>(4, C[1]);
    Assert.AreEqual<Integer>(2, Length(ChangedBulbLines(N, nil)));
    Assert.AreEqual<Integer>(0, Length(ChangedBulbLines(nil, nil)));
  finally
    N.Free;
  end;
end;

procedure TTestBulbLineMap.CaretSeverity_PrefersHelpedOverStronger;
var
  E, H : TLeakFinding;
begin
  // Ein Fehler ohne Hilfe und ein Hinweis mit Hilfe: die Birne gehoert zum
  // Hinweis (E1: schwerste Meldung MIT Hilfe).
  E := MakeFinding(5, fkEmptyExcept, lsError);
  H := MakeFinding(5, fkUnusedLocalVar, lsHint);
  try
    Assert.IsTrue(CaretBulbSeverity([E, H], [MakeRef('W1000', False)],
      function(const F: TLeakFinding): Boolean
      begin
        Result := F.Kind = fkUnusedLocalVar;
      end,
      function(const N: string): Boolean
      begin
        Result := False;
      end) = fsHint);
    Assert.IsTrue(CaretBulbSeverity([H], [MakeRef('W1000', False)],
      nil,
      function(const N: string): Boolean
      begin
        Result := N = 'W1000';
      end) = fsWarning, 'dcc-Warnung mit Hilfe');
  finally
    FreeAll([E, H]);
  end;
end;

procedure TTestBulbLineMap.CaretSeverity_NoProbeAnswer_StrongestOfAll;
var
  E, H : TLeakFinding;
begin
  // Ein Anbieter ohne Vorab-Frage bot an der Caret-Zeile eine Hilfe an:
  // welcher Fund, weiss die Birne nicht - dann die staerkste Schwere.
  E := MakeFinding(5, fkEmptyExcept, lsError);
  H := MakeFinding(5, fkUnusedLocalVar, lsHint);
  try
    Assert.IsTrue(CaretBulbSeverity([H, E], nil, nil, nil) = fsError);
    Assert.IsTrue(CaretBulbSeverity(nil, nil, nil, nil) = fsUnknown,
      'ohne Fund und Meldung: gelb (E3)');
  finally
    FreeAll([E, H]);
  end;
end;

procedure TTestBulbLineMap.CaretSeverity_StaleMessageIgnored;
begin
  Assert.IsTrue(CaretBulbSeverity(nil, [MakeRef('E2003', True),
    MakeRef('H2443', False)], nil,
    function(const N: string): Boolean
    begin
      Result := True;
    end) = fsHint, 'veraltete Meldung zaehlt nicht');
end;

procedure TTestBulbLineMap.FillColor_SchemeAccentOrDefault;
var
  Sch  : TEditorColorScheme;
  Dark : Boolean;
begin
  for Sch := Low(TEditorColorScheme) to High(TEditorColorScheme) do
    for Dark := False to True do
    begin
      Assert.AreEqual<TColor>(EditorAccent(fsError, Sch, Dark),
        BulbFillColor(fsError, Sch, Dark, DEFAULT_YELLOW));
      Assert.AreEqual<TColor>(EditorAccent(fsWarning, Sch, Dark),
        BulbFillColor(fsWarning, Sch, Dark, DEFAULT_YELLOW));
      Assert.AreEqual<TColor>(EditorAccent(fsHint, Sch, Dark),
        BulbFillColor(fsHint, Sch, Dark, DEFAULT_YELLOW));
      Assert.AreEqual<TColor>(DEFAULT_YELLOW,
        BulbFillColor(fsUnknown, Sch, Dark, DEFAULT_YELLOW));
    end;
end;

procedure TTestBulbLineMap.Combine_SpotAndMap;
var
  S : TFindingSeverity;
begin
  Assert.IsFalse(CombineBulbSeverity(False, fsError, False, fsError, S));
  Assert.IsTrue(S = fsUnknown);
  Assert.IsTrue(CombineBulbSeverity(True, fsUnknown, False, fsError, S));
  Assert.IsTrue(S = fsUnknown, 'nur Caret: gelb bleibt gelb');
  Assert.IsTrue(CombineBulbSeverity(False, fsUnknown, True, fsHint, S));
  Assert.IsTrue(S = fsHint);
  Assert.IsTrue(CombineBulbSeverity(True, fsWarning, True, fsHint, S));
  Assert.IsTrue(S = fsWarning, 'beide: die staerkere');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestBulbLineMap);

end.
