unit uRdxDccFixes;

// Editorhilfen zu Compiler-Meldungen (dcc Hnnnn/Wnnnn) - Stufen 4 und 5
// der Compiler-Meldungen (Todo_CompilerMeldungen_Editorhilfen_2026-12-16.md).
//
// EIGENER KANAL (Entscheid E3): eine Compiler-Meldung ist kein Fund. Sie
// kommt als uFindingActions.TCompilerMessageRef aus dem Speicher des
// IDE-Plugins (uCompilerMessageStore, Leser uIDECompilerMessages) und
// wird nie ein TLeakFinding - nichts hier legt einen an, nichts geht in
// Fundliste, SARIF, Baseline, HTML, Zaehlung oder Katalog.
//
// TABELLE: je Hilfe eine Zeile mit Nummer, Menuetext und Hinweis
// (DCC_NUMBERS, DCC_CAPTIONS, DCC_HINTS - parallele String-Arrays, damit
// tools/i18n_extract.py die msgids aus _(DCC_CAPTIONS[i]) liest; eine
// Nummer darf mehrere Zeilen haben, W1010). Eine weitere Hilfe ist eine
// Zeile mehr in den drei Arrays und ein Zweig in FixesFor.
//
//   H2443  "Inline-Funktion 'F' wurde nicht expandiert, weil Unit 'U' ..."
//          -> U am ANFANG der uses-Klausel des Abschnitts der Zeile
//             (Entscheid E9, TRdxPlacesRunner.PlanUsesAtStart). Steht U
//             schon in einer Klausel: keine Hilfe (die Meldung ist veraltet).
//             Die Zeile muss F NICHT nennen (s. ECHTE MELDUNGEN): die
//             Ersetzung haengt nur am Abschnitt, eine veraltete Zeile faengt
//             der Zeilenabgleich des Speichers (uCompilerMessageResolve).
//   H2164  "Variable 'X' wurde deklariert, aber in 'P' nicht verwendet"
//          -> der Planer der Fund-Hilfe SCA053 (TRdxCleanupFixes.
//             UnusedLocalVar) ueber einen Adapter (FA_NAME).
//   W1010  "Methode 'M' verbirgt virtuelle Methode vom Basistyp 'B'"
//          -> 'reintroduce' immer (bedeutungsgleich); 'override' nur, wenn
//             B in derselben Datei vor der Methode steht und dort eine
//             virtuelle Methode M derselben Form hat (TRdxDeclFixes.
//             HiddenVirtual) - sonst gar kein override-Eintrag.
//   W1035  "Rueckgabewert der Funktion 'F' koennte undefiniert sein"
//          -> 'Result := <Wert>;' als erste Anweisung (TRdxResultFixes.
//             ResultMaybeUndefined; Wert wie SCA121, Default(T) nur ohne
//             Spuren alter Compiler - D12/D13 koennen es).
//   W1000  "Symbol 'S' ist veraltet[: 'Text']"
//          -> Ersatz nur mit Beweis: (a) die RTL-Tabelle (TThread.Resume ->
//             Start, nur mit dem Beweis von SCA113, uRdxThreadResumeFix);
//             (b) nennt der Text 'use N' und stehen S und N als freie
//             Routinen gleicher Form im interface- und implementation-Teil
//             DIESER Datei, ohne dass N anderswo anders gebraucht wird, und
//             steht der Aufruf in keiner Methode und keinem with: S -> N.
//             Sonst nennt ein gesperrter Eintrag den Text (nur Hinweis).
//   H2219  "Das private-Symbol 'M' wurde deklariert, aber nie verwendet"
//          -> nur fuer Methoden: Deklaration und Rumpf loeschen mit allen
//             Sperren von SCA147 (TRdxRoutineFixes.UnusedPrivateMethodAt),
//             Formdatei und Includes von der Platte; Felder u. a.: nichts.
//   W1050  "WideChar in Set-Ausdruecken auf ByteChar verkuerzt"
//          -> 'C in [..]' -> 'CharInSet(C, [..])', System.SysUtils am
//             Anfang der Klausel, wenn sie fehlt (E9). Kein Argument noetig.
//   H2077  "Auf 'X' zugewiesener Wert wird niemals benutzt"
//          -> die Zeile 'X := <Literal>;' loeschen; rechts ein Aufruf oder
//             Bezeichner (Seiteneffekt moeglich): gesperrt mit Grund.
//   W1036  "Variable 'X' ist moeglicherweise nicht initialisiert worden"
//          -> 'X := <Wert>;' als erste Anweisung der Routine
//             (TRdxResultFixes.LocalMaybeUninitialized), gekennzeichnet.
//   W1057/W1058  "Implizite String-Umwandlung [mit Datenverlust] von 'A' zu
//          'B'" -> 'X := Y;' allein auf der Zeile: 'X := B(Y);' (nur die
//          eingebauten String-Typen).
//   E2003  "Undeklarierter Bezeichner 'X'" -> eigene Unit uRdxDccUnitFix
//          (dpcc-Wissensdienst, Stufe 1): die Units, die X deklarieren, aus
//          der Code Completion dpcc (uUnitKnowledge), je Kandidat "Unit in
//          uses aufnehmen" bzw. "vom implementation- ins interface-uses
//          verschieben". Keine Zeile in der Tabelle: ob es die Hilfe gibt,
//          haengt am Wissen (Handles/HasHelp = TUnitKnowledge.Available),
//          nicht an der Nummer allein; ohne dpcc wie vorher nichts.
//
// ECHTE MELDUNGEN (gemessen D13 Win32, deutsche IDE, 2026-12-17; Fixture
// mit allen Namensformen, Tests TTestRdxDccFixesDelphi.Real_*):
//   - Namen: dcc nennt Routinen qualifiziert ('TFoo.Bar', 'THintRec.Rec'),
//     bei generischen Typen mit Unit und Typparameter ('uX.TGen<T>.Bar',
//     'TFoo.Bar<T>', Basistyp 'TGen<Integer>'), Operatoren als
//     'TRec.&op_Implicit', anonyme Methoden als 'P.[0]', &-escapte Namen
//     OHNE '&' ('Type' fuer '&Type'). ShortName bildet daraus den Namen im
//     Quelltext; was nicht passt, bekommt keine Hilfe.
//   - H2443: bei einer Property der Zugriffer ('TFDParam.SetAsInteger' fuer
//     '.AsInteger := 1', 'TObj.GetItem' fuer 'O[2]'), bei for-in drei
//     Meldungen (GetEnumerator, MoveNext, GetCurrent) auf der for-Zeile.
//     Steht in der Routine ein {$I}, stimmt die ZEILE nicht: Aufrufe davor
//     ruecken um die Zeilenzahl der Include-Datei nach oben, ein Aufruf IN
//     der Include-Datei kommt in der .pas eine Zeile vor dem {$I}.
//   - H2077 auf Result nennt die Funktion ('TFoo.Bar'), nicht 'Result'.
//   - H2164 einer inline-Variable steht auf der Zeile des 'end' ihres
//     Blocks, nicht auf der Deklaration. W1035 steht auf dem 'end' der
//     Funktion.
//
// SPRACHE (Entscheid E5): Argumente nur aus deutschem oder englischem
// Meldungstext (TCompilerMessageRef.ArgsKnown). Sonst gibt es nur Hilfen,
// die kein Argument brauchen - W1050 und das Unterdruecken.
//
// UNTERDRUECKEN (Entscheid E7): '{$WARN <Bezeichner> OFF}' vor und
// '{$WARN <Bezeichner> DEFAULT}' nach der Zeile, nur im Kontextmenue
// (MenuOnly -> fakRefactor, nie in der Gluehbirne). Nur fuer Nummern, deren
// Bezeichner BELEGT ist (DCC_WARN_NUMBERS/DCC_WARN_IDENTS): jede Zeile ist
// im Handtest gemessen - die Fixture-Zeile mit der Meldung umschlossen,
// neu compiliert, die Meldung verschwand. DCCStrs.pas kennt nur die
// Bezeichner, keine Nummern; geratene Paare gehoeren nicht hierher.
//
// HERKUNFT (Entscheid E4): jeder Menuetext endet auf ' (dcc Hnnnn)'.
// Dieselbe Ersetzung von SCA und dcc zeigt das Menue nur einmal
// (uFindingActionMenu, TFindingAction.EditKey) - W1010 wie SCA149, W1035
// wie SCA121, H2219 wie SCA147, W1000/Resume wie SCA113.
//
// FPC-tauglich (Pruefstand reDelphix/tools/fpc-pruefstand/build.sh): nur
// SysUtils/Classes, uFindingActions, uSourcePlaces und reDelphix-Units ohne
// ToolsAPI - kein uRdxRecipeRunner, kein uRdxFixTable.

interface

uses
  System.SysUtils, System.Classes,
  uFindingActions,   // TCompilerMessageRef
  uSourcePlaces,     // TSourcePlaces (H2443, W1050)
  uRdxBufferMath;    // TRdxEdit

type
  // Eine Hilfe zu einer Compiler-Meldung. Enabled = False: Hint ist der
  // Grund. MenuOnly: nur im Kontextmenue (fakRefactor), nie in der Birne.
  // ChangesBehavior: Kennzeichnung '(aendert Verhalten)' (E2).
  TRdxDccFix = record
    Number          : string;
    Caption         : string;       // uebersetzt, mit ' (dcc Hnnnn)'
    Hint            : string;
    Enabled         : Boolean;
    MenuOnly        : Boolean;
    ChangesBehavior : Boolean;
    Edits           : TArray<TRdxEdit>;
  end;

  TRdxDccFixes = class
  public
    // Gibt es zu ANumber eine Hilfe (Tabelle oder $WARN-Bezeichner)?
    class function Handles(const ANumber: string): Boolean; static;
    // Gibt es zu ANumber eine HILFE aus der Tabelle (fakFix, Gluehbirne)?
    // Anders als Handles ohne das Unterdruecken ($WARN), das nur im
    // Kontextmenue steht (E7) - die Vorab-Frage der Birne "immer an".
    class function HasHelp(const ANumber: string): Boolean; static;
    // Braucht die Hilfe zu ANumber den geparsten Quelltext (TSourcePlaces)?
    class function NeedsPlaces(const ANumber: string): Boolean; static;
    // Braucht die Hilfe zu ANumber die Argumente der Meldung (E5)?
    class function NeedsArgs(const ANumber: string): Boolean; static;
    // Der belegte $WARN-Bezeichner zu ANumber, '' ohne Beleg.
    class function WarnIdentOf(const ANumber: string): string; static;
    // ' (dcc H2443)' - die Herkunft hinter jedem Menuetext (E4).
    class function OriginSuffix(const ANumber: string): string; static;

    // Die Hilfen zu AMsg in dieser Reihenfolge: die Tabellen-Hilfen (mit
    // Argumenten nur aus DE/EN, E5), dann das Unterdruecken (E7). APlaces
    // darf nil sein (dann gesperrt mit Grund, wo der Baum noetig ist);
    // ALines ist der Text der Datei, AMsg.Line die Zeile JETZT. Leer bei
    // veralteter Meldung (AMsg.Stale) - die meldet das Menue selbst.
    class function FixesFor(APlaces: TSourcePlaces; ALines: TStrings;
      const AMsg: TCompilerMessageRef): TArray<TRdxDccFix>; static;

    // H2443: AUnit am Anfang der uses-Klausel des Abschnitts von ALine.
    // False = keine Hilfe (Unit schon da, Argument kein Unit-Name);
    // True mit leerem AFix.Edits = gesperrt, AFix.Hint ist der Grund.
    class function PlanAddUnit(APlaces: TSourcePlaces; ALines: TStrings;
      ALine: Integer; const AFunc, AUnit: string;
      out AFix: TRdxDccFix): Boolean; static;
    // H2164: die Deklaration von AName in ALine entfernen (SCA053-Planer).
    class function PlanUnusedVar(ALines: TStrings; ALine: Integer;
      const AName: string; out AFix: TRdxDccFix): Boolean; static;
    // E7: ALine zwischen '{$WARN AIdent OFF}' und '{$WARN AIdent DEFAULT}'.
    // False mit AReason, wenn die Zeile das nicht vertraegt.
    class function SuppressEdit(ALines: TStrings; ALine: Integer;
      const AIdent: string; out AEdit: TRdxEdit;
      out AReason: string): Boolean; static;

    // W1000: der Ersatzname aus dem Text einer deprecated-Direktive ('use
    // NewRoutine', 'Use X instead', 'replaced by X'), '' ohne erkennbaren
    // Namen. Nur die Form, kein Beweis.
    class function ReplacementOf(const ADeprecation: string): string; static;

    // Der Name im Quelltext zu einem Namen, wie dcc ihn meldet: das letzte
    // Glied (Punkte in spitzen Klammern zaehlen nicht), ohne Typparameter
    // und ohne '&' - 'uX.TGen<T>.Bar' -> 'Bar', 'TFoo.Bar<T>' -> 'Bar',
    // 'TRec.&op_Implicit' -> 'op_Implicit', 'P.[0]' -> '[0]' (kein
    // Bezeichner: der Aufrufer gibt dann keine Hilfe).
    class function ShortName(const AName: string): string; static;
    // 'System.UITypes', 'UITypes' - nur Bezeichner mit Punkten dazwischen.
    class function IsUnitName(const AName: string): Boolean; static;
  end;

const
  // Die Tabelle (s. Kopf): Nummer, Menuetext, Hinweis - gleicher Index.
  DCC_ROW_HIGH = 12;
  DCC_NUMBERS: array[0..DCC_ROW_HIGH] of string = (
    'H2443',
    'H2164',
    'W1010',
    'W1010',
    'W1035',
    'W1000',
    'W1000',
    'H2219',
    'W1050',
    'H2077',
    'W1036',
    'W1057',
    'W1058');
  DCC_CAPTIONS: array[0..DCC_ROW_HIGH] of string = (
    'Add unit %s at the start of the uses clause',
    'Remove unused variable %s',
    'Add reintroduce to %s',
    'Add override to %s',
    'Initialize Result of %s at the start',
    'Replace deprecated %s by %s',
    'Deprecated %s: "%s"',
    'Remove unused private method %s',
    'Use CharInSet for "%s in [...]"',
    'Remove the assignment to %s',
    'Initialize %s at the start of the routine',
    'Convert explicitly with %s(...)',
    'Convert explicitly with %s(...)');
  DCC_HINTS: array[0..DCC_ROW_HIGH] of string = (
    'the compiler expands %s inline only with this unit in uses',
    'same meaning - the variable appears nowhere else',
    'same meaning - the method stays a new one beside %s.%s; only the '
      + 'warning goes',
    'calls through %s now reach this method - check that it should '
      + 'override',
    'inserts "Result := %s;" as the first statement - changes behavior only '
      + 'where Result was undefined',
    'same meaning - %s and %s are declared in this file with the same '
      + 'signature',
    'the deprecation text names no replacement that can be proven here - '
      + 'replace by hand',
    'same meaning - the compiler proved that nothing calls it',
    'CharInSet is False for characters above #255 - "in" reduced them to '
      + 'their low byte',
    'same meaning - the right side is a literal and the compiler proved '
      + 'that the value is never read',
    'inserts "%s := %s;" as the first statement - check whether the missing '
      + 'assignment is a bug',
    'same meaning - the cast does what the implicit conversion did',
    'same conversion - characters outside the code page are still lost; '
      + 'the cast only makes it visible');

  // E7: nur belegte Paare (s. Kopf) - Nummer und $WARN-Bezeichner.
  // Gemessen 2026-12-17, D13 Win32, Fixture tests/fixtures/dcc (Zweig
  // mess/dcc-msgview): die gemeldete Zeile zwischen OFF und DEFAULT, neu
  // compiliert - verschwunden: W1000@100, W1020@127+149, W1035@16 (uDccSub,
  // die Zeile 'end;' der Funktion), W1050@108, W1057@118, W1058@119.
  // NICHT verschwunden und darum NICHT hier: W1010 HIDDEN_VIRTUAL (Zeile
  // der Methode in der Klasse) und W1036 USE_BEFORE_DEF (Zeile des
  // Lesens) - der Compiler prueft sie offenbar ausserhalb der Zeile.
  // Nachmessung 2026-12-17 (Fixture aller Namensformen): W1000, W1050,
  // W1057 verschwinden auch in lokalen Routinen und anonymen Methoden;
  // W1035 dort NICHT (dcc prueft sie mit der Routine aussen herum) - das
  // Unterdruecken ist dort gesperrt (RetvalSuppressReason).
  // W1001-W1003 (library/platform/experimental) sind nicht gemessen.
  DCC_WARN_HIGH = 5;
  DCC_WARN_NUMBERS: array[0..DCC_WARN_HIGH] of string = (
    'W1000', 'W1020', 'W1035', 'W1050', 'W1057', 'W1058');
  DCC_WARN_IDENTS: array[0..DCC_WARN_HIGH] of string = (
    'SYMBOL_DEPRECATED', 'CONSTRUCTING_ABSTRACT', 'NO_RETVAL',
    'WIDECHAR_REDUCED', 'IMPLICIT_STRING_CAST', 'IMPLICIT_STRING_CAST_LOSS');

  // W1000 (a): belegte RTL-Paare - veraltetes Symbol, Ersatz. Je Paar ein
  // Planer mit Beweis in FixesFor; ohne Beweis keine Hilfe.
  //   Resume -> Start: TThread.Resume ist seit Delphi 2010 deprecated;
  //   bedeutungsgleich nur fuer einen angehalten erzeugten, nie gestarteten
  //   Thread (Recherche SCA113, uRdxThreadResumeFix).
  DCC_RTL_HIGH = 0;
  DCC_RTL_OLD: array[0..DCC_RTL_HIGH] of string = ('Resume');
  DCC_RTL_NEW: array[0..DCC_RTL_HIGH] of string = ('Start');

implementation

uses
  uFixArgs,             // FA_NAME (Adapter H2164, W1000/Resume, H2219)
  uRefactorInfo,        // TRefactorSpan.Make
  uRdxCodeMap,          // TRdxCodeMap, TRdxToken, TRdxFindingText
  uRdxBlocks,           // IsHeadNamed, HeadStart, InsideTypeBody, HeadBefore
  uRdxCleanupFixes,     // UnusedLocalVar (SCA053)
  uRdxDeclFixes,        // HiddenVirtual, HeadShape (W1010, W1000)
  uRdxResultFixes,      // ResultMaybeUndefined, LocalMaybeUninitialized
  uRdxRoutineFixes,     // UnusedPrivateMethodAt, FormFileReason (H2219)
  uRdxThreadResumeFix,  // ResumeToStart (W1000, SCA113)
  uRdxPaths,            // IsNetworkPath (H2219)
  uRdxPlacesRunner,     // PlanUsesAtStart (E9)
  uRdxDccUnitFix,       // E2003 (dpcc-Wissensdienst)
  uRdxText;             // _()

const
  CAP_SUPPRESS  = 'Suppress this warning on this line ({$WARN %s OFF})';
  HINT_SUPPRESS = 'wraps the line in {$WARN %s OFF} and {$WARN %s DEFAULT}';
  SPAN_ROLE     = 'dcc';
  // Die Zeilen der Tabelle (s. DCC_NUMBERS).
  ROW_H2443 = 0;  ROW_H2164 = 1;  ROW_REINTRODUCE = 2;  ROW_OVERRIDE = 3;
  ROW_W1035 = 4;  ROW_REPLACE = 5;  ROW_DEPRECATED = 6;  ROW_H2219 = 7;
  ROW_W1050 = 8;  ROW_H2077 = 9;  ROW_W1036 = 10;  ROW_W1057 = 11;
  ROW_W1058 = 12;
  // Woerter, die kein Operand sind (W1050, W1057/W1058).
  NOT_OPERAND: array[0..25] of string = ('if', 'not', 'and', 'or', 'xor',
    'while', 'until', 'then', 'do', 'else', 'in', 'is', 'as', 'div', 'mod',
    'shl', 'shr', 'for', 'to', 'downto', 'case', 'of', 'nil', 'inherited',
    'begin', 'end');
  // W1050: davor darf der linke Operand von 'in' beginnen - nichts, das
  // staerker bindet als 'in' ('not C in S' ist '(not C) in S').
  CHARINSET_BEFORE: array[0..5] of string = ('(', ',', 'if', 'while',
    'until', ':=');
  // W1050: dahinter endet der Ausdruck 'C in [..]' (ein Operator dahinter
  // gehoerte zur Menge: 'C in [..] + S').
  CHARINSET_AFTER: array[0..8] of string = (')', 'then', 'do', ';', ',',
    'else', 'end', 'until', 'of');
  // W1057/W1058: davor beginnt eine Anweisung.
  STMT_BEFORE: array[0..8] of string = (';', 'begin', 'then', 'else', 'do',
    'try', 'finally', 'except', 'repeat');
  // H2077: davor beginnt eine Anweisung einer Anweisungsliste - nach then/
  // else/do waere die Zeile der ganze Zweig.
  LIST_BEFORE: array[0..5] of string = (';', 'begin', 'try', 'finally',
    'except', 'repeat');
  // W1057/W1058: hinter einer Anweisung ohne ';'.
  STMT_AFTER: array[0..5] of string = (';', 'end', 'else', 'until',
    'except', 'finally');
  // W1057/W1058: die eingebauten String-Typen - nur in sie wird gecastet
  // (ein benannter Typ aus einer anderen Unit stuende evtl. nicht in uses).
  CAST_TYPES: array[0..6] of string = ('string', 'ansistring',
    'unicodestring', 'widestring', 'rawbytestring', 'utf8string',
    'shortstring');
  // W1000: Direktiven, die auch den Ersatz als veraltet o. a. markieren.
  WARN_DIRECTIVES: array[0..3] of string = ('deprecated', 'platform',
    'library', 'experimental');

function RowOf(const ANumber: string): Integer;
var
  i : Integer;
begin
  for i := 0 to DCC_ROW_HIGH do
    if SameText(DCC_NUMBERS[i], ANumber) then
      Exit(i);
  Result := -1;
end;

function LeadingBlanks(const S: string): string;
var
  i : Integer;
begin
  i := 1;
  while (i <= Length(S)) and CharInSet(S[i], [' ', #9]) do
    Inc(i);
  Result := Copy(S, 1, i - 1);
end;

// Ein Bezeichner ohne Punkt ('Paint', nicht 'TFoo.Paint').
function IsPlainIdent(const AName: string): Boolean;
begin
  Result := TRdxDccFixes.IsUnitName(AName) and (Pos('.', AName) = 0);
end;

// Steht AName auf ALine mit '&' davor ('&Type')? dcc meldet den Namen ohne
// '&' - die Planer suchen ihn als Wort und faenden das Schluesselwort.
function EscapedOnLine(ALines: TStrings; ALine: Integer;
  const AName: string): Boolean;
var
  Up, N : string;
  P, E  : Integer;
begin
  Result := False;
  if not Assigned(ALines) or (ALine < 1) or (ALine > ALines.Count)
     or (AName = '') then Exit;
  Up := UpperCase(ALines[ALine - 1]);
  N := '&' + UpperCase(AName);
  P := Pos(N, Up);
  while P > 0 do
  begin
    E := P + Length(N);
    if (E > Length(Up)) or not IsIdentChar(Up[E]) then
      Exit(True);
    P := Pos(N, Up, P + 1);
  end;
end;

// Grund fuer einen &-escapten Namen (s. EscapedOnLine).
function EscapedReason(ALine: Integer; const AName: string): string;
begin
  Result := _('%s stands as "&%s" on line %d - the quick fix does not '
    + 'rewrite escaped names; %s', [AName, AName, ALine, MsgByHand]);
end;

// Eine neue Hilfe zur Zeile ARow mit Menuetext aus AArgs (uebersetzt, mit
// Herkunft); gesperrt, bis der Planer sie freigibt.
function NewFix(ARow: Integer; const AArgs: array of const): TRdxDccFix;
begin
  Result := Default(TRdxDccFix);
  Result.Number  := DCC_NUMBERS[ARow];
  Result.Caption := _(DCC_CAPTIONS[ARow], AArgs)
    + TRdxDccFixes.OriginSuffix(Result.Number);
end;

// AFix freigeben mit den Ersetzungen AEdits und dem Hinweis AHint.
procedure Enable(var AFix: TRdxDccFix; const AEdits: array of TRdxEdit;
  const AHint: string);
var
  i : Integer;
begin
  AFix.Enabled := Length(AEdits) > 0;
  SetLength(AFix.Edits, Length(AEdits));
  for i := 0 to High(AEdits) do
    AFix.Edits[i] := AEdits[i];
  AFix.Hint    := AHint;
end;

// AFix gesperrt mit dem Grund AReason.
procedure Disable(var AFix: TRdxDccFix; const AReason: string);
begin
  AFix.Enabled := False;
  AFix.Edits   := nil;
  AFix.Hint    := AReason;
end;

// Die Code-Token der Zeile ALine (Strings und Kommentare sieht der
// Token-Leser nicht).
function LineTokens(AMap: TRdxCodeMap; ALine: Integer): TArray<TRdxToken>;
var
  T : TRdxToken;
begin
  Result := nil;
  T := NextToken(AMap, ALine, 1);
  while (T.Low <> '') and (T.Line = ALine) do
  begin
    AddToken(Result, T);
    T := After(AMap, T);
  end;
end;

// Der Text von Spalte AFrom bis vor ATo der Zeile ALine.
function TextBetween(AMap: TRdxCodeMap; ALine, AFrom, ATo: Integer): string;
begin
  Result := Copy(AMap.Raw(ALine), AFrom, ATo - AFrom);
end;

function IsOperandWord(const T: TRdxToken): Boolean;
begin
  Result := T.IsWord and not InList(T.Low, NOT_OPERAND);
end;

// Die oeffnende Klammer zur schliessenden AToks[AClose] (beide Klammer-
// arten gezaehlt, die eigene muss passen); -1 ohne.
function OpenerIndex(const AToks: TArray<TRdxToken>; AClose: Integer): Integer;
var
  i, Depth : Integer;
begin
  Depth := 0;
  for i := AClose downto 0 do
  begin
    if InList(AToks[i].Low, [')', ']']) then
      Inc(Depth)
    else if InList(AToks[i].Low, ['(', '[']) then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        if (AToks[i].Low = '(') = (AToks[AClose].Low = ')') then
          Exit(i);
        Exit(-1);
      end;
    end;
  end;
  Result := -1;
end;

// W1050: der Anfang des linken Operanden vor AToks[AIn] ('in') - ein
// Bezeichner mit Selektoren ('S[I]', 'A.B', 'P^', 'UpCase(C)') oder ein
// Ausdruck in Klammern; -1, wenn er anders aussieht.
function OperandStart(const AToks: TArray<TRdxToken>; AIn: Integer): Integer;
var
  j, o : Integer;
begin
  Result := -1;
  j := AIn - 1;
  while j >= 0 do
  begin
    if InList(AToks[j].Low, [')', ']']) then
    begin
      o := OpenerIndex(AToks, j);
      if o < 0 then Exit;
      if (o > 0) and IsOperandWord(AToks[o - 1]) then
        j := o - 1
      else if AToks[j].Low = ')' then
        Exit(o)
      else
        Exit;
    end
    else if AToks[j].Low = '^' then
      Dec(j)
    else if IsOperandWord(AToks[j]) then
    begin
      if (j >= 2) and (AToks[j - 1].Low = '.') then
        j := j - 2
      else
        Exit(j);
    end
    else
      Exit;
  end;
end;

// W1057/W1058: der Bezeichner mit Punkten ab AToks[AFrom] - der Index
// seines letzten Tokens, -1 ohne.
function DesignatorEnd(const AToks: TArray<TRdxToken>; AFrom: Integer): Integer;
var
  j : Integer;
begin
  Result := -1;
  j := AFrom;
  while (j <= High(AToks)) and IsOperandWord(AToks[j]) do
  begin
    Result := j;
    if (j + 2 <= High(AToks)) and (AToks[j + 1].Low = '.') then
      j := j + 2
    else
      Exit;
  end;
end;

{ ---- W1050 ---- }

// 'C in [..]' -> 'CharInSet(C, [..])' auf ALine; dazu System.SysUtils
// (E9), wenn sie fehlt. False = keine Hilfe (die Zeile hat nicht genau ein
// 'in [' oder der Operand ist nicht sicher abzugrenzen).
function PlanCharInSet(APlaces: TSourcePlaces; ALines: TStrings;
  ALine: Integer; out AFix: TRdxDccFix): Boolean;
var
  Map        : TRdxCodeMap;
  Toks       : TArray<TRdxToken>;
  i, k, s    : Integer;
  Close, Nx  : TRdxToken;
  Operand    : string;
  Edit       : TRdxEdit;
  Edits      : TArray<TRdxEdit>;
  Plan       : TRdxUsesPlan;
begin
  AFix := Default(TRdxDccFix);
  Edit := Default(TRdxEdit);
  Result := False;
  if not Assigned(ALines) or (ALine < 1) or (ALine > ALines.Count) then Exit;
  Map := TRdxCodeMap.Acquire(ALines);
  try
    Toks := LineTokens(Map, ALine);
    k := -1;
    for i := 0 to High(Toks) do
      if Toks[i].Low = 'in' then
      begin
        if k >= 0 then Exit;            // zwei 'in': welches meint dcc?
        k := i;
      end;
    if (k < 1) or (k = High(Toks)) or (Toks[k + 1].Low <> '[') then Exit;
    Close := MatchClose(Map, Toks[k + 1], 0);
    if Close.Low = '' then Exit;
    Nx := After(Map, Close);
    if not InList(Nx.Low, CHARINSET_AFTER) then Exit;
    s := OperandStart(Toks, k);
    if (s < 0) or not InList(Before(Map, Toks[s]).Low, CHARINSET_BEFORE) then
      Exit;
    if Map.HasComment(ALine, Toks[s].Col, Close.EndCol - 1) then Exit;
    Operand := TrimRight(TextBetween(Map, ALine, Toks[s].Col, Toks[k].Col));
    Result := True;
    AFix := NewFix(ROW_W1050, [Operand]);
    AFix.ChangesBehavior := True;
    Edit := Default(TRdxEdit);
    Edit.Span := TRefactorSpan.Make(SPAN_ROLE, ALine, Toks[s].Col, ALine,
      Close.EndCol);
    Edit.Expected := TextBetween(Map, ALine, Toks[s].Col, Close.EndCol);
    Edit.NewText := 'CharInSet(' + Operand + ', '
      + TextBetween(Map, ALine, Toks[k + 1].Col, Close.EndCol) + ')';
  finally
    TRdxCodeMap.Release(Map);
  end;
  Edits := nil;
  SetLength(Edits, 1);
  Edits[0] := Edit;
  if not Assigned(APlaces) or not APlaces.IsOpen then
  begin
    Disable(AFix, MsgNoFileOpen);
    Exit;
  end;
  Plan := TRdxPlacesRunner.PlanUsesAtStart(APlaces, 'System.SysUtils', ALine);
  if Plan.Needed and (Plan.Reason <> '') then
  begin
    Disable(AFix, TRdxPlacesRunner.UsesReason(Plan, 'System.SysUtils'));
    Exit;
  end;
  if Plan.Needed then
  begin
    SetLength(Edits, 2);
    Edits[1] := Plan.Edit;
  end;
  Enable(AFix, Edits, _(DCC_HINTS[ROW_W1050]));
end;

{ ---- W1057/W1058 ---- }

// 'X := Y;' allein auf ALine -> 'X := ATarget(Y);'. False = keine Hilfe.
function PlanStringCast(ALines: TStrings; ALine, ARow: Integer;
  const ATarget: string; out AFix: TRdxDccFix): Boolean;
var
  Map      : TRdxCodeMap;
  Toks     : TArray<TRdxToken>;
  e1, e2   : Integer;
  Last     : Integer;
  Rhs      : string;
  Edit     : TRdxEdit;
begin
  AFix := Default(TRdxDccFix);
  Edit := Default(TRdxEdit);
  Result := False;
  if not InList(LowerCase(ATarget), CAST_TYPES) then Exit;
  if not Assigned(ALines) or (ALine < 1) or (ALine > ALines.Count) then Exit;
  Map := TRdxCodeMap.Acquire(ALines);
  try
    Toks := LineTokens(Map, ALine);
    e1 := DesignatorEnd(Toks, 0);
    if (e1 < 0) or (e1 + 2 > High(Toks)) or (Toks[e1 + 1].Low <> ':=') then
      Exit;
    e2 := DesignatorEnd(Toks, e1 + 2);
    if e2 < 0 then Exit;
    // Die Anweisung endet auf der Zeile - mit ';' oder vor end/else ...
    Last := High(Toks);
    if not ((e2 = Last - 1) and (Toks[Last].Low = ';'))
       and ((e2 <> Last) or not InList(After(Map, Toks[e2]).Low, STMT_AFTER)) then
      Exit;
    if not InList(Before(Map, Toks[0]).Low, STMT_BEFORE) then Exit;
    if Map.HasComment(ALine, Toks[e1 + 2].Col, Toks[e2].EndCol - 1) then Exit;
    Rhs := TextBetween(Map, ALine, Toks[e1 + 2].Col, Toks[e2].EndCol);
    Edit := Default(TRdxEdit);
    Edit.Span := TRefactorSpan.Make(SPAN_ROLE, ALine, Toks[e1 + 2].Col, ALine,
      Toks[e2].EndCol);
    Edit.Expected := Rhs;
    Edit.NewText := ATarget + '(' + Rhs + ')';
  finally
    TRdxCodeMap.Release(Map);
  end;
  Result := True;
  AFix := NewFix(ARow, [ATarget]);
  Enable(AFix, [Edit], _(DCC_HINTS[ARow]));
end;

{ ---- H2077 ---- }

// Ist der Text zwischen AFrom und ATo (exklusiv) auf ALine ein Literal -
// Zahl (auch mit Vorzeichen), Zeichen, String, nil, True oder False?
function IsLiteralAt(AMap: TRdxCodeMap; ALine, AFrom, ATo: Integer): Boolean;
var
  S     : string;
  Col   : Integer;
  First : Integer;
  Stop  : Integer;
  Kind  : TRdxLiteralKind;
begin
  S := Trim(TextBetween(AMap, ALine, AFrom, ATo));
  if S = '' then Exit(False);
  if InList(LowerCase(S), ['nil', 'true', 'false']) then Exit(True);
  Col := AFrom;
  while (Col < ATo) and CharInSet(CharAt(AMap.Raw(ALine), Col), [' ', #9]) do
    Inc(Col);
  if CharInSet(S[1], ['-', '+']) then
  begin
    Inc(Col);
    while (Col < ATo) and CharInSet(CharAt(AMap.Raw(ALine), Col), [' ', #9]) do
      Inc(Col);
  end;
  Kind := LiteralContaining(AMap, ALine, Col, First, Stop);
  if Kind = lkNone then Exit(False);
  if (Kind <> lkNumber) and CharInSet(S[1], ['-', '+']) then Exit(False);
  Result := (First = Col)
    and (Trim(TextBetween(AMap, ALine, Stop, ATo)) = '');
end;

// 'AName := <Literal>;' allein auf ALine loeschen. False = keine Hilfe
// (die Zeile ist keine solche Zuweisung an AName). AName ist der Name wie
// gemeldet: '&X' steht als 'X' darin, Result als Name der Funktion.
function PlanDeadAssign(ALines: TStrings; ALine: Integer;
  const AName: string; out AFix: TRdxDccFix): Boolean;
var
  Map      : TRdxCodeMap;
  Toks     : TArray<TRdxToken>;
  Semi     : TRdxToken;
  R        : TRdxRoutine;
  T        : TRdxToken;
  Edit     : TRdxEdit;
  Reason   : string;
  Short    : string;
  First    : Integer;
  IsResult : Boolean;
begin
  AFix := Default(TRdxDccFix);
  Result := False;
  Short := TRdxDccFixes.ShortName(AName);
  if not IsPlainIdent(Short) then Exit;
  if not Assigned(ALines) or (ALine < 1) or (ALine > ALines.Count) then Exit;
  Reason := '';
  Map := TRdxCodeMap.Acquire(ALines);
  try
    Toks := LineTokens(Map, ALine);
    // dcc nennt bei Result die Funktion ('TFoo.Bar'), bei '&Type' den Namen
    // ohne '&' - beides auf der Zeile wiederfinden.
    First := 0;
    if (Length(Toks) > 1) and (Toks[0].Low = '&') then
      First := 1;
    IsResult := (First = 0) and (Length(Toks) > 0)
      and (Toks[0].Low = 'result');
    if Length(Toks) < First + 3 then Exit;
    // Ein Punkt-Name ausser bei Result (ein Feld 'TFoo.X'?): keine Hilfe.
    if not IsResult and (not SameIdent(Toks[First].Low, LowerCase(Short))
       or (Pos('.', AName) > 0)) then
      Exit;
    if Toks[First + 1].Low <> ':=' then Exit;
    Result := True;
    AFix := NewFix(ROW_H2077, [AName]);
    Semi := Toks[High(Toks)];
    if Semi.Low <> ';' then
      Reason := _('the assignment does not end with ";" on line %d - %s',
        [ALine, MsgByHand])
    else if not InList(Before(Map, Toks[0]).Low, LIST_BEFORE) then
      Reason := _('the assignment is the branch of "%s" - removing it would '
        + 'change the structure; %s', [Before(Map, Toks[0]).Low, MsgByHand])
    else if Map.HasComment(ALine, Toks[First + 1].EndCol, Semi.Col - 1)
       or not IsLiteralAt(Map, ALine, Toks[First + 1].EndCol, Semi.Col) then
      Reason := _('the right side is not a literal - a call can have side '
        + 'effects; %s', [MsgByHand])
    else if BeginBodyAround(Map, Toks[0], R) <> rbfFound then
      Reason := _('the assignment does not stand in the body of a routine')
    else if IsResult and not SameIdent(LowerCase(LastPart(R.Name)),
       LowerCase(Short)) then
      Reason := _('line %d assigns Result of %s, the message names %s - '
        + 'compile again', [ALine, R.Name, AName])
    else if DirectiveInLines(Map, R.Head.Line, R.EndTok.Line) then
      Reason := _('compiler directive in %s - an inactive branch can read %s; '
        + '%s', [R.Name, AName, MsgByHand])
    else
    begin
      T := After(Map, R.HeaderEnd);
      while (T.Low <> '') and not SameTok(T, R.Body) do
      begin
        if T.Low = 'absolute' then
        begin
          Reason := _('"absolute" in the declarations of %s - an alias can '
            + 'read %s; %s', [R.Name, AName, MsgByHand]);
          Break;
        end;
        T := After(Map, T);
      end;
    end;
    if Reason = '' then
      Reason := WholeLinesEdit(Map, ALine, ALine, SPAN_ROLE, Edit);
  finally
    TRdxCodeMap.Release(Map);
  end;
  if Reason <> '' then
    Disable(AFix, Reason)
  else
    Enable(AFix, [Edit], _(DCC_HINTS[ROW_H2077]));
end;

{ ---- W1010 ---- }

// W1010: 'reintroduce' (immer, gesperrt mit Grund) bzw. 'override' (nur
// bewiesen - sonst False, kein Eintrag).
function PlanHiddenVirtual(ALines: TStrings; ALine, ARow: Integer;
  const AMethod, ABase: string; out AFix: TRdxDccFix): Boolean;
var
  Map       : TRdxCodeMap;
  Edit      : TRdxEdit;
  Reason    : string;
  Directive : string;
  Ok        : Boolean;
begin
  AFix := Default(TRdxDccFix);
  Result := False;
  if not IsPlainIdent(AMethod) then Exit;
  // Generische Basis ('TGen<Integer>'): override nur mit Beweis, und der
  // vergliche die Form gegen TGen<T> - kein Eintrag; reintroduce bleibt.
  if (ARow = ROW_OVERRIDE) and (Pos('<', ABase) > 0) then Exit;
  if ARow = ROW_OVERRIDE then
    Directive := DIRECTIVE_OVERRIDE
  else
    Directive := DIRECTIVE_REINTRODUCE;
  AFix := NewFix(ARow, [AMethod]);
  AFix.ChangesBehavior := ARow = ROW_OVERRIDE;
  if not Assigned(ALines) then
  begin
    Disable(AFix, MsgNoFileOpen);
    Exit(ARow <> ROW_OVERRIDE);
  end;
  Map := TRdxCodeMap.Acquire(ALines);
  try
    Ok := TRdxDeclFixes.HiddenVirtual(Map, ALine, AMethod,
      TRdxDccFixes.ShortName(ABase), Directive, Edit, Reason);
  finally
    TRdxCodeMap.Release(Map);
  end;
  if Ok then
  begin
    if ARow = ROW_OVERRIDE then
      Enable(AFix, [Edit], _(DCC_HINTS[ARow], [ABase]))
    else
      Enable(AFix, [Edit], _(DCC_HINTS[ARow], [ABase, AMethod]));
    Exit(True);
  end;
  Disable(AFix, Reason);
  Result := ARow <> ROW_OVERRIDE;
end;

{ ---- W1035 / W1036 ---- }

// W1035 (AName = die Funktion, wie gemeldet: 'TFoo.Bar', 'uX.TGen<T>.Bar')
// bzw. W1036 (AName = die Variable): die erste Anweisung der Routine.
function PlanInitAtStart(ALines: TStrings; ALine, ARow: Integer;
  const AName: string; out AFix: TRdxDccFix): Boolean;
var
  Map    : TRdxCodeMap;
  Plan   : TRdxResultPlan;
  Reason : string;
  Ok     : Boolean;
  Short  : string;
begin
  AFix := Default(TRdxDccFix);
  // W1035: der Planer prueft den letzten Namen gegen die Routine um das
  // 'end' der Zeile; eine anonyme Methode ('P.[0]') hat keinen.
  if ARow = ROW_W1035 then
    Short := TRdxDccFixes.ShortName(AName)
  else
    Short := AName;
  Result := IsPlainIdent(Short);
  if not Result then Exit;
  AFix := NewFix(ARow, [AName]);
  AFix.ChangesBehavior := True;
  if not Assigned(ALines) then
  begin
    Disable(AFix, MsgNoFileOpen);
    Exit;
  end;
  if (ARow = ROW_W1036) and EscapedOnLine(ALines, ALine, AName) then
  begin
    Disable(AFix, EscapedReason(ALine, AName));
    Exit;
  end;
  Map := TRdxCodeMap.Acquire(ALines);
  try
    if ARow = ROW_W1035 then
      Ok := TRdxResultFixes.ResultMaybeUndefined(Map, ALine, Short, Plan,
        Reason)
    else
      Ok := TRdxResultFixes.LocalMaybeUninitialized(Map, ALine, AName, Plan,
        Reason);
  finally
    TRdxCodeMap.Release(Map);
  end;
  if not Ok then
    Disable(AFix, Reason)
  else if ARow = ROW_W1035 then
    Enable(AFix, Plan.Edits, _(DCC_HINTS[ARow], [Plan.Name]))
  else
    Enable(AFix, Plan.Edits, _(DCC_HINTS[ARow], [AName, Plan.Name]));
end;

// W1035 (E7): wirkt '{$WARN NO_RETVAL OFF}' vor dem 'end' auf ALine? Nur
// bei einer Routine auf Unit-Ebene (auch Methode) - vor dem 'end' einer
// lokalen Routine oder anonymen Methode nicht (gemessen, s. DCC_WARN_*).
// AFunc ist der Name wie gemeldet ('' ohne Argumente). '' oder der Grund.
function RetvalSuppressReason(ALines: TStrings; ALine: Integer;
  const AFunc: string): string;
var
  Map   : TRdxCodeMap;
  T     : TRdxToken;
  S     : TRdxHeadStep;
  Found : Boolean;
  Own   : string;
begin
  if (AFunc <> '') and not IsPlainIdent(TRdxDccFixes.ShortName(AFunc)) then
    Exit(_('%s is an anonymous method - the compiler checks it together with '
      + 'the routine around it, {$WARN} around this line has no effect',
      [AFunc]));
  Result := '';
  Found := False;
  Own := '';
  Map := TRdxCodeMap.Acquire(ALines);
  try
    T := Default(TRdxToken);
    T.Line := ALine + 1;
    T.Col := 1;
    while TRdxBlocks.HeadBefore(Map, T, UNIT_BOUNDS, S) do
    begin
      if S.Stop then Break;
      if S.Reason <> '' then
        Exit(_('routine in line %d: %s', [S.Tok.Line, S.Reason]));
      if S.Routine.Body.Low = '' then Continue;
      if not Found then
      begin
        if S.Routine.EndTok.Line = ALine then
        begin
          Found := True;
          Own := S.Routine.Name;
        end
        else if (S.Routine.Body.Line <= ALine)
           and (ALine <= S.Routine.EndTok.Line) then
          Exit(_('line %d ends no routine of its own (an anonymous method in '
            + '%s?) - {$WARN} around this line has no effect',
            [ALine, S.Routine.Name]));
      end
      // Lokale Routinen stehen zwischen Kopf und begin der aeusseren.
      else if (S.Tok.Line < ALine) and (ALine < S.Routine.EndTok.Line) then
        Exit(_('%s is a local routine of %s - the compiler checks it together '
          + 'with %s, {$WARN} around this line has no effect',
          [Own, S.Routine.Name, S.Routine.Name]));
      // Kopf in Spalte 1: Unit-Ebene (Konvention wie CallScopeReason).
      if Found and (S.Tok.Col = 1) then Exit;
    end;
  finally
    TRdxCodeMap.Release(Map);
  end;
  if not Found then
    Result := _('line %d ends no routine - compile again', [ALine]);
end;

{ ---- H2219 ---- }

// Steht auf ALine ein Routinenkopf mit dem Namen AName?
function HeadNamedOnLine(AMap: TRdxCodeMap; ALine: Integer;
  const AName: string): Boolean;
var
  Toks : TArray<TRdxToken>;
  T    : TRdxToken;
begin
  Toks := LineTokens(AMap, ALine);
  for T in Toks do
    if IsHeadNamed(AMap, T, LowerCase(AName)) then
      Exit(True);
  Result := False;
end;

// H2219: nur Methoden (Felder, Konstanten, Typen, Properties: False).
function PlanUnusedPrivate(ALines: TStrings; ALine: Integer;
  const AFileName, AMethod: string; out AFix: TRdxDccFix): Boolean;
var
  Map    : TRdxCodeMap;
  Plan   : TRdxRoutinePlan;
  Reason : string;
  Ok     : Boolean;
begin
  AFix := Default(TRdxDccFix);
  Result := False;
  if not IsPlainIdent(AMethod) or not Assigned(ALines) then Exit;
  Map := TRdxCodeMap.Acquire(ALines);
  try
    if not HeadNamedOnLine(Map, ALine, AMethod) then Exit;
    Ok := TRdxRoutineFixes.UnusedPrivateMethodAt(Map, ALine, AMethod, Plan,
      Reason);
  finally
    TRdxCodeMap.Release(Map);
  end;
  Result := True;
  AFix := NewFix(ROW_H2219, [AMethod]);
  // Was nur die Platte weiss (wie SCA147 in uRdxFixTable): Formdatei und
  // Includes - auf einem Netzpfad liest die Hilfe im Hauptthread nichts.
  if Ok and IsNetworkPath(AFileName) then
  begin
    Ok := False;
    Reason := _('network path - the quick fix reads no form or include files '
      + 'there; %s', [MsgByHand]);
  end;
  if Ok then
  begin
    Reason := TRdxRoutineFixes.FormFileReason(AFileName, AMethod);
    if Reason = '' then
      Reason := TRdxRoutineFixes.IncludeReason(AFileName, Plan.Includes,
        AMethod);
    Ok := Reason = '';
  end;
  if Ok then
    Enable(AFix, Plan.Edits, _(DCC_HINTS[ROW_H2219]))
  else
    Disable(AFix, Reason);
end;

{ ---- W1000 ---- }

// Die Koepfe freier Routinen mit dem Namen ALow (klein) in der Datei - je
// der Kopfanfang; ein Kopf 'procedure ALow.X' (Klasse ALow) zaehlt nicht.
function FreeHeadsOf(AMap: TRdxCodeMap; const ALow: string): TArray<TRdxToken>;
var
  T : TRdxToken;
begin
  Result := nil;
  T := NextToken(AMap, 1, 1);
  while T.Low <> '' do
  begin
    if IsHeadNamed(AMap, T, ALow) and (After(AMap, After(AMap, T)).Low <> '.') then
      AddToken(Result, HeadStart(AMap, T));
    T := After(AMap, T);
  end;
end;

// Das Token 'implementation' der Unit; Low = '' ohne.
function ImplementationTok(AMap: TRdxCodeMap): TRdxToken;
begin
  Result := NextToken(AMap, 1, 1);
  while (Result.Low <> '') and (Result.Low <> 'implementation') do
    Result := After(AMap, Result);
end;

// W1000 (b): ANAme steht als freie Routine genau zweimal in der Datei -
// Deklaration im interface-, Rumpf im implementation-Teil, beide gleicher
// Form; AShape/ADirs von der Deklaration. '' oder der Grund.
function FreePairReason(AMap: TRdxCodeMap; const AName: string;
  const AImpl: TRdxToken; out AShape: string;
  out ADirs: TArray<string>): string;
var
  Heads  : TArray<TRdxToken>;
  H      : TRdxToken;
  Sig    : TRdxSignature;
  Shape  : string;
  Dirs   : TArray<string>;
  Reason : string;
  First  : Boolean;
begin
  AShape := '';
  ADirs := nil;
  Heads := FreeHeadsOf(AMap, LowerCase(AName));
  if (Length(Heads) <> 2) or not TokBefore(Heads[0], AImpl)
     or TokBefore(Heads[1], AImpl) then
    Exit(_('%s is not declared once in the interface and implemented once in '
      + 'this file (%d headers) - the signature cannot be compared here',
      [AName, Length(Heads)]));
  First := True;
  for H in Heads do
  begin
    if InsideTypeBody(AMap, H) then
      Exit(_('%s is a method here - only free routines are compared', [AName]));
    if not TRdxDeclFixes.HeadShape(AMap, H.Line, Sig, Shape, Dirs, Reason) then
      Exit(Reason);
    if not SameText(Sig.Name, AName) then
      Exit(_('header of %s in line %d not readable', [AName, H.Line]));
    if First then
    begin
      AShape := Shape;
      ADirs := Dirs;
      First := False;
    end
    else if Shape <> AShape then
      Exit(_('declaration and implementation of %s differ in form', [AName]));
  end;
  Result := '';
end;

// W1000 (b): wird ANew in der Datei auch anders gebraucht als als Kopf
// oder Aufruf ('X.ANew', 'ANew: T', 'ANew = ..')? '' oder der Grund.
function OtherUseReason(AMap: TRdxCodeMap; const ANew: string): string;
var
  T, P : TRdxToken;
  Low  : string;
begin
  Result := '';
  Low := LowerCase(ANew);
  T := NextToken(AMap, 1, 1);
  while T.Low <> '' do
  begin
    if SameIdent(T.Low, Low) then
    begin
      P := Before(AMap, T);
      if not IsRoutineHead(AMap, P)
         and ((P.Low = '.') or InList(After(AMap, T).Low, [':', '='])) then
        Exit(_('%s also names something else in line %d - the name can mean '
          + 'another symbol at the call; %s', [ANew, T.Line, MsgByHand]));
    end;
    T := After(AMap, T);
  end;
end;

// W1000 (b): steht der Aufruf ACall in einer Methode (Member der Klasse
// oder ihrer Vorfahren aus anderen Units koennten den neuen Namen fangen)
// oder in einem with? '' oder der Grund.
function CallScopeReason(AMap: TRdxCodeMap; const ACall: TRdxToken): string;
var
  T, W : TRdxToken;
  S    : TRdxHeadStep;
begin
  Result := '';
  T := ACall;
  while TRdxBlocks.HeadBefore(AMap, T, UNIT_BOUNDS, S) do
  begin
    if S.Stop then Exit;
    if S.Reason <> '' then
      Exit(_('routine in line %d: %s', [S.Tok.Line, S.Reason]));
    if (S.Routine.Body.Low = '') or not TokBefore(S.Routine.Body, ACall)
       or not TokBefore(ACall, S.Routine.EndTok) then
      Continue;
    if Length(S.Routine.Parts) > 1 then
      Exit(_('the call stands in the method %s - a member of the class or '
        + 'its ancestors can carry the new name; %s', [S.Routine.Name,
        MsgByHand]));
    W := After(AMap, S.Routine.Body);
    while (W.Low <> '') and TokBefore(W, ACall) do
    begin
      if W.Low = 'with' then
        Exit(_('"with" in line %d before the call - the new name can mean a '
          + 'member; %s', [W.Line, MsgByHand]));
      W := After(AMap, W);
    end;
    // Kopf in Spalte 1: Routine auf Unit-Ebene (Konvention wie
    // uRdxTypeProof) - weiter aussen umfasst nichts mehr den Aufruf. Ohne
    // diesen Halt liefe die Suche in Klassenruempfe davor, deren Koepfe
    // ReadRoutine nicht liest (Handtest D13 2026-12-17).
    if S.Tok.Col = 1 then Exit;
  end;
end;

// W1000 (b): der Beweis fuer AOld -> ANew auf ALine (s. Kopf). '' mit
// AEdit oder der Grund.
function SameFileReplaceReason(AMap: TRdxCodeMap; ALine: Integer;
  const AOld, ANew: string; out AEdit: TRdxEdit): string;
var
  Toks                   : TArray<TRdxToken>;
  T, Call, Impl          : TRdxToken;
  Hits                   : Integer;
  OldShape, NewShape     : string;
  OldDirs, NewDirs       : TArray<string>;
  D                      : string;
begin
  AEdit := Default(TRdxEdit);
  Hits := 0;
  Call := Default(TRdxToken);
  Toks := LineTokens(AMap, ALine);
  for T in Toks do
    if SameIdent(T.Low, LowerCase(AOld)) then
    begin
      Inc(Hits);
      Call := T;
    end;
  if Hits <> 1 then
    Exit(_('line %d does not name %s exactly once', [ALine, AOld]));
  if (Before(AMap, Call).Low = '.') or IsRoutineHead(AMap, Before(AMap, Call)) then
    Exit(_('%s on line %d is no plain call', [AOld, ALine]));
  if After(AMap, Call).Low = ':=' then
    Exit(_('%s on line %d is assigned, not called', [AOld, ALine]));
  Impl := ImplementationTok(AMap);
  if Impl.Low = '' then
    Exit(_('no implementation section - the file is no unit'));
  Result := FreePairReason(AMap, AOld, Impl, OldShape, OldDirs);
  if Result = '' then
    Result := FreePairReason(AMap, ANew, Impl, NewShape, NewDirs);
  if Result <> '' then Exit;
  if not InList('deprecated', OldDirs) then
    Exit(_('the declaration of %s in this file is not deprecated - the '
      + 'message means another %s', [AOld, AOld]));
  for D in NewDirs do
    if InList(D, WARN_DIRECTIVES) then
      Exit(_('%s is %s itself', [ANew, D]));
  if OldShape <> NewShape then
    Exit(_('%s and %s differ in form (parameters, return type or calling '
      + 'convention) - %s', [AOld, ANew, MsgByHand]));
  Result := OtherUseReason(AMap, ANew);
  if Result = '' then
    Result := CallScopeReason(AMap, Call);
  if Result <> '' then Exit;
  AEdit.Span := TRefactorSpan.Make(SPAN_ROLE, Call.Line, Call.Col, Call.Line,
    Call.EndCol);
  AEdit.Expected := TokText(AMap, Call);
  AEdit.NewText := ANew;
end;

// W1000 (a): 'X.Resume' auf ALine -> 'X.Start' mit dem Beweis von SCA113.
function PlanRtlResume(AMap: TRdxCodeMap; ALine: Integer;
  out AEdit: TRdxEdit; out AReason: string): Boolean;
var
  Toks : TArray<TRdxToken>;
  i, n : Integer;
  Recv : string;
  Msg  : TRdxFindingText;
begin
  AEdit := Default(TRdxEdit);
  n := 0;
  Recv := '';
  Toks := LineTokens(AMap, ALine);
  for i := 2 to High(Toks) do
    if (Toks[i].Low = 'resume') and (Toks[i - 1].Low = '.')
       and Toks[i - 2].IsWord then
    begin
      Inc(n);
      Recv := TokText(AMap, Toks[i - 2]);
    end;
  if n <> 1 then
  begin
    AReason := _('line %d does not call "X.Resume" exactly once', [ALine]);
    Exit(False);
  end;
  Msg := Default(TRdxFindingText);
  Msg.Args.Put(FA_NAME, Recv);
  Result := TRdxThreadResumeFix.ResumeToStart(AMap, ALine, Msg, AEdit, AReason);
end;

// W1000: Ersatz nach (a) Tabelle bzw. (b) Text der Direktive; sonst ein
// gesperrter Eintrag mit dem Text (nur Hinweis). False = keine Hilfe (kein
// Paar, kein Text).
function PlanDeprecated(ALines: TStrings; ALine: Integer;
  const AOld, AText: string; out AFix: TRdxDccFix): Boolean;
var
  Map    : TRdxCodeMap;
  i      : Integer;
  NewN   : string;
  Edit   : TRdxEdit;
  Reason : string;
  Rtl    : Boolean;
  Ok     : Boolean;
begin
  AFix := Default(TRdxDccFix);
  Result := False;
  if not IsPlainIdent(AOld) then Exit;
  NewN := '';
  Rtl := False;
  for i := 0 to DCC_RTL_HIGH do
    if SameText(DCC_RTL_OLD[i], AOld) then
    begin
      NewN := DCC_RTL_NEW[i];
      Rtl := True;
    end;
  if NewN = '' then
    NewN := TRdxDccFixes.ReplacementOf(AText);
  if NewN = '' then
  begin
    if Trim(AText) = '' then Exit;
    // Nur Hinweis: der Text der Direktive, gesperrt.
    Result := True;
    AFix := NewFix(ROW_DEPRECATED, [AOld, AText]);
    Disable(AFix, _(DCC_HINTS[ROW_DEPRECATED]));
    Exit;
  end;
  Result := True;
  AFix := NewFix(ROW_REPLACE, [AOld, NewN]);
  if not Assigned(ALines) or (ALine < 1) or (ALine > ALines.Count) then
  begin
    Disable(AFix, MsgNoFileOpen);
    Exit;
  end;
  if not IsPlainIdent(NewN) then
  begin
    Disable(AFix, _(DCC_HINTS[ROW_DEPRECATED]));
    Exit;
  end;
  Map := TRdxCodeMap.Acquire(ALines);
  try
    if Rtl then
      Ok := PlanRtlResume(Map, ALine, Edit, Reason)
    else
    begin
      Reason := SameFileReplaceReason(Map, ALine, AOld, NewN, Edit);
      Ok := Reason = '';
    end;
  finally
    TRdxCodeMap.Release(Map);
  end;
  if Ok and Rtl then
    Enable(AFix, [Edit], _('same meaning - the thread was created suspended '
      + 'and is started here for the first time (as SCA113)'))
  else if Ok then
    Enable(AFix, [Edit], _(DCC_HINTS[ROW_REPLACE], [AOld, NewN]))
  else
    Disable(AFix, Reason);
end;

{ TRdxDccFixes }

class function TRdxDccFixes.Handles(const ANumber: string): Boolean;
begin
  if SameText(ANumber, E2003_NUMBER) then
    Exit(TRdxDccUnitFix.Offered);
  Result := (RowOf(ANumber) >= 0) or (WarnIdentOf(ANumber) <> '');
end;

class function TRdxDccFixes.HasHelp(const ANumber: string): Boolean;
begin
  // E2003 (E4): Lampe an jeder E2003-Zeile, sobald dpcc verfuegbar ist.
  if SameText(ANumber, E2003_NUMBER) then
    Exit(TRdxDccUnitFix.Offered);
  Result := RowOf(ANumber) >= 0;
end;

class function TRdxDccFixes.NeedsPlaces(const ANumber: string): Boolean;
begin
  Result := SameText(ANumber, 'H2443') or SameText(ANumber, 'W1050')
    or SameText(ANumber, E2003_NUMBER);
end;

class function TRdxDccFixes.NeedsArgs(const ANumber: string): Boolean;
begin
  Result := (RowOf(ANumber) >= 0) and not SameText(ANumber, 'W1050');
end;

class function TRdxDccFixes.WarnIdentOf(const ANumber: string): string;
var
  i : Integer;
begin
  for i := 0 to DCC_WARN_HIGH do
    if SameText(DCC_WARN_NUMBERS[i], ANumber) then
      Exit(DCC_WARN_IDENTS[i]);
  Result := '';
end;

class function TRdxDccFixes.OriginSuffix(const ANumber: string): string;
begin
  Result := ' (dcc ' + UpperCase(ANumber) + ')';
end;

class function TRdxDccFixes.IsUnitName(const AName: string): Boolean;
var
  i     : Integer;
  Start : Boolean;
begin
  Result := False;
  if AName = '' then Exit;
  Start := True;
  for i := 1 to Length(AName) do
    if AName[i] = '.' then
    begin
      if Start then Exit;   // '..' oder Punkt am Anfang
      Start := True;
    end
    else if Start then
    begin
      if not IsIdentStart(AName[i]) then Exit;
      Start := False;
    end
    else if not IsIdentChar(AName[i]) then
      Exit;
  Result := not Start;      // kein Punkt am Ende
end;

class function TRdxDccFixes.ShortName(const AName: string): string;
var
  i, Depth, Cut : Integer;
begin
  // Das letzte '.' ausserhalb spitzer Klammern ('TArray.Sort<System.Integer>').
  Depth := 0;
  Cut := 0;
  for i := 1 to Length(AName) do
    case AName[i] of
      '<': Inc(Depth);
      '>': if Depth > 0 then Dec(Depth);
      '.': if Depth = 0 then Cut := i;
    end;
  Result := Copy(AName, Cut + 1, MaxInt);
  i := Pos('<', Result);
  if i > 0 then
    Result := Copy(Result, 1, i - 1);
  if (Result <> '') and (Result[1] = '&') then
    Delete(Result, 1, 1);
end;

class function TRdxDccFixes.ReplacementOf(const ADeprecation: string): string;
var
  Words : TArray<string>;
  S, W  : string;
  i     : Integer;
begin
  Result := '';
  // Die Woerter (Leerraum trennt), Satzzeichen am Ende ab.
  S := Trim(ADeprecation);
  while (S <> '') and CharInSet(S[Length(S)], ['.', '!', ';']) do
    Delete(S, Length(S), 1);
  Words := nil;
  W := '';
  for i := 1 to Length(S) + 1 do
    if (i > Length(S)) or CharInSet(S[i], [' ', #9]) then
    begin
      if W <> '' then
      begin
        SetLength(Words, Length(Words) + 1);
        Words[High(Words)] := W;
      end;
      W := '';
    end
    else
      W := W + S[i];
  // 'use X', 'use X instead', 'replaced by X', 'superseded by X'.
  if (Length(Words) = 2) and SameText(Words[0], 'use') then
    Result := Words[1]
  else if (Length(Words) = 3) and SameText(Words[0], 'use')
     and SameText(Words[2], 'instead') then
    Result := Words[1]
  else if (Length(Words) = 3) and SameText(Words[1], 'by')
     and (SameText(Words[0], 'replaced') or SameText(Words[0], 'superseded')) then
    Result := Words[2];
  // 'NewRoutine()' -> 'NewRoutine'; alles andere bleibt, wie es ist (der
  // Planer prueft, ob es ein Bezeichner ist).
  if (Length(Result) > 2) and (Copy(Result, Length(Result) - 1, 2) = '()') then
    Delete(Result, Length(Result) - 1, 2);
end;

class function TRdxDccFixes.PlanAddUnit(APlaces: TSourcePlaces;
  ALines: TStrings; ALine: Integer; const AFunc, AUnit: string;
  out AFix: TRdxDccFix): Boolean;
var
  Plan : TRdxUsesPlan;
begin
  AFix := Default(TRdxDccFix);
  AFix.Number := 'H2443';
  Result := False;
  if not IsUnitName(AUnit) then Exit;
  AFix.Caption := _(DCC_CAPTIONS[ROW_H2443], [AUnit]) + OriginSuffix(AFix.Number);
  // KEINE Gegenprobe "die Zeile nennt AFunc": dcc nennt Zugriffer und
  // Operatoren statt des Quelltexts ('TObj.GetItem' fuer 'O[2]',
  // 'TRec.&op_Implicit' fuer 'R := 7') und verschiebt die Zeile, wenn die
  // Routine ein {$I} enthaelt (s. Kopf). Die Ersetzung braucht nur den
  // Abschnitt der Zeile; eine veraltete Meldung kommt gar nicht hierher
  // (AMsg.Stale, Zeilenabgleich in uCompilerMessageResolve).
  if not Assigned(ALines) or (ALine < 1) or (ALine > ALines.Count) then
  begin
    AFix.Hint := MsgNoFileOpen;
    Exit(True);
  end;
  if not Assigned(APlaces) or not APlaces.IsOpen then
  begin
    AFix.Hint := MsgNoFileOpen;
    Exit(True);
  end;
  Plan := TRdxPlacesRunner.PlanUsesAtStart(APlaces, AUnit, ALine);
  if not Plan.Needed then Exit;          // schon da: keine Hilfe (E9)
  Result := True;
  if Plan.Reason <> '' then
  begin
    AFix.Hint := TRdxPlacesRunner.UsesReason(Plan, AUnit);
    Exit;
  end;
  AFix.Caption := _(DCC_CAPTIONS[ROW_H2443], [Plan.Name])
    + OriginSuffix(AFix.Number);
  AFix.Hint    := _(DCC_HINTS[ROW_H2443], [AFunc]);
  AFix.Enabled := True;
  SetLength(AFix.Edits, 1);
  AFix.Edits[0] := Plan.Edit;
end;

class function TRdxDccFixes.PlanUnusedVar(ALines: TStrings; ALine: Integer;
  const AName: string; out AFix: TRdxDccFix): Boolean;
var
  Map    : TRdxCodeMap;
  Msg    : TRdxFindingText;
  Edit   : TRdxEdit;
  Reason : string;
begin
  AFix := Default(TRdxDccFix);
  AFix.Number := 'H2164';
  Result := False;
  if not IsPlainIdent(AName) then
    Exit;
  Result := True;
  AFix.Caption := _(DCC_CAPTIONS[ROW_H2164], [AName]) + OriginSuffix(AFix.Number);
  if not Assigned(ALines) or (ALine < 1) or (ALine > ALines.Count) then
  begin
    AFix.Hint := MsgNoFileOpen;
    Exit;
  end;
  if EscapedOnLine(ALines, ALine, AName) then
  begin
    AFix.Hint := EscapedReason(ALine, AName);
    Exit;
  end;
  // Eine inline-Variable meldet dcc auf dem 'end' ihres Blocks, nicht auf
  // der Deklaration - die Zeile nennt sie dann nicht.
  if not HasIdentWord(LowerCase(ALines[ALine - 1]), LowerCase(AName)) then
  begin
    AFix.Hint := _('line %d does not declare %s - for an inline variable the '
      + 'compiler reports the end of its block; %s', [ALine, AName,
      MsgByHand]);
    Exit;
  end;
  // Der Adapter: der Planer liest den Namen aus FA_NAME (Fix-Datenfeld),
  // der Meldungstext bleibt leer - kein Fund, kein Text-Rueckfall.
  Msg := Default(TRdxFindingText);
  Msg.Args.Put(FA_NAME, AName);
  Map := TRdxCodeMap.Acquire(ALines);
  try
    AFix.Enabled := TRdxCleanupFixes.UnusedLocalVar(Map, ALine, Msg, Edit,
      Reason);
  finally
    TRdxCodeMap.Release(Map);
  end;
  if AFix.Enabled then
  begin
    AFix.Hint := _(DCC_HINTS[ROW_H2164]);
    SetLength(AFix.Edits, 1);
    AFix.Edits[0] := Edit;
  end
  else
    AFix.Hint := Reason;
end;

class function TRdxDccFixes.SuppressEdit(ALines: TStrings; ALine: Integer;
  const AIdent: string; out AEdit: TRdxEdit; out AReason: string): Boolean;
var
  Code   : string;
  Indent : string;
begin
  AEdit := Default(TRdxEdit);
  AReason := '';
  Result := False;
  if not Assigned(ALines) or (ALine < 1) or (ALine > ALines.Count) then
  begin
    AReason := MsgNoFileOpen;
    Exit;
  end;
  Code := ALines[ALine - 1];
  // Eine mehrzeilige Zeichenkette (''') oder eine Direktive auf der Zeile:
  // die Klammer gehoerte nicht davor/dahinter.
  if Pos('''''''', Code) > 0 then
  begin
    AReason := _('line %d is part of a multi-line string', [ALine]);
    Exit;
  end;
  if Trim(Code) = '' then
  begin
    AReason := _('line %d is empty', [ALine]);
    Exit;
  end;
  Indent := LeadingBlanks(Code);
  AEdit.Span := TRefactorSpan.Make(SPAN_ROLE, ALine, 1, ALine,
    Length(Code) + 1);
  AEdit.Expected := Code;
  AEdit.NewText  := Indent + '{$WARN ' + AIdent + ' OFF}' + #10 + Code + #10
    + Indent + '{$WARN ' + AIdent + ' DEFAULT}';
  Result := True;
end;

class function TRdxDccFixes.FixesFor(APlaces: TSourcePlaces;
  ALines: TStrings; const AMsg: TCompilerMessageRef): TArray<TRdxDccFix>;

  procedure Push(const AFix: TRdxDccFix);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := AFix;
  end;

  // Das i-te Argument, '' ohne.
  function Arg(i: Integer): string;
  begin
    if i <= High(AMsg.Args) then
      Result := AMsg.Args[i]
    else
      Result := '';
  end;

var
  N      : string;
  Fix    : TRdxDccFix;
  Ident  : string;
  Edit   : TRdxEdit;
  Reason : string;
  L      : Integer;
begin
  Result := nil;
  if AMsg.Stale or (AMsg.Line < 1) then Exit;
  N := UpperCase(AMsg.Number);
  L := AMsg.Line;
  // E2003: sprachfrei (E10), eigene Unit; kein Unterdruecken (Fehler).
  if N = E2003_NUMBER then
    Exit(TRdxDccUnitFix.FixesFor(APlaces, ALines, AMsg));
  // Ohne Argument (E5: jede Sprache).
  if N = 'W1050' then
  begin
    if PlanCharInSet(APlaces, ALines, L, Fix) then
      Push(Fix);
  end
  // E5: Argumente nur aus DE/EN - sonst keine Tabellen-Hilfe.
  else if NeedsArgs(N) and AMsg.ArgsKnown and (Length(AMsg.Args) > 0) then
  begin
    if N = 'H2443' then
    begin
      if (Length(AMsg.Args) >= 2)
         and PlanAddUnit(APlaces, ALines, L, Arg(0), Arg(High(AMsg.Args)), Fix) then
        Push(Fix);
    end
    else if N = 'H2164' then
    begin
      if PlanUnusedVar(ALines, L, Arg(0), Fix) then
        Push(Fix);
    end
    else if N = 'W1010' then
    begin
      // reintroduce zuerst: bedeutungsgleich; override nur bewiesen.
      if PlanHiddenVirtual(ALines, L, ROW_REINTRODUCE, Arg(0), Arg(1), Fix) then
        Push(Fix);
      if PlanHiddenVirtual(ALines, L, ROW_OVERRIDE, Arg(0), Arg(1), Fix) then
        Push(Fix);
    end
    else if N = 'W1035' then
    begin
      if PlanInitAtStart(ALines, L, ROW_W1035, Arg(0), Fix) then
        Push(Fix);
    end
    else if N = 'W1036' then
    begin
      if PlanInitAtStart(ALines, L, ROW_W1036, Arg(0), Fix) then
        Push(Fix);
    end
    else if N = 'W1000' then
    begin
      if PlanDeprecated(ALines, L, Arg(0), Arg(1), Fix) then
        Push(Fix);
    end
    else if N = 'H2219' then
    begin
      if PlanUnusedPrivate(ALines, L, AMsg.FileName, Arg(0), Fix) then
        Push(Fix);
    end
    else if N = 'H2077' then
    begin
      if PlanDeadAssign(ALines, L, Arg(0), Fix) then
        Push(Fix);
    end
    else if (N = 'W1057') or (N = 'W1058') then
    begin
      if (Length(AMsg.Args) >= 2)
         and PlanStringCast(ALines, L, RowOf(N), Arg(1), Fix) then
        Push(Fix);
    end;
  end;
  // E7: Unterdruecken, nur im Kontextmenue; braucht kein Argument.
  Ident := WarnIdentOf(N);
  if Ident <> '' then
  begin
    Fix := Default(TRdxDccFix);
    Fix.Number   := N;
    Fix.MenuOnly := True;
    Fix.Caption  := _(CAP_SUPPRESS, [Ident]) + OriginSuffix(Fix.Number);
    Reason := '';
    if (N = 'W1035') and Assigned(ALines) and (L <= ALines.Count) then
      Reason := RetvalSuppressReason(ALines, L, Arg(0));
    if Reason <> '' then
      Fix.Hint := Reason
    else if SuppressEdit(ALines, L, Ident, Edit, Reason) then
    begin
      Fix.Enabled := True;
      Fix.Hint    := _(HINT_SUPPRESS, [Ident, Ident]);
      SetLength(Fix.Edits, 1);
      Fix.Edits[0] := Edit;
    end
    else
      Fix.Hint := Reason;
    Push(Fix);
  end;
end;

end.
