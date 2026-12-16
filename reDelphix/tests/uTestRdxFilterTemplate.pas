unit uTestRdxFilterTemplate;

// Editorhilfe SCA218 DataSetFilterInjection, die Vorlagen (uRdxFilterTemplate,
// Konzept_FilterInjection Kapitel 5.2-5.4 und 6.2) - nur Text, ohne Parser
// und Detektor: OnFilterRecord fuer =, LIKE 'x%', '%x%', AND-Kette, Feldname
// in [..], typisierter Vergleich (IntToStr), Format-Form, Server-Variante;
// Funktion und Variable abgelehnt; KEINE Vorlage mit SQL-Parameter (Review
// 2026-12-16: ein Filter kennt keine Parameter); Reihenfolge der Eintraege;
// Locate nur bei einer einzelnen Gleichheit, SetRange nur fuer Klassen, die
// es haben (FireDAC, TClientDataSet - nicht ADO, nicht unbekannt).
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
    [Test] procedure Offers_NoParameterTemplate;
    [Test] procedure Offers_Order_ClientAndServer;
    [Test] procedure Locate_SingleEquality;
    [Test] procedure Locate_SetRange_OnlyWhereItExists;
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
  // E5 (Nico 2026-12-16): StartsText ignoriert Gross/Klein, LIKE ohne
  // foCaseInsensitive nicht - die Vorlage sagt es ueber der Accept-Zeile.
  AssertHas(O.Template, '  // ' + _(T_FT_CASE) + sLineBreak + '  Accept := ');
  AssertHas(_(T_FT_CASE), 'StartsStr');
  // Ein reiner Gleichheitsvergleich braucht den Hinweis nicht.
  O := RecordOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';');
  Assert.IsFalse(Pos(_(T_FT_CASE), O.Template) > 0, 'kein Hinweis ohne StrUtils');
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

procedure TTestRdxFilterTemplate.Offers_NoParameterTemplate;
const
  LINE = '  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';';
  TYPES: array[0..6] of string = ('TFDQuery', 'TFDTable', 'TADOQuery',
    'TFDMemTable', 'TClientDataSet', 'TTable', '');
var
  Offers  : TRdxFilterOffers;
  O       : TRdxFilterOffer;
  T, Low  : string;
begin
  // Review 2026-12-16: TDataSet.Filter ist ein Text ohne Parameterkanal.
  // Keine Vorlage nennt einen Platzhalter ':Name', ParamByName oder SQL -
  // fuer keine Klasse und keine Variante.
  for T in TYPES do
  begin
    Offers := OffersOf(LINE, T, 'client');
    Assert.IsTrue(Length(Offers) >= 1, 'OnFilterRecord steht immer da: ' + T);
    for O in Offers do
    begin
      Assert.IsTrue(O.Kind in [fokFilterRecord, fokLocate], T);
      Low := LowerCase(O.Template);
      Assert.IsFalse(Pos('parambyname', Low) > 0, T + ': ' + O.Template);
      Assert.IsFalse(Pos('.sql.', Low) > 0, T + ': ' + O.Template);
      Assert.IsFalse(Pos(':edit1text', Low) > 0, T + ': ' + O.Template);
      Assert.IsFalse(Pos('.parameters', Low) > 0, T + ': ' + O.Template);
    end;
  end;
  Offers := OffersOf(LINE, 'TFDTable', 'server');
  for O in Offers do
    Assert.IsFalse(Pos('parambyname', LowerCase(O.Template)) > 0, O.Template);
end;

procedure TTestRdxFilterTemplate.Offers_Order_ClientAndServer;
var
  Offers : TRdxFilterOffers;
begin
  Offers := OffersOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';',
    'TFDQuery', 'client');
  Assert.AreEqual<Integer>(2, Length(Offers));
  Assert.IsTrue(Offers[0].Kind = fokFilterRecord, 'OnFilterRecord zuerst');
  Assert.IsTrue(Offers[1].Kind = fokLocate);
  // Server-Variante: dieselben zwei, OnFilterRecord mit dem Hinweis 'lokal'.
  Offers := OffersOf('  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';',
    'TFDTable', 'server');
  Assert.AreEqual<Integer>(2, Length(Offers));
  Assert.IsTrue(Offers[0].Kind = fokFilterRecord);
  Assert.AreEqual(_(H_FT_LOCAL), Offers[0].Hint);
  Assert.IsTrue(Offers[1].Kind = fokLocate);
  // LIKE: nur OnFilterRecord.
  Offers := OffersOf('  FDQuery1.Filter := ''Name LIKE '''''' + Edit1.Text + ''%'''''';',
    'TFDQuery', 'client');
  Assert.AreEqual<Integer>(1, Length(Offers));
  Assert.IsTrue(Offers[0].Kind = fokFilterRecord);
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

procedure TTestRdxFilterTemplate.Locate_SetRange_OnlyWhereItExists;
const
  LINE = '  FDQuery1.Filter := ''Name = '''''' + Edit1.Text + '''''''';';
var
  Offers : TRdxFilterOffers;
  T      : string;
begin
  // SetRange gibt es an FireDAC-Datasets, am TClientDataSet und an der
  // BDE-TTable (E4, Nico 2026-12-16) ...
  for T in TArray<string>.Create('TFDQuery', 'TFDMemTable', 'TFDTable',
    'TClientDataSet', 'FireDAC.Comp.Client.TFDQuery', 'TTable',
    'Bde.DBTables.TTable') do
  begin
    Offers := OffersOf(LINE, T, 'client');
    Assert.IsTrue(Offers[High(Offers)].Kind = fokLocate, T);
    AssertHas(Offers[High(Offers)].Template, '.SetRange([Edit1.Text], [Edit1.Text]);');
    Assert.IsTrue(TRdxFilterTemplate.HasSetRange(T), T);
  end;
  // ... nicht an ADO (Data.Win.ADODB: Seek, kein SetRange), nicht an einer
  // Klasse ohne Beleg, nicht ohne bewiesene Klasse. Locate (TDataSet) bleibt.
  for T in TArray<string>.Create('TADOQuery', 'TADODataSet', 'TADOTable',
    'TQuery', 'TIBQuery', 'TKundenQuery', '') do
  begin
    Offers := OffersOf(LINE, T, 'client');
    Assert.IsTrue(Offers[High(Offers)].Kind = fokLocate, T);
    Assert.AreEqual(
      '// ' + _(T_FT_LOCATE_HEAD) + sLineBreak +
      '  FDQuery1.Locate(''Name'', Edit1.Text, []);',
      Offers[High(Offers)].Template, T);
    Assert.IsFalse(TRdxFilterTemplate.HasSetRange(T), T);
  end;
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
