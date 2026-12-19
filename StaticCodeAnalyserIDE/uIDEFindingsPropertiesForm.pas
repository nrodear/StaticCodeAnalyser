unit uIDEFindingsPropertiesForm;

// OTAPI-Wrapper fuer das Findings-Properties-Panel (Konzept_FindingsPropertiesPanel
// Phase 3). Spiegelt das Pattern von uIDEAnalyserForm/TAnalyserDockableForm,
// haelt aber NUR den Wrapper hier - die UI lebt in SCA.SharedUI als plain
// VCL-Frame ohne ToolsAPI-Import.
//
// Layering-Constraint (aus dem Konzept):
//   SCA.SharedUI/uFindingsPropertiesFrame  - plain VCL, KEIN ToolsAPI
//   StaticCodeAnalyserIDE/<diese Unit>     - INTACustomDockableForm + Theme-
//                                            Subscribe + Watch-Mode-Subscribe
//
// Lifecycle:
//   1. RegisterFindingsPropertiesDockableForm (seit A.3 als Element
//      'FindingsProperties' im UI-Verzeichnis, SortKey NACH dem
//      WatchMode-Element - damit GWatchMode schon lebt): erzeugt
//      GFindingsPropsForm, registriert das DockableForm beim NTAServices.
//      Kein Frame, keine Subscription.
//   2. User klickt View > Findings Properties (oder per Editor-Context-Menu):
//      NTASvc.CreateDockableForm -> IDE erzeugt TFindingsPropertiesFrame
//      -> FrameCreated() wird gerufen:
//        - TIDETheme.Apply(Frame) + Subscribe (RefreshFromTheme bei Theme-
//          Change). Refcount-Token in FThemeSub gehalten.
//        - GWatchMode.SubscribeFindings(...) -> Updates kommen ueber den
//          Callback an. Refcount-Token in FFindingsSub.
//        - Beim aktuellen ActiveEditor-Tab vorab SetActiveFile aufrufen,
//          damit der Header sofort den File-Namen zeigt (auch ohne Watch
//          aktiv).
//   3. User schliesst das Dock-Fenster: IDE freed den Frame; FThemeSub und
//      FFindingsSub bleiben am Wrapper haengen (Subscriptions sind aktiv
//      solange der Wrapper lebt). Beim naechsten Open wird ein NEUER Frame
//      erzeugt - in FrameCreated subscriben wir erneut (alte Subscriptions
//      werden ueberschrieben, refcount-decay = auto-unsubscribe).

interface

uses
  Winapi.Windows,
  System.Classes, System.SysUtils, System.Generics.Collections,
  Vcl.Forms, Vcl.Controls, Vcl.Menus, Vcl.ActnList, Vcl.ImgList,
  Vcl.ComCtrls,                                 // TToolBar
  System.IniFiles,
  DesignIntf,                                   // TEditState, TEditAction
  ToolsAPI, DeskUtil, DockForm,
  uMethodd12,
  uFindingsPropertiesFrame;

type
  TFindingsPropertiesDockableForm = class(TInterfacedObject,
    INTACustomDockableForm)
  private
    FFrame         : TFindingsPropertiesFrame;
    // Refcount-Token: solange wir die Refs halten, ist die Subscription
    // aktiv. Bei Wrapper-Destroy refcount-decay -> Subscription entfernt
    // sich selbst aus dem jeweiligen Manager.
    FThemeSub      : IInterface;
    FFindingsSub   : IInterface;
    // Suppress-Window fuer EditorViewActivated: ein Click auf einen Finding
    // feuert mehrere EditorViewActivated-Events (Show; bei einem DFM-Fund
    // schliesst die Unit, ein fremder Tab rueckt kurz nach, dann oeffnet
    // die DFM). Diese wuerden SetActiveFile triggern und das Grid clearen.
    // Waehrend des Sprungs selbst (FNavDepth > 0 - die Rueckfrage der IDE
    // beim Schliessen kann beliebig lange offen stehen) und in den 250 ms
    // danach (FSuppressActivationUntil, fuer nachlaufende Events) ignoriert
    // HandleEditorViewActivated alle Events. Zaehler statt Flag: steht die
    // Rueckfrage, kann ein Timer-Tick des Grids einen zweiten Klick
    // hineinschieben - dessen Ende darf die Sperre des ersten nicht loesen.
    FNavDepth                : Integer;
    FSuppressActivationUntil : Cardinal;
    // Re-Scan-Cache: pro Datei die Modification-Time vom letzten erfolgten
    // Scan. TriggerAutoScan skippt, wenn die Datei seit dem letzten Scan
    // nicht editiert wurde (typisches Tab-Wechsel-Szenario). Damit wird
    // der teure AnalyzeLeaks + TryGetAllPasFiles(ProjectRoot) bei jedem
    // Klick auf einen bereits gesehenen Tab vermieden.
    // Reload-Button leert den Eintrag fuer die aktuelle Datei -> Force-
    // Rescan auch wenn die Datei nicht extern modifiziert wurde.
    FLastScanTimes : TDictionary<string, TDateTime>;
    // Window-State-Persistence (Option C, Hybrid):
    //   * IDE-Desktop-INI (Save/LoadWindowState) - sessionuebergreifend via
    //     Tools > Save Desktop / Project-Desktop-Persistenz.
    //   * analyser.ini - session-intern, ueberlebt User-Close+Reopen
    //     innerhalb der selben IDE-Session.
    //   * Center-on-IDE Fallback wenn beide leer ODER off-screen.
    // FPendingState wird in LoadWindowState gefuellt und in FrameCreated
    // angewandt (zum LoadWindowState-Zeitpunkt gibt es noch keinen Frame
    // bzw. HostForm).
    FPendingLeft   : Integer;
    FPendingTop    : Integer;
    FPendingWidth  : Integer;
    FPendingHeight : Integer;
    FHasPendingState : Boolean;
    procedure ReadIniState;
    procedure WriteIniState;
    // Vom Nutzer gezogene Spaltenbreiten des Fund-Grids (analyser.ini,
    // Schluessel INI_KEY_COLWIDTHS). Geschrieben wird im selben Lauf wie
    // die Fenster-Geometrie (WriteIniState) - kein weiterer INI-Schreiber.
    procedure ReadGridColumnWidths;
    procedure ApplyPendingStateToHost;
    procedure CenterOnIDEMainWindow;
    class function IniFilePath: string; static;
    class function IsRectOnAnyMonitor(L, T, W, H: Integer): Boolean; static;
    procedure HandleWatchFindings(const FileName: string;
      Findings: TObjectList<TLeakFinding>);
    procedure HandleFindingClick(Sender: TObject; Finding: TLeakFinding;
      Mode: TFindingNavMode);
    procedure HandleFrameDestroying(Sender: TObject);
    procedure HandleReloadRequested(Sender: TObject);
    procedure HandleClearMarkersRequested(Sender: TObject);
    procedure HandleClearEditorMarksRequested(Sender: TObject);
    procedure HandleEditorViewActivated(const AFileName: string);
    procedure HandleThemeChanged;
    procedure InitialPopulateFromActiveEditor;
    procedure TriggerAutoScan(const AFileName: string);
    // Liefert in AScanFile die tatsaechlich zu scannende Datei - bei
    // einer .dfm die Partner-.pas (die DFM-Detektoren analysieren die
    // .pas und melden gegen die .dfm). False = Extension ohne
    // Single-File-Analysemodell bzw. .dfm ohne Partner-Unit.
    function  ResolveScanFile(const AFileName: string;
      var AScanFile: string): Boolean;
    // Skip-Entscheid fuer das .pas/.dfm-Paar: uebersprungen wird nur,
    // wenn sich seit dem letzten Scan KEINE der beiden Dateien geaendert
    // hat (Formular-Edit aendert oft nur die .dfm, Code-Edit nur die .pas).
    function  ShouldSkipPair(const ARequested, AScanFile: string): Boolean;
    // Cache-Helper - lazy create. Schluessel ist NormalizePath(FileName).
    function  ShouldSkipScan(const AFileName: string): Boolean;
    procedure RecordScanTime(const AFileName: string);
    procedure InvalidateScanCache(const AFileName: string);
    function  CloneFinding(F: TLeakFinding): TLeakFinding;
  public
    destructor Destroy; override;
    // INTACustomDockableForm
    function GetCaption: string;
    function GetIdentifier: string;
    function GetFrameClass: TCustomFrameClass;
    procedure FrameCreated(AFrame: TCustomFrame);
    function GetMenuActionList: TCustomActionList;
    function GetMenuImageList: TCustomImageList;
    procedure CustomizePopupMenu(PopupMenu: TPopupMenu);
    function GetToolBarActionList: TCustomActionList;
    function GetToolBarImageList: TCustomImageList;
    procedure CustomizeToolBar(ToolBar: TToolBar);
    procedure SaveWindowState(Desktop: TCustomIniFile;
      const Section: string; IsProject: Boolean);
    procedure LoadWindowState(Desktop: TCustomIniFile; const Section: string);
    function GetEditState: TEditState;
    function EditAction(Action: TEditAction): Boolean;

    // Menue-Handler analog ViewMenuClick im TAnalyserDockableForm.
    procedure ViewMenuClick(Sender: TObject);

    // Cross-UI-Sync (2026-06-18, User-Wunsch "die beide Liste sync"):
    // wird vom IDE-Hauptfenster-ClearAllMarksClick gerufen, damit nach
    // einem dortigen Clear auch das Properties-Panel-Frame + dessen
    // Scan-Cache komplett zuruekgesetzt werden. Beide Listen sind dann
    // wieder leer und der naechste Reload scant frisch.
    procedure ResetAllStateForSync;

    property Frame: TFindingsPropertiesFrame read FFrame;
  end;

var
  GFindingsPropsForm: TFindingsPropertiesDockableForm = nil;
  // INTAEditServicesNotifier-Slot. Wird im RegisterFindingsPropertiesDockable-
  // Form angemeldet, im Unregister abgemeldet. Liefert EditorViewActivated -
  // damit kann das Properties-Panel auf Tab-Wechsel reagieren ohne dass
  // der User extra klicken muss.
  GFindingsPropsEditNotifIdx : Integer = -1;
  GFindingsPropsEditNotifIfc : INTAEditServicesNotifier = nil;
  // View > Static Code Analysis > Findings Properties - Menue-Eintrag.
  // Wird im Register angelegt, im Unregister freed (sonst bleibt ein
  // dangling Menuepunkt nach BPL-Reload).
  GFindingsPropsMenuItem     : TMenuItem = nil;

procedure RegisterFindingsPropertiesDockableForm;
procedure UnregisterFindingsPropertiesDockableForm;
procedure ShowFindingsPropertiesDockableForm;

implementation

// noinspection-file BeginEndRequired, EmptyMethod, PublicMemberWithoutDoc, TooLongLine, UnsortedUses, UnusedParameter, UnusedRoutine

uses
  System.IOUtils,
  Vcl.Graphics,
  System.Math,                // SameValue
  System.DateUtils,           // OneSecond
  uPathNormalize,             // SPOT fuer Pfad-Normalisierung (Cache-Keys)
  uIDETheme,
  uIDEWatchMode,
  uIDELineHighlighter,        // GHighlighter.Clear fuer Toolbar-Clear-Button
  uIDEAnnotationOverlay,      // GAnnotationOverlay.HideOverlay fuer Clear-Marks-Button
  uIDEEditorIntegration,
  uIDEAnalyserForm,           // RunSilentAnalysisForFile
  uIDEToolbar,                // ApplySegoeUI - Plugin-Font
  uLocalization,              // _() Translation-Macro
  uCrashDiag,           // DebugTrace, DescribeException, EStackExhausted (SCA219)
  uRepoSettings;              // ConfigFilePath fuer analyser.ini

const
  // User-sichtbarer Name. In Anlehnung an das Plugin-Hauptmenue
  // "Static Code Analysis" - das Properties-Panel ist die per-File-
  // Schwester des Hauptfensters, daher gleicher Namespace mit
  // " - File"-Suffix.
  CAPTION_DEFAULT = 'Static Code Analysis - File';
  IDENTIFIER      = 'StaticCodeAnalyser.FindingsPropertiesDockForm';
  INI_SECTION     = 'FindingsPropertiesPanel';
  INI_KEY_COLWIDTHS = 'GridColWidths';
  // Mindestabstand zum Bildschirmrand bei Off-Screen-Check. 8px reicht
  // damit die Titlebar noch greifbar ist.
  ONSCREEN_MARGIN = 8;

type
  // Phase 4: Editor-Tab-Change-Hook. EditorViewActivated feuert wenn der
  // User im Editor zwischen Tabs wechselt; wir mappen das auf
  // Frame.SetActiveFile. Klasse hier lokal gehalten (analog
  // TFindingEditSvcNotifier in uIDEWatchMode) - keine OTAPI-Notifier-
  // Implementierung leaked in shared UI.
  //
  // Lebenszeit: Notifier ist permanent registriert (Register..Unregister-
  // FindingsPropertiesDockableForm). EditorViewActivated checked ob ein
  // Frame existiert + nutzt den Wrapper-Hook. Wenn kein Frame da ist
  // (Dock-Fenster geschlossen), no-op.
  TFindingsPropsEditSvcNotifier = class(TNotifierObject,
    INTAEditServicesNotifier)
  protected
    procedure WindowShow(const EditWindow: INTAEditWindow;
      Show, LoadedFromDesktop: Boolean);
    procedure WindowNotification(const EditWindow: INTAEditWindow;
      Operation: TOperation);
    procedure WindowActivated(const EditWindow: INTAEditWindow);
    procedure WindowCommand(const EditWindow: INTAEditWindow;
      Command, Param: Integer; var Handled: Boolean);
    procedure EditorViewActivated(const EditWindow: INTAEditWindow;
      const EditView: IOTAEditView);
    procedure EditorViewModified(const EditWindow: INTAEditWindow;
      const EditView: IOTAEditView);
    procedure DockFormVisibleChanged(const EditWindow: INTAEditWindow;
      DockForm: TDockableForm);
    procedure DockFormUpdated(const EditWindow: INTAEditWindow;
      DockForm: TDockableForm);
    procedure DockFormRefresh(const EditWindow: INTAEditWindow;
      DockForm: TDockableForm);
  end;

{ TFindingsPropsEditSvcNotifier }

procedure TFindingsPropsEditSvcNotifier.EditorViewActivated(
  const EditWindow: INTAEditWindow; const EditView: IOTAEditView);
var
  FileName: string;
begin
  try
    if not Assigned(GFindingsPropsForm) then Exit;
    if not Assigned(EditView) or not Assigned(EditView.Buffer) then Exit;
    FileName := EditView.Buffer.FileName;
    if FileName = '' then Exit;
    GFindingsPropsForm.HandleEditorViewActivated(FileName);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingsPropsEditSvcNotifier.EditorViewActivated: ' + DescribeException(E));
  end;
end;

procedure TFindingsPropsEditSvcNotifier.WindowShow(
  const EditWindow: INTAEditWindow; Show, LoadedFromDesktop: Boolean);   begin end;
procedure TFindingsPropsEditSvcNotifier.WindowNotification(
  const EditWindow: INTAEditWindow; Operation: TOperation);              begin end;
procedure TFindingsPropsEditSvcNotifier.WindowActivated(
  const EditWindow: INTAEditWindow);                                     begin end;
procedure TFindingsPropsEditSvcNotifier.WindowCommand(
  const EditWindow: INTAEditWindow; Command, Param: Integer;
  var Handled: Boolean);                                                 begin end;
procedure TFindingsPropsEditSvcNotifier.EditorViewModified(
  const EditWindow: INTAEditWindow; const EditView: IOTAEditView);       begin end;
procedure TFindingsPropsEditSvcNotifier.DockFormVisibleChanged(
  const EditWindow: INTAEditWindow; DockForm: TDockableForm);            begin end;
procedure TFindingsPropsEditSvcNotifier.DockFormUpdated(
  const EditWindow: INTAEditWindow; DockForm: TDockableForm);            begin end;
procedure TFindingsPropsEditSvcNotifier.DockFormRefresh(
  const EditWindow: INTAEditWindow; DockForm: TDockableForm);            begin end;

{ TFindingsPropertiesDockableForm }

function TFindingsPropertiesDockableForm.GetCaption: string;
begin
  Result := _(CAPTION_DEFAULT);
end;

function TFindingsPropertiesDockableForm.GetIdentifier: string;
begin
  Result := IDENTIFIER;
end;

function TFindingsPropertiesDockableForm.GetFrameClass: TCustomFrameClass;
begin
  Result := TFindingsPropertiesFrame;
end;

procedure TFindingsPropertiesDockableForm.FrameCreated(AFrame: TCustomFrame);
// Wird vom IDE gerufen NACH dem TFindingsPropertiesFrame.Create. Hier:
//   - Theme apply + subscribe
//   - Watch-Mode Findings-Subscription anhaengen
//   - Click-Handler haengen
//   - Constraints aufs Host-Form propagieren (Float-Mindestgroesse)
//   - Falls Watch-Mode bereits eine watched Datei hat: SetActiveFile.
var
  HostForm: TCustomForm;
begin
  FFrame := AFrame as TFindingsPropertiesFrame;

  // Font-Reset auf Plugin-Standard (Segoe UI 8). Belt-and-suspenders zum
  // Frame-Constructor; manche IDE-Dock-Sequenzen ueberschreiben den Font
  // beim Re-Parent (selbe Begruendung wie TAnalyserDockableForm.FrameCreated).
  TIDEToolbar.ApplySegoeUI(FFrame);

  // Constraints aufs Host-Form propagieren - sonst kann der User das
  // floated Fenster auf 0px ziehen. Pattern aus TAnalyserDockableForm.
  HostForm := GetParentForm(FFrame);
  if Assigned(HostForm) then
  begin
    if HostForm.Constraints.MinWidth < FFrame.Constraints.MinWidth then
      HostForm.Constraints.MinWidth := FFrame.Constraints.MinWidth;
    if HostForm.Constraints.MinHeight < FFrame.Constraints.MinHeight then
      HostForm.Constraints.MinHeight := FFrame.Constraints.MinHeight;
  end;

  // Window-State restoren (Hybrid Option C):
  //   1. IDE-Desktop-State (FPending* aus LoadWindowState) hat Vorrang
  //   2. analyser.ini (Session-Persistence) als Fallback
  //   3. Center-on-IDE-MainWindow als Fallback-Fallback
  // ReadIniState ist no-op wenn schon Pending-Werte aus IDE-Desktop da
  // sind. ApplyPendingStateToHost validiert on-screen + nutzt
  // CenterOnIDEMainWindow wenn Werte ungueltig.
  ReadIniState;
  ApplyPendingStateToHost;
  ReadGridColumnWidths;

  // Rule-Spalte wie im Haupt-Grid: dieselbe Titel-Funktion, die dort die
  // Zelle fuellt (TAnalyserFrame.InitGridConfig, Spalte 4).
  FFrame.RuleTextProvider :=
    function(F: TLeakFinding): string
    var
      Dummy : string;
    begin
      Result := BuildFindingTitle(F, Dummy);
    end;

  // Initial-Apply: erstmal das jetzt aktive IDE-Theme einmalig anwenden,
  // damit das Frame nicht im Default-VCL-Style aufpoppt.
  TIDETheme.Apply(FFrame);
  FFrame.RefreshFromTheme;

  // Theme-Subscribe: bei IDE-Theme-Wechsel (Tools > Options > User Interface
  // > Theme) re-applien wir das Theme und triggern den Frame-internen
  // Refresh. Refcount-Token muss am Wrapper haengen - solange wir leben,
  // bleibt die Subscription aktiv. Callback muss `procedure of object`
  // sein - daher die HandleThemeChanged-Methode statt anonymer Block.
  FThemeSub := TIDETheme.Subscribe(HandleThemeChanged);

  // Watch-Mode-Subscription: jedes Mal wenn der Live-Watch-Worker ein
  // Ergebnis liefert, kriegen wir hier eine BORROWED Findings-Liste
  // (siehe TWatchFindingsSubscriber-Doku). Wir klonen sie und reichen
  // sie an den Frame weiter, der sie als OWNED uebernimmt.
  if Assigned(GWatchMode) then
    FFindingsSub := GWatchMode.SubscribeFindings(HandleWatchFindings);

  FFrame.OnFindingClick               := HandleFindingClick;
  FFrame.OnDestroying                 := HandleFrameDestroying;
  FFrame.OnReloadRequested            := HandleReloadRequested;
  FFrame.OnClearMarkersRequested      := HandleClearMarkersRequested;
  FFrame.OnClearEditorMarksRequested  := HandleClearEditorMarksRequested;

  // Bei initialem Open: aktive Editor-Datei in den Header schreiben, auch
  // wenn noch kein Watch-Lauf gefeuert hat. Das gibt dem User sofort
  // visuelles Feedback "ich beobachte File X".
  InitialPopulateFromActiveEditor;
end;

procedure TFindingsPropertiesDockableForm.HandleThemeChanged;
// TIDETheme-Subscribe-Callback. Erwartet `procedure of object`. IDE hat
// das Theme gewechselt - Frame neu themen + Refresh.
begin
  if not Assigned(FFrame) then Exit;
  // REIHENFOLGE ZAEHLT (Review 2026-08-04): RefreshFromTheme nullt den
  // Style-Cache des Frames und setzt die Control-Farben; TIDETheme.Apply
  // repainted danach SYNCHRON (TriggerRepaint ruft auf TCustomGrid ein
  // hartes Repaint). Andersherum malte dieser Repaint einen kompletten
  // Bildaufbau mit den Services des ALTEN Themes aus dem Cache - das
  // Haupt-Grid macht es seit jeher in dieser Reihenfolge
  // (uIDEAnalyserForm.RefreshFromIDETheme: erst Cache nil, dann Apply).
  FFrame.RefreshFromTheme;
  TIDETheme.Apply(FFrame);
end;

procedure TFindingsPropertiesDockableForm.HandleEditorViewActivated(
  const AFileName: string);
// Tab-Wechsel im Editor. Wir wechseln den Frame-Header auf die neue Datei
// UND triggern automatisch einen Single-File-Scan damit der Properties-
// Panel-User die Findings sofort sieht ohne extra "Aktuelle Datei"-Klick.
// SetActiveFile ist idempotent fuer SameText-Treffer - kein Flicker.
// Suppress-Window: waehrend eines Finding-Clicks und 250 ms danach sendet
// der Sprung eine Burst-Sequenz von Events - ignorieren (s. FNavDepth).
var
  ScanFile : string;
begin
  if not Assigned(FFrame) then Exit;
  if (FNavDepth > 0) or (GetTickCount < FSuppressActivationUntil) then
  begin
    NavTrace('panel: ViewActivated UNTERDRUECKT ' + AFileName);
    Exit;
  end;
  // Mit Modulzustand: an dieser Zeile ist abzulesen, ob eine Unit schon bei
  // der Aktivierung ihres Tabs als geaendert gilt, ohne dass jemand tippte.
  NavTraceState('panel: ViewActivated ' + AFileName, AFileName);
  // Eine .dfm als Text-Tab: ihre Funde liegen im Cache des Frames unter der
  // Partner-.pas (dem Scan-Ziel). Erst die laden, dann wechselt SetActiveFile
  // fuer die .dfm nur den Titel - sonst leerte der Wechsel von einem fremden
  // Tab die Liste, und der Auto-Scan fuellte sie nicht (Paar unveraendert).
  ScanFile := AFileName;
  if not SameText(FFrame.CurrentFile, AFileName)
     and ResolveScanFile(AFileName, ScanFile)
     and not SameText(ScanFile, AFileName) then
    FFrame.SetActiveFile(ScanFile);
  FFrame.SetActiveFile(AFileName);
  // Auto-Scan der neuen Datei. ACenterOnFirstFinding=False, sonst wuerde
  // der Editor bei jedem Tab-Wechsel auf den ersten Befund springen.
  // RunSilentAnalysisForFile dispatched die Findings via
  // GWatchMode.DispatchToSubscribers an unseren HandleWatchFindings.
  TriggerAutoScan(AFileName);
end;

procedure TFindingsPropertiesDockableForm.HandleFrameDestroying(
  Sender: TObject);
// IDE schliesst das Dock-Fenster ODER macht Dock/Undock-Recreate. Im
// Recreate-Pfad wird der NEUE Frame ZUERST erstellt (FrameCreated bumpt
// FFrame := NEW), dann der ALTE zerstoert (Sender = OLD, NICHT == FFrame).
// Ohne den Sender-Check wuerden wir FFrame :=  nil setzen und damit den
// gerade frisch verbundenen NEUEN Frame "vergessen" - Properties-Panel
// bekaeme keine Subscriber-Updates mehr und bliebe leer.
begin
  if Sender = FFrame then
  begin
    // Window-State persistieren BEVOR der Frame gefreed wird - sonst ist
    // GetParentForm bereits nil. WriteIniState liest Host.Left/Top/W/H.
    WriteIniState;
    FFrame := nil;
  end;
end;

procedure TFindingsPropertiesDockableForm.HandleWatchFindings(
  const FileName: string; Findings: TObjectList<TLeakFinding>);
// Watch-Mode-Subscriber-Callback. Findings sind BORROWED (siehe Doku in
// uIDEWatchMode); wir muessen klonen wenn wir sie persistieren wollen.
// Der Frame uebernimmt eine OWNED-TObjectList - also klonen wir hier.
var
  Owned : TObjectList<TLeakFinding>;
  F     : TLeakFinding;
begin
  if not Assigned(FFrame) then Exit;
  Owned := TObjectList<TLeakFinding>.Create({AOwnsObjects=}True);
  try
    if Assigned(Findings) then
      for F in Findings do
        Owned.Add(CloneFinding(F));
  except
    Owned.Free;
    raise;
  end;
  // Ownership-Transfer in den Frame; SetFindings macht's atomisch + freed
  // Owned nach dem Reinkopieren in FAllFindings.
  NavTrace(Format('panel: SetFindings %s n=%d',
    [ExtractFileName(FileName), Owned.Count]));
  FFrame.SetFindings(FileName, Owned);
end;

function TFindingsPropertiesDockableForm.CloneFinding(
  F: TLeakFinding): TLeakFinding;
// Kopie aller Datenfelder ueber TLeakFinding.Clone (wie im Frame,
// uFindingsPropertiesFrame). Bis 2026-10-28 feldweise von Hand, ohne
// SavedDetectorSeverity/SeverityWasOverridden.
begin
  Result := F.Clone;
end;

procedure TFindingsPropertiesDockableForm.HandleFindingClick(Sender: TObject;
  Finding: TLeakFinding; Mode: TFindingNavMode);
// Mode (fnmPreview/fnmActivate) steuert nur das FOKUS-Verhalten - das macht
// der Frame selbst (Re-Focus ins Grid bei Preview). Der Editor-Sprung ist
// fuer beide Modi identisch: TIDEEditor.ShowFileCenteredAtLine bringt die
// Datei nach vorne (oder oeffnet sie), setzt den Caret und zentriert - das
// nur nach Erfolg.
//
// .dfm-Fund: die DFM kommt als TEXT, in BEIDEN Modi (Nico-Entscheid
// 2026-11-13: auch der Einfachklick). Die IDE zeigt sie nur als Text, wenn
// die Unit nicht offen ist - der Sprung schliesst deren Modul deshalb
// vorher (mit Rueckfrage der IDE bei ungespeicherten Aenderungen) und beim
// naechsten .pas-Fund umgekehrt den DFM-Text. Vorher landete der Klick mit
// der .dfm-Zeilennummer in der .pas (Nutzer-Fund 2026-11-11).
var
  Path  : string;
  Line  : Integer;
  Shown : Boolean;
begin
  if not Assigned(Finding) then Exit;
  // Kopie statt Finding.FileName als const-Argument: der Fund gehoert der
  // Liste des Frames und ueberlebt den Sprung nicht sicher.
  Path := Finding.FileName;
  if Path = '' then Exit;
  Line := StrToIntDef(Finding.LineNumber, 0);
  if Line <= 0 then Exit;

  NavTrace(Format('panel: Klick EIN modus=%d %s:%d',
    [Ord(Mode), ExtractFileName(Path), Line]));
  Shown := False;
  Inc(FNavDepth);
  try
    Shown := TIDEEditor.ShowFileCenteredAtLine(Path, Line);
  finally
    Dec(FNavDepth);
    FSuppressActivationUntil := GetTickCount + 250;   // ms
    NavTrace('panel: Klick AUS ok=' + BoolToStr(Shown, True));
  end;
end;

procedure TFindingsPropertiesDockableForm.InitialPopulateFromActiveEditor;
// Beim ersten Open ODER nach Dock/Undock-Recreate: aktive Editor-Datei in
// den Frame-Header schreiben + Auto-Scan triggern. SetActiveFile bleibt
// synchron (nur State-Update). TriggerAutoScan wird ueber ForceQueue
// nach-getaktet, damit das Dock-Layout fertig ist bevor wir die Findings-
// Pipeline anwerfen - sonst kann der NEUE Frame Findings empfangen waehrend
// die IDE noch beim Parent-Setup ist, was zum Verlust der Findings beim
// Recreate fuehrt.
var
  EditSvc       : IOTAEditorServices;
  TopView       : IOTAEditView;
  FileName      : string;
  CapturedName  : string;
begin
  if not Assigned(FFrame) then Exit;
  if not Supports(BorlandIDEServices, IOTAEditorServices, EditSvc) then Exit;
  TopView := EditSvc.TopView;
  if not Assigned(TopView) or not Assigned(TopView.Buffer) then Exit;
  FileName := TopView.Buffer.FileName;
  if FileName = '' then Exit;
  FFrame.SetActiveFile(FileName);

  // ForceQueue auf Main-Thread - der anonyme Block laeuft im naechsten
  // Message-Loop-Tick. Global-Singleton-Check schuetzt gegen Wrapper-
  // Unregister waehrend des Queue-Slots.
  CapturedName := FileName;
  TThread.ForceQueue(nil,
    procedure
    begin
      if not Assigned(GFindingsPropsForm) then Exit;
      if not Assigned(GFindingsPropsForm.FFrame) then Exit;
      GFindingsPropsForm.TriggerAutoScan(CapturedName);
    end);
end;

procedure TFindingsPropertiesDockableForm.TriggerAutoScan(
  const AFileName: string);
// Single-File-Auto-Scan ueber den Silent-Pfad. Findings landen via
// DispatchToSubscribers in HandleWatchFindings -> Frame.SetFindings.
// ACenterOnFirstFinding=False unterdrueckt das Editor-Scroll-To-First-
// Finding (sonst springt der Editor bei jedem Tab-Wechsel unerwartet).
//
// Cache-Skip: vor dem (teuren) RunSilentAnalysisForFile pruefen ob die
// Datei seit dem letzten erfolgreichen Scan modifiziert wurde. Wenn nicht
// -> skip; der GHighlighter behaelt seine Marker und der Frame seine
// Findings, kein Re-Dispatch. Loest den Tab-Spam-Lag, weil oft besuchte
// Files nicht jedes Mal projektweit re-scanned werden.
//
// .pas / .dpr / .dpk werden direkt gescannt. Eine .DFM laeuft ueber ihre
// PARTNER-.pas: die DFM-Detektoren sind ein Adapter, der die .pas
// analysiert (TDfmAnalysisRunner.AnalyzePasFile) und seine Funde GEGEN
// die .dfm meldet - der Frame ist dafuer laengst vorbereitet
// (ArePasDfmRelated in SetFindings/SetActiveFile). Der fruehere
// Fruehausstieg fuer .dfm stammt von vor der DFM-Detektor-Familie;
// sichtbares Fehlbild: Panel-Titel zeigte die .dfm mit 'no findings',
// waehrend der Voll-Scan im Dock Funde fuer genau diese Datei listete
// (Nutzer-Fund 2026-08-13). Andere Extensions (.inc, ...) haben
// weiterhin kein Single-File-Analysemodell.
var
  ScanFile : string;
begin
  if AFileName = '' then Exit;
  ScanFile := AFileName;
  if not ResolveScanFile(AFileName, ScanFile) then Exit;
  if not FileExists(AFileName) then Exit;
  if ShouldSkipPair(AFileName, ScanFile) then Exit;

  NavTrace('panel: AutoScan ' + ExtractFileName(ScanFile));
  try
    // Welle 1b: Scan-Zeit nur bei ECHTEM Lauf stempeln - ein busy-Skip
    // (Engine-Lock belegt) darf den Cache nicht fuellen, sonst bleibt die
    // Datei bis zum naechsten Edit unanalysiert.
    if RunSilentAnalysisForFile(ScanFile, {ACenterOnFirstFinding=}False) then
    begin
      RecordScanTime(ScanFile);
      if not SameText(ScanFile, AFileName) then
        RecordScanTime(AFileName);
    end;
  except
    // Detector-Crash darf den Tab-Wechsel-Hook nicht reissen.
  end;
end;

function TFindingsPropertiesDockableForm.ResolveScanFile(
  const AFileName: string; var AScanFile: string): Boolean;
// Vertrag an der Deklaration.
var
  Ext : string;
begin
  AScanFile := AFileName;
  Ext := LowerCase(ExtractFileExt(AFileName));
  if Ext = '.dfm' then
  begin
    AScanFile := ChangeFileExt(AFileName, '.pas');
    // .dfm ohne Partner-Unit (freistehende Ressource): kein Analysemodell.
    Result := FileExists(AScanFile);
    Exit;
  end;
  Result := (Ext = '.pas') or (Ext = '.dpr') or (Ext = '.dpk');
end;

function TFindingsPropertiesDockableForm.ShouldSkipPair(
  const ARequested, AScanFile: string): Boolean;
// Vertrag an der Deklaration.
begin
  if SameText(ARequested, AScanFile) then
    Result := ShouldSkipScan(ARequested)
  else
    Result := ShouldSkipScan(ARequested) and ShouldSkipScan(AScanFile);
end;


function TryGetMTime(const AFileName: string; out ATime: TDateTime): Boolean;
// FS-Wrapper: GetLastWriteTime + try/except in einer Routine. Vorher
// zweimal dupliziert in ShouldSkipScan + RecordScanTime.
begin
  Result := False;
  try
    ATime := TFile.GetLastWriteTime(AFileName);
    Result := True;
  except
    // FS-Error - Caller-Default greift.
  end;
end;

function TFindingsPropertiesDockableForm.ShouldSkipScan(
  const AFileName: string): Boolean;
// True wenn die Datei seit dem letzten Scan unveraendert ist.
var
  Key      : string;
  Cached   : TDateTime;
  CurrentT : TDateTime;
begin
  Result := False;
  if not Assigned(FLastScanTimes) then Exit;
  Key := uPathNormalize.NormalizePathForKey(AFileName);
  if not FLastScanTimes.TryGetValue(Key, Cached) then Exit;
  if not TryGetMTime(AFileName, CurrentT) then Exit;   // re-scan bei FS-Error
  // SameValue mit 1 sec Toleranz - manche FS speichern Millisekunden nicht
  // round-trip-stabil (FAT32: 2-Sekunden-Granularitaet).
  Result := SameValue(CurrentT, Cached, OneSecond);
end;

procedure TFindingsPropertiesDockableForm.RecordScanTime(
  const AFileName: string);
var
  T : TDateTime;
begin
  if not Assigned(FLastScanTimes) then
    FLastScanTimes := TDictionary<string, TDateTime>.Create;
  if TryGetMTime(AFileName, T) then
    FLastScanTimes.AddOrSetValue(
      uPathNormalize.NormalizePathForKey(AFileName), T);
end;

procedure TFindingsPropertiesDockableForm.InvalidateScanCache(
  const AFileName: string);
// Reload-Button + Clear-Button rufen das, damit der naechste TriggerAutoScan
// den Cache-Skip umgeht und tatsaechlich neu analysiert.
begin
  if not Assigned(FLastScanTimes) then Exit;
  if AFileName = '' then
    FLastScanTimes.Clear
  else
    FLastScanTimes.Remove(uPathNormalize.NormalizePathForKey(AFileName));
end;

destructor TFindingsPropertiesDockableForm.Destroy;
begin
  FreeAndNil(FLastScanTimes);
  inherited;
end;

procedure TFindingsPropertiesDockableForm.HandleReloadRequested(Sender: TObject);
// Toolbar-Button "Reload" im Frame. Loest einen erneuten Single-File-Scan
// aus. Drei Quellen fuer den Ziel-Dateinamen, in Reihenfolge:
//   1. FFrame.CurrentFile (haengt vom letzten Watch-Result/Tab-Wechsel ab)
//   2. Aktive Editor-Datei via IOTAEditorServices.TopView.Buffer.FileName
//      - Fallback wenn das Panel frisch geoeffnet wurde / nach Clear
//   3. Erstes IModuleNotifier-Modul - letzter Notnagel
// Wenn keiner der drei Pfade greift, ist ein Scan nicht sinnvoll.
//
// Aus Sicht des Wrappers gilt: KEIN silent return ohne User-Feedback -
// sonst denkt der User "Button kaputt". Bei leerem Ziel zumindest den
// Header umsetzen, damit klar wird WARUM nichts passiert.
var
  EditSvc : IOTAEditorServices;
  TopView : IOTAEditView;
  Target  : string;
begin
  if not Assigned(FFrame) then Exit;

  Target := FFrame.CurrentFile;
  if Target = '' then
  begin
    if Supports(BorlandIDEServices, IOTAEditorServices, EditSvc) then
    begin
      TopView := EditSvc.TopView;
      if Assigned(TopView) and Assigned(TopView.Buffer) then
        Target := TopView.Buffer.FileName;
    end;
  end;

  if Target = '' then
  begin
    // Sichtbares Feedback statt silent no-op. SetActiveFile akzeptiert
    // einen leeren String nicht (Empty triggert Frueh-Exit), daher direkt
    // den Header umsetzen ueber den oeffentlichen Clear/SetActiveFile-
    // Pfad ist hier unzweckmaessig - lassen wir Frame so wie er ist.
    Exit;
  end;

  // Frame-State synchronisieren BEVOR der Scan laeuft, damit der Header
  // auf das Reload-Target zeigt und nachfolgende Watch-Findings (auch
  // wenn sie unerwartet leer zurueckkommen) auf der richtigen Datei
  // landen. SetActiveFile ist idempotent fuer Same-Path.
  FFrame.SetActiveFile(Target);

  // Reload-Button MUSS einen tatsaechlichen Re-Scan ausloesen, auch wenn
  // die Datei seit dem letzten Scan unveraendert ist. Cache-Eintrag fuer
  // Target entfernen, damit ShouldSkipScan False liefert.
  InvalidateScanCache(Target);
  // Frame-seitiger Per-File-Findings-Cache fuer Target auch verwerfen -
  // sonst zeigt der Frame nach dem Re-Scan noch die alten Befunde aus
  // seinem Cache statt der frisch dispatched-en.
  FFrame.InvalidateFindingsCache(Target);
  TriggerAutoScan(Target);
end;

procedure TFindingsPropertiesDockableForm.HandleClearMarkersRequested(
  Sender: TObject);
// Toolbar-Button "✕ Clear" im Frame. Op-2 (laut Konzept_MarkerLoeschen)
// mit User-Praezisierung 2026-06-19: jetzt auch Editor-Marker raus.
//
// Wirkt auf:
//   * Frame.Clear         - Grid + Per-File-Findings-Cache leer
//   * Scan-Cache leer     - naechster Tab-Wechsel/Reload scant frisch
//   * GHighlighter.Clear  - Editor-Marker in ALLEN Dateien raus
//   * Overlay versteckt
//   * IDE-Panel-Grid bleibt
//
// Reload bringt fuer die dann aktive Datei Findings + Marker zurueck.
// User-Intent: "Panel + Editor sauber, Hauptfenster geht mich nicht an."
begin
  if Assigned(GHighlighter) then
    GHighlighter.Clear;
  if Assigned(GAnnotationOverlay) then
    GAnnotationOverlay.HideOverlay;
  if Assigned(FFrame) then
    FFrame.Clear;
  InvalidateScanCache('');
end;

procedure TFindingsPropertiesDockableForm.HandleClearEditorMarksRequested(
  Sender: TObject);
// Toolbar-Button "Clear Editor Marks" (⊘) im Frame. Op-1 laut
// Konzept_MarkerLoeschen: nur Marker raus, Grids bleiben.
//
// User-Intent: "Editor wird unuebersichtlich, ich moechte saubere
// Sicht zum Lesen - die Befund-Liste in den Panels darf bleiben."
// Reload bringt die Marker fuer die aktuell sichtbare Datei zurueck.
begin
  if Assigned(GHighlighter) then
    GHighlighter.Clear;
  if Assigned(GAnnotationOverlay) then
    GAnnotationOverlay.HideOverlay;
end;

procedure TFindingsPropertiesDockableForm.ViewMenuClick(Sender: TObject);
begin
  ShowFindingsPropertiesDockableForm;
end;

procedure TFindingsPropertiesDockableForm.ResetAllStateForSync;
// Cross-UI-Sync-Entrypoint. Wird vom IDE-Hauptfenster-Clear gerufen
// damit nach DESSEN Reset auch das Properties-Panel komplett clean ist:
//   * FFrame.Clear     -> Grid + Per-File-Findings-Cache leer
//   * Scan-Cache leer  -> naechster Tab-Wechsel / Reload scant frisch
// Wird NICHT direkt vom User getriggert - das macht der Wrapper-eigene
// Clear-Button.
begin
  if Assigned(FFrame) then
    FFrame.Clear;
  InvalidateScanCache('');   // '' = alle Eintraege
end;

// ---- INTACustomDockableForm No-Op-Stubs ----

function TFindingsPropertiesDockableForm.GetMenuActionList: TCustomActionList;
begin Result := nil; end;

function TFindingsPropertiesDockableForm.GetMenuImageList: TCustomImageList;
begin Result := nil; end;

procedure TFindingsPropertiesDockableForm.CustomizePopupMenu(
  PopupMenu: TPopupMenu);
begin end;

function TFindingsPropertiesDockableForm.GetToolBarActionList: TCustomActionList;
begin Result := nil; end;

function TFindingsPropertiesDockableForm.GetToolBarImageList: TCustomImageList;
begin Result := nil; end;

procedure TFindingsPropertiesDockableForm.CustomizeToolBar(ToolBar: TToolBar);
begin end;

procedure TFindingsPropertiesDockableForm.SaveWindowState(Desktop: TCustomIniFile;
  const Section: string; IsProject: Boolean);
// IDE ruft das beim Desktop-Save (Tools > Save Desktop). Wir schreiben
// die aktuelle Host-Form-Geometrie damit der naechste IDE-Restart das
// Layout wiederherstellen kann.
var
  Host: TCustomForm;
begin
  if not Assigned(FFrame) then Exit;
  Host := GetParentForm(FFrame);
  if not Assigned(Host) then Exit;
  Desktop.WriteInteger(Section, 'Left',    Host.Left);
  Desktop.WriteInteger(Section, 'Top',     Host.Top);
  Desktop.WriteInteger(Section, 'Width',   Host.Width);
  Desktop.WriteInteger(Section, 'Height',  Host.Height);
  Desktop.WriteBool   (Section, 'Floating', Host.HostDockSite = nil);
end;

procedure TFindingsPropertiesDockableForm.LoadWindowState(Desktop: TCustomIniFile;
  const Section: string);
// IDE ruft das beim Desktop-Load (auch beim IDE-Start). Zum Zeitpunkt
// existiert noch kein Frame - wir merken uns die Werte und applien sie
// in FrameCreated nachdem HostForm verfuegbar ist.
begin
  FPendingLeft   := Desktop.ReadInteger(Section, 'Left',   -1);
  FPendingTop    := Desktop.ReadInteger(Section, 'Top',    -1);
  FPendingWidth  := Desktop.ReadInteger(Section, 'Width',  -1);
  FPendingHeight := Desktop.ReadInteger(Section, 'Height', -1);
  FHasPendingState := (FPendingWidth > 0) and (FPendingHeight > 0);
end;

class function TFindingsPropertiesDockableForm.IniFilePath: string;
// Pfad zur analyser.ini ueber TRepoSettings.ConfigFilePath. Eine kurz-
// lebige Instanz reicht - die Methode resolved den Pfad rein aus
// %APPDATA% + RegEntries, kein Disk-IO.
var
  Settings: TRepoSettings;
begin
  Settings := TRepoSettings.Create;
  try
    Result := Settings.ConfigFilePath;
  finally
    Settings.Free;
  end;
end;

class function TFindingsPropertiesDockableForm.IsRectOnAnyMonitor(
  L, T, W, H: Integer): Boolean;
// True wenn das Rechteck (mindestens teilweise mit ONSCREEN_MARGIN Reserve)
// auf irgendeinem Monitor liegt. Schuetzt vor "Position auf nicht mehr
// existierendem 2.-Monitor" beim Multi-Monitor-Setup-Wechsel.
var
  i: Integer;
  Mon: TMonitor;
  R: TRect;
begin
  Result := False;
  if (W <= 0) or (H <= 0) then Exit;
  for i := 0 to Screen.MonitorCount - 1 do
  begin
    Mon := Screen.Monitors[i];
    R := Mon.WorkareaRect;
    // Mindestens ein 8x8-Quadrat aus dem Fenster muss in der WorkArea liegen.
    if (L + W > R.Left + ONSCREEN_MARGIN) and (L < R.Right - ONSCREEN_MARGIN) and
       (T + H > R.Top + ONSCREEN_MARGIN) and (T < R.Bottom - ONSCREEN_MARGIN) then
      Exit(True);
  end;
end;

procedure TFindingsPropertiesDockableForm.ReadIniState;
// Session-Persistence-Layer (analyser.ini). Wird beim FrameCreated
// konsultiert, falls die IDE-Desktop-State leer ist (z.B. User hat das
// Form innerhalb der Session geschlossen + reopened ohne Desktop-Save
// dazwischen).
var
  Ini: TMemIniFile;
begin
  if FHasPendingState then Exit;   // Desktop-State hat Vorrang
  if not TFile.Exists(IniFilePath) then Exit;
  Ini := TMemIniFile.Create(IniFilePath);
  try
    FPendingLeft   := Ini.ReadInteger(INI_SECTION, 'Left',   -1);
    FPendingTop    := Ini.ReadInteger(INI_SECTION, 'Top',    -1);
    FPendingWidth  := Ini.ReadInteger(INI_SECTION, 'Width',  -1);
    FPendingHeight := Ini.ReadInteger(INI_SECTION, 'Height', -1);
    FHasPendingState := (FPendingWidth > 0) and (FPendingHeight > 0);
  finally
    Ini.Free;
  end;
end;

procedure TFindingsPropertiesDockableForm.ReadGridColumnWidths;
// Fehlt der Schluessel oder ist er unlesbar (andere Spaltenzahl, von Hand
// verdorben), lehnt der Frame ab und behaelt seine Vorgabe.
var
  Ini  : TMemIniFile;
  Text : string;
begin
  if not Assigned(FFrame) then Exit;
  if not TFile.Exists(IniFilePath) then Exit;
  Ini := TMemIniFile.Create(IniFilePath);
  try
    Text := Ini.ReadString(INI_SECTION, INI_KEY_COLWIDTHS, '');
  finally
    Ini.Free;
  end;
  if Text <> '' then
    FFrame.ApplyColumnWidthsText(Text);
end;

procedure TFindingsPropertiesDockableForm.WriteIniState;
// Session-Persistence: vom Frame-OnDestroying-Hook gerufen. Erfasst die
// Geometrie BEVOR der Host-Form weggeht, damit sie beim naechsten Open
// innerhalb der selben IDE-Session restored werden kann. Im selben Lauf
// gehen die vom Nutzer gezogenen Spaltenbreiten mit (leer = nie gezogen
// -> Schluessel bleibt, wie er ist).
var
  Host: TCustomForm;
  Ini: TCommentPreservingIni;
  ColWidths: string;
begin
  if not Assigned(FFrame) then Exit;
  Host := GetParentForm(FFrame);
  if not Assigned(Host) then Exit;
  // Nur sinnvolle Geometrien persistieren.
  if (Host.Width <= 0) or (Host.Height <= 0) then Exit;
  ColWidths := FFrame.ColumnWidthsText;
  try
    // TCommentPreservingIni statt TMemIniFile (2026-08-21): schreibt in
    // dieselbe analyser.ini wie die Einstellungen. Jedes Verschieben des
    // Fensters haette sonst die Erklaerbloecke der Datei geloescht.
    Ini := TCommentPreservingIni.Create(IniFilePath);
    try
      Ini.WriteInteger(INI_SECTION, 'Left',   Host.Left);
      Ini.WriteInteger(INI_SECTION, 'Top',    Host.Top);
      Ini.WriteInteger(INI_SECTION, 'Width',  Host.Width);
      Ini.WriteInteger(INI_SECTION, 'Height', Host.Height);
      if ColWidths <> '' then
        Ini.WriteString(INI_SECTION, INI_KEY_COLWIDTHS, ColWidths);
      Ini.UpdateFile;
    finally
      Ini.Free;
    end;
  except
    // INI-Schreibfehler nie ans Plugin rauseskalieren.
  end;
end;

procedure TFindingsPropertiesDockableForm.ApplyPendingStateToHost;
// Im FrameCreated gerufen, nachdem das Host-Form existiert. Wenn die
// gespeicherten Werte plausibel und ON-Screen sind, anwenden. Sonst
// Center-on-IDE-Fallback.
var
  Host: TCustomForm;
begin
  if not Assigned(FFrame) then Exit;
  Host := GetParentForm(FFrame);
  if not Assigned(Host) then Exit;

  if FHasPendingState and IsRectOnAnyMonitor(
       FPendingLeft, FPendingTop, FPendingWidth, FPendingHeight) then
  begin
    Host.SetBounds(FPendingLeft, FPendingTop, FPendingWidth, FPendingHeight);
    FHasPendingState := False;   // einmal anwenden
  end
  else
    CenterOnIDEMainWindow;
end;

procedure TFindingsPropertiesDockableForm.CenterOnIDEMainWindow;
// Fallback wenn keine plausible Geometrie verfuegbar ist. Zentriert das
// Host-Form ueber dem IDE-Main-Window (Application.MainForm).
var
  Host: TCustomForm;
  MainBounds: TRect;
begin
  if not Assigned(FFrame) then Exit;
  Host := GetParentForm(FFrame);
  if not Assigned(Host) then Exit;
  if not Assigned(Application.MainForm) then Exit;
  MainBounds := Application.MainForm.BoundsRect;
  Host.Left := MainBounds.Left + (MainBounds.Width  - Host.Width)  div 2;
  Host.Top  := MainBounds.Top  + (MainBounds.Height - Host.Height) div 2;
end;

function TFindingsPropertiesDockableForm.GetEditState: TEditState;
begin Result := []; end;

function TFindingsPropertiesDockableForm.EditAction(
  Action: TEditAction): Boolean;
begin Result := False; end;

{ ---- Register / Show / Unregister ---- }

procedure RegisterFindingsPropertiesDockableForm;
var
  NTASvc   : INTAServices;
  EditSvc  : IOTAEditorServices;
  MainMenu : TMainMenu;
  ViewMenu : TMenuItem;
  Item     : TMenuItem;
  i        : Integer;
begin
  if Assigned(GFindingsPropsForm) then Exit;
  if not Supports(BorlandIDEServices, INTAServices, NTASvc) then Exit;

  GFindingsPropsForm := TFindingsPropertiesDockableForm.Create;
  NTASvc.RegisterDockableForm(GFindingsPropsForm);

  // Editor-Tab-Change-Hook permanent registrieren (Phase 4). EditorView-
  // Activated checked selbst ob ein Frame existiert - no-op solange das
  // Dock-Fenster geschlossen ist.
  if Supports(BorlandIDEServices, IOTAEditorServices, EditSvc) then
    try
      GFindingsPropsEditNotifIfc := TFindingsPropsEditSvcNotifier.Create;
      GFindingsPropsEditNotifIdx := EditSvc.AddNotifier(
        GFindingsPropsEditNotifIfc);
    except
      // Service nicht verfuegbar - Tab-Hook bleibt aus, kein Crash.
      GFindingsPropsEditNotifIdx := -1;
      GFindingsPropsEditNotifIfc := nil;
    end;

  // View > "SCA Findings Properties" Menue-Eintrag (analog zum Element
  // 'ViewMenuItem' in uIDEAnalyserForm.AddUiElements). Erst View-Menu suchen.
  MainMenu := NTASvc.GetMainMenu;
  ViewMenu := nil;
  if Assigned(MainMenu) then
    for i := 0 to MainMenu.Items.Count - 1 do
      if SameText(MainMenu.Items[i].Name, 'ViewsMenu') or
         SameText(MainMenu.Items[i].Caption, 'Ansicht') or
         SameText(MainMenu.Items[i].Caption, '&Ansicht') or
         SameText(MainMenu.Items[i].Caption, 'View') or
         SameText(MainMenu.Items[i].Caption, '&View') then
      begin
        ViewMenu := MainMenu.Items[i];
        Break;
      end;
  if Assigned(ViewMenu) then
  begin
    Item := TMenuItem.Create(nil);
    Item.Caption := _(CAPTION_DEFAULT);
    Item.OnClick := GFindingsPropsForm.ViewMenuClick;
    ViewMenu.Add(Item);
    GFindingsPropsMenuItem := Item;
  end;
end;

procedure ShowFindingsPropertiesDockableForm;
var
  NTASvc : INTAServices;
begin
  if not Assigned(GFindingsPropsForm) then Exit;
  if not Supports(BorlandIDEServices, INTAServices, NTASvc) then Exit;
  try
    NTASvc.CreateDockableForm(GFindingsPropsForm);
  except
    on E: Exception do
      Application.MessageBox(
        PChar(_(CAPTION_DEFAULT) + ': ' + E.ClassName + #10#13 + E.Message),
        PChar(_('Plugin Open Error')),
        MB_ICONERROR or MB_OK);
  end;
end;

procedure UnregisterFindingsPropertiesDockableForm;
var
  NTASvc  : INTAServices;
  EditSvc : IOTAEditorServices;
begin
  // Menue-Item zuerst entfernen, damit kein dangling Eintrag im IDE-View-
  // Menue bleibt (Klick darauf wuerde nach Unregister crashen).
  if Assigned(GFindingsPropsMenuItem) then
  begin
    if Assigned(GFindingsPropsMenuItem.Parent) then
      GFindingsPropsMenuItem.Parent.Remove(GFindingsPropsMenuItem);
    FreeAndNil(GFindingsPropsMenuItem);
  end;

  // Editor-Notifier zuerst loesen - sonst koennte ein spaeter Aufruf den
  // bereits freigegebenen Wrapper triggern.
  if GFindingsPropsEditNotifIdx <> -1 then
  begin
    try
      if Supports(BorlandIDEServices, IOTAEditorServices, EditSvc) then
        EditSvc.RemoveNotifier(GFindingsPropsEditNotifIdx);
    except
      // EditSvc evtl. schon weg.
    end;
    GFindingsPropsEditNotifIdx := -1;
    GFindingsPropsEditNotifIfc := nil;
  end;

  if not Assigned(GFindingsPropsForm) then Exit;
  if Supports(BorlandIDEServices, INTAServices, NTASvc) then
    try
      NTASvc.UnregisterDockableForm(GFindingsPropsForm);
    except
      // IDE evtl. schon im Teardown
    end;
  // Objekt-Referenz, kein Refcount: das Objekt starb bereits im
  // UnregisterDockableForm-Aufruf darueber - das nil macht nur die
  // dangling Globale unschaedlich (G6-3, Zwilling im AnalyserForm).
  GFindingsPropsForm := nil;
end;

end.
