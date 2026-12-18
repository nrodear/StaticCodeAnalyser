unit uLexer;

// Delphi-Lexer: zerlegt Quelltext in Token-Stream.
// Schlüsselwörter werden case-insensitiv erkannt.

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.TypInfo;

type
  TTokenKind = (
    tkUnknown,
    // --- Schlüsselwörter (alphabetisch sortiert für Binärsuche) ---
    tkKwAbstract, tkKwAnd, tkKwArray, tkKwAs, tkKwAsm,
    tkKwBegin, tkKwBreak,
    tkKwCase, tkKwClass, tkKwConst, tkKwConstructor, tkKwContinue,
    tkKwDeprecated, tkKwDestructor, tkKwDiv, tkKwDo, tkKwDownto,
    tkKwElse, tkKwEnd, tkKwExcept, tkKwExit, tkKwExternal,
    tkKwFalse, tkKwFinalization, tkKwFinally, tkKwFor, tkKwForward,
    tkKwFunction, tkKwGoto,
    tkKwIf, tkKwImplementation, tkKwIn, tkKwInherited,
    tkKwInitialization, tkKwInline, tkKwInterface, tkKwIs,
    tkKwLabel, tkKwMod,
    tkKwNil, tkKwNot,
    tkKwObject, tkKwOf, tkKwOn, tkKwOperator, tkKwOr, tkKwOut,
    tkKwOverload, tkKwOverride,
    tkKwPacked, tkKwPrivate, tkKwProcedure, tkKwProgram,
    tkKwProperty, tkKwProtected, tkKwPublic, tkKwPublished,
    tkKwRaise, tkKwRead, tkKwRecord, tkKwReintroduce, tkKwRepeat,
    tkKwResult, tkKwSet, tkKwShl, tkKwShr, tkKwStatic, tkKwString,
    tkKwThen, tkKwTo, tkKwTrue, tkKwTry, tkKwType,
    tkKwUnit, tkKwUntil, tkKwUses,
    tkKwVar, tkKwVirtual,
    tkKwWhile, tkKwWith, tkKwWrite, tkKwXor,
    // --- Bezeichner und Literale ---
    tkIdent,
    tkIntLit, tkFloatLit, tkStrLit,
    // --- Operatoren und Satzzeichen ---
    tkAssign,     // :=
    tkColon,      // :
    tkSemicolon,  // ;
    tkComma,      // ,
    tkDot,        // .
    tkDotDot,     // ..
    tkLParen,     // (
    tkRParen,     // )
    tkLBracket,   // [
    tkRBracket,   // ]
    tkAt,         // @
    tkCaret,      // ^
    tkPlus,       // +
    tkMinus,      // -
    tkStar,       // *
    tkSlash,      // /
    tkEq,         // =
    tkNeq,        // <>
    tkLt,         // <
    tkLtEq,       // <=
    tkGt,         // >
    tkGtEq,       // >=
    // --- Dateiende ---
    tkEof
  );

  TToken = record
    Kind  : TTokenKind;
    Value : string;
    Line  : Integer;
    Col   : Integer;
    function IsKeyword: Boolean;
    function IsMethodHead: Boolean;
    function IsVisibility: Boolean;
  end;

  // A.5 Phase 1a: Conditional-Compilation-Stack ohne Skip-Wirkung.
  // Pro {$IFDEF/{$IFNDEF/{$IF wird ein Frame gepusht (immer Active=True
  // in Phase 1a - kein Defines-Eval, kein Token-Skip). Phase 1b/2 wird
  // die Active-Flag aus dem Define-Set ableiten und im Lexer-Loop
  // Tokens skippen wenn nicht Active.
  TConditionalState = record
    Active        : Boolean;  // True = Token-Emit aktiv (Phase 1a: immer True)
    InElse        : Boolean;  // True wenn aktuell im else-Branch
    // Hat in DIESER IF-Kette schon irgendein Branch aktiviert? Ohne das
    // Gedaechtnis hatte ELSE nur den naiven Toggle - und der machte nach
    // einem genommenen IF und einem uebersprungenen ELSEIF den
    // ELSE-Branch wieder AN: {$IF True} a {$ELSEIF X} b {$ELSE} c
    // {$ENDIF} emittierte a UND c (doppelte Deklarationen im
    // Token-Strom). ELSEIF wiederum konnte ueberhaupt nie aktivieren,
    // weil es den Parent INKLUSIVE des eigenen (inaktiven) Top-Frames
    // pruefte. Beides Review G1-1, 2026-08-25.
    AnyBranchTaken: Boolean;
    DirectiveLine : Integer;  // Zeile des oeffnenden {$IFDEF
  end;

  // Welle 2/3 (Core-Detektoren-Architektur): {$IFDEF}-Quell-Range [S..E].
  // Debug=True wenn DEBUG-guarded (fuer SCA017); alle Ranges auch fuer
  // preprocessor-branch-Guards (SCA011/SCA166).
  TSrcRange = record S, E: Integer; Debug: Boolean; end;
  // Interner Tracking-Frame fuer DEBUG-guarded {$IFDEF}-Bloecke (read-only,
  // beruehrt die bestehende FConditionalStack-Logik NICHT).
  TDbgFrame = record Start: Integer; Debug: Boolean; end;

  TLexer = class
  private
    FSource  : string;
    FLen     : Integer;
    FPos     : Integer;    // 1-basiert
    FLine    : Integer;
    FCol     : Integer;
    FPeeked  : Boolean;
    FPeekTok : TToken;

    // A.5 Phase 1a: Conditional-Stack. Top = aktive Direktive.
    FConditionalStack : TArray<TConditionalState>;
    // Statistik: max. erreichte Stack-Tiefe pro Lexer-Lauf
    // (fuer Phase 1b-Audit + Tests).
    FConditionalMaxDepth : Integer;

    // A.5 Phase 1b: Defines-Set + Skip-Schalter.
    // FDefines case-insensitiv, sortiert.
    // FConditionalSkipEnabled: Default False (kompatibel zu Phase 1a -
    // kein Verhaltens-Change). Wenn aktiviert: Token-Stream skipt
    // Branches in denen CurrentlyActive=False.
    FDefines                : TStringList;
    FConditionalSkipEnabled : Boolean;
    // Statistik: wieviele Tokens wurden uebersprungen (fuer Telemetrie).
    FConditionalSkippedTokens : Integer;
    // Include-Define-Tracking (Charge 14, Opt-in): Verzeichnis der
    // gescannten Datei fuer die {$I}-Aufloesung ('' = Feature inaktiv,
    // z.B. In-Memory-Quellen) und die Rekursionstiefe der
    // Include-Kette (Includes in Includes; harte Grenze 3).
    FSourceDir              : string;
    FIncludeDepth           : Integer;

    // Welle 2: separater read-only Tracker fuer DEBUG-guarded {$IFDEF}-Ranges.
    // Voellig unabhaengig von FConditionalStack (dort keine Aenderung).
    FDbgStack          : TArray<TDbgFrame>;
    FConditionalRanges : TArray<TSrcRange>;
    procedure TrackDbgRange(const ABody: string; ALine: Integer);
    procedure RecordDbgRange(S, E: Integer; ADebug: Boolean);

    class var FKeywords: TDictionary<string, TTokenKind>;
    class procedure InitKeywords; static;

    function  CurChar: Char; inline;
    function  PeekChar(Offset: Integer = 1): Char; inline;
    procedure Advance(Count: Integer = 1);
    procedure SkipWhitespace;
    function  ReadLineComment: TToken;
    function  ReadBraceComment: TToken;
    function  ReadParenStarComment: TToken;
    function  ReadString: TToken;
    function  ReadNumber: TToken;
    function  ReadIdent: TToken;
    function  MakeTok(AKind: TTokenKind; const AVal: string;
                      ALine, ACol: Integer): TToken; inline;
    function  ScanNext: TToken;

    // A.5 Phase 1a: Direktive-Recognition + Stack-Pflege.
    procedure HandleConditionalDirective(const ABody: string; ALine: Integer);
    // Include-Define-Tracking (Opt-in): laedt die {$I}-Datei und
    // uebernimmt die WIRKUNG ihrer {$DEFINE}/{$UNDEF}-Direktiven in
    // FDefines - ausgewertet ueber einen Sub-Lexer mit EIGENEM
    // Konditional-Stack (Include-Dateien definieren typisch bedingt,
    // IdCompilerDefines.inc-Muster; ein unbalanciertes Include darf
    // den Stack des Hauptstroms nicht zerlegen). Best-effort: nicht
    // auffindbare/lesbare Dateien werden still uebergangen - das ist
    // exakt das Verhalten OHNE Feature.
    procedure ProcessIncludeDefines(const AFileName: string);
    procedure PushConditional(AActive: Boolean; ALine: Integer);
    procedure PopConditional;
    procedure ToggleConditionalToElse;

    // A.5 Phase 1b: Defines-Auswertung + Skip-Helpers.
    function IsDefined(const AName: string): Boolean;
    function CurrentlyActive: Boolean;
    // Wie CurrentlyActive, aber OHNE den Top-Frame: der Parent-Kontext
    // einer ELSEIF/ELSE-Entscheidung. Der Top-Frame ist dort gerade
    // Gegenstand der Entscheidung - ihn mitzupruefen hiesse, den
    // inaktiven IF-Zweig als "Parent verbietet es" zu lesen.
    function ParentActiveExclTop: Boolean;
    function ParseDirectiveIdent(const ABody: string;
      var Pos: Integer): string;

    // A.5 Phase 2.1: Mini-Expression-Parser fuer {$IF ...}.
    // Recursive-Descent. Default-True (konservativ) bei Unbekanntem.
    function EvalIfExpression(const ABody: string; APos: Integer): Boolean;
    function EvalOrExpr(const A: string; var P: Integer): Boolean;
    function EvalAndExpr(const A: string; var P: Integer): Boolean;
    function EvalNotExpr(const A: string; var P: Integer): Boolean;
    function EvalPrimary(const A: string; var P: Integer): Boolean;
    procedure SkipExprWhitespace(const A: string; var P: Integer);
    function MatchExprKeyword(const A: string; var P: Integer;
      const KW: string): Boolean;
  public
    class constructor Create;
    class destructor Destroy;

    constructor Create(const ASource: string);

    function Next: TToken;
    function Peek: TToken;
    function Consume(AKind: TTokenKind): TToken;
    function TryConsume(AKind: TTokenKind; out Tok: TToken): Boolean;
    function AtEnd: Boolean;

    // A.5 Phase 1a: Read-only-Zugriff fuer Tests und Telemetrie.
    function ConditionalDepth: Integer;
    function ConditionalMaxDepth: Integer;
    // Welle 2: die im Lexer-Lauf gesammelten DEBUG-guarded Quell-Ranges
    // ({$IFDEF DEBUG}..{$ENDIF} bzw. ..{$ELSE}). Fuer nkConditionalRange-Marker.
    function ConditionalDebugRanges: TArray<TSrcRange>;

    // A.5 Phase 1b: Defines + Skip-Steuerung.
    // Default-Konstruktor laesst FConditionalSkipEnabled=False -
    // Verhalten identisch zu Phase 1a. Aktivierung explizit per
    // EnableConditionalSkipping(<Defines>).
    procedure AddDefine(const AName: string);
    procedure RemoveDefine(const AName: string);
    // Include-Define-Tracking: Verzeichnis der Quelldatei setzen
    // (Basis der {$I}-Aufloesung). Ohne Aufruf bleibt das Feature
    // fuer diese Instanz inaktiv (In-Memory-Quellen haben kein
    // Verzeichnis). Wirkt nur bei gLexerIncludeDefinesEnabled=True.
    procedure SetSourceDir(const ADir: string);
    procedure EnableConditionalSkipping;
    procedure DisableConditionalSkipping;
    function  IsConditionalSkippingEnabled: Boolean;
    function  ConditionalSkippedTokens: Integer;

    destructor Destroy; override;
  end;

// A.5 Phase 1b-Wiring: globale Default-Konfiguration. Wird von
// uParser2.TParser2.ParseSource gelesen und auf jeden neu erzeugten
// Lexer angewendet. Gesetzt wird sie JE LAUF von uEngineApi
// (Req.IfdefDefines); die VARIABLE startet False, aber seit dem
// Produktentscheid vom 05.09.2026 fuellt TScanRequest.Init die
// Defines mit der Windows-Compiler-Sicht (DefaultIfdefDefines) -
// effektiv ist die Ein-Zweig-Sicht damit ueberall Default, die
// Doppelzweig-Sicht Opt-out (Req.IfdefDefines := nil bzw. CLI
// --no-ifdef-aware).
//
// Lazy-init: gLexerIfdefDefines wird beim ersten Add erstellt und in
// finalization freigegeben. Thread-safe ist NICHT noetig - CLI-Args
// werden vor dem Scan-Lauf gesetzt, Scan ist single-threaded.
var
  gLexerIfdefSkipEnabled : Boolean = False;
  gLexerIfdefDefines     : TStringList = nil;
  // Include-Define-Tracking (Charge 14): OPT-IN (CLI
  // --include-defines, Req.IncludeDefines). Getrennt vom
  // Skip-Schalter, weil es nur in Kombination mit der
  // Ein-Zweig-Sicht Wirkung entfaltet - erst Messlauf, dann
  // Default-Entscheid (dasselbe Muster wie beim IFDEF-Paket).
  gLexerIncludeDefinesEnabled : Boolean = False;

procedure LexerIfdefAddDefine(const AName: string);
procedure LexerIfdefRemoveDefine(const AName: string);
procedure LexerIfdefClear;

implementation

uses
  System.IOUtils,   // TFile/TPath fuer das Include-Define-Tracking
  uCrashDiag;       // IsFatalScanException (E3)

// noinspection-file AvoidOut, BeginEndRequired, CanBeClassMethod, CanBeStrictPrivate, CaseStatementSize, ConsecutiveSection, CyclomaticComplexity, DeepNesting, FreeAndNilHint, GodClass, GroupedDeclaration, IfElseBegin, LargeClass, LongMethod, MultipleExit, NilComparison, PublicMemberWithoutDoc, RaisingRawException, RedundantBoolean, RedundantConditional, RedundantJump, StringConcatInLoop, TooLongLine, UnsortedUses, UnusedPublicMember
// Lexer-Token-Builder: kurze char-/keyword-Concats. MultipleExit = guard-
// clauses fuer EOF/Comment-Boundaries beim Tokenize-Stream.

{ TToken }

function TToken.IsKeyword: Boolean;
begin
  Result := (Kind >= tkKwAbstract) and (Kind <= tkKwXor);
end;

function TToken.IsMethodHead: Boolean;
begin
  Result := Kind in [tkKwProcedure, tkKwFunction,
                     tkKwConstructor, tkKwDestructor, tkKwOperator];
end;

function TToken.IsVisibility: Boolean;
begin
  Result := Kind in [tkKwPublic, tkKwPrivate, tkKwProtected, tkKwPublished];
end;

{ TLexer – Klassen-Initialisierung }

class constructor TLexer.Create;
begin
  InitKeywords;
end;

class destructor TLexer.Destroy;
begin
  FreeAndNil(FKeywords);
end;

class procedure TLexer.InitKeywords;
const
  N = 82;
  Names: array[0..N-1] of string = (
    'abstract','and','array','as','asm',
    'begin','break',
    'case','class','const','constructor','continue',
    'deprecated','destructor','div','do','downto',
    'else','end','except','exit','external',
    'false','finalization','finally','for','forward','function','goto',
    'if','implementation','in','inherited','initialization',
    'inline','interface','is',
    'label','mod',
    'nil','not',
    'object','of','on','operator','or','out','overload','override',
    'packed','private','procedure','program','property',
    'protected','public','published',
    'raise','read','record','reintroduce','repeat','result',
    'set','shl','shr','static','string',
    'then','to','true','try','type',
    'unit','until','uses',
    'var','virtual',
    'while','with','write','xor'
  );
  Kinds: array[0..N-1] of TTokenKind = (
    tkKwAbstract,tkKwAnd,tkKwArray,tkKwAs,tkKwAsm,
    tkKwBegin,tkKwBreak,
    tkKwCase,tkKwClass,tkKwConst,tkKwConstructor,tkKwContinue,
    tkKwDeprecated,tkKwDestructor,tkKwDiv,tkKwDo,tkKwDownto,
    tkKwElse,tkKwEnd,tkKwExcept,tkKwExit,tkKwExternal,
    tkKwFalse,tkKwFinalization,tkKwFinally,tkKwFor,tkKwForward,
    tkKwFunction,tkKwGoto,
    tkKwIf,tkKwImplementation,tkKwIn,tkKwInherited,
    tkKwInitialization,tkKwInline,tkKwInterface,tkKwIs,
    tkKwLabel,tkKwMod,
    tkKwNil,tkKwNot,
    tkKwObject,tkKwOf,tkKwOn,tkKwOperator,tkKwOr,tkKwOut,
    tkKwOverload,tkKwOverride,
    tkKwPacked,tkKwPrivate,tkKwProcedure,tkKwProgram,
    tkKwProperty,tkKwProtected,tkKwPublic,tkKwPublished,
    tkKwRaise,tkKwRead,tkKwRecord,tkKwReintroduce,tkKwRepeat,
    tkKwResult,tkKwSet,tkKwShl,tkKwShr,tkKwStatic,tkKwString,
    tkKwThen,tkKwTo,tkKwTrue,tkKwTry,tkKwType,
    tkKwUnit,tkKwUntil,tkKwUses,
    tkKwVar,tkKwVirtual,
    tkKwWhile,tkKwWith,tkKwWrite,tkKwXor
  );
var
  i: Integer;
begin
  FKeywords := TDictionary<string, TTokenKind>.Create(N * 2);
  for i := 0 to N - 1 do
    FKeywords.Add(Names[i], Kinds[i]);
end;

{ TLexer }

constructor TLexer.Create(const ASource: string);
begin
  inherited Create;
  FSource  := ASource;
  FLen     := Length(ASource);
  FPos     := 1;
  FLine    := 1;
  FCol     := 1;
  FPeeked  := False;
  // A.5 Phase 1b: Defines case-insensitive, sortiert fuer Binary-Search.
  FDefines := TStringList.Create;
  FDefines.CaseSensitive := False;
  FDefines.Sorted        := True;
  FDefines.Duplicates    := dupIgnore;
  FConditionalSkipEnabled   := False;  // Default: kompatibel zu Phase 1a
  FConditionalSkippedTokens := 0;
end;

destructor TLexer.Destroy;
begin
  FDefines.Free;
  inherited;
end;

function TLexer.CurChar: Char;
begin
  if FPos <= FLen then Result := FSource[FPos]
                  else Result := #0;
end;

function TLexer.PeekChar(Offset: Integer): Char;
var
  p: Integer;
begin
  p := FPos + Offset;
  if p <= FLen then Result := FSource[p]
               else Result := #0;
end;

procedure TLexer.Advance(Count: Integer);
var
  i: Integer;
begin
  for i := 1 to Count do
  begin
    if FPos > FLen then Break;
    if FSource[FPos] = #10 then
    begin
      Inc(FLine);
      FCol := 1;
    end
    else
      Inc(FCol);
    Inc(FPos);
  end;
end;

procedure TLexer.SkipWhitespace;
begin
  while (FPos <= FLen) and (FSource[FPos] <= ' ') do
    Advance;
end;

function TLexer.MakeTok(AKind: TTokenKind; const AVal: string;
  ALine, ACol: Integer): TToken;
begin
  Result.Kind  := AKind;
  Result.Value := AVal;
  Result.Line  := ALine;
  Result.Col   := ACol;
end;

function TLexer.ReadLineComment: TToken;
var
  L, C: Integer;
  Start: Integer;
begin
  L     := FLine;
  C     := FCol;
  Start := FPos;
  while (FPos <= FLen) and (FSource[FPos] <> #10) do
    Advance;
  Result := MakeTok(tkUnknown, Copy(FSource, Start, FPos - Start), L, C);
end;

function TLexer.ReadBraceComment: TToken;
// { ... }  oder  {$ ... } (Compiler-Direktive)
// A.5 Phase 1a: Conditional-Direktiven ({$IFDEF/{$ELSE/{$ENDIF/etc.)
// werden recognized und pflegen FConditionalStack. KEIN Token-Skip in
// Phase 1a - alle Tokens weiter normal emittiert. Phase 1b haengt die
// Active-Flag aus dem Define-Set ab und skippt im Lexer-Loop.
var
  L, C, BodyStart : Integer;
  Body            : string;
begin
  L := FLine; C := FCol;
  Advance; // skip '{'
  BodyStart := FPos;
  while (FPos <= FLen) and (CurChar <> '}') do
    Advance;
  // Body ohne oeffnende/schliessende Klammer
  if FPos > BodyStart then
    Body := Copy(FSource, BodyStart, FPos - BodyStart)
  else
    Body := '';
  if FPos <= FLen then Advance; // skip '}'

  // Direktive-Erkennung: Body muss mit '$' beginnen (= '{$..}')
  if (Length(Body) >= 1) and (Body[1] = '$') then
    HandleConditionalDirective(Body, L);

  Result := MakeTok(tkUnknown, '', L, C);
end;

function TLexer.ReadParenStarComment: TToken;
// (* ... *)  oder  (*$ ... *) (Compiler-Direktive Alternate-Syntax)
// A.5 Phase 2.2: erkennt '(*$IFDEF X*)' analog zu '{$IFDEF X}'.
var
  L, C, BodyStart, BodyEnd : Integer;
  Body                     : string;
begin
  L := FLine; C := FCol;
  Advance(2); // skip '(*'
  BodyStart := FPos;
  BodyEnd   := FPos;
  while FPos <= FLen do
  begin
    if (CurChar = '*') and (PeekChar = ')') then
    begin
      BodyEnd := FPos;
      Advance(2);
      Break;
    end;
    Advance;
  end;
  if BodyEnd > BodyStart then
    Body := Copy(FSource, BodyStart, BodyEnd - BodyStart)
  else
    Body := '';

  if (Length(Body) >= 1) and (Body[1] = '$') then
    HandleConditionalDirective(Body, L);

  Result := MakeTok(tkUnknown, '', L, C);
end;

function TLexer.ReadString: TToken;
// Verarbeitet Delphi-Stringliterale: 'text', #nn und Kombinationen wie 'a'#10'b'.
// CurChar zeigt beim Aufruf auf das öffnende ' oder #.
var
  L, C: Integer;
  S   : string;
begin
  L := FLine; C := FCol;
  S := '';
  while FPos <= FLen do
  begin
    if CurChar = '''' then
    begin
      Advance; // öffnendes ' überspringen
      while FPos <= FLen do
      begin
        if CurChar = '''' then
        begin
          Advance; // ' konsumieren
          if (FPos <= FLen) and (CurChar = '''') then
          begin
            // '' innerhalb des Strings = maskiertes einfaches Anführungszeichen
            S := S + '''';
            Advance;
          end
          else
            Break; // schließendes ' – Segment abgeschlossen
        end
        else
        begin
          S := S + CurChar;
          Advance;
        end;
      end;
    end
    else if CurChar = '#' then
    begin
      // Zeichencode #nn (dezimal) ODER #$hhhh (hex). BMP-Bereich
      // (0..65535). Hoehere Codepoints (Astral-Plane) brauchen
      // Surrogate-Paare und werden im Lexer durch U+FFFD (REPLACEMENT
      // CHARACTER) ersetzt - der Source-Text ist dann technisch falsch,
      // aber der Lexer crasht nicht und der Parser sieht weiter ein
      // gueltiges StrLit-Token.
      // Frueher fehlte der `$`-Pfad: `#$41` wurde als `#<leer>` (NUL) +
      // `$41` (separates Number-Token) gelesen - der Hex-Char-Literal
      // tauchte im AST nie zusammenhaengend auf.
      Advance;
      var Num    : string := '';
      var IsHex  : Boolean := False;
      if (FPos <= FLen) and (CurChar = '$') then
      begin
        IsHex := True;
        Advance;
        while (FPos <= FLen) and CharInSet(CurChar,
              ['0'..'9', 'A'..'F', 'a'..'f']) do
        begin
          Num := Num + CurChar;
          Advance;
        end;
      end
      else
      begin
        while (FPos <= FLen) and CharInSet(CurChar, ['0'..'9']) do
        begin
          Num := Num + CurChar;
          Advance;
        end;
      end;
      var CodePoint : Integer;
      if IsHex then
        CodePoint := StrToIntDef('$' + Num, 0)
      else
        CodePoint := StrToIntDef(Num, 0);
      if (CodePoint < 0) or (CodePoint > $FFFF) then
        S := S + #$FFFD
      else
        S := S + Chr(CodePoint);
    end
    else
      Break; // kein weiteres String-Segment
  end;
  Result := MakeTok(tkStrLit, S, L, C);
end;

function TLexer.ReadNumber: TToken;
var
  L, C  : Integer;
  Start : Integer;
  Kind  : TTokenKind;
begin
  L     := FLine;
  C     := FCol;
  Start := FPos;
  Kind  := tkIntLit;

  if CurChar = '$' then
  begin
    // Hex-Literal
    Advance;
    while CharInSet(CurChar, ['0'..'9', 'A'..'F', 'a'..'f']) do
      Advance;
  end
  else
  begin
    while CharInSet(CurChar, ['0'..'9']) do Advance;
    if (CurChar = '.') and (PeekChar <> '.') then
    begin
      Kind := tkFloatLit;
      Advance;
      while CharInSet(CurChar, ['0'..'9']) do Advance;
    end;
    if CharInSet(CurChar, ['e', 'E']) then
    begin
      Kind := tkFloatLit;
      Advance;
      if CharInSet(CurChar, ['+', '-']) then Advance;
      while CharInSet(CurChar, ['0'..'9']) do Advance;
    end;
  end;
  Result := MakeTok(Kind, Copy(FSource, Start, FPos - Start), L, C);
end;

function TLexer.ReadIdent: TToken;
var
  L, C  : Integer;
  Start : Integer;
  Lower : string;
  Kind  : TTokenKind;
begin
  L     := FLine;
  C     := FCol;
  Start := FPos;
  while (FPos <= FLen) and CharInSet(CurChar, ['A'..'Z','a'..'z','0'..'9','_']) do
    Advance;
  var Raw := Copy(FSource, Start, FPos - Start);
  Lower := Raw.ToLower;
  if not FKeywords.TryGetValue(Lower, Kind) then
    Kind := tkIdent;
  Result := MakeTok(Kind, Raw, L, C);
end;

function TLexer.ScanNext: TToken;
var
  L, C: Integer;
begin
  while True do
  begin
    SkipWhitespace;
    if FPos > FLen then
      Exit(MakeTok(tkEof, '', FLine, FCol));

    L := FLine;
    C := FCol;

    case CurChar of
      // Kommentare
      '/': if PeekChar = '/' then
           begin
             ReadLineComment;
             Continue;
           end
           else
           begin
             Advance;
             Exit(MakeTok(tkSlash, '/', L, C));
           end;
      '{': begin ReadBraceComment; Continue; end;
      '(': if PeekChar = '*' then
           begin
             ReadParenStarComment;
             Continue;
           end
           else
           begin
             Advance;
             Exit(MakeTok(tkLParen, '(', L, C));
           end;

      // Zeichenketten
      '''': Exit(ReadString);
      '#':  Exit(ReadString);

      // Zahlen
      '0'..'9': Exit(ReadNumber);
      '$':      Exit(ReadNumber);

      // Bezeichner und Schlüsselwörter
      'A'..'Z', 'a'..'z', '_': Exit(ReadIdent);

      // Escaped Identifier: '&end', '&Message', '&type' - das '&' hebt die
      // Keyword-Bedeutung auf, der Rest IST ein normaler Bezeichner
      // (Delphi-Sprachfeature fuer Namen aus fremden APIs).
      // Parser-Inkrement 2026-07-31: ohne diesen Zweig fiel '&' in den
      // tkUnknown-else, und das folgende 'end' kam als tkKwEnd zurueck -
      // in DW.iOSapi.UIKit.pas schloss 'function &end: UITextPosition'
      // damit den Interface-Rumpf mitten in der Deklaration; danach
      // beendete ParseTypeSection die ganze Typsektion und der Rest der
      // Unit war fuer JEDEN AST-Detektor unsichtbar. Das '&' wird
      // verworfen, weil der Bezeichner ohne es referenziert wird
      // ('x.&end' adressiert das Member 'end').
      // KORPUS-MESSUNG (Review 2026-07-31): 1.371 Keyword-Escapes in 172
      // Dateien, haeufigste Muster &type (543), &string (150), &label
      // (104), &end (86), &object (85). Der Fix behebt NICHT nur
      // Truncation, er korrigiert auch AST-Knoten: '&Unit: TSkSVGLengthUnit'
      // erzeugte bisher ein Phantom-Feld mit dem TYPNAMEN als Feldnamen,
      // 'procedure P(start, &end: int32_t)' verlor den zweiten Parameter.
      // FPC-Oktal ('&777') bleibt unberuehrt - PeekChar ist dort eine
      // Ziffer, der else-Zweig verhaelt sich byte-gleich zu vorher.
      '&': if CharInSet(PeekChar, ['A'..'Z', 'a'..'z', '_']) then
           begin
             Advance;                        // '&' selbst verwerfen
             var EscTok := ReadIdent;        // liest den Bezeichnertext
             Exit(MakeTok(tkIdent, EscTok.Value, L, C));  // NIE Keyword
           end
           else
           begin
             Advance;
             Exit(MakeTok(tkUnknown, '&', L, C));
           end;

      // Operatoren
      ':': if PeekChar = '=' then
           begin
             Advance(2);
             Exit(MakeTok(tkAssign, ':=', L, C));
           end
           else
           begin
             Advance;
             Exit(MakeTok(tkColon, ':', L, C));
           end;
      ';': begin Advance; Exit(MakeTok(tkSemicolon, ';', L, C)); end;
      ',': begin Advance; Exit(MakeTok(tkComma,     ',', L, C)); end;
      '.': if PeekChar = '.' then
           begin
             Advance(2);
             Exit(MakeTok(tkDotDot, '..', L, C));
           end
           else
           begin
             Advance;
             Exit(MakeTok(tkDot, '.', L, C));
           end;
      ')': begin Advance; Exit(MakeTok(tkRParen,   ')', L, C)); end;
      '[': begin Advance; Exit(MakeTok(tkLBracket, '[', L, C)); end;
      ']': begin Advance; Exit(MakeTok(tkRBracket, ']', L, C)); end;
      '@': begin Advance; Exit(MakeTok(tkAt,        '@', L, C)); end;
      '^': begin Advance; Exit(MakeTok(tkCaret,     '^', L, C)); end;
      '+': begin Advance; Exit(MakeTok(tkPlus,      '+', L, C)); end;
      '-': begin Advance; Exit(MakeTok(tkMinus,     '-', L, C)); end;
      '*': begin Advance; Exit(MakeTok(tkStar,      '*', L, C)); end;
      '=': begin Advance; Exit(MakeTok(tkEq,        '=', L, C)); end;
      '<': if PeekChar = '>' then
           begin
             Advance(2);
             Exit(MakeTok(tkNeq, '<>', L, C));
           end
           else if PeekChar = '=' then
           begin
             Advance(2);
             Exit(MakeTok(tkLtEq, '<=', L, C));
           end
           else
           begin
             Advance;
             Exit(MakeTok(tkLt, '<', L, C));
           end;
      '>': if PeekChar = '=' then
           begin
             Advance(2);
             Exit(MakeTok(tkGtEq, '>=', L, C));
           end
           else
           begin
             Advance;
             Exit(MakeTok(tkGt, '>', L, C));
           end;
    else
      // Token-Wert MUSS vor Advance gelesen werden - sonst zeigt CurChar
      // schon auf das NAECHSTE Zeichen und wir taggen das falsche Zeichen
      // als Unknown. Lokale Variable als Snapshot.
      var UnknownCh := CurChar;
      Advance;
      Result := MakeTok(tkUnknown, UnknownCh, L, C);
      Exit;
    end;
  end;
end;

function TLexer.Next: TToken;
// A.5 Phase 1b: wenn Conditional-Skipping aktiv UND aktuell in inaktivem
// Branch -> Token verwerfen + naechsten lesen. Direktiven (ReadBrace-
// Comment) werden trotzdem korrekt verarbeitet (Stack-Pflege), nur
// die zurueckgegebenen Tokens werden gefiltert. tkEof darf NIE
// gefiltert werden sonst Endlos-Loop.
begin
  if FPeeked then
  begin
    Result  := FPeekTok;
    FPeeked := False;
  end
  else
    Result := ScanNext;

  if not FConditionalSkipEnabled then Exit;

  while (Result.Kind <> tkEof) and (not CurrentlyActive) do
  begin
    Inc(FConditionalSkippedTokens);
    Result := ScanNext;
  end;
end;

function TLexer.Peek: TToken;
// A.5 Phase 1b: Peek nutzt selbe Skip-Logik wie Next.
begin
  if not FPeeked then
  begin
    FPeekTok := ScanNext;
    if FConditionalSkipEnabled then
      while (FPeekTok.Kind <> tkEof) and (not CurrentlyActive) do
      begin
        Inc(FConditionalSkippedTokens);
        FPeekTok := ScanNext;
      end;
    FPeeked  := True;
  end;
  Result := FPeekTok;
end;

function TLexer.Consume(AKind: TTokenKind): TToken;
begin
  Result := Next;
  if Result.Kind <> AKind then
    raise Exception.CreateFmt(
      'Zeile %d: Token "%s" erwartet, aber "%s" gefunden.',
      [Result.Line, GetEnumName(TypeInfo(TTokenKind), Ord(AKind)), Result.Value]);
end;

function TLexer.TryConsume(AKind: TTokenKind; out Tok: TToken): Boolean;
begin
  Result := Peek.Kind = AKind;
  if Result then
    Tok := Next;
end;

function TLexer.ParseDirectiveIdent(const ABody: string;
  var Pos: Integer): string;
// Liest den Identifier nach dem Verb (z.B. nach IFDEF). Skippt
// Leading-Whitespace, liest A..Z, a..z, 0..9, _. Returnt
// uppercase-trimmed.
var
  L, Start : Integer;
begin
  L := Length(ABody);
  while (Pos <= L) and CharInSet(ABody[Pos], [#9, ' ']) do Inc(Pos);
  Start := Pos;
  while (Pos <= L) and CharInSet(ABody[Pos], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Inc(Pos);
  Result := UpperCase(Copy(ABody, Start, Pos - Start));
end;

function TLexer.IsDefined(const AName: string): Boolean;
begin
  Result := FDefines.IndexOf(AName) >= 0;
end;

function TLexer.ParentActiveExclTop: Boolean;
var
  i : Integer;
begin
  for i := 0 to Length(FConditionalStack) - 2 do
    if not FConditionalStack[i].Active then Exit(False);
  Result := True;
end;

function TLexer.CurrentlyActive: Boolean;
// True wenn ALLE Stack-Frames Active sind. Sobald irgendwo im Stack
// ein inaktives Frame ist (= wir sind in einem geskippten Branch),
// wird der gesamte Code geskippt - auch bei aktivem Top-Frame.
var
  i : Integer;
begin
  for i := 0 to Length(FConditionalStack) - 1 do
    if not FConditionalStack[i].Active then Exit(False);
  Result := True;
end;

procedure TLexer.HandleConditionalDirective(const ABody: string;
  ALine: Integer);
// Erwartet Body OHNE umschliessende '{' '}'. Body[1] ist '$'.
// Erkennt: $IFDEF X, $IFNDEF X, $IF expr, $ELSEIF expr, $ELSE,
//          $ENDIF, $IFEND. Case-insensitive.
// A.5 Phase 1b: IFDEF/IFNDEF werten gegen FDefines aus. Die
// Active-Flag des gepushten Frames spiegelt das Ergebnis - aber:
// wenn der PARENT bereits inaktiv ist, wird der Frame als Active=False
// gepushed (egal was Defines sagen) damit nested ELSE nicht aktivieren.
// Phase-1b-Limitierung: $IF wird konservativ als Active=True behandelt
// (Expression-Mini-Parser kommt in Phase 2).
var
  i            : Integer;
  Verb, Ident  : string;
  ParentActive : Boolean;
  NewActive    : Boolean;
begin
  TrackDbgRange(ABody, ALine);  // Welle 2: read-only DEBUG-Range-Tracking (unabh.)
  i := 2;  // skip '$'
  Verb := ParseDirectiveIdent(ABody, i);
  ParentActive := CurrentlyActive;

  if Verb = 'IFDEF' then
  begin
    Ident := ParseDirectiveIdent(ABody, i);
    NewActive := ParentActive and IsDefined(Ident);
    PushConditional(NewActive, ALine);
  end
  else if Verb = 'IFNDEF' then
  begin
    Ident := ParseDirectiveIdent(ABody, i);
    NewActive := ParentActive and (not IsDefined(Ident));
    PushConditional(NewActive, ALine);
  end
  else if Verb = 'IFOPT' then
  begin
    // UPSTREAM-BEFUND 9a (GITLAK, 28.08.): {$IFOPT R+} wurde nicht
    // gepusht - es fiel in den Zweig fuer unbekannte Direktiven - aber
    // sein {$ENDIF} rief trotzdem PopConditional. Das innere ENDIF popte
    // damit den AEUSSEREN Frame, und alles danach lief unter dem
    // falschen Zweig:
    //   {$IFDEF DEBUG} {$IFOPT R+} ... {$ENDIF} MoreCode; {$ENDIF}
    // Der Zustand der Compilerschalter ist von hier aus nicht
    // auswertbar. Ein Frame mit dem Zustand des Elternframes ist die
    // konservative Wahl - und haelt vor allem den Stapel im Lot.
    PushConditional(ParentActive, ALine);
  end
  else if Verb = 'IF' then
  begin
    // A.5 Phase 2.1: Expression-Auswertung.
    NewActive := ParentActive and EvalIfExpression(ABody, i);
    PushConditional(NewActive, ALine);
  end
  else if Verb = 'ELSEIF' then
  begin
    // ELSEIF aktiviert genau dann, wenn in dieser Kette noch KEIN
    // Branch genommen wurde, der Parent (OHNE den Top-Frame!) aktiv ist
    // und die Expression zutrifft. Die Vorfassung prueften den Parent
    // INKLUSIVE Top - im inaktiven IF-Zweig ist Top.Active aber False,
    // also konnte "ParentActive and Eval" nie True werden: der
    // ELSEIF-Branch war fuer alle 198 Regeln unsichtbar (G1-1).
    if Length(FConditionalStack) > 0 then
    begin
      if FConditionalStack[High(FConditionalStack)].AnyBranchTaken then
        FConditionalStack[High(FConditionalStack)].Active := False
      else
      begin
        FConditionalStack[High(FConditionalStack)].Active :=
          ParentActiveExclTop and EvalIfExpression(ABody, i);
        FConditionalStack[High(FConditionalStack)].AnyBranchTaken :=
          FConditionalStack[High(FConditionalStack)].Active;
      end;
      FConditionalStack[High(FConditionalStack)].InElse := True;
    end;
  end
  else if Verb = 'ELSE' then
    ToggleConditionalToElse
  else if (Verb = 'ENDIF') or (Verb = 'IFEND') then
    PopConditional
  else if Verb = 'DEFINE' then
  begin
    // A.5 Phase 2.3: mid-source {$DEFINE X}. Wirkt nur wenn aktuell
    // im aktiven Branch (sonst waere {$IFDEF UNDEFINED} {$DEFINE X}
    // {$ENDIF} faelschlich aktivierend).
    if ParentActive then
    begin
      Ident := ParseDirectiveIdent(ABody, i);
      if Ident <> '' then FDefines.Add(Ident);
    end;
  end
  else if Verb = 'UNDEF' then
  begin
    // A.5 Phase 2.3: mid-source {$UNDEF X}. Wirkt nur wenn aktuell
    // im aktiven Branch.
    if ParentActive then
    begin
      Ident := ParseDirectiveIdent(ABody, i);
      if Ident <> '' then
      begin
        var Idx := FDefines.IndexOf(Ident);
        if Idx >= 0 then FDefines.Delete(Idx);
      end;
    end;
  end
  else if (Verb = 'I') or (Verb = 'INCLUDE') then
  begin
    // Include-Define-Tracking (Charge 14, Opt-in): {$I file.inc}.
    // NICHT gemeint sind die IO-Check-Schalter {$I+}/{$I-} (Rest
    // beginnt mit +/-) und FPC-Info-Includes {$I %DATE%} (scheitern
    // unten still an TFile.Exists). Wirkt wie DEFINE nur im aktiven
    // Branch - ein Include im toten Zweig definiert nichts.
    if gLexerIncludeDefinesEnabled and ParentActive then
    begin
      Ident := Trim(Copy(ABody, i, MaxInt));
      if (Ident <> '') and not CharInSet(Ident[1], ['+', '-']) then
      begin
        if (Length(Ident) >= 2) and (Ident[1] = '''')
           and (Ident[Length(Ident)] = '''') then
          Ident := Copy(Ident, 2, Length(Ident) - 2);
        ProcessIncludeDefines(Ident);
      end;
    end;
  end;
  // Andere Direktiven ($R, $WARN, etc.) ignorieren.
end;

procedure TLexer.SetSourceDir(const ADir: string);
begin
  FSourceDir := ADir;
end;

procedure TLexer.ProcessIncludeDefines(const AFileName: string);
// Vertrag im interface-Kommentar. Groessenlimit 1 MB: Include-
// Dateien sind Define-/Deklarations-Traeger, kein Massencode - ein
// Ausreisser soll den Scan nicht ausbremsen.
var
  Pfad    : string;
  IncText : string;
  Sub     : TLexer;
begin
  if (FSourceDir = '') or (FIncludeDepth >= 3) then Exit;
  if (AFileName = '') or (AFileName[1] = '*') then Exit;
  try
    // TPath.Combine WIRFT bei ungueltigen Pfadzeichen (ein kaputter
    // {$I}-Body im gescannten Fremdcode ist Nutzdaten, kein Grund zum
    // Scan-Abbruch) - deshalb liegt die GANZE Aufloesung im try.
    // Unlesbar/ungueltig = wie nicht gefunden: das Feature ist
    // best-effort, der Scan selbst darf an einem Include nie scheitern.
    // Linux-Paritaet (2026-12-17): OnDisk findet '{$I HTMLHLP.INC}' auch
    // als HtmlHlp.inc (jvcl ErrLook, SCA013 HtmlHlp.pas:704) und liest
    // BOM-lose Nicht-UTF-8-Includes wie Windows. Windows: unveraendert.
    Pfad := TPathCase.OnDisk(TPath.Combine(FSourceDir, AFileName));
    if not TFile.Exists(Pfad) then Exit;
    IncText := ReadSourceTextDefault(Pfad);
  except
    // Ausnahme von 'best-effort': erschoepfter Stapel/Speicher bricht den
    // Scan ab (E3), statt das Include still zu uebergehen.
    if IsFatalScanException(ExceptObject) then raise;
    Exit;
  end;
  if Length(IncText) > 1024 * 1024 then Exit;
  Sub := TLexer.Create(IncText);
  try
    Sub.FSourceDir    := ExtractFilePath(Pfad);
    Sub.FIncludeDepth := FIncludeDepth + 1;
    Sub.FDefines.Assign(FDefines);
    // Kompletter Scan NUR fuer die Direktiven-Wirkung; die Tokens der
    // Include-Datei werden verworfen (kein Token-Splice - W2-light).
    while Sub.Next.Kind <> tkEof do
      ;
    FDefines.Assign(Sub.FDefines);
  finally
    Sub.Free;
  end;
end;

procedure TLexer.RecordDbgRange(S, E: Integer; ADebug: Boolean);
var L: Integer;
begin
  if E < S then E := S;
  L := Length(FConditionalRanges);
  SetLength(FConditionalRanges, L + 1);
  FConditionalRanges[L].S := S;
  FConditionalRanges[L].E := E;
  FConditionalRanges[L].Debug := ADebug;
end;

procedure TLexer.TrackDbgRange(const ABody: string; ALine: Integer);
// Welle 2: rein READ-ONLY Tracking DEBUG-guarded {$IFDEF}-Ranges, voellig
// getrennt von FConditionalStack. Re-parst Verb/Ident lokal (kein Seiteneffekt).
// Nur {$IFDEF DEBUG}/{$IF ...DEBUG...} (und Nested darin) gelten als DEBUG-guarded;
// der else-Zweig eines IFDEF DEBUG ist NICHT debug (nur wenn Parent debug).
// Konservativ: IFNDEF/andere -> nur debug wenn Parent debug. TP-sicher fuer SCA017.
var
  i          : Integer;
  Verb       : string;
  ParentDbg  : Boolean;
  ThisDbg    : Boolean;
  L          : Integer;
begin
  i := 2;  // '$' ueberspringen
  Verb := UpperCase(ParseDirectiveIdent(ABody, i));
  ParentDbg := (Length(FDbgStack) > 0) and FDbgStack[High(FDbgStack)].Debug;

  // IFOPT gehoert hier ebenso dazu wie im Conditional-Stack darueber:
  // der ENDIF-Zweig unten popt FDbgStack bedingungslos, ein fehlender
  // Push bringt also auch DIESEN Stapel aus dem Lot. Ein IFOPT kann kein
  // DEBUG-Symbol tragen, deshalb bleibt es beim geerbten ThisDbg.
  if (Verb = 'IFDEF') or (Verb = 'IFNDEF') or (Verb = 'IF')
     or (Verb = 'IFOPT') then
  begin
    ThisDbg := ParentDbg;
    if Verb = 'IFDEF' then
      ThisDbg := ThisDbg or SameText(ParseDirectiveIdent(ABody, i), 'DEBUG')
    else if Verb = 'IF' then
      ThisDbg := ThisDbg or (Pos('DEBUG', UpperCase(ABody)) > 0);
    L := Length(FDbgStack);
    SetLength(FDbgStack, L + 1);
    FDbgStack[L].Start := ALine;
    FDbgStack[L].Debug := ThisDbg;
  end
  else if (Verb = 'ELSE') or (Verb = 'ELSEIF') then
  begin
    if Length(FDbgStack) > 0 then
    begin
      L := High(FDbgStack);
      RecordDbgRange(FDbgStack[L].Start, ALine, FDbgStack[L].Debug);
      // Zweig-Wechsel: debug nur noch, wenn ein Parent debug ist.
      FDbgStack[L].Debug := (L > 0) and FDbgStack[L - 1].Debug;
      FDbgStack[L].Start := ALine;
    end;
  end
  else if (Verb = 'ENDIF') or (Verb = 'IFEND') then
  begin
    if Length(FDbgStack) > 0 then
    begin
      L := High(FDbgStack);
      RecordDbgRange(FDbgStack[L].Start, ALine, FDbgStack[L].Debug);
      SetLength(FDbgStack, L);
    end;
  end;
end;

function TLexer.ConditionalDebugRanges: TArray<TSrcRange>;
begin
  Result := FConditionalRanges;
end;

procedure TLexer.PushConditional(AActive: Boolean; ALine: Integer);
var
  Frame : TConditionalState;
  L     : Integer;
begin
  Frame.Active        := AActive;
  Frame.InElse        := False;
  // AActive ist bereits parent-gegated: nur ein Branch, der wirklich
  // emittiert, zaehlt als "genommen". Im inaktiven Parent bleibt alles
  // False - dort kann und darf nie ein Branch aktivieren.
  Frame.AnyBranchTaken := AActive;
  Frame.DirectiveLine := ALine;
  L := Length(FConditionalStack);
  SetLength(FConditionalStack, L + 1);
  FConditionalStack[L] := Frame;
  if L + 1 > FConditionalMaxDepth then
    FConditionalMaxDepth := L + 1;
end;

procedure TLexer.PopConditional;
var
  L : Integer;
begin
  L := Length(FConditionalStack);
  if L > 0 then
    SetLength(FConditionalStack, L - 1);
  // Pop ohne Push (z.B. orphan $ENDIF) wird silent ignoriert. Real-
  // world: Defekter Source oder Pre-Compiled-Section - kein
  // Lexer-Crash-Grund.
end;

procedure TLexer.ToggleConditionalToElse;
// ELSE aktiviert genau dann, wenn in dieser Kette noch kein Branch
// genommen wurde und der Parent (ohne Top) aktiv ist.
//
// Der fruehere naive Toggle ("Active := not Active") war fuer reines
// IF/ELSE korrekt, kannte aber die Kette nicht: nach {$IF True} a
// {$ELSEIF X} setzte ELSEIF Active auf False, und ELSE toggelte es
// wieder auf True - a UND c wurden emittiert (G1-1, Fall B). Mit
// AnyBranchTaken bleibt ELSE aus, sobald irgendein Branch dran war.
var
  L : Integer;
begin
  L := Length(FConditionalStack);
  if L > 0 then
  begin
    FConditionalStack[L - 1].InElse := True;
    if FConditionalStack[L - 1].AnyBranchTaken then
      FConditionalStack[L - 1].Active := False
    else
    begin
      FConditionalStack[L - 1].Active := ParentActiveExclTop;
      FConditionalStack[L - 1].AnyBranchTaken :=
        FConditionalStack[L - 1].Active;
    end;
  end;
end;

(* === A.5 Phase 2.1: Expression-Mini-Parser fuer $IF expr ===
   Grammar (recursive descent):
     expr     -> or_expr
     or_expr  -> and_expr ('or' and_expr)*
     and_expr -> not_expr ('and' not_expr)*
     not_expr -> 'not' not_expr | primary
     primary  -> 'true' | 'false'
               | 'Defined' '(' Ident ')'
               | 'Declared' '(' Ident ')'    -> default False (konservativ)
               | '(' expr ')'
               | bezeichner mit optionalem Vergleich -> default True
               | bare bezeichner               -> default True

   Default-True bei unbekannten Konstrukten (CompilerVersion, SizeOf,
   etc.) ist konservativ: zu viele aktive Branches > zu wenige (= keine
   Detector-False-Negatives). Phase 2.2 koennte CompilerVersion-Eval
   hinzufuegen. *)

procedure TLexer.SkipExprWhitespace(const A: string; var P: Integer);
var
  L : Integer;
begin
  L := Length(A);
  while (P <= L) and CharInSet(A[P], [#9, #10, #13, ' ']) do Inc(P);
end;

function TLexer.MatchExprKeyword(const A: string; var P: Integer;
  const KW: string): Boolean;
// Case-insensitive match. KW muss als Wort enden (nicht Mitte eines
// Identifiers). Bei Match: P wird hinter KW verschoben.
var
  L, KWL, i : Integer;
  After     : Char;
begin
  Result := False;
  L := Length(A);
  KWL := Length(KW);
  if P + KWL - 1 > L then Exit;
  for i := 1 to KWL do
    if UpCase(A[P + i - 1]) <> UpCase(KW[i]) then Exit;
  // Wort-Grenze pruefen: naechster Char darf kein Ident-Char sein
  if P + KWL <= L then
  begin
    After := A[P + KWL];
    if CharInSet(After, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then Exit;
  end;
  Inc(P, KWL);
  Result := True;
end;

function TLexer.EvalPrimary(const A: string; var P: Integer): Boolean;
var
  L, Start : Integer;
  Ident    : string;
begin
  SkipExprWhitespace(A, P);
  L := Length(A);
  if P > L then Exit(True);  // leere Expression -> True (konservativ)

  // Klammer-Ausdruck
  if A[P] = '(' then
  begin
    Inc(P);
    Result := EvalOrExpr(A, P);
    SkipExprWhitespace(A, P);
    if (P <= L) and (A[P] = ')') then Inc(P);
    Exit;
  end;

  // 'true' / 'false'
  if MatchExprKeyword(A, P, 'TRUE') then Exit(True);
  if MatchExprKeyword(A, P, 'FALSE') then Exit(False);

  // 'Defined' / 'Declared' / Identifier
  Start := P;
  while (P <= L) and CharInSet(A[P], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Inc(P);
  Ident := UpperCase(Copy(A, Start, P - Start));

  SkipExprWhitespace(A, P);
  // Funktions-Call mit Klammer-Argument?
  if (P <= L) and (A[P] = '(') then
  begin
    Inc(P);
    SkipExprWhitespace(A, P);
    var ArgStart := P;
    while (P <= L) and CharInSet(A[P], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
      Inc(P);
    var Arg := UpperCase(Copy(A, ArgStart, P - ArgStart));
    SkipExprWhitespace(A, P);
    if (P <= L) and (A[P] = ')') then Inc(P);

    if Ident = 'DEFINED' then
      Result := IsDefined(Arg)
    else if Ident = 'DECLARED' then
      Result := False     // konservativ - wir kennen Typen nicht
    else
      Result := True;     // unbekannter Function-Call (z.B. SizeOf)
    Exit;
  end;

  // Bare Identifier oder Vergleichsausdruck. Beide Default-True
  // (konservativ): kann CompilerVersion >= 36 sein - wenn wir das nicht
  // koennen, behalten wir den Branch.
  // Konsumiere einen optionalen Vergleichs-Operator + Operand-Token.
  if (P <= L) and CharInSet(A[P], ['<', '>', '=']) then
  begin
    Inc(P);
    if (P <= L) and CharInSet(A[P], ['<', '>', '=']) then Inc(P);
    SkipExprWhitespace(A, P);
    while (P <= L) and CharInSet(A[P], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
      Inc(P);
  end;
  Result := True;
end;

function TLexer.EvalNotExpr(const A: string; var P: Integer): Boolean;
begin
  SkipExprWhitespace(A, P);
  if MatchExprKeyword(A, P, 'NOT') then
    Result := not EvalNotExpr(A, P)
  else
    Result := EvalPrimary(A, P);
end;

function TLexer.EvalAndExpr(const A: string; var P: Integer): Boolean;
var
  RHS : Boolean;
begin
  Result := EvalNotExpr(A, P);
  SkipExprWhitespace(A, P);
  while MatchExprKeyword(A, P, 'AND') do
  begin
    RHS := EvalNotExpr(A, P);
    Result := Result and RHS;
    SkipExprWhitespace(A, P);
  end;
end;

function TLexer.EvalOrExpr(const A: string; var P: Integer): Boolean;
var
  RHS : Boolean;
begin
  Result := EvalAndExpr(A, P);
  SkipExprWhitespace(A, P);
  while MatchExprKeyword(A, P, 'OR') do
  begin
    RHS := EvalAndExpr(A, P);
    Result := Result or RHS;
    SkipExprWhitespace(A, P);
  end;
end;

function TLexer.EvalIfExpression(const ABody: string;
  APos: Integer): Boolean;
var
  P : Integer;
begin
  P := APos;
  try
    Result := EvalOrExpr(ABody, P);
  except
    // Parser-Crash bei pathologischem Body -> konservativ Active; erschoepfter
    // Stapel/Speicher ist kein Body-Problem und bricht ab (E3).
    if IsFatalScanException(ExceptObject) then raise;
    Result := True;
  end;
end;

function TLexer.ConditionalDepth: Integer;
begin
  Result := Length(FConditionalStack);
end;

function TLexer.ConditionalMaxDepth: Integer;
begin
  Result := FConditionalMaxDepth;
end;

procedure TLexer.AddDefine(const AName: string);
begin
  if Trim(AName) <> '' then
    FDefines.Add(Trim(AName));
end;

procedure TLexer.RemoveDefine(const AName: string);
var
  Idx : Integer;
begin
  Idx := FDefines.IndexOf(Trim(AName));
  if Idx >= 0 then FDefines.Delete(Idx);
end;

procedure TLexer.EnableConditionalSkipping;
begin
  FConditionalSkipEnabled := True;
end;

procedure TLexer.DisableConditionalSkipping;
begin
  FConditionalSkipEnabled := False;
end;

function TLexer.IsConditionalSkippingEnabled: Boolean;
begin
  Result := FConditionalSkipEnabled;
end;

function TLexer.ConditionalSkippedTokens: Integer;
begin
  Result := FConditionalSkippedTokens;
end;

function TLexer.AtEnd: Boolean;
begin
  Result := Peek.Kind = tkEof;
end;

{ === A.5 Phase 1b Wiring: globale Defines-Liste === }

procedure EnsureLexerIfdefDefines;
begin
  if gLexerIfdefDefines = nil then
  begin
    gLexerIfdefDefines := TStringList.Create;
    gLexerIfdefDefines.CaseSensitive := False;
    gLexerIfdefDefines.Sorted        := True;
    gLexerIfdefDefines.Duplicates    := dupIgnore;
  end;
end;

procedure LexerIfdefAddDefine(const AName: string);
var
  Trimmed : string;
begin
  Trimmed := Trim(AName);
  if Trimmed = '' then Exit;
  EnsureLexerIfdefDefines;
  gLexerIfdefDefines.Add(Trimmed);
end;

procedure LexerIfdefRemoveDefine(const AName: string);
var
  Idx : Integer;
begin
  if gLexerIfdefDefines = nil then Exit;
  Idx := gLexerIfdefDefines.IndexOf(Trim(AName));
  if Idx >= 0 then gLexerIfdefDefines.Delete(Idx);
end;

procedure LexerIfdefClear;
begin
  if gLexerIfdefDefines <> nil then gLexerIfdefDefines.Clear;
end;

initialization

finalization
  gLexerIfdefDefines.Free;
  gLexerIfdefDefines := nil;

end.
