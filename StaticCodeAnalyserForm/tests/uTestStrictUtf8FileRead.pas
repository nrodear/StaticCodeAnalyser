unit uTestStrictUtf8FileRead;

// Tests fuer SCA220 StrictUtf8FileRead (uStrictUtf8FileRead,
// Konzept_SCA219_220_2026-12-19) und die RTL-Belege, warum es KEINE
// Editorhilfe gibt (Rtl_*): sie lesen echte UTF-16- und ANSI-Bytes.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestStrictUtf8FileRead = class
  public
    [Test] procedure BuildLogRemake_ScanForLogFile_Reported;
    [Test] procedure Message_NamesErrorAndRemedy;
    [Test] procedure SinkForms_EachReported;
    [Test] procedure TryFinallyOnly_Reported;
    [Test] procedure CallInHandler_Reported;
  end;

  [TestFixture]
  TTestStrictUtf8FileReadNeg = class
  public
    [Test] procedure InTryExcept_NoFinding;
    [Test] procedure TryFinallyInsideTryExcept_NoFinding;
    [Test] procedure WithoutOrOtherEncoding_NoFinding;
    [Test] procedure TolerantInstance_NoFinding;
    [Test] procedure Writing_NoFinding;
    [Test] procedure CommentAndLiteral_NoFinding;
    [Test] procedure InitializationSection_KnownFalseNegative;
  end;

  // Belege fuer den Entscheid "keine Editorhilfe" (RTL 23.0/37.0).
  [TestFixture]
  TTestStrictUtf8FileReadRtl = class
  public
    [Test] procedure Rtl_StrictUtf8_RaisesOnAnsiAndUtf16;
    [Test] procedure Rtl_TolerantUtf8Instance_DoesNotRaise;
    [Test] procedure Rtl_LoadWithoutEncoding_ReadsUtf8NoBomAsAnsi;
  end;

  // Die drei Eigenfunde im Engine-Code (2026-12-19) lesen jetzt tolerant
  // (uCrashDiag.ReadSourceTextPortable): UTF-16 und ANSI werfen nicht mehr,
  // gueltiges UTF-8 liest sich wie vorher.
  [TestFixture]
  TTestStrictUtf8EngineReaders = class
  public
    [Test] procedure Yaml_ParseFile_Utf8Utf16Ansi;
    [Test] procedure PathOverrides_Load_Utf8Utf16Ansi;
    [Test] procedure Baseline_Apply_Utf16File;
  end;

implementation

// noinspection-file StrictUtf8FileRead
// Testdaten werden absichtlich streng als UTF-8 gelesen (SCA220 akzeptiert).

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Generics.Collections,
  Winapi.Windows,
  uSCAConsts, uMethodd12, uStrictUtf8FileRead,
  uYamlSubsetParser, uPathOverrides, uBaseline,
  uTestFindingHelper;

const
  NL = #13#10;

function UnitSrc(const ABody: string): string;
begin
  Result :=
    'unit t;' + NL +
    'interface' + NL +
    'uses System.SysUtils, System.Classes, System.IOUtils, System.IniFiles;' + NL +
    'procedure Run(L: TStrings; const F: string);' + NL +
    'implementation' + NL +
    'procedure Run(L: TStrings; const F: string);' + NL +
    'begin' + NL +
    ABody +
    'end;' + NL +
    'end.';
end;

procedure AssertOneAt(const ASrc, AMarker, AWhy: string);
var
  F : TObjectList<TLeakFinding>;
begin
  F := TFindingHelper.FindingsOf(ASrc);
  try
    Assert.AreEqual<Integer>(1, TFindingHelper.Count(F, fkStrictUtf8FileRead),
      AWhy + ': genau ein SCA220-Fund');
    Assert.AreEqual(TFindingHelper.LineOf(ASrc, AMarker),
      TFindingHelper.FirstOf(F, fkStrictUtf8FileRead).LineNumber,
      AWhy + ': Fund an der Lesezeile');
  finally
    F.Free;
  end;
end;

procedure AssertNone(const ASrc, AWhy: string);
var
  F : TObjectList<TLeakFinding>;
begin
  F := TFindingHelper.FindingsOf(ASrc);
  try
    Assert.AreEqual<Integer>(0, TFindingHelper.Count(F, fkStrictUtf8FileRead), AWhy);
  finally
    F.Free;
  end;
end;

{ TTestStrictUtf8FileRead }

// Nachbau des Anlass-Falls (Hilfsmethode eines Compile-Notifiers).
procedure TTestStrictUtf8FileRead.BuildLogRemake_ScanForLogFile_Reported;
var
  Src : string;
begin
  Src :=
    'unit BuildLogRemake;' + NL +
    'interface' + NL +
    'uses System.SysUtils, System.Classes, ToolsAPI;' + NL +
    'type' + NL +
    '  TBuildCapture = class(TInterfacedObject, IOTACompileNotifier)' + NL +
    '    FLines: TStringList;' + NL +
    '    procedure ScanForLogFile;' + NL +
    '  end;' + NL +
    'implementation' + NL +
    'procedure TBuildCapture.ScanForLogFile;' + NL +
    'var' + NL +
    '  Found: string;' + NL +
    'begin' + NL +
    '  FindNewestLogFile(Found);' + NL +
    '  if Found <> '''' then' + NL +
    '    FLines.LoadFromFile(Found, TEncoding.UTF8);' + NL +
    'end;' + NL +
    'end.';
  AssertOneAt(Src, 'FLines.LoadFromFile(Found', 'Anlass-Fall');
end;

procedure TTestStrictUtf8FileRead.Message_NamesErrorAndRemedy;
var
  F : TObjectList<TLeakFinding>;
  M : string;
begin
  F := TFindingHelper.FindingsOf(UnitSrc('  L.LoadFromFile(F, TEncoding.UTF8);' + NL));
  try
    Assert.AreEqual<Integer>(1, TFindingHelper.Count(F, fkStrictUtf8FileRead));
    M := TFindingHelper.FirstOf(F, fkStrictUtf8FileRead).Message;
    Assert.Contains(M, 'LoadFromFile', 'Aufruf');
    Assert.Contains(M, 'EEncodingError', 'Folge');
    Assert.Contains(M, 'UTF-16 or ANSI', 'Ausloeser');
    Assert.Contains(M, 'try..except', 'Abhilfe');
  finally
    F.Free;
  end;
end;

procedure TTestStrictUtf8FileRead.SinkForms_EachReported;
begin
  AssertOneAt(UnitSrc('  L.Text := TFile.ReadAllText(F, TEncoding.UTF8);' + NL),
    'ReadAllText', 'TFile.ReadAllText');
  AssertOneAt(UnitSrc('  L.AddStrings(TFile.ReadAllLines(F, System.SysUtils.TEncoding.UTF8));' + NL),
    'ReadAllLines', 'TFile.ReadAllLines qualifiziert');
  AssertOneAt(UnitSrc('  R := TStreamReader.Create(F, TEncoding.UTF8, True);' + NL),
    'TStreamReader', 'TStreamReader auch mit DetectBOM');
  AssertOneAt(UnitSrc('  L.LoadFromStream(S, TUTF8Encoding.Create);' + NL),
    'LoadFromStream', 'TUTF8Encoding.Create ist streng');
  AssertOneAt(UnitSrc('  Ini := TMemIniFile.Create(F, TEncoding.UTF8);' + NL),
    'TMemIniFile', 'TMemIniFile liest per LoadFromFile');
  AssertOneAt(UnitSrc('  L.LoadFromFile ( F , TEncoding . UTF8 ) ;' + NL),
    'LoadFromFile', 'Leerraum im Aufruf');
end;

procedure TTestStrictUtf8FileRead.TryFinallyOnly_Reported;
begin
  AssertOneAt(UnitSrc(
    '  L.BeginUpdate;' + NL +
    '  try' + NL +
    '    L.LoadFromFile(F, TEncoding.UTF8);' + NL +
    '  finally' + NL +
    '    L.EndUpdate;' + NL +
    '  end;' + NL), 'L.LoadFromFile', 'try..finally schuetzt nicht');
end;

procedure TTestStrictUtf8FileRead.CallInHandler_Reported;
begin
  AssertOneAt(UnitSrc(
    '  try' + NL +
    '    L.LoadFromFile(F);' + NL +
    '  except' + NL +
    '    L.LoadFromFile(F + ''.bak'', TEncoding.UTF8);' + NL +
    '  end;' + NL), 'TEncoding.UTF8', 'Aufruf im Handler ist ungeschuetzt');
end;

{ TTestStrictUtf8FileReadNeg }

procedure TTestStrictUtf8FileReadNeg.InTryExcept_NoFinding;
begin
  AssertNone(UnitSrc(
    '  try' + NL +
    '    L.LoadFromFile(F, TEncoding.UTF8);' + NL +
    '  except' + NL +
    '    on E: EEncodingError do' + NL +
    '      L.LoadFromFile(F);' + NL +
    '  end;' + NL), 'im try-Teil eines try..except');
end;

procedure TTestStrictUtf8FileReadNeg.TryFinallyInsideTryExcept_NoFinding;
begin
  AssertNone(UnitSrc(
    '  try' + NL +
    '    S := TFileStream.Create(F, fmOpenRead);' + NL +
    '    try' + NL +
    '      L.LoadFromStream(S, TEncoding.UTF8);' + NL +
    '    finally' + NL +
    '      S.Free;' + NL +
    '    end;' + NL +
    '  except' + NL +
    '    L.Clear;' + NL +
    '  end;' + NL), 'verschachteltes try..finally im try..except');
end;

procedure TTestStrictUtf8FileReadNeg.WithoutOrOtherEncoding_NoFinding;
begin
  AssertNone(UnitSrc(
    '  L.LoadFromFile(F);' + NL +
    '  L.LoadFromFile(F, TEncoding.Unicode);' + NL +
    '  L.LoadFromFile(F, FEncoding);' + NL +
    '  L.Text := TFile.ReadAllText(F);' + NL +
    '  Bmp.LoadFromFile(F);' + NL), 'ohne bzw. mit anderer Kodierung');
end;

procedure TTestStrictUtf8FileReadNeg.TolerantInstance_NoFinding;
begin
  AssertNone(UnitSrc(
    '  L.LoadFromFile(F, TUTF8Encoding.Create(CP_UTF8, 0, 0));' + NL),
    'tolerante Instanz ohne MB_ERR_INVALID_CHARS');
end;

procedure TTestStrictUtf8FileReadNeg.Writing_NoFinding;
begin
  AssertNone(UnitSrc(
    '  L.SaveToFile(F, TEncoding.UTF8);' + NL +
    '  TFile.WriteAllText(F, L.Text, TEncoding.UTF8);' + NL), 'Schreiben');
end;

procedure TTestStrictUtf8FileReadNeg.CommentAndLiteral_NoFinding;
begin
  AssertNone(UnitSrc(
    '  // L.LoadFromFile(F, TEncoding.UTF8);' + NL +
    '  { TFile.ReadAllText(F, TEncoding.UTF8) }' + NL +
    '  L.Add(''LoadFromFile(F, TEncoding.UTF8)'');' + NL), 'Kommentar und Literal');
end;

// Der Parser ueberspringt initialization/finalization (uParser2) - dort
// bleibt die Regel stumm. Haelt die Grenze fest.
procedure TTestStrictUtf8FileReadNeg.InitializationSection_KnownFalseNegative;
var
  Src : string;
begin
  Src :=
    'unit t;' + NL +
    'interface' + NL +
    'implementation' + NL +
    'uses System.Classes, System.SysUtils;' + NL +
    'var G: TStringList;' + NL +
    'initialization' + NL +
    '  G := TStringList.Create;' + NL +
    '  G.LoadFromFile(''cfg.txt'', TEncoding.UTF8);' + NL +
    'end.';
  AssertNone(Src, 'initialization wird nicht geparst (bekannte Grenze)');
end;

{ TTestStrictUtf8FileReadRtl }

function TempFileWith(const ABytes: TBytes): string;
begin
  Result := TPath.GetTempFileName;
  TFile.WriteAllBytes(Result, ABytes);
end;

function AnsiBytes: TBytes;
begin
  // 'Gr' + #$FC (ue in Windows-1252) + 'n' - kein gueltiges UTF-8.
  Result := TBytes.Create($47, $72, $FC, $6E, $0D, $0A);
end;

function Utf16Bytes: TBytes;
begin
  // UTF-16LE mit BOM: FF FE ist kein gueltiges UTF-8.
  Result := TBytes.Create($FF, $FE, $41, $00, $0D, $00, $0A, $00);
end;

procedure LoadStrict(const AFile: string);
var
  L : TStringList;
begin
  L := TStringList.Create;
  try
    L.LoadFromFile(AFile, TEncoding.UTF8);
  finally
    L.Free;
  end;
end;

procedure TTestStrictUtf8FileReadRtl.Rtl_StrictUtf8_RaisesOnAnsiAndUtf16;
var
  F : string;
begin
  // System.SysUtils.pas: TUTF8Encoding.Create -> MB_ERR_INVALID_CHARS,
  // TEncoding.GetString -> EEncodingError(SNoMappingForUnicodeCharacter).
  F := TempFileWith(AnsiBytes);
  try
    Assert.WillRaise(procedure begin LoadStrict(F); end, EEncodingError,
      'ANSI-Datei');
  finally
    TFile.Delete(F);
  end;
  F := TempFileWith(Utf16Bytes);
  try
    Assert.WillRaise(procedure begin LoadStrict(F); end, EEncodingError,
      'UTF-16-Datei mit BOM');
  finally
    TFile.Delete(F);
  end;
end;

procedure TTestStrictUtf8FileReadRtl.Rtl_TolerantUtf8Instance_DoesNotRaise;
var
  Enc : TEncoding;
  L   : TStringList;

  procedure ReadTolerant(const ABytes: TBytes; const AWhat: string);
  var
    F : string;
  begin
    F := TempFileWith(ABytes);
    try
      L.LoadFromFile(F, Enc);
      Assert.IsTrue(L.Count > 0, AWhat + ': gelesen ohne Ausnahme');
    finally
      TFile.Delete(F);
    end;
  end;

begin
  // Flags 0 statt MB_ERR_INVALID_CHARS: ungueltige Bytes werden U+FFFD.
  // Die Instanz muss der Aufrufer freigeben (TStrings.SetEncoding klont
  // Nicht-Standard-Kodierungen) - darum keine Ein-Zeilen-Editorhilfe.
  Enc := TUTF8Encoding.Create(CP_UTF8, 0, 0);
  L := TStringList.Create;
  try
    ReadTolerant(AnsiBytes, 'ANSI');
    ReadTolerant(Utf16Bytes, 'UTF-16');
  finally
    L.Free;
    Enc.Free;
  end;
end;

procedure TTestStrictUtf8FileReadRtl.Rtl_LoadWithoutEncoding_ReadsUtf8NoBomAsAnsi;
var
  F : string;
  L : TStringList;
begin
  // Ohne Kodierung: BOM-Erkennung, sonst TEncoding.Default = ANSI
  // (System.Classes.pas TStrings.Create/LoadFromStream). Eine UTF-8-Datei
  // ohne BOM aendert damit ihre Bedeutung - die Ersetzung "Kodierung
  // weglassen" ist keine gleichwertige Editorhilfe.
  if GetACP = CP_UTF8 then
  begin
    Assert.Pass('ANSI-Codepage ist UTF-8 - Beleg hier nicht moeglich');
    Exit;
  end;
  F := TempFileWith(TBytes.Create($C3, $BC));   // 'ue' in UTF-8, ohne BOM
  L := TStringList.Create;
  try
    L.LoadFromFile(F);
    Assert.AreNotEqual(string(#$00FC), L[0], 'als ANSI gelesen, nicht als UTF-8');
    L.LoadFromFile(F, TEncoding.UTF8);
    Assert.AreEqual(string(#$00FC), L[0], 'streng UTF-8 liest es richtig');
  finally
    L.Free;
    TFile.Delete(F);
  end;
end;

{ TTestStrictUtf8EngineReaders }

const
  UE = #$00FC;   // u-Umlaut, Quelltext bleibt ASCII

// Text in drei Kodierungen: UTF-8 ohne BOM, UTF-16LE mit BOM, ANSI.
function EncodedFile(const AText: string; AKind: Integer): string;
var
  B : TBytes;
begin
  case AKind of
    0: B := TEncoding.UTF8.GetBytes(AText);
    1: B := TEncoding.Unicode.GetPreamble + TEncoding.Unicode.GetBytes(AText);
  else
    B := TEncoding.ANSI.GetBytes(AText);
  end;
  Result := TempFileWith(B);
end;

procedure TTestStrictUtf8EngineReaders.Yaml_ParseFile_Utf8Utf16Ansi;
const
  KIND_NAMES : array[0..2] of string = ('UTF-8', 'UTF-16', 'ANSI');
var
  K    : Integer;
  F    : string;
  Root : TYamlNode;
begin
  for K := 0 to 2 do
  begin
    F := EncodedFile('name: Gr' + UE + 'n' + NL, K);
    try
      Root := TYamlParser.ParseFile(F);
      try
        Assert.AreEqual('Gr' + UE + 'n', Root.GetString('name'),
          KIND_NAMES[K] + ': Wert gelesen');
      finally
        Root.Free;
      end;
    finally
      TFile.Delete(F);
    end;
  end;
end;

procedure TTestStrictUtf8EngineReaders.PathOverrides_Load_Utf8Utf16Ansi;
var
  K : Integer;
  F : string;
begin
  for K := 0 to 2 do
  begin
    F := EncodedFile('; Gr' + UE + 'n' + NL + '[PathOverrides]' + NL +
      '**\gr' + UE + 'n\** = drop:*' + NL, K);
    try
      TPathOverrides.Clear;
      TPathOverrides.Load(F);
      Assert.AreEqual<Integer>(1, TPathOverrides.RuleCount,
        'Kodierung ' + IntToStr(K) + ': Regel geladen');
    finally
      TPathOverrides.Clear;
      TFile.Delete(F);
    end;
  end;
end;

procedure TTestStrictUtf8EngineReaders.Baseline_Apply_Utf16File;
var
  List    : TObjectList<TLeakFinding>;
  F, Text : string;
  Dropped : Integer;

  function NewOne: TLeakFinding;
  begin
    Result := TLeakFinding.New(TPath.Combine(TPath.GetTempPath, 'gr' + UE + 'n.pas'),
      'TFoo.Bar', 10, 'Detail', fkEmptyBlock);
  end;

begin
  F := TPath.GetTempFileName;
  try
    List := TObjectList<TLeakFinding>.Create(True);
    try
      List.Add(NewOne);
      TBaseline.Write(List, F, TBaselineScope.ByFileName);
    finally
      List.Free;
    end;
    // Dieselbe Baseline von Hand als UTF-16 gespeichert.
    Text := TFile.ReadAllText(F, TEncoding.UTF8);
    TFile.WriteAllText(F, Text, TEncoding.Unicode);
    List := TObjectList<TLeakFinding>.Create(True);
    try
      List.Add(NewOne);
      Dropped := TBaseline.Apply(List, F, TBaselineScope.ByFileName);
      Assert.AreEqual<Integer>(1, Dropped, 'UTF-16-Baseline greift');
    finally
      List.Free;
    end;
  finally
    TFile.Delete(F);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestStrictUtf8FileRead);
  TDUnitX.RegisterTestFixture(TTestStrictUtf8FileReadNeg);
  TDUnitX.RegisterTestFixture(TTestStrictUtf8FileReadRtl);
  TDUnitX.RegisterTestFixture(TTestStrictUtf8EngineReaders);

end.
