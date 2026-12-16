unit uTestDataSetFilterInjection;

// Tests fuer SCA218 DataSetFilterInjection (uDataSetFilterInjection,
// Konzept_FilterInjection_2026-12-11 Kapitel 6.1). Nur Delphi: der Detektor
// haengt am AST und an der SCA003-Termlogik (uSQLInjection) - die reine
// Textlogik pruefen uTestFilterExprFacts auch im FPC-Pruefstand.
// Jeder Positiv-Fall prueft Art, Zeile (aus dem SRC abgeleitet) und die
// FixArgs bzw. Confidence - nie nur eine Anzahl.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestDataSetFilterInjection = class
  public
    [Test] procedure Quoted_FDQueryField_HighWithFixArgs;
    [Test] procedure DataSetClasses_EachReported;
    [Test] procedure Bare_NumberPosition_FormBare;
    [Test] procedure Format_TextPlaceholder_FormFormat;
    [Test] procedure Dataflow_LocalVariable_FormVar;
    [Test] procedure Accumulator_OnlyTailReported;
    [Test] procedure RoutineParameter_Medium;
    [Test] procedure FilteredIndicator_CrossUnitReceiver_Medium;
    [Test] procedure OwnDescendant_InUnit_Reported;
    [Test] procedure RequestParams_High;
    [Test] procedure GrammarOnly_UnknownReceiver_Low;
    [Test] procedure CharCodeQuotes_Recognized;
    [Test] procedure Like_OperatorLike;
    [Test] procedure FDTable_ServerVariant;
    [Test] procedure FDTable_WholeExpression_Reported;
    [Test] procedure FilterSqlAndServerFilter_GoToSca003;
    [Test] procedure SubFilterBeforeAnd_StillReported;
    [Test] procedure ObjToString_Bare_ReportedWithFixArgs;
    [Test] procedure Message_NoParameterAdvice;
    [Test] procedure SqlQuery_FpcDialect_Reported;
  end;

  [TestFixture]
  TTestDataSetFilterInjectionNeg = class
  public
    [Test] procedure OpenDialog_NoFinding;
    [Test] procedure PipeMaskLiteral_NoFinding;
    [Test] procedure QuotedStrForms_NoFinding;
    [Test] procedure QuotedStrInLike_NoFinding;
    [Test] procedure NumericProducers_NoFinding;
    [Test] procedure DateAndFloat_NoFinding;
    [Test] procedure Constants_NoFinding;
    [Test] procedure LiteralConcat_NoFinding;
    [Test] procedure ExpertFilter_Client_NoFinding;
    [Test] procedure CommentAndMessage_NoFinding;
    [Test] procedure FilteredAlone_NoFinding;
    [Test] procedure WithBlock_KnownFalseNegative;
    [Test] procedure ForeignDeclaredClass_NoFinding;
    [Test] procedure IntFormatMask_NoFinding;
    [Test] procedure FieldNamePosition_NoFinding;
    [Test] procedure NoFilterDataSets_NoFinding;
    [Test] procedure SqlQuery_DelphiDialect_NoFinding;
  end;

implementation

uses
  System.SysUtils, System.Generics.Collections,
  uSCAConsts, uMethodd12, uFixArgs,
  uStaticFiles,   // ScanDialect - TSQLQuery zaehlt nur unter dlFpc (E1)
  uTestFindingHelper;

const
  NL = #13#10;

// Form-Unit mit FDQuery1/Edit1 und einer Methode Run. ADecls ergaenzt die
// Felder, ALocals den var-Block, ABody den Rumpf.
function FormSrc(const ADecls, ALocals, ABody: string): string;
begin
  Result :=
    'unit t;' + NL +
    'interface' + NL +
    'uses Data.DB, FireDAC.Comp.Client, Vcl.StdCtrls;' + NL +
    'type' + NL +
    '  TForm1 = class(TForm)' + NL +
    '    FDQuery1: TFDQuery;' + NL +
    '    Edit1: TEdit;' + NL +
    '    Edit2: TEdit;' + NL +
    ADecls +
    '    procedure Run;' + NL +
    '  end;' + NL +
    'implementation' + NL +
    'procedure TForm1.Run;' + NL +
    ALocals +
    'begin' + NL +
    ABody +
    'end;' + NL +
    'end.';
end;

function Analyze(const ASrc: string): TObjectList<TLeakFinding>;
begin
  Result := TFindingHelper.FindingsOf(ASrc);
end;

procedure AssertOne(F: TObjectList<TLeakFinding>; const ASrc, AMarker: string;
  out AHit: TLeakFinding);
begin
  Assert.AreEqual<Integer>(1, TFindingHelper.Count(F, fkDataSetFilterInjection),
    'genau ein SCA218-Fund');
  AHit := TFindingHelper.FirstOf(F, fkDataSetFilterInjection);
  Assert.AreEqual(TFindingHelper.LineOf(ASrc, AMarker), AHit.LineNumber,
    'Fund an der Filter-Zeile');
end;

procedure AssertNone(const ASrc, AWhy: string);
var
  F: TObjectList<TLeakFinding>;
begin
  F := Analyze(ASrc);
  try
    Assert.AreEqual<Integer>(0, TFindingHelper.Count(F, fkDataSetFilterInjection),
      AWhy);
  finally
    F.Free;
  end;
end;

{ TTestDataSetFilterInjection }

procedure TTestDataSetFilterInjection.ObjToString_Bare_ReportedWithFixArgs;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  // Review 2026-12-16: ein Objekt mit .ToString ohne Filter-Quotes. Der
  // Fund traegt die FixArgs, aus denen reDelphiX 'QuotedStr(Obj.ToString)'
  // plant (uTestRdxFilterQuoteFix.Bare_ObjToString_Quoted).
  Src := FormSrc('', 'var' + NL + '  Obj: TObject;' + NL,
    '  FDQuery1.Filter := ''Name = '' + Obj.ToString;' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter', Hit);
    Assert.AreEqual('Obj.ToString', Hit.FixArgs.Get(FA_EXPR), 'FA_EXPR');
    Assert.AreEqual('bare', Hit.FixArgs.Get(FA_FORM), 'nackter Wert');
    Assert.AreEqual('=', Hit.FixArgs.Get(FA_OP), 'FA_OP');
  finally
    F.Free;
  end;
  // Dasselbe als Format-Argument und mit einem Funktionsaufruf.
  Src := FormSrc('', 'var' + NL + '  Obj: TObject;' + NL,
    '  FDQuery1.Filter := Format(''Name = %s'', [Obj.ToString]);' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter', Hit);
    Assert.AreEqual('Obj.ToString', Hit.FixArgs.Get(FA_EXPR), 'FA_EXPR Format');
    Assert.AreEqual('format', Hit.FixArgs.Get(FA_FORM), 'Format-Form');
  finally
    F.Free;
  end;
  Src := FormSrc('', 'var' + NL + '  V: Variant;' + NL,
    '  FDQuery1.Filter := ''Name = '' + VarToStr(V);' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter', Hit);
    Assert.AreEqual('VarToStr(V)', Hit.FixArgs.Get(FA_EXPR), 'FA_EXPR Aufruf');
    Assert.AreEqual('bare', Hit.FixArgs.Get(FA_FORM), 'nackter Aufruf');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.Message_NoParameterAdvice;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  // Review 2026-12-16: ein Filter kennt keine Parameter - weder die
  // Client- noch die Server-Meldung empfiehlt eine Parameter-Loesung.
  Src := FormSrc('', '',
    '  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter', Hit);
    Assert.IsFalse(Pos('param', LowerCase(Hit.MissingVar)) > 0, Hit.MissingVar);
    Assert.IsTrue(Pos('QuotedStr', Hit.MissingVar) > 0, Hit.MissingVar);
  finally
    F.Free;
  end;
  Src := FormSrc('    Tab: TFDTable;' + NL, '',
    '  Tab.Filter := ''Name = '''''' + Edit1.Text + '''''''';' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'Tab.Filter', Hit);
    Assert.IsFalse(Pos('param', LowerCase(Hit.MissingVar)) > 0, Hit.MissingVar);
    Assert.IsTrue(Pos('OnFilterRecord', Hit.MissingVar) > 0, Hit.MissingVar);
    // E2 (Nico 2026-12-16): geht der Filter ins SQL, reicht QuotedStr nicht
    // bei jedem Server (MySQL-Backslash) - die server-Meldung nennt nur
    // OnFilterRecord.
    Assert.IsFalse(Pos('QuotedStr', Hit.MissingVar) > 0, Hit.MissingVar);
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.SqlQuery_FpcDialect_Reported;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
  Alt : TSourceDialect;
begin
  // E1 (Nico 2026-12-16): unter FPC ist TSQLQuery die SQLDB-Klasse mit
  // lokalem Filter - Fund; auch der eigene Nachfahre. Globaler View-State
  // -> try/finally-Restaurierung.
  Alt := TStaticFiles.ScanDialect;
  TStaticFiles.ScanDialect := dlFpc;
  try
    Src := FormSrc('    Q: TSQLQuery;' + NL, '',
      '  Q.Filter := ''Ort = '''''' + Edit1.Text + '''''''';' + NL);
    F := Analyze(Src);
    try
      AssertOne(F, Src, 'Q.Filter', Hit);
      Assert.AreEqual('TSQLQuery', Hit.FixArgs.Get(FA_TYPE), 'FA_TYPE');
      Assert.AreEqual('client', Hit.LeakVariant, 'Variante');
    finally
      F.Free;
    end;
    Src :=
      'unit t;' + NL +
      'interface' + NL +
      'type' + NL +
      '  TKundenQuery = class(TSQLQuery)' + NL +
      '  end;' + NL +
      '  TForm1 = class(TForm)' + NL +
      '    Q: TKundenQuery;' + NL +
      '    Edit1: TEdit;' + NL +
      '    procedure Run;' + NL +
      '  end;' + NL +
      'implementation' + NL +
      'procedure TForm1.Run;' + NL +
      'begin' + NL +
      '  Q.Filter := ''Ort = '''''' + Edit1.Text + '''''''';' + NL +
      'end;' + NL +
      'end.';
    F := Analyze(Src);
    try
      AssertOne(F, Src, 'Q.Filter', Hit);
    finally
      F.Free;
    end;
  finally
    TStaticFiles.ScanDialect := Alt;
  end;
end;

procedure TTestDataSetFilterInjection.Quoted_FDQueryField_HighWithFixArgs;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('', '',
    '  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';' + NL +
    '  FDQuery1.Filtered := True;' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter :=', Hit);
    Assert.AreEqual<Integer>(Ord(lsWarning), Ord(Hit.Severity), 'Warning');
    Assert.AreEqual<Integer>(Ord(fcHigh), Ord(Hit.Confidence),
      'Deklaration + Eingabe-Token -> fcHigh');
    Assert.AreEqual('client', Hit.LeakVariant, 'Variante');
    Assert.AreEqual('FDQuery1', Hit.FixArgs.Get(FA_NAME), 'FA_NAME');
    Assert.AreEqual('TFDQuery', Hit.FixArgs.Get(FA_TYPE), 'FA_TYPE');
    Assert.AreEqual('Edit1.Text', Hit.FixArgs.Get(FA_EXPR), 'FA_EXPR');
    Assert.AreEqual('=', Hit.FixArgs.Get(FA_OP), 'FA_OP');
    Assert.AreEqual('quoted', Hit.FixArgs.Get(FA_FORM), 'FA_FORM');
    Assert.IsTrue(Hit.FixArgs.Col > 0, 'Spalte gesetzt');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.DataSetClasses_EachReported;
const
  CLASSES: array[0..6] of string = ('TFDMemTable', 'TClientDataSet',
    'TADOQuery', 'TADODataSet', 'TADOTable', 'TTable', 'TSimpleDataSet');
var
  C   : string;
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  for C in CLASSES do
  begin
    Src := FormSrc('    DS: ' + C + ';' + NL, '',
      '  DS.Filter := ''Ort = '''''' + Edit1.Text + '''''''';' + NL);
    F := Analyze(Src);
    try
      AssertOne(F, Src, 'DS.Filter', Hit);
      Assert.AreEqual(C, Hit.FixArgs.Get(FA_TYPE), 'FA_TYPE ' + C);
    finally
      F.Free;
    end;
  end;
end;

procedure TTestDataSetFilterInjection.Bare_NumberPosition_FormBare;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('', '', '  FDQuery1.Filter := ''ID = '' + Edit1.Text;' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter', Hit);
    Assert.AreEqual('bare', Hit.FixArgs.Get(FA_FORM), 'nackter Wert');
    Assert.AreEqual('=', Hit.FixArgs.Get(FA_OP), 'FA_OP');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.Format_TextPlaceholder_FormFormat;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('', '',
    '  FDQuery1.Filter := Format(''Name = ''''%s'''''', [Edit1.Text]);' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter', Hit);
    Assert.AreEqual('format', Hit.FixArgs.Get(FA_FORM), 'Format-Form');
    Assert.AreEqual('Edit1.Text', Hit.FixArgs.Get(FA_EXPR), 'Argument');
    Assert.AreEqual('=', Hit.FixArgs.Get(FA_OP), 'Operator aus der Maske');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.Dataflow_LocalVariable_FormVar;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('', 'var' + NL + '  S: string;' + NL,
    '  S := ''Ort = '''''' + Edit2.Text + '''''''';' + NL +
    '  FDQuery1.Filter := S;' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter := S', Hit);
    Assert.AreEqual('var', Hit.FixArgs.Get(FA_FORM), 'Datenfluss');
    Assert.AreEqual('S', Hit.FixArgs.Get(FA_EXPR), 'Bezeichner');
    Assert.AreEqual('Edit2.Text', Hit.FixArgs.Get(FA_EXPR2), 'Quelle');
    Assert.IsTrue(Pos('(via S)', Hit.MissingVar) > 0, 'Meldung nennt S');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.Accumulator_OnlyTailReported;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('', '',
    '  FDQuery1.Filter := FDQuery1.Filter + '' AND Ort = '''''' + Edit2.Text + '''''''';' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter :=', Hit);
    Assert.AreEqual('Edit2.Text', Hit.FixArgs.Get(FA_EXPR),
      'der fuehrende Akkumulator-Term zaehlt nicht');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.RoutineParameter_Medium;
const
  SRC =
    'unit t;' + NL +
    'interface' + NL +
    'type' + NL +
    '  TDM = class' + NL +
    '    Q: TFDQuery;' + NL +
    '    procedure Suche(const AName: string);' + NL +
    '  end;' + NL +
    'implementation' + NL +
    'procedure TDM.Suche(const AName: string);' + NL +
    'begin' + NL +
    '  Q.Filter := ''Name = '''''' + AName + '''''''';' + NL +
    'end;' + NL +
    'end.';
var
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  F := Analyze(SRC);
  try
    AssertOne(F, SRC, 'Q.Filter', Hit);
    Assert.AreEqual<Integer>(Ord(fcMedium), Ord(Hit.Confidence),
      'Parameter ohne Eingabe-Token -> fcMedium (E4)');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.FilteredIndicator_CrossUnitReceiver_Medium;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('', '',
    '  DM.qryKunden.Filter := ''Name = '''''' + Edit1.Text + '''''''';' + NL +
    '  DM.qryKunden.Filtered := True;' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'DM.qryKunden.Filter :=', Hit);
    Assert.AreEqual<Integer>(Ord(fcMedium), Ord(Hit.Confidence), 'Indiz 3 -> fcMedium');
    Assert.AreEqual('', Hit.FixArgs.Get(FA_TYPE), 'kein Typ bewiesen');
    Assert.AreEqual('DM.qryKunden', Hit.FixArgs.Get(FA_NAME), 'Empfaenger');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.OwnDescendant_InUnit_Reported;
const
  SRC =
    'unit t;' + NL +
    'interface' + NL +
    'type' + NL +
    '  TKundenQuery = class(TFDQuery)' + NL +
    '  end;' + NL +
    '  TDM = class' + NL +
    '    Q: TKundenQuery;' + NL +
    '    Edit1: TEdit;' + NL +
    '    procedure Run;' + NL +
    '  end;' + NL +
    'implementation' + NL +
    'procedure TDM.Run;' + NL +
    'begin' + NL +
    '  Q.Filter := ''Name = '''''' + Edit1.Text + '''''''';' + NL +
    'end;' + NL +
    'end.';
var
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  F := Analyze(SRC);
  try
    AssertOne(F, SRC, 'Q.Filter', Hit);
    Assert.AreEqual('TKundenQuery', Hit.FixArgs.Get(FA_TYPE), 'eigener Nachfahre');
    Assert.AreEqual<Integer>(Ord(fcHigh), Ord(Hit.Confidence), 'harter Beweis');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.RequestParams_High;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('    MemTable: TFDMemTable;' + NL, '',
    '  MemTable.Filter := ''Mandant = '' + Request.Params.Values[''m''];' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'MemTable.Filter', Hit);
    Assert.AreEqual<Integer>(Ord(fcHigh), Ord(Hit.Confidence), 'Request-Quelle');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.GrammarOnly_UnknownReceiver_Low;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('', '',
    '  DM.qryX.Filter := ''Name = '''''' + Edit1.Text + '''''''';' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'DM.qryX.Filter', Hit);
    Assert.AreEqual<Integer>(Ord(fcLow), Ord(Hit.Confidence),
      'nur Filter-Grammatik -> fcLow (E3)');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.CharCodeQuotes_Recognized;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('', '',
    '  FDQuery1.Filter := ''Name = '' + #39 + Edit1.Text + Chr(39);' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter', Hit);
    Assert.AreEqual('quoted', Hit.FixArgs.Get(FA_FORM),
      '#39 und Chr(39) sind Filter-Quotes (E7)');
    Assert.AreEqual('Edit1.Text', Hit.FixArgs.Get(FA_EXPR),
      'Chr(39) selbst ist kein unsicherer Term');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.Like_OperatorLike;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('', '',
    '  FDQuery1.Filter := ''Name LIKE ''''%'' + Edit1.Text + ''%'''''';' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter', Hit);
    Assert.AreEqual('like', Hit.FixArgs.Get(FA_OP), 'LIKE');
    Assert.AreEqual('quoted', Hit.FixArgs.Get(FA_FORM), 'im Filter-String');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.FDTable_ServerVariant;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('    Tab: TFDTable;' + NL, '',
    '  Tab.Filter := ''Name = '''''' + Edit1.Text + '''''''';' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'Tab.Filter', Hit);
    Assert.AreEqual('server', Hit.LeakVariant, 'TFDTable -> server (E2)');
    Assert.IsTrue(Pos('SQL WHERE', Hit.MissingVar) > 0, 'Meldetext nennt das WHERE');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.FDTable_WholeExpression_Reported;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  Src := FormSrc('    Tab: TFDTable;' + NL, '',
    '  Tab.Filter := Edit1.Text;' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'Tab.Filter', Hit);
    Assert.AreEqual('whole', Hit.FixArgs.Get(FA_FORM), 'ganzer Ausdruck, server (E4)');
  finally
    F.Free;
  end;
end;

procedure TTestDataSetFilterInjection.FilterSqlAndServerFilter_GoToSca003;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
begin
  Src := FormSrc('', '',
    '  UniQuery1.FilterSQL := ''Name = '''''' + Edit1.Text + '''''''';' + NL +
    '  SQLQuery1.ServerFilter := ''Name = '''''' + Edit1.Text + '''''''';' + NL);
  F := Analyze(Src);
  try
    Assert.AreEqual<Integer>(0, TFindingHelper.Count(F, fkDataSetFilterInjection),
      'FilterSQL/ServerFilter nicht doppelt als SCA218');
    Assert.AreEqual<Integer>(2, TFindingHelper.Count(F, fkSQLInjection),
      'FilterSQL und ServerFilter sind SQL-Ziele von SCA003 (E2)');
  finally
    F.Free;
  end;
end;

{ TTestDataSetFilterInjectionNeg }

procedure TTestDataSetFilterInjectionNeg.OpenDialog_NoFinding;
begin
  AssertNone(FormSrc('    OpenDialog1: TOpenDialog;' + NL, '',
    '  OpenDialog1.Filter := ''Name = '' + Edit1.Text;' + NL),
    'Dialog-Klasse ist nie ein DataSet');
end;

procedure TTestDataSetFilterInjectionNeg.PipeMaskLiteral_NoFinding;
begin
  AssertNone(FormSrc('', '',
    '  Dlg.Filter := ''Bilder|*.png;*.jpg|'' + Extra;' + NL +
    '  FDQuery1.Filter := ''Dateien (*.txt)|*.txt|'' + Extra;' + NL),
    'Dialog-Syntax mit | bzw. *. meldet nicht');
end;

procedure TTestDataSetFilterInjectionNeg.QuotedStrForms_NoFinding;
begin
  AssertNone(FormSrc('', '',
    '  FDQuery1.Filter := ''Name = '' + QuotedStr(Edit1.Text);' + NL +
    '  FDQuery1.Filter := ''Name = '' + AnsiQuotedStr(Edit1.Text, '''''''');' + NL +
    '  FDQuery1.Filter := ''Name = '' + Edit1.Text.QuotedString;' + NL),
    'Apostroph-Maskierung ist in allen Filter-Parsern gueltig');
end;

procedure TTestDataSetFilterInjectionNeg.QuotedStrInLike_NoFinding;
begin
  AssertNone(FormSrc('', '',
    '  FDQuery1.Filter := ''Name LIKE '' + QuotedStr(''%'' + Edit1.Text + ''%'');' + NL),
    'QuotedStr im LIKE: kein Fund (E6)');
end;

procedure TTestDataSetFilterInjectionNeg.NumericProducers_NoFinding;
begin
  AssertNone(FormSrc('', 'var' + NL + '  LId: Integer;' + NL,
    '  FDQuery1.Filter := ''ID = '' + IntToStr(StrToInt(Edit1.Text));' + NL +
    '  FDQuery1.Filter := ''ID = '' + LId.ToString;' + NL +
    '  FDQuery1.Filter := ''ID = '' + StrToInt(Edit1.Text).ToString;' + NL),
    'Zahlen tragen kein Apostroph');
end;

procedure TTestDataSetFilterInjectionNeg.DateAndFloat_NoFinding;
begin
  AssertNone(FormSrc('', 'var' + NL + '  D: TDateTime;' + NL + '  X: Double;' + NL,
    '  FDQuery1.Filter := ''Datum = '''''' + DateToStr(D) + '''''''';' + NL +
    '  FDQuery1.Filter := ''Preis > '' + FloatToStr(X);' + NL),
    'Datum/Gleitkomma aus Erzeugern');
end;

procedure TTestDataSetFilterInjectionNeg.Constants_NoFinding;
const
  SRC =
    'unit t;' + NL +
    'interface' + NL +
    'type' + NL +
    '  TDM = class' + NL +
    '    Q: TFDQuery;' + NL +
    '    procedure Run;' + NL +
    '  end;' + NL +
    'implementation' + NL +
    'const' + NL +
    '  F_AKTIV = ''Aktiv = 1'';' + NL +
    '  C_TYP = ''3'';' + NL +
    'procedure TDM.Run;' + NL +
    'begin' + NL +
    '  Q.Filter := F_AKTIV + '' AND Typ = '' + C_TYP;' + NL +
    'end;' + NL +
    'end.';
begin
  AssertNone(SRC, 'Konstanten');
end;

procedure TTestDataSetFilterInjectionNeg.LiteralConcat_NoFinding;
begin
  AssertNone(FormSrc('', '',
    '  FDQuery1.Filter := ''A = 1'' + '' AND B = 2'';' + NL),
    'reine Literal-Konkatenation');
end;

procedure TTestDataSetFilterInjectionNeg.ExpertFilter_Client_NoFinding;
begin
  AssertNone(FormSrc('', 'var' + NL + '  S: string;' + NL,
    '  FDQuery1.Filter := Edit1.Text;' + NL +
    '  S := Edit2.Text;' + NL +
    '  FDQuery1.Filter := S;' + NL),
    'ganzer Ausdruck aus Eingabe, client: bewusstes Feature (E4)');
end;

procedure TTestDataSetFilterInjectionNeg.CommentAndMessage_NoFinding;
begin
  AssertNone(FormSrc('', '',
    '  // FDQuery1.Filter := ''x = '' + Edit1.Text;' + NL +
    '  ShowMessage(''FDQuery1.Filter := '' + Edit1.Text);' + NL),
    'Kommentar und Meldungstext sind kein Code');
end;

procedure TTestDataSetFilterInjectionNeg.FilteredAlone_NoFinding;
begin
  AssertNone(FormSrc('', '',
    '  FDQuery1.Filtered := True;' + NL +
    '  FDQuery1.FilterOptions := [foCaseInsensitive];' + NL),
    'Filtered/FilterOptions sind keine Senke');
end;

procedure TTestDataSetFilterInjectionNeg.WithBlock_KnownFalseNegative;
begin
  // Bewusstes Falsch-Negativ (Konzept 3.5): ohne Empfaenger kein Beweis.
  AssertNone(FormSrc('', '',
    '  with FDQuery1 do' + NL +
    '    Filter := ''Name = '''''' + Edit1.Text + '''''''';' + NL),
    'with-Block bleibt stumm');
end;

procedure TTestDataSetFilterInjectionNeg.ForeignDeclaredClass_NoFinding;
begin
  AssertNone(FormSrc('    FCfg: TReportConfig;' + NL, '',
    '  FCfg.Filter := ''Name = '' + Edit1.Text;' + NL),
    'deklariert mit fremder Klasse, ohne Filtered-Indiz');
end;

procedure TTestDataSetFilterInjectionNeg.NoFilterDataSets_NoFinding;
const
  CLASSES: array[0..3] of string = ('TSQLDataSet', 'TSQLTable',
    'TCustomSQLDataSet', 'TMemDataset');
var
  C : string;
begin
  // Review 2026-12-16: dbExpress ist unidirektional - 'Filter :=' wirft
  // dort immer (Data.DB CheckBiDirectional); FPC-TMemDataset verwirft den
  // Text. Kein Filterausdruck, kein SCA218 - auch nicht ueber das
  // Filtered-Indiz.
  for C in CLASSES do
  begin
    AssertNone(FormSrc('    DS: ' + C + ';' + NL, '',
      '  DS.Filter := ''Ort = '''''' + Edit1.Text + '''''''';' + NL),
      C + ' hat keinen Filter');
    AssertNone(FormSrc('    DS: ' + C + ';' + NL, '',
      '  DS.Filter := ''Ort = '''''' + Edit1.Text + '''''''';' + NL +
      '  DS.Filtered := True;' + NL),
      C + ' hat keinen Filter, auch mit Filtered');
  end;
end;

procedure TTestDataSetFilterInjectionNeg.SqlQuery_DelphiDialect_NoFinding;
var
  Alt : TSourceDialect;
begin
  // E1 (Nico 2026-12-16): im Delphi-Dialekt ist TSQLQuery die dbExpress-
  // Klasse - unidirektional, 'Filter :=' wirft. Kein SCA218, auch nicht
  // ueber das Filtered-Indiz und nicht fuer einen Nachfahren in der Unit.
  // Explizit dlDelphi (globaler View-State), danach zurueck.
  Alt := TStaticFiles.ScanDialect;
  TStaticFiles.ScanDialect := dlDelphi;
  try
    AssertNone(FormSrc('    Q: TSQLQuery;' + NL, '',
      '  Q.Filter := ''Ort = '''''' + Edit1.Text + '''''''';' + NL),
      'TSQLQuery im Delphi-Dialekt');
    AssertNone(FormSrc('    Q: TSQLQuery;' + NL, '',
      '  Q.Filter := ''Ort = '''''' + Edit1.Text + '''''''';' + NL +
      '  Q.Filtered := True;' + NL),
      'TSQLQuery im Delphi-Dialekt, auch mit Filtered');
    AssertNone(
      'unit t;' + NL +
      'interface' + NL +
      'type' + NL +
      '  TKundenQuery = class(TSQLQuery)' + NL +
      '  end;' + NL +
      '  TForm1 = class(TForm)' + NL +
      '    Q: TKundenQuery;' + NL +
      '    Edit1: TEdit;' + NL +
      '    procedure Run;' + NL +
      '  end;' + NL +
      'implementation' + NL +
      'procedure TForm1.Run;' + NL +
      'begin' + NL +
      '  Q.Filter := ''Ort = '''''' + Edit1.Text + '''''''';' + NL +
      '  Q.Filtered := True;' + NL +
      'end;' + NL +
      'end.',
      'Nachfahre von TSQLQuery im Delphi-Dialekt');
  finally
    TStaticFiles.ScanDialect := Alt;
  end;
end;

procedure TTestDataSetFilterInjectionNeg.IntFormatMask_NoFinding;
begin
  AssertNone(FormSrc('', 'var' + NL + '  N: Integer;' + NL,
    '  FDQuery1.Filter := Format(''ID = %d'', [N]);' + NL),
    'Format nur mit Zahl-Platzhaltern');
end;

procedure TTestDataSetFilterInjectionNeg.FieldNamePosition_NoFinding;
begin
  // Nico 2026-12-11 (JVCL-Fund im Korpus): steht der Operand nur an der
  // Stelle eines Feldnamens, meldet SCA218 nicht.
  AssertNone(FormSrc('', '',
    '  FDQuery1.Filter := Edit1.Text + '' = '' + QuotedStr(''A'');' + NL),
    'Feldname vor =, Wert maskiert');
  AssertNone(FormSrc('', '',
    '  FDQuery1.Filter := ''['' + Edit1.Text + ''] = 1'';' + NL),
    'Feldname in eckigen Klammern');
  AssertNone(FormSrc('', '',
    '  FDQuery1.Filter := Edit1.Text + '' LIKE ''''A%'''''';' + NL),
    'Feldname vor LIKE');
end;

procedure TTestDataSetFilterInjection.SubFilterBeforeAnd_StillReported;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  Hit : TLeakFinding;
begin
  // Gegenprobe zur Feldnamen-Ausnahme: ohne Vergleich danach ist der
  // Operand ein Teilfilter und bleibt ein Fund.
  Src := FormSrc('', '', '  FDQuery1.Filter := Edit1.Text + '' AND Active = 1'';' + NL);
  F := Analyze(Src);
  try
    AssertOne(F, Src, 'FDQuery1.Filter', Hit);
  finally
    F.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestDataSetFilterInjection);
  TDUnitX.RegisterTestFixture(TTestDataSetFilterInjectionNeg);

end.
