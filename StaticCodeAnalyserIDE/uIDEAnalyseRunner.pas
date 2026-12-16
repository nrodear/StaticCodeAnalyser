unit uIDEAnalyseRunner;

// Drei Analyse-Pipelines des Frame-Plugins - seit dem Plugin-Audit (Stufe 3)
// ASYNCHRON in einem Worker-Thread (Muster: TWatchAnalyzer):
//   * RunAll       - rekursiver Verzeichnis-Scan + alle Detektoren
//                    (Scan-Phase + Datei-Phase, MAX_SCAN_FILES Hardlimit)
//   * RunCurrent   - eine einzelne Pas-Datei
//   * RunChanged   - VCS-Diff (Git/SVN) + nur die geaenderten Dateien
//
// Threading-Modell (ersetzt den frueheren synchronen UI-Thread-Scan mit
// Application.ProcessMessages + GLiveAnalyserFrame-Sentinel):
//
//   * Genau EIN Worker-Slot (FWorker). Zweiter Start waehrend eines Laufs
//     wird mit Status-Meldung abgelehnt.
//   * Der Worker fasst NIE Frame-eigene Objekte an: UsesCheck ist eine
//     Bool-Kopie, die IgnoreList eine Deep-Copy (TIgnoreList.CopyFrom,
//     Ownership beim Worker). Engine-Serialisierung uebernimmt der
//     prozessweite Engine-Lock in TAnalysisSession.Run.
//   * Progress: Worker throttled (~10/s) und queued reine Zahlen via
//     TThread.Queue auf den UI-Thread; die UI-Logik (Marquee/Normal,
//     Statustexte, Cancel-Poll) laeuft in HandleProgressUI.
//   * Ergebnis: Synchronize(DeliverResults) NACH TAnalysisSession.Run
//     (Engine-Lock dort bereits freigegeben -> deadlock-frei).
//   * Cancel: FProgress.Cancelled wird im UI-Tick gepollt -> Worker.
//     Terminate; die Engine-Progress-Closure prueft CheckTerminated und
//     wirft EAbort im Worker-Kontext (Engine raeumt auf wie bisher).
//     GILT NUR FUER DIE BULK-SCOPES (bkAll/bkChanged). Bei bkCurrent
//     (ssSingleFile) reicht TAnalysisSession.Run den Req.Progress NICHT
//     weiter - beide AnalyzeLeaks-Ueberladungen haben keinen
//     Progress-Parameter. Die Closure laeuft dort nie, der Scan geht bis
//     zum natuerlichen Ende. Siehe StartWorker.
//   * Lifecycle: FRunner-Rueckreferenz im Worker wird AUSSCHLIESSLICH auf
//     dem UI-Thread gelesen (Queue-/Synchronize-Closures) und geschrieben
//     (Runner-Destructor detacht: FRunner := nil + Terminate +
//     RemoveQueuedEvents). Ein detachter Worker scannt zu Ende bzw. bricht
//     am naechsten Tick ab (nur Bulk, s.o.) und liefert nichts aus.
//     Freigegeben wird er NICHT selbst - FreeOnTerminate ist seit Welle 1b
//     aus, GBulkWorkers besitzt ihn und Reap/Join raeumt. KEIN
//     Pointer-Sentinel, KEIN WaitFor noetig.
//
// Frame-Click-Handler shrinken auf Validierung + PrepareAnalysis +
// Runner.RunX; FinishAnalysis haengt am OnRunDone-Callback (feuert nach
// jedem Lauf-Ende: normal, Cancel oder Fehler).

interface

uses
  System.Classes, System.Generics.Collections,
  Vcl.ComCtrls,
  uMethodd12, uIgnoreList, uRepoSettings,
  uIDEAnalyseProgress;

type
  // Status-Update-Callback (Frame.StatusMode / Frame.StatusProgress).
  TAnalyseStatusProc = procedure(const T: string) of object;

  // Result-Delivery-Callback (Frame.PopulateFindings - exakte Signatur).
  // Findings sind BORROWED - der Runner gibt die Liste nach dem Aufruf frei.
  TAnalyseFindingsProc = procedure(const F: TObjectList<TLeakFinding>;
                                   const BaseDir: string) of object;

  // Lauf-Ende-Callback (Frame.FinishAnalysis) - feuert nach JEDEM Ausgang.
  TAnalyseDoneProc = procedure of object;

  TAnalyseRunner = class;

  // Art des Laufs - steuert Request-Aufbau + Progress-UI-Verhalten.
  // bkAll deckt seit dem Smart-Path (2026-07-22) auch .dproj/.groupproj ab:
  // der Worker leitet aus der Pfad-Endung ssRecursive/ssProject/ssProjectGroup
  // ab (frueheres ToolsAPI-bkProject/bkGroup entfernt, da der '...'-Dialog
  // die Projekt-/Gruppen-Datei liefert).
  TBulkScanKind = (bkAll, bkCurrent, bkChanged);

  // Teilfall eines Abbruchs (FFatal): erschoepfter Speicher (E2/E3) oder -
  // S2 (2026-12-16) - beschaedigter Speicher (uCrashDiag.
  // IsMemoryCorruptionFault); bfcOther = erschoepfter Stapel.
  TBulkFatalCause = (bfcOther, bfcOutOfMemory, bfcCorruption);

  // Worker-Thread fuer genau einen Scan-Request. NICHT selbstfreigebend -
  // FreeOnTerminate ist aus (Welle 1b), Eigentuemer ist GBulkWorkers;
  // ReapBulkWorkers/JoinAllBulkWorkers geben ihn frei. Nach Detach durch
  // den Runner laeuft er ins Leere.
  TBulkScanWorker = class(TThread)
  private
    // NUR auf dem UI-Thread lesen/schreiben (Queue-/Synchronize-Closures
    // bzw. Runner-Destructor). Der Worker-Thread selbst fasst FRunner nie an.
    FRunner    : TAnalyseRunner;
    FKind      : TBulkScanKind;
    FPath      : string;
    FFiles     : TArray<string>;
    FUsesCheck : Boolean;
    // Projekt in der IDE ungespeichert (Konzept_ProjektFormEintraege 4.5):
    // die Projektdatei-Familie SCA209-212/214-217 laeuft in diesem Lauf
    // nicht (TScanRequest.SkipProjectFileRules). Nur bkAll mit .dproj/
    // .groupproj; der UI-Thread liest es nach dem Lauf fuer die Statuszeile.
    FSkipProjectFileRules : Boolean;
    FIgnore    : TIgnoreList;   // eigene Deep-Copy, Ownership hier
    FLastTick  : Cardinal;      // Throttle-State (nur Worker-Thread)
    FFilePhase : Boolean;       // Phasen-Wechsel Scan->Datei erzwingt Tick
    FTooMany   : Boolean;
    FCancelled : Boolean;
    FErrorMsg  : string;
    // E3 (2026-11-14): Abbruch an erschoepftem Stapel oder Speicher
    // (IsFatalScanException). Das Teilergebnis ist dann schon verworfen.
    FFatal     : Boolean;
    FFatalCause : TBulkFatalCause;   // Teilfall von FFatal (Meldung)
    // Dateizahl fuer die Abbruch-Meldung (E2): Walk-Zaehler (Total < 0)
    // bzw. Gesamtzahl der Datei-Phase. Nur der Worker schreibt, der UI-
    // Thread liest nach Synchronize.
    FFilesFound : Integer;
    FFilesTotal : Integer;
    FFindings  : TObjectList<TLeakFinding>;
    FBaseDir   : string;
    procedure QueueProgress(ACurrent, ATotal: Integer);
    procedure DeliverResults;   // via Synchronize (UI-Thread)
  protected
    procedure Execute; override;
  public
    // AIgnoreCopy: Ownership geht an den Worker ueber (auch im Fehlerfall).
    constructor Create(ARunner: TAnalyseRunner; AKind: TBulkScanKind;
      const APath: string; const AFiles: TArray<string>;
      AUsesCheck: Boolean; AIgnoreCopy: TIgnoreList;
      ASkipProjectFileRules: Boolean);
    destructor Destroy; override;
  end;

  TAnalyseRunner = class(TComponent)
  private
    // Refs (kein Ownership - alle leben im Frame; der Runner wird im
    // Frame-Destructor VOR den Widgets freigegeben, d.h. solange der
    // Runner lebt, leben auch ProgressBar/Controller/Callbacks).
    FProgress     : TAnalyseProgressController;
    FRepoSettings : TRepoSettings;
    FIgnoreList   : TIgnoreList;
    FProgressBar  : TProgressBar;
    FOnStatusMode     : TAnalyseStatusProc;
    FOnStatusProgress : TAnalyseStatusProc;
    FOnFindings       : TAnalyseFindingsProc;
    FOnRunDone        : TAnalyseDoneProc;
    // E2 (2026-11-14): leert nach einem fatalen Abbruch Grid, Funde und
    // Editor-Marker des Docks; das Argument ist der kurze Grund fuer die
    // Platzhalterzeile (m7). Optional wie FOnRunDone.
    FOnDiscardResults : TAnalyseStatusProc;
    // Die Abbruch-Meldung selbst: Statuszeile UND Tooltip (Frame.
    // StatusAbort). Optional - ohne ihn geht sie an FOnStatusMode.
    FOnAbortStatus    : TAnalyseStatusProc;
    // Aktiver Worker-Slot; nil = idle. Nur UI-Thread.
    FWorker       : TBulkScanWorker;
    // Meldung eines fatalen Abbruchs (E2): Dateizahl und Ausweg.
    procedure ReportFatalAbort(AWorker: TBulkScanWorker);
    function  StartWorker(AKind: TBulkScanKind; const APath: string;
      const AFiles: TArray<string>; ATotalKnown: Integer;
      ASkipProjectFileRules: Boolean = False): Boolean;
    // Vom Worker via TThread.Queue: UI-Progress (Marquee/Normal, Texte,
    // Cancel-Poll).
    procedure HandleProgressUI(ACurrent, ATotal: Integer);
    // Vom Worker via Synchronize: Ergebnis-Uebergabe + UI-Abschluss.
    // AFindings ist BORROWED (Worker gibt frei); Lauf-Ausgang (Cancelled/
    // TooMany/ErrorMsg/BaseDir) wird direkt aus den Worker-Feldern gelesen
    // (gleiche Unit).
    procedure HandleScanDone(AWorker: TBulkScanWorker;
      const AFindings: TObjectList<TLeakFinding>);
  public
    constructor Create(AOwner: TComponent;
                       AProgress: TAnalyseProgressController;
                       ARepoSettings: TRepoSettings;
                       AIgnoreList: TIgnoreList;
                       AProgressBar: TProgressBar;
                       AOnStatusMode, AOnStatusProgress: TAnalyseStatusProc;
                       AOnFindings: TAnalyseFindingsProc;
                       AOnRunDone: TAnalyseDoneProc;
                       AOnDiscardResults: TAnalyseStatusProc = nil;
                       AOnAbortStatus: TAnalyseStatusProc = nil); reintroduce;
    destructor Destroy; override;

    // ASkipProjectFileRules: der Aufrufer hat per ToolsAPI festgestellt,
    // dass das Projekt bzw. die Gruppe APath ungespeichert ist - die
    // Projektdatei-Pruefungen SCA209-212/214-217 entfallen in diesem Lauf,
    // die Statuszeile sagt es nach dem Lauf (Konzept_ProjektFormEintraege
    // 4.5). Wirkt nur bei .dproj/.groupproj.
    procedure RunAll(const APath: string; ASkipProjectFileRules: Boolean = False);
    procedure RunCurrent(const AFilePath: string);
    procedure RunChanged(const AStartPath: string);

    // Direkter Abbruch (zusaetzlich zum FProgress.Cancelled-Poll):
    // terminiert den Worker sofort. Die Engine bricht am naechsten
    // Progress-Tick ab - ABER NUR bei den Bulk-Laeufen (RunAll/RunChanged).
    // Fuer RunCurrent ist der Aufruf folgenlos: der ssSingleFile-Pfad der
    // Engine kennt keinen Progress-Callback, der Scan laeuft zu Ende.
    // Ein echter Abbruch dort braucht ein Cancel-Token in der
    // Engine-Facade, das die Pre-Index-Schleifen mitpruefen.
    procedure CancelRun;

    function IsBusy: Boolean;
  end;

// Welle 1b (2026-07-20): joint ALLE lebenden Bulk-Worker (auch beim
// Dock-Close detachte "Orphans") - Pflichtaufruf im BPL-Unload-Pfad,
// BEVOR die Package-Code-Pages entladen werden. Seit A.4 ist das die
// BARRIERE am Anfang von uIDEExpert.TeardownUiElements: WaitFor pumpt
// CheckSynchronize, gequeuete Worker-Closures laufen also noch aus und
// duerfen auf alles treffen - deshalb muss der Join laufen, solange die
// gesamte Oberflaeche noch lebt. Main-Thread-only.
procedure JoinAllBulkWorkers;

implementation

// noinspection-file BeginEndRequired, ClassPerFile, ConcatToFormat, CyclomaticComplexity, DigitGrouping, DuplicateString, ExceptionTooGeneral, ExceptOnException, LongParamList, NestedTry, PublicField, PublicMemberWithoutDoc, RedundantJump, TooLongLine, UnsortedUses
// Plugin-Top-Level: catch-all an OTAPI/Detector-Grenzen - eine geworfene
// Exception darf nie die laufende IDE killen. Idiomatisch fuer IDE-Plugins.
// ClassPerFile: Worker-Thread + Runner bilden eine Lifecycle-Einheit
// (Detach-Protokoll ueber private Felder) - gleiche Konvention wie
// uIDEWatchMode (Manager + Worker in einer Unit).

uses
  System.SysUtils, System.IOUtils, System.Math,
  Winapi.Windows,                    // GetTickCount
  uVcsChanges, uStaticFiles, uEngineApi,
  uCrashDiag,                        // EStackExhausted - nie verschlucken
  uLocalization;                     // _() Macro

const
  MAX_SCAN_FILES = 20000; // Hardlimit - schuetzt vor Endlos-Scan

var
  // Welle 1b (2026-07-20): ALLE Bulk-Worker (FreeOnTerminate ist AUS, die
  // Unit besitzt die Threads). Reap bei jedem StartWorker; JoinAllBulkWorkers
  // im BPL-Unload-Pfad. Deckt auch Dock-Close-Orphans (frueherer Detach lief
  // ohne Join) und schliesst das Selbst-Free-Epilog-Fenster (kein
  // FreeOnTerminate-Destroy in Package-Code mehr). Main-Thread-only.
  GBulkWorkers : TList<TThread> = nil;

// Teilfall eines Scan-Abbruchs fuer die Meldung (ReportFatalAbort).
function FatalCauseOf(E: Exception): TBulkFatalCause;
begin
  if E is EOutOfMemory then
    Result := bfcOutOfMemory
  else if IsMemoryCorruptionFault(E) then   // S2 (2026-12-16)
    Result := bfcCorruption
  else
    Result := bfcOther;
end;

procedure ReapBulkWorkers;
var
  i : Integer;
begin
  if not Assigned(GBulkWorkers) then Exit;
  for i := GBulkWorkers.Count - 1 downto 0 do
    if GBulkWorkers[i].Finished then
    begin
      GBulkWorkers[i].Free;
      GBulkWorkers.Delete(i);
    end;
end;

procedure JoinAllBulkWorkers;
var
  i : Integer;
begin
  if not Assigned(GBulkWorkers) then Exit;
  for i := 0 to GBulkWorkers.Count - 1 do
    GBulkWorkers[i].Terminate;
  for i := GBulkWorkers.Count - 1 downto 0 do
  begin
    try
      GBulkWorkers[i].WaitFor;   // pumpt CheckSynchronize im Main-Thread
    except
    end;
    GBulkWorkers[i].Free;
    GBulkWorkers.Delete(i);
  end;
end;

{ ---- TBulkScanWorker ---- }

constructor TBulkScanWorker.Create(ARunner: TAnalyseRunner;
  AKind: TBulkScanKind; const APath: string; const AFiles: TArray<string>;
  AUsesCheck: Boolean; AIgnoreCopy: TIgnoreList;
  ASkipProjectFileRules: Boolean);
begin
  inherited Create(False);  // sofort starten
  // Welle 1b (2026-07-20): FreeOnTerminate AUS - GBulkWorkers besitzt den
  // Thread (Reap in StartWorker, Join beim BPL-Unload). Selbst-Free wuerde
  // den Destruktor-Epilog in Package-Code legen, der beim Unload weg ist.
  FreeOnTerminate := False;
  FRunner    := ARunner;
  FKind      := AKind;
  FPath      := APath;
  FFiles     := AFiles;
  FUsesCheck := AUsesCheck;
  FIgnore    := AIgnoreCopy;
  // Vor Execute gesetzt: der Thread startet erst in AfterConstruction.
  FSkipProjectFileRules := ASkipProjectFileRules;
end;

destructor TBulkScanWorker.Destroy;
begin
  FreeAndNil(FIgnore);
  FreeAndNil(FFindings);
  inherited;
end;

procedure TBulkScanWorker.QueueProgress(ACurrent, ATotal: Integer);
begin
  TThread.Queue(Self,
    procedure
    begin
      // FRunner-Zugriff auf dem UI-Thread; Runner-Destructor hat ggf.
      // detacht (nil) - dann ist der Tick ein No-op.
      if Assigned(FRunner) then
        FRunner.HandleProgressUI(ACurrent, ATotal);
    end);
end;

procedure TBulkScanWorker.Execute;
begin
  try
    try
      var Req := TScanRequest.Init;
      // Config hat der Aufrufer via SetupForRun gesetzt (unter Engine-Lock).
      Req.SkipConfig := True;
      Req.UsesCheck  := FUsesCheck;
      case FKind of
        bkAll:
          begin
            // Smart-Path (User 2026-07-22): der ▶-Button-Pfad kann ein
            // Verzeichnis ODER eine .dproj/.groupproj sein (der '...'-Dialog
            // laesst beides zu). Endung entscheidet den Engine-Scope; die
            // .dproj/.groupproj-Aufloesung inkl. Auto-IndexRoot/BaseDir macht
            // der Engine-Dispatch (uEngineApi). IgnoreList wirkt bei
            // ssRecursive im Walk, bei ssProject/ssProjectGroup im Dispatch.
            if SameText(ExtractFileExt(FPath), '.dproj') then
              Req.Scope := ssProject
            else if SameText(ExtractFileExt(FPath), '.groupproj') then
              Req.Scope := ssProjectGroup
            else
              Req.Scope := ssRecursive;
            Req.Path       := FPath;
            Req.IgnoreList := FIgnore;
            // Nur bei Projekt/Gruppe wirksam; ein Ordner-Scan kennt die
            // Projektdatei-Familie ohnehin nicht.
            Req.SkipProjectFileRules := FSkipProjectFileRules
              and (Req.Scope in [ssProject, ssProjectGroup]);
            // FBaseDir (Plugin-lokal fuer Marker/Export): bei Projektdatei
            // deren Verzeichnis; die Engine liefert intern zusaetzlich den
            // CommonRoot fuer die Findings-Pfade.
            if Req.Scope in [ssProject, ssProjectGroup] then
              FBaseDir := ExtractFilePath(FPath)
            else
              FBaseDir := FPath;
          end;
        bkCurrent:
          begin
            // Single-File mit projektweitem Symbol-Index (Cross-Unit-
            // Detektoren). ProjectRoot via .dproj/.dpk/.dpr-Walk-Up.
            Req.Scope                 := ssSingleFile;
            Req.Path                  := FPath;
            Req.SingleFileProjectRoot := TStaticFiles.FindProjectRoot(FPath);
            FBaseDir                  := ExtractFilePath(FPath);
          end;
        bkChanged:
          begin
            Req.Scope := ssFileList;
            Req.Files := FFiles;
            FBaseDir  := FPath;
          end;
      else
        ; // alle TBulkScanKind-Werte oben abgedeckt
      end;

      // Progress fuer die Lang-Laeufer.
      //
      // ACHTUNG, die Minimal-Closure fuer bkCurrent ist WIRKUNGSLOS: sie
      // war als Terminate-Responsivitaet gedacht, aber
      // TAnalysisSession.Run reicht Req.Progress im ssSingleFile-Zweig
      // nicht weiter (beide TStaticAnalyzer2.AnalyzeLeaks-Ueberladungen
      // haben keinen Progress-Parameter, nur AnalyzeLeaksRecursive und
      // AnalyzeLeaksFromList haben einen). bkCurrent laeuft trotz
      // Terminate weiterhin komplett durch - der Zustand, den Welle 1b
      // beheben wollte, besteht fort.
      //
      // Sie bleibt stehen, weil sie sofort greift, sobald die Engine den
      // Callback durchreicht. Das allein genuegt allerdings nicht:
      // SafeProgress feuert einmal je Datei, bei ssSingleFile also genau
      // einmal - und zwar NACH den Pre-Index-Builds, die den Grossteil der
      // Zeit kosten. Ein wirksamer Abbruch braucht ein Cancel-Token in der
      // Engine-Facade.
      // Die Dateizahl fuer eine Abbruch-Meldung (E2) haelt auch diese
      // Closure fest (Review-Runde 2026-11-14, M3) - heute folgenlos, weil
      // die Engine sie bei ssSingleFile nicht ruft; ReportFatalAbort nennt
      // dann keine Zahl statt '0 Dateien'.
      if FKind = bkCurrent then
        Req.Progress :=
          procedure(Current, Total: Integer)
          begin
            if Total < 0 then
              FFilesFound := Current
            else
              FFilesTotal := Total;
            if TThread.CheckTerminated then Abort;
          end
      else
        Req.Progress :=
          procedure(Current, Total: Integer)
          // Laeuft im WORKER-Thread (Engine-Callback). Kein UI-Zugriff -
          // nur Cancel-/Limit-Checks + gedrosseltes Queue der Zahlen.
          var
            tick  : Cardinal;
            force : Boolean;
          begin
            // Dateizahl fuer eine Abbruch-Meldung festhalten (E2) - vor
            // Abbruch-Pruefung und Drossel, also bei JEDEM Tick.
            if Total < 0 then
              FFilesFound := Current
            else
              FFilesTotal := Total;
            // Cancel (CancelRun/Detach/IDE-Shutdown): EAbort im Worker-
            // Kontext - die Engine raeumt ihre Result-Liste selbst auf.
            if TThread.CheckTerminated then
              Abort;
            if (Total < 0) and (Current > MAX_SCAN_FILES) then
            begin
              FTooMany := True;
              Abort;
            end;
            // (0, N) meldet die Engine VOR den Pre-Indizes (M3): nur die
            // Dateizahl merken (oben), die Anzeige bleibt animiert. Bis
            // 2026-11-14 (Review-Runde, NEW-2) stand dann waehrend des
            // ganzen Pre-Index ein starres 'Datei 0 / N (0%)' da - der Scan
            // sah haengengeblieben aus. Der erste echte Tick (1, N) schaltet.
            if (Total >= 0) and (Current = 0) then
              Exit;
            // Phasen-Wechsel Scan->Datei erzwingt einen Tick, damit der
            // Marquee->Normal-Switch nicht am Throttle haengt.
            force := (Total >= 0) and not FFilePhase;
            if force then FFilePhase := True;
            tick := GetTickCount;
            if force or (tick - FLastTick > 100)
               or ((Total > 0) and (Current = Total)) then
            begin
              FLastTick := tick;
              QueueProgress(Current, Total);
            end;
          end;

      var Ses := TAnalysisSession.Create;
      var Res: TScanResult := nil;
      try
        Res := Ses.Run(Req);
        FFindings := Res.ReleaseFindings;
      finally
        Res.Free;
        Ses.Free;
      end;
    except
      on EAbort do
        FCancelled := True;   // Cancel ODER Datei-Limit (FTooMany unterscheidet)
      // Erschoepfter Stapel oder Speicher (IsFatalScanException, E3): der
      // Scan ist ABGEBROCHEN. Die Engine hat ihr Teilergebnis bereits
      // freigegeben; FFindings ist hier nil (Ses.Run kehrte nicht zurueck),
      // FreeAndNil nur als Netz. Bewusst NICHT mehr weiterreichen: bis
      // 2026-11-14 stand hier 'on EStackExhausted do raise' - die Ausnahme
      // sprang am Synchronize(DeliverResults) vorbei, HandleScanDone lief
      // nie, FWorker blieb belegt und das Dock zeigte bis zum Schliessen
      // des Fensters 'An analysis is already running'. Nicht verschluckt
      // im Sinn der Regel von 2026-08-04 ist der Stapel trotzdem: dieser
      // Thread rechnet nach dem Abbruch nichts mehr, er meldet nur noch
      // das Ende und endet - seine verlorene Schutzseite stirbt mit ihm.
      on E: Exception do
      begin
        if IsFatalScanException(E) then
        begin
          FFatal       := True;
          FFatalCause  := FatalCauseOf(E);
          FreeAndNil(FFindings);
        end;
        FErrorMsg := E.Message;
      end;
    end;
  finally
    // Ergebnis auf den UI-Thread - seit 2026-11-14 im finally, damit das
    // Lauf-Ende AUF JEDEM WEG gemeldet wird: auch wenn der Fangzweig oben
    // selbst wirft (E.Message unter Speichernot). Ohne diese Meldung bleibt
    // FWorker belegt, das Dock sperrt jeden weiteren Lauf, und nur das
    // Schliessen des Fensters half (OOM-Diagnose). Engine-Lock ist hier
    // bereits frei (Run zurueckgekehrt) -> deadlock-frei. FIFO der
    // Sync-Queue garantiert: alle vorher gequeueten Progress-Ticks laufen
    // VOR DeliverResults; danach endet Execute. Freigegeben wird der
    // Worker nicht hier, sondern durch GBulkWorkers (Reap/Join) -
    // FreeOnTerminate ist aus. Es kann also kein Queue-Eintrag einen toten
    // Worker referenzieren.
    try
      Synchronize(DeliverResults);
    finally
      // Netz fuer den Fall, dass Synchronize(DeliverResults) nicht bis
      // zum Ende lief. DeliverResults setzt FFindings bedingungslos auf
      // nil und gibt die Liste in seinem eigenen finally frei, auch wenn
      // FRunner schon detacht ist - danach ist dieser Aufruf folgenlos.
      FreeAndNil(FFindings);
    end;
  end;
end;

procedure TBulkScanWorker.DeliverResults;
// UI-Thread. Runner kann inzwischen detacht haben (Frame geschlossen).
var
  Local: TObjectList<TLeakFinding>;
begin
  Local := FFindings;
  FFindings := nil;
  try
    if Assigned(FRunner) then
      FRunner.HandleScanDone(Self, Local);
  finally
    Local.Free;
  end;
end;

{ ---- TAnalyseRunner ---- }

constructor TAnalyseRunner.Create(AOwner: TComponent;
  AProgress: TAnalyseProgressController; ARepoSettings: TRepoSettings;
  AIgnoreList: TIgnoreList; AProgressBar: TProgressBar;
  AOnStatusMode, AOnStatusProgress: TAnalyseStatusProc;
  AOnFindings: TAnalyseFindingsProc; AOnRunDone: TAnalyseDoneProc;
  AOnDiscardResults: TAnalyseStatusProc; AOnAbortStatus: TAnalyseStatusProc);
begin
  inherited Create(AOwner);
  FProgress         := AProgress;
  FRepoSettings     := ARepoSettings;
  FIgnoreList       := AIgnoreList;
  FProgressBar      := AProgressBar;
  // CALLBACK-VERTRAG (Review-Minor 2026-08-19, der Assigned-Schutz sah
  // uneinheitlich aus): FOnStatusMode, FOnStatusProgress und FOnFindings
  // sind PFLICHT - sie werden ohne Assigned-Pruefung gerufen, weil ein
  // Runner ohne Statusausgabe und ohne Ergebnis-Senke sinnlos waere und
  // ein stiller Ausfall schlimmer als ein sofortiger AV im Aufbau.
  // FOnRunDone ist OPTIONAL (Aufraeum-Haken der Frame) und wird deshalb
  // geprueft. Die Asymmetrie ist gewollt, nicht vergessen.
  Assert(Assigned(AOnStatusMode) and Assigned(AOnStatusProgress) and
         Assigned(AOnFindings),
         'TAnalyseRunner: Pflicht-Callbacks fehlen');
  FOnStatusMode     := AOnStatusMode;
  FOnStatusProgress := AOnStatusProgress;
  FOnFindings       := AOnFindings;
  FOnRunDone        := AOnRunDone;
  FOnDiscardResults := AOnDiscardResults;   // optional (nil-geprueft)
  FOnAbortStatus    := AOnAbortStatus;      // optional (nil-geprueft)
end;

destructor TAnalyseRunner.Destroy;
begin
  // Detach statt WaitFor: der Worker haelt NUR eigene Kopien (IgnoreList-
  // Deep-Copy, Bool, Strings) - er darf den Frame-Teardown ueberleben.
  // FRunner := nil (UI-Thread) macht alle kuenftigen Queue-/Synchronize-
  // Closures zu No-ops; RemoveQueuedEvents droppt bereits gequeuete
  // Progress-Ticks; Terminate laesst die Engine am naechsten Tick
  // abbrechen - bei bkCurrent NICHT, dort laeuft der Scan zu Ende (die
  // Engine reicht den Progress im ssSingleFile-Pfad nicht durch).
  if Assigned(FWorker) then
  begin
    FWorker.FRunner := nil;
    FWorker.Terminate;
    TThread.RemoveQueuedEvents(FWorker);
    FWorker := nil;   // Objekt bleibt in GBulkWorkers - Reap/Join raeumt
  end;
  inherited;
end;

function TAnalyseRunner.IsBusy: Boolean;
begin
  Result := Assigned(FWorker);
end;

procedure TAnalyseRunner.CancelRun;
begin
  if Assigned(FWorker) then
    FWorker.Terminate;
end;

function TAnalyseRunner.StartWorker(AKind: TBulkScanKind; const APath: string;
  const AFiles: TArray<string>; ATotalKnown: Integer;
  ASkipProjectFileRules: Boolean): Boolean;
var
  IgnoreCopy: TIgnoreList;
begin
  Result := False;
  if Assigned(FWorker) then
  begin
    FOnStatusMode(_('An analysis is already running.'));
    Exit;
  end;

  if Assigned(FProgress) then
    FProgress.BeginRun(ATotalKnown);

  // Worker-eigene IgnoreList-Kopie (der Worker darf keine Frame-Objekte
  // lesen - der Frame kann waehrend des Scans geschlossen werden).
  // Test-Filter aus analyser.ini [Detectors] IncludeTests uebernehmen.
  // Ownership geht erst mit erfolgreichem Worker-Create ueber - wirft der
  // Thread-Create (EThread), gibt der except-Zweig die Kopie frei (der
  // halbkonstruierte Worker hat FIgnore nie zugewiesen, sein Destructor
  // freed nur nil).
  IgnoreCopy := nil;
  try
    if AKind = bkAll then
    begin
      // Smart-Path (2026-07-22): bkAll deckt Verzeichnis UND .dproj/
      // .groupproj ab - ignore.txt + SkipTests gelten fuer alle drei
      // (ssRecursive filtert im Walk, ssProject/ssProjectGroup im Engine-
      // Dispatch ueber diese IgnoreList).
      IgnoreCopy := TIgnoreList.Create;
      if Assigned(FIgnoreList) then
        IgnoreCopy.CopyFrom(FIgnoreList);
      if Assigned(FRepoSettings) then
        IgnoreCopy.SkipTests := not FRepoSettings.IncludeTests;
    end;
    ReapBulkWorkers;
    // Kapazitaet VOR dem Thread-Start reservieren (Review 2026-08-18):
    // Create(False) startet den Worker sofort. Wuerde das Add danach
    // werfen (Realloc unter Speicherdruck), liefe ein Thread ausserhalb
    // jeder Besitzstruktur - Reap gaebe ihn nie frei, JoinAllBulkWorkers
    // kennte ihn nicht, und beim BPL-Unload exekutierte er entladene
    // Code-Pages. Mit reservierter Kapazitaet ist das folgende Add nur
    // noch Slot-Zuweisung plus Zaehler und kann nicht mehr werfen.
    GBulkWorkers.Capacity := GBulkWorkers.Count + 1;
    FWorker := TBulkScanWorker.Create(Self, AKind, APath, AFiles,
      Assigned(FRepoSettings) and FRepoSettings.UsesCheck, IgnoreCopy,
      ASkipProjectFileRules);
    // Ab hier gehoert die Kopie dem Worker (FIgnore, FreeAndNil im
    // Worker-Destruktor). Die lokale Referenz MUSS weg, sonst gibt der
    // except-Zweig unten sie ein zweites Mal frei, wenn das folgende Add
    // wirft - der Worker laeuft dann bereits mit einer toten IgnoreList.
    // Der Kommentar oben beschrieb diesen Uebergang schon, der Code
    // vollzog ihn nicht.
    IgnoreCopy := nil;
    GBulkWorkers.Add(FWorker);
  except
    IgnoreCopy.Free;
    if Assigned(FProgress) then FProgress.EndRun;
    raise;
  end;
  Result := True;
end;

procedure TAnalyseRunner.HandleProgressUI(ACurrent, ATotal: Integer);
// UI-Thread (via TThread.Queue). Solange der Runner lebt, leben auch
// ProgressBar + Frame-Callbacks (Runner wird im Frame-Destructor zuerst
// freigegeben und detacht dabei den Worker).
begin
  // Cancel-Poll: Cancel-Menu-Item setzt FProgress.Cancelled (UI) - hier
  // in den Worker uebersetzen. Zusaetzlich wirkt CancelRun direkt.
  if Assigned(FProgress) and FProgress.Cancelled then
    CancelRun;

  if not Assigned(FProgressBar) then Exit;

  if ATotal < 0 then
  begin
    // ---- Scan-Phase (Verzeichnis-Suche) ----
    // pbstMarquee = echte indeterminate-Animation; Position bleibt 0.
    if FProgressBar.Style <> pbstMarquee then
      FProgressBar.Style := pbstMarquee;
    FOnStatusProgress(Format(_('Scanning... %d found'), [ACurrent]));
  end
  else
  begin
    // ---- Analyse-Phase ----
    // Reihenfolge wichtig: Max + Position ZUERST, Style ZULETZT - sonst
    // blitzt beim Marquee->Normal-Switch kurz Position=0 auf.
    if (FProgressBar.Max <> ATotal) and (ATotal > 0) then
      FProgressBar.Max := ATotal;
    FProgressBar.Position := ACurrent;
    if FProgressBar.Style <> pbstNormal then
      FProgressBar.Style := pbstNormal;
    FOnStatusProgress(Format(_('File %d / %d (%d%%)'),
      [ACurrent, ATotal,
       IfThen(ATotal > 0, Round(ACurrent * 100 / ATotal), 0)]));
  end;
end;

procedure TAnalyseRunner.HandleScanDone(AWorker: TBulkScanWorker;
  const AFindings: TObjectList<TLeakFinding>);
// UI-Thread (via Synchronize). Schliesst den Lauf ab: Ergebnis-Delivery,
// Status-Meldung, UI zurueck in Ruhe-Zustand, FinishAnalysis-Callback.
begin
  FWorker := nil;   // Slot frei - Objekt bleibt in GBulkWorkers (Reap)

  try
    if AWorker.FFatal then
      // E2/E3 (2026-11-14): Stapel oder Speicher erschoepft - das
      // Teilergebnis ist schon im Worker verworfen; das Dock wird geleert
      // (Platzhalterzeile) und die Meldung nennt Dateizahl und Ausweg.
      ReportFatalAbort(AWorker)
    else if AWorker.FErrorMsg <> '' then
      FOnStatusMode(_('Analysis error: ') + AWorker.FErrorMsg)
    else
    begin
      // Nur nach gelungener Uebergabe meldet die Statuszeile die
      // uebersprungenen Projektdatei-Pruefungen - eine Fehlermeldung des
      // Nachlaufs bleibt stehen.
      var Delivered: Boolean := False;
      if Assigned(AFindings) then
      try
        FOnFindings(AFindings, AWorker.FBaseDir);  // BORROWED - Worker gibt frei
        Delivered := True;
      except
        // HandleScanDone laeuft ueber Synchronize IM WORKER-Kontext: eine
        // Exception von hier wird von Synchronize im Worker-Thread neu
        // erhoben, landet in TThread.FatalException und wird nie wieder
        // gelesen (FreeOnTerminate ist aus, GBulkWorkers reapt nur). Der
        // Nutzer saehe einen Scan, der einfach nichts tut. Deshalb hier
        // fangen und melden - der finally-Block darunter faehrt die UI
        // trotzdem in den Ruhezustand zurueck.
        // Auch hier gilt: Stapelueberlauf niemals verschlucken, s. den
        // ausfuehrlichen Vermerk im Worker-Execute weiter oben. Lieber ein
        // sichtbarer Absturz als ein Prozess, der stumm weiterrechnet.
        on EStackExhausted do raise;
        on E: Exception do
          // PopulateFindings hat sich auf einen konsistenten LEEREN Stand
          // zurueckgesetzt (TFindingDelivery.Discard) und reicht hierher
          // weiter. Unter Speichernot dieselbe Meldung wie beim Abbruch im
          // Worker (E2) - nach dem Abbruch ist das Dock leer.
          if E is EOutOfMemory then
            ReportFatalAbort(AWorker)
          else
            FOnStatusMode(_('Analysis error: ') + E.Message);
      end;
      if AWorker.FTooMany then
        FOnStatusMode(Format(
          _('More than %d files found - scan cancelled.'), [MAX_SCAN_FILES]))
      else if AWorker.FCancelled then
        FOnStatusMode(_('Analysis cancelled - no new findings loaded'))
      else if AWorker.FSkipProjectFileRules and Delivered then
        // Nach der Ergebnisuebergabe, damit keine andere Meldung des
        // Laufs sie ueberschreibt: die Liste ist ohne SCA209-212/214-217
        // nicht vollstaendig, und der Nutzer soll wissen, warum.
        FOnStatusMode(_('Project unsaved - project file checks skipped'));
    end;
  finally
    if Assigned(FProgress) then
      FProgress.EndRun;
    if Assigned(FOnRunDone) then
      FOnRunDone;
    // G2-5-Hook: Funde sind angezeigt, Marker gesetzt - der Text-Cache
    // ist ab hier totes Gewicht (Messung 2026-08-25: ~0,5 GB von 1,3 GB
    // Residuum nach einem Korpus-Scan im 32-Bit-BDS). Ein spaeteres
    // "Write baseline" laedt seine ContextHashes lazy nach - langsamer,
    // aber korrekt; der Adressraum steht dem naechsten Scan wieder zur
    // Verfuegung, statt dass der Prozess weiterwaechst.
    // Leer gefangen (2026-11-14): ein Wurf hier liefe ueber Synchronize in
    // den Worker und verschwaende dort - das Freigeben ist ein Angebot,
    // kein Vertrag, und der Lauf ist an dieser Stelle schon abgeschlossen.
    try
      TAnalysisSession.ReleaseTransientCaches;
    except
    end;
  end;
end;

procedure TAnalyseRunner.ReportFatalAbort(AWorker: TBulkScanWorker);
// UI-Thread. Dock leeren (Platzhalterzeile, Funde und Marker frei - E2:
// das Teilergebnis wird verworfen) und die Meldung in die Statuszeile -
// ueber denselben Kanal wie jede andere Analyse-Meldung, kein Dialog.
var
  Files  : Integer;
  Memory : Boolean;
  Msg    : string;
begin
  // Speicher: im Worker gemerkt, oder die Uebergabe scheiterte an
  // EOutOfMemory (HandleScanDone, FFatal dort False).
  Memory := (AWorker.FFatalCause = bfcOutOfMemory) or not AWorker.FFatal;
  if Assigned(FOnDiscardResults) then
    try
      // Kurzer Grund fuer die Platzhalterzeile des leeren Docks (Review-
      // Runde 2026-11-14, m7) - die volle Meldung steht in der Statuszeile.
      if Memory then
        FOnDiscardResults(_('Not enough memory - see the status bar.'))
      else
        FOnDiscardResults(_('Analysis error - see the status bar.'));
    except
      // Das Leeren selbst darf die Meldung nicht verhindern.
    end;
  if Memory then
  begin
    // Speicher: Dateizahl und Ausweg. Die Gesamtzahl der Datei-Phase (seit
    // der Review-Runde schon VOR den Pre-Indizes gemeldet, M3), sonst der
    // letzte Walk-Zaehler.
    Files := AWorker.FFilesTotal;
    if Files <= 0 then
      Files := AWorker.FFilesFound;
    if Files > 1 then
      Msg := Format(_('Not enough memory: the scan of %d files was ' +
        'aborted and its partial results discarded. Narrow the folder or ' +
        'use the 64-bit command line (StaticCodeAnalyser.d12.exe --path ...).'),
        [Files])
    else
      // Ohne Zahl (M3): eine Einzeldatei - deren Lauf meldet keinen
      // Fortschritt - oder ein Abbruch vor dem ersten Tick. Die Fassung
      // mit Zahl sagte dort '0 Dateien'.
      Msg := _('Not enough memory: the scan was aborted and its ' +
        'partial results discarded. Narrow the folder or use the 64-bit ' +
        'command line (StaticCodeAnalyser.d12.exe --path ...).');
  end
  else if AWorker.FFatalCause = bfcCorruption then
    // S2 (2026-12-16): AV auf hoher Adresse, ungueltiger Zeiger oder
    // privilegierter Befehl - der Scan ist abgebrochen, aber der Speicher
    // der IDE kann beschaedigt sein. Kein Absturz, sondern der Rat, zu
    // sichern und neu zu starten.
    Msg := _('Analysis error: ') + AWorker.FErrorMsg + ' ' +
      _('The memory of the IDE may be damaged - save your work and ' +
        'restart the IDE.')
  else
    // Erschoepfter Stapel: verworfen wie oben, Meldung wie bisher.
    Msg := _('Analysis error: ') + AWorker.FErrorMsg;
  // Statuszeile und - ueber FOnAbortStatus - ihr Tooltip, solange die
  // Meldung dasteht (das schmale Panel schneidet sie ab, m7).
  if Assigned(FOnAbortStatus) then
    FOnAbortStatus(Msg)
  else
    FOnStatusMode(Msg);
end;

procedure TAnalyseRunner.RunAll(const APath: string;
  ASkipProjectFileRules: Boolean);
begin
  StartWorker(bkAll, APath, nil, 0, ASkipProjectFileRules);
end;

procedure TAnalyseRunner.RunCurrent(const AFilePath: string);
// Status-Anzeige: "Analysing: Foo.pas + Foo.dfm" wenn die companion .dfm
// existiert (DFM-Detektoren laufen via TDfmAnalysisRunner.AnalyzePasFile mit).
// Kein Progress-Callback - Single-File ist kurz; BeginRun(0) liefert die
// Marquee-"laeuft"-Indikation, EndRun kommt ueber HandleScanDone.
var
  DfmPath, DisplayName: string;
begin
  DisplayName := ExtractFileName(AFilePath);
  DfmPath := TPath.ChangeExtension(AFilePath, '.dfm');
  if TFile.Exists(DfmPath) then
    DisplayName := DisplayName + ' + ' + ExtractFileName(DfmPath);
  FOnStatusProgress(_('Analysing: ') + DisplayName);
  StartWorker(bkCurrent, AFilePath, nil, 0);
end;

procedure TAnalyseRunner.RunChanged(const AStartPath: string);
// Branch-Aenderungen via Git oder SVN. Der VCS-Diff selbst laeuft synchron
// auf dem UI-Thread (kurzer git/svn-Aufruf; liest FRepoSettings, das darf
// der Worker nicht) - nur die eigentliche Analyse geht in den Worker.
var
  files : TStringList;
  info  : string;
begin
  if Assigned(FWorker) then
  begin
    FOnStatusMode(_('An analysis is already running.'));
    Exit;
  end;

  files := TVcsChanges.GetChangedPasFilesAuto(AStartPath, info, FRepoSettings);
  try
    // nil = VCS-Fehler (seit G7-1 ein realer Rueckgabewert!) - ohne den
    // Waechter waere files.Count hier ein AV. Info traegt den Grund.
    if files = nil then
    begin
      FOnStatusMode(info);
      Exit;
    end;
    if files.Count = 0 then
    begin
      FOnStatusMode(info + _(' - no changed .pas files'));
      Exit;
    end;
    FOnStatusMode(info);
    FOnStatusProgress(Format(_('%d file(s) - running...'), [files.Count]));
    StartWorker(bkChanged, AStartPath, files.ToStringArray, files.Count);
  finally
    files.Free;
  end;
end;

initialization
  GBulkWorkers := TList<TThread>.Create;

finalization
  // Defensiv: falls der Unload-Pfad den Join verpasst hat.
  JoinAllBulkWorkers;
  FreeAndNil(GBulkWorkers);

end.
