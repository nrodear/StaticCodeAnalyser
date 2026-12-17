unit uRdxDccFixes;

// Editorhilfen zu Compiler-Meldungen (dcc Hnnnn/Wnnnn) - Stufe 4 der
// Compiler-Meldungen (Todo_CompilerMeldungen_Editorhilfen_2026-12-16.md).
//
// EIGENER KANAL (Entscheid E3): eine Compiler-Meldung ist kein Fund. Sie
// kommt als uFindingActions.TCompilerMessageRef aus dem Speicher des
// IDE-Plugins (uCompilerMessageStore, Leser uIDECompilerMessages) und
// wird nie ein TLeakFinding - nichts hier legt einen an, nichts geht in
// Fundliste, SARIF, Baseline, HTML, Zaehlung oder Katalog.
//
// TABELLE: je Nummer ein Planer, ein Menuetext und ein Hinweis
// (DCC_NUMBERS, DCC_CAPTIONS, DCC_HINTS - parallele String-Arrays, damit
// tools/i18n_extract.py die msgids aus _(DCC_CAPTIONS[i]) liest). Eine
// weitere Hilfe ist eine Zeile mehr in den drei Arrays und ein Zweig in
// PlanRow.
//
//   H2443  "Inline-Funktion 'F' wurde nicht expandiert, weil Unit 'U' ..."
//          -> U am ANFANG der uses-Klausel des Abschnitts der Zeile
//             (Entscheid E9, TRdxPlacesRunner.PlanUsesAtStart): im
//             implementation-Teil die implementation-uses (fehlt sie, eine
//             neue), im interface-Teil die interface-uses. Steht U schon in
//             einer Klausel: keine Hilfe (die Meldung ist veraltet).
//   H2164  "Variable 'X' wurde deklariert, aber in 'P' nicht verwendet"
//          -> der Planer der Fund-Hilfe SCA053 (TRdxCleanupFixes.
//             UnusedLocalVar) ueber einen Adapter: der Name kommt als
//             FA_NAME in TRdxFindingText.Args, nicht ueber einen Fund.
//
// SPRACHE (Entscheid E5): Argumente nur aus deutschem oder englischem
// Meldungstext (TCompilerMessageRef.ArgsKnown). Sonst gibt es nur Hilfen,
// die kein Argument brauchen - heute nur das Unterdruecken.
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
// (uFindingActionMenu, TFindingAction.EditKey).
//
// FPC-tauglich (Pruefstand reDelphix/tools/fpc-pruefstand/build.sh): nur
// SysUtils/Classes, uFindingActions, uSourcePlaces und reDelphix-Units ohne
// ToolsAPI - kein uRdxRecipeRunner, kein uRdxFixTable.

interface

uses
  System.SysUtils, System.Classes,
  uFindingActions,   // TCompilerMessageRef
  uSourcePlaces,     // TSourcePlaces (H2443)
  uRdxBufferMath;    // TRdxEdit

type
  // Eine Hilfe zu einer Compiler-Meldung. Enabled = False: Hint ist der
  // Grund. MenuOnly: nur im Kontextmenue (fakRefactor), nie in der Birne.
  TRdxDccFix = record
    Number   : string;
    Caption  : string;              // uebersetzt, mit ' (dcc Hnnnn)'
    Hint     : string;
    Enabled  : Boolean;
    MenuOnly : Boolean;
    Edits    : TArray<TRdxEdit>;
  end;

  TRdxDccFixes = class
  public
    // Gibt es zu ANumber eine Hilfe (Tabelle oder $WARN-Bezeichner)?
    class function Handles(const ANumber: string): Boolean; static;
    // Braucht die Hilfe zu ANumber den geparsten Quelltext (TSourcePlaces)?
    class function NeedsPlaces(const ANumber: string): Boolean; static;
    // Der belegte $WARN-Bezeichner zu ANumber, '' ohne Beleg.
    class function WarnIdentOf(const ANumber: string): string; static;
    // ' (dcc H2443)' - die Herkunft hinter jedem Menuetext (E4).
    class function OriginSuffix(const ANumber: string): string; static;

    // Die Hilfen zu AMsg in dieser Reihenfolge: die Tabellen-Hilfe (nur mit
    // Argumenten, E5), dann das Unterdruecken (E7). APlaces darf nil sein
    // (dann gesperrt mit Grund, wo der Baum noetig ist); ALines ist der
    // Text der Datei, AMsg.Line die Zeile JETZT. Leer bei veralteter
    // Meldung (AMsg.Stale) - die meldet das Menue selbst.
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

    // Steht der Bezeichner AName (letzter Teil eines Punkt-Namens) als
    // ganzes Wort in ALineText? Gross/klein egal.
    class function LineHasIdent(const ALineText, AName: string): Boolean;
      static;
    // 'System.UITypes', 'UITypes' - nur Bezeichner mit Punkten dazwischen.
    class function IsUnitName(const AName: string): Boolean; static;
  end;

const
  // Die Tabelle (s. Kopf): Nummer, Menuetext, Hinweis - gleicher Index.
  DCC_ROW_HIGH = 1;
  DCC_NUMBERS: array[0..DCC_ROW_HIGH] of string = (
    'H2443',
    'H2164');
  DCC_CAPTIONS: array[0..DCC_ROW_HIGH] of string = (
    'Add unit %s at the start of the uses clause',
    'Remove unused variable %s');
  DCC_HINTS: array[0..DCC_ROW_HIGH] of string = (
    'the compiler expands %s inline only with this unit in uses',
    'same meaning - the variable appears nowhere else');

  // E7: nur belegte Paare (s. Kopf) - Nummer und $WARN-Bezeichner.
  // Gemessen 2026-12-17, D13 Win32, Fixture tests/fixtures/dcc (Zweig
  // mess/dcc-msgview): die gemeldete Zeile zwischen OFF und DEFAULT, neu
  // compiliert - verschwunden: W1000@100, W1020@127+149, W1035@16 (uDccSub,
  // die Zeile 'end;' der Funktion), W1050@108, W1057@118, W1058@119.
  // NICHT verschwunden und darum NICHT hier: W1010 HIDDEN_VIRTUAL (Zeile
  // der Methode in der Klasse) und W1036 USE_BEFORE_DEF (Zeile des
  // Lesens) - der Compiler prueft sie offenbar ausserhalb der Zeile.
  DCC_WARN_HIGH = 5;
  DCC_WARN_NUMBERS: array[0..DCC_WARN_HIGH] of string = (
    'W1000', 'W1020', 'W1035', 'W1050', 'W1057', 'W1058');
  DCC_WARN_IDENTS: array[0..DCC_WARN_HIGH] of string = (
    'SYMBOL_DEPRECATED', 'CONSTRUCTING_ABSTRACT', 'NO_RETVAL',
    'WIDECHAR_REDUCED', 'IMPLICIT_STRING_CAST', 'IMPLICIT_STRING_CAST_LOSS');

implementation

uses
  uFixArgs,          // FA_NAME (Adapter H2164)
  uRefactorInfo,     // TRefactorSpan.Make
  uRdxCodeMap,       // TRdxCodeMap, TRdxFindingText
  uRdxCleanupFixes,  // UnusedLocalVar (SCA053)
  uRdxPlacesRunner,  // PlanUsesAtStart (E9)
  uRdxText;          // _()

const
  CAP_SUPPRESS  = 'Suppress this warning on this line ({$WARN %s OFF})';
  HINT_SUPPRESS = 'wraps the line in {$WARN %s OFF} and {$WARN %s DEFAULT}';
  SPAN_ROLE     = 'dcc';

function RowOf(const ANumber: string): Integer;
var
  i : Integer;
begin
  for i := 0 to DCC_ROW_HIGH do
    if SameText(DCC_NUMBERS[i], ANumber) then
      Exit(i);
  Result := -1;
end;

function IsIdentStart(C: Char): Boolean;
begin
  Result := (Ord(C) < $80) and CharInSet(C, ['A'..'Z', 'a'..'z', '_']);
end;

function IsIdentChar(C: Char): Boolean;
begin
  Result := (Ord(C) < $80) and CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '_']);
end;

function LastSegment(const AName: string): string;
var
  P : Integer;
begin
  Result := AName;
  P := LastDelimiter('.', Result);
  if P > 0 then
    Result := Copy(Result, P + 1, MaxInt);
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

{ TRdxDccFixes }

class function TRdxDccFixes.Handles(const ANumber: string): Boolean;
begin
  Result := (RowOf(ANumber) >= 0) or (WarnIdentOf(ANumber) <> '');
end;

class function TRdxDccFixes.NeedsPlaces(const ANumber: string): Boolean;
begin
  Result := SameText(ANumber, 'H2443');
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

class function TRdxDccFixes.LineHasIdent(const ALineText,
  AName: string): Boolean;
var
  Name  : string;
  Up    : string;
  P, E  : Integer;
begin
  Result := False;
  Name := UpperCase(LastSegment(AName));
  if Name = '' then Exit;
  Up := UpperCase(ALineText);
  P := Pos(Name, Up);
  while P > 0 do
  begin
    E := P + Length(Name);
    if ((P = 1) or not IsIdentChar(Up[P - 1]))
       and ((E > Length(Up)) or not IsIdentChar(Up[E])) then
      Exit(True);
    P := Pos(Name, Up, P + 1);
  end;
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
  AFix.Caption := _(DCC_CAPTIONS[0], [AUnit]) + OriginSuffix(AFix.Number);
  // Die Zeile muss die Funktion noch nennen - sonst passt die Meldung nicht
  // mehr zum Text (der Zeilenabgleich des Speichers ist Text-genau, hier
  // nur die Gegenprobe).
  if not Assigned(ALines) or (ALine < 1) or (ALine > ALines.Count)
     or not LineHasIdent(ALines[ALine - 1], AFunc) then
  begin
    AFix.Hint := _('line %d no longer contains %s - compile again',
      [ALine, AFunc]);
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
  AFix.Caption := _(DCC_CAPTIONS[0], [Plan.Name]) + OriginSuffix(AFix.Number);
  AFix.Hint    := _(DCC_HINTS[0], [AFunc]);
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
  if (AName = '') or not IsUnitName(AName) or (Pos('.', AName) > 0) then
    Exit;
  Result := True;
  AFix.Caption := _(DCC_CAPTIONS[1], [AName]) + OriginSuffix(AFix.Number);
  if not Assigned(ALines) then
  begin
    AFix.Hint := MsgNoFileOpen;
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
    AFix.Hint := _(DCC_HINTS[1]);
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

var
  Row    : Integer;
  Fix    : TRdxDccFix;
  Ident  : string;
  Edit   : TRdxEdit;
  Reason : string;
begin
  Result := nil;
  if AMsg.Stale or (AMsg.Line < 1) then Exit;
  Row := RowOf(AMsg.Number);
  // E5: Argumente nur aus DE/EN - sonst keine Tabellen-Hilfe.
  if (Row >= 0) and AMsg.ArgsKnown and (Length(AMsg.Args) > 0) then
    case Row of
      0: if (Length(AMsg.Args) >= 2)
            and PlanAddUnit(APlaces, ALines, AMsg.Line, AMsg.Args[0],
              AMsg.Args[High(AMsg.Args)], Fix) then
           Push(Fix);
      1: if PlanUnusedVar(ALines, AMsg.Line, AMsg.Args[0], Fix) then
           Push(Fix);
    end;
  // E7: Unterdruecken, nur im Kontextmenue; braucht kein Argument.
  Ident := WarnIdentOf(AMsg.Number);
  if Ident <> '' then
  begin
    Fix := Default(TRdxDccFix);
    Fix.Number   := UpperCase(AMsg.Number);
    Fix.MenuOnly := True;
    Fix.Caption  := _(CAP_SUPPRESS, [Ident]) + OriginSuffix(Fix.Number);
    if SuppressEdit(ALines, AMsg.Line, Ident, Edit, Reason) then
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
