unit uTestRdxDccFixes;

// Editorhilfen zu Compiler-Meldungen (uRdxDccFixes, Stufen 4 und 5): die
// Planer auf Text, ohne IDE. H2443 (Unit am Anfang der uses-Klausel des
// Abschnitts, Entscheid E9), H2164 (Adapter auf den SCA053-Planer), die
// $WARN-Tabelle (E7), Sprache ohne Argumente (E5) und der Abgleich gleicher
// Ersetzungen (E4, EditsKey). Stufe 5: W1010 (reintroduce/override),
// W1035, W1000 (Tabelle und Text der Direktive), H2219, W1050 (CharInSet),
// H2077, W1036, W1057/W1058 - je Positiv- und Negativfaelle. Kein
// TLeakFinding - der Kanal kennt keinen (E3).
// Real_*: ECHTE Meldungen (D13, deutsche IDE, 2026-12-17) aus einer
// Fixture mit allen Namensformen (qualifiziert, generisch, Zugriffer,
// Operatoren, for-in, &-Escape, lokal, anonym, {$I}) auf Ausschnitten
// ihres Quelltexts - je Meldung, welche Hilfe kommt und was sie schreibt.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestRdxDccFixes = class
  public
    [Test] procedure H2443_Implementation_UnitFirstInClause;
    [Test] procedure H2443_Interface_UnitFirstInInterfaceClause;
    [Test] procedure H2443_ImplementationWithoutClause_NewClause;
    [Test] procedure H2443_UnitAlreadyThere_NoFix;
    [Test] procedure H2443_UnitAlreadyThereInOtherSection_NoFix;
    [Test] procedure H2443_ForeignLanguage_NoFix;
    [Test] procedure H2443_LineWithoutFunction_Offered;
    [Test] procedure H2443_ArgNotAUnitName_NoFix;
    [Test] procedure H2443_PropertySetter_Enabled;
    [Test] procedure ShortName_RealForms;
    [Test] procedure H2164_RemovesDeclaration;
    [Test] procedure H2164_ForeignLanguage_NoFix;
    [Test] procedure Stale_NoFix;
    [Test] procedure UnknownNumber_NoFix;
    // Vorab-Frage der Gluehbirne "immer an" (2026-12-18): nur Tabellen-
    // Hilfen, nicht das Unterdruecken (E7, nur Kontextmenue).
    [Test] procedure HasHelp_RowsOnly;
    [Test] procedure WarnTable_Consistent;
    [Test] procedure WarnTable_HintsAndRowsNotInside;
    [Test] procedure Suppress_WrapsLine_MenuOnly;
    [Test] procedure Suppress_ForeignLanguage_StillOffered;
    [Test] procedure Suppress_EmptyLine_Disabled;
    [Test] procedure Captions_NameOrigin;
    [Test] procedure Rows_Consistent;
    // Stufe 5
    [Test] procedure W1010_ReintroduceAndOverride_BaseInFile;
    [Test] procedure W1010_BaseNotInFile_OnlyReintroduce;
    [Test] procedure W1010_OtherShape_NoOverride;
    [Test] procedure W1010_AlreadyReintroduced_Disabled;
    [Test] procedure W1035_ResultAtStart;
    [Test] procedure W1035_RecordType_Default;
    [Test] procedure W1035_Procedure_Disabled;
    [Test] procedure W1000_SameFile_ReplacesCall;
    [Test] procedure W1000_ReplacementNotInFile_Disabled;
    [Test] procedure W1000_CallInMethod_Disabled;
    [Test] procedure W1000_ClassBodyBefore_ReplacesCall;
    [Test] procedure W1000_TextWithoutName_HintOnly;
    [Test] procedure W1000_NoText_OnlySuppress;
    [Test] procedure W1000_ThreadResume_Start;
    [Test] procedure W1000_ThreadResumeWithoutProof_Disabled;
    [Test] procedure W1000_ReplacementOf;
    [Test] procedure H2219_RemovesDeclarationAndBody;
    [Test] procedure H2219_Field_NoFix;
    [Test] procedure H2219_PublicMethod_Disabled;
    [Test] procedure W1050_CharInSet_SysUtilsThere;
    [Test] procedure W1050_CharInSet_AddsSysUtils;
    [Test] procedure W1050_IndexedOperand;
    [Test] procedure W1050_ForIn_OnlySuppress;
    [Test] procedure W1050_ForeignLanguage_Offered;
    [Test] procedure H2077_Literal_RemovesLine;
    [Test] procedure H2077_Call_Disabled;
    [Test] procedure H2077_BranchOfThen_Disabled;
    [Test] procedure H2077_Directive_Disabled;
    [Test] procedure W1036_InitAtStart;
    [Test] procedure W1036_InlineVar_Disabled;
    [Test] procedure W1057_CastToString;
    [Test] procedure W1058_CastToAnsiString;
    [Test] procedure W1057_Expression_OnlySuppress;
    [Test] procedure W1057_NamedTarget_OnlySuppress;
    // Echte Meldungen (s. Kopf), Argumente wie der Zerleger sie liest.
    [Test] procedure Real_H2443_AllNameForms;
    [Test] procedure Real_HintsAndW1035;
    [Test] procedure Real_Warnings;
  end;

{$IFNDEF FPC}
  [TestFixture]
  TTestRdxDccFixesDelphi = class
  public
    // E4: dieselbe Ersetzung aus SCA053 und dcc H2164 hat denselben
    // Schluessel - das Menue zeigt sie einmal.
    [Test] procedure Dedup_SameEditAsSca053_SameKey;
    [Test] procedure Dedup_OtherEdit_OtherKey;
    [Test] procedure FindingActionOf_SetsEditKeyOnlyForReplace;
    // Der Kern: Art fakFix fuer die Hilfe, fakRefactor fuer das
    // Unterdruecken, Aktion akReplace auf die Datei der Meldung.
    [Test] procedure Core_DescribeCompilerMessage_Kinds;
    [Test] procedure Core_DescribeCompilerMessage_StaleEmpty;
    // E5 am echten Zerleger: deutscher und englischer Meldungstext geben
    // dieselbe Hilfe, ein franzoesischer keine.
    [Test] procedure H2443_GermanEnglishFrenchText;
    [Test] procedure H2443_PropertySetter_GermanText;
    // Stufe 5: W1010 reintroduce wie SCA149 (E4), Kennzeichnung im Kern,
    // W1010/W1000 aus echten Meldungszeilen.
    [Test] procedure Dedup_W1010_SameEditAsSca149;
    [Test] procedure Core_ChangesBehavior_Override;
    [Test] procedure W1010_W1000_GermanEnglishText;
    // Real_*: dieselben echten Zeilen durch den Zerleger - gleiche
    // Argumente, gleiche Hilfen.
    [Test] procedure Real_ParsedText_SameArgsAndFixes;
    [Test] procedure Real_UmlautText_Parsed;
  end;
{$ENDIF}

implementation

uses
  System.SysUtils, System.Classes,
  uFindingActions,       // TCompilerMessageRef
  uSourcePlaces,         // TSourcePlaces
  uRdxBufferMath,        // TRdxEdit
  uRdxDccFixes,
  {$IFNDEF FPC}
  uRdxActionCore,        // DescribeCompilerMessage, EditsKey
  uRdxDeclFixes,         // MethodDirective (SCA149, E4)
  uRdxCodeMap,           // TRdxCodeMap, TRdxFindingText
  uRdxCleanupFixes,      // UnusedLocalVar (SCA053)
  uCompilerMessageParse, // TryParseCompilerMessage (E5)
  uFixArgs,              // FA_NAME (SCA053 wie uRdxFixTable)
  {$ENDIF}
  uTestRdxTextKit;       // Join, Apply, LineOf

const
  FILE_NAME = 'C:\dcc\u.pas';

function Msg(const ANumber: string; ALine: Integer;
  const AArgs: array of string; AArgsKnown: Boolean = True): TCompilerMessageRef;
var
  i : Integer;
begin
  Result := Default(TCompilerMessageRef);
  Result.FileName  := FILE_NAME;
  Result.Line      := ALine;
  Result.Number    := ANumber;
  Result.ArgsKnown := AArgsKnown;
  SetLength(Result.Args, Length(AArgs));
  for i := 0 to High(AArgs) do
    Result.Args[i] := AArgs[i];
end;

// Die Hilfen zu AMsg auf ASource (Baum und Zeilen auf demselben Text).
function FixesOn(const ASource: string;
  const AMsg: TCompilerMessageRef): TArray<TRdxDccFix>;
var
  SL     : TStringList;
  Places : TSourcePlaces;
begin
  SL := TStringList.Create;
  Places := TSourcePlaces.Create;
  try
    SL.Text := ASource;
    Assert.IsTrue(Places.OpenSource('u.pas', ASource), 'OpenSource');
    Result := TRdxDccFixes.FixesFor(Places, SL, AMsg);
  finally
    Places.Free;
    SL.Free;
  end;
end;

// Endet S auf ASuffix? (FPC 3.2 kennt string.EndsWith nicht.)
function HasSuffix(const S, ASuffix: string): Boolean;
begin
  Result := (Length(S) >= Length(ASuffix))
    and (Copy(S, Length(S) - Length(ASuffix) + 1, MaxInt) = ASuffix);
end;

// Ohne Zeilenwechsel-Unterschiede: CRLF und LF gleich.
function Flat(const S: string): string;
begin
  Result := StringReplace(S, #13#10, #10, [rfReplaceAll]);
end;

const
  // Wie die Fixture uDccMain.pas: implementation-uses mit zwei Eintraegen,
  // MessageDlg ohne System.UITypes (H2443).
  SRC_IMPL: array[0..13] of string = (
    'unit u;',                                       // 1
    '',                                              // 2
    'interface',                                     // 3
    '',                                              // 4
    'uses',                                          // 5
    '  System.Classes;',                             // 6
    '',                                              // 7
    'implementation',                                // 8
    '',                                              // 9
    'uses',                                          // 10
    '  System.SysUtils,',                            // 11
    '  Vcl.Dialogs;',                                // 12
    '',                                              // 13
    'procedure P; begin MessageDlg(''x'', mtInformation, [mbOK], 0); end; end.'); // 14

function SrcImpl: string;
begin
  Result := Join(SRC_IMPL);
end;

{ TTestRdxDccFixes }

procedure TTestRdxDccFixes.H2443_Implementation_UnitFirstInClause;
var
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  F := FixesOn(SrcImpl, Msg('H2443', 14, ['MessageDlg', 'System.UITypes']));
  Assert.AreEqual<Integer>(1, Length(F), 'eine Hilfe');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsFalse(F[0].MenuOnly, 'Hilfe auch in der Birne');
  Assert.AreEqual<Integer>(1, Length(F[0].Edits));
  Out_ := Flat(Apply(SrcImpl, F[0].Edits[0]));
  Assert.IsTrue(Pos(#10'uses'#10'  System.UITypes, System.SysUtils,'#10
    + '  Vcl.Dialogs;', Out_) > 0, Out_);
  // Die interface-uses bleibt unberuehrt.
  Assert.IsTrue(Pos('interface'#10#10'uses'#10'  System.Classes;', Out_) > 0,
    Out_);
end;

procedure TTestRdxDccFixes.H2443_Interface_UnitFirstInInterfaceClause;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  // Die Meldung im interface-Teil (ein Inline-Aufruf in einer Konstanten
  // reicht dem Test - der Planer fragt nur den Abschnitt der Zeile).
  Src := Join(['unit u;', 'interface', 'uses', '  System.Classes;',
    'const C = ''MessageDlg'';', 'implementation', 'uses', '  Vcl.Dialogs;',
    'end.']);
  F := FixesOn(Src, Msg('H2443', 5, ['MessageDlg', 'System.UITypes']));
  Assert.AreEqual<Integer>(1, Length(F), 'eine Hilfe');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Out_ := Flat(Apply(Src, F[0].Edits[0]));
  Assert.IsTrue(Pos('uses'#10'  System.UITypes, System.Classes;', Out_) > 0,
    Out_);
  Assert.IsTrue(Pos('uses'#10'  Vcl.Dialogs;', Out_) > 0,
    'implementation-uses bleibt: ' + Out_);
end;

procedure TTestRdxDccFixes.H2443_ImplementationWithoutClause_NewClause;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Src := Join(['unit u;', 'interface', 'uses', '  System.Classes;',
    'implementation', '',
    'procedure P; begin MessageDlg(''x'', mtInformation, [mbOK], 0); end;',
    'end.']);
  F := FixesOn(Src, Msg('H2443', 7, ['MessageDlg', 'System.UITypes']));
  Assert.AreEqual<Integer>(1, Length(F), 'eine Hilfe');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Out_ := Flat(Apply(Src, F[0].Edits[0]));
  Assert.IsTrue(Pos('implementation'#10#10'uses'#10'  System.UITypes;', Out_)
    > 0, Out_);
  Assert.IsTrue(Pos('uses'#10'  System.Classes;', Out_) > 0,
    'interface-uses bleibt: ' + Out_);
end;

procedure TTestRdxDccFixes.H2443_UnitAlreadyThere_NoFix;
var
  Src : string;
begin
  Src := StringReplace(SrcImpl, '  Vcl.Dialogs;',
    '  Vcl.Dialogs, System.UITypes;', []);
  Assert.AreEqual<Integer>(0, Length(FixesOn(Src,
    Msg('H2443', 14, ['MessageDlg', 'System.UITypes']))),
    'schon da: keine Hilfe (E9)');
end;

procedure TTestRdxDccFixes.H2443_UnitAlreadyThereInOtherSection_NoFix;
var
  Src : string;
begin
  // In der interface-uses gilt die Unit auch im implementation-Teil.
  Src := StringReplace(SrcImpl, '  System.Classes;',
    '  System.Classes, UITypes;', []);
  Assert.AreEqual<Integer>(0, Length(FixesOn(Src,
    Msg('H2443', 14, ['MessageDlg', 'System.UITypes']))),
    'Kurzname in der interface-uses: keine Hilfe');
end;

procedure TTestRdxDccFixes.H2443_ForeignLanguage_NoFix;
begin
  // E5: ohne Argumente (Text weder DE noch EN) keine Tabellen-Hilfe; H2443
  // hat kein Unterdruecken.
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl,
    Msg('H2443', 14, [], False))), 'ohne Argumente');
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl,
    Msg('H2443', 14, ['MessageDlg', 'System.UITypes'], False))),
    'Argumente, aber Sprache unbekannt');
end;

procedure TTestRdxDccFixes.H2443_LineWithoutFunction_Offered;
var
  F : TArray<TRdxDccFix>;
begin
  // Die Zeile muss die Funktion nicht nennen: dcc verschiebt sie in einer
  // Routine mit {$I} und nennt Zugriffer/Operatoren (s. Real_H2443_*).
  // Die Ersetzung haengt nur am Abschnitt der Zeile.
  F := FixesOn(SrcImpl, Msg('H2443', 13, ['MessageDlg', 'System.UITypes']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.AreEqual('System.UITypes, System.SysUtils', F[0].Edits[0].NewText);
  Assert.IsTrue(Pos('MessageDlg', F[0].Hint) > 0, F[0].Hint);
end;

procedure TTestRdxDccFixes.H2443_ArgNotAUnitName_NoFix;
begin
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl,
    Msg('H2443', 14, ['MessageDlg', 'System UITypes']))), 'Leerzeichen');
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl,
    Msg('H2443', 14, ['MessageDlg', 'System.']))), 'Punkt am Ende');
  Assert.IsTrue(TRdxDccFixes.IsUnitName('System.UITypes'));
  Assert.IsTrue(TRdxDccFixes.IsUnitName('UITypes'));
  Assert.IsFalse(TRdxDccFixes.IsUnitName('.UITypes'));
  Assert.IsFalse(TRdxDccFixes.IsUnitName('1Unit'));
end;

procedure TTestRdxDccFixes.H2443_PropertySetter_Enabled;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  // Nico 2026-12-17: der Compiler nennt den Setter der Property
  // ('TFDParam.SetAsInteger'), in der Zeile steht nur '.AsInteger :='.
  Src := Join(['unit u;', 'interface', 'implementation', 'uses',
    '  FireDAC.Comp.Client;',
    'procedure P(Q: TFDQuery); begin Q.ParamByName(''ID'').AsInteger := 1; end;',
    'end.']);
  F := FixesOn(Src, Msg('H2443', 6,
    ['TFDParam.SetAsInteger', 'FireDAC.Stan.Param']));
  Assert.AreEqual<Integer>(1, Length(F), 'eine Hilfe');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.AreEqual<Integer>(1, Length(F[0].Edits));
  Out_ := Flat(Apply(Src, F[0].Edits[0]));
  Assert.IsTrue(Pos('uses'#10'  FireDAC.Stan.Param, FireDAC.Comp.Client;',
    Out_) > 0, Out_);
end;

procedure TTestRdxDccFixes.ShortName_RealForms;
begin
  // Namen, wie D13 sie meldet (Kopf von uRdxDccFixes, ECHTE MELDUNGEN).
  Assert.AreEqual('SetAsInteger',
    TRdxDccFixes.ShortName('TFDParam.SetAsInteger'));
  Assert.AreEqual('GenFunc',
    TRdxDccFixes.ShortName('uRealHints.THintGen<T>.GenFunc'));
  Assert.AreEqual('GenW1035', TRdxDccFixes.ShortName('THintObj.GenW1035<T>'));
  Assert.AreEqual('op_Implicit',
    TRdxDccFixes.ShortName('TLibRec.&op_Implicit'));
  Assert.AreEqual('TWarnGenBase',
    TRdxDccFixes.ShortName('TWarnGenBase<Integer>'));
  Assert.AreEqual('[0]', TRdxDccFixes.ShortName('W1035Anon.[0]'));
  Assert.AreEqual('Begin', TRdxDccFixes.ShortName('Begin'));
  // Punkte in spitzen Klammern trennen nicht (Form nicht gemessen).
  Assert.AreEqual('Sort', TRdxDccFixes.ShortName('TArray.Sort<System.Integer>'));
  Assert.AreEqual('TBase', TRdxDccFixes.ShortName(
    'uX.TBase<System.Generics.Collections.TList<System.Integer>>'));
end;

const
  SRC_UNUSED: array[0..9] of string = (
    'unit u;',
    'interface',
    'implementation',
    'procedure UnusedVar;',
    'var',
    '  Unused: Integer;',          // 6
    '  Used: Integer;',
    'begin',
    '  Used := 1; if Used > 0 then Exit; end;',
    'end.');

procedure TTestRdxDccFixes.H2164_RemovesDeclaration;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Src := Join(SRC_UNUSED);
  F := FixesOn(Src, Msg('H2164', 6, ['Unused', 'UnusedVar']));
  Assert.AreEqual<Integer>(1, Length(F), 'eine Hilfe');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsFalse(F[0].MenuOnly);
  Out_ := Flat(Apply(Src, F[0].Edits[0]));
  Assert.IsFalse(Pos('Unused:', Out_) > 0, Out_);
  Assert.IsTrue(Pos('  Used: Integer;', Out_) > 0, Out_);
end;

procedure TTestRdxDccFixes.H2164_ForeignLanguage_NoFix;
begin
  Assert.AreEqual<Integer>(0, Length(FixesOn(Join(SRC_UNUSED),
    Msg('H2164', 6, [], False))));
end;

procedure TTestRdxDccFixes.Stale_NoFix;
var
  M : TCompilerMessageRef;
begin
  M := Msg('H2443', 14, ['MessageDlg', 'System.UITypes']);
  M.Stale := True;
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl, M)), 'H2443');
  M := Msg(DCC_WARN_NUMBERS[0], 14, []);
  M.Stale := True;
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl, M)), 'Unterdruecken');
end;

procedure TTestRdxDccFixes.UnknownNumber_NoFix;
begin
  Assert.IsFalse(TRdxDccFixes.Handles('H9999'));
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl,
    Msg('H9999', 14, ['a', 'b']))));
end;

procedure TTestRdxDccFixes.HasHelp_RowsOnly;
var
  i, j : Integer;
  Row  : Boolean;
begin
  for i := 0 to DCC_ROW_HIGH do
    Assert.IsTrue(TRdxDccFixes.HasHelp(DCC_NUMBERS[i]), DCC_NUMBERS[i]);
  Assert.IsTrue(TRdxDccFixes.HasHelp(LowerCase(DCC_NUMBERS[0])),
    'Gross/Klein egal wie Handles');
  // Nummern nur in der $WARN-Tabelle (ohne eigene Zeile) haben keine
  // Hilfe; W1000 steht in beiden Tabellen und zaehlt ueber die Zeile.
  for i := 0 to DCC_WARN_HIGH do
  begin
    Row := False;
    for j := 0 to DCC_ROW_HIGH do
      if SameText(DCC_NUMBERS[j], DCC_WARN_NUMBERS[i]) then
        Row := True;
    Assert.AreEqual<Boolean>(Row, TRdxDccFixes.HasHelp(DCC_WARN_NUMBERS[i]),
      DCC_WARN_NUMBERS[i] + ': Hilfe nur mit eigener Zeile');
  end;
  Assert.IsFalse(TRdxDccFixes.HasHelp('H9999'));
  Assert.IsFalse(TRdxDccFixes.HasHelp(''));
end;

procedure TTestRdxDccFixes.WarnTable_Consistent;
var
  i, k : Integer;
  Id   : string;
  C    : Char;
begin
  for i := 0 to DCC_WARN_HIGH do
  begin
    Assert.IsTrue((Length(DCC_WARN_NUMBERS[i]) = 5)
      and (DCC_WARN_NUMBERS[i][1] = 'W'), DCC_WARN_NUMBERS[i]);
    Id := DCC_WARN_IDENTS[i];
    Assert.IsTrue(Id <> '', DCC_WARN_NUMBERS[i]);
    for C in Id do
      Assert.IsTrue(CharInSet(C, ['A'..'Z', '0'..'9', '_']), Id);
    Assert.AreEqual(Id, TRdxDccFixes.WarnIdentOf(DCC_WARN_NUMBERS[i]));
    Assert.IsTrue(TRdxDccFixes.Handles(DCC_WARN_NUMBERS[i]));
    for k := i + 1 to DCC_WARN_HIGH do
    begin
      Assert.AreNotEqual(DCC_WARN_NUMBERS[i], DCC_WARN_NUMBERS[k], 'Nummer doppelt');
      Assert.AreNotEqual(DCC_WARN_IDENTS[i], DCC_WARN_IDENTS[k], 'Bezeichner doppelt');
    end;
  end;
end;

procedure TTestRdxDccFixes.WarnTable_HintsAndRowsNotInside;
var
  i : Integer;
begin
  // Gemessen ohne Wirkung an der Zeile (Kopf uRdxDccFixes): kein Eintrag.
  Assert.AreEqual('', TRdxDccFixes.WarnIdentOf('W1010'), 'W1010');
  Assert.AreEqual('', TRdxDccFixes.WarnIdentOf('W1036'), 'W1036');
  // Nicht gemessen: kein Eintrag (W1000-Familie ausser W1000).
  Assert.AreEqual('', TRdxDccFixes.WarnIdentOf('W1002'), 'W1002');
  // Hinweise (H) lassen sich mit $WARN nicht abschalten: keine H-Zeile der
  // Hilfe-Tabelle hat einen Bezeichner (W-Zeilen duerfen, Stufe 5).
  for i := 0 to DCC_ROW_HIGH do
    if DCC_NUMBERS[i][1] = 'H' then
      Assert.AreEqual('', TRdxDccFixes.WarnIdentOf(DCC_NUMBERS[i]),
        DCC_NUMBERS[i]);
end;

procedure TTestRdxDccFixes.Suppress_WrapsLine_MenuOnly;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Id  : string;
  Out_: string;
begin
  Src := Join(SRC_UNUSED);
  Id := DCC_WARN_IDENTS[0];
  F := FixesOn(Src, Msg(DCC_WARN_NUMBERS[0], 9, ['x']));
  Assert.AreEqual<Integer>(1, Length(F), 'nur das Unterdruecken');
  Assert.IsTrue(F[0].MenuOnly, 'E7: nur Kontextmenue');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Out_ := Flat(Apply(Src, F[0].Edits[0]));
  Assert.IsTrue(Pos('begin'#10'  {$WARN ' + Id + ' OFF}'#10
    + '  Used := 1; if Used > 0 then Exit; end;'#10
    + '  {$WARN ' + Id + ' DEFAULT}'#10'end.', Out_) > 0, Out_);
end;

procedure TTestRdxDccFixes.Suppress_ForeignLanguage_StillOffered;
var
  F : TArray<TRdxDccFix>;
begin
  // E5: das Unterdruecken braucht kein Argument.
  F := FixesOn(Join(SRC_UNUSED), Msg(DCC_WARN_NUMBERS[0], 9, [], False));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
end;

procedure TTestRdxDccFixes.Suppress_EmptyLine_Disabled;
var
  F : TArray<TRdxDccFix>;
begin
  F := FixesOn(SrcImpl, Msg(DCC_WARN_NUMBERS[0], 13, []));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'leere Zeile');
  Assert.AreEqual<Integer>(0, Length(F[0].Edits));
end;

procedure TTestRdxDccFixes.Captions_NameOrigin;
var
  F : TArray<TRdxDccFix>;
begin
  // E4: jede Hilfe nennt ihre Herkunft.
  F := FixesOn(SrcImpl, Msg('H2443', 14, ['MessageDlg', 'System.UITypes']));
  Assert.IsTrue(HasSuffix(F[0].Caption, ' (dcc H2443)'), F[0].Caption);
  F := FixesOn(Join(SRC_UNUSED), Msg('H2164', 6, ['Unused', 'UnusedVar']));
  Assert.IsTrue(HasSuffix(F[0].Caption, ' (dcc H2164)'), F[0].Caption);
  Assert.IsTrue(Pos('Unused', F[0].Caption) > 0, F[0].Caption);
  F := FixesOn(SrcImpl, Msg(LowerCase(DCC_WARN_NUMBERS[0]), 14, []));
  Assert.IsTrue(HasSuffix(F[0].Caption, ' (dcc ' + DCC_WARN_NUMBERS[0] + ')'),
    F[0].Caption);
end;

procedure TTestRdxDccFixes.Rows_Consistent;
var
  i : Integer;
begin
  for i := 0 to DCC_ROW_HIGH do
  begin
    Assert.IsTrue(TRdxDccFixes.Handles(DCC_NUMBERS[i]), DCC_NUMBERS[i]);
    Assert.IsTrue(Pos('%s', DCC_CAPTIONS[i]) > 0, DCC_CAPTIONS[i]);
    Assert.IsTrue(DCC_HINTS[i] <> '', DCC_NUMBERS[i]);
  end;
  Assert.IsTrue(TRdxDccFixes.NeedsPlaces('H2443'));
  Assert.IsTrue(TRdxDccFixes.NeedsPlaces('W1050'));
  Assert.IsFalse(TRdxDccFixes.NeedsPlaces('H2164'));
  Assert.IsFalse(TRdxDccFixes.NeedsArgs('W1050'), 'W1050 ohne Argument');
  Assert.IsTrue(TRdxDccFixes.NeedsArgs('W1010'));
  Assert.IsFalse(TRdxDccFixes.NeedsArgs('W1020'), 'nur $WARN');
end;

{ ---- Stufe 5 ---- }

// Die Hilfen ohne das Unterdruecken (E7, MenuOnly).
function TableFixes(const AFixes: TArray<TRdxDccFix>): TArray<TRdxDccFix>;
var
  F : TRdxDccFix;
begin
  Result := nil;
  for F in AFixes do
    if not F.MenuOnly then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := F;
    end;
end;

const
  // Wie die Fixture uDccMain.pas (W1010 an Zeile 9).
  SRC_W1010: array[0..17] of string = (
    'unit u;',                                       // 1
    'interface',                                     // 2
    'type',                                          // 3
    '  TBase = class',                               // 4
    '  public',                                      // 5
    '    procedure Paint; virtual;',                 // 6
    '  end;',                                        // 7
    '  TDerived = class(TBase)',                     // 8
    '    procedure Paint;',                          // 9
    '  end;',                                        // 10
    'implementation',                                // 11
    'procedure TBase.Paint;',                        // 12
    'begin',                                         // 13
    'end;',                                          // 14
    'procedure TDerived.Paint;',                     // 15
    'begin',                                         // 16
    'end;',                                          // 17
    'end.');                                         // 18

procedure TTestRdxDccFixes.W1010_ReintroduceAndOverride_BaseInFile;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := Join(SRC_W1010);
  F := FixesOn(Src, Msg('W1010', 9, ['Paint', 'TBase']));
  Assert.AreEqual<Integer>(2, Length(F), 'reintroduce und override');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsFalse(F[0].ChangesBehavior, 'reintroduce ist bedeutungsgleich');
  Assert.IsTrue(Pos('reintroduce', F[0].Caption) > 0, F[0].Caption);
  Assert.IsTrue(Pos('    procedure Paint; reintroduce;',
    Flat(Apply(Src, F[0].Edits))) > 0, 'reintroduce hinter dem Kopf');
  Assert.IsTrue(F[1].Enabled, F[1].Hint);
  Assert.IsTrue(F[1].ChangesBehavior, 'override aendert das Verhalten');
  Assert.IsTrue(Pos('    procedure Paint; override;',
    Flat(Apply(Src, F[1].Edits))) > 0, 'override hinter dem Kopf');
  Assert.IsTrue(HasSuffix(F[1].Caption, ' (dcc W1010)'), F[1].Caption);
end;

procedure TTestRdxDccFixes.W1010_BaseNotInFile_OnlyReintroduce;
var
  F : TArray<TRdxDccFix>;
begin
  // Der Basistyp steht in einer anderen Unit: override nicht belegbar -
  // kein Eintrag, reintroduce bleibt.
  F := FixesOn(Join(SRC_W1010), Msg('W1010', 9, ['Paint', 'TOtherBase']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(Pos('reintroduce', F[0].Caption) > 0, F[0].Caption);
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
end;

procedure TTestRdxDccFixes.W1010_OtherShape_NoOverride;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := StringReplace(Join(SRC_W1010), '    procedure Paint; virtual;',
    '    procedure Paint(A: Integer); virtual;', []);
  F := FixesOn(Src, Msg('W1010', 9, ['Paint', 'TBase']));
  Assert.AreEqual<Integer>(1, Length(F), 'andere Form: nur reintroduce');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  // Statisch gleicher Form: auch kein override.
  Src := StringReplace(Join(SRC_W1010), '    procedure Paint; virtual;',
    '    procedure Paint;', []);
  Assert.AreEqual<Integer>(1, Length(FixesOn(Src,
    Msg('W1010', 9, ['Paint', 'TBase']))), 'nicht virtuell');
end;

procedure TTestRdxDccFixes.W1010_AlreadyReintroduced_Disabled;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := StringReplace(Join(SRC_W1010), '    procedure Paint;'#13#10,
    '    procedure Paint; reintroduce;'#13#10, []);
  F := FixesOn(Src, Msg('W1010', 9, ['Paint', 'TBase']));
  Assert.AreEqual<Integer>(1, Length(F), 'nur der gesperrte reintroduce');
  Assert.IsFalse(F[0].Enabled, 'schon da');
  Assert.AreEqual<Integer>(0, Length(F[0].Edits));
end;

const
  // Wie die Fixture Sub\uDccSub.pas (W1035 an Zeile 7, W1036 an Zeile 14).
  SRC_SUB: array[0..16] of string = (
    'unit u;',                                       // 1
    'interface',                                     // 2
    'implementation',                                // 3
    'function MaybeResult(A: Boolean): Integer;',    // 4
    'begin',                                         // 5
    '  if A then Result := 1;',                      // 6
    'end;',                                          // 7
    'procedure MaybeInit;',                          // 8
    'var',                                           // 9
    '  I: Integer;',                                 // 10
    'begin',                                         // 11
    '  if ParamCount > 0 then',                      // 12
    '    I := 1;',                                   // 13
    '  Writeln(I);',                                 // 14
    'end;',                                          // 15
    'end.',                                          // 16
    '');                                             // 17

procedure TTestRdxDccFixes.W1035_ResultAtStart;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Src := Join(SRC_SUB);
  F := TableFixes(FixesOn(Src, Msg('W1035', 7, ['MaybeResult'])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsTrue(F[0].ChangesBehavior, 'gekennzeichnet wie SCA121');
  Out_ := Flat(Apply(Src, F[0].Edits));
  Assert.IsTrue(Pos('begin'#10'  Result := 0;'#10'  if A then', Out_) > 0, Out_);
end;

procedure TTestRdxDccFixes.W1035_RecordType_Default;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := Join(['unit u;', 'interface', 'type', '  TRec = record X: Integer; end;',
    'implementation', 'function Get(A: Boolean): TRec;', 'begin',
    '  if A then Result.X := 1;', 'end;', 'end.']);
  F := TableFixes(FixesOn(Src, Msg('W1035', 9, ['Get'])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsTrue(Pos('Result := Default(TRec);', Apply(Src, F[0].Edits)) > 0,
    F[0].Hint);
end;

procedure TTestRdxDccFixes.W1035_Procedure_Disabled;
var
  F : TArray<TRdxDccFix>;
begin
  // Die Zeile liegt in einer Prozedur (Meldung veraltet): gesperrt.
  F := TableFixes(FixesOn(Join(SRC_SUB), Msg('W1035', 15, ['MaybeResult'])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'keine Funktion');
  Assert.AreNotEqual('', F[0].Hint);
end;

const
  // Wie die Fixture uDccMain.pas (W1000 an Zeile 11).
  SRC_DEPR: array[0..16] of string = (
    'unit u;',                                       // 1
    'interface',                                     // 2
    'procedure OldRoutine; deprecated ''use NewRoutine'';', // 3
    'procedure NewRoutine;',                         // 4
    'implementation',                                // 5
    'procedure OldRoutine;',                         // 6
    'begin',                                         // 7
    'end;',                                          // 8
    'procedure CallDeprecated;',                     // 9
    'begin',                                         // 10
    '  OldRoutine;                 // W1000',        // 11
    'end;',                                          // 12
    'procedure NewRoutine;',                         // 13
    'begin',                                         // 14
    'end;',                                          // 15
    'end.',                                          // 16
    '');                                             // 17

procedure TTestRdxDccFixes.W1000_SameFile_ReplacesCall;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := Join(SRC_DEPR);
  F := FixesOn(Src, Msg('W1000', 11, ['OldRoutine', 'use NewRoutine']));
  Assert.AreEqual<Integer>(2, Length(F), 'Ersatz und Unterdruecken');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsFalse(F[0].MenuOnly);
  Assert.IsFalse(F[0].ChangesBehavior);
  Assert.IsTrue(Pos('  NewRoutine;                 // W1000',
    Apply(Src, F[0].Edits)) > 0, F[0].Hint);
  Assert.IsTrue(F[1].MenuOnly, 'Unterdruecken bleibt im Menue');
end;

procedure TTestRdxDccFixes.W1000_ReplacementNotInFile_Disabled;
var
  F : TArray<TRdxDccFix>;
begin
  // Der Text nennt einen Namen, der hier nicht deklariert ist: nur Hinweis.
  F := TableFixes(FixesOn(Join(SRC_DEPR),
    Msg('W1000', 11, ['OldRoutine', 'use OtherRoutine instead'])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'nicht belegt');
  Assert.IsTrue(Pos('OtherRoutine', F[0].Caption) > 0, F[0].Caption);
  Assert.AreNotEqual('', F[0].Hint);
end;

procedure TTestRdxDccFixes.W1000_CallInMethod_Disabled;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  // Der Aufruf in einer Methode: ein Member NewRoutine einer Vorfahren-
  // klasse koennte den Namen fangen.
  Src := StringReplace(Join(SRC_DEPR), 'procedure CallDeprecated;',
    'procedure TFoo.CallDeprecated;', []);
  F := TableFixes(FixesOn(Src, Msg('W1000', 11, ['OldRoutine',
    'use NewRoutine'])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'Methode');
end;

procedure TTestRdxDccFixes.W1000_ClassBodyBefore_ReplacesCall;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  // Handtest D13 2026-12-17: eine Klasse im implementation-Teil vor dem
  // Aufruf sperrte den Ersatz (Kopf "procedure Used;" im Klassenrumpf).
  Src := Join(['unit u;', 'interface',
    'procedure OldRoutine; deprecated ''use NewRoutine'';',
    'procedure NewRoutine;', 'implementation', 'type',
    '  TPriv = class', '  public', '    procedure Used;', '  end;',
    'procedure TPriv.Used;', 'begin', 'end;',
    'procedure OldRoutine;', 'begin', 'end;',
    'procedure CallDeprecated;', 'begin',
    '  OldRoutine;',                                   // 19
    'end;', 'procedure NewRoutine;', 'begin', 'end;', 'end.', '']);
  F := TableFixes(FixesOn(Src, Msg('W1000', 19, ['OldRoutine',
    'use NewRoutine'])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsTrue(Pos('  NewRoutine;', Apply(Src, F[0].Edits)) > 0, F[0].Hint);
end;

procedure TTestRdxDccFixes.W1000_TextWithoutName_HintOnly;
var
  F : TArray<TRdxDccFix>;
begin
  F := TableFixes(FixesOn(Join(SRC_DEPR),
    Msg('W1000', 11, ['OldRoutine', 'Moved to the AnsiStrings unit'])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'nur Hinweis');
  Assert.IsTrue(Pos('Moved to the AnsiStrings unit', F[0].Caption) > 0,
    F[0].Caption);
end;

procedure TTestRdxDccFixes.W1000_NoText_OnlySuppress;
var
  F : TArray<TRdxDccFix>;
begin
  F := FixesOn(Join(SRC_DEPR), Msg('W1000', 11, ['OldRoutine']));
  Assert.AreEqual<Integer>(1, Length(F), 'kein Text, kein Paar');
  Assert.IsTrue(F[0].MenuOnly);
end;

const
  SRC_THREAD: array[0..10] of string = (
    'unit u;',                                       // 1
    'interface',                                     // 2
    'implementation',                                // 3
    'uses System.Classes;',                          // 4
    'procedure Run;',                                // 5
    'var',                                           // 6
    '  T: TWorkerThread;',                           // 7
    'begin',                                         // 8
    '  T := TWorkerThread.Create(True);',            // 9
    '  T.Resume;',                                   // 10
    'end; end.');                                    // 11

procedure TTestRdxDccFixes.W1000_ThreadResume_Start;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := Join(SRC_THREAD);
  F := TableFixes(FixesOn(Src, Msg('W1000', 10, ['Resume'])));
  Assert.AreEqual<Integer>(1, Length(F), 'RTL-Paar ohne Text');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsTrue(Pos('  T.Start;', Apply(Src, F[0].Edits)) > 0, F[0].Hint);
end;

procedure TTestRdxDccFixes.W1000_ThreadResumeWithoutProof_Disabled;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  // Ohne Create(True) davor: Start wuerde werfen - gesperrt.
  Src := StringReplace(Join(SRC_THREAD), 'Create(True)', 'Create(False)', []);
  F := TableFixes(FixesOn(Src, Msg('W1000', 10, ['Resume'])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'nicht bewiesen');
end;

procedure TTestRdxDccFixes.W1000_ReplacementOf;
begin
  Assert.AreEqual('NewRoutine', TRdxDccFixes.ReplacementOf('use NewRoutine'));
  Assert.AreEqual('Start', TRdxDccFixes.ReplacementOf('Use Start instead.'));
  Assert.AreEqual('NewX', TRdxDccFixes.ReplacementOf('replaced by NewX()'));
  Assert.AreEqual('A.B', TRdxDccFixes.ReplacementOf('use A.B'));
  Assert.AreEqual('', TRdxDccFixes.ReplacementOf('Moved to AnsiStrings'));
  Assert.AreEqual('', TRdxDccFixes.ReplacementOf('use X or Y'));
  Assert.AreEqual('', TRdxDccFixes.ReplacementOf(''));
end;

const
  SRC_PRIV: array[0..17] of string = (
    'unit u;',                                       // 1
    'interface',                                     // 2
    'type',                                          // 3
    '  TFoo = class',                                // 4
    '  private',                                     // 5
    '    FX: Integer;',                              // 6
    '    procedure NeverCalled;',                    // 7
    '  public',                                      // 8
    '    procedure Used;',                           // 9
    '  end;',                                        // 10
    'implementation',                                // 11
    'procedure TFoo.NeverCalled;',                   // 12
    'begin',                                         // 13
    'end;',                                          // 14
    'procedure TFoo.Used;',                          // 15
    'begin',                                         // 16
    'end;',                                          // 17
    'end.');                                         // 18

procedure TTestRdxDccFixes.H2219_RemovesDeclarationAndBody;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Src := Join(SRC_PRIV);
  F := FixesOn(Src, Msg('H2219', 7, ['NeverCalled']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsFalse(F[0].MenuOnly);
  Out_ := Apply(Src, F[0].Edits);
  Assert.AreEqual<Integer>(0, Pos('NeverCalled', Out_), Out_);
  Assert.IsTrue(Pos('procedure TFoo.Used;', Out_) > 0, Out_);
  Assert.IsTrue(Pos('FX: Integer;', Out_) > 0, Out_);
end;

procedure TTestRdxDccFixes.H2219_Field_NoFix;
begin
  // H2219 auch fuer Felder - dafuer gibt es keine Hilfe.
  Assert.AreEqual<Integer>(0, Length(FixesOn(Join(SRC_PRIV),
    Msg('H2219', 6, ['FX']))));
end;

procedure TTestRdxDccFixes.H2219_PublicMethod_Disabled;
var
  F : TArray<TRdxDccFix>;
begin
  // Die Zeile traegt eine public-Methode (Meldung passt nicht mehr):
  // gesperrt mit dem Grund von SCA147.
  F := FixesOn(Join(SRC_PRIV), Msg('H2219', 9, ['Used']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'nicht private');
  Assert.AreNotEqual('', F[0].Hint);
end;

const
  SRC_SET: array[0..11] of string = (
    'unit u;',                                       // 1
    'interface',                                     // 2
    'implementation',                                // 3
    'uses',                                          // 4
    '  System.SysUtils;',                            // 5
    'procedure P;',                                  // 6
    'var',                                           // 7
    '  C: Char;',                                    // 8
    'begin',                                         // 9
    '  if C in [''a'', ''b''] then Writeln(C);',     // 10
    'end;',                                          // 11
    'end.');                                         // 12

procedure TTestRdxDccFixes.W1050_CharInSet_SysUtilsThere;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := Join(SRC_SET);
  F := FixesOn(Src, Msg('W1050', 10, []));
  Assert.AreEqual<Integer>(2, Length(F), 'CharInSet und Unterdruecken');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsTrue(F[0].ChangesBehavior, 'ueber #255 anders');
  Assert.AreEqual<Integer>(1, Length(F[0].Edits), 'SysUtils ist da');
  Assert.IsTrue(Pos('  if CharInSet(C, [''a'', ''b'']) then Writeln(C);',
    Apply(Src, F[0].Edits)) > 0, F[0].Hint);
  Assert.IsTrue(F[1].MenuOnly);
end;

procedure TTestRdxDccFixes.W1050_CharInSet_AddsSysUtils;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Src := StringReplace(Join(SRC_SET), '  System.SysUtils;', '  System.Classes;',
    []);
  F := TableFixes(FixesOn(Src, Msg('W1050', 10, [])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.AreEqual<Integer>(2, Length(F[0].Edits), 'Ersatz und uses');
  Out_ := Flat(Apply(Src, F[0].Edits));
  Assert.IsTrue(Pos('uses'#10'  System.SysUtils, System.Classes;', Out_) > 0,
    Out_);
  Assert.IsTrue(Pos('CharInSet(C, ', Out_) > 0, Out_);
end;

procedure TTestRdxDccFixes.W1050_IndexedOperand;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := StringReplace(Join(SRC_SET),
    '  if C in [''a'', ''b''] then Writeln(C);',
    '  while (I > 0) and (S[I] in [''0''..''9'']) do Dec(I);', []);
  F := TableFixes(FixesOn(Src, Msg('W1050', 10, [])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsTrue(Pos('(CharInSet(S[I], [''0''..''9'']))',
    Apply(Src, F[0].Edits)) > 0, F[0].Hint);
end;

procedure TTestRdxDccFixes.W1050_ForIn_OnlySuppress;
var
  Src : string;
begin
  // 'for C in [..]' ist keine Mengenpruefung; 'not C in [..]' bindet anders.
  Src := StringReplace(Join(SRC_SET),
    '  if C in [''a'', ''b''] then Writeln(C);',
    '  for C in [''a'', ''b''] do Writeln(C);', []);
  Assert.AreEqual<Integer>(0, Length(TableFixes(FixesOn(Src,
    Msg('W1050', 10, [])))), 'for-in');
  Src := StringReplace(Join(SRC_SET), 'if C in', 'if not C in', []);
  Assert.AreEqual<Integer>(0, Length(TableFixes(FixesOn(Src,
    Msg('W1050', 10, [])))), 'not davor');
  Src := StringReplace(Join(SRC_SET), '] then', '] + S then', []);
  Assert.AreEqual<Integer>(0, Length(TableFixes(FixesOn(Src,
    Msg('W1050', 10, [])))), 'Operator hinter der Menge');
end;

procedure TTestRdxDccFixes.W1050_ForeignLanguage_Offered;
var
  F : TArray<TRdxDccFix>;
begin
  // E5: W1050 braucht kein Argument (D13 meldet den Text englisch auch in
  // der deutschen IDE).
  F := TableFixes(FixesOn(Join(SRC_SET), Msg('W1050', 10, [], False)));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
end;

const
  SRC_DEAD: array[0..10] of string = (
    'unit u;',                                       // 1
    'interface',                                     // 2
    'implementation',                                // 3
    'procedure P;',                                  // 4
    'var',                                           // 5
    '  X: Integer;',                                 // 6
    'begin',                                         // 7
    '  X := 5;                     // H2077',        // 8
    '  X := 2;',                                     // 9
    '  Writeln(X);',                                 // 10
    'end; end.');                                    // 11

procedure TTestRdxDccFixes.H2077_Literal_RemovesLine;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Src := Join(SRC_DEAD);
  F := FixesOn(Src, Msg('H2077', 8, ['X']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Out_ := Flat(Apply(Src, F[0].Edits));
  Assert.IsTrue(Pos('begin'#10'  X := 2;', Out_) > 0, Out_);
  Assert.AreEqual<Integer>(0, Pos('X := 5', Out_), Out_);
  // Auch ein String-Literal, ein negatives Literal und nil.
  F := FixesOn(StringReplace(Src, 'X := 5;', 'X := ''abc'';', []),
    Msg('H2077', 8, ['X']));
  Assert.IsTrue(F[0].Enabled, 'String: ' + F[0].Hint);
  F := FixesOn(StringReplace(Src, 'X := 5;', 'X := -5;', []),
    Msg('H2077', 8, ['X']));
  Assert.IsTrue(F[0].Enabled, 'negativ: ' + F[0].Hint);
  F := FixesOn(StringReplace(Src, 'X := 5;', 'X := nil;', []),
    Msg('H2077', 8, ['X']));
  Assert.IsTrue(F[0].Enabled, 'nil: ' + F[0].Hint);
end;

procedure TTestRdxDccFixes.H2077_Call_Disabled;
var
  F : TArray<TRdxDccFix>;
begin
  // Wie die Fixture: 'X := ParamCount' - ein Aufruf kann wirken.
  F := FixesOn(StringReplace(Join(SRC_DEAD), 'X := 5;', 'X := ParamCount;', []),
    Msg('H2077', 8, ['X']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'Aufruf rechts');
  F := FixesOn(StringReplace(Join(SRC_DEAD), 'X := 5;', 'X := Y;', []),
    Msg('H2077', 8, ['X']));
  Assert.IsFalse(F[0].Enabled, 'Bezeichner rechts (Property, Funktion?)');
  F := FixesOn(StringReplace(Join(SRC_DEAD), 'X := 5;', 'X := 5 + Y;', []),
    Msg('H2077', 8, ['X']));
  Assert.IsFalse(F[0].Enabled, 'Ausdruck rechts');
end;

procedure TTestRdxDccFixes.H2077_BranchOfThen_Disabled;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := StringReplace(Join(SRC_DEAD), '  X := 5;',
    '  if ParamCount > 0 then'#13#10'  X := 5;', []);
  F := FixesOn(Src, Msg('H2077', 9, ['X']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'Zweig von then');
end;

procedure TTestRdxDccFixes.H2077_Directive_Disabled;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := StringReplace(Join(SRC_DEAD), '  Writeln(X);',
    '  {$IFDEF DEBUG} Writeln(X); {$ENDIF}', []);
  F := FixesOn(Src, Msg('H2077', 8, ['X']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'Direktive in der Routine');
end;

procedure TTestRdxDccFixes.W1036_InitAtStart;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Src := Join(SRC_SUB);
  F := FixesOn(Src, Msg('W1036', 14, ['I']));
  Assert.AreEqual<Integer>(1, Length(F), 'kein $WARN fuer W1036');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsTrue(F[0].ChangesBehavior);
  Out_ := Flat(Apply(Src, F[0].Edits));
  Assert.IsTrue(Pos('begin'#10'  I := 0;'#10'  if ParamCount > 0 then', Out_)
    > 0, Out_);
end;

procedure TTestRdxDccFixes.W1036_InlineVar_Disabled;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := StringReplace(Join(SRC_SUB), '  if ParamCount > 0 then',
    '  var J: Integer; if ParamCount > 0 then', []);
  F := FixesOn(Src, Msg('W1036', 14, ['I']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'Inline-Variable im Rumpf');
  // Nicht im var-Abschnitt der Routine: gesperrt.
  F := FixesOn(Join(SRC_SUB), Msg('W1036', 14, ['K']));
  Assert.IsFalse(F[0].Enabled, 'unbekannte Variable');
end;

const
  SRC_CAST: array[0..11] of string = (
    'unit u;',                                       // 1
    'interface',                                     // 2
    'implementation',                                // 3
    'procedure P;',                                  // 4
    'var',                                           // 5
    '  A: AnsiString;',                              // 6
    '  S: string;',                                  // 7
    'begin',                                         // 8
    '  S := A;                     // W1057',        // 9
    '  A := S;',                                     // 10
    '  Writeln(S, A);',                              // 11
    'end; end.');                                    // 12

procedure TTestRdxDccFixes.W1057_CastToString;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := Join(SRC_CAST);
  F := FixesOn(Src, Msg('W1057', 9, ['AnsiString', 'string']));
  Assert.AreEqual<Integer>(2, Length(F), 'Cast und Unterdruecken');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsFalse(F[0].ChangesBehavior);
  Assert.IsTrue(Pos('  S := string(A);                     // W1057',
    Apply(Src, F[0].Edits)) > 0, F[0].Hint);
end;

procedure TTestRdxDccFixes.W1058_CastToAnsiString;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  Src := Join(SRC_CAST);
  F := TableFixes(FixesOn(Src, Msg('W1058', 10, ['string', 'AnsiString'])));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsTrue(Pos('  A := AnsiString(S);', Apply(Src, F[0].Edits)) > 0,
    F[0].Hint);
end;

procedure TTestRdxDccFixes.W1057_Expression_OnlySuppress;
var
  Src : string;
begin
  Src := StringReplace(Join(SRC_CAST), '  S := A;', '  S := A + A;', []);
  Assert.AreEqual<Integer>(0, Length(TableFixes(FixesOn(Src,
    Msg('W1057', 9, ['AnsiString', 'string'])))), 'Ausdruck');
  Src := StringReplace(Join(SRC_CAST), '  S := A;', '  S := Conv(A);', []);
  Assert.AreEqual<Integer>(0, Length(TableFixes(FixesOn(Src,
    Msg('W1057', 9, ['AnsiString', 'string'])))), 'Aufruf mit Argument');
  Src := StringReplace(Join(SRC_CAST), '  S := A;', '  S := A; S := S;', []);
  Assert.AreEqual<Integer>(0, Length(TableFixes(FixesOn(Src,
    Msg('W1057', 9, ['AnsiString', 'string'])))), 'zwei Anweisungen');
end;

procedure TTestRdxDccFixes.W1057_NamedTarget_OnlySuppress;
begin
  // Ein benannter Typ (evtl. aus einer Unit ausserhalb von uses): kein Cast.
  Assert.AreEqual<Integer>(0, Length(TableFixes(FixesOn(Join(SRC_CAST),
    Msg('W1057', 9, ['AnsiString', 'TMyString'])))));
  // Fremde Sprache (E5): nur das Unterdruecken.
  Assert.AreEqual<Integer>(0, Length(TableFixes(FixesOn(Join(SRC_CAST),
    Msg('W1057', 9, ['AnsiString', 'string'], False)))));
end;

{ ---- Echte Meldungen (D13, deutsche IDE, 2026-12-17) ---- }

type
  // Eine echte Meldung aus dem Meldungsfenster auf einem Ausschnitt der
  // Fixture aller Namensformen. Outcome je Hilfe 'E' (frei) oder 'D'
  // (gesperrt), dahinter 'M' fuer nur Kontextmenue; Hilfen mit ','
  // getrennt, '' = keine Hilfe. After: ein Stueck des Texts (LF) nach der
  // ersten freien Tabellen-Hilfe, '' = nicht geprueft. Args: wie der
  // Zerleger sie liest, mit '|' - FPC hat keinen Zerleger, der
  // Delphi-Test vergleicht sie mit dem Text. Umlaute im Text als 'oe'
  // ('moeglicherweise'): FPC 3.2 nimmt Nicht-ASCII in typisierten
  // Record-Konstanten nicht; der Zerleger braucht sie nicht (Real_Umlauts
  // prueft den Wortlaut mit Umlauten).
  TRealCase = record
    Line    : Integer;
    Number  : string;
    Outcome : string;
    Args    : string;
    Text    : string;
    After   : string;
  end;

const
  // Ausschnitt der Fixture (uRealH2443.pas), Zeilen wie gemeldet.
  SRC_REAL_H2443: array[0..30] of string = (
    'unit uRealH2443;',
    'interface',
    'procedure RunH2443;',
    'implementation',
    'uses',                                                     // 5
    '  System.SysUtils,',
    '  uDccLib;',
    'var',
    '  Sink: Integer;',
    'procedure Calls;',                                         // 10
    'var',
    '  O: TLibObj;',
    '  R: TLibRec;',
    '  E: Integer;',
    'begin',                                                    // 15
    '  O.Value := 1;',
    '  Sink := O[2];',
    '  for E in O do',
    '    Inc(Sink);',
    '  R := 7;',                                                // 20
    '  if R = R then',
    '    Inc(Sink);',
    '  Sink := Sink + O.Triple;',
    '  Sink := Sink + &Begin(10);',
    '  {$I uRealH2443.inc}',                                    // 25
    'end;',
    'procedure RunH2443;',
    'begin',
    '  Calls;',
    'end;',                                                     // 30
    'end.');

  // Ausschnitt der Fixture (uRealRtl.pas), Zeilen wie gemeldet.
  SRC_REAL_RTL: array[0..22] of string = (
    'unit uRealRtl;',
    'interface',
    'uses',
    '  FireDAC.Comp.Client;',
    'procedure FillParams(Q: TFDQuery);',                       // 5
    'implementation',
    'uses',
    '  System.SysUtils,',
    '  Vcl.Dialogs;',
    'var',                                                      // 10
    '  Sink: Integer;',
    '  SinkS: string;',
    'procedure FillParams(Q: TFDQuery);',
    'begin',
    '  Q.ParamByName(''ID'').AsInteger := 1;',                  // 15
    '  SinkS := Q.ParamByName(''NAME'').AsString;',
    '  Q.Params[0].AsInteger := 2;',
    '  if Q.IsEmpty then',
    '    Inc(Sink);',
    '  Sink := Sink + Q.FieldCount;',                           // 20
    '  MessageDlg(''x'', mtInformation, [mbOK], 0);',
    'end;',
    'end.');

  // Ausschnitt der Fixture (uRealHints.pas), Zeilen wie gemeldet.
  SRC_REAL_HINTS: array[0..180] of string = (
    'unit uRealHints;',
    'interface',
    'type',
    '  THintObj = class',
    '  private',                                                // 5
    '    procedure PrivUnused;',
    '    procedure PrivOver(A: Integer); overload;',
    '    procedure PrivOver(const A: string); overload;',
    '  public',
    '    procedure Used;',                                      // 10
    '    procedure MethodH2164;',
    '    function MethodW1035(A: Integer): Integer;',
    '  end;',
    '  THintGen<T> = class',
    '    procedure GenH2164;',                                  // 15
    '    function GenFunc(A: Integer): Integer;',
    '  end;',
    'implementation',
    'uses',
    '  System.SysUtils;',                                       // 20
    'var',
    '  Sink: Integer;',
    'procedure H2164Plain;',
    'var',
    '  Unused1: Integer;',                                      // 25
    'begin',
    'end;',
    'procedure H2164Multi;',
    'var',
    '  UsedA, UnusedB: Integer;',                               // 30
    'begin',
    '  UsedA := 1;',
    '  Sink := UsedA;',
    'end;',
    'procedure H2164Escaped;',                                  // 35
    'var',
    '  &Type: Integer;',
    'begin',
    'end;',
    'procedure H2164Inline;',                                   // 40
    'begin',
    '  var UnusedInl: Integer;',
    'end;',
    'procedure H2164Anon;',
    'var',                                                      // 45
    '  P: TProc;',
    'begin',
    '  P := procedure',
    '    var',
    '      UnusedAnon: Integer;',                               // 50
    '    begin',
    '    end;',
    '  P();',
    'end;',
    'procedure THintObj.MethodH2164;',                          // 55
    'var',
    '  UnusedM: Integer;',
    'begin',
    'end;',
    'procedure THintGen<T>.GenH2164;',                          // 60
    'var',
    '  UnusedG: Integer;',
    'begin',
    'end;',
    'procedure H2077Plain;',                                    // 65
    'var',
    '  V: Integer;',
    'begin',
    '  V := 1;',
    '  V := 2;',                                                // 70
    '  Sink := V;',
    'end;',
    'procedure H2077Inline;',
    'begin',
    '  var Z := 1;',                                            // 75
    '  Z := 2;',
    '  Sink := Z;',
    'end;',
    'function H2077Result: Integer;',
    'begin',                                                    // 80
    '  Result := 1;',
    '  Result := 2;',
    'end;',
    'procedure H2077Escaped;',
    'var',                                                      // 85
    '  &Type: Integer;',
    'begin',
    '  &Type := 1;',
    '  &Type := 2;',
    '  Sink := &Type;',                                         // 90
    'end;',
    'procedure H2077Call;',
    'var',
    '  C: Integer;',
    'begin',                                                    // 95
    '  C := H2077Result;',
    '  C := 3;',
    '  Sink := C;',
    'end;',
    'procedure OpOuter;',                                       // 100
    '',
    '  function OpInner: Integer;',
    '  begin',
    '    Result := 1;',
    '    Result := 2;',                                         // 105
    '  end;',
    '',
    'begin',
    '  Sink := OpInner;',
    'end;',                                                     // 110
    'function W1036Plain: Integer;',
    'var',
    '  I: Integer;',
    'begin',
    '  Result := I;',                                           // 115
    'end;',
    'procedure W1036Inline;',
    'begin',
    '  var M: Integer;',
    '  Sink := M;',                                             // 120
    'end;',
    'procedure W1036Escaped;',
    'var',
    '  &Type: Integer;',
    'begin',                                                    // 125
    '  Sink := &Type;',
    'end;',
    'function W1035Plain(A: Integer): Integer;',
    'begin',
    '  if A > 0 then',                                          // 130
    '    Result := 1;',
    'end;',
    'function THintObj.MethodW1035(A: Integer): Integer;',
    'begin',
    '  if A > 0 then',                                          // 135
    '    Result := 1;',
    'end;',
    'function THintGen<T>.GenFunc(A: Integer): Integer;',
    'begin',
    '  if A > 0 then',                                          // 140
    '    Result := 1;',
    'end;',
    'procedure W1035Outer;',
    '',
    '  function W1035Inner(A: Integer): Integer;',              // 145
    '  begin',
    '    if A > 0 then',
    '      Result := 1;',
    '  end;',
    '',                                                         // 150
    'begin',
    '  Sink := W1035Inner(1);',
    'end;',
    'function W1035Anon: Integer;',
    'var',                                                      // 155
    '  F: TFunc<Integer, Integer>;',
    'begin',
    '  F := function(A: Integer): Integer',
    '    begin',
    '      if A > 0 then',                                      // 160
    '        Result := 1;',
    '    end;',
    '  Result := F(1);',
    'end;',
    'procedure THintObj.PrivUnused;',                           // 165
    'begin',
    '  Sink := 1;',
    'end;',
    'procedure THintObj.PrivOver(A: Integer);',
    'begin',                                                    // 170
    '  Sink := A;',
    'end;',
    'procedure THintObj.PrivOver(const A: string);',
    'begin',
    '  Sink := Length(A);',                                     // 175
    'end;',
    'procedure THintObj.Used;',
    'begin',
    '  PrivOver(1);',
    'end;',                                                     // 180
    'end.');

  // Ausschnitt der Fixture (uRealWarn.pas), Zeilen wie gemeldet.
  SRC_REAL_WARN: array[0..107] of string = (
    'unit uRealWarn;',
    'interface',
    'uses',
    '  System.Classes;',
    'type',                                                     // 5
    '  TWarnBase = class',
    '  public',
    '    procedure Paint; virtual;',
    '    function Calc: Integer; virtual; abstract;',
    '  end;',                                                   // 10
    '  TWarnDerived = class(TWarnBase)',
    '  public',
    '    procedure Paint;',
    '  end;',
    '  TWarnFromRtl = class(TStringList)',                      // 15
    '  public',
    '    procedure Clear;',
    '  end;',
    '  TWarnGenBase<T> = class',
    '  public',                                                 // 20
    '    procedure Paint; virtual;',
    '  end;',
    '  TWarnGenDerived = class(TWarnGenBase<Integer>)',
    '  public',
    '    procedure Paint;',                                     // 25
    '  end;',
    '  TWarnThread = class(TThread)',
    '  protected',
    '    procedure Execute; override;',
    '  end;',                                                   // 30
    'procedure OldRoutine; deprecated ''use NewRoutine'';',
    'procedure NewRoutine;',
    'implementation',
    'uses',
    '  System.SysUtils;',                                       // 35
    'var',
    '  Sink: Integer;',
    'procedure TWarnBase.Paint;',
    'begin',
    'end;',                                                     // 40
    'procedure TWarnDerived.Paint;',
    'begin',
    'end;',
    'procedure TWarnFromRtl.Clear;',
    'begin',                                                    // 45
    'end;',
    'procedure TWarnGenBase<T>.Paint;',
    'begin',
    'end;',
    'procedure TWarnGenDerived.Paint;',                         // 50
    'begin',
    'end;',
    'procedure TWarnThread.Execute;',
    'begin',
    'end;',                                                     // 55
    'procedure OldRoutine;',
    'begin',
    'end;',
    'procedure NewRoutine;',
    'begin',                                                    // 60
    'end;',
    'procedure UseDeprecated;',
    'var',
    '  T: TWarnThread;',
    'begin',                                                    // 65
    '  OldRoutine;',
    '  T := TWarnThread.Create(True);',
    '  T.Resume;',
    '  T.WaitFor;',
    '  T.Free;',                                                // 70
    '  Sink := FileAge(''x.txt'');',
    'end;',
    'procedure UseCharSets;',
    'var',
    '  C: Char;',                                               // 75
    '  S: string;',
    '  I: Integer;',
    'begin',
    '  S := ''abc'';',
    '  C := S[1];',                                             // 80
    '  I := 1;',
    '  if S[I] in [''0''..''9'', ''_''] then',
    '    Inc(Sink);',
    '  if (C in [''a'']) and (S[I] in [''b'']) then',
    '    Inc(Sink);',                                           // 85
    'end;',
    'procedure UseStrings;',
    'var',
    '  A: AnsiString;',
    '  S: string;',                                             // 90
    '  U8: UTF8String;',
    '  W: WideString;',
    'begin',
    '  A := ''x'';',
    '  S := A;',                                                // 95
    '  A := S;',
    '  U8 := S;',
    '  A := W;',
    '  S := S + A;',
    'end;',                                                     // 100
    'procedure UseAbstract;',
    'var',
    '  B: TWarnBase;',
    'begin',
    '  B := TWarnBase.Create;',                                 // 105
    '  B.Free;',
    'end;',
    'end.');

  REAL_H2443: array[0..9] of TRealCase = (
    (Line: 15; Number: 'H2443'; Outcome: 'E';
     Args: 'TLibObj.SetValue|uDccDep';
     Text: '[dcc32 Hinweis] uRealH2443.pas(15): H2443 Inline-Funktio'
       + 'n ''TLibObj.SetValue'' wurde nicht expandiert, weil Unit '''
       + 'uDccDep'' in der USES-Liste nicht angegeben ist';
     After: 'uDccDep, System.SysUtils'),
    (Line: 16; Number: 'H2443'; Outcome: 'E';
     Args: 'TLibObj.SetValue|uDccDep';
     Text: '[dcc32 Hinweis] uRealH2443.pas(16): H2443 Inline-Funktio'
       + 'n ''TLibObj.SetValue'' wurde nicht expandiert, weil Unit '''
       + 'uDccDep'' in der USES-Liste nicht angegeben ist';
     After: 'uDccDep, System.SysUtils'),
    (Line: 17; Number: 'H2443'; Outcome: 'E';
     Args: 'TLibObj.GetItem|uDccDep';
     Text: '[dcc32 Hinweis] uRealH2443.pas(17): H2443 Inline-Funktio'
       + 'n ''TLibObj.GetItem'' wurde nicht expandiert, weil Unit ''u'
       + 'DccDep'' in der USES-Liste nicht angegeben ist';
     After: 'uDccDep, System.SysUtils'),
    (Line: 18; Number: 'H2443'; Outcome: 'E';
     Args: 'TLibObj.GetEnumerator|uDccDep';
     Text: '[dcc32 Hinweis] uRealH2443.pas(18): H2443 Inline-Funktio'
       + 'n ''TLibObj.GetEnumerator'' wurde nicht expandiert, weil U'
       + 'nit ''uDccDep'' in der USES-Liste nicht angegeben ist';
     After: 'uDccDep, System.SysUtils'),
    (Line: 18; Number: 'H2443'; Outcome: 'E';
     Args: 'TLibEnum.MoveNext|uDccDep';
     Text: '[dcc32 Hinweis] uRealH2443.pas(18): H2443 Inline-Funktio'
       + 'n ''TLibEnum.MoveNext'' wurde nicht expandiert, weil Unit '
       + '''uDccDep'' in der USES-Liste nicht angegeben ist';
     After: 'uDccDep, System.SysUtils'),
    (Line: 18; Number: 'H2443'; Outcome: 'E';
     Args: 'TLibEnum.GetCurrent|uDccDep';
     Text: '[dcc32 Hinweis] uRealH2443.pas(18): H2443 Inline-Funktio'
       + 'n ''TLibEnum.GetCurrent'' wurde nicht expandiert, weil Uni'
       + 't ''uDccDep'' in der USES-Liste nicht angegeben ist';
     After: 'uDccDep, System.SysUtils'),
    (Line: 20; Number: 'H2443'; Outcome: 'E';
     Args: 'TLibRec.&op_Implicit|uDccDep';
     Text: '[dcc32 Hinweis] uRealH2443.pas(20): H2443 Inline-Funktio'
       + 'n ''TLibRec.&op_Implicit'' wurde nicht expandiert, weil Un'
       + 'it ''uDccDep'' in der USES-Liste nicht angegeben ist';
     After: 'uDccDep, System.SysUtils'),
    (Line: 21; Number: 'H2443'; Outcome: 'E';
     Args: 'TLibRec.&op_Equality|uDccDep';
     Text: '[dcc32 Hinweis] uRealH2443.pas(21): H2443 Inline-Funktio'
       + 'n ''TLibRec.&op_Equality'' wurde nicht expandiert, weil Un'
       + 'it ''uDccDep'' in der USES-Liste nicht angegeben ist';
     After: 'uDccDep, System.SysUtils'),
    (Line: 23; Number: 'H2443'; Outcome: 'E';
     Args: 'TLibObjHelper.Triple|uDccDep';
     Text: '[dcc32 Hinweis] uRealH2443.pas(23): H2443 Inline-Funktio'
       + 'n ''TLibObjHelper.Triple'' wurde nicht expandiert, weil Un'
       + 'it ''uDccDep'' in der USES-Liste nicht angegeben ist';
     After: 'uDccDep, System.SysUtils'),
    (Line: 24; Number: 'H2443'; Outcome: 'E';
     Args: 'Begin|uDccDep';
     Text: '[dcc32 Hinweis] uRealH2443.pas(24): H2443 Inline-Funktio'
       + 'n ''Begin'' wurde nicht expandiert, weil Unit ''uDccDep'' in'
       + ' der USES-Liste nicht angegeben ist';
     After: 'uDccDep, System.SysUtils'));

  REAL_RTL: array[0..5] of TRealCase = (
    (Line: 15; Number: 'H2443'; Outcome: 'E';
     Args: 'TFDParam.SetAsInteger|FireDAC.Stan.Param';
     Text: '[dcc32 Hinweis] uRealRtl.pas(15): H2443 Inline-Funktion '
       + '''TFDParam.SetAsInteger'' wurde nicht expandiert, weil Uni'
       + 't ''FireDAC.Stan.Param'' in der USES-Liste nicht angegeben'
       + ' ist';
     After: 'FireDAC.Stan.Param, System.SysUtils'),
    (Line: 16; Number: 'H2443'; Outcome: 'E';
     Args: 'TFDParam.GetAsString|FireDAC.Stan.Param';
     Text: '[dcc32 Hinweis] uRealRtl.pas(16): H2443 Inline-Funktion '
       + '''TFDParam.GetAsString'' wurde nicht expandiert, weil Unit'
       + ' ''FireDAC.Stan.Param'' in der USES-Liste nicht angegeben '
       + 'ist';
     After: 'FireDAC.Stan.Param, System.SysUtils'),
    (Line: 17; Number: 'H2443'; Outcome: 'E';
     Args: 'TFDParams.GetItem|System.Classes';
     Text: '[dcc32 Hinweis] uRealRtl.pas(17): H2443 Inline-Funktion '
       + '''TFDParams.GetItem'' wurde nicht expandiert, weil Unit ''S'
       + 'ystem.Classes'' in der USES-Liste nicht angegeben ist';
     After: 'System.Classes, System.SysUtils'),
    (Line: 18; Number: 'H2443'; Outcome: 'E';
     Args: 'TDataSet.IsEmpty|Data.DB';
     Text: '[dcc32 Hinweis] uRealRtl.pas(18): H2443 Inline-Funktion '
       + '''TDataSet.IsEmpty'' wurde nicht expandiert, weil Unit ''Da'
       + 'ta.DB'' in der USES-Liste nicht angegeben ist';
     After: 'Data.DB, System.SysUtils'),
    (Line: 20; Number: 'H2443'; Outcome: 'E';
     Args: 'TDataSet.GetFieldCount|Data.DB';
     Text: '[dcc32 Hinweis] uRealRtl.pas(20): H2443 Inline-Funktion '
       + '''TDataSet.GetFieldCount'' wurde nicht expandiert, weil Un'
       + 'it ''Data.DB'' in der USES-Liste nicht angegeben ist';
     After: 'Data.DB, System.SysUtils'),
    (Line: 21; Number: 'H2443'; Outcome: 'E';
     Args: 'MessageDlg|System.UITypes';
     Text: '[dcc32 Hinweis] uRealRtl.pas(21): H2443 Inline-Funktion '
       + '''MessageDlg'' wurde nicht expandiert, weil Unit ''System.U'
       + 'ITypes'' in der USES-Liste nicht angegeben ist';
     After: 'System.UITypes, System.SysUtils'));

  REAL_HINTS: array[0..22] of TRealCase = (
    (Line: 25; Number: 'H2164'; Outcome: 'E';
     Args: 'Unused1|H2164Plain';
     Text: '[dcc32 Hinweis] uRealHints.pas(25): H2164 Variable ''Unus'
       + 'ed1'' wurde deklariert, aber in ''H2164Plain'' nicht verwen'
       + 'det';
     After: 'procedure H2164Plain;'#10'begin'),
    (Line: 30; Number: 'H2164'; Outcome: 'E';
     Args: 'UnusedB|H2164Multi';
     Text: '[dcc32 Hinweis] uRealHints.pas(30): H2164 Variable ''Unus'
       + 'edB'' wurde deklariert, aber in ''H2164Multi'' nicht verwen'
       + 'det';
     After: '  UsedA: Integer;'),
    (Line: 37; Number: 'H2164'; Outcome: 'D';
     Args: 'Type|H2164Escaped';
     Text: '[dcc32 Hinweis] uRealHints.pas(37): H2164 Variable ''Type'
       + ''' wurde deklariert, aber in ''H2164Escaped'' nicht verwend'
       + 'et';
     After: ''),
    (Line: 43; Number: 'H2164'; Outcome: 'D';
     Args: 'UnusedInl|H2164Inline';
     Text: '[dcc32 Hinweis] uRealHints.pas(43): H2164 Variable ''Unus'
       + 'edInl'' wurde deklariert, aber in ''H2164Inline'' nicht ver'
       + 'wendet';
     After: ''),
    (Line: 50; Number: 'H2164'; Outcome: 'D';
     Args: 'UnusedAnon|H2164Anon.[0]';
     Text: '[dcc32 Hinweis] uRealHints.pas(50): H2164 Variable ''Unus'
       + 'edAnon'' wurde deklariert, aber in ''H2164Anon.[0]'' nicht '
       + 'verwendet';
     After: ''),
    (Line: 57; Number: 'H2164'; Outcome: 'E';
     Args: 'UnusedM|THintObj.MethodH2164';
     Text: '[dcc32 Hinweis] uRealHints.pas(57): H2164 Variable ''Unus'
       + 'edM'' wurde deklariert, aber in ''THintObj.MethodH2164'' ni'
       + 'cht verwendet';
     After: 'procedure THintObj.MethodH2164;'#10'begin'),
    (Line: 62; Number: 'H2164'; Outcome: 'E';
     Args: 'UnusedG|uRealHints.THintGen<T>.GenH2164';
     Text: '[dcc32 Hinweis] uRealHints.pas(62): H2164 Variable ''Unus'
       + 'edG'' wurde deklariert, aber in ''uRealHints.THintGen<T>.G'
       + 'enH2164'' nicht verwendet';
     After: 'procedure THintGen<T>.GenH2164;'#10'begin'),
    (Line: 69; Number: 'H2077'; Outcome: 'E';
     Args: 'V';
     Text: '[dcc32 Hinweis] uRealHints.pas(69): H2077 Auf ''V'' zugewi'
       + 'esener Wert wird niemals benutzt';
     After: 'begin'#10'  V := 2;'),
    (Line: 75; Number: 'H2077'; Outcome: '';
     Args: 'Z';
     Text: '[dcc32 Hinweis] uRealHints.pas(75): H2077 Auf ''Z'' zugewi'
       + 'esener Wert wird niemals benutzt';
     After: ''),
    (Line: 81; Number: 'H2077'; Outcome: 'E';
     Args: 'H2077Result';
     Text: '[dcc32 Hinweis] uRealHints.pas(81): H2077 Auf ''H2077Resu'
       + 'lt'' zugewiesener Wert wird niemals benutzt';
     After: 'begin'#10'  Result := 2;'),
    (Line: 88; Number: 'H2077'; Outcome: 'E';
     Args: 'Type';
     Text: '[dcc32 Hinweis] uRealHints.pas(88): H2077 Auf ''Type'' zug'
       + 'ewiesener Wert wird niemals benutzt';
     After: 'begin'#10'  &Type := 2;'),
    (Line: 96; Number: 'H2077'; Outcome: 'D';
     Args: 'C';
     Text: '[dcc32 Hinweis] uRealHints.pas(96): H2077 Auf ''C'' zugewi'
       + 'esener Wert wird niemals benutzt';
     After: ''),
    (Line: 104; Number: 'H2077'; Outcome: 'E';
     Args: 'OpInner';
     Text: '[dcc32 Hinweis] uRealHints.pas(104): H2077 Auf ''OpInner'''
       + ' zugewiesener Wert wird niemals benutzt';
     After: '  begin'#10'    Result := 2;'),
    (Line: 115; Number: 'W1036'; Outcome: 'E';
     Args: 'I';
     Text: '[dcc32 Warnung] uRealHints.pas(115): W1036 Variable ''I'' '
       + 'ist moeglicherweise nicht initialisiert worden';
     After: 'begin'#10'  I := 0;'#10'  Result := I;'),
    (Line: 120; Number: 'W1036'; Outcome: 'D';
     Args: 'M';
     Text: '[dcc32 Warnung] uRealHints.pas(120): W1036 Variable ''M'' '
       + 'ist moeglicherweise nicht initialisiert worden';
     After: ''),
    (Line: 126; Number: 'W1036'; Outcome: 'D';
     Args: 'Type';
     Text: '[dcc32 Warnung] uRealHints.pas(126): W1036 Variable ''Typ'
       + 'e'' ist moeglicherweise nicht initialisiert worden';
     After: ''),
    (Line: 132; Number: 'W1035'; Outcome: 'E,EM';
     Args: 'W1035Plain';
     Text: '[dcc32 Warnung] uRealHints.pas(132): W1035 Rueckgabewert'
       + ' der Funktion ''W1035Plain'' koennte undefiniert sein';
     After: 'begin'#10'  Result := 0;'#10'  if A > 0'),
    (Line: 137; Number: 'W1035'; Outcome: 'E,EM';
     Args: 'THintObj.MethodW1035';
     Text: '[dcc32 Warnung] uRealHints.pas(137): W1035 Rueckgabewert'
       + ' der Funktion ''THintObj.MethodW1035'' koennte undefiniert'
       + ' sein';
     After: 'begin'#10'  Result := 0;'#10'  if A > 0'),
    (Line: 142; Number: 'W1035'; Outcome: 'E,EM';
     Args: 'uRealHints.THintGen<T>.GenFunc';
     Text: '[dcc32 Warnung] uRealHints.pas(142): W1035 Rueckgabewert'
       + ' der Funktion ''uRealHints.THintGen<T>.GenFunc'' koennte u'
       + 'ndefiniert sein';
     After: 'begin'#10'  Result := 0;'#10'  if A > 0'),
    (Line: 149; Number: 'W1035'; Outcome: 'E,DM';
     Args: 'W1035Inner';
     Text: '[dcc32 Warnung] uRealHints.pas(149): W1035 Rueckgabewert'
       + ' der Funktion ''W1035Inner'' koennte undefiniert sein';
     After: '  begin'#10'    Result := 0;'#10'    if A > 0'),
    (Line: 162; Number: 'W1035'; Outcome: 'DM';
     Args: 'W1035Anon.[0]';
     Text: '[dcc32 Warnung] uRealHints.pas(162): W1035 Rueckgabewert'
       + ' der Funktion ''W1035Anon.[0]'' koennte undefiniert sein';
     After: ''),
    (Line: 6; Number: 'H2219'; Outcome: 'E';
     Args: 'PrivUnused';
     Text: '[dcc32 Hinweis] uRealHints.pas(6): H2219 Das private-Sym'
       + 'bol ''PrivUnused'' wurde deklariert, aber nie verwendet';
     After: '  private'#10'    procedure PrivOver(A: Integer); overload;'),
    (Line: 8; Number: 'H2219'; Outcome: 'D';
     Args: 'PrivOver';
     Text: '[dcc32 Hinweis] uRealHints.pas(8): H2219 Das private-Sym'
       + 'bol ''PrivOver'' wurde deklariert, aber nie verwendet';
     After: ''));

  REAL_WARN: array[0..13] of TRealCase = (
    (Line: 13; Number: 'W1010'; Outcome: 'E,E';
     Args: 'Paint|TWarnBase';
     Text: '[dcc32 Warnung] uRealWarn.pas(13): W1010 Methode ''Paint'''
       + ' verbirgt virtuelle Methode vom Basistyp ''TWarnBase''';
     After: '    procedure Paint; reintroduce;'),
    (Line: 17; Number: 'W1010'; Outcome: 'E';
     Args: 'Clear|TStringList';
     Text: '[dcc32 Warnung] uRealWarn.pas(17): W1010 Methode ''Clear'''
       + ' verbirgt virtuelle Methode vom Basistyp ''TStringList''';
     After: '    procedure Clear; reintroduce;'),
    (Line: 25; Number: 'W1010'; Outcome: 'E';
     Args: 'Paint|TWarnGenBase<Integer>';
     Text: '[dcc32 Warnung] uRealWarn.pas(25): W1010 Methode ''Paint'''
       + ' verbirgt virtuelle Methode vom Basistyp ''TWarnGenBase<I'
       + 'nteger>''';
     After: '    procedure Paint; reintroduce;'),
    (Line: 66; Number: 'W1000'; Outcome: 'E,EM';
     Args: 'OldRoutine|use NewRoutine';
     Text: '[dcc32 Warnung] uRealWarn.pas(66): W1000 Symbol ''OldRout'
       + 'ine'' ist veraltet: ''use NewRoutine''';
     After: '  NewRoutine;'),
    (Line: 68; Number: 'W1000'; Outcome: 'E,EM';
     Args: 'Resume';
     Text: '[dcc32 Warnung] uRealWarn.pas(68): W1000 Symbol ''Resume'''
       + ' ist veraltet';
     After: '  T.Start;'),
    (Line: 71; Number: 'W1000'; Outcome: 'EM';
     Args: 'FileAge';
     Text: '[dcc32 Warnung] uRealWarn.pas(71): W1000 Symbol ''FileAge'
       + ''' ist veraltet';
     After: ''),
    (Line: 82; Number: 'W1050'; Outcome: 'E,EM';
     Args: 'CharInSet|SysUtils';
     Text: '[dcc32 Warnung] uRealWarn.pas(82): W1050 WideChar reduce'
       + 'd to byte char in set expressions.  Consider using ''Char'
       + 'InSet'' function in ''SysUtils'' unit.';
     After: 'if CharInSet(S[I], [''0''..''9'', ''_'']) then'),
    (Line: 84; Number: 'W1050'; Outcome: 'EM';
     Args: 'CharInSet|SysUtils';
     Text: '[dcc32 Warnung] uRealWarn.pas(84): W1050 WideChar reduce'
       + 'd to byte char in set expressions.  Consider using ''Char'
       + 'InSet'' function in ''SysUtils'' unit.';
     After: ''),
    (Line: 95; Number: 'W1057'; Outcome: 'E,EM';
     Args: 'AnsiString|string';
     Text: '[dcc32 Warnung] uRealWarn.pas(95): W1057 Implizite Strin'
       + 'g-Umwandlung von ''AnsiString'' zu ''string''';
     After: '  S := string(A);'),
    (Line: 96; Number: 'W1058'; Outcome: 'E,EM';
     Args: 'string|AnsiString';
     Text: '[dcc32 Warnung] uRealWarn.pas(96): W1058 Implizite Strin'
       + 'g-Umwandlung mit potenziellem Datenverlust von ''string'' '
       + 'zu ''AnsiString''';
     After: '  A := AnsiString(S);'),
    (Line: 97; Number: 'W1057'; Outcome: 'E,EM';
     Args: 'string|UTF8String';
     Text: '[dcc32 Warnung] uRealWarn.pas(97): W1057 Implizite Strin'
       + 'g-Umwandlung von ''string'' zu ''UTF8String''';
     After: '  U8 := UTF8String(S);'),
    (Line: 98; Number: 'W1058'; Outcome: 'E,EM';
     Args: 'WideString|AnsiString';
     Text: '[dcc32 Warnung] uRealWarn.pas(98): W1058 Implizite Strin'
       + 'g-Umwandlung mit potenziellem Datenverlust von ''WideStri'
       + 'ng'' zu ''AnsiString''';
     After: '  A := AnsiString(W);'),
    (Line: 99; Number: 'W1057'; Outcome: 'EM';
     Args: 'AnsiString|string';
     Text: '[dcc32 Warnung] uRealWarn.pas(99): W1057 Implizite Strin'
       + 'g-Umwandlung von ''AnsiString'' zu ''string''';
     After: ''),
    (Line: 105; Number: 'W1020'; Outcome: 'EM';
     Args: 'TWarnBase|TWarnBase.Calc';
     Text: '[dcc32 Warnung] uRealWarn.pas(105): W1020 Instanz von ''T'
       + 'WarnBase'' mit der abstrakten Methode ''TWarnBase.Calc'' wi'
       + 'rd angelegt';
     After: ''));

function OutcomeOf(const AFixes: TArray<TRdxDccFix>): string;
var
  i : Integer;
begin
  Result := '';
  for i := 0 to High(AFixes) do
  begin
    if i > 0 then
      Result := Result + ',';
    if AFixes[i].Enabled then
      Result := Result + 'E'
    else
      Result := Result + 'D';
    if AFixes[i].MenuOnly then
      Result := Result + 'M';
  end;
end;

function SplitArgs(const S: string): TArray<string>;
var
  i : Integer;
  W : string;
begin
  Result := nil;
  if S = '' then Exit;
  W := '';
  for i := 1 to Length(S) + 1 do
    if (i > Length(S)) or (S[i] = '|') then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := W;
      W := '';
    end
    else
      W := W + S[i];
end;

// Ergebnis der ersten freien Hilfe aus AFixes auf ASrc (flach); False,
// wenn keine frei ist.
function FirstFreeFixOutput(const ASrc: string;
  const AFixes: TArray<TRdxDccFix>; out AOutput: string): Boolean;
var
  T : TArray<TRdxDccFix>;
  i : Integer;
begin
  Result  := False;
  AOutput := '';
  T := TableFixes(AFixes);
  for i := 0 to High(T) do
    if T[i].Enabled then
    begin
      AOutput := Flat(Apply(ASrc, T[i].Edits));
      Result  := True;
      Break;
    end;
end;

// Die Hilfen AFixes zu AC auf ASrc: Outcome und das Stueck After.
// Bewusst flach (keine Schleife mit Exit, Meldungen vorher gebildet):
// dcc32/dcc64 meldeten hier sporadisch F2084 am Routinenende (3x am
// 2026-12-18: D13 Win32, D12 Win32, D12 Win64), als die Schleife mit Exit
// und String-Temporaeren noch in dieser Routine stand.
procedure CheckRealCase(const ASrc: string; const AC: TRealCase;
  const AFixes: TArray<TRdxDccFix>);
var
  Output : string;
  Msg    : string;
begin
  Assert.AreEqual(AC.Outcome, OutcomeOf(AFixes), AC.Text);
  if AC.After = '' then Exit;
  if FirstFreeFixOutput(ASrc, AFixes, Output) then
  begin
    Msg := AC.Text + ' -> ' + Output;
    Assert.IsTrue(Pos(AC.After, Output) > 0, Msg);
  end
  else
  begin
    Msg := 'keine freie Hilfe: ' + AC.Text;
    Assert.IsTrue(False, Msg);
  end;
end;

procedure CheckRealCases(const ASrc: array of string;
  const ACases: array of TRealCase);
var
  Src : string;
  i   : Integer;
begin
  Src := Join(ASrc);
  for i := 0 to High(ACases) do
    CheckRealCase(Src, ACases[i], FixesOn(Src, Msg(ACases[i].Number,
      ACases[i].Line, SplitArgs(ACases[i].Args))));
end;

procedure TTestRdxDccFixes.Real_H2443_AllNameForms;
begin
  // Zugriffer ('TObj.GetItem' fuer 'O[2]'), for-in, Operatoren, Helfer,
  // '&Begin', FireDAC/Data.DB/VCL - und die Zeile 'begin': dcc verschob
  // den Aufruf darunter wegen des {$I} in der Routine.
  CheckRealCases(SRC_REAL_H2443, REAL_H2443);
  CheckRealCases(SRC_REAL_RTL, REAL_RTL);
end;

procedure TTestRdxDccFixes.Real_HintsAndW1035;
begin
  // H2164, H2077, W1036, W1035, H2219 - lokale Routinen, Methoden,
  // Generika, anonyme Methoden, inline var, '&Type', Result.
  CheckRealCases(SRC_REAL_HINTS, REAL_HINTS);
end;

procedure TTestRdxDccFixes.Real_Warnings;
begin
  // W1010 (Basis in der Datei, aus der RTL, generisch), W1000, W1050,
  // W1057/W1058, W1020.
  CheckRealCases(SRC_REAL_WARN, REAL_WARN);
end;

{$IFNDEF FPC}

{ TTestRdxDccFixesDelphi }

procedure TTestRdxDccFixesDelphi.Dedup_SameEditAsSca053_SameKey;
var
  Src    : string;
  SL     : TStringList;
  Map    : TRdxCodeMap;
  Edit   : TRdxEdit;
  Reason : string;
  F      : TArray<TRdxDccFix>;
  Ok     : Boolean;
  Sca053 : TRdxFindingText;
begin
  Src := Join(SRC_UNUSED);
  F := FixesOn(Src, Msg('H2164', 6, ['Unused', 'UnusedVar']));
  Assert.AreEqual<Integer>(1, Length(F));
  // Die Fund-Hilfe SCA053, wie uRdxFixTable sie ruft: der Name im
  // Fix-Datenfeld FA_NAME des Funds (FindingTextOf).
  Sca053 := Default(TRdxFindingText);
  Sca053.Text := 'Unused local variable';
  Sca053.Args.Put(FA_NAME, 'Unused');
  SL := TStringList.Create;
  try
    SL.Text := Src;
    Map := TRdxCodeMap.Acquire(SL);
    try
      Ok := TRdxCleanupFixes.UnusedLocalVar(Map, 6, Sca053, Edit, Reason);
    finally
      TRdxCodeMap.Release(Map);
    end;
  finally
    SL.Free;
  end;
  Assert.IsTrue(Ok, Reason);
  Assert.AreEqual(TRdxActionCore.EditsKey(FILE_NAME, [Edit]),
    TRdxActionCore.EditsKey(FILE_NAME, F[0].Edits), 'gleiche Ersetzung');
  Assert.AreNotEqual('', TRdxActionCore.EditsKey(FILE_NAME, F[0].Edits));
end;

procedure TTestRdxDccFixesDelphi.Dedup_OtherEdit_OtherKey;
var
  A, B : TRdxEdit;
begin
  A := Default(TRdxEdit);
  A.Span.StartLine := 3; A.Span.StartCol := 1;
  A.Span.EndLine := 3;   A.Span.EndCol := 5;
  A.NewText := 'x';
  B := A;
  B.NewText := 'y';
  Assert.AreNotEqual(TRdxActionCore.EditsKey(FILE_NAME, [A]),
    TRdxActionCore.EditsKey(FILE_NAME, [B]), 'anderer Text');
  B := A;
  B.Span.EndCol := 6;
  Assert.AreNotEqual(TRdxActionCore.EditsKey(FILE_NAME, [A]),
    TRdxActionCore.EditsKey(FILE_NAME, [B]), 'anderer Bereich');
  Assert.AreNotEqual(TRdxActionCore.EditsKey(FILE_NAME, [A]),
    TRdxActionCore.EditsKey('C:\dcc\v.pas', [A]), 'andere Datei');
  Assert.AreEqual(TRdxActionCore.EditsKey(FILE_NAME, [A]),
    TRdxActionCore.EditsKey(LowerCase(FILE_NAME), [A]), 'Gross/klein egal');
  Assert.AreEqual('', TRdxActionCore.EditsKey(FILE_NAME, nil), 'ohne Edits');
end;

procedure TTestRdxDccFixesDelphi.FindingActionOf_SetsEditKeyOnlyForReplace;
var
  E : TRdxActionEntry;
  Ed: TRdxEdit;
begin
  Ed := Default(TRdxEdit);
  Ed.Span.StartLine := 1; Ed.Span.StartCol := 1;
  Ed.Span.EndLine := 1;   Ed.Span.EndCol := 2;
  Ed.NewText := 'z';
  E := Default(TRdxActionEntry);
  E.Enabled := True;
  E.HasAction := True;
  E.Action.Kind := akReplace;
  E.Action.FileName := FILE_NAME;
  E.Action.Edits := [Ed];
  Assert.AreEqual(TRdxActionCore.EditsKey(FILE_NAME, [Ed]),
    TRdxActionCore.FindingActionOf(E).EditKey);
  E.Action.Kind := akShowSpan;
  Assert.AreEqual('', TRdxActionCore.FindingActionOf(E).EditKey, 'Anzeigen');
  E.Action.Kind := akReplace;
  E.HasAction := False;
  Assert.AreEqual('', TRdxActionCore.FindingActionOf(E).EditKey, 'ohne Daten');
end;

procedure TTestRdxDccFixesDelphi.Core_DescribeCompilerMessage_Kinds;
var
  Core : TRdxActionCore;
  SL   : TStringList;
  Src  : string;
  Es   : TArray<TRdxActionEntry>;
begin
  Src := SrcImpl;
  Core := TRdxActionCore.Create(nil);
  SL := TStringList.Create;
  try
    Core.Logging := False;
    SL.Text := Src;
    Es := Core.DescribeCompilerMessage(
      Msg('H2443', 14, ['MessageDlg', 'System.UITypes']), SL, txBuffer, Src);
    Assert.AreEqual<Integer>(1, Length(Es), 'H2443');
    Assert.IsTrue(Es[0].Kind = fakFix, 'Hilfe: fakFix');
    Assert.IsTrue(Es[0].Enabled and Es[0].HasAction, Es[0].Hint);
    Assert.IsTrue(Es[0].Action.Kind = akReplace);
    Assert.AreEqual(FILE_NAME, Es[0].Action.FileName);
    Assert.AreEqual(RECIPE_DCC, Es[0].Recipe);
    Assert.AreNotEqual('', TRdxActionCore.FindingActionOf(Es[0]).EditKey);
    Es := Core.DescribeCompilerMessage(Msg(DCC_WARN_NUMBERS[0], 14, []), SL,
      txBuffer, Src);
    Assert.AreEqual<Integer>(1, Length(Es), 'Unterdruecken');
    Assert.IsTrue(Es[0].Kind = fakRefactor, 'E7: fakRefactor, nie Birne');
    Assert.IsTrue(Es[0].Enabled, Es[0].Hint);
  finally
    SL.Free;
    Core.Free;
  end;
end;

procedure TTestRdxDccFixesDelphi.Core_DescribeCompilerMessage_StaleEmpty;
var
  Core : TRdxActionCore;
  SL   : TStringList;
  M    : TCompilerMessageRef;
begin
  Core := TRdxActionCore.Create(nil);
  SL := TStringList.Create;
  try
    Core.Logging := False;
    SL.Text := SrcImpl;
    M := Msg('H2443', 14, ['MessageDlg', 'System.UITypes']);
    M.Stale := True;
    Assert.AreEqual<Integer>(0, Length(Core.DescribeCompilerMessage(M, SL,
      txBuffer, SrcImpl)));
    Assert.AreEqual<Integer>(0, Length(Core.DescribeCompilerMessage(
      Msg('H9999', 14, []), SL, txBuffer, SrcImpl)), 'unbekannte Nummer');
  finally
    SL.Free;
    Core.Free;
  end;
end;

// Die Referenz, wie der Leser sie aus einer Zeile des Meldungsfensters baut
// (uIDECompilerMessages.CompilerMessagesAtEditorLine).
function RefOfLine(const ALine: string; ALineNo: Integer = 14): TCompilerMessageRef;
var
  M : TCompilerMessage;
begin
  Assert.IsTrue(TryParseCompilerMessage(ALine, M), ALine);
  Result := Default(TCompilerMessageRef);
  Result.FileName  := FILE_NAME;
  Result.Line      := ALineNo;
  Result.Number    := M.Number;
  Result.Text      := M.Text;
  Result.Args      := M.Args;
  Result.ArgsKnown := M.Lang in [cmlGerman, cmlEnglish];
end;

procedure TTestRdxDccFixesDelphi.H2443_PropertySetter_GermanText;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  // Wortlaut aus Nicos Meldungsfenster (2026-12-17), Zeile angepasst.
  Src := Join(['unit u;', 'interface', 'implementation', 'uses',
    '  FireDAC.Comp.Client;',
    'procedure P(Q: TFDQuery); begin Q.ParamByName(''ID'').AsInteger := 1; end;',
    'end.']);
  F := FixesOn(Src, RefOfLine('[dcc32 Hinweis] u.pas(6): H2443 '
    + 'Inline-Funktion ''TFDParam.SetAsInteger'' wurde nicht expandiert, '
    + 'weil Unit ''FireDAC.Stan.Param'' in der USES-Liste nicht angegeben ist', 6));
  Assert.AreEqual<Integer>(1, Length(F), 'eine Hilfe');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
end;

procedure TTestRdxDccFixesDelphi.H2443_GermanEnglishFrenchText;
var
  De, En, Fr : TArray<TRdxDccFix>;
begin
  De := FixesOn(SrcImpl, RefOfLine('[dcc32 Hinweis] u.pas(14): H2443 '
    + 'Inline-Funktion ''MessageDlg'' wurde nicht expandiert, weil Unit '
    + '''System.UITypes'' in der USES-Liste nicht angegeben ist'));
  En := FixesOn(SrcImpl, RefOfLine('[dcc32 Hint] u.pas(14): H2443 Inline '
    + 'function ''MessageDlg'' has not been expanded because unit '
    + '''System.UITypes'' is not specified in USES list'));
  Fr := FixesOn(SrcImpl, RefOfLine('[dcc32 Conseil] u.pas(14): H2443 La '
    + 'fonction en ligne ''MessageDlg'' n''a pas ete etendue car l''unite '
    + '''System.UITypes'' n''est pas specifiee dans la liste USES'));
  Assert.AreEqual<Integer>(1, Length(De), 'DE');
  Assert.AreEqual<Integer>(1, Length(En), 'EN');
  Assert.IsTrue(De[0].Enabled and En[0].Enabled, De[0].Hint + ' / ' + En[0].Hint);
  Assert.AreEqual(De[0].Edits[0].NewText, En[0].Edits[0].NewText);
  Assert.AreEqual('System.UITypes, System.SysUtils', De[0].Edits[0].NewText);
  Assert.AreEqual<Integer>(0, Length(Fr), 'E5: fremde Sprache, keine Hilfe');
end;

procedure TTestRdxDccFixesDelphi.Dedup_W1010_SameEditAsSca149;
var
  Src    : string;
  Map    : TRdxCodeMap;
  Msg149 : TRdxFindingText;
  Edit   : TRdxEdit;
  Reason : string;
  Ok     : Boolean;
  F      : TArray<TRdxDccFix>;
begin
  Src := Join(SRC_W1010);
  F := FixesOn(Src, Msg('W1010', 9, ['Paint', 'TBase']));
  Assert.AreEqual<Integer>(2, Length(F));
  // SCA149 'hides all inherited' -> reintroduce, wie uRdxFixTable sie ruft.
  Msg149 := Default(TRdxFindingText);
  Msg149.Text := 'Method TDerived.Paint hides all inherited Paint';
  Msg149.Args.Put(FA_NAME, 'Paint');
  Msg149.Args.Put(FA_NAME2, 'TDerived');
  Map := NewMap(Src);
  try
    Ok := TRdxDeclFixes.MethodDirective(Map, 9, Msg149, Edit, Reason);
  finally
    Map.Free;
  end;
  Assert.IsTrue(Ok, Reason);
  Assert.AreEqual(TRdxActionCore.EditsKey(FILE_NAME, [Edit]),
    TRdxActionCore.EditsKey(FILE_NAME, F[0].Edits), 'reintroduce wie SCA149');
  // SCA149 'missing `override`' -> override.
  Msg149 := Default(TRdxFindingText);
  Msg149.Text := 'Method TDerived.Paint shadows virtual TBase.Paint - '
    + 'missing `override`';
  Msg149.Args.Put(FA_NAME, 'Paint');
  Msg149.Args.Put(FA_NAME2, 'TBase');
  Map := NewMap(Src);
  try
    Ok := TRdxDeclFixes.MethodDirective(Map, 9, Msg149, Edit, Reason);
  finally
    Map.Free;
  end;
  Assert.IsTrue(Ok, Reason);
  Assert.AreEqual(TRdxActionCore.EditsKey(FILE_NAME, [Edit]),
    TRdxActionCore.EditsKey(FILE_NAME, F[1].Edits), 'override wie SCA149');
end;

procedure TTestRdxDccFixesDelphi.Core_ChangesBehavior_Override;
var
  Core : TRdxActionCore;
  SL   : TStringList;
  Src  : string;
  Es   : TArray<TRdxActionEntry>;
begin
  Src := Join(SRC_W1010);
  Core := TRdxActionCore.Create(nil);
  SL := TStringList.Create;
  try
    Core.Logging := False;
    SL.Text := Src;
    Es := Core.DescribeCompilerMessage(Msg('W1010', 9, ['Paint', 'TBase']),
      SL, txBuffer, Src);
    Assert.AreEqual<Integer>(2, Length(Es));
    Assert.IsFalse(Es[0].ChangesBehavior, 'reintroduce');
    Assert.IsTrue(Es[1].ChangesBehavior, 'override');
    Assert.IsTrue(TRdxActionCore.FindingActionOf(Es[1]).ChangesBehavior);
    Assert.IsTrue((Es[0].Kind = fakFix) and (Es[1].Kind = fakFix));
    // W1050 ohne Argumente oeffnet den Baum trotzdem (uses-Pruefung).
    Src := Join(SRC_SET);
    SL.Text := Src;
    Es := Core.DescribeCompilerMessage(Msg('W1050', 10, [], False), SL,
      txBuffer, Src);
    Assert.AreEqual<Integer>(2, Length(Es), 'CharInSet und Unterdruecken');
    Assert.IsTrue(Es[0].Enabled, Es[0].Hint);
  finally
    SL.Free;
    Core.Free;
  end;
end;

procedure TTestRdxDccFixesDelphi.W1010_W1000_GermanEnglishText;
var
  De, En : TArray<TRdxDccFix>;
begin
  De := FixesOn(Join(SRC_W1010), RefOfLine('[dcc32 Warnung] u.pas(9): W1010 '
    + 'Methode ''Paint'' verbirgt virtuelle Methode vom Basistyp ''TBase''', 9));
  En := FixesOn(Join(SRC_W1010), RefOfLine('[dcc32 Warning] u.pas(9): W1010 '
    + 'Method ''Paint'' hides virtual method of base type ''TBase''', 9));
  Assert.AreEqual<Integer>(2, Length(De), 'DE');
  Assert.AreEqual<Integer>(2, Length(En), 'EN');
  Assert.IsTrue(De[1].Enabled and En[1].Enabled, De[1].Hint + ' / ' + En[1].Hint);
  De := FixesOn(Join(SRC_DEPR), RefOfLine('[dcc32 Warnung] u.pas(11): W1000 '
    + 'Symbol ''OldRoutine'' ist veraltet: ''use NewRoutine''', 11));
  En := FixesOn(Join(SRC_DEPR), RefOfLine('[dcc32 Warning] u.pas(11): W1000 '
    + 'Symbol ''OldRoutine'' is deprecated: ''use NewRoutine''', 11));
  Assert.IsTrue(De[0].Enabled, 'DE: ' + De[0].Hint);
  Assert.IsTrue(En[0].Enabled, 'EN: ' + En[0].Hint);
  Assert.AreEqual(De[0].Edits[0].NewText, En[0].Edits[0].NewText);
end;

procedure TTestRdxDccFixesDelphi.Real_ParsedText_SameArgsAndFixes;

  procedure Run(const ASrc: array of string; const ACases: array of TRealCase);
  var
    Src  : string;
    i, k : Integer;
    R    : TCompilerMessageRef;
    A    : string;
  begin
    Src := Join(ASrc);
    for i := 0 to High(ACases) do
    begin
      R := RefOfLine(ACases[i].Text, ACases[i].Line);
      Assert.AreEqual(ACases[i].Number, R.Number, ACases[i].Text);
      Assert.IsTrue(R.ArgsKnown, 'deutsch: ' + ACases[i].Text);
      A := '';
      for k := 0 to High(R.Args) do
      begin
        if k > 0 then
          A := A + '|';
        A := A + R.Args[k];
      end;
      Assert.AreEqual(ACases[i].Args, A, ACases[i].Text);
      CheckRealCase(Src, ACases[i], FixesOn(Src, R));
    end;
  end;

begin
  Run(SRC_REAL_H2443, REAL_H2443);
  Run(SRC_REAL_RTL, REAL_RTL);
  Run(SRC_REAL_HINTS, REAL_HINTS);
  Run(SRC_REAL_WARN, REAL_WARN);
end;

procedure TTestRdxDccFixesDelphi.Real_UmlautText_Parsed;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
begin
  // Der Wortlaut mit Umlauten, wie das Meldungsfenster ihn liefert (die
  // Tabellen oben schreiben 'oe', s. TRealCase).
  Src := Join(SRC_REAL_HINTS);
  F := FixesOn(Src, RefOfLine('[dcc32 Warnung] uRealHints.pas(132): W1035 '
    + 'R'#$00FC'ckgabewert der Funktion ''W1035Plain'' k'#$00F6'nnte '
    + 'undefiniert sein', 132));
  Assert.AreEqual('E,EM', OutcomeOf(F));
  F := FixesOn(Src, RefOfLine('[dcc32 Warnung] uRealHints.pas(115): W1036 '
    + 'Variable ''I'' ist m'#$00F6'glicherweise nicht initialisiert worden',
    115));
  Assert.AreEqual('E', OutcomeOf(F));
end;

{$ENDIF}

initialization
  TDUnitX.RegisterTestFixture(TTestRdxDccFixes);
  {$IFNDEF FPC}
  TDUnitX.RegisterTestFixture(TTestRdxDccFixesDelphi);
  {$ENDIF}

end.
