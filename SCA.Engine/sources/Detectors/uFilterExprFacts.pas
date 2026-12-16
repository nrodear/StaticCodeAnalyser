unit uFilterExprFacts;

// Textlogik der Regel SCA218 DataSetFilterInjection (Konzept_FilterInjection
// 2026-12-11): alles, was sich ohne AST am Text einer Zuweisung
// 'X.Filter := <RHS>' entscheiden laesst - Zerlegung an '+', Dekodierung der
// Literalteile (inkl. #39 / Chr(39), Entscheid E7), Lage eines Operanden im
// Filtertext (zwischen Filter-Quotes oder nackt), Operator davor, Filter-
// Grammatik (Indiz fuer "Empfaenger ist ein DataSet", E3), Dialog-Filter-
// Syntax (Negativ-Gate) und die Klassenlisten.
//
// Rein: haengt nur an SysUtils und laeuft deshalb auch im FPC-Pruefstand
// (SCA.SharedUI/tools/run_fpc_pure.sh uFilterExprFacts). Die AST- und
// Datenfluss-Seite (Deklarationen, Parameter, SCA003-Termlogik) steht in
// uDataSetFilterInjection.

interface

uses
  System.SysUtils;

const
  // Platzhalter fuer einen Nicht-Literal-Operanden im dekodierten Filtertext
  // (Skelett). #1 kommt in Filterausdruecken nicht vor.
  FILTER_OPERAND_MARK = #1;

type
  TFilterExprFacts = class
  public
    // Zerlegt S an den '+' der obersten Ebene (ausserhalb von String-
    // Literalen, runden und eckigen Klammern). Terme getrimmt, leere Terme
    // (fuehrendes unaeres '+') entfallen.
    class function SplitConcat(const S: string): TArray<string>; static;
    // True, wenn Term nur aus Pascal-Literalteilen besteht: '...' (mit ''),
    // #nn, #$hh, Chr(nn)/Char(nn). Decoded ist der Zeichenwert.
    class function TryDecodeLiteral(const Term: string;
      out Decoded: string): Boolean; static;
    // True, wenn der Text vor einem Operanden eine ungerade Zahl Apostrophe
    // traegt - der Operand steht dann INNERHALB eines Filter-Strings.
    class function InsideFilterQuote(const DecodedBefore: string): Boolean; static;
    // Filter-Operator unmittelbar vor dem Operanden: '=', '<>', '<', '>',
    // '<=', '>=', 'like', 'in' oder ''. Steht der Operand im Filter-String,
    // zaehlt der Text vor dessen oeffnendem Quote (Wildcards davor fallen weg).
    class function OperatorBefore(const DecodedBefore: string): string; static;
    // True, wenn ein Operand an der Stelle eines FELDNAMENS steht (Nico
    // 2026-12-11: dort kein SCA218): in [..] oder "..", oder ausserhalb der
    // Filter-Strings ohne Operator davor UND mit einem Vergleich direkt
    // danach ('X + '' = '' + QuotedStr(..)'). Ohne Vergleich danach
    // (S + '' AND ..'') bleibt es ein Wert/Teilfilter.
    class function AtFieldNamePosition(const DecodedBefore,
      DecodedAfter: string): Boolean; static;
    // Filter-Grammatik im Skelett: ein Vergleichsoperator (= <> < > LIKE IN)
    // ausserhalb von Filter-Strings.
    class function HasFilterGrammar(const Skeleton: string): Boolean; static;
    // Dialog-Filter-Syntax 'Beschreibung|*.ext' (Literalteil mit '|' oder
    // '*.') - TOpenDialog.Filter, nie ein DataSet-Filter.
    class function LooksLikeDialogFilter(const Skeleton: string): Boolean; static;
    // Klassenname ohne Unit-Praefix ('FireDAC.Comp.Client.TFDQuery' ->
    // 'TFDQuery'), ohne generische Argumente.
    class function BareClassName(const TypeRef: string): string; static;
    // True, wenn TermLow (klein, getrimmt) KOMPLETT ein Aufruf eines
    // Erzeugers ist, dessen Ergebnis kein Apostroph tragen kann bzw. ihn
    // korrekt verdoppelt (IntToStr, FloatToStr, DateToStr, QuotedStr, ...).
    // Erweiterung gegenueber SCA003 (SAFE_CASTS bleibt dort unveraendert, E5).
    class function IsFilterSafeProducer(const TermLow: string): Boolean; static;
    // x.QuotedString bzw. x.QuotedString('''') - String-Helper mit Apostroph.
    class function IsQuotedStringHelper(const TermLow: string): Boolean; static;
    // StrToInt(..).ToString & Co.: numerische Quelle mit .ToString.
    class function IsNumericToString(const TermLow: string): Boolean; static;
    // Benutzereingabe-Token (Liste wie USER_INPUT_TOKENS in uPathTraversal):
    // hebt die Confidence, ist aber keine Voraussetzung fuer einen Fund.
    class function HasUserInputToken(const TermLow: string): Boolean; static;
    // LHS 'X.Filter' -> True, Receiver 'X' (wie geschrieben, ohne 'Self.').
    // Bares 'Filter' (with-Block) -> True, Receiver ''.
    class function TryFilterReceiver(const Lhs: string;
      out Receiver: string): Boolean; static;
    // LHS 'X.Filtered' / 'X.FilterOptions' / 'X.OnFilterRecord' -> Receiver
    // 'x' klein (Indiz 3: derselbe Empfaenger wird als DataSet gefiltert).
    class function TryIndicatorReceiver(const Lhs: string;
      out ReceiverLow: string): Boolean; static;
    // Format-Aufruf: True, wenn TermLow 'format(' ... ')' ist (nicht
    // FormatFloat/FormatDateTime). Mask = erstes Argument, Elems = Elemente
    // des ersten [..]-Arrays (Originaltext aus Term).
    class function TrySplitFormat(const Term: string; out Mask: string;
      out Elems: TArray<string>): Boolean; static;
    // Platzhalter einer dekodierten Format-Maske, die Text einsetzen
    // (%s, %v ...), als Argument-Index und Position in Mask. Numerische
    // Platzhalter (%d %u %x %f %e %g %n %m) koennen kein Apostroph erzeugen
    // und fehlen in der Liste.
    class procedure TextPlaceholders(const Mask: string;
      out ArgIdx, MaskPos: TArray<Integer>); static;
  end;

  // Die Klassenlisten der Regel: was fuer ein Empfaenger ist die Klasse?
  // Der Name darf qualifiziert sein (TFilterExprFacts.BareClassName),
  // Gross/Klein ist egal. Eigene Klasse, damit TFilterExprFacts bei den
  // Fakten zum Filterausdruck bleibt (SCA138).
  TFilterClassFacts = class
  public
    class function IsFilterDataSetClass(const ClassName: string): Boolean; static;
    // TFDTable: im Live-Data-Window-Modus geht der Filter ins SQL-WHERE
    // (Variante server, E2).
    class function IsServerFilterClass(const ClassName: string): Boolean; static;
    class function IsDialogFilterClass(const ClassName: string): Boolean; static;
    // Datasets OHNE Filter (Review 2026-12-16): dbExpress ist unidirektional,
    // 'Filter :=' wirft dort immer; FPC-TMemDataset verwirft den Text still.
    // Ein Empfaenger mit dieser Klasse meldet nie (Negativ-Gate).
    class function IsNoFilterClass(const ClassName: string): Boolean; static;
    // Filtert NUR unter FPC (E1, Nico 2026-12-16): TSQLQuery ist in SQLDB
    // ein TBufDataset-Nachfahre mit lokalem Filter; die gleichnamige
    // dbExpress-Klasse ist unidirektional, 'Filter :=' wirft dort. Den
    // Dialekt kennt der Detektor (TStaticFiles.ScanDialect), nicht diese
    // Unit.
    class function IsFpcOnlyFilterClass(const ClassName: string): Boolean; static;
  end;

implementation

// noinspection-file CyclomaticComplexity, MultipleExit, TooLongLine

const
  // Erweiterte DataSet-Liste NUR fuer diese Regel - IsDataSetClass
  // (uDfmDbFieldAnalysis) speist SCA-DFM-Regeln und bleibt unveraendert
  // (sonst Fundbewegung dort, Konzept Kapitel 4). TADOCommand/TFDCommand
  // fehlen bewusst: sie haben keinen Filter.
  // Review 2026-12-16, gegen die lokalen Quellen gelesen:
  //   belegt   TDataSet (Data.DB: Filter ist ein string), TClientDataSet-
  //            Familie (Datasnap.DBClient: TExprParser), ADO (Data.Win.
  //            ADODB: Recordset.Filter := Text), FPC TBufDataset/TSQLQuery
  //            (bufdataset.pas: ParseFilter).
  //   entfernt TSQLDataSet, TSQLTable, TCustomSQLDataSet (dbExpress) und
  //            TMemDataset (FPC) - sie haben keinen Filter, s.
  //            NO_FILTER_CLASSES.
  //   ohne lokale Quelle (nach Doku): FireDAC (nur .dcu), BDE, IBX,
  //            Devart, Zeos, kbmMemTable, TdxMemData.
  // TSQLQuery bleibt in der Liste, zaehlt aber nur im FPC-Dialekt (E1,
  // Nico 2026-12-16, FPC_ONLY_FILTER_CLASSES): unter FPC (SQLDB) filtert es
  // lokal, die gleichnamige dbExpress-Klasse wirft bei 'Filter :='.
  FILTER_DATASET_CLASSES: array[0..40] of string = (
    'tdataset', 'tcustomclientdataset', 'tclientdataset', 'tsimpledataset',
    'tcustomadodataset', 'tadoquery', 'tadodataset', 'tadotable',
    'tadostoredproc',
    'tfddataset', 'tfdadapteddataset', 'tfdrdbmsdataset', 'tfdcustomquery',
    'tfdquery', 'tfdtable', 'tfdmemtable', 'tfdcustommemtable',
    'tfdstoredproc',
    'tbdedataset', 'tdbdataset', 'ttable', 'tquery', 'tstoredproc',
    'tibquery', 'tibtable', 'tibdataset', 'tibstoredproc',
    'tsqlquery',
    'tbufdataset',
    'tuniquery', 'tunitable', 'tvirtualtable', 'tmsquery', 'toraquery',
    'tmyquery', 'tpgquery',
    'tzquery', 'tztable', 'tzreadonlyquery',
    'tkbmmemtable', 'tdxmemdata'
  );

  // Datei-/Dialog-Filter ('Bilder|*.png'): Empfaenger mit dieser Klasse
  // melden nie (Negativ-Gate, Konzept 3.2).
  DIALOG_FILTER_CLASSES: array[0..7] of string = (
    'topendialog', 'tsavedialog', 'topenpicturedialog', 'tsavepicturedialog',
    'topentextfiledialog', 'tsavetextfiledialog', 'tfiltercombobox',
    'tfilelistbox'
  );

  // Datasets ohne Filter - 'X.Filter := ..' ist dort kein Filterausdruck,
  // also auch keine Injection (Review 2026-12-16):
  //   dbExpress (Data.SqlExpr): TCustomSQLDataSet.Create ruft
  //   SetUniDirectional(True); TDataSet.SetFilterText/SetFiltered/
  //   SetFilterOptions/SetOnFilterRecord rufen CheckBiDirectional und werfen
  //   EDatabaseError (SDataSetUniDirectional) - bei jeder Eingabe.
  //   FPC memds.pp: 'TMemDataset does not implement Filter ... Property
  //   Filter; unimplemented;', SetFilterText "silently drops filter".
  NO_FILTER_CLASSES: array[0..5] of string = (
    'tcustomsqldataset', 'tsqldataset', 'tsqltable', 'tsqlstoredproc',
    'tsqlservermethod', 'tmemdataset'
  );

  // Klassen, die nur unter FPC einen Filter haben - im Delphi-Dialekt
  // gelten sie dem Detektor als Dataset ohne Filter (E1).
  FPC_ONLY_FILTER_CLASSES: array[0..0] of string = ('tsqlquery');

  // Erzeuger, deren Ergebnis kein Apostroph tragen kann (Zahl, Datum,
  // Boolean, GUID, Enum-Name) bzw. ihn verdoppeln (QuotedStr). Datum: ein
  // Datumsformat mit Apostroph ist theoretisch moeglich, kommt in den
  // ShortDateFormat-Vorgaben aber nicht vor - bewusst sicher (Konzept 3.4).
  FILTER_SAFE_PRODUCERS: array[0..23] of string = (
    'inttostr', 'int64tostr', 'uinttostr', 'uint64tostr', 'inttohex',
    'floattostr', 'floattostrf', 'currtostr', 'currtostrf',
    'formatfloat', 'formatcurr',
    'datetostr', 'timetostr', 'datetimetostr', 'formatdatetime',
    'datetoiso8601',
    'booltostr', 'guidtostring', 'getenumname',
    'quotedstr', 'quotedsql', 'quotedstrjson', 'sqlvartotext',
    'ansiquotedstr'
  );

  NUMERIC_SOURCES: array[0..7] of string = (
    'strtoint(', 'strtointdef(', 'strtoint64(', 'strtoint64def(',
    'round(', 'trunc(', 'length(', 'ord('
  );

  // Wie USER_INPUT_TOKENS (uPathTraversal), ergaenzt um WebBroker-
  // ContentFields. Eigene Kopie statt gemeinsamer Konstante (E5 A: die
  // Auslagerung uInjectionTerms ist eine spaetere Aufraeum-Charge).
  USER_INPUT_TOKENS: array[0..10] of string = (
    '.text', '.lines.text', '.caption', '.value', '.seltext',
    'request.params', 'request.querystring', 'request.contentfields',
    'getcommandline', 'paramstr(', 'paramcount'
  );

function InLowList(const S: string; const Arr: array of string): Boolean;
var
  X: string;
begin
  for X in Arr do
    if S = X then Exit(True);
  Result := False;
end;

function IsIdentChar(C: Char): Boolean;
begin
  Result := CharInSet(C, ['a'..'z', 'A'..'Z', '0'..'9', '_']);
end;

// Laenge des balancierten Klammerausdrucks ab Open (S[Open] = '(' bzw. '['),
// Literale uebersprungen. 0, wenn er nicht schliesst.
function MatchClose(const S: string; Open: Integer): Integer;
var
  i, Depth: Integer;
  InStr: Boolean;
begin
  Result := 0;
  Depth := 0;
  InStr := False;
  for i := Open to Length(S) do
  begin
    if S[i] = '''' then
      InStr := not InStr
    else if InStr then
      Continue
    else if CharInSet(S[i], ['(', '[']) then
      Inc(Depth)
    else if CharInSet(S[i], [')', ']']) then
    begin
      Dec(Depth);
      if Depth = 0 then Exit(i);
    end;
  end;
end;

// True, wenn TermLow genau 'name(...)' ist: bekannter Name, die Klammer
// direkt dahinter (Leerraum erlaubt) und ihr Ende ist das Term-Ende.
function IsWholeCallOf(const TermLow, Name: string; out ArgText: string): Boolean;
var
  p, Close: Integer;
begin
  Result := False;
  ArgText := '';
  if Copy(TermLow, 1, Length(Name)) <> Name then Exit;
  p := Length(Name) + 1;
  while (p <= Length(TermLow)) and (TermLow[p] = ' ') do Inc(p);
  if (p > Length(TermLow)) or (TermLow[p] <> '(') then Exit;
  Close := MatchClose(TermLow, p);
  if Close <> Length(TermLow) then Exit;
  ArgText := Copy(TermLow, p + 1, Close - p - 1);
  Result := True;
end;

// Zerlegt eine Argumentliste an den Kommas der obersten Ebene.
function SplitTopLevel(const S: string; Sep: Char): TArray<string>;
var
  i, Depth, Start, n: Integer;
  InStr: Boolean;
begin
  Result := nil;
  Depth := 0;
  InStr := False;
  Start := 1;
  n := 0;
  for i := 1 to Length(S) + 1 do
  begin
    if i <= Length(S) then
    begin
      if S[i] = '''' then
      begin
        InStr := not InStr;
        Continue;
      end;
      if InStr then Continue;
      if CharInSet(S[i], ['(', '[']) then
      begin
        Inc(Depth);
        Continue;
      end;
      if CharInSet(S[i], [')', ']']) then
      begin
        Dec(Depth);
        Continue;
      end;
      if (S[i] <> Sep) or (Depth <> 0) then Continue;
    end;
    SetLength(Result, n + 1);
    Result[n] := Trim(Copy(S, Start, i - Start));
    Inc(n);
    Start := i + 1;
  end;
end;

{ TFilterExprFacts }

class function TFilterExprFacts.SplitConcat(const S: string): TArray<string>;
var
  Parts: TArray<string>;
  P: string;
  n: Integer;
begin
  Parts := SplitTopLevel(S, '+');
  Result := nil;
  n := 0;
  for P in Parts do
    if P <> '' then
    begin
      SetLength(Result, n + 1);
      Result[n] := P;
      Inc(n);
    end;
end;

class function TFilterExprFacts.TryDecodeLiteral(const Term: string;
  out Decoded: string): Boolean;
var
  T, TL, Arg: string;
  i, L, Code, Start: Integer;
begin
  Result := False;
  Decoded := '';
  T := Trim(Term);
  L := Length(T);
  if L = 0 then Exit;
  TL := LowerCase(T);
  // Chr(39) / Char(39) / Chr($27) als ganzer Term (E7).
  if IsWholeCallOf(TL, 'chr', Arg) or IsWholeCallOf(TL, 'char', Arg) then
  begin
    if not TryStrToInt(Trim(Arg), Code) or (Code < 0) or (Code > $FFFF) then
      Exit;
    Decoded := Char(Code);
    Exit(True);
  end;
  i := 1;
  while i <= L do
  begin
    case T[i] of
      '''':
        begin
          Inc(i);
          while True do
          begin
            if i > L then Exit;                   // offenes Literal
            if T[i] = '''' then
            begin
              if (i < L) and (T[i + 1] = '''') then
              begin
                Decoded := Decoded + '''';
                Inc(i, 2);
                Continue;
              end;
              Inc(i);
              Break;
            end;
            Decoded := Decoded + T[i];
            Inc(i);
          end;
        end;
      '#':
        begin
          Inc(i);
          Start := i;
          if (i <= L) and (T[i] = '$') then
          begin
            Inc(i);
            while (i <= L) and CharInSet(T[i], ['0'..'9', 'a'..'f', 'A'..'F']) do
              Inc(i);
          end
          else
            while (i <= L) and CharInSet(T[i], ['0'..'9']) do
              Inc(i);
          if not TryStrToInt(Copy(T, Start, i - Start), Code)
             or (Code < 0) or (Code > $FFFF) then
            Exit;
          Decoded := Decoded + Char(Code);
        end;
      ' ', #9:
        Inc(i);
    else
      Exit;
    end;
  end;
  Result := True;
end;

class function TFilterExprFacts.InsideFilterQuote(
  const DecodedBefore: string): Boolean;
var
  C: Char;
  n: Integer;
begin
  n := 0;
  for C in DecodedBefore do
    if C = '''' then Inc(n);
  Result := Odd(n);
end;

class function TFilterExprFacts.OperatorBefore(
  const DecodedBefore: string): string;
var
  S: string;
  p, q: Integer;
  W: string;
begin
  Result := '';
  S := DecodedBefore;
  if InsideFilterQuote(S) then
  begin
    p := LastDelimiter('''', S);
    S := Copy(S, 1, p - 1);
  end;
  S := TrimRight(S);
  // Ein offenes '(' gehoert zu IN (...).
  if (S <> '') and (S[Length(S)] = '(') then
    S := TrimRight(Copy(S, 1, Length(S) - 1));
  if S = '' then Exit;
  if (Length(S) >= 2) and ((Copy(S, Length(S) - 1, 2) = '<>')
     or (Copy(S, Length(S) - 1, 2) = '<=')
     or (Copy(S, Length(S) - 1, 2) = '>=')) then
    Exit(Copy(S, Length(S) - 1, 2));
  if CharInSet(S[Length(S)], ['=', '<', '>']) then
    Exit(S[Length(S)]);
  q := Length(S);
  while (q > 0) and IsIdentChar(S[q]) do Dec(q);
  W := LowerCase(Copy(S, q + 1, MaxInt));
  if (W = 'like') or (W = 'in') then
    Result := W;
end;

// Skelett ohne den Inhalt der Filter-Strings ('...' im dekodierten Text).
function OutsideFilterStrings(const Skeleton: string): string;
var
  C: Char;
  InStr: Boolean;
begin
  Result := '';
  InStr := False;
  for C in Skeleton do
  begin
    if C = '''' then
    begin
      InStr := not InStr;
      Result := Result + ' ';
    end
    else if InStr then
      Result := Result + ' '
    else
      Result := Result + C;
  end;
end;

// Offenes [ oder " ausserhalb der Filter-Strings: der Operand steht in
// einem Feldnamen-Begrenzer.
function InNameDelimiter(const Outside: string): Boolean;
var
  C            : Char;
  nOpen, nDq   : Integer;
begin
  nOpen := 0;
  nDq := 0;
  for C in Outside do
    if C = '[' then
      Inc(nOpen)
    else if (C = ']') and (nOpen > 0) then
      Dec(nOpen)
    else if C = '"' then
      Inc(nDq);
  Result := (nOpen > 0) or Odd(nDq);
end;

// Erstes Wort (Bezeichner-Zeichen) von S klein, Rest dahinter in ARest.
function FirstWord(const S: string; out ARest: string): string;
var
  q : Integer;
begin
  q := 1;
  while (q <= Length(S)) and IsIdentChar(S[q]) do Inc(q);
  Result := LowerCase(Copy(S, 1, q - 1));
  ARest := TrimLeft(Copy(S, q, MaxInt));
end;

// Beginnt der Text mit einem Vergleich (= < > LIKE IN IS, auch NOT LIKE/IN)?
function StartsWithComparison(const DecodedAfter: string): Boolean;
var
  A, W, Rest : string;
begin
  A := TrimLeft(DecodedAfter);
  if A = '' then Exit(False);
  if CharInSet(A[1], ['=', '<', '>']) then Exit(True);
  // Rest getrennt halten: const und out auf DERSELBEN String-Variablen
  // gibt den Text frei, bevor FirstWord ihn liest.
  W := FirstWord(A, Rest);
  if W = 'not' then
    W := FirstWord(Rest, A);
  Result := (W = 'like') or (W = 'in') or (W = 'is');
end;

class function TFilterExprFacts.AtFieldNamePosition(const DecodedBefore,
  DecodedAfter: string): Boolean;
begin
  if InsideFilterQuote(DecodedBefore) then Exit(False);
  if InNameDelimiter(OutsideFilterStrings(DecodedBefore)) then Exit(True);
  Result := (OperatorBefore(DecodedBefore) = '')
    and StartsWithComparison(DecodedAfter);
end;

class function TFilterExprFacts.HasFilterGrammar(const Skeleton: string): Boolean;
var
  O: string;
begin
  O := ' ' + LowerCase(StringReplace(OutsideFilterStrings(Skeleton),
    FILTER_OPERAND_MARK, ' ', [rfReplaceAll])) + ' ';
  Result := (Pos('=', O) > 0) or (Pos('<', O) > 0) or (Pos('>', O) > 0)
    or (Pos(' like ', O) > 0) or (Pos(' in (', O) > 0) or (Pos(' in(', O) > 0);
end;

class function TFilterExprFacts.LooksLikeDialogFilter(
  const Skeleton: string): Boolean;
begin
  Result := (Pos('|', Skeleton) > 0) or (Pos('*.', Skeleton) > 0);
end;

class function TFilterExprFacts.BareClassName(const TypeRef: string): string;
var
  p: Integer;
begin
  Result := Trim(TypeRef);
  p := Pos('<', Result);
  if p > 0 then
    Result := Trim(Copy(Result, 1, p - 1));
  p := LastDelimiter('.', Result);
  if p > 0 then
    Result := Copy(Result, p + 1, MaxInt);
end;

{ TFilterClassFacts }

class function TFilterClassFacts.IsFilterDataSetClass(
  const ClassName: string): Boolean;
begin
  Result := InLowList(LowerCase(TFilterExprFacts.BareClassName(ClassName)),
    FILTER_DATASET_CLASSES);
end;

class function TFilterClassFacts.IsServerFilterClass(
  const ClassName: string): Boolean;
begin
  Result := LowerCase(TFilterExprFacts.BareClassName(ClassName)) = 'tfdtable';
end;

class function TFilterClassFacts.IsDialogFilterClass(
  const ClassName: string): Boolean;
var
  Low: string;
begin
  Low := LowerCase(TFilterExprFacts.BareClassName(ClassName));
  Result := InLowList(Low, DIALOG_FILTER_CLASSES) or (Pos('dialog', Low) > 0);
end;

class function TFilterClassFacts.IsNoFilterClass(
  const ClassName: string): Boolean;
begin
  Result := InLowList(LowerCase(TFilterExprFacts.BareClassName(ClassName)),
    NO_FILTER_CLASSES);
end;

class function TFilterClassFacts.IsFpcOnlyFilterClass(
  const ClassName: string): Boolean;
begin
  Result := InLowList(LowerCase(TFilterExprFacts.BareClassName(ClassName)),
    FPC_ONLY_FILTER_CLASSES);
end;

{ TFilterExprFacts }

class function TFilterExprFacts.IsFilterSafeProducer(
  const TermLow: string): Boolean;
var
  Name, Arg: string;
  Args: TArray<string>;
begin
  for Name in FILTER_SAFE_PRODUCERS do
    if IsWholeCallOf(TermLow, Name, Arg) then
    begin
      // AnsiQuotedStr maskiert nur das Quote-Zeichen seines zweiten
      // Arguments - sicher nur mit dem Apostroph.
      if Name = 'ansiquotedstr' then
      begin
        Args := SplitTopLevel(Arg, ',');
        Exit((Length(Args) = 2) and (Args[1] = ''''''''''));
      end;
      Exit(True);
    end;
  Result := False;
end;

class function TFilterExprFacts.IsQuotedStringHelper(
  const TermLow: string): Boolean;
var
  p: Integer;
  Tail: string;
begin
  Result := False;
  p := Pos('.quotedstring', TermLow);
  if p <= 1 then Exit;
  Tail := Trim(Copy(TermLow, p + Length('.quotedstring'), MaxInt));
  Result := (Tail = '') or (Tail = '()') or (Tail = '('''''''')');
end;

class function TFilterExprFacts.IsNumericToString(
  const TermLow: string): Boolean;
var
  Src: string;
begin
  Result := False;
  if (Length(TermLow) <= 9)
     or (Copy(TermLow, Length(TermLow) - 8, 9) <> '.tostring') then Exit;
  for Src in NUMERIC_SOURCES do
    if Copy(TermLow, 1, Length(Src)) = Src then
      Exit(MatchClose(TermLow, Length(Src)) = Length(TermLow) - 9);
end;

class function TFilterExprFacts.HasUserInputToken(
  const TermLow: string): Boolean;
var
  Tok: string;
begin
  for Tok in USER_INPUT_TOKENS do
    if Pos(Tok, TermLow) > 0 then Exit(True);
  Result := False;
end;

function StripSelf(const Path: string): string;
begin
  Result := Trim(Path);
  if SameText(Copy(Result, 1, 5), 'self.') then
    Result := Trim(Copy(Result, 6, MaxInt));
end;

class function TFilterExprFacts.TryFilterReceiver(const Lhs: string;
  out Receiver: string): Boolean;
var
  L: string;
begin
  Receiver := '';
  L := StripSelf(Lhs);
  if SameText(L, 'filter') then Exit(True);
  Result := (Length(L) > 7) and SameText(Copy(L, Length(L) - 6, 7), '.filter');
  if Result then
    Receiver := Trim(Copy(L, 1, Length(L) - 7));
end;

class function TFilterExprFacts.TryIndicatorReceiver(const Lhs: string;
  out ReceiverLow: string): Boolean;
const
  SUFFIXES: array[0..2] of string = ('.filtered', '.filteroptions',
    '.onfilterrecord');
var
  L, Suf: string;
begin
  ReceiverLow := '';
  L := LowerCase(StripSelf(Lhs));
  for Suf in SUFFIXES do
    if (Length(L) > Length(Suf))
       and (Copy(L, Length(L) - Length(Suf) + 1, Length(Suf)) = Suf) then
    begin
      ReceiverLow := Trim(Copy(L, 1, Length(L) - Length(Suf)));
      Exit(True);
    end;
  Result := False;
end;

class function TFilterExprFacts.TrySplitFormat(const Term: string;
  out Mask: string; out Elems: TArray<string>): Boolean;
var
  T, Arg: string;
  Args: TArray<string>;
  A: string;
begin
  Result := False;
  Mask := '';
  Elems := nil;
  T := Trim(Term);
  if not IsWholeCallOf(LowerCase(T), 'format', Arg) then Exit;
  // Arg ist kleingeschrieben - die Elemente im Originaltext holen.
  Arg := Copy(T, Pos('(', T) + 1, Length(T) - Pos('(', T) - 1);
  Args := SplitTopLevel(Arg, ',');
  if Length(Args) < 2 then Exit;
  Mask := Args[0];
  A := Trim(Args[1]);
  if (Length(A) < 2) or (A[1] <> '[') or (A[Length(A)] <> ']') then Exit;
  Elems := SplitTopLevel(Copy(A, 2, Length(A) - 2), ',');
  if (Length(Elems) = 1) and (Elems[0] = '') then
    Elems := nil;
  Result := True;
end;

class procedure TFilterExprFacts.TextPlaceholders(const Mask: string;
  out ArgIdx, MaskPos: TArray<Integer>);
var
  i, j, Seq, Idx, n, Start: Integer;
  Spec: Char;
  Digits: string;
begin
  ArgIdx := nil;
  MaskPos := nil;
  n := 0;
  Seq := 0;
  i := 1;
  while i <= Length(Mask) do
  begin
    if Mask[i] <> '%' then
    begin
      Inc(i);
      Continue;
    end;
    Start := i;
    Inc(i);
    if (i <= Length(Mask)) and (Mask[i] = '%') then
    begin
      Inc(i);                      // '%%' ist ein Prozentzeichen
      Continue;
    end;
    // [index ':'] ['-'] [width] ['.' prec] type
    j := i;
    Digits := '';
    while (j <= Length(Mask)) and CharInSet(Mask[j], ['0'..'9', '*']) do
    begin
      Digits := Digits + Mask[j];
      Inc(j);
    end;
    Idx := Seq;
    if (j <= Length(Mask)) and (Mask[j] = ':') then
    begin
      TryStrToInt(Digits, Idx);
      i := j + 1;
    end;
    while (i <= Length(Mask)) and CharInSet(Mask[i], ['-', '0'..'9', '*', '.']) do
      Inc(i);
    if i > Length(Mask) then Break;
    Spec := Mask[i];
    Inc(i);
    if CharInSet(Spec, ['s', 'S', 'v', 'V']) then
    begin
      SetLength(ArgIdx, n + 1);
      SetLength(MaskPos, n + 1);
      ArgIdx[n] := Idx;
      MaskPos[n] := Start;
      Inc(n);
    end;
    Seq := Idx + 1;
  end;
end;

end.
