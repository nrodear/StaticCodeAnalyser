unit uTestLinuxParity;

// Linux-Paritaet (2026-12-17): Win64-CLI gegen Linux-ELF auf dem jvcl-
// Korpus wich um 1.027 / 25 Funde ab. Drei Ursachen, hier je ihr Vertrag:
//
//  1. Gross/Klein: Linux fand zur ABOUT.PAS die ABOUT.DFM nicht
//     (ChangeFileExt(.., '.dfm') + FileExists; 960 DFM-Funde) und zu
//     '{$I HTMLHLP.INC}' die HtmlHlp.inc nicht (SCA013 HtmlHlp.pas:704).
//     -> TPathCase: rein, mit injizierbarer Dateiliste; die Tests
//     simulieren ein Gross/Klein unterscheidendes Dateisystem.
//  2. Kodierung: unter POSIX ist TEncoding.Default UTF-8; der GUID-Index
//     (TryLoadLinesWithFallback) verlor jede BOM-lose Nicht-UTF-8-Datei
//     (SCA198). -> DecodeSourceBytes/ReadSourceTextPortable muessen unter
//     Windows BYTEGLEICH zur RTL lesen (dort SourceAnsiEncoding = Default).
//  3. Reihenfolge: readdir liefert unter Linux Hash-Reihenfolge. ScanRec
//     sortiert je Verzeichnis nach TPathCase.CompareNames - auf NTFS genau
//     die Reihenfolge von FindFirst (die Windows-Ausgabe bleibt gleich).
//
// Unter Windows ist TPathCase.OnDisk die Identitaet; der POSIX-Weg laeuft
// hier ueber ResolveWith/ResolveOnFileSystem, die auf allen Plattformen
// uebersetzt sind.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestLinuxParity = class
  private
    FDir : string;
    function W(const ARel: string; const ABytes: TArray<Byte>): string;
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;

    // --- 1. Gross/Klein --------------------------------------------------
    [Test] procedure PickEntry_ExactWins;
    [Test] procedure PickEntry_CaseInsensitiveHit;
    [Test] procedure PickEntry_Ambiguous_TakesOrdinalSmallest;
    [Test] procedure PickEntry_NoMatch_Empty;
    [Test] procedure ResolveWith_CaseSensitiveFs_FindsUpperCaseDfm;
    [Test] procedure ResolveWith_CaseSensitiveFs_FindsInclude;
    [Test] procedure ResolveWith_CaseSensitiveFs_ResolvesDirSegments;
    [Test] procedure ResolveWith_ExactHit_ListsNoDirectory;
    [Test] procedure ResolveWith_Missing_Empty;
    [Test] procedure OnDisk_Windows_IsIdentity;
    [Test] procedure ResolveOnFileSystem_Windows_ExactAndMissing;

    // --- 2. Kodierung ----------------------------------------------------
    [Test] procedure ReadSourceTextPortable_EqualsRtl_AllEncodings;
    [Test] procedure LoadSourceLinesDefault_EqualsLoadFromFile;
    [Test] procedure DecodeSourceBytesUtf8First_ValidUtf8IsUtf8;
    [Test] procedure DecodeSourceBytes_NoBomAnsi_IsCp1252;
    [Test] procedure TryLoadLinesWithFallback_AnsiFile_KeepsGuid;

    // --- 3. Reihenfolge --------------------------------------------------
    [Test] procedure CompareNames_NtfsOrder;
    [Test] procedure CompareNames_SameFold_OrdinalTieBreak;
    [Test] procedure CompareNames_EqualsFindFirstOnThisDisk;
    [Test] procedure ScanRec_OrderIsSortedPerDirectory;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  uCrashDiag,
  uStaticFiles,
  uFileTextCache;

type
  // Simuliertes POSIX-Dateisystem: Verzeichnis -> Eintraege, exakte
  // Schreibweise. Zaehlt die Verzeichnis-Listungen.
  TFakeFs = class
  public
    Dirs     : TDictionary<string, TArray<string>>;
    Listings : Integer;
    constructor Create;
    destructor Destroy; override;
    function Exists(const APath: string): Boolean;
    function List(const ADir: string): TArray<string>;
    function Resolve(const APath: string): string;
  end;

constructor TFakeFs.Create;
begin
  inherited Create;
  Dirs := TDictionary<string, TArray<string>>.Create;
end;

destructor TFakeFs.Destroy;
begin
  Dirs.Free;
  inherited;
end;

function TFakeFs.Exists(const APath: string): Boolean;
var
  P    : Integer;
  Name : string;
  E    : string;
  Ents : TArray<string>;
begin
  if Dirs.ContainsKey(APath) then Exit(True);
  P := LastDelimiter('/\', APath);
  if P = 0 then Exit(False);
  Name := Copy(APath, P + 1, MaxInt);
  if not Dirs.TryGetValue(Copy(APath, 1, P - 1), Ents) then Exit(False);
  for E in Ents do
    if E = Name then Exit(True);   // exakt: case-sensitiv wie ext4
  Result := False;
end;

function TFakeFs.List(const ADir: string): TArray<string>;
begin
  Inc(Listings);
  if not Dirs.TryGetValue(ADir, Result) then
    Result := nil;
end;

function TFakeFs.Resolve(const APath: string): string;
begin
  Result := TPathCase.ResolveWith(APath,
    function(S: string): Boolean
    begin
      Result := Exists(S);
    end,
    function(S: string): TArray<string>
    begin
      Result := List(S);
    end);
end;

// Die jvcl-Lage: JvDBExplorer mit Grossbuchstaben-Endungen, ErrLook mit
// HtmlHlp.inc, das Include schreibt HTMLHLP.INC.
function JvclFs: TFakeFs;
begin
  Result := TFakeFs.Create;
  Result.Dirs.Add('/c', ['jvcl']);
  Result.Dirs.Add('/c/jvcl', ['examples', 'devtools']);
  Result.Dirs.Add('/c/jvcl/examples', ['JvDBExplorer']);
  Result.Dirs.Add('/c/jvcl/examples/JvDBExplorer',
    ['ABOUT.DFM', 'ABOUT.PAS', 'Childwin2.dfm', 'Childwin2.pas', 'HexDump.pas']);
  Result.Dirs.Add('/c/jvcl/devtools', ['ErrLook']);
  Result.Dirs.Add('/c/jvcl/devtools/ErrLook', ['src']);
  Result.Dirs.Add('/c/jvcl/devtools/ErrLook/src',
    ['HtmlHlp.inc', 'HtmlHlp.pas', 'MainFrm.dfm', 'MainFrm.pas']);
end;

// Nur ASCII (Ord < $80); hohe Bytes kommen als TArray<Byte> dazu - kein
// Literal mit #$80..#$FF (HIGHCHARUNICODE OFF: #$80 waere U+20AC).
function B(const S: string): TArray<Byte>;
var
  i : Integer;
begin
  SetLength(Result, Length(S));
  for i := 1 to Length(S) do
  begin
    Assert.IsTrue(Ord(S[i]) < $80, 'B() nimmt nur ASCII');
    Result[i - 1] := Byte(Ord(S[i]));
  end;
end;

function H(const ABytes: array of Byte): TArray<Byte>;
var
  i : Integer;
begin
  SetLength(Result, Length(ABytes));
  for i := 0 to High(ABytes) do
    Result[i] := ABytes[i];
end;

{ TTestLinuxParity }

procedure TTestLinuxParity.Setup;
begin
  FDir := TPath.Combine(TPath.GetTempPath,
    'sca_linpar_' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(FDir);
end;

procedure TTestLinuxParity.TearDown;
begin
  try
    if TDirectory.Exists(FDir) then
      TDirectory.Delete(FDir, True);
  except
  end;
end;

function TTestLinuxParity.W(const ARel: string;
  const ABytes: TArray<Byte>): string;
begin
  Result := TPath.Combine(FDir, ARel);
  TDirectory.CreateDirectory(ExtractFileDir(Result));
  TFile.WriteAllBytes(Result, ABytes);
end;

// --- 1. Gross/Klein ---------------------------------------------------------

procedure TTestLinuxParity.PickEntry_ExactWins;
begin
  Assert.AreEqual('ABOUT.DFM',
    TPathCase.PickEntry('ABOUT.DFM', ['ABOUT.dfm', 'ABOUT.DFM']));
  Assert.AreEqual('ABOUT.dfm',
    TPathCase.PickEntry('ABOUT.dfm', ['ABOUT.DFM', 'ABOUT.dfm']));
end;

procedure TTestLinuxParity.PickEntry_CaseInsensitiveHit;
begin
  Assert.AreEqual('ABOUT.DFM',
    TPathCase.PickEntry('ABOUT.dfm', ['ABOUT.PAS', 'ABOUT.DFM', 'BDEPROP.DFM']));
  Assert.AreEqual('HtmlHlp.inc',
    TPathCase.PickEntry('HTMLHLP.INC', ['HtmlHlp.pas', 'HtmlHlp.inc']));
end;

procedure TTestLinuxParity.PickEntry_Ambiguous_TakesOrdinalSmallest;
begin
  // Linux erlaubt beide nebeneinander; ordinal 'A' < 'a' - deterministisch.
  Assert.AreEqual('About.dfm',
    TPathCase.PickEntry('ABOUT.dfm', ['about.dfm', 'About.dfm']));
end;

procedure TTestLinuxParity.PickEntry_NoMatch_Empty;
begin
  Assert.AreEqual('', TPathCase.PickEntry('ABOUT.fmx', ['ABOUT.DFM', 'ABOUT.PAS']));
  Assert.AreEqual('', TPathCase.PickEntry('', ['ABOUT.DFM']));
  Assert.AreEqual('', TPathCase.PickEntry('ABOUT.dfm', nil));
  // Gleiche Laenge, anderer Buchstabe: kein Praefix-/Teiltreffer.
  Assert.AreEqual('', TPathCase.PickEntry('ABOUT.dfn', ['ABOUT.DFM']));
end;

procedure TTestLinuxParity.ResolveWith_CaseSensitiveFs_FindsUpperCaseDfm;
var
  Fs : TFakeFs;
begin
  Fs := JvclFs;
  try
    // Der alte Linux-Weg: ChangeFileExt('ABOUT.PAS', '.dfm') existiert nicht.
    Assert.IsFalse(Fs.Exists('/c/jvcl/examples/JvDBExplorer/ABOUT.dfm'));
    Assert.AreEqual('/c/jvcl/examples/JvDBExplorer/ABOUT.DFM',
      Fs.Resolve('/c/jvcl/examples/JvDBExplorer/ABOUT.dfm'));
    // Klein geschriebene Formdatei bleibt, wie sie ist.
    Assert.AreEqual('/c/jvcl/examples/JvDBExplorer/Childwin2.dfm',
      Fs.Resolve('/c/jvcl/examples/JvDBExplorer/Childwin2.dfm'));
    // Rueckrichtung (PairedUnitFile): .DFM -> .pas -> ABOUT.PAS.
    Assert.AreEqual('/c/jvcl/examples/JvDBExplorer/ABOUT.PAS',
      Fs.Resolve('/c/jvcl/examples/JvDBExplorer/ABOUT.pas'));
    // Unit ohne Form: keine.
    Assert.AreEqual('', Fs.Resolve('/c/jvcl/examples/JvDBExplorer/HexDump.dfm'));
  finally
    Fs.Free;
  end;
end;

procedure TTestLinuxParity.ResolveWith_CaseSensitiveFs_FindsInclude;
var
  Fs : TFakeFs;
begin
  Fs := JvclFs;
  try
    Assert.AreEqual('/c/jvcl/devtools/ErrLook/src/HtmlHlp.inc',
      Fs.Resolve('/c/jvcl/devtools/ErrLook/src/HTMLHLP.INC'));
  finally
    Fs.Free;
  end;
end;

procedure TTestLinuxParity.ResolveWith_CaseSensitiveFs_ResolvesDirSegments;
var
  Fs : TFakeFs;
begin
  Fs := JvclFs;
  try
    // Auch Verzeichnis-Segmente (uses ... in 'Sub\X.pas', .dproj-Pfade).
    Assert.AreEqual('/c/jvcl/examples/JvDBExplorer/ABOUT.DFM',
      Fs.Resolve('/c/jvcl/EXAMPLES/jvdbexplorer/about.dfm'));
    // Ein Segment, das es in keiner Schreibweise gibt: nichts.
    Assert.AreEqual('', Fs.Resolve('/c/jvcl/samples/JvDBExplorer/ABOUT.dfm'));
  finally
    Fs.Free;
  end;
end;

procedure TTestLinuxParity.ResolveWith_ExactHit_ListsNoDirectory;
var
  Fs : TFakeFs;
begin
  Fs := JvclFs;
  try
    Assert.AreEqual('/c/jvcl/devtools/ErrLook/src/MainFrm.dfm',
      Fs.Resolve('/c/jvcl/devtools/ErrLook/src/MainFrm.dfm'));
    Assert.AreEqual(0, Fs.Listings, 'exakter Treffer darf kein Verzeichnis lesen');
    Fs.Resolve('/c/jvcl/devtools/ErrLook/src/MAINFRM.DFM');
    Assert.AreEqual(1, Fs.Listings, 'Verzeichnis existiert exakt: genau eine Listung');
  finally
    Fs.Free;
  end;
end;

procedure TTestLinuxParity.ResolveWith_Missing_Empty;
var
  Fs : TFakeFs;
begin
  Fs := JvclFs;
  try
    Assert.AreEqual('', Fs.Resolve(''));
    Assert.AreEqual('', Fs.Resolve('ABOUT.dfm'));        // kein Verzeichnisteil
    Assert.AreEqual('', Fs.Resolve('/ABOUT.dfm'));       // Wurzel
    Assert.AreEqual('', Fs.Resolve('/c/jvcl/examples/'));  // kein Name
    Assert.AreEqual('', Fs.Resolve('/x/y/z.dfm'));
  finally
    Fs.Free;
  end;
end;

procedure TTestLinuxParity.OnDisk_Windows_IsIdentity;
begin
  {$IFDEF MSWINDOWS}
  // Windows: kein Plattenzugriff, die gebildete Schreibweise bleibt -
  // sonst aenderte sich die Fund-Identitaet (ABOUT.dfm im SARIF).
  Assert.AreEqual('C:\gibt\es\nicht\ABOUT.dfm',
    TPathCase.OnDisk('C:\gibt\es\nicht\ABOUT.dfm'));
  Assert.AreEqual('', TPathCase.OnDisk(''));
  {$ELSE}
  Assert.Pass('nur Windows');
  {$ENDIF}
end;

procedure TTestLinuxParity.ResolveOnFileSystem_Windows_ExactAndMissing;
var
  F : string;
begin
  F := W('JvDBExplorer' + PathDelim + 'ABOUT.DFM',
    B('object AboutDlg: TAboutDlg'#13#10'end'#13#10));
  {$IFDEF MSWINDOWS}
  // Windows faltet selbst: der exakte Weg trifft, die Schreibweise bleibt.
  Assert.AreEqual(ChangeFileExt(F, '.dfm'),
    TPathCase.ResolveOnFileSystem(ChangeFileExt(F, '.dfm')));
  {$ENDIF}
  Assert.AreEqual(F, TPathCase.ResolveOnFileSystem(F));
  // Nicht da: der Pfad kommt unveraendert zurueck, der Aufrufer prueft.
  Assert.AreEqual(ChangeFileExt(F, '.fmx'),
    TPathCase.ResolveOnFileSystem(ChangeFileExt(F, '.fmx')));
  Assert.AreEqual(2, Integer(Length(TPathCase.ListDirNames(FDir)) +
    Length(TPathCase.ListDirNames(ExtractFileDir(F)))),
    'ListDirNames ohne . und ..: ein Ordner, eine Datei');
end;

// --- 2. Kodierung -----------------------------------------------------------

procedure TTestLinuxParity.ReadSourceTextPortable_EqualsRtl_AllEncodings;
// Zeile mit Umlaut/Euro in vier Kodierungen + gueltiges UTF-8 ohne BOM
// (Windows liest das als ANSI - der Vertrag ist "wie Windows", nicht
// "richtig") + leer.
var
  Files    : TArray<string>;
  F        : string;
  SL, SP   : TStringList;
  AnsiTxt  : TArray<Byte>;
  Utf8NB   : TArray<Byte>;
  Bom8     : TArray<Byte>;
  U16      : TArray<Byte>;
  U16B     : TArray<Byte>;
begin
  AnsiTxt := B('unit A; // ') + H([$E4, $F6, $FC, $80]) + B(#13#10'end.'#13#10);
  Utf8NB  := B('unit A; // ') + H([$C3, $A4, $E2, $82, $AC]) + B(#13#10'end.'#13#10);
  Bom8 := H([$EF, $BB, $BF]) + Utf8NB;
  U16  := TEncoding.Unicode.GetPreamble +
          TEncoding.Unicode.GetBytes('unit A; // '#$00E4#$20AC#13#10'end.'#13#10);
  U16B := TEncoding.BigEndianUnicode.GetPreamble +
          TEncoding.BigEndianUnicode.GetBytes('unit A; // '#$00E4#$20AC#13#10'end.'#13#10);
  Files := [W('ansi.pas', AnsiTxt), W('utf8bom.pas', Bom8),
            W('utf16le.pas', U16), W('utf16be.pas', U16B),
            W('utf8nobom.pas', Utf8NB), W('leer.pas', nil)];
  SL := TStringList.Create;
  SP := TStringList.Create;
  try
    for F in Files do
    begin
      {$IFDEF MSWINDOWS}
      // TFile.ReadAllText: Delphi 13 nimmt BOM-loses gueltiges UTF-8 als
      // UTF-8, Delphi 12 noch als ANSI - die portable Lesart folgt dem
      // Win64-Release (Delphi 13).
      {$IF CompilerVersion >= 37.0}
      Assert.AreEqual(TFile.ReadAllText(F), ReadSourceTextPortable(F),
        'ReadAllText-Lesart weicht von der RTL ab: ' + ExtractFileName(F));
      {$IFEND}
      SL.LoadFromFile(F);
      LoadSourceLinesPortable(SP, F);
      Assert.AreEqual(SL.Text, SP.Text,
        'LoadFromFile-Lesart weicht von der RTL ab: ' + ExtractFileName(F));
      {$ENDIF}
      // Default = TFile.ReadAllText (RTL): unter Delphi 12 liest sie
      // BOM-loses UTF-8 als ANSI, die portable Lesart als UTF-8 - fuer
      // utf8nobom.pas gilt die Gleichheit deshalb erst ab Delphi 13, wie
      // bei der ersten Pruefung oben. Produkt unveraendert.
      {$IF CompilerVersion < 37.0}
      if not SameText(ExtractFileName(F), 'utf8nobom.pas') then
      {$IFEND}
      Assert.AreEqual(ReadSourceTextPortable(F), ReadSourceTextDefault(F),
        ExtractFileName(F));
      LoadSourceLinesDefault(SL, F);
      LoadSourceLinesPortable(SP, F);
      Assert.AreEqual(SP.Text, SL.Text, ExtractFileName(F));
    end;
  finally
    SP.Free;
    SL.Free;
  end;
end;

procedure TTestLinuxParity.LoadSourceLinesDefault_EqualsLoadFromFile;
var
  F      : string;
  A, Bsl : TStringList;
begin
  F := W('ansi2.pas', B('unit B;'#13#10'// ') + H([$E4, $80, $9F]) +
    B(#13#10'end.'));
  A := TStringList.Create;
  Bsl := TStringList.Create;
  try
    {$IFDEF MSWINDOWS}
    A.LoadFromFile(F);
    {$ELSE}
    LoadSourceLinesPortable(A, F);
    {$ENDIF}
    LoadSourceLinesDefault(Bsl, F);
    Assert.AreEqual(A.Text, Bsl.Text);
    Assert.AreEqual(3, Bsl.Count);
    // Und die portable Lesart gibt unter Windows dieselben Zeilen.
    LoadSourceLinesPortable(Bsl, F);
    Assert.AreEqual(A.Text, Bsl.Text);
  finally
    Bsl.Free;
    A.Free;
  end;
end;

procedure TTestLinuxParity.DecodeSourceBytes_NoBomAnsi_IsCp1252;
begin
  // Unter Windows hier die Systemcodepage; der Testrechner ist 1252 wie
  // die POSIX-Tabelle. Unter POSIX ist es die feste Tabelle (E5).
  if SourceAnsiEncoding.CodePage <> 1252 then
    Assert.Pass('Systemcodepage ist nicht 1252');
  Assert.AreEqual(#$00E4#$20AC#$0178, DecodeSourceBytes(H([$E4, $80, $9F])));
  // UTF-8-BOM gewinnt vor der Codepage.
  Assert.AreEqual(#$00E4, DecodeSourceBytes(H([$EF, $BB, $BF, $C3, $A4])));
  Assert.AreEqual('', DecodeSourceBytes(nil));
end;

procedure TTestLinuxParity.DecodeSourceBytesUtf8First_ValidUtf8IsUtf8;
begin
  // Wie TFile.ReadAllText (Delphi 13): gueltiges UTF-8 ohne BOM ist UTF-8,
  // ein einziges ungueltiges Byte macht die Datei zu ANSI.
  Assert.AreEqual(#$00E4#$20AC, DecodeSourceBytesUtf8First(
    H([$C3, $A4, $E2, $82, $AC])));
  if SourceAnsiEncoding.CodePage = 1252 then
    Assert.AreEqual(#$00E4#$20AC, DecodeSourceBytesUtf8First(H([$E4, $80])));
  Assert.AreEqual(#$00E4, DecodeSourceBytesUtf8First(H([$EF, $BB, $BF, $C3, $A4])));
  Assert.AreEqual('', DecodeSourceBytesUtf8First(nil));
end;

procedure TTestLinuxParity.TryLoadLinesWithFallback_AnsiFile_KeepsGuid;
var
  F  : string;
  SL : TStringList;
begin
  // Wie jvcl/tests/filler/source/JvFillIntf.pas: ein Nicht-UTF-8-Byte im
  // Kommentar, die GUID muss lesbar bleiben (GUID-Index, SCA198).
  F := W('JvFillIntf.pas', B('unit JvFillIntf;'#13#10'// ') + H([$A9]) + B(
    ' 2002'#13#10'interface'#13#10 +
    'type'#13#10'  IFiller = interface'#13#10 +
    '  [''{62A7A17D-1E21-427E-861D-C92FBB9B09A6}'']'#13#10'  end;'#13#10));
  SL := TStringList.Create;
  try
    Assert.IsTrue(TryLoadLinesWithFallback(F, SL));
    Assert.AreEqual(7, SL.Count);
    Assert.AreEqual('  [''{62A7A17D-1E21-427E-861D-C92FBB9B09A6}'']', SL[5]);
    Assert.AreEqual('// '#$00A9' 2002', SL[1]);
  finally
    SL.Free;
  end;
end;

// --- 3. Reihenfolge ---------------------------------------------------------

procedure TTestLinuxParity.CompareNames_NtfsOrder;
const
  // NTFS: je UTF-16-Einheit gross gefaltet, dann ordinal. '.' (2E) < '1'
  // (31) < 'B' (42) < 'Z' (5A) < '[' (5B) < '_' (5F) < 'Ae' (C4).
  ERWARTET : array[0..8] of string = (
    'a.pas', 'A1.pas', 'ab.pas', 'a_b.pas', 'Childwin2.dfm', 'cHILDWIN2.pas',
    'z.pas', '[x].pas', #$00C4'rger.pas');
var
  Namen : TArray<string>;
  i     : Integer;
begin
  Namen := [#$00C4'rger.pas', 'z.pas', 'a_b.pas', '[x].pas', 'cHILDWIN2.pas',
            'ab.pas', 'A1.pas', 'Childwin2.dfm', 'a.pas'];
  TArray.Sort<string>(Namen, TComparer<string>.Construct(
    function(const L, R: string): Integer
    begin
      Result := TPathCase.CompareNames(L, R);
    end));
  for i := 0 to High(ERWARTET) do
    Assert.AreEqual(ERWARTET[i], Namen[i], 'Position ' + IntToStr(i));
end;

procedure TTestLinuxParity.CompareNames_SameFold_OrdinalTieBreak;
begin
  // Nur unter Linux moeglich: zwei Namen, gleich gefaltet.
  Assert.IsTrue(TPathCase.CompareNames('B.pas', 'b.pas') < 0);
  Assert.IsTrue(TPathCase.CompareNames('b.pas', 'B.pas') > 0);
  Assert.AreEqual(0, TPathCase.CompareNames('b.pas', 'b.pas'));
  Assert.IsTrue(TPathCase.CompareNames(#$00C4'.pas', #$00E4'.pas') < 0);
  Assert.IsTrue(TPathCase.SameName('ABOUT.DFM', 'about.dfm'));
  Assert.IsTrue(TPathCase.SameName(#$00C4'rger.pas', #$00E4'RGER.PAS'));
  Assert.IsFalse(TPathCase.SameName('ABOUT.DFM', 'ABOUT.DFMX'));
end;

procedure TTestLinuxParity.CompareNames_EqualsFindFirstOnThisDisk;
// Der Beleg "Windows bleibt gleich" im Kleinen: auf NTFS liefert FindFirst
// die Namen schon in CompareNames-Reihenfolge. (Auf FAT/Netzlaufwerken
// nicht - dort war die Reihenfolge nie fest.)
var
  N      : string;
  Platte : TArray<string>;
  Sortes : TArray<string>;
  i      : Integer;
begin
  for N in ['z.pas', 'A1.pas', 'a_b.pas', 'ab.pas', '[x].pas', 'Mid.pas',
            '_lead.pas', 'a.pas', #$00C4'rger.pas', '0.pas'] do
    W(N, B('unit X;'));
  Platte := TPathCase.ListDirNames(FDir);
  Sortes := Copy(Platte);
  TArray.Sort<string>(Sortes, TComparer<string>.Construct(
    function(const L, R: string): Integer
    begin
      Result := TPathCase.CompareNames(L, R);
    end));
  Assert.AreEqual(10, Integer(Length(Platte)));
  // Nur NTFS ordnet so; unter POSIX ist die readdir-Reihenfolge beliebig.
  {$IFDEF MSWINDOWS}
  for i := 0 to High(Platte) do
    Assert.AreEqual(Sortes[i], Platte[i], 'FindFirst-Position ' + IntToStr(i));
  {$ENDIF}
end;

procedure TTestLinuxParity.ScanRec_OrderIsSortedPerDirectory;
var
  L    : TStringList;
  Rel  : TArray<string>;
  i    : Integer;
const
  // Tiefensuche, je Verzeichnis sortiert; der Unterordner steht an SEINER
  // Stelle ('Sub' nach 'c_d.pas'), nicht am Ende.
  ERWARTET : array[0..5] of string = (
    'A.pas', 'b.pas', 'cd.pas', 'c_d.pas', 'Sub\x.pas', 'Sub\Y.pas');
begin
  W('b.pas', B('unit b;'));
  W('Sub\Y.pas', B('unit Y;'));
  W('c_d.pas', B('unit c_d;'));
  W('A.pas', B('unit A;'));
  W('zz.txt', B('kein Pascal'));
  W('Sub\x.pas', B('unit x;'));
  W('cd.pas', B('unit cd;'));
  L := TStaticFiles.GetAllPasFilesRecursive(FDir);
  try
    SetLength(Rel, L.Count);
    for i := 0 to L.Count - 1 do
      Rel[i] := ExtractRelativePath(IncludeTrailingPathDelimiter(FDir), L[i]);
    Assert.AreEqual(Integer(Length(ERWARTET)), Integer(Length(Rel)),
      string.Join('|', Rel));
    for i := 0 to High(ERWARTET) do
      Assert.AreEqual(ERWARTET[i].Replace('\', PathDelim), Rel[i],
        string.Join('|', Rel));
  finally
    L.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestLinuxParity);

end.
