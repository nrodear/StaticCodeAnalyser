unit uTestProjectFileNav;

// Tests fuer uProjectFileNav (SCA.SharedUI): welcher Oeffner einen Fund
// der Projektdatei-Familie SCA209-217 zeigt, welches Scan-Ziel die
// Projektdatei-Pruefungen ausloest und wie ein Texteditor die Zeile bekommt
// (Konzept_ProjektFormEintraege 4.6, E3/E5). Laeuft auch im FPC-Pruefstand.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestProjectFileNav = class
  public
    [Test] procedure Opener_ProjectSource_DprAndDpk;
    [Test] procedure Opener_ProjectXml_DprojAndGroupproj;
    [Test] procedure Opener_FormText_DfmAndLfm;
    [Test] procedure Opener_Unit_PasIncAndNoExtension;
    [Test] procedure Opener_IgnoresCase;
    [Test] procedure ProjectFileFinding_OnlyFourEndings;
    [Test] procedure ScanTarget_OnlyDprojAndGroupproj;
    [Test] procedure EditorArgs_NotepadGetsOnlyQuotedFile;
    [Test] procedure EditorArgs_NotepadPlusPlusGetsLineSwitch;
    [Test] procedure EditorArgs_VsCodeGetsGotoFileLine;
    [Test] procedure EditorArgs_SublimeGetsFileColonLine;
    [Test] procedure EditorArgs_NoLine_OnlyQuotedFile;
  end;

implementation

uses
  uProjectFileNav;

procedure TTestProjectFileNav.Opener_ProjectSource_DprAndDpk;
begin
  Assert.AreEqual<Integer>(Ord(ffoProjectSource),
    Ord(FindingFileOpenerOf('C:\p\Project1.dpr')), '.dpr');
  Assert.AreEqual<Integer>(Ord(ffoProjectSource),
    Ord(FindingFileOpenerOf('C:\p\MyPkg.dpk')), '.dpk');
end;

procedure TTestProjectFileNav.Opener_ProjectXml_DprojAndGroupproj;
begin
  Assert.AreEqual<Integer>(Ord(ffoProjectXml),
    Ord(FindingFileOpenerOf('C:\p\Project1.dproj')), '.dproj');
  Assert.AreEqual<Integer>(Ord(ffoProjectXml),
    Ord(FindingFileOpenerOf('C:\p\Group.groupproj')), '.groupproj');
end;

procedure TTestProjectFileNav.Opener_FormText_DfmAndLfm;
begin
  Assert.AreEqual<Integer>(Ord(ffoFormText),
    Ord(FindingFileOpenerOf('C:\p\Unit1.dfm')), '.dfm');
  Assert.AreEqual<Integer>(Ord(ffoFormText),
    Ord(FindingFileOpenerOf('C:\p\Unit1.lfm')), '.lfm');
end;

procedure TTestProjectFileNav.Opener_Unit_PasIncAndNoExtension;
begin
  Assert.AreEqual<Integer>(Ord(ffoUnit),
    Ord(FindingFileOpenerOf('C:\p\Unit1.pas')), '.pas');
  Assert.AreEqual<Integer>(Ord(ffoUnit),
    Ord(FindingFileOpenerOf('C:\p\defs.inc')), '.inc');
  Assert.AreEqual<Integer>(Ord(ffoUnit),
    Ord(FindingFileOpenerOf('C:\p\README')), 'ohne Endung');
  // Endung nur am Ende: ein Ordner 'x.dproj' macht die Datei nicht dazu.
  Assert.AreEqual<Integer>(Ord(ffoUnit),
    Ord(FindingFileOpenerOf('C:\x.dproj\Unit1.pas')), 'Ordnername zaehlt nicht');
end;

procedure TTestProjectFileNav.Opener_IgnoresCase;
begin
  Assert.AreEqual<Integer>(Ord(ffoProjectXml),
    Ord(FindingFileOpenerOf('C:\P\PROJECT1.DPROJ')), 'DPROJ');
  Assert.AreEqual<Integer>(Ord(ffoProjectSource),
    Ord(FindingFileOpenerOf('C:\P\Project1.Dpr')), 'Dpr');
end;

procedure TTestProjectFileNav.ProjectFileFinding_OnlyFourEndings;
begin
  Assert.IsTrue(IsProjectFileFinding('a.dpr'), '.dpr');
  Assert.IsTrue(IsProjectFileFinding('a.dpk'), '.dpk');
  Assert.IsTrue(IsProjectFileFinding('a.dproj'), '.dproj');
  Assert.IsTrue(IsProjectFileFinding('a.groupproj'), '.groupproj');
  Assert.IsFalse(IsProjectFileFinding('a.pas'), '.pas');
  Assert.IsFalse(IsProjectFileFinding('a.dfm'), '.dfm');
  // Lazarus-Projektdateien gehoeren nicht zur Delphi-Familie SCA209-217.
  Assert.IsFalse(IsProjectFileFinding('a.lpi'), '.lpi');
end;

procedure TTestProjectFileNav.ScanTarget_OnlyDprojAndGroupproj;
begin
  Assert.IsTrue(IsProjectScanTarget('C:\p\Project1.dproj'), '.dproj');
  Assert.IsTrue(IsProjectScanTarget('C:\p\Group.groupproj'), '.groupproj');
  Assert.IsTrue(IsProjectScanTarget('  C:\p\Project1.DPROJ  '),
    'Leerraum aus dem Eingabefeld zaehlt nicht');
  Assert.IsFalse(IsProjectScanTarget('C:\p'), 'Ordner');
  Assert.IsFalse(IsProjectScanTarget('C:\p\Project1.dpr'),
    '.dpr ist kein Scan-Ziel des Plugins');
  Assert.IsFalse(IsProjectScanTarget(''), 'leer');
end;

procedure TTestProjectFileNav.EditorArgs_NotepadGetsOnlyQuotedFile;
begin
  Assert.AreEqual('"C:\my dir\Project1.dproj"',
    TextEditorArgs('C:\Windows\System32\notepad.exe',
      'C:\my dir\Project1.dproj', 42),
    'der Windows-Editor kennt keinen Zeilenschalter');
end;

procedure TTestProjectFileNav.EditorArgs_NotepadPlusPlusGetsLineSwitch;
begin
  Assert.AreEqual('-n42 "C:\p\Project1.dproj"',
    TextEditorArgs('C:\Program Files\Notepad++\NOTEPAD++.EXE',
      'C:\p\Project1.dproj', 42));
end;

procedure TTestProjectFileNav.EditorArgs_VsCodeGetsGotoFileLine;
begin
  Assert.AreEqual('-g "C:\my dir\Project1.dproj:7"',
    TextEditorArgs('C:\Users\x\AppData\Local\Programs\Microsoft VS Code\Code.exe',
      'C:\my dir\Project1.dproj', 7));
end;

procedure TTestProjectFileNav.EditorArgs_SublimeGetsFileColonLine;
begin
  Assert.AreEqual('"C:\p\Project1.dproj:3"',
    TextEditorArgs('sublime_text.exe', 'C:\p\Project1.dproj', 3));
end;

procedure TTestProjectFileNav.EditorArgs_NoLine_OnlyQuotedFile;
begin
  Assert.AreEqual('"C:\p\Project1.dproj"',
    TextEditorArgs('notepad++.exe', 'C:\p\Project1.dproj', 0),
    'ohne Zeile kein Schalter');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestProjectFileNav);

end.
