unit uTestRdxFilterQuoteFix;

// Editorhilfe SCA218 DataSetFilterInjection, schreibender Teil
// (uRdxFilterQuoteFix, Konzept_FilterInjection Kapitel 5.1 und 6.2):
//   Fixture 1 (Text, ohne Parser und Detektor): Form A/B/Format/mehrzeilig
//   mit exaktem Ersatztext; der Wert ohne Filter-Quotes (Obj.ToString,
//   Funktionsaufruf, Format-Argument) bekommt ebenfalls QuotedStr (Review
//   2026-12-16); Rang 1b IntToStr(StrToInt(..)); Ablehnungen
//   schon maskiert, zwei Werte in einem Quote-Paar, Feldnamen-Position,
//   unausgeglichen, #39/Chr(39) (E7), Variable, ganzer Filter, Kommentar,
//   zwei %s in Quotes.
//   Fixture 2 (hinter {$IFNDEF FPC}, nur reDelphix.Test): der Weg ueber die
//   Tabelle (TRdxFixTable.FixFor/AlternativeFixFor mit Quellstellen-
//   Dienst) - System.SysUtils kommt mit, wenn es fehlt; Kennzeichnung;
//   Adapter ohne Zeilen.
// Fixture 1 laeuft auch im FPC-Pruefstand (build.sh).

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestRdxFilterQuoteFix = class
  public
    [Test] procedure FormA_Quoted;
    [Test] procedure FormA_TextAfterValue;
    [Test] procedure FormB_Like_Wildcards;
    [Test] procedure FormA_MultiLine_KeepsLayout;
    [Test] procedure FormA_ValueInTheMiddle;
    [Test] procedure Format_Quoted;
    [Test] procedure Number_Bare;
    [Test] procedure Number_Quoted_Refused;
    [Test] procedure Number_Glued_Refused;
    [Test] procedure Refused_AlreadyMasked;
    [Test] procedure Refused_TwoValuesInOneQuote;
    [Test] procedure Refused_FieldNamePosition;
    [Test] procedure Refused_Unbalanced;
    [Test] procedure Refused_CharQuote;
    [Test] procedure Bare_ObjToString_Quoted;
    [Test] procedure Bare_CallAndTextAfter_Quoted;
    [Test] procedure Bare_Format_Quoted;
    [Test] procedure Bare_Refused_NumberAndFieldName;
    [Test] procedure Refused_VarAndWhole;
    [Test] procedure Refused_Comment;
    [Test] procedure Refused_FormatTwoQuoted;
    [Test] procedure Refused_NoFilterAssign;
  end;

{$IFNDEF FPC}
  [TestFixture]
  TTestRdxFilterQuoteFixTable = class
  public
    [Test] procedure Table_AddsSysUtils;
    [Test] procedure Table_SysUtilsPresent_NoUsesEdit;
    [Test] procedure Table_Alt_ForceNumber;
    [Test] procedure Table_Alt_OnlyForBare;
    [Test] procedure Table_Bare_ObjToString_QuotedStr;
    [Test] procedure Adapter_Without_Lines_NoHelp;
  end;
{$ENDIF}

implementation

uses
  System.SysUtils, System.Classes,
  uRdxBufferMath, uRdxCodeMap, uRdxFilterQuoteFix, uFixArgs,
  uRdxText,         // _: die Gruende in der Sprache des Laufs
  uTestRdxTextKit   // Join, Apply, LineOf
{$IFNDEF FPC}
  , uMethodd12, uSCAConsts, uRdxRecipeRunner, uRdxFixTable,
  uTestRdxDetectorKit
{$ENDIF}
  ;

const
  // Der Bezeichner der Variablen in den var-Faellen.
  REASON_VAR = 'S';

function Msg(const AExpr, AForm: string): TRdxFindingText;
begin
  Result := Default(TRdxFindingText);
  Result.Text := 'filter';
  Result.Args.Put(FA_NAME, 'FDQuery1');
  Result.Args.Put(FA_TYPE, 'TFDQuery');
  Result.Args.Put(FA_EXPR, AExpr);
  Result.Args.Put(FA_OP, '=');
  Result.Args.Put(FA_FORM, AForm);
end;

// Eine Prozedur P mit den Zeilen ABody.
function InProcBody(const ABody: array of string): string;
var
  L : array of string;
  i : Integer;
begin
  SetLength(L, Length(ABody) + 2);
  L[0] := 'begin';
  for i := 0 to High(ABody) do
    L[i + 1] := ABody[i];
  L[High(L)] := 'end;';
  Result := Join(['unit u;', 'interface', 'implementation',
    'procedure P;']) + #13#10 + Join(L) + #13#10 + 'end.';
end;

// Die Hilfe (Rang 1 bzw. 1b) fuer die Zeile mit AMarker: neuer Text oder
// '' bei Ablehnung (Grund in AReason, Hinweis in AHint).
function Fix(const ASource, AMarker: string; const AMessage: TRdxFindingText;
  ANumber: Boolean; out AReason, AHint: string): string;
var
  Map  : TRdxCodeMap;
  Plan : TRdxFilterQuotePlan;
  Ok   : Boolean;
begin
  Result := '';
  AHint := '';
  Map := NewMap(ASource);
  try
    if ANumber then
      Ok := TRdxFilterQuoteFix.ForceNumber(Map, LineOf(ASource, AMarker),
        AMessage, Plan, AReason)
    else
      Ok := TRdxFilterQuoteFix.QuoteValue(Map, LineOf(ASource, AMarker),
        AMessage, Plan, AReason);
    if Ok then
    begin
      Result := Apply(ASource, Plan.Edits);
      AHint := Plan.Hint;
    end;
  finally
    Map.Free;
  end;
end;

procedure AssertFix(const ALine, AExpr, AExpected: string;
  ANumber: Boolean = False; const AForm: string = 'quoted');
var
  R, H : string;
begin
  Assert.AreEqual(InProcBody([AExpected]),
    Fix(InProcBody([ALine]), 'Filter', Msg(AExpr, AForm), ANumber, R, H), R);
  Assert.AreEqual('', R, 'kein Grund');
end;

procedure AssertRefused(const ALines: array of string; const AExpr, AForm,
  APart: string; ANumber: Boolean = False);
var
  R, H : string;
begin
  Assert.AreEqual('', Fix(InProcBody(ALines), 'Filter', Msg(AExpr, AForm),
    ANumber, R, H), 'abgelehnt');
  Assert.IsTrue(R <> '', 'ein Grund steht da');
  if APart <> '' then
    Assert.IsTrue(Pos(APart, R) > 0, R);
end;

{ TTestRdxFilterQuoteFix }

procedure TTestRdxFilterQuoteFix.FormA_Quoted;
var
  R, H : string;
begin
  AssertFix('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';',
    'Edit1.Text',
    '  FDQuery1.Filter := ''Name = '' + QuotedStr(Edit1.Text);');
  // Der Hinweis nennt keine Wildcards.
  Fix(InProcBody(['  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';']),
    'Filter', Msg('Edit1.Text', 'quoted'), False, R, H);
  Assert.IsTrue(H <> '', 'Hinweis');
  Assert.IsFalse(Pos('%', H) > 0, H);
end;

procedure TTestRdxFilterQuoteFix.FormA_TextAfterValue;
begin
  AssertFix('  DM.qryKunden.Filter := ''Name = '''''' + E.Text + '''''' AND Active = 1'';',
    'E.Text',
    '  DM.qryKunden.Filter := ''Name = '' + QuotedStr(E.Text) + '' AND Active = 1'';');
end;

procedure TTestRdxFilterQuoteFix.FormB_Like_Wildcards;
var
  R, H : string;
begin
  AssertFix('  FDQuery1.Filter := ''Name LIKE ''''%'' + Edit1.Text + ''%'''''';',
    'Edit1.Text',
    '  FDQuery1.Filter := ''Name LIKE '' + QuotedStr(''%'' + Edit1.Text + ''%'');');
  // E6: der Hinweis nennt die Wildcards der Eingabe.
  Fix(InProcBody(['  FDQuery1.Filter := ''Name LIKE ''''%'' + Edit1.Text + ''%'''''';']),
    'Filter', Msg('Edit1.Text', 'quoted'), False, R, H);
  Assert.IsTrue(Pos('%', H) > 0, H);
  Assert.IsTrue(Pos('*', H) > 0, H);
end;

procedure TTestRdxFilterQuoteFix.FormA_MultiLine_KeepsLayout;
var
  R, H : string;
begin
  Assert.AreEqual(InProcBody([
      '  FDQuery1.Filter := ''Name = '' +',
      '    QuotedStr(Edit1.Text);']),
    Fix(InProcBody([
      '  FDQuery1.Filter := ''Name = '''''' +',
      '    Edit1.Text + '''''''';']),
      'Filter', Msg('Edit1.Text', 'quoted'), False, R, H), R);
end;

procedure TTestRdxFilterQuoteFix.FormA_ValueInTheMiddle;
begin
  // Ein Operand vor dem Wert bleibt; nur der gemeldete wird maskiert.
  AssertFix('  Q.Filter := ''ID = '' + IntToStr(N) + '' AND Name = '''''' + S + '''''''';',
    'S',
    '  Q.Filter := ''ID = '' + IntToStr(N) + '' AND Name = '' + QuotedStr(S);');
end;

procedure TTestRdxFilterQuoteFix.Format_Quoted;
begin
  AssertFix('  FDQuery1.Filter := Format(''Name = ''''%s'''''', [Edit1.Text]);',
    'Edit1.Text',
    '  FDQuery1.Filter := Format(''Name = %s'', [QuotedStr(Edit1.Text)]);',
    False, 'format');
  AssertFix('  Q.Filter := Format(''ID = %d AND Name LIKE ''''%%%s%%'''''', [N, X]);',
    'X',
    '  Q.Filter := Format(''ID = %d AND Name LIKE %s'', [N, QuotedStr(''%'' + X + ''%'')]);',
    False, 'format');
end;

procedure TTestRdxFilterQuoteFix.Number_Bare;
var
  R, H : string;
begin
  AssertFix('  FDQuery1.Filter := ''ID = '' + Edit1.Text;', 'Edit1.Text',
    '  FDQuery1.Filter := ''ID = '' + IntToStr(StrToInt(Edit1.Text));',
    True, 'bare');
  AssertFix('  Q.Filter := ''ID IN ('' + A + '')'';', 'A',
    '  Q.Filter := ''ID IN ('' + IntToStr(StrToInt(A)) + '')'';', True, 'bare');
  Fix(InProcBody(['  FDQuery1.Filter := ''ID = '' + Edit1.Text;']), 'Filter',
    Msg('Edit1.Text', 'bare'), True, R, H);
  Assert.IsTrue(Pos('EConvertError', H) > 0, H);
end;

procedure TTestRdxFilterQuoteFix.Number_Quoted_Refused;
begin
  AssertRefused(['  Q.Filter := ''Name = '''''' + X + '''''''';'], 'X', 'bare',
    _(R_FQ_QUOTED, ['X']), True);
end;

procedure TTestRdxFilterQuoteFix.Number_Glued_Refused;
begin
  // Der Wert klebt am Feldnamen bzw. steht vor dem Vergleich.
  AssertRefused(['  Q.Filter := ''Col_'' + X + '' = 1'';'], 'X', 'bare',
    _(R_FQ_IDENT, ['X']), True);
  AssertRefused(['  Q.Filter := X + '' = 1'';'], 'X', 'bare',
    _(R_FQ_IDENT, ['X']), True);
  AssertRefused(['  Q.Filter := ''ID = '' + IntToStr(N);'], 'IntToStr(N)',
    'bare', _(R_FQ_NUMBER, ['IntToStr(N)']), True);
end;

procedure TTestRdxFilterQuoteFix.Refused_AlreadyMasked;
begin
  AssertRefused(['  Q.Filter := ''Name = '' + QuotedStr(X);'], 'QuotedStr(X)',
    'quoted', _(R_FQ_MASKED, ['QuotedStr(X)']));
  AssertRefused(['  Q.Filter := ''Name = '''''' + StringReplace(X, '''''''', '''''''''''', [rfReplaceAll]) + '''''''';'],
    '', 'quoted', 'StringReplace');
end;

procedure TTestRdxFilterQuoteFix.Refused_TwoValuesInOneQuote;
begin
  AssertRefused(['  Q.Filter := ''Name = '''''' + A + '' '' + B + '''''''';'],
    'B', 'quoted', _(R_FQ_TWO));
  AssertRefused(['  Q.Filter := ''Name = '''''' + A + '' '' + B + '''''''';'],
    'A', 'quoted', _(R_FQ_TWO));
end;

procedure TTestRdxFilterQuoteFix.Refused_FieldNamePosition;
begin
  AssertRefused(['  Q.Filter := ''['' + X + ''] = 1'';'], 'X', 'bare',
    _(R_FQ_IDENT, ['X']));
  AssertRefused(['  Q.Filter := ''"'' + X + ''" = 1'';'], 'X', 'bare',
    _(R_FQ_IDENT, ['X']));
end;

procedure TTestRdxFilterQuoteFix.Refused_Unbalanced;
begin
  AssertRefused(['  Q.Filter := ''Name = '''''' + X;'], 'X', 'quoted',
    _(R_FQ_UNBALANCED, ['X']));
end;

procedure TTestRdxFilterQuoteFix.Refused_CharQuote;
begin
  // E7: die schreibende Hilfe kennt nur die ''-Schreibweise.
  AssertRefused(['  Q.Filter := ''Name = '' + #39 + X + #39;'], 'X', 'quoted',
    _(R_FQ_CHAR_QUOTE));
  AssertRefused(['  Q.Filter := ''Name = ''#39 + X + #39;'], 'X', 'quoted',
    _(R_FQ_CHAR_QUOTE));
  AssertRefused(['  Q.Filter := ''Name = '' + Chr(39) + X + Chr(39);'], 'X',
    'quoted', _(R_FQ_CHAR_QUOTE));
end;

procedure TTestRdxFilterQuoteFix.Bare_ObjToString_Quoted;
var
  R, H : string;
begin
  // Review 2026-12-16: der Wert steht OHNE Filter-Quotes hinter dem
  // Vergleich (ein Objekt mit .ToString) - QuotedStr wird angeboten.
  AssertFix('  Q.Filter := ''Name = '' + Obj.ToString;', 'Obj.ToString',
    '  Q.Filter := ''Name = '' + QuotedStr(Obj.ToString);', False, 'bare');
  AssertFix('  Q.Filter := ''Name = '' + Obj.ToString();', 'Obj.ToString()',
    '  Q.Filter := ''Name = '' + QuotedStr(Obj.ToString());', False, 'bare');
  AssertFix('  FDQuery1.Filter := ''ID = '' + Edit1.Text;', 'Edit1.Text',
    '  FDQuery1.Filter := ''ID = '' + QuotedStr(Edit1.Text);', False, 'bare');
  // Der Hinweis sagt, dass ein Text-Wert entsteht (Zahl: zweiter Eintrag).
  Fix(InProcBody(['  Q.Filter := ''Name = '' + Obj.ToString;']), 'Filter',
    Msg('Obj.ToString', 'bare'), False, R, H);
  Assert.AreEqual(_(H_FQ_BARE), H);
end;

procedure TTestRdxFilterQuoteFix.Bare_CallAndTextAfter_Quoted;
begin
  AssertFix('  Q.Filter := ''Name = '' + VarToStr(V) + '' AND Active = 1'';',
    'VarToStr(V)',
    '  Q.Filter := ''Name = '' + QuotedStr(VarToStr(V)) + '' AND Active = 1'';',
    False, 'bare');
  AssertFix('  Q.Filter := ''Name LIKE '' + NameOf(A, B);', 'NameOf(A, B)',
    '  Q.Filter := ''Name LIKE '' + QuotedStr(NameOf(A, B));', False, 'bare');
  // Ein Wert in Quotes davor bleibt, der nackte gemeldete wird maskiert.
  AssertFix('  Q.Filter := ''A = '' + QuotedStr(X) + '' AND B <> '' + Obj.ToString;',
    'Obj.ToString',
    '  Q.Filter := ''A = '' + QuotedStr(X) + '' AND B <> '' + QuotedStr(Obj.ToString);',
    False, 'bare');
end;

procedure TTestRdxFilterQuoteFix.Bare_Format_Quoted;
begin
  AssertFix('  Q.Filter := Format(''Name = %s'', [Obj.ToString]);',
    'Obj.ToString',
    '  Q.Filter := Format(''Name = %s'', [QuotedStr(Obj.ToString)]);',
    False, 'format');
  // Ein anderer Platzhalter steht in Quotes: gemeldet ist der nackte.
  AssertFix('  Q.Filter := Format(''A = ''''%s'''' AND B = %s'', [QuotedStr(X), Obj.ToString]);',
    'Obj.ToString',
    '  Q.Filter := Format(''A = ''''%s'''' AND B = %s'', [QuotedStr(X), QuotedStr(Obj.ToString)]);',
    False, 'format');
  // %d ist eine Zahl, ein Platzhalter mit Index ist nicht sicher zuzuordnen.
  AssertRefused(['  Q.Filter := Format(''ID = %d'', [N]);'], 'N', 'format',
    _(R_FQ_NUMBER, ['N']));
  AssertRefused(['  Q.Filter := Format(''Name = %0:s'', [X]);'], 'X', 'format',
    _(R_FQ_FORMAT_SPEC));
  AssertRefused(['  Q.Filter := Format(''%s = 1'', [X]);'], 'X', 'format',
    _(R_FQ_IDENT, ['X']));
end;

procedure TTestRdxFilterQuoteFix.Bare_Refused_NumberAndFieldName;
begin
  // Schon eine Zahl, Feldnamen-Position, am Bezeichner klebend.
  AssertRefused(['  Q.Filter := ''ID = '' + IntToStr(N);'], 'IntToStr(N)',
    'bare', _(R_FQ_NUMBER, ['IntToStr(N)']));
  AssertRefused(['  Q.Filter := X + '' = 1'';'], 'X', 'bare',
    _(R_FQ_IDENT, ['X']));
  AssertRefused(['  Q.Filter := ''Col_'' + X + '' = 1'';'], 'X', 'bare',
    _(R_FQ_IDENT, ['X']));
  AssertRefused(['  Q.Filter := ''Name = '' + X + ''_suffix'';'], 'X', 'bare',
    _(R_FQ_IDENT, ['X']));
end;

procedure TTestRdxFilterQuoteFix.Refused_VarAndWhole;
begin
  AssertRefused(['  Q.Filter := S;'], REASON_VAR, 'var',
    _(R_FQ_VAR, [REASON_VAR]));
  AssertRefused(['  Q.Filter := S;'], REASON_VAR, 'var',
    _(R_FQ_VAR, [REASON_VAR]), True);
  AssertRefused(['  Tbl.Filter := Edit1.Text;'], 'Edit1.Text', 'whole',
    _(R_FQ_WHOLE));
end;

procedure TTestRdxFilterQuoteFix.Refused_Comment;
begin
  AssertRefused(['  Q.Filter := ''Name = '''''' + { Wert } X + '''''''';'],
    'X', 'quoted', _(R_FQ_COMMENT));
  AssertRefused(['  Q.Filter := ''Name = '''''' + X //',
    '    + '''''''';'], 'X', 'quoted', _(R_FQ_COMMENT));
end;

procedure TTestRdxFilterQuoteFix.Refused_FormatTwoQuoted;
begin
  AssertRefused(['  Q.Filter := Format(''A = ''''%s'''' AND B = ''''%s'''''', [X, Y]);'],
    'X', 'format', _(R_FQ_FORMAT_SPEC));
  AssertRefused(['  Q.Filter := Format(''A = ''''%5s'''''', [X]);'],
    'X', 'format', _(R_FQ_FORMAT_SPEC));
end;

procedure TTestRdxFilterQuoteFix.Refused_NoFilterAssign;
begin
  // Zeile verschoben, with-Block ohne '.Filter', zwei Zuweisungen.
  AssertRefused(['  Q.Filtered := True;'], 'X', 'quoted', _(R_FQ_NO_ASSIGN));
  AssertRefused(['  with Q do Filter := ''Name = '''''' + X + '''''''';'], 'X',
    'quoted', _(R_FQ_NO_ASSIGN));
  AssertRefused(['  A.Filter := ''x''; B.Filter := ''Name = '''''' + X + '''''''';'],
    'X', 'quoted', _(R_FQ_TWO_ASSIGN));
end;

{$IFNDEF FPC}

{ TTestRdxFilterQuoteFixTable }

function UnitWith(const AUses: string; const ABody: array of string): string;
var
  L : array of string;
  i : Integer;
begin
  SetLength(L, Length(ABody) + 2);
  L[0] := 'begin';
  for i := 0 to High(ABody) do
    L[i + 1] := ABody[i];
  L[High(L)] := 'end;';
  Result := 'unit u;' + #13#10 + 'interface' + #13#10;
  if AUses <> '' then
    Result := Result + 'uses' + #13#10 + '  ' + AUses + ';' + #13#10;
  Result := Result + Join(['implementation', 'procedure P;']) + #13#10
    + Join(L) + #13#10 + 'end.';
end;

function Seen(const ASource, AExpr, AForm: string): TSeen;
begin
  Result := Default(TSeen);
  Result.Line := LineOf(ASource, '.Filter');
  Result.Msg := 'filter';
  Result.Variant := 'client';
  Result.Args := Msg(AExpr, AForm).Args;
end;

procedure TTestRdxFilterQuoteFixTable.Table_AddsSysUtils;
var
  Src : string;
  O   : TRdxFixOutcome;
begin
  Src := UnitWith('System.Classes',
    ['  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';']);
  O := PlanFixIn(Src, 't.pas', fkDataSetFilterInjection,
    Seen(Src, 'Edit1.Text', 'quoted'));
  Assert.IsTrue(O.Enabled, O.Reason);
  Assert.IsTrue(O.ChangesBehavior, 'Kennzeichnung (aendert Verhalten)');
  Assert.AreEqual('Edit1.Text', O.Name);
  Assert.AreEqual<Integer>(3, Length(O.Edits), 'zwei Schnitte + uses');
  Assert.IsTrue(Pos('System.SysUtils', Apply(Src, O.Edits)) > 0,
    Apply(Src, O.Edits));
  Assert.IsTrue(Pos('''Name = '' + QuotedStr(Edit1.Text);',
    Apply(Src, O.Edits)) > 0, Apply(Src, O.Edits));
  Assert.AreEqual('Edit1.Text mit QuotedStr maskieren ('#$00E4'ndert Verhalten)',
    TRdxFixTable.CaptionFor(fkDataSetFilterInjection, O));
end;

procedure TTestRdxFilterQuoteFixTable.Table_SysUtilsPresent_NoUsesEdit;
var
  Src : string;
  O   : TRdxFixOutcome;
begin
  Src := UnitWith('System.SysUtils',
    ['  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';']);
  O := PlanFixIn(Src, 't.pas', fkDataSetFilterInjection,
    Seen(Src, 'Edit1.Text', 'quoted'));
  Assert.IsTrue(O.Enabled, O.Reason);
  Assert.AreEqual<Integer>(2, Length(O.Edits), 'keine uses-Einfuegung');
end;

procedure TTestRdxFilterQuoteFixTable.Table_Alt_ForceNumber;
var
  Src : string;
  O   : TRdxFixOutcome;
begin
  Src := UnitWith('System.SysUtils', ['  FDQuery1.Filter := ''ID = '' + Edit1.Text;']);
  O := PlanAltFixIn(Src, 't.pas', fkDataSetFilterInjection,
    Seen(Src, 'Edit1.Text', 'bare'));
  Assert.AreEqual<Integer>(1, O.Variant);
  Assert.IsTrue(O.Enabled, O.Reason);
  Assert.IsTrue(O.ChangesBehavior, 'EConvertError: aendert Verhalten');
  Assert.IsTrue(Pos('''ID = '' + IntToStr(StrToInt(Edit1.Text));',
    Apply(Src, O.Edits)) > 0, Apply(Src, O.Edits));
  // Die Haupthilfe gibt es dort auch (Review 2026-12-16): der Wert wird
  // ein Text-Literal.
  O := PlanFixIn(Src, 't.pas', fkDataSetFilterInjection,
    Seen(Src, 'Edit1.Text', 'bare'));
  Assert.IsTrue(O.Enabled, O.Reason);
  Assert.IsTrue(O.ChangesBehavior, 'Kennzeichnung (aendert Verhalten)');
  Assert.IsTrue(Pos('''ID = '' + QuotedStr(Edit1.Text);',
    Apply(Src, O.Edits)) > 0, Apply(Src, O.Edits));
end;

procedure TTestRdxFilterQuoteFixTable.Table_Alt_OnlyForBare;
var
  Src : string;
  O   : TRdxFixOutcome;
begin
  // Bei einem Wert in Quotes gibt es keinen zweiten Eintrag (Variant 0).
  Src := UnitWith('System.SysUtils',
    ['  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';']);
  O := PlanAltFixIn(Src, 't.pas', fkDataSetFilterInjection,
    Seen(Src, 'Edit1.Text', 'quoted'));
  Assert.AreEqual<Integer>(0, O.Variant);
end;

procedure TTestRdxFilterQuoteFixTable.Table_Bare_ObjToString_QuotedStr;
var
  Src : string;
  O   : TRdxFixOutcome;
begin
  // Der Weg ueber die Tabelle fuer den Fall aus dem Review 2026-12-16:
  // ein Objekt mit .ToString ohne Filter-Quotes; System.SysUtils kommt mit.
  Src := UnitWith('System.Classes', ['  FDQuery1.Filter := ''Name = '' + Obj.ToString;']);
  O := PlanFixIn(Src, 't.pas', fkDataSetFilterInjection,
    Seen(Src, 'Obj.ToString', 'bare'));
  Assert.IsTrue(O.Enabled, O.Reason);
  Assert.AreEqual('Obj.ToString', O.Name);
  Assert.AreEqual<Integer>(2, Length(O.Edits), 'ein Schnitt + uses');
  Assert.IsTrue(Pos('''Name = '' + QuotedStr(Obj.ToString);',
    Apply(Src, O.Edits)) > 0, Apply(Src, O.Edits));
  Assert.IsTrue(Pos('System.SysUtils', Apply(Src, O.Edits)) > 0,
    Apply(Src, O.Edits));
end;

procedure TTestRdxFilterQuoteFixTable.Adapter_Without_Lines_NoHelp;
var
  Finding : TLeakFinding;
  O       : TRdxFixOutcome;
begin
  Finding := TLeakFinding.New('t.pas', '', 1, 'filter',
    fkDataSetFilterInjection);
  try
    O := TRdxFixTable.FixFor(nil, nil, Finding, nil);
    Assert.IsFalse(O.Enabled);
    Assert.AreEqual(MsgNoFileOpen, O.Reason);
    Assert.AreEqual<Integer>(0, Length(O.Edits));
    O := TRdxFixTable.AlternativeFixFor(nil, nil, Finding, nil);
    Assert.AreEqual<Integer>(1, O.Variant, 'ohne Form: zweiter Eintrag gesperrt');
    Assert.IsFalse(O.Enabled);
  finally
    Finding.Free;
  end;
end;

{$ENDIF}

initialization
  TDUnitX.RegisterTestFixture(TTestRdxFilterQuoteFix);
{$IFNDEF FPC}
  TDUnitX.RegisterTestFixture(TTestRdxFilterQuoteFixTable);
{$ENDIF}

end.
