unit uIDEAnalyserForm;

// Delphi IDE Expert - Analyser als dockbares IDE-Fenster.
// TAnalyserFrame enthaelt die gesamte UI; TAnalyserDockableForm
// registriert es ueber INTACustomDockableForm (wie der Projektmanager).

interface

uses
  Winapi.Windows, Winapi.Messages, Winapi.ShellAPI,
  System.SysUtils, System.StrUtils,
  System.Classes, System.Math,
  System.Generics.Collections, System.Generics.Defaults, System.IniFiles,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Grids, Vcl.ActnList, Vcl.ImgList, Vcl.Menus,
  Vcl.Clipbrd, Vcl.Themes,
  DesignIntf, ToolsAPI, DockForm,    // DockForm: TDockableForm (Editor-Service-Notifier-Signatur)
  uEngineApi, uStaticFiles, uMethodd12, uSCAConsts, uExport,
  uBaseline,
  uFixHint, uIgnoreList, uRepoSettings, uRuleCatalog, uClaudePrompt,
  uFindingCopyText,
  uFindingActions,                         // Aktionen fremder Anbieter am Fund (Grid-Menue)
  uAnalyserPalette, uAnalyserTypes, uAnalyserTheme, uIDEColors, uLocalization,
  uRecentPaths, uScanTargetDialog,
  uIDELineHighlighter, uIDEMessages, uIDEWatchMode, uIDEStatsTiles,
  uIDEHelpPanel, uExportMenu, uIDEEditorIntegration, uIDEStatusBar,
  uIDETheme, uIDEToolbar, uIDEAnalyseProgress, uIDEGridTooltip,
  uIDELifecycle, uIDEAnalyseRunner,
  uIDEAnnotationOverlay,
  uIDESCAOptions,                          // Tools > Options > SCA Page
  uFindingGridRenderer, uFindingFilter,
  uUiElementRegistry,                      // TUiElementRegistry - AddUiElements-Signatur
  uFindingFileIndex,                       // TFindingFileIndex - Dock-Funde je Datei (FFileIndex)
  uFuzzyComboSearch, uFuzzyMatch; // tippbare Filter-Combo; FuzzySearchTerms der Grid-Suche

const
  // Deferred-Layout-Recompute nach IDE-Dock-Vorgang: SetParent posted diese
  // Message; der Handler ruft FrameResize nachdem die IDE Bounds und
  // Parent vollstaendig gesetzt hat. WM_APP-Range ($8000-$BFFF) ist fuer
  // Application-Private-Use reserviert.
  WM_SCA_REFIT = WM_APP + 100;
  // Anzeige-Reset nach einem Fehler beim Malen des Grids (2026-11-14):
  // GridDrawCell darf im Paint nicht umbauen, es merkt den Fehler und
  // postet diese Message; der Handler setzt ausserhalb des Paints zurueck.
  WM_SCA_DISPLAY_RESET = WM_APP + 101;

type
  TAnalyserFrame = class(TFrame)
  private
    // Drei-Panel-StatusBar (Findings/Progress/Mode) inklusive Setup
    // ist nach uIDEStatusBar.TAnalyserStatusBar ausgelagert. Frame
    // delegiert die Status-Pushes via StatusFindings/Progress/Mode.
    FStatusBar      : TAnalyserStatusBar;
    FAllFindings    : TObjectList<TLeakFinding>;
    // Stand von FAllFindings fuer FindingsAtEditorLine (Review reDelphiX
    // nach Bereichen 2026-10-10, Minor 19): Generation des letzten
    // Voll-Befuellens bzw. je Datei (klein) des letzten Watch-Laufs.
    // JEDER Schreiber von FAllFindings dreht eine dieser Generationen mit
    // NextFindingsGeneration weiter (heute PopulateFindings,
    // ClearAllFindings, OnWatchFindings) - daran erkennt FFileIndex, dass
    // er neu bauen muss (FindingsStampOf).
    FFindingsGen    : UInt64;
    FFileGens       : TDictionary<string, UInt64>;
    // Die Funde von FAllFindings je Pfadschluessel fuer
    // FindingsAtEditorLine (Charge P, P6): lazy gebaut, Stand ueber
    // FindingsStampOf(FFindingsGen, FFileGens). Lebt genau so lange wie
    // FAllFindings (vorher erzeugt, danach freigegeben).
    FFileIndex      : TFindingFileIndex;
    // Snapshot der initial-populierten Combo-Items (FormCreate). Wird
    // in RebuildFilterCombos genutzt um nach jedem Scan auf Eintraege
    // mit > 0 Treffern zu reduzieren - und beim naechsten Scan wieder
    // zu erweitern.
    FAllSeverityItems  : TArray<TFilterComboItem>;
    FAllTypeItems      : TArray<TFilterComboItem>;
    // Unterdrueckungs-Zaehler fuer ApplyFilter. Ein Kachel-Klick setzt BEIDE
    // Combos und muss danach BEIDE Change-Handler rufen (der ItemIndex-Setter
    // feuert kein OnChange) - jeder von ihnen endet in ApplyFilter, also lief
    // der volle Filter- und Grid-Aufbau zweimal pro Klick ueber die gesamte
    // Befundliste. Waehrend der Zaehler > 0 ist, kehrt ApplyFilter sofort
    // zurueck; der Kachel-Pfad ruft ihn danach genau einmal.
    // Immer ueber try/finally fuehren - bliebe er stehen, waere die UI
    // dauerhaft eingefroren.
    FApplyFilterDepth : Integer;
    FFilterMode     : TFilterMode;
    FFilterKind     : TFindingKind; // gueltig wenn FFilterMode = fmSingleKind
    // True waehrend ApplyFilter das Grid programmatisch umbaut. Das
    // RowCount-Setzen klemmt die Selektion (VCL MoveCurrent -> SelectCell)
    // und feuert GridSelectCell fuer eine Zeile, die niemand angeklickt
    // hat - ohne Waechter armierte das den Kopier-Timer und ueberschrieb
    // die Zwischenablage des Nutzers (Review-Blocker 2026-08-12).
    // EXE-Pendant: TForm2.FGridUpdating.
    FGridUpdating   : Boolean;
    // Grid-Kontextmenue mit der expliziten Kopier-Geste ("Copy AI
    // prompt"). Owner = Frame, kein manuelles Free noetig.
    FGridMenu       : TPopupMenu;
    // Aktionen fremder Anbieter zum aktuell angeklickten Fund (uFindingActions,
    // Konzept Quellstellen Abschnitt 15 H1). Je Popup frisch erfragt; der
    // Index im Array steht im Tag des Menuepunkts (GRID_ACTION_TAG + Index).
    FGridActions    : TArray<TFindingAction>;
    FCurrentBaseDir : string;
    FFilterCombo       : TComboBox;
    // Fuzzy-Suche der Filter-Combo; gehoert dem Frame (Owner=Self).
    FFilterSearch      : TFuzzyComboSearch;
    // Hilfe-Panel rechts (Vorher/Nachher-Code-Beispiele) inklusive
    // dessen Splitter, Dock-State-Timer und Layout-Logik. Ehemals 7
    // Felder + 4 Methoden direkt im Frame - jetzt ausgelagert in
    // uIDEHelpPanel.TFindingHintPanel.
    FHintPanel         : TFindingHintPanel;
    FDisplayedFindings : TList<TLeakFinding>;
    // Vorab gebauter Grid-Renderer-Config mit Closures (siehe InitGridConfig).
    // Vorher wurde der Config pro Zelle in GridDrawCell frisch erzeugt - bei
    // ~300 sichtbaren Zellen pro Repaint × 3 anonymen Methoden = 900 Heap-
    // Allokationen pro Frame. Mausrad-Scroll hat das massiv aufgestaut.
    FGridConfig        : TFindingGridConfig;
    // Gecachte IDE-StyleServices fuer den Grid-Renderer. Vorher: pro Zelle
    // wurde Supports(BorlandIDEServices, IOTAIDEThemingServices, ...)
    // ausgefuehrt - ein COM-QueryInterface pro Zelle. Wird in
    // RefreshFromIDETheme genullt, damit ein Theme-Switch frische Werte
    // holt.
    FCachedIDEStyles   : TCustomStyleServices;
    // Original-WindowProc des FResultGrid (von InstallGridWheelCoalescer
    // gesetzt). GridWindowProc reicht alles an FOrigGridWindowProc weiter.
    FOrigGridWindowProc: TWndMethod;

    // Debouncer fuer Multi-File-Highlighter-Rebuild (siehe Konzept_
    // GridPerformance150k.md, Tier A1). HighlightAllFindingsInFile baut
    // einen Array ueber alle FDisplayedFindings + FixHint pro Eintrag -
    // bei 10k+ Befunden teuer und wurde frueher pro Pfeiltasten-Event
    // und pro Such-Keystroke gerufen.
    FHighlightDebounceTimer : TTimer;
    FPendingHighlightFile   : string;
    // Debouncer fuer ApplyFilter (Tier B1) - frueher pro Such-Keystroke.
    FFilterDebounceTimer    : TTimer;
    // Debouncer fuer Cursor-Navigation (Selection-follows-Cursor): Pfeil
    // hoch/runter im Grid -> Editor folgt nach kurzem Idle. FLastPreviewRow
    // verhindert Doppel-Navigation auf dieselbe Zeile.
    FNavPreviewTimer        : TTimer;
    FLastPreviewRow         : Integer;
    // Debouncer fuer die Zwischenablage-Kopie. Bis 2026-08-03 lief sie in
    // GridSelectCell SOFORT - also bei jedem Auswahlwechsel, bei gehaltener
    // Pfeiltaste rund 30x je Sekunde. Sie ist der teuerste Posten des
    // Auswahl-Pfades: systemweiter Clipboard-Write plus, wenn es fuer die
    // Regel einen Quick-Fix-Provider gab (uQuickFix, bis 2026-10-10), ein
    // LoadFromFile der KOMPLETTEN Quelldatei. Nur die Ruhe-Zeile gehoert in
    // die Zwischenablage.
    FClipCopyTimer          : TTimer;

    FPanelStats        : TPanel;
    // Toolbar-Panels - werden in CreateUI als alTop angelegt. Refs gehalten,
    // damit der Responsive-Controller pro Reihe den Resize hooken kann.
    FPanelPath         : TPanel;
    FPanelFilters      : TPanel;
    FPanelSearch       : TPanel;
    // Sub-Panel-Container fuer Severity- und Type-Combo (Label + Combo
    // gemeinsam in einem alLeft-Block). Refs werden gebraucht damit der
    // Resize-Handler die Width an die Label-Visibility anpassen kann -
    // sonst bleibt das Sub-Panel breit obwohl das Label drinnen hidden ist.
    FPanelSev          : TPanel;
    FPanelType         : TPanel;
    // Drittes Filter-Sub-Panel: Profile-Combo (ide-fast / default / strict).
    // Schreibt FRepoSettings.IdeProfile und PERSISTIERT nach [Rules]
    // IdeProfile - wirkt beim NAECHSTEN Analyse-Klick. Der Kommentar sagte
    // bis 2026-08-19 "kein INI-Save": das galt vor 3ff1b80, das die Auswahl
    // aus [Rules] Profile herausnahm und in den IDE-eigenen Schluessel legte,
    // damit das Plugin CLI und Standalone nicht mehr umkonfiguriert. Seither
    // wird gespeichert - nur eben woanders. Items kommen aus
    // TRuleCatalog.ProfileNames; unbekannte JSON-Profile sind automatisch
    // dabei.
    FPanelProfile      : TPanel;
    FLblProfile        : TLabel;
    FProfileCombo      : TComboBox;
    // Diese Buttons werden NICHT mehr in der Toolbar angezeigt - ihre
    // Aktionen sind ausschliesslich ueber das Hamburger-Menu (FHamburgerMenu)
    // erreichbar. Felder bleiben als nil; OnClick-Handler werden direkt
    // an die MenuItems gebunden, nicht an die Buttons.
    // (FBtnRepo/FBtnIgnore/FBtnAnalyseChanged/FBtnCancel/FBtnExport entfernt)

    // FBtnBrowse: war frueher lokal — als Field gebraucht damit
    // ApplyToolbarSizing den Icon-Button-Sizing-Pfad anwenden kann.
    FBtnBrowse                                     : TButton;

    // Hamburger-Button + PopupMenu - IMMER sichtbar (keine Stage-Bindung).
    // Enthaelt: Branch-Changes, Cancel, Export, Settings, Ignore.
    FBtnHamburger                                  : TButton;
    FHamburgerMenu                                 : TPopupMenu;
    // MenuItems deren Enabled-Zustand sich zur Laufzeit aendert:
    //   FMICancel         - nur waehrend laufender Analyse aktiv
    //   FMIAnalyseChanged - waehrend Analyse deaktiviert
    //   FMIClearMarks     - nur aktiv wenn GHighlighter ueberhaupt Marker hat
    //   FMIResetAll       - Op-3 Hard-Reset: Marker + Hauptfenster-Grid +
    //                       Properties-Panel-Frame + Scan-Cache. Konzept_MarkerLoeschen.
    //   FMIBaselineOnly   - Haken 'Show only new findings (baseline)';
    //                       Checked-Sync aus der INI ([Baseline] OnlyNew)
    // Sync via HamburgerMenuPopup an FAnalyseProgress.Running / GHighlighter.HasMarks.
    FMICancel, FMIAnalyseChanged, FMIClearMarks, FMIResetAll,
    FMIBaselineOnly : TMenuItem;
    FLblFilter, FLblType                           : TLabel;
    // Eine horizontale Tile-Reihe: 4 Severity-Tiles + 3 Type-Tiles + Score.
    // Layout pro Tile: Glyph-Icon links + Count rechts (Top-Row), Caption
    // unten zentriert. Glyphs aus Segoe Fluent Icons (vektor, kein SVG-Lib).
    // Code Smell und Hotspot werden NICHT angezeigt (zaehlen aber in den Score).
    FTileError, FTileWarn, FTileHint, FTileFileSev : TLabel; // Severity
    FTileBug, FTileVuln, FTileDup                  : TLabel; // Type
    FTileCyclomatic                                : TLabel; // Detector-spez.
    FTileScore                                     : TLabel; // Codequalitaet
    // Export-Dropdown: ein Button "Export ▾" mit Popup statt 5 Einzel-Buttons.
    // Export-Popup ist komplett gekapselt in uIDEExportMenu.
    // Hier nur das Field-Reference, Frame ruft AttachToButton beim
    // BtnExport-Setup.
    FExportMenu        : TFindingExportMenu;
    // Zentraler 3-Stufen-Responsive-Controller. Single source of truth fuer
    // alle Visibility-Regeln (siehe RegisterCtrl-Block in CreateUI).
    FResponsive        : TResponsiveLayoutController;
    // ---- Zweiter Filter --------------------------------------------------
    FTypeFilter        : TTypeFilter;
    FTypeCombo         : TComboBox;

    FSearchEdit        : TEdit;
    FSortColumn        : Integer;     // -1 = unsortiert
    FSortDescending    : Boolean;
    // True, sobald der Nutzer eine Spalte gezogen hat ODER gespeicherte
    // Breiten geladen wurden ([AnalyserGrid] GridColWidths). Ab dann fasst
    // GridResize keine Breite mehr an - wie FUserSizedCols im Datei-Fund-
    // Panel (Nico-Entscheid 2026-11-14).
    FUserSizedCols     : Boolean;
    // UsesCheck und IncludeTests sind aus der UI rausgewandert -
    // werden jetzt aus analyser.ini [Detectors] gelesen
    // (FRepoSettings.UsesCheck / .IncludeTests).
    // ---- Analyse-Fortschritt --------------------------------------------
    FProgressBar       : TProgressBar; // sichtbar nur waehrend Analyse
    FBtnAnalyse        : TButton;      // gemerkt fuer Enable/Disable
    FBtnAnalyseCurrent : TButton;
    // 2026-06-19: ⊘-Quick-Access fuer "Clear all markers" (Op-1).
    // Identisch zum Hamburger-Menu-Punkt "Clear all markers" - quadratischer
    // Button in der Toolbar zwischen File-Knopf und Profile-Combo.
    FBtnClearMarksToolbar : TButton;
    // (FBtnCancel, FBtnAnalyseChanged sind im Hamburger-Menu, kein Field
    //  noetig — OnClick-Handler werden direkt an die MenuItems gebunden.)
    // Running/Cancelled-Flags + UI-Toggle (Buttons enable/disable,
    // Progressbar reset, Cursor) sind nach uIDEAnalyseProgress.
    // TAnalyseProgressController ausgelagert. Frame ruft BeginRun/EndRun.
    FAnalyseProgress   : TAnalyseProgressController;
    // Drei Analyse-Pipelines (RunAll/RunCurrent/RunChanged) sind nach
    // uIDEAnalyseRunner.TAnalyseRunner ausgelagert. Frame haelt nur
    // noch die Click-Handler die PrepareAnalysis + Runner.RunX +
    // FinishAnalysis koordinieren.
    FAnalyseRunner     : TAnalyseRunner;
    // Ignore-Liste fuer Dateien, die NICHT analysiert werden sollen.
    // Wird beim Frame-Start aus %APPDATA%\StaticCodeAnalyser\ignore.txt geladen.
    FIgnoreList        : TIgnoreList;
    // Repo-/VCS-Settings (BaseBranch, IncludeWorkingTree, exe-Pfade).
    // Wird aus %APPDATA%\StaticCodeAnalyser\analyser.ini geladen.
    FRepoSettings      : TRepoSettings;
    // Baseline-Fingerprint-Set fuer den "nur neue Funde"-Filter (non-
    // destruktiv). Wird pro Scan aus FRepoSettings.BaselineFile neu geladen
    // (RefreshBaselineSet); ApplyFilter blendet Funde aus die drin stehen.
    // Leeres Set / Filter aus -> keine Wirkung.
    FBaselineSet       : TBaselineSet;

    // Grid-Tooltip-Subsystem (Per-Cell-CM_HINTSHOW + 100ms-HintPause-
    // Override "Maus ueber Grid") ist nach uIDEGridTooltip.
    // TFindingGridTooltip ausgelagert. Frame haelt nur noch die Instanz.
    FGridTooltip : TFindingGridTooltip;
    // One-Shot-Timer: feuert 150 ms nach SetParent und ruft FrameResize
    // nochmals. Sichert den Fall, dass ProcessMessages waehrend des IDE-
    // Drag-and-Dock den sofort geposteten WM_SCA_REFIT noch vor dem
    // finalen Dock-Bounds-Set leert und danach kein weiterer Resize-Event
    // eintrifft (z.B. weil csLoading in WMSize AdjustSize+Resize blockiert).
    FDockRefitTimer : TTimer;
    // Malfehler im Grid (2026-11-14): gesetzt von GridDrawCell, geloescht
    // von WMScaDisplayReset bzw. dem naechsten ApplyFilter. Solange True,
    // malt GridDrawCell nichts - kein Fehlerdialog je Zelle und Repaint.
    FDisplayFault    : Boolean;
    FDisplayFaultMsg : string;
    // Hoechstens EIN Reset unterwegs und hoechstens einer je Anzeige-Aufbau
    // (Review-Runde 2026-11-14, m6): scheitert auch das Malen nach dem Reset,
    // bleibt das Malen bis zum naechsten ApplyFilter gesperrt, statt dass
    // Reset, Neumalen und Fehler ohne Ende kreisen.
    FDisplayResetPending : Boolean;
    FDisplayResetUsed    : Boolean;
    // Kurzer Grund eines Scan-Abbruchs fuer die Platzhalterzeile (m7); leer
    // = 'No entries for this filter.'. Gesetzt von DiscardResultsAfterAbort,
    // geloescht von neuen Funden, ClearAllFindings und PrepareAnalysis.
    FAbortPlaceholder    : string;
    procedure DockRefitTimerFired(Sender: TObject);
    // Grid auf die Platzhalterzeile der (leeren) Anzeige-Liste, ohne
    // Auswahl-Seiteneffekte. Wirft nie (Nothilfe im Fehlerpfad).
    procedure ShowDisplayPlaceholder;
    // Konsistent LEER nach einem Wurf in der Fund-Uebergabe: Anzeige zuerst,
    // dann die Funde frei (TFindingDelivery.Discard), Generation weiter,
    // Platzhalterzeile, Kacheln. Jeder Schritt einzeln gefangen.
    procedure ResetToEmptyAfterFailure;
    // Runner-Callback nach einem fatalen Abbruch (E2): Editor-Marker weg,
    // Dock leer, die Platzhalterzeile nennt den Abbruch mit AReason (m7) -
    // das Teilergebnis wird verworfen.
    procedure DiscardResultsAfterAbort(const AReason: string);
    // E1 (2026-11-14): vor einem Bulk-Lauf alte Funde, Editor-Marker und
    // transiente Caches frei - sonst lag die Spitze bei alt + neu.
    procedure ReleaseResultsBeforeBulkScan;
    // Statuszeile nach einem Anzeige-Fehler (Grid-Malen, Marker-Timer).
    procedure ReportDisplayFault(const AMsg: string);

    // Vor jeder Analyse: INI neu laden, Custom-LeakyClasses + Excludes
    // registrieren, AutoDiscover-Flag setzen, DiscoveredClasses-Liste leeren.
    // AWatchedFile != '' aktiviert Single-File-Live-Watch auf diese Datei
    // (Save+Edit-Trigger). Im Bulk-Pfad ('' uebergeben) wird der Watch
    // explizit deaktiviert - laufende Watcher vom letzten "Aktuelle Datei"-
    // Klick werden also abgemeldet.
    procedure PrepareAnalysis(const AWatchedFile: string = '');
    // Nach jeder Analyse: wenn AutoDiscoverClasses=1 die Treffer in die
    // INI persistieren (die unter [Detectors] LeakyClasses= landen).
    procedure FinishAnalysis;

    // Callbacks fuer den WatchMode-Manager (Live-Analyse beim Speichern).
    // OnWatchFindings ersetzt die Befunde fuer EINE Datei in FAllFindings,
    // ohne den Rest zu loeschen. OnWatchStatus aktualisiert die Statusbar.
    procedure OnWatchFindings(const FileName: string;
      Findings: TObjectList<TLeakFinding>);
    procedure OnWatchStatus(const Status: string);

    procedure BrowseClick(Sender: TObject);
    // Start-Verzeichnis fuer den '...'-Dialog (User 2026-07-22): aktives
    // IDE-Projekt bzw. gespeicherte Projektgruppe hat Vorrang, damit der
    // Dialog sofort im Projektkontext aufgeht; sonst der Combo-Text.
    function  InitialScanDir: string;
    procedure AnalyseClick(Sender: TObject);
    procedure AnalyseCurrentFileClick(Sender: TObject);
    procedure AnalyseChangedFilesClick(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure GridDblClick(Sender: TObject);
    procedure GridSelectCell(Sender: TObject; ACol, ARow: Integer;
      var CanSelect: Boolean);
    procedure GridDrawCell(Sender: TObject; ACol, ARow: Integer;
      Rect: TRect; State: TGridDrawState);
    // Baut FGridConfig einmal (siehe Field-Kommentar).
    procedure InitGridConfig;
    // Installiert Custom-WindowProc auf FResultGrid, der pendingende
    // WM_MOUSEWHEEL-Messages in einen einzigen grossen Scroll faltet.
    // Vorher: jeder Wheel-Tick triggerte einen separaten Paint, bei
    // schnellem Drehen baute sich eine sekundenlange Message-Queue auf.
    procedure InstallGridWheelCoalescer;
    procedure GridWindowProc(var Msg: TMessage);
    // Erzeugt die Debounce-Timer (TTimer-Komponenten owned-by-Self).
    procedure InitDebounceTimers;
    // OnTimer der zwei Debouncer.
    procedure HighlightDebounceFire(Sender: TObject);
    procedure FilterDebounceFire(Sender: TObject);
    // Statt direktem HighlightAllFindingsInFile - resettet den 200ms-
    // Timer und merkt sich die zuletzt angefragte Datei. Aufeinander-
    // folgende Calls innerhalb des Intervalls kollabieren zu EINEM
    // Rebuild nach Idle.
    procedure ScheduleHighlightRefresh(const AFileName: string);
    procedure GridMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure GridKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    // Cursor-Navigation (Selection-follows-Cursor): KeyUp entprellt
    // Pfeil/Bild/Pos1/Ende ueber FNavPreviewTimer; NavPreviewFire fuehrt die
    // entprellte Soft-Navigation aus (Editor folgt, Fokus bleibt im Grid).
    procedure GridKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure NavPreviewFire(Sender: TObject);
    // Entprellte Zwischenablage-Kopie der aktuell ausgewaehlten Zeile.
    procedure ClipCopyFire(Sender: TObject);
    procedure PreviewFindingAtRow(ARow: Integer);
    procedure GridResize(Sender: TObject);
    // Gezogene Spaltenbreiten ([AnalyserGrid] GridColWidths):
    // GridUserColSized kommt vom Grid (TColumnSizingGrid) je
    // abgeschlossenem Ziehen.
    procedure GridUserColSized(Sender: TObject);
    procedure LoadGridColumnWidths;
    procedure SaveGridColumnWidths;
    procedure SearchChange(Sender: TObject);
    // Export-Click-Handler sind nach uIDEExportMenu ausgelagert.
    // Diese zwei Getter werden vom Helper aufgerufen (Live-Werte statt
    // Snapshots, weil Grid spaeter gebaut wird und BaseDir sich pro
    // Run aendert).
    function  GetCurrentBaseDir: string;
    function  GetResultGrid: TStringGrid;
    // Klappt das PopupMenu unter dem Export-Button auf.
    // Popup-Show + CurrentFocusFile sind nach uIDEExportMenu ausgelagert.

    // Erstellt die Sonar-Style Tile-Reihe (alle 10 Tiles in einer Zeile).
    procedure BuildStatsTiles(Parent: TPanel);
    // Combo-Item-Populationen: extrahiert aus dem Constructor um die
    // ~110 Zeilen Items-AddObject-Setup nicht im UI-Build-Pfad zu mischen.
    // Jede Methode konfiguriert die Items + ItemIndex einer einzelnen
    // Combo; Reihenfolge / Sentinel-Marker / Severity-Gruppierung sind in
    // der Methode selbst dokumentiert.
    procedure PopulateFilterCombo;
    procedure PopulateTypeCombo;
    procedure PopulateProfileCombo;
    // Regelsatz-Profile ansehen und eigene anlegen. Dasselbe Fenster wie
    // in der Standalone - es liegt in SCA.SharedUI, damit beide
    // Oberflaechen es zeigen und nicht zwei Fassungen auseinanderlaufen.
    procedure ShowProfilesClick(Sender: TObject);
    // Snapshot der initial-populierten Filter-Combo-Items - wird in
    // RebuildFilterCombos genutzt um nach jedem Scan auf Eintraege mit
    // > 0 Treffern zu reduzieren. Separator-Items (ModeOrd = -1) bleiben
    // bei der Filterung erhalten, werden danach in einem zweiten Pass
    // wieder entfernt wenn sie "leer" stehen (zwei Separatoren hintereinander
    // oder am Listen-Ende).
    procedure SnapshotFilterItems;
    // Reduziert beide Filter-Combos auf Eintraege mit > 0 Treffern und
    // setzt sie danach auf 'All' zurueck (Nutzerentscheid 2026-08-12:
    // ein Scan startet immer ungefiltert; identisch in der EXE).
    procedure RebuildFilterCombos;
    // Kreuz-Reduktion (Nutzerentscheid 2026-09-06): baut NUR die
    // Severity-Combo neu, reduziert auf Eintraege mit Treffern unter
    // der AKTUELLEN Type-Sicht (FTypeFilter, +Baseline) und erhaelt
    // die Auswahl, solange sie Treffer hat (sonst Rueckfall 'All' -
    // inklusive FFilterMode, denn ApplyFilter liest die FELDER).
    procedure RebuildSeverityComboForView;
    // Baseline-bereinigte Zaehlbasis der Combo-Reduktionen (Konsistenz-
    // Vertrag mit dem Grid, Review-Blocker 2026-08-12). AOwned traegt
    // die ggf. erzeugte Filterliste - der Aufrufer gibt sie frei
    // (nil-sicher, nil.Free ist ein No-op).
    function BuildCountSource(
      out AOwned: TList<TLeakFinding>): TList<TLeakFinding>;
    // UI-Build-Helper: aus dem Constructor ausgelagert um die Setup-
    // Pfade lesbar zu halten. Reihenfolge im Constructor:
    //   ApplyToolbarSizing -> WireResponsiveLayout -> BuildResultGrid.
    procedure ApplyToolbarSizing(AUnifCtrlH: Integer);
    procedure WireResponsiveLayout;
    procedure BuildResultGrid(AParent: TWinControl);
    // (MakeTile + Tile-Layout sind nach uIDEStatsTiles ausgelagert.)
    // Statusbar-Helpers (3 Panels: Befunde-Count, Datei-Progress, Mode)
    procedure StatusFindings(const T: string);
    procedure StatusProgress(const T: string);
    procedure StatusMode(const T: string);
    // Wie StatusMode, der Text zusaetzlich als Tooltip der Leiste - fuer die
    // Abbruch-Meldung des Runners (m7), bis der naechste Text sie ersetzt.
    procedure StatusAbort(const T: string);
    procedure TypeFilterChange(Sender: TObject);
    // Profile-Combo OnChange: schreibt die Auswahl nach [Rules] IdeProfile
    // (frisches Load davor, siehe Implementierung - sonst verschleppt der
    // Save den transienten UseIdeRuleSet-Zustand nach [Rules] Profile).
    // Auf den naechsten Lauf wirkt die Combo ohnehin direkt: PrepareAnalysis
    // reicht die Selektion als expliziten Override an SetupForRun.
    procedure ProfileChange(Sender: TObject);
    procedure CancelAnalyseClick(Sender: TObject);
    // Loescht ALLE Hover-Annotation-Marker (Stripes + sichtbares Overlay)
    // quer ueber alle Dateien. Nur Anzeige-Reset - die zugrundeliegende
    // Findings-Liste im Grid bleibt unveraendert (User kann ueber "Markieren"
    // im Kontextmenue erneut anzeigen).
    procedure ClearAllMarksClick(Sender: TObject);
    // Op-3 Hard-Reset (Konzept_MarkerLoeschen): leert Editor-Marker +
    // Hauptfenster-Grid + Properties-Panel-Frame + Scan-Cache.
    procedure ResetAllFindingsClick(Sender: TObject);
    procedure EditIgnoreListClick(Sender: TObject);
    procedure EditRepoSettingsClick(Sender: TObject);
    // Folge-Anpassungen die FResponsive nach jedem Resize triggert:
    // 1) Sub-Panel-Width an Label-Visibility anpassen (FilterSubPanels)
    // 2) SearchEdit MinWidth dynamisch je nach freiem Platz (SearchMinWidth)
    procedure ResponsiveAfterApply(Sender: TObject);
    procedure HamburgerClick(Sender: TObject);
    procedure HamburgerMenuPopup(Sender: TObject);
    procedure HamburgerExportClick(Sender: TObject);
    // Schreibt die aktuellen (ungefilterten) Funde als Baseline-JSON
    // (Format = CLI --write-baseline / HTML-Export).
    procedure WriteBaselineClick(Sender: TObject);
    // Kern des Hamburger-Hakens 'Show only new findings (baseline)':
    // .sca-Aufloesung + 'jetzt schreiben?'-Angebot (Konzept par.3) -
    // Inkrement 4, Mechanik identisch zur Standalone.
    procedure BaselineOnlyNewClick(Sender: TObject);
    procedure ToggleBaselineOnlyNew(ANewVal: Boolean);
    function  OfferWriteBaseline(const AProbedText: string): Boolean;
    // Smart-Path: .dproj/.groupproj aus der Pfad-Combo, sonst das aktive
    // IDE-Projekt bzw. die aktive Gruppe (ToolsAPI).
    function  CurrentProjOrGroupFile: string;
    // Verzeichnis des Scan-Ziels (bei Projektdatei: deren Ordner).
    function  ScanRootDir: string;
    // Praezedenz wie CLI: [Baseline] File= (relativ gegen FCurrentBaseDir)
    // > .sca-Standardort. '' wenn nichts existiert.
    function  ResolveUiBaselinePath(const AConfiguredFile: string;
      AProbed: TStrings): string;
    // Zuschnitt des Baseline-Fingerprints des aktuellen Scan-Ziels - EINE
    // Quelle fuer Schreiben (Write) und Anzeige-Filter (LoadFromFile),
    // damit deren Fingerprints nicht auseinanderlaufen koennen (Befund A).
    function  CurrentBaselineScope: TBaselineScope;
    // Laedt/leert FBaselineSet: [Baseline] File= oder .sca-Standardort.
    // Vor jedem ApplyFilter-Rebuild nach einem Scan gerufen.
    procedure RefreshBaselineSet;
    procedure BuildHamburgerMenu;
    // DPI-Scaling fuer Layout-Konstanten. Liest TControl.CurrentPPI - falls
    // 0/uninit, fallback auf 96. Beispiel: ScaleW(28) liefert 28 bei 100%
    // DPI, 56 bei 200%.
    function  ScaleW(AValue: Integer): Integer;
    // Passt FPanelSev/FPanelType-Width an die Label-Visibility an.
    // Wird vom FResponsive.AfterApply-Callback gerufen NACHDEM die Label-
    // Visibility durchgesetzt wurde -> Width-Anpassung sieht frischen Zustand.
    procedure AdjustFilterSubPanels(Sender: TObject);
    // Setzt FSearchEdit.Constraints.MinWidth abhaengig von der PanelSearch-
    // Breite: narrow = 60 (lasst SearchEdit weiter schrumpfen), >=medium = 120.
    procedure AdjustSearchMinWidth(Sender: TObject);
    // Frame.OnResize-Trigger: ruft FResponsive.ForceUpdate. Brauchen wir weil
    // die IDE-Dock-Logik in manchen Szenarien Frame.OnResize selbst nicht
    // sauber feuert (Width direkt gesetzt ohne Resize-Event). FrameResize
    // wird daher zusaetzlich explizit aus FrameCreated / SetParent / Dock-
    // Refit-Timer aufgerufen, um die Stage-Anwendung zu garantieren.
    procedure FrameResize(Sender: TObject);
    // Klick auf Stat-Kachel: setzt Severity-/Type-Filter passend (z.B.
    // Errors-Kachel -> FFilterCombo zeigt nur Errors). Sender.Tag traegt
    // den TFilterMode bzw. TTypeFilter-Ordinal.
    procedure TileClickSeverity(Sender: TObject);
    procedure TileClickType(Sender: TObject);
    procedure TileClickClear(Sender: TObject);
    procedure PopulateFindings(const findings: TObjectList<TLeakFinding>;
      const BaseDir: string);
    procedure UpdateStats;
    procedure ApplyFilter;
    // True wenn "nur neue Funde" wirken KANN: Haken gesetzt UND eine
    // Baseline geladen (fail-open, siehe ApplyFilter). Die EINE Quelle
    // fuer Grid-Filter und Combo-Reduktion - beide muessen dieselbe
    // Menge sehen (Review-Blocker 2026-08-12).
    function  BaselineFilterActive: Boolean;
    // Schreibt FDisplayedFindings ins Grid (6 Spalten pro Zeile). Bei
    // leerer Liste erscheint ein Platzhalter-Text in Zeile 1.
    procedure PopulateGridFromDisplayed;
    // Statusbar-Update nach ApplyFilter: zeigt n/m findings + Filter-Text;
    // ABaselineHidden > 0 macht sichtbar, wie viele Funde der Baseline-
    // Filter gerade ausblendet (sonst liest sich "0 / 4" wie ein Defekt).
    procedure UpdateFilterStatus(const Criteria: TFindingFilterCriteria;
      TotalMatched: Integer = 0; ABaselineHidden: Integer = 0);
    // Erzeugt einen vollstaendigen Markdown-Prompt fuer Claude AI: Befund-
    // Metadaten, FixHint (Vorher/Nachher) und Code-Auszug aus der Quelldatei.
    function  BuildClaudePrompt(F: TLeakFinding): string;
    // KLICK-Pfad: was (und ob) kopiert wird, steuert [UI] ClipboardOnClick
    // (Default: nichts). Dispatch auf CopyClaudePromptToClipboard bzw.
    // das Jira-Mini-Issue aus uFindingCopyText.
    procedure CopyFindingToClipboard(F: TLeakFinding);
    // Explizite Kopier-Geste (Grid-Kontextmenue "Copy AI prompt"): kopiert
    // IMMER, unabhaengig vom ini-Modus - wie das EXE-Pendant
    // GridMenuCopyClick, mit demselben INHALT: der Claude-Prompt. Der
    // Quick-Fix-Block, den das Plugin bis 2026-10-10 voranstellte (aus
    // uQuickFix), entfiel mit uQuickFix (Nico 2026-10-10).
    procedure CopyClaudePromptToClipboard(F: TLeakFinding);
    // Zwilling fuer das Jira-Mini-Issue. Geteilt von der KLICK-Kopie
    // ([UI] ClipboardOnClick=2) und dem Grid-Menue 'Copy Jira issue' -
    // dieselbe Rollenteilung wie beim Claude-Prompt darueber.
    procedure CopyJiraIssueToClipboard(F: TLeakFinding);
    procedure GridMenuCopyPromptClick(Sender: TObject);
    procedure GridMenuCopyJiraClick(Sender: TObject);
    procedure GridMenuPopup(Sender: TObject);
    // Klick auf einen dynamischen Eintrag aus uFindingActions: fuehrt
    // Execute des Anbieters aus (RunFindingAction).
    procedure GridMenuActionClick(Sender: TObject);
    // Fuehrt A aus; eine Ausnahme des Anbieters faengt sie ab und liefert
    // ihren Text als AFailure (fertige Status-Zeile) - der Aufrufer schreibt
    // ihn in die Status-Bar, zusammen mit seinen anderen Meldungen (Grid-
    // Menue, Ctrl+Alt+F/S; Review Woche G04-05). True, wenn Execute ohne
    // Ausnahme lief.
    function RunFindingAction(const A: TFindingAction; Sender: TObject;
      out AFailure: string): Boolean;
    // Fuehrt fuer den Fund der Grid-Zeile die erste Aktion der Art AKind
    // aus der Anbieter-Registry aus, die eine Taste ungesehen ausfuehren
    // darf (TFindingMenuModel.FirstRunnable - dasselbe Modell wie
    // Gluehbirne und Grid-Menue), und meldet in der Status-Bar: ADoneFmt
    // mit ihrer Caption; sonst AMissingFmt mit Caption und Grund der
    // ersten ausgelassenen dieser Art. Liefert True, wenn das Modell
    // ueberhaupt eine Aktion dieser Art hatte (ausgefuehrt oder mit Grund
    // ausgelassen) - False heisst: kein Anbieter bietet diese Art fuer den
    // Fund an, der Aufrufer darf seinen eigenen Weg gehen (Ctrl+Alt+S bei
    // Config-/DFM-Funden, Review 2026-10-14 MAJOR 1). Fehler werfender
    // Anbieter (Model.Errors) kommen als AErrs zurueck (eine Zeile, '' =
    // keine): bei True stehen sie schon mit dem Ergebnis in der Status-Bar,
    // bei False schreibt sie bisher niemand - der Aufrufer haengt sie an
    // seine eigene Meldung (StatusWithErrors), sonst ueberschriebe die sie.
    function RunFirstAction(RowIdx: Integer; AKind: TFindingActionKind;
      const ADoneFmt, AMissingFmt: string; out AErrs: string): Boolean;
    // Ctrl+Alt+F: die erste verfuegbare Hilfe (fakFix) der Registry - mit
    // reDelphix dieselbe wie in der Gluehbirne (Pufferabgleich, ein
    // Undo-Schritt). Status-Bar zeigt Ergebnis oder Grund.
    procedure ApplyQuickFixForRow(RowIdx: Integer);

    // Ctrl+Alt+S: der erste Unterdrueck-Eintrag der Registry (reDelphix:
    // Marker ueber der Zeile, ein vorhandener Marker bekommt die Art dazu).
    // Bietet kein Anbieter einen fuer diesen Fund an (kein Anbieter geladen;
    // Config-/DFM-Funde - reDelphix kennt nur Pascal-Quelltext), schreibt
    // das Plugin selbst: die Marker-Zeile an das Ziel aus
    // TSuppression.MarkerTargetFor (bei .dfm/.lfm der dateiweite Marker in
    // die Unit, .pas bzw. bei .lfm auch .pp) ueber TIDEEditor.InsertLineAbove.
    // Liegt der Marker in einer anderen Datei als der Fund, nennt die
    // Status-Bar sie (wie die EXE).
    procedure ApplySuppressForRow(RowIdx: Integer);
    procedure UpdateHelp(Row: Integer);
    // Sammelt alle Befunde aus FDisplayedFindings die zur gleichen Datei
    // gehoeren und uebergibt sie als komplette Marker-Liste an den
    // GHighlighter (Multi-Marker-Modell). Wird bei Klick/Doppelklick auf
    // einen Befund gerufen.
    procedure HighlightAllFindingsInFile(const AFileName: string);
    class function FixHint(const Finding: TLeakFinding): TFixHint; static;
    function OpenFileAtLine(const AbsPath: string;
                            LineNumber: Integer): TOpenFileMode;
    procedure LoadRecentPaths;
    procedure SaveRecentPath(const APath: string);
  protected
    // IDE-Theme-Abonnement: Refcount-Halter aus TIDETheme.Subscribe.
    // Solange das Interface gehalten wird, ruft TIDETheme bei jedem
    // ChangedTheme-Event RefreshFromIDETheme. Im Destruktor wird das
    // Field auf nil gesetzt; die RAII-Hülle deregistriert sich dann
    // automatisch.
    FThemeSub : IInterface;
    // SetParent override - feuert beim Dock <-> Float-Wechsel oder beim
    // ersten Hosting des Frames. Zwei Verantwortungen:
    //   1. Theme: Float-Wechsel erzeugt ein neues Host-TForm, dessen
    //      Titelzeile noch nicht themed ist. TIDETheme.Apply walked
    //      bis zum TopForm und macht ApplyTheme dort. (Reine IDE-Theme-
    //      Wechsel werden NICHT hier behandelt - das macht der Subscribe.)
    //   2. Layout: postet WM_SCA_REFIT fuer deferred FrameResize (IDE
    //      setzt Bounds NACH SetParent; csLoading kann VCL.Resize-Override
    //      ueberspringen).
    procedure SetParent(AParent: TWinControl); override;
    // Deferred FrameResize nach abgeschlossenem IDE-Dock-Vorgang.
    // SetParent postet WM_SCA_REFIT; zu diesem Zeitpunkt sind Bounds
    // korrekt gesetzt und csLoading ist geloescht.
    procedure WMScaRefit(var Message: TMessage); message WM_SCA_REFIT;
    // Anzeige-Reset nach einem Malfehler (s. WM_SCA_DISPLAY_RESET).
    procedure WMScaDisplayReset(var Message: TMessage); message WM_SCA_DISPLAY_RESET;
    // Zweiter Theme-Trigger neben dem INTAIDEThemingServicesNotifier.
    // Im Docked-Modus propagiert ApplyTheme(TopForm) nicht in den
    // Frame-Subtree (TopForm = IDE-Main, nicht unser Container);
    // VCL feuert aber CM_STYLECHANGED via WndProc-Kette an jeden
    // Control. Wir leiten das an RefreshFromIDETheme weiter.
    procedure CMStyleChanged(var Message: TMessage); message CM_STYLECHANGED;
  public
    FProjectPath : TComboBox;
    FResultGrid  : TStringGrid;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Resize; override;
    // Wendet das aktuelle IDE-Theme auf den Frame an. Wird vom
    // TIDETheme-Subscribe bei jedem Theme-Wechsel gerufen und von
    // SetParent als zusaetzlicher Trigger (Dock/Float-Wechsel). Public,
    // damit auch externer Code einen Theme-Refresh erzwingen kann.
    procedure RefreshFromIDETheme;
    // Liefert die aktuelle Profile-Combo-Auswahl als String, oder leer
    // wenn der Frame keinen Override hat. Der Silent-Mode-Entrypoint
    // ruft das so dass eine im Dock geaenderte Profile-Wahl auch ohne
    // INI-Save fuer Silent-Runs gilt (analog Dock-PrepareAnalysis).
    function CurrentProfileOverride: string;
    // Projekt-Profile (<Ordner>\.sca\profiles.json) des aktiven Projekts
    // bzw. der aktiven Gruppe: gibt dem Katalog die Wurzel und befuellt
    // das Profil-Combo neu, wenn dabei ein Profilname dazukommt oder
    // wegfaellt. Public, weil auch der Silent-Lauf die Wurzel setzt und
    // das Combo sonst den alten Stand zeigte.
    procedure SyncProjectProfiles;
    // Leert das Hauptfenster-Grid samt Kacheln, Combos und Filter.
    // 2026-06-18 (User-Wunsch "die beide Liste sync werden").
    //
    // Public, aber der einzige Aufrufer ist heute ResetAllFindingsClick in
    // dieser Unit. Die Deklaration nannte bis 2026-08-19 einen Cross-Unit-
    // Aufrufer in uIDEFindingsPropertiesForm als Grund fuer public - den
    // gibt es nicht (und uIDEFindingsPropertiesForm ruft nichts hier).
    // Sichtbarkeit bleibt trotzdem public: der Cross-UI-Sync ist der Zweck
    // der Routine, und der Vertrag "leert komplett" ist auf fremde Aufrufer
    // ausgelegt (s. Implementierung).
    procedure ClearAllFindings;
  end;

  TAnalyserDockableForm = class(TInterfacedObject, INTACustomDockableForm)
  private
    FFrame: TAnalyserFrame;
  public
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
    procedure SaveWindowState(Desktop: TCustomIniFile; const Section: string; IsProject: Boolean);
    procedure LoadWindowState(Desktop: TCustomIniFile; const Section: string);
    function GetEditState: TEditState;
    function EditAction(Action: TEditAction): Boolean;
    procedure ViewMenuClick(Sender: TObject);
    // Klickhandler des "Analyse current file (silent)"-Eintrags im
    // View > Static Code Analysis-Submenu.
    // Triggert Silent-Mode: aktuelle Editor-Datei analysieren + Marker
    // direkt setzen, OHNE Dock-Fenster zu oeffnen.
    procedure AnalyseCurrentFromEditorMenuClick(Sender: TObject);
    property Frame: TAnalyserFrame read FFrame;
  end;

var
  GDockableForm: TAnalyserDockableForm;

// Traegt die UI-Elemente DIESER Unit in das Verzeichnis ein - elf Stueck,
// von den SharedUI-Hooks bis zur SCA-Options-Seite, mit SortKeys in der
// am 2026-08-10 GEMESSENEN Anmeldereihenfolge (Messung 0.5). Angemeldet
// wird dadurch noch nichts; das macht RegisterAll beim Aufrufer
// (uIDEExpert.Register), der auch die uebrigen vier Elemente beitraegt.
//
// Ersetzt das fruehere RegisterAnalyserDockableForm, dessen Name nur ein
// Siebtel seiner Arbeit benannte: es war faktisch der versteckte
// Startpunkt der gesamten Plugin-Oberflaeche.
procedure AddUiElements(ARegistry: TUiElementRegistry);
procedure ShowAnalyserDockableForm;

// Not-Aus (A.5): liefert die Enabled-Funktion eines Elements. Sie liest
// [UI] Element.<Name> aus der analyser.ini (Vorgabe: an) - ein Element,
// das die IDE stoert, laesst sich damit ohne Deinstallation stilllegen.
//
// Die Schluesselableitung wohnt getestet in SCA.SharedUI
// (UiElementEnabledKey); das LESEN wohnt hier im Plugin, weil
// TRepoSettings Engine ist und SharedUI die Engine nicht kennen darf
// (Schichtgrenze "Theme-Layering", Doku_05).
//
// Gelesen wird genau EINMAL, wenn RegisterAll den Schalter abfragt -
// beim Paketladen, nie im Zeichenpfad. Ein Umschalten wirkt deshalb erst
// nach IDE-Neustart; das ist fuer einen Not-Aus die richtige Semantik.
//
// ADefault gilt, wenn der Schluessel fehlt: True fuer alle Elemente mit
// Not-Aus; False fuer ein Element, das man erst einschalten muss
// (CompilerMessages, Editorhilfen fuer Compiler-Meldungen Stufe 2).
function UiElementEnabledFromIni(const AName: string;
  ADefault: Boolean = True): TUiElementEnabledFunc;

// Konsistente Titel-Konstruktion fuer alle UI-Stellen (Hover-Overlay,
// Plugin-Frame-Grid, Properties-Panel, IDE-Messages-View): kombiniert
// F.MissingVar (oft nur ein Identifier wie "test"; feste Saetze in der
// UI-Sprache, F.DisplayMessage) mit der Rule-
// Beschreibung zu einer selbst-erklaerenden Zeile. Heuristik:
//   * MissingVar leer -> nur DescText
//   * MissingVar ist ausgeschriebener Satz (mit Whitespace) -> unveraendert
//   * MissingVar = Identifier-only + DescText nicht-leer + Identifier
//     nicht bereits in DescText enthalten
//                       -> "<MissingVar>: <DescText>"
// Quellen fuer DescText: FixHint.Description, sonst RuleCatalog.Short-
// /FullDescription, als letzter Notnagel KindName.
function BuildFindingTitle(F: TLeakFinding;
  out ADescText: string): string;

// Silent-Single-File-Scan. Vom Properties-Wrapper genutzt um beim Tab-Wechsel
// die aktive Datei automatisch zu re-analysieren. ACenterOnFirstFinding=False
// unterdrueckt das Editor-Auto-Scroll auf den ersten Befund (sonst springt
// der Editor bei jedem Tab-Wechsel unerwartet zur Line des ersten Findings).
function RunSilentAnalysisForFile(const AFileName: string;
  ACenterOnFirstFinding: Boolean = True): Boolean;

implementation

uses
  uIDEFindingsPropertiesForm,   // Cross-UI-Sync (GFindingsPropsForm.ResetAllStateForSync)
  uCrashDiag,                   // EStackExhausted - nie verschlucken
  uHintTextLayout,              // FormatRelatedLines - geteilt mit dem Nur-Text-Hint
  uAppTheme,                    // ApplyTitleBarTheme - Titelzeile des Profil-Fensters
  uSuppression,                 // MarkerTargetFor - Marker-Host und -Zeile (bei .dfm/.lfm die .pas/.pp)
  uProfileViewer,               // ShowProfileViewer - Hamburger-Item
  // Nur hier gebraucht (Review nach Bereichen 2026-10-10, Nit 42):
  uFindingActionMenu,           // das eine Menue-Modell zu den Aktionen (Stufe C), FirstRunnable
  uIDECompilerMessages,         // CompilerMessagesAtEditorLine (Kontextmenue, eigener Kanal E3)
  uEditorContextModel,          // Editor-Kontextmenue mit Code-Aktionen ohne Fund (Charge B, V2)
  uIDEFindingActionMenu,        // Modell -> TMenuItems
  uIDEFindingBulb,              // Gluehbirne an der Caret-Zeile (Element EditorBulb)
  uFindingSourcePick,           // PickFindingSource - Dock oder Silent-Kopien je Datei
  uEditorFindingStore,          // TEditorFindingStore - die Silent-Kopien je Datei
  uProjectFileNav,              // IsProjectFileFinding/IsProjectScanTarget - SCA209-217
  uPathNormalize;               // NormalizePathForKey - Pfade wie der Highlighter

// noinspection-file BeginEndRequired, BooleanParam, ClassPerFile, ConsecutiveSection, EmptyExcept, ExceptOnException, GodClass, GroupedDeclaration, IfElseBegin, LargeClass, LongMethod, NestedRoutine, NestedTry, PublicField, PublicMemberWithoutDoc, RedundantJump, StringConcatInLoop, TooLongLine, UnsortedUses, UnusedPublicMember, UnusedRoutine
// Plugin-Form: catch-all an Action-Click-Handlern (Resize, ItemPaint etc.).
// GodClass/LargeClass: dockable Plugin-Form sammelt alle UI-Events,
// VCL-Action-Owner-Pattern erlaubt keine sinnvolle Dekomposition.

{$R *.dfm}

type
  // Access-Class zum Setzen protected-deklarierter Properties (TControl.OnClick).
  // Lokal in der Unit gehalten - kein public API. Standard-VCL-Pattern.
  TControlAccess = class(TControl);

var
  // Zaehler fuer den Stand der Fundquellen des Editors (Dock-Befuellung,
  // Watch-Lauf, Silent-Kopien): FindingsAtEditorLine nimmt je Datei die
  // juengere (Review reDelphiX nach Bereichen 2026-10-10, Minor 19).
  GFindingsGeneration : UInt64 = 0;

function NextFindingsGeneration: UInt64;
begin
  Inc(GFindingsGeneration);
  Result := GFindingsGeneration;
end;

// ([Baseline] File= loest seit 2026-10-14 TBaseline.ResolveConfigured auf -
// eine Regel fuer Dock, Silent-Lauf, EXE und CLI statt vier Kopien.)

function ActiveIdeProjOrGroupFile: string;
// Aktives Projekt (bevorzugt) bzw. aktive Gruppe der IDE via ToolsAPI -
// Basis der .sca-Baseline-Aufloesung (Konzept par.3) fuer Dock UND
// Silent-Mode. '' wenn keine Projektgruppe geladen ist.
var
  ModSvc : IOTAModuleServices;
  PG     : IOTAProjectGroup;
begin
  Result := '';
  if not Supports(BorlandIDEServices, IOTAModuleServices, ModSvc) then Exit;
  PG := ModSvc.MainProjectGroup;
  if PG = nil then Exit;
  if Assigned(PG.ActiveProject) and (PG.ActiveProject.FileName <> '') then
    Result := PG.ActiveProject.FileName
  else if PG.FileName <> '' then
    Result := PG.FileName;
end;

const
  // ---- 3-Stufen-Responsive-Layout (96-DPI-logisch, via ScaleW skaliert) -
  //
  // Stufe 1 (NARROW, < BREAKPOINT_MEDIUM = 500):
  //   Nur die 4 essential Stats-Tiles (Errors/Warnings/Hints/Quality).
  //   Filter-Labels weg. Settings/Ignore/Cancel/Branch-Changes alle hidden -
  //   User muss das Fenster aufweiten um diese Aktionen zu erreichen.
  //
  // Stufe 2 (MEDIUM, >= 500 .. < BREAKPOINT_FULL = 850):
  //   Komplette Tile-Reihe (alle 9 Tiles) sichtbar. Filter-/Type-Labels
  //   sichtbar. Settings/Ignore/Cancel/Export/Branch-Changes bleiben
  //   hidden. Tile-Reihe braucht abhaengig von TILE_W in uIDEStatsTiles
  //   entsprechend Platz; ueberzaehlige werden vom alLeft-Layout ggf.
  //   beschnitten (akzeptabel).
  //
  // Stufe 3 (FULL, >= BREAKPOINT_FULL = 850):
  //   Volle UI: alle 9 Tiles + komplette Toolbar (alle Aktionen direkt
  //   erreichbar). Branch-Changes sichtbar.
  //
  // BREAKPOINT_MEDIUM dient gleichzeitig als FLOAT_MIN_WIDTH: das floated
  // Fenster wird via Constraints.MinWidth auf 500 px begrenzt - schmaler
  // ergibt im Float-Mode visuell keinen Sinn (zu wenig fuer einen Toolbar).
  BREAKPOINT_MEDIUM = 500;
  BREAKPOINT_FULL   = 850;
  // Backward-compat-Alias: alter Code referenziert BREAKPOINT_DOCKED.
  // Semantisch = BREAKPOINT_FULL (oberhalb keine docked-style Elemente).
  BREAKPOINT_DOCKED = BREAKPOINT_FULL;
  // Floated-Form Mindestbreite (= MEDIUM-Schwelle): unter 500 px ergibt
  // floated keinen Sinn (Stufe-1-Layout ist nur fuer enge Docks gedacht).
  FLOAT_MIN_WIDTH   = BREAKPOINT_MEDIUM;

  // ---- Toolbar-Layout (alle Werte werden via ScaleW DPI-skaliert) -------
  // Strategie: Control-Hoehe wird zur Laufzeit aus Self.Font abgeleitet
  // (TToolbarSizing.HeightForFont) - so passt sich die Toolbar automatisch
  // an Font-Size-Aenderungen an (8pt -> 22 px, 9pt -> 23 px, 10pt -> 24 px).
  // Panel-Hoehe = Ctrl-Hoehe + 2*Padding; lokale Variable im Constructor
  // verteilt diese beiden Werte (UnifCtrlH, ToolbarRowH) an die Panel-Setup-
  // und TToolbarSizing.Apply-Aufrufstellen.
  TB_PADDING_LR      = 6;      // Padding links/rechts in Toolbar-Panels
  TB_PADDING_TB      = 1;      // Padding oben/unten in Toolbar-Panels
  TB_SPACER_WIDTH    = 8;      // Trennabstand zwischen Bereichen
  TB_CANCEL_MARGIN   = 12;     // Margin links vom Cancel-Button (visuell vom Edit absetzen)

  // ---- Button-Widths ----------------------------------------------------
  // Captions passen mit Segoe UI 8pt + ~4-6 px Innenpadding. Im NARROW/MEDIUM
  // ist ein Teil ueber FResponsive ausgeblendet - siehe RegisterCtrl-Block.
  BTN_W_ICON         = 32;     // Icon-only (Browse "...", Branch-Changes ⎇)
  BTN_W_SHORT        = 56;     // "Ignore..."
  BTN_W_MED_SHORT    = 64;     // "Settings..."
  BTN_W_MED          = 68;     // "Cancel", "Export"
  BTN_W_MED_LONG     = 48;     // "📄 File"
  BTN_W_LONG         = 71;     // "▶ Analyse" (de "▶ Analysieren" braucht +7)

  // ---- Label-Widths -----------------------------------------------------
  LBL_W_PATH         = 78;     // "Path:" (AutoSize, Wert nur als Fallback)
  LBL_W_FILTER       = 87;     // "Severity:" (de "Schweregrad:" braucht +11)
  LBL_W_TYPE         = 36;     // "Type:"
  LBL_W_PROFILE      = 48;     // "Profile:"
  LBL_PAD_LEFT       = 2;      // Abstand "Profile:"/"Severity:" zum Control davor (Margins.Left)

  // ---- Combo-Widths (innerhalb der Sub-Panel-Container) -----------------
  // Severity-Combo: 200 px statt 160, damit die laengsten deutschen Labels
  // ("Master-Detail nicht verknuepft", "Ungenutztes oeffentliches Member",
  // "Datumsformat-Einstellungen") im geschlossenen Zustand ohne Ellipse
  // sichtbar sind. Der Sub-Panel-Container (FPanelSev) skaliert ueber
  // LBL_W_FILTER + CMB_W_FILTER automatisch mit.
  CMB_W_FILTER       = 200;    // Severity-Combo
  CMB_W_TYPE         = 130;    // Type-Combo
  CMB_W_PROFILE      = 110;    // Profile-Combo (ide-fast, default, strict)

  // ---- Stats-Panel ------------------------------------------------------
  STATS_PANEL_HEIGHT = 53;     // 1 Tile-Reihe (TopRow 20 + Caption 12 + Padding); +8 px Hoehe fuer Glyph-Atem
  STATS_PADDING      = 4;

  // ---- Misc -------------------------------------------------------------
  PROGRESS_HEIGHT    = 14;
  GRID_MIN_HEIGHT    = 120;
  GRID_MIN_WIDTH     = 300;
  // Gespeicherte Spaltenbreiten des Haupt-Grids - reiner Sitzungszustand
  // wie [FindingsPropertiesPanel] GridColWidths (tools/config_doc_gate.py,
  // NUR_ZUSTAND). Eigene Sektion: das Panel hat andere Vorgaben.
  GRID_INI_SECTION    = 'AnalyserGrid';
  GRID_INI_KEY_WIDTHS = 'GridColWidths';
  // Floated: SearchEdit hat genug Platz, MinWidth grosszuegig.
  // Docked: nur SearchEdit + Profile + Filter-Combos sichtbar -
  // SearchEdit darf weiter schrumpfen damit auch 300-px-Docks passen.
  SEARCH_MIN_WIDTH_FLOATED = 120;
  SEARCH_MIN_WIDTH_DOCKED  =  60;

// MAX_RECENT lebt in uRecentPaths (DEFAULT_MAX_RECENT = 3); konsistent
// zwischen IDE und Standalone, kein Drift mehr.
// Severity- und Akzentfarben sind in uAnalyserPalette zentral definiert
// und werden ueber uAnalyserTheme.SeverityBg / SeverityAccent (mit
// TFindingSeverity-Enum) abgerufen.

// Sentinel fuer Frame-Lifecycle-Races (GLiveAnalyserFrame, uIDELifecycle):
// globaler Pointer auf den aktuell lebenden Frame; Constructor setzt ihn
// auf Self, Destructor auf nil. Async-Callbacks pruefen ihn VOR jedem
// Field-Zugriff (reiner Pointer-Vergleich, kein Deref - safe auch bei
// dangling Self).
//
// SEIT PLUGIN-AUDIT STUFE 3 nutzt der TAnalyseRunner ihn NICHT mehr:
// der Bulk-Scan laeuft im Worker-Thread, der Runner detacht den Worker
// in seinem Destructor (siehe uIDEAnalyseRunner-Header). Verbleibende
// Sentinel-Nutzer sind die Frame-eigenen Async-Eintrittspunkte
// (StatusMode/StatusProgress/Watch-Callbacks) - deren Abloesung kommt
// mit dem Single-Worker-Slot fuer Silent/Watch (Audit Stufe 2).

// Einfacher Verlauf von AFrom (oben) nach ATo (unten)
procedure GradientFillRect(Canvas: TCanvas; R: TRect; AFrom, ATo: TColor;
  Vertical: Boolean);
var
  tv: array[0..1] of TRIVERTEX;
  gr: GRADIENT_RECT;
begin
  tv[0].x     := R.Left;
  tv[0].y     := R.Top;
  tv[0].Red   := GetRValue(ColorToRGB(AFrom)) shl 8;
  tv[0].Green := GetGValue(ColorToRGB(AFrom)) shl 8;
  tv[0].Blue  := GetBValue(ColorToRGB(AFrom)) shl 8;
  tv[0].Alpha := 0;
  tv[1].x     := R.Right;
  tv[1].y     := R.Bottom;
  tv[1].Red   := GetRValue(ColorToRGB(ATo)) shl 8;
  tv[1].Green := GetGValue(ColorToRGB(ATo)) shl 8;
  tv[1].Blue  := GetBValue(ColorToRGB(ATo)) shl 8;
  tv[1].Alpha := 0;
  gr.UpperLeft  := 0;
  gr.LowerRight := 1;
  if Vertical then
    GradientFill(Canvas.Handle, @tv, 2, @gr, 1, GRADIENT_FILL_RECT_V)
  else
    GradientFill(Canvas.Handle, @tv, 2, @gr, 1, GRADIENT_FILL_RECT_H);
end;

function RelatedLinesHint(const ARelated: string): string;
// Die weiteren Fundstellen als eigene Zeile unter der Beschreibung des
// Fenster-Overlays. Formatiert wird in uHintTextLayout - dieselbe Regel,
// die der Nur-Text-Hint benutzt (bis zu HINT_MAX_SITES Nummern, danach
// eine Ellipse); zwei Kopien wuerden sonst auseinanderlaufen.
//
// NUR fuer den Hint-Text (TFindingMarkEntry.Desc), NICHT fuer den Titel:
// BuildFindingTitle setzt seinen Rueckgabewert aus ADescText zusammen,
// und der Titel geht einzeilig ins IDE-Meldungsfenster, in die
// Grid-Zelle und in ein Label ohne WordWrap - ein Zeilenumbruch dort
// erscheint als Kaestchen und stuende zusaetzlich doppelt im Hint.
var
  Zeilen : string;
begin
  Result := '';
  Zeilen := FormatRelatedLines(ARelated);
  if Zeilen <> '' then
  begin
    Result := sLineBreak + Zeilen;
  end;
end;

function BuildFindingTitle(F: TLeakFinding; out ADescText: string): string;
var
  FH          : TFixHint;
  Meta        : TRuleMeta;
  TitleS      : string;
  ColonHead   : string;
  ColonTail   : string;
  P           : Integer;
  LowerDesc   : string;
  LowerTitle  : string;
begin
  ADescText := '';
  Result    := '';
  if not Assigned(F) then Exit;

  FH := TFixHintResolver.FixHint(F);
  ADescText := FH.Description;
  if ADescText = '' then
  begin
    // Anzeige-Publikum -> lokalisiert (Overlay; englischer Rueckfall).
    Meta := TRuleCatalog.GetRule(F.Kind, CurrentLanguage);
    if Meta.ShortDescription <> '' then
      ADescText := Meta.ShortDescription
    else if Meta.FullDescription <> '' then
      ADescText := Meta.FullDescription
    else
      ADescText := KindName(F.Kind);
  end;

  // Anzeige-Publikum -> DisplayMessage: feste Meldungen in der UI-Sprache
  // (Nico-Entscheid 2026-11-05), sonst unveraendert. Das Rohfeld bleibt
  // englisch, weil es in Baseline-Fingerprint und SARIF-Hash steht.
  TitleS := Trim(F.DisplayMessage);
  if TitleS = '' then
  begin
    Result := ADescText;
    Exit;
  end;
  if ADescText = '' then
  begin
    Result := TitleS;
    Exit;
  end;

  // Manche Detektoren liefern MissingVar bereits als "<Rule-Header>:
  // <Identifier>" (z.B. "Debug output: writeln") - Naives Anhaengen der
  // DescText ergaebe "Debug output: writeln: Debug output left in
  // production code", also der Rule-Header doppelt. Wenn der Teil vor
  // dem ersten ':' in der DescText vorkommt, ist es der Rule-Header -
  // wir reduzieren auf den Identifier nach dem Doppelpunkt.
  P := Pos(':', TitleS);
  if P > 1 then
  begin
    ColonHead := Trim(Copy(TitleS, 1, P - 1));
    ColonTail := Trim(Copy(TitleS, P + 1, MaxInt));
    if (ColonHead <> '') and (ColonTail <> '') and
       (Pos(LowerCase(ColonHead), LowerCase(ADescText)) > 0) then
      TitleS := ColonTail;
  end;

  LowerTitle := LowerCase(TitleS);
  LowerDesc  := LowerCase(ADescText);

  // DescText ist bereits in TitleS enthalten -> kein erneutes Anhaengen.
  if Pos(LowerDesc, LowerTitle) > 0 then
    Exit(TitleS);

  // TitleS ist eine Substring der DescText -> DescText ist die
  // ausfuehrlichere Variante, also lieber die nehmen.
  if Pos(LowerTitle, LowerDesc) > 0 then
    Exit(ADescText);

  // Sonst Identifier + ': ' + Description kombinieren (z.B.
  // "test: Object created but never freed (memory leak)" oder
  // "writeln: Debug output left in production code").
  Result := TitleS + ': ' + ADescText;
end;

function GetIniPath: string;
begin
  Result := IncludeTrailingPathDelimiter(
    GetEnvironmentVariable('APPDATA')) +
    'StaticCodeAnalyser\recent.ini';
end;

// Backward-compat-Wrapper - liefert das aktive IDE-Projekt-Verzeichnis.
// Logik liegt jetzt in uIDEEditorIntegration.TIDEEditor (saubere
// Supports-Casts statt as-Cast der bei nil-Service AV werfen wuerde).
function GetCurrentIDEProjectDir: string;
begin
  Result := TIDEEditor.GetCurrentProjectDir;
end;

{ TIDEAnalyserForm }

constructor TAnalyserFrame.Create(AOwner: TComponent);
var
  PanelPath: TPanel;
  // Theming-Service-Vars werden in FrameCreated genutzt; hier nur Default fuer
  // den Notifier-Index setzen, damit Destroy nicht versucht, einen ungueltigen
  // Index abzumelden falls der Service nie verfuegbar war.
  LblPath: TLabel;
  BtnAnalyse: TButton;
  // Aus Font abgeleitete Hoehen, einmalig nach Font-Setup berechnet:
  //   UnifCtrlH   - Soll-Hoehe fuer alle Toolbar-Controls (Button/Edit/Combo)
  //   ToolbarRowH - Panel-Hoehe = UnifCtrlH + 2*TB_PADDING_TB
  UnifCtrlH, ToolbarRowH: Integer;
begin
  inherited Create(AOwner);
  // Lifecycle-Sentinel registrieren: ab jetzt darf der Worker-Callback
  // auf Self-Felder zugreifen (siehe GLiveAnalyserFrame oben).
  GLiveAnalyserFrame := Pointer(Self);

  // Settings VOR dem ersten _()-UI-Aufruf laden, damit die UI-Sprache aus
  // analyser.ini [UI]/Language gleich beim ersten Caption-Build gilt.
  // Bei Fehlern: Fallback auf 'de' aus dem Default-Constructor.
  FRepoSettings := TRepoSettings.Create;
  try FRepoSettings.Load; except end;
  SetLanguage(FRepoSettings.Language);
  // Custom-LeakyClasses + Excludes + AutoDiscover-Flag durchreichen
  try
    FRepoSettings.RegisterToLeakyClasses;
    AutoDiscoverCustomClasses := FRepoSettings.AutoDiscoverClasses;
  except end;

  // IDE-Theme: Subscribe registriert RefreshFromIDETheme als Callback
  // beim zentralen TIDETheme-Singleton. Der initiale Apply-Call kommt
  // erst in TAnalyserDockableForm.FrameCreated, sobald BorlandIDEServices
  // verfuegbar ist und der Frame ein Parent hat. FThemeSub haelt den
  // Refcount; im Destruktor reicht FThemeSub := nil; um die Subscription
  // aufzuloesen.
  FThemeSub := TIDETheme.Subscribe(RefreshFromIDETheme);

  // Frame folgt dem aktiven IDE-Theme. IDE_BG_CHROME = clBtnFace, vom
  // VCL-Style remapped auf das aktive Theme (hell/dunkel/Custom).
  Color := IDE_BG_CHROME;
  TIDEToolbar.ApplySegoeUI(Self);
  // DoubleBuffered: reduziert Flicker bei Resize, Theme-Switch und
  // Stats-Tile-Updates. Die VCL malt erst in ein Off-Screen-Bitmap
  // und blittet einmal — kein Zwischenzustand sichtbar.
  DoubleBuffered := True;

  // Toolbar-Hoehen aus Font ableiten. Font.Height ist negativ in Pixel und
  // bereits DPI-aware (=  -PointSize * CurrentPPI / 72) - kein extra ScaleW.
  // ToolbarRowH = UnifCtrlH + 2*Padding (mit ScaleW da TB_PADDING_TB
  // ein 96-DPI-logischer Wert ist).
  UnifCtrlH   := TToolbarSizing.HeightForFont(Font);
  ToolbarRowH := UnifCtrlH + 2 * ScaleW(TB_PADDING_TB);
  // Default-Groesse: muss alle Top-Panels + Help-Panel + 120 px Grid +
  // Statusbar aufnehmen. Status 22 + Stats 45 + 3*Toolbar 24 + Help 120 +
  // Splitter 4 + Grid 120 = ~383 minimum. Mit Reserve auf 470/500.
  Height                  := 500;
  Constraints.MinHeight   := 470;
  // Floated-Mindestbreite: unter 500 px ergibt der Toolbar visuell keinen
  // Sinn (auch der MEDIUM-Tier des Responsive-Layouts startet bei 500 px).
  // Die Constraint wird in TAnalyserDockableForm.FrameCreated zusaetzlich
  // auf das Host-Form propagiert, damit der IDE-Floating-Container die
  // Mindestbreite ebenfalls respektiert.
  Constraints.MinWidth    := ScaleW(FLOAT_MIN_WIDTH);
  FFileIndex         := TFindingFileIndex.Create;
  FAllFindings       := TObjectList<TLeakFinding>.Create(True);
  FFileGens          := TDictionary<string, UInt64>.Create;
  FDisplayedFindings := TList<TLeakFinding>.Create;
  FBaselineSet       := TBaselineSet.Create;
  // Ignore-Liste laden / Default-Datei anlegen falls nicht vorhanden
  FIgnoreList        := TIgnoreList.Create;
  try FIgnoreList.LoadDefault; except end;
  // FRepoSettings wurde bereits oben (vor SetLanguage) initialisiert.
  FFilterMode        := fmAll;
  // Default-Sort: Severity-Spalte (5) aufsteigend - Fehler oben, Hinweise unten.
  FSortColumn        := 5;
  FSortDescending    := False;

  // ---- Statusleiste mit 3 Panels (Findings / Progress / Mode) ----
  // Setup + Push-Methoden in uIDEStatusBar.TAnalyserStatusBar gekapselt.
  FStatusBar := TAnalyserStatusBar.Create(Self, Self);
  FStatusBar.Mode(_('Ready.'));

  // ---- Fortschrittsbalken (nur waehrend Analyse sichtbar) -----------------
  // Liegt zwischen Top-Panels und Statusbar - alBottom oberhalb der Statusbar.
  FProgressBar := TProgressBar.Create(Self);
  FProgressBar.Parent  := Self;
  FProgressBar.Align   := alBottom;
  FProgressBar.Height  := ScaleW(PROGRESS_HEIGHT);
  FProgressBar.Min     := 0;
  FProgressBar.Max     := 100;
  FProgressBar.Smooth  := True;
  // Immer sichtbar, damit das Grid bei Start/Ende der Analyse nicht
  // springt. Im Idle-Zustand bleibt der Balken einfach leer (Pos 0).
  FProgressBar.Visible := True;

  // alTop-Panels werden in Sicht-Reihenfolge erzeugt (FPanelStats zuerst →
  // oben, dann PanelPath, PanelSearch). VCL dockt alTop in
  // genau dieser Reihenfolge an den oberen Rand. Die Tiles selbst werden
  // erst nach WireResponsiveLayout via BuildStatsTiles eingehaengt (Tiles
  // registrieren sich beim FResponsive-Controller, der bis dahin nicht
  // existiert).
  FPanelStats := TPanel.Create(Self);
  FPanelStats.Parent      := Self;
  FPanelStats.Align       := alTop;
  FPanelStats.Height      := ScaleW(STATS_PANEL_HEIGHT);
  FPanelStats.BevelOuter  := bvNone;
  // Color + ParentBackground (Default=True) reichen — VCL-Style malt
  // den themed Chrome-Hintergrund. Frueher war ParentBackground:=False
  // explizit, das war ein Rest aus der Pre-Theme-Ära und macht keinen
  // visuellen Unterschied mehr.
  FPanelStats.Color       := IDE_BG_CHROME;
  FPanelStats.Padding.SetBounds(ScaleW(STATS_PADDING), ScaleW(STATS_PADDING),
                                ScaleW(STATS_PADDING), ScaleW(STATS_PADDING));

  // ---- Zeile: Projektpfad ----
  // Outer-Row via Helper. Right padding=0 sitzt im Helper drin, damit
  // alRight-Buttons (Browse "...") buendig am rechten Panel-Rand sitzen.
  PanelPath := TIDEToolbar.CreateRow(Self, Self, ToolbarRowH,
    ScaleW(TB_PADDING_LR), ScaleW(TB_PADDING_TB));
  FPanelPath := PanelPath;

  LblPath := TIDEToolbar.AddLabel(Self, PanelPath, _('Path:'),
    ScaleW(LBL_W_PATH));
  // AddLabel setzt AutoSize:=False mit fixer Width fuer konsistente
  // Toolbar-Optik. Fuer LblPath bewusst auf AutoSize=True umstellen:
  // "Path:"/"Pfad:" ist kurz, das alClient-Combo daneben bekommt den
  // gewonnenen Platz.
  LblPath.AutoSize := True;

  FBtnBrowse := TIDEToolbar.AddButton(Self, PanelPath, '...',
    ScaleW(BTN_W_ICON), alRight, BrowseClick);

  // FBtnIgnore + FBtnRepo (Ignore-Liste / Settings) sind aus der Toolbar
  // raus - nur noch ueber Hamburger-Menu erreichbar.

  FProjectPath := TComboBox.Create(Self);
  FProjectPath.Parent := PanelPath;
  FProjectPath.Align  := alClient;
  FProjectPath.Style  := csDropDown;
  TIDEToolbar.ApplySegoeUI(FProjectPath);

  // (Filter-Reihe entfernt — Severity- und Type-Combo sind in PanelSearch
  // gewandert, neben dem Profile-Combo. Damit eine Toolbar-Reihe weniger.)

  // UsesCheck und IncludeTests werden jetzt aus analyser.ini [Detectors]
  // gelesen - keine Checkboxen mehr in der Toolbar (siehe FRepoSettings).

  // ---- Zeile: Severity-Filter + Type-Filter ----
  // Eigene alTop-Toolbar-Reihe fuer die zwei Filter-Sub-Panels.
  // Sub-Panel-Wrapper (FPanelSev/FPanelType) noetig wegen VCL-Quirk:
  // TLabel (TGraphicControl) und TComboBox (TWinControl) werden auf
  // einem gemeinsamen alLeft-Parent in unterschiedlichen Align-Passes
  // positioniert. Im Sub-Panel haben sie einen exklusiven Container
  // und sitzen strikt von links nach rechts.
  var PanelFilters := TIDEToolbar.CreateRow(Self, Self, ToolbarRowH,
    ScaleW(TB_PADDING_LR), ScaleW(TB_PADDING_TB));
  FPanelFilters := PanelFilters;

  // Severity-Filter (filtert bereits erzeugte Befunde).
  FFilterCombo := TIDEToolbar.CreateLabelCombo(Self, PanelFilters,
    _('Severity:'), ScaleW(LBL_W_FILTER), ScaleW(CMB_W_FILTER), FLblFilter);
  // Aufgeklappte Liste doppelt so hoch wie der VCL-Default (8): die Combo
  // traegt seit den generierten Einzel-Detektor-Sektionen eine LANGE,
  // severity-gruppierte Liste - 8 sichtbare Zeilen hiessen Dauer-Scrollen.
  // Pendant in der Standalone-App: uMainForm.dfm/SeverityFilterCombo
  // (User-Anforderung 2026-07-29).
  FFilterCombo.DropDownCount := 16;
  FFilterCombo.OnChange := FilterChange;
  FPanelSev := FFilterCombo.Parent as TPanel;
  // Linker Rand wie beim Profil-Label; der Sub-Container waechst mit.
  FLblFilter.AlignWithMargins := True;
  FLblFilter.Margins.SetBounds(ScaleW(LBL_PAD_LEFT), 0, 0, 0);
  FPanelSev.Width := ScaleW(LBL_PAD_LEFT + LBL_W_FILTER + CMB_W_FILTER);
  PopulateFilterCombo;

  // Type-Filter (Sonar-Kategorie).
  FTypeCombo := TIDEToolbar.CreateLabelCombo(Self, PanelFilters,
    _('Type:'), ScaleW(LBL_W_TYPE), ScaleW(CMB_W_TYPE), FLblType);
  FTypeCombo.OnChange := TypeFilterChange;
  FPanelType := FTypeCombo.Parent as TPanel;
  PopulateTypeCombo;
  FTypeFilter := tfAll;

  // Snapshot der initial-populierten Combo-Items - RebuildFilterCombos
  // reduziert daraus pro Scan auf Eintraege mit > 0 Treffern.
  SnapshotFilterItems;

  // ---- Zeile: Aktionen + Profile + Suche + Export ----
  // Wie PanelPath: Right-Padding=0 ist im Helper, damit der rechte
  // Cancel/Export-Block buendig am Panel-Rand sitzt.
  var PanelSearch := TIDEToolbar.CreateRow(Self, Self, ToolbarRowH,
    ScaleW(TB_PADDING_LR), ScaleW(TB_PADDING_TB));
  // Left-Padding fuer DIESE Row auf 0: BtnAnalyse soll buendig an der
  // linken Frame-Kante sitzen (kein Einrueck-Gap wie bei Path-/Filter-Row).
  PanelSearch.Padding.Left := 0;
  FPanelSearch := PanelSearch;

  // Action-Buttons links - "▶ Analyse" zuerst (links), dann "📄 File"
  BtnAnalyse := TIDEToolbar.AddButton(Self, PanelSearch, _('▶ Analyse'),
    ScaleW(BTN_W_LONG), alLeft, AnalyseClick);
  FBtnAnalyse := BtnAnalyse;

  FBtnAnalyseCurrent := TIDEToolbar.AddButton(Self, PanelSearch, _('📄 File'),
    ScaleW(BTN_W_MED_LONG), alLeft, AnalyseCurrentFileClick);

  // 2026-06-19 (User-Wunsch): ⊘-Button zwischen File-Knopf und Profile-
  // Combo. Funktion = Op-1 'Clear all markers' (siehe ClearAllMarksClick).
  // Quadratisch, U+2298 CIRCLED DIVISION SLASH konsistent mit dem
  // ⊘-Button im Properties-Panel-File-Form.
  FBtnClearMarksToolbar := TIDEToolbar.AddButton(Self, PanelSearch, #$2298,
    ScaleW(BTN_W_ICON), alLeft, ClearAllMarksClick,
    _('Clear all editor markers in all files (grids stay)'));

  // Profile (rule-set scope): steuert welches Rule-Set die NAECHSTE
  // Analyse benutzt (ide-fast / default / strict / ...). Items kommen
  // aus rules/sca-rules.json (TRuleCatalog.ProfileNames); Default-
  // Selektion = FRepoSettings.IdeProfile. Die Auswahl wird nach
  // [Rules] IdeProfile PERSISTIERT (ProfileChange) und wirkt beim
  // naechsten Analyse-Klick als expliziter Override in SetupForRun.
  FProfileCombo := TIDEToolbar.CreateLabelCombo(Self, PanelSearch,
    _('Profile:'), ScaleW(LBL_W_PROFILE), ScaleW(CMB_W_PROFILE), FLblProfile);
  FProfileCombo.OnChange := ProfileChange;
  FProfileCombo.Hint     := _('Rule-set profile (ide-fast / default / strict). ' +
                              'Takes effect at the next analysis run.');
  FProfileCombo.ShowHint := True;
  FPanelProfile := FProfileCombo.Parent as TPanel;
  // Das Label klebte am ⊘-Knopf: linker Rand ueber Margins, der Sub-
  // Container waechst um denselben Betrag (Combo bleibt gleich breit).
  FLblProfile.AlignWithMargins := True;
  FLblProfile.Margins.SetBounds(ScaleW(LBL_PAD_LEFT), 0, 0, 0);
  FPanelProfile.Width := ScaleW(LBL_PAD_LEFT + LBL_W_PROFILE + CMB_W_PROFILE);
  PopulateProfileCombo;

  // FBtnAnalyseChanged + FBtnCancel + FBtnExport sind aus der Toolbar raus -
  // ihre Aktionen sind ausschliesslich im Hamburger-Menu (unten).

  // Hamburger-Button am rechten Rand - IMMER sichtbar, das ist der
  // einzige Zugang zu Branch-Changes / Cancel / Export / Settings / Ignore.
  // Caption #$2630 = "Trigram for Heaven" (Hamburger-Glyph).
  FBtnHamburger := TIDEToolbar.AddButton(Self, PanelSearch, #$2630,
    ScaleW(BTN_W_ICON), alRight, HamburgerClick,
    _('Actions menu: Branch-Changes, Cancel, Export, Settings, Ignore'));

  // Export-Menu (PopupMenu-Objekt) wird trotzdem gebraucht - Hamburger-
  // Item "Export..." ruft FExportMenu.PopupAt() auf.
  FExportMenu := TFindingExportMenu.Create(Self,
    FAllFindings, FDisplayedFindings, GetResultGrid,
    StatusMode, GetCurrentBaseDir);

  // Analyse-Busy-Controller. ABtnCancel=nil (Cancel ist Menu-Item, kein
  // Button), Run-Buttons-Liste enthaelt nur die immer-sichtbaren beiden.
  FAnalyseProgress := TAnalyseProgressController.Create(Self,
    FProgressBar, nil,
    [FBtnAnalyse, FBtnAnalyseCurrent]);

  // Analyse-Runner: kapselt RunAll/RunCurrent/RunChanged (asynchron im
  // Worker-Thread seit Plugin-Audit Stufe 3 - kein Frame-Pointer-Sentinel
  // mehr noetig, der Runner detacht den Worker in seinem Destructor).
  // FinishAnalysis feuert via OnRunDone nach JEDEM Lauf-Ende.
  FAnalyseRunner := TAnalyseRunner.Create(Self,
    FAnalyseProgress, FRepoSettings, FIgnoreList, FProgressBar,
    StatusMode, StatusProgress, PopulateFindings, FinishAnalysis,
    DiscardResultsAfterAbort, StatusAbort);

  // Sucheingabe fuellt den Rest in der Mitte. MinWidth verhindert Kollaps
  // bei sehr schmal gedocktem Frame - sonst frisst Search-Edit als
  // alClient zwischen den alLeft/alRight-Buttons gerne 0 px.
  // MinWidth wird per AdjustSearchMinWidth dynamisch gesetzt (docked vs
  // floated); hier nur den Floated-Default als sichere Initial-Annahme.
  FSearchEdit := TEdit.Create(Self);
  FSearchEdit.Parent := PanelSearch;
  FSearchEdit.Align  := alClient;
  FSearchEdit.Constraints.MinWidth := ScaleW(SEARCH_MIN_WIDTH_FLOATED);
  // MaxWidth=150: Search-Edit soll nicht ueber die gewuenschte Breite
  // hinaus stretchen, alClient cappt dann den Stretch.
  FSearchEdit.Constraints.MaxWidth := ScaleW(150);
  FSearchEdit.TextHint := _('Filter file / method / finding...');
  FSearchEdit.OnChange := SearchChange;
  TIDEToolbar.ApplySegoeUI(FSearchEdit);

  // Einheitliche Toolbar-Hoehe + Icon-Button-Constraints. Details siehe
  // ApplyToolbarSizing weiter unten.
  ApplyToolbarSizing(UnifCtrlH);

  // Responsive-Layout: 3-Stufen-Controller + Sichtbarkeitstabelle.
  // WireResponsiveLayout legt FResponsive an, registriert die Controls
  // und setzt den AfterApply-Hook.
  WireResponsiveLayout;

  // ---- alTop-Reihenfolge fix ----
  // VCL TWinControl.AlignControls sortiert alTop-Children nach Margins.
  // ControlTop (= Control.Top). Wir setzen die Tops explizit aufsteigend.
  // DisableAlign/EnableAlign verhindert dass jede einzelne Top-Zuweisung
  // einen Zwischen-Realign triggert.
  // Tatsaechliche Top-Werte sind irrelevant — VCL re-positioniert beim
  // EnableAlign neu basierend auf der relativen Sortierung.
  //
  // Visuelle Reihenfolge (top -> bottom):
  //   FPanelStats   - Tile-Reihe (Errors/Warnings/Hints/Bugs/...)
  //   PanelSearch   - "▶ Analyse" + "📄 File" + Profile + Search + Hamburger
  //   PanelPath     - "Path:" + Combo + Browse
  //   PanelFilters  - Severity + Type
  DisableAlign;
  try
    FPanelStats.Top   := 10;
    PanelSearch.Top   := 20;
    PanelPath.Top     := 30;
    PanelFilters.Top  := 40;
  finally
    EnableAlign;
  end;

  // ---- Statistik-Tiles in das jetzt korrekt gestackte FPanelStats ----
  // FResponsive existiert ab WireResponsiveLayout, BuildStatsTiles
  // registriert die optionalen Tiles als FResponsive.RegisterCtrl.
  BuildStatsTiles(FPanelStats);

  // Initial-Stats setzen, damit die Score-Kachel beim Frame-Open schon
  // den Letter-Grade ("A" bei leerer Befund-Liste) anzeigt statt der
  // CountLbl-Default-"0". Severity-/Type-Kacheln bleiben "0" - dort
  // ist 0 die richtige Anzeige fuer "noch keine Analyse gelaufen".
  UpdateStats;

  // ---- Client: Result-Grid + Hilfe-Panel direkt auf das Frame ----
  // Frueher gab es einen PanelClient-Wrapper (alClient TPanel) als Container
  // fuer Grid + Help. Die Wrapper-Schicht war nicht noetig — das Frame
  // selbst hat genug freie Flaeche nach den alTop/alBottom-Stripes, und
  // VCL setzt alRight (FHelpPanel) und alClient (FResultGrid) direkt auf
  // dem Frame korrekt nebeneinander.
  //
  // Hilfe-Panel + Splitter + Dock-State-Logik komplett gekapselt in
  // uIDEHelpPanel. Anchor = Self damit HostIsFloating den Form-Chain
  // hochlaufen kann. Ownership via Self -> auto-Free.
  FHintPanel := TFindingHintPanel.Create(Self, Self, Self);

  BuildResultGrid(Self);

  LoadRecentPaths;

  // Initial Layout-Pass: Responsive-Controller-Visibility-Status setzen,
  // ohne auf den ersten Resize-Event zu warten. Resize-Override (s.u.)
  // uebernimmt alle weiteren Bounds-Changes inklusive Float->Dock.
  FrameResize(Self);
end;

destructor TAnalyserFrame.Destroy;
begin
  // ALLERERSTES: Lifecycle-Sentinel zuruecksetzen. Falls ein laufender
  // Worker-Callback waehrend dieses Destructors via Application.ProcessMessages
  // antriggert wird, sieht er den nil-Pointer und exit'd - kein Zugriff auf
  // bereits halb-zerstoerte Frame-Felder.
  if GLiveAnalyserFrame = Pointer(Self) then
    GLiveAnalyserFrame := nil;

  // Welle 1b (2026-07-20): Dock-Wrapper-Rueckverweis kappen - FFrame wurde
  // nie genilt, GDockableForm.Frame war nach Dock-Close ein dangling
  // Pointer (Read-UAF im Silent-Pfad, Write-UAF im Unload-Pfad).
  if Assigned(GDockableForm) and (GDockableForm.FFrame = Self) then
    GDockableForm.FFrame := nil;

  // Help-Panel-Timer ist jetzt in TFindingHintPanel.Destroy gekapselt
  // (wird auto-gestoppt wenn Owner=Self den Helper freigibt).

  // Watch-Mode deaktivieren BEVOR FAllFindings & Co. weg sind -
  // laufende Background-Worker-Synchronize-Calls duerfen jetzt droppen
  // statt in die OnWatchFindings-Callback zu laufen (die zugriffe Frame-
  // Felder die gleich freigegeben werden).
  if Assigned(GWatchMode) and GWatchMode.Active then
    GWatchMode.Deactivate;

  // Analyse-Runner FRUEH freigeben - vor allen Widgets/Feldern. Sein
  // Destructor detacht einen evtl. laufenden Bulk-Worker (FRunner := nil
  // + Terminate + RemoveQueuedEvents) -> keine Queue-/Synchronize-Closure
  // fasst danach noch Frame-Felder an. Owner=Self wuerde es spaeter via
  // DestroyComponents ohnehin freigeben, aber dann zu SPAET (nach den
  // expliziten FreeAndNil unten).
  FreeAndNil(FAnalyseRunner);

  // Tooltip-Helper FRUEH freigeben: restored die WndProc-Subclass am
  // Grid und HintPause-Override am Application, bevor andere Felder
  // weg sind. Sonst koennte ein letzter CM_*-Wisch in unsere
  // ungueltige WndProc feuern.
  FreeAndNil(FGridTooltip);

  // Theme-Subscription FRUEH aufloesen: setzt das IInterface auf nil,
  // was den Refcount auf 0 fallen laesst -> TSubscription.Destroy
  // unsubscribed beim Singleton. Ein noch schwebender Theme-Wechsel-
  // Callback feuert dann nicht mehr in halb-zerlegte Frame-Felder.
  FThemeSub := nil;

  // Analyse-Progress-Controller halt nur Widget-Referenzen (kein
  // Ownership). Wir nilen das Feld trotzdem fruehzeitig, damit ein
  // verspaetet-feuernder Worker-Callback ein Assigned-Check sauber
  // false zurueckliefert.
  FreeAndNil(FAnalyseProgress);

  FreeAndNil(FAllFindings);
  FreeAndNil(FFileIndex);
  FreeAndNil(FFileGens);
  FreeAndNil(FDisplayedFindings);
  FreeAndNil(FBaselineSet);
  FreeAndNil(FIgnoreList);
  FreeAndNil(FRepoSettings);
  inherited;
end;

procedure TAnalyserFrame.RefreshFromIDETheme;
begin
  // Delegation an den zentralen TIDETheme-Manager. Apply macht:
  //   1. IOTAIDEThemingServices.ApplyTheme auf dem TopForm (Float-Mode)
  //      bzw. auf Self (Dock-Mode).
  //   2. Rekursives Invalidate aller Kinder.
  //   3. Expliziten Repaint auf TStringGrid (Paint-Cache).
  // Defensiv: nicht waehrend Destroy weiterleiten - csDestroying ist
  // gesetzt sobald der Destructor startet.
  if csDestroying in ComponentState then Exit;
  // Style-Cache leeren - der naechste Grid-Repaint zieht die neue
  // Theme-Referenz nach (z.B. nach Wechsel Dark <-> Light in der IDE).
  FCachedIDEStyles := nil;
  TIDETheme.Apply(Self);
end;

// ---------------------------------------------------------------------------
// Sonar-Style Tile-Reihe - 10 Tiles horizontal, einheitlicher Hintergrund.
//
//   [Fehler] [Warnungen] [Hinweise] [Lesefehler] [Code Smell]
//   [Bugs] [Sicherheit] [Hotspot] [Duplikate] [Codequalitaet]
//
// Pro Tile: Akzentfarbiges Glyph-Icon links + Count rechts (Top-Row), darunter
// Caption zentriert. 1px duenner Rahmen ueber TTilePanel-Subklasse (Paint
// override). Glyphs aus Segoe Fluent Icons / Segoe MDL2 Assets - vektor,
// auf jedem Win10/11 nativ verfuegbar (kein SVG-Library-Dependency).
//
// Mapping zu unserem Datenmodell:
//   Fehler/Warnungen/Hinweise/Lesefehler -> Severity-Buckets (Err/Warn/Hint/FileErr)
//   Code Smell                           -> ftCodeSmell-Count
//   Bugs/Sicherheit/Hotspot/Duplikate    -> Type-Buckets (Bug/Vuln/Hotspot/Dup)
//   Codequalitaet                        -> gewichteter Quality-Score
// ---------------------------------------------------------------------------

// TTilePanel + MakeTile + BuildStatsTiles wurden nach uIDEStatsTiles
// extrahiert. Hier nur noch die Frame-seitige Brücke, die die OUT-Params
// in die Frame-Felder schreibt - UpdateStats greift weiterhin direkt auf
// FTileError/FTileWarn/... zu, daher bleibt die Feld-Struktur unveraendert.

// ---------------------------------------------------------------------------
// Populate-Methoden fuer die drei Toolbar-Combos.
//
// Aus dem Constructor ausgelagert (~110 Zeilen reine Items-AddObject-
// Aufrufe) - der UI-Build-Pfad bleibt damit lesbar, und Sprach-Wechsel-
// Hooks koennen die Combos bei Bedarf wiederbefuellen.
// ---------------------------------------------------------------------------

procedure TAnalyserFrame.PopulateFilterCombo;
// Severity-Filter: gruppiert nach Errors / Warnings / Hints. Sentinel-Items
// mit Tag = -1 (z.B. '--- Errors ---') sind nicht selektierbar; Klicks
// darauf behandelt der Fuzzy-Helfer (CommitSelection springt zum ersten
// Eintrag der Sektion), FilterChange ignoriert Tag -1 nur noch defensiv.

  // ACaption kommt schon UEBERSETZT an: das _() steht an jeder
  // Aufrufstelle mit dem Literal (i18n-Luecken 2026-11-03, C11). Ein
  // _(ACaption) hier drin ist fuer tools/i18n_extract.py dynamisch - die
  // Texte kamen nur zufaellig an, weil uMainForm dieselben Wortlaute mit
  // _() fuehrt; aendert die EXE ihren Text, fiele die IDE still auf
  // Englisch. Der nie gerufene Geschwister-Helfer Sep (dasselbe
  // dynamische _()) ist mit entfallen.
  procedure Add(const ACaption: string; AMode: TFilterMode);
  begin
    FFilterCombo.Items.AddObject(ACaption, TObject(Ord(AMode)));
  end;

begin
  // ---- Gesamt-Kategorien ----
  Add(_('All'),            fmAll);
  // Spezial-Modus fuer Detector-Qualitaets-Review: zeigt EINEN zufaelligen
  // Befund pro Detector-Kind. Severity/Type-Filter wirken danach auf die
  // Stichprobe (kein erneutes Sampling beim Toggle).
  // Nur in DEBUG-Builds UND wenn die INI [Rules] EnableDetectorReviewFilter
  // gesetzt hat - Release-Builds sehen den Eintrag nie (internes Tool).
  {$IFDEF DEBUG}
  if Assigned(FRepoSettings) and FRepoSettings.DetectorReviewFilterEnabled then
    Add(_('Detector Review (1 per detector, random)'), fmDetectorReview);
  {$ENDIF}
  Add(_('Errors (all)'),   fmErrors);
  Add(_('Warnings (all)'), fmWarnings);
  Add(_('Hints (all)'),    fmHints);

  // Checklist-Drift-Fix 2026-07-24 (Dedup-Runde): Hand-Sektionen
  // (--- Errors --- usw. mit Einzel-Detektoren) ENTFERNT - die
  // generierte Liste unten ist die einzige Quelle fuer Einzel-
  // Eintraege (SCAxxx-Praefix, korrekt gruppiert, driftfrei).
  // Checklist-Drift-Fix 2026-07-24: komplette, generierte Detektor-
  // Liste anhaengen (s. TFindingFilter.AppendKindFilterItems).
  TFindingFilter.AppendKindFilterItems(FFilterCombo.Items);

  FFilterCombo.ItemIndex := 0; // "All"

  // Fuzzy-Suche. Die Combo traegt rund 200 Eintraege (jede Regel als
  // 'SCAxxx  KindName'); Scrollen ist dafuer die falsche Bedienung. Der
  // Helfer stellt sie auf csDropDown, filtert beim Tippen und ruft den
  // OnChange des Frames erst bei echter Auswahl - sonst liefe mit jeder
  // Taste ein Filterlauf ueber alle Befunde.
  FFilterSearch := TFuzzyComboSearch.Create(Self);
  FFilterSearch.Attach(FFilterCombo);
end;

procedure TAnalyserFrame.PopulateTypeCombo;
// Sonar-Kategorien als Filter. Uebersetzbar (i18n-Paritaet 2026-08-13):
// die Filterung laeuft ueber Ord(TTypeFilter) im Object, nie ueber den
// Combo-Text (TFindingFilter.Matches vergleicht F.FindingType) - die
// Grid-Spalte zeigt weiterhin das technische TypeText-Feld.
begin
  // Items.Objects tragen Ord(TTypeFilter) damit RebuildFilterCombos die
  // aktuelle Auswahl nach dem Scan via Mode-Ord wiederherstellen kann -
  // ItemIndex-basiertes Mapping waere nach dem Reduzieren verschoben.
  // tfAll = 0 -> Object = nil (siehe TypeFilterChange-Lookup).
  FTypeCombo.Items.AddObject(_('All'),              TObject(Ord(tfAll)));
  FTypeCombo.Items.AddObject(_('Bug'),              TObject(Ord(tfBug)));
  FTypeCombo.Items.AddObject(_('Code Smell'),       TObject(Ord(tfCodeSmell)));
  FTypeCombo.Items.AddObject(_('Vulnerability'),    TObject(Ord(tfVulnerability)));
  FTypeCombo.Items.AddObject(_('Security Hotspot'), TObject(Ord(tfSecurityHotspot)));
  FTypeCombo.Items.AddObject(_('Code Duplication'), TObject(Ord(tfCodeDuplication)));
  FTypeCombo.ItemIndex := 0;
end;

procedure TAnalyserFrame.PopulateProfileCombo;
// Profile-Liste aus rules/sca-rules.json (TRuleCatalog.ProfileNames).
// Fallback 'default' wenn das Catalog leer ist.
// Default-Selektion: FRepoSettings.IdeProfile, fallback 'ide-fast', sonst 0.
var
  ProfileList : TArray<string>;
  ProfileName : string;
  Idx         : Integer;
var
  Vorher : string;
begin
  // Bisherige Auswahl merken: die Methode laeuft seit 2026-08-24 auch
  // NACH dem Profil-Fenster, und dann darf der Anwender nicht auf einem
  // anderen Profil landen als vorher. Beim ersten Aufbau ist sie leer.
  Vorher := FProfileCombo.Text;

  // Clear war frueher nicht noetig - die Methode lief genau einmal.
  // Ohne sie stuenden die Profile nach dem zweiten Aufruf doppelt da.
  FProfileCombo.Items.Clear;

  ProfileList := TRuleCatalog.ProfileNames;
  if Length(ProfileList) = 0 then
    FProfileCombo.Items.Add(_('default'))
  else
    for ProfileName in ProfileList do
      FProfileCombo.Items.Add(ProfileName);

  Idx := -1;
  if Vorher <> '' then Idx := FProfileCombo.Items.IndexOf(Vorher);
  if Idx < 0 then Idx := FProfileCombo.Items.IndexOf(FRepoSettings.IdeProfile);
  if Idx < 0 then Idx := FProfileCombo.Items.IndexOf('ide-fast');
  if Idx < 0 then Idx := 0;
  FProfileCombo.ItemIndex := Idx;
end;

procedure TAnalyserFrame.SyncProjectProfiles;
// Die Projektwurzel des Plugins ist der Ordner des aktiven Projekts bzw.
// der aktiven Gruppe (ActiveIdeProjOrGroupFile, dieselbe Quelle wie die
// .sca-Baseline) - nicht der Scanpfad im Dock und nicht der Ordner der
// gespeicherten Datei, mit dem der Silent-Lauf SetupForRun ruft.
// Neu befuellt wird nur bei geaenderter Namensmenge, ohne Projektdatei
// also nie; PopulateProfileCombo behaelt dabei die bisherige Wahl, wenn
// es sie noch gibt, sonst gilt [Rules] IdeProfile. Eine Projekt-Profil-
// Wahl wird nie gespeichert (ProfileChange), sie haelt nur, solange das
// Projekt aktiv ist. Den ersten Hinweis des Katalogs (kaputte Datei,
// Namenskollision) zeigt die Statuszeile - sonst saehe man eine kaputte
// Projektdatei nur daran, dass ihr Profil im Combo fehlt.
var
  Geaendert : Boolean;
  Hinweise  : TArray<string>;
begin
  Geaendert := TRuleCatalog.UseProjectRoot(ActiveIdeProjOrGroupFile);
  Hinweise  := TRuleCatalog.ProjectProfileNotes;
  if Length(Hinweise) > 0 then
    StatusMode(Hinweise[0]);
  if Geaendert and Assigned(FProfileCombo) then
    PopulateProfileCombo;
end;

procedure TAnalyserFrame.ApplyToolbarSizing(AUnifCtrlH: Integer);
// Loest die VCL-Quirk dass TComboBox die Align.Height ignoriert. Buttons
// und Edits respektieren Align von Hause aus, der Helper-Aufruf ist hier
// redundant aber konsistent: jede Toolbar-Component geht durch denselben
// Sizing-Pfad. ScaleW skaliert den 96-DPI-Wert auf die Container-PPI.
// Icon-Buttons mit erzwungener Width+Height-Constraints damit sie pixel-
// genau identisch rendern (Browse + Hamburger).
begin
  // Icon-Buttons - quadratisch mit fixer Width.
  TToolbarSizing.ApplyIconButton(FBtnBrowse,         ScaleW(BTN_W_ICON), AUnifCtrlH);
  TToolbarSizing.ApplyIconButton(FBtnHamburger,      ScaleW(BTN_W_ICON), AUnifCtrlH);
  TToolbarSizing.ApplyIconButton(FBtnClearMarksToolbar, ScaleW(BTN_W_ICON), AUnifCtrlH);
  // Restliche Components nur Hoehe vereinheitlichen.
  TToolbarSizing.Apply(FProjectPath,        AUnifCtrlH);
  TToolbarSizing.Apply(FFilterCombo,        AUnifCtrlH);
  TToolbarSizing.Apply(FTypeCombo,          AUnifCtrlH);
  TToolbarSizing.Apply(FProfileCombo,       AUnifCtrlH);
  TToolbarSizing.Apply(FBtnAnalyse,         AUnifCtrlH);
  TToolbarSizing.Apply(FBtnAnalyseCurrent,  AUnifCtrlH);
  TToolbarSizing.Apply(FSearchEdit,         AUnifCtrlH);
end;

procedure TAnalyserFrame.WireResponsiveLayout;
// 3-Stufen-Sichtbarkeitstabelle. Eine Klasse, eine ClientWidth-Quelle
// (= Frame.ClientWidth). Stage-Bestimmung + DPI-Skalierung intern.
// AfterApply-Callback fired nach JEDEM Resize -> dynamische Folge-
// Anpassungen (FilterSubPanels-Width, SearchEdit-MinWidth) bleiben aktuell.
// FResponsive selbst wird Self-owned -> Auto-Free im Frame-Destroy.
//
// Stats-Tiles werden in BuildStatsTiles registriert (laufzeit-bedingt
// erst NACH dem dortigen Tile-Setup).
begin
  FResponsive := TResponsiveLayoutController.Create(Self, Self,
    BREAKPOINT_MEDIUM, BREAKPOINT_FULL);

  // PanelPath: FBtnBrowse, LblPath, FProjectPath: immer sichtbar.
  // (FBtnRepo/FBtnIgnore wurden entfernt — im Hamburger-Menu.)

  // PanelFilters (Severity + Type)
  FResponsive.RegisterCtrl(FLblFilter,         usMedium);
  FResponsive.RegisterCtrl(FLblType,           usMedium);
  // (FFilterCombo, FTypeCombo + Sub-Panels: immer sichtbar)

  // PanelSearch: Profile-Label im MEDIUM ausblenden.
  // (FBtnCancel/FBtnExport/FBtnAnalyseChanged wurden entfernt — im Hamburger-Menu.
  //  FBtnHamburger ist IMMER sichtbar - keine Registrierung.
  //  FBtnAnalyse, FBtnAnalyseCurrent, FProfileCombo, FSearchEdit: immer sichtbar.)
  FResponsive.RegisterCtrl(FLblProfile,        usMedium);

  FResponsive.AfterApply := ResponsiveAfterApply;
end;

procedure TAnalyserFrame.BuildResultGrid(AParent: TWinControl);
// Virtuelles TStringGrid: Cell-Inhalt kommt zur Paint-Zeit via OnDrawCell
// aus FDisplayedFindings (siehe GridDrawCell + TFindingGridRenderer).
// FixedCols/FixedRows = Header. ColWidths sind 96-DPI-Defaults; GridResize
// passt die Befund-Spalte (4) dynamisch der verbleibenden Breite an.
begin
  // TColumnSizingGrid meldet, wenn der Nutzer eine Spalte zieht - die
  // Breiten bleiben dann erhalten (GridUserColSized), wie im Datei-Fund-
  // Panel.
  var SizingGrid := TColumnSizingGrid.Create(Self);
  SizingGrid.OnUserColSized := GridUserColSized;
  FResultGrid := SizingGrid;
  FResultGrid.Parent := AParent;
  FResultGrid.Align  := alClient;
  // MinWidth=300 verhindert dass der Help-Splitter den Grid-Bereich
  // praktisch auf Null zieht. MinHeight=120 weiterhin gegen Mini-Hoehe.
  FResultGrid.Constraints.MinHeight := ScaleW(GRID_MIN_HEIGHT);
  FResultGrid.Constraints.MinWidth  := ScaleW(GRID_MIN_WIDTH);
  FResultGrid.FixedCols        := 0;
  FResultGrid.ColCount         := FINDING_COL_COUNT;
  FResultGrid.RowCount         := 2;
  FResultGrid.DefaultColWidth  := ScaleW(100);
  FResultGrid.DefaultRowHeight := ScaleW(20);
  FResultGrid.FixedRows        := 1;
  TIDEToolbar.ApplySegoeUI(FResultGrid);
  // DoubleBuffered: TStringGrid hat viele kleine OnDrawCell-Aufrufe,
  // Off-Screen-Buffer eliminiert Flicker beim Scrollen und beim
  // Severity-Recolor nach einem Sort-Wechsel.
  FResultGrid.DoubleBuffered := True;
  // DefaultDrawing AUS: der Renderer (uFindingGridRenderer) malt Hintergrund,
  // Auswahl-Hervorhebung UND Text selbst - fuer Header wie fuer Zellen. Blieb
  // DefaultDrawing an, malte das Grid jede Zelle zuerst komplett und der
  // Renderer danach noch einmal darueber: doppelte Arbeit fuer JEDE sichtbare
  // Zelle, bei sechs Spalten und ~50 Zeilen also ~300 ueberfluessige
  // Zell-Zeichnungen je Bildaufbau. Das Panel-Grid in
  // uFindingsPropertiesFrame stand seit jeher richtig auf False - das
  // Haupt-Grid war der Ausreisser.
  FResultGrid.DefaultDrawing := False;
  FResultGrid.GridLineWidth  := 1;
  FResultGrid.Options := [goFixedVertLine, goFixedHorzLine,
                          goVertLine, goHorzLine,
                          goColSizing, goRowSelect, goThumbTracking];
  // Spaltenbreiten (DPI-skaliert): 130+85+38+110+240+90 = 693 px @ 100% DPI.
  // Befund-Spalte (4) faellt der GridResize-Handler den Rest zu - bis der
  // Nutzer eine Spalte zieht oder gespeicherte Breiten geladen sind.
  // Spalten und Titel: die gemeinsame Definition mit dem Datei-Fund-Panel
  // (uFindingGridRenderer); die Vorgaben bleiben je Grid (das Panel ist
  // meist schmal angedockt).
  FResultGrid.ColWidths[FINDING_COL_FILE]     := ScaleW(130);
  FResultGrid.ColWidths[FINDING_COL_METHOD]   := ScaleW( 85);
  FResultGrid.ColWidths[FINDING_COL_LINE]     := ScaleW( 38);
  FResultGrid.ColWidths[FINDING_COL_TYPE]     := ScaleW(110);  // fix
  FResultGrid.ColWidths[FINDING_COL_RULE]     := ScaleW(240);  // fuellt den Rest per GridResize
  FResultGrid.ColWidths[FINDING_COL_SEVERITY] := ScaleW( 90);  // fix
  TFindingGridLayout.SetColumnTitles(FResultGrid);
  LoadGridColumnWidths;
  InitGridConfig;
  // WindowProc-Subclassing fuer WM_MOUSEWHEEL-Coalescing. Muss NACH der
  // Grid-Erzeugung (FResultGrid existiert) und vor dem ersten Paint sein.
  InstallGridWheelCoalescer;
  // Debouncer fuer Highlighter-Rebuild + ApplyFilter (Konzept Tier A1+B1).
  InitDebounceTimers;
  FResultGrid.OnDrawCell   := GridDrawCell;
  FResultGrid.OnDblClick   := GridDblClick;
  FResultGrid.OnSelectCell := GridSelectCell;
  FResultGrid.OnMouseDown  := GridMouseDown;
  FResultGrid.OnKeyDown    := GridKeyDown;
  FResultGrid.OnKeyUp      := GridKeyUp;     // Cursor-Nav: Editor folgt (entprellt)
  // Tooltip-Setup (Subclass + Hint-Properties + HintPause-Override) ist
  // im TFindingGridTooltip-Helper gekapselt. Owner=Self -> Auto-Free
  // plus expliziter FreeAndNil im Destruktor (Restore-Reihenfolge).
  FGridTooltip := TFindingGridTooltip.Create(Self, FResultGrid, FDisplayedFindings);
  // Grid-Kontextmenue: die EXPLIZITE Kopier-Geste. Noetig seit
  // [UI] ClipboardOnClick=1 der Default ist - ohne sie haette das Plugin
  // keinen Weg mehr zum AI-Prompt (die EXE hat den Eintrag laengst).
  FGridMenu := TPopupMenu.Create(Self);
  FGridMenu.OnPopup := GridMenuPopup;
  var CopyItem := TMenuItem.Create(FGridMenu);
  CopyItem.Caption := _('Copy AI prompt');
  CopyItem.OnClick := GridMenuCopyPromptClick;
  FGridMenu.Items.Add(CopyItem);
  var JiraItem := TMenuItem.Create(FGridMenu);
  JiraItem.Caption := _('Copy Jira issue');
  JiraItem.OnClick := GridMenuCopyJiraClick;
  FGridMenu.Items.Add(JiraItem);
  FResultGrid.PopupMenu := FGridMenu;
end;

procedure TAnalyserFrame.BuildStatsTiles(Parent: TPanel);
// Thresholds: BREAKPOINT_MEDIUM (500) + BREAKPOINT_FULL (850) aus
// implementation-const (gemeinsam mit den Toolbar-Controllern in CreateUI).

  procedure WireTile(CountLbl: TLabel; const AHint: string; ATag: Integer;
    OnClickHandler: TNotifyEvent);
  // CountLbl.Parent.Parent = TilePanel. Wir setzen Hint + Tag + OnClick
  // sowohl auf den TilePanel-Container als auch rekursiv auf alle TControl-
  // Children (TopRow + IconLbl + CountLbl + CapLbl) - sonst wuerde ein
  // Klick auf das Glyph oder die Caption nichts triggern.
  //
  // TControlAccess (oben in implementation-type) durchbricht die protected-
  // Sichtbarkeit von TControl.OnClick.
    procedure ApplyTo(C: TControl; const H: string; T: Integer; H2: TNotifyEvent);
    var i: Integer;
    begin
      C.Hint     := H;
      C.ShowHint := True;
      C.Tag      := T;
      TControlAccess(C).OnClick := H2;
      C.Cursor   := crHandPoint; // signalisiert Klickbarkeit
      if C is TWinControl then
        for i := 0 to TWinControl(C).ControlCount - 1 do
          ApplyTo(TWinControl(C).Controls[i], H, T, H2);
    end;

  var
    Tile : TControl;
  begin
    if not Assigned(CountLbl) or not Assigned(CountLbl.Parent)
       or not Assigned(CountLbl.Parent.Parent) then Exit;
    Tile := CountLbl.Parent.Parent;
    ApplyTo(Tile, AHint, ATag, OnClickHandler);
  end;

begin
  TStatsTilesBuilder.Build(Self, Parent,
    FTileError, FTileWarn, FTileHint, FTileFileSev,
    FTileBug, FTileVuln, FTileDup, FTileCyclomatic, FTileScore);

  // Severity-Bucket-Kacheln -> klick filtert FilterCombo
  WireTile(FTileError,    _('Errors')   + sLineBreak +
           _('Real bugs / security holes (severity Error). Fix immediately.')
           + sLineBreak + _('Click: filter grid to Errors'),
           Ord(fmErrors), TileClickSeverity);

  WireTile(FTileWarn,     _('Warnings') + sLineBreak +
           _('Likely bugs / risky patterns. Review before merge.')
           + sLineBreak + _('Click: filter grid to Warnings'),
           Ord(fmWarnings), TileClickSeverity);

  WireTile(FTileHint,     _('Hints') + sLineBreak +
           _('Code smells / style. Refactoring candidates.')
           + sLineBreak + _('Click: filter grid to Hints'),
           Ord(fmHints), TileClickSeverity);

  // Diese beiden gibt es seit dem Checklist-Dedup 2026-07-24 NICHT mehr
  // als fm-Modus in der Combo - Ziel ist der generierte REGEL-Eintrag
  // (KIND_TAG_BASE + Ord(Kind)), wie in der EXE. Die alten
  // Ord(fm...)-Tags verfehlten seither IMMER und fielen still auf
  // 'All' (Bestandsfund des Chargen-Reviews 06.09.).
  WireTile(FTileFileSev,  _('Read errors') + sLineBreak +
           _('File could not be read / parsed. Check path/encoding.')
           + sLineBreak + _('Click: filter grid to read errors'),
           TFindingFilter.KIND_TAG_BASE + Ord(fkFileReadError),
           TileClickSeverity);

  // Detector-spezifische Kachel
  WireTile(FTileCyclomatic, _('Cyclomatic Complexity') + sLineBreak +
           _('Methods with McCabe complexity > threshold (default 10).')
           + sLineBreak + _('Hard to test - refactor into smaller methods.')
           + sLineBreak + _('Click: filter grid to Cyclomatic'),
           TFindingFilter.KIND_TAG_BASE + Ord(fkCyclomaticComplexity),
           TileClickSeverity);

  // Type-Bucket-Kacheln -> klick filtert TypeCombo
  WireTile(FTileBug,      _('Bugs') + sLineBreak +
           _('Findings of type Bug (wrong behaviour, crash, wrong result).')
           + sLineBreak + _('Crosses severities - Bugs can be Errors OR Warnings.')
           + sLineBreak + _('Click: filter grid to Bug type'),
           Ord(tfBug), TileClickType);

  WireTile(FTileVuln,     _('Security') + sLineBreak +
           _('Security holes (SQL injection, hardcoded secrets ...).')
           + sLineBreak + _('Click: filter grid to Vulnerability type'),
           Ord(tfVulnerability), TileClickType);

  WireTile(FTileDup,      _('Duplicates') + sLineBreak +
           _('Copied code (strings, blocks). Extract Method/Constant candidates.')
           + sLineBreak + _('Click: filter grid to Duplicate type'),
           Ord(tfCodeDuplication), TileClickType);

  // Code-Quality-Score: kein semantischer Filter (Score ist Aggregation),
  // Klick wirkt als Reset-Button auf alle Filter.
  WireTile(FTileScore,    _('Quality') + sLineBreak +
           _('Weighted quality score (lower = better).')
           + sLineBreak + _('Weights: Vulnerability 10, Error 7, Hotspot 5, Warning 3, Hint 1, FileErr 2.')
           + sLineBreak + _('Click: reset filters (show everything)'),
           0, TileClickClear);

  // Tile-Visibility wird ueber den zentralen FResponsive registriert.
  // Tile-Labels -> Parent.Parent ist die TilePanel (TopRow dazwischen).
  //
  // Tier-Aufteilung:
  //   essential (immer):     Errors, Warnings, Hints, Quality           (4)
  //   MEDIUM+ (>= 500):      Read errors, Bugs, Security, Duplicates,
  //                          Cyclomatic                                 (+5 -> 9)
  if Assigned(FResponsive) then
  begin
    FResponsive.RegisterCtrl(FTileFileSev.Parent.Parent,    usMedium);
    FResponsive.RegisterCtrl(FTileBug.Parent.Parent,        usMedium);
    FResponsive.RegisterCtrl(FTileVuln.Parent.Parent,       usMedium);
    FResponsive.RegisterCtrl(FTileDup.Parent.Parent,        usMedium);
    FResponsive.RegisterCtrl(FTileCyclomatic.Parent.Parent, usMedium);
  end;
end;

// Status-Bar-Push-Methoden delegieren an uIDEStatusBar.TAnalyserStatusBar.
// Die Existenz-Pruefung auf FStatusBar bleibt hier - die drei Methoden
// werden von Closures im Analyse-Worker auch waehrend Constructor- und
// Destructor-Pfaden aufgerufen, wenn FStatusBar evtl. noch nil ist.
procedure TAnalyserFrame.StatusFindings(const T: string);
begin
  if Assigned(FStatusBar) then FStatusBar.Findings(T);
end;

procedure TAnalyserFrame.StatusProgress(const T: string);
begin
  if Assigned(FStatusBar) then FStatusBar.Progress(T);
end;

procedure TAnalyserFrame.StatusMode(const T: string);
begin
  if Assigned(FStatusBar) then FStatusBar.Mode(T);
end;

procedure TAnalyserFrame.StatusAbort(const T: string);
begin
  if Assigned(FStatusBar) then FStatusBar.ModeWithHint(T);
end;


// ---------------------------------------------------------------------------
// Filter
// ---------------------------------------------------------------------------
procedure TAnalyserFrame.FilterChange(Sender: TObject);
var
  idx, tag: Integer;
begin
  // Defensive Bound-Checks: ItemIndex kann -1 sein (nichts ausgewaehlt) oder
  // bei einer leeren Combo theoretisch ungueltig. Items.Objects[-1] waere AV.
  if FFilterCombo.Items.Count = 0 then Exit;
  idx := FFilterCombo.ItemIndex;
  if (idx < 0) or (idx >= FFilterCombo.Items.Count) then Exit;

  tag := Integer(FFilterCombo.Items.Objects[idx]);
  // Trennzeilen erreichen den Handler nicht mehr: seit dem Trenner-
  // Sprung im geteilten Helfer (Event-Review 06.09.) springt
  // CommitSelection selbst zum ersten Eintrag der Sektion und meldet
  // DEN - der fruehere 68-zeilige Sonderweg hier war seit dem
  // Separator-Gate unerreichbar und ist ausgebaut. Der Guard bleibt
  // fuer theoretische Direktaufrufe mit Trenner-Selektion.
  if tag < 0 then Exit;
  if TFindingFilter.KindFromTag(tag, FFilterKind) then
    FFilterMode := fmSingleKind
  else
    FFilterMode := TFilterMode(tag);
  ApplyFilter;
end;

procedure TAnalyserFrame.TypeFilterChange(Sender: TObject);
// Type-Lookup via Items.Objects = Ord(TTypeFilter) - robust gegen
// Item-Removal in RebuildFilterCombos. tfAll = 0 als nil-Object.
var
  idx : Integer;
begin
  if FTypeCombo.Items.Count = 0 then Exit;
  idx := FTypeCombo.ItemIndex;
  if (idx < 0) or (idx >= FTypeCombo.Items.Count) then Exit;
  if Assigned(FTypeCombo.Items.Objects[idx]) then
    FTypeFilter := TTypeFilter(Integer(FTypeCombo.Items.Objects[idx]))
  else
    FTypeFilter := tfAll;
  // Kreuz-Reduktion VOR dem Filterlauf (Nutzerentscheid 2026-09-06):
  // die Severity-Combo bietet unter der neuen Type-Sicht nur noch
  // Eintraege mit Treffern an; eine wegfallende Auswahl faellt auf
  // 'All' zurueck (inkl. FFilterMode), das ApplyFilter direkt anwendet.
  RebuildSeverityComboForView;
  ApplyFilter;
end;

procedure TAnalyserFrame.ProfileChange(Sender: TObject);
// Re-Filter macht hier KEINEN Sinn - das Profile beeinflusst, welche
// Detektoren beim NAECHSTEN Run laufen, nicht die Anzeige der schon
// gefundenen Befunde. Nur ein Status-Hint, damit der User Feedback sieht.
// Die eigentliche Anwendung passiert in PrepareAnalysis (liest die
// aktuelle Combo-Selektion + ueberschreibt FRepoSettings.Profile).
//
// Persistenz: die UI-Auswahl wird in [Rules] IdeProfile persistiert,
// damit sie beim naechsten Frame-Start als Default zurueckkommt.
// Save-Fehler schlucken wir still (Read-Only-INI, fehlende Berechtigung):
// in dem Fall wirkt die Selektion nur fuer die aktuelle Session.
var
  Selected : string;
begin
  if not Assigned(FProfileCombo) or (FProfileCombo.ItemIndex < 0) then Exit;
  Selected := FProfileCombo.Items[FProfileCombo.ItemIndex];
  // Ein Projekt-Profil gilt nur in seinem Projekt: in [Rules] IdeProfile
  // der globalen analyser.ini waere der Name in jedem anderen Projekt
  // unbekannt. Die Wahl wirkt deshalb nur fuer diese Sitzung.
  if TRuleCatalog.IsProjectProfile(Selected) then
  begin
    StatusMode(Format(
      _('Project profile "%s" - active on next analysis run, not saved (it belongs to this project)'),
      [Selected]));
    Exit;
  end;
  StatusMode(Format(_('Profile "%s" - active on next analysis run'),
    [Selected]));

  if Assigned(FRepoSettings) then
  try
    // ERST frisch laden, DANN schreiben - beides gehoert zusammen.
    // Ohne das Load traegt FRepoSettings nach einem Analyse-Lauf noch den
    // TRANSIENTEN Zustand aus TIDEAnalysisPrep.SetupForRun Schritt 3:
    // UseIdeRuleSet spiegelt IdeProfile/IdeMinSeverity in die normalen
    // Felder Profile/MinSeverity. Save schreibt das ganze Objekt zurueck,
    // also auch [Rules] Profile - den Schluessel, den CLI und Standalone
    // lesen. Ein CLI-Lauf ohne --profile faehrt danach still das
    // IDE-Regelset (ide-fast); in einem CI-Gate sind das lautlose
    // False Negatives. Das Load holt zugleich Aenderungen ab, die
    // zwischenzeitlich ueber Tools>Options oder den INI-Editor kamen.
    // Gleiches Muster wie BaselineOnlyNewClick.
    //
    // Save liegt bewusst IM selben try: schlaegt das Load fehl, wird gar
    // nicht geschrieben - sonst landete der kontaminierte Stand in der INI.
    FRepoSettings.Load;
    FRepoSettings.IdeProfile := Selected;
    FRepoSettings.Save;
  except
    // Keine Modal-Dialoge im OnChange - persistente Fehler sehen wir
    // beim naechsten Save (Repo-Settings-Dialog) wieder.
  end;
end;

procedure TAnalyserFrame.PopulateGridFromDisplayed;
// Virtual-Mode: nur RowCount setzen + Repaint triggern. Die Zell-Strings
// liest GridDrawCell.GetCellText lazy aus FDisplayedFindings - das
// vermeidet bei 66k+ Befunden ~50-100 MB Cells[]-Vorallokation
// (32-Bit-Process-Limit).
begin
  FResultGrid.RowCount := Max(FDisplayedFindings.Count + 1, 2);
  if FDisplayedFindings.Count = 0 then
  begin
    // Placeholder-Zeile bleibt explizit in Cells (GetCellText liest sie
    // dann via Fallback aus).
    FResultGrid.Rows[1].Clear;
    if FAbortPlaceholder <> '' then
    begin
      // Nach einem Scan-Abbruch (Review-Runde 2026-11-14, m7) hiesse 'No
      // entries for this filter.' "der Filter blendet alles aus". Kurz in
      // der Dateispalte, der Grund in der Befund-Spalte; die volle Meldung
      // steht in der Statuszeile (auch als Tooltip, uIDEStatusBar).
      FResultGrid.Cells[0, 1] := _('Scan aborted');
      FResultGrid.Cells[4, 1] := FAbortPlaceholder;
    end
    else
      FResultGrid.Cells[0, 1] := _('No entries for this filter.');
  end;
  FResultGrid.Invalidate;
end;

function TAnalyserFrame.BaselineFilterActive: Boolean;
// Nur aktiv wenn eingeschaltet UND eine Baseline wirklich geladen wurde.
// Fail-open - eine leere/kaputte Baseline blendet NICHTS aus (Funde zu
// verstecken weil die Baseline-Datei fehlt waere gefaehrlich).
// FBaselineSet wird in RefreshBaselineSet (pro Scan/Toggle) befuellt.
begin
  Result := Assigned(FRepoSettings) and FRepoSettings.BaselineOnlyNew
            and Assigned(FBaselineSet) and (not FBaselineSet.IsEmpty);
end;

procedure TAnalyserFrame.UpdateFilterStatus(
  const Criteria: TFindingFilterCriteria; TotalMatched, ABaselineHidden: Integer);
var
  HiddenSuffix : string;
begin
  // Transparenz fuer den Baseline-Filter: "0 / 4 findings" ohne diesen
  // Zusatz liest sich wie ein kaputter Filter (Fehlerbild 2026-08-12,
  // frisch geschriebene Baseline deckte alle Funde).
  HiddenSuffix := '';
  if ABaselineHidden > 0 then
    HiddenSuffix := ' - ' + Format(_('%d hidden by baseline'), [ABaselineHidden]);
  // Beobachtbarkeit der ZWEITEN Match-Quelle (2026-08-28): ob der
  // contextHash-Zweig ueberhaupt Material hat, war von aussen nicht zu
  // sehen - beide Aufrufer verwarfen den Rueckgabewert von
  // PrepareContextHashes, und "0 Hashes vorbereitet" (Alt-Baseline,
  // Nachlauf nicht gelaufen) sah aus wie "wirkt". Die Zahl steht deshalb
  // in der Statuszeile, sobald der Filter aktiv ist - AUCH die 0, denn
  // genau die ist die Diagnose. Praezedenz: Apply meldet den
  // pathFingerprint-Mismatch ebenfalls, statt still nichts zu matchen.
  if BaselineFilterActive then
    HiddenSuffix := HiddenSuffix + ' - ' + Format(_('%d context hashes'),
      [FBaselineSet.PreparedContextHashes]);
  // Wenn TotalMatched gesetzt ist und ueber dem angezeigten Count liegt,
  // wurde gecappt (UIMaxDisplayedFindings) - macht's transparent.
  if (TotalMatched > 0) and (TotalMatched > FDisplayedFindings.Count) then
    StatusFindings(Format(_(
      'Showing first %d of %d findings - refine the filter to see more'),
      [FDisplayedFindings.Count, TotalMatched]) + HiddenSuffix)
  else
    StatusFindings(Format(_('%d / %d findings'),
      [FDisplayedFindings.Count, FAllFindings.Count]) + HiddenSuffix);
  StatusMode(Format(_('Filter: %s%s'), [FFilterCombo.Text,
    IfThen(Criteria.SearchLow <> '',
           ', ' + _('Search: ') + Criteria.SearchLow, '')]));

  // Befunde werden bewusst NICHT mehr in die IDE-Messages-Toolbar
  // gespiegelt - das eigene Grid + Statusbar reicht und vermeidet,
  // dass Compiler-Output beim Scan ueberschrieben wird. uIDEMessages
  // bleibt fuer den Fall stehen dass die Funktion wieder gewuenscht
  // wird (TIDEMessages.ReportFindings(FDisplayedFindings)).
end;

procedure TAnalyserFrame.ApplyFilter;
var
  i              : Integer;
  Criteria       : TFindingFilterCriteria;
  SortCfg        : TFindingSortConfig;
  TotalMatched   : Integer;
  BaselineActive : Boolean;
  BaselineHidden : Integer;
  Covered        : TArray<Boolean>;
begin
  // Sammel-Aufrufer (Kachel-Klick) setzen beide Combos und rufen danach
  // einmal - s. FApplyFilterDepth.
  if FApplyFilterDepth > 0 then Exit;
  // Ein Neuaufbau der Anzeige erledigt einen ausstehenden Malfehler-Reset
  // und erlaubt nach einem neuen Malfehler wieder EINEN Reset (m6). Auch
  // der Merker 'Reset unterwegs' faellt (NEW-4): ging die Nachricht
  // verloren, weil Docken/Abdocken das Fenster-Handle neu erzeugte, koennte
  // sonst kein spaeterer Malfehler je wieder einen Reset posten. Kommt sie
  // doch noch an, steigt WMScaDisplayReset ohne Malfehler sofort aus.
  FDisplayFault        := False;
  FDisplayResetUsed    := False;
  FDisplayResetPending := False;
  Criteria.Mode       := FFilterMode;
  Criteria.SingleKind := FFilterKind;
  Criteria.TypeFilter := FTypeFilter;
  Criteria.SearchLow  := Trim(FSearchEdit.Text).ToLower;
  // Fuzzy-Suche wie im Datei-Fund-Panel (Nico-Entscheid 2026-11-14): die
  // Anfrage wird EINMAL zerlegt, der Vergleich allokiert je Fund nichts.
  // SearchLow bleibt fuer die Statuszeile (UpdateFilterStatus).
  Criteria.SearchTerms := FuzzySearchTerms(FSearchEdit.Text);

  BaselineActive := BaselineFilterActive;
  BaselineHidden := 0;

  // Kopier-Waechter (Review-Blocker 2026-08-12): waehrend des Umbaus
  // feuert GridSelectCell durch die Zeilen-Klemmung - der Waechter
  // unterdrueckt dessen Seiteneffekte. Ein bereits scharfer Kopier-Timer
  // gehoert zur ALTEN Liste und wird entschaerft, sonst kopierte er nach
  // dem Umbau, was zufaellig an der geklemmten Zeile steht
  // (Debounce-Fenster-Race).
  FGridUpdating := True;
  if Assigned(FClipCopyTimer) then
    FClipCopyTimer.Enabled := False;
  SendMessage(FResultGrid.Handle, WM_SETREDRAW, 0, 0);
  try
    FDisplayedFindings.Clear;

    // Baseline-Abgleich EINMAL fuer die ganze Liste, nicht Contains je
    // Fund: seit 2026-10-30 deckt jeder Baseline-Eintrag hoechstens EINEN
    // Fund (TBaselineMatcher), und zaehlen kann nur, wer alle Funde
    // zugleich sieht. Leer, solange der Filter aus ist.
    if BaselineActive then
      Covered := FBaselineSet.CoveredFlags(FAllFindings);

    // ---- Filter (Logik in uFindingFilter.TFindingFilter.Matches) ----
    for i := 0 to FAllFindings.Count - 1 do
    begin
      // Baseline-Filter zuerst: bereits akzeptierte Funde ausblenden.
      // FAllFindings bleibt vollstaendig (Export + "Baseline schreiben"
      // sehen weiter alle Funde).
      if (i < Length(Covered)) and Covered[i] then
      begin
        Inc(BaselineHidden);
        Continue;
      end;
      if TFindingFilter.Matches(FAllFindings[i], Criteria) then
        FDisplayedFindings.Add(FAllFindings[i]);
    end;

    // ---- DetectorReview-Stichprobe ----------------------------------
    // Pro Detector-Kind 1 zufaelligen Befund behalten. Wirkt NACH dem
    // normalen Filter-Loop (Type/Search greifen weiter); Severity-Combo
    // greift implizit nicht (fmDetectorReview faellt in Matches durch
    // zum else-Pfad = True). Randomize bei jedem Aufruf - Reviewer sieht
    // bei Re-Toggle eine andere Stichprobe und deckt ueber mehrere Klicks
    // mehr Befunde ab.
    if Criteria.Mode = fmDetectorReview then
    begin
      Randomize;
      var Buckets := TObjectDictionary<TFindingKind,
                       TList<TLeakFinding>>.Create([doOwnsValues]);
      try
        for var F in FDisplayedFindings do
        begin
          if not Buckets.ContainsKey(F.Kind) then
            Buckets.Add(F.Kind, TList<TLeakFinding>.Create);
          Buckets[F.Kind].Add(F);    // nur Referenzen, kein Free
        end;
        FDisplayedFindings.Clear;
        for var Bucket in Buckets.Values do
          if Bucket.Count > 0 then
            FDisplayedFindings.Add(Bucket[Random(Bucket.Count)]);
      finally
        Buckets.Free;
      end;
    end;

    // ---- Sortierung (Logik in uFindingFilter.TFindingSorter.Sort) ----
    if FSortColumn >= 0 then
    begin
      SortCfg.Column     := FSortColumn;
      SortCfg.Descending := FSortDescending;
      SortCfg.BaseDir    := FCurrentBaseDir;
      TFindingSorter.Sort(FDisplayedFindings, SortCfg);
    end;

    // ---- Anzeige-Cap (NACH Sort, damit die Top-N sortiert sind) ----
    // TStringGrid wird ab ~50k Zeilen spuerbar trag. Export/Highlighter/
    // Baseline arbeiten weiterhin mit FAllFindings - der Cap betrifft
    // ausschliesslich die Grid-Anzeige. 0 = kein Cap.
    TotalMatched := FDisplayedFindings.Count;
    if (uSCAConsts.UIMaxDisplayedFindings > 0) and
       (TotalMatched > uSCAConsts.UIMaxDisplayedFindings) then
      FDisplayedFindings.Count := uSCAConsts.UIMaxDisplayedFindings;

    PopulateGridFromDisplayed;
  finally
    SendMessage(FResultGrid.Handle, WM_SETREDRAW, 1, 0);
    FResultGrid.Invalidate;
    FGridUpdating := False;
    // Hilfe-Panel der neuen Lage nachziehen (EXE-Pendant:
    // UpdateHintPanelToSelection im ApplyFilter-finally). Der Waechter
    // oben unterdrueckt den SelectCell-Pfad, der das frueher als
    // Seiteneffekt der Zeilen-Klemmung erledigte - ohne diese Zeile
    // zeigte das Panel einen inzwischen ausgefilterten Fund. UpdateHelp
    // behandelt beide Lagen: gueltige Zeile -> Befund, leere/ungueltige
    // -> Platzhalter. Bewusst OHNE Kopier-Seiteneffekt.
    UpdateHelp(FResultGrid.Row);
  end;

  UpdateFilterStatus(Criteria, TotalMatched, BaselineHidden);

  // Multi-File-Marker-Refresh: nach jedem Filter-Wechsel oder
  // Analyse-Lauf zeigt der Highlighter ab sofort Stripes + Hover-
  // Overlays auf JEDEM Editor-Tab dessen Datei in der gefilterten
  // Liste vertreten ist. Vorher: erst nach Grid-Klick. Damit ist der
  // Tab-Switch-Use-Case ohne Click erreichbar.
  ScheduleHighlightRefresh('');
end;

// ---------------------------------------------------------------------------
// Suchfeld
// ---------------------------------------------------------------------------
procedure TAnalyserFrame.SearchChange(Sender: TObject);
// 200ms-Debounce statt ApplyFilter pro Keystroke. Bei "memory" tippen
// laeuft ApplyFilter EINMAL nach Tippstopp, nicht 6x dazwischen.
// Andere Filter-Wechsel (Severity-/Type-Combo) feuern weiter sofort.
begin
  if FFilterDebounceTimer = nil then
  begin
    // Fallback wenn Setup noch nicht durch (sollte nicht vorkommen).
    ApplyFilter;
    Exit;
  end;
  FFilterDebounceTimer.Enabled := False;
  FFilterDebounceTimer.Enabled := True;
end;

// ---------------------------------------------------------------------------
// Spalten-Sortierung per Klick auf Header
// ---------------------------------------------------------------------------
procedure TAnalyserFrame.GridMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  ACol, ARow: Integer;
begin
  // Rechtsklick: Selektion auf die ANGEKLICKTE Datenzeile nachziehen,
  // BEVOR WM_CONTEXTMENU das Popup oeffnet - TCustomGrid bewegt die
  // Current-Cell nur bei mbLeft, und "Copy AI prompt" liest die
  // Selektion. Ohne das kopierte der Rechtsklick auf Zeile B den Prompt
  // der noch selektierten Zeile A (Review 2026-08-12, Logik-Dimension).
  // Der Row-Setter feuert OnSelectCell -> Hilfe-Panel folgt konsistent;
  // Klick auf Header/Leerflaeche laesst die Selektion stehen.
  if Button = mbRight then
  begin
    FResultGrid.MouseToCell(X, Y, ACol, ARow);
    if (ARow >= 1) and Assigned(FDisplayedFindings)
       and (ARow <= FDisplayedFindings.Count) then
      FResultGrid.Row := ARow;
    Exit;
  end;
  if Button <> mbLeft then Exit;
  FResultGrid.MouseToCell(X, Y, ACol, ARow);
  if ARow <> 0 then Exit; // Nur Header-Zeile
  // Alle sechs Spalten sortierbar, die Schweregrad-Spalte nach Rang (bis
  // 2026-11-28 endete das Gate bei FINDING_COL_RULE; Schluessel = Spalte).
  if (ACol < 0) or (ACol >= FINDING_COL_COUNT) then Exit;

  if FSortColumn = ACol then
    FSortDescending := not FSortDescending
  else
  begin
    FSortColumn := ACol;
    FSortDescending := False;
  end;
  ApplyFilter;
end;

// ---------------------------------------------------------------------------
// Tastatur-Shortcuts im Findings-Grid:
//   * Cursor-Up/Down navigieren via VCL-Default; OnSelectCell ruft
//     UpdateHelp automatisch - kein F3-Handler noetig.
//   * Ctrl+Alt+F = Apply Quick-Fix
//   * Ctrl+Alt+S = Insert Suppression
//   * Enter      = Goto Editor (analog Doppelklick)
// ---------------------------------------------------------------------------
procedure TAnalyserFrame.GridKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (Key = Ord('F')) and (ssCtrl in Shift) and (ssAlt in Shift) then
  begin
    // Ctrl+Alt+F = Hilfe anwenden: die erste verfuegbare Hilfe der
    // Anbieter-Registry (ApplyQuickFixForRow). Konflikt-frei mit RAD-
    // Studio-Defaults (F4 ist "Run to Cursor", Ctrl+. konfliktet mit
    // Code-Completion; Ctrl+Alt+F ist die IntelliJ-Quick-Fix-Konvention).
    // Status-Bar zeigt das Ergebnis oder den Grund.
    ApplyQuickFixForRow(FResultGrid.Row);
    Key := 0;
  end
  else if (Key = Ord('S')) and (ssCtrl in Shift) and (ssAlt in Shift) then
  begin
    // Ctrl+Alt+S = Unterdruecken: `// noinspection <RuleName>` ueber der
    // Befund-Zeile (ApplySuppressForRow). Naechster Analyse-Lauf filtert
    // den Befund weg, Ctrl+Z nimmt den Marker zurueck.
    ApplySuppressForRow(FResultGrid.Row);
    Key := 0;
  end
  else if Key = VK_RETURN then
  begin
    GridDblClick(Sender);
    Key := 0;
  end;
end;

procedure TAnalyserFrame.GridKeyUp(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  // Selektions-bewegende Tasten -> entprellte Soft-Navigation (Editor folgt).
  // VCL hat die Auswahl beim KeyDown schon bewegt, daher steht FResultGrid.Row
  // beim Timer-Tick korrekt.
  case Key of
    VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END:
      if FNavPreviewTimer <> nil then
      begin
        FNavPreviewTimer.Enabled := False;   // re-armieren: nur Ruhe-Zeile springt
        FNavPreviewTimer.Enabled := True;
      end;
  end;
end;

procedure TAnalyserFrame.NavPreviewFire(Sender: TObject);
// Idle-Tick: jetzt der Editor-Sprung zur aktuell ausgewaehlten Zeile - aber
// nur wenn sie sich seit der letzten Navigation geaendert hat.
begin
  if FNavPreviewTimer <> nil then
    FNavPreviewTimer.Enabled := False;
  if csDestroying in ComponentState then Exit;
  if FResultGrid.Row <> FLastPreviewRow then
    PreviewFindingAtRow(FResultGrid.Row);
end;

procedure TAnalyserFrame.PreviewFindingAtRow(ARow: Integer);
// Soft-Navigate zum Fund in Zeile ARow (Preview): Editor zeigt die Stelle,
// Fokus kehrt ins Grid zurueck, damit der User mit Pfeiltasten weiternavigieren
// kann. Einen .dfm-Fund zeigt der Sprung als Text und schliesst dafuer das
// Form-Modul der Unit (TIDEEditor.ShowDfmAsTextAtLine; die IDE fragt bei
// ungespeicherten Aenderungen selbst). Zentriert wird nur nach Erfolg
// (ShowFileCenteredAtLine) - sonst traefe der Caret die gerade oberste,
// fremde Datei. Highlights setzt GridSelectCell.
var
  idx     : Integer;
  Finding : TLeakFinding;
  absPath : string;
  lineNo  : Integer;
begin
  if GLiveAnalyserFrame <> Pointer(Self) then Exit;   // Lifecycle-Sentinel
  idx := ARow - 1;   // Zeile 0 = Header
  if (idx < 0) or (idx >= FDisplayedFindings.Count) then Exit;
  Finding := FDisplayedFindings[idx];
  if not Assigned(Finding) then Exit;
  absPath := Finding.FileName;
  lineNo  := StrToIntDef(Finding.LineNumber, 0);
  if (absPath = '') or (lineNo <= 0) then Exit;
  if not FileExists(absPath) then Exit;

  TIDEEditor.ShowFileCenteredAtLine(absPath, lineNo);
  if FResultGrid.CanFocus then FResultGrid.SetFocus;
  FLastPreviewRow := ARow;
end;

// ---------------------------------------------------------------------------
// Export-Buttons
// ---------------------------------------------------------------------------
// ---- Getter fuer den Export-Menu-Helper (uIDEExportMenu) ----
function TAnalyserFrame.GetCurrentBaseDir: string;
begin
  Result := FCurrentBaseDir;
end;

function TAnalyserFrame.GetResultGrid: TStringGrid;
begin
  Result := FResultGrid;
end;

function TAnalyserFrame.CurrentProfileOverride: string;
// Spiegelt den im Dock-Frame gewaehlten Profile-Eintrag wider. Wird vom
// Silent-Mode konsultiert damit eine im Dock geaenderte Combo-Auswahl auch
// ohne INI-Save fuer Silent-Runs gilt.
begin
  Result := '';
  if Assigned(FProfileCombo) and (FProfileCombo.ItemIndex >= 0) then
    Result := FProfileCombo.Items[FProfileCombo.ItemIndex];
end;

procedure TAnalyserFrame.OnWatchStatus(const Status: string);
// Vom WatchMode-Manager via TThread.Synchronize / Timer-OnTimer auf dem
// UI-Thread. Aktualisiert das Mode-Panel der Statusbar wenn moeglich.
begin
  // Lifecycle-Race: Frame koennte zerstoert worden sein waehrend ein
  // letzter Status-Push noch in der Queue lag.
  if GLiveAnalyserFrame <> Pointer(Self) then Exit;
  if Status = '' then
    StatusMode('')
  else
    // Praefix als Format-msgid statt Konkatenation (i18n-Luecken C2):
    // so kann die Uebersetzung die Marke umstellen, und Status bleibt
    // Argument - ein '%' darin ist kein Formatfehler.
    StatusMode(_('[watch] %s', [Status]));
end;

procedure TAnalyserFrame.OnWatchFindings(const FileName: string;
  Findings: TObjectList<TLeakFinding>);
// Wird auf UI-Thread aufgerufen wenn ein Watch-Worker fertig analysiert hat.
// Ersetzt die Befunde fuer EINE Datei in FAllFindings, ohne den Rest des
// Scans zu verlieren. Findings.OwnsObjects := False damit die TLeakFinding-
// Instanzen an FAllFindings (hat eigene Ownership=True) wandern.
var
  i        : Integer;
  UnitBase : string;
begin
  if GLiveAnalyserFrame <> Pointer(Self) then
  begin
    // Frame zerstoert - Liste freigeben, sonst Memory-Leak.
    if Assigned(Findings) then
      Findings.Free;
    Exit;
  end;
  if not Assigned(Findings) then Exit;

  try
  try
    // Neue Funde: ein Abbruch-Platzhalter eines frueheren Laufs gilt nicht
    // mehr (m7).
    FAbortPlaceholder := '';

    // 0) Generation der Datei ZUERST weiterdrehen (Review Charge P): Delete
    // gibt Funde frei, auf die FFileIndex zeigt. Liefe zwischen Delete und
    // dem Weiterdrehen eine Ausnahme, bliebe der Stempel stehen und der
    // naechste Sync nicht neu gebaut - mit haengenden Zeigern. Dazwischen
    // zieht niemand eine Generation, der Wert ist derselbe wie bisher.
    FFileGens.AddOrSetValue(NormalizePathForKey(FileName), NextFindingsGeneration);

    // 0b) Anzeige abkoppeln, BEVOR Delete alte Funde freigibt (2026-11-14):
    // warf ein Schritt zwischen Delete und ApplyFilter, zeigte
    // FDisplayedFindings auf freigegebene Objekte - jedes Neumalen des
    // Grids endete in 'Ungueltige Zeigeroperation'. ApplyFilter unten baut
    // die Anzeige wieder auf. Das Grid selbst bleibt bis dahin stehen
    // (Review-Runde 2026-11-14, m4): ein RowCount := 2 an dieser Stelle
    // setzte Zeile und Scroll-Lage bei JEDEM Speichern zurueck. Bis
    // ApplyFilter passt RowCount nicht zur leeren Liste - unschaedlich,
    // jeder Zell-Leser (GetCellText, GetCellSeverity, UpdateHelp, Menues,
    // Tooltip) prueft gegen FDisplayedFindings.Count.
    FDisplayedFindings.Clear;

    // 0c) Platz fuer die neuen Funde VOR dem Loeschen der alten (m9): ein
    // Wurf der Reservierung laesst die bisherigen Funde der Datei stehen;
    // danach kann das Einhaengen (TFindingDelivery.Append) nicht mehr am
    // Wachsen der Liste scheitern. Nur wachsen, nie schrumpfen.
    if FAllFindings.Capacity < FAllFindings.Count + Findings.Count then
      FAllFindings.Capacity := FAllFindings.Count + Findings.Count;

    // 1) Alte Findings fuer DIESE Datei aus FAllFindings entfernen - und
    // die ihrer Formdatei (.dfm/.lfm gleichen Namens). Der Watch-Lauf der
    // .pas liefert die DFM-Funde mit dem Pfad der Formdatei neu mit
    // (TDfmAnalysisRunner); geloescht wurde bis 2026-10-30 nur nach der
    // .pas, jeder Watch-Lauf haengte also eine weitere Kopie der DFM-Funde
    // an. Unter dem zaehlenden Baseline-Abgleich (uBaseline.
    // TBaselineMatcher) deckt ein Eintrag nur EINE Kopie - die zweite
    // erschien als neu (Review d/MethodAttr). Die Generation oben reicht
    // auch fuer die Formdatei: der Index-Stempel ist das Maximum aller
    // Generationen (FindingsStampOf), FFileIndex baut also neu.
    UnitBase := ChangeFileExt(FileName, '');
    for i := FAllFindings.Count - 1 downto 0 do
      if SameText(FAllFindings[i].FileName, FileName)
         or (TStaticFiles.IsFormFileNameAnyDialect(FAllFindings[i].FileName)
             and SameText(ChangeFileExt(FAllFindings[i].FileName, ''),
                          UnitBase)) then
        FAllFindings.Delete(i);

    // 2) Neue Findings einhaengen (Ownership-Transfer) - ohne Leck-
    // Fenster: Kapazitaet zuerst, Besitz der Quelle erst nach dem letzten
    // Add (TFindingDelivery.Append; bis 2026-11-14 ging OwnsObjects VOR der
    // Schleife aus, ein Wurf liess den Rest bei niemandem).
    TFindingDelivery.Append(FAllFindings, Findings);

    // 3) Vorab gerechnete contextHashes DIESER Datei nachziehen
    // (2026-08-28). Sie stammen aus dem letzten Voll-Scan, also aus dem
    // Stand VOR der Aenderung, die diesen Watch-Lauf ausgeloest hat -
    // stehengelassen koennten sie einen frischen Fund gegen den Hash des
    // alten Codes vergleichen und ihn faelschlich ausblenden. Laeuft VOR
    // ApplyFilter (das fragt Contains) und vor dem G2-5-Hook im
    // Worker-finally, also noch mit warmem Cache.
    if Assigned(FBaselineSet) then
      FBaselineSet.RefreshContextHashesForFile(FileName, Findings);

    // 4) UI auffrischen
    UpdateStats;
    ApplyFilter;
    StatusMode(_('[watch] updated %s (%d findings)',
      [ExtractFileName(FileName), Findings.Count]));
  except
    // Auf erschoepftem Stapel nichts mehr umbauen - sofort weiter.
    if ExceptObject is EStackExhausted then raise;
    // Fehlerpfad (m4): Kacheln und Anzeige aus FAllFindings neu aufbauen -
    // die Funde der uebrigen Dateien sind intakt; scheitert auch das, leer
    // mit Platzhalterzeile. Die Meldung schreibt der Watch-Manager
    // (TWatchAnalyzer.DeliverResults).
    try
      UpdateStats;
      ApplyFilter;
    except
      on EStackExhausted do raise;
    else
      FDisplayedFindings.Clear;
      ShowDisplayPlaceholder;
    end;
    raise;
  end;
  finally
    Findings.Free;
  end;
end;

procedure TAnalyserFrame.SnapshotFilterItems;
var
  i : Integer;
begin
  SetLength(FAllSeverityItems, FFilterCombo.Items.Count);
  for i := 0 to FFilterCombo.Items.Count - 1 do
  begin
    FAllSeverityItems[i].Display := FFilterCombo.Items[i];
    // Sentinel-Separatoren werden mit Tag = -1 angelegt; Pointer-Cast
    // erhaelt das durch Integer-Roundtrip.
    FAllSeverityItems[i].ModeOrd := Integer(FFilterCombo.Items.Objects[i]);
  end;
  SetLength(FAllTypeItems, FTypeCombo.Items.Count);
  for i := 0 to FTypeCombo.Items.Count - 1 do
  begin
    FAllTypeItems[i].Display := FTypeCombo.Items[i];
    FAllTypeItems[i].ModeOrd := Integer(FTypeCombo.Items.Objects[i]);
  end;
end;

procedure TAnalyserFrame.RebuildFilterCombos;
// Reduziert FFilterCombo + FTypeCombo auf Eintraege deren Mode/Type in
// FAllFindings mindestens einen Treffer hat. 'All' und 'Detector Review'
// bleiben immer drin. Separatoren (ModeOrd = -1) werden im ersten Pass
// vorlaufig behalten und im zweiten Pass weggeworfen wenn sie keinen
// folgenden Detail-Eintrag mehr haben (vermeidet '--- Errors ---'-
// Header ohne darunter liegende Items).
//
// NACH DEM NEUAUFBAU STEHEN BEIDE COMBOS AUF 'All' (Index 0 - der
// fmAll/tfAll-Eintrag wird immer behalten und steht per Snapshot-Ordnung
// vorn, Separatoren koennen nicht davor rutschen). Nutzerentscheid
// 2026-08-12, identisch in der Standalone-EXE umgesetzt: ein Scan startet
// immer mit ungefilterter Liste. Die fruehere Restaurierung der vorigen
// Auswahl ist entfallen - ein stehengebliebener Filter las sich nach dem
// Scan wie "kaum Funde", obwohl nur der alte Filter noch griff.
//
// WER DAS AUFRUFT, UEBERNIMMT DEN RESET AUF 'All'. Inzwischen sind das
// drei Stellen: PopulateFindings (Nach-Scan), ClearAllFindings
// (Hard-Reset) und ToggleBaselineOnlyNew. Bei allen dreien ist der Reset
// gewollt - die Befundmenge wechselt jedes Mal komplett. Der Kommentar
// nannte bis 2026-08-19 noch einen einzigen Aufrufer.
var
  Item : TFilterComboItem;
  Filtered : TArray<TFilterComboItem>;
  CountSrc : TList<TLeakFinding>;
  OwnedSrc : TList<TLeakFinding>;
begin
  if FAllFindings = nil then Exit;
  if Length(FAllSeverityItems) = 0 then Exit;

  // Zaehlbasis: baseline-bereinigt via BuildCountSource (Konsistenz-
  // Vertrag mit dem Grid, Review-Blocker 2026-08-12; Kacheln zaehlen
  // bewusst weiter die Gesamtmenge, die Statuszeile benennt die
  // ausgeblendete Anzahl). BuildCountSource ist selbst ausnahme-fest
  // (im Fehlerfall bleibt OwnedSrc nil, nil.Free ist ein No-op);
  // das try/finally hier sichert die Freigabe ueber die Reduktion.
  CountSrc := BuildCountSource(OwnedSrc);
  try

  // ---- Severity-Filter: geteilte Reduktion (uFindingFilter) ----
  // Mit tfAll, weil dieser Neuaufbau zugleich der Reset BEIDER Combos
  // auf 'All' ist. Der fruehere Zwei-Pass-Inline-Code (Orphan-Trenner)
  // lebt seit 2026-09-06 in ReduceSeverityItems - geteilt mit der EXE.
  Filtered := TFindingFilter.ReduceSeverityItems(FAllSeverityItems,
    CountSrc, tfAll);

  FFilterCombo.Items.BeginUpdate;
  try
    FFilterCombo.Clear;
    for Item in Filtered do
      FFilterCombo.Items.AddObject(Item.Display, TObject(Item.ModeOrd));
  finally
    FFilterCombo.Items.EndUpdate;
  end;
  FFilterCombo.ItemIndex := 0;
  // DEN CACHE MITZIEHEN, nicht nur die Anzeige: programmatisches
  // ItemIndex feuert kein OnChange, und ApplyFilter liest NICHT die
  // Combo, sondern FFilterMode (anders als die EXE, die direkt die Combo
  // liest). Ohne diese Zeile zeigte die Combo 'All', waehrend der alte
  // Filter weiter griff - Grid leer trotz vier Funden, Fehlerbild vom
  // 2026-08-12. FFilterKind braucht keinen Reset: es wird nur bei
  // fmSingleKind gelesen.
  FFilterMode := fmAll;
  // Der Helfer filtert gegen seinen eigenen Schnappschuss - nach jedem
  // Umbau der Items muss er ihn neu ziehen.
  if Assigned(FFilterSearch) then FFilterSearch.Resync;

  // ---- Type-Combo ----
  FTypeCombo.Items.BeginUpdate;
  try
    FTypeCombo.Clear;
    for Item in FAllTypeItems do
    begin
      if (Item.ModeOrd = Ord(tfAll))
         or (TFindingFilter.CountForType(CountSrc,
                                         TTypeFilter(Item.ModeOrd)) > 0) then
        FTypeCombo.Items.AddObject(Item.Display, TObject(Item.ModeOrd));
    end;
  finally
    FTypeCombo.Items.EndUpdate;
  end;
  FTypeCombo.ItemIndex := 0;
  // Gleicher Grund wie oben bei FFilterMode: der Typ-Filter wirkt ueber
  // den Cache, nicht ueber die Combo.
  FTypeFilter := tfAll;

  finally
    OwnedSrc.Free;
  end;
end;

function TAnalyserFrame.BuildCountSource(
  out AOwned: TList<TLeakFinding>): TList<TLeakFinding>;
// Der Rumpf (Filtern, Ausnahme-Festigkeit) liegt seit 2026-10-14 in
// TBaselineSet.NewOnly - byte-gleich mit der EXE, einmal getestet. Hier
// nur noch die Wirts-Frage, ob der Filter ueberhaupt an ist.
begin
  AOwned := nil;
  Result := FAllFindings;
  if not BaselineFilterActive then Exit;
  Result := FBaselineSet.NewOnly(FAllFindings, AOwned);
end;

procedure TAnalyserFrame.RebuildSeverityComboForView;
// BEWUSST EINSEITIG: die Type-Combo wird nicht von der Severity-Auswahl
// reduziert (zirkelfreie Reduktion), und der SUCHTEXT geht nicht in die
// Sicht ein - er aendert sich je Tastendruck, die Combo flatterte.
// Pendant in der EXE: TForm2.RebuildSeverityComboForView (dort liest
// ApplyFilter die Combo direkt; hier sind FFilterMode/FFilterKind die
// Wahrheit und werden beim Rueckfall mitgesetzt).
var
  Filtered : TArray<TFilterComboItem>;
  CountSrc : TList<TLeakFinding>;
  OwnedSrc : TList<TLeakFinding>;
  Item     : TFilterComboItem;
  KeepTag  : Integer;
  i        : Integer;
begin
  if FAllFindings = nil then Exit;
  if Length(FAllSeverityItems) = 0 then Exit;

  // Auswahl-Erhalt ueber den TAG aus den FELDERN - sie sind die
  // Filter-Wahrheit dieses Wirts (ApplyFilter liest nie die Combo).
  if FFilterMode = fmSingleKind then
    KeepTag := TFindingFilter.KIND_TAG_BASE + Ord(FFilterKind)
  else
    KeepTag := Ord(FFilterMode);

  CountSrc := BuildCountSource(OwnedSrc);
  try
    Filtered := TFindingFilter.ReduceSeverityItems(FAllSeverityItems,
      CountSrc, FTypeFilter);
  finally
    OwnedSrc.Free;
  end;

  FFilterCombo.Items.BeginUpdate;
  try
    FFilterCombo.Clear;
    for Item in Filtered do
      FFilterCombo.Items.AddObject(Item.Display, TObject(Item.ModeOrd));
  finally
    FFilterCombo.Items.EndUpdate;
  end;
  FFilterCombo.ItemIndex := 0;
  FFilterMode := fmAll;                 // Rueckfall - ApplyFilter liest das Feld
  for i := 0 to FFilterCombo.Items.Count - 1 do
    if Integer(FFilterCombo.Items.Objects[i]) = KeepTag then
    begin
      FFilterCombo.ItemIndex := i;
      // Felder zur erhaltenen Auswahl zurueckdrehen (FFilterKind ist
      // bei Nicht-SingleKind-Tags ohne Bedeutung und bleibt stehen).
      if TFindingFilter.KindFromTag(KeepTag, FFilterKind) then
        FFilterMode := fmSingleKind
      else
        FFilterMode := TFilterMode(KeepTag);
      Break;
    end;
  // Schnappschuss + Commit-Gedaechtnis des Fuzzy-Helfers der neuen
  // Anzeige nachziehen (Vertrag wie in RebuildFilterCombos).
  if Assigned(FFilterSearch) then FFilterSearch.Resync;
end;

procedure TAnalyserFrame.ShowDisplayPlaceholder;
// FDisplayedFindings ist hier leer (Aufrufer) -> PopulateGridFromDisplayed
// setzt RowCount 2 und die Platzhalterzeile. FGridUpdating wie in ApplyFilter:
// die Zeilen-Klemmung feuert GridSelectCell, der Waechter unterdrueckt die
// Kopier-Seiteneffekte.
begin
  if not Assigned(FResultGrid) or not Assigned(FDisplayedFindings) then Exit;
  FGridUpdating := True;
  try
    try
      if Assigned(FClipCopyTimer) then
        FClipCopyTimer.Enabled := False;
      PopulateGridFromDisplayed;
      UpdateHelp(FResultGrid.Row);
    except
      // Nothilfe im Fehlerpfad - darf die eigentliche Ausnahme nicht ersetzen.
    end;
  finally
    FGridUpdating := False;
  end;
end;

procedure TAnalyserFrame.ResetToEmptyAfterFailure;
begin
  try
    TFindingDelivery.Discard(FDisplayedFindings, FAllFindings);
  except
  end;
  FFindingsGen := NextFindingsGeneration;
  try
    if Assigned(FFileGens) then FFileGens.Clear;
    if Assigned(FBaselineSet) then FBaselineSet.ReleaseContextHashes;
  except
  end;
  ShowDisplayPlaceholder;
  try
    UpdateStats;
    // Fundzahl der leeren Liste - ohne ApplyFilter stuende sonst die Zahl
    // des verworfenen Stands im Findings-Panel (Review-Runde 2026-11-14).
    StatusFindings(Format(_('%d / %d findings'), [0, 0]));
  except
  end;
end;

procedure TAnalyserFrame.DiscardResultsAfterAbort(const AReason: string);
begin
  FAbortPlaceholder := AReason;
  try
    if Assigned(GHighlighter) then GHighlighter.Clear;
    if Assigned(GAnnotationOverlay) then GAnnotationOverlay.HideOverlay;
  except
  end;
  ResetToEmptyAfterFailure;
  try
    RebuildFilterCombos;
  except
  end;
end;

procedure TAnalyserFrame.ReleaseResultsBeforeBulkScan;
begin
  try
    if Assigned(GHighlighter) then GHighlighter.Clear;
    if Assigned(GAnnotationOverlay) then GAnnotationOverlay.HideOverlay;
    ClearAllFindings;
  except
    // Freigabe vor dem Lauf ist eine Entlastung, kein Vorbedingung: der Lauf
    // startet trotzdem (ClearAllFindings koppelt die Anzeige zuerst ab -
    // der Stand ist auch nach einem Wurf konsistent).
  end;
  TAnalysisSession.ReleaseTransientCaches;
end;

procedure TAnalyserFrame.ReportDisplayFault(const AMsg: string);
begin
  try
    StatusMode(Format(_('Display reset after an error: %s'), [AMsg]));
  except
  end;
end;

procedure TAnalyserFrame.WMScaDisplayReset(var Message: TMessage);
// Ausserhalb des Paints: Anzeige-Liste leer, Platzhalterzeile, Meldung.
// FAllFindings bleibt - ein Filterwechsel baut die Anzeige neu auf.
begin
  FDisplayResetPending := False;
  if not FDisplayFault then Exit;   // ApplyFilter kam zuvor
  // Der Reset ist verbraucht (m6): scheitert das Malen danach erneut,
  // bleibt es bis zum naechsten ApplyFilter gesperrt (GridDrawCell).
  FDisplayResetUsed := True;
  try
    if Assigned(FDisplayedFindings) then FDisplayedFindings.Clear;
  except
  end;
  ShowDisplayPlaceholder;
  FDisplayFault := False;
  ReportDisplayFault(FDisplayFaultMsg);
  if Assigned(FResultGrid) then
    FResultGrid.Invalidate;
end;

procedure TAnalyserFrame.PopulateFindings(
  const findings: TObjectList<TLeakFinding>; const BaseDir: string);
// Ausnahmefest seit 2026-11-14 (OOM-Diagnose, 'Pointer-Fehler' nach 'Zu
// wenig Arbeitsspeicher'): bis dahin gab FAllFindings.Clear die alten Funde
// frei, waehrend FDisplayedFindings sie noch hielt, und ein Wurf im Nachlauf
// liess die Anzeige auf freigegebene Objekte zeigen. Jetzt: Anzeige zuerst
// abkoppeln, Funde ohne Leck-Fenster uebernehmen (TFindingDelivery), und
// scheitert der Nachlauf, ist das Dock konsistent LEER und die Ausnahme
// geht in HandleScanDones Fehlerkanal.
begin
  // Spitze senken: der Text-Cache des Scans wird nur fuer die contextHashes
  // einer geladenen Baseline gebraucht (PrepareContextHashes unten); ohne
  // 'nur neue Funde' rechnet PrepareContextHashes nichts (keine Context-
  // Keys) und niemand im Nachlauf liest Quelltext - das Ergebnis ist
  // identisch, nur ~0,25 GB Korpustext liegen nicht mehr waehrend der
  // Uebergabe im 32-Bit-Prozess. HandleScanDone ruft den Hook danach ohnehin.
  if not (Assigned(FRepoSettings) and FRepoSettings.BaselineOnlyNew) then
    TAnalysisSession.ReleaseTransientCaches;
  // Neue Funde: ein Abbruch-Platzhalter eines frueheren Laufs gilt nicht
  // mehr (m7).
  FAbortPlaceholder := '';
  // Generation ZUERST: FFileIndex zeigt gleich auf freigegebene Funde; der
  // naechste Sync baut damit sicher neu (Lehre aus OnWatchFindings).
  FFindingsGen := NextFindingsGeneration;
  FFileGens.Clear;
  FCurrentBaseDir := BaseDir;
  try
    // Anzeige abkoppeln -> alte Funde frei -> neue ohne Leck-Fenster
    // uebernehmen. Wirft es, besitzt die Quelle (Worker) weiter alle neuen
    // Funde und gibt sie frei; Anzeige und FAllFindings sind leer.
    TFindingDelivery.Deliver(FDisplayedFindings, FAllFindings, findings);
  except
    // Nur im Fehlerpfad auf die Platzhalterzeile (Review-Runde 2026-11-14,
    // m4): im Normalweg baut ApplyFilter unten das Grid um und behaelt
    // Zeile und Scroll-Lage - ein RowCount := 2 VOR ApplyFilter setzte sie
    // bei jedem Lauf zurueck. Bis dahin passt RowCount nicht zur leeren
    // Anzeige-Liste; unschaedlich, jeder Zell-Leser prueft gegen deren
    // Count.
    ResetToEmptyAfterFailure;
    raise;
  end;
  FFindingsGen := NextFindingsGeneration;
  try
    UpdateStats;
    // Baseline-Set fuer den "nur neue Funde"-Filter frisch laden (basiert auf
    // FRepoSettings, das PrepareAnalysis/SetupForRun vor dem Scan neu geladen
    // hat) - vor ApplyFilter, damit der erste Rebuild schon filtert.
    RefreshBaselineSet;
    // SCAN-NACHLAUF (2026-08-28): die contextHashes der Funde EINMAL
    // rechnen - der Anzeige-Filter darf pro Fund keine Datei lesen, deshalb
    // hier und nicht in TBaselineSet.Contains. Ohne den Aufruf verliert der
    // Filter nur seine zweite Match-Quelle; ohne geladene Baseline mit
    // contextHashes kostet er nichts. Seit E4 C (2026-11-14) ist der
    // Text-Cache hier NICHT mehr warm (die Unterdrueckung gibt jede Datei
    // frei): mit 'nur neue Funde' liest PrepareContextHashes jede Fund-Datei
    // neu, Datei fuer Datei - auf dem UI-Thread (wir laufen im Synchronize
    // von DeliverResults); spuerbar nur bei sehr grossen Scans.
    if Assigned(FBaselineSet) then
      FBaselineSet.PrepareContextHashes(FAllFindings);
    // Filter-Combos auf Eintraege mit > 0 Treffern reduzieren - vor
    // ApplyFilter damit die anschliessende Filterung schon gegen die
    // ggf. zurueckgesetzte Auswahl arbeitet.
    RebuildFilterCombos;
    ApplyFilter;
  except
    // Konsistent leer statt halb befuellt; HandleScanDone meldet.
    ResetToEmptyAfterFailure;
    raise;
  end;
  // ApplyFilter -> HighlightAllFindingsInFile baut die Multi-File-Marker
  // bereits sauber neu auf (SetAllFindings ersetzt den gesamten internen
  // State). Ein zusaetzlicher GHighlighter.Clear ist nicht mehr noetig -
  // er wuerde die gerade gesetzten Marker sofort wieder loeschen.
  // (Befund-Spiegelung in IDE-Messages-Toolbar ist deaktiviert -
  //  siehe Kommentar am Ende von ApplyFilter.)
end;

// ScoreToGrade/GradeMeaning/BuildScoreHint leben seit der Caption-
// Paritaet 2026-08-14 in uIDEStatsTiles (TStatsTilesBuilder) - EXE und
// Plugin teilen Skala UND Tooltip-Wortlaut aus einer Quelle.

// Setzt Hint-Property rekursiv auf C und seine TWinControl-Children.
// Notwendig weil der Tile aus mehreren ueberlagerten Labels besteht und
// der Tooltip auf jedem Sub-Control sichtbar sein muss.
procedure SetHintRecursive(C: TControl; const NewHint: string);
var
  i  : Integer;
  WC : TWinControl;
begin
  if C = nil then Exit;
  C.Hint := NewHint;
  if C is TWinControl then
  begin
    WC := TWinControl(C);
    for i := 0 to WC.ControlCount - 1 do
      SetHintRecursive(WC.Controls[i], NewHint);
  end;
end;

procedure TAnalyserFrame.UpdateStats;
// Befuellt die Sonar-Style Tiles mit Severity-, Typ-Aufteilung und
// Quality-Score. Jede Kachel hat ihr eigenes Count-Label - keine
// Indirektion, keine Truncation, keine OnDraw-Logik.
//
// Quality-Score-Gewichte (gewichtete Summe, niedriger = besser):
//   Vulnerability=10, Error=7, Hotspot=5, Warning=3, Hint=1, FileErr=2
//
// Anzeige seit 2026-05: roher Score wird auf Letter-Grade A..E gemappt
// (TStatsTilesBuilder.ScoreToGrade). Die Kachel zeigt nur den Buchstaben, die
// Rohzahl + Severity-Breakdown landen im Tooltip - skaliert besser bei
// grossen Projekten und macht die Aussage wahrnehmungs-konstant.
const
  W_VULN     = 10;
  W_ERROR    = 7;
  W_HOTSPOT  = 5;
  W_WARNING  = 3;
  W_HINT     = 1;
  W_FILEERR  = 2;
var
  f                 : TLeakFinding;
  nErr, nWarn, nHint, nFileErr : Integer;
  nBug, nVuln, nHot, nDup      : Integer;
  nCyclo                       : Integer;
  score                        : Integer;
  grade                        : string;
  scoreHint                    : string;
  scoreTile                    : TControl;
begin
  nErr  := 0; nWarn := 0; nHint := 0; nFileErr := 0;
  nBug  := 0; nVuln := 0; nHot  := 0; nDup := 0;
  nCyclo := 0;

  // Severity- und Typ-Aufteilung sind UNABHAENGIG: jeder Befund zaehlt
  // in genau einer Severity-Bucket UND in genau einer Type-Bucket.
  for f in FAllFindings do
  begin
    if f.FindingType = ftFileError then
      Inc(nFileErr)
    else
      case f.Severity of
        lsError   : Inc(nErr);
        lsWarning : Inc(nWarn);
        lsHint    : Inc(nHint);
      end;

    case f.FindingType of
      ftBug             : Inc(nBug);
      ftVulnerability   : Inc(nVuln);
      ftSecurityHotspot : Inc(nHot);
      ftCodeDuplication : Inc(nDup);
      // ftCodeSmell zaehlt nur via Severity (nHint/nWarn) - keine eigene
      // Tile, kein eigener Score-Faktor (Smell-Gewicht steckt in der
      // Severity-Tabelle).
    end;

    // Detector-spezifischer Bucket: Cyclomatic Complexity. Zaehlt
    // ZUSAETZLICH zur Hint-Severity und CodeSmell-Type, gibt aber eine
    // eigene Kachel - macht das Refactoring-Ziel auf einen Blick sichtbar.
    if f.Kind = fkCyclomaticComplexity then
      Inc(nCyclo);
  end;

  score := nVuln    * W_VULN     +
           nErr     * W_ERROR    +
           nHot     * W_HOTSPOT  +
           nWarn    * W_WARNING  +
           nHint    * W_HINT     +
           nFileErr * W_FILEERR;

  if not Assigned(FTileError) then Exit;

  // Severity-Buckets: Fehler / Warnungen / Hinweise / Ausnahmen
  FTileError.Caption    := IntToStr(nErr);
  FTileWarn.Caption     := IntToStr(nWarn);
  FTileHint.Caption     := IntToStr(nHint);
  FTileFileSev.Caption  := IntToStr(nFileErr);

  // Type-Buckets: Bugs / Sicherheit / Duplikate (Smell + Hotspot ohne Kachel,
  // zaehlen aber weiterhin in den Quality-Score)
  FTileBug.Caption      := IntToStr(nBug);
  FTileVuln.Caption     := IntToStr(nVuln);
  FTileDup.Caption      := IntToStr(nDup);

  // Detector-spezifisch
  if Assigned(FTileCyclomatic) then
    FTileCyclomatic.Caption := IntToStr(nCyclo);

  // Codequalitaet: Letter-Grade-Anzeige + Detail im Tooltip.
  // Kachel zeigt nur den Buchstaben (A..E) - eine rohe Zahl wuerde bei
  // grossen Projekten 4-/5-stellig werden und ist ohne Skala unleserlich.
  // Tooltip listet Score + Breakdown, sodass der User per Hover die
  // Roh-Werte sieht. Schwellwerte aus analyser.ini [Score].
  var
    abMax, bcMax, cdMax: Integer;
  if Assigned(FRepoSettings) then
  begin
    abMax := FRepoSettings.ScoreThresholdB;
    bcMax := FRepoSettings.ScoreThresholdC;
    cdMax := FRepoSettings.ScoreThresholdD;
  end
  else
  begin
    abMax := 50;
    bcMax := 200;
    cdMax := 500;
  end;
  grade := TStatsTilesBuilder.ScoreToGrade(score, abMax, bcMax, cdMax);
  FTileScore.Caption := grade;

  // Tooltip-Wortlaut kommt aus der geteilten Quelle (uIDEStatsTiles) -
  // identisch mit der EXE (Caption-Paritaet 2026-08-14).
  var Counters: TScoreCounters;
  Counters.Score      := score;
  Counters.Errors     := nErr;
  Counters.Warnings   := nWarn;
  Counters.Hints      := nHint;
  Counters.Vulns      := nVuln;
  Counters.Hotspots   := nHot;
  Counters.FileErrors := nFileErr;
  Counters.GradeBMax  := abMax;
  Counters.GradeCMax  := bcMax;
  Counters.GradeDMax  := cdMax;
  scoreHint := TStatsTilesBuilder.BuildScoreHint(grade, Counters);

  // Hint rekursiv setzen: Tile-Container + alle Subcontrols (TopRow,
  // IconLbl, CountLbl, CapLbl) - sonst wuerde Hover auf Glyph oder
  // Caption keinen Tooltip zeigen.
  if Assigned(FTileScore.Parent) and Assigned(FTileScore.Parent.Parent) then
  begin
    scoreTile := FTileScore.Parent.Parent;
    SetHintRecursive(scoreTile, scoreHint);
  end;
end;

// ---------------------------------------------------------------------------
// Hilfe-Hinweis
// ---------------------------------------------------------------------------
class function TAnalyserFrame.FixHint(const Finding: TLeakFinding): TFixHint;
// Thin-Wrapper - delegiert an den zentralen Resolver in uFixHint.
// Vorher: ~400 Zeilen redundanter case-Block, der zudem fkDuplicateBlock
// nicht abdeckte (kein Hinweistext fuer dupliziete Bloecke). Jetzt:
// alle 21 Finding-Kinds via uFixHint.TFixHintResolver garantiert abgedeckt.
begin
  Result := TFixHintResolver.FixHint(Finding);
end;

procedure TAnalyserFrame.UpdateHelp(Row: Integer);
// Thin wrapper - die ganze Display-Logik ist in TFindingHintPanel
// gekapselt. Wir verwalten hier nur den Row-zu-Finding-Lookup.
var
  Idx : Integer;
begin
  if not Assigned(FHintPanel) then Exit;
  Idx := Row - 1;
  if (Idx < 0) or (Idx >= FDisplayedFindings.Count) then
    FHintPanel.ShowPlaceholder
  else
    FHintPanel.ShowFinding(FDisplayedFindings[Idx]);
end;

procedure TAnalyserFrame.GridSelectCell(Sender: TObject; ACol, ARow: Integer;
  var CanSelect: Boolean);
// Klick oder Cursor auf eine Zeile: Hilfetext sofort aktualisieren, die
// Befund-Zeilen derselben Datei im Editor markieren (entprellt, Tier A1)
// und den Claude-Prompt in die Zwischenablage legen - Letzteres seit
// 2026-08-03 ebenfalls ENTPRELLT, siehe unten.
//
// Diese Routine laeuft bei JEDEM Auswahlwechsel. Was hier steht, zahlt der
// Nutzer bei gehaltener Pfeiltaste rund dreissigmal je Sekunde - also
// gehoert hierher nur, was sofort sichtbar sein muss.
var
  idx     : Integer;
  Finding : TLeakFinding;
begin
  CanSelect := True;
  // Programmatischer Umbau (ApplyFilter setzt RowCount, die VCL klemmt
  // die Selektion): keine Seiteneffekte fuer eine Zeile, die niemand
  // angeklickt hat - kein Highlight-Refresh, vor allem KEIN Kopier-Timer.
  if FGridUpdating then Exit;
  UpdateHelp(ARow);

  idx := ARow - 1; // Zeile 0 = Header
  if (idx < 0) or (idx >= FDisplayedFindings.Count) then Exit;
  Finding := FDisplayedFindings[idx];

  // Editor-Line-Highlights: alle Befunde der gleichen Datei mit Stripe
  // markieren. Wenn die Datei nicht offen ist, malt GHighlighter beim
  // naechsten Oeffnen. Debounce: bei Pfeiltasten-Hold kollabieren viele
  // Aufrufe zu einem Rebuild nach Idle (Konzept Tier A1).
  ScheduleHighlightRefresh(Finding.FileName);

  // Zwischenablage-Kopie ENTPRELLT (2026-08-03). Sie stand frueher hier und
  // lief bei jedem Auswahlwechsel sofort - bei gehaltener Pfeiltaste rund
  // 30x je Sekunde, jedes Mal ein systemweiter Clipboard-Write und, sobald
  // es fuer die Regel einen Quick-Fix-Provider gab (bis 2026-10-10), ein
  // LoadFromFile der KOMPLETTEN Quelldatei.
  //
  // Damit faellt auch das Application.ProcessMessages weg, das hier stand:
  // es diente einzig dazu, das Help-Panel vor dem blockierenden
  // Clipboard-Write sichtbar zu machen. Kein Pumpen mehr heisst auch keine
  // Re-Entrancy mitten in der Auswahl - der Sentinel- und Bounds-Recheck,
  // den es dafuer brauchte, entfaellt ersatzlos. Er wandert nicht mit,
  // sondern wird im Timer-Tick neu und sauber gemacht, wo er hingehoert.
  // Kein Assigned-Fallback: der Timer entsteht in InitDebounceTimers VOR
  // der Handler-Verdrahtung, ein "Notnagel ohne Timer" war toter Code -
  // und haette ausgerechnet das un-entprellte Altverhalten reaktiviert
  // (Review 2026-08-12).
  if Assigned(FClipCopyTimer) then
  begin
    FClipCopyTimer.Enabled := False;   // neu bewaffnen
    FClipCopyTimer.Enabled := True;
  end;
end;

procedure TAnalyserFrame.ClipCopyFire(Sender: TObject);
// Die Auswahl steht - jetzt die eine Kopie, fuer die AKTUELLE Zeile.
// Bewusst nicht fuer die Zeile, die den Timer bewaffnet hat: waehrend der
// 120 ms kann sich die Auswahl weiterbewegt haben, und kopiert gehoert das,
// worauf der Nutzer stehengeblieben ist.
var
  idx : Integer;
begin
  if Assigned(FClipCopyTimer) then
    FClipCopyTimer.Enabled := False;
  if csDestroying in ComponentState then Exit;
  // Lifecycle-Sentinel wie im Navigations-Tick: zwischen Bewaffnen und
  // Feuern kann der Dock geschlossen oder FDisplayedFindings von einem
  // fertig werdenden Async-Scan ersetzt worden sein.
  if GLiveAnalyserFrame <> Pointer(Self) then Exit;
  idx := FResultGrid.Row - 1;
  if (idx < 0) or (idx >= FDisplayedFindings.Count) then Exit;
  CopyFindingToClipboard(FDisplayedFindings[idx]);
end;

procedure TAnalyserFrame.CopyFindingToClipboard(F: TLeakFinding);
// KLICK-Pfad hinter dem Kopier-Timer. Was (und ob) kopiert wird,
// entscheidet [UI] ClipboardOnClick (Nutzerentscheid 2026-08-12):
//   fcmNone (Default) - nichts: kein Write, keine Statusmeldung, kein
//                       Datei-Load; die Zwischenablage gehoert dem Nutzer.
//   fcmJiraMini       - Mini-Issue aus uFindingCopyText.
//   fcmClaudePrompt   - der Claude-Prompt (CopyClaudePromptToClipboard).
var
  Mode : TFindingCopyMode;
begin
  if not Assigned(F) then Exit;

  Mode := fcmNone;
  if Assigned(FRepoSettings) then
    Mode := FindingCopyModeFromInt(FRepoSettings.ClipboardOnClick);

  case Mode of
    fcmJiraMini:
    begin
      CopyJiraIssueToClipboard(F);
    end;
    fcmClaudePrompt:
    begin
      CopyClaudePromptToClipboard(F);
    end;
  else
  begin
    // fcmNone: bewusst gar nichts.
    Exit;
  end;
  end;
end;

const
  // Tag der dynamischen Grid-Menuepunkte aus uFindingActions: der Trenner
  // traegt GRID_ACTION_TAG - 1, die Aktionen GRID_ACTION_TAG + Index. Die
  // festen Eintraege (Copy AI prompt / Copy Jira issue) haben Tag 0.
  GRID_ACTION_TAG = 7000;

procedure TAnalyserFrame.GridMenuPopup(Sender: TObject);
// Ohne gueltige Befund-Zeile ist die Kopier-Geste sinnlos - Eintraege
// deaktivieren (Muster wie das EXE-Grid-Menue in GridMenuPopup).
//
// Danach die Aktionen FREMDER Anbieter (uFindingActions, Konzept
// Quellstellen Abschnitt 15 H1): je Popup frisch erfragt, hinter einem
// Trenner angehaengt, beim naechsten Popup wieder abgeraeumt. Ein
// deaktivierter Eintrag traegt seinen Grund in der Beschriftung - der
// Benutzer soll sehen, WARUM sich eine Stelle nicht umformen laesst.
// Ein Anbieter, der beim Erfragen wirft, nimmt nur seine Eintraege mit,
// nicht das Menue.
var
  HasRow : Boolean;
  i      : Integer;
  F      : TLeakFinding;
  Model  : TFindingMenuModel;
begin
  HasRow := Assigned(FDisplayedFindings)
        and (FResultGrid.Row >= 1)
        and (FResultGrid.Row <= FDisplayedFindings.Count);
  for i := FGridMenu.Items.Count - 1 downto 0 do
    if FGridMenu.Items[i].Tag >= GRID_ACTION_TAG - 1 then
      FGridMenu.Items[i].Free;
  for i := 0 to FGridMenu.Items.Count - 1 do
  begin
    FGridMenu.Items[i].Enabled := HasRow;
  end;
  FGridActions := nil;
  if not HasRow then Exit;
  F := FDisplayedFindings[FResultGrid.Row - 1];
  if not Assigned(F) then Exit;

  // Stufe C (Konzept Editor-Gluehbirne 2026-10-06): dasselbe Modell wie
  // das Editor-Kontextmenue, hier ohne Kopfzeile (ein Fund je Popup).
  Model := BuildFindingMenuModel(TArray<TLeakFinding>.Create(F),
    [moLeadingSeparator]);
  for i := 0 to High(Model.Errors) do
    StatusMode(Format(_('Finding actions: provider failed - %s'),
      [Model.Errors[i]]));
  FGridActions := Model.Actions;
  if Model.IsEmpty then Exit;
  FillPopupFromModel(FGridMenu, Model, GridMenuActionClick, GRID_ACTION_TAG,
    FGridMenu, nil);
end;

procedure TAnalyserFrame.GridMenuActionClick(Sender: TObject);
var
  Idx     : Integer;
  Failure : string;
begin
  if not (Sender is TMenuItem) then Exit;
  Idx := TMenuItem(Sender).Tag - GRID_ACTION_TAG;
  if (Idx < 0) or (Idx > High(FGridActions)) then Exit;
  if not RunFindingAction(FGridActions[Idx], Sender, Failure)
     and (Failure <> '') then
    StatusMode(Failure);
end;

function TAnalyserFrame.RunFindingAction(const A: TFindingAction;
  Sender: TObject; out AFailure: string): Boolean;
begin
  Result   := False;
  AFailure := '';
  if not Assigned(A.Execute) then Exit;
  try
    A.Execute(Sender);
    Result := True;
  except
    on EStackExhausted do raise;
    on EAbort do raise;   // ein stiller Abbruch ist keine Statusmeldung wert
    on E: Exception do
      AFailure := Format(_('Finding action failed: %s'), [E.Message]);
  end;
end;

procedure TAnalyserFrame.GridMenuCopyPromptClick(Sender: TObject);
// Explizite Absicht - kopiert wie die EXE IMMER, unabhaengig von
// [UI] ClipboardOnClick (die Option regelt nur die automatische Kopie
// beim Zeilen-Klick). Inhalt wie in der EXE: der Prompt.
var
  idx : Integer;
begin
  idx := FResultGrid.Row - 1;
  if (idx < 0) or (idx >= FDisplayedFindings.Count) then Exit;
  CopyClaudePromptToClipboard(FDisplayedFindings[idx]);
end;

procedure TAnalyserFrame.GridMenuCopyJiraClick(Sender: TObject);
// Geschwister von GridMenuCopyPromptClick fuer das Jira-Mini-Issue.
// Kopiert wie dort IMMER, unabhaengig von [UI] ClipboardOnClick.
var
  idx : Integer;
begin
  idx := FResultGrid.Row - 1;
  if (idx < 0) or (idx >= FDisplayedFindings.Count) then Exit;
  CopyJiraIssueToClipboard(FDisplayedFindings[idx]);
end;

procedure TAnalyserFrame.CopyJiraIssueToClipboard(F: TLeakFinding);
// Der Textbau steht bewusst VOR dem try (wie im Claude-Zwilling): der
// stille except gehoert dem Clipboard-Write, ein Fehler beim Bauen soll
// nicht lautlos verschwinden.
var
  Text : string;
begin
  if not Assigned(F) then Exit;
  Text := TFindingCopyText.Build(F, fcmJiraMini, FixHint(F));
  try
    Clipboard.AsText := Text;
    if Assigned(FStatusBar) then
      StatusMode(Format(
        _('Jira mini issue copied to clipboard: %s, line %s (%s)'),
        [ExtractFileName(F.FileName), F.LineNumber, F.SeverityText]));
  except
    // Clipboard kann unter bestimmten IDE-Modi blockiert sein -
    // silent skip, wie im Claude-Pfad. EmptyExcept steht datei-weit
    // in der noinspection-Liste.
  end;
end;

procedure TAnalyserFrame.CopyClaudePromptToClipboard(F: TLeakFinding);
// Bis 2026-10-10 stand bei vier Regeln ein "## Quick-Fix"-Block mit
// Vorher/Nachher (uQuickFix) vor dem Prompt. Er entfiel mit uQuickFix
// (Nico 2026-10-10): die Hilfe selbst ist Gluehbirne bzw. Ctrl+Alt+F.
// Der Textbau steht VOR dem try - der stille except gehoert dem
// Clipboard-Write.
var
  prompt : string;
begin
  if not Assigned(F) then Exit;
  prompt := BuildClaudePrompt(F);
  try
    Clipboard.AsText := prompt;
    if Assigned(FStatusBar) then
      StatusMode(Format(
        _('AI prompt copied to clipboard: %s, line %s (%s)'),
        [ExtractFileName(F.FileName), F.LineNumber, F.SeverityText]));
  except
    // Clipboard kann unter bestimmten IDE-Modi blockiert sein - silent skip
  end;
end;

// Warum die Taste die Aktion A auslaesst (Verdikt aus FirstRunnable):
// gesperrt (ihr Grund steht im Hint) oder eine Hilfe, die das Verhalten
// aendern kann (Entscheid E2) - die gibt es nur gesehen, im Menue oder in
// der Gluehbirne.
function SkippedActionText(const A: TFindingAction;
  AVerdict: TFindingKeyVerdict): string;
begin
  if AVerdict = kvChangesBehavior then
    Result := A.Caption + ' - ' + _('only from the menu or the light bulb')
  else
    Result := A.Caption + ' - ' + A.Hint;
end;

// Eine Status-Zeile aus der Meldung der Taste und den Anbieterfehlern
// (RunFirstAction.AErrs): beide in EINER Zeile, weil ein zweiter
// StatusMode den ersten sofort ueberschreibt (Gegen-Review Welle 1,
// Minor 8; Review Woche G04-05). Leere Teile fallen weg.
function StatusWithErrors(const AMsg, AErrs: string): string;
begin
  if AErrs = '' then
    Result := AMsg
  else if AMsg = '' then
    Result := AErrs
  else
    Result := AMsg + ' | ' + AErrs;
end;

function TAnalyserFrame.RunFirstAction(RowIdx: Integer;
  AKind: TFindingActionKind; const ADoneFmt, AMissingFmt: string;
  out AErrs: string): Boolean;
// Die Auswahl (erste ausfuehrbare ihrer Art, sonst der erste Grund) trifft
// TFindingMenuModel.FirstRunnable - getestet in uTestFindingKeyPolicy;
// hier nur Fund holen, Modell bauen, melden.
var
  F      : TLeakFinding;
  Model  : TFindingMenuModel;
  Choice : TFindingKeyChoice;
  Msg    : string;   // Ergebnis der Taste
begin
  Result := False;
  AErrs  := '';
  if not Assigned(FDisplayedFindings) or (RowIdx <= 0)
     or (RowIdx > FDisplayedFindings.Count) then Exit;
  F := FDisplayedFindings[RowIdx - 1];
  if not Assigned(F) then Exit;
  Model := BuildFindingMenuModel(TArray<TLeakFinding>.Create(F), []);
  // Ein werfender Anbieter blieb bis 2026-10-14 unsichtbar - die Taste
  // meldete dann nur "nicht verfuegbar: SCAnnn". Die Fehler stehen MIT
  // dem Ergebnis in einer Zeile (StatusWithErrors).
  AErrs := string.Join('; ', Model.Errors);
  if AErrs <> '' then
    AErrs := Format(_('Finding actions: provider failed - %s'), [AErrs]);
  Choice := Model.FirstRunnable(AKind);
  Msg := '';
  case Choice.Verdict of
    kvRun:
      // Wirft Execute, ist sein Fehlertext die Meldung der Taste - frueher
      // schrieb RunFindingAction ihn selbst, und die Errs-Zeile danach
      // ueberschrieb ihn (Review Woche G04-05).
      // Unterdruecken nennt den Marker: seit dem Aktionsmenue nach
      // Vorschlag 2 steht er im Hint, nicht mehr in der Caption.
      if RunFindingAction(Model.Actions[Choice.Index], Self, Msg) then
      begin
        if AKind = fakSuppress then
          Msg := Format(ADoneFmt,
            [FindingActionFullCaption(Model.Actions[Choice.Index])])
        else
          Msg := Format(ADoneFmt, [Model.Actions[Choice.Index].Caption]);
      end;
    kvDisabled, kvChangesBehavior:
      Msg := Format(AMissingFmt,
        [SkippedActionText(Model.Actions[Choice.Index], Choice.Verdict)]);
  else
    // kvNone: keine Aktion dieser Art - der Aufrufer entscheidet und
    // schreibt AErrs mit seiner eigenen Meldung; ein StatusMode hier
    // ueberschriebe er sofort.
    Exit;
  end;
  if (Msg <> '') or (AErrs <> '') then
    StatusMode(StatusWithErrors(Msg, AErrs));
  Result := True;
end;

procedure TAnalyserFrame.ApplyQuickFixForRow(RowIdx: Integer);
// Bis 2026-10-10 lief hier uQuickFix: Zeile von der Platte lesen, in den
// Puffer schreiben ohne Abgleich (bei ungespeicherten Aenderungen darueber
// die falsche Zeile), nur vier Regeln. Jetzt die Registry (Beschluss
// 2026-10-09: alles auf reDelphix).
var
  F    : TLeakFinding;
  Errs : string;
  Msg  : string;
begin
  if TFindingActions.ProviderCount = 0 then
    StatusMode(_('Quick-Fix: the reDelphix package is not loaded'))
  else if not RunFirstAction(RowIdx, fakFix, _('Quick-Fix applied: %s'),
      _('Quick-Fix not available: %s'), Errs) then
  begin
    // Kein Anbieter hat eine Hilfe fuer diesen Fund: die Regel nennen,
    // wie bisher - mit den Anbieterfehlern in derselben Zeile.
    Msg := '';
    if Assigned(FDisplayedFindings) and (RowIdx > 0)
       and (RowIdx <= FDisplayedFindings.Count) then
    begin
      F := FDisplayedFindings[RowIdx - 1];
      if Assigned(F) then
        Msg := Format(_('Quick-Fix not available: %s'), [F.RuleID]);
    end;
    if (Msg <> '') or (Errs <> '') then
      StatusMode(StatusWithErrors(Msg, Errs));
  end;
end;

procedure TAnalyserFrame.ApplySuppressForRow(RowIdx: Integer);
// Mit Anbieter (reDelphix) dessen Unterdrueck-Eintrag - derselbe wie im
// Menue. Bietet keiner einen an (keiner geladen; Config- und DFM-Funde:
// reDelphix kennt nur Pascal-Quelltext, bis 2026-10-14 war Ctrl+Alt+S
// dafuer tot, sobald reDelphix geladen war - Review MAJOR 1), schreibt
// das Plugin die Marker-Zeile selbst: `// noinspection <KindName>` bzw.
// `; noinspection` in einer Konfigurationsdatei, bei einem .dfm-/.lfm-Fund
// der DATEIWEITE Marker `// noinspection-file <KindName>` in die Unit
// (.pas, bei .lfm auch .pp - dialektfrei, Review Woche G02-01) - Host
// und Zeile aus TSuppression.MarkerTargetFor, das ablehnt, wenn der Marker
// dort nicht wirken kann oder schon da ist. Schreibt das Ergebnis in die
// Status-Bar.
// GRENZE: MarkerTargetFor liest die .pas von der Platte. Ein
// ungespeicherter Host-Puffer eines .dfm-Funds kann abweichen (IsModified
// ist in D12 nicht verlaesslich, s. uIDEEditorIntegration) - der Marker
// landet dann an der aus der Datei berechneten Zeile des Puffers; Strg+Z
// nimmt ihn zurueck, der naechste Scan zeigt den Stand (Gegen-Review
// Welle 1, Minor 8).
var
  F      : TLeakFinding;
  Target : TMarkerTarget;
  Why    : string;
  Errs   : string;   // Anbieterfehler aus RunFirstAction, an jede Meldung
  Placed : Boolean;
begin
  Errs := '';
  if (TFindingActions.ProviderCount > 0)
     and RunFirstAction(RowIdx, fakSuppress, _('Suppress inserted: %s'),
       _('Suppress not available: %s'), Errs) then Exit;
  if not Assigned(FDisplayedFindings) then Exit;
  if (RowIdx <= 0) or (RowIdx > FDisplayedFindings.Count) then Exit;
  F := FDisplayedFindings[RowIdx - 1];
  if not Assigned(F) then Exit;

  // F.LineInt ist die Zahl, die auch MarkerTargetFor bekommt - eine
  // Pruefung auf demselben Weg (vorher StrToIntDef(F.LineNumber, 0);
  // Review Woche G04-03).
  if (F.LineInt <= 0) or (F.FileName = '') then
  begin
    StatusMode(StatusWithErrors(_('Suppress: cannot locate source line'),
      Errs));
    Exit;
  end;
  // Gefangen seit der Review-Runde 2026-11-14: MarkerTargetFor liest die
  // Datei ueber AcquireLines, und LoadFileSmart reicht erschoepften Speicher
  // seit E3 weiter (bis dahin schluckte es ihn: 'nicht lesbar'). An dieser
  // UI-Grenze ist das ein Grund wie jeder andere - Statuszeile statt IDE-
  // Fehlerdialog, wie vor E3. Nur EOutOfMemory: alles andere verhaelt sich
  // wie bisher.
  try
    Placed := TSuppression.MarkerTargetFor(F.FileName, F.LineInt, F.Kind,
      Target, Why);
  except
    on E: EOutOfMemory do
    begin
      Placed := False;
      Why    := E.Message;
    end;
  end;
  if not Placed then
  begin
    StatusMode(StatusWithErrors(
      Format(_('Suppress: cannot place the marker: %s'), [Why]), Errs));
    Exit;
  end;
  if TIDEEditor.InsertLineAbove(Target.HostFile, Target.Line,
       Target.MarkerLine) then
  begin
    // Ging der Marker in eine ANDERE Datei als die des Funds (Formdatei ->
    // Schwester-Unit), nennt die Meldung sie - wer sonst die .dfm oeffnet,
    // sieht keinen Marker. Dieselbe Meldung wie die EXE (uMainForm.
    // SuppressSelectedFinding, Review Woche G02-09).
    if SameText(Target.HostFile, F.FileName) then
      StatusMode(StatusWithErrors(
        Format(_('Suppress inserted: %s'), [Target.MarkerLine]), Errs))
    else
      StatusMode(StatusWithErrors(
        Format(_('Suppress inserted in %s: %s'),
          [ExtractFileName(Target.HostFile), Target.MarkerLine]), Errs));
  end
  else
    StatusMode(StatusWithErrors(
      _('Suppress: editor write failed (file not in IDE?)'), Errs));
end;

function TAnalyserFrame.BuildClaudePrompt(F: TLeakFinding): string;
// Markdown-Block fuer Claude-AI-Chat: Befund-Tabelle + Beschreibung +
// Code-Kontext (+/-5 Zeilen mit '>' Marker) + Vorher/Nachher.
// Thin-Wrapper - die Logik ist in uClaudePrompt zentralisiert (war
// zuvor 1:1 mit uMainForm dupliziert). Das Plugin uebergibt explizit
// seine eigene FixHint-Methode, da dort die Hint-Logik im Frame liegt.
begin
  Result := TClaudePrompt.Build(F, FixHint(F));
end;

// ---------------------------------------------------------------------------
// Ordner auswaehlen
// ---------------------------------------------------------------------------
function TAnalyserFrame.InitialScanDir: string;
// Start-Verzeichnis-Vorschlag fuer den '...'-Dialog (User 2026-07-22):
//   1. aktives IDE-Projekt geladen -> dessen .dproj-Verzeichnis
//   2. sonst gespeicherte Projektgruppe -> deren .groupproj-Verzeichnis
//   3. sonst der aktuelle Combo-Text (letzte User-Wahl)
// SelectScanTarget nimmt auch einen DATEIpfad und nutzt dessen Verzeichnis -
// wir koennen den .dproj/.groupproj-Pfad also direkt durchreichen.
begin
  Result := ActiveIdeProjOrGroupFile;
  if Result = '' then
    Result := Trim(FProjectPath.Text);
end;

procedure TAnalyserFrame.BrowseClick(Sender: TObject);
// '...'-Button (User 2026-07-22): EIN Dialog Ordner/.dproj/.groupproj -
// derselbe geteilte SelectScanTarget wie in der Standalone. Startet im
// Projektkontext (InitialScanDir). Der gewaehlte Pfad wird vom Analyse-
// Button als Scope erkannt (Smart-Path im bkAll-Zweig, uIDEAnalyseRunner).
var
  Target : string;
begin
  Target := SelectScanTarget(InitialScanDir);
  if Target <> '' then
    FProjectPath.Text := Target;
end;

// ---------------------------------------------------------------------------
// Analyse starten
// ---------------------------------------------------------------------------
procedure TAnalyserFrame.PrepareAnalysis(const AWatchedFile: string);
var
  ProfileOverride: string;
begin
  // Ein neuer Lauf beginnt - der Abbruch-Platzhalter des vorigen gilt nicht
  // mehr (m7); die Anzeige zeigt ihn bis zum naechsten Neuaufbau.
  FAbortPlaceholder := '';
  if not Assigned(FRepoSettings) then Exit;
  // VOR dem Lesen des Combos: ein Projekt-Profil muss darin stehen,
  // bevor die Auswahl als Override gilt.
  SyncProjectProfiles;
  // Profile-Override aus der UI-Combo extrahieren - leere String wenn nichts
  // gewaehlt (dann gilt der INI-Wert nach UseIdeRuleSet).
  ProfileOverride := '';
  if Assigned(FProfileCombo) and (FProfileCombo.ItemIndex >= 0) then
    ProfileOverride := FProfileCombo.Items[FProfileCombo.ItemIndex];

  // Schritte 1-7 (Load + Register + IDE-Profile + Override + Thresholds +
  // AutoDiscover-Sync + Clear + BumpGeneration) laufen ueber den Single-
  // Point-of-Truth in uIDELifecycle - synchronisiert mit Silent-Mode +
  // Watch-Worker, damit alle Pfade konsistenten Detector-State setzen.
  TIDEAnalysisPrep.SetupForRun(FRepoSettings, Trim(FProjectPath.Text),
    ProfileOverride);

  // Watch-Mode-Activate/Deactivate bleibt Frame-lokal weil die Callbacks
  // (OnWatchFindings, OnWatchStatus) Frame-Methoden sind. Im Bulk-Pfad
  // (AWatchedFile leer) deaktivieren um keinen alten Watcher zu halten.
  if Assigned(GWatchMode) then
  begin
    if AWatchedFile <> '' then
      GWatchMode.Activate(OnWatchFindings, OnWatchStatus, AWatchedFile,
        FRepoSettings.UsesCheck)
    else if GWatchMode.Active then
      GWatchMode.Deactivate;
  end;
end;

procedure TAnalyserFrame.FinishAnalysis;
// Seit dem Async-Runner (Plugin-Audit Stufe 3) NICHT mehr aus den Click-
// Handlern gerufen, sondern vom Runner via OnRunDone nach JEDEM Lauf-Ende
// (normal, Cancel oder Fehler) - auf dem UI-Thread.
begin
  if Assigned(FRepoSettings) and FRepoSettings.AutoDiscoverClasses then
    try FRepoSettings.PersistDiscoveredClasses; except end;
end;

procedure TAnalyserFrame.AnalyseClick(Sender: TObject);
begin
  if not TStaticFiles.ValidatePath(FProjectPath.Text) then
  begin
    ShowMessage(_('Please provide a valid project path.'));
    Exit;
  end;
  SaveRecentPath(FProjectPath.Text);
  // E1 (Nico 2026-11-14): Ordner-/Projekt-/Gruppen-Lauf gibt die alten
  // Funde, die Editor-Marker und die transienten Caches frei, BEVOR er
  // startet - bis dahin lagen sie bis zur Uebergabe neben dem neuen Lauf
  // (Spitze = alt + neu). Nur wenn der Runner frei ist: ein laufender Scan
  // lehnt den Start ohnehin ab und behaelt sein Ergebnis.
  if Assigned(FAnalyseRunner) and not FAnalyseRunner.IsBusy then
    ReleaseResultsBeforeBulkScan;
  PrepareAnalysis;
  // Konzept_ProjektFormEintraege 4.5: die Projektdatei-Pruefungen
  // SCA209-212/214-217 lesen .dpr/.dproj/.pas/.dfm von der Platte. Ist das
  // Projekt (oder die Gruppe) in der IDE ungespeichert, meldeten sie Fehler,
  // die beim Speichern verschwinden, oder uebersaehen neue - dann entfallen
  // sie in diesem Lauf, und die Statuszeile sagt es nach dem Lauf.
  var SkipProjectFileRules: Boolean := IsProjectScanTarget(FProjectPath.Text)
    and TIDEEditor.ProjectStateUnsaved(Trim(FProjectPath.Text));
  // Asynchron: RunAll kehrt sofort zurueck; FinishAnalysis kommt via
  // OnRunDone-Callback des Runners nach dem Lauf-Ende.
  if Assigned(FAnalyseRunner) then
    FAnalyseRunner.RunAll(FProjectPath.Text, SkipProjectFileRules);
end;

procedure TAnalyserFrame.AnalyseCurrentFileClick(Sender: TObject);
var
  FilePath : string;
  AsPas    : string;
  Idx      : Integer;
begin
  // Quelle der "aktuellen Datei" in dieser Reihenfolge:
  //   1) Selektierte Zeile im Befund-Grid (User klickt einen Befund an und
  //      will GENAU diese Datei erneut scannen). Der IDE-Editor-Tab kann
  //      veraltet sein - er folgt nur dem letzten Doppelklick, einfache
  //      Selektion oeffnet die Datei nicht. Ohne diesen Schritt landet der
  //      Button auf der zuletzt doppelt-geklickten Datei statt auf der
  //      aktuell ausgewaehlten.
  //   2) Aktuelle Editor-Tab im IDE (TryGetCurrentPasFile, alter Default).
  //      Behaelt die Original-Pfade fuer "kein Befund-Grid geoeffnet",
  //      "Plugin gerade gestartet", "kein Lauf gemacht".
  FilePath := '';

  if Assigned(FDisplayedFindings) and Assigned(FResultGrid)
     and (FResultGrid.Row >= 1) then
  begin
    Idx := FResultGrid.Row - 1;
    if (Idx >= 0) and (Idx < FDisplayedFindings.Count) then
    begin
      FilePath := FDisplayedFindings[Idx].FileName;
      // .dfm-Befund: AnalyzeLeaks erwartet eine .pas - der DfmAnalysisRunner
      // liest das companion .dfm selbst nach. Selber Pfad wie in
      // TryGetCurrentPasFile fuer .dfm-Editor-Tabs.
      if EndsText('.dfm', FilePath) then
      begin
        AsPas := ChangeFileExt(FilePath, '.pas');
        if FileExists(AsPas) then
          FilePath := AsPas
        else
          FilePath := ''; // keine companion .pas -> Fallback auf IDE-Editor
      end;
    end;
  end;

  // Fallback: IDE-Editor-Detection in uIDEEditorIntegration ausgelagert
  // (saubere Supports-Casts + Buffer-nil-Check).
  if FilePath = '' then
  begin
    case TIDEEditor.TryGetCurrentPasFile(FilePath) of
      cfrNoEditorService:
        begin StatusMode(_('IDE editor service not available.')); Exit; end;
      cfrNoOpenView:
        begin StatusMode(_('No file opened.'));                   Exit; end;
      cfrNotPascalFile:
        begin StatusMode(_('Current file is not a Pascal file.')); Exit; end;
    end;
  end;

  if not FileExists(FilePath) then
  begin
    StatusMode(_('File not found: ') + FilePath);
    Exit;
  end;

  // "Aktuelle Datei" -> Single-File-Live-Watch auf genau diese Datei
  // (Save+Edit-Trigger). Andere offene Dateien werden NICHT mit-beobachtet.
  PrepareAnalysis(FilePath);
  // Asynchron - FinishAnalysis via OnRunDone (s. AnalyseClick).
  if Assigned(FAnalyseRunner) then
    FAnalyseRunner.RunCurrent(FilePath);
end;

procedure TAnalyserFrame.AnalyseChangedFilesClick(Sender: TObject);
// Branch-Aenderungen via Git oder SVN. Verwendet den aktuellen Projektpfad
// als Startpunkt fuer die Repo-Erkennung.
var
  startPath : string;
begin
  startPath := Trim(FProjectPath.Text);
  if (startPath = '') or not DirectoryExists(startPath) then
  begin
    StatusMode(_('Branch changes: please provide a valid project path (for repo detection).'));
    Exit;
  end;

  // Settings frisch laden (User koennte analyser.ini in der Zwischenzeit
  // ueber den "Repo-Settings"-Button editiert haben).
  PrepareAnalysis;
  if Assigned(FRepoSettings) then
    try
      // Sprach-Aenderung wirkt erst beim naechsten UI-Aufbau (alle bereits
      // gesetzten Captions bleiben auf der bisherigen Sprache). User-Hinweis:
      // Plugin-Reload fuer vollen Sprachwechsel.
      SetLanguage(FRepoSettings.Language);
    except end;
  // Asynchron - FinishAnalysis via OnRunDone (s. AnalyseClick).
  if Assigned(FAnalyseRunner) then
    FAnalyseRunner.RunChanged(startPath);
end;

procedure TAnalyserFrame.CancelAnalyseClick(Sender: TObject);
// Markiert die Analyse als abzubrechen. CancelRun terminiert den Worker
// direkt (Engine wirft EAbort am naechsten Progress-Tick); RequestCancel
// haelt zusaetzlich den Controller-State konsistent (Button-Sperre).
begin
  if not Assigned(FAnalyseProgress) or not FAnalyseProgress.Running then Exit;
  FAnalyseProgress.RequestCancel;
  if Assigned(FAnalyseRunner) then
    FAnalyseRunner.CancelRun;
  StatusMode(_('Cancelling analysis...'));
end;

procedure TAnalyserFrame.ClearAllMarksClick(Sender: TObject);
// Op-1 laut Konzept_MarkerLoeschen: nur Marker raus, Grids bleiben.
//
// Entfernt mit einem Schlag ALLE Hover-Annotation-Marker quer ueber
// alle Dateien: Editor-Stripes verschwinden, sichtbares Overlay-Popup
// wird versteckt, Save-Notifier werden abgemeldet.
// Findings-Liste im Plugin-Hauptfenster-Grid bleibt unveraendert -
// User kann ueber das Kontextmenue "Markieren" erneut Marker setzen
// ohne neu zu analysieren.
//
// Hard-Reset (Editor + Hauptfenster-Grid + Properties-Panel) geht
// ueber den Menuepunkt "Reset All Findings" (siehe ResetAllFindingsClick).
begin
  if Assigned(GHighlighter) then GHighlighter.Clear;
  if Assigned(GAnnotationOverlay) then GAnnotationOverlay.HideOverlay;
  StatusMode(_('All markers cleared.'));
end;

procedure TAnalyserFrame.ClearAllFindings;
// Leert das Plugin-Hauptfenster-Grid komplett. Wird von Op-3
// (Hard-Reset, Menuepunkt "Reset All Findings") gerufen, plus
// kuenftig potentiell von anderen UI-Sync-Pfaden.
//
// Die Konsistenz-Wiederherstellung steht BEWUSST hier und nicht im
// Aufrufer: die Routine verspricht "leert komplett", und das muss fuer
// jeden kuenftigen Aufrufer gelten. Bis 2026-08-18 leerte sie nur Listen
// und Grid - Kacheln zeigten weiter die Zahlen des geloeschten Scans, die
// Statuszeile "160 / 160 findings", und die Filter-Combos die Regeln, die
// es nicht mehr gab. Das heilte auch nicht durch Filter-Interaktion,
// sondern erst beim naechsten vollen Scan.
//
// Reihenfolge wie bei den beiden anderen RebuildFilterCombos-Aufrufern
// (PopulateFindings, ToggleBaselineOnlyNew): Stats, dann Combos, dann
// Filter. ApplyFilter zeichnet das Grid ohnehin neu; das explizite
// Invalidate steht davor, damit das geleerte Grid schon sichtbar ist,
// bevor ApplyFilter seine Arbeit tut.
//
// NICHT nil-tolerant, anders als es hier bis 2026-08-19 stand: ApplyFilter
// dereferenziert FSearchEdit ungeguardet. Diese Routine darf also erst
// laufen, wenn der Frame aufgebaut ist - was fuer alle heutigen Aufrufer
// gilt, weil sie an Menuepunkten haengen.
begin
  // Leer heisst hier 'zurueckgesetzt', nicht 'abgebrochen' (m7) - auch der
  // Start eines Ordner-Scans kommt hier vorbei (ReleaseResultsBeforeBulkScan).
  FAbortPlaceholder := '';
  // Anzeige ZUERST abkoppeln, dann die Funde frei (2026-11-14) - dieselbe
  // Reihenfolge wie TFindingDelivery: nie zeigt FDisplayedFindings auf
  // einen freigegebenen Fund, auch nicht zwischen zwei Zeilen.
  if Assigned(FDisplayedFindings) then FDisplayedFindings.Clear;
  FFindingsGen := NextFindingsGeneration;
  if Assigned(FFileGens) then FFileGens.Clear;
  if Assigned(FAllFindings) then FAllFindings.Clear;
  // Der vorab gerechnete contextHash-Speicher gehoert zu den Funden, die
  // hier gerade weggeworfen werden - ohne Funde hat er keinen Frager mehr.
  // Er ist zugleich der groesste Einzelposten des Plugins (gemessen
  // ~220 MB auf dem Referenzkorpus, s. TBaselineSet.ReleaseContextHashes)
  // und blieb bis 2026-08-28 selbst nach "Reset All Findings" stehen -
  // genau der Menuepunkt, mit dem der Anwender Speicher zurueckfordert.
  if Assigned(FBaselineSet) then FBaselineSet.ReleaseContextHashes;
  if Assigned(FResultGrid) then
  begin
    FResultGrid.RowCount := 2;   // FixedRows=1, RowCount>=FixedRows+1
    FResultGrid.Invalidate;
  end;
  UpdateStats;
  RebuildFilterCombos;
  ApplyFilter;
end;

procedure TAnalyserFrame.ResetAllFindingsClick(Sender: TObject);
// Op-3 Hard-Reset (Konzept_MarkerLoeschen): alle drei UI-Listen +
// Skip-Cache zuruecksetzen.
//   Op-1 = Editor-Marker raus (GHighlighter + Overlay)
//   + Hauptfenster-Grid leer (ClearAllFindings)
//   + Properties-Panel-Frame + Scan-Cache leer (ResetAllStateForSync)
// Nach dieser Aktion ist der naechste Scan garantiert frisch.
begin
  // Op-1
  if Assigned(GHighlighter) then GHighlighter.Clear;
  if Assigned(GAnnotationOverlay) then GAnnotationOverlay.HideOverlay;
  // Hauptfenster-Grid
  ClearAllFindings;
  // Properties-Panel falls offen
  if Assigned(GFindingsPropsForm) then
    GFindingsPropsForm.ResetAllStateForSync;
  // G2-5-Hook: das ist der Moment, in dem der Anwender ausdruecklich
  // Speicher zurueckfordert. Die Messung vom 2026-08-25 zeigte: der
  // Reset leerte alle Panels, aber keinen einzigen Cache - bds.exe
  // blieb auf dem Plateau. Der freigegebene Adressraum kommt dem
  // naechsten Scan zugute (Task-Manager sinkt wegen FastMM-Pooling
  // trotzdem kaum - das ist erwartet, nicht kaputt).
  TAnalysisSession.ReleaseTransientCaches;
  StatusMode(_('All findings reset.'));
end;

procedure TAnalyserFrame.ShowProfilesClick(Sender: TObject);
// Zeigt, welche Detektoren zu welchem Profil gehoeren, und laesst eigene
// anlegen. Die eingebauten bleiben unveraenderlich - sie stammen aus dem
// ausgelieferten Katalog und werden bei jedem Update ueberschrieben.
//
// Eigene Profile landen in profiles.json neben analyser.ini und werden
// von der Engine geladen. Sie gelten damit auch hier, nicht nur in der
// Standalone - und ebenso fuer `--profile <name>` in der CI.
begin
  // Das IDE-Theming laeuft ueber ToolsAPI, das die Unit in SCA.SharedUI
  // nicht kennen darf. TIDETheme.Apply macht den vorgesehenen Weg:
  // RegisterFormClass + ApplyTheme auf dem Top-Level-Form, danach
  // per-Descendant - ohne den globalen Style-Broadcast, der die IDE
  // sekundenlang blockieren wuerde.
  //
  // Nur fuer die Dauer des Aufrufs gesetzt und danach zurueckgenommen:
  // eine Closure, die nach dem Entladen des Plugins stehen bleibt, zeigt
  // in toten Code. Genau davor warnt uAnalyserTheme bei seinen Providern.
  ProfileViewerTheme :=
    procedure(AControl: TWinControl)
    begin
      TIDETheme.Apply(AControl);
    end;
  try
    if ShowProfileViewer then
      // Angelegt oder geloescht: das Combo kennt den Namen sonst erst
      // nach einem IDE-Neustart.
      PopulateProfileCombo;
  finally
    ProfileViewerTheme := nil;
  end;
end;

procedure TAnalyserFrame.EditIgnoreListClick(Sender: TObject);
// Oeffnet die Ignore-Liste mit dem System-Default-Editor (Notepad).
// Nach Schliessen muss der User die Analyse neu starten - die Datei wird
// hier sofort nachgeladen, damit der naechste Lauf die Aenderungen sieht.
var
  Path: string;
begin
  if not Assigned(FIgnoreList) then Exit;
  FIgnoreList.EnsureConfigExists;
  Path := FIgnoreList.ConfigFilePath;

  // Datei mit Default-Editor oeffnen (ShellExecute via "open"-Verb).
  // Bei Misserfolg: Pfad in Statusleiste, damit User manuell oeffnen kann.
  try
    ShellExecute(0, 'open', PChar(Path), nil, nil, SW_SHOWNORMAL);
  except
    StatusMode(_('Could not open editor. File: ') + Path);
    Exit;
  end;

  // Liste sofort neu laden, damit Aenderungen ohne Frame-Neustart wirken
  try FIgnoreList.LoadDefault; except end;
  // Englische msgid wie alle Statustexte (i18n-Luecken C1): das deutsche
  // Literal stand ohne _() in jeder Oberflaechensprache.
  StatusMode(_('Ignore list reloaded (%d patterns). Path: %s',
    [FIgnoreList.PatternCount, Path]));
end;

procedure TAnalyserFrame.EditRepoSettingsClick(Sender: TObject);
// Oeffnet analyser.ini im Default-Editor. PrepareAnalysis (vor jedem
// Analyse-Lauf) ruft FRepoSettings.Load - damit greifen Aenderungen beim
// naechsten Klick auf "Start analysis", "Current file" ODER "Branch-
// Changes" gleichermassen.
var
  Path: string;
begin
  if not Assigned(FRepoSettings) then Exit;
  FRepoSettings.EnsureConfigExists;
  Path := FRepoSettings.ConfigFilePath;

  try
    ShellExecute(0, 'open', PChar(Path), nil, nil, SW_SHOWNORMAL);
  except
    StatusMode(_('Could not open editor. File: ') + Path);
    Exit;
  end;

  StatusMode(Format(_('Settings: %s - changes take effect on the next analysis run.'),
    [Path]));
end;

function TAnalyserFrame.ScaleW(AValue: Integer): Integer;
// DPI-Skalierung: konvertiert 96-DPI-Designwerte zur aktuellen Container-
// PPI. Wird aus CreateUI fuer JEDE Width/Height-Zuweisung gerufen, damit
// das Plugin auf High-DPI-Displays nicht winzig wirkt.
var
  PPI : Integer;
begin
  PPI := CurrentPPI;
  if PPI <= 0 then PPI := 96;
  Result := MulDiv(AValue, PPI, 96);
end;

procedure TAnalyserFrame.FrameResize(Sender: TObject);
// Triggert den zentralen Responsive-Controller. Frueher 4 Panel-OnResize-
// Forwards; nicht mehr noetig - FResponsive ist auf Self.OnResize gehookt
// und ApplyVisibility deckt alle Stufen + AfterApply-Callbacks ab.
// Wir rufen ForceUpdate explizit damit die IDE-Dock-Logik (die OnResize
// nicht immer feuert) sicher abgedeckt ist.
begin
  if Assigned(FResponsive) then
    FResponsive.ForceUpdate;
end;

procedure TAnalyserFrame.ResponsiveAfterApply(Sender: TObject);
// Wird nach jedem Resize von FResponsive aufgerufen. Sammelt die zwei
// dynamischen Anpassungen die nicht pure on/off sind:
//   1) FilterSubPanels-Width (haengt an Label-Visibility)
//   2) SearchEdit-MinWidth (haengt an freier Toolbar-Restbreite)
begin
  // FilterSubPanels (Severity+Type+Profile-Wrapper) sitzen in PanelFilters,
  // SearchEdit-MinWidth haengt an PanelSearch.
  if Assigned(FPanelFilters) then AdjustFilterSubPanels(FPanelFilters);
  if Assigned(FPanelSearch)  then AdjustSearchMinWidth(FPanelSearch);
end;

procedure TAnalyserFrame.AdjustSearchMinWidth(Sender: TObject);
// MinWidth dynamisch berechnen: Wunsch-Wert cappen auf den tatsaechlich
// freien Platz zwischen alLeft + alRight Buttons. Sonst kann das alClient-
// Edit die rechten Buttons (Cancel/Export) ueberlagern wenn die Toolbar-
// Breite zwar > Threshold ist, aber die Buttons-Summe + Wunsch-MinWidth
// trotzdem nicht reinpasst.
//
// 3-Tier-Logik:
//   NARROW (< 500): kleiner MinWidth (60) - in Stufe 1 muss SearchEdit
//                   sich auch in 300-400 px breiten Docks behaupten.
//   MEDIUM/FULL (>= 500): grosser MinWidth (120) - genug Toolbar-Breite
//                         da, das Edit darf nicht zur Reststreifen werden.
// Die ClientWidth-Schwelle ist BREAKPOINT_MEDIUM, weil schon ab Stufe 2
// die optionalen Buttons (Settings/Ignore/Cancel) zurueckkommen und das
// Edit nicht mehr alleine die Toolbar dominiert.
var
  i        : Integer;
  C        : TControl;
  ButtonsW : Integer;
  Avail    : Integer;
  Wanted   : Integer;
begin
  if not Assigned(FSearchEdit) or not Assigned(FPanelSearch) then Exit;

  // Summe aller sichtbaren alLeft + alRight Children (inkl. Margins).
  ButtonsW := 0;
  for i := 0 to FPanelSearch.ControlCount - 1 do
  begin
    C := FPanelSearch.Controls[i];
    if (C = FSearchEdit) or not C.Visible then Continue;
    if C.Align in [alLeft, alRight] then
    begin
      ButtonsW := ButtonsW + C.Width;
      if C.AlignWithMargins then
        ButtonsW := ButtonsW + C.Margins.Left + C.Margins.Right;
    end;
  end;

  // Freier Platz fuer alClient (Search-Edit).
  Avail := FPanelSearch.ClientWidth - ButtonsW
         - FPanelSearch.Padding.Left - FPanelSearch.Padding.Right;

  // Wunsch: FLOATED-Width ab MEDIUM-Tier (>=500 px), DOCKED-Width im
  // NARROW-Tier (<500 px). Bei knappem Platz auf Avail cappen, damit
  // das Edit nicht die alRight-Buttons ueberlagert. Fallback auf 0 wenn
  // wirklich kein Platz uebrig (Responsive-Controller blendet dann sowieso
  // bei den Breakpoints ueberzaehlige Buttons aus).
  if FPanelSearch.ClientWidth >= ScaleW(BREAKPOINT_MEDIUM) then
    Wanted := ScaleW(SEARCH_MIN_WIDTH_FLOATED)
  else
    Wanted := ScaleW(SEARCH_MIN_WIDTH_DOCKED);
  if Wanted > Avail then
    Wanted := Max(0, Avail);

  FSearchEdit.Constraints.MinWidth := Wanted;
end;

procedure TAnalyserFrame.AdjustFilterSubPanels(Sender: TObject);
// Sub-Panel-Width = Label-Anteil (nur wenn Label sichtbar) + Combo-Anteil.
// Im NARROW-Modus sind die Labels hidden -> Sub-Panels schrumpfen entsprechend.
// Sonst wuerden FPanelSev/FPanelType weiterhin die volle Label+Combo-Breite
// belegen und die Search-Row platzen.
begin
  if Assigned(FPanelSev) and Assigned(FLblFilter) then
  begin
    if FLblFilter.Visible then
      FPanelSev.Width := ScaleW(LBL_PAD_LEFT + LBL_W_FILTER + CMB_W_FILTER)
    else
      FPanelSev.Width := ScaleW(CMB_W_FILTER);
  end;
  if Assigned(FPanelType) and Assigned(FLblType) then
  begin
    if FLblType.Visible then
      FPanelType.Width := ScaleW(LBL_W_TYPE + CMB_W_TYPE)
    else
      FPanelType.Width := ScaleW(CMB_W_TYPE);
  end;
  if Assigned(FPanelProfile) and Assigned(FLblProfile) then
  begin
    if FLblProfile.Visible then
      FPanelProfile.Width := ScaleW(LBL_PAD_LEFT + LBL_W_PROFILE + CMB_W_PROFILE)
    else
      FPanelProfile.Width := ScaleW(CMB_W_PROFILE);
  end;
end;

// ---------------------------------------------------------------------------
// Hamburger-Menu: einziger Zugang zu Branch-Changes / Cancel / Export /
// Settings / Ignore (die zugehoerigen Buttons sind nicht mehr in der
// Toolbar). Menu wird lazy beim ersten Klick gebaut. PopupMenu-Hook
// synct die Enabled-States der dynamischen Items (Cancel, Branch) mit
// FAnalyseProgress.Running.
// ---------------------------------------------------------------------------
procedure TAnalyserFrame.BuildHamburgerMenu;
var
  MI : TMenuItem;
begin
  FHamburgerMenu := TPopupMenu.Create(Self);
  FHamburgerMenu.OnPopup := HamburgerMenuPopup;

  // ---- Aktions-Block: Branch-Changes ---------------------------------
  FMIAnalyseChanged := TMenuItem.Create(FHamburgerMenu);
  FMIAnalyseChanged.Caption := _('Analyse Branch-Changes');
  FMIAnalyseChanged.OnClick := AnalyseChangedFilesClick;
  FHamburgerMenu.Items.Add(FMIAnalyseChanged);

  MI := TMenuItem.Create(FHamburgerMenu);
  MI.Caption := '-';
  FHamburgerMenu.Items.Add(MI);

  // ---- Cancel (Enabled wird in HamburgerMenuPopup gesynct) -----------
  FMICancel := TMenuItem.Create(FHamburgerMenu);
  FMICancel.Caption := _('Cancel Analysis');
  FMICancel.OnClick := CancelAnalyseClick;
  FHamburgerMenu.Items.Add(FMICancel);

  // ---- Clear all hover-marker (Enabled-Sync ueber GHighlighter.HasMarks)
  FMIClearMarks := TMenuItem.Create(FHamburgerMenu);
  FMIClearMarks.Caption := _('Clear all markers');
  FMIClearMarks.OnClick := ClearAllMarksClick;
  FHamburgerMenu.Items.Add(FMIClearMarks);

  // ---- Hard-Reset (Op-3 laut Konzept_MarkerLoeschen): leert Editor +
  //      Hauptfenster-Grid + Properties-Panel + Scan-Cache. Im
  //      Unterschied zu "Clear all markers" geht damit auch der
  //      Findings-Inhalt der Panels verloren - bewusster Hard-Reset.
  FMIResetAll := TMenuItem.Create(FHamburgerMenu);
  FMIResetAll.Caption := _('Reset all findings (clear panels + markers)');
  FMIResetAll.OnClick := ResetAllFindingsClick;
  FHamburgerMenu.Items.Add(FMIResetAll);

  MI := TMenuItem.Create(FHamburgerMenu);
  MI.Caption := '-';
  FHamburgerMenu.Items.Add(MI);

  // ---- Export --------------------------------------------------------
  MI := TMenuItem.Create(FHamburgerMenu);
  MI.Caption := _('Export') + '...';
  MI.OnClick := HamburgerExportClick;
  FHamburgerMenu.Items.Add(MI);

  // ---- Baseline aus aktuellem Scan schreiben -------------------------
  MI := TMenuItem.Create(FHamburgerMenu);
  MI.Caption := _('Write baseline from current scan...');
  MI.OnClick := WriteBaselineClick;
  FHamburgerMenu.Items.Add(MI);

  // ---- Baseline-Haken 'nur neue Funde' (Inkrement 4, wie Standalone) --
  FMIBaselineOnly := TMenuItem.Create(FHamburgerMenu);
  FMIBaselineOnly.Caption := _('Show only new findings (baseline)');
  FMIBaselineOnly.OnClick := BaselineOnlyNewClick;
  FHamburgerMenu.Items.Add(FMIBaselineOnly);

  MI := TMenuItem.Create(FHamburgerMenu);
  MI.Caption := '-';
  FHamburgerMenu.Items.Add(MI);

  // ---- Konfig-Block: Settings + Ignore -------------------------------
  MI := TMenuItem.Create(FHamburgerMenu);
  MI.Caption := _('Settings...');
  MI.OnClick := EditRepoSettingsClick;
  FHamburgerMenu.Items.Add(MI);

  MI := TMenuItem.Create(FHamburgerMenu);
  MI.Caption := _('Ignore list...');
  MI.OnClick := EditIgnoreListClick;
  FHamburgerMenu.Items.Add(MI);

  // Profile gehoeren in denselben Block: sie entscheiden, WELCHE Regeln
  // ueberhaupt laufen - dieselbe Klasse Entscheidung wie Settings und
  // Ignore-Liste. Position und Beschriftung wie in der Standalone.
  MI := TMenuItem.Create(FHamburgerMenu);
  MI.Caption := _('Rule-set profiles...');
  MI.OnClick := ShowProfilesClick;
  FHamburgerMenu.Items.Add(MI);

  FBtnHamburger.PopupMenu := FHamburgerMenu;
end;

procedure TAnalyserFrame.HamburgerMenuPopup(Sender: TObject);
// Enabled-Sync VOR dem Oeffnen: Cancel ist nur waehrend laufender Analyse
// aktiv; Branch-Changes ist waehrend Analyse deaktiviert;
// Clear-Markers nur wenn ueberhaupt Marker im Highlighter liegen.
var
  S : TRepoSettings;
begin
  if Assigned(FMICancel) then
    FMICancel.Enabled :=
      Assigned(FAnalyseProgress) and FAnalyseProgress.Running;
  if Assigned(FMIAnalyseChanged) then
    FMIAnalyseChanged.Enabled :=
      (not Assigned(FAnalyseProgress)) or (not FAnalyseProgress.Running);
  if Assigned(FMIClearMarks) then
    FMIClearMarks.Enabled := Assigned(GHighlighter) and GHighlighter.HasMarks;
  // Baseline-Haken aus der INI nachziehen (kann von aussen geaendert
  // worden sein - Standalone und CLI schreiben denselben Schluessel).
  // Frisches lokales Objekt statt FRepoSettings, um den Zustand eines
  // ggf. laufenden Scans nicht anzufassen.
  if Assigned(FMIBaselineOnly) then
  begin
    S := TRepoSettings.Create;
    try
      try S.Load; except end;
      FMIBaselineOnly.Checked := S.BaselineOnlyNew;
    finally
      S.Free;
    end;
  end;
end;

procedure TAnalyserFrame.HamburgerClick(Sender: TObject);
// Lazy-Build des Menus beim ersten Klick, dann Popup unter dem Button.
var
  P : TPoint;
begin
  if not Assigned(FBtnHamburger) then Exit;
  if not Assigned(FHamburgerMenu) then
    BuildHamburgerMenu;
  if not Assigned(FHamburgerMenu) then Exit;
  P := FBtnHamburger.ClientToScreen(Point(0, FBtnHamburger.Height));
  FHamburgerMenu.Popup(P.X, P.Y);
end;

procedure TAnalyserFrame.HamburgerExportClick(Sender: TObject);
// Export-Menu-Item: oeffnet das Export-Popup unter dem Hamburger-Button.
var
  P : TPoint;
begin
  if not Assigned(FBtnHamburger) or not Assigned(FExportMenu) then Exit;
  P := FBtnHamburger.ClientToScreen(Point(0, FBtnHamburger.Height));
  FExportMenu.PopupAt(P.X, P.Y);
end;

function TAnalyserFrame.CurrentProjOrGroupFile: string;
// Smart-Path wie in der Standalone: steht in der Pfad-Combo eine .dproj/
// .groupproj-DATEI, ist SIE die Projekt-/Gruppen-Quelle fuer die .sca-
// Aufloesung; sonst das aktive IDE-Projekt bzw. die aktive Gruppe
// (Konzept par.3: ToolsAPI liefert beide).
begin
  Result := Trim(FProjectPath.Text);
  if SameText(ExtractFileExt(Result), '.dproj') or
     SameText(ExtractFileExt(Result), '.groupproj') then Exit;
  Result := ActiveIdeProjOrGroupFile;
end;

function TAnalyserFrame.ScanRootDir: string;
// Verzeichnis des Scan-Ziels: bei .dproj/.groupproj deren Ordner, sonst
// der Combo-Pfad selbst (Smart-Path).
begin
  Result := Trim(FProjectPath.Text);
  if SameText(ExtractFileExt(Result), '.dproj') or
     SameText(ExtractFileExt(Result), '.groupproj') then
    Result := ExcludeTrailingPathDelimiter(ExtractFilePath(Result));
end;

function TAnalyserFrame.ResolveUiBaselinePath(const AConfiguredFile: string;
  AProbed: TStrings): string;
// Praezedenz wie CLI/Standalone (Konzept par.1): [Baseline] File= (mit
// Relativ-Aufloesung gegen das Projekt-Verzeichnis) > .sca-Standardort
// neben Projekt/Gruppe bzw. unter dem Scan-Pfad. '' wenn nichts existiert.
var
  Path : string;
begin
  Result := '';
  Path := TBaseline.ResolveConfigured(AConfiguredFile, FCurrentBaseDir);
  if Path <> '' then
  begin
    if Assigned(AProbed) then AProbed.Add(Path);
    if FileExists(Path) then Exit(Path);
    Exit;                    // explizit konfiguriert, aber fehlt -> kein .sca-Raten
  end;
  Result := TBaseline.ResolveBaselinePath(CurrentProjOrGroupFile,
    ScanRootDir, AProbed);
end;

function TAnalyserFrame.CurrentBaselineScope: TBaselineScope;
// WIRT-Anteil: der Modus kommt aus den Frame-Settings
// ([Baseline] PathInFingerprint), die Wurzel aus ScanRootDir. Die
// REGEL selbst steht in TBaselineScope.FromSettings, samt der
// Begruendung, warum sie zentral liegt.
begin
  Result := TBaselineScope.FromSettings(
    Assigned(FRepoSettings) and FRepoSettings.BaselinePathInFingerprint,
    CurrentProjOrGroupFile, ScanRootDir);
end;

procedure TAnalyserFrame.RefreshBaselineSet;
// Laedt (oder leert) das Baseline-Fingerprint-Set. Quelle: [Baseline]
// File= oder der .sca-Standardort (Inkrement 4). FAllFindings/Export
// bleiben unberuehrt - nur der Anzeige-Filter in ApplyFilter nutzt das Set.
var
  Path : string;
begin
  if not Assigned(FBaselineSet) then Exit;
  if (not Assigned(FRepoSettings)) or (not FRepoSettings.BaselineOnlyNew) then
  begin
    FBaselineSet.Clear;
    Exit;
  end;
  Path := ResolveUiBaselinePath(FRepoSettings.BaselineFile, nil);
  if Path = '' then
  begin
    FBaselineSet.Clear;
    Exit;
  end;
  // GRENZE (TBaselineScope Schritt-6-Teilumfang): die Globals werden
  // weiter gespiegelt, weil der HTML-Export seinen Fingerprint noch ueber
  // die parameterlose TBaseline.Fingerprint-Fassung (FromGlobals) zieht.
  // Der Anzeige-Filter selbst haengt seit Schritten 2-6 am Zuschnitt, den
  // LoadFromFile speichert - nicht mehr am Prozess-Zustand zum
  // Abfragezeitpunkt.
  uSCAConsts.BaselinePathFingerprint := FRepoSettings.BaselinePathInFingerprint;
  uSCAConsts.BaselineFingerprintRoot :=
    TBaselineScope.RootForProject(CurrentProjOrGroupFile, ScanRootDir);
  try
    FBaselineSet.LoadFromFile(Path, CurrentBaselineScope);
  except
    // Defensiv: ein Baseline-Lesefehler darf die Anzeige nicht kippen ->
    // leeres Set = Filter wirkungslos (fail-open, alle Funde sichtbar).
    FBaselineSet.Clear;
  end;
end;

function TAnalyserFrame.OfferWriteBaseline(const AProbedText: string): Boolean;
// Dialog 'keine Baseline gefunden - jetzt schreiben?' inkl. Schreiben an
// den .sca-Standardort. False = Nutzer hat abgebrochen oder es gibt
// nichts zu schreiben (Aufrufer laesst den Haken aus).
var
  Target : string;
begin
  Result := False;
  if MessageDlg(
       _('Baseline is enabled but no baseline file was found.') + sLineBreak +
       _('Looked for:') + sLineBreak + AProbedText + sLineBreak +
       _('Write a new baseline with the current findings now?'),
       mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  if (not Assigned(FAllFindings)) or (FAllFindings.Count = 0) then
  begin
    MessageDlg(_('No findings to write. Run an analysis first.'),
      mtInformation, [mbOK], 0);
    Exit;
  end;
  Target := TBaseline.DefaultBaselineTarget(CurrentProjOrGroupFile,
    ScanRootDir);
  if Target = '' then
  begin
    MessageDlg(_('No scan target selected - pick a path or project first.'),
      mtInformation, [mbOK], 0);
    Exit;
  end;
  try
    ForceDirectories(ExtractFilePath(Target));
    // GESCHRIEBENE Anzahl melden, nicht FAllFindings.Count: Lesefehler
    // sind nicht baseline-faehig und werden von Write uebersprungen.
    var Written := TBaseline.Write(FAllFindings, Target,
      CurrentBaselineScope);
    StatusMode(Format(_('Baseline written: %s (%d findings)'),
      [ExtractFileName(Target), Written]));
    Result := True;
  except
    // noinspection ExceptionTooGeneral
    // Fehlergrenze an der Action-Grenze: jeder Schreibfehler soll als
    // Klartext beim Nutzer ankommen.
    on E: Exception do
      MessageDlg(Format(_('Could not write baseline: %s'), [E.Message]),
        mtError, [mbOK], 0);
  end;
end;

procedure TAnalyserFrame.ToggleBaselineOnlyNew(ANewVal: Boolean);
// Kern des Hamburger-Hakens 'Show only new findings (baseline)'.
// AKTIVIEREN ohne auffindbare Datei bietet an, sofort eine zu schreiben
// (.sca-Standardort) - kein harter Abbruch wie in der CLI, aber auch
// kein stilles Weiterlaufen (Konzept par.3/par.4).
var
  Probed : TStringList;
begin
  if not Assigned(FRepoSettings) then Exit;
  if ANewVal then
  begin
    Probed := TStringList.Create;
    try
      if (ResolveUiBaselinePath(FRepoSettings.BaselineFile, Probed) = '') and
         (not OfferWriteBaseline(Probed.Text)) then
        Exit;              // Setting bleibt aus; Popup-Sync liest die INI
    finally
      Probed.Free;
    end;
  end;
  FRepoSettings.BaselineOnlyNew := ANewVal;
  try FRepoSettings.Save; except end;
  RefreshBaselineSet;
  // Der Toggle aendert die sichtbare Menge im Ganzen - die Combos muessen
  // ihr folgen (Konsistenz-Vertrag mit dem Grid), inklusive Reset auf
  // 'All' wie nach einem Scan.
  RebuildFilterCombos;
  ApplyFilter;
end;

procedure TAnalyserFrame.BaselineOnlyNewClick(Sender: TObject);
// Haken umschalten - dieselbe Einstellung, die Standalone und CLI lesen
// ([Baseline] OnlyNew in der geteilten analyser.ini). Vorher frisch
// laden, damit ein von aussen geaenderter Wert korrekt invertiert wird.
begin
  if not Assigned(FRepoSettings) then Exit;
  // Schlaegt das Load fehl, wird NICHT umgeschaltet - denn
  // ToggleBaselineOnlyNew ruft Save, und Save schreibt das GANZE Objekt
  // zurueck. Nach einem Analyse-Lauf traegt FRepoSettings noch den
  // transienten Stand aus TIDEAnalysisPrep.SetupForRun (UseIdeRuleSet
  // spiegelt IdeProfile/IdeMinSeverity in Profile/MinSeverity); ohne
  // frisches Load landet genau das in [Rules] Profile - dem Schluessel, den
  // CLI und Standalone lesen. Das ist derselbe Fehler, den 3ff1b80 fuer
  // ProfileChange behoben hat, und der Kommentar dort zitiert diese
  // Routine als "gleiches Muster" - bis 2026-08-19 zu Unrecht: hier stand
  // 'try Load except end' und danach unbedingt geschrieben.
  try
    FRepoSettings.Load;
  except
    // Keine Modal-Dialoge im Klick-Pfad (s. ProfileChange) - aber auch
    // nicht wortlos nichts tun: der Haken bleibt sichtbar stehen, wo er
    // war, und die Statuszeile sagt warum.
    StatusMode(_('Settings could not be reloaded - baseline filter unchanged.'));
    Exit;
  end;
  ToggleBaselineOnlyNew(not FRepoSettings.BaselineOnlyNew);
end;

procedure TAnalyserFrame.WriteBaselineClick(Sender: TObject);
// Schreibt die aktuellen (UNgefilterten) Funde als Baseline-JSON. Format ist
// identisch zu CLI --write-baseline + HTML-Export -> die Datei kann als "nur
// neue Funde"-Baseline (Tools > Options) gesetzt oder in CI/HTML weiter-
// verwendet werden.
var
  Dlg       : TFileSaveDialog;
  Fn        : string;
  DefTarget : string;
begin
  if (not Assigned(FAllFindings)) or (FAllFindings.Count = 0) then
  begin
    MessageDlg(_('No findings to write. Run an analysis first.'),
      mtInformation, [mbOK], 0);
    Exit;
  end;
  Fn  := '';
  Dlg := TFileSaveDialog.Create(nil);
  try
    Dlg.DefaultExtension := 'json';
    with Dlg.FileTypes.Add do
    begin
      DisplayName := _('Baseline JSON');
      FileMask    := '*.json';
    end;
    // .sca-Standardziel vorbelegen (Konzept par.3); Fallback wie bisher.
    DefTarget := TBaseline.DefaultBaselineTarget(CurrentProjOrGroupFile,
      ScanRootDir);
    if DefTarget <> '' then
    begin
      try ForceDirectories(ExtractFilePath(DefTarget)); except end;
      Dlg.DefaultFolder := ExcludeTrailingPathDelimiter(
        ExtractFilePath(DefTarget));
      Dlg.FileName := ExtractFileName(DefTarget);
    end
    else
    begin
      Dlg.FileName := 'sca.baseline.json';
      if (FCurrentBaseDir <> '') and DirectoryExists(FCurrentBaseDir) then
        Dlg.DefaultFolder := FCurrentBaseDir;
    end;
    if Dlg.Execute then
      Fn := Dlg.FileName;
  finally
    Dlg.Free;
  end;
  if Fn = '' then Exit;
  try
    var Written := TBaseline.Write(FAllFindings, Fn, CurrentBaselineScope);
    StatusMode(Format(_('Baseline written: %s (%d findings)'),
      [ExtractFileName(Fn), Written]));
  except
    on E: Exception do
      MessageDlg(Format(_('Could not write baseline: %s'), [E.Message]),
        mtError, [mbOK], 0);
  end;
end;

// ---------------------------------------------------------------------------
// Stat-Tile Klick-Handler: setzen Severity- bzw. Type-Filter.
// Sender.Tag = Ord(TFilterMode) bzw. Ord(TTypeFilter).
// FilterCombo.OnChange feuert -> ApplyFilter laeuft automatisch.
// ---------------------------------------------------------------------------
procedure TAnalyserFrame.TileClickSeverity(Sender: TObject);
// WICHTIG: TComboBox.ItemIndex-Setter feuert OnChange NICHT (nur User-
// Interaktion tut das). Wir muessen FilterChange/TypeFilterChange explizit
// aufrufen, sonst aktualisiert sich das Grid nicht.
//
// Sender.Tag ist der COMBO-Tag des Ziels: Ord(TFilterMode) fuer die
// Gruppen-Kacheln, KIND_TAG_BASE+Ord(Kind) fuer die Detektor-Kacheln
// (ReadErrors/Cyclomatic - deren fm-Modi flogen mit dem Checklist-Dedup
// 2026-07-24 aus der Combo; die alten Ord(fm...)-Tags verfehlten IMMER
// und fielen still auf 'All', Chargen-Review 06.09.).
var
  TargetTag : Integer;
begin
  if not Assigned(FFilterCombo) or not (Sender is TComponent) then Exit;
  TargetTag := TComponent(Sender).Tag;
  // VOR der Zielsuche: eine offene Fuzzy-Reduktion tag-treu zuruecklegen,
  // damit die Suche die VOLLE Liste sieht (sonst verfehlte der Klick
  // sein Ziel, sobald der Nutzer gerade getippt hatte).
  if Assigned(FFilterSearch) then FFilterSearch.NoteHostSelection;
  if Assigned(FTypeCombo) and (FTypeCombo.ItemIndex <> 0) then
    FTypeCombo.ItemIndex := 0;
  Inc(FApplyFilterDepth);
  try
    // ERST der Type-Wechsel: TypeFilterChange baut seit 2026-09-06 die
    // Severity-Combo fuer die neue Sicht um (Auswahl-Erhalt aus den
    // FELDERN). Liefe er NACH der Zielsuche, wuerfe der Umbau die
    // Kachel-Auswahl wieder weg - Blocker des Chargen-Reviews 06.09.:
    // alle fuenf Severity-Kacheln zeigten 'All'.
    TypeFilterChange(FTypeCombo);
    // DANN das Ziel in der frisch aufgebauten tfAll-Liste suchen.
    // Tag-Suche mit Miss-Rueckfall auf 'All' (geteilt,
    // TTileFilterSelect.SelectByTag - Begruendung dort; der Eintrag
    // kann baseline-bereinigt fehlen, die Kachel zaehlt die
    // Gesamtmenge). Commit-Gedaechtnis des Fuzzy-Helfers nachziehen,
    // auch im Miss-Fall (programmatisches ItemIndex sieht er nicht).
    TTileFilterSelect.SelectByTag(FFilterCombo, TargetTag);
    if Assigned(FFilterSearch) then FFilterSearch.NoteHostSelection;
    FilterChange(FFilterCombo);
  finally
    Dec(FApplyFilterDepth);
  end;
  ApplyFilter;
end;

procedure TAnalyserFrame.TileClickType(Sender: TObject);
var
  Target : TTypeFilter;
begin
  if not Assigned(FTypeCombo) or not (Sender is TComponent) then Exit;
  Target := TTypeFilter(TComponent(Sender).Tag);
  // Offene Fuzzy-Reduktion zuruecklegen, Begruendung s. TileClickSeverity.
  if Assigned(FFilterSearch) then FFilterSearch.NoteHostSelection;
  if Assigned(FFilterCombo) and (FFilterCombo.ItemIndex <> 0) then
    FFilterCombo.ItemIndex := 0;
  // TAG-Suche statt ItemIndex := Ord(Target): RebuildFilterCombos
  // entfernt Typ-Eintraege ohne Treffer, danach gilt Index <> Ord -
  // der Direktindex selektierte den FALSCHEN Typ (z.B. Hotspot statt
  // Vulnerability) oder lief ins Leere (Review 2026-08-12,
  // Logik-Dimension; die EXE suchte schon immer per Tag).
  // Suche samt Miss-Rueckfall s. TileClickSeverity.
  TTileFilterSelect.SelectByTag(FTypeCombo, Ord(Target));
  // Commit-Gedaechtnis nachziehen, Begruendung s. TileClickSeverity.
  if Assigned(FFilterSearch) then FFilterSearch.NoteHostSelection;
  // ItemIndex-Setter feuert KEIN OnChange - explizit triggern; ApplyFilter
  // erst danach einmal, s. FApplyFilterDepth.
  Inc(FApplyFilterDepth);
  try
    FilterChange(FFilterCombo);
    TypeFilterChange(FTypeCombo);
  finally
    Dec(FApplyFilterDepth);
  end;
  ApplyFilter;
end;

procedure TAnalyserFrame.TileClickClear(Sender: TObject);
// Codequalitaet-Kachel: kein semantischer Filter (Score ist eine Aggregation).
// Klick setzt beide Filter auf "Alle" zurueck - praktisch als Reset-Button.
begin
  // Offene Fuzzy-Reduktion ZUERST zuruecklegen: in einer reduzierten
  // Liste ist Index 0 irgendein Treffer, nicht 'All' - erst nach dem
  // Zuruecklegen ist Index 0 wieder der All-Eintrag.
  if Assigned(FFilterSearch) then FFilterSearch.NoteHostSelection;
  if Assigned(FFilterCombo) then FFilterCombo.ItemIndex := 0;
  if Assigned(FTypeCombo)   then FTypeCombo.ItemIndex   := 0;
  // Commit-Gedaechtnis nachziehen, Begruendung s. TileClickSeverity.
  if Assigned(FFilterSearch) then FFilterSearch.NoteHostSelection;
  // ItemIndex-Setter feuert KEIN OnChange - explizit triggern; ApplyFilter
  // erst danach einmal, s. FApplyFilterDepth.
  Inc(FApplyFilterDepth);
  try
    if Assigned(FFilterCombo) then FilterChange(FFilterCombo);
    if Assigned(FTypeCombo)   then TypeFilterChange(FTypeCombo);
  finally
    Dec(FApplyFilterDepth);
  end;
  ApplyFilter;
end;

// ---------------------------------------------------------------------------
// Doppelklick -> Datei in IDE oeffnen, direkt zur gefundenen Zeile springen
// ---------------------------------------------------------------------------
procedure TAnalyserFrame.GridDblClick(Sender: TObject);
var
  row, idx: Integer;
  absPath : string;
  lineNo  : Integer;
  F       : TLeakFinding;
begin
  row := FResultGrid.Row;
  if row < 1 then Exit;
  idx := row - 1;
  if (idx < 0) or (idx >= FDisplayedFindings.Count) then Exit;

  F       := FDisplayedFindings[idx];
  absPath := F.FileName;
  lineNo  := StrToIntDef(F.LineNumber, 0);
  if absPath = '' then Exit;

  if not FileExists(absPath) then
  begin
    StatusMode(_('File not found: ') + absPath);
    Exit;
  end;

  // .pas-Befund: derselbe Sprung wie im File-Findings-Panel. Er schliesst
  // hoechstens die DFM derselben Unit, wenn sie von einem DFM-Sprung noch
  // als freistehender Text offen ist - nie das Form-Modul selbst (das
  // crashte die IDE einmal mit "Der Referenzzaehler von Instanz von Klasse
  // TEditSource zeigt die Anzahl 1"). Zentriert wird nur nach Erfolg - lehnt
  // der Nutzer das Schliessen ab, liegt oben noch die DFM.
  // Die Statuszeile meldet, was WIRKLICH geschah (FindingJumpStatusText):
  // bis 2026-11-14 stand dort "Opened" auch nach einem gescheiterten
  // Sprung - etwa wenn der Nutzer die Rueckfrage der IDE beim Schliessen
  // des Form-Moduls abbrach, ein Sprung schon lief oder der Fund keine
  // Zeile hat.
  // Projektdatei-Fund (SCA209-217, Konzept_ProjektFormEintraege 4.6, E5):
  // .dpr/.dpk zeigt die IDE ueber das geladene Projekt an der Zeile;
  // .dproj/.groupproj - und eine .dpr, die kein geladenes Projekt fuehrt -
  // gehen an einen Texteditor ausserhalb der IDE, denn die IDE oeffnete sie
  // als Projekt. Nur hier, beim ausdruecklichen Oeffnen: die Vorschau beim
  // Durchblaettern startet kein externes Programm.
  if IsProjectFileFinding(absPath) then
  begin
    if GLiveAnalyserFrame <> Pointer(Self) then Exit;   // Lifecycle-Sentinel
    var Outcome: TFindingJumpOutcome := fjoNotOpened;
    var OpenErr: string := '';
    if (FindingFileOpenerOf(absPath) = ffoProjectSource)
       and TIDEEditor.ShowFileCenteredAtLine(absPath, lineNo) then
      Outcome := fjoOpened
    else if TIDEEditor.OpenInTextEditor(absPath, lineNo, OpenErr) then
      Outcome := fjoTextEditor;
    if Outcome = fjoOpened then
      ScheduleHighlightRefresh(absPath);
    if (Outcome = fjoNotOpened) and (OpenErr <> '') then
      StatusMode(Format('%s - %s',
        [FindingJumpStatusText(Outcome, absPath, lineNo), OpenErr]))
    else
      StatusMode(FindingJumpStatusText(Outcome, absPath, lineNo));
    Exit;
  end;

  if not SameText(ExtractFileExt(absPath), '.dfm') then
  begin
    if GLiveAnalyserFrame <> Pointer(Self) then Exit;   // Lifecycle-Sentinel
    var Shown: Boolean := TIDEEditor.ShowFileCenteredAtLine(absPath, lineNo);
    ScheduleHighlightRefresh(absPath);
    StatusMode(FindingJumpStatusText(PAS_JUMP_OUTCOME[Shown], absPath, lineNo));
    Exit;
  end;

  // .dfm-Befund: die DFM kommt als Text (TIDEEditor.ShowDfmAsTextAtLine).
  // Ist die Unit offen, schliesst die IDE dafuer ihr Form-Modul - bei
  // ungespeicherten Aenderungen mit ihrer eigenen Rueckfrage.
  //   ofmDfmAsText -> DFM steht als Text im Editor, Caret auf der Befund-Zeile
  //   ofmRegular   -> Sprung kam nicht zustande, Caret unangetastet
  var Mode: TOpenFileMode := OpenFileAtLine(absPath, lineNo);
  // Editor-Line-Highlights setzen — Datei ist jetzt offen, alle Befunde
  // der Datei werden mit Stripe markiert (Multi-Marker-Modell).
  ScheduleHighlightRefresh(absPath);
  StatusMode(FindingJumpStatusText(
    DFM_JUMP_OUTCOME[Mode = ofmDfmAsText], absPath, lineNo));
end;

procedure TAnalyserFrame.HighlightAllFindingsInFile(const AFileName: string);
// Multi-File-Marker-Refresh: bauen Eintraege fuer ALLE Dateien der
// aktuellen FDisplayedFindings-Liste und uebergeben sie an den
// GHighlighter. Der AFileName-Parameter ist nur noch ein Vermerk
// "welche Datei hat den Refresh angefordert" - das Ergebnis ist
// dasselbe, egal wer ihn ausloest. Der Highlighter zeigt die
// Marker auf JEDEM Editor-Tab dessen Datei in FDisplayedFindings
// vertreten ist; Tab-Wechsel funktioniert ohne weiteren Refresh.
//
// Pro Marker:
//   - FileName  -> Bucket-Schluessel im Multi-File-Marker-Dictionary
//   - Title/Desc/Badge/Fix -> Hover-Overlay-Inhalt
//   - Color via SeverityAccent (Severity-abhaengige Stripe-Farbe wie im Grid)
//
// Marker-Anzahl ist <= FDisplayedFindings.Count; bei 5000+ Findings
// kostet die Liste etwa 2-3 MB Heap - akzeptabel, Lookup ist O(1)
// per Datei.
var
  i        : Integer;
  F        : TLeakFinding;
  Entries  : TArray<TFindingMarkEntry>;
  Count    : Integer;
  LineNo   : Integer;
  DispSev  : TFindingSeverity;
begin
  if not Assigned(GHighlighter) or not Assigned(FDisplayedFindings) then Exit;
  // Scheme + Dark-Flag aus globalem Cache (siehe BuildMarkEntries fuer
  // Hintergrund).
  SetLength(Entries, FDisplayedFindings.Count);
  Count := 0;
  for i := 0 to FDisplayedFindings.Count - 1 do
  begin
    F := FDisplayedFindings[i];
    if not Assigned(F) then Continue;
    if F.FileName = '' then Continue;
    LineNo := StrToIntDef(F.LineNumber, 0);
    if LineNo <= 0 then Continue;
    DispSev := SeverityFromKindLevel(F.Kind, F.Severity);
    var FH := FixHint(F);
    Entries[Count].FileName := F.FileName;
    Entries[Count].Line     := LineNo;
    var DescText : string;
    Entries[Count].Title    := BuildFindingTitle(F, DescText);
    Entries[Count].Desc     := DescText
                               + RelatedLinesHint(F.RelatedLines);
    Entries[Count].Badge    := F.TypeText + _(' · ') + F.SeverityText;
    // Kurzer Regelname fuer die Kurzform des Nur-Text-Hints (der Titel
    // passt laut Messung 0.3 mehrheitlich nicht in die Restbreite).
    Entries[Count].RuleName := KindName(F.Kind);
    Entries[Count].RelatedLines := F.RelatedLines;
    Entries[Count].StructureChain := F.StructureChain;
    Entries[Count].AfterChain := FH.AfterChain;
    Entries[Count].Color    := EditorAccent(DispSev,
                                 GCachedEditorScheme, GCachedEditorBgDark);
    Entries[Count].Fix      := FH.After;
    Entries[Count].Severity := DispSev;
    // Muss mit BuildMarkEntries synchron bleiben - diese Schleife ist die
    // Frame-Variante derselben Umwandlung (Dock-Panel-Pfad), die andere
    // bedient den Silent-Scan. Fehlt EndLine hier, blieben Bereichsfunde
    // ausgerechnet im Hauptpfad einzeilig markiert.
    Entries[Count].EndLine  := F.SpanEnd;
    Inc(Count);
  end;
  SetLength(Entries, Count);

  GHighlighter.SetAllFindings(Entries);
end;

function TAnalyserFrame.OpenFileAtLine(const AbsPath: string;
  LineNumber: Integer): TOpenFileMode;
// Thin-Wrapper - Logik in uIDEEditorIntegration.TIDEEditor (mit
// Supports-Casts statt as-Cast). Behalten als Frame-Methode weil
// GridDblClick es aufruft und der Lifecycle-Sentinel-Schutz weiter
// ueber den Frame laufen soll (Defensive: kein OpenFile wenn der
// Frame gerade zerstoert wird).
begin
  Result := ofmRegular;
  if GLiveAnalyserFrame <> Pointer(Self) then Exit;
  Result := TIDEEditor.OpenFileAtLine(AbsPath, LineNumber);
end;

procedure TAnalyserFrame.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
  if (AParent <> nil) and not (csDestroying in ComponentState) then
  begin
    RefreshFromIDETheme;
    if HandleAllocated then
    begin
      // Sofortiger deferred Pass: IDE setzt Dock-Bounds NACH SetParent.
      PostMessage(Handle, WM_SCA_REFIT, 0, 0);
      // Timer-gesicherter zweiter Pass (300 ms): ProcessMessages waehrend
      // der IDE-Drag-Animation kann den PostMessage oben zu frueh leeren
      // (noch vor dem finalen Bounds-Set). 300 ms > HintPanel-Polling-
      // Intervall (250 ms) - damit sind Dock-Animation und Floating-Property
      // sicher stabil. Timer laeuft unabhaengig vom Message-Queue-Timing.
      if not Assigned(FDockRefitTimer) then
      begin
        FDockRefitTimer          := TTimer.Create(Self);
        FDockRefitTimer.Interval := 300;
        FDockRefitTimer.OnTimer  := DockRefitTimerFired;
      end;
      FDockRefitTimer.Enabled := False;
      FDockRefitTimer.Enabled := True;
    end;
  end;
end;

procedure TAnalyserFrame.CMStyleChanged(var Message: TMessage);
// Zweiter Theme-Trigger neben TIDETheme.Subscribe (= INTAIDEThemingServices-
// Notifier). VCL feuert CM_STYLECHANGED via WndProc-Kette an jeden Control
// wenn TStyleManager.SetStyle laeuft. Im Docked-Modus ist das oft der einzige
// Pfad der unseren Frame erreicht: TopForm ist dort das IDE-Main-Window,
// dessen ApplyTheme nicht in unseren Frame-Subtree propagiert; die VCL-
// Nachricht hingegen wandert ueber Parent-Hierarchie und Control-Iteration
// an alle Children. Forwarding an RefreshFromIDETheme -> per-Control
// ApplyTheme im TIDETheme-Manager.
begin
  inherited;
  if csDestroying in ComponentState then Exit;
  RefreshFromIDETheme;
end;

procedure TAnalyserFrame.WMScaRefit(var Message: TMessage);
var
  W: Integer;
begin
  // AlignControls ist durch csLoading blockiert (IDE-Dock-Restore via DFM).
  // Panels sind dynamisch erstellt (kein csLoading) - direktes Width-Setzen
  // umgeht den Block; Panel.OnResize faellt aus -> Controller reagiert.
  // Self.ClientWidth via Win32 GetClientRect - immer korrekt, auch bei
  // blockiertem AlignControls.
  W := ClientWidth;
  if (W > 0) and Assigned(FPanelPath) then
  begin
    if FPanelPath.Width    <> W then FPanelPath.Width    := W;
    if FPanelFilters.Width <> W then FPanelFilters.Width := W;
    if FPanelSearch.Width  <> W then FPanelSearch.Width  := W;
    if FPanelStats.Width   <> W then FPanelStats.Width   := W;
  end;
  FrameResize(Self);
end;

procedure TAnalyserFrame.DockRefitTimerFired(Sender: TObject);
// One-Shot (300 ms nach SetParent): garantiert FrameResize NACH dem
// vollstaendigen Dock-Vorgang. 300 ms > HintPanel-Polling (250 ms),
// sodass IDE-Dock-Animation und DFM-Restore sicher abgeschlossen sind.
// Bypassed AlignControls (csLoading-Block) durch direktes Panel-Width-Setzen.
var
  W: Integer;
begin
  FDockRefitTimer.Enabled := False;
  if not HandleAllocated then Exit;
  W := ClientWidth;
  if (W > 0) and Assigned(FPanelPath) then
  begin
    if FPanelPath.Width    <> W then FPanelPath.Width    := W;
    if FPanelFilters.Width <> W then FPanelFilters.Width := W;
    if FPanelSearch.Width  <> W then FPanelSearch.Width  := W;
    if FPanelStats.Width   <> W then FPanelStats.Width   := W;
  end;
  FrameResize(Self);
end;

procedure TAnalyserFrame.Resize;
// VCL-Override: feuert bei JEDEM Bounds-Change (Dock, Undock, Manual-
// Resize, Parent-Re-Layout). Robuster als das OnResize-Event, das die
// IDE-Dock-Logik bei Float->Dock-Transitions teilweise verschluckt.
begin
  inherited;
  // Hilfe-Panel-Layout (Dock-Sync + 1/3-Breite + Vorher/Nachher-Haelften)
  // ist nach uIDEHelpPanel.TFindingHintPanel.ApplyLayout ausgelagert.
  if Assigned(FHintPanel) then
    FHintPanel.ApplyLayout;
  if Assigned(FResultGrid) then
    GridResize(FResultGrid);
  // Sofortiger Pass - kann stale Panel-Breiten sehen falls VCL-AlignControls
  // fuer die Child-Panels noch nicht propagiert hat (RequestAlign/CM_ALIGN
  // laeuft manchmal versetzt gegenueber Frame.Resize).
  FrameResize(Self);
  // Deferred zweiter Pass: korrekte Panel-Breiten nach abgeschlossener
  // VCL-Alignment-Kaskade. Zusammen mit dem PostMessage in SetParent
  // deckt das beide Dock-Races ab.
  if HandleAllocated then
    PostMessage(Handle, WM_SCA_REFIT, 0, 0);
end;

// ---------------------------------------------------------------------------
// Grid-Zeichnen
// ---------------------------------------------------------------------------
procedure TAnalyserFrame.GridResize(Sender: TObject);
// Thin Delegate - Logik in uFindingGridRenderer.TFindingGridLayout.
// Wrapper bleibt bestehen weil das OnResize-Event ein method-of-object
// erwartet. (Die EXE ruft den Helper nicht - sie hat fuenf Spalten.)
begin
  // Hat der Nutzer Breiten gezogen (oder wurden gespeicherte geladen),
  // gehoeren sie ihm: kein Resize darf sie ueberschreiben - wie im
  // Datei-Fund-Panel. Bis 2026-11-14 setzte jeder Resize Typ-, Regel- und
  // Schweregrad-Spalte zurueck.
  if FUserSizedCols then Exit;
  TFindingGridLayout.SetColumnWidths(FResultGrid);
end;

procedure TAnalyserFrame.GridUserColSized(Sender: TObject);
// Ein abgeschlossenes Ziehen einer Spalte (TColumnSizingGrid): die Breiten
// gehoeren ab jetzt dem Nutzer und werden sofort gespeichert.
begin
  FUserSizedCols := True;
  SaveGridColumnWidths;
end;

procedure TAnalyserFrame.LoadGridColumnWidths;
// Gespeicherte Breiten aus analyser.ini. Fehlt der Schluessel oder ist er
// unlesbar (andere Spaltenzahl, von Hand verdorben), bleibt die Vorgabe,
// und GridResize streckt die Regel-Spalte wie bisher. Laeuft im Aufbau des
// Fensters - eine gesperrte oder kaputte INI darf ihn nicht abbrechen.
var
  Path : string;
  Text : string;
  Ini  : TMemIniFile;
begin
  Path := FRepoSettings.ConfigFilePath;
  if (Path = '') or not FileExists(Path) then Exit;
  // Text startet leer (verwalteter String) und bleibt es, wenn das Lesen
  // wirft - ReadString weist erst nach dem Lesen zu.
  try
    Ini := TMemIniFile.Create(Path);
    try
      Text := Ini.ReadString(GRID_INI_SECTION, GRID_INI_KEY_WIDTHS, '');
    finally
      Ini.Free;
    end;
  except
    on EStackExhausted do raise;
    on E: Exception do
      // Unlesbare INI: die Vorgabe bleibt, nur die Diagnose erfaehrt es.
      // noinspection DebugOutput
      OutputDebugString(PChar(Format(
        'SCA grid: column widths not read (%s: %s)', [E.ClassName, E.Message])));
  end;
  if (Text <> '') and
     TFindingGridLayout.ApplyGridWidthsText(FResultGrid, Text) then
    FUserSizedCols := True;
end;

procedure TAnalyserFrame.SaveGridColumnWidths;
// Sofort je Ziehen, nicht erst beim Schliessen: beim Beenden der IDE
// stuerzt Embarcadero-Code regelmaessig ab (WER-Muster seit Juli 2026) -
// die Breiten waeren dann verloren. TCommentPreservingIni wie das Panel,
// damit die Erklaerbloecke der analyser.ini erhalten bleiben.
var
  Path   : string;
  Text   : string;
  Reason : string;
  Ini    : TCommentPreservingIni;
begin
  if not FUserSizedCols then Exit;
  Text := TFindingGridLayout.GridWidthsText(FResultGrid);
  Path := FRepoSettings.ConfigFilePath;
  if (Text = '') or (Path = '') then Exit;
  try
    Ini := TCommentPreservingIni.Create(Path);
    try
      Ini.WriteString(GRID_INI_SECTION, GRID_INI_KEY_WIDTHS, Text);
      // UpdateFile wirft nicht: eine gesperrte oder nicht ladbare Datei
      // meldet es mit False (uRepoSettings) - auch das gehoert in die
      // Diagnose.
      if not Ini.UpdateFile then
        Reason := 'analyser.ini not written (locked or not loadable)';
    finally
      Ini.Free;
    end;
  except
    on EStackExhausted do raise;
    on E: Exception do
      Reason := E.ClassName + ': ' + E.Message;
  end;
  // Ein Schreibfehler eskaliert nie ans Plugin (wie das Panel): die Breiten
  // gelten in dieser Sitzung trotzdem - nur die Diagnose erfaehrt es.
  if Reason <> '' then
  begin
    // noinspection DebugOutput
    OutputDebugString(PChar('SCA grid: column widths not saved - ' + Reason));
  end;
end;

procedure TAnalyserFrame.InitGridConfig;
// Bau-once: alle 3 Closures (StyleServices, CellText, CellSeverity) werden
// hier EINMAL alloziert. Vorher: pro DrawCell-Aufruf - 3 anonyme Methoden +
// Config-Record × ~300 sichtbare Zellen pro Repaint = ~900 Heap-Allokationen
// pro Frame. Bei Mausrad-Scroll waren das mehrere tausend kleine Objekte
// pro Sekunde → GDI/Paint kam nicht hinterher → Event-Stau.
//
// Sort-Indicator (FSortColumn / FSortDescending) wird in GridDrawCell pro
// Frame im Config aktualisiert - kostet nur 2 Integer-Writes, keine Alloc.
begin
  FGridConfig := TFindingGridRenderer.IDEConfig(FSortColumn, FSortDescending);
  FGridConfig.GetStyleServices :=
    function: TCustomStyleServices
    var
      Theming: IOTAIDEThemingServices;
    begin
      // Cache-Hit: stabile Theme-Referenz, kein QueryInterface pro Zelle.
      // Invalidierung in RefreshFromIDETheme.
      if FCachedIDEStyles <> nil then Exit(FCachedIDEStyles);
      if Supports(BorlandIDEServices, IOTAIDEThemingServices, Theming) then
        FCachedIDEStyles := Theming.StyleServices;
      Result := FCachedIDEStyles;
    end;
  FGridConfig.GetCellText :=
    function(ACellCol, ACellRow: Integer): string
    var
      f : TLeakFinding;
    begin
      if ACellRow = 0 then
        Result := FResultGrid.Cells[ACellCol, 0]
      else if (FDisplayedFindings <> nil) and
              (ACellRow >= 1) and
              (ACellRow <= FDisplayedFindings.Count) then
      begin
        f := FDisplayedFindings[ACellRow - 1];
        case ACellCol of
          FINDING_COL_FILE:     Result := ExtractFileName(f.FileName);
          FINDING_COL_METHOD:   Result := f.MethodName;
          FINDING_COL_LINE:     Result := f.LineNumber;
          FINDING_COL_TYPE:     Result := f.TypeText;
          FINDING_COL_RULE: begin
               var Dummy: string;
               Result := BuildFindingTitle(f, Dummy);
             end;
          FINDING_COL_SEVERITY: Result := f.SeverityText;
        else
          Result := '';
        end;
      end
      else
        // Placeholder-Zeile (z.B. 'Keine Eintraege...') - aus Cells lesen.
        Result := FResultGrid.Cells[ACellCol, ACellRow];
    end;
  FGridConfig.GetCellSeverity :=
    function(ACellRow: Integer): TFindingSeverity
    var
      f : TLeakFinding;
    begin
      if (FDisplayedFindings <> nil) and
         (ACellRow >= 1) and
         (ACellRow <= FDisplayedFindings.Count) then
      begin
        f := FDisplayedFindings[ACellRow - 1];
        Result := SeverityFromKindLevel(f.Kind, f.Severity);
      end
      else
        Result := fsUnknown;
    end;
end;

procedure TAnalyserFrame.GridDrawCell(Sender: TObject; ACol, ARow: Integer;
  Rect: TRect; State: TGridDrawState);
// Reicht die in InitGridConfig vorbereitete Config durch. Sort-Indikator-
// Felder werden pro Aufruf aktualisiert (2 Integer-Writes), die Closures
// bleiben stabil.
begin
  // Malfehler (2026-11-14): im Paint wird nicht umgebaut und nicht gemeldet
  // - jede Zelle jedes Repaints liefe sonst in einen IDE-Fehlerdialog. Der
  // erste Fehler sperrt das Malen und postet den Reset (WMScaDisplayReset).
  if FDisplayFault then Exit;
  FGridConfig.SortColumn     := FSortColumn;
  FGridConfig.SortDescending := FSortDescending;
  try
    TFindingGridRenderer.DrawCell(Sender, ACol, ARow, Rect, State, FGridConfig);
  except
    on EStackExhausted do raise;
    on E: Exception do
    begin
      FDisplayFault := True;
      try
        FDisplayFaultMsg := E.Message;
      except
        FDisplayFaultMsg := '';
      end;
      // Hoechstens EIN Reset unterwegs, und nur einer je Anzeige-Aufbau
      // (Review-Runde 2026-11-14, m6): scheitert auch das Malen nach dem
      // Reset, bleibt das Malen bis zum naechsten ApplyFilter gesperrt -
      // bis dahin kreisten Reset, Neumalen und Fehler ohne Ende.
      if not FDisplayResetPending and not FDisplayResetUsed
         and HandleAllocated then
        FDisplayResetPending := PostMessage(Handle, WM_SCA_DISPLAY_RESET, 0, 0);
    end;
  end;
end;

procedure TAnalyserFrame.InstallGridWheelCoalescer;
// Installiert einen Custom-WindowProc auf FResultGrid (Instance-Level
// Subclassing, kein neuer Component-Typ noetig). Das Original wird in
// FOrigGridWindowProc gemerkt und in GridWindowProc weitergerufen.
// Cleanup: beim Frame-Destroy gibt inherited FResultGrid frei -
// FOrigGridWindowProc zeigt dann ins Leere, wird aber nie wieder gerufen.
begin
  if FResultGrid = nil then Exit;
  FOrigGridWindowProc := FResultGrid.WindowProc;
  FResultGrid.WindowProc := GridWindowProc;
end;

procedure TAnalyserFrame.GridWindowProc(var Msg: TMessage);
// Coalescing: alle pendingenden WM_MOUSEWHEEL der Grid-Queue zu einem
// einzigen grossen Scroll falten. Vorher: jedes WM_MOUSEWHEEL fuehrte
// zu Scroll + Repaint; bei Repaint > Wheel-Tick-Intervall stauten sich
// Messages und der Grid scrollte sekundenlang nach dem Loslassen weiter.
// Nach Coalescing: 1 grosse Scrolloperation, 1 Repaint, kein Backlog.
var
  PendingMsg : TMsg;
  TotalDelta : Integer;
begin
  if Msg.Msg = WM_MOUSEWHEEL then
  begin
    TotalDelta := TWMMouseWheel(Msg).WheelDelta;
    // Pendingende WM_MOUSEWHEEL der gleichen HWND aus der Queue ziehen
    // (PM_REMOVE) und Delta aufsummieren. Andere Messages bleiben drin.
    while PeekMessage(PendingMsg, FResultGrid.Handle,
                      WM_MOUSEWHEEL, WM_MOUSEWHEEL, PM_REMOVE) do
      Inc(TotalDelta, SmallInt(HiWord(PendingMsg.wParam)));
    // SmallInt-Sattigung, damit HiWord-Roundtrip ueberlebt (Wrap waere
    // bei einem riesigen Burst sonst moeglich).
    if TotalDelta > High(SmallInt) then TotalDelta := High(SmallInt)
    else if TotalDelta < Low(SmallInt) then TotalDelta := Low(SmallInt);
    TWMMouseWheel(Msg).WheelDelta := SmallInt(TotalDelta);
  end;
  FOrigGridWindowProc(Msg);
end;

procedure TAnalyserFrame.InitDebounceTimers;
const
  DEBOUNCE_MS = 200;
begin
  FHighlightDebounceTimer := TTimer.Create(Self);
  FHighlightDebounceTimer.Interval := DEBOUNCE_MS;
  FHighlightDebounceTimer.Enabled  := False;
  FHighlightDebounceTimer.OnTimer  := HighlightDebounceFire;

  FFilterDebounceTimer := TTimer.Create(Self);
  FFilterDebounceTimer.Interval := DEBOUNCE_MS;
  FFilterDebounceTimer.Enabled  := False;
  FFilterDebounceTimer.OnTimer  := FilterDebounceFire;

  // Nav-Preview kuerzer (80 ms) als die teuren Rebuilds (200 ms) - der
  // Editor-Sprung soll sich beim Scrollen "live" anfuehlen, ist aber billig.
  FNavPreviewTimer := TTimer.Create(Self);
  FNavPreviewTimer.Interval := 80;
  FNavPreviewTimer.Enabled  := False;
  // 120 ms, etwas mehr als die 80 der Soft-Navigation: die Kopie ist die
  // schwerere Arbeit, und niemand liest die Zwischenablage in dem Moment,
  // in dem er die Zeile auswaehlt. Wird von jedem Auswahlwechsel neu
  // bewaffnet - bei gehaltener Pfeiltaste bleibt genau eine Kopie uebrig.
  FClipCopyTimer := TTimer.Create(Self);
  FClipCopyTimer.Interval := 120;
  FClipCopyTimer.Enabled  := False;
  FClipCopyTimer.OnTimer  := ClipCopyFire;
  FNavPreviewTimer.OnTimer  := NavPreviewFire;
  FLastPreviewRow  := -1;
end;

procedure TAnalyserFrame.HighlightDebounceFire(Sender: TObject);
// Idle-Tick erreicht - jetzt der eigentliche, teure Highlighter-Rebuild.
// Bei Pfeiltasten-Hold haben sich viele ScheduleHighlightRefresh-Aufrufe
// auf EINEN Timer-Reset reduziert; hier feuert er nur 1x nach Stopp.
begin
  if FHighlightDebounceTimer <> nil then
    FHighlightDebounceTimer.Enabled := False;
  if csDestroying in ComponentState then Exit;
  // Gefangen seit 2026-11-14: der Marker-Neubau ueber ALLE angezeigten Funde
  // ist die groesste zusammenhaengende Allokation des Docks (ein Eintrag je
  // Fund). Ein EOutOfMemory hier lief als IDE-Fehlerdialog aus dem Timer -
  // jetzt Marker weg, Meldung in die Statuszeile.
  try
    HighlightAllFindingsInFile(FPendingHighlightFile);
  except
    on EStackExhausted do raise;
    on E: Exception do
    begin
      try
        if Assigned(GHighlighter) then GHighlighter.Clear;
      except
      end;
      ReportDisplayFault(E.Message);
    end;
  end;
end;

procedure TAnalyserFrame.ScheduleHighlightRefresh(const AFileName: string);
// Statt direkt HighlightAllFindingsInFile zu rufen, 200ms-Timer resetten.
// Aufeinanderfolgende Aufrufe innerhalb des Intervalls kollabieren zu
// einem einzigen Rebuild nach User-Idle.
begin
  if FHighlightDebounceTimer = nil then
  begin
    // Setup noch nicht durch - synchron als Fallback, damit es zumindest
    // funktionert (z.B. fruehe Frame-Init-Pfade).
    HighlightAllFindingsInFile(AFileName);
    Exit;
  end;
  FPendingHighlightFile := AFileName;
  FHighlightDebounceTimer.Enabled := False; // reset countdown
  FHighlightDebounceTimer.Enabled := True;
end;

procedure TAnalyserFrame.FilterDebounceFire(Sender: TObject);
// Idle-Tick: jetzt der eigentliche ApplyFilter-Aufruf (Filter-Scan +
// Sort + Highlighter-Schedule).
begin
  if FFilterDebounceTimer <> nil then
    FFilterDebounceTimer.Enabled := False;
  if csDestroying in ComponentState then Exit;
  ApplyFilter;
end;

// ---------------------------------------------------------------------------
// Recent Paths -- duenne Wrapper um TRecentPaths (Common/uRecentPaths.pas).
// Pinned-Eintrag = aktuell geoeffnetes IDE-Projekt, Position 0.
// ---------------------------------------------------------------------------
procedure TAnalyserFrame.LoadRecentPaths;
begin
  // Defekte INI darf das Frame nicht reissen - die IDE wuerde sonst
  // mit einem Plugin-Lade-Fehler hochkommen.
  try
    TRecentPaths.Load(
      FProjectPath, GetIniPath,
      DEFAULT_MAX_RECENT,
      GetCurrentIDEProjectDir, ppFirst);
  except
    FProjectPath.Items.Clear;
    FProjectPath.Text := '';
  end;
end;

procedure TAnalyserFrame.SaveRecentPath(const APath: string);
begin
  TRecentPaths.Save(
    FProjectPath, GetIniPath, APath,
    DEFAULT_MAX_RECENT,
    GetCurrentIDEProjectDir, ppFirst);
end;

// ---------------------------------------------------------------------------
// TAnalyserDockableForm
// ---------------------------------------------------------------------------

function TAnalyserDockableForm.GetCaption: string;
// Dieselbe msgid wie der Ansicht-Menueeintrag (AddViewMenuItem),
// sonst stand der Menueeintrag uebersetzt und der Fenstertitel englisch
// (i18n-Luecken C4). Die IDE fragt GetCaption beim Anlegen des Fensters
// ab; einen Neubeschriftungs-Pass beim Sprachwechsel gibt es im Plugin
// nicht (s. TSCAOptionsFrame.BuildLanguageSection) - der Titel folgt der
// Sprache, die beim Oeffnen gilt.
begin
  Result := _('Static Code Analysis');
end;

function TAnalyserDockableForm.GetIdentifier: string;
begin
  Result := 'StaticCodeAnalyser.DockForm';
end;

function TAnalyserDockableForm.GetFrameClass: TCustomFrameClass;
begin
  Result := TAnalyserFrame;
end;

procedure TAnalyserDockableForm.FrameCreated(AFrame: TCustomFrame);
var
  F        : TAnalyserFrame;
  HostForm : TCustomForm;
begin
  FFrame := AFrame as TAnalyserFrame;
  F := FFrame;
  // First-time-open-via-Menu-Flow:
  //
  //   1. User -> View > Static Code Analysis
  //   2. ShowAnalyserDockableForm -> NTASvc.CreateDockableForm
  //   3. TAnalyserFrame.Create:
  //        - Color := IDE_BG_CHROME
  //        - ApplySegoeUI(Self)
  //        - FThemeSub := TIDETheme.Subscribe  (Notifier registriert)
  //        - Toolbar-Zeilen + Grid erzeugen
  //   4. IDE setzt Frame.Parent := HostTForm
  //        -> SetParent-Override: RefreshFromIDETheme -> Apply (Theme #1)
  //   5. <hier> FrameCreated:
  //        - Font-Reset auf Frame (gegen IDE-Embed-Override - Children
  //          mit ParentFont=False sind davon nicht betroffen).
  //        - Constraints auf HostForm hochpropagieren (Float-Mindestgroesse).
  //
  TIDEToolbar.ApplySegoeUI(F);

  // Floated-Mindestbreite/-hoehe auf das IDE-Host-Form propagieren.
  // Frame.Constraints schuetzt nur den Frame selbst - im undocked Zustand
  // bestimmt das Host-Form die tatsaechliche Fensterbreite. GetParentForm
  // walks die Parent-Kette hoch bis zum naechsten TCustomForm.
  HostForm := GetParentForm(F);
  if Assigned(HostForm) then
  begin
    if HostForm.Constraints.MinWidth < F.Constraints.MinWidth then
      HostForm.Constraints.MinWidth := F.Constraints.MinWidth;
    if HostForm.Constraints.MinHeight < F.Constraints.MinHeight then
      HostForm.Constraints.MinHeight := F.Constraints.MinHeight;

    // Float-Mode-Icon: ohne explizites HostForm.Icon faellt das Window-
    // Caption-Icon im undocked Zustand auf das RAD-Studio-Default zurueck.
    // Multi-Res ICO (SCA_APP_ICO) aus der sca_branding.res - Windows picks
    // size by DPI/Caption-Height/Alt-Tab.
    // GetParentForm liefert TCustomForm dessen .Icon protected ist; erst
    // TForm macht es published. Cast ist sicher: das IDE-DockHost ist immer
    // ein TForm-Descendant, KEIN reiner TCustomForm.
    if HostForm is TForm then
      try
        TForm(HostForm).Icon.LoadFromResourceName(HInstance, 'SCA_APP_ICO');
      except
        // Resource fehlt -> kein Icon, kein Plugin-Crash.
      end;
  end;

  // Theme-Apply auch hier - belt-and-suspenders zum SetParent-Override:
  // bei manchen IDE-Dock-Sequenzen (insb. wenn der Frame ueber einen
  // anderen Mechanismus parented wird als das einfache Parent-Setzen)
  // greift der SetParent-Pfad nicht zuverlaessig. Apply ist idempotent
  // (kein Schaden bei mehrfachem Aufruf) und stellt sicher dass das
  // erstmalige Open via Menue garantiert themed ist.
  TIDETheme.Apply(F);
end;

function TAnalyserDockableForm.GetMenuActionList: TCustomActionList;
begin
  Result := nil;
end;

function TAnalyserDockableForm.GetMenuImageList: TCustomImageList;
begin
  Result := nil;
end;

procedure TAnalyserDockableForm.CustomizePopupMenu(PopupMenu: TPopupMenu);
begin
  // no customization
end;

function TAnalyserDockableForm.GetToolBarActionList: TCustomActionList;
begin
  Result := nil;
end;

function TAnalyserDockableForm.GetToolBarImageList: TCustomImageList;
begin
  Result := nil;
end;

procedure TAnalyserDockableForm.CustomizeToolBar(ToolBar: TToolBar);
begin
  // no toolbar
end;

procedure TAnalyserDockableForm.SaveWindowState(Desktop: TCustomIniFile;
  const Section: string; IsProject: Boolean);
begin
  // nothing to persist
end;

procedure TAnalyserDockableForm.LoadWindowState(Desktop: TCustomIniFile;
  const Section: string);
begin
  // nothing to restore
end;

function TAnalyserDockableForm.GetEditState: TEditState;
begin
  Result := [];
end;

function TAnalyserDockableForm.EditAction(Action: TEditAction): Boolean;
begin
  Result := False;
end;

procedure TAnalyserDockableForm.ViewMenuClick(Sender: TObject);
begin
  ShowAnalyserDockableForm;
end;

// Forward-Deklaration: die Silent-Mode-Procedures sind weiter unten in
// dieser Unit definiert (nahe dem Editor-Kontext-Menu-Hook), aber der
// AnalyseCurrentFromEditorMenuClick-Handler oben braucht sie.
procedure RunSilentAnalysisForCurrentEditorFile; forward;

procedure TAnalyserDockableForm.AnalyseCurrentFromEditorMenuClick(
  Sender: TObject);
// Silent-Mode: aktive Editor-Datei analysieren + Marker direkt setzen.
// Dock-Fenster bleibt geschlossen, kein Frame, kein Befund-Grid - nur
// die Annotation-Overlays (3 px Stripe + Hover-Popup) im Editor.
//
// Wenn der User das Grid sehen will: ueber das View-Menue 'Static Code
// Analysis' das Dock oeffnen + dort die Buttons benutzen.
begin
  RunSilentAnalysisForCurrentEditorFile;
end;

// ---------------------------------------------------------------------------
// Registrierung und Anzeige
// ---------------------------------------------------------------------------

var
  GViewMenuItem        : TMenuItem = nil;

// ----------------------------------------------------------------------------
// Silent-Mode (Editor-Kontextmenu -> direkter Annotation-Overlay, kein Dock)
// ----------------------------------------------------------------------------
//
// Frame-freie Pipeline: aktuelle Datei -> AnalyzeLeaks -> Mark-Entries ->
// GHighlighter.SetAllFindings. Marker (Stripe + Hover-Overlay) erscheinen im
// Editor; das Dock-Fenster wird NICHT geoeffnet, kein Befund-Grid.
//
// Fehler werden an OutputDebugString geleitet (keine Frame-StatusBar im
// Silent-Mode verfuegbar).
//
// Threading: laeuft synchron im UI-Thread. AnalyzeLeaks fuer eine einzelne
// .pas-Datei ist typischerweise <200 ms - akzeptabel. Wenn das pro Datei
// zu langsam wird, kann der Aufruf in einen TThread.Queue-Worker umziehen
// (analog uIDEWatchMode.TWatchAnalyzer).

function BuildMarkEntries(Findings: TObjectList<TLeakFinding>): TArray<TFindingMarkEntry>;
// Konvertiert eine Liste von TLeakFinding zu TFindingMarkEntry[]. Logik
// dupliziert aus Frame.HighlightAllFindingsInFile, jetzt Frame-frei damit
// auch der Silent-Mode sie nutzen kann.
var
  i, Count : Integer;
  F        : TLeakFinding;
  LineNo   : Integer;
  DispSev  : TFindingSeverity;
begin
  if not Assigned(Findings) then Exit(nil);
  // Scheme + Dark-Theme-Flag aus dem globalen Cache holen. Cache wird vom
  // IDE-Plugin-Init / Settings-Save / Theme-Change-Hook gefuellt - hier
  // KEIN TRepoSettings.Create und KEIN StyleServices-Lookup, weil dieser
  // Pfad auch waehrend des IDE-Startups gerufen werden kann (KeyboardChanged
  // im LoadDefaultLibraries-Path) und dort ist StyleServices nicht final
  // initialisiert + analyser.ini-Pfad nicht stabil.

  SetLength(Result, Findings.Count);
  Count := 0;
  for i := 0 to Findings.Count - 1 do
  begin
    F := Findings[i];
    if not Assigned(F) then Continue;
    if F.FileName = '' then Continue;
    LineNo := StrToIntDef(F.LineNumber, 0);
    if LineNo <= 0 then Continue;
    DispSev := SeverityFromKindLevel(F.Kind, F.Severity);
    var FH := TFixHintResolver.FixHint(F);
    Result[Count].FileName := F.FileName;
    Result[Count].Line     := LineNo;
    var DescText : string;
    Result[Count].Title    := BuildFindingTitle(F, DescText);
    Result[Count].Desc     := DescText
                              + RelatedLinesHint(F.RelatedLines);
    Result[Count].Badge    := F.TypeText + _(' · ') + F.SeverityText;
    // Synchron zur Frame-Schleife: Kurzform-Quelle des Nur-Text-Hints.
    Result[Count].RuleName := KindName(F.Kind);
    Result[Count].RelatedLines := F.RelatedLines;
    Result[Count].StructureChain := F.StructureChain;
    Result[Count].AfterChain := FH.AfterChain;
    Result[Count].Color    := EditorAccent(DispSev,
                                GCachedEditorScheme, GCachedEditorBgDark);
    Result[Count].Fix      := FH.After;
    Result[Count].Severity := DispSev;
    // Mehrzeilen-Befunde (heute nur SCA021 DuplicateBlock): der Editor
    // markiert den ganzen Bereich statt nur der Anfangszeile. SpanEnd
    // klemmt bereits auf >= LineInt, ein einzeiliger Fund liefert hier
    // also LineNo und der Highlighter behandelt ihn wie bisher.
    Result[Count].EndLine  := F.SpanEnd;
    Inc(Count);
  end;
  SetLength(Result, Count);
end;

// ---- AH10 (2026-10-05): Funde der Cursorzeile fuer das Editor-Kontextmenue --
//
// Die Marken des Highlighters tragen nur Texte, keine TLeakFinding. Fuer
// die Aktionen fremder Anbieter (uFindingActions) braucht das Editor-
// Kontextmenue aber den Fund selbst (Datei, Zeile, Regel). Zwei Quellen:
//   1. das Dock-Fenster, falls offen (FAllFindings des Frames);
//   2. Kopien der Funde der letzten Silent-Laeufe (KeepEditorFindings) -
//      der Silent-Lauf gibt seine Liste nach dem Markieren frei.
// Die Kopien liegen JE DATEI vor (Review 2026-10-14, MAJOR 3) in einem
// TEditorFindingStore (uEditorFindingStore, getestet; Review Woche
// 2026-10-21, G04-06): Kopieren, Ersetzen, Verdraengen der aeltesten
// Generation und Eigentum regelt der Speicher. Hier stehen nur Schluessel
// (NormalizePathForKey, wie der Highlighter) und Generation
// (NextFindingsGeneration, derselbe Zaehler wie Dock und Watch-Lauf).

const
  MAX_EDITOR_FINDING_FILES = 8;

var
  GEditorFindings : TEditorFindingStore = nil;

procedure KeepEditorFindings(const AFileName: string;
  AFindings: TObjectList<TLeakFinding>);
begin
  if GEditorFindings = nil then
    GEditorFindings := TEditorFindingStore.Create(MAX_EDITOR_FINDING_FILES);
  GEditorFindings.Keep(NormalizePathForKey(AFileName), AFindings,
    NextFindingsGeneration);
end;

// Die Funde, aus denen Kontextmenue und Gluehbirne fuer die Editor-Datei
// AFile waehlen: je Datei aus EINER Quelle, der juengeren - die Regel ist
// PickFindingSource (uFindingSourcePick, getestet; Review reDelphiX nach
// Bereichen 2026-10-10, Minor 19): das Dock, wenn es Funde dieser Datei
// haelt und nicht aelter ist als der letzte Silent-Lauf auf ihr, sonst die
// Kopien dieses Laufs. nil ohne Quelle. Die Liste gehoert der Quelle und
// kann Funde anderer Dateien mit demselben Schluessel enthalten (der
// Aufrufer prueft SameFindingFile). AFileKey: AFile wie der Highlighter ihn
// vergleicht. AStamp benennt Quelle, Generation, Liste und Zahl - aendert
// sich einer davon (neuer Scan, Watch- oder Silent-Lauf), aendert sich der
// Stempel (Gluehbirne "immer an", 2026-12-18).
//
// Seit Charge P (P6, 2026-10-25) fragt das Dock nicht mehr linear ueber
// ALLE Funde, sondern nur die seiner Datei (Frame.FFileIndex, neu gebaut
// nach jedem Schreiben von FAllFindings) - gleiche Funde, gleiche
// Reihenfolge.
function EditorFindingCandidates(const AFile: string; out AFileKey: string;
  out AStamp: string): TList<TLeakFinding>;
var
  Frame    : TAnalyserFrame;
  State    : TFindingSourceState;
  FileGen  : UInt64;
  Silent   : TEditorFindingsCopy;
  DockIdx  : TFindingFileIndex;
  Tag      : string;
  Gen      : UInt64;
  Count    : Integer;
begin
  Result   := nil;
  AStamp   := '-';
  Frame    := nil;
  DockIdx  := nil;
  AFileKey := NormalizePathForKey(AFile);
  if Assigned(GDockableForm) then
    Frame := GDockableForm.Frame;
  State := Default(TFindingSourceState);
  // FFileIndex lebt so lange wie FAllFindings (Create/Destroy des Frames).
  if Assigned(Frame) and Assigned(Frame.FAllFindings)
     and Assigned(Frame.FFileIndex) then
  begin
    DockIdx := Frame.FFileIndex;
    DockIdx.Sync(Frame.FAllFindings,
      FindingsStampOf(Frame.FFindingsGen, Frame.FFileGens));
    State.DockHasFile := DockIdx.HasFile(AFile, AFileKey);
    FileGen := 0;
    if Assigned(Frame.FFileGens) then
      Frame.FFileGens.TryGetValue(AFileKey, FileGen);
    State.DockGen := DockGenerationFor(Frame.FFindingsGen, FileGen);
  end;
  Silent := nil;
  if Assigned(GEditorFindings) and GEditorFindings.TryGet(AFileKey, Silent) then
  begin
    State.SilentHasFile := True;
    State.SilentGen     := Silent.Gen;
  end;
  case PickFindingSource(State) of
    fsDock:
      begin
        Result := DockIdx.Candidates(AFileKey);
        Tag    := 'd';
        Gen    := State.DockGen;
      end;
    fsSilent:
      begin
        Result := Silent.Items;
        Tag    := 's';
        Gen    := State.SilentGen;
      end;
  else
    Exit;   // fsNone: keine Quelle fuer diese Datei - keine Funde
  end;
  Count := 0;
  if Assigned(Result) then
    Count := Result.Count;
  AStamp := Tag + UIntToStr(Gen) + ':'
    + IntToHex(UInt64(NativeUInt(Result)), 8) + ':' + IntToStr(Count);
end;

function FindingsAtEditorLine(const AFile: string;
  ALine: Integer): TArray<TLeakFinding>;
// Funde, deren Bereich (Ankerzeile bis SpanEnd, gedeckelt auf
// MAX_SPAN_LINES wie beim Highlighter) die Zeile einschliesst, aus der
// Quelle von EditorFindingCandidates. Die Regel je Fund (Pfad, Bereich,
// Doppelte) steht in uFindingFileIndex.FindingsAtLine (getestet).
var
  FileKey : string;
  Stamp   : string;
begin
  Result := FindingsAtLine(EditorFindingCandidates(AFile, FileKey, Stamp),
    AFile, FileKey, ALine, MAX_SPAN_LINES);
end;

function FindingsOfEditorFile(const AFile: string; AWithFindings: Boolean;
  out AStamp: string): TArray<TLeakFinding>;
// Gluehbirne "immer an" (2026-12-18): alle Funde der Datei aus derselben
// Quelle wie FindingsAtEditorLine und der Stempel dieser Quelle;
// AWithFindings False: nur der Stempel (der Takt fragt so, ob neu zu
// rechnen ist).
var
  FileKey : string;
  Cands   : TList<TLeakFinding>;
  Found   : TList<TLeakFinding>;
  F       : TLeakFinding;
begin
  Result := nil;
  Cands := EditorFindingCandidates(AFile, FileKey, AStamp);
  if not AWithFindings or not Assigned(Cands) then Exit;
  Found := TList<TLeakFinding>.Create;
  try
    for F in Cands do
      if Assigned(F) and SameFindingFile(F.FileName, AFile, FileKey) then
        Found.Add(F);
    Result := Found.ToArray;
  finally
    Found.Free;
  end;
end;

// Verzeichnis, gegen das [Baseline] File= im Silent-Lauf aufgeloest wird:
// das des aktiven Projekts (wie das Dock gegen seine Scan-Wurzel - EINE
// Regel, TBaseline.ResolveConfigured); ohne Projekt der Ordner der Datei,
// wie im Silent-Lauf bis 2026-10-14 immer.
function SilentBaselineBaseDir(const AFileName: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(
    ExtractFilePath(ActiveIdeProjOrGroupFile));
  if Result = '' then
    Result := ExcludeTrailingPathDelimiter(ExtractFilePath(AFileName));
end;

// Welle 1b (2026-07-20): Boolean-Result - False bei jedem Skip (busy,
// Datei fehlt, kein Highlighter), damit Caller (Properties-Auto-Scan)
// ihren Scan-Zeit-Cache NICHT stempeln und spaeter nachholen.
function RunSilentAnalysisForFile(const AFileName: string;
  ACenterOnFirstFinding: Boolean = True): Boolean;
// Silent-Mode-Entrypoint: analysiert AFileName + setzt Marker direkt am
// GHighlighter. Kein Frame, kein Dock-Open. Fehler still an
// OutputDebugString. Settings + Profile werden frisch geladen (analog zu
// WatchMode-Worker).
// ACenterOnFirstFinding: True (Default) = Editor scrollt zur ersten
// Finding-Line. False = nur Analyse, keine Editor-Bewegung (gebraucht vom
// Properties-Panel-Auto-Scan beim Tab-Wechsel).
var
  Settings : TRepoSettings;
  Findings : TObjectList<TLeakFinding>;
  Entries  : TArray<TFindingMarkEntry>;
begin
  Result := False;
  if AFileName = '' then Exit;
  if not Assigned(GHighlighter) then Exit;
  if not FileExists(AFileName) then
  begin
    OutputDebugString(PChar(Format(
      'SCA Silent: file not found: %s', [AFileName])));
    Exit;
  end;

  // Welle 1 (2026-07-20): NIE blockierend auf den Engine-Lock im UI-Thread
  // warten - ein laufender Bulk-/Watch-Run haelt ihn potenziell minutenlang
  // (IDE-Freeze beim Tab-Wechsel). Nicht-blockierende Probe: besetzt ->
  // Silent-Scan still skippen; der naechste Tab-Wechsel/Save holt ihn nach.
  if not TAnalysisSession.TryAcquireEngineLock then
  begin
    OutputDebugString(PChar(Format(
      'SCA Silent: engine busy - skipping %s', [AFileName])));
    Exit;
  end;
  // Lock wird GEHALTEN (rekursiv: SetupForRun/Run re-entern problemlos) -
  // schliesst das Probe-Release-Race, in dem ein frisch gespawnter Worker
  // den Lock zwischen Probe und Run schnappt und die UI doch einfriert.
  // Der Silent-Pfad ist komplett synchron (kein ProcessMessages/Synchronize
  // unter dem Lock).
  try

  Settings := TRepoSettings.Create;
  Findings := nil;
  try
    // Dock-Combo gewinnt ueber INI - so wirkt eine Profile-Auswahl im Dock
    // auch im Silent-Run. Wenn das Dock nie geoeffnet wurde: Override leer
    // -> INI-Wert aus UseIdeRuleSet greift.
    // Projekt-Profile des aktiven Projekts VOR dem Override: mit Dock
    // ueber den Frame, damit dessen Combo den neuen Stand zeigt (er
    // setzt die Wurzel selbst und haette sonst keinen Anlass zum
    // Neubefuellen), ohne Dock direkt im Katalog.
    if Assigned(GDockableForm) and Assigned(GDockableForm.Frame) then
      GDockableForm.Frame.SyncProjectProfiles
    else
      TRuleCatalog.UseProjectRoot(ActiveIdeProjOrGroupFile);
    var DockOverride := '';
    if Assigned(GDockableForm) and Assigned(GDockableForm.Frame) then
      DockOverride := GDockableForm.Frame.CurrentProfileOverride;

    // Single-Point-of-Truth Setup (uIDELifecycle): Load + Register +
    // UseIdeRuleSet + ProfileOverride + ApplyDetectorThresholds +
    // AutoDiscover-Sync + Discovered-Clear + BumpGeneration. Schritte
    // identisch zu TAnalyserFrame.PrepareAnalysis - kein Drift mehr.
    TIDEAnalysisPrep.SetupForRun(Settings, ExtractFilePath(AFileName),
      DockOverride);

    try
      // Single-File-Analyse mit projektweitem Symbol-Reference-Index
      // (ProjectRoot via .dproj/.dpk/.dpr-Walk-Up, Fallback .git-Root).
      // Visibility-Detektoren laufen mittlerweile single-file-only - der
      // Projekt-Scope dient den uebrigen Cross-Unit-Detektoren (DFM-Repo,
      // Custom-Rules) sowie der Symbol-Sammlung fuer kuenftige Analysen.
      // Phase 4: Single-File ueber die Facade. Config via SetupForRun (oben)
      // -> SkipConfig; ProjectRoot fuer den projektweiten Symbol-Index.
      var Req := TScanRequest.Init;
      Req.SkipConfig            := True;
      Req.Scope                 := ssSingleFile;
      Req.Path                  := AFileName;
      Req.SingleFileProjectRoot := TStaticFiles.FindProjectRoot(AFileName);
      Req.UsesCheck             := Settings.UsesCheck;
      var Ses := TAnalysisSession.Create;
      var Res: TScanResult := nil;
      try
        Res := Ses.Run(Req);
        Findings := Res.ReleaseFindings;
      finally
        Res.Free;
        Ses.Free;
      end;
    except
      // Der zweite Scan-Pfad des Plugins (Silent-Scan). Ein erschoepfter
      // Stapel wird auch hier durchgereicht - dieselbe Regel wie in der
      // Engine und im Bulk-Runner: Windows stellt die Schutzseite nicht
      // wieder her, ein weiterlaufender Prozess korrumpiert still
      // Speicher (AV-Jagd 2026-08-04). Die uebrigen Sammelfaenge dieser
      // Unit bleiben bewusst wie sie sind - Baseline-Schreiben und
      // CreateDockableForm sind kein Analysepfad.
      on EStackExhausted do raise;
      on E: Exception do
      begin
        OutputDebugString(PChar(Format(
          'SCA Silent: analyse error %s: %s: %s',
          [AFileName, E.ClassName, E.Message])));
        Exit;
      end;
    end;

    // Baseline "nur neue Funde" auch im Silent-Mode. Findings ist hier eine
    // OWNED, transiente Liste -> das destruktive TBaseline.Apply ist ok
    // (matchende Funde werden entfernt + freigegeben; uebrig bleibt "neu seit
    // Baseline"). Kein Toggle noetig, deshalb kein TBaselineSet wie im Dock.
    // Ohne [Baseline] File= greift der .sca-Standardort des aktiven
    // IDE-Projekts (Inkrement 4).
    if Settings.BaselineOnlyNew then
    begin
      var BlPath := TBaseline.ResolveConfigured(Settings.BaselineFile,
        SilentBaselineBaseDir(AFileName));
      if BlPath = '' then
        BlPath := TBaseline.ResolveBaselinePath(ActiveIdeProjOrGroupFile,
          '', nil);
      if BlPath <> '' then
      begin
        // Zuschnitt explizit (Schritte 2-6): Modus aus den frisch
        // geladenen Settings, Wurzel nach der ForProject-Regel. Der
        // Silent-Pfad kennt keine Scan-Wurzel - ohne aktives Projekt ist
        // der Zuschnitt nicht effektiv und der Token faellt sicher auf
        // den Dateinamen zurueck. Vorher hing die Wurzel am Zufall, ob
        // das Dock-Fenster RefreshBaselineSet schon gerufen hatte.
        // GRENZE seit 2026-08-28: hier stand "unveraenderte Funde matchen
        // weiter ueber den contextHash". Das gilt nicht mehr - der
        // contextHash-Schluessel traegt jetzt ebenfalls den Datei-Token
        // (uBaseline.BaselineContextKey). Trifft eine im
        // PathInFingerprint-Modus geschriebene Baseline auf diesen
        // Rueckfall (kein aktives Projekt, aber [Baseline] File= gesetzt),
        // matcht gar nichts mehr und alle Funde erscheinen als neu. Das
        // ist die fail-open-Richtung; die Abhilfe ist, die Baseline im
        // gerade eingestellten Modus neu zu schreiben.
        var BlScope := TBaselineScope.ByFileName;
        if Settings.BaselinePathInFingerprint then
        begin
          BlScope := TBaselineScope.ForProject(ActiveIdeProjOrGroupFile, '');
        end;
        try
          TBaseline.Apply(Findings, BlPath, BlScope);
        except
          // Baseline-Fehler darf den Silent-Scan nicht kippen (fail-open).
        end;
      end;
    end;

    Entries := BuildMarkEntries(Findings);
    // ReplaceMarksForFile statt SetAllFindings: Marker anderer Dateien
    // bleiben erhalten. Vorher hat jeder Single-File-Scan (Tab-Wechsel
    // im Properties-Panel) die Marker aller anderen offenen Dateien
    // weggefegt - User sah seine Befunde in Datei A nach einem Wechsel
    // zu B beim Zurueckkehren nicht mehr.
    GHighlighter.ReplaceMarksForFile(AFileName, Entries);
    // AH10: Kopien fuer das Editor-Kontextmenue - die Liste selbst wird
    // unten freigegeben.
    KeepEditorFindings(AFileName, Findings);

    // Properties-Panel (und andere Subscriber) ueber die Silent-Findings
    // informieren. Borrowed-Refs - Subscriber klonen selbst wenn sie
    // persistieren wollen. Idempotent wenn keine Subscriber registriert.
    if Assigned(GWatchMode) and Assigned(Findings) then
      GWatchMode.DispatchToSubscribers(AFileName, Findings);

    // Editor auf den ERSTEN Befund (= kleinste Zeile > 0) zentrieren -
    // sonst muesste der User die orange/rote Markierung am Editor-Rand
    // selber suchen. Datei-Level-Befunde (fkFileReadError, Line 0) zaehlen
    // nicht als Sprungziel. Erst nach SetAllFindings, damit der
    // GHighlighter-State bereits passt wenn der Editor neu zeichnet.
    var FirstLine : Integer := MaxInt;
    if Assigned(Findings) then
      for var F in Findings do
      begin
        if F.Kind = fkFileReadError then Continue;
        var LineN := StrToIntDef(F.LineNumber, 0);
        if (LineN > 0) and (LineN < FirstLine) then
          FirstLine := LineN;
      end;
    if ACenterOnFirstFinding and (FirstLine < MaxInt) then
      TIDEEditor.CenterCurrentViewOnLine(FirstLine);
    Result := True;
  finally
    Findings.Free;
    Settings.Free;
  end;
  finally
    TAnalysisSession.ReleaseEngineLock;
  end;
end;

function IsSilentEnabled: Boolean;
begin
  Result := TRepoSettings.QuickReadBool('Silent', 'Enabled', DEF_SILENT_ENABLED);
end;

procedure RunSilentAnalysisForCurrentEditorFile;
// Holt die aktuell aktive Editor-Datei via TIDEEditor + ruft den Silent-
// Analyzer. Vorher Settings-Flag pruefen - User kann das Feature ueber
// Tools > Options ausschalten.
// ACenterOnFirstFinding=False: dieser Entrypoint ist der explizite "nur
// diese Datei scannen"-Weg (Editor-Kontextmenue/TEditorContextMenuHook) -
// rein Marker setzen, kein Auto-Scroll zum ersten Fund (Nutzer-Fund
// 2026-11-11: der True-Default war fuer diesen Aufrufer nie gedacht,
// s. Doku an RunSilentAnalysisForFile).
var
  FilePath : string;
begin
  if not IsSilentEnabled then Exit;
  case TIDEEditor.TryGetCurrentPasFile(FilePath) of
    cfrNoEditorService:
      OutputDebugString('SCA Silent: IDE editor service not available');
    cfrNoOpenView:
      OutputDebugString('SCA Silent: no file opened');
    cfrNotPascalFile:
      OutputDebugString('SCA Silent: current file is not a Pascal file');
  else
    RunSilentAnalysisForFile(FilePath, {ACenterOnFirstFinding=}False);
  end;
end;

// ----------------------------------------------------------------------------
// Editor-Kontext-Menu-Hook via OnPopup-Chain
// ----------------------------------------------------------------------------
//
// Delphi 12 baut das Editor-Rechtsklick-Menue bei JEDEM Klick neu auf. Items
// die wir permanent in Popup.Items haengen, ueberleben den Rebuild nicht -
// und ein zweiter Permanent-Insert kollidiert mit IDE-Internals
// ('ecSwapCppHdrFiles existiert bereits').
//
// Saubere Loesung (GExperts/CnPack-Pattern, Quellen: dummzeuch.de blog,
// davidghoyle.co.uk):
//   1) Per INTAEditServicesNotifier auf WindowShow lauschen
//   2) Editor-Form-Components nach TPopupMenu durchsuchen
//   3) Pop's vorhandenes OnPopup-Event aufheben + eigenes Handler installieren
//   4) Unser Handler:
//      a) Alten SCA-Item raus + freigeben (vor IDE-Rebuild)
//      b) Original-OnPopup rufen -> IDE rebuilt komplett
//      c) Frisches Item am ENDE des Popups einhaengen
//   5) Beim Unload: Original-OnPopup wiederherstellen, Items freigeben
//   6) Gibt die IDE ein gehooktes Popup frei, meldet das ein Waechter
//      (TPopupFreeWatcher, FreeNotification) und der Slot verschwindet,
//      ohne die schon mitgestorbenen Items noch einmal anzufassen
//
// Wichtig laut Recherche:
//   * Item AM ENDE des Popups einhaengen (sonst Action-Manager-Konflikt)
//   * NIEMALS Action zuweisen - nur OnClick (sonst ecSwapCppHdrFiles-Konflikt)
//   * OnPopup-Chain, nicht Overwrite (sonst broken bei mehreren Plugins)

type
  TEditorContextMenuHook = class;   // vorwaerts: der Waechter meldet an ihn

  TPopupHookSlot = class
  public
    Popup       : TPopupMenu;
    OrigOnPopup : TNotifyEvent;
    OurItem     : TMenuItem;     // aktuelles Item; nil zwischen Popup-Shows
    // Die Editor-Form, aus der dieser Popup stammt. Beim Hooken gemerkt,
    // damit der Abbau (WindowNotification/opRemove) den Slot ueber
    // IDENTITAET findet statt ihn ueber FindEditorPopup neu zu erraten -
    // die Heuristik dort sieht zum Schliess-Zeitpunkt eine andere
    // Item-Zahl als beim Hooken und liefert dann den falschen oder gar
    // keinen Popup.
    Form        : TCustomForm;
    // AH10 (2026-10-05): Aktionen fremder Anbieter (uFindingActions,
    // z. B. reDelphix) zu den Funden der CURSORZEILE - dieselbe
    // Lebensdauer wie OurItem: je Popup-Show frisch erzeugt, beim
    // naechsten Show oder beim Abbau entfernt. Der Index im Tag des
    // Menuepunkts zeigt in Actions.
    ActionItems : TList<TMenuItem>;
    Actions     : TArray<TFindingAction>;
    constructor Create(APopup: TPopupMenu; AOrig: TNotifyEvent;
      AForm: TCustomForm);
    destructor Destroy; override;
    procedure ClearActionItems;
    procedure ForgetItems;
  end;

  // Waechter fuer die gehookten IDE-Popups (Minor 6, Audit reDelphiX
  // 2026-10-07). Der Hook selbst ist kein TComponent, kann also keine
  // FreeNotification empfangen; diese Komponente (Owner=nil) tut es fuer
  // ihn. Jedes gehookte Popup meldet seine Freigabe hierher, der Hook
  // entfernt dann den Slot, solange das Popup noch ein gueltiges Objekt
  // ist. Damit haelt FSlots nie einen Schluessel auf ein freigegebenes
  // Popup (TObjectDictionary hasht Klassen-Schluessel ueber das virtuelle
  // GetHashCode) und kein Slot fasst Items eines zerlegten Popups an.
  TPopupFreeWatcher = class(TComponent)
  private
    FHook : TEditorContextMenuHook;
  protected
    procedure Notification(AComponent: TComponent;
      Operation: TOperation); override;
  public
    constructor CreateFor(AHook: TEditorContextMenuHook);
  end;

  TEditorContextMenuHook = class(TNotifierObject, INTAEditServicesNotifier)
  private
    // Pro gehooktem Popup ein Slot mit Original-Handler + aktuellem Item.
    // doOwnsValues: bei Remove/Clear/Destroy werden Slot-Objekte freigegeben.
    FSlots   : TObjectDictionary<TPopupMenu, TPopupHookSlot>;
    // Meldet die Freigabe gehookter Popups (PopupFreed). Gehoert dem Hook.
    FWatcher : TPopupFreeWatcher;
    procedure HookEditorForm(AForm: TCustomForm);
    procedure PopupFreed(APopup: TPopupMenu);
    function  FindEditorPopup(AForm: TCustomForm): TPopupMenu;
    procedure OnPopupHandler(Sender: TObject);
    // Sitzt GENAU OnPopupHandler DIESER Instanz auf APopup.OnPopup (Code
    // UND Data)? Nur dann darf der Abbau das Original zurueckschreiben.
    function HandlerIsOurs(APopup: TPopupMenu): Boolean;
    procedure ItemClick(Sender: TObject);
    // AH10: Eintraege der Anbieter zu den Funden der Cursorzeile anhaengen
    // bzw. einen davon ausfuehren.
    procedure AddActionItems(APopup: TPopupMenu; ASlot: TPopupHookSlot);
    procedure ActionItemClick(Sender: TObject);
  protected
    // INTAEditServicesNotifier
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
  public
    constructor Create;
    destructor Destroy; override;
    // Loest alle Hooks (Original-OnPopup zurueck, eigene Items weg,
    // Waechter ab) - AUSDRUECKLICH aus UnregisterEditorContextMenuHook
    // gerufen, nicht erst aus Destroy (Review 2026-10-14, Verdacht 11):
    // vorher hing der Abbau daran, dass das Nullen von GCtxMenuHookIfc den
    // Refcount auf 0 bringt; haelt die IDE (oder ein Notifier-Aufruf auf
    // dem Stapel) noch eine Referenz, blieben die Hooks bis zu einem
    // spaeteren, unkontrollierten Destroy stehen. Idempotent; danach
    // hookt die Instanz nie wieder.
    procedure DetachAll;
  end;

var
  GCtxMenuHook    : TEditorContextMenuHook = nil;
  GCtxMenuHookIfc : INTAEditServicesNotifier = nil;
  GCtxMenuHookIdx : Integer = -1;
  // Element EditorContextActions (Not-Aus [UI], Charge B F7): zeigt das
  // Editor-Kontextmenue Code-Aktionen ohne Fund? Gesetzt von
  // Enable-/DisableEditorContextActions ueber die UI-Registry; False, bis
  // das Element angemeldet ist (und nach seinem Abbau).
  GContextActionsOn : Boolean = False;

{ TPopupHookSlot }

constructor TPopupHookSlot.Create(APopup: TPopupMenu; AOrig: TNotifyEvent;
  AForm: TCustomForm);
begin
  inherited Create;
  Popup       := APopup;
  OrigOnPopup := AOrig;
  OurItem     := nil;
  Form        := AForm;
  ActionItems := TList<TMenuItem>.Create;
end;

destructor TPopupHookSlot.Destroy;
begin
  ClearActionItems;
  ActionItems.Free;
  inherited;
end;

procedure TPopupHookSlot.ClearActionItems;
// Wie der Abbau von OurItem: aus dem Popup loesen, freigeben, vergessen.
// Nur rufen, solange das Popup lebt (OnPopupHandler: es ist der Sender;
// Alt-Slot in HookEditorForm und Hook-Abbau: ein freigegebenes Popup
// haette PopupFreed schon aus FSlots genommen). Fuer den Abbau beim
// Schliessen des Editorfensters gilt ForgetItems.
var
  i : Integer;
begin
  for i := 0 to ActionItems.Count - 1 do
  try
    if Assigned(Popup) and (Popup.Items.IndexOf(ActionItems[i]) >= 0) then
      Popup.Items.Remove(ActionItems[i]);
    ActionItems[i].Free;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // Ein einzelner Menuepunkt, der sich nicht abbauen laesst, darf die
    // uebrigen nicht aufhalten und das Popup der IDE nicht stoeren - der
    // Fehler geht in den Diagnose-Kanal des Plugins (DebugView).
    on E: Exception do
    begin
      // noinspection DebugOutput
      OutputDebugString(PChar('SCA: ClearActionItems - ' + E.ClassName
        + ': ' + E.Message));
    end;
  end;
  ActionItems.Clear;
  Actions := nil;
end;

procedure TPopupHookSlot.ForgetItems;
// Abbau OHNE Free (Minor 6, Audit reDelphiX 2026-10-07): die Items haben
// Owner=nil und haengen im IDE-Popup; das Popup gibt sie beim eigenen
// Abbau selbst frei (TMenu.Destroy -> FItems.Free -> TMenuItem.Destroy:
// 'while Count > 0 do Items[0].Free'). Ist es schon zerlegt, waere ein
// Free hier ein Double-Free und Popup.Items ein Zugriff auf freigegebenen
// Speicher; lebt es noch, faellt alles mit ihm. Also nur vergessen - wie
// OurItem, das auch bisher beim Schliessen nicht angefasst wurde.
begin
  ActionItems.Clear;
  Actions := nil;
  OurItem := nil;
  Popup   := nil;
end;

{ TPopupFreeWatcher }

constructor TPopupFreeWatcher.CreateFor(AHook: TEditorContextMenuHook);
begin
  inherited Create(nil);
  FHook := AHook;
end;

procedure TPopupFreeWatcher.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  // inherited ZUERST und immer: es loest die Gegenrichtung
  // (RemoveFreeNotification). Ohne das kaeme die Schleife in
  // TComponent.RemoveFreeNotifications des Popups nie zum Ende.
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent is TPopupMenu) and
     Assigned(FHook) then
    FHook.PopupFreed(TPopupMenu(AComponent));
end;

{ TEditorContextMenuHook }

constructor TEditorContextMenuHook.Create;
begin
  inherited;
  FSlots   := TObjectDictionary<TPopupMenu, TPopupHookSlot>.Create([doOwnsValues]);
  FWatcher := TPopupFreeWatcher.CreateFor(Self);
end;

destructor TEditorContextMenuHook.Destroy;
begin
  DetachAll;
  FreeAndNil(FSlots);
  inherited;
end;

procedure TEditorContextMenuHook.DetachAll;
var
  Slot : TPopupHookSlot;
begin
  // Waechter zuerst: TComponent.Destroy meldet ihn bei allen noch lebenden
  // Popups ab, danach kommt kein PopupFreed mehr in den Abbau hinein.
  FreeAndNil(FWatcher);
  // Hooks loesen: pro Slot Original-OnPopup wiederherstellen (nur wenn unser
  // Handler noch dranhaengt) und unser Item freigeben. Jedes Popup in
  // FSlots lebt noch (ein freigegebenes hat PopupFreed schon entfernt);
  // das try/except bleibt als zweite Linie.
  if Assigned(FSlots) then
  begin
    for Slot in FSlots.Values do
    try
      if Assigned(Slot.Popup) then
      begin
        // Nur restoren wenn unser Handler noch installiert ist; sonst hat
        // ein anderes Plugin nach uns gehookt - dessen Chain wuerde brechen
        // wenn wir blind ueberschreiben. Dann bleibt OnPopupHandler in
        // dessen Kette: bis zum Entladen laesst er (ohne Slot) den
        // IDE-Aufbau aus, danach zeigt der Zeiger in entladenen Code. Beides
        // ist von hier aus nicht zu heilen, ohne die fremde Kette zu
        // brechen - der Fall geht deshalb in DebugView, damit eine spaetere
        // AV ihre Ursache hat (Review Woche G04-01).
        if HandlerIsOurs(Slot.Popup) then
          Slot.Popup.OnPopup := Slot.OrigOnPopup
        else
        begin
          // noinspection DebugOutput
          OutputDebugString(PChar('SCA: DetachAll - editor popup ' +
            Slot.Popup.Name + ' was hooked by another plugin after us; ' +
            'our OnPopup handler stays in its chain'));
        end;
      end;
      if Assigned(Slot.OurItem) then
      begin
        if Assigned(Slot.Popup) and (Slot.Popup.Items.IndexOf(Slot.OurItem) >= 0) then
          Slot.Popup.Items.Remove(Slot.OurItem);
        Slot.OurItem.Free;
        Slot.OurItem := nil;
      end;
    except
    end;
    FSlots.Clear;   // doOwnsValues -> Slots werden gefreut
  end;
end;

function TEditorContextMenuHook.HandlerIsOurs(APopup: TPopupMenu): Boolean;
// Vergleich ueber TMethod (Code UND Data = exakt DIESER Handler DIESER
// Instanz) - vorher pruefte DetachAll nur .Data, HookEditorForm beides
// (Review Woche G04-01). Der Klammer-Zwang ist Delphi-Praezedenz: 'and'
// bindet staerker als '=', ohne Klammern parst der Ausdruck als
// '(.. and ..Code) = ..' und ergibt E2015.
var
  Ours : TNotifyEvent;
begin
  Ours   := OnPopupHandler;
  Result := (TMethod(APopup.OnPopup).Code = TMethod(Ours).Code)
    and (TMethod(APopup.OnPopup).Data = TMethod(Ours).Data);
end;

function TEditorContextMenuHook.FindEditorPopup(AForm: TCustomForm): TPopupMenu;
// Editor-Window-Form hat (typisch) ein TPopupMenu-Component fuer das Code-
// Editor-Rechtsklick-Menue. Bei mehreren Kandidaten wird der genommen mit
// den meisten Items (heuristik: Code-Editor-Menue ist umfangreichste).
var
  i : Integer;
begin
  Result := nil;
  if not Assigned(AForm) then Exit;
  for i := 0 to AForm.ComponentCount - 1 do
    if AForm.Components[i] is TPopupMenu then
    begin
      if (Result = nil) or
         (TPopupMenu(AForm.Components[i]).Items.Count > Result.Items.Count) then
        Result := TPopupMenu(AForm.Components[i]);
    end;
end;

procedure TEditorContextMenuHook.HookEditorForm(AForm: TCustomForm);
// Sucht Popup im Form. Wenn noch nicht gehookt: OnPopup aufheben + eigenes
// installieren.
//
// IDEMPOTENT JE FORM, nicht je Popup (Review-Blocker 2026-08-18): die
// Popup-Wahl von FindEditorPopup ist eine Item-Zahl-Heuristik, und die
// kann zwischen zwei Aufrufen kippen (die IDE baut das Menue in
// OnPopupHandler neu auf; gerufen wird hier mehrfach je Form -
// WindowShow, WindowActivated, jeder Tab-Wechsel). Mit Popup-Idempotenz
// entstanden dann ZWEI Slots fuer dieselbe Form, der Abbau entfernte nur
// einen, und der Rest-Slot trug Zeiger auf freigegebene Objekte - bei
// Adress-Recycling frass er sogar das opRemove des NAECHSTEN Fensters.
// Existiert schon ein Slot dieser Form mit ANDEREM Popup, wird er erst
// sauber zurueckgebaut (Original-Handler restaurieren), dann neu gehookt.
var
  Popup : TPopupMenu;
  Slot  : TPopupHookSlot;
  Alt   : TPopupHookSlot;
begin
  // Nach DetachAll (Abbau laeuft, Waechter weg) nie wieder hooken - ein
  // Notifier-Aufruf kann noch eintreffen, solange die IDE die Referenz
  // haelt.
  if not Assigned(FWatcher) then Exit;
  Popup := FindEditorPopup(AForm);
  if not Assigned(Popup) then Exit;
  // Ein Popup im Abbau (die Form wird gerade zerstoert) nicht mehr hooken:
  // der Slot waere sofort tot, und TComponent.FreeNotification verbietet
  // die Anmeldung an einer sterbenden Komponente (Assert).
  if csDestroying in Popup.ComponentState then Exit;
  if FSlots.ContainsKey(Popup) then Exit;   // exakt dieser Hook sitzt schon

  // Alten Slot derselben Form abloesen, bevor ein zweiter entsteht.
  Alt := nil;
  for var S in FSlots.Values do
    if S.Form = AForm then
    begin
      Alt := S;
      Break;
    end;
  if Assigned(Alt) then
  begin
    // Original-Handler zurueckgeben, sofern unser Hook noch draufsitzt -
    // sonst wuerde ein fremder, spaeter installierter Handler entfernt.
    if Assigned(Alt.Popup) and HandlerIsOurs(Alt.Popup) then
      Alt.Popup.OnPopup := Alt.OrigOnPopup;
    FSlots.Remove(Alt.Popup);   // doOwnsValues -> Slot wird gefreut
  end;

  Slot := TPopupHookSlot.Create(Popup, Popup.OnPopup, AForm);
  FSlots.Add(Popup, Slot);
  // Freigabe des Popups melden lassen (PopupFreed). Mehrfaches Anmelden
  // ist harmlos (TComponent.FreeNotification prueft IndexOf).
  Popup.FreeNotification(FWatcher);
  Popup.OnPopup := OnPopupHandler;
end;

procedure TEditorContextMenuHook.PopupFreed(APopup: TPopupMenu);
// Die IDE gibt ein gehooktes Popup frei (Editorfenster zu, IDE-Ende).
// Gerufen aus TComponent.Destroy des Popups: das Objekt ist noch gueltig
// (der Schluesselzugriff in FSlots ruft APopup.GetHashCode), seine Items
// - und mit ihnen unsere Owner=nil-Kinder - hat TMenu.Destroy aber schon
// freigegeben. Der Slot darf sie also nur noch vergessen.
var
  Slot : TPopupHookSlot;
begin
  if not Assigned(FSlots) then Exit;
  if not FSlots.TryGetValue(APopup, Slot) then Exit;
  Slot.ForgetItems;
  FSlots.Remove(APopup);   // doOwnsValues -> Slot wird gefreut (ohne Items)
end;

procedure TEditorContextMenuHook.OnPopupHandler(Sender: TObject);
// Wird vor jedem Popup-Show gefeuert. Reihenfolge KRITISCH:
//   1) Eigener alter Item raus + freigeben - VOR IDE-Rebuild, damit der
//      Rebuild keine Inkonsistenzen sieht
//   2) Original-OnPopup rufen - IDE baut Menue komplett neu auf
//   3) Frisches Item ans ENDE - nach IDE-Rebuild, damit wir nicht
//      "wegrebuilt" werden
//
// Item hat Owner=nil + nur OnClick (kein Action) - vermeidet die
// IDE-Action-Manager-Kollisionen.
var
  Popup   : TPopupMenu;
  Slot    : TPopupHookSlot;
  NewItem : TMenuItem;
begin
  // Defensiv: Theme-Style-Hooks der IDE rufen OnPopup gelegentlich mit
  // anderem Sender (TStyleHook-Trampolin). Hard-Cast wuerde EInvalidCast
  // werfen - mit is-Check und Exit bei Mismatch bleibt das Editor-Popup
  // funktional, nur unser Custom-Eintrag wird in diesem speziellen Tick
  // ueberspringen.
  if not (Sender is TPopupMenu) then Exit;
  Popup := TPopupMenu(Sender);
  if not FSlots.TryGetValue(Popup, Slot) then Exit;

  // (1) Alten SCA-Eintrag vom letzten Show raus + freigeben
  if Assigned(Slot.OurItem) then
  begin
    try
      if Popup.Items.IndexOf(Slot.OurItem) >= 0 then
        Popup.Items.Remove(Slot.OurItem);
      Slot.OurItem.Free;
    except
    end;
    Slot.OurItem := nil;
  end;
  Slot.ClearActionItems;

  // (2) IDE-Rebuild via Original-Handler
  if Assigned(Slot.OrigOnPopup) then
    try Slot.OrigOnPopup(Sender); except end;

  // (3) Frischen SCA-Item ans Ende - nur wenn Silent-Mode aktiviert ist.
  // User-Setting (Tools > Options) wird bei jedem Popup-Show frisch
  // ausgewertet, damit Aenderungen sofort wirken.
  if IsSilentEnabled then
  begin
    NewItem := TMenuItem.Create(nil);
    NewItem.Caption  := _('Analyse current file (silent)');
    NewItem.Hint     := _('Static Code Analyser: analyse this file, no dock opens');
    NewItem.OnClick  := ItemClick;
    Popup.Items.Add(NewItem);
    Slot.OurItem := NewItem;
  end;

  // (4) AH10: Aktionen fremder Anbieter zu den Funden der Cursorzeile -
  // unabhaengig vom Silent-Schalter, abhaengig davon, ob ein Anbieter
  // angemeldet ist und auf der Zeile ein Fund liegt.
  // Gekapselt (Review Charge B, Befund 2): eine Ausnahme aus OnPopup liesse
  // die VCL das GANZE Editor-Kontextmenue nicht zeigen - ein EAbort, den
  // BuildEditorMenuModel vertragsgemaess durchreicht, ebenso wie ein Fehler
  // beim Lesen der Ansicht (TopViewContext: ConvertPos, Block). Dann fehlen
  // nur die SCA-Eintraege; Cut/Copy/Paste der IDE bleiben. Halb angehaengte
  // Eintraege raeumt ClearActionItems ab (selbst je Eintrag gekapselt).
  try
    AddActionItems(Popup, Slot);
  except
    on EStackExhausted do raise;
    // Ein stiller Abbruch: keine Eintraege, kein Protokoll.
    on EAbort do
      Slot.ClearActionItems;
    // noinspection ExceptionTooGeneral
    // Der Diagnose-Kanal des Plugins (DebugView) wie in ClearActionItems.
    on E: Exception do
    begin
      Slot.ClearActionItems;
      // noinspection DebugOutput
      OutputDebugString(PChar('SCA: editor menu actions - ' + E.ClassName
        + ': ' + E.Message));
    end;
  end;
end;

procedure TEditorContextMenuHook.AddActionItems(APopup: TPopupMenu;
  ASlot: TPopupHookSlot);
// Haengt hinter einem Trenner je Fund der Cursorzeile die Eintraege an,
// die die angemeldeten Anbieter liefern: eine deaktivierte Kopfzeile
// 'SCAnnn  Regelname' je Fund, darunter die Aktionen (Form und Untermenue
// 'Unterdruecken' seit Vorschlag 2: uFindingActionMenu), deaktiviert mit
// Grund, Index in Slot.Actions im Tag. Items mit
// Owner=nil + nur OnClick, wie der Silent-Eintrag. Seit Stufe C
// (Konzept Editor-Gluehbirne 2026-10-06) kommt die Form aus
// uFindingActionMenu - dieselbe wie im Dock-Grid und spaeter an der
// Gluehbirne.
// Seit Charge B (V2, Entscheide Nico 2026-10-23 E14/F1/F7): mit
// GContextActionsOn ([UI] Element.EditorContextActions) stehen dahinter
// die Code-Aktionen ohne Fund (Kontext-Anbieter) als flacher Abschnitt mit
// deaktivierter Kopfzeile 'Code actions' - auch auf einer Zeile ohne Fund;
// eine Caption, die schon eine Fund-Aktion traegt, steht nur einmal (am
// Fund, Dedup im Modell). Ausgefuehrt wird ueber denselben Weg wie die
// Fund-Aktionen (ActionItemClick -> Execute des Anbieters). Ohne den
// Schalter wie bisher: nur Fund-Aktionen, ohne Fund nichts.
var
  CtxOn    : Boolean;
  Ctx      : TEditorContext;
  FilePath : string;
  Line     : Integer;
  Model    : TFindingMenuModel;
  i        : Integer;
begin
  CtxOn := GContextActionsOn;   // ein Wert fuer den ganzen Aufbau
  if not EditorMenuWanted(CtxOn) then Exit;
  if CtxOn then
  begin
    // Datei, Zeile, Zeichen-Spalte und Auswahl der obersten Ansicht - Datei
    // und Zeile ueber dieselbe Funktion wie die Gluehbirne fuer ihren
    // Editor (ViewFileAndLine, Review 2026-10-14, Punkt 10).
    if not TIDEEditor.TopViewContext(Ctx) then Exit;
  end
  else
  begin
    // Ohne den Schalter der Weg bis Charge B: nur Datei und Zeile - kein
    // ConvertPos, kein Lesen des Blocks (Review Charge B, Befund 3; der
    // Not-Aus laesst so nichts Neues laufen). Die Spalte nutzt dann
    // niemand (BuildFindingMenuModel liest nur Findings).
    if not TIDEEditor.TopViewFileAndLine(FilePath, Line) then Exit;
    Ctx := TEditorContext.At(FilePath, Line, 1);
  end;
  Ctx.Findings := FindingsAtEditorLine(Ctx.FileName, Ctx.Line);
  // Compiler-Meldungen der Zeile (eigener Kanal E3, Stufe 3) - leer, solange
  // das UI-Element 'CompilerMessages' aus ist.
  Ctx.CompilerMessages := CompilerMessagesAtEditorLine(Ctx.FileName, Ctx.Line);
  // Ohne Kontextaktionen, ohne Fund und ohne Compiler-Meldung gibt es nichts
  // zu fragen (wie bis Charge B) - das Modell waere ohnehin leer.
  if (not CtxOn) and (Length(Ctx.Findings) = 0)
     and (Length(Ctx.CompilerMessages) = 0) then Exit;

  Model := BuildEditorPopupModel(Ctx, CtxOn, _('Code actions'));
  for i := 0 to High(Model.Errors) do
    OutputDebugString(PChar('SCA: finding action provider failed - '
      + Model.Errors[i]));
  if Model.IsEmpty then Exit;
  ASlot.Actions := Model.Actions;
  FillPopupFromModel(APopup, Model, ActionItemClick, 0, nil,
    ASlot.ActionItems);
end;

procedure TEditorContextMenuHook.ActionItemClick(Sender: TObject);
// Der Slot wird ueber das Popup des Menuepunkts gefunden; Fehler des
// Anbieters landen in einer Meldung - der Editor hat keine Statuszeile
// des Plugins.
var
  Item : TMenuItem;
  Menu : TMenu;
  Slot : TPopupHookSlot;
  Idx  : Integer;
begin
  if not (Sender is TMenuItem) then Exit;
  Item := TMenuItem(Sender);
  Menu := Item.GetParentMenu;
  if not (Menu is TPopupMenu) then Exit;
  if not FSlots.TryGetValue(TPopupMenu(Menu), Slot) then Exit;
  Idx := Item.Tag;
  if (Idx < 0) or (Idx > High(Slot.Actions)) then Exit;
  if not Assigned(Slot.Actions[Idx].Execute) then Exit;
  try
    Slot.Actions[Idx].Execute(Sender);
  except
    on EStackExhausted do raise;
    on EAbort do raise;   // ein stiller Abbruch ist keine Warnung wert
    on E: Exception do
      Application.MessageBox(
        PChar(Format(_('Finding action failed: %s'), [E.Message])),
        'Static Code Analyser', MB_OK or MB_ICONWARNING);
  end;
end;

procedure TEditorContextMenuHook.ItemClick(Sender: TObject);
// Delegiert an den Silent-Mode-Entrypoint. Kein Dock, kein Frame.
begin
  RunSilentAnalysisForCurrentEditorFile;
end;

// INTAEditServicesNotifier
procedure TEditorContextMenuHook.WindowShow(const EditWindow: INTAEditWindow;
  Show, LoadedFromDesktop: Boolean);
begin
  try
    // Feuert vor allem fuer NEU erscheinende Editor-Windows. Bei Plugin-
    // Install nach IDE-Start sind die Fenster oft schon da -> WindowShow
    // verpasst sie. Defense-in-depth in WindowActivated + EditorViewActivated.
    if Show and Assigned(EditWindow) then
      HookEditorForm(EditWindow.Form);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TEditorContextMenuHook.WindowShow: ' + DescribeException(E));
  end;
end;

procedure TEditorContextMenuHook.WindowActivated(
  const EditWindow: INTAEditWindow);
begin
  try
    // Feuert wenn der User in ein Editor-Window klickt / es fokussiert.
    // Bis dahin ist das TPopupMenu garantiert erzeugt (das ist normalerweise
    // lazy bei ersten Rechtsklick - aber WindowActivated kommt vor dem 1.
    // Rechtsklick). HookEditorForm ist idempotent.
    if Assigned(EditWindow) then
      HookEditorForm(EditWindow.Form);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TEditorContextMenuHook.WindowActivated: ' + DescribeException(E));
  end;
end;

procedure TEditorContextMenuHook.EditorViewActivated(
  const EditWindow: INTAEditWindow; const EditView: IOTAEditView);
begin
  try
    // Feuert bei jedem Tab-Wechsel. Triple-safety damit auch fuer Windows
    // die wir zum Plugin-Install-Zeitpunkt nicht gesehen haben (Desktop-
    // Restore, Plugin-Load-after-IDE-Start) der Hook spaetestens beim ersten
    // Tab-Klick installiert wird.
    if Assigned(EditWindow) then
      HookEditorForm(EditWindow.Form);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TEditorContextMenuHook.EditorViewActivated: ' + DescribeException(E));
  end;
end;

procedure TEditorContextMenuHook.WindowNotification(
  const EditWindow: INTAEditWindow; Operation: TOperation);
var
  Popup : TPopupMenu;
  Weg   : TPopupHookSlot;
begin
  try
    // Editor-Window wird zerstoert -> Slot-Eintrag entfernen damit Destroy
    // nicht auf einen freigegebenen Popup zugreift.
    //
    // Der Slot wird ueber die gemerkte FORM gesucht, nicht ueber
    // FindEditorPopup. Jene Funktion waehlt unter mehreren TPopupMenu-
    // Komponenten das mit den MEISTEN Items - eine Heuristik, die zum
    // Hook-Zeitpunkt (vor dem ersten Rechtsklick) und zum Schliess-Zeitpunkt
    // (nach IDE-Rebuilds im OnPopupHandler) verschiedene Ergebnisse liefern
    // kann. Traf sie daneben, wurde GAR KEIN Slot entfernt und der
    // Dictionary-Eintrag behielt Zeiger auf gleich freigegebene TPopupMenu-
    // und TMenuItem-Objekte. Die Form ist dagegen identisch - sie ist der
    // Schluessel, den das Ereignis selbst mitbringt.
    // ALLE Slots der Form, nicht nur der erste (Review-Blocker 2026-08-18):
    // die Einfuegeseite konnte durch die kippende Popup-Heuristik mehrere
    // Slots je Form anlegen. Erst sammeln, dann entfernen - Remove waehrend
    // der Values-Iteration invalidiert den Enumerator.
    // Die Items des Slots werden dabei nur VERGESSEN, nicht freigegeben
    // (ForgetItems, Minor 6 Audit reDelphiX 2026-10-07): ob die IDE das
    // Popup vor oder nach diesem Ereignis zerlegt, ist nicht belegt; die
    // Kinder gibt das Popup in beiden Faellen selbst frei. Ein schon
    // freigegebenes Popup hat PopupFreed ohnehin vorher aus FSlots genommen.
    if (Operation = opRemove) and Assigned(EditWindow) then
    begin
      var Opfer := TList<TPopupMenu>.Create;
      try
        for var Slot in FSlots.Values do
          if Slot.Form = EditWindow.Form then
            Opfer.Add(Slot.Popup);
        for Popup in Opfer do
        begin
          if FSlots.TryGetValue(Popup, Weg) then
            Weg.ForgetItems;
          FSlots.Remove(Popup);   // doOwnsValues -> Slot wird gefreut (ohne Items)
        end;
      finally
        Opfer.Free;
      end;
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TEditorContextMenuHook.WindowNotification: ' + DescribeException(E));
  end;
end;

procedure TEditorContextMenuHook.WindowCommand(const EditWindow: INTAEditWindow; Command, Param: Integer; var Handled: Boolean); begin end;
procedure TEditorContextMenuHook.EditorViewModified(const EditWindow: INTAEditWindow; const EditView: IOTAEditView); begin end;
procedure TEditorContextMenuHook.DockFormVisibleChanged(const EditWindow: INTAEditWindow; DockForm: TDockableForm); begin end;
procedure TEditorContextMenuHook.DockFormUpdated(const EditWindow: INTAEditWindow; DockForm: TDockableForm); begin end;
procedure TEditorContextMenuHook.DockFormRefresh(const EditWindow: INTAEditWindow; DockForm: TDockableForm); begin end;

procedure RegisterEditorContextMenuHook;
var
  EdSvc : IOTAEditorServices;
  NtSvc : INTAEditorServices;
  i     : Integer;
begin
  if Assigned(GCtxMenuHook) then Exit;
  if not Supports(BorlandIDEServices, IOTAEditorServices, EdSvc) then Exit;

  GCtxMenuHook    := TEditorContextMenuHook.Create;
  GCtxMenuHookIfc := GCtxMenuHook as INTAEditServicesNotifier;
  GCtxMenuHookIdx := EdSvc.AddNotifier(GCtxMenuHookIfc);

  // Schon-offene Editor-Windows sofort versorgen
  if Supports(BorlandIDEServices, INTAEditorServices, NtSvc) then
    for i := 0 to NtSvc.EditWindowCount - 1 do
      if Assigned(NtSvc.EditWindow[i]) then
        GCtxMenuHook.HookEditorForm(NtSvc.EditWindow[i].Form);
end;

procedure UnregisterEditorContextMenuHook;
var
  Svc : IOTAEditorServices;
begin
  if GCtxMenuHookIdx >= 0 then
  begin
    try
      if Supports(BorlandIDEServices, IOTAEditorServices, Svc) then
        Svc.RemoveNotifier(GCtxMenuHookIdx);
    except
    end;
    GCtxMenuHookIdx := -1;
  end;
  // Hooks ausdruecklich loesen, solange die Instanz sicher lebt - nicht
  // erst im Destroy, dessen Zeitpunkt am Refcount der IDE haengt.
  if Assigned(GCtxMenuHook) then
    GCtxMenuHook.DetachAll;
  GCtxMenuHookIfc := nil;  // Refcount sinkt -> Destroy (Slots sind schon leer)
  GCtxMenuHook    := nil;
end;

// ---------------------------------------------------------------------------
// Die UI-Elemente dieser Unit (A.3): jede der folgenden Prozeduren ist der
// Anmelde- bzw. Abbau-Schritt EINES Elements im Verzeichnis. Bis A.1 waren
// sie in RegisterAnalyserDockableForm verschachtelt, seit A.3 sind sie
// unit-lokal, damit AddUiElements sie als Adapter eintragen kann.
//
// Der fruehere Sammel-Waechter (ein Supports(INTAServices) brach ALLES ab)
// ist durch Waechter je Element ersetzt: ein Element ohne seinen Dienst
// faellt einzeln aus statt alle. Zusammen mit dem Not-Aus (A.5) heisst
// das: jede dieser Prozeduren muss damit rechnen, dass eine FRUEHERE
// uebersprungen wurde - AddViewMenuItem prueft deshalb GDockableForm.
// ---------------------------------------------------------------------------

function UiElementEnabledFromIni(const AName: string;
  ADefault: Boolean): TUiElementEnabledFunc;
// Vertrag steht an der Deklaration.
//
// Die Closure captured nur den STRING - keinen IDE-Dienst, kein Objekt.
// Sie darf deshalb beliebig lange leben (die Registry haelt sie bis zum
// finalization-Free), ohne dass beim BPL-Unload etwas dangling wird.
var
  Key : string;
begin
  Key := UiElementEnabledKey(AName);
  if Key = '' then
  begin
    // Kein ableitbarer Schluessel -> kein Schalter -> immer an. nil ist
    // im Adapter genau dafuer definiert.
    Exit(nil);
  end;
  Result :=
    function: Boolean
    begin
      Result := TRepoSettings.QuickReadBool('UI', Key, ADefault);
    end;
end;

procedure InstallSharedUiHooks;
// Zwei Hooks derselben Bauart nach SCA.SharedUI. Beide nimmt
// RemoveSharedUiHooks wieder auf nil - ihre Closures captured
// BorlandIDEServices und wuerden den BPL-Unload ueberleben.
begin
  // Globaler Hook: ActiveStyleServices liefert ab jetzt die IDE-Theme-
  // StyleServices statt der VCL-globalen. Damit folgen alle shared UI-
  // Komponenten (uAnalyserTheme.SeverityBg, uIDEStatsTiles.TTilePanel.
  // Paint, uIDEHelpPanel) dem IDE-Theme - kritisch wenn der User einen
  // anderen VCL-Style aktiv hat als das IDE-Theme.
  uAnalyserTheme.StyleServicesProvider :=
    function: TCustomStyleServices
    var
      Theming: IOTAIDEThemingServices;
    begin
      Result := nil;
      if Supports(BorlandIDEServices, IOTAIDEThemingServices, Theming) then
        Result := Theming.StyleServices;
    end;

  // Zweiter Hook derselben Bauart: die ECHTE Hintergrundfarbe des
  // Code-Editors. Sie entscheidet, ob EditorAccent die Hell- oder die
  // Dunkel-Variante der Marker-Paletten waehlt.
  //
  // Bis 2026-08-10 kam diese Antwort aus IsActiveThemeDark, das
  // GetSystemColor(clWindow) misst - die Farbe des IDE-RAHMENS. Bei
  // hellem Editor in dunkler IDE wurde damit die falsche Variante
  // gewaehlt, also genau in dem Fall, fuer den TIDETheme.EditorBg
  // existiert. Der Wert lag fertig da (TIDETheme liest ihn korrekt aus
  // INTACodeEditorServices.Options.BackgroundColor[atWhiteSpace]) und
  // hatte bis dahin keinen einzigen Verbraucher.
  //
  // Rueckgabe clNone ist erlaubt und heisst "unbekannt" - uAnalyserTheme
  // faellt dann auf das alte Verhalten zurueck.
  uAnalyserTheme.EditorBgProvider :=
    function: TColor
    begin
      Result := TIDETheme.EditorBg;
    end;

  // Theme-Singleton samt seiner beiden Notifier JETZT aufbauen, nicht
  // erst beim ersten Farbzugriff. Gemessen am 2026-08-10 lag die
  // Anmeldung sonst 43 Sekunden hinter dem Paketladen - jede
  // Farbumstellung davor ging verloren.
  //
  // Muss NACH den beiden Providern stehen: Prime fuellt den
  // Helligkeits-Cache gleich mit, und dafuer braucht es den
  // EditorBgProvider.
  TIDETheme.Prime;
end;

procedure RemoveSharedUiHooks;
// Gegenstueck zu InstallSharedUiHooks. nil = Rueckfall auf die
// VCL-Defaults; ein stehengebliebener Hook zeigte nach dem BPL-Unload in
// entladenen Plugin-Code.
begin
  uAnalyserTheme.StyleServicesProvider := nil;
  uAnalyserTheme.EditorBgProvider := nil;
end;

procedure CreateAndRegisterDockForm;
var
  NTASvc : INTAServices;
begin
  // Waechter je Element statt Sammel-Waechter: fehlt INTAServices, faellt
  // nur das Dockfenster aus; GDockableForm bleibt nil und alle Verbraucher
  // (ShowAnalyserDockableForm, AddViewMenuItem, Teardown) pruefen darauf.
  if not Supports(BorlandIDEServices, INTAServices, NTASvc) then Exit;
  GDockableForm := TAnalyserDockableForm.Create;
  // Dockable Form registrieren (fuer Desktop-State-Persistenz)
  NTASvc.RegisterDockableForm(GDockableForm);
end;

procedure TeardownDockForm;
// Gegenstueck zu CreateAndRegisterDockForm.
//
// A.4: Der Worker-Join steht NICHT mehr hier, sondern als Barriere VOR
// dem gesamten UnregisterAll (uIDEExpert.TeardownUiElements). Grund:
// WaitFor pumpt CheckSynchronize - waehrend des Joins laufen gequeuete
// Worker-Closures noch aus, und die duerfen auf ALLES treffen
// (Highlighter, Overlay, Frame). Im Rueckwaerts-Abbau waere der
// Highlighter zu diesem Zeitpunkt aber schon weg. Der Join muss also
// laufen, solange noch alles lebt - vor dem ersten Abbau-Schritt.
var
  NTASvc : INTAServices;
begin
  if Assigned(GDockableForm) then
  begin
    // GDockableForm ist eine OBJEKT-Referenz (var ...: TAnalyser-
    // DockableForm) - sie haelt KEINEN Refcount, und "auf nil setzen"
    // released nichts. Die Interface-Referenzen haelt die IDE; mit
    // UnregisterDockableForm gibt sie die letzte frei, DORT stirbt das
    // Objekt, und die Globale ist ab diesem Moment dangling, bis das
    // nil sie unschaedlich macht. Die Vorfassung dieses Kommentars
    // erzaehlte die Refcount-Geschichte andersherum (G6-3) - wer ihr
    // glaubte, haette nach Unregister noch auf GDockableForm zugegriffen.
    // Falls Supports() fehlschlaegt: nur die globale Reference auf
    // nil setzen reicht - die IDE haelt dann die letzte und gibt
    // beim Plugin-Unload selbst frei. Nichts wird hier geleakt.
    if Supports(BorlandIDEServices, INTAServices, NTASvc) then
      NTASvc.UnregisterDockableForm(GDockableForm);
    GDockableForm := nil;
  end;
end;

procedure WarmUpCaches;
// Kein UI-Element im engen Sinn, sondern der Warmlade-Schritt des Starts -
// er steht trotzdem im Verzeichnis, weil er einen festen Platz in der
// gemessenen Reihenfolge hat (nach den Hooks, vor dem Menuepunkt) und dort
// sichtbar sein soll. Sein Abbau ist nil: nichts anzumelden heisst nichts
// abzumelden.
begin
  // RuleCatalog warm laden - sonst wuerde der erste Open der Tools-
  // Options-Page das JSON synchron parsen (~20-50 ms). Hier ist der
  // Aufruf im BPL-Load-Pfad versteckt und faellt nicht auf.
  TRuleCatalog.ProfileNames;   // triggert EnsureLoaded

  // Editor-Color-Scheme-Cache initial fuellen. Komplett defensiv - bei
  // jedem Fehler bleibt der Cache auf den ecsDefault/False-Defaults und
  // BuildMarkEntries laeuft ohne Crash durch.
  //
  // Muss NACH InstallSharedUiHooks laufen: RefreshEditorColorSchemeCache
  // fragt seit 2026-08-10 ueber IsEditorBgDark den EditorBgProvider ab.
  try
    var S := TRepoSettings.Create;
    try
      try S.Load; except end;
      RefreshEditorColorSchemeCache(S.EditorColorScheme);
      // [UI] OverlayTextOnly in den Modulcache des Highlighters - gleicher
      // Grund wie beim Scheme-Cache: kein INI-Zugriff im Zeichenpfad.
      RefreshTextOnlyHintCache;
      // [UI] OverlayShowOnHover ebenso - der Wert wurde bis 2026-08-18 bei
      // JEDER Mausbewegung ueber einer Ankerzeile frisch aus der INI
      // gelesen.
      RefreshShowOnHoverCache;
    finally
      S.Free;
    end;
  except
    // Wenn schon Create faellt: Cache bleibt auf Defaults, Plugin laeuft weiter.
  end;
end;

procedure AddViewMenuItem;
var
  NTASvc   : INTAServices;
  MainMenu : TMainMenu;
  i        : Integer;
  ViewMenu : TMenuItem;
  Item     : TMenuItem;
begin
  if not Supports(BorlandIDEServices, INTAServices, NTASvc) then Exit;
  // Ohne Dockfenster kein Menuepunkt, der es oeffnen wuerde: das Element
  // DockForm kann per Not-Aus fehlen oder beim Anmelden gescheitert sein.
  if not Assigned(GDockableForm) then Exit;

  // Eintrag im Ansicht-Menue hinzufuegen
  MainMenu := NTASvc.GetMainMenu;
  ViewMenu := nil;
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
    // View-Menu: nur ein flacher Eintrag "Static Code Analysis" der das
    // Dock-Fenster oeffnet. Silent-Mode (aktuelle Datei analysieren)
    // wird ueber das Editor-Rechtsklick-Menue gestartet, nicht hier.
    Item := TMenuItem.Create(nil);
    Item.Caption := _('Static Code Analysis');
    Item.OnClick := GDockableForm.ViewMenuClick;
    ViewMenu.Add(Item);
    GViewMenuItem := Item;
  end;
end;

procedure RemoveViewMenuItem;
begin
  if Assigned(GViewMenuItem) then
  begin
    GViewMenuItem.Parent.Remove(GViewMenuItem);
    FreeAndNil(GViewMenuItem);
  end;
end;

// Element EditorBulb: die Gluehbirne bekommt die Fund-Suche des
// Kontextmenues hereingereicht - so kennt uIDEFindingBulb weder das
// Dock-Fenster noch die Kopien des Silent-Laufs.
procedure RegisterEditorBulb;
begin
  RegisterFindingBulb(FindingsAtEditorLine, FindingsOfEditorFile);
end;

// Element EditorContextActions (Charge B, V2/F7): nur ein Schalter, den
// TEditorContextMenuHook.AddActionItems bei jedem Oeffnen liest - kein
// eigener Hook, kein OTA-Objekt. Ohne das Element EditorContextMenu
// (dessen OnPopup-Hook) bleibt er wirkungslos.
procedure EnableEditorContextActions;
begin
  GContextActionsOn := True;
end;

procedure DisableEditorContextActions;
begin
  GContextActionsOn := False;
end;

procedure AddUiElements(ARegistry: TUiElementRegistry);
// Vertrag steht an der Deklaration. Die SortKeys bilden die am 2026-08-10
// gemessene Reihenfolge ab (Messung 0.5, Protokollzeilen REG 1-7);
// EditorLayer und OptionsPages sind hier feiner gekoernt als im Protokoll
// (drei bzw. zwei Elemente statt einer Sammelzeile), die AUSFUEHRUNGS-
// Reihenfolge ist identisch - und nur einzeln sind sie per Not-Aus (A.5)
// getrennt schaltbar. Die Namen sind zugleich die Grundlage der
// Not-Aus-Schluessel ([UI] Element.<Name>) und damit STABIL zu halten.
const
  // Abstand 10: laesst Platz, falls ein Element je dazwischen muss, ohne
  // alle Schluessel anzufassen.
  SK_SHARED_HOOKS   = 10;
  SK_DOCK_FORM      = 20;
  SK_LINE_HIGHLIGHT = 30;
  SK_EDITOR_BULB    = 35;
  SK_ANNOTATION     = 40;
  SK_WATCH_MODE     = 50;
  SK_WARMUP         = 60;
  SK_VIEW_MENU      = 70;
  SK_CTX_MENU       = 80;
  SK_CTX_ACTIONS    = 85;
  SK_OPTIONS_SCA    = 90;
  procedure AddEl(const AName: string; ASortKey: Integer;
    const AReg, AUnreg: TUiElementProc);
  // Buendelt Element und Not-Aus (A.5): der Name faellt nur EINMAL, und
  // damit koennen Element-Eintrag und Schalter-Schluessel nicht
  // auseinanderlaufen - die Fehlerklasse, die beim Nur-Text-Hint zwei
  // Runden gekostet hat.
  begin
    ARegistry.Add(TDelegatedUiElement.Create(AName, ASortKey, AReg, AUnreg,
      UiElementEnabledFromIni(AName)));
  end;

begin
  if not Assigned(ARegistry) then Exit;

  AddEl('SharedUiHooks', SK_SHARED_HOOKS,
    InstallSharedUiHooks, RemoveSharedUiHooks);
  AddEl('DockForm', SK_DOCK_FORM,
    CreateAndRegisterDockForm, TeardownDockForm);
  // Custom-Line-Highlighter: Manager + INTAEditServicesNotifier sofort
  // registrieren. Per-View-Notifier werden ueber EditorViewActivated
  // angehaengt; AV-sicher dank ref-counting (siehe uIDELineHighlighter).
  AddEl('LineHighlighter', SK_LINE_HIGHLIGHT,
    RegisterLineHighlighter, UnregisterLineHighlighter);
  // Gluehbirne an der Caret-Zeile (Konzept GluehbirneAnzeige, Weg C): NACH
  // dem LineHighlighter, denn dessen Editor-Notifier liefert die Ereignisse
  // (kein eigener OTA-Slot); rueckwaerts abgebaut also VOR ihm. Die Funde
  // kommen aus derselben Quelle wie beim Editor-Kontextmenue.
  AddEl('EditorBulb', SK_EDITOR_BULB,
    RegisterEditorBulb, UnregisterFindingBulb);
  AddEl('AnnotationOverlay', SK_ANNOTATION,
    RegisterAnnotationOverlay, UnregisterAnnotationOverlay);
  // Watch-Mode: Manager-Singleton anlegen. KEINE ToolsAPI-Calls hier -
  // der Module-Notifier wird erst beim Activate() aus PrepareAnalysis
  // angehaengt (nur im "Aktuelle Datei"-Pfad, Single-File-Watch).
  AddEl('WatchMode', SK_WATCH_MODE,
    RegisterWatchMode, UnregisterWatchMode);
  AddEl('WarmUpCaches', SK_WARMUP,
    WarmUpCaches, nil);
  AddEl('ViewMenuItem', SK_VIEW_MENU,
    AddViewMenuItem, RemoveViewMenuItem);
  // Editor-Rechtsklick-Menue: dynamischer OnPopup-Hook fuer den
  // Silent-Mode-Eintrag. Triggert die Silent-Analyse via Klick.
  AddEl('EditorContextMenu', SK_CTX_MENU,
    RegisterEditorContextMenuHook, UnregisterEditorContextMenuHook);
  // Code-Aktionen ohne Fund im Editor-Kontextmenue (Charge B, V2): nur ein
  // Schalter fuer den Hook davor; rueckwaerts abgebaut VOR ihm.
  AddEl('EditorContextActions', SK_CTX_ACTIONS,
    EnableEditorContextActions, DisableEditorContextActions);
  // Tools > Options > Third Party > Static Code Analyser
  // (Checkbox um den Silent-Mode aus-/anzuschalten).
  AddEl('OptionsPageSCA', SK_OPTIONS_SCA,
    RegisterSCAAddInOptions, UnregisterSCAAddInOptions);
end;

procedure ShowAnalyserDockableForm;
// Wird vom View-Menue-Eintrag + vom IDE-Wizard-Execute gerufen. Robust
// gegen Race-Conditions: wenn GDockableForm waehrend Plugin-Reload kurz
// nil ist, einfach nicht crashen. Exception aus CreateDockableForm wuerde
// sonst stumm verschluckt und der User denkt das Menue reagiert nicht.
var
  NTASvc : INTAServices;
begin
  if not Assigned(GDockableForm) then Exit;
  if not Supports(BorlandIDEServices, INTAServices, NTASvc) then Exit;
  try
    NTASvc.CreateDockableForm(GDockableForm);
  except
    on E: Exception do
      // Sichtbares Feedback statt stilles Schlucken - der User sieht
      // sonst gar nichts beim Menueklick und kann den Fehler nicht melden.
      // Titel ueber dieselbe msgid wie das Geschwister im Properties-
      // Fenster (uIDEFindingsPropertiesForm, i18n-Luecken C5); das
      // Praefix im Text ist der Produktname und bleibt.
      Application.MessageBox(
        PChar('Static Code Analyser: ' + E.ClassName + #10#13 + E.Message),
        PChar(_('Plugin Open Error')),
        MB_ICONERROR or MB_OK);
  end;
end;

// A.4: Die Legacy-Abbausequenz (UnregisterAnalyserDockableForm) ist
// ersatzlos entfallen. Der Abbau laeuft jetzt strikt RUECKWAERTS ueber
// GUiRegistry.UnregisterAll (uIDEExpert.TeardownUiElements), mit dem
// Worker-Join als Barriere davor. Die Stuecke sind dieselben Prozeduren
// wie zuvor - sie haengen als Unregister-Seite der Adapter im
// Verzeichnis; nur der Taktgeber ist weg.

// Ein finalization-Abschnitt ist nur hinter einem initialization-Abschnitt
// erlaubt (E2029 beim Bau vom 2026-10-05) - deshalb der leere davor.
initialization

finalization
  // AH10: Kopien der Silent-Funde fuer das Editor-Kontextmenue (je Datei,
  // kein IDE-Objekt - darf hier fallen).
  FreeAndNil(GEditorFindings);

end.
