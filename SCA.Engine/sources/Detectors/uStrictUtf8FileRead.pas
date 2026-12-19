unit uStrictUtf8FileRead;

// SCA220 StrictUtf8FileRead (Hint, Bug): eine Datei wird streng als UTF-8
// gelesen, ohne dass ein try..except den Lesefehler abfaengt.
//
// TEncoding.UTF8 ist ein TUTF8Encoding mit MB_ERR_INVALID_CHARS
// (System.SysUtils.pas, constructor TUTF8Encoding.Create). Enthaelt die
// Datei auch nur ein Byte, das kein gueltiges UTF-8 ist - jede ANSI-Datei
// mit Umlaut, jede UTF-16-Datei mit BOM -, liefert MultiByteToWideChar 0
// und TEncoding.GetString wirft EEncodingError "No mapping for the Unicode
// character exists in the target multi-byte code page" (deutsch "Keine
// Zuordnung fuer Unicode-Zeichen in der Multibyte-Zielcodeseite
// vorhanden"). Anlass: ein IDE-Plugin las so eine fremde Logdatei im
// Compile-Notifier; die Ausnahme brach jeden Bau mit "[Fataler Fehler]" ab
// (Konzept_SCA219_220_2026-12-19, SCA219 meldet die Notifier-Seite).
//
// Erkennung: Aufrufe mit einer strengen UTF-8-Kodierung als zweitem
// Argument
//   X.LoadFromFile(F, ENC), X.LoadFromStream(S, ENC)        (TStrings)
//   TFile.ReadAllText(F, ENC), TFile.ReadAllLines(F, ENC)   (IOUtils)
//   TStreamReader.Create(F, ENC ...)                        (Classes)
//   TMemIniFile.Create(F, ENC ...)  (liest per TStringList.LoadFromFile)
// ENC = TEncoding.UTF8 (auch qualifiziert), TUTF8Encoding.Create,
// TUTF8Encoding.Create(True|False). NICHT gemeldet: die tolerante Instanz
// TUTF8Encoding.Create(CP_UTF8, 0, 0), eine Kodierung ueber eine Variable,
// Lesen ohne Kodierung (BOM-Erkennung + ANSI) und alles Schreiben.
//
// Schutz: der Aufruf steht im try-Teil eines try..except im selben
// Routinenrumpf (jede Art Handler zaehlt - wer faengt, hat entschieden).
// Ein Aufruf im Handler selbst ist ungeschuetzt. Ein try..except beim
// AUFRUFER ist nicht sichtbar - darum nur Hinweis-Stufe.
//
// Keine Editorhilfe: es gibt keine Ein-Zeilen-Ersetzung mit gleicher
// Bedeutung (Beleg im Konzept und in uTestStrictUtf8FileRead.Rtl_*):
// ohne Kodierung liest eine UTF-8-Datei ohne BOM als ANSI, die tolerante
// TUTF8Encoding-Instanz muss der Aufrufer selbst freigeben.

interface

uses
  System.SysUtils, System.Generics.Collections,
  uAstNode, uSCAConsts, uMethodd12;

type
  TStrictUtf8FileReadDetector = class
  public
    class procedure AnalyzeUnit(UnitNode: TAstNode; const FileName: string;
      Results: TObjectList<TLeakFinding>);
  end;

// Rein, fuer Tests: erster strenger UTF-8-Lesezugriff im flachen Text
// ACode; ASink bekommt den Aufruf ('LoadFromFile', 'TFile.ReadAllText' ...).
function FindStrictUtf8Read(const ACode: string; out ASink: string): Boolean;

implementation

uses
  uDetectorUtils;

type
  TSinkRow = record
    Needle : string;   // klein, ohne Leerraum, endet auf '('
    Shown  : string;
  end;

const
  SINKS: array[0..5] of TSinkRow = (
    (Needle: 'loadfromfile(';          Shown: 'LoadFromFile'),
    (Needle: 'loadfromstream(';        Shown: 'LoadFromStream'),
    (Needle: 'tfile.readalltext(';     Shown: 'TFile.ReadAllText'),
    (Needle: 'tfile.readalllines(';    Shown: 'TFile.ReadAllLines'),
    (Needle: 'tstreamreader.create(';  Shown: 'TStreamReader.Create'),
    (Needle: 'tmeminifile.create(';    Shown: 'TMemIniFile.Create')
  );

// Klein, Literale geleert, ohne Leerraum.
function Normalize(const ACode: string): string;
var
  S  : string;
  Ch : Char;
  SB : TStringBuilder;
begin
  S := LowerCase(TDetectorUtils.BlankStringLiterals(ACode));
  SB := TStringBuilder.Create(Length(S));
  try
    for Ch in S do
      if not CharInSet(Ch, [' ', #9, #10, #13]) then
        SB.Append(Ch);
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function IsStrictUtf8Arg(const AArg: string): Boolean;
begin
  Result := (AArg = 'tencoding.utf8') or AArg.EndsWith('.tencoding.utf8')
    or (AArg = 'tutf8encoding.create') or (AArg = 'tutf8encoding.create()')
    or (AArg = 'tutf8encoding.create(true)')
    or (AArg = 'tutf8encoding.create(false)')
    or AArg.EndsWith('.tutf8encoding.create');
end;

// Argumentliste ab der oeffnenden Klammer AOpen (exklusiv) bis zur
// passenden schliessenden.
function ArgsAt(const S: string; AOpen: Integer): string;
var
  Depth, I : Integer;
begin
  Depth := 1;
  for I := AOpen + 1 to Length(S) do
  begin
    if S[I] = '(' then Inc(Depth)
    else if S[I] = ')' then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(Copy(S, AOpen + 1, I - AOpen - 1));
    end;
  end;
  Result := Copy(S, AOpen + 1, MaxInt);
end;

function SinkHitAt(const S: string; const ARow: TSinkRow; AFrom: Integer;
  out ANext: Integer): Boolean;
var
  P    : Integer;
  Args : TArray<string>;
begin
  Result := False;
  P := Pos(ARow.Needle, S, AFrom);
  ANext := 0;
  if P = 0 then Exit;
  ANext := P + 1;
  if (P > 1) and TDetectorUtils.IsIdentChar(S[P - 1]) then Exit;
  Args := TDetectorUtils.SplitTopLevelArgs(
    ArgsAt(S, P + Length(ARow.Needle) - 1));
  Result := (Length(Args) >= 2) and IsStrictUtf8Arg(Trim(Args[1]));
end;

function FindStrictUtf8Read(const ACode: string; out ASink: string): Boolean;
var
  S         : string;
  Row       : TSinkRow;
  From, Nxt : Integer;
begin
  ASink := '';
  if Pos('utf8', LowerCase(ACode)) = 0 then Exit(False);
  S := Normalize(ACode);
  for Row in SINKS do
  begin
    From := 1;
    while From > 0 do
    begin
      if SinkHitAt(S, Row, From, Nxt) then
      begin
        ASink := Row.Shown;
        Exit(True);
      end;
      From := Nxt;
    end;
  end;
  Result := False;
end;

// Flacher Code-Text eines Anweisungsknotens.
function CodeOf(Node: TAstNode): string;
begin
  case Node.Kind of
    nkCall:
      Result := Node.Name;
    nkAssign, nkIfStmt, nkWhileStmt, nkCaseStmt, nkForStmt, nkExit:
      Result := Node.TypeRef;
  else
    Result := '';
  end;
end;

procedure Report(Node, Method: TAstNode; const FileName, ASink: string;
  Results: TObjectList<TLeakFinding>);
var
  MName : string;
begin
  MName := '';
  if Method <> nil then MName := Method.Name;
  Results.Add(TLeakFinding.New(FileName, MName, Node.Line,
    Format('%s reads the file strictly as UTF-8 outside try..except - a ' +
      'UTF-16 or ANSI file raises EEncodingError "No mapping for the ' +
      'Unicode character exists in the target multi-byte code page"; ' +
      'catch it or read tolerantly (BOM detection, UTF-8 with fallback)',
      [ASink]),
    fkStrictUtf8FileRead));
end;

procedure Walk(Node, Method: TAstNode; AGuarded: Boolean;
  const FileName: string; Results: TObjectList<TLeakFinding>);
var
  Child : TAstNode;
  Sink  : string;
  Inner : Boolean;
begin
  if Node.Kind = nkMethod then
  begin
    Method := Node;
    AGuarded := False;
  end;
  if (not AGuarded) and FindStrictUtf8Read(CodeOf(Node), Sink) then
    Report(Node, Method, FileName, Sink, Results);
  for Child in Node.Children do
  begin
    // try-Teil eines try..except ist geschuetzt, der Handler nicht.
    Inner := AGuarded or ((Node.Kind = nkTryExcept)
      and (Child.Kind <> nkExceptBlock));
    Walk(Child, Method, Inner, FileName, Results);
  end;
end;

class procedure TStrictUtf8FileReadDetector.AnalyzeUnit(UnitNode: TAstNode;
  const FileName: string; Results: TObjectList<TLeakFinding>);
begin
  if UnitNode = nil then Exit;
  Walk(UnitNode, nil, False, FileName, Results);
end;

end.
