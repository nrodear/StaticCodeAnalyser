unit uRdxFilterQuoteFix;

// reDelphix - Editorhilfe SCA218 DataSetFilterInjection, schreibender Teil
// (Konzept_FilterInjection_2026-12-11, Kapitel 5.1, Entscheide E6/E7),
// OHNE ToolsAPI und ohne Parser (laeuft im FPC-Pruefstand). Den Adapter
// (Map, SysUtils-Einfuegung) traegt uRdxFixTable; die Vorlagen der Rang 2-4
// (OnFilterRecord, Locate) baut uRdxFilterTemplate auf demselben Leser
// (ReadStatement).
//
// WARUM ES KEINEN PARAMETER GIBT: TDataSet.Filter ist ein Ausdruck in der
// Filter-Grammatik des DataSets (FireDAC, ADO, TClientDataSet), kein SQL
// mit Parameterkanal. Ein Wert aus der Eingabe, der zwischen Filter-Quotes
// steht, beendet den String mit einem eigenen Apostroph und haengt
// beliebige Bedingungen an. Die einzige rein lexikalische, eindeutige
// Umformung ist das Maskieren mit QuotedStr - es verdoppelt die Apostrophe
// genau so, wie die Filter-Grammatik sie liest.
//
// DIE UMFORMUNGEN
//   Form A    'Name = ''' + X + ''''          -> 'Name = ' + QuotedStr(X)
//   Form B    'Name LIKE ''%' + X + '%'''     -> 'Name LIKE ' + QuotedStr('%' + X + '%')
//             (Text zwischen Quote und Wert wandert mit in QuotedStr;
//             Wildcards in der EINGABE bleiben wirksam - Hinweis im Menue,
//             Entscheid E6)
//   Format    Format('Name = ''%s''', [X])     -> Format('Name = %s', [QuotedStr(X)])
//             nur wenn genau EIN %s zwischen ''...'' steht
//   Nackt     'Name = ' + X                   -> 'Name = ' + QuotedStr(X)
//             Format('Name = %s', [X])         -> Format('Name = %s', [QuotedStr(X)])
//             (Review 2026-12-16: der Wert steht OHNE Filter-Quotes an
//             einer Wert-Position, z. B. Obj.ToString, VarToStr(V), ein
//             Funktionsaufruf - im Filter steht danach ein Text-Literal.
//             Fuer ein Zahlenfeld ist der zweite Eintrag gedacht.)
//   Rang 1b   'ID = ' + X                     -> 'ID = ' + IntToStr(StrToInt(X))
//             (zweiter Eintrag; EConvertError bei einer Nicht-Zahl)
// Die Ersetzungen schneiden nur die Quotes aus den Literalen und legen den
// Aufruf um den Wert - Leerraum und Zeilenumbrueche zwischen den Gliedern
// bleiben, auch bei einer Anweisung ueber mehrere Zeilen.
//
// WAS ABLEHNT (Grund im Menue, Eintrag ausgegraut): schon maskiert
// (QuotedStr, AnsiQuotedStr, StringReplace/ReplaceStr, .Replace(..)), zwei
// Werte zwischen einem Quote-Paar, der Wert an einer Feldnamen-Position
// ('[' + X + '] = 1', "..."), unausgeglichene Quotes, Quotes in der
// Schreibweise #39/Chr(39) (Entscheid E7: die schreibende Hilfe kennt nur
// ''), ein Kommentar oder mehrzeiliger String in der Anweisung, der
// Filtertext aus einer Variablen (FA_FORM 'var' - maskiert wird dort, wo
// die Variable entsteht) und der ganze Filter aus der Eingabe ('whole').
//
// EINGANG: FixArgs des Detektors (FA_EXPR der unsichere Operand wie
// geschrieben, FA_FORM die Form, Col die Spalte der Zuweisung). Den Ersatz
// rechnet der Planer aus dem Quelltext der Anweisung, nie aus der Meldung.

interface

uses
  uRdxCodeMap,      // TRdxCodeMap, TRdxFindingText
  uRdxBufferMath;   // TRdxEdit

const
  // Gruende (msgids, uebersetzt mit uRdxText._ an der Verwendung).
  R_FQ_NO_ASSIGN = 'no assignment ".Filter :=" on the reported line';
  R_FQ_TWO_ASSIGN = 'more than one assignment ".Filter :=" on the reported '
    + 'line';
  R_FQ_COMMENT = 'a comment or directive stands inside the filter '
    + 'expression';
  R_FQ_MULTI_STRING = 'the filter expression contains a multi-line string';
  R_FQ_NO_END = 'the end of the filter statement is not safe to read';
  R_FQ_NO_OPERAND = 'the value %s is not a part of the filter expression';
  R_FQ_VAR = 'the filter text comes from the variable %s - mask the value '
    + 'where it is built';
  R_FQ_WHOLE = 'the whole filter comes from the input - there is no single '
    + 'value to mask';
  R_FQ_MASKED = 'the value %s is already masked';
  R_FQ_TWO = 'two values stand between one pair of quotes';
  R_FQ_UNBALANCED = 'the quotes around %s are not balanced';
  R_FQ_CHAR_QUOTE = 'the quotes are written as #39 or Chr(39) - the rewrite '
    + 'only handles the '''' spelling';
  R_FQ_IDENT = '%s stands at a field name position, not at a value';
  R_FQ_LITERAL = 'the text literal next to %s has a form the rewrite does '
    + 'not handle';
  R_FQ_QUOTE_NEAR = 'a quote stands next to %s inside the quotes';
  R_FQ_FORMAT_SPEC = 'the Format pattern does not hold exactly one plain '
    + 'string placeholder between quotes';
  R_FQ_QUOTED = '%s stands in quotes - masking with QuotedStr fits';
  R_FQ_NUMBER = '%s is a number already';
  R_FQ_NUMBER_FORMAT = 'the value is an argument of Format - write the '
    + 'number conversion there';
  // Hinweise im Menue.
  H_FQ_QUOTED = 'the value goes into the filter as quoted text - a quote '
    + 'in the input no longer ends the string';
  H_FQ_WILDCARD = 'the value goes into the filter as quoted text; '
    + 'wildcards % and * in the input stay active';
  H_FQ_BARE = 'the value goes into the filter as a quoted text value - for '
    + 'a number field force a number instead';
  H_FQ_NUMBER = 'StrToInt raises EConvertError for an input that is not a '
    + 'number';

type
  // Ein Glied der '+'-Kette rechts vom 'Filter :=' (bzw. ein Argument von
  // Format). Spalten 1-basiert, ToCol hinter dem letzten Zeichen.
  TRdxFilterTerm = record
    Text      : string;    // wie geschrieben; Zeilen mit #10 verbunden
    IsLiteral : Boolean;   // reines String-Literal (auch mit #nn)
    Value     : string;    // der Wert (nur IsLiteral)
    CharQuote : Boolean;   // #39/#$27 im Literal oder Chr(39)/Char(39)
    FromLine, FromCol, ToLine, ToCol : Integer;
  end;
  TRdxFilterTerms = TArray<TRdxFilterTerm>;

  // Die gelesene Anweisung 'Empfaenger.Filter := <Ausdruck>;'.
  TRdxFilterStmt = record
    Receiver : string;            // 'FDQuery1', 'DM.qryKunden'
    Line     : Integer;           // Zeile der Zuweisung
    Indent   : string;            // Einzug dieser Zeile, Tabs bleiben
    Terms    : TRdxFilterTerms;   // die '+'-Kette
    // Format('..', [..]) als einziges Glied: Muster und Argumente.
    IsFormat : Boolean;
    Pattern  : TRdxFilterTerm;
    Args     : TRdxFilterTerms;
  end;

  // Ein Platzhalter im Muster von Format: Stelle im Wert des Musters
  // (1-basiert), Laenge, Typbuchstabe (klein) und ob er schlicht ist
  // (ohne Index, Breite, Genauigkeit).
  TRdxFormatSpec = record
    Start : Integer;
    Len   : Integer;
    Kind  : Char;
    Plain : Boolean;
  end;
  TRdxFormatSpecs = TArray<TRdxFormatSpec>;

  // Was der Planer liefert: die Ersetzungen (ein Undo-Schritt), der Wert
  // wie geschrieben (Menuetext '%s') und der Hinweis (uebersetzt).
  TRdxFilterQuotePlan = record
    Edits : TArray<TRdxEdit>;
    Name  : string;
    Hint  : string;
  end;

  TRdxFilterQuoteFix = class
  public
    // Liest die Zuweisung '.Filter :=' auf ALine (ab Spalte ACol, 0 =
    // ganze Zeile) samt ihrer rechten Seite bis zum ';' (auch ueber
    // Zeilen). False mit Grund (uebersetzt).
    class function ReadStatement(AMap: TRdxCodeMap; ALine, ACol: Integer;
      out AStmt: TRdxFilterStmt; out AReason: string): Boolean; static;

    // Rang 1: den Wert zwischen Filter-Quotes in QuotedStr(..) legen.
    class function QuoteValue(AMap: TRdxCodeMap; ALine: Integer;
      const AMessage: TRdxFindingText; out APlan: TRdxFilterQuotePlan;
      out AReason: string): Boolean; static;

    // Rang 1b: den nackten Wert in IntToStr(StrToInt(..)) legen.
    class function ForceNumber(AMap: TRdxCodeMap; ALine: Integer;
      const AMessage: TRdxFindingText; out APlan: TRdxFilterQuotePlan;
      out AReason: string): Boolean; static;

    // Die Platzhalter eines Format-Musters (Wert, nicht Quelltext); '%%'
    // ist keiner. False bei einem '%' ohne Typbuchstaben.
    class function FormatSpecsOf(const APattern: string;
      out ASpecs: TRdxFormatSpecs): Boolean; static;

    // Steht das Glied fuer ein Quote in der Schreibweise #39/Chr(39)?
    class function IsCharQuoteTerm(const ATerm: TRdxFilterTerm): Boolean;
      static;

    // Der Operand ATerm ist schon maskiert (QuotedStr, StringReplace ...)?
    class function IsMasked(const AText: string): Boolean; static;

    // Index des Glieds, das AExpr ist (Vergleich ohne Leerraum, klein);
    // AExpr = '': das erste Glied, das kein Literal ist. -1 ohne.
    class function OperandIndex(const ATerms: TRdxFilterTerms;
      const AExpr: string): Integer; static;
  end;

implementation

uses
  System.SysUtils,
  uFixArgs,         // FA_EXPR, FA_FORM
  uRefactorInfo,    // TRefactorSpan.Make, ROLE_OPERAND
  uRdxRecipes,      // DecodeLiteral, EncodeLiteral, JudgeOperand
  uRdxText;         // _(): in die reDelphix-Sprache, nie uLocalization

const
  SPAN_218 = 'sca218';
  FORM_VAR = 'var';
  FORM_WHOLE = 'whole';
  QUOTE = '''';
  // Der Aufruf, den Rang 1 um den Wert legt.
  QUOTED_OPEN = 'QuotedStr(';
  // Woerter, die eine Anweisung ohne ';' beenden.
  STMT_ENDERS: array[0..4] of string = ('end', 'else', 'until', 'except',
    'finally');
  // Aufrufe, die den Wert schon maskieren (Kopf klein, ohne Leerraum).
  MASK_HEADS: array[0..5] of string = ('quotedstr(', 'ansiquotedstr(',
    'stringreplace(', 'replacestr(', 'replacetext(', 'system.sysutils.quotedstr(');
  MASK_PARTS: array[0..2] of string = ('.replace(', '.quotedstring',
    'escape');
  CHAR_QUOTES: array[0..3] of string = ('chr(39)', 'char(39)', 'chr($27)',
    'char($27)');
  // Zahl-Umwandlungen, die der Rang 1b nicht noch einmal umwandelt.
  NUMBER_HEADS: array[0..3] of string = ('inttostr(', 'floattostr(',
    'currtostr(', 'uinttostr(');

type
  TFqKind = (qkLit, qkWord, qkNum, qkSym);

  TFqTok = record
    Kind   : TFqKind;
    Text   : string;     // Wort klein, sonst wie geschrieben
    Line   : Integer;
    Col    : Integer;
    EndCol : Integer;    // hinter dem letzten Zeichen
  end;
  TFqToks = TArray<TFqTok>;

  // Zustand des Filter-Lexers (Quotes der Filter-Grammatik).
  TFqState = (fsOut, fsQuote, fsDQuote, fsBracket);

{ ---- Text-Helfer ---- }

function IsDigitCh(C: Char): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IsHexCh(C: Char): Boolean;
begin
  Result := IsDigitCh(C) or ((C >= 'a') and (C <= 'f'))
    or ((C >= 'A') and (C <= 'F'));
end;

function StartsWithText(const S, APrefix: string): Boolean;
begin
  Result := Copy(S, 1, Length(APrefix)) = APrefix;
end;

function EndsWithText(const S, ASuffix: string): Boolean;
begin
  Result := (Length(S) >= Length(ASuffix))
    and (Copy(S, Length(S) - Length(ASuffix) + 1, MaxInt) = ASuffix);
end;

// Der Rohtext von (ALine1, ACol1) bis vor (ALine2, ACol2), Zeilen mit #10.
function RawRange(AMap: TRdxCodeMap; ALine1, ACol1, ALine2,
  ACol2: Integer): string;
var
  Li : Integer;
begin
  if ALine1 = ALine2 then
    Exit(Copy(AMap.Raw(ALine1), ACol1, ACol2 - ACol1));
  Result := Copy(AMap.Raw(ALine1), ACol1, MaxInt);
  for Li := ALine1 + 1 to ALine2 - 1 do
    Result := Result + #10 + AMap.Raw(Li);
  Result := Result + #10 + Copy(AMap.Raw(ALine2), 1, ACol2 - 1);
end;

// Eine Ersetzung von (ALine1, ACol1) bis vor (ALine2, ACol2).
function EditOf(AMap: TRdxCodeMap; ALine1, ACol1, ALine2, ACol2: Integer;
  const ANew: string): TRdxEdit;
begin
  Result.Span := TRefactorSpan.Make(SPAN_218, ALine1, ACol1, ALine2, ACol2);
  Result.Expected := RawRange(AMap, ALine1, ACol1, ALine2, ACol2);
  Result.NewText := ANew;
end;

procedure AddTok(var AToks: TFqToks; AKind: TFqKind; const AText: string;
  ALine, ACol, AEndCol: Integer);
var
  n : Integer;
begin
  n := Length(AToks);
  SetLength(AToks, n + 1);
  AToks[n].Kind := AKind;
  AToks[n].Text := AText;
  AToks[n].Line := ALine;
  AToks[n].Col := ACol;
  AToks[n].EndCol := AEndCol;
end;

{ ---- Der Leser der Anweisung ---- }

// Die Zuweisung '.Filter :=' auf ALine ab ACol: das Token ':=' und davor
// der Empfaenger. Genau eine; '' oder der Grund.
function FindAssign(AMap: TRdxCodeMap; ALine, ACol: Integer;
  out AAssign: TRdxToken; out AReceiver: string): string;
var
  T, F, D, P : TRdxToken;
  Found      : Integer;
begin
  Result := '';
  Found := 0;
  AReceiver := '';
  AAssign := Default(TRdxToken);
  if (ALine < 1) or (ALine > AMap.LineCount) then
    Exit(_(R_FQ_NO_ASSIGN));
  if ACol < 1 then ACol := 1;
  T := NextToken(AMap, ALine, ACol);
  while (T.Low <> '') and (T.Line = ALine) do
  begin
    if T.Low = ':=' then
    begin
      F := Before(AMap, T);
      D := Before(AMap, F);
      if (F.Low = 'filter') and (D.Low = '.') and (D.Line = ALine) then
      begin
        Inc(Found);
        if Found = 1 then
        begin
          AAssign := T;
          // Der Pfad davor: Wort ('.' Wort)*.
          P := Before(AMap, D);
          while P.IsWord and (P.Line = ALine) do
          begin
            if AReceiver <> '' then
              AReceiver := '.' + AReceiver;
            AReceiver := Copy(AMap.Raw(ALine), P.Col, P.Len) + AReceiver;
            D := Before(AMap, P);
            if (D.Low <> '.') or (D.Line <> ALine) then Break;
            P := Before(AMap, D);
          end;
        end;
      end;
    end;
    T := After(AMap, T);
  end;
  if (Found = 0) or (AReceiver = '') then
    Result := _(R_FQ_NO_ASSIGN)
  else if Found > 1 then
    Result := _(R_FQ_TWO_ASSIGN);
end;

// Die Token der rechten Seite ab (ALine, ACol) bis zum ';' (bzw. end,
// else ...) auf Tiefe 0. Literale ohne Leerraum dazwischen ('a'#13'b')
// sind EIN Token. '' oder der Grund.
function ScanRhs(AMap: TRdxCodeMap; ALine, ACol: Integer;
  out AToks: TFqToks): string;
var
  Li, Co, N, Depth : Integer;
  S, W             : string;
  C                : Char;
  Done             : Boolean;
  Merged           : TFqToks;
  i                : Integer;
begin
  Result := '';
  AToks := nil;
  Depth := 0;
  Li := ALine;
  Co := ACol;
  Done := False;
  while (Li <= AMap.LineCount) and not Done do
  begin
    S := AMap.Raw(Li);
    while (Co <= Length(S)) and not Done do
    begin
      C := S[Co];
      case AMap.ClassAt(Li, Co) of
        'k':
          Exit(_(R_FQ_COMMENT));
        's':
          begin
            N := Co;
            while (N <= Length(S)) and (AMap.ClassAt(Li, N) = 's') do
              Inc(N);
            if (N > Length(S)) and AMap.StartsInside(Li + 1) then
              Exit(_(R_FQ_MULTI_STRING));
            AddTok(AToks, qkLit, Copy(S, Co, N - Co), Li, Co, N);
            Co := N;
          end;
      else
        if IsBlank(C) then
          Inc(Co)
        else if (C = '#') and ((CharAt(S, Co + 1) = '$')
          or IsDigitCh(CharAt(S, Co + 1))) then
        begin
          N := Co + 1;
          if CharAt(S, N) = '$' then
          begin
            Inc(N);
            while IsHexCh(CharAt(S, N)) do Inc(N);
          end
          else
            while IsDigitCh(CharAt(S, N)) do Inc(N);
          AddTok(AToks, qkLit, Copy(S, Co, N - Co), Li, Co, N);
          Co := N;
        end
        else if IsIdentStart(C) or (C = '&') then
        begin
          N := Co + 1;
          while IsIdentChar(CharAt(S, N)) do Inc(N);
          W := LowerCase(Copy(S, Co, N - Co));
          if (Depth = 0) and InList(W, STMT_ENDERS) then
            Done := True
          else
          begin
            AddTok(AToks, qkWord, W, Li, Co, N);
            Co := N;
          end;
        end
        else if IsDigitCh(C) or (C = '$') then
        begin
          N := Co + 1;
          while IsIdentChar(CharAt(S, N))
            or ((CharAt(S, N) = '.') and IsDigitCh(CharAt(S, N + 1))) do
            Inc(N);
          AddTok(AToks, qkNum, Copy(S, Co, N - Co), Li, Co, N);
          Co := N;
        end
        else if (C = ';') and (Depth = 0) then
          Done := True
        else
        begin
          N := Co + 1;
          if (Pos(Copy(S, Co, 2), ':=|<>|<=|>=|..') > 0)
             and (Length(Copy(S, Co, 2)) = 2) then
            N := Co + 2;
          if (C = '(') or (C = '[') then
            Inc(Depth)
          else if (C = ')') or (C = ']') then
          begin
            Dec(Depth);
            if Depth < 0 then
              Exit(_(R_FQ_NO_END));
          end;
          AddTok(AToks, qkSym, Copy(S, Co, N - Co), Li, Co, N);
          Co := N;
        end;
      end;
    end;
    if not Done then
    begin
      Inc(Li);
      Co := 1;
    end;
  end;
  if not Done or (Length(AToks) = 0) or (Depth <> 0) then
    Exit(_(R_FQ_NO_END));
  // Literale ohne Leerraum dazwischen zusammenlegen.
  Merged := nil;
  for i := 0 to High(AToks) do
    if (Length(Merged) > 0) and (AToks[i].Kind = qkLit)
       and (Merged[High(Merged)].Kind = qkLit)
       and (Merged[High(Merged)].Line = AToks[i].Line)
       and (Merged[High(Merged)].EndCol = AToks[i].Col) then
    begin
      Merged[High(Merged)].Text := Merged[High(Merged)].Text + AToks[i].Text;
      Merged[High(Merged)].EndCol := AToks[i].EndCol;
    end
    else
    begin
      SetLength(Merged, Length(Merged) + 1);
      Merged[High(Merged)] := AToks[i];
    end;
  AToks := Merged;
end;

// Ein Glied aus den Token AFrom..ATo.
function TermOf(AMap: TRdxCodeMap; const AToks: TFqToks;
  AFrom, ATo: Integer): TRdxFilterTerm;
var
  Low : string;
begin
  Result := Default(TRdxFilterTerm);
  Result.FromLine := AToks[AFrom].Line;
  Result.FromCol := AToks[AFrom].Col;
  Result.ToLine := AToks[ATo].Line;
  Result.ToCol := AToks[ATo].EndCol;
  Result.Text := RawRange(AMap, Result.FromLine, Result.FromCol,
    Result.ToLine, Result.ToCol);
  Result.IsLiteral := (AFrom = ATo) and (AToks[AFrom].Kind = qkLit)
    and TRdxRecipes.DecodeLiteral(Result.Text, Result.Value);
  Low := LowerCase(Result.Text);
  if Result.IsLiteral then
    Result.CharQuote := (Pos('#39', Low) > 0) or (Pos('#$27', Low) > 0)
  else
    Result.CharQuote := InList(Squeezed(Result.Text), CHAR_QUOTES);
end;

// Die Glieder AToks[AFrom..ATo], getrennt an ASep auf Tiefe 0 (bezogen
// auf AFrom). False bei einem leeren Glied.
function SplitAt(AMap: TRdxCodeMap; const AToks: TFqToks; AFrom, ATo: Integer;
  const ASep: string; out ATerms: TRdxFilterTerms): Boolean;
var
  i, Start, Depth : Integer;

  function Flush(AEnd: Integer): Boolean;
  begin
    Result := AEnd >= Start;
    if Result then
    begin
      SetLength(ATerms, Length(ATerms) + 1);
      ATerms[High(ATerms)] := TermOf(AMap, AToks, Start, AEnd);
    end;
  end;

begin
  ATerms := nil;
  Result := False;
  Depth := 0;
  Start := AFrom;
  for i := AFrom to ATo do
    if AToks[i].Kind = qkSym then
    begin
      if (AToks[i].Text = '(') or (AToks[i].Text = '[') then
        Inc(Depth)
      else if (AToks[i].Text = ')') or (AToks[i].Text = ']') then
        Dec(Depth)
      else if (Depth = 0) and (AToks[i].Text = ASep) then
      begin
        if not Flush(i - 1) then Exit;
        Start := i + 1;
      end;
    end;
  Result := Flush(ATo);
end;

// Die schliessende Klammer zu AToks[AOpen] ('(' bzw. '['), -1 ohne.
function CloserOf(const AToks: TFqToks; AOpen: Integer): Integer;
var
  i, Depth : Integer;
begin
  Depth := 0;
  for i := AOpen to High(AToks) do
    if AToks[i].Kind = qkSym then
    begin
      if (AToks[i].Text = '(') or (AToks[i].Text = '[') then
        Inc(Depth)
      else if (AToks[i].Text = ')') or (AToks[i].Text = ']') then
      begin
        Dec(Depth);
        if Depth = 0 then Exit(i);
      end;
    end;
  Result := -1;
end;

// Format('..', [..] [, FS]) als ganze rechte Seite? Dann Muster und
// Argumente in AStmt.
procedure ReadFormat(AMap: TRdxCodeMap; const AToks: TFqToks;
  var AStmt: TRdxFilterStmt);
var
  i, Open, Close, ArgOpen, ArgClose : Integer;
  Outer, Inner                      : TRdxFilterTerms;
begin
  // Kopf: Wort ('.' Wort)*, das letzte 'format'.
  i := 0;
  while (i <= High(AToks)) and (AToks[i].Kind = qkWord) do
  begin
    if (i < High(AToks)) and (AToks[i + 1].Text = '.') then
      Inc(i, 2)
    else
      Break;
  end;
  if (i > High(AToks) - 1) or (AToks[i].Kind <> qkWord)
     or (AToks[i].Text <> 'format') or (AToks[i + 1].Text <> '(') then
    Exit;
  Open := i + 1;
  Close := CloserOf(AToks, Open);
  if Close <> High(AToks) then Exit;
  if not SplitAt(AMap, AToks, Open + 1, Close - 1, ',', Outer) then Exit;
  if (Length(Outer) < 2) or not Outer[0].IsLiteral then Exit;
  // Das zweite Argument: '[' .. ']'.
  ArgOpen := -1;
  for i := Open + 1 to Close - 1 do
    if (AToks[i].Line = Outer[1].FromLine) and (AToks[i].Col = Outer[1].FromCol) then
    begin
      ArgOpen := i;
      Break;
    end;
  if (ArgOpen < 0) or (AToks[ArgOpen].Text <> '[') then Exit;
  ArgClose := CloserOf(AToks, ArgOpen);
  if (ArgClose < 0) or (AToks[ArgClose].Line <> Outer[1].ToLine)
     or (AToks[ArgClose].EndCol <> Outer[1].ToCol) then Exit;
  if ArgClose = ArgOpen + 1 then Exit;
  if not SplitAt(AMap, AToks, ArgOpen + 1, ArgClose - 1, ',', Inner) then Exit;
  AStmt.IsFormat := True;
  AStmt.Pattern := Outer[0];
  AStmt.Args := Inner;
end;

class function TRdxFilterQuoteFix.ReadStatement(AMap: TRdxCodeMap;
  ALine, ACol: Integer; out AStmt: TRdxFilterStmt;
  out AReason: string): Boolean;
var
  Assign : TRdxToken;
  Toks   : TFqToks;
begin
  Result := False;
  AStmt := Default(TRdxFilterStmt);
  AReason := FindAssign(AMap, ALine, ACol, Assign, AStmt.Receiver);
  if AReason <> '' then Exit;
  AStmt.Line := ALine;
  AStmt.Indent := IndentOf(AMap.Raw(ALine));
  AReason := ScanRhs(AMap, Assign.Line, Assign.EndCol, Toks);
  if AReason <> '' then Exit;
  if not SplitAt(AMap, Toks, 0, High(Toks), '+', AStmt.Terms) then
  begin
    AReason := _(R_FQ_NO_END);
    Exit;
  end;
  if Length(AStmt.Terms) = 1 then
    ReadFormat(AMap, Toks, AStmt);
  Result := True;
end;

{ ---- Bausteine ---- }

class function TRdxFilterQuoteFix.IsCharQuoteTerm(
  const ATerm: TRdxFilterTerm): Boolean;
begin
  Result := ATerm.CharQuote;
end;

class function TRdxFilterQuoteFix.IsMasked(const AText: string): Boolean;
var
  Low, H : string;
begin
  Low := Squeezed(AText);
  for H in MASK_HEADS do
    if StartsWithText(Low, H) then Exit(True);
  for H in MASK_PARTS do
    if Pos(H, Low) > 0 then Exit(True);
  Result := False;
end;

class function TRdxFilterQuoteFix.OperandIndex(const ATerms: TRdxFilterTerms;
  const AExpr: string): Integer;
var
  i   : Integer;
  Key : string;
begin
  Key := Squeezed(AExpr);
  for i := 0 to High(ATerms) do
    if not ATerms[i].IsLiteral and not ATerms[i].CharQuote
       and ((Key = '') or (Squeezed(ATerms[i].Text) = Key)) then
      Exit(i);
  Result := -1;
end;

class function TRdxFilterQuoteFix.FormatSpecsOf(const APattern: string;
  out ASpecs: TRdxFormatSpecs): Boolean;
var
  i, j, n : Integer;
  C       : Char;
begin
  ASpecs := nil;
  Result := False;
  i := 1;
  while i <= Length(APattern) do
  begin
    if APattern[i] <> '%' then
    begin
      Inc(i);
      Continue;
    end;
    if CharAt(APattern, i + 1) = '%' then
    begin
      Inc(i, 2);
      Continue;
    end;
    // %[index:][-][width][.prec]type
    j := i + 1;
    while (j <= Length(APattern))
      and CharInSet(APattern[j], ['0'..'9', ':', '-', '.', '*']) do
      Inc(j);
    if j > Length(APattern) then Exit;
    C := APattern[j];
    if (C >= 'A') and (C <= 'Z') then
      C := Chr(Ord(C) + 32);
    if not CharInSet(C, ['d', 'u', 'e', 'f', 'g', 'n', 'm', 'p', 's', 'x']) then
      Exit;
    n := Length(ASpecs);
    SetLength(ASpecs, n + 1);
    ASpecs[n].Start := i;
    ASpecs[n].Len := j - i + 1;
    ASpecs[n].Kind := C;
    ASpecs[n].Plain := j = i + 1;
    i := j + 1;
  end;
  Result := True;
end;

// Der Filtertext der Glieder 0..AUpTo - 1 (Werte der Literale; Chr(39)
// als Quote; jeder andere Operand als #1) und je Zeichen das Glied.
procedure FilterTextBefore(const ATerms: TRdxFilterTerms; AUpTo: Integer;
  out AText: string; out ATermOf: TArray<Integer>);
var
  i, j : Integer;
  Add  : string;
begin
  AText := '';
  ATermOf := nil;
  for i := 0 to AUpTo - 1 do
  begin
    if ATerms[i].IsLiteral then
      Add := ATerms[i].Value
    else if ATerms[i].CharQuote then
      Add := QUOTE
    else
      Add := #1;
    for j := 1 to Length(Add) do
    begin
      SetLength(ATermOf, Length(ATermOf) + 1);
      ATermOf[High(ATermOf)] := i;
    end;
    AText := AText + Add;
  end;
end;

// Der Zustand des Filter-Lexers am Ende von AText; AOpen = Stelle des
// oeffnenden Quotes bei fsQuote.
function StateAtEnd(const AText: string; out AOpen: Integer): TFqState;
var
  i : Integer;
  C : Char;
begin
  Result := fsOut;
  AOpen := 0;
  i := 1;
  while i <= Length(AText) do
  begin
    C := AText[i];
    case Result of
      fsOut:
        if C = QUOTE then
        begin
          Result := fsQuote;
          AOpen := i;
        end
        else if C = '"' then
          Result := fsDQuote
        else if C = '[' then
          Result := fsBracket;
      fsQuote:
        if C = QUOTE then
        begin
          if CharAt(AText, i + 1) = QUOTE then
            Inc(i)
          else
            Result := fsOut;
        end;
      fsDQuote:
        if C = '"' then Result := fsOut;
      fsBracket:
        if C = ']' then Result := fsOut;
    end;
    Inc(i);
  end;
end;

// Steht der Operand hinter ATail (Filtertext davor, fsOut) an einer
// Wert-Position - hinter einem Vergleich, LIKE oder in einer IN-Liste?
function AtValuePosition(const ATail: string): Boolean;
var
  T : string;
begin
  T := LowerCase(TrimRight(ATail));
  if T = '' then Exit(False);
  Result := CharInSet(T[Length(T)], ['=', '<', '>', '(', ','])
    or (EndsWithText(T, 'like') and ((Length(T) = 4)
      or not IsIdentChar(T[Length(T) - 4])));
end;

// Klebt das Glied nach dem Operanden an ihm wie ein Bezeichner?
function GluedAfter(const ATerms: TRdxFilterTerms; AK: Integer): Boolean;
var
  V : string;
begin
  Result := False;
  if AK + 1 > High(ATerms) then Exit;
  if not ATerms[AK + 1].IsLiteral then Exit(True);
  V := ATerms[AK + 1].Value;
  Result := (V <> '') and (IsIdentChar(V[1]) or CharInSet(V[1], ['.', '[',
    '"', '''']));
end;

function HasWildcard(const S: string): Boolean;
begin
  Result := (Pos('%', S) > 0) or (Pos('*', S) > 0);
end;

// Der Operand AText als Argument von QuotedStr.
function InQuotedStr(const AText: string): string;
begin
  Result := QUOTED_OPEN + AText + ')';
end;

// Der Anfang 'QuotedStr(<P> + ' bzw. das Ende ' + <S>)' des Aufrufs um den
// Wert; P und S als Literal, leer entfaellt ihr Glied.
function QuotedHead(const APre: string): string;
begin
  Result := QUOTED_OPEN;
  if APre <> '' then
    Result := Result + TRdxRecipes.EncodeLiteral(APre) + ' + ';
end;

function QuotedTail(const ASuf: string): string;
begin
  Result := '';
  if ASuf <> '' then
    Result := ' + ' + TRdxRecipes.EncodeLiteral(ASuf);
  Result := Result + ')';
end;

// Ein Text, der sich im Literal 1:1 so schreibt (ohne Quote, ohne
// Steuerzeichen) - nur dann laesst sich das Literal am Quelltext schneiden.
function PlainInLiteral(const S: string): Boolean;
var
  C : Char;
begin
  for C in S do
    if (C = QUOTE) or (C < ' ') then Exit(False);
  Result := True;
end;

// Ist der Operand schon eine Zahl-Umwandlung (IntToStr(..) ...) oder nach
// seiner Form kein String? Dann maskiert und wandelt ihn keine Hilfe.
function IsNumberOperand(const AText: string): Boolean;
var
  H, Low : string;
begin
  Low := Squeezed(AText);
  for H in NUMBER_HEADS do
    if StartsWithText(Low, H) then Exit(True);
  Result := TRdxRecipes.JudgeOperand(TRdxRecipes.MakePart(ROLE_OPERAND,
    AText)) = ovNonString;
end;

// Klebt der Text hinter einem Format-Platzhalter an ihm (Bezeichner,
// Quote, der naechste Platzhalter)?
function GluedAfterSpec(const ATail: string): Boolean;
begin
  Result := (ATail <> '') and (IsIdentChar(ATail[1])
    or CharInSet(ATail[1], ['.', '[', '"', '''', '%']));
end;

{ ---- Rang 1: QuotedStr ---- }

// Die '+'-Kette: der Wert AK steht OHNE Filter-Quotes an einer Wert-
// Position ('Name = ' + Obj.ToString) - er bekommt QuotedStr(..) und steht
// danach als Text-Literal im Filter.
function QuoteBare(AMap: TRdxCodeMap; const AStmt: TRdxFilterStmt;
  AK: Integer; var APlan: TRdxFilterQuotePlan; out AReason: string): Boolean;
var
  Op     : TRdxFilterTerm;
  Before : string;
  Owners : TArray<Integer>;
begin
  Result := False;
  Op := AStmt.Terms[AK];
  FilterTextBefore(AStmt.Terms, AK, Before, Owners);
  if not AtValuePosition(Before) or GluedAfter(AStmt.Terms, AK) then
  begin
    AReason := _(R_FQ_IDENT, [Op.Text]);
    Exit;
  end;
  if IsNumberOperand(Op.Text) then
  begin
    AReason := _(R_FQ_NUMBER, [Op.Text]);
    Exit;
  end;
  SetLength(APlan.Edits, 1);
  APlan.Edits[0] := EditOf(AMap, Op.FromLine, Op.FromCol, Op.ToLine, Op.ToCol,
    InQuotedStr(Op.Text));
  APlan.Hint := _(H_FQ_BARE);
  Result := True;
end;

// Die '+'-Kette: der Wert AK zwischen Filter-Quotes.
function QuoteConcat(AMap: TRdxCodeMap; const AStmt: TRdxFilterStmt;
  AK: Integer; var APlan: TRdxFilterQuotePlan; out AReason: string): Boolean;
var
  Terms           : TRdxFilterTerms;
  F, P, S, V, X   : string;
  Owners          : TArray<Integer>;
  Open, q         : Integer;
  SrcL, SrcR      : string;
  SufL, PreR      : string;
  RestL, RestR    : string;
  Op, L, R        : TRdxFilterTerm;
  Between, NewTxt : string;
  CutCol          : Integer;
  State           : TFqState;
begin
  Result := False;
  Terms := AStmt.Terms;
  Op := Terms[AK];
  X := Op.Text;
  // E7: Quotes als #39/Chr(39) neben dem Wert schreibt die Hilfe nicht um.
  if ((AK > 0) and Terms[AK - 1].CharQuote)
     or ((AK < High(Terms)) and Terms[AK + 1].CharQuote) then
  begin
    AReason := _(R_FQ_CHAR_QUOTE);
    Exit;
  end;
  FilterTextBefore(Terms, AK, F, Owners);
  State := StateAtEnd(F, Open);
  if State in [fsDQuote, fsBracket] then
  begin
    AReason := _(R_FQ_IDENT, [X]);
    Exit;
  end;
  if State = fsOut then
    Exit(QuoteBare(AMap, AStmt, AK, APlan, AReason));
  // fsQuote: das oeffnende Quote muss im Literal direkt davor stehen.
  if (AK = 0) or (Owners[Open - 1] <> AK - 1) or not Terms[AK - 1].IsLiteral then
  begin
    AReason := _(R_FQ_TWO);
    Exit;
  end;
  P := Copy(F, Open + 1, MaxInt);
  if Pos(QUOTE, P) > 0 then
  begin
    AReason := _(R_FQ_QUOTE_NEAR, [X]);
    Exit;
  end;
  // Rechts: ein Literal, das das Quote schliesst.
  if AK = High(Terms) then
  begin
    AReason := _(R_FQ_UNBALANCED, [X]);
    Exit;
  end;
  if not Terms[AK + 1].IsLiteral then
  begin
    AReason := _(R_FQ_TWO);
    Exit;
  end;
  V := Terms[AK + 1].Value;
  q := Pos(QUOTE, V);
  if q = 0 then
  begin
    if AK + 1 < High(Terms) then
      AReason := _(R_FQ_TWO)
    else
      AReason := _(R_FQ_UNBALANCED, [X]);
    Exit;
  end;
  if CharAt(V, q + 1) = QUOTE then
  begin
    AReason := _(R_FQ_QUOTE_NEAR, [X]);
    Exit;
  end;
  S := Copy(V, 1, q - 1);
  if not PlainInLiteral(P) or not PlainInLiteral(S) then
  begin
    AReason := _(R_FQ_LITERAL, [X]);
    Exit;
  end;
  // Die Literale am Quelltext schneiden: links endet es auf ''P', rechts
  // beginnt es mit 'S''.
  L := Terms[AK - 1];
  R := Terms[AK + 1];
  SrcL := L.Text;
  SrcR := R.Text;
  SufL := QUOTE + QUOTE + P + QUOTE;
  PreR := QUOTE + S + QUOTE + QUOTE;
  if not EndsWithText(SrcL, SufL) or not StartsWithText(SrcR, PreR) then
  begin
    AReason := _(R_FQ_LITERAL, [X]);
    Exit;
  end;
  RestL := Copy(SrcL, 1, Length(SrcL) - Length(SufL)) + QUOTE;
  RestR := QUOTE + Copy(SrcR, Length(PreR) + 1, MaxInt);
  SetLength(APlan.Edits, 2);
  // Links: das Literal kuerzen (oder ganz streichen) und QuotedStr( davor.
  if RestL = QUOTE + QUOTE then
    APlan.Edits[0] := EditOf(AMap, L.FromLine, L.FromCol, Op.FromLine,
      Op.FromCol, QuotedHead(P))
  else
  begin
    CutCol := L.ToCol - Length(SufL);
    Between := RawRange(AMap, L.ToLine, L.ToCol, Op.FromLine, Op.FromCol);
    APlan.Edits[0] := EditOf(AMap, L.ToLine, CutCol, Op.FromLine, Op.FromCol,
      QUOTE + Between + QuotedHead(P));
  end;
  // Rechts: ' + S)' hinter den Wert, das Literal kuerzen oder streichen.
  NewTxt := QuotedTail(S);
  if RestR = QUOTE + QUOTE then
    APlan.Edits[1] := EditOf(AMap, Op.ToLine, Op.ToCol, R.ToLine, R.ToCol,
      NewTxt)
  else
  begin
    Between := RawRange(AMap, Op.ToLine, Op.ToCol, R.FromLine, R.FromCol);
    APlan.Edits[1] := EditOf(AMap, Op.ToLine, Op.ToCol, R.FromLine,
      R.FromCol + Length(PreR), NewTxt + Between + QUOTE);
  end;
  if HasWildcard(P) or HasWildcard(S) then
    APlan.Hint := _(H_FQ_WILDCARD)
  else
    APlan.Hint := _(H_FQ_QUOTED);
  Result := True;
end;

// Format('Name = %s', [.., X, ..]): der Platzhalter des Arguments AK steht
// OHNE Filter-Quotes an einer Wert-Position - das Argument bekommt
// QuotedStr, das Muster bleibt. Nur mit schlichten Platzhaltern (ohne
// Index), sonst ist die Zuordnung Platzhalter -> Argument nicht sicher.
// Die Platzhalter liest die Routine selbst aus dem Muster (der Aufrufer
// hat es schon geprueft).
function QuoteFormatBare(AMap: TRdxCodeMap; const AStmt: TRdxFilterStmt;
  AK: Integer; var APlan: TRdxFilterQuotePlan; out AReason: string): Boolean;
var
  Pv, Before : string;
  Arg        : TRdxFilterTerm;
  Open       : Integer;
  Specs      : TRdxFormatSpecs;
  Spec       : TRdxFormatSpec;
begin
  Result := False;
  Pv := AStmt.Pattern.Value;
  Arg := AStmt.Args[AK];
  APlan.Name := Arg.Text;
  if not TRdxFilterQuoteFix.FormatSpecsOf(Pv, Specs) or (AK > High(Specs)) then
  begin
    AReason := _(R_FQ_FORMAT_SPEC);
    Exit;
  end;
  Spec := Specs[AK];
  if Spec.Kind <> 's' then
  begin
    AReason := _(R_FQ_NUMBER, [Arg.Text]);
    Exit;
  end;
  if TRdxFilterQuoteFix.IsMasked(Arg.Text) then
  begin
    AReason := _(R_FQ_MASKED, [Arg.Text]);
    Exit;
  end;
  if IsNumberOperand(Arg.Text) then
  begin
    AReason := _(R_FQ_NUMBER, [Arg.Text]);
    Exit;
  end;
  Before := Copy(Pv, 1, Spec.Start - 1);
  if (StateAtEnd(Before, Open) <> fsOut) or not AtValuePosition(Before)
     or GluedAfterSpec(Copy(Pv, Spec.Start + Spec.Len, MaxInt)) then
  begin
    AReason := _(R_FQ_IDENT, [Arg.Text]);
    Exit;
  end;
  SetLength(APlan.Edits, 1);
  APlan.Edits[0] := EditOf(AMap, Arg.FromLine, Arg.FromCol, Arg.ToLine,
    Arg.ToCol, InQuotedStr(Arg.Text));
  APlan.Hint := _(H_FQ_BARE);
  Result := True;
end;

// Der gemeldete Wert AExpr als Argument von Format, dessen Platzhalter
// nicht in Filter-Quotes steht: sein Index, sonst -1 (auch wenn ein
// Platzhalter einen Index traegt).
function BareFormatArg(const AStmt: TRdxFilterStmt;
  const ASpecs: TRdxFormatSpecs; const AExpr: string): Integer;
var
  i, Open : Integer;
begin
  Result := -1;
  if AExpr = '' then Exit;
  for i := 0 to High(ASpecs) do
    if not ASpecs[i].Plain then Exit;
  i := TRdxFilterQuoteFix.OperandIndex(AStmt.Args, AExpr);
  if (i < 0) or (i > High(ASpecs)) then Exit;
  if StateAtEnd(Copy(AStmt.Pattern.Value, 1, ASpecs[i].Start - 1),
    Open) = fsQuote then Exit;
  Result := i;
end;

// Format('..''%s''..', [.., X, ..]): genau ein schlichtes %s zwischen
// Quotes; es verliert die Quotes, sein Argument bekommt QuotedStr. Steht
// der Platzhalter des gemeldeten Werts ohne Quotes: QuoteFormatBare.
function QuoteFormat(AMap: TRdxCodeMap; const AStmt: TRdxFilterStmt;
  const AExpr: string; var APlan: TRdxFilterQuotePlan;
  out AReason: string): Boolean;
var
  Specs           : TRdxFormatSpecs;
  Pv, F, P, S     : string;
  i, Hit, Open, q : Integer;
  State           : TFqState;
  Needle, Src     : string;
  Arg             : TRdxFilterTerm;
  Spec            : TRdxFormatSpec;
  At              : Integer;
begin
  Result := False;
  Pv := AStmt.Pattern.Value;
  if AStmt.Pattern.CharQuote then
  begin
    AReason := _(R_FQ_CHAR_QUOTE);
    Exit;
  end;
  if not TRdxFilterQuoteFix.FormatSpecsOf(Pv, Specs)
     or (Length(Specs) <> Length(AStmt.Args)) then
  begin
    AReason := _(R_FQ_FORMAT_SPEC);
    Exit;
  end;
  Hit := BareFormatArg(AStmt, Specs, AExpr);
  if Hit >= 0 then
    Exit(QuoteFormatBare(AMap, AStmt, Hit, APlan, AReason));
  // Je Platzhalter der Zustand des Filter-Lexers davor; gesucht: genau
  // einer in Quotes.
  Hit := -1;
  for i := 0 to High(Specs) do
  begin
    F := Copy(Pv, 1, Specs[i].Start - 1);
    State := StateAtEnd(F, Open);
    if State = fsQuote then
    begin
      if Hit >= 0 then
      begin
        AReason := _(R_FQ_FORMAT_SPEC);
        Exit;
      end;
      Hit := i;
    end;
  end;
  if Hit < 0 then
  begin
    AReason := _(R_FQ_FORMAT_SPEC);
    Exit;
  end;
  Spec := Specs[Hit];
  Arg := AStmt.Args[Hit];
  APlan.Name := Arg.Text;
  if not Spec.Plain or (Spec.Kind <> 's') then
  begin
    AReason := _(R_FQ_FORMAT_SPEC);
    Exit;
  end;
  if TRdxFilterQuoteFix.IsMasked(Arg.Text) then
  begin
    AReason := _(R_FQ_MASKED, [Arg.Text]);
    Exit;
  end;
  StateAtEnd(Copy(Pv, 1, Spec.Start - 1), Open);
  P := Copy(Pv, Open + 1, Spec.Start - Open - 1);
  // Rechts vom Platzhalter: bis zum schliessenden Quote.
  S := Copy(Pv, Spec.Start + Spec.Len, MaxInt);
  q := Pos(QUOTE, S);
  if (q = 0) or (CharAt(S, q + 1) = QUOTE) then
  begin
    AReason := _(R_FQ_UNBALANCED, [Arg.Text]);
    Exit;
  end;
  S := Copy(S, 1, q - 1);
  if (Pos(QUOTE, P) > 0) or (Pos('%', StringReplace(P, '%%', '', [rfReplaceAll])) > 0)
     or (Pos('%', StringReplace(S, '%%', '', [rfReplaceAll])) > 0) then
  begin
    AReason := _(R_FQ_TWO);
    Exit;
  end;
  if not PlainInLiteral(P) or not PlainInLiteral(S) then
  begin
    AReason := _(R_FQ_LITERAL, [Arg.Text]);
    Exit;
  end;
  // Am Quelltext des Musters: ''P%sS'' genau einmal.
  Src := AStmt.Pattern.Text;
  Needle := QUOTE + QUOTE + P + Copy(Pv, Spec.Start, Spec.Len) + S + QUOTE
    + QUOTE;
  At := Pos(Needle, Src);
  if (At = 0) or (Pos(Needle, Copy(Src, At + 1, MaxInt)) > 0)
     or (AStmt.Pattern.FromLine <> AStmt.Pattern.ToLine) then
  begin
    AReason := _(R_FQ_LITERAL, [Arg.Text]);
    Exit;
  end;
  SetLength(APlan.Edits, 2);
  APlan.Edits[0] := EditOf(AMap, AStmt.Pattern.FromLine,
    AStmt.Pattern.FromCol + At - 1, AStmt.Pattern.FromLine,
    AStmt.Pattern.FromCol + At - 1 + Length(Needle),
    Copy(Pv, Spec.Start, Spec.Len));
  P := StringReplace(P, '%%', '%', [rfReplaceAll]);
  S := StringReplace(S, '%%', '%', [rfReplaceAll]);
  APlan.Edits[1] := EditOf(AMap, Arg.FromLine, Arg.FromCol, Arg.ToLine,
    Arg.ToCol, QuotedHead(P) + Arg.Text + QuotedTail(S));
  if HasWildcard(P) or HasWildcard(S) then
    APlan.Hint := _(H_FQ_WILDCARD)
  else
    APlan.Hint := _(H_FQ_QUOTED);
  Result := True;
end;

// Gemeinsamer Anfang beider Planer: Form aus FixArgs, Anweisung lesen.
function Prepare(AMap: TRdxCodeMap; ALine: Integer;
  const AMessage: TRdxFindingText; out AStmt: TRdxFilterStmt;
  out AExpr: string; var APlan: TRdxFilterQuotePlan;
  out AReason: string): Boolean;
var
  Form : string;
begin
  Result := False;
  AStmt := Default(TRdxFilterStmt);
  AExpr := AMessage.Args.Get(FA_EXPR);
  Form := AMessage.Args.Get(FA_FORM);
  APlan.Name := AExpr;
  if Form = FORM_VAR then
  begin
    AReason := _(R_FQ_VAR, [AExpr]);
    Exit;
  end;
  if Form = FORM_WHOLE then
  begin
    AReason := _(R_FQ_WHOLE);
    Exit;
  end;
  Result := TRdxFilterQuoteFix.ReadStatement(AMap, ALine,
    AMessage.Args.Col, AStmt, AReason);
end;

class function TRdxFilterQuoteFix.QuoteValue(AMap: TRdxCodeMap;
  ALine: Integer; const AMessage: TRdxFindingText;
  out APlan: TRdxFilterQuotePlan; out AReason: string): Boolean;
var
  Stmt : TRdxFilterStmt;
  Expr : string;
  K    : Integer;
begin
  Result := False;
  APlan := Default(TRdxFilterQuotePlan);
  AReason := '';
  if not Prepare(AMap, ALine, AMessage, Stmt, Expr, APlan, AReason) then
    Exit;
  if Stmt.IsFormat then
    Exit(QuoteFormat(AMap, Stmt, Expr, APlan, AReason));
  K := OperandIndex(Stmt.Terms, Expr);
  if K < 0 then
  begin
    AReason := _(R_FQ_NO_OPERAND, [Expr]);
    Exit;
  end;
  APlan.Name := Stmt.Terms[K].Text;
  if IsMasked(Stmt.Terms[K].Text) then
  begin
    AReason := _(R_FQ_MASKED, [APlan.Name]);
    Exit;
  end;
  Result := QuoteConcat(AMap, Stmt, K, APlan, AReason);
  if not Result then
    APlan.Edits := nil;
end;

{ ---- Rang 1b: Zahl erzwingen ---- }

class function TRdxFilterQuoteFix.ForceNumber(AMap: TRdxCodeMap;
  ALine: Integer; const AMessage: TRdxFindingText;
  out APlan: TRdxFilterQuotePlan; out AReason: string): Boolean;
var
  Stmt   : TRdxFilterStmt;
  Expr   : string;
  K, Opn : Integer;
  F      : string;
  Owners : TArray<Integer>;
  Op     : TRdxFilterTerm;
  State  : TFqState;
begin
  Result := False;
  APlan := Default(TRdxFilterQuotePlan);
  AReason := '';
  if not Prepare(AMap, ALine, AMessage, Stmt, Expr, APlan, AReason) then
    Exit;
  if Stmt.IsFormat then
  begin
    AReason := _(R_FQ_NUMBER_FORMAT);
    Exit;
  end;
  K := OperandIndex(Stmt.Terms, Expr);
  if K < 0 then
  begin
    AReason := _(R_FQ_NO_OPERAND, [Expr]);
    Exit;
  end;
  Op := Stmt.Terms[K];
  APlan.Name := Op.Text;
  if IsMasked(Op.Text) then
  begin
    AReason := _(R_FQ_MASKED, [Op.Text]);
    Exit;
  end;
  if IsNumberOperand(Op.Text) then
  begin
    AReason := _(R_FQ_NUMBER, [Op.Text]);
    Exit;
  end;
  if ((K > 0) and Stmt.Terms[K - 1].CharQuote)
     or ((K < High(Stmt.Terms)) and Stmt.Terms[K + 1].CharQuote) then
  begin
    AReason := _(R_FQ_QUOTED, [Op.Text]);
    Exit;
  end;
  FilterTextBefore(Stmt.Terms, K, F, Owners);
  State := StateAtEnd(F, Opn);
  if State = fsQuote then
  begin
    AReason := _(R_FQ_QUOTED, [Op.Text]);
    Exit;
  end;
  if State in [fsDQuote, fsBracket] then
  begin
    AReason := _(R_FQ_IDENT, [Op.Text]);
    Exit;
  end;
  if not AtValuePosition(F) or GluedAfter(Stmt.Terms, K) then
  begin
    AReason := _(R_FQ_IDENT, [Op.Text]);
    Exit;
  end;
  SetLength(APlan.Edits, 1);
  APlan.Edits[0] := EditOf(AMap, Op.FromLine, Op.FromCol, Op.ToLine, Op.ToCol,
    'IntToStr(StrToInt(' + Op.Text + '))');
  APlan.Hint := _(H_FQ_NUMBER);
  Result := True;
end;

end.
