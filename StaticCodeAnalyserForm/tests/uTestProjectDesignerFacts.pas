unit uTestProjectDesignerFacts;

// Tests fuer das Faktenmodell der Projektdatei-Familie SCA209-SCA217
// (uProjectDesignerFacts). Laeuft unter Delphi UND im FPC-Pruefstand
// (SCA.SharedUI/tools/run_fpc_pure.sh uProjectDesignerFacts): eine Fixture,
// nur einfache [Test]-Methoden, kein Setup/TearDown, keine IOUtils.
//
// Die Projekte liegen unter tests/fixtures/projectrefs/<fall>/ und kommen
// aus gen_fixtures.py (Nicos Beispielprojekt aus Handtest H1, je Fall ein
// geaenderter Eintrag). Geprueft wird gegen Regel, Datei, Zeile und
// Variante - nie nur gegen eine Anzahl. Feste Zeilen (gen_fixtures.py):
//   .dpr   Unit1..Unit6 = Zeile 5..10, CreateForm = Zeile 17..20
//   .dproj DCCReference Unit1 17, Unit2 21, Unit3 26, Unit4 31, Unit5 32,
//          Unit6 36

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestProjectDesignerFacts = class
  public
    // --- Leser ---
    [Test] procedure Decode_Utf8Bom_IsStripped;
    [Test] procedure Main_DesignerComments_ParsedWithPositions;
    [Test] procedure Main_CommentedOutEntries_DoNotCount;
    [Test] procedure Main_IfdefBranches_BothCount;
    [Test] procedure Main_DpkContainsClause_Parsed;
    [Test] procedure Dproj_ChildrenAndLines_Parsed;
    [Test] procedure Dproj_XmlCommentAndCData_DoNotCount;
    [Test] procedure Dfm_InheritedHeaderAndInlines_Parsed;
    [Test] procedure Pas_ResourceAndIncludeSwitches_Distinguished;
    [Test] procedure Pas_ClassDecls_QualifiedParentAndComments;
    // --- Regeln an den Fixtures ---
    [Test] procedure Base_NoIssues;
    [Test] procedure A1Frame_CommentMissing_209;
    [Test] procedure A1Form_CommentMissing_209;
    [Test] procedure A1DataModule_CommentMissing_209;
    [Test] procedure A2_SuperfluousComment_210;
    [Test] procedure A3_WrongName_209;
    [Test] procedure A3_KindOmitted_209WrongKind;
    [Test] procedure A3_KindContradicts_209WrongKind;
    [Test] procedure B1FrameDesignClass_211HealsAsHint;
    [Test] procedure B1FrameAll_211NamesBothLines;
    [Test] procedure B1Both_Only209_No211;
    [Test] procedure B1DataModule_211Heals;
    [Test] procedure B2_SuperfluousDprojLines_212;
    [Test] procedure B3_DesignClassContradicts_211Disagrees;
    [Test] procedure Fmx_WrongFormType_211;
    [Test] procedure ForeignBase_MissingReported_KindUnknown;
    // --- Stufe 2: SCA213-217 ---
    [Test] procedure C1_ResourceMissing_213AtImplementation;
    [Test] procedure C1_ResourceInComment_Still213;
    [Test] procedure Res_ExplicitOrIncludeOrFmx_No213;
    [Test] procedure Res_RootClassNotDeclared_No213;
    [Test] procedure Base_Unit5WithResource_No213;
    [Test] procedure C2_FrameUnitOutsideProject_214;
    [Test] procedure A1Frame_FrameWithoutEntry_214;
    [Test] procedure C3_AncestorUnitOutsideProject_215;
    [Test] procedure A1Form_AncestorWithoutEntry_215And217;
    [Test] procedure C4_UnitOnlyInDproj_216Warning;
    [Test] procedure C4_UnitOnlyInDpr_216Hint;
    [Test] procedure C6_CreateFormForFrame_217;
    [Test] procedure A1DataModule_CreateFormWithoutEntry_217;
  end;

// tests/fixtures/projectrefs (Vollpfad, '' wenn nicht gefunden) - auch fuer
// uTestProjectDesignerRefs.
function ProjectRefsFixtureRoot: string;

implementation

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  uProjectDesignerFacts;

const
  CRLF = #13#10;

function ProjectRefsFixtureRoot: string;
// Sucht tests/fixtures/projectrefs aufwaerts ab Arbeitsverzeichnis und
// Exe-Verzeichnis - die Delphi-Exe liegt unter Output\Tests\<Plattform>,
// der FPC-Runner laeuft im Verzeichnis des Aufrufers.
var
  Start, Dir, Cand : string;
  k, Depth : Integer;
begin
  Result := '';
  for k := 0 to 1 do
  begin
    if k = 0 then Start := GetCurrentDir else Start := ExtractFilePath(ParamStr(0));
    Dir := ExcludeTrailingPathDelimiter(ExpandFileName(Start));
    for Depth := 0 to 8 do
    begin
      Cand := IncludeTrailingPathDelimiter(Dir) + 'tests' + PathDelim + 'fixtures' +
              PathDelim + 'projectrefs';
      if FileExists(Cand + PathDelim + 'base' + PathDelim + 'Project1.dproj') then
        Exit(Cand);
      Dir := ExcludeTrailingPathDelimiter(ExtractFilePath(Dir));
      if Dir = '' then Break;
    end;
  end;
end;

function Analyze(const ACase: string): TList<TProjRefIssue>;
var
  Root : string;
begin
  Root := ProjectRefsFixtureRoot;
  Assert.IsTrue(Root <> '', 'tests/fixtures/projectrefs nicht gefunden');
  Result := TList<TProjRefIssue>.Create;
  TProjectDesignerFacts.AnalyzeProject(Root + PathDelim + ACase + PathDelim +
    'Project1.dproj', Result);
end;

function CountRule(L: TList<TProjRefIssue>; ARule: TProjRefRule): Integer;
var
  I : TProjRefIssue;
begin
  Result := 0;
  for I in L do
    if I.Rule = ARule then Inc(Result);
end;

// Genau ein Fund der Regel; liefert ihn fuer weitere Pruefungen.
function TheOne(L: TList<TProjRefIssue>; ARule: TProjRefRule): TProjRefIssue;
var
  I : TProjRefIssue;
begin
  Result := Default(TProjRefIssue);
  Assert.AreEqual<Integer>(1, CountRule(L, ARule), 'genau ein Fund der Regel');
  for I in L do
    if I.Rule = ARule then Exit(I);
end;

procedure CheckAt(const AIssue: TProjRefIssue; const AFile: string; ALine: Integer;
  const AVariant: string; AHint: Boolean);
begin
  Assert.AreEqual(AFile, ExtractFileName(AIssue.FileName), 'Datei');
  Assert.AreEqual<Integer>(ALine, AIssue.Line, 'Zeile');
  Assert.AreEqual(AVariant, AIssue.Variant, 'Variante');
  Assert.IsTrue(AIssue.IsHint = AHint, 'Hint-Kennung');
end;

procedure CheckMsgHas(const AIssue: TProjRefIssue; const AText: string);
begin
  Assert.IsTrue(Pos(AText, AIssue.Msg) > 0, 'Meldung nennt "' + AText + '": ' + AIssue.Msg);
end;

// --- Leser ------------------------------------------------------------------

procedure TTestProjectDesignerFacts.Decode_Utf8Bom_IsStripped;
var
  B : TBytes;
begin
  SetLength(B, 6);
  B[0] := $EF; B[1] := $BB; B[2] := $BF; B[3] := Ord('<'); B[4] := Ord('a'); B[5] := Ord('>');
  Assert.AreEqual('<a>', TProjectDesignerFacts.DecodeBytes(B), 'BOM faellt weg');
end;

procedure TTestProjectDesignerFacts.Main_DesignerComments_ParsedWithPositions;
var
  E : TList<TDprEntry>;
  C : TList<TDprCreateForm>;
begin
  E := TList<TDprEntry>.Create;
  C := TList<TDprCreateForm>.Create;
  try
    TProjectDesignerFacts.ParseMainText(
      'program P;' + CRLF + CRLF + 'uses' + CRLF +
      '  Vcl.Forms,' + CRLF +
      '  Unit2 in ''Unit2.pas'' {Frame2: TFrame},' + CRLF +
      '  Unit3 in ''sub\Unit3.pas'' {DataModule3 : TDataModule};' + CRLF +
      'begin' + CRLF + '  Application.CreateForm(TDataModule3, DataModule3);' + CRLF +
      'end.', 'uses', E, C);
    Assert.AreEqual<Integer>(3, E.Count, 'drei Eintraege');
    Assert.AreEqual('Vcl.Forms', E[0].UnitName, 'gepunkteter Name');
    Assert.IsFalse(E[0].HasComment, 'Vcl.Forms ohne Kommentar');
    Assert.AreEqual('Unit2.pas', E[1].InPath, 'in-Pfad');
    Assert.AreEqual('Frame2', E[1].CommentName, 'Name');
    Assert.AreEqual('TFrame', E[1].CommentKind, 'Art');
    Assert.AreEqual<Integer>(5, E[1].Line, 'Zeile des Eintrags');
    Assert.AreEqual<Integer>(3, E[1].Col, 'Spalte des Eintrags');
    Assert.AreEqual<Integer>(24, E[1].CommentCol, 'Spalte des Kommentars');
    Assert.AreEqual('DataModule3', E[2].CommentName, 'Leerzeichen vor dem Doppelpunkt');
    Assert.AreEqual('TDataModule', E[2].CommentKind, 'Art Datenmodul');
    Assert.AreEqual<Integer>(1, C.Count, 'ein CreateForm');
    Assert.AreEqual('TDataModule3', C[0].ClassName, 'Klasse');
    Assert.AreEqual<Integer>(8, C[0].Line, 'Zeile CreateForm');
  finally
    C.Free;
    E.Free;
  end;
end;

procedure TTestProjectDesignerFacts.Main_CommentedOutEntries_DoNotCount;
var
  E : TList<TDprEntry>;
begin
  E := TList<TDprEntry>.Create;
  try
    // Kommentare sind kein Code: weder der //-Eintrag noch die Eintraege in
    // den Blockkommentaren zaehlen.
    TProjectDesignerFacts.ParseMainText(
      'program P;' + CRLF + 'uses' + CRLF +
      '  // Unit9 in ''Unit9.pas'' {Form9},' + CRLF +
      '  { Unit8 in ''Unit8.pas'', }' + CRLF +
      '  (* Unit7 in ''Unit7.pas'' {Form7}, *)' + CRLF +
      '  Unit1 in ''Unit1.pas'' {Form1};' + CRLF +
      'begin end.', 'uses', E, nil);
    Assert.AreEqual<Integer>(1, E.Count, 'nur Unit1');
    Assert.AreEqual('Unit1', E[0].UnitName, 'Unit1');
    Assert.AreEqual('Form1', E[0].CommentName, 'Kommentar von Unit1');
  finally
    E.Free;
  end;
end;

procedure TTestProjectDesignerFacts.Main_IfdefBranches_BothCount;
var
  E : TList<TDprEntry>;
begin
  E := TList<TDprEntry>.Create;
  try
    TProjectDesignerFacts.ParseMainText(
      'program P;' + CRLF + 'uses' + CRLF +
      '{$IFDEF DEBUG}' + CRLF + '  UnitA in ''UnitA.pas'' {FormA},' + CRLF +
      '{$ELSE}' + CRLF + '  UnitB in ''UnitB.pas'' {FormB},' + CRLF + '{$ENDIF}' + CRLF +
      '  UnitC in ''UnitC.pas'';' + CRLF + 'begin end.', 'uses', E, nil);
    Assert.AreEqual<Integer>(3, E.Count, 'beide Zweige plus UnitC');
    Assert.AreEqual('FormA', E[0].CommentName, 'Kommentar A');
    Assert.AreEqual('FormB', E[1].CommentName, 'Kommentar B, Direktive davor stoert nicht');
    Assert.IsFalse(E[2].HasComment, 'UnitC ohne Kommentar');
  finally
    E.Free;
  end;
end;

procedure TTestProjectDesignerFacts.Main_DpkContainsClause_Parsed;
var
  E : TList<TDprEntry>;
begin
  E := TList<TDprEntry>.Create;
  try
    TProjectDesignerFacts.ParseMainText(
      'package P;' + CRLF + 'requires' + CRLF + '  rtl, vcl;' + CRLF +
      'contains' + CRLF + '  uKopf in ''uKopf.pas'' {fraKopf: TFrame};' + CRLF +
      'end.', 'contains', E, nil);
    Assert.AreEqual<Integer>(1, E.Count, 'nur contains, requires zaehlt nicht');
    Assert.AreEqual('fraKopf', E[0].CommentName, 'Name');
    Assert.AreEqual('TFrame', E[0].CommentKind, 'Art');
  finally
    E.Free;
  end;
end;

procedure TTestProjectDesignerFacts.Dproj_ChildrenAndLines_Parsed;
var
  R    : TList<TDprojRef>;
  Main : string;
begin
  R := TList<TDprojRef>.Create;
  try
    TProjectDesignerFacts.ParseDprojText(
      '<Project>' + CRLF +
      '  <PropertyGroup><MainSource>App.dpr</MainSource></PropertyGroup>' + CRLF +
      '  <ItemGroup>' + CRLF +
      '    <DCCReference Include="Unit2.pas">' + CRLF +
      '      <Form>Frame2</Form>' + CRLF +
      '      <FormType>dfm</FormType>' + CRLF +
      '      <DesignClass>TFrame</DesignClass>' + CRLF +
      '    </DCCReference>' + CRLF +
      '    <DCCReference Include=''sub\Unit4.pas''/>' + CRLF +
      '    <DCCReference Include="Unit5.pas"><Form>Form5</Form></DCCReference>' + CRLF +
      '  </ItemGroup>' + CRLF + '</Project>', R, Main);
    Assert.AreEqual('App.dpr', Main, 'MainSource');
    Assert.AreEqual<Integer>(3, R.Count, 'drei Referenzen');
    Assert.AreEqual<Integer>(4, R[0].Line, 'Zeile Unit2');
    Assert.AreEqual('Frame2', R[0].Form, 'Form');
    Assert.AreEqual('dfm', R[0].FormType, 'FormType');
    Assert.AreEqual('TFrame', R[0].DesignClass, 'DesignClass');
    Assert.AreEqual('sub\Unit4.pas', R[1].Include, 'einfache Anfuehrung');
    Assert.IsFalse(R[1].HasForm or R[1].HasDesignClass, 'selbstschliessend ohne Kinder');
    Assert.AreEqual<Integer>(9, R[1].Line, 'Zeile Unit4');
    Assert.IsTrue(R[2].HasForm and not R[2].HasDesignClass, 'Form ohne DesignClass');
  finally
    R.Free;
  end;
end;

procedure TTestProjectDesignerFacts.Dproj_XmlCommentAndCData_DoNotCount;
var
  R    : TList<TDprojRef>;
  Main : string;
begin
  R := TList<TDprojRef>.Create;
  try
    TProjectDesignerFacts.ParseDprojText(
      '<Project>' + CRLF +
      '  <!-- <DCCReference Include="Ghost.pas"/>' + CRLF + '  -->' + CRLF +
      '  <X><![CDATA[<DCCReference Include="Cdata.pas"/>]]></X>' + CRLF +
      '  <DCCReference Include="Real.pas"/>' + CRLF + '</Project>', R, Main);
    Assert.AreEqual<Integer>(1, R.Count, 'nur Real.pas');
    Assert.AreEqual('Real.pas', R[0].Include, 'Include');
    Assert.AreEqual<Integer>(5, R[0].Line, 'Zeilen bleiben trotz Ausblendung');
  finally
    R.Free;
  end;
end;

procedure TTestProjectDesignerFacts.Dfm_InheritedHeaderAndInlines_Parsed;
var
  H : TDfmHeader;
  L : TList<TDfmInline>;
begin
  L := TList<TDfmInline>.Create;
  try
    TProjectDesignerFacts.ParseDfmText(
      'inherited Form6: TForm6' + CRLF + '  Caption = ''inline X: TY''' + CRLF +
      '  inline Frame21: TFrame2' + CRLF + '    Left = 1' + CRLF + '  end' + CRLF +
      'end', H, L);
    Assert.IsTrue(H.Ok, 'Kopf gelesen');
    Assert.AreEqual('inherited', H.Keyword, 'Schluesselwort');
    Assert.AreEqual('Form6', H.Name, 'Name');
    Assert.AreEqual('TForm6', H.ClassName, 'Klasse');
    Assert.AreEqual<Integer>(1, L.Count, 'ein eingebetteter Frame, der String zaehlt nicht');
    Assert.AreEqual('TFrame2', L[0].ClassName, 'Frame-Klasse');
    Assert.AreEqual<Integer>(3, L[0].Line, 'Zeile');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.Pas_ResourceAndIncludeSwitches_Distinguished;
var
  F : TPasFacts;
begin
  F := TPasFacts.Create;
  try
    TProjectDesignerFacts.ParsePasText(
      'unit U;' + CRLF + '{$R+} {$I-}' + CRLF + 'interface' + CRLF +
      'implementation' + CRLF + '// {$R *.dfm}' + CRLF + 'end.', F);
    Assert.IsFalse(F.HasDfmRes, '$R+ ist ein Schalter, // ist Kommentar');
    Assert.IsFalse(F.HasInclude, '$I- ist ein Schalter');
    Assert.AreEqual<Integer>(4, F.ImplLine, 'implementation-Zeile');
  finally
    F.Free;
  end;
  F := TPasFacts.Create;
  try
    TProjectDesignerFacts.ParsePasText(
      'unit U;' + CRLF + 'interface' + CRLF + 'implementation' + CRLF +
      '{$IFDEF FMX}{$R *.fmx}{$ELSE}{$R Unit1.DFM}{$ENDIF}' + CRLF +
      '{$I defs.inc}' + CRLF + 'end.', F);
    Assert.IsTrue(F.HasDfmRes, '{$R Unit1.DFM} zaehlt');
    Assert.IsTrue(F.HasFmxRes, '{$R *.fmx} zaehlt');
    Assert.IsTrue(F.HasInclude, '{$I defs.inc}');
  finally
    F.Free;
  end;
end;

procedure TTestProjectDesignerFacts.Pas_ClassDecls_QualifiedParentAndComments;
var
  F : TPasFacts;
  D : TPasClassDecl;
begin
  F := TPasFacts.Create;
  try
    TProjectDesignerFacts.ParsePasText(
      'unit U;' + CRLF + 'interface' + CRLF + 'uses Vcl.Forms, Unit5;' + CRLF +
      'type' + CRLF +
      '  TForm1 = class(Vcl.Forms.TForm)' + CRLF + '  end;' + CRLF +
      '  // TGhost = class(TFrame)' + CRLF +
      '  TSealed = class sealed(TForm5)' + CRLF + '  end;' + CRLF +
      '  TFwd = class;' + CRLF +
      'implementation' + CRLF + 'end.', F);
    Assert.IsTrue(F.ClassDecls.TryGetValue('tform1', D), 'TForm1 deklariert');
    Assert.AreEqual('TForm', D.Parent, 'qualifizierte Basis -> letzter Teil');
    Assert.IsFalse(F.DeclaresClass('TGhost'), 'Kommentar ist kein Code');
    Assert.IsTrue(F.ClassDecls.TryGetValue('tsealed', D), 'class sealed');
    Assert.AreEqual('TForm5', D.Parent, 'Basis hinter sealed');
    Assert.IsFalse(F.DeclaresClass('TFwd'), 'Vorwaertsdeklaration ohne Basis');
    Assert.IsTrue(F.UsesNames.IndexOf('Vcl.Forms') >= 0, 'uses gepunktet');
    Assert.IsTrue(F.UsesNames.IndexOf('Unit5') >= 0, 'uses Unit5');
  finally
    F.Free;
  end;
end;

// --- Regeln an den Fixtures --------------------------------------------------

procedure TTestProjectDesignerFacts.Base_NoIssues;
var
  L : TList<TProjRefIssue>;
begin
  L := Analyze('base');
  try
    Assert.AreEqual<Integer>(0, L.Count, 'korrekter Stand: keine Regel meldet');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.A1Frame_CommentMissing_209;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('A1_frame');
  try
    I := TheOne(L, prDprEntry);
    CheckAt(I, 'Project1.dpr', 6, 'missing', False);
    CheckMsgHas(I, 'Unit2 in ''Unit2.pas'' {Frame2: TFrame}');
    Assert.AreEqual<Integer>(0, CountRule(L, prDprojEntry), '.dproj stimmt');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.A1Form_CommentMissing_209;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('A1_form');
  try
    I := TheOne(L, prDprEntry);
    CheckAt(I, 'Project1.dpr', 9, 'missing', False);
    CheckMsgHas(I, 'Unit5 in ''Unit5.pas'' {Form5}');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.A1DataModule_CommentMissing_209;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('A1_dm');
  try
    I := TheOne(L, prDprEntry);
    CheckAt(I, 'Project1.dpr', 7, 'missing', False);
    CheckMsgHas(I, '{DataModule3: TDataModule}');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.A2_SuperfluousComment_210;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('A2_extra');
  try
    I := TheOne(L, prDprSuperfluous);
    CheckAt(I, 'Project1.dpr', 8, '', False);
    Assert.AreEqual<Integer>(24, I.Col, 'Spalte des Kommentars');
    CheckMsgHas(I, '{Form4}');
    CheckMsgHas(I, '"Unit4 in ''Unit4.pas''"');
    Assert.AreEqual<Integer>(0, CountRule(L, prDprEntry), 'kein SCA209');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.A3_WrongName_209;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('A3_name');
  try
    I := TheOne(L, prDprEntry);
    CheckAt(I, 'Project1.dpr', 6, 'wrong-name', False);
    CheckMsgHas(I, 'FrameX');
    CheckMsgHas(I, '{Frame2: TFrame}');
    // Die .dpr ist falsch: die .dproj heilt nicht von selbst, kein SCA211.
    Assert.AreEqual<Integer>(0, CountRule(L, prDprojEntry), 'kein SCA211');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.A3_KindOmitted_209WrongKind;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('A3_kind');
  try
    I := TheOne(L, prDprEntry);
    CheckAt(I, 'Project1.dpr', 6, 'wrong-kind', False);
    CheckMsgHas(I, '{Frame2: TFrame}');
    // Die Art kommt dann aus der .dproj (H1): der Frame bleibt fuer Unit1
    // ein Frame - kein Frame-Fund (SCA214).
    Assert.AreEqual<Integer>(0, CountRule(L, prFrameUnit), 'kein SCA214');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.A3_KindContradicts_209WrongKind;
var
  L : TList<TProjRefIssue>;
begin
  L := Analyze('A3_wrongkind');
  try
    CheckAt(TheOne(L, prDprEntry), 'Project1.dpr', 6, 'wrong-kind', False);
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.B1FrameDesignClass_211HealsAsHint;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('B1_frame_dc');
  try
    I := TheOne(L, prDprojEntry);
    CheckAt(I, 'Project1.dproj', 21, 'heals-on-save', True);
    CheckMsgHas(I, '<DesignClass>TFrame</DesignClass>');
    Assert.AreEqual<Integer>(0, CountRule(L, prDprEntry), '.dpr stimmt');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.B1FrameAll_211NamesBothLines;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('B1_frame_all');
  try
    I := TheOne(L, prDprojEntry);
    CheckAt(I, 'Project1.dproj', 21, 'heals-on-save', True);
    CheckMsgHas(I, '<Form>Frame2</Form>');
    CheckMsgHas(I, '<DesignClass>TFrame</DesignClass>');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.B1Both_Only209_No211;
var
  L : TList<TProjRefIssue>;
begin
  // Nicos Fall: Frame fehlt in .dpr UND .dproj. Fuehrend ist die .dpr;
  // nach deren Behebung heilt die IDE die .dproj.
  L := Analyze('B1_frame_both');
  try
    CheckAt(TheOne(L, prDprEntry), 'Project1.dpr', 6, 'missing', False);
    Assert.AreEqual<Integer>(0, CountRule(L, prDprojEntry), 'kein SCA211');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.B1DataModule_211Heals;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('B1_dm_dc');
  try
    I := TheOne(L, prDprojEntry);
    CheckAt(I, 'Project1.dproj', 26, 'heals-on-save', True);
    CheckMsgHas(I, '<DesignClass>TDataModule</DesignClass>');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.B2_SuperfluousDprojLines_212;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('B2_extra');
  try
    I := TheOne(L, prDprojSuperfluous);
    CheckAt(I, 'Project1.dproj', 31, '', False);
    CheckMsgHas(I, '<Form>Form4</Form>');
    CheckMsgHas(I, '<FormType>dfm</FormType>');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.B3_DesignClassContradicts_211Disagrees;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('B3_kind');
  try
    I := TheOne(L, prDprojEntry);
    CheckAt(I, 'Project1.dproj', 21, 'disagrees', False);
    CheckMsgHas(I, '<DesignClass>TDataModule</DesignClass>');
    CheckMsgHas(I, 'expected <DesignClass>TFrame</DesignClass>');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.Fmx_WrongFormType_211;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('X_fmx_formtype');
  try
    I := TheOne(L, prDprojEntry);
    CheckAt(I, 'Project1.dproj', 40, 'heals-on-save', True);
    CheckMsgHas(I, '<FormType>fmx</FormType>');
    Assert.AreEqual<Integer>(0, CountRule(L, prDprEntry), 'FMX-Form in der .dpr richtig');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.ForeignBase_MissingReported_KindUnknown;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  // TForm7 = class(TcxForm): Art unbekannt. "Fehlt" meldet die Regel
  // trotzdem, eine Art behauptet sie nicht (Konzept 4.3).
  L := Analyze('X_foreign_base');
  try
    I := TheOne(L, prDprEntry);
    CheckAt(I, 'Project1.dpr', 11, 'missing', False);
    CheckMsgHas(I, 'Unit7 in ''Unit7.pas'' {Form7}"');
  finally
    L.Free;
  end;
end;

// --- Stufe 2: SCA213-217 ----------------------------------------------------

function CasePath(const ACase, AFile: string): string;
begin
  Result := ProjectRefsFixtureRoot + PathDelim + ACase + PathDelim + AFile;
end;

function ResIssue(const ACase, AText: string; out AIssue: TProjRefIssue): Boolean;
// AText = '' liest Unit5.pas des Falls; sonst zaehlt der uebergebene Text
// (die .dfm neben der Datei bleibt die des Falls).
var
  Path, T : string;
begin
  Path := CasePath(ACase, 'Unit5.pas');
  if AText = '' then
    Assert.IsTrue(TProjectDesignerFacts.ReadTextFile(Path, T), 'Unit5.pas lesbar')
  else
    T := AText;
  Result := TProjectDesignerFacts.CheckResourceMissing(Path, T, AIssue);
end;

function Unit5Text(const AImplTail: string): string;
begin
  Result := 'unit Unit5;' + CRLF + 'interface' + CRLF + 'uses Vcl.Forms;' + CRLF +
            'type' + CRLF + '  TForm5 = class(TForm)' + CRLF + '  end;' + CRLF +
            'implementation' + CRLF + AImplTail + CRLF + 'end.' + CRLF;
end;

procedure TTestProjectDesignerFacts.C1_ResourceMissing_213AtImplementation;
var
  I : TProjRefIssue;
begin
  Assert.IsTrue(ResIssue('C1_res', '', I), 'SCA213 erwartet');
  Assert.IsTrue(I.Rule = prResourceMissing, 'Regel');
  CheckAt(I, 'Unit5.pas', 20, '', False);
  CheckMsgHas(I, '{$R *.dfm}');
  CheckMsgHas(I, 'TForm5');
end;

procedure TTestProjectDesignerFacts.C1_ResourceInComment_Still213;
var
  I : TProjRefIssue;
begin
  // Kommentare zaehlen nie als Code: '// {$R *.dfm}' bindet nichts ein.
  Assert.IsTrue(ResIssue('C1_res_comment', '', I), 'auskommentierte Direktive zaehlt nicht');
  CheckAt(I, 'Unit5.pas', 20, '', False);
end;

procedure TTestProjectDesignerFacts.Res_ExplicitOrIncludeOrFmx_No213;
var
  I : TProjRefIssue;
begin
  Assert.IsFalse(ResIssue('C1_res', Unit5Text('{$R Unit5.dfm}'), I), 'expliziter Dateiname');
  Assert.IsFalse(ResIssue('C1_res', Unit5Text('{$R *.DFM}'), I), 'Grossschreibung');
  Assert.IsFalse(ResIssue('C1_res', Unit5Text('{$IFDEF X}{$R *.dfm}{$ENDIF}'), I), 'IFDEF-Zweig');
  Assert.IsFalse(ResIssue('C1_res', Unit5Text('{$I Unit5.inc}'), I), '{$I} kann die Direktive tragen');
  Assert.IsTrue(ResIssue('C1_res', Unit5Text('{$I+}'), I), '{$I+} ist der IO-Schalter, kein Include');
  Assert.IsTrue(ResIssue('C1_res', Unit5Text('{$R *.res}'), I), '{$R *.res} ist keine Formdatei');
end;

procedure TTestProjectDesignerFacts.Res_RootClassNotDeclared_No213;
var
  I : TProjRefIssue;
begin
  // Die .dfm gehoert nur dann zur Unit, wenn sie die Wurzelklasse deklariert.
  Assert.IsFalse(ResIssue('C1_res', 'unit Unit5;' + CRLF + 'interface' + CRLF +
    'type TOther = class end;' + CRLF + 'implementation' + CRLF + 'end.' + CRLF, I));
end;

procedure TTestProjectDesignerFacts.Base_Unit5WithResource_No213;
var
  I : TProjRefIssue;
begin
  Assert.IsFalse(ResIssue('base', '', I));
end;

procedure TTestProjectDesignerFacts.C2_FrameUnitOutsideProject_214;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('C2_frame_out');
  try
    I := TheOne(L, prFrameUnit);
    CheckAt(I, 'Project1.dpr', 5, 'unit-missing', False);
    CheckMsgHas(I, 'add "Unit2 in ''Unit2.pas'' {Frame2: TFrame}"');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.A1Frame_FrameWithoutEntry_214;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('A1_frame');
  try
    I := TheOne(L, prFrameUnit);
    CheckAt(I, 'Project1.dpr', 6, 'no-frame-entry', False);
    CheckMsgHas(I, 'Frame21: TFrame2');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.C3_AncestorUnitOutsideProject_215;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('C3_ancestor_out');
  try
    I := TheOne(L, prAncestorUnit);
    CheckAt(I, 'Project1.dpr', 9, 'unit-missing', False);
    CheckMsgHas(I, 'add "Unit5 in ''Unit5.pas'' {Form5}"');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.A1Form_AncestorWithoutEntry_215And217;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('A1_form');
  try
    I := TheOne(L, prAncestorUnit);
    CheckAt(I, 'Project1.dpr', 9, 'no-designer-entry', False);
    I := TheOne(L, prCreateForm);
    CheckAt(I, 'Project1.dpr', 19, 'no-designer-entry', False);
    CheckMsgHas(I, 'Application.CreateForm(TForm5, Form5)');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.C4_UnitOnlyInDproj_216Warning;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('C4_dproj_only');
  try
    I := TheOne(L, prUnitListMismatch);
    CheckAt(I, 'Project1.dproj', 31, 'only-in-dproj', False);
    CheckMsgHas(I, 'add "Unit4 in ''Unit4.pas''"');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.C4_UnitOnlyInDpr_216Hint;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('C4_dpr_only');
  try
    I := TheOne(L, prUnitListMismatch);
    CheckAt(I, 'Project1.dpr', 8, 'only-in-dpr', True);
    CheckMsgHas(I, '<DCCReference Include="Unit4.pas"/>');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.C6_CreateFormForFrame_217;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('C6_frame_create');
  try
    I := TheOne(L, prCreateForm);
    CheckAt(I, 'Project1.dpr', 21, 'frame', False);
    CheckMsgHas(I, 'TFrame2.Create(Owner)');
  finally
    L.Free;
  end;
end;

procedure TTestProjectDesignerFacts.A1DataModule_CreateFormWithoutEntry_217;
var
  L : TList<TProjRefIssue>;
  I : TProjRefIssue;
begin
  L := Analyze('A1_dm');
  try
    I := TheOne(L, prCreateForm);
    CheckAt(I, 'Project1.dpr', 18, 'no-designer-entry', False);
    CheckMsgHas(I, '{DataModule3: TDataModule}');
  finally
    L.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestProjectDesignerFacts);

end.
