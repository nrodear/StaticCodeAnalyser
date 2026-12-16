unit uCompilerMessageStore;

// Editorhilfen fuer Compiler-Meldungen, Stufe 1: Speicher der zuletzt
// gelesenen Compiler-Meldungen je Datei. EIGENER KANAL (E3): nichts hiervon
// erreicht Scan, SARIF, Baseline oder Fundzahlen.
//
// Schluessel ist der Dateiname wie gemeldet (das Meldungsfenster nennt nur
// den Namen), Gross/Klein egal. Die Aufloesung zum Pfad kommt in Stufe 2.
//
// Regeln aus dem Spike (Konzept, Stufe 0 - Messprotokoll):
//   - Vollstaendiger Build (fehlerfrei, s. TCompilerOutput.IsCompleteBuild):
//     ALLE Dateien werden ersetzt. Nicht genannte haben jetzt keine Meldung.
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
    function GroupByFile(const AMessages: TArray<TCompilerMessage>)
      : TDictionary<string, TCompilerFileMessages>;
  public
    constructor Create;
    destructor Destroy; override;
    // Uebernimmt einen gelesenen Lauf nach den Regeln im Kopf. AHashOf darf
    // nil sein (TextHash bleibt dann leer); sie wird nur fuer ersetzte
    // Dateien gerufen, je Datei einmal.
    procedure Apply(const AOutput: TCompilerOutput;
      const AHashOf: TCompilerTextHashFunc);
    // Vergisst alles, z. B. beim Schliessen des Projekts.
    procedure Clear;
    // Meldungen einer Datei auf genau dieser Zeile (1-basiert); leer, wenn
    // keine. Liefert Kopien.
    function MessagesFor(const AFileName: string; ALine: Integer): TArray<TCompilerMessage>;
    // Alle Meldungen einer Datei in gemeldeter Reihenfolge; leer fuer eine
    // unbekannte Datei. Liefert eine Kopie.
    function MessagesForFile(const AFileName: string): TArray<TCompilerMessage>;
    // Hash beim letzten Ersetzen dieser Datei; False, wenn die Datei keinen
    // Eintrag hat.
    function TryGetTextHash(const AFileName: string; out AHash: string): Boolean;
    // Zahl der Dateien mit Eintrag.
    function FileCount: Integer;
    // Art des zuletzt uebernommenen Laufs; crkUnknown nach Create/Clear.
    property LastRunKind: TCompilerRunKind read FLastRunKind;
  end;

implementation

uses
  System.Generics.Defaults;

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
var
  Groups : TDictionary<string, TCompilerFileMessages>;
  Entry  : TCompilerFileMessages;
  Stored : TCompilerFileMessages;
begin
  if AOutput.IsCompleteBuild then
    FFiles.Clear;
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
end;

procedure TCompilerMessageStore.Clear;
begin
  FFiles.Clear;
  FLastRunKind := crkUnknown;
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

end.
