unit uRdxDccUnitFix;

// Editorhilfe zu dcc E2003 "Undeklarierter Bezeichner 'X'" - erste Stufe
// des dpcc-Wissensdienstes (Konzept_DpccWissensdienst_2026-12-18, Abschnitt
// 5; Entscheide Nico 2026-12-18 E1-E11 wie empfohlen).
//
// WISSEN: welche Units X deklarieren, weiss nur die Code Completion dpcc.
// reDelphix fragt sie nie direkt, sondern ueber uUnitKnowledge (Engine);
// die Quelle meldet das IDE-Plugin an (uIDEDpccKnowledge), Tests eine
// Fake-Quelle. Ohne Quelle (dpcc fehlt, Win64-IDE, [UI] DpccKnowledge=0):
// keine Hilfe, keine Lampe - wie vor dieser Stufe.
//
// ABLAUF beim Menueaufbau (Hauptthread):
//   1. X sprachfrei aus dem Meldungstext (E10, TUnitKnowledge.QuotedIdentOf),
//      sonst das einzige Argument des DE/EN-Zerlegers.
//   2. X steht auf der Zeile JETZT als Code-Wort und nicht nur hinter einem
//      Punkt (5.2: 'Obj.X' ist ein fehlendes Mitglied, kein Import).
//   3. Frage an dpcc mit Wartegrenze 250 ms (E3). PENDING: ein gesperrter
//      Eintrag "dpcc sucht noch"; NONE: nichts; READY leer: ein gesperrter
//      Eintrag "dpcc kennt keine Unit" (waehrend des Index-Aufbaus "Index
//      wird noch aufgebaut").
//   4. Je Kandidat in der Reihenfolge von dpcc (E5): steht er schon in den
//      uses, die an der Zeile gelten (interface-Zeile: interface-uses;
//      implementation-Zeile: beide) - kein Eintrag. Zeile im interface-Teil
//      und Kandidat nur im implementation-uses - "vom implementation- ins
//      interface-uses verschieben" (E9). Sonst "Unit in uses aufnehmen" am
//      Anfang der Klausel des Abschnitts (TRdxPlacesRunner.
//      PlanKnownUnitAtStart, wie H2443).
//   5. Hoechstens fuenf Eintraege (E8); mehr Kandidaten: ein gesperrter
//      Rest-Eintrag "n weitere Units".
// Kurzform (E7): 'Classes' statt 'System.Classes' nur, wenn dpcc sie
// erlaubt (Spalte 5) und die Datei kurz schreibt. Kurz- und Langform
// derselben Unit stehen nur einmal im Menue.
//
// FPC-tauglich wie uRdxDccFixes (Pruefstand reDelphix/tools/fpc-pruefstand).

interface

uses
  System.SysUtils, System.Classes,
  uFindingActions,   // TCompilerMessageRef
  uSourcePlaces,     // TSourcePlaces, TUsesSection
  uUnitKnowledge,    // TUnitKnowledge, TUnitAnswer, TUnitCandidate
  uRdxDccFixes;      // TRdxDccFix, OriginSuffix

const
  // E8: hoechstens so viele Eintraege, dahinter ein gesperrter Rest-Eintrag.
  E2003_MAX_ENTRIES = 5;
  E2003_NUMBER = 'E2003';

type
  TRdxDccUnitFix = class
  public
    // Gibt es eine E2003-Hilfe? Nur mit verfuegbarem Wissen (E4).
    class function Offered: Boolean; static;
    // Der Bezeichner der Meldung (Schritt 1); '' ohne.
    class function IdentOf(const AMsg: TCompilerMessageRef): string; static;
    // Schritt 2.
    class function IdentFreeOnLine(ALines: TStrings; ALine: Integer;
      const AIdent: string): Boolean; static;
    // Die Hilfen zu AMsg (Schritte 1-5); leer ohne Wissen.
    class function FixesFor(APlaces: TSourcePlaces; ALines: TStrings;
      const AMsg: TCompilerMessageRef): TArray<TRdxDccFix>; static;
    // Schritte 3 (ab der Antwort) bis 5 - ohne Quelle testbar.
    class function FixesForAnswer(APlaces: TSourcePlaces; ALines: TStrings;
      ALine: Integer; const AIdent: string;
      const AAnswer: TUnitAnswer): TArray<TRdxDccFix>; static;
  end;

implementation

uses
  uRefactorInfo,     // TRefactorSpan
  uRdxBufferMath,    // TRdxEdit
  uRdxCodeMap,       // TRdxCodeMap, TRdxToken
  uRdxRecipes,       // IsRtlScopedName (Quelle ohne Kurzform-Spalte)
  uRdxStructFixes,   // TRdxUsesClause, RemoveUsesEntry
  uRdxPlacesRunner,  // PlanKnownUnitAtStart, PlanInsertAtStart, SectionAt
  uRdxText;          // _()

// Ein gesperrter Hinweis-Eintrag ohne Ersetzung.
function InfoFix(const ACaption, AHint: string): TRdxDccFix;
begin
  Result := Default(TRdxDccFix);
  Result.Number  := E2003_NUMBER;
  Result.Caption := ACaption + TRdxDccFixes.OriginSuffix(E2003_NUMBER);
  Result.Hint    := AHint;
end;

procedure Push(var AList: TArray<TRdxDccFix>; const AFix: TRdxDccFix);
begin
  SetLength(AList, Length(AList) + 1);
  AList[High(AList)] := AFix;
end;

// Die Kurzform, die der Kandidat haben darf ('' = nur der volle Name). Ohne
// Kurzform-Spalte (aelteres dpcc) wie H2443: unter einem RTL-Scope der Rest
// hinter dem ersten Punkt.
function ShortOf(const C: TUnitCandidate): string;
begin
  Result := '';
  if C.ShortKnown then
  begin
    if C.ShortAllowed then
      Result := C.ShortName;
  end
  else if TRdxRecipes.IsRtlScopedName(C.UnitName) then
    Result := Copy(C.UnitName, Pos('.', C.UnitName) + 1, MaxInt);
end;

// Index des Eintrags von AEntries, der AFull oder (nicht leer) AShort heisst;
// -1 ohne.
function EntryIndex(const AEntries: TArray<TRefactorSpan>;
  const AFull, AShort: string): Integer;
var
  i : Integer;
begin
  for i := 0 to High(AEntries) do
    if SameText(AEntries[i].Resolved, AFull)
       or ((AShort <> '') and SameText(AEntries[i].Resolved, AShort)) then
      Exit(i);
  Result := -1;
end;

function OriginText(AOrigin: TUnitOrigin): string;
begin
  case AOrigin of
    uoProject    : Result := _('project unit');
    uoSearchPath : Result := _('search path unit');
    uoLibrary    : Result := _('library unit');
    uoIdePackage : Result := _('IDE package');
  else
    Result := '';
  end;
end;

// '(class, library unit)' - Art und Herkunft, was davon bekannt ist.
function DescribeOf(const C: TUnitCandidate): string;
var
  O : string;
begin
  Result := C.Kind;
  O := OriginText(C.Origin);
  if (Result <> '') and (O <> '') then
    Result := Result + ', ' + O
  else if O <> '' then
    Result := O;
end;

function IndexingSuffix(AIndexing: Boolean): string;
begin
  if AIndexing then
    Result := '; ' + _('dpcc index is still being built - the list may be '
      + 'incomplete')
  else
    Result := '';
end;

// "Unit in uses aufnehmen". False = keine Hilfe (die Unit steht doch
// schon da - im Text, den der Baum nicht sah).
function PlanAdd(APlaces: TSourcePlaces; ALine: Integer;
  const AIdent: string; const C: TUnitCandidate; AIndexing: Boolean;
  out AFix: TRdxDccFix): Boolean;
var
  Short : string;
  Plan  : TRdxUsesPlan;
  Name  : string;
begin
  AFix := Default(TRdxDccFix);
  AFix.Number := E2003_NUMBER;
  Short := ShortOf(C);
  Plan := TRdxPlacesRunner.PlanKnownUnitAtStart(APlaces, C.UnitName, Short,
    ALine);
  Result := Plan.Needed;
  if not Result then Exit;
  Name := Plan.Name;
  if Name = '' then
    Name := C.UnitName;
  AFix.Caption := _('Add unit %s to the uses clause', [Name])
    + TRdxDccFixes.OriginSuffix(E2003_NUMBER);
  if Plan.Reason <> '' then
  begin
    AFix.Hint := TRdxPlacesRunner.UsesReason(Plan, C.UnitName);
    Exit;
  end;
  AFix.Hint := _('%s declares %s (%s) - found by dpcc', [C.UnitName, AIdent,
    DescribeOf(C)]) + IndexingSuffix(AIndexing);
  AFix.Enabled := True;
  SetLength(AFix.Edits, 1);
  AFix.Edits[0] := Plan.Edit;
end;

// "vom implementation- ins interface-uses verschieben" (E9): der Eintrag
// AIndex von AImpl kommt - so geschrieben, wie er dort steht - an den
// Anfang der interface-Klausel und faellt unten weg.
function PlanMove(APlaces: TSourcePlaces; ALines: TStrings; ALine: Integer;
  const AImpl: TArray<TRefactorSpan>; AIndex: Integer;
  out AFix: TRdxDccFix): Boolean;
var
  Name    : string;
  Plan    : TRdxUsesPlan;
  Map     : TRdxCodeMap;
  Clause  : TRdxUsesClause;
  Remove  : TRdxEdit;
  Reason  : string;
  Ok      : Boolean;
begin
  AFix := Default(TRdxDccFix);
  AFix.Number := E2003_NUMBER;
  Result := True;
  Name := Trim(APlaces.TextOf(AImpl[AIndex]));
  if not TRdxDccFixes.IsUnitName(Name) then
    Name := AImpl[AIndex].Resolved;
  AFix.Caption := _('Move unit %s from the implementation to the interface '
    + 'uses', [Name]) + TRdxDccFixes.OriginSuffix(E2003_NUMBER);
  Plan := TRdxPlacesRunner.PlanInsertAtStart(APlaces, Name, ALine);
  if Plan.Reason <> '' then
  begin
    AFix.Hint := TRdxPlacesRunner.UsesReason(Plan, Name);
    Exit;
  end;
  if not Assigned(ALines) then
  begin
    AFix.Hint := MsgNoFileOpen;
    Exit;
  end;
  Clause := Default(TRdxUsesClause);
  Clause.Entries := AImpl;
  Clause.UsesLine := UsesKeywordLine(APlaces, AImpl[0]);
  Remove := Default(TRdxEdit);
  Reason := '';
  Map := TRdxCodeMap.Acquire(ALines);
  try
    Ok := TRdxStructFixes.RemoveUsesEntry(Map, Clause, AIndex, Remove, Reason);
  finally
    TRdxCodeMap.Release(Map);
  end;
  if not Ok then
  begin
    AFix.Hint := Reason;
    Exit;
  end;
  AFix.Hint := _('the interface section needs %s - so far it stands only in '
    + 'the implementation uses', [Name]);
  AFix.Enabled := True;
  SetLength(AFix.Edits, 2);
  AFix.Edits[0] := Plan.Edit;
  AFix.Edits[1] := Remove;
end;

{ TRdxDccUnitFix }

class function TRdxDccUnitFix.Offered: Boolean;
begin
  Result := TUnitKnowledge.Available;
end;

class function TRdxDccUnitFix.IdentOf(const AMsg: TCompilerMessageRef): string;
var
  S : string;
begin
  Result := TUnitKnowledge.QuotedIdentOf(AMsg.Text);
  if (Result <> '') or not AMsg.ArgsKnown or (Length(AMsg.Args) <> 1) then
    Exit;
  S := AMsg.Args[0];
  if (S <> '') and (S[1] = '&') then
    Delete(S, 1, 1);
  if TUnitKnowledge.IsPlainIdent(S) then
    Result := S;
end;

class function TRdxDccUnitFix.IdentFreeOnLine(ALines: TStrings;
  ALine: Integer; const AIdent: string): Boolean;
var
  Map : TRdxCodeMap;
  T   : TRdxToken;
begin
  Result := False;
  if not Assigned(ALines) or (ALine < 1) or (ALine > ALines.Count)
     or (AIdent = '') then
    Exit;
  Map := TRdxCodeMap.Acquire(ALines);
  try
    T := NextToken(Map, ALine, 1);
    while (T.Low <> '') and (T.Line = ALine) do
    begin
      if SameText(T.Low, AIdent) and (Before(Map, T).Low <> '.') then
        Exit(True);
      T := After(Map, T);
    end;
  finally
    TRdxCodeMap.Release(Map);
  end;
end;

class function TRdxDccUnitFix.FixesFor(APlaces: TSourcePlaces;
  ALines: TStrings; const AMsg: TCompilerMessageRef): TArray<TRdxDccFix>;
var
  Ident  : string;
  Answer : TUnitAnswer;
begin
  Result := nil;
  if AMsg.Stale or (AMsg.Line < 1) or not Offered then Exit;
  Ident := IdentOf(AMsg);
  if (Ident = '') or not IdentFreeOnLine(ALines, AMsg.Line, Ident) then Exit;
  Answer := TUnitKnowledge.DeclaringUnits(AMsg.FileName, Ident,
    UK_WAIT_CLICK_MS);
  Result := FixesForAnswer(APlaces, ALines, AMsg.Line, Ident, Answer);
end;

class function TRdxDccUnitFix.FixesForAnswer(APlaces: TSourcePlaces;
  ALines: TStrings; ALine: Integer; const AIdent: string;
  const AAnswer: TUnitAnswer): TArray<TRdxDccFix>;
var
  Section    : TUsesSection;
  Intf, Impl : TArray<TRefactorSpan>;
  Seen       : TStringList;
  C          : TUnitCandidate;
  Short      : string;
  k, Rest    : Integer;
  Fix        : TRdxDccFix;
  Got        : Boolean;
begin
  Result := nil;
  case AAnswer.Status of
    UK_ANSWER_READY: ;
    UK_ANSWER_PENDING:
      begin
        Push(Result, InfoFix(_('dpcc is still searching for %s - open the '
          + 'menu again', [AIdent]), _('dpcc keeps the answer - it is there '
          + 'when the menu opens again')));
        Exit;
      end;
  else
    Exit;
  end;
  if Length(AAnswer.Units) = 0 then
  begin
    if AAnswer.Indexing then
      Push(Result, InfoFix(_('dpcc index is still being built - no unit for '
        + '%s yet', [AIdent]), _('open the menu again when dpcc has finished '
        + 'indexing')))
    else
      Push(Result, InfoFix(_('dpcc knows no unit that declares %s', [AIdent]),
        _('units that exist only as .dcu are unknown to dpcc - add the unit '
        + 'by hand')));
    Exit;
  end;
  if not Assigned(APlaces) or not APlaces.IsOpen then
  begin
    Fix := InfoFix(_('Add unit %s to the uses clause',
      [AAnswer.Units[0].UnitName]), MsgNoFileOpen);
    Push(Result, Fix);
    Exit;
  end;
  if not TRdxPlacesRunner.SectionAt(APlaces, ALine, Section) then Exit;
  if Section = TUsesSection.usAny then
  begin
    Intf := APlaces.UsesEntries(TUsesSection.usAny);
    Impl := nil;
  end
  else
  begin
    Intf := APlaces.UsesEntries(TUsesSection.usInterface);
    Impl := APlaces.UsesEntries(TUsesSection.usImplementation);
  end;
  Rest := 0;
  Seen := TStringList.Create;
  try
    Seen.CaseSensitive := False;
    for C in AAnswer.Units do
    begin
      Short := ShortOf(C);
      // Kurz- und Langform derselben Unit nur einmal (5.3).
      if (Seen.IndexOf(C.UnitName) >= 0)
         or ((Short <> '') and (Seen.IndexOf(Short) >= 0)) then
        Continue;
      Seen.Add(C.UnitName);
      if Short <> '' then
        Seen.Add(Short);
      // Schon in den uses, die an der Zeile gelten: kein Eintrag.
      if EntryIndex(Intf, C.UnitName, Short) >= 0 then Continue;
      k := EntryIndex(Impl, C.UnitName, Short);
      if (k >= 0) and (Section = TUsesSection.usImplementation) then Continue;
      if Length(Result) >= E2003_MAX_ENTRIES then
      begin
        Inc(Rest);
        Continue;
      end;
      if k >= 0 then
        Got := PlanMove(APlaces, ALines, ALine, Impl, k, Fix)
      else
        Got := PlanAdd(APlaces, ALine, AIdent, C, AAnswer.Indexing, Fix);
      if Got then
        Push(Result, Fix);
    end;
  finally
    Seen.Free;
  end;
  if Rest > 0 then
    Push(Result, InfoFix(_('%d more units - use code completion', [Rest]),
      _('the menu shows the first %d units in the order of dpcc',
      [E2003_MAX_ENTRIES])));
end;

end.
