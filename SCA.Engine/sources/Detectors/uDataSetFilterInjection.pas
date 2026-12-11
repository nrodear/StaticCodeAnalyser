unit uDataSetFilterInjection;

// SCA218 DataSetFilterInjection (Konzept_FilterInjection_2026-12-11,
// Entscheide E1-E10): 'DS.Filter := ''Name = ''''' + Edit1.Text + ''''''''
// an einem TDataSet. Der Filter ist meist KEIN SQL, sondern ein Ausdruck,
// den der Client auswertet (FireDAC-Expression-Engine, Data.DBCommon-
// TExprParser, ADO-Cursor-Engine) - ein Apostroph in der Eingabe sprengt den
// Ausdruck, '' OR Name<>'' hebelt ihn aus (CWE-943). Parametrisierte Filter
// gibt es in keinem Framework; sicher sind QuotedStr, OnFilterRecord,
// Locate/SetRange oder die Bedingung als Parameter ins SQL.
//
// Senke: nkAssign mit LHS '<Empfaenger>.Filter'. Bares 'Filter :=' (with-
// Block) meldet bewusst nicht (Empfaenger unbekannt, Konzept 3.5).
// FilterSQL (Devart) / ServerFilter (FPC SQLDB) sind woertlich SQL und
// laufen ueber SCA003 (SQL_PROPS, E2).
//
// Empfaenger-Beweis (E3), bestimmt die Confidence:
//   1. Deklaration in der Unit (Feld - auch published Form-Feld -, Local,
//      Parameter, Inline-Var mit '<Klasse>.Create') mit DataSet-Klasse oder
//      einem Nachfahren, dessen Kette in der Unit bis zu einer DataSet-Klasse
//      reicht -> hart (fcHigh mit Benutzereingabe-Token, sonst fcMedium).
//      Ein Binder-Weg ueber die DFM ist nicht noetig: die published Felder
//      der Form stehen mit ihrer Klasse im PAS-AST.
//   2. Derselbe Empfaenger bekommt in der Unit Filtered/FilterOptions/
//      OnFilterRecord zugewiesen -> fcMedium (Datenmodul in anderer Unit).
//   3. Nur Filter-Grammatik im Literal (Vergleichsoperator) -> fcLow, im
//      Standard unsichtbar.
//   Negativ: Dialog-/Dateifilter-Klasse, Literal mit '|' oder '*.', oder
//   eine Deklaration mit einer Nicht-DataSet-Klasse ohne Indiz 2.
//
// Unsicherer Wert: jeder Term, den weder die Literal-Dekodierung (inkl. #39,
// Chr(39) - E7) noch die Filter-Erzeugerliste (IntToStr, FloatToStr,
// DateToStr, QuotedStr, ...) noch die SCA003-Termlogik (Sanitizer, const-
// derived, sanitizer-derived Locals, transparente Helfer - E5) als sicher
// beweist. Ein Routinen-Parameter ohne Zuweisung bleibt unsicher (fcMedium,
// E4). 'Filter := Edit1.Text' ohne Konkatenation ist ein bewusstes
// Experten-Feature und meldet nur bei der server-Variante (E4).
//
// Variante (SARIF properties.variant, LeakVariant): 'server' fuer TFDTable
// (Live Data Window: FireDAC setzt den Filter in das WHERE des generierten
// SELECT - laut Doku "as is"; noch nicht im Browser gegengelesen, E9, daher
// vorsichtiger Meldetext "can reach"), sonst 'client'. Unbelegte Faelle
// (TIBTable, BDE auf SQL-Tabellen) bleiben konservativ 'client' (E9).
//
// FixArgs (Vertrag mit reDelphiX): FA_NAME Empfaenger, FA_TYPE bewiesene
// Klasse oder '', FA_EXPR erster unsicherer Operand (Form var: der
// Bezeichner), FA_EXPR2 (nur var) der Operand aus dessen Zuweisung, FA_OP
// Filter-Operator davor, FA_FORM quoted/bare/format/var/whole, Col = Spalte
// der Zuweisung.

interface

uses
  System.SysUtils, System.Generics.Collections,
  uAstNode, uSCAConsts, uMethodd12;

type
  TDataSetFilterInjectionDetector = class
  public
    class procedure AnalyzeUnit(UnitNode: TAstNode; const FileName: string;
      Results: TObjectList<TLeakFinding>);
  end;

implementation

// noinspection-file CyclomaticComplexity, LongMethod, MultipleExit, TooLongLine

uses
  uFixArgs, uSQLInjection, uFilterExprFacts;

type
  TReceiverProof = (rpNone, rpDeclared, rpIndicator, rpGrammar);

  TFilterEval = record
    Unsafe   : Boolean;
    Form     : string;
    Expr     : string;
    Expr2    : string;
    Op       : string;
    Skeleton : string;   // dekodierter Filtertext, Operanden als Marke
    UserInput: Boolean;  // ein unsicherer Term traegt ein Eingabe-Token
  end;

  TUnitFacts = class
  public
    Fields     : TDictionary<string, string>;   // feldname klein -> Typ
    Parents    : TDictionary<string, string>;   // klasse klein -> Vorfahr
    Indicators : TDictionary<string, Boolean>;  // empfaenger klein
    constructor Create(UnitNode: TAstNode);
    destructor Destroy; override;
    function IsDataSetType(const TypeName: string): Boolean;
    function IsServerType(const TypeName: string): Boolean;
  end;

{ TUnitFacts }

constructor TUnitFacts.Create(UnitNode: TAstNode);
var
  Lst  : TList<TAstNode>;
  N    : TAstNode;
  Key  : string;
  Par  : string;
  p    : Integer;
begin
  inherited Create;
  Fields     := TDictionary<string, string>.Create;
  Parents    := TDictionary<string, string>.Create;
  Indicators := TDictionary<string, Boolean>.Create;
  Lst := UnitNode.FindAll(nkField);
  try
    for N in Lst do
    begin
      Key := LowerCase(Trim(N.Name));
      if (Key <> '') and not Fields.ContainsKey(Key) then
        Fields.Add(Key, Trim(N.TypeRef));
    end;
  finally
    Lst.Free;
  end;
  Lst := UnitNode.FindAll(nkClass);
  try
    for N in Lst do
    begin
      // TypeRef traegt die Vorfahrenliste 'TFDQuery, IFoo' - der erste
      // Eintrag ist die Basisklasse.
      Par := Trim(N.TypeRef);
      p := Pos(',', Par);
      if p > 0 then
        Par := Trim(Copy(Par, 1, p - 1));
      Key := LowerCase(Trim(N.Name));
      if (Key <> '') and (Par <> '') and not Parents.ContainsKey(Key) then
        Parents.Add(Key, Par);
    end;
  finally
    Lst.Free;
  end;
  Lst := UnitNode.FindAll(nkAssign);
  try
    for N in Lst do
      if TFilterExprFacts.TryIndicatorReceiver(N.Name, Key) then
        Indicators.AddOrSetValue(Key, True);
  finally
    Lst.Free;
  end;
end;

destructor TUnitFacts.Destroy;
begin
  Indicators.Free;
  Parents.Free;
  Fields.Free;
  inherited;
end;

function TUnitFacts.IsDataSetType(const TypeName: string): Boolean;
var
  Cur   : string;
  Depth : Integer;
begin
  // Eigene Nachfahren (TKundenQuery = class(TFDQuery)) nur ueber Klassen
  // DIESER Unit - Tiefe begrenzt gegen zyklische Fehlparses.
  Cur := TFilterExprFacts.BareClassName(TypeName);
  for Depth := 0 to 8 do
  begin
    if TFilterExprFacts.IsFilterDataSetClass(Cur) then Exit(True);
    if not Parents.TryGetValue(LowerCase(Cur), Cur) then Exit(False);
    Cur := TFilterExprFacts.BareClassName(Cur);
  end;
  Result := False;
end;

function TUnitFacts.IsServerType(const TypeName: string): Boolean;
var
  Cur   : string;
  Depth : Integer;
begin
  Cur := TFilterExprFacts.BareClassName(TypeName);
  for Depth := 0 to 8 do
  begin
    if TFilterExprFacts.IsServerFilterClass(Cur) then Exit(True);
    if TFilterExprFacts.IsFilterDataSetClass(Cur) then Exit(False);
    if not Parents.TryGetValue(LowerCase(Cur), Cur) then Exit(False);
    Cur := TFilterExprFacts.BareClassName(Cur);
  end;
  Result := False;
end;

{ Hilfen }

function IsPlainIdent(const S: string): Boolean;
var
  C: Char;
begin
  Result := S <> '';
  if not Result then Exit;
  if CharInSet(S[1], ['0'..'9']) then Exit(False);
  for C in S do
    if not CharInSet(C, ['a'..'z', 'A'..'Z', '0'..'9', '_']) then Exit(False);
end;

function StripParamModifier(const S: string): string;
const
  MODS: array[0..3] of string = ('const ', 'var ', 'out ', 'constref ');
var
  M: string;
begin
  Result := Trim(S);
  for M in MODS do
    if SameText(Copy(Result, 1, Length(M)), M) then
      Exit(Trim(Copy(Result, Length(M) + 1, MaxInt)));
end;

// Deklarierter Typ des Empfaengers: einfacher Bezeichner -> Parameter/Local
// der Routine (Inline-Var ohne Typ ueber '<Klasse>.Create'), dann Felder der
// Unit; Pfad 'A.B' -> Feld B der Unit (Datenmodul in derselben Unit).
// Indizes/Aufrufe im Pfad -> '' (kein Beweis).
function DeclaredTypeOf(Method: TAstNode; Facts: TUnitFacts;
  const Receiver: string): string;
var
  Last, LastLow : string;
  p             : Integer;
  Kind          : TNodeKind;
  Lst           : TList<TAstNode>;
  N             : TAstNode;
  R             : string;
begin
  Result := '';
  if (Pos('[', Receiver) > 0) or (Pos('(', Receiver) > 0)
     or (Pos('^', Receiver) > 0) then Exit;
  p := LastDelimiter('.', Receiver);
  Last := Trim(Copy(Receiver, p + 1, MaxInt));
  LastLow := LowerCase(Last);
  if not IsPlainIdent(Last) then Exit;
  if p = 0 then
    for Kind in [nkParam, nkLocalVar] do
    begin
      Lst := Method.FindAll(Kind);
      try
        for N in Lst do
          if SameText(StripParamModifier(N.Name), Last) then
          begin
            Result := Trim(N.TypeRef);
            if Result <> '' then Exit;
          end;
      finally
        Lst.Free;
      end;
    end;
  if p = 0 then
  begin
    // Inline-Var 'var Q := TFDQuery.Create(nil)' traegt keinen Typ.
    Lst := Method.FindAll(nkAssign);
    try
      for N in Lst do
        if SameText(Trim(N.Name), Last) then
        begin
          R := Trim(N.TypeRef);
          p := Pos('.create', LowerCase(R));
          if (p > 1) and IsPlainIdent(Copy(R, 1, p - 1)) then
            Exit(Copy(R, 1, p - 1));
        end;
    finally
      Lst.Free;
    end;
  end;
  if not Facts.Fields.TryGetValue(LastLow, Result) then
    Result := '';
end;

// Ein Term ist unsicher, wenn ihn nichts als sicher beweist (Kopf-Kommentar).
function TermUnsafe(Method: TAstNode; const Term: string): Boolean;
var
  T, TL, Base : string;
begin
  T := Trim(Term);
  if T = '' then Exit(False);
  if TFilterExprFacts.TryDecodeLiteral(T, Base) then Exit(False);
  TL := LowerCase(T);
  if TFilterExprFacts.IsFilterSafeProducer(TL) then Exit(False);
  if TFilterExprFacts.IsQuotedStringHelper(TL) then Exit(False);
  if TFilterExprFacts.IsNumericToString(TL) then Exit(False);
  // LId.ToString / bare Integer-Local
  Base := TL;
  if (Length(Base) > 9) and (Copy(Base, Length(Base) - 8, 9) = '.tostring') then
    Base := Copy(Base, 1, Length(Base) - 9);
  if IsPlainIdent(Base)
     and TSQLInjectionDetector.IsLocalIntegerIdent(Method, Base) then
    Exit(False);
  // Rest: dieselbe Maschine wie SCA003 - ein vorangestelltes '_' + macht
  // den Term zu einem Token HINTER einem '+' (Idiom aus
  // TSQLInjectionDetector.LeadingConcatTermSafe).
  Result := not TSQLInjectionDetector.AllConcatTermsSafe(Method, '''_'' + ' + T);
end;

procedure NoteUnsafe(var E: TFilterEval; const Term, Before, Form: string);
var
  Op: string;
begin
  if TFilterExprFacts.HasUserInputToken(LowerCase(Term)) then
    E.UserInput := True;
  if E.Unsafe then Exit;            // FixArgs beschreiben den ERSTEN Operanden
  E.Unsafe := True;
  E.Expr   := Trim(Term);
  E.Form   := Form;
  Op := TFilterExprFacts.OperatorBefore(Before);
  E.Op := Op;
  if Form = '' then
    if TFilterExprFacts.InsideFilterQuote(Before) then
      E.Form := 'quoted'
    else
      E.Form := 'bare';
end;

// Format('Name = ''%s''', [X]) - nur Text-Platzhalter tragen Eingabe.
procedure EvalFormat(Method: TAstNode; const Term: string; var E: TFilterEval);
var
  Mask, MaskText, Before : string;
  Elems                  : TArray<string>;
  ArgIdx, MaskPos        : TArray<Integer>;
  k                      : Integer;
  Parts                  : TArray<string>;
  P, D                   : string;
  MaskKnown              : Boolean;
begin
  if not TFilterExprFacts.TrySplitFormat(Term, Mask, Elems) then
  begin
    if TermUnsafe(Method, Term) then
      NoteUnsafe(E, Term, E.Skeleton, '');
    Exit;
  end;
  // Maske aus Literalteilen dekodieren; eine Variable als Maske ist nicht
  // bewertbar - dann gilt jedes unsichere Element.
  MaskText := '';
  MaskKnown := True;
  Parts := TFilterExprFacts.SplitConcat(Mask);
  for P in Parts do
    if TFilterExprFacts.TryDecodeLiteral(P, D) then
      MaskText := MaskText + D
    else
      MaskKnown := False;
  if MaskKnown then
  begin
    TFilterExprFacts.TextPlaceholders(MaskText, ArgIdx, MaskPos);
    for k := 0 to High(ArgIdx) do
      if (ArgIdx[k] <= High(Elems)) and TermUnsafe(Method, Elems[ArgIdx[k]]) then
      begin
        Before := E.Skeleton + Copy(MaskText, 1, MaskPos[k] - 1);
        NoteUnsafe(E, Elems[ArgIdx[k]], Before, 'format');
      end;
    E.Skeleton := E.Skeleton + MaskText;
  end
  else
  begin
    for k := 0 to High(Elems) do
      if TermUnsafe(Method, Elems[k]) then
        NoteUnsafe(E, Elems[k], E.Skeleton, 'format');
    E.Skeleton := E.Skeleton + FILTER_OPERAND_MARK;
  end;
end;

// Bewertet einen Ausdruck mit Konkatenation oder Format. ALhs: Ziel der
// Zuweisung (Akkumulator-Idiom 'X := X + ...' - der fuehrende Term ist so
// sauber wie das Ziel selbst).
function EvalExpr(Method: TAstNode; const RHS, ALhs: string): TFilterEval;
var
  Terms : TArray<string>;
  i     : Integer;
  D     : string;
  M     : string;
  F     : TArray<string>;
begin
  Result := Default(TFilterEval);
  Terms := TFilterExprFacts.SplitConcat(RHS);
  for i := 0 to High(Terms) do
  begin
    if TFilterExprFacts.TryDecodeLiteral(Terms[i], D) then
    begin
      Result.Skeleton := Result.Skeleton + D;
      Continue;
    end;
    if (i = 0) and SameText(Terms[i], Trim(ALhs)) then
      Continue;
    if TFilterExprFacts.TrySplitFormat(Terms[i], M, F) then
    begin
      EvalFormat(Method, Terms[i], Result);
      Continue;
    end;
    // Feldnamen-Stelle ('Feld' + '' = '' + QuotedStr(..)): kein Fund (Nico
    // 2026-12-11) - der Text danach ist das naechste Literal, falls eines folgt.
    if (i >= High(Terms))
       or not TFilterExprFacts.TryDecodeLiteral(Terms[i + 1], D) then
      D := '';
    if TermUnsafe(Method, Terms[i])
       and not TFilterExprFacts.AtFieldNamePosition(Result.Skeleton, D) then
      NoteUnsafe(Result, Terms[i], Result.Skeleton, '');
    Result.Skeleton := Result.Skeleton + FILTER_OPERAND_MARK;
  end;
end;

function IsComposite(const RHS: string): Boolean;
var
  M : string;
  F : TArray<string>;
begin
  Result := (Length(TFilterExprFacts.SplitConcat(RHS)) > 1)
    or TFilterExprFacts.TrySplitFormat(RHS, M, F);
end;

// Bewertet die rechte Seite einer Filter-Zuweisung inkl. 1-Ebenen-
// Datenfluss (S := '..' + Edit1.Text; DS.Filter := S) und - nur server -
// den ganzen Ausdruck aus Eingabe.
function EvalFilterRhs(Method: TAstNode; const Lhs, RHS: string;
  Server: Boolean): TFilterEval;
var
  T     : string;
  Lst   : TList<TAstNode>;
  N     : TAstNode;
  Inner : TFilterEval;
begin
  T := Trim(RHS);
  if IsComposite(T) then
    Exit(EvalExpr(Method, T, Lhs));
  Result := Default(TFilterEval);
  if TFilterExprFacts.TryDecodeLiteral(T, Result.Skeleton) then Exit;
  if IsPlainIdent(T) then
  begin
    Lst := Method.FindAll(nkAssign);
    try
      for N in Lst do
        if SameText(Trim(N.Name), T) and IsComposite(Trim(N.TypeRef)) then
        begin
          Inner := EvalExpr(Method, Trim(N.TypeRef), T);
          if Inner.Unsafe then
          begin
            Result := Inner;
            Result.Expr2 := Inner.Expr;
            Result.Expr  := T;
            Result.Form  := 'var';
            Exit;
          end;
        end;
    finally
      Lst.Free;
    end;
  end;
  Result.Skeleton := FILTER_OPERAND_MARK;
  // Ganzer Ausdruck aus Eingabe: client-seitig bewusstes Experten-Feature
  // (kein Fund), server-seitig SQL im WHERE (Fund) - E4.
  if Server and TermUnsafe(Method, T) then
  begin
    Result.Unsafe := True;
    Result.Expr := T;
    Result.Form := 'whole';
    Result.UserInput := TFilterExprFacts.HasUserInputToken(LowerCase(T));
  end;
end;

{ TDataSetFilterInjectionDetector }

class procedure TDataSetFilterInjectionDetector.AnalyzeUnit(UnitNode: TAstNode;
  const FileName: string; Results: TObjectList<TLeakFinding>);
var
  Facts    : TUnitFacts;
  Methods  : TList<TAstNode>;
  Assigns  : TList<TAstNode>;
  M, N     : TAstNode;
  Recv     : string;
  TypeName : string;
  Proof    : TReceiverProof;
  Server   : Boolean;
  E        : TFilterEval;
  Conf     : TFindingConfidence;
  Msg      : string;
  Shown    : string;
  F        : TLeakFinding;
  Lines    : TDictionary<Integer, Boolean>;
begin
  if UnitNode = nil then Exit;
  Facts := TUnitFacts.Create(UnitNode);
  Lines := TDictionary<Integer, Boolean>.Create;
  Methods := UnitNode.FindAll(nkMethod);
  try
    for M in Methods do
    begin
      Assigns := M.FindAll(nkAssign);
      try
        for N in Assigns do
        begin
          if not TFilterExprFacts.TryFilterReceiver(N.Name, Recv) then Continue;
          if Recv = '' then Continue;           // with-Block: bewusst stumm
          if Lines.ContainsKey(N.Line) then Continue;

          // ---- Empfaenger ----
          Proof := rpNone;
          Server := False;
          TypeName := DeclaredTypeOf(M, Facts, Recv);
          if TypeName <> '' then
          begin
            if TFilterExprFacts.IsDialogFilterClass(TypeName) then Continue;
            if Facts.IsDataSetType(TypeName) then
            begin
              Proof := rpDeclared;
              Server := Facts.IsServerType(TypeName);
            end;
          end;
          if (Proof = rpNone)
             and Facts.Indicators.ContainsKey(LowerCase(Recv)) then
            Proof := rpIndicator;
          // Deklariert mit fremder Klasse und ohne Indiz: kein DataSet-
          // Bezug, auch nicht ueber die Grammatik.
          if (Proof = rpNone) and (TypeName = '') then
            Proof := rpGrammar;
          if Proof = rpNone then Continue;
          if Proof <> rpDeclared then
            TypeName := '';

          // ---- Wert ----
          E := EvalFilterRhs(M, N.Name, N.TypeRef, Server);
          if not E.Unsafe then Continue;
          if TFilterExprFacts.LooksLikeDialogFilter(E.Skeleton) then Continue;
          if (Proof = rpGrammar)
             and not TFilterExprFacts.HasFilterGrammar(E.Skeleton) then
            Continue;

          case Proof of
            rpDeclared:
              if E.UserInput then Conf := fcHigh else Conf := fcMedium;
            rpIndicator:
              Conf := fcMedium;
          else
            Conf := fcLow;
          end;

          Shown := E.Expr;
          if E.Form = 'var' then
            Shown := E.Expr2 + ' (via ' + E.Expr + ')';
          if Server then
            Msg := Format('%s.Filter built from %s - a TFDTable filter can ' +
              'reach the SQL WHERE (Live Data Window); use a parameterized query',
              [Recv, Shown])
          else
            Msg := Format('%s.Filter built from %s - escape with QuotedStr ' +
              'or filter in OnFilterRecord', [Recv, Shown]);

          F := TLeakFinding.New(FileName, M.Name, N.Line, Msg,
            fkDataSetFilterInjection, Conf);
          if Server then
            F.LeakVariant := 'server'
          else
            F.LeakVariant := 'client';
          F.WithFixCol(N.Col)
           .WithFixArg(FA_NAME, Recv)
           .WithFixArg(FA_TYPE, TypeName)
           .WithFixArg(FA_EXPR, E.Expr)
           .WithFixArg(FA_OP, E.Op)
           .WithFixArg(FA_FORM, E.Form);
          if E.Form = 'var' then
            F.WithFixArg(FA_EXPR2, E.Expr2);
          Results.Add(F);
          Lines.Add(N.Line, True);
        end;
      finally
        Assigns.Free;
      end;
    end;
  finally
    Methods.Free;
    Lines.Free;
    Facts.Free;
  end;
end;

end.
