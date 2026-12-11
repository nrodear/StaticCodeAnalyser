unit uTestRdxFilterTemplate;

// Editorhilfe SCA218 DataSetFilterInjection, die Vorlagen (uRdxFilterTemplate,
// Konzept_FilterInjection Kapitel 5.2-5.4 und 6.2) - nur Text, ohne Parser
// und Detektor: OnFilterRecord fuer =, LIKE 'x%', '%x%', AND-Kette, Feldname
// in [..], typisierter Vergleich (IntToStr), Format-Form, Server-Variante;
// Funktion und Variable abgelehnt; SQL-Vorlage mit 'WHERE' ueber
// BuildSqlTemplate, nicht fuer Speichertabellen; Reihenfolge der Eintraege
// (Server: SQL zuerst); Locate nur bei einer einzelnen Gleichheit.
// Laeuft auch im FPC-Pruefstand (build.sh). Die Kommentarzeilen der
// Vorlagen stehen in der Sprache des Laufs - die Erwartung baut sie mit _().

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestRdxFilterTemplate = class
  public
    [Test] procedure FilterRecord_Equal_FullText;
    [Test] procedure FilterRecord_LikeStarts;
    [Test] procedure FilterRecord_LikeContains_Wildcard;
    [Test] procedure FilterRecord_AndChain;
    [Test] procedure FilterRecord_BracketField;
    [Test] procedure FilterRecord_Typed_IntToStr;
    [Test] procedure FilterRecord_Format;
    [Test] procedure FilterRecord_Server_LocalNote;
    [Test] procedure FilterRecord_Function_Refused;
    [Test] procedure FilterRecord_Var_Refused;
    [Test] procedure Sql_Where_WithParameter;
    [Test] procedure Sql_Like_WholeStringIsParameter;
    [Test] procedure Offers_MemTable_NoSql;
    [Test] procedure Offers_Order_ClientAndServer;
    [Test] procedure Locate_SingleEquality;
    [Test] procedure Locate_NotForChain;
  end;

implementation

uses
  System.SysUtils, System.Classes,
  uFixArgs, uRdxCodeMap, uRdxText, uRdxFilterTemplate,
  uTestRdxTextKit;   // Join, NewMap, LineOf

// Eine Methode TForm1.Run mit der Zeile ALine.
function InMethod(const ALine: string): string;
begin
  Result := Join(['unit u;', 'interface', 'implementation',
    'procedure TForm1.Run;', 'begin', ALine, 'end;', 'end.']);
end;

function Req(const ASource, AType, AExpr, AForm, AVariant: string): TRdxFilterRequest;
begin
  Result := Default(TRdxFilterRequest);
  Result.Line := LineOf(ASource, '.Filter');
  Result.Args.Put(FA_NAME, 'FDQuery1');
  Result.Args.Put(FA_TYPE, AType);
  Result.Args.Put(FA_EXPR, AExpr);
  Result.Args.Put(FA_FORM, AForm);
  Result.Variant := AVariant;
end;

function RecordOf(const ALine: string; const AVariant: string = 'client';
  const AForm: string = 'quoted'): TRdxFilterOffer;
var
  Src : string;
  Map : TRdxCodeMap;
begin
  Src := InMethod(ALine);
  Map := NewMap(Src);
  try
    Result := TRdxFilterTemplate.FilterRecord(Map,
      Req(Src, 'TFDQuery', '', AForm, AVariant));
  finally
    Map.Free;
  end;
end;

function SqlOf(const ALine: string): TRdxFilterOffer;
var
  Src : string;
  Map : TRdxCodeMap;
begin
  Src := InMethod(ALine);
  Map := NewMap(Src);
  try
    Result := TRdxFilterTemplate.SqlCondition(Map,
      Req(Src, 'TFDQuery', '', 'quoted', 'client'));
  finally
    Map.Free;
  end;
end;

function OffersOf(const ALine, AType, AVariant: string): TRdxFilterOffers;
var
  Src : string;
  Map : TRdxCodeMap;
begin
  Src := InMethod(ALine);
  Map := NewMap(Src);
  try
    Result := TRdxFilterTemplate.Offers(Map,
      Req(Src, AType, '', 'quoted', AVariant));
  finally
    Map.Free;
  end;
end;

// Die Zeile 'Accept := ..;' der Vorlage.
function AcceptOf(const AOffer: TRdxFilterOffer): string;
var
  SL : TStringList;
  i  : Integer;
begin
  Result := '';
  SL := TStringList.Create;
  try
    SL.Text := AOffer.Template;
    for i := 0 to SL.Count - 1 do
      if Pos('Accept := ', SL[i]) > 0 then
        Exit(Trim(SL[i]));
  finally
    SL.Free;
  end;
end;

procedure AssertHas(const AText, APart: string);
begin
  Assert.IsTrue(Pos(APart, AText) > 0, APart + ' fehlt in:' + sLineBreak + AText);
end;

{ TTestRdxFilterTemplate }

procedure TTestRdxFilterTemplate.FilterRecord_Equal_FullText;
var
  O : TRdxFilterOffer;
begin
  O := RecordOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';');
  Assert.IsTrue(O.Ok, O.Reason);
  Assert.AreEqual(
    '// 1) ' + _(T_FT_FIELDS) + sLineBreak +
    '//      FFilterName: string;' + sLineBreak +
    '// 2) ' + _(T_FT_EVENT, ['FDQuery1']) + sLineBreak +
    'procedure TForm1.FDQuery1FilterRecord(DataSet: TDataSet; var Accept: Boolean);' + sLineBreak +
    'begin' + sLineBreak +
    '  Accept := DataSet.FieldByName(''Name'').AsString = FFilterName;' + sLineBreak +
    'end;' + sLineBreak +
    '// 3) ' + _(T_FT_INSTEAD) + sLineBreak +
    '  FFilterName := Edit1.Text;' + sLineBreak +
    '  FDQuery1.Filter := '''';' + sLineBreak +
    '  FDQuery1.Filtered := False;' + sLineBreak +
    '  FDQuery1.Filtered := True;   // ' + _(T_FT_REFILTER),
    O.Template);
  Assert.AreEqual(_(H_FT_TEMPLATE), O.Hint);
end;

procedure TTestRdxFilterTemplate.FilterRecord_LikeStarts;
var
  O : TRdxFilterOffer;
begin
  O := RecordOf('  FDQuery1.Filter := ''Name LIKE '''''' + Edit1.Text + ''%'''''';');
  Assert.IsTrue(O.Ok, O.Reason);
  Assert.AreEqual('Accept := StartsText(FFilterName, '
    + 'DataSet.FieldByName(''Name'').AsString);', AcceptOf(O));
  AssertHas(O.Template, 'uses System.StrUtils');
  // Mit '*' als Wildcard ebenso.
  O := RecordOf('  FDQuery1.Filter := ''Name LIKE '''''' + Edit1.Text + ''*'''''';');
  Assert.AreEqual('Accept := StartsText(FFilterName, '
    + 'DataSet.FieldByName(''Name'').AsString);', AcceptOf(O));
end;

procedure TTestRdxFilterTemplate.FilterRecord_LikeContains_Wildcard;
var
  O : TRdxFilterOffer;
begin
  O := RecordOf('  FDQuery1.Filter := ''Name LIKE ''''%'' + Edit1.Text + ''%'''''';');
  Assert.IsTrue(O.Ok, O.Reason);
  Assert.AreEqual('Accept := ContainsText(DataSet.FieldByName(''Name'').AsString, '
    + 'FFilterName);', AcceptOf(O));
  O := RecordOf('  FDQuery1.Filter := ''Name LIKE ''''%'' + Edit1.Text + '''''''';');
  Assert.AreEqual('Accept := EndsText(FFilterName, '
    + 'DataSet.FieldByName(''Name'').AsString);', AcceptOf(O));
  // Ein Wildcard mitten im Muster: keine Vorlage.
  O := RecordOf('  FDQuery1.Filter := ''Name LIKE ''''A%B'' + Edit1.Text + '''''''';');
  Assert.IsFalse(O.Ok);
  Assert.AreEqual(_(R_FT_WILDCARD), O.Reason);
end;

procedure TTestRdxFilterTemplate.FilterRecord_AndChain;
var
  O : TRdxFilterOffer;
begin
  O := RecordOf('  FDQuery1.Filter := ''Name = '''''' + A + '''''' AND City <> '''''' + B + '''''' OR Active = 1'';');
  Assert.IsTrue(O.Ok, O.Reason);
  // AND bindet staerker als OR - die Vorlage klammert es ausdruecklich.
  Assert.AreEqual('Accept := ((DataSet.FieldByName(''Name'').AsString = FFilterName) '
    + 'and (DataSet.FieldByName(''City'').AsString <> FFilterCity)) '
    + 'or (DataSet.FieldByName(''Active'').AsInteger = 1);', AcceptOf(O));
  AssertHas(O.Template, '  FFilterName := A;');
  AssertHas(O.Template, '  FFilterCity := B;');
end;

procedure TTestRdxFilterTemplate.FilterRecord_BracketField;
var
  O : TRdxFilterOffer;
begin
  O := RecordOf('  FDQuery1.Filter := ''[Last Name] = '''''' + X + '''''''';');
  Assert.IsTrue(O.Ok, O.Reason);
  Assert.AreEqual('Accept := DataSet.FieldByName(''Last Name'').AsString = '
    + 'FFilterLastName;', AcceptOf(O));
  O := RecordOf('  FDQuery1.Filter := ''"Name" = '''''' + X + '''''''';');
  Assert.AreEqual('Accept := DataSet.FieldByName(''Name'').AsString = '
    + 'FFilterName;', AcceptOf(O));
end;

procedure TTestRdxFilterTemplate.FilterRecord_Typed_IntToStr;
var
  O : TRdxFilterOffer;
begin
  O := RecordOf('  FDQuery1.Filter := ''ID > '' + IntToStr(N);', 'client', 'bare');
  Assert.IsTrue(O.Ok, O.Reason);
  Assert.AreEqual('Accept := DataSet.FieldByName(''ID'').AsInteger > FFilterID;',
    AcceptOf(O));
  AssertHas(O.Template, '//      FFilterID: Integer;');
  AssertHas(O.Template, '  FFilterID := N;');
  // Ohne verratenen Typ: Text-Vergleich mit Hinweis.
  O := RecordOf('  FDQuery1.Filter := ''ID > '' + Edit1.Text;', 'client', 'bare');
  Assert.AreEqual('Accept := DataSet.FieldByName(''ID'').AsString > FFilterID;',
    AcceptOf(O));
  AssertHas(O.Template, '  // ' + _(T_FT_TEXT_COMPARE));
end;

procedure TTestRdxFilterTemplate.FilterRecord_Format;
var
  O : TRdxFilterOffer;
begin
  O := RecordOf('  FDQuery1.Filter := Format(''Name = ''''%s'''' AND ID = %d'', [Edit1.Text, N]);',
    'client', 'format');
  Assert.IsTrue(O.Ok, O.Reason);
  Assert.AreEqual('Accept := (DataSet.FieldByName(''Name'').AsString = FFilterName) '
    + 'and (DataSet.FieldByName(''ID'').AsInteger = FFilterID);', AcceptOf(O));
end;

procedure TTestRdxFilterTemplate.FilterRecord_Server_LocalNote;
var
  O : TRdxFilterOffer;
begin
  O := RecordOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';',
    'server');
  Assert.IsTrue(O.Ok, O.Reason);
  Assert.IsTrue(Pos('// ' + _(T_FT_LOCAL, ['FDQuery1']), O.Template) = 1,
    O.Template);
  Assert.AreEqual(_(H_FT_LOCAL), O.Hint);
end;

procedure TTestRdxFilterTemplate.FilterRecord_Function_Refused;
var
  O : TRdxFilterOffer;
begin
  O := RecordOf('  FDQuery1.Filter := ''UPPER(Name) = '''''' + X + '''''''';');
  Assert.IsFalse(O.Ok);
  Assert.AreEqual(_(R_FT_FUNCTION, ['UPPER(..)']), O.Reason);
  Assert.AreEqual('', O.Template);
  O := RecordOf('  FDQuery1.Filter := ''ID IN ('' + X + '')'';', 'client', 'bare');
  Assert.AreEqual(_(R_FT_IN), O.Reason);
end;

procedure TTestRdxFilterTemplate.FilterRecord_Var_Refused;
var
  Src : string;
  Map : TRdxCodeMap;
  O   : TRdxFilterOffer;
begin
  Src := InMethod('  FDQuery1.Filter := S;');
  Map := NewMap(Src);
  try
    O := TRdxFilterTemplate.FilterRecord(Map,
      Req(Src, 'TFDQuery', 'S', 'var', 'client'));
  finally
    Map.Free;
  end;
  Assert.IsFalse(O.Ok);
  Assert.AreEqual(_(R_FT_VAR, ['S']), O.Reason);
end;

procedure TTestRdxFilterTemplate.Sql_Where_WithParameter;
var
  O : TRdxFilterOffer;
begin
  O := SqlOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';');
  Assert.IsTrue(O.Ok, O.Reason);
  Assert.AreEqual(
    '// ' + _(T_FT_SQL_HEAD, ['FDQuery1']) + sLineBreak +
    '  FDQuery1.SQL.Add(''WHERE Name = :Edit1Text'');' + sLineBreak +
    '  FDQuery1.ParamByName(''Edit1Text'').Value := Edit1.Text;' + sLineBreak +
    '  FDQuery1.Filtered := False;' + sLineBreak +
    '  FDQuery1.Open;   // ' + _(T_FT_SQL_OPEN),
    O.Template);
  Assert.IsTrue(O.Hint <> '', 'Hinweis');
end;

procedure TTestRdxFilterTemplate.Sql_Like_WholeStringIsParameter;
var
  O : TRdxFilterOffer;
begin
  O := SqlOf('  FDQuery1.Filter := ''Name LIKE ''''%'' + Edit1.Text + ''%'''''';');
  Assert.IsTrue(O.Ok, O.Reason);
  AssertHas(O.Template, 'FDQuery1.SQL.Add(''WHERE Name LIKE :Edit1Text'');');
  AssertHas(O.Template, '.Value := ''%'' + Edit1.Text + ''%'';');
end;

procedure TTestRdxFilterTemplate.Offers_MemTable_NoSql;
var
  Offers : TRdxFilterOffers;
  O      : TRdxFilterOffer;
begin
  Offers := OffersOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';',
    'TFDMemTable', 'client');
  for O in Offers do
    Assert.IsFalse(O.Kind = fokSql, 'keine SQL-Vorlage fuer TFDMemTable');
  Offers := OffersOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';',
    'TClientDataSet', 'client');
  for O in Offers do
    Assert.IsFalse(O.Kind = fokSql, 'keine SQL-Vorlage fuer TClientDataSet');
  Assert.IsFalse(TRdxFilterTemplate.IsQueryType('TFDMemTable'));
  Assert.IsTrue(TRdxFilterTemplate.IsQueryType('TFDTable'));
  Assert.IsTrue(TRdxFilterTemplate.IsQueryType('TADOQuery'));
  Assert.IsTrue(TRdxFilterTemplate.IsQueryType(''));
end;

procedure TTestRdxFilterTemplate.Offers_Order_ClientAndServer;
var
  Offers : TRdxFilterOffers;
begin
  Offers := OffersOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';',
    'TFDQuery', 'client');
  Assert.AreEqual<Integer>(3, Length(Offers));
  Assert.IsTrue(Offers[0].Kind = fokFilterRecord, 'Client: OnFilterRecord zuerst');
  Assert.IsTrue(Offers[1].Kind = fokSql);
  Assert.IsTrue(Offers[2].Kind = fokLocate);
  Offers := OffersOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';',
    'TFDTable', 'server');
  Assert.AreEqual<Integer>(3, Length(Offers));
  Assert.IsTrue(Offers[0].Kind = fokSql, 'Server: SQL zuerst');
  Assert.IsTrue(Offers[1].Kind = fokFilterRecord);
  AssertHas(Offers[0].Template, '// ' + _(T_FT_SQL_TABLE, ['FDQuery1']));
end;

procedure TTestRdxFilterTemplate.Locate_SingleEquality;
var
  Offers : TRdxFilterOffers;
begin
  Offers := OffersOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';',
    'TFDQuery', 'client');
  Assert.IsTrue(Offers[High(Offers)].Kind = fokLocate);
  Assert.AreEqual(
    '// ' + _(T_FT_LOCATE_HEAD) + sLineBreak +
    '  FDQuery1.Locate(''Name'', Edit1.Text, []);' + sLineBreak +
    '// ' + _(T_FT_LOCATE_RANGE) + sLineBreak +
    '//   FDQuery1.IndexFieldNames := ''Name'';' + sLineBreak +
    '//   FDQuery1.SetRange([Edit1.Text], [Edit1.Text]);',
    Offers[High(Offers)].Template);
end;

procedure TTestRdxFilterTemplate.Locate_NotForChain;
var
  Offers : TRdxFilterOffers;
  O      : TRdxFilterOffer;
begin
  Offers := OffersOf('  FDQuery1.Filter := ''Name = '''''' + A + '''''' AND City = '''''' + B + '''''''';',
    'TFDQuery', 'client');
  for O in Offers do
    Assert.IsFalse(O.Kind = fokLocate, 'keine Locate-Vorlage bei AND');
  Offers := OffersOf('  FDQuery1.Filter := ''Name LIKE '''''' + A + ''%'''''';',
    'TFDQuery', 'client');
  for O in Offers do
    Assert.IsFalse(O.Kind = fokLocate, 'keine Locate-Vorlage bei LIKE');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestRdxFilterTemplate);

end.
