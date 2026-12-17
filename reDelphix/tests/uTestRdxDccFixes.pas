unit uTestRdxDccFixes;

// Editorhilfen zu Compiler-Meldungen (uRdxDccFixes, Stufen 4 und 5): die
// Planer auf Text, ohne IDE. H2443 (Unit am Anfang der uses-Klausel des
// Abschnitts, Entscheid E9), H2164 (Adapter auf den SCA053-Planer), die
// $WARN-Tabelle (E7), Sprache ohne Argumente (E5) und der Abgleich gleicher
// Ersetzungen (E4, EditsKey). Stufe 5: W1010 (reintroduce/override),
// W1035, W1000 (Tabelle und Text der Direktive), H2219, W1050 (CharInSet),
// H2077, W1036, W1057/W1058 - je Positiv- und Negativfaelle. Kein
// TLeakFinding - der Kanal kennt keinen (E3).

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
    [Test] procedure H2443_LineWithoutFunction_Disabled;
    [Test] procedure H2443_ArgNotAUnitName_NoFix;
    [Test] procedure H2443_PropertySetter_Enabled;
    [Test] procedure LineHasIdent_Accessor;
    [Test] procedure H2164_RemovesDeclaration;
    [Test] procedure H2164_ForeignLanguage_NoFix;
    [Test] procedure Stale_NoFix;
    [Test] procedure UnknownNumber_NoFix;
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

procedure TTestRdxDccFixes.H2443_LineWithoutFunction_Disabled;
var
  F : TArray<TRdxDccFix>;
begin
  F := FixesOn(SrcImpl, Msg('H2443', 12, ['MessageDlg', 'System.UITypes']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'gesperrt');
  Assert.AreEqual<Integer>(0, Length(F[0].Edits));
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

procedure TTestRdxDccFixes.LineHasIdent_Accessor;
begin
  Assert.IsTrue(TRdxDccFixes.LineHasIdent('Q.Params[0].AsInteger := 1;',
    'TFDParam.SetAsInteger'), 'Setter -> Property');
  Assert.IsTrue(TRdxDccFixes.LineHasIdent('X := P.AsString;',
    'TParam.GetAsString'), 'Getter -> Property');
  Assert.IsTrue(TRdxDccFixes.LineHasIdent('SetAsInteger(1);',
    'TFDParam.SetAsInteger'), 'Aufruf des Zugriffers selbst');
  Assert.IsFalse(TRdxDccFixes.LineHasIdent('Q.AsIntegerX := 1;',
    'TFDParam.SetAsInteger'), 'nur ganze Woerter');
  Assert.IsFalse(TRdxDccFixes.LineHasIdent('X := 1;', 'TFoo.Set'),
    '"Set" allein hat keinen Rest');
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

{$ENDIF}

initialization
  TDUnitX.RegisterTestFixture(TTestRdxDccFixes);
  {$IFNDEF FPC}
  TDUnitX.RegisterTestFixture(TTestRdxDccFixesDelphi);
  {$ENDIF}

end.
