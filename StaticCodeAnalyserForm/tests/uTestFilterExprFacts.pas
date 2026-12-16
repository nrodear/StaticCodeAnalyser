unit uTestFilterExprFacts;

// Tests fuer die Textlogik der Regel SCA218 DataSetFilterInjection
// (uFilterExprFacts). Laeuft unter Delphi UND im FPC-Pruefstand
// (SCA.SharedUI/tools/run_fpc_pure.sh uFilterExprFacts): eine Fixture, nur
// einfache [Test]-Methoden, kein Setup/TearDown. Die Pascal-Literale der
// Eingaben sind Quelltext-Ausschnitte, wie sie im AST stehen.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestFilterExprFacts = class
  public
    [Test] procedure Split_TopLevelPlusOnly;
    [Test] procedure Decode_QuotesAndCharCodes;
    [Test] procedure Decode_ChrCall_IsLiteral;
    [Test] procedure Decode_Identifier_IsNoLiteral;
    [Test] procedure Quote_OddApostrophes_Inside;
    [Test] procedure Operator_BeforeQuotedOperand;
    [Test] procedure FieldNamePosition_OnlyBeforeComparison;
    [Test] procedure Operator_BareAndIn;
    [Test] procedure Grammar_OutsideStringsOnly;
    [Test] procedure Dialog_PipeOrMask;
    [Test] procedure Classes_DataSetServerDialog;
    [Test] procedure Producers_SafeCalls;
    [Test] procedure Producers_AnsiQuotedStrNeedsApostrophe;
    [Test] procedure Helper_QuotedStringAndNumericToString;
    [Test] procedure Receiver_FilterAndIndicators;
    [Test] procedure Format_SplitAndTextPlaceholders;
    [Test] procedure UserInput_Tokens;
  end;

implementation

uses
  System.SysUtils, uFilterExprFacts;

procedure TTestFilterExprFacts.Split_TopLevelPlusOnly;
var
  T: TArray<string>;
begin
  T := TFilterExprFacts.SplitConcat(
    '''A+B'' + Edit1.Text + F(x + y) + A[i + 1]');
  Assert.AreEqual<Integer>(4, Length(T), 'vier Terme');
  Assert.AreEqual('''A+B''', T[0], 'Plus im Literal trennt nicht');
  Assert.AreEqual('Edit1.Text', T[1], 'Term 2');
  Assert.AreEqual('F(x + y)', T[2], 'Plus in Klammern trennt nicht');
  Assert.AreEqual('A[i + 1]', T[3], 'Plus im Index trennt nicht');
end;

procedure TTestFilterExprFacts.Decode_QuotesAndCharCodes;
var
  D: string;
begin
  Assert.IsTrue(TFilterExprFacts.TryDecodeLiteral('''Name = ''''''', D), 'Literal');
  Assert.AreEqual('Name = ''', D, 'verdoppeltes Apostroph');
  Assert.IsTrue(TFilterExprFacts.TryDecodeLiteral('#39', D), '#39');
  Assert.AreEqual('''', D, '#39 ist ein Apostroph');
  Assert.IsTrue(TFilterExprFacts.TryDecodeLiteral('''x''#39''y''', D), 'gemischt');
  Assert.AreEqual('x''y', D, 'Literal + #39 + Literal');
  Assert.IsTrue(TFilterExprFacts.TryDecodeLiteral('#$27', D), 'hex');
  Assert.AreEqual('''', D, '#$27 ist ein Apostroph');
end;

procedure TTestFilterExprFacts.Decode_ChrCall_IsLiteral;
var
  D: string;
begin
  Assert.IsTrue(TFilterExprFacts.TryDecodeLiteral('Chr(39)', D), 'Chr(39)');
  Assert.AreEqual('''', D, 'Chr(39)');
  Assert.IsTrue(TFilterExprFacts.TryDecodeLiteral('char( 39 )', D), 'Char(39)');
  Assert.IsFalse(TFilterExprFacts.TryDecodeLiteral('Chr(N)', D), 'Chr(Variable)');
end;

procedure TTestFilterExprFacts.Decode_Identifier_IsNoLiteral;
var
  D: string;
begin
  Assert.IsFalse(TFilterExprFacts.TryDecodeLiteral('Edit1.Text', D), 'Bezeichner');
  Assert.IsFalse(TFilterExprFacts.TryDecodeLiteral('''offen', D), 'offenes Literal');
  Assert.IsFalse(TFilterExprFacts.TryDecodeLiteral('', D), 'leer');
end;

procedure TTestFilterExprFacts.Quote_OddApostrophes_Inside;
begin
  Assert.IsTrue(TFilterExprFacts.InsideFilterQuote('Name = '''), 'offenes Quote');
  Assert.IsFalse(TFilterExprFacts.InsideFilterQuote('Name = ''a'' AND ID = '), 'geschlossen');
  Assert.IsFalse(TFilterExprFacts.InsideFilterQuote('ID = '), 'kein Quote');
end;

procedure TTestFilterExprFacts.FieldNamePosition_OnlyBeforeComparison;
begin
  // Feldname: kein Operator davor, Vergleich danach - oder in [..] / "..".
  Assert.IsTrue(TFilterExprFacts.AtFieldNamePosition('', ' = '), 'X + '' = ''');
  Assert.IsTrue(TFilterExprFacts.AtFieldNamePosition('A = 1 AND ', ' LIKE ''x%'''), 'nach AND, vor LIKE');
  Assert.IsTrue(TFilterExprFacts.AtFieldNamePosition('', ' NOT IN (1,2)'), 'NOT IN');
  Assert.IsTrue(TFilterExprFacts.AtFieldNamePosition('', ' IS NULL'), 'IS NULL');
  Assert.IsTrue(TFilterExprFacts.AtFieldNamePosition('[', '] = 1'), 'in eckigen Klammern');
  Assert.IsTrue(TFilterExprFacts.AtFieldNamePosition('"', '" = 1'), 'in doppelten Quotes');
  // Wert oder Teilfilter: bleibt ein Fund.
  Assert.IsFalse(TFilterExprFacts.AtFieldNamePosition('ID = ', ''), 'Wert nach =');
  Assert.IsFalse(TFilterExprFacts.AtFieldNamePosition('Name = ''', ''''), 'Wert im Quote');
  Assert.IsFalse(TFilterExprFacts.AtFieldNamePosition('', ' AND Active = 1'), 'Teilfilter vorn');
  Assert.IsFalse(TFilterExprFacts.AtFieldNamePosition('', ''), 'ganzer Filter');
  Assert.IsFalse(TFilterExprFacts.AtFieldNamePosition('Name = ''[', '] '''), '[ im Filter-String');
end;

procedure TTestFilterExprFacts.Operator_BeforeQuotedOperand;
begin
  Assert.AreEqual('=', TFilterExprFacts.OperatorBefore('Name = '''), '=');
  Assert.AreEqual('like', TFilterExprFacts.OperatorBefore('Name LIKE ''%'), 'LIKE mit Wildcard');
  Assert.AreEqual('<>', TFilterExprFacts.OperatorBefore('Ort<>'''), '<>');
  Assert.AreEqual('>=', TFilterExprFacts.OperatorBefore('Datum >= '''), '>=');
end;

procedure TTestFilterExprFacts.Operator_BareAndIn;
begin
  Assert.AreEqual('=', TFilterExprFacts.OperatorBefore('ID = '), 'nackt');
  Assert.AreEqual('in', TFilterExprFacts.OperatorBefore('ID IN ('), 'IN (');
  Assert.AreEqual('<', TFilterExprFacts.OperatorBefore('Menge < '), '<');
  Assert.AreEqual('', TFilterExprFacts.OperatorBefore('['), 'Bezeichner-Position');
  Assert.AreEqual('', TFilterExprFacts.OperatorBefore(''), 'leer');
end;

procedure TTestFilterExprFacts.Grammar_OutsideStringsOnly;
begin
  Assert.IsTrue(TFilterExprFacts.HasFilterGrammar('Name = ''' + FILTER_OPERAND_MARK + ''''), '=');
  Assert.IsTrue(TFilterExprFacts.HasFilterGrammar('Name LIKE ''x%'''), 'LIKE');
  Assert.IsTrue(TFilterExprFacts.HasFilterGrammar('ID IN (1,2)'), 'IN');
  Assert.IsFalse(TFilterExprFacts.HasFilterGrammar('''a=b'''), 'nur im Filter-String');
  Assert.IsFalse(TFilterExprFacts.HasFilterGrammar('Bilder ' + FILTER_OPERAND_MARK), 'ohne Operator');
end;

procedure TTestFilterExprFacts.Dialog_PipeOrMask;
begin
  Assert.IsTrue(TFilterExprFacts.LooksLikeDialogFilter('Bilder|*.png'), 'Pipe');
  Assert.IsTrue(TFilterExprFacts.LooksLikeDialogFilter('*.txt;' + FILTER_OPERAND_MARK), 'Maske');
  Assert.IsFalse(TFilterExprFacts.LooksLikeDialogFilter('Name = '''), 'Filterausdruck');
end;

procedure TTestFilterExprFacts.Classes_DataSetServerDialog;
begin
  Assert.IsTrue(TFilterClassFacts.IsFilterDataSetClass('TFDMemTable'), 'TFDMemTable');
  Assert.IsTrue(TFilterClassFacts.IsFilterDataSetClass('FireDAC.Comp.Client.TFDQuery'), 'qualifiziert');
  Assert.IsTrue(TFilterClassFacts.IsFilterDataSetClass('ttable'), 'BDE, Gross/klein egal');
  Assert.IsFalse(TFilterClassFacts.IsFilterDataSetClass('TFDCommand'), 'Command hat keinen Filter');
  // Review 2026-12-16: dbExpress ist unidirektional (Filter := wirft),
  // FPC-TMemDataset verwirft den Filtertext - keine Filter-Datasets.
  Assert.IsFalse(TFilterClassFacts.IsFilterDataSetClass('TSQLDataSet'), 'dbExpress TSQLDataSet');
  Assert.IsFalse(TFilterClassFacts.IsFilterDataSetClass('TSQLTable'), 'dbExpress TSQLTable');
  Assert.IsFalse(TFilterClassFacts.IsFilterDataSetClass('TCustomSQLDataSet'), 'dbExpress Basis');
  Assert.IsFalse(TFilterClassFacts.IsFilterDataSetClass('TMemDataset'), 'FPC TMemDataset');
  Assert.IsTrue(TFilterClassFacts.IsNoFilterClass('Data.SqlExpr.TSQLDataSet'), 'kein Filter, qualifiziert');
  Assert.IsTrue(TFilterClassFacts.IsNoFilterClass('tmemdataset'), 'kein Filter, Gross/klein egal');
  Assert.IsFalse(TFilterClassFacts.IsNoFilterClass('TFDQuery'), 'TFDQuery hat einen Filter');
  Assert.IsFalse(TFilterClassFacts.IsNoFilterClass('TSQLQuery'), 'TSQLQuery bleibt (FPC SQLDB filtert lokal)');
  Assert.IsTrue(TFilterClassFacts.IsFilterDataSetClass('TSQLQuery'), 'TSQLQuery bleibt Filter-Dataset');
  // E1 (Nico 2026-12-16): TSQLQuery filtert nur unter FPC - den Dialekt
  // wertet der Detektor aus, diese Unit nennt nur die Klasse.
  Assert.IsTrue(TFilterClassFacts.IsFpcOnlyFilterClass('TSQLQuery'), 'TSQLQuery nur FPC');
  Assert.IsTrue(TFilterClassFacts.IsFpcOnlyFilterClass('sqldb.TSQLQuery'), 'qualifiziert');
  Assert.IsFalse(TFilterClassFacts.IsFpcOnlyFilterClass('TBufDataset'), 'TBufDataset gibt es nur in FPC');
  Assert.IsFalse(TFilterClassFacts.IsFpcOnlyFilterClass('TFDQuery'), 'TFDQuery nicht');
  Assert.IsTrue(TFilterClassFacts.IsFilterDataSetClass('TBufDataset'), 'FPC TBufDataset');
  Assert.IsTrue(TFilterClassFacts.IsServerFilterClass('TFDTable'), 'TFDTable = server');
  Assert.IsFalse(TFilterClassFacts.IsServerFilterClass('TIBTable'), 'TIBTable unbelegt -> client (E9)');
  Assert.IsTrue(TFilterClassFacts.IsDialogFilterClass('TOpenDialog'), 'Dialog');
  Assert.IsTrue(TFilterClassFacts.IsDialogFilterClass('TFilterComboBox'), 'FilterComboBox');
end;

procedure TTestFilterExprFacts.Producers_SafeCalls;
begin
  Assert.IsTrue(TFilterExprFacts.IsFilterSafeProducer('quotedstr(edit1.text)'), 'QuotedStr');
  Assert.IsTrue(TFilterExprFacts.IsFilterSafeProducer('quotedstr(''%'' + edit1.text + ''%'')'), 'QuotedStr LIKE (E6)');
  Assert.IsTrue(TFilterExprFacts.IsFilterSafeProducer('inttostr(strtoint(edit1.text))'), 'IntToStr');
  Assert.IsTrue(TFilterExprFacts.IsFilterSafeProducer('floattostr (x)'), 'FloatToStr mit Leerraum');
  Assert.IsTrue(TFilterExprFacts.IsFilterSafeProducer('datetostr(d)'), 'DateToStr');
  Assert.IsFalse(TFilterExprFacts.IsFilterSafeProducer('quotedstr(a) + b'), 'Aufruf ist nicht der ganze Term');
  Assert.IsFalse(TFilterExprFacts.IsFilterSafeProducer('trim(edit1.text)'), 'Trim maskiert nicht');
end;

procedure TTestFilterExprFacts.Producers_AnsiQuotedStrNeedsApostrophe;
begin
  Assert.IsTrue(TFilterExprFacts.IsFilterSafeProducer('ansiquotedstr(x, '''''''')'), 'Apostroph');
  Assert.IsFalse(TFilterExprFacts.IsFilterSafeProducer('ansiquotedstr(x, ''"'')'), 'Doppelquote maskiert kein Apostroph');
end;

procedure TTestFilterExprFacts.Helper_QuotedStringAndNumericToString;
begin
  Assert.IsTrue(TFilterExprFacts.IsQuotedStringHelper('edit1.text.quotedstring'), 'QuotedString');
  Assert.IsTrue(TFilterExprFacts.IsQuotedStringHelper('s.quotedstring('''''''')'), 'QuotedString('''''''')');
  Assert.IsFalse(TFilterExprFacts.IsQuotedStringHelper('s.quotedstring(''"'')'), 'anderes Quote');
  Assert.IsTrue(TFilterExprFacts.IsNumericToString('strtoint(edit1.text).tostring'), 'StrToInt(..).ToString');
  Assert.IsFalse(TFilterExprFacts.IsNumericToString('edit1.text.tostring'), 'String.ToString');
end;

procedure TTestFilterExprFacts.Receiver_FilterAndIndicators;
var
  R: string;
begin
  Assert.IsTrue(TFilterExprFacts.TryFilterReceiver('FDQuery1.Filter', R), '.Filter');
  Assert.AreEqual('FDQuery1', R, 'Empfaenger wie geschrieben');
  Assert.IsTrue(TFilterExprFacts.TryFilterReceiver('Self.DM.qry.FILTER', R), 'Self, Grossschreibung');
  Assert.AreEqual('DM.qry', R, 'Self entfernt');
  Assert.IsTrue(TFilterExprFacts.TryFilterReceiver('Filter', R), 'bares Filter');
  Assert.AreEqual('', R, 'bares Filter ohne Empfaenger');
  Assert.IsFalse(TFilterExprFacts.TryFilterReceiver('Q.Filtered', R), 'Filtered ist keine Senke');
  Assert.IsFalse(TFilterExprFacts.TryFilterReceiver('Q.FilterSQL', R), 'FilterSQL laeuft ueber SCA003');
  Assert.IsTrue(TFilterExprFacts.TryIndicatorReceiver('DM.qryKunden.Filtered', R), 'Filtered');
  Assert.AreEqual('dm.qrykunden', R, 'klein');
  Assert.IsTrue(TFilterExprFacts.TryIndicatorReceiver('Q.OnFilterRecord', R), 'OnFilterRecord');
  Assert.IsFalse(TFilterExprFacts.TryIndicatorReceiver('Q.Filter', R), 'Filter ist kein Indiz');
end;

procedure TTestFilterExprFacts.Format_SplitAndTextPlaceholders;
var
  Mask: string;
  Elems: TArray<string>;
  Idx, Pos_: TArray<Integer>;
begin
  Assert.IsTrue(TFilterExprFacts.TrySplitFormat(
    'Format(''Name = ''''%s'''' AND ID = %d'', [Edit1.Text, LId])', Mask, Elems), 'Format');
  Assert.AreEqual('''Name = ''''%s'''' AND ID = %d''', Mask, 'Maske im Original');
  Assert.AreEqual<Integer>(2, Length(Elems), 'zwei Elemente');
  Assert.AreEqual('Edit1.Text', Elems[0], 'Element 1');
  Assert.IsFalse(TFilterExprFacts.TrySplitFormat('FormatFloat(''0.00'', X)', Mask, Elems), 'FormatFloat');
  TFilterExprFacts.TextPlaceholders('Name = ''%s'' AND ID = %d AND B = ''%1:s''', Idx, Pos_);
  Assert.AreEqual<Integer>(2, Length(Idx), 'nur Text-Platzhalter');
  Assert.AreEqual<Integer>(0, Idx[0], 'erstes %s');
  Assert.AreEqual<Integer>(9, Pos_[0], 'Position in der Maske');
  Assert.AreEqual<Integer>(1, Idx[1], '%1:s');
  TFilterExprFacts.TextPlaceholders('100%% = %d', Idx, Pos_);
  Assert.AreEqual<Integer>(0, Length(Idx), '%% und %d tragen keinen Text');
end;

procedure TTestFilterExprFacts.UserInput_Tokens;
begin
  Assert.IsTrue(TFilterExprFacts.HasUserInputToken('edit1.text'), '.Text');
  Assert.IsTrue(TFilterExprFacts.HasUserInputToken('request.params.values[''m'']'), 'Request');
  Assert.IsFalse(TFilterExprFacts.HasUserInputToken('aname'), 'Parameter ohne Token');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestFilterExprFacts);

end.
