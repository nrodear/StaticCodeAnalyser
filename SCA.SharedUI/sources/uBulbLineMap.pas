unit uBulbLineMap;

// Gluehbirne "immer an" und in der Farbe des Schemas (Entscheide Nico
// 2026-12-18): der rechnende, getestete Teil. Das IDE-Plugin
// (uIDEFindingBulb) liefert Funde, Compiler-Meldungen und die Vorab-Fragen
// der Anbieter (uFindingActions.MayHaveFindingHelp/-CompilerHelp) und malt;
// hier steht, WELCHE Zeile eine Birne bekommt und in WELCHER Farbe.
//
// E1 FARBE: die Birne einer Zeile hat die Farbe der SCHWERSTEN Meldung mit
// Hilfe auf dieser Zeile - Fehler vor Warnung vor Hinweis -, gerechnet wie
// die Fundmarken (uAnalyserTheme.EditorAccent mit dem eingestellten Schema
// Standard/Grau/Gedaempft, hell/dunkel). Compiler-Meldungen: E und F sind
// Fehler, W Warnung, H Hinweis. Ohne Schwere (nur eine Code-Aktion ohne
// Meldung, E3) bleibt sie gelb wie bisher (CLR_BULB_DEFAULT).
//
// E2 IMMER AN: im Malmodus steht die Birne auf jeder Zeile, deren Fund oder
// Compiler-Meldung laut Vorab-Frage eine Hilfe haben KANN. Die Kandidaten
// (Zeile -> Schwere) rechnet BuildBulbLineMap EINMAL je Datei und Stand
// (Scan, Compilieren, An-/Abmelden eines Anbieters); der Malpfad schlaegt
// je Gutter-Zeile nur noch nach (TBulbLineMap.TryGet). Die Zeile ist die
// ANKERZEILE des Funds bzw. die GEMELDETE Zeile der Meldung - wie das
// Menue, das die Funde ueber die Zeilen des Scans findet; nach einer
// Bearbeitung oberhalb stimmen beide erst nach dem naechsten Scan bzw.
// Compilieren wieder (BEKANNTE GRENZE, wie Kontextmenue und Caret-Birne).
//
// Keine VCL ausser TColor, keine ToolsAPI.

interface

uses
  System.Generics.Collections,
  System.UITypes,          // TColor
  uMethodd12,              // TLeakFinding
  uAnalyserTypes,          // TFindingSeverity, SeverityFromKindLevel
  uAnalyserTheme,          // TEditorColorScheme, EditorAccent
  uCompilerMessageParse,   // TCompilerMessage
  uFindingActions;         // TCompilerMessageRef

type
  // Vorab-Fragen fuer BuildBulbLineMap/CaretBulbSeverity: im Plugin die der
  // Registry (TFindingActions), in den Tests Stummel.
  TBulbFindingProbe = reference to function(const AFinding: TLeakFinding): Boolean;
  TBulbNumberProbe  = reference to function(const ANumber: string): Boolean;

  // Zeilen einer Datei mit Birne und ihre Schwere (die staerkste je Zeile).
  TBulbLineMap = class
  private
    FLines : TDictionary<Integer, TFindingSeverity>;
  public
    constructor Create;
    destructor Destroy; override;
    // Zeile ALine (1-basiert; < 1 wird uebergangen) mit ASeverity; steht
    // sie schon da, bleibt die staerkere Schwere (BulbSeverityRank).
    procedure Note(ALine: Integer; ASeverity: TFindingSeverity);
    function TryGet(ALine: Integer; out ASeverity: TFindingSeverity): Boolean;
    function Contains(ALine: Integer): Boolean;
    function Count: Integer;
    // Alle Zeilen aufsteigend.
    function Lines: TArray<Integer>;
  end;

// Rang einer Schwere fuer die Birne: Fehler 3, Warnung 2, Hinweis 1, alles
// andere (unbekannt, Lesefehler) 0.
function BulbSeverityRank(ASeverity: TFindingSeverity): Integer;
// Die staerkere von A und B (bei gleichem Rang A).
function StrongerBulbSeverity(A, B: TFindingSeverity): TFindingSeverity;
// Schwere einer Compiler-Meldung aus dem Buchstaben ihrer Nummer: E und F
// Fehler, W Warnung, H Hinweis (Gross/Klein egal); sonst fsUnknown.
function CompilerNumberSeverity(const ANumber: string): TFindingSeverity;

// Die Kandidaten einer Datei (E2): jeder Fund mit Zeile >= 1, fuer den
// AFindingProbe ja sagt, an seiner Ankerzeile mit seiner Anzeige-Schwere
// (SeverityFromKindLevel, wie die Fundmarken); jede Meldung mit Zeile >= 1,
// fuer deren Nummer ANumberProbe ja sagt, an ihrer Zeile. nil-Funde und
// nil-Fragen zaehlen nicht. Der Aufrufer gibt nur Funde und Meldungen
// DIESER Datei und besitzt das Ergebnis.
function BuildBulbLineMap(const AFindings: TArray<TLeakFinding>;
  const AMessages: TArray<TCompilerMessage>;
  const AFindingProbe: TBulbFindingProbe;
  const ANumberProbe: TBulbNumberProbe): TBulbLineMap;

// Zeilen, deren Birne sich zwischen AOld und ANew aendert (neu, weg oder
// andere Schwere), aufsteigend. nil zaehlt als leer.
function ChangedBulbLines(AOld, ANew: TBulbLineMap): TArray<Integer>;

// Schwere der Birne an der Caret-Zeile, die die Anbieter selbst bestaetigt
// haben (E1, auch fuer den Fensterweg): die staerkste der Funde und
// Meldungen der Zeile, die laut Vorab-Frage eine Hilfe haben koennen; sagt
// keine Vorab-Frage ja (ein Anbieter ohne Vorab-Frage), die staerkste
// aller; ohne Fund und Meldung fsUnknown (gelb). Veraltete Meldungen
// (Stale) zaehlen nicht.
function CaretBulbSeverity(const AFindings: TArray<TLeakFinding>;
  const AMessages: TArray<TCompilerMessageRef>;
  const AFindingProbe: TBulbFindingProbe;
  const ANumberProbe: TBulbNumberProbe): TFindingSeverity;

// Fuellfarbe der Birne: EditorAccent der Schwere im Schema AScheme
// (ABgDark: dunkler Editor), ohne Rang (BulbSeverityRank = 0) das Gelb
// ADefault.
function BulbFillColor(ASeverity: TFindingSeverity;
  AScheme: TEditorColorScheme; ABgDark: Boolean; ADefault: TColor): TColor;

// Ob die Birne einer Zeile zu malen ist und mit welcher Schwere: die
// Caret-Birne (AHasSpot, ASpotSeverity) und die Kandidaten-Birne (AInMap,
// AMapSeverity) - beide da: die staerkere.
function CombineBulbSeverity(AHasSpot: Boolean; ASpotSeverity: TFindingSeverity;
  AInMap: Boolean; AMapSeverity: TFindingSeverity;
  out ASeverity: TFindingSeverity): Boolean;

implementation

uses
  System.SysUtils,
  System.Generics.Defaults;

{ TBulbLineMap }

constructor TBulbLineMap.Create;
begin
  inherited Create;
  FLines := TDictionary<Integer, TFindingSeverity>.Create;
end;

destructor TBulbLineMap.Destroy;
begin
  FLines.Free;
  inherited Destroy;
end;

procedure TBulbLineMap.Note(ALine: Integer; ASeverity: TFindingSeverity);
var
  Old : TFindingSeverity;
begin
  if ALine < 1 then Exit;
  if FLines.TryGetValue(ALine, Old) then
    FLines[ALine] := StrongerBulbSeverity(Old, ASeverity)
  else
    FLines.Add(ALine, ASeverity);
end;

function TBulbLineMap.TryGet(ALine: Integer;
  out ASeverity: TFindingSeverity): Boolean;
begin
  Result := FLines.TryGetValue(ALine, ASeverity);
end;

function TBulbLineMap.Contains(ALine: Integer): Boolean;
begin
  Result := FLines.ContainsKey(ALine);
end;

function TBulbLineMap.Count: Integer;
begin
  Result := FLines.Count;
end;

function TBulbLineMap.Lines: TArray<Integer>;
begin
  Result := FLines.Keys.ToArray;
  TArray.Sort<Integer>(Result);
end;

{ Schwere }

function BulbSeverityRank(ASeverity: TFindingSeverity): Integer;
begin
  case ASeverity of
    fsError   : Result := 3;
    fsWarning : Result := 2;
    fsHint    : Result := 1;
  else
    Result := 0;
  end;
end;

function StrongerBulbSeverity(A, B: TFindingSeverity): TFindingSeverity;
begin
  if BulbSeverityRank(B) > BulbSeverityRank(A) then
    Result := B
  else
    Result := A;
end;

function CompilerNumberSeverity(const ANumber: string): TFindingSeverity;
begin
  Result := fsUnknown;
  if ANumber = '' then Exit;
  case UpCase(ANumber[1]) of
    'E', 'F' : Result := fsError;
    'W'      : Result := fsWarning;
    'H'      : Result := fsHint;
  end;
end;

{ Kandidaten }

function BuildBulbLineMap(const AFindings: TArray<TLeakFinding>;
  const AMessages: TArray<TCompilerMessage>;
  const AFindingProbe: TBulbFindingProbe;
  const ANumberProbe: TBulbNumberProbe): TBulbLineMap;
var
  F : TLeakFinding;
  M : TCompilerMessage;
begin
  Result := TBulbLineMap.Create;
  try
    if Assigned(AFindingProbe) then
      for F in AFindings do
        if Assigned(F) and (F.LineInt >= 1) and AFindingProbe(F) then
          Result.Note(F.LineInt, SeverityFromKindLevel(F.Kind, F.Severity));
    if Assigned(ANumberProbe) then
      for M in AMessages do
        if (M.Line >= 1) and (M.Number <> '') and ANumberProbe(M.Number) then
          Result.Note(M.Line, CompilerNumberSeverity(M.Number));
  except
    Result.Free;
    raise;
  end;
end;

// True, wenn ALine in AMap steht; ASeverity dann ihre Schwere. nil: nie.
function LineOf(AMap: TBulbLineMap; ALine: Integer;
  out ASeverity: TFindingSeverity): Boolean;
begin
  ASeverity := fsUnknown;
  Result := Assigned(AMap) and AMap.TryGet(ALine, ASeverity);
end;

function ChangedBulbLines(AOld, ANew: TBulbLineMap): TArray<Integer>;
var
  All     : TDictionary<Integer, Boolean>;
  L       : Integer;
  InOld   : Boolean;
  InNew   : Boolean;
  SOld    : TFindingSeverity;
  SNew    : TFindingSeverity;
  Changed : TList<Integer>;
begin
  All := TDictionary<Integer, Boolean>.Create;
  Changed := TList<Integer>.Create;
  try
    if Assigned(AOld) then
      for L in AOld.Lines do
        All.AddOrSetValue(L, True);
    if Assigned(ANew) then
      for L in ANew.Lines do
        All.AddOrSetValue(L, True);
    for L in All.Keys do
    begin
      InOld := LineOf(AOld, L, SOld);
      InNew := LineOf(ANew, L, SNew);
      if (InOld <> InNew) or (SOld <> SNew) then
        Changed.Add(L);
    end;
    Changed.Sort;
    Result := Changed.ToArray;
  finally
    Changed.Free;
    All.Free;
  end;
end;

function CaretBulbSeverity(const AFindings: TArray<TLeakFinding>;
  const AMessages: TArray<TCompilerMessageRef>;
  const AFindingProbe: TBulbFindingProbe;
  const ANumberProbe: TBulbNumberProbe): TFindingSeverity;
var
  F       : TLeakFinding;
  M       : TCompilerMessageRef;
  S       : TFindingSeverity;
  Helped  : TFindingSeverity;
  AnyHelp : Boolean;
  All     : TFindingSeverity;
begin
  Helped  := fsUnknown;
  All     := fsUnknown;
  AnyHelp := False;
  for F in AFindings do
  begin
    if not Assigned(F) then Continue;
    S := SeverityFromKindLevel(F.Kind, F.Severity);
    All := StrongerBulbSeverity(All, S);
    if Assigned(AFindingProbe) and AFindingProbe(F) then
    begin
      AnyHelp := True;
      Helped  := StrongerBulbSeverity(Helped, S);
    end;
  end;
  for M in AMessages do
  begin
    if M.Stale or (M.Number = '') then Continue;
    S := CompilerNumberSeverity(M.Number);
    All := StrongerBulbSeverity(All, S);
    if Assigned(ANumberProbe) and ANumberProbe(M.Number) then
    begin
      AnyHelp := True;
      Helped  := StrongerBulbSeverity(Helped, S);
    end;
  end;
  if AnyHelp then
    Result := Helped
  else
    Result := All;
end;

function BulbFillColor(ASeverity: TFindingSeverity;
  AScheme: TEditorColorScheme; ABgDark: Boolean; ADefault: TColor): TColor;
begin
  if BulbSeverityRank(ASeverity) = 0 then
    Result := ADefault
  else
    Result := EditorAccent(ASeverity, AScheme, ABgDark);
end;

function CombineBulbSeverity(AHasSpot: Boolean; ASpotSeverity: TFindingSeverity;
  AInMap: Boolean; AMapSeverity: TFindingSeverity;
  out ASeverity: TFindingSeverity): Boolean;
begin
  Result := AHasSpot or AInMap;
  if AHasSpot and AInMap then
    ASeverity := StrongerBulbSeverity(ASpotSeverity, AMapSeverity)
  else if AHasSpot then
    ASeverity := ASpotSeverity
  else if AInMap then
    ASeverity := AMapSeverity
  else
    ASeverity := fsUnknown;
end;

end.
