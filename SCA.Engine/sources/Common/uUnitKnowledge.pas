unit uUnitKnowledge;

// Wissen ueber Units anderer Dateien (Konzept_DpccWissensdienst_2026-12-18,
// Abschnitt 3.6): "welche Units deklarieren den Bezeichner X?" - fuer die
// Hilfe zu dcc E2003 (Undeklarierter Bezeichner) in reDelphix.
//
// WARUM EINE REGISTRY IN DER ENGINE: reDelphix bleibt ToolsAPI-frei und
// testbar (uRdxDccFixes ist FPC-tauglich). Die Quelle des Wissens ist die
// Code Completion dpcc im IDE-Prozess; ihren Treffpunkt (Komponente unter
// Application) kennt nur das IDE-Plugin (uIDEDpccKnowledge). Es meldet hier
// zwei Methodenzeiger an; reDelphix fragt nur diese Unit. Tests setzen eine
// Fake-Quelle ein. Ohne Quelle: "nicht verfuegbar" - Verhalten wie ohne dpcc.
//
// VERTRAG
//   * Alle Aufrufe im Hauptthread (wie die Quelle selbst, dpcc-Vertrag).
//   * Available: Quelle angemeldet, nicht wegen Fehlern abgeschaltet und
//     sie meldet sich bereit. Aendert sich das (oder der Stand des Wissens,
//     AGeneration der Quelle), springt TFindingActions.Generation
//     (TFindingActions.Changed) - die Gluehbirne rechnet ihre Vorab-
//     Antworten neu (E4: Lampe an jeder E2003-Zeile, sobald dpcc da ist).
//   * DeclaringUnits: Antwort UK_ANSWER_READY (Kandidaten gelten, auch
//     leer), UK_ANSWER_PENDING (spaeter noch einmal fragen) oder
//     UK_ANSWER_NONE (nicht verfuegbar). Die Reihenfolge der Kandidaten ist
//     die Rangfolge der Quelle (E5, dpcc sortiert).
//   * Eine Ausnahme der Quelle erreicht den Aufrufer nie: sie zaehlt als
//     Fehler. Drei Fehler binnen fuenf Minuten schalten die Quelle ab, bis
//     sie neu angemeldet wird (IDE-Neustart) - Konzept 3.4.
//   * Keine VCL, keine ToolsAPI; FPC-tauglich (Pruefstand reDelphix).

interface

uses
  System.SysUtils;

const
  UK_ANSWER_NONE    = -1;
  UK_ANSWER_PENDING = 0;
  UK_ANSWER_READY   = 1;
  // Wartegrenze beim Klick (E3, wie dpcc selbst: DPCC_MAX_WAIT_MS).
  UK_WAIT_CLICK_MS = 250;
  // Vorab-Laden nach dem Compilieren: hoechstens so viele Namen je Lauf.
  UK_PREFETCH_MAX = 50;
  // Fehlergrenze (s. VERTRAG).
  UK_FAIL_LIMIT      = 3;
  UK_FAIL_WINDOW_MIN = 5;

type
  // Herkunft eines Kandidaten (Spalte 2 der dpcc-Antwort).
  TUnitOrigin = (uoUnknown, uoProject, uoSearchPath, uoLibrary, uoIdePackage);

  // Eine Unit, die den gefragten Bezeichner deklariert.
  TUnitCandidate = record
    UnitName     : string;       // voll ('System.Classes')
    Origin       : TUnitOrigin;
    Kind         : string;       // class, record, routine ... ('' ohne)
    Usage        : Integer;      // Punkte der Nutzungsstatistik
    // Die Quelle sagt etwas zur Kurzform (dpcc: Faehigkeit SHORT_FORM).
    ShortKnown   : Boolean;
    // Kurzform erlaubt: der Scope steht in den Unit-Namespaces des
    // Projekts, der Compiler uebersetzt auch ShortName ('Classes').
    ShortAllowed : Boolean;
    ShortName    : string;       // nur mit ShortAllowed, sonst ''
  end;

  TUnitAnswer = record
    Status   : Integer;          // UK_ANSWER_*
    Indexing : Boolean;          // Liste evtl. unvollstaendig (Index im Aufbau)
    Units    : TArray<TUnitCandidate>;
  end;

  // Die Quelle (s. Kopf). State: True = bereit; AGeneration der Stand des
  // Wissens (aendert sich mit dem Index). Query fuellt AAnswer immer.
  TUnitKnowledgeStateFunc = function(out AGeneration: Int64): Boolean of object;
  TUnitKnowledgeQueryProc = procedure(const AFileName, AName: string;
    AWaitMs: Cardinal; out AAnswer: TUnitAnswer) of object;

  TUnitKnowledge = class
  public
    // Meldet die Quelle an (eine zur Zeit; eine neue ersetzt die alte).
    // Liefert das Token fuer ClearSource (> 0); beide nil: 0.
    class function SetSource(AState: TUnitKnowledgeStateFunc;
      AQuery: TUnitKnowledgeQueryProc): Integer; static;
    // Meldet die Quelle mit diesem Token ab; ein fremdes Token: no-op.
    class procedure ClearSource(AToken: Integer); static;
    // s. VERTRAG. Billig (die Quelle prueft nur ihren Zustand).
    class function Available: Boolean; static;
    // s. VERTRAG. AWaitMs: 0 = nur anstossen bzw. Zwischenspeicher lesen.
    class function DeclaringUnits(const AFileName, AName: string;
      AWaitMs: Cardinal): TUnitAnswer; static;
    // Fehler seit der Anmeldung und ob die Quelle deshalb aus ist.
    class function FailureCount: Integer; static;
    class function DisabledByFailures: Boolean; static;

    // E2003 sprachfrei (E10): der Bezeichner aus dem Meldungstext - genau
    // EIN Text in Hochkomma (mit mehr Hochkommas nur der am Ende des
    // Texts), ein Bezeichner ohne Punkt ('&' vorn faellt weg). '' sonst. DE "Undeklarierter Bezeichner: 'X'", EN "Undeclared
    // identifier: 'X'", FR "Identificateur non declare : 'X'".
    class function QuotedIdentOf(const AText: string): string; static;
    // Ein Bezeichner ohne Punkt (Buchstaben ab #$80 zaehlen als Buchstabe).
    class function IsPlainIdent(const AName: string): Boolean; static;
    // Die Antwort von dpcc in Zeilenform (Vertrag V1): je Kandidat eine
    // Zeile 'Unit #9 Herkunft #9 Art #9 Nutzung #9 Kurzform(1/0) #9
    // Kurzname', Zeilen mit '#' sind Zusatzzeilen ('#indexing' setzt
    // AIndexing). AShortForm: die Quelle liefert Spalten 5/6 (sonst
    // ShortKnown False). Unbekannte Zusatzzeilen und Spalten fallen weg,
    // ebenso Zeilen ohne gueltigen Unit-Namen und Dubletten (gleicher voller
    // Name - der erste bleibt).
    class function ParseAnswer(const AText: string; AShortForm: Boolean;
      out AIndexing: Boolean): TArray<TUnitCandidate>; static;
  end;

implementation

uses
  uFindingActions;   // TFindingActions.Changed

var
  GToken    : Integer = 0;
  GNext     : Integer = 0;
  GState    : TUnitKnowledgeStateFunc = nil;
  GQuery    : TUnitKnowledgeQueryProc = nil;
  // Zuletzt gesehen (Available): bei einem Wechsel springt die Generation.
  GLastOk   : Boolean = False;
  GLastGen  : Int64 = 0;
  GFails    : array of TDateTime;
  GDisabled : Boolean = False;

procedure NotifyChanged;
begin
  TFindingActions.Changed;
end;

procedure RecordFailure;
var
  i, n  : Integer;
  Limit : TDateTime;
begin
  SetLength(GFails, Length(GFails) + 1);
  GFails[High(GFails)] := Now;
  // Wie viele liegen im Fenster?
  Limit := Now - UK_FAIL_WINDOW_MIN / (24 * 60);
  n := 0;
  for i := 0 to High(GFails) do
    if GFails[i] >= Limit then
      Inc(n);
  if (n >= UK_FAIL_LIMIT) and not GDisabled then
  begin
    GDisabled := True;
    if GLastOk then
    begin
      GLastOk := False;
      NotifyChanged;
    end;
  end;
end;

{ TUnitKnowledge }

class function TUnitKnowledge.SetSource(AState: TUnitKnowledgeStateFunc;
  AQuery: TUnitKnowledgeQueryProc): Integer;
begin
  Result := 0;
  if not Assigned(AState) or not Assigned(AQuery) then Exit;
  Inc(GNext);
  GToken := GNext;
  GState := AState;
  GQuery := AQuery;
  GFails := nil;
  GDisabled := False;
  Result := GToken;
  NotifyChanged;
end;

class procedure TUnitKnowledge.ClearSource(AToken: Integer);
begin
  if (AToken = 0) or (AToken <> GToken) then Exit;
  GToken := 0;
  GState := nil;
  GQuery := nil;
  GFails := nil;
  GDisabled := False;
  GLastOk := False;
  GLastGen := 0;
  NotifyChanged;
end;

class function TUnitKnowledge.Available: Boolean;
var
  Gen : Int64;
begin
  Result := False;
  Gen := 0;
  if Assigned(GState) and not GDisabled then
    try
      Result := GState(Gen);
    except
      // Die Quelle darf nie eine Ausnahme liefern (VERTRAG); kommt eine,
      // zaehlt sie als Fehler - Stapel und EAbort laufen weiter.
      on EAbort do raise;
      // noinspection ExceptionTooGeneral
      on Exception do
      begin
        RecordFailure;
        Result := False;
      end;
    end;
  if not Result then
    Gen := 0;
  if (Result <> GLastOk) or (Gen <> GLastGen) then
  begin
    GLastOk := Result;
    GLastGen := Gen;
    NotifyChanged;
  end;
end;

class function TUnitKnowledge.DeclaringUnits(const AFileName, AName: string;
  AWaitMs: Cardinal): TUnitAnswer;
begin
  Result := Default(TUnitAnswer);
  Result.Status := UK_ANSWER_NONE;
  if (AName = '') or not Available then Exit;
  try
    GQuery(AFileName, AName, AWaitMs, Result);
  except
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    on Exception do
    begin
      RecordFailure;
      Result := Default(TUnitAnswer);
      Result.Status := UK_ANSWER_NONE;
    end;
  end;
  if (Result.Status < UK_ANSWER_NONE) or (Result.Status > UK_ANSWER_READY) then
    Result.Status := UK_ANSWER_NONE;
  if Result.Status <> UK_ANSWER_READY then
    Result.Units := nil;
end;

class function TUnitKnowledge.FailureCount: Integer;
begin
  Result := Length(GFails);
end;

class function TUnitKnowledge.DisabledByFailures: Boolean;
begin
  Result := GDisabled;
end;

function IsIdentStartChar(C: Char): Boolean;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z'))
    or (C = '_') or (Ord(C) >= $80);
end;

function IsIdentCharUK(C: Char): Boolean;
begin
  Result := IsIdentStartChar(C) or ((C >= '0') and (C <= '9'));
end;

class function TUnitKnowledge.IsPlainIdent(const AName: string): Boolean;
var
  i : Integer;
begin
  Result := False;
  if (AName = '') or not IsIdentStartChar(AName[1]) then Exit;
  for i := 2 to Length(AName) do
    if not IsIdentCharUK(AName[i]) then Exit;
  Result := True;
end;

// 'System.Classes', 'MyUnit' - Bezeichner mit Punkten dazwischen.
function IsDottedName(const AName: string): Boolean;
var
  Rest : string;
  P    : Integer;
begin
  Result := False;
  if AName = '' then Exit;
  Rest := AName;
  repeat
    P := Pos('.', Rest);
    if P = 0 then
      Exit(TUnitKnowledge.IsPlainIdent(Rest));
    if not TUnitKnowledge.IsPlainIdent(Copy(Rest, 1, P - 1)) then Exit;
    Rest := Copy(Rest, P + 1, MaxInt);
  until False;
end;

class function TUnitKnowledge.QuotedIdentOf(const AText: string): string;
var
  P1, P2 : Integer;
  S, T   : string;
begin
  Result := '';
  P1 := Pos('''', AText);
  if P1 = 0 then Exit;
  P2 := Pos('''', AText, P1 + 1);
  if P2 = 0 then Exit;
  if Pos('''', AText, P2 + 1) > 0 then
  begin
    // Mehr als zwei Hochkommas (eine Sprache mit Apostroph im Satz, etwa
    // franzoesisch "n'est"): nur, wenn der Text mit dem Bezeichner in
    // Hochkomma ENDET - so stehen alle E2003-Texte.
    T := TrimRight(AText);
    if (T = '') or (T[Length(T)] <> '''') then Exit;
    P2 := Length(T);
    P1 := P2 - 1;
    while (P1 > 0) and (T[P1] <> '''') do
      Dec(P1);
    if P1 = 0 then Exit;
    S := Copy(T, P1 + 1, P2 - P1 - 1);
  end
  else
    S := Copy(AText, P1 + 1, P2 - P1 - 1);
  if (S <> '') and (S[1] = '&') then
    Delete(S, 1, 1);
  if IsPlainIdent(S) then
    Result := S;
end;

// Die Felder einer Zeile (Trenner #9).
function SplitTabs(const ALine: string): TArray<string>;
var
  i, Start : Integer;
begin
  Result := nil;
  Start := 1;
  for i := 1 to Length(ALine) + 1 do
    if (i > Length(ALine)) or (ALine[i] = #9) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Copy(ALine, Start, i - Start);
      Start := i + 1;
    end;
end;

function OriginOf(const AText: string): TUnitOrigin;
begin
  if AText = 'P' then Result := uoProject
  else if AText = 'S' then Result := uoSearchPath
  else if AText = 'L' then Result := uoLibrary
  else if AText = 'I' then Result := uoIdePackage
  else Result := uoUnknown;
end;

class function TUnitKnowledge.ParseAnswer(const AText: string;
  AShortForm: Boolean; out AIndexing: Boolean): TArray<TUnitCandidate>;
var
  Lines  : TArray<string>;
  Line   : string;
  Cols   : TArray<string>;
  C      : TUnitCandidate;
  i, k   : Integer;
  Start  : Integer;
  Dup    : Boolean;
begin
  Result := nil;
  AIndexing := False;
  // Zeilen: #13#10 laut Vertrag; ein einzelnes #10 oder #13 vertraegt
  // der Leser auch.
  Lines := nil;
  Start := 1;
  for i := 1 to Length(AText) + 1 do
    if (i > Length(AText)) or (AText[i] = #10) or (AText[i] = #13) then
    begin
      SetLength(Lines, Length(Lines) + 1);
      Lines[High(Lines)] := Copy(AText, Start, i - Start);
      Start := i + 1;
    end;
  for Line in Lines do
  begin
    if Line = '' then Continue;
    if Line[1] = '#' then
    begin
      if SameText(Trim(Line), '#indexing') then
        AIndexing := True;
      Continue;
    end;
    Cols := SplitTabs(Line);
    C := Default(TUnitCandidate);
    C.UnitName := Trim(Cols[0]);
    if not IsDottedName(C.UnitName) then Continue;
    if Length(Cols) > 1 then C.Origin := OriginOf(Trim(Cols[1]));
    if Length(Cols) > 2 then C.Kind := Trim(Cols[2]);
    if Length(Cols) > 3 then C.Usage := StrToIntDef(Trim(Cols[3]), 0);
    if AShortForm and (Length(Cols) > 4) then
    begin
      C.ShortKnown := True;
      if (Trim(Cols[4]) = '1') and (Length(Cols) > 5)
         and IsDottedName(Trim(Cols[5])) then
      begin
        C.ShortAllowed := True;
        C.ShortName := Trim(Cols[5]);
      end;
    end;
    Dup := False;
    for k := 0 to High(Result) do
      if SameText(Result[k].UnitName, C.UnitName) then
        Dup := True;
    if Dup then Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := C;
  end;
end;

end.
