unit uAstFileCache;

// Repo-Scan-weiter Cache fuer geparste TAstNode-Trees.
//
// Hintergrund (tools/perf_analyse.md, Hot-Spot 🅐):
// Bei AnalyzeLeaksRecursive wird heute jede .pas drei mal geparst:
//   1. gDfmRepoIndex.Build   (Pre-Pass)
//   2. gSymbolRefIndex.Build (Pre-Pass)
//   3. Main-Loop (eigentliche Analyse)
//
// Mit diesem Cache wird pro Pfad genau einmal geparst. Der Cache lebt
// nur waehrend eines AnalyzeLeaksRecursive-Laufs - danach wird er von
// TStaticAnalyzer2 freigegeben.
//
// Seit E4 (Nico-Entscheid 2026-11-14, A') gilt "einmal" nur noch fuer die
// Baeume, die der Vorindex BEHAELT: TAnalyzeContext.BuildCrossUnitIndexes
// parst jede Index-Datei einmal, laesst alle Builder ueber denselben Baum
// laufen und gibt ihn danach frei - ausser er gehoert zu einer
// Analyse-Datei unter dem Budget (unter 32 Bit 256 MB geschaetzt, unter
// 64 Bit unbegrenzt). Fuer die uebrigen parst der Hauptlauf neu, ueber
// denselben Cache (Acquire bzw. AcquireWithParser), und Evict gibt den Baum
// nach der Datei wieder frei. Unter 32 Bit ist der Fehlgriff im Hauptlauf
// bei grossen Scans damit der Normalfall, nicht mehr die Ausnahme.
//
// Ownership-Modell:
//   * Acquire(Path) liefert Root oder nil bei Parse-Fehler.
//   * Cache BESITZT die TAstNode-Instanzen - Caller darf sie NICHT
//     freigeben.
//   * Nach dem Main-Loop ruft TStaticAnalyzer2 Evict(Path), um Memory
//     fuer schon-fertige Files freizugeben. Ohne Evict bleiben alle
//     ASTs bis Cache.Free im Heap.

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  System.SyncObjs,   // Perf Stufe 2 (2026-07-25): FLock fuer Parallel-Worker
  uAstNode, uParser2,
  uCrashDiag;        // auswertbarer Text statt roher RTL-Meldung (s. Acquire)

type
  TAstFileCache = class
  private
    // Perf Stufe 2 (2026-07-25): serialisiert FCache/FFailed UND die eine
    // FParser-Instanz (Blocker G2 aus Konzept_Performance25). Im Parallel-
    // Modus rufen Worker-Threads Acquire/Evict/GetFailMessage gleichzeitig.
    // Seit E4 sind Fehlgriffe im Hauptlauf unter 32 Bit der Normalfall
    // (s. Unit-Kopf) - die Parallel-Worker parsen sie deshalb mit EIGENEM
    // Parser AUSSERHALB des Locks (AcquireWithParser); nur der serielle
    // Hauptlauf parst unter dem Lock, dort ist er unkontent.
    // Die zurueckgegebenen TAstNode-Baeume brauchen keinen Schutz: pro Datei
    // arbeitet genau EIN Worker, und Evict ruft nur der Besitzer-Worker
    // seiner eigenen Datei. Seriell ist der Lock unkontent (kostenneutral).
    FLock   : TCriticalSection;
    FParser : TParser2;
    // Key = LowerCase(ExpandFileName(Path)) - normalisiert damit
    // 'foo.pas', '.\foo.pas', 'C:\...\foo.pas' alle denselben Cache-Slot
    // teilen.
    FCache  : TObjectDictionary<string, TAstNode>;
    // Pfade die schon Parse-Fehler hatten - vermeidet Retry-Loops bei
    // dauerhaft kaputten Files. Value = Exception-Message fuer
    // Diagnose-Zwecke (siehe GetFailMessage).
    FFailed : TDictionary<string, string>;
    function Key(const FileName: string): string;
  public
    constructor Create;
    destructor Destroy; override;

    // Liefert geparstes Root oder nil bei Parse-Fehler. Cache besitzt
    // das Objekt - NICHT Free aufrufen.
    function Acquire(const FileName: string): TAstNode; overload;
    // E4 (Review m5, 2026-11-14): AParsed = True, wenn DIESER Aufruf parsen
    // musste (Fehlgriff, auch ein gescheiterter) - das Scan-Log zeigt dann
    // eine Parse-Zeit samt "langsam!"-Warnung statt "(cache)".
    function Acquire(const FileName: string;
      out AParsed: Boolean): TAstNode; overload;

    // E4 (2026-11-14): wie Acquire, aber ein Fehlgriff parst mit dem Parser
    // des AUFRUFERS und AUSSERHALB von FLock. Fuer die Parallel-Worker (je
    // Worker ein eigener TParser2): seit der Vorindex nicht mehr jeden Baum
    // behaelt (E4a A'), ist der Fehlgriff im Hauptlauf kein Ausnahmefall
    // mehr - unter dem Lock mit der einen FParser-Instanz liefen die Worker
    // dann hintereinander. Treffer, Fehler-Liste, Fehlertexte und der
    // Testhaken vor dem Eintragen sind dieselben wie in Acquire.
    function AcquireWithParser(const FileName: string;
      AParser: TParser2): TAstNode; overload;
    function AcquireWithParser(const FileName: string; AParser: TParser2;
      out AParsed: Boolean): TAstNode; overload;

    // Wenn der letzte Acquire(FileName) nil zurueckgab, liefert das die
    // konkrete Parser-Exception-Message. Leer wenn kein Fehler vermerkt.
    function GetFailMessage(const FileName: string): string;

    // Cache-Eintrag fuer FileName aus dem Speicher entfernen (das AST
    // wird sofort freigegeben). Praktisch wenn der Main-Loop mit dem
    // File durch ist - so wird der Memory-Peak nicht kumulativ.
    procedure Evict(const FileName: string);

    procedure Clear;

    // Anzahl gecachter ASTs - praktisch fuer Diagnostik.
    function Count: Integer;
  end;

implementation

// noinspection-file CanBeClassMethod, CanBeStrictPrivate, ExceptionTooGeneral, ExceptOnException, FreeWithoutNil, NilComparison, PublicMemberWithoutDoc, TooLongLine, UnsortedUses, UnusedPublicMember
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

constructor TAstFileCache.Create;
begin
  inherited;
  FLock   := TCriticalSection.Create;   // Perf Stufe 2 (2026-07-25)
  FParser := TParser2.Create;
  // doOwnsValues: das Dictionary freed die TAstNode-Instanzen bei
  // Remove/Clear/Destroy.
  FCache  := TObjectDictionary<string, TAstNode>.Create([doOwnsValues]);
  FFailed := TDictionary<string, string>.Create;
end;

destructor TAstFileCache.Destroy;
begin
  FCache.Free;
  FFailed.Free;
  FParser.Free;
  FLock.Free;
  inherited;
end;

function TAstFileCache.Key(const FileName: string): string;
begin
  Result := FilePathKey(ExpandFileName(FileName));   // Windows: LowerCase (E6)
end;

function TAstFileCache.Acquire(const FileName: string): TAstNode;
var
  Parsed : Boolean;
begin
  Result := Acquire(FileName, Parsed);
end;

function TAstFileCache.Acquire(const FileName: string;
  out AParsed: Boolean): TAstNode;
var
  K : string;
  Existing : TAstNode;
begin
  Result  := nil;
  AParsed := False;
  K := Key(FileName);
  // Perf Stufe 2 (2026-07-25): kompletter Acquire (inkl. Miss-Parse mit der
  // einen FParser-Instanz) unter FLock - s. Klassen-Kommentar. Seriell ist
  // der Lock unkontent; die Parallel-Worker nehmen AcquireWithParser.
  FLock.Enter;
  try
    if FFailed.ContainsKey(K) then Exit;
    if FCache.TryGetValue(K, Existing) then Exit(Existing);
    // Erst-Parse - bei Fehler in Fail-Liste merken, damit kein Retry-Loop.
    // Die Exception-Message wird festgehalten, damit der Caller im
    // Cache-Pfad ueber GetFailMessage einen sinnvollen Log-Eintrag schreiben
    // kann (im Fallback-Pfad faengt der Caller die Exception direkt ab).
    AParsed := True;
    try
      Result := FParser.ParseFile(FileName);
    except
      // Ein erschoepfter Stapel DARF NICHT verschluckt werden (2026-08-04):
      // die RTL
      // stellt die Guard-Page des Stapels nach einem abgefangenen Overflow
      // NICHT wieder her (System.pas/System.SysUtils.pas nachgelesen - kein
      // Gegenstueck zu _resetstkoflw). Ein 'weiter wie bisher' laeuft also
      // auf ungeschuetztem Stapel; der naechste tiefe Abstieg schreibt
      // wortlos in fremden Speicher. Der Korpus-Absturz vom 2026-08-04
      // (RIP UND RSP zerstoert, Schreibziel im schreibgeschuetzten .text)
      // ist exakt das Schadensbild solcher stillen Stapel-Korruption.
      // Durchreichen -> der Top-Level-Handler beendet den Scan geordnet
      // als 'Analyseabbruch' mit Exit-Code statt still weiterzulaufen.
      // Seit 2026-11-14 (E3) gilt dasselbe fuer erschoepften Speicher: ein
      // EOutOfMemory im Parser wurde hier als Parse-Fehler gebucht und
      // erschien je Datei als 'Lesefehler: EOutOfMemory' - der Scan lief
      // im erschoepften Prozess weiter. IsFatalScanException deckt beide.
      on E: Exception do
      begin
        if IsFatalScanException(E) then raise;
        // NICHT E.Message allein: das war 2026-08-04 der Grund, warum eine
        // Zugriffsverletzung auf genau einer Korpusdatei nicht auswertbar
        // war. Die RTL-Meldung nennt weder die Exception-Klasse noch eine
        // gegen eine Map-Datei aufloesbare Adresse, und ihre Modulangabe
        // kann schlicht falsch sein (s. Unit-Kopf uCrashDiag). Dieser
        // Fangpunkt ist der einzige Ort, an dem ein Parser-Absturz im
        // Cache-Pfad ueberhaupt sichtbar wird.
        CrashStackReport('Parser (Cache)', FileName, E);
        FFailed.AddOrSetValue(K, DescribeException(E));
        Exit(nil);
      end;
    end;
    if Result <> nil then
    begin
      // Wirft das Add (Wachstum des Dictionary unter Speicherdruck), gehoert
      // der frisch geparste Baum weder dem Cache noch dem Aufrufer, der nur
      // die Ausnahme sieht - bis 2026-11-14 blieb er als Leck liegen, je
      // Datei ein ganzer AST. Jetzt hier freigeben und weiterreichen.
      try
        if Assigned(GScanFaultHook) then
          GScanFaultHook(SCAN_FAULT_AST_CACHE_ADD);
        FCache.Add(K, Result);
      except
        FreeAndNil(Result);
        raise;
      end;
    end
    else
      FFailed.AddOrSetValue(K, 'Parser lieferte kein Ergebnis');
  finally
    FLock.Leave;
  end;
end;

function TAstFileCache.AcquireWithParser(const FileName: string;
  AParser: TParser2): TAstNode;
var
  ParsedNow : Boolean;
begin
  Result := AcquireWithParser(FileName, AParser, ParsedNow);
end;

function TAstFileCache.AcquireWithParser(const FileName: string;
  AParser: TParser2; out AParsed: Boolean): TAstNode;
var
  K        : string;
  Existing : TAstNode;
  Parsed   : TAstNode;
  FailMsg  : string;
begin
  Result  := nil;
  AParsed := False;
  K := Key(FileName);
  FLock.Enter;
  try
    if FFailed.ContainsKey(K) then Exit;
    if FCache.TryGetValue(K, Existing) then Exit(Existing);
  finally
    FLock.Leave;
  end;

  // Fehlgriff: ausserhalb des Locks mit dem Parser des Aufrufers. Die
  // Ausnahme-Behandlung ist die von Acquire (Stapel/Speicher gehen durch,
  // alles andere wird zum vermerkten Parse-Fehler mit Stapelbericht).
  AParsed := True;
  Parsed  := nil;
  FailMsg := '';
  try
    Parsed := AParser.ParseFile(FileName);
  except
    on E: Exception do
    begin
      if IsFatalScanException(E) then raise;
      CrashStackReport('Parser (Cache)', FileName, E);
      FailMsg := DescribeException(E);
    end;
  end;

  FLock.Enter;
  try
    if Parsed = nil then
    begin
      if FailMsg = '' then FailMsg := 'Parser lieferte kein Ergebnis';
      FFailed.AddOrSetValue(K, FailMsg);
      Exit(nil);
    end;
    // Hat ein anderer Thread dieselbe Datei inzwischen eingetragen (heute
    // nicht: je Datei arbeitet genau ein Worker), gilt dessen Baum.
    if FCache.TryGetValue(K, Existing) then
    begin
      Parsed.Free;
      Exit(Existing);
    end;
    // Wirft das Add, gehoert der Baum niemandem - freigeben (wie Acquire).
    try
      if Assigned(GScanFaultHook) then
        GScanFaultHook(SCAN_FAULT_AST_CACHE_ADD);
      FCache.Add(K, Parsed);
    except
      FreeAndNil(Parsed);
      raise;
    end;
    Result := Parsed;
  finally
    FLock.Leave;
  end;
end;

function TAstFileCache.GetFailMessage(const FileName: string): string;
begin
  FLock.Enter;   // Perf Stufe 2 (2026-07-25)
  try
    if not FFailed.TryGetValue(Key(FileName), Result) then
      Result := '';
  finally
    FLock.Leave;
  end;
end;

procedure TAstFileCache.Evict(const FileName: string);
var
  K : string;
begin
  K := Key(FileName);
  FLock.Enter;   // Perf Stufe 2 (2026-07-25)
  try
    FCache.Remove(K);
  finally
    FLock.Leave;
  end;
  // Failed-Eintraege behalten - sonst koennte ein dauerhaft kaputter
  // Path mehrfach Re-Parsed werden.
end;

procedure TAstFileCache.Clear;
begin
  FLock.Enter;   // Perf Stufe 2 (2026-07-25)
  try
    FCache.Clear;
    FFailed.Clear;
  finally
    FLock.Leave;
  end;
end;

function TAstFileCache.Count: Integer;
begin
  FLock.Enter;   // Perf Stufe 2 (2026-07-25)
  try
    Result := FCache.Count;
  finally
    FLock.Leave;
  end;
end;

initialization

finalization

end.
