unit uStaticFiles;

interface

uses
  {$IFDEF POSIX}
  Posix.Stdio, Posix.Unistd,  // ZUERST: SysUtils.DeleteFile/RenameFile sind unter POSIX inline
  {$ENDIF}            // (H2443); dahinter gewinnt z. B. SysUtils.Sleep gegen libc sleep
  {$IFDEF MSWINDOWS}
  Winapi.Windows,  // ZUERST: SysUtils.RenameFile ist inline (H2443); dahinter gewinnt SysUtils.FindClose(TSearchRec)
  {$ENDIF}
  System.SysUtils, System.Classes, System.Masks, System.IOUtils,
  uSCAConsts,      // TSourceDialect - der Scan-Dialekt entscheidet die Dateimaske
  uIgnoreList;

type
  // Periodisch waehrend des Scans aufgerufen. Argument: bislang gefundene Datei-Anzahl.
  // Der Aufrufer kann hier Application.ProcessMessages machen oder Abort
  // (-> EAbort) ausloesen, wenn der User die Suche abbrechen will.
  TScanTickProc = reference to procedure(FilesFound: Integer);

  // Scan-Log eines Walks (Review-Runde 2026-11-14, m8): slmNewLog beginnt
  // ein neues Log (Vorlauf -> .prev.log) mit allen Einzelheiten,
  // slmAppendLog haengt an das laufende an - nur EINE Summenzeile, keine
  // Zeile je uebersprungenem Eintrag (sonst wuchs das Log mit jedem
  // Silent-Scan um eine Zeile je __history/.git-Ordner). Aufzaehlung statt
  // Boolean: am Aufrufer liest sich 'slmAppendLog', ein nacktes 'False'
  // nicht.
  TScanLogMode = (slmNewLog, slmAppendLog);

  TStaticFiles = class
  private
    // VOR den Properties deklariert - Delphi verlangt das Feld textuell
    // vor der class property, sonst E2003. Default dlDelphi (Ord 0,
    // Zero-Init von class vars).
    class var FScanDialect: TSourceDialect;

    // ALogSkip (optional): wird pro uebersprungener Datei/Verzeichnis mit
    // einem klartext-Grund aufgerufen. Geht in StaticCodeAnalyser_scan.log
    // damit "warum ist datei X nicht im Scan-Output" diagnostizierbar wird,
    // ohne den Errors-Channel zu fluten (der landet im UI-Grid).
    // AConfigs (optional, SCA201): zweite Liste fuer TConfigFiles.
    class procedure ScanRec(const Path: string; List: TStringList;
      Depth: Integer; Errors: TStringList; ATick: TScanTickProc;
      AIgnore: TIgnoreList;
      var TickCounter: Integer;
      ALogSkip: TProc<string> = nil;
      AConfigs: TStringList = nil); static;
  public
    class function GetAllPasFilesRecursive(const Path: string)
      : TStringList; static;

    // Wie GetAllPasFilesRecursive, aber Fehler kommen als out-Parameter zurueck
    // statt eine Exception auszuloesen. ATick (optional) wird etwa alle 100
    // gefundenen Eintraege aufgerufen - praktisch fuer UI-Responsivitaet bei
    // grossen Verzeichnis-Baeumen. AIgnore (optional) filtert Dateien
    // vor dem Hinzufuegen zur Ergebnisliste.
    // AConfigFiles (optional, SCA201): sammelt im selben Lauf die
    // Konfigurationsdateien (TConfigFiles); der Aufrufer besitzt die Liste.
    // ALogMode (Review-Runde 2026-11-14, m8): slmNewLog = dieser Walk
    // beginnt ein neues Scan-Log (Vorlauf -> .prev.log, Log neu).
    // slmAppendLog = nur anhaengen, eine Summenzeile - fuer den Index-Walk
    // der Einzeldatei-Scans (Silent, Watch, aktuelle Datei), die sonst bei
    // JEDEM Speichern das Log eines abgebrochenen Ordner-Scans weggeschoben
    // haetten, und fuer die Partition der CLI (--dialect=auto). Die Groesse
    // begrenzt nicht der Walk, sondern CapScanLog am Einzeldatei-Einstieg.
    class function TryGetAllPasFiles(const Path: string;
      out ErrorMsg: string;
      ATick: TScanTickProc = nil;
      AIgnore: TIgnoreList = nil;
      AConfigFiles: TStringList = nil;
      ALogMode: TScanLogMode = slmNewLog): TStringList; static;

    // Scan-Log-Pflege (Review-Runde 2026-11-14, NEW-1/NEW-5). Beide sind
    // best-effort: ein gesperrtes Log verhindert keinen Scan.
    // StartNewScanLog: der Vorlauf wird .prev.log, der naechste Schreiber
    // legt das Log neu an - fuer einen Lauf, dessen Walks nur anhaengen
    // (CLI --dialect=auto im Mischbaum).
    class procedure StartNewScanLog; static;
    // CapScanLog: ueber SCAN_LOG_APPEND_CAP Bytes dasselbe - am Einstieg
    // der wiederkehrenden Einzeldatei-Scans (TStaticAnalyzer2.AnalyzeLeaks/
    // AnalyzeOne), die nur anhaengen. Bis dahin bleibt das Log eines
    // abgebrochenen Ordner-Scans stehen, danach als .prev.log bis zur
    // naechsten Kappung - bei rund 0,4 KB je Einzeldatei-Scan einige
    // tausend Scans.
    class procedure CapScanLog; static;

    class function ValidatePath(const Path: string): boolean;

    // Walked von AFilePath aus die Verzeichnishierarchie nach oben und
    // liefert das erste Verzeichnis das eine `.dproj`, `.dpk` oder
    // `.dpr` enthaelt. Wenn nichts gefunden wird: ExtractFilePath(AFilePath)
    // als pragmatischer Fallback (mindestens das eigene Verzeichnis).
    // Der Search-Stop bei `.git`/`.svn` faengt Repos ohne Delphi-Projekt-
    // datei (z.B. einzelne `.pas` in einem Git-Repo) ab.
    class function FindProjectRoot(const AFilePath: string): string; static;

    // Scan-Dialekt als VIEW-STATE (Lazarus-Paket A2, 2026-09-16).
    //
    // Dasselbe Muster wie die IFDEF-Sicht des Lexers (gLexerIfdefDefines):
    // TAnalysisSession.Run sichert den alten Wert, ApplyIfdefView setzt
    // ihn aus Req.Dialect, das Run-finally restauriert - alles unter
    // GEngineLock. Der State lebt HIER beim Konsumenten, weil der erste
    // Verbraucher die Dateisammlung ist (ScanRec, Sammel-Zeit), nicht
    // der Lexer (Parse-Zeit).
    //
    // BEWUSST NICHT in uSCAConsts als Config-Global: der Dialekt ist
    // Sicht, keine Config - ResetEngineConfigDefaults darf ihn nicht
    // anfassen, und ApplyConfig (laeuft NACH ApplyIfdefView) darf ihn
    // nicht ueberschreiben koennen.
    //
    // Wer den Setter ausserhalb von Run benutzt (Tests!), restauriert
    // im try/finally - globaler State im residenten Testprozess ist
    // sonst die dokumentierte Quelle abhaengiger Tests.
    class property ScanDialect: TSourceDialect read FScanDialect
      write FScanDialect;

    // DIE eine Endungsfrage des aktiven Dialekts (Lazarus-Paket A3):
    // '.pas' immer; '.pp' und '.lpr' nur bei dlFpc. Alle nachgelagerten
    // Endungs-Gates (DfmRepo-/GuidIndex, Encoding-Familie) fragen HIER,
    // statt eigene '.pas'-Literale zu fuehren - sonst degradiert jede
    // neue Endung stillschweigend (A2 hatte genau diese Degradationen
    // dokumentiert: .pp ohne Encoding-Funde, .pp nicht in den Indizes).
    //
    // Bei dlDelphi ist das Verhalten byte-gleich zum alten Literal -
    // der or-Zweig ist kalt. uVcsChanges bekommt den Dialekt als
    // PARAMETER statt ueber diesen State: die VCS-Filter laufen in den
    // Wirten VOR TAnalysisSession.Run, der View-State ist dort noch
    // der des Vorlaufs.
    class function IsUnitLikeFile(const AFileName: string): Boolean; static;

    // ---- Formdatei-Paarung (Lazarus-Paket A4) ----------------------
    //
    // DIE Paarungsfrage Unit <-> Formdatei, dialektbewusst: '.dfm'
    // immer und mit VORRANG, '.lfm' nur bei dlFpc. Vor A4 fuehrten
    // fuenf Engine-Stellen je ein eigenes ChangeFileExt('.dfm') und
    // drei die Rueckrichtung - die 1.010 Lazarus-.lfm waren damit
    // fuer alle ~20 DFM-Detektoren unsichtbar, obwohl der DFM-Parser
    // LFM nachweislich liest (Recherche: 1.009 Formulare, 0 Read
    // Errors, Koederquote 98,2 %).
    //
    // GATE-PFLICHT: der DELPHI-Referenzkorpus enthaelt 234 .lfm neben
    // einer .pas ohne .dfm - eine ungegatete Paarung bewegte die
    // Referenz 752.457. Bei dlDelphi probieren beide Funktionen
    // AUSSCHLIESSLICH die Delphi-Endungen; der Default-Lauf bleibt
    // byte-identisch.

    // Existierende Formdatei zur Unit ('' wenn keine). Vorrang .dfm -
    // wo beide liegen (im Delphi-Korpus 1 Fall), gewinnt die .dfm.
    class function PairedFormFile(const AUnitFile: string): string; static;

    // Existierende Schwester-Unit zur Formdatei ('' wenn keine).
    // Bei dlFpc auch '.pp' - 149 der 1.010 Lazarus-.lfm liegen neben
    // einer .pp-Unit ohne .pas.
    class function PairedUnitFile(const AFormFile: string): string; static;

    // Traegt der Name eine Formdatei-Endung des aktiven Dialekts?
    class function IsFormFileName(const AFileName: string): Boolean; static;

    // ---- Formdatei-Fragen NACH dem Scan (Review Woche G02-01/02) ------
    //
    // Dieselben Fragen OHNE den Dialekt-View-State, fuer Wege, die nach
    // TAnalysisSession.Run auf dem UI-Thread laufen (Strg+Alt+S ueber
    // TSuppression.MarkerTargetFor, Claude-Prompt). Run stellt ScanDialect
    // im finally auf den Vorzustand zurueck - in EXE und Plugin dlDelphi -,
    // ein .lfm-Fund eines FPC-Scans waere fuer IsFormFileName dort keine
    // Formdatei mehr, und die '//'-Zeile ginge in die Lazarus-Form.
    //
    // Die Scan-Wege (Sammlung, Paarung, Marker-LESEN in BuildMap) bleiben
    // bei den dialektbewussten Funktionen oben; deren GATE-PFLICHT gilt
    // unveraendert, diese beiden bewegen keinen Fund.

    // '.dfm' und '.lfm' sind immer Formdateien - eine Kommentarzeile
    // gehoert in keine, egal welcher Dialekt gerade gilt.
    class function IsFormFileNameAnyDialect(const AFileName: string): Boolean;
      static;

    // Existierende Schwester-Unit ('' wenn keine): '.pas', bei einer
    // '.lfm' danach '.pp' - das ist die Reihenfolge, in der ein FPC-Scan
    // (PairedUnitFile unter dlFpc) die Marker einer .lfm liest. Eine
    // '.dfm' bekommt bewusst KEINE '.pp': der Delphi-Scan liest dort nur
    // die .pas, ein Marker in der .pp bliebe wirkungslos - die Ablehnung
    // ("keine Unit") ist ehrlicher als ein Marker ohne Leser.
    class function PairedUnitFileAnyDialect(const AFormFile: string): string;
      static;
  end;

  // Konfigurationsdateien fuer den Konfigurations-Durchlauf (SCA201
  // HardcodedIpInConfig, Konzept_HardcodedIp 5.2). Sie landen NIE in der
  // Pascal-Liste von TStaticFiles: rund 180 Detektoren und die Indizes
  // laesen sie als Pascal.
  TConfigFiles = class
  public
    // Nur die Konfigurationsdateien unter Path (Projekt-Scopes: die
    // Projektliste nennt keine .ini). Der Aufrufer besitzt das Ergebnis.
    class function Collect(const Path: string;
      AIgnore: TIgnoreList = nil): TStringList; static;

    // V1: '.ini', aber nicht 'analyser.ini' - die Einstellungen des
    // Analysers selbst sind nicht die des Programms. Dialektunabhaengig.
    class function IsConfigFile(const AFileName: string): Boolean; static;

    // Liegt AFilePath in einem Plattform-Ausgabeordner (Win32, Win64,
    // Linux64, OSX64, Android, iOSDevice64 ...)? Dort liegen Deploy-Kopien
    // der Konfigurationsdateien - sie ergaeben Doppelfunde. ALevels: nur
    // die letzten ALevels Ordner zaehlen (die unterhalb der Scanwurzel -
    // ein Projekt UNTER 'D:<Trenner>dev<Trenner>Android' verliert sonst
    // jede .ini).
    class function IsInPlatformOutputDir(const AFilePath: string;
      ALevels: Integer = MaxInt): Boolean; static;

    // Fuer TStaticFiles.ScanRec: nimmt ADir + AName in AConfigs auf, wenn
    // es eine Konfigurationsdatei ausserhalb der Ausgabeordner und der
    // Ignore-Liste ist. ADepth: Tiefe von ADir unter der Scanwurzel.
    // AConfigs = nil -> nichts.
    class procedure AddIfConfig(const ADir, AName: string; ADepth: Integer;
      AConfigs: TStringList; AIgnore: TIgnoreList;
      ALogSkip: TProc<string>); static;
  end;

implementation

// noinspection-file EmptyExcept, ExceptOnException, GroupedDeclaration, LongParamList, MissingUnitHeader, NestedTry, NilComparison, RedundantJump, TooLongLine, UnsortedUses
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

uses
  System.Generics.Collections, System.Generics.Defaults,   // TArray.Sort (SortDirEntries)
  uCrashDiag;   // IsFatalScanException (E3) - Verzeichnis-Fangstelle in ScanRec;
                // TPathCase (Reihenfolge, Formdatei-Paarung unter Linux)

const
  MAX_DEPTH       = 32;   // Schutz vor Symlink-Endlosschleifen
  EXCLUDED_DIRS  : array[0..7] of string = (
    '.', '..',
    '__recovery', '__history',
    '.git', '.svn', 'node_modules',
    '.sca'   // Baseline-/Artefakt-Ordner (Konzept_BaselineSca 2026-08-08)
  );

procedure SortDirEntries(var AEntries: TArray<TSearchRec>);
// Plattformunabhaengige Reihenfolge der Eintraege EINES Verzeichnisses
// (Linux-Paritaet 2026-12-17): wie FindFirst auf NTFS, d. h. nach
// TPathCase.CompareNames. Auf NTFS ist das die Reihenfolge, die FindFirst
// ohnehin liefert (gemessen: 82.242 Eintraege, 0 Abweichungen) - die
// Windows-Ausgabe bleibt gleich. Unter Linux liefert readdir die
// Hash-Reihenfolge des Dateisystems, je Maschine eine andere.
begin
  TArray.Sort<TSearchRec>(AEntries, TComparer<TSearchRec>.Construct(
    function(const L, R: TSearchRec): Integer
    begin
      Result := TPathCase.CompareNames(L.Name, R.Name);
    end));
end;

class procedure TStaticFiles.ScanRec(const Path: string; List: TStringList;
  Depth: Integer; Errors: TStringList; ATick: TScanTickProc;
  AIgnore: TIgnoreList;
  var TickCounter: Integer;
  ALogSkip: TProc<string> = nil;
  AConfigs: TStringList = nil);

  procedure LogSkip(const S: string);
  begin
    if Assigned(ALogSkip) then
      try ALogSkip(S); except end;
  end;
const
  // Tick-Callback nach so vielen verarbeiteten Eintraegen.
  // Klein genug, damit auch kleine Verzeichnisse Cancel zulassen, aber nicht
  // pro Eintrag um nicht von ProcessMessages-Overhead aufgefressen zu werden.
  TICK_EVERY = 25;
var
  SearchRec : TSearchRec;
  Entries   : TArray<TSearchRec>;
  Count     : Integer;
  Idx       : Integer;
  FullPath  : string;
  IsDir     : Boolean;
  Excluded  : Boolean;
begin
  if Depth > MAX_DEPTH then
  begin
    if Assigned(Errors) then
      Errors.Add(Format('Maximale Verzeichnistiefe erreicht: %s', [Path]));
    Exit;
  end;

  try
    // '*' statt '*.*': unter POSIX passt '*.*' nur auf Namen MIT Punkt -
    // Unterordner wie "Common" fielen weg (Linux-Lauf 2026-12-15: rc 4
    // "Keine .pas-Dateien" bei jedem verschachtelten Baum). Unter Windows
    // sind beide Masken gleich.
    if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile,
                 SearchRec) <> 0 then
      Exit;
  except
    on E: Exception do
    begin
      // E3: Stapel/Speicher erschoepft ist ein Abbruch, kein Lesefehler.
      // Wirkt seit 2026-11-14 (Review-Runde) auch wirklich: der Eintrags-
      // Fang unten und TryGetAllPasFiles reichen den Wurf jetzt durch - bis
      // dahin fing der Eintrags-Fang des Elternverzeichnisses ihn wieder
      // ein und der Scan lief mit einer halben Dateiliste weiter.
      if IsFatalScanException(E) then raise;
      if Assigned(Errors) then
        Errors.Add(Format('Verzeichnis nicht lesbar: %s (%s)',
                          [Path, E.Message]));
      Exit;
    end;
  end;

  // Erst das ganze Verzeichnis lesen, dann in fester Reihenfolge
  // abarbeiten (SortDirEntries) - Rekursion an derselben Stelle wie zuvor.
  Entries := nil;
  Count   := 0;
  try
    repeat
      if Count = Length(Entries) then
        SetLength(Entries, 2 * Count + 16);
      Entries[Count] := SearchRec;
      Inc(Count);
    until FindNext(SearchRec) <> 0;
  finally
    FindClose(SearchRec);
  end;
  SetLength(Entries, Count);
  SortDirEntries(Entries);

  for Idx := 0 to Count - 1 do
  begin
    SearchRec := Entries[Idx];
      try
        IsDir := (SearchRec.Attr and faDirectory) <> 0;

        if not IsDir then
        begin
          // Symlinks fuer Dateien skippen (faSymLink ist gesetzt)
          {$WARN SYMBOL_PLATFORM OFF}
          if (SearchRec.Attr and faSymLink) <> 0 then
          begin
            LogSkip('Skip (Symlink-Datei): ' +
                    IncludeTrailingPathDelimiter(Path) + SearchRec.Name);
            Continue;
          end;
          {$WARN SYMBOL_PLATFORM ON}
          // Dialekt-Maske (Lazarus-Pakete A2+A3): dlDelphi nimmt wie eh
          // und je nur *.pas - IsUnitLikeFile prueft .pas zuerst, der
          // Rest ist dort kalt, der Default-Lauf bleibt byte-identisch.
          // dlFpc nimmt *.pp dazu (A2: 676 Dateien / ~399k Code-Zeilen
          // im Lazarus-Baum) und *.lpr (A3: die Lazarus-Hauptprogramme,
          // 484 Dateien / ~46k Code-Zeilen, 482 davon mit program-Kopf).
          // .inc kommt BEWUSST nicht: keine der 666 .inc ist eine Unit,
          // 89,4 % sind per {%MainUnit} deklarierte Fragmente einer
          // Wirts-Unit - Fragment-Parsing ohne Kontext erfaende Funde
          // (Produktentscheid im Konzept, Abschnitt A3).
          // SCA201: eine Konfigurationsdatei geht in die ZWEITE Liste, nie
          // in List (IsUnitLikeFile ist fuer sie False). Ohne AConfigs kalt.
          TConfigFiles.AddIfConfig(Path, SearchRec.Name, Depth, AConfigs, AIgnore, ALogSkip);
          if IsUnitLikeFile(SearchRec.Name) then
          begin
            FullPath := IncludeTrailingPathDelimiter(Path) + SearchRec.Name;
            // Benutzer-Ignore-Liste: Datei wird stillschweigend uebersprungen.
            // Frueher landete "Ignoriert: ..." in Errors und damit als
            // FileError-Befund im Grid - mit dem Test-Filter wuerden hunderte
            // Zeilen Laerm produziert. Stattdessen via ALogSkip nur ins
            // scan.log - sichtbar fuer Diagnose, keine UI-Findings.
            if Assigned(AIgnore) and AIgnore.IsIgnored(FullPath) then
            begin
              LogSkip(Format('Ignoriert (Datei via ignore.txt): %s',
                             [FullPath]));
              Continue;
            end;
            List.Add(FullPath);
          end;
        end
        else
        begin
          // Ausgeschlossene Verzeichnisse (.git, __history etc.)
          Excluded := False;
          for var Ex in EXCLUDED_DIRS do
            if SameText(SearchRec.Name, Ex) then
            begin
              Excluded := True;
              Break;
            end;
          if Excluded then
          begin
            // '.' und '..' nicht loggen (jeder Ordner hat die) - sonst spammt
            // jeder besuchte Unterordner zwei "Ausgeschlossen"-Zeilen.
            if (SearchRec.Name <> '.') and (SearchRec.Name <> '..') then
              LogSkip(Format('Ausgeschlossen (Default-Verzeichnis): %s',
                [IncludeTrailingPathDelimiter(Path) + SearchRec.Name]));
            Continue;
          end;
          // Symlinks fuer Verzeichnisse skippen (Endlosschleifen-Schutz)
          {$WARN SYMBOL_PLATFORM OFF}
          if (SearchRec.Attr and faSymLink) <> 0 then
          begin
            LogSkip('Skip (Symlink-Verzeichnis): ' +
                    IncludeTrailingPathDelimiter(Path) + SearchRec.Name);
            Continue;
          end;
          {$WARN SYMBOL_PLATFORM ON}

          FullPath := IncludeTrailingPathDelimiter(Path) + SearchRec.Name;
          // Verzeichnis-Ignore (z.B. "tests/"): Unterbaum komplett ueberspringen
          if Assigned(AIgnore) and AIgnore.IsIgnored(FullPath + '/dummy.pas') then
          begin
            LogSkip(Format('Ignoriert (Verzeichnis via ignore.txt): %s',
                           [FullPath]));
            Continue;
          end;
          ScanRec(FullPath, List, Depth + 1, Errors, ATick, AIgnore,
                  TickCounter, ALogSkip, AConfigs);
        end;

        // Tick-Callback fuer UI-Responsivitaet/Cancel.
        // EAbort soll nicht abgefangen werden - sondern den Scan beenden.
        Inc(TickCounter);
        if (TickCounter mod TICK_EVERY = 0) and Assigned(ATick) then
          ATick(List.Count);
      except
        on EAbort do raise; // Abbruch durch Tick-Callback
        on E: Exception do
        begin
          // Erschoepfter Stapel/Speicher - auch aus dem rekursiven Abstieg
          // in ein Unterverzeichnis - bricht den Walk ab (E3); sonst kostet
          // ein Fehler nur diesen Eintrag.
          if IsFatalScanException(E) then raise;
          if Assigned(Errors) then
            Errors.Add(Format('Fehler bei "%s": %s',
                              [SearchRec.Name, E.Message]));
        end;
      end;
  end;
end;

class function TStaticFiles.GetAllPasFilesRecursive(const Path: string)
  : TStringList;
// Alte API - wirft keine Exception mehr, gibt aber leere Liste bei Fehler zurueck.
var
  TickCounter: Integer;
begin
  Result := TStringList.Create;
  TickCounter := 0;
  try
    if (Path = '') or not DirectoryExists(Path) then Exit;
    ScanRec(Path, Result, 0, nil, nil, nil, TickCounter);
  except
    // Niemals wirft: Result bleibt entweder leer oder enthaelt
    // bereits gefundene Dateien.
  end;
end;

procedure RotateScanLog(const ALogPath: string);
// Bewahrt das Log des VORIGEN Scans einmal auf (<Name>.prev.log), bevor
// der neue Scan es neu anlegt. Bis 2026-11-14 ueberschrieb jeder Start
// das Log - der Abbruch-Vermerk eines Laufs (=== ABBRUCH ===, Phase,
// Datei) war nach dem naechsten Scan weg, ausgerechnet nach einem
// Speicher-Abbruch, nach dem der Anwender sofort neu scannt.
// Best-effort: ein gesperrtes oder schreibgeschuetztes Log darf den
// Scan nicht verhindern.
var
  Prev : string;
begin
  try
    if not FileExists(ALogPath) then Exit;
    Prev := ChangeFileExt(ALogPath, '.prev.log');
    if FileExists(Prev) then
      System.SysUtils.DeleteFile(Prev);
    System.SysUtils.RenameFile(ALogPath, Prev);
  except
    // Rotation ist Komfort, kein Vertrag - der Scan laeuft weiter.
  end;
end;

const
  // Obergrenze des Scan-Logs fuer die anhaengenden Einzeldatei-Scans
  // (CapScanLog). 1 MB: ein Einzeldatei-Scan schreibt rund 0,4 KB (eine
  // Walk-Summenzeile, die ParseLeaks-Zeilen der Datei).
  SCAN_LOG_APPEND_CAP = 1024 * 1024;

class procedure TStaticFiles.StartNewScanLog;
begin
  RotateScanLog(TIgnoreList.LogFilePath);
end;

class procedure TStaticFiles.CapScanLog;
var
  LogPath : string;
begin
  try
    LogPath := TIgnoreList.LogFilePath;
    if FileExists(LogPath) and (TFile.GetSize(LogPath) > SCAN_LOG_APPEND_CAP) then
      RotateScanLog(LogPath);
  except
    // Kappung ist Komfort wie die Rotation - nur erschoepfter Stapel/
    // Speicher geht weiter (E3).
    if IsFatalScanException(ExceptObject) then raise;
  end;
end;

function OpenWalkLog(const ALogPath, APath: string;
  AMode: TScanLogMode): TStreamWriter;
// Das Scan-Log eines Walks oeffnen: slmNewLog - Vorlauf aufheben
// (RotateScanLog), neu anlegen, Kopfzeile; slmAppendLog - anhaengen, ohne
// Kopfzeile (die Summenzeile am Ende traegt Zeit und Pfad, NEW-1). nil,
// wenn das Log nicht zu oeffnen ist. Eigene Routine seit der Review-Runde
// 2026-11-14 (der zweite Modus trieb TryGetAllPasFiles ueber die
// Komplexitaetsschwelle); Verhalten wie vorher inline.
begin
  Result := nil;
  try
    if AMode = slmNewLog then
      RotateScanLog(ALogPath);
    Result := TStreamWriter.Create(ALogPath, AMode = slmAppendLog,
      TEncoding.UTF8);
    if AMode = slmNewLog then
      Result.WriteLine('=== Scan gestartet: ' + FormatDateTime(
        'yyyy-mm-dd hh:nn:ss', Now, TFormatSettings.Invariant)
        + ' Pfad: ' + APath + ' ===');
  except
    // Log-Datei optional - kein Hard-Fail. FreeAndNil statt nil-Zuweisung,
    // sonst leakt der StreamWriter falls Create klappt aber die erste Zeile
    // wirft (z.B. disk full).
    FreeAndNil(Result);
  end;
end;

class function TStaticFiles.TryGetAllPasFiles(const Path: string;
  out ErrorMsg: string;
  ATick: TScanTickProc;
  AIgnore: TIgnoreList;
  AConfigFiles: TStringList;
  ALogMode: TScanLogMode): TStringList;
// Neue API: gibt Fehler explizit zurueck, damit Caller informieren kann.
// ATick wird waehrend des Scans periodisch aufgerufen - Aufrufer kann
// dort ProcessMessages machen oder per Abort den Scan abbrechen.
//
// Diagnose: Schreibt eine Log-Datei nach
// %APPDATA%\StaticCodeAnalyser\StaticCodeAnalyser_scan.log
// mit allen betretenen Verzeichnissen und ggf. Fehlern. Hilft bei Reports
// von "Scan haengt bei N Dateien". Pfad kommt aus TIgnoreList.LogFilePath
// (selbes Verzeichnis wie ignore.txt).
var
  Errors      : TStringList;
  TickCounter : Integer;
  LogPath     : string;
  LogStream   : TStreamWriter;

  procedure Log(const S: string);
  begin
    if Assigned(LogStream) then
      try LogStream.WriteLine(S); except end;
  end;

begin
  // nil-init damit bei OOM waehrend zweiter Allokation die erste nicht leakt;
  // .Free ist nil-safe und das finally raeumt auf egal wo wir abbrechen.
  Result      := nil;
  Errors      := nil;
  LogStream   := nil;
  ErrorMsg    := '';
  TickCounter := 0;
  // Log liegt im selben Verzeichnis wie die Ignore-Liste (=ConfigDir).
  // Verzeichnis ggf. anlegen, sonst scheitert TStreamWriter.Create.
  LogPath := TIgnoreList.LogFilePath;
  try
    if not DirectoryExists(TIgnoreList.ConfigDir) then
      ForceDirectories(TIgnoreList.ConfigDir);
  except
    // bei Berechtigungsproblem: Log einfach unterdruecken
  end;
  try
    Result := TStringList.Create;
    Errors := TStringList.Create;
    // Neues Log nur fuer einen eigenen Scan (slmNewLog), sonst anhaengen
    // (s. OpenWalkLog). nil = ohne Log weiter.
    LogStream := OpenWalkLog(LogPath, Path, ALogMode);

    if Path = '' then
    begin
      ErrorMsg := 'Kein Pfad angegeben';
      Exit;
    end;
    if not DirectoryExists(Path) then
    begin
      ErrorMsg := Format('Verzeichnis nicht gefunden: %s', [Path]);
      Log('ABBRUCH: ' + ErrorMsg);
      Exit;
    end;
    try
      if Assigned(AIgnore) and (ALogMode = slmNewLog) then
        Log(Format('Ignore-Liste aktiv: %d Muster aus %s',
                   [AIgnore.PatternCount, AIgnore.ConfigFilePath]));
      // ALogSkip-Callback: ScanRec ruft das pro skip-event (Ignore/Excluded
      // /Symlink). Capture LogStream direkt - nested procs (Log) sind in
      // anonymous methods nicht referenzierbar (E2555). Beim Anhaengen
      // (NEW-1) nur zaehlen: die Zeilen je Eintrag waren der Grossteil des
      // Wachstums - je Silent-Scan eine Zeile je __history/.git-Ordner.
      var CaptStream := LogStream;
      var Detail     := ALogMode = slmNewLog;
      var Skipped    := 0;
      ScanRec(Path, Result, 0, Errors, ATick, AIgnore, TickCounter,
        procedure(S: string)
        begin
          if not Detail then
            Inc(Skipped)
          else if Assigned(CaptStream) then
            try CaptStream.WriteLine(S); except end;
        end,
        AConfigFiles);
      if Detail then
        Log(Format('=== Scan fertig: %d Dateien, %d Eintraege gepruft ===',
                   [Result.Count, TickCounter]))
      else
        // Die EINE Zeile des anhaengenden Walks; Fehler nur gezaehlt - ein
        // dauerhaft unlesbarer Ordner kaeme sonst bei jedem Scan neu dazu.
        Log(Format('=== Walk (angehaengt) %s %s: %d Dateien, %d Eintraege, '
                   + '%d uebersprungen, %d Fehler ===',
                   [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now,
                     TFormatSettings.Invariant), Path, Result.Count,
                    TickCounter, Skipped, Errors.Count]));
    except
      on EAbort do
      begin
        Log('ABBRUCH durch User');
        FreeAndNil(Result);
        raise;
      end;
      on E: Exception do
      begin
        // E3: kein halbes Ergebnis - die Liste geht frei, der Wurf weiter
        // (CLI: Exit 99 ohne Bericht; IDE/Standalone: Abbruch-Meldung).
        if IsFatalScanException(E) then
        begin
          try
            Log('ABBRUCH: ' + E.ClassName + ': ' + E.Message);
          except
          end;
          FreeAndNil(Result);
          raise;
        end;
        ErrorMsg := 'Unerwarteter Fehler: ' + E.Message;
        Log('AUSNAHME: ' + E.ClassName + ': ' + E.Message);
      end;
    end;
    if Errors.Count > 0 then
      ErrorMsg := Errors.Text;
    // Beim Anhaengen steht nur die Zahl in der Summenzeile (s. oben).
    if (Errors.Count > 0) and (ALogMode = slmNewLog) then
    begin
      Log('--- Fehler waehrend Scan ---');
      Log(Errors.Text);
    end;
  finally
    Errors.Free;
    if Assigned(LogStream) then
      LogStream.Free;
  end;
end;

class function TStaticFiles.ValidatePath(const Path: string): boolean;
begin
  if Path = '' then Exit(False);
  try
    Result := DirectoryExists(Path) or FileExists(Path);
  except
    Result := False;
  end;
end;

class function TStaticFiles.FindProjectRoot(const AFilePath: string): string;

  function HasProjectFile(const Dir: string): Boolean;
  var
    SR : TSearchRec;
  begin
    Result := False;
    if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.dproj', faAnyFile, SR) = 0 then
    begin
      FindClose(SR);
      Exit(True);
    end;
    if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.dpk', faAnyFile, SR) = 0 then
    begin
      FindClose(SR);
      Exit(True);
    end;
    if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.dpr', faAnyFile, SR) = 0 then
    begin
      FindClose(SR);
      Exit(True);
    end;
    // P4.6 (A6/C5, 2026-09-18), NUR dlFpc: die Lazarus-Pendants
    // .lpi/.lpk/.lpr zaehlen als Projektwurzel-Marker. Das Konzept
    // stuft die dialektFREIE Variante als riskant ein - der
    // Delphi-Korpus traegt 195 .lpi, ein frueherer Wurzel-Treffer
    // aenderte dort den Index-Root von Einzeldatei-Scans und damit
    // die Cross-Unit-Sicht. Hinter dem View-State ist der
    // Delphi-Pfad mechanisch unveraendert.
    if ScanDialect = dlFpc then
    begin
      if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.lpi', faAnyFile, SR) = 0 then
      begin
        FindClose(SR);
        Exit(True);
      end;
      if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.lpk', faAnyFile, SR) = 0 then
      begin
        FindClose(SR);
        Exit(True);
      end;
      if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.lpr', faAnyFile, SR) = 0 then
      begin
        FindClose(SR);
        Exit(True);
      end;
    end;
  end;

  function IsVcsRoot(const Dir: string): Boolean;
  begin
    Result := DirectoryExists(IncludeTrailingPathDelimiter(Dir) + '.git')
           or DirectoryExists(IncludeTrailingPathDelimiter(Dir) + '.svn')
           or DirectoryExists(IncludeTrailingPathDelimiter(Dir) + '.hg');
  end;

var
  Dir, Parent, Fallback : string;
  Steps : Integer;
begin
  Fallback := ExtractFilePath(AFilePath);
  Result := Fallback;
  if Fallback = '' then Exit;
  Dir := ExcludeTrailingPathDelimiter(Fallback);
  // Maximal 12 Ebenen aufsteigen - schuetzt vor Endlos-Loop bei kaputten
  // UNC-Pfaden / Sym-Link-Zyklen.
  Steps := 0;
  while (Dir <> '') and (Steps < 12) do
  begin
    if HasProjectFile(Dir) then Exit(IncludeTrailingPathDelimiter(Dir));
    if IsVcsRoot(Dir) then Exit(IncludeTrailingPathDelimiter(Dir));
    Parent := ExtractFileDir(Dir);
    if (Parent = '') or (Parent = Dir) then Break;  // root reached
    Dir := Parent;
    Inc(Steps);
  end;
  Result := Fallback;
end;

class function TStaticFiles.IsUnitLikeFile(const AFileName: string): Boolean;
// '.pas' zuerst - bei dlDelphi ist alles danach kalt und das Verhalten
// gleich dem alten MatchesMask('*.pas'). Vertrag und Konsumenten: siehe
// Deklarationskommentar.
var
  Low : string;
begin
  Low := LowerCase(AFileName);
  Result := Low.EndsWith('.pas');
  if (not Result) and (FScanDialect = dlFpc) then
    Result := Low.EndsWith('.pp') or Low.EndsWith('.lpr');
end;

class function TStaticFiles.PairedFormFile(const AUnitFile: string): string;
begin
  Result := TPathCase.OnDisk(ChangeFileExt(AUnitFile, '.dfm'));
  if TFile.Exists(Result) then Exit;
  if FScanDialect = dlFpc then
  begin
    Result := TPathCase.OnDisk(ChangeFileExt(AUnitFile, '.lfm'));
    if TFile.Exists(Result) then Exit;
  end;
  Result := '';
end;

class function TStaticFiles.PairedUnitFile(const AFormFile: string): string;
begin
  Result := TPathCase.OnDisk(ChangeFileExt(AFormFile, '.pas'));
  if TFile.Exists(Result) then Exit;
  if FScanDialect = dlFpc then
  begin
    Result := TPathCase.OnDisk(ChangeFileExt(AFormFile, '.pp'));
    if TFile.Exists(Result) then Exit;
  end;
  Result := '';
end;

class function TStaticFiles.IsFormFileName(const AFileName: string): Boolean;
var
  Low : string;
begin
  Low := LowerCase(AFileName);
  Result := Low.EndsWith('.dfm');
  if (not Result) and (FScanDialect = dlFpc) then
    Result := Low.EndsWith('.lfm');
end;

class function TStaticFiles.IsFormFileNameAnyDialect(
  const AFileName: string): Boolean;
var
  Low : string;
begin
  Low := LowerCase(AFileName);
  Result := Low.EndsWith('.dfm') or Low.EndsWith('.lfm');
end;

class function TStaticFiles.PairedUnitFileAnyDialect(
  const AFormFile: string): string;
begin
  Result := TPathCase.OnDisk(ChangeFileExt(AFormFile, '.pas'));
  if TFile.Exists(Result) then Exit;
  if LowerCase(ExtractFileExt(AFormFile)) = '.lfm' then
  begin
    Result := TPathCase.OnDisk(ChangeFileExt(AFormFile, '.pp'));
    if TFile.Exists(Result) then Exit;
  end;
  Result := '';
end;

{ TConfigFiles }

class function TConfigFiles.Collect(const Path: string;
  AIgnore: TIgnoreList): TStringList;
var
  Units       : TStringList;
  TickCounter : Integer;
begin
  Result := TStringList.Create;
  try
    if (Path = '') or not DirectoryExists(Path) then Exit;
    // ScanRec faengt Fehler je Eintrag selbst (ohne Errors-Liste: still);
    // ohne Tick-Callback gibt es auch kein EAbort. Die Klammer um alles:
    // wirft ScanRec doch (Speicher), geht das Ergebnis mit, statt zu
    // lecken (Review Bereich C, Minor).
    Units := TStringList.Create;
    TickCounter := 0;
    try
      TStaticFiles.ScanRec(Path, Units, 0, nil, nil, AIgnore, TickCounter, nil, Result);
    finally
      Units.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

class function TConfigFiles.IsConfigFile(const AFileName: string): Boolean;
var
  Name : string;
begin
  Name := LowerCase(ExtractFileName(AFileName));
  Result := Name.EndsWith('.ini') and (Name <> 'analyser.ini');
end;

class function TConfigFiles.IsInPlatformOutputDir(const AFilePath: string;
  ALevels: Integer): Boolean;
const
  // Delphi-/RAD-Plattformnamen als Ausgabeordner ($(Platform)<Trenner>$(Config)).
  OUTPUT_DIRS: array[0..9] of string = ('win32', 'win64', 'win64x',
    'linux64', 'osx64', 'osxarm64', 'android', 'android64', 'iosdevice64',
    'iossimarm64');
var
  Segs  : TArray<string>;
  First : Integer;
  i     : Integer;
  D     : string;
begin
  Result := False;
  Segs := LowerCase(ExcludeTrailingPathDelimiter(ExtractFilePath(AFilePath)))
    .Split([PathDelim, '/']);
  First := Length(Segs) - ALevels;
  if First < 0 then
    First := 0;
  for i := First to High(Segs) do
    for D in OUTPUT_DIRS do
      if Segs[i] = D then
        Exit(True);
end;

class procedure TConfigFiles.AddIfConfig(const ADir, AName: string;
  ADepth: Integer; AConfigs: TStringList; AIgnore: TIgnoreList;
  ALogSkip: TProc<string>);
var
  FullPath : string;
  Skip     : string;
begin
  if (AConfigs = nil) or not IsConfigFile(AName) then Exit;
  FullPath := IncludeTrailingPathDelimiter(ADir) + AName;
  Skip := '';
  if IsInPlatformOutputDir(FullPath, ADepth) then
    Skip := 'Konfigurationsdatei im Ausgabeordner: '
  else if Assigned(AIgnore) and AIgnore.IsIgnored(FullPath) then
    Skip := 'Ignoriert (Datei via ignore.txt): ';
  if Skip = '' then
    AConfigs.Add(FullPath)
  else if Assigned(ALogSkip) then
    ALogSkip(Skip + FullPath);
end;

end.
