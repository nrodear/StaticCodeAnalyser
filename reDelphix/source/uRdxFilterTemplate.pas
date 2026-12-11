unit uRdxFilterTemplate;

// reDelphix - Editorhilfe SCA218 DataSetFilterInjection, die Vorlagen der
// Raenge 2 bis 4 (Konzept_FilterInjection_2026-12-11, Kapitel 5.2-5.4):
// nur Text fuer die Zwischenablage, geschrieben wird nichts (wie die
// SQL-Vorlage zu SCA003). OHNE ToolsAPI und ohne Parser - laeuft im
// FPC-Pruefstand; das Rezept des Anbieters (uRdxActionCore.
// AddFilterTemplates) reicht nur Fund und Zeilen durch.
//
// WARUM NUR VORLAGEN: es gibt keine parametrisierten Filter. Der saubere
// Weg ohne Ausdrucks-Parser ist OnFilterRecord mit typisiertem Vergleich -
// er braucht aber ein Feld in der Klasse, eine Ereignis-Methode und die
// Verdrahtung im Objektinspektor (DFM), drei Stellen in zwei Dateien. Die
// Bedingung ins SQL mit Parameter haengt vom vorhandenen SELECT (WHERE schon
// da?) und vom Ladeverhalten ab. Locate/SetRange haben eine andere
// Bedeutung (ein Datensatz bzw. ein Indexbereich statt einer Menge).
//
// DIE DREI VORLAGEN
//   OnFilterRecord  der Filtertext (Literale samt Operanden, auch die
//                   Format-Form) wird mit der Filter-Grammatik gelesen:
//                   Feld (auch [..] und ".."), =, <>, <, >, <=, >=, LIKE,
//                   IS [NOT] NULL, AND/OR/NOT, Klammern. LIKE 'x%'/'x*' ->
//                   StartsText, '%x%' -> ContainsText, '%x' -> EndsText.
//                   Je Wert ein Feld FFilter<Feldname>; verraet die Wertform
//                   den Typ (IntToStr/FloatToStr/DateToStr), vergleicht die
//                   Vorlage typisiert (AsInteger/AsFloat/AsDateTime), sonst
//                   AsString - bei <, > mit Hinweis-Kommentar. Eine Funktion
//                   im Filter (UPPER(..)), eine IN-Liste oder ein Wildcard
//                   mitten im Muster: keine Vorlage, Grund im Menue. Bei der
//                   Server-Variante (TFDTable, Live Data Window) sagt die
//                   Vorlage, dass das Ereignis nur lokal wirkt.
//   SQL             '<Empfaenger>.SQL.Add(''WHERE ..'')' mit Parametern
//                   ueber BuildSqlTemplate (uRdxSqlTemplate: Wert-Positionen,
//                   LIKE-String als Ganzes, Namen, Konstanten, ADO-Nachweis
//                   ueber AddSqlFacts) plus Kommentar zum Umbau (AND, falls
//                   schon WHERE; Filtered := False; Open). Nur fuer eine
//                   Query (Klasse mit 'Query' oder 'Table' im Namen oder
//                   unbekannt) - nicht fuer Speichertabellen
//                   (TFDMemTable, TClientDataSet ...). Bei der Server-
//                   Variante steht sie VOR OnFilterRecord.
//   Locate          nur bei EINER exakten Gleichheit Feld = Wert:
//                   'Locate(..)' und als Kommentar IndexFieldNames +
//                   SetRange.

interface

uses
  uFixArgs,         // TFixArgs (FA_NAME, FA_TYPE, FA_EXPR, FA_FORM)
  uRdxCodeMap;      // TRdxCodeMap

const
  // Gruende (msgids).
  R_FT_VAR = 'the filter text comes from the variable %s - the template '
    + 'needs the expression';
  R_FT_WHOLE = 'the whole filter comes from the input - there is nothing to '
    + 'compare';
  R_FT_FUNCTION = 'the filter contains a function (%s) - compare it in the '
    + 'event by hand';
  R_FT_IN = 'the filter contains an IN list';
  R_FT_SYNTAX = 'the filter text is not understood near "%s"';
  R_FT_TWO = 'two values stand between one pair of quotes';
  R_FT_WILDCARD = 'a wildcard stands inside the LIKE pattern';
  R_FT_FORMAT = 'the Format pattern holds a placeholder the template does '
    + 'not read';
  R_FT_NO_VALUE = 'the filter holds no comparison with the value';
  // Zeilen der Vorlagen (Kommentare, in der Sprache der Oberflaeche).
  T_FT_FIELDS = 'Fields in the class:';
  T_FT_EVENT = 'Event - assign it to %s.OnFilterRecord in the Object '
    + 'Inspector:';
  T_FT_TEXT_COMPARE = 'compares as text - for numbers or dates use '
    + 'AsInteger, AsFloat or AsDateTime';
  T_FT_INSTEAD = 'Instead of the Filter line:';
  T_FT_REFILTER = 'switching it on again evaluates the filter';
  T_FT_LOCAL = 'OnFilterRecord works only locally - %s fetches all rows '
    + 'first';
  T_FT_SQL_HEAD = 'Append to the SELECT of %s (AND instead of WHERE if it '
    + 'has a WHERE already) and remove the Filter line:';
  T_FT_SQL_TABLE = '%s is a table component - this needs a query component';
  T_FT_SQL_OPEN = 'or Refresh, if it is open already';
  T_FT_LOCATE_HEAD = 'One record instead of a filtered set - only if that is '
    + 'what the code needs:';
  T_FT_LOCATE_RANGE = 'or with an index and a range:';
  // Hinweise im Menue.
  H_FT_TEMPLATE = 'a template in the clipboard - nothing is written';
  H_FT_LOCAL = 'a template in the clipboard - OnFilterRecord works only '
    + 'locally, all rows are fetched';
  H_FT_LOCATE = 'another meaning: one record or a range instead of a filter '
    + '- a template in the clipboard';

type
  TRdxFilterOfferKind = (fokFilterRecord, fokSql, fokLocate);

  // Eine Vorlage: Ok mit Text und Hinweis, sonst der Grund.
  TRdxFilterOffer = record
    Kind     : TRdxFilterOfferKind;
    Ok       : Boolean;
    Template : string;
    Hint     : string;
    Reason   : string;
  end;
  TRdxFilterOffers = TArray<TRdxFilterOffer>;

  // Der Fund, wie die Vorlagen ihn brauchen.
  TRdxFilterRequest = record
    Line      : Integer;
    Args      : TFixArgs;          // FA_TYPE, FA_EXPR, FA_FORM, Col
    Variant   : string;            // TLeakFinding.LeakVariant
    UsesNames : TArray<string>;    // fuer den ADO-/FireDAC-Nachweis
    InWith    : Boolean;           // die Zeile steht in einem with-Block
  end;

  TRdxFilterTemplate = class
  public
    // Die Eintraege in der Reihenfolge des Menues (Kopf der Unit):
    // OnFilterRecord immer (Vorlage oder Grund), SQL nur fuer eine Query,
    // Locate nur bei einer einzelnen Gleichheit; Server-Variante: SQL vor
    // OnFilterRecord.
    class function Offers(AMap: TRdxCodeMap;
      const AReq: TRdxFilterRequest): TRdxFilterOffers; static;
    class function FilterRecord(AMap: TRdxCodeMap;
      const AReq: TRdxFilterRequest): TRdxFilterOffer; static;
    class function SqlCondition(AMap: TRdxCodeMap;
      const AReq: TRdxFilterRequest): TRdxFilterOffer; static;
    // Ok = False ohne Grund, wenn es keine einzelne Gleichheit ist.
    class function LocateCall(AMap: TRdxCodeMap;
      const AReq: TRdxFilterRequest): TRdxFilterOffer; static;
    // Bekommt der Empfaenger die SQL-Vorlage? '' (unbekannt) ja.
    class function IsQueryType(const ATypeName: string): Boolean; static;
  end;

implementation

uses
  System.SysUtils,
  uRefactorInfo,        // ROLE_TARGET, ROLE_LITERAL, ROLE_OPERAND
  uRdxRecipes,          // TRdxParts, MakePart, EncodeLiteral
  uRdxSqlTemplate,      // BuildSqlTemplate, SqlHintOf
  uRdxSqlFacts,         // AddSqlFacts
  uRdxBlocks,           // BeginBodyAround
  uRdxFilterQuoteFix,   // ReadStatement, FormatSpecsOf
  uRdxText;             // _()

const
  HOLE = #1;
  QUOTE = '''';
  FORM_VAR = 'var';
  FORM_WHOLE = 'whole';
  VARIANT_SERVER = 'server';
  CLASS_FALLBACK = 'TForm1';
  FIELD_PREFIX = 'FFilter';
  NO_QUERY_PARTS: array[0..6] of string = ('memtable', 'memdata', 'memory',
    'clientdataset', 'simpledataset', 'virtualtable', 'bufdataset');
  // Wertformen, die den Typ verraten: Kopf, Typ des Felds, Zugriff.
  TYPED_HEADS: array[0..3] of string = ('inttostr(', 'floattostr(',
    'datetostr(', 'datetimetostr(');
  TYPED_TYPES: array[0..3] of string = ('Integer', 'Double', 'TDateTime',
    'TDateTime');
  TYPED_ACCESS: array[0..3] of string = ('AsInteger', 'AsFloat',
    'AsDateTime', 'AsDateTime');
  FILTER_WORDS: array[0..6] of string = ('and', 'or', 'not', 'like', 'in',
    'is', 'null');

type
  // Der Filtertext mit #1 je Operand und die Operanden wie geschrieben.
  TFtModel = record
    Text  : string;
    Holes : TArray<string>;
  end;

  TFtTokKind = (ttName, ttString, ttHole, ttNumber, ttOp, ttWord, ttLParen,
    ttRParen, ttComma);

  TFtTok = record
    Kind : TFtTokKind;
    Text : string;     // Name entklammert, Wort klein, Op, Zahl
    Pre  : string;     // ttString: Text vor dem Operanden (bzw. ganz)
    Post : string;     // ttString: Text hinter dem Operanden
    Hole : Integer;    // ttString/ttHole: Index des Operanden, -1 ohne
  end;

  // Ein Feld der Klasse fuer die Vorlage.
  TFtVar = record
    Name   : string;
    TypeNm : string;
    Assign : string;
  end;

  // Der Leser der Filter-Grammatik und was er sammelt.
  TFtParser = record
    Toks        : TArray<TFtTok>;
    At          : Integer;
    Model       : TFtModel;
    Vars        : TArray<TFtVar>;
    NeedStrUtil : Boolean;
    TextCompare : Boolean;
    Compares    : Integer;
    // Die einzige Gleichheit Feld = Wert (Locate), sonst ''.
    EqField     : string;
    EqValue     : string;
    Reason      : string;
    Accept      : string;    // der Ausdruck fuer 'Accept :='
  end;

{ ---- Kleine Helfer ---- }

function Lit(const S: string): string;
begin
  Result := TRdxRecipes.EncodeLiteral(S);
end;

function StartsWithText(const S, APrefix: string): Boolean;
begin
  Result := Copy(S, 1, Length(APrefix)) = APrefix;
end;

procedure AddLine(var ALines: TArray<string>; const S: string);
begin
  SetLength(ALines, Length(ALines) + 1);
  ALines[High(ALines)] := S;
end;

function IsWildcard(C: Char): Boolean;
begin
  Result := (C = '%') or (C = '*');
end;

// A + B als Pascal-Ausdruck; leere Literale entfallen.
function Concat3(const APre, AMid, APost: string): string;
begin
  Result := AMid;
  if APre <> '' then
    Result := Lit(APre) + ' + ' + Result;
  if APost <> '' then
    Result := Result + ' + ' + Lit(APost);
end;

class function TRdxFilterTemplate.IsQueryType(const ATypeName: string): Boolean;
var
  Low, P : string;
begin
  Low := LowerCase(ATypeName);
  if Low = '' then Exit(True);
  for P in NO_QUERY_PARTS do
    if Pos(P, Low) > 0 then Exit(False);
  Result := (Pos('query', Low) > 0) or (Pos('table', Low) > 0);
end;

{ ---- Der Filtertext ---- }

// Der Filtertext der Anweisung: Literale als Wert, Chr(39) als Quote, jeder
// andere Operand als #1; die Format-Form ueber ihr Muster (%s und %d).
function ModelOf(const AStmt: TRdxFilterStmt; out AModel: TFtModel;
  out AReason: string): Boolean;
var
  i, j, k : Integer;
  Specs   : TRdxFormatSpecs;
  Pv      : string;
  T       : TRdxFilterTerm;
begin
  Result := False;
  AModel := Default(TFtModel);
  AReason := '';
  if not AStmt.IsFormat then
  begin
    for T in AStmt.Terms do
      if T.IsLiteral then
        AModel.Text := AModel.Text + T.Value
      else if T.CharQuote then
        AModel.Text := AModel.Text + QUOTE
      else
      begin
        AModel.Text := AModel.Text + HOLE;
        SetLength(AModel.Holes, Length(AModel.Holes) + 1);
        AModel.Holes[High(AModel.Holes)] := T.Text;
      end;
    Exit(True);
  end;
  Pv := AStmt.Pattern.Value;
  if not TRdxFilterQuoteFix.FormatSpecsOf(Pv, Specs)
     or (Length(Specs) <> Length(AStmt.Args)) then
  begin
    AReason := _(R_FT_FORMAT);
    Exit;
  end;
  i := 1;
  k := 0;
  while i <= Length(Pv) do
  begin
    if (k <= High(Specs)) and (i = Specs[k].Start) then
    begin
      if not Specs[k].Plain or not CharInSet(Specs[k].Kind, ['s', 'd']) then
      begin
        AReason := _(R_FT_FORMAT);
        Exit;
      end;
      AModel.Text := AModel.Text + HOLE;
      SetLength(AModel.Holes, Length(AModel.Holes) + 1);
      if Specs[k].Kind = 'd' then
        AModel.Holes[High(AModel.Holes)] := 'IntToStr(' + AStmt.Args[k].Text + ')'
      else
        AModel.Holes[High(AModel.Holes)] := AStmt.Args[k].Text;
      Inc(i, Specs[k].Len);
      Inc(k);
      Continue;
    end;
    j := i;
    if (Pv[i] = '%') and (CharAt(Pv, i + 1) = '%') then
      Inc(j);
    AModel.Text := AModel.Text + Pv[i];
    i := j + 1;
  end;
  Result := True;
end;

// Die Token der Filter-Grammatik; False mit AReason.
function Lex(const AModel: TFtModel; out AToks: TArray<TFtTok>;
  out AReason: string): Boolean;
var
  S       : string;
  i, j, n : Integer;
  C       : Char;
  T       : TFtTok;
  Buf     : string;
  HoleNo  : Integer;   // Operanden bis hierher (Index in AModel.Holes)

  procedure Push;
  begin
    n := Length(AToks);
    SetLength(AToks, n + 1);
    AToks[n] := T;
  end;

begin
  Result := False;
  AToks := nil;
  AReason := '';
  S := AModel.Text;
  n := 0;
  HoleNo := 0;
  i := 1;
  while i <= Length(S) do
  begin
    C := S[i];
    T := Default(TFtTok);
    T.Hole := -1;
    if CharInSet(C, [' ', #9, #10, #13]) then
    begin
      Inc(i);
      Continue;
    end;
    if (C = '[') or (C = '"') then
    begin
      if C = '[' then
        j := Pos(']', Copy(S, i + 1, MaxInt))
      else
        j := Pos('"', Copy(S, i + 1, MaxInt));
      if j = 0 then
      begin
        AReason := _(R_FT_SYNTAX, [Copy(S, i, 10)]);
        Exit;
      end;
      T.Kind := ttName;
      T.Text := Copy(S, i + 1, j - 1);
      if Pos(HOLE, T.Text) > 0 then
      begin
        AReason := _(R_FT_SYNTAX, [C]);
        Exit;
      end;
      Push;
      i := i + j + 1;
    end
    else if C = QUOTE then
    begin
      T.Kind := ttString;
      Buf := '';
      j := i + 1;
      while True do
      begin
        if j > Length(S) then
        begin
          AReason := _(R_FT_SYNTAX, [Copy(S, i, 10)]);
          Exit;
        end;
        if S[j] = QUOTE then
        begin
          if CharAt(S, j + 1) = QUOTE then
          begin
            Buf := Buf + QUOTE;
            Inc(j, 2);
            Continue;
          end;
          Break;
        end;
        if S[j] = HOLE then
        begin
          if T.Hole >= 0 then
          begin
            AReason := _(R_FT_TWO);
            Exit;
          end;
          T.Hole := HoleNo;
          Inc(HoleNo);
          T.Pre := Buf;
          Buf := '';
        end
        else
          Buf := Buf + S[j];
        Inc(j);
      end;
      if T.Hole >= 0 then
        T.Post := Buf
      else
        T.Pre := Buf;
      Push;
      i := j + 1;
    end
    else if C = HOLE then
    begin
      T.Kind := ttHole;
      T.Hole := HoleNo;
      Inc(HoleNo);
      Push;
      Inc(i);
    end
    else if CharInSet(C, ['0'..'9']) then
    begin
      j := i;
      while (j <= Length(S)) and CharInSet(S[j], ['0'..'9', '.']) do
        Inc(j);
      T.Kind := ttNumber;
      T.Text := Copy(S, i, j - i);
      Push;
      i := j;
    end
    else if IsIdentStart(C) then
    begin
      j := i;
      while (j <= Length(S)) and IsIdentChar(S[j]) do
        Inc(j);
      T.Text := Copy(S, i, j - i);
      if InList(LowerCase(T.Text), FILTER_WORDS) then
      begin
        T.Kind := ttWord;
        T.Text := LowerCase(T.Text);
      end
      else
        T.Kind := ttName;
      Push;
      i := j;
    end
    else if CharInSet(C, ['=', '<', '>', '!']) then
    begin
      T.Kind := ttOp;
      if CharInSet(CharAt(S, i + 1), ['=', '>']) and (C <> '=') then
      begin
        T.Text := Copy(S, i, 2);
        Inc(i, 2);
      end
      else
      begin
        T.Text := C;
        Inc(i);
      end;
      if T.Text = '!=' then T.Text := '<>';
      if T.Text = '!' then
      begin
        AReason := _(R_FT_SYNTAX, [C]);
        Exit;
      end;
      Push;
    end
    else if C = '(' then
    begin
      T.Kind := ttLParen;
      Push;
      Inc(i);
    end
    else if C = ')' then
    begin
      T.Kind := ttRParen;
      Push;
      Inc(i);
    end
    else if C = ',' then
    begin
      T.Kind := ttComma;
      Push;
      Inc(i);
    end
    else
    begin
      AReason := _(R_FT_SYNTAX, [StringReplace(Copy(S, i, 10), HOLE, '?',
        [rfReplaceAll])]);
      Exit;
    end;
  end;
  Result := True;
end;

{ ---- Der Leser der Filter-Grammatik ---- }

function Peek(var P: TFtParser): TFtTok;
begin
  if P.At <= High(P.Toks) then
    Result := P.Toks[P.At]
  else
  begin
    Result := Default(TFtTok);
    Result.Kind := ttComma;
    Result.Text := '';
    Result.Hole := -2;   // Ende
  end;
end;

function AtEnd(var P: TFtParser): Boolean;
begin
  Result := P.At > High(P.Toks);
end;

function Fail(var P: TFtParser; const AReason: string): Boolean;
begin
  if P.Reason = '' then
    P.Reason := AReason;
  Result := False;
end;

function NearText(var P: TFtParser): string;
var
  T : TFtTok;
begin
  T := Peek(P);
  case T.Kind of
    ttString: Result := QUOTE + T.Pre + QUOTE;
    ttHole:   Result := P.Model.Holes[T.Hole];
    ttLParen: Result := '(';
    ttRParen: Result := ')';
    ttComma:  if T.Hole = -2 then Result := '' else Result := ',';
  else
    Result := T.Text;
  end;
end;

// Ein Feld FFilter<Name> fuer den Wert; der Name eindeutig.
function NewVar(var P: TFtParser; const AField, AType, AAssign: string): string;
var
  Base : string;
  C    : Char;
  n, i : Integer;
  Hit  : Boolean;
begin
  Base := '';
  for C in AField do
    if CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      Base := Base + C;
  if Base = '' then Base := 'Value';
  Base := FIELD_PREFIX + Base;
  Result := Base;
  n := 1;
  repeat
    Hit := False;
    for i := 0 to High(P.Vars) do
      if SameText(P.Vars[i].Name, Result) then
        Hit := True;
    if Hit then
    begin
      Inc(n);
      Result := Base + IntToStr(n);
    end;
  until not Hit;
  SetLength(P.Vars, Length(P.Vars) + 1);
  P.Vars[High(P.Vars)].Name := Result;
  P.Vars[High(P.Vars)].TypeNm := AType;
  P.Vars[High(P.Vars)].Assign := AAssign;
end;

// Verraet der Operand seinen Typ (IntToStr(x) ...)? Index in TYPED_HEADS
// und das Argument, sonst -1.
function TypedForm(const AExpr: string; out AInner: string): Integer;
var
  Low, Sq : string;
  i       : Integer;
begin
  Sq := Trim(AExpr);
  Low := LowerCase(Sq);
  AInner := '';
  if Sq = '' then Exit(-1);
  for i := 0 to High(TYPED_HEADS) do
    if StartsWithText(StringReplace(Low, ' ', '', [rfReplaceAll]), TYPED_HEADS[i])
       and (Sq[Length(Sq)] = ')') then
    begin
      AInner := Trim(Copy(Sq, Pos('(', Sq) + 1, Length(Sq) - Pos('(', Sq) - 1));
      if Pos(',', AInner) = 0 then
        Exit(i);
    end;
  AInner := '';
  Result := -1;
end;

// Feld op Wert (op: =, <>, <, >, <=, >=, like) als Pascal-Ausdruck.
function Comparison(var P: TFtParser; const AField, AOp: string;
  const AVal: TFtTok; out AExpr: string; out AAtom: Boolean): Boolean;
var
  Fld, Acc, V, Inner, Pre, Post, Name : string;
  Typed                               : Integer;
  Lead, Trail                         : Boolean;
begin
  Result := False;
  AAtom := False;
  Fld := 'DataSet.FieldByName(' + Lit(AField) + ')';
  Inc(P.Compares);
  // Zahl
  if AVal.Kind = ttNumber then
  begin
    if AOp = 'like' then Exit(Fail(P, _(R_FT_SYNTAX, ['LIKE ' + AVal.Text])));
    if Pos('.', AVal.Text) > 0 then Acc := 'AsFloat' else Acc := 'AsInteger';
    AExpr := Fld + '.' + Acc + ' ' + AOp + ' ' + AVal.Text;
    Exit(True);
  end;
  Pre := AVal.Pre;
  Post := AVal.Post;
  Acc := 'AsString';
  if AVal.Hole < 0 then
    V := ''       // Konstante: der ganze Text steht in Pre
  else
  begin
    Typed := -1;
    if (Pre = '') and (Post = '') and (AOp <> 'like') then
      Typed := TypedForm(P.Model.Holes[AVal.Hole], Inner);
    if Typed >= 0 then
    begin
      Acc := TYPED_ACCESS[Typed];
      Name := NewVar(P, AField, TYPED_TYPES[Typed], Inner);
    end
    else
      Name := NewVar(P, AField, 'string', P.Model.Holes[AVal.Hole]);
    V := Name;
    if (AOp = '=') and (Pre = '') and (Post = '') then
    begin
      P.EqField := AField;
      if Typed >= 0 then
        P.EqValue := Inner
      else
        P.EqValue := P.Model.Holes[AVal.Hole];
    end;
  end;
  if AOp = 'like' then
  begin
    Lead := (Pre <> '') and IsWildcard(Pre[1]);
    if Lead then Delete(Pre, 1, 1);
    if AVal.Hole < 0 then
    begin
      Trail := (Pre <> '') and IsWildcard(Pre[Length(Pre)]);
      if Trail then Delete(Pre, Length(Pre), 1);
    end
    else
    begin
      Trail := (Post <> '') and IsWildcard(Post[Length(Post)]);
      if Trail then Delete(Post, Length(Post), 1);
    end;
    if (Pos('%', Pre + Post) > 0) or (Pos('*', Pre + Post) > 0)
       or (Pos('_', Pre + Post) > 0) or (Pos('?', Pre + Post) > 0) then
      Exit(Fail(P, _(R_FT_WILDCARD)));
    if AVal.Hole < 0 then
      V := Lit(Pre)
    else
      V := Concat3(Pre, V, Post);
    if Lead and Trail then
      AExpr := 'ContainsText(' + Fld + '.AsString, ' + V + ')'
    else if Lead then
      AExpr := 'EndsText(' + V + ', ' + Fld + '.AsString)'
    else if Trail then
      AExpr := 'StartsText(' + V + ', ' + Fld + '.AsString)'
    else
      AExpr := Fld + '.AsString = ' + V;
    P.NeedStrUtil := P.NeedStrUtil or Lead or Trail;
    AAtom := Lead or Trail;
    Exit(True);
  end;
  if AVal.Hole < 0 then
    V := Lit(Pre)
  else
    V := Concat3(Pre, V, Post);
  if (Acc = 'AsString') and (AOp <> '=') and (AOp <> '<>') then
    P.TextCompare := True;
  AExpr := Fld + '.' + Acc + ' ' + AOp + ' ' + V;
  Result := True;
end;

function ParseOr(var P: TFtParser; out AExpr: string; out AAtom: Boolean): Boolean; forward;

// Feld (op Wert | LIKE Wert | IS [NOT] NULL), '(' .. ')' oder NOT ...
function ParsePrimary(var P: TFtParser; out AExpr: string;
  out AAtom: Boolean): Boolean;
var
  T, Op, V : TFtTok;
  Field    : string;
  Neg      : Boolean;
  Inner    : string;
  InAtom   : Boolean;
begin
  Result := False;
  AAtom := True;
  T := Peek(P);
  if T.Kind = ttLParen then
  begin
    Inc(P.At);
    if not ParseOr(P, Inner, InAtom) then Exit;
    if Peek(P).Kind <> ttRParen then
      Exit(Fail(P, _(R_FT_SYNTAX, [NearText(P)])));
    Inc(P.At);
    AExpr := '(' + Inner + ')';
    Exit(True);
  end;
  if (T.Kind = ttWord) and (T.Text = 'not') then
  begin
    Inc(P.At);
    if not ParsePrimary(P, Inner, InAtom) then Exit;
    if InAtom then
      AExpr := 'not ' + Inner
    else
      AExpr := 'not (' + Inner + ')';
    Exit(True);
  end;
  if T.Kind <> ttName then
    Exit(Fail(P, _(R_FT_SYNTAX, [NearText(P)])));
  Field := T.Text;
  Inc(P.At);
  if Peek(P).Kind = ttLParen then
    Exit(Fail(P, _(R_FT_FUNCTION, [Field + '(..)'])));
  Op := Peek(P);
  if (Op.Kind = ttWord) and (Op.Text = 'in') then
    Exit(Fail(P, _(R_FT_IN)));
  if (Op.Kind = ttWord) and (Op.Text = 'is') then
  begin
    Inc(P.At);
    Neg := (Peek(P).Kind = ttWord) and (Peek(P).Text = 'not');
    if Neg then Inc(P.At);
    if (Peek(P).Kind <> ttWord) or (Peek(P).Text <> 'null') then
      Exit(Fail(P, _(R_FT_SYNTAX, [NearText(P)])));
    Inc(P.At);
    Inc(P.Compares);
    AExpr := 'DataSet.FieldByName(' + Lit(Field) + ').IsNull';
    if Neg then AExpr := 'not ' + AExpr;
    Exit(True);
  end;
  if not ((Op.Kind = ttOp) or ((Op.Kind = ttWord) and (Op.Text = 'like'))) then
    Exit(Fail(P, _(R_FT_SYNTAX, [NearText(P)])));
  Inc(P.At);
  V := Peek(P);
  if not (V.Kind in [ttString, ttHole, ttNumber]) then
  begin
    if (V.Kind = ttName) and (P.At < High(P.Toks))
       and (P.Toks[P.At + 1].Kind = ttLParen) then
      Exit(Fail(P, _(R_FT_FUNCTION, [V.Text + '(..)'])));
    Exit(Fail(P, _(R_FT_SYNTAX, [NearText(P)])));
  end;
  Inc(P.At);
  Result := Comparison(P, Field, Op.Text, V, AExpr, AAtom);
end;

// Glieder mit AWord (and/or) verbunden; ein Glied, das kein Atom ist, in
// Klammern (Pascal bindet and/or staerker als Vergleiche).
function ParseChain(var P: TFtParser; const AWord: string; out AExpr: string;
  out AAtom: Boolean): Boolean;
var
  Part   : string;
  IsAtom : Boolean;
  n      : Integer;
  Items  : TArray<string>;
  Atoms  : TArray<Boolean>;
  i      : Integer;
begin
  Result := False;
  Items := nil;
  Atoms := nil;
  repeat
    if AWord = 'or' then
      Result := ParseChain(P, 'and', Part, IsAtom)
    else
      Result := ParsePrimary(P, Part, IsAtom);
    if not Result then Exit;
    n := Length(Items);
    SetLength(Items, n + 1);
    SetLength(Atoms, n + 1);
    Items[n] := Part;
    Atoms[n] := IsAtom;
    if (Peek(P).Kind = ttWord) and (Peek(P).Text = AWord) then
      Inc(P.At)
    else
      Break;
  until False;
  if Length(Items) = 1 then
  begin
    AExpr := Items[0];
    AAtom := Atoms[0];
    Exit(True);
  end;
  AExpr := '';
  for i := 0 to High(Items) do
  begin
    if i > 0 then AExpr := AExpr + ' ' + AWord + ' ';
    if Atoms[i] then
      AExpr := AExpr + Items[i]
    else
      AExpr := AExpr + '(' + Items[i] + ')';
  end;
  AAtom := False;
  Result := True;
end;

function ParseOr(var P: TFtParser; out AExpr: string; out AAtom: Boolean): Boolean;
begin
  Result := ParseChain(P, 'or', AExpr, AAtom);
end;

// Die Anweisung lesen und den Filter mit der Grammatik verstehen. False mit
// P.Reason.
function Understand(AMap: TRdxCodeMap; const AReq: TRdxFilterRequest;
  out AStmt: TRdxFilterStmt; out P: TFtParser): Boolean;
var
  Form, Expr, Why : string;
  IsAtom          : Boolean;
begin
  Result := False;
  P := Default(TFtParser);
  AStmt := Default(TRdxFilterStmt);
  Form := AReq.Args.Get(FA_FORM);
  Expr := AReq.Args.Get(FA_EXPR);
  if Form = FORM_VAR then
  begin
    P.Reason := _(R_FT_VAR, [Expr]);
    Exit;
  end;
  if Form = FORM_WHOLE then
  begin
    P.Reason := _(R_FT_WHOLE);
    Exit;
  end;
  if not TRdxFilterQuoteFix.ReadStatement(AMap, AReq.Line, AReq.Args.Col,
    AStmt, Why) then
  begin
    P.Reason := Why;
    Exit;
  end;
  if not ModelOf(AStmt, P.Model, Why) or not Lex(P.Model, P.Toks, Why) then
  begin
    P.Reason := Why;
    Exit;
  end;
  if Length(P.Model.Holes) = 0 then
  begin
    P.Reason := _(R_FT_NO_VALUE);
    Exit;
  end;
  if not ParseOr(P, Why, IsAtom) then Exit;
  if not AtEnd(P) then
  begin
    Fail(P, _(R_FT_SYNTAX, [NearText(P)]));
    Exit;
  end;
  if Length(P.Vars) = 0 then
  begin
    P.Reason := _(R_FT_NO_VALUE);
    Exit;
  end;
  P.Accept := Why;
  Result := True;
end;

{ ---- Die Vorlagen ---- }

function JoinLines(const ALines: TArray<string>): string;
var
  i : Integer;
begin
  Result := '';
  for i := 0 to High(ALines) do
  begin
    if i > 0 then Result := Result + sLineBreak;
    Result := Result + ALines[i];
  end;
end;

// Die Klasse der Routine um die Zeile ('TForm1' aus 'TForm1.Button1Click');
// ohne Methode CLASS_FALLBACK.
function ClassAround(AMap: TRdxCodeMap; ALine: Integer): string;
var
  T : TRdxToken;
  R : TRdxRoutine;
  p : Integer;
begin
  Result := CLASS_FALLBACK;
  T := NextToken(AMap, ALine, 1);
  if (T.Low = '') or (T.Line <> ALine) then Exit;
  if BeginBodyAround(AMap, T, R) <> rbfFound then Exit;
  p := LastDelimiter('.', R.Name);
  if p > 1 then
    Result := Copy(R.Name, 1, p - 1);
end;

class function TRdxFilterTemplate.FilterRecord(AMap: TRdxCodeMap;
  const AReq: TRdxFilterRequest): TRdxFilterOffer;
var
  Stmt   : TRdxFilterStmt;
  P      : TFtParser;
  L      : TArray<string>;
  V      : TFtVar;
  Comp   : string;
  Server : Boolean;
begin
  Result := Default(TRdxFilterOffer);
  Result.Kind := fokFilterRecord;
  if not Understand(AMap, AReq, Stmt, P) then
  begin
    Result.Reason := P.Reason;
    Exit;
  end;
  Server := AReq.Variant = VARIANT_SERVER;
  Comp := LastPart(Stmt.Receiver);
  L := nil;
  if Server then
    AddLine(L, '// ' + _(T_FT_LOCAL, [Stmt.Receiver]));
  AddLine(L, '// 1) ' + _(T_FT_FIELDS));
  for V in P.Vars do
    AddLine(L, '//      ' + V.Name + ': ' + V.TypeNm + ';');
  AddLine(L, '// 2) ' + _(T_FT_EVENT, [Stmt.Receiver]));
  if P.NeedStrUtil then
    AddLine(L, '//    uses System.StrUtils (StartsText, ContainsText, EndsText)');
  AddLine(L, 'procedure ' + ClassAround(AMap, AReq.Line) + '.' + Comp
    + 'FilterRecord(DataSet: TDataSet; var Accept: Boolean);');
  AddLine(L, 'begin');
  if P.TextCompare then
    AddLine(L, '  // ' + _(T_FT_TEXT_COMPARE));
  AddLine(L, '  Accept := ' + P.Accept + ';');
  AddLine(L, 'end;');
  AddLine(L, '// 3) ' + _(T_FT_INSTEAD));
  for V in P.Vars do
    AddLine(L, Stmt.Indent + V.Name + ' := ' + V.Assign + ';');
  if Pos('.', Stmt.Receiver) > 0 then
    AddLine(L, Stmt.Indent + Stmt.Receiver + '.OnFilterRecord := ' + Comp
      + 'FilterRecord;');
  AddLine(L, Stmt.Indent + Stmt.Receiver + '.Filter := '''';');
  AddLine(L, Stmt.Indent + Stmt.Receiver + '.Filtered := False;');
  AddLine(L, Stmt.Indent + Stmt.Receiver + '.Filtered := True;   // '
    + _(T_FT_REFILTER));
  Result.Template := JoinLines(L);
  if Server then
    Result.Hint := _(H_FT_LOCAL)
  else
    Result.Hint := _(H_FT_TEMPLATE);
  Result.Ok := True;
end;

// Die Teile fuer BuildSqlTemplate: Ziel, dann die Glieder der Anweisung
// (die Format-Form zerlegt in Text und Argumente); das erste Literal
// beginnt mit 'WHERE '.
function SqlPartsOf(const AStmt: TRdxFilterStmt; out AParts: TRdxParts;
  out AReason: string): Boolean;
var
  T      : TRdxFilterTerm;
  Specs  : TRdxFormatSpecs;
  Pv, Sg : string;
  i, k   : Integer;
  First  : Boolean;

  procedure AddPart(const ARole, AText: string);
  begin
    SetLength(AParts, Length(AParts) + 1);
    if ARole = ROLE_LITERAL then
      AParts[High(AParts)] := TRdxRecipes.MakePart(ARole, AText, rvString)
    else
      AParts[High(AParts)] := TRdxRecipes.MakePart(ARole, AText);
  end;

  procedure AddText(const AValue: string);
  begin
    if First then
    begin
      AddPart(ROLE_LITERAL, Lit('WHERE ' + AValue));
      First := False;
    end
    else if AValue <> '' then
      AddPart(ROLE_LITERAL, Lit(AValue));
  end;

begin
  Result := False;
  AReason := '';
  AParts := nil;
  AddPart(ROLE_TARGET, AStmt.Receiver + '.SQL.Add');
  First := True;
  if not AStmt.IsFormat then
  begin
    for T in AStmt.Terms do
      if T.IsLiteral then
      begin
        if First then
          AddText(T.Value)
        else
          AddPart(ROLE_LITERAL, T.Text);
      end
      else if T.CharQuote then
        AddText(QUOTE)
      else
      begin
        if First then AddText('');
        AddPart(ROLE_OPERAND, T.Text);
      end;
    Exit(True);
  end;
  Pv := AStmt.Pattern.Value;
  if not TRdxFilterQuoteFix.FormatSpecsOf(Pv, Specs)
     or (Length(Specs) <> Length(AStmt.Args)) then
  begin
    AReason := _(R_FT_FORMAT);
    Exit;
  end;
  Sg := '';
  i := 1;
  k := 0;
  while i <= Length(Pv) do
  begin
    if (k <= High(Specs)) and (i = Specs[k].Start) then
    begin
      if not Specs[k].Plain or not CharInSet(Specs[k].Kind, ['s', 'd']) then
      begin
        AReason := _(R_FT_FORMAT);
        Exit;
      end;
      AddText(Sg);
      Sg := '';
      if Specs[k].Kind = 'd' then
        AddPart(ROLE_OPERAND, 'IntToStr(' + AStmt.Args[k].Text + ')')
      else
        AddPart(ROLE_OPERAND, AStmt.Args[k].Text);
      Inc(i, Specs[k].Len);
      Inc(k);
      Continue;
    end;
    Sg := Sg + Pv[i];
    if (Pv[i] = '%') and (CharAt(Pv, i + 1) = '%') then
      Inc(i);
    Inc(i);
  end;
  if (Sg <> '') or First then
    AddText(Sg);
  Result := True;
end;

class function TRdxFilterTemplate.SqlCondition(AMap: TRdxCodeMap;
  const AReq: TRdxFilterRequest): TRdxFilterOffer;
var
  Stmt     : TRdxFilterStmt;
  Req      : TRdxSqlRequest;
  Built    : TRdxSqlTemplate;
  L        : TArray<string>;
  Form, Ex : string;
  Why      : string;
  i        : Integer;
begin
  Result := Default(TRdxFilterOffer);
  Result.Kind := fokSql;
  Form := AReq.Args.Get(FA_FORM);
  Ex := AReq.Args.Get(FA_EXPR);
  if Form = FORM_VAR then
  begin
    Result.Reason := _(R_FT_VAR, [Ex]);
    Exit;
  end;
  if Form = FORM_WHOLE then
  begin
    Result.Reason := _(R_FT_WHOLE);
    Exit;
  end;
  if not TRdxFilterQuoteFix.ReadStatement(AMap, AReq.Line, AReq.Args.Col,
    Stmt, Why) then
  begin
    Result.Reason := Why;
    Exit;
  end;
  Req := Default(TRdxSqlRequest);
  if not SqlPartsOf(Stmt, Req.Parts, Why) then
  begin
    Result.Reason := Why;
    Exit;
  end;
  Req.Target := Req.Parts[0].Text;
  Req.IsCall := True;
  Req.Indent := Stmt.Indent;
  Req.InWith := AReq.InWith;
  Req.UsesNames := AReq.UsesNames;
  SetLength(Req.PartLines, Length(Req.Parts));
  for i := 0 to High(Req.PartLines) do
    Req.PartLines[i] := Stmt.Line;
  AddSqlFacts(AMap, Req);
  if not BuildSqlTemplate(Req, Built) then
  begin
    Result.Reason := Built.Reason;
    Exit;
  end;
  L := nil;
  AddLine(L, '// ' + _(T_FT_SQL_HEAD, [Stmt.Receiver]));
  if Pos('table', LowerCase(AReq.Args.Get(FA_TYPE))) > 0 then
    AddLine(L, '// ' + _(T_FT_SQL_TABLE, [Stmt.Receiver]));
  AddLine(L, Built.Text);
  AddLine(L, Stmt.Indent + Stmt.Receiver + '.Filtered := False;');
  AddLine(L, Stmt.Indent + Stmt.Receiver + '.Open;   // ' + _(T_FT_SQL_OPEN));
  Result.Template := JoinLines(L);
  Result.Hint := SqlHintOf(Built);
  Result.Ok := True;
end;

class function TRdxFilterTemplate.LocateCall(AMap: TRdxCodeMap;
  const AReq: TRdxFilterRequest): TRdxFilterOffer;
var
  Stmt : TRdxFilterStmt;
  P    : TFtParser;
  L    : TArray<string>;
  F    : string;
begin
  Result := Default(TRdxFilterOffer);
  Result.Kind := fokLocate;
  if not Understand(AMap, AReq, Stmt, P) then Exit;
  // Genau ein Vergleich, und der ist Feld = Wert.
  if (P.Compares <> 1) or (P.EqField = '') then Exit;
  F := Lit(P.EqField);
  L := nil;
  AddLine(L, '// ' + _(T_FT_LOCATE_HEAD));
  AddLine(L, Stmt.Indent + Stmt.Receiver + '.Locate(' + F + ', ' + P.EqValue
    + ', []);');
  AddLine(L, '// ' + _(T_FT_LOCATE_RANGE));
  AddLine(L, '//   ' + Stmt.Receiver + '.IndexFieldNames := ' + F + ';');
  AddLine(L, '//   ' + Stmt.Receiver + '.SetRange([' + P.EqValue + '], ['
    + P.EqValue + ']);');
  Result.Template := JoinLines(L);
  Result.Hint := _(H_FT_LOCATE);
  Result.Ok := True;
end;

class function TRdxFilterTemplate.Offers(AMap: TRdxCodeMap;
  const AReq: TRdxFilterRequest): TRdxFilterOffers;
var
  Sql, Rec, Loc : TRdxFilterOffer;
  HasSql        : Boolean;

  procedure Put(const AOffer: TRdxFilterOffer);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := AOffer;
  end;

begin
  Result := nil;
  if AMap = nil then Exit;
  Rec := FilterRecord(AMap, AReq);
  HasSql := IsQueryType(AReq.Args.Get(FA_TYPE));
  if HasSql then
    Sql := SqlCondition(AMap, AReq);
  Loc := LocateCall(AMap, AReq);
  if HasSql and (AReq.Variant = VARIANT_SERVER) then
    Put(Sql);
  Put(Rec);
  if HasSql and (AReq.Variant <> VARIANT_SERVER) then
    Put(Sql);
  if Loc.Ok then
    Put(Loc);
end;

end.
