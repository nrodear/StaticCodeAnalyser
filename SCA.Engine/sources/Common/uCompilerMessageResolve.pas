unit uCompilerMessageResolve;

// Editorhilfen fuer Compiler-Meldungen, Stufe 2: die reinen Stuecke des
// Lesers im IDE-Plugin (uIDECompilerMessages), ohne ToolsAPI und damit
// ohne IDE testbar.
//
//   - Pfadaufloesung: das Meldungsfenster nennt nur den Dateinamen
//     (Konzept, Stufe 0 - Messprotokoll: 'uDccSub.pas' fuer Sub\uDccSub.pas).
//     Der Leser sammelt die Module der Projekte der Gruppe und die offenen
//     Dateien als Kandidaten; genau EIN Kandidat mit diesem Namen loest auf.
//     Mehrere (gleicher Name in zwei Ordnern) bleiben unaufgeloest - raten
//     hiesse, Meldungen an die falsche Datei zu haengen.
//   - Laufart: der Rahmen im Text (Zerleger) und der Modus, den die IDE dem
//     Compile-Notifier meldet, werden zusammengefuehrt. Widersprechen sie
//     sich, gilt Make - das Schwaechere (wie im Zerleger).
//   - Text-Hash: derselbe Hash fuer den Editor-Puffer (UTF-8 ohne BOM) und
//     die Datei auf der Platte (BOM, UTF-8 oder ANSI). Stufe 3 vergleicht
//     ihn bei jeder Abfrage einer Editorzeile ("Meldung veraltet") und muss
//     ihn genau so bilden - deshalb steht er hier und nicht im Plugin.
//   - Zeilenabgleich (Stufe 3, CompilerMessagesAtLine): welche Meldungen
//     einer Datei gehoeren JETZT an eine Editorzeile - bei gleichem Hash die
//     gemeldete Zeile, sonst nur ueber einen eindeutigen Zeilentext.
//
// EIGENER KANAL (E3): nichts hiervon erreicht Scan, SARIF, Baseline oder
// Fundzahlen. Nur plattformneutrale RTL.

interface

uses
  System.SysUtils,
  uCompilerMessageParse;

type
  TCompilerPathResolve = (cprResolved, cprUnknown, cprAmbiguous);

  // Ergebnis von ResolveCompilerOutputPaths, je Datei einmal.
  TCompilerResolveStats = record
    Resolved  : TArray<string>; // volle Pfade
    Unknown   : TArray<string>; // Namen ohne Kandidaten
    Ambiguous : TArray<string>; // Namen mit mehreren Kandidaten
  end;

// Kandidat fuer AName (nur Name oder relativer Pfad wie gemeldet). Ein
// absoluter AName, der unter den Kandidaten steht, loest auf sich selbst
// auf. Traegt AName einen relativen Pfad (dcc-CLI: 'Sub\uX.pas'), zaehlen
// nur Kandidaten, die auf genau diesen Pfad enden. Gleiche Pfade in
// verschiedener Schreibweise zaehlen einmal.
function ResolveCompilerFile(const AName: string;
  const ACandidates: TArray<string>; out AFullPath: string): TCompilerPathResolve;

// Setzt FileName und Path jeder aufloesbaren Meldung auf den vollen Pfad;
// alle anderen bleiben, wie gemeldet. Meldungen ohne Datei bleiben unberuehrt.
procedure ResolveCompilerOutputPaths(var AOutput: TCompilerOutput;
  const ACandidates: TArray<string>; out AStats: TCompilerResolveStats);

// Laufart aus Rahmen (AParsed) und IDE-Modus (ANotified).
function CombineCompilerRunKind(AParsed, ANotified: TCompilerRunKind): TCompilerRunKind;

// Hash eines Editor-Puffers (UTF-8, wie IOTAEditReader ihn liefert).
function CompilerTextHashOfBuffer(const AUtf8: TBytes): string;
// Hash einer Datei (rohe Bytes): BOM (UTF-8, UTF-16 LE/BE), sonst UTF-8,
// wenn die Bytes gueltiges UTF-8 sind, sonst ANSI. Gleicher Text -> gleicher
// Hash wie CompilerTextHashOfBuffer.
function CompilerTextHashOfFile(const ARaw: TBytes): string;
// Hash eines schon dekodierten Texts - dieselbe Bildung wie die beiden
// oben (die dekodieren und rufen sie).
function CompilerTextHash(const AText: string): string;
// Text eines Editor-Puffers (UTF-8, BOM wird uebergangen) bzw. einer Datei
// (rohe Bytes, Erkennung wie CompilerTextHashOfFile).
function CompilerBufferText(const AUtf8: TBytes): string;
function CompilerFileText(const ARaw: TBytes): string;
// Die Zeilen eines Texts (CRLF, LF und CR trennen); '' -> keine Zeile.
function CompilerTextLines(const AText: string): TArray<string>;

type
  // Wo eine Meldung JETZT steht (CompilerMessagesAtLine).
  TCompilerMessagePlace = (
    cmpFresh,   // Text unveraendert seit dem Lesen: gemeldete Zeile
    cmpMoved,   // Text geaendert, Zeilentext genau einmal wiedergefunden
    cmpStale);  // Text geaendert, Ort unsicher: nur Hinweis "veraltet"

  TCompilerMessageAt = record
    Msg   : TCompilerMessage;  // Line = die Zeile jetzt (bei cmpStale die gemeldete)
    Place : TCompilerMessagePlace;
  end;

// Die Meldungen AMessages EINER Datei, die an die Zeile ALine ihres
// aktuellen Texts ACurrentText gehoeren. AStoredHash ist der Hash beim
// Lesen (TCompilerMessageStore.TryGetTextHash).
//   - Gleicher Hash (und nicht leer): jede Meldung mit Line = ALine
//     (cmpFresh).
//   - Sonst je Meldung ihr Zeilentext (LineText, ohne Leerraum aussen):
//     steht er im aktuellen Text GENAU EINMAL, steht die Meldung jetzt
//     dort (cmpMoved, Line umgesetzt) - mehrfach (eine zweite gleiche
//     Zeile, 'end;') oder gar nicht ist der Ort unsicher: die Meldung
//     kommt an ihrer GEMELDETEN Zeile als cmpStale (der Host zeigt
//     "veraltet - neu compilieren", keine Hilfe). Ein leerer Zeilentext
//     (nicht gelesen) zaehlt als unsicher.
// Meldungen ohne Zeile (Line < 1) gehoeren nie an eine Editorzeile.
function CompilerMessagesAtLine(const AMessages: TArray<TCompilerMessage>;
  const AStoredHash, ACurrentText: string;
  ALine: Integer): TArray<TCompilerMessageAt>;

implementation

uses
  System.Classes,
  System.Hash,
  System.Generics.Collections,
  System.Generics.Defaults;

function NormalizedSlashes(const APath: string): string;
begin
  Result := StringReplace(APath, '/', '\', [rfReplaceAll]);
end;

function EndsWithPath(const ACandidate, ARelative: string): Boolean;
// 'D:\p\Sub\uX.pas' endet auf 'Sub\uX.pas', aber nicht auf 'b\uX.pas' -
// vor dem Rest muss ein Trenner stehen.
var
  C, R : string;
begin
  C := NormalizedSlashes(ACandidate);
  R := NormalizedSlashes(ARelative);
  while (R <> '') and (R[1] = '.') and (Length(R) > 1) and (R[2] = '\') do
    Delete(R, 1, 2);
  if Length(R) > Length(C) then
    Exit(False);
  if not SameText(Copy(C, Length(C) - Length(R) + 1, Length(R)), R) then
    Exit(False);
  Result := (Length(C) = Length(R)) or (C[Length(C) - Length(R)] = '\');
end;

function ResolveCompilerFile(const AName: string;
  const ACandidates: TArray<string>; out AFullPath: string): TCompilerPathResolve;
var
  Name, Rel, Cand : string;
  Hits            : TDictionary<string, string>;
begin
  AFullPath := '';
  Result := cprUnknown;
  if Trim(AName) = '' then
    Exit;
  Name := ExtractFileName(NormalizedSlashes(AName));
  Rel := '';
  if ExtractFilePath(NormalizedSlashes(AName)) <> '' then
    Rel := NormalizedSlashes(AName);
  Hits := TDictionary<string, string>.Create(TIStringComparer.Ordinal);
  try
    for Cand in ACandidates do
    begin
      if not SameText(ExtractFileName(NormalizedSlashes(Cand)), Name) then
        Continue;
      if (Rel <> '') and not EndsWithPath(Cand, Rel) then
        Continue;
      Hits.AddOrSetValue(NormalizedSlashes(Cand), Cand);
    end;
    case Hits.Count of
      0: Result := cprUnknown;
      1:
        begin
          for Cand in Hits.Values do
            AFullPath := Cand;
          Result := cprResolved;
        end;
    else
      Result := cprAmbiguous;
    end;
  finally
    Hits.Free;
  end;
end;

procedure AddOnce(var AList: TArray<string>; const AValue: string);
var
  S : string;
begin
  for S in AList do
    if SameText(S, AValue) then
      Exit;
  AList := AList + [AValue];
end;

procedure ResolveCompilerOutputPaths(var AOutput: TCompilerOutput;
  const ACandidates: TArray<string>; out AStats: TCompilerResolveStats);
var
  I        : Integer;
  Reported : string;
  Full     : string;
begin
  AStats := Default(TCompilerResolveStats);
  for I := 0 to High(AOutput.Messages) do
  begin
    // Path traegt die Datei wie gemeldet, wenn sie einen Pfad hat (dcc-CLI,
    // msbuild); sonst nur FileName (IDE).
    Reported := AOutput.Messages[I].Path;
    if Reported = '' then
      Reported := AOutput.Messages[I].FileName;
    if Reported = '' then
      Continue;
    case ResolveCompilerFile(Reported, ACandidates, Full) of
      cprResolved:
        begin
          AOutput.Messages[I].FileName := Full;
          AOutput.Messages[I].Path := Full;
          AddOnce(AStats.Resolved, Full);
        end;
      cprAmbiguous:
        AddOnce(AStats.Ambiguous, Reported);
    else
      AddOnce(AStats.Unknown, Reported);
    end;
  end;
end;

function CombineCompilerRunKind(AParsed, ANotified: TCompilerRunKind): TCompilerRunKind;
begin
  if AParsed = crkUnknown then
    Result := ANotified
  else if (ANotified <> crkUnknown) and (ANotified <> AParsed) then
    Result := crkMake
  else
    Result := AParsed;
end;

function HashOfText(const AText: string): string;
begin
  Result := THashMD5.GetHashString(AText);
end;

function StripUtf8Bom(const ABytes: TBytes; out AStart: Integer): Boolean;
begin
  Result := (Length(ABytes) >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB)
    and (ABytes[2] = $BF);
  if Result then
    AStart := 3
  else
    AStart := 0;
end;

function IsValidUtf8(const ABytes: TBytes; AStart: Integer): Boolean;
// Strenge Pruefung der Folgebytes; ueberlange Formen und Surrogate werden
// nicht eigens abgewiesen - es geht nur um "UTF-8 oder ANSI".
var
  I, Need, K : Integer;
  B          : Byte;
begin
  I := AStart;
  while I < Length(ABytes) do
  begin
    B := ABytes[I];
    if B < $80 then
      Need := 0
    else if (B and $E0) = $C0 then
      Need := 1
    else if (B and $F0) = $E0 then
      Need := 2
    else if (B and $F8) = $F0 then
      Need := 3
    else
      Exit(False);
    for K := 1 to Need do
      if (I + K >= Length(ABytes)) or ((ABytes[I + K] and $C0) <> $80) then
        Exit(False);
    Inc(I, Need + 1);
  end;
  Result := True;
end;

function DecodeFileText(const ARaw: TBytes): string;
var
  Start : Integer;
begin
  if Length(ARaw) = 0 then
    Exit('');
  if (Length(ARaw) >= 2) and (ARaw[0] = $FF) and (ARaw[1] = $FE) then
    Exit(TEncoding.Unicode.GetString(ARaw, 2, Length(ARaw) - 2));
  if (Length(ARaw) >= 2) and (ARaw[0] = $FE) and (ARaw[1] = $FF) then
    Exit(TEncoding.BigEndianUnicode.GetString(ARaw, 2, Length(ARaw) - 2));
  if StripUtf8Bom(ARaw, Start) or IsValidUtf8(ARaw, Start) then
    Exit(TEncoding.UTF8.GetString(ARaw, Start, Length(ARaw) - Start));
  Result := TEncoding.ANSI.GetString(ARaw);
end;

function CompilerBufferText(const AUtf8: TBytes): string;
var
  Start : Integer;
begin
  StripUtf8Bom(AUtf8, Start);
  if Length(AUtf8) - Start <= 0 then
    Exit('');
  Result := TEncoding.UTF8.GetString(AUtf8, Start, Length(AUtf8) - Start);
end;

function CompilerFileText(const ARaw: TBytes): string;
begin
  Result := DecodeFileText(ARaw);
end;

function CompilerTextHash(const AText: string): string;
begin
  Result := HashOfText(AText);
end;

function CompilerTextHashOfBuffer(const AUtf8: TBytes): string;
begin
  Result := HashOfText(CompilerBufferText(AUtf8));
end;

function CompilerTextHashOfFile(const ARaw: TBytes): string;
begin
  Result := HashOfText(DecodeFileText(ARaw));
end;

function CompilerTextLines(const AText: string): TArray<string>;
var
  SL : TStringList;
begin
  // TStrings.Text trennt an CRLF, LF und CR - wie der Editor zaehlt.
  SL := TStringList.Create;
  try
    SL.Text := AText;
    Result := SL.ToStringArray;
  finally
    SL.Free;
  end;
end;

function CompilerMessagesAtLine(const AMessages: TArray<TCompilerMessage>;
  const AStoredHash, ACurrentText: string;
  ALine: Integer): TArray<TCompilerMessageAt>;
var
  Fresh    : Boolean;
  Lines    : TArray<string>;
  Msg      : TCompilerMessage;
  At       : TCompilerMessageAt;
  Key      : string;
  i, Found : Integer;
  Hits     : Integer;
begin
  Result := nil;
  if (ALine < 1) or (Length(AMessages) = 0) then Exit;
  Fresh := (AStoredHash <> '') and (CompilerTextHash(ACurrentText) = AStoredHash);
  if not Fresh then
    Lines := CompilerTextLines(ACurrentText);
  for Msg in AMessages do
  begin
    if Msg.Line < 1 then Continue;
    At.Msg := Msg;
    if Fresh then
    begin
      if Msg.Line <> ALine then Continue;
      At.Place := cmpFresh;
    end
    else
    begin
      Key := Trim(Msg.LineText);
      Hits := 0;
      Found := 0;
      if Key <> '' then
        for i := 0 to High(Lines) do
          if Trim(Lines[i]) = Key then
          begin
            Inc(Hits);
            Found := i + 1;
            if Hits > 1 then Break;
          end;
      if Hits = 1 then
      begin
        if Found <> ALine then Continue;
        At.Msg.Line := Found;
        At.Place := cmpMoved;
      end
      else
      begin
        if Msg.Line <> ALine then Continue;
        At.Place := cmpStale;
      end;
    end;
    Result := Result + [At];
  end;
end;

end.
