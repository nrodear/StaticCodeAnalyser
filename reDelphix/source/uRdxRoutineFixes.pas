unit uRdxRoutineFixes;

// reDelphix - Quick-Fixes an ungenutzten Routinen, OHNE ToolsAPI und ohne
// Parser (Konzept_Editorhilfen_Recherche_2026-10-11, Charge H3
// "Aufraeumen", Teil b):
//   SCA164 UnusedRoutine: die freie Routine des implementation-Teils
//          loeschen - vom Kopf bis zum schliessenden 'end;' samt lokaler
//          Routinen, den direkt darueber stehenden Kommentar-, Doku- und
//          Attributzeilen, EINER Leerzeile und einer forward-Deklaration.
//   SCA147 UnusedPrivateMethod: die Deklaration im Klassenrumpf (samt
//          '///'-Doku) und die Implementierung (wie bei SCA164) loeschen.
// Beide bedeutungsgleich: was niemand ruft, fehlt danach niemandem. Den
// Beweis fuehrt der Planer NEU am Puffer, nicht der Detektor: der Name
// steht ausserhalb des geloeschten Bereichs nirgends als Code - Textsuche
// ueber die ganze Datei, also auch in inaktiven $IFDEF-Zweigen, die der
// Parser des Scans nicht sieht -, in keinem String-Literal (GetProcAddress,
// MethodAddress, RTTI, Skript-Registrierung per Name) und in keiner
// Direktive ($EXTERNALSYM). Kommentare zaehlen nicht als Verwendung - im
// Puffer; in einem Include vor implementation sperrt jede Nennung, auch im
// Kommentar (NameInInclude liest den Rohtext).
//
// BAUSTEINE: die Routinengrenzen (ReadRoutine), der Decl/Impl-Finder
// (FindMethodDecls/FindMethodImpls), der Klassenkopf (FindClassHeads,
// HeritageOf, MethodDecl, EnclosingClass), die Include-Kette
// (IncludeChainReason) und MarkerAboveReason stehen seit Charge B2S-b in
// uRdxBlocks (Review R6-12) - bis dahin hier, und fuenf andere Planer-
// Units banden diese Unit nur fuer sie ein. Hier bleiben die Planer
// SCA164/SCA147 mit dem, was nur sie brauchen (Loeschbereiche, Namen in
// der Datei, Interfaces der Klasse).
//
// WAS MITGEHT: ueber einer Implementierung '///'-Doku, Attribute und die
// direkt anhaengenden Zeilen nur aus Kommentar, wenn sie die Routine beim
// Namen nennen ('// Name: Foo()', '{ TFoo.Bar }') und keinen Marker tragen
// (noinspection, Absichtsmarker wie SCA019). Bis Charge H3c ging JEDER
// Kommentar darueber mit; das Gegen-Review H3 (Minor 3) fand darunter
// Abschnittsueberschriften ('(* === run-time registration functions ===
// *)', '{ layout vars }') und einen Absichtsmarker - eine Ueberschrift ist
// von einer Beschreibung am Text nicht sicher zu unterscheiden, deshalb
// bleibt jetzt jeder Kommentar, der die Routine nicht nennt
// (Korpus-Harness: bei 101 der 897 SCA164-Angebote bleibt er jetzt stehen -
// 53 Trenner, 43 Texte, 4 Ueberschriften mit Trenner, 1 Absichtsmarker;
// kein Angebot faellt weg). Preis: eine Beschreibung ohne den Namen ('//
// default is case-sensitive') bleibt stehen und liegt danach ueber dem,
// was folgt - sichtbar und von Hand zu loeschen; eine geloeschte
// Ueberschrift waere still verloren. Ein Abschnittsmarker '{ TFoo }' bleibt
// ohnehin (er gehoert zur Gruppe). Ueber einer Deklaration im Klassenrumpf
// nur '///' - dort steht oft ein Gruppenkommentar ('{ Private
// declarations }').
//
// GRENZEN: Programme und Bibliotheken (.dpr) meldet SCA164 nicht - der
// Detektor sieht nur Kinder des implementation-Knotens; der Planer verlangt
// deshalb ein 'implementation' vor dem Kopf. Eine leere private-Sektion,
// die nach SCA147 uebrig bleibt, meldet danach SCA087 (eigene Hilfe).
//
// PLATTE: die Planer sind Textlogik. Include-Dateien vor
// 'implementation' (ohne die im Kopf der Unit, IncludesUpTo) liest fuer
// SCA164 und (seit Charge B1-FD) SCA147 der Check der Tabelle ueber
// IncludeReason - die Kette dahinter (IncludeChainReason, nie auf einem
// Netzpfad) steht seit Charge B2S-b in uRdxBlocks.
//
// GRUNDSATZ wie in uRdxSimpleFixes: lieber keine Hilfe als eine falsche.

interface

uses
  uRdxBufferMath, uRdxCodeMap,
  uRdxBlocks;        // TRdxRoutine (DeleteMethodEdits; bis Charge A4 nur
                     // im implementation-Teil)

type
  // Ergebnis der Planer: alle Ersetzungen (EIN Undo-Schritt) und der Name
  // fuer den Menuetext - schon aus der Meldung, auch wenn abgelehnt wird.
  // Includes: die Dateien der {$I}-Direktiven vor 'implementation' (SCA164;
  // seit Charge B1-FD auch SCA147 - ein Include im interface-Teil kann eine
  // Nachfahrenklasse mit 'property P read X' tragen, Gegen-Review R4-05)
  // - der Puffer zeigt ihren Inhalt nicht; der Aufrufer liest sie neben der
  // Unit und prueft sie (IncludeReason), bevor er die Hilfe anbietet. Das
  // Geruest der Tabelle nimmt die Planer als TRdxPlannerOf<TRdxRoutinePlan>
  // (uRdxFixTable; der eigene Typ TRdxRoutinePlanner hier war seit Charge
  // H5c unbenutzt und ist mit B1-FD gestrichen, Gegen-Review R4-07).
  TRdxRoutinePlan = record
    Edits    : TArray<TRdxEdit>;
    Name     : string;
    Includes : TArray<string>;
  end;

  // Die Planer der Charge H3b (s. Kopf; ihre Bausteine stehen seit Charge
  // B2S-b in uRdxBlocks): je Fund alle Ersetzungen in EINEM Plan oder der
  // Grund, warum keine - auf dem Puffertext ueber die Code-Sicht, ohne
  // ToolsAPI und Parser (laeuft auch im FPC-Pruefstand). Was nur die Platte
  // weiss (Formdatei, Include-Dateien), liest der Aufrufer uRdxFixTable bzw.
  // IncludeReason.
  TRdxRoutineFixes = class
  public
    // SCA164: die Routine der Meldung 'Top-level routine X appears unused
    // ...' mit Kopf auf ALine loeschen (s. Kopf der Unit). Keine Hilfe fuer
    // Methoden, globale FPC-Operatoren, Koepfe vor 'implementation',
    // export/public/alias/external/forward/interrupt-Direktiven (auch FPC
    // in Klammern: '[public, alias: ''X'']'), Overloads, jede Verwendung
    // ausserhalb der Routine (Umlaute ohne Gross/klein), den Namen in einem
    // String-Literal oder einer Direktive, {$L}/{$LINK} in der Datei, {$I}
    // im implementation-Teil, eine Direktive im Bereich ausser
    // ausgeglichenem $IF../$ENDIF bzw. $REGION, zwei Routinen auf einer
    // Zeile, einen Marker-Kommentar, der ausserhalb wirkt (auf der letzten
    // Zeile 'end; // noinspection X', '// noinspection-file' im Bereich -
    // MarkerLinesReason) oder von aussen in den Bereich zielt (ueber dem
    // Kopf '// noinspection X' - MarkerAboveReason). Die {$I}-Dateien davor
    // nennt APlan.Includes - der Aufrufer prueft sie mit IncludeReason.
    class function UnusedRoutine(AMap: TRdxCodeMap; ALine: Integer;
      const AMessage: TRdxFindingText; out APlan: TRdxRoutinePlan;
      out AReason: string): Boolean; static;

    // SCA147: die Methode der Meldung 'Private method TFoo.X appears unused
    // ...' (Deklaration auf ALine) loeschen. Keine Hilfe ausserhalb von
    // private/strict private, bei virtual/dynamic/override/abstract/
    // reintroduce/message/overload/dispid, Konstruktor/Destruktor/Operator,
    // Attribut an Klasse oder Methode, {$RTTI} in der Datei, {$I} im
    // Klassenrumpf oder im implementation-Teil, einem Interface der Klasse
    // aus einer anderen Unit (auch als erster Eintrag 'class(IFremd)' oder
    // als Vorfahr eines lokalen Interfaces) bzw. einem Member von
    // IInterface/IDispatch als Name, mehr als einer Deklaration oder
    // Implementierung, keiner Implementierung in der Datei, jeder weiteren
    // Verwendung (auch Property-Accessor, String-Literal, Direktive), einer
    // Direktive im Bereich und einem Marker-Kommentar, der ausserhalb wirkt
    // oder von aussen in einen der Bereiche zielt, wie bei SCA164. Die
    // Formdatei prueft der Aufrufer (FormNamesMethod),
    // die {$I}-Dateien davor (seit Charge B1-FD in APlan.Includes) ebenso
    // mit IncludeReason.
    // Seit Fix-Datenfeld S3a-2: AMessage.Args.Get(FA_NAME) ('TKlasse.Methode')
    // gewinnt vor dem Meldungstext.
    class function UnusedPrivateMethod(AMap: TRdxCodeMap; ALine: Integer;
      const AMessage: TRdxFindingText; out APlan: TRdxRoutinePlan;
      out AReason: string): Boolean; static;

    // SCA147: nennt die Formdatei (.dfm/.fmx/.lfm-Text) AName als Wort -
    // etwa als Ereignis 'OnClick = AName'? Den Text liest der Aufrufer.
    class function FormNamesMethod(const AFormText, AName: string): Boolean;
      static;

    // SCA147 und dcc H2219: nennt eine Formdatei neben der Unit AUnitFile
    // (.dfm/.fmx/.lfm, von der Platte) AName als Wort (FormNamesMethod)?
    // '' oder der Grund - auch, wenn eine nicht lesbar ist. Gelesen wird
    // die Platte: ein im Designer neu gesetztes Ereignis traegt die IDE in
    // den published-Teil ein, nicht unter private. Den Netzpfad prueft der
    // Aufrufer vorher. Bis Stufe 5 der Compiler-Meldungen als FormReason in
    // uRdxFixTable.
    class function FormFileReason(const AUnitFile, AName: string): string;
      static;

    // dcc H2219 (uRdxDccFixes, Compiler-Meldungen Stufe 5): wie
    // UnusedPrivateMethod, aber der Compiler nennt nur den Methodennamen
    // AMethod - die Klasse ist die, in deren Rumpf der Kopf auf ALine auf
    // Tiefe 1 steht (EnclosingClass; der naechste Klassenkopf darueber, der
    // ihn traegt). Alle Sperren von SCA147 gelten; Formdatei und Includes
    // (APlan.Includes) prueft der Aufrufer.
    class function UnusedPrivateMethodAt(AMap: TRdxCodeMap; ALine: Integer;
      const AMethod: string; out APlan: TRdxRoutinePlan;
      out AReason: string): Boolean; static;

    // SCA164/SCA147: die Include-Dateien AIncludes (TRdxRoutinePlan.
    // Includes) der Unit AUnitFile lesen - neben der Unit, ohne Endung auch
    // mit .inc/.pas, verschachtelte Includes ebenso. '' wenn keine AName
    // als Wort nennt; sonst der Grund - auch, wenn eine nicht zu finden oder
    // zu lesen ist oder auf einem Netzpfad liegt: sie kann die Routine im
    // interface-Teil deklarieren (nach dem Loeschen E2065), rufen (Gegen-
    // Review H3, Minor 4) bzw. die Methode als Property-Accessor einer
    // Nachfahrenklasse nennen (R4-05). '{$I %DATE%}' (FPC) ist keine Datei.
    class function IncludeReason(const AUnitFile: string;
      const AIncludes: TArray<string>; const AName: string): string; static;

    // SCA164 (rwE30 Stufe 2, jvcl JvInterpreterTest\samples\'sample -
    // form.pas':13): heisst die Unit (Kopf 'unit X;' in AMap) anders als
    // ihre Datei AUnitFile, uebersetzt der Compiler die Datei nicht als
    // diese Unit (E1038) - ein Skript oder eine Vorlage, deren Routinen ein
    // Interpreter per Name ruft ('function main' des JvInterpreter). '' oder
    // der Grund; '' auch ohne Dateinamen und ohne Kopf 'unit' (Programm,
    // Include-Datei).
    class function UnitFileReason(const AUnitFile: string;
      AMap: TRdxCodeMap): string; static;

    // SCA147, seit rwE30 Stufe 2 auch SCA086 (uRdxAvoidOutFix): implementiert
    // die Klasse ab AClass (das Token 'class') ein Interface aus einer
    // anderen Unit - direkt oder als Vorfahr eines Interfaces dieser Datei -
    // bzw. eine Wurzel (IInterface/IUnknown/IDispatch), zu deren Membern
    // ALowMethod gehoert? Dann kann die Methode ein Interface-Member sein.
    // '' oder der Grund (Gate E des Detektors nachgebildet, s. Rumpf).
    class function InterfaceMemberReason(AMap: TRdxCodeMap;
      const AClass: TRdxToken; const ALowMethod: string): string; static;

    // SCA125 (uRdxInheritedEmptyFix, Charge A4): Deklaration D und
    // Implementierung R einer Methode loeschen wie bei SCA147 - Bereiche
    // samt '///'-Doku und Attributen ueber der Deklaration bzw. den
    // Kommentaren ueber der Implementierung, die die Methode nennen, EINE
    // Leerzeile, Direktiven-Bilanz, Ueberlappung und Marker
    // (MarkerLinesReason). OHNE den Nachweis am Namen und die Datei-Fakten
    // von SCA147: ob die Methode danach fehlt, entscheidet der Aufrufer
    // (ein leeres Override erreicht danach der Vorfahr). Die Ersetzungen
    // (Deklaration zuerst, Rolle ARole) kommen an AEdits. '' oder der
    // Grund.
    class function DeleteMethodEdits(AMap: TRdxCodeMap; const D,
      R: TRdxRoutine; const ARole: string;
      var AEdits: TArray<TRdxEdit>): string; static;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,    // TStrings (NameInInclude: TRdxIncludeTest)
  uFixArgs,          // FA_NAME (Fix-Datenfeld S3a-1)
  uRefactorInfo,     // TRefactorSpan.Make
  // uRdxBlocks (Routinengrenzen, Decl/Impl-Finder, Klassenkopf, Include-
  // Kette, MarkerAboveReason - bis Charge B2S-b hier, Review R6-12) steht
  // seit Charge A4 im interface-Teil (TRdxRoutine in DeleteMethodEdits).
  // _ und die gemeinsamen Texte (MsgMovedSuffix, MsgNoHeader ...): die
  // Gruende in der Sprache der SCA (Entscheid E29)
  uRdxText;

const
  SPAN_164 = 'sca164';
  SPAN_147 = 'sca147';
  // SCA147/H2219: Formdateien, die eine Methode per Name an ein Ereignis
  // binden (bis Stufe 5 der Compiler-Meldungen in uRdxFixTable).
  FORM_EXTENSIONS: array[0..2] of string = ('.dfm', '.fmx', '.lfm');
  R_FORM_UNREADABLE = 'form file %s not readable (%s) - an event binding '
    + 'cannot be ruled out';
  KW_CLASS = 'class';
  KW_SEMI  = ';';
  // SCA164: damit ist die Routine von aussen erreichbar (Linker-Name,
  // Export, Compiler/RTL, Interrupt) oder ohne Rumpf.
  REACHABLE_DIRECTIVES: array[0..9] of string = ('export', 'public',
    'alias', 'external', 'forward', 'interrupt', 'compilerproc', 'rtlproc',
    'internproc', 'weakexternal');
  // SCA147: damit erreicht die Methode ein Vorfahr, ein Nachfahr, die
  // Nachrichten-Verteilung oder ein Overload-Geschwister - ohne Namen.
  DISPATCH_DIRECTIVES: array[0..9] of string = ('virtual', 'dynamic',
    'abstract', 'override', 'reintroduce', 'message', 'overload', 'dispid',
    'external', 'final');
  PRIVATE_SECTIONS: array[0..1] of string = ('private', 'strict private');
  NO_SPECIAL: array[0..2] of string = ('constructor', 'destructor',
    'operator');
  CTOR_DTOR: array[0..1] of string = ('constructor', 'destructor');
  KW_OPERATOR = 'operator';
  // SCA147, Interfaces der Klasse (ForeignInterfaceReason, wie Gate E des
  // Detektors): die Wurzeln aus System - nie in der Datei deklariert, ihre
  // Member bekannt - und die Grenze der Kette (Detektor: 64).
  INTERFACE_KINDS: array[0..1] of string = ('interface', 'dispinterface');
  ROOT_INTERFACES: array[0..2] of string = ('iinterface', 'iunknown',
    'idispatch');
  ROOT_MEMBERS: array[0..2] of string = ('queryinterface', '_addref',
    '_release');
  DISPATCH_MEMBERS: array[0..3] of string = ('gettypeinfocount',
    'gettypeinfo', 'getidsofnames', 'invoke');
  MAX_INTERFACES = 64;
  COND_MID: array[0..1] of string = ('else', 'elseif');
  LINK_WORDS: array[0..1] of string = ('l', 'link');
  // Property-Teile, hinter denen ein Methodenname Accessor ist.
  ACCESSOR_WORDS: array[0..4] of string = ('read', 'write', 'stored', 'add',
    'remove');
  DOC_PREFIX  = '///';
  STACK_COND   = 'c';
  STACK_REGION = 'r';
  MAX_BACK       = 400;   // so weit sucht InExports rueckwaerts
  // Die Gruende sind englische msgids (Entscheid E29): uebersetzt mit _()
  // an der Verwendung in DIESER Unit (tools/i18n_extract.py loest nur
  // Konstanten derselben Unit auf); de.po traegt den bisherigen Wortlaut.
  R_IMPL_INCLUDE = '{$I} include in the implementation section (line %d) - a '
    + 'caller that the quick fix does not see may be there';
  R_LAST_LINE = 'the routine ends on the last line of the file';
  // SCA164/SCA147 (rwE29, JCL source\prototypes\JclAlgorithms.pas: fuenf
  // Loeschungen, nach dem Generieren E2065 bzw. fehlende Routinen fuer
  // JclAbstractContainers): eine Direktive des JEDI-Praeprozessors jpp
  // ({$JPPEXPANDMACRO ..}, (*$JPPLOOP ..*)) heisst, die Datei ist ein
  // Prototyp - aus ihr entsteht die eigentliche Unit, und deren interface-
  // Teil und Rumpf erzeugen die Makros; wer die Routine dort deklariert
  // oder ruft, steht nicht im Puffer.
  JPP_PREFIX = 'jpp';
  R_JPP_PROTOTYPE = 'jpp directive in line %d - the file is a JEDI '
    + 'preprocessor prototype; the unit generated from it declares and calls '
    + 'routines through macros that the quick fix does not see';
  // SCA164/SCA147: Include-Dateien vor implementation (IncludeReason) - fuer
  // beide Regeln: die Routine deklarieren oder rufen (SCA164) bzw. die
  // Methode als Property-Accessor einer Nachfahrenklasse nennen (SCA147;
  // bis zur Nachpruefung der Charge B1-FD sprach der Text nur von SCA164).
  // Ein MUSTER fuer TRdxIncludeCheck.MissingFmt (%s die Datei, %s die
  // Ursache aus uRdxBlocks): uebersetzt, aber unformatiert uebergeben.
  // Seit rwE30 Stufe 2 liest SCA164 auch die Includes des implementation-
  // Teils (PlanRoutine) - der Text nennt die Stelle nicht mehr ('include %s
  // before implementation %s' bis dahin).
  R_INC_MISSING = 'include %s %s - it can declare the name, call it or name '
    + 'it as a property accessor, and the quick fix does not see it';
  // SCA164: so viele verschiedene Include-Dateien liest die Hilfe hoechstens
  // (Leseaufwand im Menueaufbau, Hauptthread); mehr sperren wie bisher
  // (R_IMPL_INCLUDE). Korpus rwE30: uPSRuntime 3, IdGlobal 13 (je ein
  // Schalter-Paar ...Off.inc/...On.inc, wenige Zeilen).
  MAX_READ_INCLUDES = 16;
  R_UNIT_FILE = 'the unit is named %s, its file %s - the compiler does not '
    + 'take the file as this unit (script or template?)';
  // SCA164/SCA147: Marker im geloeschten Bereich, die ausserhalb wirken
  // (MarkerLinesReason, Gegen-Review R4-04). Das letzte %s ist das Satzende
  // MsgDeleteByHand (de wie bisher '; von Hand loeschen').
  R_MARKER_FILE = '"// noinspection-file" in line %d - the marker applies to '
    + 'the whole file and would be lost with it; %s';
  R_MARKER_TAIL = 'line %d ends with the comment "%s" - a marker after code '
    + 'applies to the line after it or stays; %s';

type
  // Ganze Zeilen Top..Bottom - ein Loeschbereich.
  TRdxLines = record
    Top    : Integer;
    Bottom : Integer;
  end;

  // Was ueber einem Kopf mitgeht: '///'-Doku und Attributzeilen
  // (Klassenrumpf, forward) oder dazu Kommentarzeilen, die die Routine
  // nennen (Implementierung, StepAbove).
  TRdxAbove = (abDocOnly, abComments);

  // Ein Lauf ueber alle Code-Token: 'implementation' und jedes Vorkommen
  // des gesuchten Namens als Wort.
  TRdxNameScan = record
    Impl : TRdxToken;
    Hits : TArray<TRdxToken>;
  end;

  // Was die Zeilen-Durchsicht fand (FileFacts): je die erste Zeile, 0 =
  // keine.
  TRdxFileFacts = record
    LinksObject   : Integer;   // {$L datei} / {$LINK datei}
    ImplInclude   : Integer;   // {$I datei} hinter implementation
    Rtti          : Integer;   // {$RTTI ...}
    NameLiteral   : Integer;   // String-Literal mit dem Namen als Wort
    NameDirective : Integer;   // Direktive mit dem Namen als Wort
    Jpp           : Integer;   // {$JPP..} / (*$JPP..*): JPP-Prototyp (rwE29)
  end;

  // Zustand der Zeilen-Durchsicht. Own: die geloeschten Bereiche - ein
  // Literal oder eine Direktive dort zaehlt nicht.
  TRdxFactScan = record
    LowName  : string;
    // Nicht leer: ein Literal sperrt nur mit genau dieser Schreibweise
    // (SCA164, s. PlanRoutine); leer: ohne Gross/klein (LowName).
    CaseName : string;
    ImplLine : Integer;
    Own      : array[0..1] of TRdxLines;
    Facts    : TRdxFileFacts;
    function InOwn(ALine: Integer): Boolean;
    procedure Directive(AMap: TRdxCodeMap; ALine, ACol: Integer);
    procedure Literal(AMap: TRdxCodeMap; ALine, ACol, AEnd: Integer);
  end;

{ ---- Token und Texte ---- }

// TokBefore und TokText stehen seit Charge H4c in uRdxCodeMap, AddToken
// und LastPart seit Charge H5c, AddText seit Charge B2S-b (dort), AddEdit
// in uRdxBufferMath.
function TokInRange(const T, AFirst, ALast: TRdxToken): Boolean;
begin
  Result := not TokBefore(T, AFirst) and not TokBefore(ALast, T);
end;

// Kommt ALowName als ganzes Wort in ALowText vor (beides klein, genau
// gleich; Wortgrenze wie IsIdentChar)? Anders als HasIdentWord (uRdxCodeMap,
// Umlaute ohne Gross/klein - fuer Verwendungen: ein Treffer zu viel sperrt)
// genau: hier entscheidet es, ob ein Kommentar ueber dem Kopf mitgeht. Bis
// Charge H3c HasWord, gleich benannt wie das ASCII-HasWord von
// uRdxCleanupFixes (Minor 5).
function HasExactWord(const ALowText, ALowName: string): Boolean;
var
  P, E : Integer;
begin
  Result := False;
  if ALowName = '' then Exit;
  P := Pos(ALowName, ALowText);
  while P > 0 do
  begin
    E := P + Length(ALowName);
    if ((P = 1) or not IsIdentChar(ALowText[P - 1]))
       and ((E > Length(ALowText)) or not IsIdentChar(ALowText[E])) then
      Exit(True);
    P := Pos(ALowName, ALowText, P + 1);
  end;
end;

{ ---- Zeilen und Loeschbereiche ---- }

// Eine Zeile nur aus Kommentar (keine Direktive) und nicht leer?
function CommentOnly(AMap: TRdxCodeMap; ALine: Integer): Boolean;
var
  L   : string;
  i   : Integer;
  Any : Boolean;
begin
  L := AMap.Raw(ALine);
  Any := False;
  for i := 1 to Length(L) do
    if not IsBlank(L[i]) then
    begin
      if (AMap.ClassAt(ALine, i) <> 'k') or DirectiveAt(AMap, ALine, i) then
        Exit(False);
      Any := True;
    end;
  Result := Any;
end;

// Eine '///'-Zeile (XMLDoc) - der Kommentar beginnt am Zeilenanfang.
function DocLine(AMap: TRdxCodeMap; ALine: Integer): Boolean;
var
  L : string;
  C : Integer;
begin
  L := AMap.Raw(ALine);
  C := SkipBlanks(L, 1);
  Result := (Copy(L, C, Length(DOC_PREFIX)) = DOC_PREFIX)
    and (AMap.LineCommentCol(ALine) = C);
end;

// Eine Zeile nur mit einem Attribut '[..]'?
function AttrLine(AMap: TRdxCodeMap; ALine: Integer): Boolean;
var
  T, C : TRdxToken;
begin
  Result := False;
  T := NextToken(AMap, ALine, 1);
  if (T.Line <> ALine) or (T.Low <> '[')
     or (T.Col <> SkipBlanks(AMap.Raw(ALine), 1)) then
    Exit;
  C := MatchClose(AMap, T, 0);
  Result := (C.Line = ALine) and (After(AMap, C).Line <> ALine);
end;

// '{ TFoo }' - ein Abschnittsmarker (ein Bezeichner in geschweiften
// Klammern) gehoert zur Gruppe, nicht zur Routine darunter. Nennt er die
// Routine selbst ('{ TFoo.Bar }' ueber 'TFoo.Bar', Korpus doublecmd), ist
// er ihre Ueberschrift und geht mit.
function MarkerLine(AMap: TRdxCodeMap; ALine: Integer;
  const AName: string): Boolean;
var
  S, Inner : string;
  i        : Integer;
begin
  Result := False;
  S := Trim(AMap.Raw(ALine));
  if (Length(S) < Length('{x}')) or (S[1] <> '{') or (S[Length(S)] <> '}')
     or (S[2] = '$') then
    Exit;
  Inner := Trim(Copy(S, 2, Length(S) - 2));
  if (Inner = '') or not IsIdentStart(Inner[1]) then Exit;
  for i := 1 to Length(Inner) do
    if not (IsIdentChar(Inner[i]) or (Inner[i] = '.')) then
      Exit;
  Result := not SameText(Inner, AName)
    and not SameText(Inner, Copy(AName, LastDelimiter('.', AName) + 1,
      MaxInt));
end;

// Eine Zeile eines Kommentar-Laufs ueber dem Kopf: nur Kommentar, weder
// '///'-Doku noch Attribut noch Abschnittsmarker '{ TFoo }'.
function RunLine(AMap: TRdxCodeMap; ALine: Integer;
  const AName: string): Boolean;
begin
  Result := (ALine >= 1) and CommentOnly(AMap, ALine)
    and not DocLine(AMap, ALine) and not AttrLine(AMap, ALine)
    and not MarkerLine(AMap, ALine, AName);
end;

// Die Zeilen ATop..ABottom als ein Text.
function LinesText(AMap: TRdxCodeMap; ATop, ABottom: Integer): string;
var
  SB : TStringBuilder;
  Li : Integer;
begin
  SB := TStringBuilder.Create;
  try
    for Li := ATop to ABottom do
      SB.Append(AMap.Raw(Li)).Append(#10);
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

// Geht der Kommentar-Lauf ATop..ABottom ueber dem Kopf von R mit? Nur, wenn
// er die Routine beim Namen nennt (dann beschreibt er sie) und keinen
// Unterdrueck- oder Absichtsmarker traegt (MarkerReason, wie SCA070).
function RunGoes(AMap: TRdxCodeMap; ATop, ABottom: Integer;
  const R: TRdxRoutine): Boolean;
var
  Text : string;
begin
  Text := LinesText(AMap, ATop, ABottom);
  Result := (MarkerReason(Text) = '')
    and HasExactWord(LowerCase(Text), LowerCase(Copy(R.Name,
      LastDelimiter('.', R.Name) + 1, MaxInt)));
end;

// Ein Schritt nach oben ab ATop (TopAbove): die neue oberste Zeile oder ATop,
// wenn darueber nichts mehr zum Kopf gehoert. '///'-Doku und Attribute
// gehoeren immer dazu; bei abComments auch ein ganzer Kommentar-Lauf, wenn
// er mitgeht (RunGoes).
function StepAbove(AMap: TRdxCodeMap; const R: TRdxRoutine; AMode: TRdxAbove;
  ATop: Integer): Integer;
var
  L, Run : Integer;
begin
  Result := ATop;
  L := ATop - 1;
  if L < 1 then Exit;
  if DocLine(AMap, L) or AttrLine(AMap, L) then
    Exit(L);
  if (AMode = abDocOnly) or not RunLine(AMap, L, R.Name) then Exit;
  Run := L;
  while RunLine(AMap, Run - 1, R.Name) do
    Dec(Run);
  if RunGoes(AMap, Run, L, R) then
    Result := Run;
end;

// Die oberste Zeile, die zum Kopf von R gehoert. Ein Block-Kommentar, der
// in einer Code-Zeile darueber beginnt, bleibt ganz stehen. Seit Charge H3c
// (Gegen-Review H3, Minor 3) geht ein Kommentar ueber einer Implementierung
// nur mit, wenn er die Routine nennt und keinen Marker traegt - eine
// Abschnittsueberschrift ('(* === run-time registration functions === *)',
// '{ layout vars }'), ein '// noinspection-file' oder ein Absichtsmarker
// gehoert zur Gruppe bzw. zur Datei und bleibt stehen, mit allem darueber.
function TopAbove(AMap: TRdxCodeMap; const R: TRdxRoutine;
  AMode: TRdxAbove): Integer;
var
  Prev : Integer;
begin
  Result := R.Head.Line;
  repeat
    Prev := Result;
    Result := StepAbove(AMap, R, AMode, Result);
  until Result = Prev;
  while (Result < R.Head.Line) and AMap.StartsInside(Result) do
    Inc(Result);
end;

function BlankLine(AMap: TRdxCodeMap; ALine: Integer): Boolean;
begin
  Result := (ALine >= 1) and (ALine <= AMap.LineCount)
    and (Trim(AMap.Raw(ALine)) = '') and not AMap.StartsInside(ALine);
end;

// Stehen Kopf AFirst bis Ende ALast allein auf ihren Zeilen (ab ATop)? ''
// oder der Grund.
function OwnLinesReason(AMap: TRdxCodeMap; const AFirst, ALast: TRdxToken;
  ATop: Integer): string;
var
  P, N : TRdxToken;
begin
  Result := '';
  P := Before(AMap, AFirst);
  N := After(AMap, ALast);
  if (P.Low <> '') and (P.Line = AFirst.Line) then
    Result := _('code precedes the header on the same line (two routines on '
      + 'one line?)')
  else if (N.Low <> '') and (N.Line = ALast.Line) then
    Result := _('code follows the end on the same line (two routines on one '
      + 'line?)')
  else if AMap.StartsInside(ATop) then
    Result := _('a comment spanning several lines ends on the header line')
  else if AMap.StartsInside(ALast.Line + 1) then
    Result := _('a comment spanning several lines begins after the end')
  else if ALast.Line >= AMap.LineCount then
    Result := _(R_LAST_LINE);
end;

// Die ganzen Zeilen von R (Kopf bis R.Last) samt dem, was darueber zum
// Kopf gehoert (AMode). '' oder der Grund.
function HeadLines(AMap: TRdxCodeMap; const R: TRdxRoutine;
  AMode: TRdxAbove; out ALines: TRdxLines): string;
begin
  ALines.Top := TopAbove(AMap, R, AMode);
  ALines.Bottom := R.Last.Line;
  Result := OwnLinesReason(AMap, R.Head, R.Last, ALines.Top);
end;

// EINE Leerzeile geht mit: die dahinter, sonst die davor. Ein Bereich darf
// nicht auf einer LEEREN Zeile beginnen (TRefactorInfoBuilder.SpanFits -
// Korpus-Harness: 33 PLANFAIL); LinesEdit beginnt ihn dann auf dem letzten
// Zeichen der Zeile davor, das stehen bleibt. Die Leerzeile davor geht
// deshalb nur mit, wenn diese Zeile hinter AFloor liegt (dort endet eine
// andere Ersetzung derselben Hilfe) und auf ein ASCII-Zeichen endet (kein
// halbes Surrogatpaar).
procedure TakeBlankLine(AMap: TRdxCodeMap; var ALines: TRdxLines;
  AFloor: Integer);
var
  Start : Integer;
  L     : string;
begin
  if BlankLine(AMap, ALines.Bottom + 1)
     and (ALines.Bottom + 1 < AMap.LineCount) then
  begin
    Inc(ALines.Bottom);
    Exit;
  end;
  if not BlankLine(AMap, ALines.Top - 1) then Exit;
  Start := ALines.Top - 1;
  if AMap.Raw(Start) = '' then
    Dec(Start);
  L := AMap.Raw(Start);
  // ASCII-Grenze als Ord-Vergleich: "L[..] < #128" verglich unter
  // $HIGHCHARUNICODE OFF mit U+20AC (#128 ist AnsiChar, cp1252 macht das
  // Euro-Zeichen daraus) - jede Zeile auf Umlaut, Griechisch oder
  // Kyrillisch galt als ASCII (tools/char_literal_gate.py).
  if (Start > AFloor) and (L <> '') and (Ord(L[Length(L)]) < $80) then
    Dec(ALines.Top);
end;

// Die Ersetzung, die ALines loescht (bis Spalte 1 der Zeile dahinter); ist
// die erste Zeile leer, ab dem letzten Zeichen der Zeile davor (s.
// TakeBlankLine).
function LinesEdit(AMap: TRdxCodeMap; const ALines: TRdxLines;
  const ARole: string): TRdxEdit;
var
  L : string;
begin
  Result := Default(TRdxEdit);
  L := AMap.Raw(ALines.Top);
  if L <> '' then
    Result.Span := TRefactorSpan.Make(ARole, ALines.Top, 1,
      ALines.Bottom + 1, 1)
  else
  begin
    // Das Zeichen und sein Zeilenende bleiben - sonst klebte die Zeile
    // dahinter an ihm, hinter einem '//' sogar auskommentiert.
    L := AMap.Raw(ALines.Top - 1);
    Result.Span := TRefactorSpan.Make(ARole, ALines.Top - 1, Length(L),
      ALines.Bottom + 1, 1);
    Result.NewText := Copy(L, Length(L), 1) + #10;
  end;
  Result.Expected := RangeText(AMap, Result.Span);
end;

// Marker, die das Loeschen der ganzen Zeilen ALines mitnaehme, obwohl sie
// ausserhalb wirken (Gegen-Review R4-04): ein '//'-Kommentar mit Marker
// (MarkerReason: noinspection oder ein Absichtsmarker wie bei SCA019) hinter
// dem Code der letzten nicht leeren Zeile - '// noinspection X' hinter Code
// gilt der naechsten Zeile, und die bleibt stehen (uSuppression.BuildMap;
// 'end; // noinspection UnusedRoutine' zielte auf die Routine dahinter);
// ein Absichtskommentar bleibt wie ueber dem Kopf stehen -, und ein
// '// noinspection-file' irgendwo im Bereich (er gilt der ganzen Datei).
// Dazu ein Zeilen-Marker darueber, der in den Bereich zielt
// (MarkerAboveReason): TopAbove laesst einen Kommentar-Lauf mit Marker
// ueber dem Kopf stehen, und bis zur Nachpruefung der Charge B1-FD galt er
// danach still der Routine dahinter. '' oder der Grund.
function MarkerLinesReason(AMap: TRdxCodeMap; const ALines: TRdxLines): string;
var
  Li, Slash, Last : Integer;
  Comment         : string;
begin
  Result := MarkerAboveReason(AMap, ALines.Top);
  if Result <> '' then Exit;
  Last := 0;
  for Li := ALines.Top to ALines.Bottom do
  begin
    Slash := AMap.LineCommentCol(Li);
    if (Slash > 0) and (Pos(MARKER_FILE,
         LowerCase(Copy(AMap.Raw(Li), Slash, MaxInt))) > 0) then
      Exit(_(R_MARKER_FILE, [Li, MsgDeleteByHand]));
    if Trim(AMap.Raw(Li)) <> '' then
      Last := Li;
  end;
  if Last = 0 then Exit;
  Slash := AMap.LineCommentCol(Last);
  if Slash = 0 then Exit;
  Comment := Copy(AMap.Raw(Last), Slash, MaxInt);
  if MarkerReason(Comment) <> '' then
    Result := _(R_MARKER_TAIL, [Last,
      TrimRight(Copy(Comment, 1, MARKER_QUOTE_LEN)), MsgDeleteByHand]);
end;

{ ---- Direktiven (OpensDirective, DirectiveWord, IncludeInLines: seit
  Charge H3c in uRdxCodeMap) ---- }

// Ein offenes Gegenstueck vom Stapel nehmen (AWant 'c' oder 'r'). '' oder
// der Grund.
function PopDirective(var AStack: string; const AWant, AWord: string;
  ALine: Integer): string;
begin
  if Copy(AStack, Length(AStack), 1) <> AWant then
    Exit(_('{$%s} in line %d without a counterpart in the range',
      [UpperCase(AWord), ALine]));
  SetLength(AStack, Length(AStack) - 1);
  Result := '';
end;

// Ein Schritt der Direktiven-Bilanz: AStack traegt 'c' je offenem $IF..
// und 'r' je offenem $REGION. Jede andere Direktive sperrt - ein $DEFINE,
// $R- oder $I wirkt vielleicht ueber die Routine hinaus. '' oder Grund.
function BalanceStep(var AStack: string; const AWord: string;
  ALine: Integer): string;
begin
  Result := '';
  if InList(AWord, COND_OPENERS) then
    AStack := AStack + STACK_COND
  else if AWord = 'region' then
    AStack := AStack + STACK_REGION
  else if InList(AWord, COND_MID) then
  begin
    if Copy(AStack, Length(AStack), 1) <> STACK_COND then
      Result := _('{$%s} in line %d without $IF in the range',
        [UpperCase(AWord), ALine]);
  end
  else if AWord = 'endregion' then
    Result := PopDirective(AStack, STACK_REGION, AWord, ALine)
  else if InList(AWord, COND_CLOSERS) then
    Result := PopDirective(AStack, STACK_COND, AWord, ALine)
  else
    Result := _('compiler directive {$%s} in line %d - it may act beyond the '
      + 'routine', [UpperCase(AWord), ALine]);
end;

// Die Direktiven in den Zeilen ALines: nur ausgeglichene $IF../$ELSE/
// $ENDIF und $REGION/$ENDREGION. '' oder der Grund.
function DirectiveBalance(AMap: TRdxCodeMap; const ALines: TRdxLines): string;
var
  Li, Co : Integer;
  Stack  : string;
  Arg    : Boolean;
begin
  Result := '';
  Stack := '';
  for Li := ALines.Top to ALines.Bottom do
    for Co := 1 to Length(AMap.Raw(Li)) do
      if OpensDirective(AMap, Li, Co) then
      begin
        Result := BalanceStep(Stack, DirectiveWord(AMap, Li, Co, Arg), Li);
        if Result <> '' then Exit;
      end;
  if Stack <> '' then
    Result := _('directive without a counterpart in the range ($IF.. without '
      + '$ENDIF or $REGION without $ENDREGION)');
end;

{ ---- Was die Datei sonst ueber den Namen sagt ---- }

// Die letzte Spalte des Laufs gleicher Zeichenklasse ab (ALine, ACol).
function RunEnd(AMap: TRdxCodeMap; ALine, ACol: Integer): Integer;
var
  K : Char;
begin
  K := AMap.ClassAt(ALine, ACol);
  Result := ACol;
  while AMap.ClassAt(ALine, Result + 1) = K do
    Inc(Result);
end;

{ TRdxFactScan }

function TRdxFactScan.InOwn(ALine: Integer): Boolean;
var
  i : Integer;
begin
  Result := False;
  for i := Low(Own) to High(Own) do
    if (ALine >= Own[i].Top) and (ALine <= Own[i].Bottom) then
      Exit(True);
end;

procedure TRdxFactScan.Directive(AMap: TRdxCodeMap; ALine, ACol: Integer);
var
  W, Text : string;
  Arg     : Boolean;
begin
  W := DirectiveWord(AMap, ALine, ACol, Arg);
  if Arg and InList(W, LINK_WORDS) and (Facts.LinksObject = 0) then
    Facts.LinksObject := ALine;
  if Arg and InList(W, INCLUDE_WORDS) and (ALine > ImplLine)
     and (Facts.ImplInclude = 0) then
    Facts.ImplInclude := ALine;
  if (W = 'rtti') and (Facts.Rtti = 0) then
    Facts.Rtti := ALine;
  if (Facts.Jpp = 0) and (Copy(W, 1, Length(JPP_PREFIX)) = JPP_PREFIX) then
    Facts.Jpp := ALine;
  Text := LowerCase(Copy(AMap.Raw(ALine), ACol,
    RunEnd(AMap, ALine, ACol) - ACol + 1));
  if (Facts.NameDirective = 0) and not InOwn(ALine)
     and HasIdentWord(Text, LowName) then
    Facts.NameDirective := ALine;
end;

procedure TRdxFactScan.Literal(AMap: TRdxCodeMap; ALine, ACol, AEnd: Integer);
var
  Text : string;
begin
  if (Facts.NameLiteral > 0) or InOwn(ALine) then Exit;
  Text := Copy(AMap.Raw(ALine), ACol, AEnd - ACol + 1);
  if CaseName <> '' then
  begin
    if HasExactWord(Text, CaseName) then
      Facts.NameLiteral := ALine;
  end
  else if HasIdentWord(LowerCase(Text), LowName) then
    Facts.NameLiteral := ALine;
end;

// Eine Durchsicht aller Zeilen: String-Literale und Direktiven (s.
// TRdxFileFacts). AOwn und AOther: die geloeschten Bereiche. ACaseName:
// s. TRdxFactScan.CaseName.
function FileFacts(AMap: TRdxCodeMap; const ALowName: string;
  AImplLine: Integer; const AOwn, AOther: TRdxLines;
  const ACaseName: string = ''): TRdxFileFacts;
var
  Scan       : TRdxFactScan;
  Li, Co, E  : Integer;
begin
  Scan := Default(TRdxFactScan);
  Scan.LowName := ALowName;
  Scan.CaseName := ACaseName;
  Scan.ImplLine := AImplLine;
  Scan.Own[0] := AOwn;
  Scan.Own[1] := AOther;
  for Li := 1 to AMap.LineCount do
  begin
    Co := 1;
    while Co <= Length(AMap.Raw(Li)) do
    begin
      E := Co;
      if AMap.ClassAt(Li, Co) = 's' then
      begin
        E := RunEnd(AMap, Li, Co);
        Scan.Literal(AMap, Li, Co, E);
      end
      else if OpensDirective(AMap, Li, Co) then
        Scan.Directive(AMap, Li, Co);
      Co := E + 1;
    end;
  end;
  Result := Scan.Facts;
end;

// Name im String-Literal oder in einer Direktive. '' oder der Grund.
function NameFactsReason(const F: TRdxFileFacts; const AName: string): string;
begin
  Result := '';
  if F.NameLiteral > 0 then
    Result := _('%s is in a string literal (line %d) - call by name '
      + '(GetProcAddress, MethodAddress, RTTI, script)?',
      [AName, F.NameLiteral])
  else if F.NameDirective > 0 then
    Result := _('a directive names %s (line %d)', [AName, F.NameDirective]);
end;

// Ein Lauf ueber alle Code-Token: 'implementation' und jedes Vorkommen von
// ALowName als Wort - auch in inaktiven $IFDEF-Zweigen (die Code-Sicht
// wertet keine Direktiven aus). Umlaute vergleicht SameIdent ohne Gross/
// klein (Verdacht 1 des Gegen-Reviews H3: ein Aufruf mit grossem Umlaut
// zaehlte nicht, die Hilfe loeschte die gerufene Routine).
function ScanName(AMap: TRdxCodeMap; const ALowName: string): TRdxNameScan;
var
  T, P : TRdxToken;
begin
  Result := Default(TRdxNameScan);
  P := Default(TRdxToken);
  T := NextToken(AMap, 1, 1);
  while T.Low <> '' do
  begin
    if SameIdent(T.Low, ALowName) then
      AddToken(Result.Hits, T)
    else if (T.Low = 'implementation') and (Result.Impl.Low = '')
       and IsKeywordAfter(T, P) then
      Result.Impl := T;
    P := T;
    T := After(AMap, T);
  end;
end;

// Steht AHit in einer exports-Klausel? Rueckwaerts bis zum ';'.
function InExports(AMap: TRdxCodeMap; const AHit: TRdxToken): Boolean;
var
  T : TRdxToken;
  n : Integer;
begin
  Result := False;
  T := Before(AMap, AHit);
  n := 0;
  while (T.Low <> '') and (T.Low <> KW_SEMI) and (n < MAX_BACK) do
  begin
    if T.Low = 'exports' then
      Exit(True);
    T := Before(AMap, T);
    Inc(n);
  end;
end;

// Warum das Vorkommen AHit des Namens die Hilfe sperrt. AImplLine = 0:
// kein interface-Grund (SCA147 - die Klasse steht oft im interface-Teil).
function HitReason(AMap: TRdxCodeMap; const AHit: TRdxToken;
  const AName: string; AImplLine: Integer): string;
var
  P : TRdxToken;
begin
  P := Before(AMap, AHit);
  if AHit.Line < AImplLine then
    Result := _('%s is in the interface section (line %d) - exported, '
      + 'callers in other units possible', [AName, AHit.Line])
  else if InExports(AMap, AHit) then
    Result := _('the exports clause names %s (line %d)', [AName, AHit.Line])
  else if IsRoutineHead(AMap, P) then
    Result := _('second routine %s in line %d - overload, $IFDEF twin or '
      + 'declaration', [AName, AHit.Line])
  else if InList(P.Low, ACCESSOR_WORDS) then
    Result := _('%s is the accessor of a property (line %d)',
      [AName, AHit.Line])
  else
    Result := MsgStaleSuffix(_('%s is used in line %d', [AName, AHit.Line]));
end;

// Der eine Kopf mit dem Namen AName auf ALine. AWhat sagt, was gesucht
// wird: ein SCHON UEBERSETZTES Muster mit %s fuer den Namen ('of the
// routine %s', de 'der Routine %s'). '' oder der Grund; AHead ist der
// Kopfanfang. Der Name aus der Meldung steht als Argument im Text, nie im
// Muster ManyFmt (Vertrag von TRdxLineSearch; bis Review Woche G05-19
// stand er dort - je Routinenname ein anderes Muster, keine msgid).
function HeadOn(AMap: TRdxCodeMap; ALine: Integer; const AName,
  AWhat: string; out AHead: TRdxToken): string;
var
  S   : TRdxLineSearch;
  K   : TRdxToken;
  Who : string;
begin
  AHead := Default(TRdxToken);
  // Die Ergaenzung ('der Routine Foo') einmal formatiert: als ganze
  // Nominalphrase fuer What und als ManyArg des Musters - Text aus der
  // Meldung steht nie im Muster (Texte umstellen, Kopf-Suche aus uRdxText).
  Who := Format(AWhat, [AName]);
  S := Default(TRdxLineSearch);
  S.Test := IsHeadNamed;
  S.Arg := LowerCase(AName);
  S.What := MsgNoHeader(Who);
  S.ManyFmt := MsgHeadersFmt;
  S.ManyArg := Who;
  Result := OneTokenOnLine(AMap, ALine, S, K);
  if Result = '' then
    AHead := HeadStart(AMap, K);
end;

{ ---- SCA164 ---- }

// Ist AHit der Name einer forward-Deklaration im implementation-Teil? Dann
// AFwd.
function ForwardAt(AMap: TRdxCodeMap; const AHit: TRdxToken;
  AImplLine: Integer; out AFwd: TRdxRoutine): Boolean;
var
  K : TRdxToken;
  W : string;
begin
  AFwd := Default(TRdxRoutine);
  K := Before(AMap, AHit);
  Result := (AHit.Line > AImplLine) and IsRoutineHead(AMap, K)
    and (TRdxBlocks.ReadRoutine(AMap, HeadStart(AMap, K), AFwd) = '')
    and (Length(AFwd.Parts) = 1)
    and HasDirective(AFwd, ['forward'], W);
end;

// Die Vorkommen des Namens ausserhalb der Routine R: EINE
// forward-Deklaration (AFwd; Head.Low = '' ohne) geht mit, jedes andere
// sperrt. '' oder der Grund.
function OutsideHits(AMap: TRdxCodeMap; const AScan: TRdxNameScan;
  const R: TRdxRoutine; out AFwd: TRdxRoutine): string;
var
  H : TRdxToken;
  F : TRdxRoutine;
begin
  Result := '';
  AFwd := Default(TRdxRoutine);
  for H in AScan.Hits do
  begin
    if TokInRange(H, R.Head, R.Last) then Continue;
    if (AFwd.Head.Low = '') and ForwardAt(AMap, H, AScan.Impl.Line, F) then
    begin
      AFwd := F;
      Continue;
    end;
    Exit(HitReason(AMap, H, R.Name, AScan.Impl.Line));
  end;
end;

// Eine freie Routine mit Rumpf, von aussen nicht erreichbar? '' oder Grund.
function FreeRoutineReason(const R: TRdxRoutine): string;
var
  W : string;
begin
  Result := '';
  if (Length(R.Parts) > 1) or (R.Head.Low = KW_CLASS)
     or InList(R.Keyword.Low, CTOR_DTOR) then
    Result := _('method of a class - SCA147 or SCA148 reports it')
  else if R.Keyword.Low = KW_OPERATOR then
    // FPC: globaler Operator ('operator explicit(A: TFoo): Integer;') - bis
    // Charge H3c hiess auch er "Methode einer Klasse" (Gegen-Review H3,
    // Minor 12).
    Result := _('global operator (FPC) - the compiler calls it through its '
      + 'symbol or the conversion, not through its name')
  else if HasDirective(R, REACHABLE_DIRECTIVES, W) then
    Result := _('directive %s - the routine is reachable from outside or has '
      + 'no body', [W]);
end;

// SCA164: JPP-Prototyp, {$L}, Name in Literal/Direktive. Ein {$I} im
// implementation-Teil sperrt seit rwE30 Stufe 2 nicht mehr selbst - die
// Hilfe liest das Include (PlanRoutine, IncludeReason).
function RoutineFactsReason(const F: TRdxFileFacts; const AName: string): string;
begin
  if F.Jpp > 0 then
    Result := _(R_JPP_PROTOTYPE, [F.Jpp])
  else if F.LinksObject > 0 then
    Result := _('the unit links an object file ({$L} in line %d) - the C '
      + 'code calls routines by name', [F.LinksObject])
  else
    Result := NameFactsReason(F, AName);
end;

// Die Dateien der Includes ausser denen im Kopf der Unit (IncludesUpTo bis
// zur letzten Zeile), jede einmal (ohne Gross/klein).
function DistinctIncludes(AMap: TRdxCodeMap): TArray<string>;
var
  F, G : string;
  Seen : Boolean;
begin
  Result := nil;
  for F in IncludesUpTo(AMap, AMap.LineCount) do
  begin
    Seen := False;
    for G in Result do
      if SameText(F, G) then
        Seen := True;
    if not Seen then
      AddText(Result, F);
  end;
end;

// Die Zeilen der forward-Deklaration AFwd (ohne: ALines bleibt 0..0). ''
// oder der Grund.
function ForwardLines(AMap: TRdxCodeMap; const AFwd: TRdxRoutine;
  out ALines: TRdxLines): string;
begin
  ALines := Default(TRdxLines);
  if AFwd.Head.Low = '' then Exit('');
  Result := HeadLines(AMap, AFwd, abDocOnly, ALines);
  if Result = '' then
    Result := DirectiveBalance(AMap, ALines);
  if Result <> '' then
    Result := _('forward declaration: %s', [Result]);
end;

// Der Plan fuer die freie Routine R: Nachweis am Puffer, Bereiche,
// Ersetzungen (die forward-Deklaration zuerst). '' oder der Grund.
function PlanRoutine(AMap: TRdxCodeMap; const R: TRdxRoutine;
  var APlan: TRdxRoutinePlan): string;
var
  Scan       : TRdxNameScan;
  Fwd        : TRdxRoutine;
  Main, FwdL : TRdxLines;
  Facts      : TRdxFileFacts;
  Incs       : TArray<string>;
begin
  FwdL := Default(TRdxLines);
  Scan := ScanName(AMap, LowerCase(R.Name));
  if (Scan.Impl.Low = '') or TokBefore(R.Head, Scan.Impl) then
    Exit(_('the header is not in the implementation section (interface or '
      + 'program) - reachable from outside'));
  Result := OutsideHits(AMap, Scan, R, Fwd);
  if Result = '' then
    Result := ForwardLines(AMap, Fwd, FwdL);
  if Result = '' then
    Result := HeadLines(AMap, R, abComments, Main);
  if Result <> '' then Exit;
  TakeBlankLine(AMap, Main, FwdL.Bottom);
  // Ein String-Literal sperrt nur mit genau der Schreibweise des Namens
  // (rwE30 Stufe 2, delphimvcframework FrameworkTestsU.pas:372: 'md5' als
  // Algorithmusname neben 'function MD5'): die Routine steht nur im
  // implementation-Teil und in keiner exports-Klausel (beides sperrt
  // schon), erreichbar ist sie per Name nur ueber GetProcAddress auf einen
  // Export - und der vergleicht mit Gross/klein; RTTI kennt keine freien
  // Routinen.
  Facts := FileFacts(AMap, LowerCase(R.Name), Scan.Impl.Line, Main, FwdL,
    R.Name);
  Result := RoutineFactsReason(Facts, R.Name);
  // Includes: auch die des implementation-Teils liest der Check der Tabelle
  // (IncludeReason - nennt eines den Namen oder fehlt es, keine Hilfe; rwE30
  // Stufe 2, PascalScript uPSRuntime.pas:1229 x86.inc ..., Indy
  // IdGlobal.pas:7141 IdObjectChecksOff.inc). Bis dahin sperrte jedes {$I}
  // dort (R_IMPL_INCLUDE); das bleibt nur, wenn es zu viele sind.
  Incs := DistinctIncludes(AMap);
  if (Result = '') and (Facts.ImplInclude > 0)
     and (Length(Incs) > MAX_READ_INCLUDES) then
    Result := _(R_IMPL_INCLUDE, [Facts.ImplInclude]);
  if Result = '' then
    Result := DirectiveBalance(AMap, Main);
  if Result = '' then
    Result := MarkerLinesReason(AMap, Main);
  if (Result = '') and (FwdL.Top > 0) then
    Result := MarkerLinesReason(AMap, FwdL);
  if Result <> '' then Exit;
  if FwdL.Top > 0 then
    AddEdit(APlan.Edits, LinesEdit(AMap, FwdL, SPAN_164));
  AddEdit(APlan.Edits, LinesEdit(AMap, Main, SPAN_164));
  // Alle Includes ausser denen im Kopf, jedes einmal (bis rwE30 Stufe 2 nur
  // die bis zur Zeile von 'implementation').
  APlan.Includes := Incs;
end;

{ ---- SCA147 ---- }

// Erreicht jemand die Methode ohne ihren Namen? '' oder der Grund.
function DispatchReason(const D: TRdxRoutine): string;
var
  W : string;
begin
  Result := '';
  if HasDirective(D, DISPATCH_DIRECTIVES, W) then
    Result := _('directive %s - ancestors, descendants, messages or overload '
      + 'siblings reach the method without its name', [W])
  else if InList(D.Keyword.Low, NO_SPECIAL) then
    Result := _('%s - hides inherited members or is called without a name; '
      + '%s', [D.Keyword.Low, MsgCheckByHand]);
end;

// 'T [<..>] = interface' bzw. dispinterface: das Token 'interface'; Low =
// '' ohne diese Form.
function InterfaceKindAt(AMap: TRdxCodeMap; const T: TRdxToken): TRdxToken;
var
  N : TRdxToken;
begin
  Result := Default(TRdxToken);
  N := After(AMap, T);
  if N.Low = '<' then
    N := AfterClose(AMap, N);
  if N.Low <> '=' then Exit;
  N := After(AMap, N);
  if InList(N.Low, INTERFACE_KINDS) then
    Result := N;
end;

// Deklariert die Datei 'ALowName [<..>] = interface' (bzw. dispinterface)?
// AParents bekommt die Vorfahren jeder solchen Deklaration dazu (die
// Vorwaerts-Deklaration 'IFoo = interface;' traegt keine, die volle schon).
// Der Name wird genau verglichen - ein Treffer zu viel hiesse hier "lokal",
// also weniger Sperre.
function InterfaceParents(AMap: TRdxCodeMap; const ALowName: string;
  var AParents: TArray<string>): Boolean;
var
  T, K  : TRdxToken;
  Names : TArray<string>;
  S     : string;
begin
  Result := False;
  T := NextToken(AMap, 1, 1);
  while T.Low <> '' do
  begin
    K := Default(TRdxToken);
    if T.Low = ALowName then
      K := InterfaceKindAt(AMap, T);
    if K.Low <> '' then
    begin
      Result := True;
      Names := TRdxBlocks.HeritageOf(AMap, K);
      for S in Names do
        AddText(AParents, S);
    end;
    T := After(AMap, T);
  end;
end;

// Die Interfaces der Vorfahrenliste: ab dem zweiten Eintrag jeder (Delphi-
// Grammatik), der erste nur, wenn er wie ein Interface heisst oder in der
// Datei als Interface steht - 'class(IFremd)' hat die Basis TObject.
function ImplementedInterfaces(AMap: TRdxCodeMap;
  const AClass: TRdxToken): TArray<string>;
var
  Names, Dummy : TArray<string>;
  i            : Integer;
begin
  Result := nil;
  Dummy := nil;
  Names := TRdxBlocks.HeritageOf(AMap, AClass);
  for i := 0 to High(Names) do
    if (i > 0) or LooksLikeInterfaceName(Names[i])
       or InterfaceParents(AMap, LowerCase(Names[i]), Dummy) then
      AddText(Result, Names[i]);
end;

// Gehoert ALowMethod zu den Membern der System-Wurzel ALowRoot
// (IInterface/IUnknown bzw. IDispatch)?
function RootMember(const ALowRoot, ALowMethod: string): Boolean;
begin
  Result := InList(ALowMethod, ROOT_MEMBERS)
    or ((ALowRoot = 'idispatch') and InList(ALowMethod, DISPATCH_MEMBERS));
end;

// Ein Interface AName der Arbeitsliste: eine Wurzel (nur ein Name aus
// ihren Membern sperrt) oder in der Datei deklariert (seine Vorfahren
// kommen an AWork) - sonst aus einer anderen Unit. '' oder der Grund.
function InterfaceReason(AMap: TRdxCodeMap; const AName, ALowMethod: string;
  var AWork: TArray<string>): string;
var
  Key, P  : string;
  Parents : TArray<string>;
begin
  Result := '';
  Key := LowerCase(AName);
  Parents := nil;
  if InList(Key, ROOT_INTERFACES) then
  begin
    if RootMember(Key, ALowMethod) then
      Result := _('%s is a member of %s - the method can implement it',
        [ALowMethod, AName]);
  end
  else if InterfaceParents(AMap, Key, Parents) then
  begin
    for P in Parents do
      AddText(AWork, P);
  end
  else
    Result := _('the class implements %s (not declared in this file) - the '
      + 'method can be an interface member', [AName]);
end;

// Ein Interface der Klasse aus einer anderen Unit - direkt oder als
// Vorfahr eines Interfaces dieser Datei? Dann kann die Methode eines seiner
// Member sein (Aufruf ueber das Interface, ohne Namen in dieser Unit). Gate
// E des Detektors nachgebildet (Sca147TryResolveIfaceMembers; Gegen-Review
// H3, Minor 2 - bis Charge H3c fehlten 'class(IFremd)' und die Vorfahren
// lokaler Interfaces, nach der Hilfe E2291): jedes lokale Interface bringt
// seine Vorfahren mit; IInterface/IUnknown/IDispatch sind bekannt - dort
// sperrt nur ein Methodenname aus ihren Membern. Die Member lokaler
// Interfaces findet schon die Namenssuche (Vorkommen ausserhalb von
// Deklaration und Implementierung). '' oder der Grund.
function ForeignInterfaceReason(AMap: TRdxCodeMap; const AClass: TRdxToken;
  const ALowMethod: string): string;
var
  Work, Seen : TArray<string>;
  i          : Integer;
  Name       : string;
begin
  Result := '';
  Seen := nil;
  Work := ImplementedInterfaces(AMap, AClass);
  i := 0;
  while (Result = '') and (i < Length(Work)) do
  begin
    Name := Work[i];
    Inc(i);
    if InList(LowerCase(Name), Seen) then Continue;
    AddText(Seen, LowerCase(Name));
    if Length(Seen) > MAX_INTERFACES then
      Exit(_('interface chain too long - boundaries not certain'));
    Result := InterfaceReason(AMap, Name, ALowMethod, Work);
  end;
end;

// Klasse, Sichtbarkeit, Attribute, Interfaces und Zahl der Deklarationen.
// '' oder der Grund.
function MethodContextReason(AMap: TRdxCodeMap; const D: TRdxRoutine;
  const AClassPath: string): string;
var
  C       : TRdxClassHead;
  Decls   : TArray<TRdxToken>;
  IncLine : Integer;
begin
  if not EnclosingClass(AMap, D.Head, LowerCase(LastPart(AClassPath)), C) then
    Exit(MsgMovedSuffix(_('the declaration is not in the body of class %s',
      [AClassPath])));
  if not InList(C.Vis, PRIVATE_SECTIONS) then
  begin
    // Ohne Abschnittswort ein eigener Satz (de wie bisher 'unter "Vorgabe
    // ohne Abschnitt"') - kein uebersetztes Stueck als %s (Entscheid E29).
    if C.Vis = '' then
      Exit(_('the method is in the default section without a visibility '
        + 'keyword, not under private'));
    Exit(_('the method is under "%s", not under private', [C.Vis]));
  end;
  if (Before(AMap, C.NameTok).Low = ']') or (Before(AMap, D.Head).Low = ']') then
    Exit(_('attribute on the class or method - RTTI can find the method by '
      + 'name'));
  Decls := TRdxBlocks.FindMethodDecls(AMap, AClassPath, D.Name);
  if Length(Decls) <> 1 then
    Exit(MsgDeclsInClassesOfName(Length(Decls), D.Name));
  // Ein Include im Klassenrumpf kann eine Property mit 'read X' tragen -
  // der Detektor prueft nur Includes im implementation-Teil (Gate F).
  IncLine := IncludeInLines(AMap, C.ClassTok.Line,
    ClassEnd(AMap, C.ClassTok).Line);
  if IncLine > 0 then
    Exit(_('{$I} include in the class body (line %d) - the method can appear '
      + 'there (property accessor)', [IncLine]));
  Result := ForeignInterfaceReason(AMap, C.ClassTok, LowerCase(D.Name));
end;

// Die eine Implementierung der Methode, gelesen bis zu ihrem Ende. '' oder
// der Grund.
function MethodImplOf(AMap: TRdxCodeMap; const AClassPath: string;
  const D: TRdxRoutine; out R: TRdxRoutine): string;
var
  Heads : TArray<TRdxToken>;
begin
  R := Default(TRdxRoutine);
  Heads := TRdxBlocks.FindMethodImpls(AMap, AClassPath, D.Name);
  if Length(Heads) = 0 then
    Exit(_('no implementation of %s.%s in the file (include file? '
      + 'abstract?)', [AClassPath, D.Name]));
  if Length(Heads) > 1 then
    Exit(_('%d implementations of %s.%s - overload?',
      [Length(Heads), AClassPath, D.Name]));
  Result := TRdxBlocks.ReadRoutine(AMap, Heads[0], R);
  if Result <> '' then
    Result := _('implementation: %s', [Result]);
end;

// Jedes Vorkommen des Namens ausser Deklaration und Implementierung
// sperrt. '' oder der Grund.
function MethodHitsReason(AMap: TRdxCodeMap; const AScan: TRdxNameScan;
  const D, R: TRdxRoutine): string;
var
  H : TRdxToken;
begin
  Result := '';
  for H in AScan.Hits do
    if not (SameTok(H, D.NameTok) or TokInRange(H, R.Head, R.Last)) then
      Exit(HitReason(AMap, H, D.Name, 0));
end;

// SCA147: JPP-Prototyp, {$RTTI}, {$I} im implementation-Teil, Name in
// Literal/Direktive.
function MethodFactsReason(const F: TRdxFileFacts; const AName: string): string;
begin
  if F.Jpp > 0 then
    Result := _(R_JPP_PROTOTYPE, [F.Jpp])
  else if F.Rtti > 0 then
    Result := _('{$RTTI} in line %d - extended RTTI can call private methods '
      + 'by name', [F.Rtti])
  else if F.ImplInclude > 0 then
    Result := _(R_IMPL_INCLUDE, [F.ImplInclude])
  else
    Result := NameFactsReason(F, AName);
end;

// Der Plan fuer Deklaration D und Implementierung R. '' oder der Grund.
function PlanMethod(AMap: TRdxCodeMap; const D, R: TRdxRoutine;
  var APlan: TRdxRoutinePlan): string;
var
  Scan          : TRdxNameScan;
  DeclL, ImplL  : TRdxLines;
begin
  Scan := ScanName(AMap, LowerCase(D.Name));
  if (Scan.Impl.Low = '') or TokBefore(R.Head, Scan.Impl) then
    Exit(_('the implementation is not in the implementation section'));
  Result := MethodHitsReason(AMap, Scan, D, R);
  if Result = '' then
    Result := HeadLines(AMap, D, abDocOnly, DeclL);
  if Result = '' then
    Result := HeadLines(AMap, R, abComments, ImplL);
  if Result <> '' then Exit;
  TakeBlankLine(AMap, ImplL, DeclL.Bottom);
  Result := MethodFactsReason(FileFacts(AMap, LowerCase(D.Name),
    Scan.Impl.Line, ImplL, DeclL), D.Name);
  if Result = '' then
    Result := DirectiveBalance(AMap, DeclL);
  if Result = '' then
    Result := DirectiveBalance(AMap, ImplL);
  if (Result = '') and (DeclL.Bottom >= ImplL.Top) then
    Result := _('declaration and implementation overlap');
  if Result = '' then
    Result := MarkerLinesReason(AMap, DeclL);
  if Result = '' then
    Result := MarkerLinesReason(AMap, ImplL);
  if Result <> '' then Exit;
  AddEdit(APlan.Edits, LinesEdit(AMap, DeclL, SPAN_147));
  AddEdit(APlan.Edits, LinesEdit(AMap, ImplL, SPAN_147));
  // Includes vor implementation wie bei SCA164 (Gegen-Review R4-05): eines
  // ausserhalb des Klassenrumpfs kann eine Nachfahrenklasse mit 'property
  // P read X' tragen - private ist in der ganzen Unit sichtbar; nach dem
  // Loeschen E2003 im Include. Der Detektor liest sie nicht (Gate F nur
  // hinter implementation), die Includes im Klassenrumpf lehnt schon
  // MethodContextReason ab. Der Check der Tabelle liest sie neben der Unit
  // (IncludeReason): nennt eines den Namen oder fehlt es, keine Hilfe.
  APlan.Includes := IncludesUpTo(AMap, Scan.Impl.Line);
end;

{ ---- SCA164/SCA147: Include-Dateien vor implementation (die Kette liest
  uRdxBlocks.IncludeChainReason) ---- }

// SCA164/SCA147: nennt das Include AFile die Routine bzw. Methode AArg als
// Wort? '' oder der Grund (TRdxIncludeTest) - fuer beide Regeln: eine
// Deklaration im interface-Teil (nach dem Loeschen E2065), ein Aufruf oder
// ein Property-Accessor einer Nachfahrenklasse (nach dem Loeschen E2003;
// bis zur Nachpruefung der Charge B1-FD nannte der Text nur SCA164).
// Gesucht wird im ROHTEXT, mit Absicht anders als im Puffer (Kopf der Unit:
// "Kommentare zaehlen nicht"): im Include zaehlt jedes Wort, auch in einem
// Kommentar - eine Sperre zu viel, nie eine zu wenig - und in einem
// String-Literal (dort ist es wie im Puffer ein Aufruf per Name). AMap
// bleibt fuer diesen Test ungenutzt; die Form von TRdxIncludeTest teilen
// sich SCA164/SCA147 und SCA014 (Review Woche G05-20).
function NameInInclude(const AFile: string; ALines: TStrings;
  AMap: TRdxCodeMap; const AArg: string): string;
begin
  Result := '';
  if HasIdentWord(LowerCase(ALines.Text), LowerCase(AArg)) then
    Result := _('the include %s names %s - as a declaration (E2065 after the '
      + 'deletion), call or property accessor (E2003), and the quick fix does '
      + 'not see it', [AFile, AArg]);
end;

{ TRdxRoutineFixes }

class function TRdxRoutineFixes.IncludeReason(const AUnitFile: string;
  const AIncludes: TArray<string>; const AName: string): string;
var
  Check : TRdxIncludeCheck;
begin
  Check.Test := NameInInclude;
  Check.Arg := AName;
  Check.MissingFmt := _(R_INC_MISSING);
  Result := IncludeChainReason(AUnitFile, AIncludes, Check);
end;

class function TRdxRoutineFixes.InterfaceMemberReason(AMap: TRdxCodeMap;
  const AClass: TRdxToken; const ALowMethod: string): string;
begin
  Result := ForeignInterfaceReason(AMap, AClass, ALowMethod);
end;

class function TRdxRoutineFixes.UnitFileReason(const AUnitFile: string;
  AMap: TRdxCodeMap): string;
var
  T    : TRdxToken;
  Name : string;
begin
  Result := '';
  if AUnitFile = '' then Exit;
  T := NextToken(AMap, 1, 1);
  if T.Low <> 'unit' then Exit;
  Name := '';
  T := After(AMap, T);
  while T.IsWord do
  begin
    Name := Name + TokText(AMap, T);
    T := After(AMap, T);
    if T.Low <> '.' then Break;
    Name := Name + '.';
    T := After(AMap, T);
  end;
  if (Name <> '')
     and not SameText(Name, ChangeFileExt(ExtractFileName(AUnitFile), '')) then
    Result := _(R_UNIT_FILE, [Name, ExtractFileName(AUnitFile)]);
end;

class function TRdxRoutineFixes.UnusedRoutine(AMap: TRdxCodeMap;
  ALine: Integer; const AMessage: TRdxFindingText; out APlan: TRdxRoutinePlan;
  out AReason: string): Boolean;
var
  Head : TRdxToken;
  R    : TRdxRoutine;
begin
  APlan := Default(TRdxRoutinePlan);
  R := Default(TRdxRoutine);
  AMessage.Args.TryGet(FA_NAME, APlan.Name);
  if APlan.Name = '' then
    AReason := _('the message has no routine name')
  else
    AReason := HeadOn(AMap, ALine, APlan.Name, _('of the routine %s'), Head);
  if AReason = '' then
    AReason := TRdxBlocks.ReadRoutine(AMap, Head, R);
  if AReason = '' then
    AReason := FreeRoutineReason(R);
  if AReason = '' then
  begin
    APlan.Name := R.Name;
    AReason := PlanRoutine(AMap, R, APlan);
  end;
  if AReason <> '' then
    APlan.Edits := nil;
  Result := AReason = '';
end;

class function TRdxRoutineFixes.UnusedPrivateMethod(AMap: TRdxCodeMap;
  ALine: Integer; const AMessage: TRdxFindingText; out APlan: TRdxRoutinePlan;
  out AReason: string): Boolean;
var
  Full, ClassPath : string;
  Head            : TRdxToken;
  D, R            : TRdxRoutine;
begin
  APlan := Default(TRdxRoutinePlan);
  D := Default(TRdxRoutine);
  R := Default(TRdxRoutine);
  AMessage.Args.TryGet(FA_NAME, Full);
  ClassPath := Copy(Full, 1, LastDelimiter('.', Full) - 1);
  APlan.Name := LastPart(Full);
  if (ClassPath = '') or (APlan.Name = '') then
    AReason := _('the message has no class or method')
  else
    AReason := HeadOn(AMap, ALine, APlan.Name, _('of the method %s'), Head);
  if AReason = '' then
    AReason := TRdxBlocks.MethodDecl(AMap, Head, D);
  if AReason = '' then
    AReason := DispatchReason(D);
  if AReason = '' then
    AReason := MethodContextReason(AMap, D, ClassPath);
  if AReason = '' then
    AReason := MethodImplOf(AMap, ClassPath, D, R);
  if AReason = '' then
  begin
    APlan.Name := D.Name;
    AReason := PlanMethod(AMap, D, R, APlan);
  end;
  if AReason <> '' then
    APlan.Edits := nil;
  Result := AReason = '';
end;

class function TRdxRoutineFixes.FormNamesMethod(const AFormText,
  AName: string): Boolean;
begin
  Result := HasIdentWord(LowerCase(AFormText), LowerCase(AName));
end;

class function TRdxRoutineFixes.FormFileReason(const AUnitFile,
  AName: string): string;
var
  Ext, Form : string;
  SL        : TStringList;
begin
  Result := '';
  if AUnitFile = '' then Exit;
  for Ext in FORM_EXTENSIONS do
  begin
    Form := ChangeFileExt(AUnitFile, Ext);
    if not FileExists(Form) then Continue;
    SL := TStringList.Create;
    try
      // Oeffnen/Lesen (EStreamError: EFOpenError, EReadError) und die
      // Kodierung (EEncodingError) - alles andere ist kein Lesefehler.
      try
        SL.LoadFromFile(Form);
      except
        on E: EStreamError do
          Exit(_(R_FORM_UNREADABLE, [ExtractFileName(Form), E.Message]));
        on E: EEncodingError do
          Exit(_(R_FORM_UNREADABLE, [ExtractFileName(Form), E.Message]));
      end;
      if FormNamesMethod(SL.Text, AName) then
        Exit(_('the form file %s names %s - bound to an event by name',
          [ExtractFileName(Form), AName]));
    finally
      SL.Free;
    end;
  end;
end;

// dcc H2219: der Name der Klasse, in deren Rumpf der Kopf AHead auf Tiefe 1
// steht - der naechste Kopf 'Name [<..>] = [packed] class' mit Rumpf ueber
// AHead, fuer den EnclosingClass zutrifft; '' ohne.
function ClassNameAround(AMap: TRdxCodeMap; const AHead: TRdxToken): string;
var
  Li      : Integer;
  T, N, K : TRdxToken;
  C       : TRdxClassHead;
begin
  Result := '';
  for Li := AHead.Line downto 1 do
  begin
    T := NextToken(AMap, Li, 1);
    while (T.Low <> '') and (T.Line = Li) do
    begin
      if T.IsWord then
      begin
        N := After(AMap, T);
        if N.Low = '<' then
          N := AfterClose(AMap, N);
        if N.Low = '=' then
        begin
          K := After(AMap, N);
          if K.Low = 'packed' then
            K := After(AMap, K);
          if (K.Low = KW_CLASS) and TypeHasBody(AMap, K)
             and EnclosingClass(AMap, AHead, T.Low, C) then
            Exit(TokText(AMap, T));
        end;
      end;
      T := After(AMap, T);
    end;
  end;
end;

class function TRdxRoutineFixes.UnusedPrivateMethodAt(AMap: TRdxCodeMap;
  ALine: Integer; const AMethod: string; out APlan: TRdxRoutinePlan;
  out AReason: string): Boolean;
var
  Head : TRdxToken;
  Cls  : string;
  Msg  : TRdxFindingText;
begin
  APlan := Default(TRdxRoutinePlan);
  APlan.Name := AMethod;
  Result := False;
  if AMethod = '' then
    AReason := _('the message has no class or method')
  else
    AReason := HeadOn(AMap, ALine, AMethod, _('of the method %s'), Head);
  if AReason <> '' then Exit;
  Cls := ClassNameAround(AMap, Head);
  if Cls = '' then
  begin
    AReason := MsgMovedSuffix(_('the declaration of %s is not in the body of '
      + 'a class', [AMethod]));
    Exit;
  end;
  Msg := Default(TRdxFindingText);
  Msg.Args.Put(FA_NAME, Cls + '.' + AMethod);
  Result := UnusedPrivateMethod(AMap, ALine, Msg, APlan, AReason);
end;

class function TRdxRoutineFixes.DeleteMethodEdits(AMap: TRdxCodeMap;
  const D, R: TRdxRoutine; const ARole: string;
  var AEdits: TArray<TRdxEdit>): string;
var
  DeclL, ImplL : TRdxLines;
begin
  // Dieselben Bausteine in derselben Reihenfolge wie PlanMethod (SCA147),
  // nur ohne MethodHitsReason und MethodFactsReason.
  Result := HeadLines(AMap, D, abDocOnly, DeclL);
  if Result = '' then
    Result := HeadLines(AMap, R, abComments, ImplL);
  if Result <> '' then Exit;
  TakeBlankLine(AMap, ImplL, DeclL.Bottom);
  Result := DirectiveBalance(AMap, DeclL);
  if Result = '' then
    Result := DirectiveBalance(AMap, ImplL);
  if (Result = '') and (DeclL.Bottom >= ImplL.Top) then
    Result := _('declaration and implementation overlap');
  if Result = '' then
    Result := MarkerLinesReason(AMap, DeclL);
  if Result = '' then
    Result := MarkerLinesReason(AMap, ImplL);
  if Result <> '' then Exit;
  AddEdit(AEdits, LinesEdit(AMap, DeclL, ARole));
  AddEdit(AEdits, LinesEdit(AMap, ImplL, ARole));
end;

end.
