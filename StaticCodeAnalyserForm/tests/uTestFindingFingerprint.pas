unit uTestFindingFingerprint;

// Tests fuer uFindingFingerprint (Phase-1-Quick-Win C.2).
// Pruefen:
//   * Snippet-Normalisierung ist stabil gegen Whitespace/Indent-Aenderungen
//   * Hash gleicher Code-Snippets in zwei Files ist identisch
//   * Hash bei Code-Aenderung unterschiedlich
//   * Empty/Missing-File liefert leeren Hash
//   * Baseline matched ueber contextHash auch nach Line-Drift

interface

uses
  DUnitX.TestFramework,
  System.SysUtils, System.Classes, System.IOUtils,
  System.Generics.Collections,
  uMethodd12, uSCAConsts, uFindingFingerprint, uBaseline;

type
  [TestFixture]
  TTestFindingFingerprint = class
  strict private
    function WriteTempPas(const Body: string): string;
    function MakeFinding(const FileName: string; LineNo: Integer): TLeakFinding;
  public
    // Die PathMode-Tests setzen den Fingerprint-Modus um und raeumen ihn
    // im eigenen finally wieder auf; die uebrigen Tests SETZEN den
    // Default stillschweigend VORAUS. Setup/TearDown macht diese
    // Voraussetzung explizit, statt sie von der Disziplin fremder
    // Fixtures abhaengig zu machen (Audit 2026-08-08).
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;

    [Test] procedure Normalize_StripsLeadingAndTrailingWS;
    [Test] procedure Normalize_CollapsesWhitespaceRuns;
    [Test] procedure Normalize_DropsEmptyLines;
    [Test] procedure Normalize_TabsEqualToSpaces;

    [Test] procedure ContextHash_SameSnippetEqualHash;
    [Test] procedure ContextHash_DifferentSnippetDifferentHash;
    [Test] procedure ContextHash_MissingFileReturnsEmpty;
    [Test] procedure ContextHash_StableAgainstReIndent;

    [Test] procedure Baseline_MatchesViaContextHashAfterLineDrift;
    [Test] procedure Baseline_FallbackToLegacyFingerprintForOldBaseline;
    [Test] procedure PathMode_DistinguishesSameFileNameInFolders;
    [Test] procedure PathMode_EmptyRootFallsBackToFileName;
    [Test] procedure PathMode_MarkerMismatch_Warns;

    // E4 C (2026-11-14): PrefillContextHashMemo - dieselben Hashes und
    // dieselbe Zaehlung wie der Einzelaufruf je Fund, Datei fuer Datei
    // gelesen, kein Text bleibt im Cache (auch bei gemischter Liste).
    [Test] procedure Prefill_SameHashesAndCount_ReleasesText;
    [Test] procedure Prefill_WithoutSkip_HashesReadErrorsToo;
  end;

implementation

// noinspection-file BeginEndRequired, NestedTry
// Temp-Datei-Tests brauchen geschachtelte try/finally-Ketten und
// Guard-Einzeiler - idiomatisches Testmuster dieser Unit.

uses
  System.JSON,
  uFileTextCache;   // TFileTextCache/gFileTextCache - eigener Cache je Prefill-Test

const
  // Fixture-Pfade dynamisch (kein C:-Literal -> HardcodedPath still),
  // Detail-Text als Konstante (DuplicateString).
  FP_DETAIL = 'detail';
  BL_EXT    = '.baseline.json';  // 3x gebraucht (DuplicateString)
  FP_SUB_A  = 'Alpha';
  FP_SUB_B  = 'Beta';
  FP_FILE   = 'uFoo.pas';

function FpRoot: string;
begin
  Result := TPath.Combine(TPath.GetTempPath, 'sca_fp_root');
end;

{ Fixture-Rahmen }

procedure TTestFindingFingerprint.Setup;
begin
  uSCAConsts.BaselinePathFingerprint := False;
  uSCAConsts.BaselineFingerprintRoot := '';
end;

procedure TTestFindingFingerprint.TearDown;
begin
  // Auch nach einem abgebrochenen Test sauber verlassen - sonst traegt
  // der naechste Fixture-Lauf den Pfad-Modus weiter.
  uSCAConsts.BaselinePathFingerprint := False;
  uSCAConsts.BaselineFingerprintRoot := '';
end;

{ Helpers }

function TTestFindingFingerprint.WriteTempPas(const Body: string): string;
begin
  Result := TPath.Combine(TPath.GetTempPath,
    'sca_fp_' + TGuid.NewGuid.ToString.Replace('{','').Replace('}','') + '.pas');
  TFile.WriteAllText(Result, Body, TEncoding.UTF8);
end;

function TTestFindingFingerprint.MakeFinding(const FileName: string;
  LineNo: Integer): TLeakFinding;
begin
  Result := TLeakFinding.Create;
  Result.Kind       := fkMagicNumber;
  Result.Severity   := lsHint;
  Result.FileName   := FileName;
  Result.LineNumber := IntToStr(LineNo);
  Result.MethodName := 'TestMethod';
  Result.MissingVar := '42';
end;

{ Normalize-Tests }

procedure TTestFindingFingerprint.Normalize_StripsLeadingAndTrailingWS;
begin
  Assert.AreEqual('foo',
    TFindingFingerprint.Normalize('   foo   '));
  Assert.AreEqual('foo'#10'bar',
    TFindingFingerprint.Normalize('  foo  '#13#10'  bar  '));
end;

procedure TTestFindingFingerprint.Normalize_CollapsesWhitespaceRuns;
begin
  Assert.AreEqual('a b c',
    TFindingFingerprint.Normalize('a    b      c'));
end;

procedure TTestFindingFingerprint.Normalize_DropsEmptyLines;
begin
  Assert.AreEqual('x'#10'y',
    TFindingFingerprint.Normalize('x'#13#10''#13#10''#13#10'y'));
end;

procedure TTestFindingFingerprint.Normalize_TabsEqualToSpaces;
begin
  Assert.AreEqual(
    TFindingFingerprint.Normalize('a'#9'b'),
    TFindingFingerprint.Normalize('a b'));
end;

{ ContextHash-Tests }

procedure TTestFindingFingerprint.ContextHash_SameSnippetEqualHash;
var
  Body  : string;
  F1,F2 : string;
  H1,H2 : string;
begin
  Body :=
    'unit u;'#13#10 +
    'interface'#13#10 +
    'implementation'#13#10 +
    'procedure P;'#13#10 +
    'begin'#13#10 +
    '  X := 42;'#13#10 +
    'end;'#13#10 +
    'end.'#13#10;
  F1 := WriteTempPas(Body);
  F2 := WriteTempPas(Body);
  try
    H1 := TFindingFingerprint.ContextHashFor(F1, 6);
    H2 := TFindingFingerprint.ContextHashFor(F2, 6);
    Assert.AreNotEqual('', H1);
    Assert.AreEqual(H1, H2, 'gleicher Code -> gleicher Hash');
  finally
    TFile.Delete(F1); TFile.Delete(F2);
  end;
end;

procedure TTestFindingFingerprint.ContextHash_DifferentSnippetDifferentHash;
var
  A,B   : string;
  HA,HB : string;
begin
  A := WriteTempPas('a'#13#10'b'#13#10'X := 42;'#13#10'd'#13#10'e'#13#10);
  B := WriteTempPas('a'#13#10'b'#13#10'X := 99;'#13#10'd'#13#10'e'#13#10);
  try
    HA := TFindingFingerprint.ContextHashFor(A, 3);
    HB := TFindingFingerprint.ContextHashFor(B, 3);
    Assert.AreNotEqual('', HA);
    Assert.AreNotEqual('', HB);
    Assert.AreNotEqual(HA, HB);
  finally
    TFile.Delete(A); TFile.Delete(B);
  end;
end;

procedure TTestFindingFingerprint.ContextHash_MissingFileReturnsEmpty;
begin
  Assert.AreEqual('',
    TFindingFingerprint.ContextHashFor('C:\nope\nope\nope.pas', 5));
  Assert.AreEqual('',
    TFindingFingerprint.ContextHashFor('', 5));
end;

procedure TTestFindingFingerprint.ContextHash_StableAgainstReIndent;
var
  Tight, Loose : string;
  HTight, HLoose : string;
begin
  Tight := WriteTempPas(
    'unit u;'#13#10 +
    'procedure P;'#13#10 +
    'begin'#13#10 +
    'X := 42;'#13#10 +
    'end;'#13#10);
  Loose := WriteTempPas(
    'unit u;'#13#10 +
    'procedure P;'#13#10 +
    'begin'#13#10 +
    '      X := 42;'#13#10 +     // re-indented mit Spaces
    'end;'#13#10);
  try
    HTight := TFindingFingerprint.ContextHashFor(Tight, 4);
    HLoose := TFindingFingerprint.ContextHashFor(Loose, 4);
    Assert.AreEqual(HTight, HLoose,
      'Re-Indent darf den Hash nicht aendern');
  finally
    TFile.Delete(Tight); TFile.Delete(Loose);
  end;
end;

{ Baseline-Integration-Tests }

procedure TTestFindingFingerprint.Baseline_MatchesViaContextHashAfterLineDrift;
// Szenario:
//   1. V1, Finding auf Zeile 8 (Y := 42) -> Baseline schreiben
//   2. V2 enthaelt 5 zusaetzliche Header-Zeilen + Method renamed
//      -> Finding wandert auf Zeile 13, Method 'P'->'Q'
//      -> legacy fingerprint matched NICHT (Method-Name in Hash)
//   3. Snippet (+/- 3 Zeilen um die jeweilige Fund-Zeile) ist IDENTISCH -
//      Method-Header liegt ausserhalb des Radius -> contextHash matched
//   4. Apply muss Finding via contextHash droppen
const
  V1_BODY =
    'unit u;'#13#10 +              // 1
    'interface'#13#10 +            // 2
    'implementation'#13#10 +       // 3
    'procedure P;'#13#10 +         // 4   (Header ausserhalb 8 +/- 3)
    'begin'#13#10 +                // 5   (= 8 - 3)
    '  // padding'#13#10 +         // 6
    '  // padding'#13#10 +         // 7
    '  Y := 42;'#13#10 +           // 8   <- Finding
    '  Z := 7;'#13#10 +            // 9
    '  // padding'#13#10 +         // 10
    '  // padding'#13#10 +         // 11  (= 8 + 3)
    'end;'#13#10 +                 // 12  (ausserhalb)
    'end.'#13#10;                  // 13
  V2_BODY =
    '// generated header'#13#10 +  // 1   (NEU)
    '// generated header'#13#10 +  // 2   (NEU)
    '// generated header'#13#10 +  // 3   (NEU)
    ''#13#10 +                     // 4   (NEU)
    ''#13#10 +                     // 5   (NEU)
    'unit u;'#13#10 +              // 6
    'interface'#13#10 +            // 7
    'implementation'#13#10 +       // 8
    'procedure Q;'#13#10 +         // 9   <- RENAMED P->Q (ausserhalb 13+/-3)
    'begin'#13#10 +                // 10  (= 13 - 3)
    '  // padding'#13#10 +         // 11
    '  // padding'#13#10 +         // 12
    '  Y := 42;'#13#10 +           // 13  <- gleiches Finding hier
    '  Z := 7;'#13#10 +            // 14
    '  // padding'#13#10 +         // 15
    '  // padding'#13#10 +         // 16  (= 13 + 3)
    'end;'#13#10 +                 // 17  (ausserhalb)
    'end.'#13#10;                  // 18
var
  File1    : string;
  Baseline : string;
  List     : TObjectList<TLeakFinding>;
  Dropped  : Integer;
  F1, F2   : TLeakFinding;
begin
  File1    := WriteTempPas(V1_BODY);
  Baseline := File1 + BL_EXT;
  try
    // V1: Finding auf Zeile 8
    List := TObjectList<TLeakFinding>.Create(True);
    try
      F1 := MakeFinding(File1, 8);
      F1.MethodName := 'P';
      List.Add(F1);
      TBaseline.Write(List, Baseline, TBaselineScope.ByFileName);
    finally
      List.Free;
    end;

    // V2: gleiche Datei ueberschrieben, jetzt Zeile 13 + renamed method
    TFile.WriteAllText(File1, V2_BODY, TEncoding.UTF8);
    List := TObjectList<TLeakFinding>.Create(True);
    try
      F2 := MakeFinding(File1, 13);
      F2.MethodName := 'Q';    // <- legacy fingerprint matched NICHT mehr
      List.Add(F2);

      Dropped := TBaseline.Apply(List, Baseline, TBaselineScope.ByFileName);
      Assert.AreEqual<Integer>(1, Dropped,
        'contextHash sollte Finding trotz Line-Drift + Method-Rename matchen');
      Assert.AreEqual<Integer>(0, List.Count);
    finally
      List.Free;
    end;
  finally
    if TFile.Exists(File1)    then TFile.Delete(File1);
    if TFile.Exists(Baseline) then TFile.Delete(Baseline);
  end;
end;

procedure TTestFindingFingerprint.Baseline_FallbackToLegacyFingerprintForOldBaseline;
// Szenario: alte Baseline ohne contextHash-Key. Apply muss trotzdem matchen
// solange File+Kind+Method+Detail uebereinstimmen.
var
  File1    : string;
  Baseline : string;
  Raw      : string;
  Root     : TJSONObject;
  Arr      : TJSONArray;
  Obj      : TJSONObject;
  List     : TObjectList<TLeakFinding>;
  F        : TLeakFinding;
  Dropped  : Integer;
begin
  File1    := WriteTempPas('unit x;'#13#10'end.');
  Baseline := File1 + BL_EXT;
  try
    // Hand-crafted ALTES Baseline-Format ohne contextHash
    F := MakeFinding(File1, 1);
    try
      Root := TJSONObject.Create;
      Arr  := TJSONArray.Create;
      Obj  := TJSONObject.Create;
      Obj.AddPair('file',        ExtractFileName(F.FileName));
      Obj.AddPair('kind',        KindName(F.Kind));
      Obj.AddPair('method',      F.MethodName);
      Obj.AddPair('detail',      F.MissingVar);
      Obj.AddPair('line',        F.LineNumber);
      Obj.AddPair('fingerprint', TBaseline.Fingerprint(F));
      Arr.AddElement(Obj);
      Root.AddPair('findings', Arr);
      Raw := Root.ToString;
      Root.Free;
      TFile.WriteAllText(Baseline, Raw, TEncoding.UTF8);
    finally
      F.Free;
    end;

    List := TObjectList<TLeakFinding>.Create(True);
    try
      List.Add(MakeFinding(File1, 1));
      Dropped := TBaseline.Apply(List, Baseline, TBaselineScope.ByFileName);
      Assert.AreEqual<Integer>(1, Dropped,
        'altes Baseline-Format muss weiter funktionieren (backward-compat)');
    finally
      List.Free;
    end;
  finally
    if TFile.Exists(File1)    then TFile.Delete(File1);
    if TFile.Exists(Baseline) then TFile.Delete(Baseline);
  end;
end;

procedure TTestFindingFingerprint.PathMode_DistinguishesSameFileNameInFolders;
// [Baseline] PathInFingerprint=1: gleichnamige Dateien in verschiedenen
// Ordnern bekommen GETRENNTE Fingerprints (Default teilt den Namensraum).
var
  A, B : TLeakFinding;
  FpA, FpB, FpA0, FpB0 : string;
begin
  A := TLeakFinding.New(TPath.Combine(TPath.Combine(FpRoot, FP_SUB_A), FP_FILE),
    'M', 10, FP_DETAIL, fkEmptyBlock);
  B := TLeakFinding.New(TPath.Combine(TPath.Combine(FpRoot, FP_SUB_B), FP_FILE),
    'M', 10, FP_DETAIL, fkEmptyBlock);
  try
    FpA0 := TBaseline.Fingerprint(A);
    FpB0 := TBaseline.Fingerprint(B);
    Assert.AreEqual(FpA0, FpB0, 'Default: nur Dateiname -> identisch');
    BaselinePathFingerprint := True;
    BaselineFingerprintRoot := FpRoot;
    try
      FpA := TBaseline.Fingerprint(A);
      FpB := TBaseline.Fingerprint(B);
      Assert.AreNotEqual(FpA, FpB, 'PathMode: Relativpfade unterscheiden');
    finally
      BaselinePathFingerprint := False;
      BaselineFingerprintRoot := '';
    end;
  finally
    B.Free; A.Free;
  end;
end;

procedure TTestFindingFingerprint.PathMode_EmptyRootFallsBackToFileName;
// Ohne gesetzte Root (Consumer hat sie nicht geliefert) bleibt der
// Fingerprint sicher beim blossen Dateinamen.
var
  A : TLeakFinding;
  FpDefault, FpPathMode : string;
begin
  A := TLeakFinding.New(TPath.Combine(TPath.Combine(FpRoot, FP_SUB_A), FP_FILE),
    'M', 10, FP_DETAIL, fkEmptyBlock);
  try
    FpDefault := TBaseline.Fingerprint(A);
    BaselinePathFingerprint := True;
    BaselineFingerprintRoot := '';
    try
      FpPathMode := TBaseline.Fingerprint(A);
    finally
      BaselinePathFingerprint := False;
    end;
    Assert.AreEqual(FpDefault, FpPathMode, 'Root leer -> Fallback Dateiname');
  finally
    A.Free;
  end;
end;

procedure TTestFindingFingerprint.PathMode_MarkerMismatch_Warns;
// Baseline im Pfad-Modus geschrieben, Apply im Default-Modus: der
// pathFingerprint-Marker meldet den Mismatch statt still nichts zu
// matchen (Schutz gegen stille Vollinvalidierung). Seit Schritten 2-6
// kommt der Zuschnitt als expliziter Parameter statt aus den Globals -
// der Vertrag (Warnung bei Modus-Differenz) ist derselbe.
var
  List     : TObjectList<TLeakFinding>;
  Baseline : string;
  Warnings : TStringList;
begin
  Baseline := TPath.Combine(TPath.GetTempPath,
    'sca_fpmode_' + TGuid.NewGuid.ToString + BL_EXT);
  try
    List := TObjectList<TLeakFinding>.Create(True);
    try
      List.Add(TLeakFinding.New(
        TPath.Combine(TPath.Combine(FpRoot, FP_SUB_A), FP_FILE),
        'M', 10, FP_DETAIL, fkEmptyBlock));
      TBaseline.Write(List, Baseline, TBaselineScope.ByPath(FpRoot));
    finally
      List.Free;
    end;
    List := TObjectList<TLeakFinding>.Create(True);
    Warnings := TStringList.Create;
    try
      List.Add(TLeakFinding.New(
        TPath.Combine(TPath.Combine(FpRoot, FP_SUB_A), FP_FILE),
        'M', 10, FP_DETAIL, fkEmptyBlock));
      TBaseline.Apply(List, Baseline, TBaselineScope.ByFileName, Warnings);
      Assert.AreEqual(1, Warnings.Count, 'Mismatch-Warnung erwartet');
      Assert.Contains(Warnings[0], 'mismatch');
    finally
      Warnings.Free;
      List.Free;
    end;
  finally
    if TFile.Exists(Baseline) then TFile.Delete(Baseline);
  end;
end;

{ E4 C: PrefillContextHashMemo }

const
  // Zwei kleine Units; Zeile 6/7 tragen Code, der Hash ist dort nie leer.
  PREFILL_SRC_A =
    'unit a;'#13#10'interface'#13#10'implementation'#13#10 +
    'procedure P;'#13#10'begin'#13#10'  X := 1;'#13#10'  Y := 2;'#13#10 +
    'end;'#13#10'end.'#13#10;
  PREFILL_SRC_B =
    'unit b;'#13#10'interface'#13#10'implementation'#13#10 +
    'procedure Q;'#13#10'begin'#13#10'  Z := 3;'#13#10'end;'#13#10 +
    'end.'#13#10;

procedure TTestFindingFingerprint.Prefill_SameHashesAndCount_ReleasesText;
// Gemischte Liste (A, B, A, A-Dublette, Lesefehler auf A). Referenz ist
// der bisherige Weg - ContextHashMemo je Fund -, der beide Dateien im
// Cache stehen laesst. Der neue Weg liefert dieselben Schluessel, Werte
// und dieselbe Zaehlung wie ComputeContextHashes bisher (Dublette zaehlt
// zweimal, Lesefehler gar nicht) und laesst den Cache leer.
var
  A, B     : string;
  List     : TObjectList<TLeakFinding>;
  Ref, Pre : TDictionary<string, string>;
  OldCache : TFileTextCache;
  F, Err   : TLeakFinding;
  N        : Integer;
begin
  A := WriteTempPas(PREFILL_SRC_A);
  B := WriteTempPas(PREFILL_SRC_B);
  OldCache := gFileTextCache;
  gFileTextCache := TFileTextCache.Create;
  List := TObjectList<TLeakFinding>.Create(True);
  Ref  := TDictionary<string, string>.Create;
  Pre  := TDictionary<string, string>.Create;
  try
    List.Add(MakeFinding(A, 6));
    List.Add(MakeFinding(B, 6));
    List.Add(MakeFinding(A, 7));
    List.Add(MakeFinding(A, 7));
    Err := MakeFinding(A, 0);
    Err.Kind := fkFileReadError;
    List.Add(Err);
    N := 0;
    for F in List do
    begin
      if F.Kind = fkFileReadError then Continue;
      if TFindingFingerprint.ContextHashMemo(F, Ref, True) <> '' then
        Inc(N);
    end;
    Assert.AreEqual<Integer>(4, N, 'Referenz: vier Funde mit Hash');
    Assert.AreEqual<Integer>(2, gFileTextCache.EntryCount,
      'Vorbedingung: der Einzelaufruf laesst beide Dateien im Cache');
    gFileTextCache.Clear;
    Assert.AreEqual<Integer>(N,
      TFindingFingerprint.PrefillContextHashMemo(List, Pre, True,
        [fkFileReadError]),
      'dieselbe Zaehlung wie der Einzelaufruf');
    Assert.AreEqual<Integer>(0, gFileTextCache.EntryCount,
      'kein Fund-Datei-Text bleibt im Cache');
    Assert.AreEqual<Integer>(Ref.Count, Pre.Count, 'dieselben Schluessel');
    for var Pair in Ref do
      Assert.AreEqual(Pair.Value, Pre[Pair.Key], 'gleicher Hash fuer ' + Pair.Key);
    Assert.IsFalse(Pre.ContainsKey(TFindingFingerprint.MemoKey(Err)),
      'der Lesefehler wird nicht gehasht');
  finally
    Pre.Free;
    Ref.Free;
    List.Free;
    gFileTextCache.Free;
    gFileTextCache := OldCache;
    TFile.Delete(A);
    TFile.Delete(B);
  end;
end;

procedure TTestFindingFingerprint.Prefill_WithoutSkip_HashesReadErrorsToo;
// Der SARIF-Export hasht JEDEN Fund (auch Lesefehler) - ASkipReadErrors=False
// muss sie mitnehmen, sonst trafe der Export sie spaeter als Memo-Fehlgriff
// und luede die Datei doch wieder in den Cache.
var
  A        : string;
  List     : TObjectList<TLeakFinding>;
  Pre      : TDictionary<string, string>;
  OldCache : TFileTextCache;
  Err      : TLeakFinding;
begin
  A := WriteTempPas(PREFILL_SRC_A);
  OldCache := gFileTextCache;
  gFileTextCache := TFileTextCache.Create;
  List := TObjectList<TLeakFinding>.Create(True);
  Pre  := TDictionary<string, string>.Create;
  try
    Err := MakeFinding(A, 6);
    Err.Kind := fkFileReadError;
    List.Add(Err);
    Assert.AreEqual<Integer>(1,
      TFindingFingerprint.PrefillContextHashMemo(List, Pre, False, []),
      'der Lesefehler zaehlt mit');
    Assert.IsTrue(Pre.ContainsKey(TFindingFingerprint.MemoKey(Err)),
      'und steht im Memo');
    Assert.AreEqual<Integer>(0, gFileTextCache.EntryCount,
      'kein Text bleibt im Cache');
  finally
    Pre.Free;
    List.Free;
    gFileTextCache.Free;
    gFileTextCache := OldCache;
    TFile.Delete(A);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestFindingFingerprint);

end.
