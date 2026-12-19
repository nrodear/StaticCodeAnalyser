unit uTestMarkerTarget;

// Tests fuer TSuppression.MarkerTargetFor (Review 2026-10-14, MAJOR 2):
// wohin ein Werkzeug den Unterdrueck-Marker schreibt. Pascal und
// Konfigurationsdatei: der Zeilenmarker in die Datei selbst vor die
// Fundzeile. Formulardatei (.dfm): der DATEIWEITE Marker in die
// Schwester-Unit (Gegen-Review Welle 1, Major 3 - ein Zeilenmarker vor
// .pas-Zeile N-1 verschoebe mit jedem weiteren Marker die Ziele aller
// tieferen DFM-Marker), und zwar so, dass der LESER (ApplyToFindings ->
// BuildMap, Map[0]) ihn findet; ein zweiter Marker derselben Art wird
// abgelehnt. Eigene Fixture: MarkerLineFor wird in
// uTestHardcodedIpInConfig geprueft, die ist aber mit 16 Tests und Helfern
// schon an der Klassen-Grenze.
//
// Die Fixture setzt je Test einen EIGENEN gFileTextCache (Review Woche
// G02-03/10): MarkerTargetFor liest mit Stat-Zwang, und den beweist ein
// Test nur, wenn ein Cache den Schnappschuss halten KANN - ohne Cache
// laedt AcquireLines ohnehin frisch, und der Test waere auch ohne den
// Zwang gruen. Vorher hing das daran, ob zufaellig vorher ein Scan den
// Prozess-Cache angelegt hatte (Einzellauf der Fixture: nein).

interface

uses
  DUnitX.TestFramework,
  uFileTextCache;   // TFileTextCache/gFileTextCache - eigener Cache je Test

type
  [TestFixture]
  TTestMarkerTarget = class
  private
    FDir      : string;
    FOldCache : TFileTextCache;   // der Prozess-Cache vor dem Test
    function WriteFile(const ARelPath, AText: string): string;
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure PasAndIni_SameFileSameLine;
    // Der Konsistenz-Beweis: an das gelieferte Ziel geschrieben, entfernt
    // der naechste ApplyToFindings den .dfm-Fund wirklich; ein zweiter
    // Aufruf derselben Form meldet "already".
    [Test] procedure Dfm_FileWideMarkerInUnit_SuppressesOnRescan_ThenAlready;
    // Platz des Markers: vor dem ersten vorhandenen dateiweiten Marker,
    // sonst vor 'interface', sonst Zeile 1; ohne Schwester-Unit Ablehnung.
    [Test] procedure Dfm_Slot_ExistingMarker_Interface_Line1_NoUnit;
    // Lazarus-Form NACH dem Scan (Review Woche G02-01): ScanDialect ist
    // wieder dlDelphi, die .lfm bleibt Formdatei - Marker in die .pas bzw.
    // .pp, nie in die .lfm; der naechste FPC-Scan liest ihn.
    [Test] procedure Lfm_DelphiDialect_FileWideMarkerInPasOrPp_NeverInForm;
    // E4 C (2026-11-14): nach der Unterdrueckungs-Pruefung bleibt kein
    // Fund-Datei-Text im Text-Cache; die Unterdrueckung wirkt wie zuvor.
    [Test] procedure ApplyToFindings_ReleasesFileTextPerFile;
    // Projektdatei-Familie SCA209-217 (Konzept_ProjektFormEintraege E3):
    // kein Marker in .dproj/.groupproj (XML ohne '//'), keiner fuer einen
    // Fund der Familie (sie liest keine Marker); ein gewoehnlicher Fund in
    // der .dpr bekommt seinen Zeilenmarker weiter.
    [Test] procedure ProjectFiles_XmlAndFamilyRejected_DprOtherwiseAllowed;
  end;

implementation

// noinspection-file StrictUtf8FileRead
// Testdaten werden absichtlich streng als UTF-8 gelesen (SCA220 akzeptiert).

uses
  System.SysUtils, System.Classes, System.IOUtils,
  System.Generics.Collections,
  uSCAConsts, uMethodd12, uSuppression,
  uStaticFiles;     // ScanDialect - der nach dem Scan zurueckgesetzte Dialekt

const
  UNIT_SRC =
    'unit Unit1;'#13#10 +
    'interface'#13#10 +
    'implementation'#13#10 +
    'procedure Run;'#13#10 +
    'begin'#13#10 +
    '  Host := ''10.9.8.7'';'#13#10 +
    'end;'#13#10 +
    'end.';
  INI_SRC = '[Database]'#13#10'Server=10.20.30.40';
  // Zeile 1..7; Zeile 2 ist die 'interface'-Zeile.
  FORM_UNIT_SRC =
    'unit Form1;'#13#10 +
    'interface'#13#10 +
    'type'#13#10 +
    '  TForm1 = class'#13#10 +
    '  end;'#13#10 +
    'implementation'#13#10 +
    'end.';
  FORM_DFM_SRC =
    'object Form1: TForm1'#13#10 +
    '  Left = 10'#13#10 +
    '  Caption = ''Hallo'''#13#10 +
    'end';
  MARKER_CAPTION = '// noinspection-file DfmHardcodedCaption';

procedure TTestMarkerTarget.Setup;
begin
  FDir := TPath.Combine(TPath.GetTempPath, 'sca_mt_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(FDir);
  FOldCache := gFileTextCache;
  gFileTextCache := TFileTextCache.Create;
end;

procedure TTestMarkerTarget.TearDown;
begin
  gFileTextCache.Free;
  gFileTextCache := FOldCache;
  if TDirectory.Exists(FDir) then
    TDirectory.Delete(FDir, True);
end;

function TTestMarkerTarget.WriteFile(const ARelPath, AText: string): string;
begin
  Result := TPath.Combine(FDir, ARelPath);
  TFile.WriteAllText(Result, AText, TEncoding.UTF8);
end;

procedure TTestMarkerTarget.ApplyToFindings_ReleasesFileTextPerFile;
// Bis 2026-11-14 blieb jede hier gelesene Datei im Text-Cache - im
// Realworld-Korpus ~0,6 GB im 32-Bit-Prozess, die Spitze des ganzen Laufs
// (E4-Messung). Zwei Dateien, eine mit Marker: der markierte Fund geht, der
// andere bleibt, und der Cache der Fixture ist danach leer.
const
  // Zeile 6 Marker, Zeile 7 der Fund.
  MARKED_SRC =
    'unit UnitA;'#13#10 +
    'interface'#13#10 +
    'implementation'#13#10 +
    'procedure Run;'#13#10 +
    'begin'#13#10 +
    '  // noinspection HardcodedIpAddress'#13#10 +
    '  Host := ''10.9.8.7'';'#13#10 +
    'end;'#13#10 +
    'end.';
var
  A, B : string;
  List : TObjectList<TLeakFinding>;
begin
  A := WriteFile('UnitA.pas', MARKED_SRC);
  B := WriteFile('UnitB.pas', UNIT_SRC);
  List := TObjectList<TLeakFinding>.Create(True);
  try
    List.Add(TLeakFinding.New(A, '', 7, 'IP', fkHardcodedIpAddress));
    List.Add(TLeakFinding.New(B, '', 6, 'IP', fkHardcodedIpAddress));
    TSuppression.ApplyToFindings(List);
    Assert.AreEqual<Integer>(1, List.Count, 'der markierte Fund ist weg');
    Assert.AreEqual(B, List[0].FileName, 'der Fund ohne Marker bleibt');
    Assert.AreEqual<Integer>(0, gFileTextCache.EntryCount,
      'kein Fund-Datei-Text bleibt im Text-Cache (vorher: 2 Eintraege)');
  finally
    List.Free;
  end;
end;

procedure TTestMarkerTarget.PasAndIni_SameFileSameLine;
var
  Pas, Ini, Why : string;
  T             : TMarkerTarget;
begin
  Pas := WriteFile('Unit1.pas', UNIT_SRC);
  Ini := WriteFile('App.ini', INI_SRC);
  Assert.IsTrue(TSuppression.MarkerTargetFor(Pas, 6, fkHardcodedIpAddress,
    T, Why), Why);
  Assert.AreEqual(Pas, T.HostFile);
  Assert.AreEqual<Integer>(6, T.Line, 'Pascal: vor die Fundzeile selbst');
  Assert.AreEqual('// noinspection HardcodedIpAddress', T.MarkerLine);
  Assert.IsTrue(TSuppression.MarkerTargetFor(Ini, 2, fkHardcodedIpInConfig,
    T, Why), Why);
  Assert.AreEqual(Ini, T.HostFile);
  Assert.AreEqual<Integer>(2, T.Line);
  Assert.AreEqual('; noinspection HardcodedIpInConfig', T.MarkerLine);
  Assert.IsFalse(TSuppression.MarkerTargetFor(Pas, 0, fkHardcodedIpAddress,
    T, Why), 'ohne Fundzeile kein Ziel');
  Assert.IsTrue(Why <> '', 'mit Grund');
end;

procedure TTestMarkerTarget.Dfm_FileWideMarkerInUnit_SuppressesOnRescan_ThenAlready;
var
  Pas, Dfm, Why : string;
  T             : TMarkerTarget;
  Lines         : TStringList;
  List          : TObjectList<TLeakFinding>;
begin
  Pas := WriteFile('Form1.pas', FORM_UNIT_SRC);
  Dfm := WriteFile('Form1.dfm', FORM_DFM_SRC);
  Assert.IsTrue(TSuppression.MarkerTargetFor(Dfm, 3, fkDfmHardcodedCaption,
    T, Why), Why);
  Assert.AreEqual(Pas, T.HostFile, 'Marker in die Schwester-Unit');
  Assert.AreEqual<Integer>(2, T.Line,
    'vor die interface-Zeile - an keine Fundzeile gebunden');
  Assert.AreEqual(MARKER_CAPTION, T.MarkerLine, 'der dateiweite Marker');

  // Schreiben wie der Host (Zeile VOR T.Line einfuegen) ...
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(Pas, TEncoding.UTF8);
    Lines.Insert(T.Line - 1, T.MarkerLine);
    Lines.SaveToFile(Pas, TEncoding.UTF8);
  finally
    Lines.Free;
  end;
  // Der zweite Marker derselben Sitzung liest mit Stat-Zwang (Major 2) -
  // ohne RemoveFile - und sieht den Marker: kein zweiter. Der Cache der
  // Fixture haelt die Unit seit dem ersten Aufruf; ohne den Zwang kaeme
  // der Schnappschuss ohne Marker zurueck.
  Assert.IsFalse(TSuppression.MarkerTargetFor(Dfm, 3, fkDfmHardcodedCaption,
    T, Why), 'schon vorhanden: kein zweiter Marker');
  Assert.IsTrue(Pos('already', Why) > 0, Why);
  // Eine andere Art bekommt ihren Marker direkt VOR den vorhandenen.
  Assert.IsTrue(TSuppression.MarkerTargetFor(Dfm, 2, fkDfmHardcodedDbCreds,
    T, Why), Why);
  Assert.AreEqual<Integer>(2, T.Line, 'vor den vorhandenen Marker');

  // ... und wie der naechste Scan lesen. Der Scan startet mit Clear; hier
  // ersetzt RemoveFile das (ApplyToFindings liest ohne Stat).
  gFileTextCache.RemoveFile(Pas);
  List := TObjectList<TLeakFinding>.Create(True);
  try
    List.Add(TLeakFinding.New(Dfm, '', 3, 'Caption ''Hallo''',
      fkDfmHardcodedCaption));
    TSuppression.ApplyToFindings(List);
    Assert.AreEqual<Integer>(0, List.Count,
      'der .dfm-Fund ist unterdrueckt, der Marker gilt als benutzt');
  finally
    List.Free;
  end;
end;

procedure TTestMarkerTarget.Dfm_Slot_ExistingMarker_Interface_Line1_NoUnit;
var
  Dfm, Why : string;
  T        : TMarkerTarget;
begin
  // Keine Schwester-Unit: nie in die .dfm schreiben.
  Dfm := WriteFile('Lonely.dfm', FORM_DFM_SRC);
  Assert.IsFalse(TSuppression.MarkerTargetFor(Dfm, 2, fkDfmHardcodedCaption,
    T, Why));
  Assert.IsTrue(Pos('no unit', Why) > 0, Why);
  // Ohne Fundzeile kein Ziel - wie bei Pascal.
  WriteFile('Form2.pas', 'unit Form2;'#13#10#13#10'interface'#13#10 +
    'implementation'#13#10'// noinspection-file DfmHardcodedDbCreds'#13#10 +
    '// noinspection-file DfmHardcodedCaption'#13#10'end.');
  Dfm := WriteFile('Form2.dfm', FORM_DFM_SRC);
  Assert.IsFalse(TSuppression.MarkerTargetFor(Dfm, 0, fkDfmSqlFromUserInput,
    T, Why));
  Assert.IsTrue(Pos('no source line', Why) > 0, Why);
  // Vorhandene dateiweite Marker: eine neue Art kommt vor den ERSTEN
  // (Zeile 5), nicht vor 'interface'.
  Assert.IsTrue(TSuppression.MarkerTargetFor(Dfm, 3, fkDfmSqlFromUserInput,
    T, Why), Why);
  Assert.AreEqual<Integer>(5, T.Line, 'vor den ersten vorhandenen Marker');
  Assert.AreEqual('// noinspection-file DfmSqlFromUserInput', T.MarkerLine);
  // Dieselbe Art wie der zweite Marker: schon vorhanden.
  Assert.IsFalse(TSuppression.MarkerTargetFor(Dfm, 3, fkDfmHardcodedCaption,
    T, Why));
  Assert.IsTrue(Pos('already', Why) > 0, Why);
  // Der Marker zaehlt nur, wo BuildMap ihn liest: im String nicht.
  WriteFile('Form3.pas', 'unit Form3;'#13#10'interface'#13#10 +
    'const S = ''// noinspection-file DfmHardcodedCaption'';'#13#10 +
    'implementation'#13#10'end.');
  Dfm := WriteFile('Form3.dfm', FORM_DFM_SRC);
  Assert.IsTrue(TSuppression.MarkerTargetFor(Dfm, 3, fkDfmHardcodedCaption,
    T, Why), Why);
  Assert.AreEqual<Integer>(2, T.Line, 'Marker im String zaehlt nicht');
  // Ohne 'interface' (kein Unit-Kopf): Zeile 1.
  WriteFile('Form4.pas', 'program Form4;'#13#10'begin'#13#10'end.');
  Dfm := WriteFile('Form4.dfm', FORM_DFM_SRC);
  Assert.IsTrue(TSuppression.MarkerTargetFor(Dfm, 3, fkDfmHardcodedCaption,
    T, Why), Why);
  Assert.AreEqual<Integer>(1, T.Line, 'ohne interface-Zeile: Zeile 1');
  // 'interface' in einem auskommentierten Unit-Kopf zaehlt nicht - der
  // Marker landete sonst im Kommentar, wo BuildMap ihn nie liest
  // (Gegen-Review FX+E7, Verdacht 1): Ziel ist die echte Zeile 6.
  WriteFile('Form5.pas', '{ unit Old;'#13#10'interface'#13#10'}'#13#10 +
    'unit Form5;'#13#10#13#10'interface'#13#10'implementation'#13#10'end.');
  Dfm := WriteFile('Form5.dfm', FORM_DFM_SRC);
  Assert.IsTrue(TSuppression.MarkerTargetFor(Dfm, 3, fkDfmHardcodedCaption,
    T, Why), Why);
  Assert.AreEqual<Integer>(6, T.Line, 'interface im Blockkommentar zaehlt nicht');
end;

procedure TTestMarkerTarget.Lfm_DelphiDialect_FileWideMarkerInPasOrPp_NeverInForm;
var
  Pas, Pp, Lfm, Why : string;
  T                 : TMarkerTarget;
  Alt               : TSourceDialect;
  Lines             : TStringList;
  List              : TObjectList<TLeakFinding>;
begin
  Alt := TStaticFiles.ScanDialect;
  // Der Zustand nach dem Scan: Run hat den Dialekt auf dlDelphi
  // zurueckgesetzt, auch wenn der Scan unter dlFpc lief.
  TStaticFiles.ScanDialect := dlDelphi;
  try
    Pas := WriteFile('Form1.pas', FORM_UNIT_SRC);
    Lfm := WriteFile('Form1.lfm', FORM_DFM_SRC);
    Assert.IsTrue(TSuppression.MarkerTargetFor(Lfm, 3, fkDfmHardcodedCaption,
      T, Why), Why);
    Assert.AreEqual(Pas, T.HostFile, '.lfm: Marker in die Schwester-Unit');
    Assert.AreEqual<Integer>(2, T.Line, 'vor die interface-Zeile');
    Assert.AreEqual(MARKER_CAPTION, T.MarkerLine, 'der dateiweite Marker');

    // .pp-Unit ohne .pas (149 der 1.010 Lazarus-Formen).
    Pp := WriteFile('Form6.pp', FORM_UNIT_SRC);
    Assert.IsTrue(TSuppression.MarkerTargetFor(WriteFile('Form6.lfm',
      FORM_DFM_SRC), 3, fkDfmHardcodedCaption, T, Why), Why);
    Assert.AreEqual(Pp, T.HostFile, '.lfm: die .pp, wenn keine .pas da ist');

    // Keine Unit daneben: ablehnen, nie in die .lfm schreiben.
    Assert.IsFalse(TSuppression.MarkerTargetFor(WriteFile('Lonely.lfm',
      FORM_DFM_SRC), 2, fkDfmHardcodedCaption, T, Why));
    Assert.IsTrue(Pos('no unit', Why) > 0, Why);
    // Eine .dfm nimmt keine .pp: der Delphi-Scan liest dort nicht.
    WriteFile('Form7.pp', FORM_UNIT_SRC);
    Assert.IsFalse(TSuppression.MarkerTargetFor(WriteFile('Form7.dfm',
      FORM_DFM_SRC), 3, fkDfmHardcodedCaption, T, Why), '.dfm neben .pp');
    Assert.IsTrue(Pos('no unit', Why) > 0, Why);

    // Der Leser: an das Ziel in Form1.pas geschrieben, unterdrueckt der
    // naechste FPC-Scan (BuildMap loest die .lfm auf die .pas auf) den Fund.
    Lines := TStringList.Create;
    try
      Lines.LoadFromFile(Pas, TEncoding.UTF8);
      Lines.Insert(1, MARKER_CAPTION);
      Lines.SaveToFile(Pas, TEncoding.UTF8);
    finally
      Lines.Free;
    end;
    gFileTextCache.RemoveFile(Pas);
    TStaticFiles.ScanDialect := dlFpc;
    List := TObjectList<TLeakFinding>.Create(True);
    try
      List.Add(TLeakFinding.New(Lfm, '', 3, 'Caption ''Hallo''',
        fkDfmHardcodedCaption));
      TSuppression.ApplyToFindings(List);
      Assert.AreEqual<Integer>(0, List.Count,
        'der .lfm-Fund ist unter dlFpc durch den Marker in der .pas unterdrueckt');
    finally
      List.Free;
    end;
  finally
    TStaticFiles.ScanDialect := Alt;
  end;
end;

procedure TTestMarkerTarget.ProjectFiles_XmlAndFamilyRejected_DprOtherwiseAllowed;
var
  Dpr, Dproj, Why : string;
  T               : TMarkerTarget;
begin
  Dpr   := WriteFile('Project1.dpr', 'program Project1;'#13#10 +
    'uses'#13#10 + '  Unit1 in ''Unit1.pas'';'#13#10 + 'begin'#13#10 +
    'end.'#13#10);
  Dproj := WriteFile('Project1.dproj', '<Project>'#13#10 +
    '  <ItemGroup>'#13#10 + '    <DCCReference Include="Unit1.pas"/>'#13#10 +
    '  </ItemGroup>'#13#10 + '</Project>'#13#10);
  Assert.IsFalse(TSuppression.MarkerTargetFor(Dproj, 3,
    fkDprojDesignInfoMissing, T, Why), '.dproj: kein Marker');
  Assert.IsTrue(Why <> '', 'mit Grund (.dproj)');
  Assert.IsFalse(TSuppression.MarkerTargetFor(
    ChangeFileExt(Dproj, '.groupproj'), 3, fkHardcodedIpAddress, T, Why),
    '.groupproj: kein Marker, egal welche Regel');
  Assert.IsFalse(TSuppression.MarkerTargetFor(Dpr, 3, fkDprFormRefMissing,
    T, Why), 'SCA209 liest keine Marker');
  Assert.IsTrue(Why <> '', 'mit Grund (Familie)');
  Assert.IsFalse(TSuppression.MarkerTargetFor(Dpr, 3, fkCreateFormMismatch,
    T, Why), 'SCA217 liest keine Marker');
  Assert.IsTrue(TSuppression.MarkerTargetFor(Dpr, 3, fkHardcodedIpAddress,
    T, Why), Why);
  Assert.AreEqual(Dpr, T.HostFile, 'gewoehnlicher Fund: Marker in die .dpr');
  Assert.AreEqual<Integer>(3, T.Line);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestMarkerTarget);

end.
