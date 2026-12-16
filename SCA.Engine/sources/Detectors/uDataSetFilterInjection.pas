unit uDataSetFilterInjection;

// SCA218 DataSetFilterInjection (Konzept_FilterInjection_2026-12-11,
// Entscheide E1-E10): 'DS.Filter := ''Name = ''''' + Edit1.Text + ''''''''
// an einem TDataSet. Der Filter ist meist KEIN SQL, sondern ein Ausdruck,
// den der Client auswertet (FireDAC-Expression-Engine, Data.DBCommon-
// TExprParser, ADO-Cursor-Engine) - ein Apostroph in der Eingabe sprengt den
// Ausdruck, '' OR Name<>'' hebelt ihn aus (CWE-943). Parametrisierte Filter
// gibt es nicht: TDataSet.Filter ist ein Text (Data.DB: 'property Filter:
// string'), kein Objekt mit Parametern. Sicher sind QuotedStr um den Wert
// und OnFilterRecord; Locate sucht einen Datensatz statt zu filtern. Bei
// der server-Variante nennt der Meldetext nur OnFilterRecord (E2, Nico
// 2026-12-16): geht der Text ins SQL, reicht QuotedStr nicht bei einem
// Server, der auch den Backslash als Maskierung liest (MySQL).
// Meldetext und Editorhilfen nennen deshalb KEINE Parameter-Loesung
// (Review 2026-12-16, Nico) - eine Abfrage mit ParamByName ist ein Umbau
// der Abfrage, keine Umstellung des Filters.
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
//   Negativ: Dialog-/Dateifilter-Klasse, ein Dataset ohne Filter
//   (dbExpress, FPC-TMemDataset; TSQLQuery ausserhalb des FPC-Dialekts, E1
//   2026-12-16 - IsNoFilterType), Literal mit '|' oder '*.', oder eine
//   Deklaration mit einer Nicht-DataSet-Klasse ohne Indiz 2.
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
// SELECT - FireDAC.Phys.SQLGenerator, GenerateSelectTable: 'if FFiltered
// then AddWhere(BuildFilter(FFilter))'; BuildFilter gibt den Text ohne
// FFilterTable unveraendert zurueck, sonst schreibt der Ausdrucks-Parser
// ihn neu. Wer FFilterTable setzt, steht in FireDAC.Comp.Client - Quelle
// liegt lokal nicht vor, daher vorsichtiger Meldetext "can reach"), sonst
// 'client'. Unbelegte Faelle (TIBTable, BDE auf SQL-Tabellen) bleiben
// konservativ 'client' (E9).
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
  uStaticFiles,   // ScanDialect - TSQLQuery filtert nur unter FPC (E1)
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
    PlainOperand: Boolean;  // RHS ist ein einzelner Operand (kein Literal, keine Kette)
  end;

  TFilterSite = record
    Recv     : string;
    TypeName : string;          // nur bei rpDeclared gefuellt
    Proof    : TReceiverProof;
    Server   : Boolean;         // TFDTable-Familie: Filter kann ins WHERE
  end;

  TUnitFacts = class
  strict private
    FFields     : TDictionary<string, string>;   // feldname klein -> Typ
    FParents    : TDictionary<string, string>;   // klasse klein -> Vorfahr
    FIndicators : TDictionary<string, Boolean>;  // empfaenger klein
  public
    constructor Create(UnitNode: TAstNode);
    destructor Destroy; override;
    function IsDataSetType(const TypeName: string): Boolean;
    function IsServerType(const TypeName: string): Boolean;
    function IsNoFilterType(const TypeName: string): Boolean;
    property Fields: TDictionary<string, string> read FFields;
    property Parents: TDictionary<string, string> read FParents;
    property Indicators: TDictionary<string, Boolean> read FIndicators;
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
  FFields     := TDictionary<string, string>.Create;
  FParents    := TDictionary<string, string>.Create;
  FIndicators := TDictionary<string, Boolean>.Create;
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
  FIndicators.Free;
  FParents.Free;
  FFields.Free;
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
    if TFilterClassFacts.IsFilterDataSetClass(Cur) then Exit(True);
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
    if TFilterClassFacts.IsServerFilterClass(Cur) then Exit(True);
    if TFilterClassFacts.IsFilterDataSetClass(Cur) then Exit(False);
    if not Parents.TryGetValue(LowerCase(Cur), Cur) then Exit(False);
    Cur := TFilterExprFacts.BareClassName(Cur);
  end;
  Result := False;
end;

// Kein Filter an diesem Typ: die Klasse selbst oder ein Vorfahr in dieser
// Unit ist ein Dataset ohne Filter (IsNoFilterClass) oder - ausserhalb des
// FPC-Dialekts - eine Klasse, die nur unter FPC filtert (TSQLQuery: SQLDB
// filtert lokal, die gleichnamige dbExpress-Klasse wirft; E1 2026-12-16).
// Der Dialekt ist View-State des Laufs (wie SCA041/SCA129).
function TUnitFacts.IsNoFilterType(const TypeName: string): Boolean;
var
  Cur   : string;
  Depth : Integer;
  Fpc   : Boolean;
begin
  Fpc := TStaticFiles.ScanDialect = dlFpc;
  Cur := TFilterExprFacts.BareClassName(TypeName);
  for Depth := 0 to 8 do
  begin
    if TFilterClassFacts.IsNoFilterClass(Cur) then Exit(True);
    if TFilterClassFacts.IsFpcOnlyFilterClass(Cur) then Exit(not Fpc);
    if TFilterClassFacts.IsFilterDataSetClass(Cur) then Exit(False);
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

// Typ eines Parameters oder einer Local der Routine ('' = keiner).
function TypeOfRoutineVar(Method: TAstNode; const Name: string): string;
var
  Kind : TNodeKind;
  Lst  : TList<TAstNode>;
  N    : TAstNode;
begin
  for Kind in [nkParam, nkLocalVar] do
  begin
    Lst := Method.FindAll(Kind);
    try
      for N in Lst do
        if SameText(StripParamModifier(N.Name), Name)
           and (Trim(N.TypeRef) <> '') then
          Exit(Trim(N.TypeRef));
    finally
      Lst.Free;
    end;
  end;
  Result := '';
end;

// Inline-Var 'var Q := TFDQuery.Create(nil)' traegt keinen Typ: Klasse aus
// dem Konstruktoraufruf ('' = keiner).
function TypeOfInlineCreate(Method: TAstNode; const Name: string): string;
var
  Lst : TList<TAstNode>;
  N   : TAstNode;
  R   : string;
  p   : Integer;
begin
  Lst := Method.FindAll(nkAssign);
  try
    for N in Lst do
    begin
      if not SameText(Trim(N.Name), Name) then Continue;
      R := Trim(N.TypeRef);
      p := Pos('.create', LowerCase(R));
      if (p > 1) and IsPlainIdent(Copy(R, 1, p - 1)) then
        Exit(Copy(R, 1, p - 1));
    end;
  finally
    Lst.Free;
  end;
  Result := '';
end;

// Deklarierter Typ des Empfaengers: einfacher Bezeichner -> Parameter/Local
// der Routine (Inline-Var ohne Typ ueber '<Klasse>.Create'), dann Felder der
// Unit; Pfad 'A.B' -> Feld B der Unit (Datenmodul in derselben Unit).
// Indizes/Aufrufe im Pfad -> '' (kein Beweis).
function DeclaredTypeOf(Method: TAstNode; Facts: TUnitFacts;
  const Receiver: string): string;
var
  Last : string;
  p    : Integer;
begin
  Result := '';
  if (Pos('[', Receiver) > 0) or (Pos('(', Receiver) > 0)
     or (Pos('^', Receiver) > 0) then Exit;
  p := LastDelimiter('.', Receiver);
  Last := Trim(Copy(Receiver, p + 1, MaxInt));
  if not IsPlainIdent(Last) then Exit;
  if p = 0 then
  begin
    Result := TypeOfRoutineVar(Method, Last);
    if Result = '' then
      Result := TypeOfInlineCreate(Method, Last);
    if Result <> '' then Exit;
  end;
  if not Facts.Fields.TryGetValue(LowerCase(Last), Result) then
    Result := '';
end;

// Ein Term ist unsicher, wenn ihn nichts als sicher beweist (Kopf-Kommentar).
function TermUnsafe(Method: TAstNode; const Term: string): Boolean;
const
  TO_STRING_SUFFIX = '.tostring';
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
  if (Length(Base) > Length(TO_STRING_SUFFIX))
     and Base.EndsWith(TO_STRING_SUFFIX) then
    Base := Copy(Base, 1, Length(Base) - Length(TO_STRING_SUFFIX));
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

// Maske aus Literalteilen dekodieren; False, wenn ein Teil keine Konstante
// ist - eine Variable als Maske ist nicht bewertbar.
function TryDecodeMask(const Mask: string; out MaskText: string): Boolean;
var
  SB   : TStringBuilder;
  P, D : string;
begin
  MaskText := '';
  SB := TStringBuilder.Create;
  try
    for P in TFilterExprFacts.SplitConcat(Mask) do
    begin
      if not TFilterExprFacts.TryDecodeLiteral(P, D) then Exit(False);
      SB.Append(D);
    end;
    MaskText := SB.ToString;
    Result := True;
  finally
    SB.Free;
  end;
end;

// Format('Name = ''%s''', [X]) - nur Text-Platzhalter tragen Eingabe.
procedure EvalFormat(Method: TAstNode; const Term: string; var E: TFilterEval);
var
  Mask, MaskText  : string;
  Elems           : TArray<string>;
  ArgIdx, MaskPos : TArray<Integer>;
  k               : Integer;
begin
  if not TFilterExprFacts.TrySplitFormat(Term, Mask, Elems) then
  begin
    if TermUnsafe(Method, Term) then
      NoteUnsafe(E, Term, E.Skeleton, '');
    Exit;
  end;
  if not TryDecodeMask(Mask, MaskText) then
  begin
    // Maske unbekannt: jedes unsichere Element zaehlt.
    for k := 0 to High(Elems) do
      if TermUnsafe(Method, Elems[k]) then
        NoteUnsafe(E, Elems[k], E.Skeleton, 'format');
    E.Skeleton := E.Skeleton + FILTER_OPERAND_MARK;
    Exit;
  end;
  TFilterExprFacts.TextPlaceholders(MaskText, ArgIdx, MaskPos);
  for k := 0 to High(ArgIdx) do
    if (ArgIdx[k] <= High(Elems)) and TermUnsafe(Method, Elems[ArgIdx[k]]) then
      NoteUnsafe(E, Elems[ArgIdx[k]],
        E.Skeleton + Copy(MaskText, 1, MaskPos[k] - 1), 'format');
  E.Skeleton := E.Skeleton + MaskText;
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
// Datenfluss (S := '..' + Edit1.Text; DS.Filter := S). Ein einzelner
// Operand bleibt sicher und traegt PlainOperand (NoteServerWholeExpr).
function EvalFilterRhs(Method: TAstNode; const Lhs, RHS: string): TFilterEval;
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
  Result.PlainOperand := True;
end;

// Ganzer Ausdruck aus Eingabe: client-seitig bewusstes Experten-Feature
// (kein Fund), server-seitig SQL im WHERE (Fund) - E4. Nur fuer einen
// einzelnen Operanden (E.PlainOperand).
procedure NoteServerWholeExpr(Method: TAstNode; const RHS: string;
  var E: TFilterEval);
var
  T : string;
begin
  T := Trim(RHS);
  if not TermUnsafe(Method, T) then Exit;
  E.Unsafe := True;
  E.Expr := T;
  E.Form := 'whole';
  E.UserInput := TFilterExprFacts.HasUserInputToken(LowerCase(T));
end;

// Beweis, dass der Empfaenger ein DataSet ist; rpNone = kein Fund (auch
// fuer Dialog-Filter).
function ProveReceiver(Method: TAstNode; Facts: TUnitFacts;
  const Recv: string): TFilterSite;
var
  TypeName : string;
begin
  Result := Default(TFilterSite);
  Result.Recv := Recv;
  TypeName := DeclaredTypeOf(Method, Facts, Recv);
  if TypeName <> '' then
  begin
    if TFilterClassFacts.IsDialogFilterClass(TypeName) then Exit;
    // Unidirektional bzw. ohne Filter-Implementierung: kein Filterausdruck
    // (auch ein Nachfahre in der Unit; TSQLQuery nur ausserhalb von FPC).
    if Facts.IsNoFilterType(TypeName) then Exit;
    if Facts.IsDataSetType(TypeName) then
    begin
      Result.Proof := rpDeclared;
      Result.TypeName := TypeName;
      Result.Server := Facts.IsServerType(TypeName);
      Exit;
    end;
  end;
  if Facts.Indicators.ContainsKey(LowerCase(Recv)) then
    Result.Proof := rpIndicator
  else if TypeName = '' then
    // Deklariert mit fremder Klasse und ohne Indiz: kein DataSet-Bezug,
    // auch nicht ueber die Grammatik - nur Undeklariertes geht dorthin.
    Result.Proof := rpGrammar;
end;

function EvalSite(Method, Assign: TAstNode; const Site: TFilterSite): TFilterEval;
begin
  Result := EvalFilterRhs(Method, Assign.Name, Assign.TypeRef);
  if Site.Server and Result.PlainOperand then
    NoteServerWholeExpr(Method, Assign.TypeRef, Result);
end;

// Unsicher, kein Dialog-Filter; ohne Typ- oder Indiz-Beweis muss der Text
// nach Filter-Grammatik aussehen.
function IsReportable(Proof: TReceiverProof; const E: TFilterEval): Boolean;
begin
  Result := E.Unsafe
    and not TFilterExprFacts.LooksLikeDialogFilter(E.Skeleton)
    and ((Proof <> rpGrammar)
         or TFilterExprFacts.HasFilterGrammar(E.Skeleton));
end;

function ConfidenceOf(Proof: TReceiverProof; const E: TFilterEval): TFindingConfidence;
begin
  case Proof of
    rpDeclared:
      if E.UserInput then Result := fcHigh else Result := fcMedium;
    rpIndicator:
      Result := fcMedium;
  else
    Result := fcLow;
  end;
end;

function FindingMessage(const Site: TFilterSite; const E: TFilterEval): string;
var
  Shown : string;
begin
  Shown := E.Expr;
  if E.Form = 'var' then
    Shown := E.Expr2 + ' (via ' + E.Expr + ')';
  // Keine Parameter-Empfehlung: an einer TFDTable gibt es weder ein SQL
  // noch Parameter fuer den Filter (Review 2026-12-16). Die server-
  // Variante nennt auch QuotedStr nicht (E2): im SQL reicht das verdoppelte
  // Apostroph nicht bei jedem Server (MySQL liest auch den Backslash).
  if Site.Server then
    Result := Format('%s.Filter built from %s - a TFDTable filter can ' +
      'reach the SQL WHERE (Live Data Window); filter in OnFilterRecord ' +
      'instead', [Site.Recv, Shown])
  else
    Result := Format('%s.Filter built from %s - escape with QuotedStr ' +
      'or filter in OnFilterRecord', [Site.Recv, Shown]);
end;

function NewFinding(const FileName: string; Method, Assign: TAstNode;
  const Site: TFilterSite; const E: TFilterEval): TLeakFinding;
begin
  Result := TLeakFinding.New(FileName, Method.Name, Assign.Line,
    FindingMessage(Site, E), fkDataSetFilterInjection,
    ConfidenceOf(Site.Proof, E));
  if Site.Server then
    Result.LeakVariant := 'server'
  else
    Result.LeakVariant := 'client';
  Result.WithFixCol(Assign.Col)
   .WithFixArg(FA_NAME, Site.Recv)
   .WithFixArg(FA_TYPE, Site.TypeName)
   .WithFixArg(FA_EXPR, E.Expr)
   .WithFixArg(FA_OP, E.Op)
   .WithFixArg(FA_FORM, E.Form);
  if E.Form = 'var' then
    Result.WithFixArg(FA_EXPR2, E.Expr2);
end;

// Lines: je Zeile hoechstens ein Fund, ueber alle Routinen der Unit.
procedure AnalyzeMethod(Method: TAstNode; Facts: TUnitFacts;
  const FileName: string; Lines: TDictionary<Integer, Boolean>;
  Results: TObjectList<TLeakFinding>);
var
  Assigns : TList<TAstNode>;
  N       : TAstNode;
  Recv    : string;
  Site    : TFilterSite;
  E       : TFilterEval;
begin
  Assigns := Method.FindAll(nkAssign);
  try
    for N in Assigns do
    begin
      if not TFilterExprFacts.TryFilterReceiver(N.Name, Recv) then Continue;
      if Recv = '' then Continue;           // with-Block: bewusst stumm
      if Lines.ContainsKey(N.Line) then Continue;
      Site := ProveReceiver(Method, Facts, Recv);
      if Site.Proof = rpNone then Continue;
      E := EvalSite(Method, N, Site);
      if not IsReportable(Site.Proof, E) then Continue;
      Results.Add(NewFinding(FileName, Method, N, Site, E));
      Lines.Add(N.Line, True);
    end;
  finally
    Assigns.Free;
  end;
end;

{ TDataSetFilterInjectionDetector }

class procedure TDataSetFilterInjectionDetector.AnalyzeUnit(UnitNode: TAstNode;
  const FileName: string; Results: TObjectList<TLeakFinding>);
var
  Facts   : TUnitFacts;
  Methods : TList<TAstNode>;
  M       : TAstNode;
  Lines   : TDictionary<Integer, Boolean>;
begin
  if UnitNode = nil then Exit;
  Facts := TUnitFacts.Create(UnitNode);
  Lines := TDictionary<Integer, Boolean>.Create;
  Methods := UnitNode.FindAll(nkMethod);
  try
    for M in Methods do
      AnalyzeMethod(M, Facts, FileName, Lines, Results);
  finally
    Methods.Free;
    Lines.Free;
    Facts.Free;
  end;
end;

end.
