unit uCompilerMessageParse;

// Editorhilfen fuer Compiler-Meldungen, Stufe 1 (Konzept_CompilerMeldungen_
// Editorhilfen_2026-12-16.md, lokal): zerlegt den Text des Build-Reiters im
// IDE-Meldungsfenster (Weg A, E1) in Meldungen. Fuer ein spaeteres
// --compiler-log (E6) versteht der Zerleger auch die Zeilen von dcc32 auf der
// Kommandozeile und von msbuild.
//
// EIGENER KANAL (E3): kein TLeakFinding, keine Fund-Art. Nichts hiervon
// erreicht Scan, SARIF, Baseline oder Fundzahlen.
//
// Nur plattformneutrale RTL - die Engine wird auch fuer Linux64 gebaut.
// Kein Zustand auf Unit-Ebene: jeder Aufruf baut seine Muster selbst.
//
// Erkannte Meldungsformen (Nummer immer [EFWH] + vier Ziffern):
//   IDE      [dcc32 Warnung] uX.pas(16): W1035 Text
//   IDE      [dcc32 Schwerwiegender Fehler] F1026 Text   (ohne Position)
//   dcc-CLI  Sub\uX.pas(16) Warning: W1035 Text
//   dcc-CLI  Fatal: F2613 Text                          (ohne Position)
//   msbuild  D:\p\uX.pas(16,3): warning W1035: Text [D:\p\x.dproj]
// Die ART kommt aus dem Buchstaben der Nummer, nie aus dem Wort davor. Das
// Wort ('Warnung', 'Warning', ...) entscheidet nur die Sprache: Argumente
// (Text in Anfuehrung) werden nur fuer DE und EN ausgewertet (E5); bei
// unbekannter Sprache bleiben Werkzeug, Datei, Zeile und Nummer.
//
// Rahmen des Meldungsfensters (DE gemessen, EN nach demselben Muster):
//   'Abhaengigkeiten des Projekts ...' / 'Checking project dependencies'
//   'Erzeugen von X.dproj (...)'    / 'Building X.dproj (...)'    -> Build
//   'Compilieren von X.dproj (...)' / 'Compiling X.dproj (...)'   -> Make
//   'dcc32 Befehlszeile fuer ...'   / 'dcc32 command line for ...' + einge-
//   rueckter Block; darin '-B' -> Build, '-M' -> Make.
// Sieht der Zerleger beides, gewinnt Make: ein Build behauptet "alle anderen
// Dateien sind jetzt sauber", ein Make behauptet nichts - im Zweifel das
// Schwaechere. Zeilen der Bruecke ('[Claude] ...') zaehlen nie.

interface

uses
  System.SysUtils;

type
  TCompilerMessageKind = (cmkHint, cmkWarning, cmkError, cmkFatal);
  TCompilerMessageLang = (cmlUnknown, cmlGerman, cmlEnglish);
  TCompilerRunKind     = (crkUnknown, crkBuild, crkMake);

  TCompilerMessage = record
    Tool     : string;  // 'dcc32', 'dcc64', 'dccaarm64'; '' bei dcc-CLI/msbuild
    FileName : string;  // Dateiname wie gemeldet, ohne Pfad
    Path     : string;  // Datei wie gemeldet, wenn sie einen Pfad traegt; sonst ''
    Line     : Integer; // 1-basiert; 0 = Meldung ohne Position
    Col      : Integer; // 1-basiert; 0 = keine Spalte gemeldet (IDE: nie)
    Number   : string;  // 'W1035'
    Kind     : TCompilerMessageKind; // aus dem Buchstaben der Nummer
    Lang     : TCompilerMessageLang; // aus dem Wort vor der Nummer
    Text     : string;  // Text nach der Nummer (msbuild: ohne ' [x.dproj]')
    Args     : TArray<string>; // Inhalte in Anfuehrung; nur DE/EN, sonst nil
    Children : TArray<string>; // eingerueckte Folgezeilen, getrimmt
    // Text der gemeldeten Zeile zum Zeitpunkt des Lesens - fuer den
    // Zeilenabgleich, wenn sich die Datei seither geaendert hat (Stufe 3,
    // uCompilerMessageResolve.CompilerMessagesAtLine). Der Zerleger laesst
    // ihn leer; TCompilerMessageStore.NoteText setzt ihn.
    LineText : string;
  end;

  TCompilerOutput = record
    RunKind  : TCompilerRunKind;
    HasFrame : Boolean; // Rahmen des Meldungsfensters gesehen
    Messages : TArray<TCompilerMessage>;
    function HasErrors: Boolean;       // mindestens ein E- oder F-Eintrag
    // Nur ein fehlerfreier Build ist vollstaendig: bricht dcc ab, fehlen die
    // Meldungen aller Units, die er nicht mehr erreicht hat.
    function IsCompleteBuild: Boolean;
  end;

// Ganzer Text (CRLF, LF oder CR). Doppelte Meldungen (msbuild wiederholt sie
// in der Zusammenfassung) zaehlen einmal.
function ParseCompilerOutput(const AText: string): TCompilerOutput;

// Eine einzelne Zeile; False fuer alles, was keine Meldung ist.
function TryParseCompilerMessage(const ALine: string;
  out AMsg: TCompilerMessage): Boolean;

// Inhalte in 'einfachen' Hochkommas sowie deutscher typografischer
// Anfuehrung (U+201E..U+201C, U+201A..U+2018). Ein Apostroph mitten im Wort
// (doesn't) oeffnet nichts.
function ExtractQuotedArgs(const AText: string): TArray<string>;

implementation

uses
  System.StrUtils, System.Character, System.RegularExpressions,
  System.Generics.Collections;

const
  BRIDGE_PREFIX = '[Claude]';
  DEPS_DE       = 'Abh' + #$00E4 + 'ngigkeiten des Projekts';
  DEPS_EN       = 'Checking project dependencies';
  WORDS_DE : array[0..5] of string = ('Warnung', 'Hinweis', 'Fehler',
    'Schwerwiegender Fehler', 'Fataler Fehler', 'Schwerwiegend');
  WORDS_EN : array[0..4] of string = ('Warning', 'Hint', 'Error', 'Fatal',
    'Fatal Error');
  BUILD_WORDS : array[0..1] of string = ('Erzeugen von', 'Building');
  LINE_BREAKS : array[0..2] of string = (#13#10, #10, #13);

  RX_NR   = '([EFWH]\d{4})';
  RX_POS  = '\((\d+)(?:,(\d+))?\)';
  RX_TEXT = ':?(?:\s+(.*))?$';
  RX_TOOL = '^\[([^\s\]]+) ([^\]]+)\]\s*';

type
  // Gruppennummern je Zeilenform; 0 = Feld kommt in dieser Form nicht vor.
  TGroupMap = record
    ToolG, WordG, FileG, LineG, ColG, NumberG, TextG: Integer;
    ProjSuffix: Boolean; // msbuild haengt ' [x.dproj]' an
  end;

  TLinePatterns = record
    IdePos, IdeNoPos, MsBuild, CliPos, CliNoPos: TRegEx;
    FrameRun, CmdHead, DccExe: TRegEx;
  end;

const
  MAP_IDE_POS   : TGroupMap = (ToolG: 1; WordG: 2; FileG: 3; LineG: 4; ColG: 5;
    NumberG: 6; TextG: 7; ProjSuffix: False);
  MAP_IDE_NOPOS : TGroupMap = (ToolG: 1; WordG: 2; FileG: 0; LineG: 0; ColG: 0;
    NumberG: 3; TextG: 4; ProjSuffix: False);
  MAP_MSBUILD   : TGroupMap = (ToolG: 0; WordG: 4; FileG: 1; LineG: 2; ColG: 3;
    NumberG: 5; TextG: 6; ProjSuffix: True);
  MAP_CLI_POS   : TGroupMap = (ToolG: 0; WordG: 4; FileG: 1; LineG: 2; ColG: 3;
    NumberG: 5; TextG: 6; ProjSuffix: False);
  MAP_CLI_NOPOS : TGroupMap = (ToolG: 0; WordG: 1; FileG: 0; LineG: 0; ColG: 0;
    NumberG: 2; TextG: 3; ProjSuffix: False);

function MakePatterns: TLinePatterns;
begin
  Result.IdePos   := TRegEx.Create(RX_TOOL + '(.+?)' + RX_POS + ':\s*' + RX_NR + RX_TEXT);
  Result.IdeNoPos := TRegEx.Create(RX_TOOL + RX_NR + RX_TEXT);
  Result.MsBuild  := TRegEx.Create('^(.+?)' + RX_POS + '\s*:\s*([^:]*?)\s*' + RX_NR +
    '\s*:\s*(.*)$');
  Result.CliPos   := TRegEx.Create('^(.+?)' + RX_POS + '\s+([^:()]+?)\s*:\s*' + RX_NR + RX_TEXT);
  Result.CliNoPos := TRegEx.Create('^([^\s:\[(][^:\[()]{0,40}?)\s*:\s*' + RX_NR + RX_TEXT);
  Result.FrameRun := TRegEx.Create('^(Erzeugen von|Building|Compilieren von|Compiling) .+\(.+\)$');
  Result.CmdHead  := TRegEx.Create('^(\S+) (Befehlszeile f|command line for)', [roIgnoreCase]);
  Result.DccExe   := TRegEx.Create('\bdcc[a-z0-9]*\.exe\b', [roIgnoreCase]);
end;

function GroupText(const M: TMatch; AIndex: Integer): string;
begin
  // Delphi zaehlt nicht teilnehmende Gruppen am Ende nicht mit - ohne die
  // Count-Pruefung wirft Groups[i] "Index ausserhalb des Bereichs".
  if (AIndex > 0) and (AIndex < M.Groups.Count) and M.Groups[AIndex].Success then
    Result := M.Groups[AIndex].Value
  else
    Result := '';
end;

function IsIndented(const ARaw: string): Boolean;
begin
  Result := (ARaw <> '') and ((ARaw[1] = ' ') or (ARaw[1] = #9));
end;

function KindOfLetter(ALetter: Char): TCompilerMessageKind;
begin
  case ALetter of
    'E': Result := cmkError;
    'F': Result := cmkFatal;
    'W': Result := cmkWarning;
  else
    Result := cmkHint; // RX_NR laesst nur E, F, W, H durch
  end;
end;

function LangOfWord(const AWord: string): TCompilerMessageLang;
begin
  if MatchText(AWord, WORDS_DE) then
    Result := cmlGerman
  else if MatchText(AWord, WORDS_EN) then
    Result := cmlEnglish
  else
    Result := cmlUnknown;
end;

function StripProjectSuffix(const AText: string): string;
var
  P: Integer;
begin
  Result := AText;
  if not EndsText('proj]', Result) then
    Exit;
  P := LastDelimiter('[', Result);
  if (P > 1) and (Result[P - 1] = ' ') then
    Result := TrimRight(Copy(Result, 1, P - 1));
end;

// Beide Trenner von Hand: ExtractFileName kennt unter Linux nur '/', die
// gemeldeten Pfade stammen aber von Windows.
procedure SetFileRef(var AMsg: TCompilerMessage; const AReported: string);
var
  P: Integer;
begin
  P := LastDelimiter('\/', AReported);
  if P > 0 then
  begin
    AMsg.Path     := AReported;
    AMsg.FileName := Copy(AReported, P + 1, MaxInt);
  end
  else
  begin
    AMsg.Path     := '';
    AMsg.FileName := AReported;
  end;
end;

function BuildMessage(const M: TMatch; const AMap: TGroupMap): TCompilerMessage;
begin
  Result := Default(TCompilerMessage);
  Result.Tool := GroupText(M, AMap.ToolG);
  SetFileRef(Result, Trim(GroupText(M, AMap.FileG)));
  Result.Line   := StrToIntDef(GroupText(M, AMap.LineG), 0);
  Result.Col    := StrToIntDef(GroupText(M, AMap.ColG), 0);
  Result.Number := GroupText(M, AMap.NumberG);
  Result.Kind   := KindOfLetter(Result.Number[1]);
  Result.Lang   := LangOfWord(Trim(GroupText(M, AMap.WordG)));
  Result.Text   := Trim(GroupText(M, AMap.TextG));
  if AMap.ProjSuffix then
    Result.Text := StripProjectSuffix(Result.Text);
  if Result.Lang <> cmlUnknown then
    Result.Args := ExtractQuotedArgs(Result.Text);
end;

function TryMatchInto(const ARegEx: TRegEx; const ALine: string;
  const AMap: TGroupMap; var AMsg: TCompilerMessage): Boolean;
var
  M: TMatch;
begin
  M := ARegEx.Match(ALine);
  Result := M.Success;
  if Result then
    AMsg := BuildMessage(M, AMap);
end;

function TryParseTrimmed(const P: TLinePatterns; const T: string;
  var AMsg: TCompilerMessage): Boolean;
begin
  if StartsText(BRIDGE_PREFIX, T) then
    Exit(False);
  if StartsStr('[', T) then
    Exit(TryMatchInto(P.IdePos, T, MAP_IDE_POS, AMsg)
      or TryMatchInto(P.IdeNoPos, T, MAP_IDE_NOPOS, AMsg));
  Result := TryMatchInto(P.MsBuild, T, MAP_MSBUILD, AMsg)
    or TryMatchInto(P.CliPos, T, MAP_CLI_POS, AMsg)
    or TryMatchInto(P.CliNoPos, T, MAP_CLI_NOPOS, AMsg);
end;

function MessageKey(const AMsg: TCompilerMessage): string;
begin
  Result := AMsg.Tool + #1 + AMsg.Path + #1 + AMsg.FileName + #1 +
    IntToStr(AMsg.Line) + #1 + IntToStr(AMsg.Col) + #1 + AMsg.Number + #1 + AMsg.Text;
end;

{ ---- Argumente ---- }

function IsWordChar(const AText: string; AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 1) and (AIndex <= Length(AText)) and AText[AIndex].IsLetterOrDigit;
end;

function IsArgOpener(const AText: string; AIndex: Integer; out ACloser: Char): Boolean;
begin
  ACloser := #0;
  Result := True;
  case AText[AIndex] of
    '''':    ACloser := '''';
    #$201E:  ACloser := #$201C;
    #$201A:  ACloser := #$2018;
  else
    Result := False;
  end;
  if Result and (ACloser = '''') then
    Result := not IsWordChar(AText, AIndex - 1);
end;

function FindArgCloser(const AText: string; AStart: Integer; ACloser: Char): Integer;
var
  K: Integer;
begin
  for K := AStart to Length(AText) do
    if (AText[K] = ACloser)
      and ((ACloser <> '''') or not IsWordChar(AText, K + 1)) then
      Exit(K);
  Result := 0;
end;

function ExtractQuotedArgs(const AText: string): TArray<string>;
var
  I, J   : Integer;
  Closer : Char;
begin
  Result := nil;
  I := 1;
  while I <= Length(AText) do
  begin
    J := 0;
    if IsArgOpener(AText, I, Closer) then
      J := FindArgCloser(AText, I + 1, Closer);
    if J > 0 then
    begin
      Result := Result + [Copy(AText, I + 1, J - I - 1)];
      I := J + 1;
    end
    else
      Inc(I);
  end;
end;

{ ---- Zerleger fuer den ganzen Text ---- }

type
  TOutputParser = class
  strict private
    FPatterns : TLinePatterns;
    FList     : TList<TCompilerMessage>;
    FSeen     : TDictionary<string, Boolean>;
    FLast     : Integer; // Ziel fuer Kindzeilen; -1 = keines
    FInCmd    : Boolean; // im eingerueckten Befehlszeilen-Block
    FInDccCmd : Boolean; // ... und der Block gehoert zu dcc
    FSawBuild : Boolean;
    FSawMake  : Boolean;
    FHasFrame : Boolean;
    procedure ParseLine(const ARaw: string);
    function TryCommandHead(const T: string): Boolean;
    procedure NoteFrameLine(const T: string);
    procedure ScanRunFlags(const T: string);
    procedure AddMessage(const AMsg: TCompilerMessage);
    procedure AddChild(const T: string);
    function RunKind: TCompilerRunKind;
  public
    constructor Create;
    destructor Destroy; override;
    function Parse(const AText: string): TCompilerOutput;
  end;

constructor TOutputParser.Create;
begin
  inherited Create;
  FPatterns := MakePatterns;
  FList := TList<TCompilerMessage>.Create;
  FSeen := TDictionary<string, Boolean>.Create;
  FLast := -1;
end;

destructor TOutputParser.Destroy;
begin
  FSeen.Free;
  FList.Free;
  inherited;
end;

function TOutputParser.Parse(const AText: string): TCompilerOutput;
var
  Text, Line: string;
begin
  Text := AText;
  if StartsStr(#$FEFF, Text) then
    Delete(Text, 1, 1);
  for Line in Text.Split(LINE_BREAKS) do
    ParseLine(Line);
  Result.RunKind  := RunKind;
  Result.HasFrame := FHasFrame;
  Result.Messages := FList.ToArray;
end;

// Reihenfolge zaehlt: der Befehlszeilen-Block schluckt eingerueckte Zeilen,
// eine Meldung geht vor dem Rahmen, ein dcc-Echo (msbuild) vor der Kindzeile.
procedure TOutputParser.ParseLine(const ARaw: string);
var
  T   : string;
  Msg : TCompilerMessage;
begin
  T := Trim(ARaw);
  if T = '' then
    Exit;
  if FInCmd and IsIndented(ARaw) then
  begin
    if FInDccCmd then
      ScanRunFlags(T);
    Exit;
  end;
  FInCmd := False;
  Msg := Default(TCompilerMessage);
  if TryParseTrimmed(FPatterns, T, Msg) then
    AddMessage(Msg)
  else if TryCommandHead(T) then
    FLast := -1
  else if FPatterns.DccExe.IsMatch(T) then
    ScanRunFlags(T)
  else if IsIndented(ARaw) then
    AddChild(T)
  else
    NoteFrameLine(T);
end;

function TOutputParser.TryCommandHead(const T: string): Boolean;
var
  M: TMatch;
begin
  M := FPatterns.CmdHead.Match(T);
  Result := M.Success;
  if Result then
  begin
    FInCmd    := True;
    FInDccCmd := StartsText('dcc', M.Groups[1].Value);
    FHasFrame := True;
  end;
end;

procedure TOutputParser.NoteFrameLine(const T: string);
var
  M: TMatch;
begin
  FLast := -1;
  if StartsText(DEPS_DE, T) or StartsText(DEPS_EN, T) then
  begin
    FHasFrame := True;
    Exit;
  end;
  M := FPatterns.FrameRun.Match(T);
  if not M.Success then
    Exit;
  FHasFrame := True;
  if MatchStr(M.Groups[1].Value, BUILD_WORDS) then
    FSawBuild := True
  else
    FSawMake := True;
end;

procedure TOutputParser.ScanRunFlags(const T: string);
var
  Tok: string;
begin
  for Tok in T.Split([' ']) do
    if SameText(Tok, '-B') then
      FSawBuild := True
    else if SameText(Tok, '-M') then
      FSawMake := True;
end;

procedure TOutputParser.AddMessage(const AMsg: TCompilerMessage);
var
  Key: string;
begin
  Key := MessageKey(AMsg);
  if FSeen.ContainsKey(Key) then
  begin
    FLast := -1; // Wiederholung: Kindzeilen hat schon die erste bekommen
    Exit;
  end;
  FSeen.Add(Key, True);
  FLast := FList.Add(AMsg);
end;

procedure TOutputParser.AddChild(const T: string);
var
  Msg: TCompilerMessage;
begin
  if FLast < 0 then
    Exit;
  Msg := FList[FLast];
  Msg.Children := Msg.Children + [T];
  FList[FLast] := Msg;
end;

function TOutputParser.RunKind: TCompilerRunKind;
begin
  if FSawMake then
    Result := crkMake
  else if FSawBuild then
    Result := crkBuild
  else
    Result := crkUnknown;
end;

{ ---- TCompilerOutput ---- }

function TCompilerOutput.HasErrors: Boolean;
var
  M: TCompilerMessage;
begin
  for M in Messages do
    if M.Kind in [cmkError, cmkFatal] then
      Exit(True);
  Result := False;
end;

function TCompilerOutput.IsCompleteBuild: Boolean;
begin
  Result := (RunKind = crkBuild) and not HasErrors;
end;

{ ---- oeffentliche Funktionen ---- }

function ParseCompilerOutput(const AText: string): TCompilerOutput;
var
  P: TOutputParser;
begin
  P := TOutputParser.Create;
  try
    Result := P.Parse(AText);
  finally
    P.Free;
  end;
end;

function TryParseCompilerMessage(const ALine: string;
  out AMsg: TCompilerMessage): Boolean;
begin
  AMsg := Default(TCompilerMessage);
  Result := TryParseTrimmed(MakePatterns, Trim(ALine), AMsg);
end;

end.
