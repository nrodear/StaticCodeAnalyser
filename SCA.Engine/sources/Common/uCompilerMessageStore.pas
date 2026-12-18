unit uCompilerMessageStore;

// Editorhilfen fuer Compiler-Meldungen, Stufe 1: Speicher der zuletzt
// gelesenen Compiler-Meldungen je Datei. EIGENER KANAL (E3): nichts hiervon
// erreicht Scan, SARIF, Baseline oder Fundzahlen.
//
// Schluessel ist TCompilerMessage.FileName, Gross/Klein egal. Das
// Meldungsfenster nennt nur den Namen; der Leser im IDE-Plugin (Stufe 2,
// uCompilerMessageResolve) setzt FileName vor Apply auf den vollen Pfad,
// wo er sich ueber die Projektmodule aufloesen laesst. Nicht aufgeloeste
// Dateien bleiben unter ihrem Namen.
//
// Regeln aus dem Spike (Konzept, Stufe 0 - Messprotokoll):
//   - Vollstaendiger Build (fehlerfrei, s. TCompilerOutput.IsCompleteBuild):
//     ALLE Dateien werden ersetzt. Nicht genannte haben jetzt keine Meldung.
//     ApplyScoped grenzt "alle" auf die Dateien der uebersetzten Projekte
//     ein (Projektgruppe: ein Build von A sagt nichts ueber B).
//   - Sonst (Make, unbekannter Lauf, Build mit E/F-Eintrag): nur genannte
//     Dateien werden ersetzt, alle anderen bleiben. Ein Make uebersetzt nur
//     geaenderte Units - "keine Meldung" heisst dort NICHT "sauber". Ein
//     abgebrochener Build erreicht ebenfalls nicht alle Units.
//   - Je ersetzter Datei merkt sich der Speicher den Text-Hash, den der
//     Aufrufer zum Zeitpunkt des Lesens liefert. Stufe 4 erkennt damit
//     "Meldung veraltet"; der Speicher selbst vergleicht nichts.
//   - Meldungen ohne Datei (z. B. F2613 ohne Position) haben keinen Ort im
//     Editor und werden nicht gespeichert.
//
// Ob der gelesene Text ueberhaupt aus dem Build-Reiter stammt (HasFrame),
// entscheidet der Aufrufer, bevor er Apply ruft.
//
// Keine Sperre: Lesen und Abfragen laufen im IDE-Hauptthread (Meldungsfenster
// und Editor gibt es nur dort). Wer den Speicher aus einem anderen Thread
// anfasst, muss selbst serialisieren.

interface

uses
  System.Generics.Collections,
  uCompilerMessageParse;

type
  // Text-Hash einer Datei zum Zeitpunkt des Lesens; AFileName wie gemeldet.
  TCompilerTextHashFunc = reference to function(const AFileName: string): string;

  TCompilerFileMessages = record
    FileName : string; // wie zuletzt gemeldet
    TextHash : string; // vom Aufrufer; '' ohne Hash-Funktion
    Messages : TArray<TCompilerMessage>;
  end;

  TCompilerMessageStore = class
  strict private
    FFiles       : TDictionary<string, TCompilerFileMessages>;
    FLastRunKind : TCompilerRunKind;
    FGeneration  : Cardinal;
    function GroupByFile(const AMessages: TArray<TCompilerMessage>)
      : TDictionary<string, TCompilerFileMessages>;
    procedure ForgetScope(const AScope: TArray<string>);
    procedure Replace(const AOutput: TCompilerOutput;
      const AHashOf: TCompilerTextHashFunc);
    // Generation weiterzaehlen (ohne Ueberlauf-Ausnahme unter $Q+).
    procedure Touch;
  public
    constructor Create;
    destructor Destroy; override;
    // Uebernimmt einen gelesenen Lauf nach den Regeln im Kopf. AHashOf darf
    // nil sein (TextHash bleibt dann leer); sie wird nur fuer ersetzte
    // Dateien gerufen, je Datei einmal.
    procedure Apply(const AOutput: TCompilerOutput;
      const AHashOf: TCompilerTextHashFunc);
    // Wie Apply, nur vergisst ein vollstaendiger Build nicht alles, sondern
    // die Eintraege, deren Schluessel in AScope steht (volle Pfade der
    // Module der uebersetzten Projekte), und alle Eintraege ohne Pfad (nicht
    // aufgeloest, also keinem Projekt zuzuordnen - sonst blieben sie nach
    // jedem Build stehen). Make und Build mit E/F wie Apply.
    procedure ApplyScoped(const AOutput: TCompilerOutput;
      const AHashOf: TCompilerTextHashFunc; const AScope: TArray<string>);
    // Vergisst alles, z. B. beim Schliessen des Projekts.
    procedure Clear;
    // Meldungen einer Datei auf genau dieser Zeile (1-basiert); leer, wenn
    // keine. Liefert Kopien.
    function MessagesFor(const AFileName: string; ALine: Integer): TArray<TCompilerMessage>;
    // Alle Meldungen einer Datei in gemeldeter Reihenfolge; leer fuer eine
    // unbekannte Datei. Liefert eine Kopie.
    function MessagesForFile(const AFileName: string): TArray<TCompilerMessage>;
    // Stufe 3: setzt LineText jeder Meldung von AFileName aus AText (dem
    // Text, aus dem der Hash dieser Datei entstand - der Aufrufer liest ihn
    // einmal fuer beides). Zeilen ausserhalb des Texts bleiben leer. Ohne
    // Eintrag ein No-op.
    procedure NoteText(const AFileName, AText: string);
    // Hash beim letzten Ersetzen dieser Datei; False, wenn die Datei keinen
    // Eintrag hat.
    function TryGetTextHash(const AFileName: string; out AHash: string): Boolean;
    // Zahl der Dateien mit Eintrag.
    function FileCount: Integer;
    // Schluessel aller Dateien mit Eintrag, sortiert (Gross/Klein egal);
    // fuer Diagnose-Spur und Stufe 3.
    function FileNames: TArray<string>;
    // Art des zuletzt uebernommenen Laufs; crkUnknown nach Create/Clear.
    property LastRunKind: TCompilerRunKind read FLastRunKind;
    // Zaehlt jede Aenderung (Apply, ApplyScoped, Clear, NoteText) - fuer
    // Abnehmer, die sich etwas aus dem Speicher merken (Gluehbirne "immer
    // an": Zeilen mit Meldung je Datei) und nur bei einer Aenderung neu
    // rechnen wollen. Startet bei 0; laeuft ueber (Cardinal), verglichen
    // wird nur auf Gleichheit.
    property Generation: Cardinal read FGeneration;
  end;

implementation

uses
  System.SysUtils,
  System.Generics.Defaults,
  uCompilerMessageResolve;   // CompilerTextLines (NoteText)

constructor TCompilerMessageStore.Create;
begin
  inherited Create;
  FFiles := TDictionary<string, TCompilerFileMessages>.Create(TIStringComparer.Ordinal);
end;

destructor TCompilerMessageStore.Destroy;
begin
  FFiles.Free;
  inherited;
end;

function TCompilerMessageStore.GroupByFile(const AMessages: TArray<TCompilerMessage>)
  : TDictionary<string, TCompilerFileMessages>;
var
  Msg   : TCompilerMessage;
  Entry : TCompilerFileMessages;
begin
  Result := TDictionary<string, TCompilerFileMessages>.Create(TIStringComparer.Ordinal);
  for Msg in AMessages do
  begin
    if Msg.FileName = '' then
      Continue;
    if not Result.TryGetValue(Msg.FileName, Entry) then
      Entry := Default(TCompilerFileMessages);
    Entry.FileName := Msg.FileName;
    Entry.Messages := Entry.Messages + [Msg];
    Result.AddOrSetValue(Msg.FileName, Entry);
  end;
end;

procedure TCompilerMessageStore.Apply(const AOutput: TCompilerOutput;
  const AHashOf: TCompilerTextHashFunc);
begin
  if AOutput.IsCompleteBuild then
    FFiles.Clear;
  Replace(AOutput, AHashOf);
end;

procedure TCompilerMessageStore.ApplyScoped(const AOutput: TCompilerOutput;
  const AHashOf: TCompilerTextHashFunc; const AScope: TArray<string>);
begin
  if AOutput.IsCompleteBuild then
    ForgetScope(AScope);
  Replace(AOutput, AHashOf);
end;

procedure TCompilerMessageStore.ForgetScope(const AScope: TArray<string>);
var
  InScope : TDictionary<string, Boolean>;
  Key     : string;
  Doomed  : TArray<string>;
begin
  InScope := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
  try
    for Key in AScope do
      InScope.AddOrSetValue(Key, True);
    Doomed := nil;
    for Key in FFiles.Keys do
      if InScope.ContainsKey(Key) or (ExtractFilePath(Key) = '') then
        Doomed := Doomed + [Key];
  finally
    InScope.Free;
  end;
  // Erst sammeln, dann loeschen: waehrend der Aufzaehlung darf sich das
  // Woerterbuch nicht aendern.
  for Key in Doomed do
    FFiles.Remove(Key);
end;

procedure TCompilerMessageStore.Replace(const AOutput: TCompilerOutput;
  const AHashOf: TCompilerTextHashFunc);
var
  Groups : TDictionary<string, TCompilerFileMessages>;
  Entry  : TCompilerFileMessages;
  Stored : TCompilerFileMessages;
begin
  Groups := GroupByFile(AOutput.Messages);
  try
    for Entry in Groups.Values do
    begin
      Stored := Entry;
      if Assigned(AHashOf) then
        Stored.TextHash := AHashOf(Stored.FileName);
      FFiles.AddOrSetValue(Stored.FileName, Stored);
    end;
  finally
    Groups.Free;
  end;
  FLastRunKind := AOutput.RunKind;
  Touch;
end;

procedure TCompilerMessageStore.Touch;
begin
  if FGeneration = High(Cardinal) then
    FGeneration := 0
  else
    Inc(FGeneration);
end;

procedure TCompilerMessageStore.Clear;
begin
  FFiles.Clear;
  FLastRunKind := crkUnknown;
  Touch;
end;

function TCompilerMessageStore.MessagesFor(const AFileName: string;
  ALine: Integer): TArray<TCompilerMessage>;
var
  Msg: TCompilerMessage;
begin
  Result := nil;
  for Msg in MessagesForFile(AFileName) do
    if Msg.Line = ALine then
      Result := Result + [Msg];
end;

function TCompilerMessageStore.MessagesForFile(const AFileName: string)
  : TArray<TCompilerMessage>;
var
  Entry: TCompilerFileMessages;
begin
  // Kopie: ein dynamisches Array kennt kein copy-on-write - ohne Copy
  // aenderte ein Aufrufer, der Result[i] beschreibt, den Speicher mit.
  if FFiles.TryGetValue(AFileName, Entry) then
    Result := Copy(Entry.Messages)
  else
    Result := nil;
end;

procedure TCompilerMessageStore.NoteText(const AFileName, AText: string);
var
  Entry : TCompilerFileMessages;
  Lines : TArray<string>;
  i     : Integer;
begin
  if not FFiles.TryGetValue(AFileName, Entry) then Exit;
  Lines := CompilerTextLines(AText);
  // Eigene Kopie: das Array im Woerterbuch teilt sonst den Speicher mit
  // Entry (kein copy-on-write fuer dynamische Arrays).
  Entry.Messages := Copy(Entry.Messages);
  for i := 0 to High(Entry.Messages) do
    if (Entry.Messages[i].Line >= 1) and (Entry.Messages[i].Line <= Length(Lines)) then
      Entry.Messages[i].LineText := Lines[Entry.Messages[i].Line - 1]
    else
      Entry.Messages[i].LineText := '';
  FFiles.AddOrSetValue(AFileName, Entry);
  Touch;
end;

function TCompilerMessageStore.TryGetTextHash(const AFileName: string;
  out AHash: string): Boolean;
var
  Entry: TCompilerFileMessages;
begin
  Result := FFiles.TryGetValue(AFileName, Entry);
  if Result then
    AHash := Entry.TextHash
  else
    AHash := '';
end;

function TCompilerMessageStore.FileCount: Integer;
begin
  Result := FFiles.Count;
end;

function TCompilerMessageStore.FileNames: TArray<string>;
begin
  Result := FFiles.Keys.ToArray;
  TArray.Sort<string>(Result, TIStringComparer.Ordinal);
end;

end.
