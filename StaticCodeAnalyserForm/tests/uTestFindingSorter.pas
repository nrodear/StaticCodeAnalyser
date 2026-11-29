unit uTestFindingSorter;

// Tests fuer TFindingSorter (uFindingFilter, SCA.SharedUI) - die Sortierung
// der Befund-Grids beider Wirte, hier der Schweregrad-Schluessel.
//
// Anlass (2026-11-28): im Plugin-Haupt-Grid liess sich die Severity-
// Spalte per Kopfklick gar nicht sortieren, und der Rang kam aus dem
// ANZEIGETEXT (SeverityFromText kennt nur Deutsch und Englisch) - unter
// franzoesischer Oberflaeche fiel jeder Fund auf "unbekannt", die Spalte
// sortierte stillschweigend nur nach Datei/Zeile. Der Rang kommt jetzt aus
// dem Enum; SeverityRank_IgnoresUiLanguage haelt das fest.
//
// Erwartete Reihenfolge: Error < Warning < Hint < Read Error, bei
// Gleichstand IMMER aufsteigend nach Datei, dann Zeile (numerisch) - auch
// bei absteigender Sortierung.

interface

uses
  DUnitX.TestFramework,
  System.SysUtils, System.Generics.Collections,
  uMethodd12, uSCAConsts, uFindingFilter;

type
  [TestFixture]
  TTestFindingSorter = class
  strict private
    FFindings : TObjectList<TLeakFinding>;
    procedure AddFinding(const AFile: string; ALine: Integer;
      ASeverity: TLeakSeverity);
    procedure AddReadError(const AFile: string; ALine: Integer);
    procedure SortBy(AColumn: Integer; ADescending: Boolean);
    function OrderText: string;
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Severity_Ascending_ErrorWarningHintReadError;
    [Test] procedure Severity_Descending_ReversesTheRank;
    [Test] procedure Severity_Tie_FileThenLine_Ascending;
    [Test] procedure Severity_Tie_StaysAscending_WhenDescending;
    [Test] procedure SeverityRank_IgnoresUiLanguage;
    // Die Schluessel folgen den Spalten des Plugin-Grids - sonst saesse der
    // Sortierpfeil ueber einer anderen Spalte als der sortierten.
    [Test] procedure SortKeys_MatchPluginColumns;
  end;

implementation

// noinspection-file DuplicateString, HardcodedPath, StringConcatInLoop
// Die Fixture-Pfade ('C:\src\a.pas') sind synthetisch und werden nie
// geoeffnet (Muster wie uTestFilterComboReduce); sie wiederholen sich
// absichtlich, weil der Datei-Folgeschluessel der Pruefgegenstand ist.
// OrderText verkettet eine Handvoll Funde fuer Assertion-Texte.

uses
  uFindingGridRenderer,   // FINDING_COL_* - die Spalten des Plugin-Grids
  uLocalization;          // SetLanguage/CurrentLanguage

{ TTestFindingSorter }

procedure TTestFindingSorter.Setup;
begin
  FFindings := TObjectList<TLeakFinding>.Create(True);
end;

procedure TTestFindingSorter.TearDown;
begin
  FreeAndNil(FFindings);
end;

procedure TTestFindingSorter.AddFinding(const AFile: string; ALine: Integer;
  ASeverity: TLeakSeverity);
// fkTodoComment ist ein gewoehnlicher Code-Befund; die Schwere wird danach
// explizit gesetzt - wie es die Evidenz-Politik nach dem Scan auch tut.
var
  F : TLeakFinding;
begin
  F := TLeakFinding.New(AFile, 'TFoo.Bar', ALine, 'probe', fkTodoComment);
  F.Severity := ASeverity;
  FFindings.Add(F);
end;

procedure TTestFindingSorter.AddReadError(const AFile: string; ALine: Integer);
begin
  FFindings.Add(TLeakFinding.New(AFile, '', ALine, 'probe', fkFileReadError));
end;

procedure TTestFindingSorter.SortBy(AColumn: Integer; ADescending: Boolean);
var
  Cfg : TFindingSortConfig;
begin
  Cfg.Column     := AColumn;
  Cfg.Descending := ADescending;
  Cfg.BaseDir    := '';   // Datei-Schluessel = Dateiname
  TFindingSorter.Sort(FFindings, Cfg);
end;

function TTestFindingSorter.OrderText: string;
// Kompakte Reihenfolge fuer sprechende Assertions ('a.pas:20|b.pas:10').
var
  F : TLeakFinding;
begin
  Result := '';
  for F in FFindings do
  begin
    if Result <> '' then Result := Result + '|';
    Result := Result + ExtractFileName(F.FileName) + ':' + F.LineNumber;
  end;
end;

procedure TTestFindingSorter.Severity_Ascending_ErrorWarningHintReadError;
begin
  AddFinding('C:\src\b.pas', 10, lsHint);
  AddFinding('C:\src\a.pas', 20, lsError);
  AddReadError('C:\src\c.pas', 5);
  AddFinding('C:\src\a.pas', 30, lsWarning);
  SortBy(TFindingSorter.COL_SEVERITY, False);
  Assert.AreEqual<string>('a.pas:20|a.pas:30|b.pas:10|c.pas:5', OrderText,
    'aufsteigend: Error, Warning, Hint, Read Error');
end;

procedure TTestFindingSorter.Severity_Descending_ReversesTheRank;
begin
  AddFinding('C:\src\b.pas', 10, lsHint);
  AddFinding('C:\src\a.pas', 20, lsError);
  AddReadError('C:\src\c.pas', 5);
  AddFinding('C:\src\a.pas', 30, lsWarning);
  SortBy(TFindingSorter.COL_SEVERITY, True);
  Assert.AreEqual<string>('c.pas:5|b.pas:10|a.pas:30|a.pas:20', OrderText,
    'absteigend: Read Error, Hint, Warning, Error');
end;

procedure TTestFindingSorter.Severity_Tie_FileThenLine_Ascending;
// Zeile 3 vor Zeile 20: der Zeilen-Schluessel vergleicht NUMERISCH - als
// Text stuende '20' vor '3'.
begin
  AddFinding('C:\src\b.pas', 5, lsWarning);
  AddFinding('C:\src\a.pas', 20, lsWarning);
  AddFinding('C:\src\z.pas', 1, lsError);
  AddFinding('C:\src\a.pas', 3, lsWarning);
  SortBy(TFindingSorter.COL_SEVERITY, False);
  Assert.AreEqual<string>('z.pas:1|a.pas:3|a.pas:20|b.pas:5', OrderText,
    'gleicher Schweregrad: Datei, dann Zeile');
end;

procedure TTestFindingSorter.Severity_Tie_StaysAscending_WhenDescending;
// Absteigend kehrt nur den Schweregrad um, nicht die Folgeschluessel - die
// Funde einer Stufe bleiben in Datei-/Zeilen-Reihenfolge lesbar.
begin
  AddFinding('C:\src\b.pas', 5, lsWarning);
  AddFinding('C:\src\a.pas', 20, lsWarning);
  AddFinding('C:\src\z.pas', 1, lsError);
  AddFinding('C:\src\a.pas', 3, lsWarning);
  SortBy(TFindingSorter.COL_SEVERITY, True);
  Assert.AreEqual<string>('a.pas:3|a.pas:20|b.pas:5|z.pas:1', OrderText,
    'absteigend: Warnungen zuerst, darin weiter Datei/Zeile aufsteigend');
end;

procedure TTestFindingSorter.SeverityRank_IgnoresUiLanguage;
// Unter Franzoesisch heissen die Stufen 'Erreur', 'Avertissement',
// 'Conseil' - die kannte der fruehere Text-Rang nicht, alle Funde fielen
// auf denselben Rang und es sortierte nur der Folgeschluessel (Datei):
// 'a.pas:20|a.pas:30|b.pas:10|c.pas:5' waere dann zufaellig richtig, daher
// stehen die Dateien hier GEGEN die Schwere-Reihenfolge.
var
  AlteSpr : string;
begin
  AddFinding('C:\src\a.pas', 1, lsHint);
  AddFinding('C:\src\b.pas', 1, lsWarning);
  AddFinding('C:\src\c.pas', 1, lsError);
  AlteSpr := CurrentLanguage;
  try
    SetLanguage('fr');
    // Vorbedingung: ohne geladene fr-Uebersetzung prueft der Test nichts.
    Assert.AreEqual<string>('Erreur', FFindings[2].SeverityText,
      'Vorbedingung: franzoesische Oberflaeche aktiv');
    SortBy(TFindingSorter.COL_SEVERITY, False);
  finally
    SetLanguage(AlteSpr);
  end;
  Assert.AreEqual<string>('c.pas:1|b.pas:1|a.pas:1', OrderText,
    'der Rang haengt am Schweregrad, nicht an der UI-Sprache');
end;

procedure TTestFindingSorter.SortKeys_MatchPluginColumns;
begin
  Assert.AreEqual<Integer>(FINDING_COL_FILE,     TFindingSorter.COL_FILE);
  Assert.AreEqual<Integer>(FINDING_COL_METHOD,   TFindingSorter.COL_METHOD);
  Assert.AreEqual<Integer>(FINDING_COL_LINE,     TFindingSorter.COL_LINE);
  Assert.AreEqual<Integer>(FINDING_COL_TYPE,     TFindingSorter.COL_TYPE);
  Assert.AreEqual<Integer>(FINDING_COL_RULE,     TFindingSorter.COL_RULE);
  Assert.AreEqual<Integer>(FINDING_COL_SEVERITY, TFindingSorter.COL_SEVERITY);
end;

end.
