unit uIDEFindingBulb;

// Editor-Gluehbirne im Plugin (Konzept_GluehbirneAnzeige_2026-10-08, Weg C,
// Arbeitsplan Stufe 2+3): an der CARET-Zeile, wenn ein Aktions-Anbieter
// (uFindingActions, z. B. reDelphix) zu einem Fund dort eine HILFE anbietet,
// die jetzt ausfuehrbar ist (Nico 2026-10-08: "nur wenn Editorhilfen
// vorhanden sind"). Klick oder Rechtsklick oeffnen das
// Aktionsmenue aus uFindingActionMenu in der Form moAvailableFixesOnly:
// ohne "Stelle zeigen" (der Benutzer steht schon dort), ohne ausgegraute
// Eintraege und Diagnosezeilen - Kontextmenue und Dock-Grid zeigen weiter
// alles. Die Menue-Taste erreicht die Birne nicht (sie bekommt nie den
// Fokus) und oeffnet das Editor-Kontextmenue; eine Tastenbedienung der
// Birne (Alt+Enter) ist eine spaetere Stufe (Review nach Bereichen
// 2026-10-10, Nit 46).
//
// Die Birne ist ein echtes Steuerelement (uEditorBulbButton) als KIND des
// Code-Editors, im Gutter rechtsbuendig vor dem Code. Der Aufbau ist der
// des Prototyps EditorLamp (mess/editor-bulb f8917083), in der IDE gemessen:
// kein Blinken beim Scrollen, keine IDE-Meldung bei 20+20 Klicks, Entladen
// ohne Fehler, Birne immer an der Caret-Zeile (Nico 2026-10-08).
//
// REGELN
//   * Nie im Zeichenpfad bewegen: der Editor-Notifier des Highlighters
//     ruft FindingBulbEditorChanged aus EndPaint/EditorScrolled, das merkt
//     den Editor nur vor und postet an ein eigenes Hilfsfenster. SetBounds
//     und Visible laufen danach aus der Nachrichtenschleife - auch das
//     Ausblenden einer Birne, deren Editor ein neues Fensterhandle bekam
//     (RetireBulb merkt sie nur vor, ProcessPending blendet aus und gibt frei;
//     Review 2026-10-14). KEIN eigener OTA-Slot.
//   * Beim Scrollen wandert die Birne mit der Zeile; aus nur, wenn die
//     Caret-Zeile nicht ganz sichtbar ist (Ausblenden waehrend des Scrollens
//     blinkte im Prototyp).
//   * Ob die Birne erscheint, entscheidet TBulbDecision (uBulbDecision,
//     SCA.SharedUI, mit Tests): zwei Stufen - billig die Funde der Zeile
//     (hoechstens einmal je Sekunde neu), teuer die Anbieter, erst wenn der
//     Caret BULB_SETTLE_MS ruht und je Schluessel Datei+Zeile+Zeilentext+
//     Funde nur einmal. Diese Unit liefert der Entscheidung nur die Uhr,
//     die Funde und die Antwort der Anbieter. Nach einer ausgefuehrten
//     Aktion werden alle Entscheidungen verworfen, und das Menue selbst
//     fragt beim Oeffnen frisch und korrigiert die Antwort.
//   * Ohne angemeldeten Anbieter tut die Birne nichts: Schedule und
//     UpdateEditor steigen vor jeder ToolsAPI-Beruehrung aus, der Takt
//     blendet sichtbare Birnen einmal aus (Review 2026-10-14).
//   * Editoren werden als HWND gemerkt; vor jeder Benutzung IsWindow und
//     FindControl. FreeNotification meldet geschlossene Editorfenster.
//   * Birnen ohne Owner und ohne Name; beim Abmelden alle freigeben, bevor
//     das Paket geht (ihre VMT liegt hier).
//
// COMPILER-MELDUNGEN (Editorhilfen fuer Compiler-Meldungen, Stufe 3, E3
// eigener Kanal): neben den Funden fragt die Birne die Compiler-Meldungen
// der Zeile ab (uIDECompilerMessages.CompilerMessagesAtEditorLine - leer,
// solange das UI-Element 'CompilerMessages' aus ist). Sie gehen in den
// Fingerabdruck der Zeile (FindingsSignature + DccSignature) und ins Modell
// (uFindingActionMenu.AppendCompilerMessageActions, nur verfuegbare
// Hilfen; "Warnung unterdruecken" und "veraltet" nie in der Birne).
//
// BEKANNTE GRENZE: die Zeilen der Funde wandern bei Aenderungen oberhalb
// nicht mit, bis neu gescannt wird - wie beim Editor-Kontextmenue
// (FindingsAtEditorLine liest die Zeilen des Scans; je Datei aus der
// juengeren Quelle, Dock oder Silent-/Auto-Scan - seit 2026-10-10 nie
// gemischt).
//
// DIAGNOSE-SPUR (2026-11-14), standardmaessig AUS: nur solange
// %TEMP%\sca-bulbtrace.on liegt (Inhalt egal; eine eigene Schalterdatei,
// nicht die der Fund-Navigation). Dann schreibt jeder UpdateEditor-Lauf
// eine Zeile 'upd ...' nach %TEMP%\sca-bulbtrace.log - Caret-Zeile,
// TopLine, Zeilenzustand, Zeichenrechteck, oberste Zeile, verschobene
// Zeilen, Rechenwert, die alte Suche ueber LineState[V], die echte
// Caret-Lage (GetGUIThreadInfo), die gewaehlte Quelle, die Birne
// vorher/nachher und der Ausstiegsgrund -, der
// LineHighlighter je EditorScrolled/EndPaint eine Zeile 'evt ...'. Der
// Schalter wird hoechstens einmal je Sekunde geprueft; die Zeilen liegen im
// Speicher und werden im Caret-Takt, beim Abbau und spaetestens ab
// BULBTRACE_MAX_LINES Zeilen gesammelt angehaengt. Ohne Schalter: kein
// Text, keine zusaetzliche Editor-Abfrage, kein Dateizugriff ausser der
// Pruefung. Kein Egress.
//
// GEMALT STATT FENSTER (2026-12-18, Nico "Gleich malen"): auf einem
// schwachen Rechner mit Onboard-Grafik ruckelte das Scrollen nur, solange
// die Birne im Editor stand; das Perf-Log zeigte bis 17 ms je Versetzen
// des Kindfensters (bulb.place), waehrend die gemalten Fundmarken
// fluessig liefen. Seitdem ist die Birne eine weitere DEKORATION der
// Caret-Zeile im Malpfad der Fundmarken (uIDELineHighlighter, derselbe
// Notifier, dieselbe Malrunde): FindingBulbPaintGutter malt sie im Gutter
// (Stufe pgsEndPaint, nach den Faltmarken und Aenderungsbalken des
// Editors) an dieselbe Stelle wie bisher das Fenster. Beim Scrollen
// verschiebt der Editor ihre Pixel mit der Zeile (Blit) - nichts zu tun.
//   * Ob die Birne erscheint, entscheidet unveraendert UpdateEditor
//     (TBulbDecision, Anbieter, Settle-Zeit, Compiler-Meldungen). Statt
//     SetBounds merkt es nur, WO sie zu malen ist (GBulbSpots: Editor,
//     Datei, Zeile), und laesst bei einem Wechsel genau die alte und die
//     neue Zeile neu malen (InvalidateEditorLogicalLine) - aus dem
//     Hilfsfenster, nie aus dem Malpfad. Der Repaint fuehrt ueber EndPaint
//     zu einem weiteren UpdateEditor, der nichts mehr aendert: keine
//     Dauerschleife.
//   * Ist die Caret-Zeile nur weggescrollt, bleibt der Merker stehen -
//     kommt sie zurueck, malt der Editor die Birne gleich mit.
//   * Klick: FindingBulbMouse aus EditorMouseDown/-Up des Notifiers
//     (Treffer gegen das Rechteck der Zeile, frisch aus dem Editorzustand).
//     Delphi 13 nimmt den Klick dem Editor (INTACodeEditorEvents370,
//     Handled); Delphi 12 kann das nicht - der Caret springt an den
//     Zeilenanfang derselben Zeile. Das Menue oeffnet immer verzoegert
//     (PostMessage an das Hilfsfenster), rechts beim Druecken, links in
//     Delphi 12 erst beim Loslassen (uEditorBulbGeometry.BulbClickActions).
//   * Not-Aus/Vergleich: [UI] EditorBulbMode=window - der alte Fensterweg
//     unten bleibt vollstaendig erhalten. Gelesen beim Anmelden (IDE-
//     Neustart).
//
// IMMER AN UND IN DER FARBE DES SCHEMAS (Entscheide Nico 2026-12-18, E1-E3):
//   * E1 Farbe: die Birne hat die Farbe der SCHWERSTEN Meldung mit Hilfe
//     auf ihrer Zeile (Fehler > Warnung > Hinweis; dcc E/F, W, H), wie die
//     Fundmarken ueber EditorAccent mit dem eingestellten Schema (Standard,
//     Grau, Gedaempft; hell/dunkel) - gerechnet im Malpfad aus der
//     gemerkten Schwere, also auch nach einem Schemawechsel richtig.
//     Ohne Meldung (nur Code-Aktion, E3) gelb wie bisher. Gilt auch fuer die
//     Fenster-Birne (BulbColor).
//   * E2 immer an ([UI] EditorBulbAlways=1, Standard; nur im Malmodus): die
//     Birne steht auf JEDER Zeile, deren Fund oder Compiler-Meldung laut
//     Vorab-Frage der Anbieter (uFindingActions.MayHaveFindingHelp/
//     -CompilerHelp, billig, ohne Parse) eine Hilfe haben KANN. Die
//     Kandidaten (Zeile -> Schwere, uBulbLineMap) rechnet SyncLines aus dem
//     Hilfsfenster EINMAL je Datei und Stand - Stempel aus der Fundquelle
//     (uIDEAnalyserForm.FindingsOfEditorFile), der Generation des
//     Meldungsspeichers und der Anbieter-Registry; ein neuer Stand laesst
//     genau die geaenderten Zeilen neu malen (viele: den ganzen Editor).
//     Der Malpfad schlaegt nur nach (GBulbLines). Der Takt prueft den
//     Stempel des oberen Editors, damit ein Scan oder Compilieren ohne
//     Malrunde die Birnen trotzdem nachzieht.
//   * Die Caret-Zeile entscheidet weiter TBulbDecision mit der genauen
//     Antwort der Anbieter (auch fuer Anbieter ohne Vorab-Frage). Die
//     genaue Antwort fuer eine andere Zeile gibt erst das Menue: zeigt es
//     keine Hilfe, steht dort "Keine Aktionen fuer diese Zeile" - so
//     entschieden.
//   * E3: Code-Aktionen ohne Meldung nur auf der Caret-Zeile (dort fragt
//     ohnehin nur TBulbDecision).
//   * Klick auf die Birne einer ANDEREN Zeile: das Menue gehoert zu dieser
//     Zeile; vorher setzt OpenPaintedMenu den Caret an ihren Anfang (Funde
//     tragen keine Spalte). Delphi 12 hat ihn beim Klick schon dorthin
//     gesetzt.
//   * BEKANNTE GRENZE: die Kandidaten stehen an der Ankerzeile des Funds
//     bzw. der gemeldeten Zeile der Meldung, bis neu gescannt bzw.
//     compiliert wird - wie das Kontextmenue.
//
// Anmeldung als UI-Element 'EditorBulb' (SortKey 35, nach dem
// LineHighlighter, dessen Notifier die Ereignisse liefert), Not-Aus
// [UI] Element.EditorBulb=0. Abgebaut wird ueber dieselbe Registry
// (uIDEExpert.TeardownUiElements -> UnregisterFindingBulb), rueckwaerts
// VOR dem LineHighlighter; die finalization unten ist nur das Netz fuer
// den Fall, dass die Registry nie lief.

interface

uses
  System.Types,
  Vcl.Controls,
  ToolsAPI.Editor,    // INTACodeEditorPaintContext - gemalte Birne
  uMethodd12;

type
  // Funde, deren Bereich die Zeile einschliesst. Der Host reicht hier
  // FindingsAtEditorLine aus uIDEAnalyserForm herein - dieselbe Quelle wie
  // das Editor-Kontextmenue, ohne dass diese Unit das Dock-Fenster kennt.
  TBulbFindingsAt = reference to function(const AFile: string;
    ALine: Integer): TArray<TLeakFinding>;
  // Alle Funde einer Datei aus derselben Quelle und ein Stempel dieser
  // Quelle (Birne "immer an"); AWithFindings False: nur der Stempel. Der
  // Host reicht FindingsOfEditorFile aus uIDEAnalyserForm herein.
  TBulbFileFindings = reference to function(const AFile: string;
    AWithFindings: Boolean; out AStamp: string): TArray<TLeakFinding>;

// Baut die Birne auf (Anmelde-Seite des UI-Elements 'EditorBulb'): legt
// den Manager mit Hilfsfenster und Caret-Takt an und merkt sich die
// Fundquellen (je Zeile, je Datei). Idempotent - ein zweiter Aufruf
// aendert nichts (auch nicht die Quellen). Braucht keinen IDE-Dienst; die
// Ereignisse kommen vom Editor-Notifier des LineHighlighters
// (FindingBulbEditorChanged).
procedure RegisterFindingBulb(const AFindingsAt: TBulbFindingsAt;
  const AFileFindings: TBulbFileFindings);
// Baut die Birne ab (Abbau-Seite des Elements, aus TeardownUiElements):
// Takt und Hilfsfenster weg, alle Birnen freigegeben, solange das Paket
// noch geladen ist. Idempotent; danach ist FindingBulbEditorChanged ein
// No-op.
procedure UnregisterFindingBulb;

// Aus dem Editor-Notifier (EndPaint, EditorScrolled, EditorResized,
// Faltung): nur vormerken. Ohne angemeldete Birne ein No-op.
procedure FindingBulbEditorChanged(const AEditor: TWinControl);

// Gemalte Birne (s. GEMALT STATT FENSTER im Kopf): aus PaintGutter des
// Editor-Notifiers, Stufe pgsEndPaint, nach dem Malen des Editors
// (BeforeEvent = False). Malt die Birne, wenn sie zu Editor, Zeile und
// Datei dieses Aufrufs gehoert und ASegment sie schneidet; True, wenn
// gemalt wurde. Ohne gemalte Birne ein Laengenvergleich. Wirft nie
// (ausser einem erschoepften Stapel und EAbort).
function FindingBulbPaintGutter(const AContext: INTACodeEditorPaintContext;
  const ASegment: TRect): Boolean;
// Maus im Editor (EditorMouseDown/-Up des Notifiers). True, wenn der Klick
// der gemalten Birne gehoert - dann oeffnet sie ihr Menue (verzoegert) und
// der Aufrufer reicht ihn nicht weiter; ACanSwallow: der Aufrufer nimmt ihn
// dem Editor (Delphi 13, Handled). Im Fensterweg und ohne Birne False.
function FindingBulbMouse(const AEditor: TWinControl; AButton: TMouseButton;
  X, Y: Integer; ADown, ACanSwallow: Boolean): Boolean;
// 'paint always=1', 'paint always=0', 'window' oder 'off' (nicht
// angemeldet) - Kopf des Laufzeit-Logs.
function FindingBulbModeName: string;

// Diagnose-Spur (s. DIAGNOSE-SPUR im Kopf). True, solange
// %TEMP%\sca-bulbtrace.on liegt - geprueft hoechstens einmal je Sekunde.
// Vor jedem Spurtext fragen: ohne Schalter soll kein Text entstehen.
function BulbTraceOn: Boolean;
// Eine Zeile Spur, Zeitstempel davor; gepuffert und gesammelt an
// %TEMP%\sca-bulbtrace.log angehaengt. Ohne Schalter ein No-op. Wirft nie
// (ausser einem erschoepften Stapel und EAbort, wie ueberall hier).
procedure BulbTrace(const AText: string);
// Fuer den Editor-Notifier: eine Zeile 'evt <AEvent> ed=$<HWND>'. Ohne
// Schalter nur die Abfrage, kein Text. Wirft nie (wie BulbTrace).
procedure BulbTraceEditorEvent(const AEvent: string;
  const AEditor: TWinControl);

implementation

// noinspection-file ExceptionTooGeneral
// Im IDE-Prozess darf keine Ausnahme aus Hilfsfenster, Timer oder
// Freigabe in den Editor entweichen - AUSSER einem erschoepften Stapel und
// EAbort: die gehen weiter zu Application.HandleException (uCrashDiag).

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes,
  System.Generics.Collections, Vcl.Forms, Vcl.Menus, Vcl.Graphics,
  System.IOUtils,         // TPath - %TEMP% der Diagnose-Spur
  System.Diagnostics,     // TStopwatch - Zeitspalte der Diagnose-Spur
  ToolsAPI,               // (ToolsAPI.Editor steht in der Schnittstelle)
  uCrashDiag,             // EStackExhausted - nie verschlucken
  uFindingActions,        // ProviderCount, TFindingAction
  uFindingActionMenu,     // das eine Menue-Modell (Stufe C), FindingIdentityKey
  uIDEFindingActionMenu,  // Modell -> TMenuItems
  uIDEEditorIntegration,  // ViewFileAndLine - eine Fassung mit dem Kontextmenue
  uIDECompilerMessages,   // CompilerMessagesAtEditorLine (eigener Kanal E3)
  uLocalization,
  uBulbDecision,          // ob die Birne erscheint (getestet)
  uEditorPerfLog,         // Laufzeit-Log [Diagnostics] EditorPerfLog
  uRepoSettings,          // [UI] EditorBulbMode, EditorBulbAlways
  uAnalyserTypes,         // TFindingSeverity
  uAnalyserTheme,         // GCachedEditorScheme/-BgDark - Farbe der Birne (E1)
  uPathNormalize,         // NormalizePathForKey - Schluessel der Kandidaten
  uCompilerMessageParse,  // TCompilerMessage
  uCompilerMessageStore,  // Generation, MessagesForFile
  uBulbLineMap,           // Kandidaten je Datei, Schwere, Farbe (getestet)
  uEditorBulbGeometry, uEditorBulbButton;

const
  WM_SCA_BULB_UPDATE  = WM_APP + 212;
  WM_SCA_BULB_MENU    = WM_APP + 213;  // Menue der gemalten Birne (verzoegert)
  TIMER_CARET         = 1;     // Caret-Zeile nachfuehren (Tastatur loest kein Paint aus)
  CARET_POLL_MS       = 250;
  SIG_SEP             = #1;    // Trenner im Fingerabdruck der Funde einer Zeile
  // Diagnose-Spur (s. Kopf): Schalter- und Logdatei in %TEMP%, wie oft der
  // Schalter geprueft wird, ab wie vielen gepufferten Zeilen spaetestens
  // angehaengt wird.
  BULBTRACE_SWITCH    = 'sca-bulbtrace.on';
  BULBTRACE_FILE      = 'sca-bulbtrace.log';
  BULBTRACE_CHECK_MS  = 1000;
  BULBTRACE_MAX_LINES = 2000;
  MSEC_PER_SEC        = 1000.0;           // Spur: Stopwatch-Ticks -> ms
  MAX_VISIBLE_SCAN    = 600;              // Spur: Obergrenze der alten Suche (vor 20a7e671)
  PROBE_NONE          = Low(Integer);     // Spur: Wert unbekannt
  // Birne "immer an": aendern sich mehr Zeilen, wird der ganze Editor statt
  // jeder Zeile einzeln neu gemalt.
  INVALIDATE_LINES_MAX = 40;

type
  // Wie ein UpdateEditor-Lauf endete (Diagnose-Spur): no-editor heisst auch
  // "kein Anbieter", line-hidden auch "kein Editorzustand".
  TBulbOutcome = (boNone, boNoEditor, boNoCaret, boLineHidden, boNoHelp,
    boNoBounds, boShown, boError);

  // Abschnitte eines UpdateEditor-Laufs fuer die Laufzeit der Spur: Caret,
  // Lage der Zeile, Funde der Zeile, Compiler-Meldungen der Zeile, Frage an
  // die Anbieter, Platzieren der Birne.
  TBulbPhase = (bpCaret, bpRect, bpFind, bpDcc, bpProv, bpPlace);

  // Was ein UpdateEditor-Lauf fuer die Diagnose-Spur festhaelt. Gefuellt
  // und gelesen nur, wenn Active (StartBulbProbe); ohne Spur bleibt es bei
  // Active = False und dem Ausstiegsgrund. PROBE_NONE = unbekannt.
  TBulbProbe = record
    Active     : Boolean;              // Spur lief bei Laufbeginn
    Outcome    : TBulbOutcome;
    CaretLine  : Integer;              // logische Caret-Zeile
    TopLine    : Integer;              // State.TopLine
    EditorTop  : Integer;              // State.EditorRect.Top
    LoopTop    : Integer;              // Oberkante nach der alten Suche LineState[V]
    EditorLine : Integer;              // LS.EditorLineNum
    Pitch      : Integer;              // Zeilenabstand
    WholeTop   : Integer;              // LS.WholeRect.Top
    CharPos    : TRect;                // GetCharacterPosPx(LeftColumn, EditorLine)
    FirstTop   : Integer;              // GetCharacterPosPx(LeftColumn, TopLine).Top
    Pick       : TCaretLineTop;        // PickCaretLineTop: Oberkante, Quelle, Zeilen
    OldTop     : Integer;              // Oberkante der Birne vor dem Lauf
    OldVisible : Boolean;
    // Laufzeit (Spur ODER Laufzeit-Log [Diagnostics] EditorPerfLog,
    // uEditorPerfLog): nur dann laufen die Stempel.
    Timed      : Boolean;
    FileName   : string;               // Caret-Datei des Laufs
    Line       : Integer;              // ... und -Zeile (-1 = keine)
    Helps      : Integer;              // Funde + Compiler-Meldungen (-1 = nicht gelesen)
    Planned    : Boolean;              // Anbieter gefragt (sonst Merker)
    Start      : Int64;                // Laufzeit: Stempel bei Laufbeginn
    Lap        : Int64;                // ... Ende des letzten Abschnitts
    Us         : array[TBulbPhase] of Int64;  // ... je Abschnitt (us)
  end;

  // Eine vorgemerkte Birne (RetireBulb) und der Editor, dessen Kind sie
  // ist. Parent ist nur ein Zeiger zum VERGLEICH in Notification - er wird
  // nie dereferenziert, der Editor kann laengst tot sein.
  TDoomedBulb = record
    Bulb   : TSCABulbButton;
    Parent : TComponent;
  end;

  // Eine gemalte Birne: in welchem Editor, zu welcher Datei, an welcher
  // logischen Zeile. Editor ist im Malpfad nur ein Zeiger zum VERGLEICH
  // mit dem Editor des Malaufrufs.
  TBulbSpot = record
    Editor   : TWinControl;
    FileName : string;
    Line     : Integer;
    Severity : TFindingSeverity;   // Farbe (E1); fsUnknown = gelb
  end;

  // Birne "immer an": die Kandidaten einer Datei (besitzt Map) und der
  // Stempel, fuer den sie gelten.
  TBulbFileLines = class
  public
    FileName : string;
    Stamp    : string;
    Map      : TBulbLineMap;
    constructor Create(const AFileName, AStamp: string; AMap: TBulbLineMap);
    destructor Destroy; override;
  end;

  // Abbild fuer den Malpfad: welcher Editor welche Datei mit welchen
  // Kandidaten zeigt. Map gehoert einem TBulbFileLines des Managers.
  TBulbLinesView = record
    Editor   : TWinControl;
    FileName : string;
    Map      : TBulbLineMap;
  end;

  TFindingBulbManager = class(TComponent)
  private
    FFindingsAt : TBulbFindingsAt;
    FWnd        : HWND;
    FPosted     : Boolean;
    FDestroying : Boolean;
    FEditors    : TDictionary<HWND, TWinControl>;
    FBulbs      : TDictionary<HWND, TSCABulbButton>;
    FDecisions  : TDictionary<HWND, TBulbDecision>;
    FPending    : TList<HWND>;
    // Birnen eines Editors, der ein neues Handle bekam (RetireBulb aus
    // Schedule): ausgeblendet und freigegeben erst in ProcessPending aus der
    // Nachrichtenschleife - nicht im Paint-Rueckruf des Editors, aber
    // solange das Paket geladen ist. Je Eintrag auch der Editor (Parent),
    // dessen Kind die Birne ist - beim Vormerken notiert, nie beim Abbau
    // gelesen: stirbt der Editor vor ProcessPending, nimmt er die Birne als
    // Kind mit, und Notification raeumt den Eintrag ueber den gemerkten
    // Parent (zweites Netz neben der FreeNotification der Birne selbst;
    // Gegen-Review IDE 2026-10-14) - sonst liefe Visible/Free auf ein
    // freigegebenes Objekt.
    FDoomed     : TList<TDoomedBulb>;
    FMenu       : TPopupMenu;
    FActions    : TArray<TFindingAction>;   // die des zuletzt geoeffneten Menues
    FProbe      : TBulbProbe;               // Diagnose-Spur des laufenden UpdateEditor
    FPerfLastLine : Integer;                // Laufzeit-Log: letzte Caret-Zeile ('caret')
    // Gemalte Birne (s. Kopf): Modus aus [UI] EditorBulbMode, die Merker je
    // Editorfenster (Abbild fuer den Malpfad: GBulbSpots), der gemerkte
    // Linksklick-Druck (Delphi 12) und das vorgemerkte Menue.
    FMode       : TEditorBulbMode;
    FSpots      : TDictionary<HWND, TBulbSpot>;
    FPressWnd   : HWND;
    FMenuWnd    : HWND;
    FMenuAt     : TPoint;
    // Birne "immer an" (s. Kopf): Schalter [UI] EditorBulbAlways (nur im
    // Malmodus), die Fundquelle je Datei, die Kandidaten je Datei
    // (Schluessel NormalizePathForKey), welcher Editor welche Datei zeigt,
    // die Schwere der Caret-Birne je Editor (E1) und Datei/Zeile des
    // vorgemerkten Menues.
    FAlways      : Boolean;
    FFileFindings: TBulbFileFindings;
    FFileLines   : TDictionary<string, TBulbFileLines>;
    FEditorFiles : TDictionary<HWND, string>;
    FCaretSev    : TDictionary<HWND, TFindingSeverity>;
    FMenuFile    : string;
    FMenuLine    : Integer;
    procedure WndProc(var Msg: TMessage);
    procedure Schedule(const AEditor: TWinControl);
    procedure ProcessPending;
    procedure PollCaret;
    procedure UpdateEditor(AEditorWnd: HWND);
    procedure HideBulb(AEditorWnd: HWND);
    procedure HideAllBulbs;
    // Alles zu AKey vergessen; die Birne dazu bleibt, wo sie ist (sie
    // stirbt mit ihrem Editor).
    procedure ForgetKey(AKey: HWND);
    // Wie ForgetKey, aber die Birne dazu zum Ausblenden und Freigeben
    // vormerken (FDoomed) - fuer einen Editor, der unter einem anderen
    // Handle weiterlebt. Ausgeblendet und freigegeben wird in
    // ProcessPending.
    procedure RetireBulb(AKey: HWND);
    function EditorOf(AEditorWnd: HWND): TWinControl;
    function BulbFor(AEditorWnd: HWND; AEditor: TWinControl): TSCABulbButton;
    function CaretOf(AEditor: TWinControl; out AFile: string;
      out ALine: Integer): Boolean;
    function WantsBulb(AEditorWnd: HWND; const AFile: string; ALine: Integer;
      const ALineText: string): Boolean;
    function HasAvailableFixes(const AFound: TArray<TLeakFinding>;
      const ADcc: TArray<TCompilerMessageRef>): Boolean;
    function FindCaretRect(AEditor: TWinControl; ACaretLine: Integer;
      out ALineRect: TRect; out ACodeLeft: Integer;
      out ALineText: string): Boolean;
    procedure BulbBeforeMenu(Sender: TObject);
    // Baut FMenu fuer die Funde und Compiler-Meldungen von AFile/ALine
    // (ALine < 1: keine Zeile) - fuer die Fenster-Birne (Caret) und die
    // gemalte (ihr Merker).
    // ANoteAnswer: die Antwort des Menues in die Entscheidung der Caret-
    // Zeile uebernehmen (nur, wenn das Menue zu ihr gehoert).
    procedure FillBulbMenu(AEditorWnd: HWND; AEditor: TWinControl;
      const AFile: string; ALine: Integer; ANoteAnswer: Boolean);
    procedure ActionClick(Sender: TObject);
    // Gemalte Birne: Merker setzen bzw. entfernen; bei einer Aenderung die
    // alte und die neue Zeile neu malen lassen (AEditor nil: nicht).
    procedure SetSpot(AEditorWnd: HWND; AEditor: TWinControl;
      const AFile: string; ALine: Integer; ASeverity: TFindingSeverity);
    procedure DropSpot(AEditorWnd: HWND; AEditor: TWinControl);
    function HandleMouse(AEditor: TWinControl; AButton: TBulbMouseButton;
      X, Y: Integer; ADown, ACanSwallow: Boolean): Boolean;
    // Trifft (X, Y) eine gemalte Birne von AEditor - die der Caret-Zeile
    // oder eine Kandidaten-Birne? Dann Datei und Zeile dazu und ihr
    // Rechteck.
    function HitPaintedBulb(AEditorWnd: HWND; AEditor: TWinControl;
      X, Y: Integer; out AFile: string; out ALine: Integer;
      out ARect: TRect): Boolean;
    procedure OpenPaintedMenu;
    // Birne "immer an" (s. Kopf).
    function LinesStamp(const AFile: string): string;
    function LinesStale(AEditorWnd: HWND; const AFile: string): Boolean;
    procedure SyncLines(AEditorWnd: HWND; AEditor: TWinControl;
      const AFile: string);
    procedure PublishLines;
    procedure PruneLines;
    procedure DropLines(AEditorWnd: HWND; AEditor: TWinControl);
    procedure DropAllLines;
  protected
    procedure Notification(AComponent: TComponent;
      Operation: TOperation); override;
  public
    constructor Create(const AFindingsAt: TBulbFindingsAt;
      const AFileFindings: TBulbFileFindings; AMode: TEditorBulbMode;
      AAlways: Boolean); reintroduce;
    destructor Destroy; override;
  end;

var
  GBulbManager : TFindingBulbManager = nil;
  // Abbild von FSpots fuer den Malpfad: ein flaches Feld statt eines
  // Dictionary-Enumerators je Gutter-Zeile; meist leer oder ein Eintrag.
  // Geschrieben nur von PublishSpots (Hilfsfenster, Abbau).
  GBulbSpots   : TArray<TBulbSpot> = nil;
  // Abbild der Kandidaten je Editor fuer den Malpfad (Birne "immer an");
  // geschrieben nur von PublishLines/DropAllLines (Hilfsfenster, Abbau).
  GBulbLines   : TArray<TBulbLinesView> = nil;

// Fehler der Birne gehen an DebugView (Praefix 'SCA Bulb:') - der
// Diagnose-Kanal des Plugins; eine Meldung im Editor waere hier lauter als
// der Schaden.
procedure BulbLog(const AText: string);
begin
  // noinspection DebugOutput
  OutputDebugString(PChar('SCA Bulb: ' + AText));
end;

// Meldungen werfender Anbieter (Model.Errors) an DebugView, je eine Zeile.
// Eine Stelle fuer Birne (HasAvailableFixes) und Menue (BulbBeforeMenu),
// damit beide im selben Format loggen (Review Woche G04-08).
procedure LogProviderErrors(const AErrors: TArray<string>);
var
  i : Integer;
begin
  for i := 0 to High(AErrors) do
    BulbLog('finding action provider failed - ' + AErrors[i]);
end;

{ ---- Diagnose-Spur (s. Kopf), standardmaessig aus ---- }

var
  GTraceChecked    : Boolean = False;  // Schalter schon einmal geprueft
  GTraceCheckedAt  : UInt64 = 0;       // ... zuletzt um (GetTickCount64)
  GTraceOn         : Boolean = False;  // ... mit diesem Ergebnis
  GTraceSwitchPath : string = '';      // %TEMP%\sca-bulbtrace.on
  GTraceLogPath    : string = '';      // %TEMP%\sca-bulbtrace.log
  GTraceBuf        : TStringBuilder = nil;  // gepufferte Zeilen, ab der ersten Zeile
  GTraceLines      : Integer = 0;      // ... ihre Zahl
  GTraceClock      : TStopwatch;       // Zeitspalte, laeuft ab der ersten Zeile
  GTraceFmt        : TFormatSettings;  // Invariant, ab der ersten Zeile

function TraceSwitchExists: Boolean;
// Die Pfade einmal aus %TEMP%; ohne TEMP keine Spur.
var
  Dir : string;
begin
  if GTraceSwitchPath = '' then
  begin
    Dir := TPath.GetTempPath;
    if Dir = '' then Exit(False);
    Dir := IncludeTrailingPathDelimiter(Dir);
    GTraceSwitchPath := Dir + BULBTRACE_SWITCH;
    GTraceLogPath    := Dir + BULBTRACE_FILE;
  end;
  Result := FileExists(GTraceSwitchPath);
end;

function BulbTraceOn: Boolean;
// Zwischen zwei Pruefungen gilt das letzte Ergebnis. Laeuft die Uhr
// rueckwaerts, wird neu geprueft; die Differenz entsteht erst nach dem
// Vergleich - unter $Q+ liefe sie sonst in eine Ausnahme (wie
// uBulbDecision.ElapsedMs).
var
  NowMs : UInt64;
begin
  NowMs := GetTickCount64;
  if GTraceChecked and (NowMs >= GTraceCheckedAt)
     and (NowMs - GTraceCheckedAt < BULBTRACE_CHECK_MS) then
    Exit(GTraceOn);
  GTraceChecked   := True;
  GTraceCheckedAt := NowMs;
  try
    GTraceOn := TraceSwitchExists;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
    begin
      GTraceOn := False;
      BulbLog('trace switch ' + E.Message);
    end;
  end;
  Result := GTraceOn;
end;

procedure FlushBulbTrace;
// Gepufferte Zeilen gesammelt anhaengen: im Caret-Takt (PollCaret), beim
// Abbau des Managers, spaetestens ab BULBTRACE_MAX_LINES (BulbTrace) und in
// der finalization. Reine Win32-Aufrufe wie NavTrace (uIDEEditorIntegration):
// ein Schreibfehler ist ein Rueckgabewert, die Zeilen sind dann verloren.
// Ohne gepufferte Zeile ein No-op.
var
  Data    : UTF8String;
  Handle  : THandle;
  Written : DWORD;
begin
  if GTraceLines = 0 then Exit;
  try
    Data := UTF8Encode(GTraceBuf.ToString);
    GTraceBuf.Clear;
    GTraceLines := 0;
    Handle := CreateFile(PChar(GTraceLogPath), FILE_APPEND_DATA,
      FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_ALWAYS,
      FILE_ATTRIBUTE_NORMAL, 0);
    if Handle = INVALID_HANDLE_VALUE then Exit;
    WriteFile(Handle, PAnsiChar(Data)^, Length(Data), Written, nil);
    CloseHandle(Handle);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('trace flush ' + E.Message);
  end;
end;

procedure BulbTrace(const AText: string);
// Zeitstempel: Uhrzeit (hh:nn:ss.zzz) und die Stopwatch in ms mit einer
// Nachkommastelle - die Uhrzeit fuer den Abgleich mit dem Erleben, die
// Stopwatch fuer Abstaende unter einer Millisekunde.
var
  Ms : Double;
begin
  if not BulbTraceOn then Exit;
  try
    if not Assigned(GTraceBuf) then
    begin
      GTraceBuf   := TStringBuilder.Create;
      GTraceFmt   := TFormatSettings.Invariant;
      GTraceClock := TStopwatch.StartNew;
    end;
    Ms := 0;
    if TStopwatch.Frequency > 0 then
      Ms := GTraceClock.ElapsedTicks * MSEC_PER_SEC / TStopwatch.Frequency;
    GTraceBuf.Append(FormatDateTime('hh:nn:ss.zzz', Now, GTraceFmt))
      .Append(' ').Append(FormatFloat('0.0', Ms, GTraceFmt))
      .Append(' ').Append(AText).Append(sLineBreak);
    Inc(GTraceLines);
    if GTraceLines >= BULBTRACE_MAX_LINES then
      FlushBulbTrace;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('trace ' + E.Message);
  end;
end;

procedure BulbTraceEditorEvent(const AEvent: string;
  const AEditor: TWinControl);
// Das Handle nur, wenn es schon da ist - die Spur legt keins an.
var
  H : HWND;
begin
  if not BulbTraceOn then Exit;
  try
    H := 0;
    if Assigned(AEditor) and AEditor.HandleAllocated then
      H := AEditor.Handle;
    BulbTrace(Format('evt %s ed=$%.8x', [AEvent, NativeUInt(H)]));
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('trace event ' + E.Message);
  end;
end;

// Spur: Anfang eines UpdateEditor-Laufs. Ohne Schalter nur die Abfrage
// (AProbe.Active = False); mit Schalter alle Werte auf unbekannt und die
// Lage der Birne VOR dem Lauf. Keine Methode: der Manager steht an der
// Methodengrenze (SCA138) - so wenig wie die Helfer darunter.
procedure StartBulbProbe(var AProbe: TBulbProbe; AEditorWnd: HWND;
  ABulbs: TDictionary<HWND, TSCABulbButton>);
var
  B : TSCABulbButton;
begin
  AProbe.Active := BulbTraceOn;
  AProbe.Timed  := AProbe.Active or EditorPerfOn;
  if AProbe.Timed then
  begin
    FillChar(AProbe.Us, SizeOf(AProbe.Us), 0);
    AProbe.FileName := '';
    AProbe.Line     := -1;
    AProbe.Helps    := -1;
    AProbe.Planned  := False;
    AProbe.Start    := EditorPerfStamp;
    AProbe.Lap      := AProbe.Start;
  end;
  if not AProbe.Active then Exit;
  AProbe.Outcome    := boNone;
  AProbe.CaretLine  := PROBE_NONE;
  AProbe.TopLine    := PROBE_NONE;
  AProbe.EditorTop  := PROBE_NONE;
  AProbe.LoopTop    := PROBE_NONE;
  AProbe.EditorLine := PROBE_NONE;
  AProbe.Pitch      := PROBE_NONE;
  AProbe.WholeTop   := PROBE_NONE;
  AProbe.CharPos    := Rect(0, 0, 0, 0);
  AProbe.FirstTop   := PROBE_NONE;
  AProbe.Pick       := Default(TCaretLineTop);
  AProbe.OldTop     := PROBE_NONE;
  AProbe.OldVisible := False;
  if ABulbs.TryGetValue(AEditorWnd, B) then
  begin
    AProbe.OldTop     := B.Top;
    AProbe.OldVisible := B.Visible;
  end;
end;

// Spur: Ende des Abschnitts APhase - die Zeit seit dem letzten Stempel
// kommt zu Us[APhase]. Ohne laufende Spur ein No-op.
procedure ProbeLap(var AProbe: TBulbProbe; APhase: TBulbPhase);
var
  Now_ : Int64;
begin
  if not AProbe.Timed then Exit;
  Now_ := EditorPerfStamp;
  Inc(AProbe.Us[APhase], EditorPerfUs(AProbe.Lap, Now_));
  AProbe.Lap := Now_;
end;

// Spur: die Zeit seit dem letzten Stempel keinem Abschnitt zurechnen (die
// Vergleichswerte der Spur selbst, ProbeEditorState).
procedure ProbeSkip(var AProbe: TBulbProbe);
begin
  if AProbe.Timed then
    AProbe.Lap := EditorPerfStamp;
end;

function ProbeTotalUs(const AProbe: TBulbProbe): Int64;
var
  P : TBulbPhase;
begin
  Result := 0;
  for P := Low(TBulbPhase) to High(TBulbPhase) do
    Inc(Result, AProbe.Us[P]);
end;

// Zeilen im Puffer des Editors - nur fuer Einzelzeilen des Laufzeit-Logs
// (ueber der Schwelle), nie im Normalbetrieb.
function BufferLinesOf(AEditor: TWinControl): Integer;
var
  Svc  : INTACodeEditorServices;
  View : IOTAEditView;
begin
  Result := -1;
  try
    if Assigned(AEditor)
       and Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then
    begin
      View := Svc.GetViewForEditor(AEditor);
      if Assigned(View) and Assigned(View.Buffer) then
        Result := View.Buffer.GetLinesInBuffer;
    end;
  except
    on EAbort do raise;
    on Exception do
      Result := -1;
  end;
end;

// Laufzeit-Log (uEditorPerfLog): ein UpdateEditor-Lauf als 'bulb.update'
// und seine teuren Abschnitte als eigene Arten - die Planung bei den
// Anbietern ('bulb.plan', nur wenn sie lief), das Lesen der Compiler-
// Meldungen ('bulb.dcc') und das Versetzen der Birne ('bulb.place', nur
// wenn sie wanderte). Eine wechselnde Caret-Zeile zaehlt als 'caret'.
procedure ReportBulbPerf(const AProbe: TBulbProbe; AEditor: TWinControl;
  var ALastLine: Integer);
var
  E : TPerfEvent;
begin
  E := PerfEvent('bulb.update', ProbeTotalUs(AProbe));
  E.FileName := AProbe.FileName;
  E.Line     := AProbe.Line;
  E.Helps    := AProbe.Helps;
  if AProbe.Planned then
    E.Cache := 'miss'
  else
    E.Cache := 'hit';
  if E.Us >= EditorPerfThresholdUs then
    E.Lines := BufferLinesOf(AEditor);
  EditorPerfEvent(E);
  if AProbe.Line <> ALastLine then
  begin
    E.Kind := 'caret';
    EditorPerfEvent(E);
    ALastLine := AProbe.Line;
  end;
  if AProbe.Planned then
  begin
    E.Kind := 'bulb.plan';
    E.Us   := AProbe.Us[bpProv];
    EditorPerfEvent(E);
  end;
  if AProbe.Us[bpDcc] > 0 then
    EditorPerfEventUs('bulb.dcc', AProbe.Us[bpDcc]);
  if AProbe.Us[bpPlace] > 0 then
    EditorPerfEventUs('bulb.place', AProbe.Us[bpPlace]);
end;

// Spur: Vergleichswerte aus dem Editorzustand, NACHDEM FindCaretRect fuer
// die Birne gelesen hat - TopLine, EditorRect.Top und die Oberkante der
// Caret-Zeile nach der alten Suche (vor 20a7e671): LineState[V] fuer V =
// TopLine bis BottomLine, hoechstens MAX_VISIBLE_SCAN Schritte. Nur bei
// laufender Spur; die Birne benutzt keinen dieser Werte, und ein Fehler
// kostet nur die Werte.
procedure ProbeEditorState(var AProbe: TBulbProbe;
  const AState: INTACodeEditorState; ACaretLine: Integer);
var
  V, Last : Integer;
  LS      : INTACodeEditorLineState;
begin
  try
    AProbe.CaretLine := ACaretLine;
    AProbe.TopLine   := AState.TopLine;
    AProbe.EditorTop := AState.EditorRect.Top;
    Last := AState.BottomLine;
    if Last - AProbe.TopLine > MAX_VISIBLE_SCAN then
      Last := AProbe.TopLine + MAX_VISIBLE_SCAN;
    for V := AProbe.TopLine to Last do
    begin
      LS := AState.LineState[V];
      if Assigned(LS) and (LS.LogicalLineNum = ACaretLine) then
      begin
        AProbe.LoopTop := LS.WholeRect.Top;
        Break;
      end;
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('trace probe ' + E.Message);
  end;
end;

// Rechteck der Caret-Zeile aus ihrem Zeilenzustand ALS (s. FindCaretRect):
// Hoehe = Zeilenabstand aus WholeRect, ersatzweise CharHeight; die
// Oberkante bestimmt PickCaretLineTop (uEditorBulbGeometry) aus WholeRect,
// GetCharacterPosPx(LeftColumn, EditorLineNum) fuer die Caret-Zeile und
// GetCharacterPosPx(LeftColumn, TopLine) fuer die oberste sichtbare Zeile.
// Bei laufender Spur notiert es, was es gelesen und gewaehlt hat.
function CaretLineRect(const AState: INTACodeEditorState;
  const ALS: INTACodeEditorLineState; var AProbe: TBulbProbe): TRect;
var
  Whole   : TRect;
  Pitch   : Integer;
  EdLine  : Integer;
  Col     : Integer;
  CharPos : TRect;
  First   : TRect;
  Pick    : TCaretLineTop;
begin
  Whole := ALS.WholeRect;
  Pitch := Whole.Bottom - Whole.Top;
  if Pitch <= 0 then
    Pitch := AState.CharHeight;
  EdLine  := ALS.EditorLineNum;
  Col     := AState.LeftColumn;
  CharPos := AState.GetCharacterPosPx(Col, EdLine);
  First   := AState.GetCharacterPosPx(Col, AState.TopLine);
  Pick    := PickCaretLineTop(Whole.Top, CharPos, First, Pitch);
  Result  := Rect(Whole.Left, Pick.Top, Whole.Right, Pick.Top + Pitch);
  if not AProbe.Active then Exit;
  AProbe.EditorLine := EdLine;
  AProbe.Pitch      := Pitch;
  AProbe.WholeTop   := Whole.Top;
  AProbe.CharPos    := CharPos;
  AProbe.FirstTop   := First.Top;
  AProbe.Pick       := Pick;
end;

// Spur: Text eines Werts, '-' fuer unbekannt (PROBE_NONE).
function ProbeText(AValue: Integer): string;
begin
  if AValue = PROBE_NONE then
    Result := '-'
  else
    Result := IntToStr(AValue);
end;

// Spur: was es nur mit dem Zeilenzustand der Caret-Zeile gibt - darunter
// die Oberkante der obersten Zeile (first), die verschobenen Zeilen (rows),
// der Rechenwert calc = (EditorLineNum - TopLine) * Pitch, der nur geloggt
// und nie benutzt wird, und das ganze Zeichenrechteck (crect).
function ProbeLineText(const AProbe: TBulbProbe): string;
const
  SOURCE_NAMES : array[TCaretLineTopSource] of string = ('linestate', 'charpos');
var
  Calc : string;
begin
  if AProbe.EditorLine = PROBE_NONE then
    Exit('edline=- pitch=- whole=- cpos=- first=- rows=- calc=- src=- crect=-');
  Calc := '-';
  if AProbe.TopLine <> PROBE_NONE then
    Calc := IntToStr((Int64(AProbe.EditorLine) - AProbe.TopLine) * AProbe.Pitch);
  Result := Format('edline=%d pitch=%d whole=%d cpos=%d first=%d rows=%d '
    + 'calc=%s src=%s crect=%d,%d,%d,%d', [AProbe.EditorLine, AProbe.Pitch,
    AProbe.WholeTop, AProbe.CharPos.Top, AProbe.FirstTop, AProbe.Pick.Rows,
    Calc, SOURCE_NAMES[AProbe.Pick.Source], AProbe.CharPos.Left,
    AProbe.CharPos.Top, AProbe.CharPos.Right, AProbe.CharPos.Bottom]);
end;

// Spur: wo Windows den Caret dieses Threads sieht (GetGUIThreadInfo) - in
// Client-Koordinaten von hwndCaret; caretwnd=ed heisst, er gehoert dem
// Editor AEditorWnd.
function GuiCaretText(AEditorWnd: HWND): string;
var
  Info : TGUIThreadInfo;
  Wnd  : string;
begin
  Info := Default(TGUIThreadInfo);
  Info.cbSize := SizeOf(Info);
  if not GetGUIThreadInfo(GetCurrentThreadId, Info) or (Info.hwndCaret = 0) then
    Exit('caret=- caretwnd=none');
  if Info.hwndCaret = AEditorWnd then
    Wnd := 'ed'
  else
    Wnd := Format('$%.8x', [NativeUInt(Info.hwndCaret)]);
  Result := Format('caret=%d caretwnd=%s', [Info.rcCaret.Top, Wnd]);
end;

// Spur: die eine Zeile eines UpdateEditor-Laufs - ProcessPending ruft sie
// danach, nur bei laufender Spur. Werte aus AProbe, dazu die echte
// Caret-Lage und die Birne nach dem Lauf; etop = EditorRect.Top.
procedure TraceBulbRun(const AProbe: TBulbProbe; AEditorWnd: HWND;
  ABulbs: TDictionary<HWND, TSCABulbButton>);
const
  OUTCOME_NAMES : array[TBulbOutcome] of string = ('none', 'no-editor',
    'no-caret', 'line-hidden', 'no-help', 'no-bounds', 'shown', 'error');
  YES_NO : array[Boolean] of string = ('no', 'yes');
var
  B      : TSCABulbButton;
  NewTop : Integer;
  NewVis : Boolean;
begin
  try
    NewTop := PROBE_NONE;
    NewVis := False;
    if ABulbs.TryGetValue(AEditorWnd, B) then
    begin
      NewTop := B.Top;
      NewVis := B.Visible;
    end;
    BulbTrace(Format('upd ed=$%.8x line=%s top=%s %s loop=%s %s '
      + 'bulb=%s->%s vis=%s->%s exit=%s etop=%s us=%d caret=%d rect=%d '
      + 'find=%d dcc=%d prov=%d place=%d', [NativeUInt(AEditorWnd),
      ProbeText(AProbe.CaretLine), ProbeText(AProbe.TopLine),
      ProbeLineText(AProbe), ProbeText(AProbe.LoopTop),
      GuiCaretText(AEditorWnd), ProbeText(AProbe.OldTop), ProbeText(NewTop),
      YES_NO[AProbe.OldVisible], YES_NO[NewVis], OUTCOME_NAMES[AProbe.Outcome],
      ProbeText(AProbe.EditorTop),
      AProbe.Us[bpCaret] + AProbe.Us[bpRect] + AProbe.Us[bpFind]
        + AProbe.Us[bpDcc] + AProbe.Us[bpProv] + AProbe.Us[bpPlace],
      AProbe.Us[bpCaret], AProbe.Us[bpRect], AProbe.Us[bpFind],
      AProbe.Us[bpDcc], AProbe.Us[bpProv], AProbe.Us[bpPlace]]));
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('trace run ' + E.Message);
  end;
end;

{ ---- Gemalte Birne: Helfer ohne Manager-Zustand (s. Kopf) ---- }

// GBulbSpots neu aus ASpots - nach jeder Aenderung, vor dem Neumalen.
procedure PublishSpots(ASpots: TDictionary<HWND, TBulbSpot>);
begin
  if Assigned(ASpots) then
    GBulbSpots := ASpots.Values.ToArray
  else
    GBulbSpots := nil;
end;

// True, wenn ASpots fuer AEditorWnd genau diese Birne gemerkt hat.
function SpotIsAt(ASpots: TDictionary<HWND, TBulbSpot>; AEditorWnd: HWND;
  AEditor: TWinControl; const AFile: string; ALine: Integer): Boolean;
var
  S : TBulbSpot;
begin
  Result := ASpots.TryGetValue(AEditorWnd, S) and (S.Editor = AEditor)
    and (S.Line = ALine) and SameText(S.FileName, AFile);
end;

// Die Zeile ALine von AEditor neu malen lassen - aus dem Hilfsfenster oder
// dem Abbau, nie aus dem Malpfad. Ein Fehler kostet nur das Neumalen.
procedure InvalidateBulbLine(AEditor: TWinControl; ALine: Integer);
var
  Svc : INTACodeEditorServices;
begin
  if not Assigned(AEditor) or (ALine < 1) then Exit;
  try
    if Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then
      Svc.InvalidateEditorLogicalLine(AEditor, ALine);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('invalidate ' + E.Message);
  end;
end;

// Eingabe der Geometrie fuer eine Zeile ab ATop, AHeight hoch, Code ab
// ACodeLeft - Kante und Abstand nach der DPI des Editors. GutterLeft 0
// wie im Fensterweg (UpdateEditor).
function BulbInputFor(AEditor: TWinControl; ATop, AHeight,
  ACodeLeft: Integer): TEditorBulbInput;
var
  PPI : Integer;
begin
  PPI := AEditor.CurrentPPI;
  Result.LineTop      := ATop;
  Result.LineHeight   := AHeight;
  Result.GutterLeft   := 0;
  Result.GutterRight  := ACodeLeft;
  Result.ClientHeight := AEditor.ClientHeight;
  Result.BulbSize     := ScaleBulbSize(BULB_SIZE_96, PPI);
  Result.Gap          := ScaleBulbValue(BULB_GAP_96, PPI);
end;

// Rechteck der gemalten Birne auf der logischen Zeile ALine von AEditor,
// frisch aus dem Editorzustand (fuer den Klick-Treffer): Lage der Zeile wie
// im Fensterweg (CaretLineRect - nach einem Blit-Scroll kann WholeRect noch
// die alte Hoehe nennen), Code-Kante aus CodeLeftEdge. False, wenn die
// Zeile nicht sichtbar ist.
function PaintedBulbRect(AEditor: TWinControl; ALine: Integer;
  out ARect: TRect): Boolean;
var
  Svc   : INTACodeEditorServices;
  State : INTACodeEditorState;
  LS    : INTACodeEditorLineState;
  LineR : TRect;
  Probe : TBulbProbe;
begin
  Result := False;
  ARect := Rect(0, 0, 0, 0);
  if not Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then Exit;
  State := Svc.GetEditorState(AEditor);
  if not Assigned(State) then Exit;
  State.Refresh;   // malt nicht (s. FindCaretRect)
  if not State.IsLogicalLineVisible(ALine) then Exit;
  LS := State.LogicalLineState[ALine];
  if not Assigned(LS) or (LS.LogicalLineNum <> ALine) then Exit;
  Probe.Active := False;   // keine Spur fuer den Klick
  LineR := CaretLineRect(State, LS, Probe);
  Result := BulbPaintBounds(BulbInputFor(AEditor, LineR.Top,
    LineR.Bottom - LineR.Top, State.CodeLeftEdge), ARect);
end;

// Die Birne in ARect auf ACanvas - Form der Fenster-Birne (DrawBulbGlyph),
// gefuellt mit AColor (E1: Farbe der Schwere, sonst gelb); Stift und
// Pinsel danach wie vorher (der Editor malt mit derselben Leinwand weiter).
procedure DrawPaintedBulb(ACanvas: TCanvas; const ARect: TRect;
  AColor: TColor);
var
  PenColor   : TColor;
  PenWidth   : Integer;
  PenStyle   : TPenStyle;
  BrushColor : TColor;
  BrushStyle : TBrushStyle;
begin
  PenColor   := ACanvas.Pen.Color;
  PenWidth   := ACanvas.Pen.Width;
  PenStyle   := ACanvas.Pen.Style;
  BrushColor := ACanvas.Brush.Color;
  BrushStyle := ACanvas.Brush.Style;
  try
    ACanvas.Pen.Style := psSolid;
    DrawBulbGlyph(ACanvas, ARect.Left, ARect.Top, ARect.Right - ARect.Left,
      AColor, CLR_OUTLINE_DEFAULT);
  finally
    ACanvas.Pen.Color   := PenColor;
    ACanvas.Pen.Width   := PenWidth;
    ACanvas.Pen.Style   := PenStyle;
    ACanvas.Brush.Color := BrushColor;
    ACanvas.Brush.Style := BrushStyle;
  end;
end;

// Taste ohne Vcl.Controls fuer uEditorBulbGeometry.
function BulbButtonOf(AButton: TMouseButton): TBulbMouseButton;
begin
  case AButton of
    mbLeft  : Result := bmbLeft;
    mbRight : Result := bmbRight;
  else
    Result := bmbOther;
  end;
end;

// Fuellfarbe der Birne fuer ASeverity im eingestellten Schema (E1).
function BulbColorOf(ASeverity: TFindingSeverity): TColor;
begin
  Result := BulbFillColor(ASeverity, GCachedEditorScheme, GCachedEditorBgDark,
    CLR_BULB_DEFAULT);
end;

// Die Vorab-Fragen der Anbieter-Registry (uFindingActions) fuer
// uBulbLineMap.
function RegistryFindingProbe: TBulbFindingProbe;
begin
  Result :=
    function(const AFinding: TLeakFinding): Boolean
    begin
      Result := TFindingActions.MayHaveFindingHelp(AFinding);
    end;
end;

function RegistryNumberProbe: TBulbNumberProbe;
begin
  Result :=
    function(const ANumber: string): Boolean
    begin
      Result := TFindingActions.MayHaveCompilerHelp(ANumber);
    end;
end;

// Die Zeilen ALines von AEditor neu malen lassen - mehr als
// INVALIDATE_LINES_MAX: den ganzen Editor. Aus dem Hilfsfenster oder dem
// Abbau, nie aus dem Malpfad; ein Fehler kostet nur das Neumalen.
procedure InvalidateBulbLines(AEditor: TWinControl;
  const ALines: TArray<Integer>);
var
  Svc : INTACodeEditorServices;
  L   : Integer;
begin
  if not Assigned(AEditor) or (Length(ALines) = 0) then Exit;
  if Length(ALines) <= INVALIDATE_LINES_MAX then
  begin
    for L in ALines do
      InvalidateBulbLine(AEditor, L);
    Exit;
  end;
  try
    if Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then
      Svc.InvalidateEditor(AEditor);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('invalidate editor ' + E.Message);
  end;
end;

// Trifft (X, Y) die Birne einer der Zeilen von AMap in AEditor? Erst die
// Spalte (billig: links vor der Code-Kante, so breit wie Birne und
// Abstand), dann je sichtbarer Kandidaten-Zeile das Rechteck wie beim
// Malen. Nur bei einem Klick in diese Spalte laeuft die Schleife.
function HitLinesBulb(AEditor: TWinControl; AMap: TBulbLineMap; X, Y: Integer;
  out ALine: Integer; out ARect: TRect): Boolean;
var
  Svc      : INTACodeEditorServices;
  State    : INTACodeEditorState;
  LS       : INTACodeEditorLineState;
  CodeLeft : Integer;
  Lo       : Integer;
  L        : Integer;
  LineR    : TRect;
  Probe    : TBulbProbe;
begin
  Result := False;
  ALine  := -1;
  ARect  := Rect(0, 0, 0, 0);
  if not Assigned(AMap) or (AMap.Count = 0) then Exit;
  if not Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then Exit;
  State := Svc.GetEditorState(AEditor);
  if not Assigned(State) then Exit;
  State.Refresh;   // malt nicht (s. FindCaretRect)
  CodeLeft := State.CodeLeftEdge;
  Lo := CodeLeft - ScaleBulbValue(BULB_GAP_96, AEditor.CurrentPPI)
    - ScaleBulbSize(BULB_SIZE_96, AEditor.CurrentPPI);
  if Lo < 0 then Lo := 0;
  if (X < Lo) or (X >= CodeLeft) then Exit;
  Probe.Active := False;   // keine Spur fuer den Klick
  for L in AMap.Lines do
  begin
    if not State.IsLogicalLineVisible(L) then Continue;
    LS := State.LogicalLineState[L];
    if not Assigned(LS) or (LS.LogicalLineNum <> L) then Continue;
    LineR := CaretLineRect(State, LS, Probe);
    if BulbPaintBounds(BulbInputFor(AEditor, LineR.Top,
         LineR.Bottom - LineR.Top, CodeLeft), ARect)
       and BulbHit(ARect, X, Y) then
    begin
      ALine := L;
      Exit(True);
    end;
  end;
end;

{ TBulbFileLines }

constructor TBulbFileLines.Create(const AFileName, AStamp: string;
  AMap: TBulbLineMap);
begin
  inherited Create;
  FileName := AFileName;
  Stamp    := AStamp;
  Map      := AMap;
end;

destructor TBulbFileLines.Destroy;
begin
  Map.Free;
  inherited Destroy;
end;

// Abbau: der Malpfad sieht ab sofort keine Birne mehr; jede gemerkte Zeile
// neu malen lassen, solange ihr Editor lebt. Einzeln geschuetzt - im Abbau
// der IDE kann ein Editor schon halb zerlegt sein. Keine Methode: der
// Manager steht an der Methodengrenze (SCA138).
procedure RetireSpotsOnTeardown(AManager: TFindingBulbManager);
var
  Pair : TPair<HWND, TBulbSpot>;
begin
  GBulbSpots := nil;
  if not Assigned(AManager.FSpots) then Exit;
  for Pair in AManager.FSpots.ToArray do
  try
    InvalidateBulbLine(AManager.EditorOf(Pair.Key), Pair.Value.Line);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('Destroy: spot ' + E.Message);
  end;
  AManager.FSpots.Clear;
end;

{ TFindingBulbManager }

constructor TFindingBulbManager.Create(const AFindingsAt: TBulbFindingsAt;
  const AFileFindings: TBulbFileFindings; AMode: TEditorBulbMode;
  AAlways: Boolean);
begin
  inherited Create(nil);
  FFindingsAt   := AFindingsAt;
  FFileFindings := AFileFindings;
  FMode         := AMode;
  // Immer an nur im Malmodus und nur mit Fundquelle je Datei (s. Kopf).
  FAlways       := AAlways and (AMode = ebmPaint) and Assigned(AFileFindings);
  FFileLines    := TDictionary<string, TBulbFileLines>.Create;
  FEditorFiles  := TDictionary<HWND, string>.Create;
  FCaretSev     := TDictionary<HWND, TFindingSeverity>.Create;
  FSpots      := TDictionary<HWND, TBulbSpot>.Create;
  FEditors    := TDictionary<HWND, TWinControl>.Create;
  FBulbs      := TDictionary<HWND, TSCABulbButton>.Create;
  FDecisions  := TDictionary<HWND, TBulbDecision>.Create;
  FPending    := TList<HWND>.Create;
  FDoomed     := TList<TDoomedBulb>.Create;
  FMenu       := TPopupMenu.Create(nil);
  FWnd := AllocateHWnd(WndProc);
  SetTimer(FWnd, TIMER_CARET, CARET_POLL_MS, nil);
end;

destructor TFindingBulbManager.Destroy;
var
  Bulbs : TArray<TSCABulbButton>;
  B     : TSCABulbButton;
  D     : TDoomedBulb;
begin
  FDestroying := True;
  // 1) keine Nachrichten und Timer mehr
  if FWnd <> 0 then
  begin
    KillTimer(FWnd, TIMER_CARET);
    DeallocateHWnd(FWnd);
    FWnd := 0;
  end;
  // 1b) gemalte Birnen: der Malpfad sieht ab hier keine mehr; ihre Zeilen
  //     neu malen lassen, solange die Editoren noch da sind.
  RetireSpotsOnTeardown(Self);
  // 1c) Kandidaten-Birnen ebenso (DropAllLines: Abbild weg, Zeilen neu
  //     malen lassen, Kandidaten frei).
  try
    DropAllLines;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('Destroy: lines ' + E.Message);
  end;
  // 2) Birnen frei, solange das Paket noch geladen ist - auch die
  //    vorgemerkten eines umgezogenen Editors. Jede einzeln geschuetzt:
  //    wirft das Freigeben einer Birne (ihr Editorfenster ist im Abbau
  //    der IDE schon halb zerlegt), muessen die uebrigen trotzdem frei
  //    werden - ihre VMT liegt in diesem Paket.
  Bulbs := FBulbs.Values.ToArray;
  for D in FDoomed do
    Bulbs := Bulbs + [D.Bulb];
  for B in Bulbs do
  try
    B.Free;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('Destroy: bulb ' + E.Message);
  end;
  // Die Editoren meldet TComponent.Destroy (inherited) ueber FFreeNotifies
  // ab - genau die lebenden. Eine eigene Schleife ueber FEditors riefe
  // RemoveFreeNotification auf einem Eintrag, der verwaist sein kann
  // (Review reDelphiX nach Bereichen 2026-10-10, Minor 21).
  FActions := nil;
  FreeAndNil(FMenu);
  FreeAndNil(FPending);
  FreeAndNil(FDoomed);
  FreeAndNil(FDecisions);
  FreeAndNil(FBulbs);
  FreeAndNil(FEditors);
  FreeAndNil(FSpots);
  FreeAndNil(FCaretSev);
  FreeAndNil(FEditorFiles);
  FreeAndNil(FFileLines);   // DropAllLines hat die Eintraege freigegeben
  FFindingsAt := nil;
  FFileFindings := nil;
  // Spur: was noch gepuffert ist, jetzt anhaengen - der Takt laeuft nicht
  // mehr.
  FlushBulbTrace;
  inherited Destroy;
end;

// Vorgemerkte Eintraege (FDoomed) zu AComponent streichen - die Birne
// selbst oder ihr Editor (Parent); nur Zeigervergleich, nichts wird
// angefasst. Keine Methode: der Manager steht an der Methodengrenze
// (SCA138).
procedure ForgetDoomedOf(ADoomed: TList<TDoomedBulb>; AComponent: TComponent);
var
  i : Integer;
begin
  if not Assigned(ADoomed) then Exit;
  for i := ADoomed.Count - 1 downto 0 do
    if (ADoomed[i].Bulb = AComponent) or (ADoomed[i].Parent = AComponent) then
      ADoomed.Delete(i);
end;

procedure TFindingBulbManager.Notification(AComponent: TComponent;
  Operation: TOperation);
var
  Pair : TPair<HWND, TSCABulbButton>;
  Ed   : TPair<HWND, TWinControl>;
  Keys : TArray<HWND>;
  Key  : HWND;
begin
  inherited;
  if (Operation <> opRemove) or FDestroying or not Assigned(FBulbs) then Exit;
  // Eine Birne geht (meist mit ihrem Editor): Eintrag vergessen
  Keys := nil;
  for Pair in FBulbs do
    if Pair.Value = AComponent then
      Keys := Keys + [Pair.Key];
  for Key in Keys do
    FBulbs.Remove(Key);
  // ... auch eine vorgemerkte: ihre eigene Abmeldung (Bulb) oder die ihres
  // Editors (Parent), der sie als Kind schon mitgenommen hat.
  ForgetDoomedOf(FDoomed, AComponent);
  // Ein Editor geht: alles zu ihm vergessen (die Birne als Kind stirbt
  // mit) - unter JEDEM Handle, unter dem er stand (Minor 21).
  Keys := nil;
  for Ed in FEditors do
    if Ed.Value = AComponent then
      Keys := Keys + [Ed.Key];
  for Key in Keys do
    ForgetKey(Key);
end;

procedure TFindingBulbManager.ForgetKey(AKey: HWND);
begin
  FBulbs.Remove(AKey);
  FEditors.Remove(AKey);
  FDecisions.Remove(AKey);
  FPending.Remove(AKey);
  // Gemalte Birne: ohne Neumalen - der Editor geht oder lebt unter einem
  // neuen Handle weiter (das malt ohnehin neu).
  if FSpots.ContainsKey(AKey) then
    DropSpot(AKey, nil);
  FCaretSev.Remove(AKey);
  if FEditorFiles.ContainsKey(AKey) then
    DropLines(AKey, nil);
  if FPressWnd = AKey then FPressWnd := 0;
  if FMenuWnd = AKey then FMenuWnd := 0;
end;

procedure TFindingBulbManager.RetireBulb(AKey: HWND);
var
  B : TSCABulbButton;
  D : TDoomedBulb;
begin
  // Nur vormerken - Schedule ruft dies aus dem Paint-Rueckruf, und dort
  // darf kein Visible gesetzt werden (REGELN im Kopf). Der Parent wird
  // JETZT notiert, solange die Birne sicher lebt (s. FDoomed).
  if FBulbs.TryGetValue(AKey, B) then
  begin
    D.Bulb := B;
    D.Parent := B.Parent;
    FDoomed.Add(D);
    if not FPosted then
      FPosted := PostMessage(FWnd, WM_SCA_BULB_UPDATE, 0, 0);
  end;
  ForgetKey(AKey);
end;

// Handles in AEditors, deren Eintrag nicht mehr zu AEditor/AHandle passt:
// ein neues Fensterhandle desselben Editors (Theme-Wechsel, An-/Abdocken)
// oder ein wiederverwendetes Handle eines anderen Editors (Review reDelphiX
// nach Bereichen 2026-10-10, Minor 21) - sonst bliebe eine verwaiste Birne
// stehen.
function StaleEditorKeys(AEditors: TDictionary<HWND, TWinControl>;
  const AEditor: TWinControl; AHandle: HWND): TArray<HWND>;
var
  Ed : TPair<HWND, TWinControl>;
begin
  Result := nil;
  for Ed in AEditors do
    if ((Ed.Value = AEditor) and (Ed.Key <> AHandle))
       or ((Ed.Key = AHandle) and (Ed.Value <> AEditor)) then
      Result := Result + [Ed.Key];
end;

{ ---- Ereignisse aus dem Editor: nur vormerken ---- }

procedure TFindingBulbManager.Schedule(const AEditor: TWinControl);
var
  H   : HWND;
  Key : HWND;
begin
  if FDestroying or (FWnd = 0) or not Assigned(AEditor) then Exit;
  // Ohne Anbieter gibt es keine Hilfe (Monolith: nie) - kein Vormerken,
  // keine Runde je Paint (Review 2026-10-14). Sichtbare Birnen blendet
  // der Takt aus.
  if TFindingActions.ProviderCount = 0 then Exit;
  try
    if not AEditor.HandleAllocated then Exit;
    H := AEditor.Handle;
    // Der alte Eintrag eines umgezogenen Editors samt Birne zieht um bzw.
    // raeumt (StaleEditorKeys).
    for Key in StaleEditorKeys(FEditors, AEditor, H) do
      RetireBulb(Key);
    if not FEditors.ContainsKey(H) then
    begin
      FEditors.Add(H, AEditor);
      AEditor.FreeNotification(Self);
    end;
    if not FPending.Contains(H) then
      FPending.Add(H);
    if not FPosted then
      FPosted := PostMessage(FWnd, WM_SCA_BULB_UPDATE, 0, 0);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // Schedule laeuft im Editor-Rueckruf: ein Fehler beim Vormerken kostet
    // nur diese Aktualisierung, nie das Zeichnen des Editors.
    on E: Exception do
      BulbLog('Schedule ' + E.Message);
  end;
end;

{ ---- Hilfsfenster: hier, nicht im Editor-Rueckruf, wird bewegt ---- }

procedure TFindingBulbManager.WndProc(var Msg: TMessage);
begin
  try
    if Msg.Msg = WM_SCA_BULB_UPDATE then
    begin
      FPosted := False;
      ProcessPending;
      Msg.Result := 0;
      Exit;
    end;
    if Msg.Msg = WM_SCA_BULB_MENU then
    begin
      OpenPaintedMenu;
      Msg.Result := 0;
      Exit;
    end;
    if (Msg.Msg = WM_TIMER) and (Msg.WParam = TIMER_CARET) then
    begin
      PollCaret;
      Msg.Result := 0;
      Exit;
    end;
  except
    // Ein erschoepfter Stapel (tiefer Parse im Anbieter) und ein Abbruch
    // gehen weiter zu Application.HandleException - lieber ein sichtbarer
    // Fehler als eine IDE, die ohne Schutzseite weiterlaeuft (uCrashDiag).
    on EStackExhausted do raise;
    on EAbort do raise;
    // Sonst kostet ein Fehler nur diese Birnen-Runde.
    on E: Exception do
      BulbLog('WndProc ' + E.Message);
  end;
  Msg.Result := DefWindowProc(FWnd, Msg.Msg, Msg.WParam, Msg.LParam);
end;

procedure TFindingBulbManager.ProcessPending;
var
  Items : TArray<HWND>;
  H     : HWND;
  B     : TSCABulbButton;
begin
  if FDestroying then Exit;
  // Vorgemerkte Birnen umgezogener Editoren: hier, aus der
  // Nachrichtenschleife, ausblenden und freigeben. Nur Eintraege, deren
  // Editor noch nicht abgemeldet ist (Notification raeumt die anderen).
  while FDoomed.Count > 0 do
  begin
    B := FDoomed[FDoomed.Count - 1].Bulb;
    FDoomed.Delete(FDoomed.Count - 1);
    B.Visible := False;
    B.Free;
  end;
  Items := FPending.ToArray;
  FPending.Clear;
  for H in Items do
  begin
    UpdateEditor(H);
    // Spur: je Lauf eine Zeile (s. Kopf); ohne Schalter nichts.
    if FProbe.Active then
      TraceBulbRun(FProbe, H, FBulbs);
    if FProbe.Timed and EditorPerfOn then
      ReportBulbPerf(FProbe, EditorOf(H), FPerfLastLine);
  end;
end;

// Tastatur bewegt den Caret ohne Paint-Ereignis, und ein neuer Scan
// aendert die Funde ohne Caret-Bewegung: oberen Editor nachfuehren, wenn
// die Entscheidung es verlangt (TBulbDecision.NeedsRevisit).
procedure TFindingBulbManager.PollCaret;
var
  Svc      : INTACodeEditorServices;
  Ed       : TWinControl;
  FileName : string;
  Line     : Integer;
  D        : TBulbDecision;
begin
  if FDestroying then Exit;
  // Spur: gepufferte Zeilen im Takt anhaengen (ohne Zeilen ein No-op).
  FlushBulbTrace;
  EditorPerfTick;   // Laufzeit-Log: Zusammenfassung alle 5 s, aus = No-op
  try
    // Ohne Anbieter gibt es keine Hilfe (Monolith: nie), bei inaktiver IDE
    // bewegt sich kein Caret - dann keine Runde je Sekunde (Review
    // reDelphiX nach Bereichen 2026-10-10, Minor 22). Sichtbare Birnen
    // gehen einmal aus.
    if TFindingActions.ProviderCount = 0 then
    begin
      HideAllBulbs;
      Exit;
    end;
    if not Application.Active then Exit;
    if not Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then Exit;
    Ed := Svc.GetTopEditor;
    if not Assigned(Ed) or not Ed.HandleAllocated then Exit;
    if not CaretOf(Ed, FileName, Line) then
    begin
      Schedule(Ed);   // die Birne einer verlassenen Zeile muss weg
      Exit;
    end;
    if not FDecisions.TryGetValue(Ed.Handle, D) then
      D.Reset;
    if D.NeedsRevisit(FileName, Line, GetTickCount64) then
      Schedule(Ed)
    // Birne "immer an": ein Scan oder Compilieren ohne Malrunde - die
    // Kandidaten des oberen Editors nachziehen (nur ein Stempelvergleich).
    else if FAlways and LinesStale(Ed.Handle, FileName) then
      Schedule(Ed);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // Ein Fehler beim Nachfuehren kostet nur diesen Takt.
    on E: Exception do
      BulbLog('PollCaret ' + E.Message);
  end;
end;

function TFindingBulbManager.EditorOf(AEditorWnd: HWND): TWinControl;
begin
  Result := nil;
  if not FEditors.TryGetValue(AEditorWnd, Result) then Exit;
  // Vor jeder Benutzung: lebt das Fenster noch, und ist es noch DIESES
  // Steuerelement?
  if not IsWindow(AEditorWnd) or (FindControl(AEditorWnd) <> Result) then
    Result := nil;
end;

function TFindingBulbManager.CaretOf(AEditor: TWinControl; out AFile: string;
  out ALine: Integer): Boolean;
// Die Ansicht DIESES Editors (nicht TopView: die Birne haengt an jedem
// Editor, auch in der geteilten Ansicht); Datei und Zeile daraus liest
// dieselbe Funktion wie das Kontextmenue.
var
  Svc : INTACodeEditorServices;
begin
  AFile  := '';
  ALine  := -1;
  Result := False;
  if not Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then Exit;
  Result := TIDEEditor.ViewFileAndLine(Svc.GetViewForEditor(AEditor), AFile,
    ALine);
end;

// Fingerabdruck der Funde einer Zeile: aendert ein neuer Scan sie, wird
// die Anbieter-Antwort neu eingeholt. Je Fund die Identitaet, mit der auch
// das Menue Doppelte erkennt (FindingIdentityKey).
function FindingsSignature(const AFound: TArray<TLeakFinding>): string;
var
  F  : TLeakFinding;
  SB : TStringBuilder;
begin
  SB := TStringBuilder.Create;
  try
    for F in AFound do
      if Assigned(F) then
        SB.Append(FindingIdentityKey(F)).Append(SIG_SEP);
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

// Fingerabdruck der Compiler-Meldungen einer Zeile (zu FindingsSignature):
// Nummer, Zeile und ob veraltet - aendert sich einer, fragt die Birne neu.
function DccSignature(const AMsgs: TArray<TCompilerMessageRef>): string;
var
  M : TCompilerMessageRef;
begin
  Result := '';
  for M in AMsgs do
    Result := Result + 'dcc:' + M.Number + ':' + IntToStr(M.Line) + ':'
      + BoolToStr(M.Stale, True) + SIG_SEP;
end;

function TFindingBulbManager.WantsBulb(AEditorWnd: HWND; const AFile: string;
  ALine: Integer; const ALineText: string): Boolean;
// Treiber der Entscheidung (uBulbDecision): liefert Uhr, Funde und die
// Antwort der Anbieter; die Regeln stehen dort.
var
  D        : TBulbDecision;
  NowMs    : UInt64;
  Found    : TArray<TLeakFinding>;
  Dcc      : TArray<TCompilerMessageRef>;
  FoundNow : Boolean;
begin
  NowMs := GetTickCount64;
  if not FDecisions.TryGetValue(AEditorWnd, D) then
    D.Reset;
  Found    := nil;
  Dcc      := nil;
  FoundNow := False;
  ProbeLap(FProbe, bpRect);
  if D.WantsFindings(AFile, ALine, NowMs) then
  begin
    FoundNow := True;
    if Assigned(FFindingsAt) then
      Found := FFindingsAt(AFile, ALine);
    ProbeLap(FProbe, bpFind);
    Dcc := CompilerMessagesAtEditorLine(AFile, ALine);
    ProbeLap(FProbe, bpDcc);
    D.NoteFindings(AFile, ALine, FindingsSignature(Found) + DccSignature(Dcc),
      NowMs);
    // Farbe der Caret-Birne (E1), aus denselben Funden und Meldungen.
    FCaretSev.AddOrSetValue(AEditorWnd, CaretBulbSeverity(Found, Dcc,
      RegistryFindingProbe(), RegistryNumberProbe()));
    FProbe.Helps := Length(Found) + Length(Dcc);
    ProbeLap(FProbe, bpFind);
  end;
  if D.BeginProviderCheck(ALineText, NowMs) then
  begin
    // ERST als gefragt speichern, dann fragen: wirft ein Anbieter (etwa
    // ein Stapelueberlauf im Parse), fragte PollCaret dieselbe Zeile sonst
    // alle 250 ms erneut - ohne Schutzseite endet der zweite Ueberlauf hart.
    FDecisions.AddOrSetValue(AEditorWnd, D);
    // Die Funde aus Stufe 1 dieser Runde, sonst frisch (Minor 22).
    if not FoundNow then
    begin
      if Assigned(FFindingsAt) then
        Found := FFindingsAt(AFile, ALine);
      ProbeLap(FProbe, bpFind);
      Dcc := CompilerMessagesAtEditorLine(AFile, ALine);
      ProbeLap(FProbe, bpDcc);
      FCaretSev.AddOrSetValue(AEditorWnd, CaretBulbSeverity(Found, Dcc,
        RegistryFindingProbe(), RegistryNumberProbe()));
    end;
    D.NoteProviderAnswer(HasAvailableFixes(Found, Dcc));
    FProbe.Helps   := Length(Found) + Length(Dcc);
    FProbe.Planned := True;
    ProbeLap(FProbe, bpProv);
  end;
  FDecisions.AddOrSetValue(AEditorWnd, D);
  Result := D.ShowsBulb;
end;

function TFindingBulbManager.HasAvailableFixes(
  const AFound: TArray<TLeakFinding>;
  const ADcc: TArray<TCompilerMessageRef>): Boolean;
var
  Model : TFindingMenuModel;
begin
  Result := False;
  if (Length(AFound) = 0) and (Length(ADcc) = 0) then Exit;
  Model := BuildFindingMenuModel(AFound, [moAvailableFixesOnly]);
  AppendCompilerMessageActions(Model, ADcc, [moAvailableFixesOnly]);
  LogProviderErrors(Model.Errors);
  Result := not Model.IsEmpty;
end;

function TFindingBulbManager.FindCaretRect(AEditor: TWinControl;
  ACaretLine: Integer; out ALineRect: TRect; out ACodeLeft: Integer;
  out ALineText: string): Boolean;
// Lage der Caret-Zeile direkt ueber IsLogicalLineVisible und
// LogicalLineState - nicht mehr ueber bis zu 600 LineState-Abfragen von
// TopLine bis BottomLine (Review 2026-10-14). False, wenn die Zeile nicht
// sichtbar ist (gescrollt oder gefaltet).
//
// Das Rechteck kommt seit 2026-11-14 aus CaretLineRect: Hoehe wie bisher
// aus WholeRect (ersatzweise CharHeight); die OBERKANTE ist die von
// WholeRect, um so viele ganze Zeilen verschoben, wie
// GetCharacterPosPx(LeftColumn, EditorLineNum) daneben liegt - sofern
// PickCaretLineTop (uEditorBulbGeometry) das gelten laesst, unter anderem
// nur, wenn GetCharacterPosPx(LeftColumn, TopLine) im obersten Zeilenband
// beginnt; sonst wie bisher WholeRect. Anlass: beim schnellen Mausrad blieb
// die Birne stehen, waehrend die Zeile wegscrollte - vermutlich nennt
// WholeRect nach einem Blit-Scroll die Lage der letzten Malung (ungemessen;
// die Diagnose-Spur zeichnet alle Werte auf). Ob die Zeile sichtbar ist,
// entscheidet weiter nur IsLogicalLineVisible; liegt die neue Oberkante
// ausserhalb des Editors, zeigt BulbBounds keine Birne.
//
// State.Refresh VOR dem Lesen - und das ist zugleich die Antwort auf H6
// der Caret-Synthese ("laesst INTACodeEditorState.Refresh malen?"): diese
// Routine laeuft nach JEDEM EndPaint des Editors (Notifier -> Schedule ->
// Nachricht -> UpdateEditor) und ruft Refresh ohne Schleife; malte Refresh,
// folgte ein EndPaint, und die Birne liefe in einen Dauer-Repaint - in der
// IDE gemessen: kein Blinken beim Scrollen (Nico 2026-10-08). Refresh
// malt also nicht. uIDELineHighlighter.HitCacheKeyOf vermerkt dasselbe.
var
  Svc   : INTACodeEditorServices;
  State : INTACodeEditorState;
  LS    : INTACodeEditorLineState;
begin
  Result := False;
  ALineRect := Rect(0, 0, 0, 0);
  ACodeLeft := 0;
  ALineText := '';
  if not Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then Exit;
  State := Svc.GetEditorState(AEditor);
  if not Assigned(State) then Exit;
  State.Refresh;
  ACodeLeft := State.CodeLeftEdge;
  LS := nil;
  if State.IsLogicalLineVisible(ACaretLine) then
    LS := State.LogicalLineState[ACaretLine];
  Result := Assigned(LS) and (LS.LogicalLineNum = ACaretLine);
  if Result then
  begin
    ALineRect := CaretLineRect(State, LS, FProbe);
    ALineText := LS.Text;
  end;
  // Spur: die Vergleichswerte erst NACH den Lesungen der Birne - die alte
  // Suche soll nicht beeinflussen, was die Birne sieht. Ihre Zeit zaehlt zu
  // keinem Abschnitt.
  if FProbe.Active then
  begin
    ProbeLap(FProbe, bpRect);
    ProbeEditorState(FProbe, State, ACaretLine);
    ProbeSkip(FProbe);
  end;
end;

function TFindingBulbManager.BulbFor(AEditorWnd: HWND;
  AEditor: TWinControl): TSCABulbButton;
begin
  if FBulbs.TryGetValue(AEditorWnd, Result) then Exit;
  Result := TSCABulbButton.Create(nil);   // kein Owner, kein Name
  Result.Parent := AEditor;
  Result.DropdownMenu := FMenu;
  Result.OnBeforeMenu := BulbBeforeMenu;
  Result.Hint := _('Static Code Analyser: actions for this line');
  Result.FreeNotification(Self);
  FBulbs.Add(AEditorWnd, Result);
end;

procedure TFindingBulbManager.HideBulb(AEditorWnd: HWND);
var
  B : TSCABulbButton;
begin
  if FMode = ebmPaint then
  begin
    if FSpots.ContainsKey(AEditorWnd) then
      DropSpot(AEditorWnd, EditorOf(AEditorWnd));
    Exit;
  end;
  if FBulbs.TryGetValue(AEditorWnd, B) and B.Visible then
    B.Visible := False;
end;

procedure TFindingBulbManager.HideAllBulbs;
var
  B : TSCABulbButton;
  H : HWND;
begin
  if FMode = ebmPaint then
  begin
    for H in FSpots.Keys.ToArray do
      DropSpot(H, EditorOf(H));
    if FEditorFiles.Count > 0 then
      DropAllLines;
    Exit;
  end;
  for B in FBulbs.Values do
    if B.Visible then
      B.Visible := False;
end;

procedure TFindingBulbManager.UpdateEditor(AEditorWnd: HWND);
var
  Ed       : TWinControl;
  B        : TSCABulbButton;
  FileName : string;
  Line     : Integer;
  LineText : string;
  LineRect : TRect;
  CodeLeft : Integer;
  Inp      : TEditorBulbInput;
  R        : TRect;
  PPI      : Integer;
  D        : TBulbDecision;
  Sev      : TFindingSeverity;
begin
  // Spur (s. Kopf): ohne Schalter nur die Abfrage; die Zeile zu diesem Lauf
  // schreibt ProcessPending danach (TraceBulbRun), den Ausstiegsgrund
  // vermerkt jeder Ausgang unten.
  StartBulbProbe(FProbe, AEditorWnd, FBulbs);
  Ed := EditorOf(AEditorWnd);
  // Ohne Anbieter keine ToolsAPI-Beruehrung (Review 2026-10-14).
  if not Assigned(Ed) or (TFindingActions.ProviderCount = 0) then
  begin
    FProbe.Outcome := boNoEditor;
    HideBulb(AEditorWnd);
    if FEditorFiles.ContainsKey(AEditorWnd) then
      DropLines(AEditorWnd, Ed);
    Exit;
  end;
  try
    if not CaretOf(Ed, FileName, Line) then
    begin
      FProbe.Outcome := boNoCaret;
      HideBulb(AEditorWnd);
      if FEditorFiles.ContainsKey(AEditorWnd) then
        DropLines(AEditorWnd, Ed);
      Exit;
    end;
    FProbe.FileName := FileName;
    FProbe.Line     := Line;
    ProbeLap(FProbe, bpCaret);
    // Birne "immer an": die Kandidaten der Datei dieses Editors - meist nur
    // ein Stempelvergleich (s. Kopf).
    if FAlways then
      SyncLines(AEditorWnd, Ed, FileName);
    // Erst die Lage, dann die Entscheidung: eine unsichtbare Zeile fragt
    // nie die Anbieter, stempelt aber den Stand - sonst plante der Takt
    // alle 250 ms neu, bis die Zeile wieder sichtbar ist.
    if not FindCaretRect(Ed, Line, LineRect, CodeLeft, LineText) then
    begin
      FProbe.Outcome := boLineHidden;
      if not FDecisions.TryGetValue(AEditorWnd, D) then
        D.Reset;
      D.NoteLineHidden(FileName, Line, GetTickCount64);
      FDecisions.AddOrSetValue(AEditorWnd, D);
      // Gemalt: die Birne einer nur weggescrollten Caret-Zeile bleibt
      // gemerkt - kommt die Zeile zurueck, malt der Editor sie mit.
      if not SpotIsAt(FSpots, AEditorWnd, Ed, FileName, Line) then
        HideBulb(AEditorWnd);
      Exit;
    end;
    if not WantsBulb(AEditorWnd, FileName, Line, LineText) then
    begin
      FProbe.Outcome := boNoHelp;
      HideBulb(AEditorWnd);
      if FMode = ebmPaint then
        ProbeLap(FProbe, bpPlace);   // Laufzeit: das Neumalen-Lassen
      Exit;
    end;
    // Gemalt: nur merken und die Zeilen neu malen lassen (bulb.place misst
    // hier die Invalidierung).
    if not FCaretSev.TryGetValue(AEditorWnd, Sev) then
      Sev := fsUnknown;
    if FMode = ebmPaint then
    begin
      SetSpot(AEditorWnd, Ed, FileName, Line, Sev);
      FProbe.Outcome := boShown;
      ProbeLap(FProbe, bpPlace);
      Exit;
    end;

    PPI := Ed.CurrentPPI;
    Inp.LineTop      := LineRect.Top;
    Inp.LineHeight   := LineRect.Bottom - LineRect.Top;
    Inp.GutterLeft   := 0;
    Inp.GutterRight  := CodeLeft;
    Inp.ClientHeight := Ed.ClientHeight;
    Inp.BulbSize     := ScaleBulbSize(BULB_SIZE_96, PPI);
    Inp.Gap          := ScaleBulbValue(BULB_GAP_96, PPI);
    if not BulbBounds(Inp, R) then
    begin
      FProbe.Outcome := boNoBounds;
      HideBulb(AEditorWnd);
      Exit;
    end;

    B := BulbFor(AEditorWnd, Ed);
    B.BulbColor := BulbColorOf(Sev);   // E1; der Setzer malt nur bei Aenderung
    if B.BoundsRect <> R then
      B.BoundsRect := R;
    if not B.Visible then
      B.Visible := True;
    FProbe.Outcome := boShown;
    ProbeLap(FProbe, bpPlace);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // Sonst kostet ein Fehler nur die Birne dieses Editors.
    on E: Exception do
    begin
      FProbe.Outcome := boError;
      BulbLog('UpdateEditor ' + E.Message);
    end;
  end;
end;

{ ---- Gemalte Birne (s. Kopf) ---- }

procedure TFindingBulbManager.SetSpot(AEditorWnd: HWND; AEditor: TWinControl;
  const AFile: string; ALine: Integer; ASeverity: TFindingSeverity);
var
  Old  : TBulbSpot;
  Spot : TBulbSpot;
  Had  : Boolean;
begin
  Had := FSpots.TryGetValue(AEditorWnd, Old);
  if Had and SpotIsAt(FSpots, AEditorWnd, AEditor, AFile, ALine)
     and (Old.Severity = ASeverity) then Exit;
  Spot.Editor   := AEditor;
  Spot.FileName := AFile;
  Spot.Line     := ALine;
  Spot.Severity := ASeverity;
  FSpots.AddOrSetValue(AEditorWnd, Spot);
  // Erst veroeffentlichen, dann neu malen lassen: malt die IDE synchron,
  // sieht der Malpfad schon die neue Lage.
  PublishSpots(FSpots);
  if Had and (Old.Editor = AEditor) and (Old.Line <> ALine) then
    InvalidateBulbLine(AEditor, Old.Line);
  InvalidateBulbLine(AEditor, ALine);
end;

procedure TFindingBulbManager.DropSpot(AEditorWnd: HWND; AEditor: TWinControl);
var
  Old : TBulbSpot;
begin
  if not FSpots.TryGetValue(AEditorWnd, Old) then Exit;
  FSpots.Remove(AEditorWnd);
  PublishSpots(FSpots);
  if Assigned(AEditor) and (Old.Editor = AEditor) then
    InvalidateBulbLine(AEditor, Old.Line);
end;

{ ---- Birne "immer an" (s. Kopf) ---- }

function TFindingBulbManager.LinesStamp(const AFile: string): string;
// Stand der Kandidaten einer Datei: Fundquelle, Meldungsspeicher, Anbieter.
var
  Found : string;
  Store : TCompilerMessageStore;
  Gen   : Cardinal;
begin
  Found := '';
  if Assigned(FFileFindings) then
    FFileFindings(AFile, False, Found);
  Gen := 0;
  Store := CompilerMessageStore;
  if Assigned(Store) then
    Gen := Store.Generation;
  Result := Found + '|' + UIntToStr(Gen) + '|'
    + IntToStr(TFindingActions.Generation);
end;

function TFindingBulbManager.LinesStale(AEditorWnd: HWND;
  const AFile: string): Boolean;
// True, wenn der Editor eine andere Datei zeigt als gemerkt oder die
// Kandidaten seiner Datei nicht mehr zum Stand passen.
var
  Key   : string;
  Shown : string;
  Entry : TBulbFileLines;
begin
  Key := NormalizePathForKey(AFile);
  Result := not FEditorFiles.TryGetValue(AEditorWnd, Shown) or (Shown <> Key)
    or not FFileLines.TryGetValue(Key, Entry)
    or (Entry.Stamp <> LinesStamp(AFile));
end;

procedure TFindingBulbManager.SyncLines(AEditorWnd: HWND; AEditor: TWinControl;
  const AFile: string);
var
  Key      : string;
  Stamp    : string;
  Shown    : string;
  Switched : Boolean;
  Entry    : TBulbFileLines;
  OldEntry : TBulbFileLines;
  NewMap   : TBulbLineMap;
  Changed  : TArray<Integer>;
  Found    : TArray<TLeakFinding>;
  Msgs     : TArray<TCompilerMessage>;
  Store    : TCompilerMessageStore;
  Pair     : TPair<HWND, string>;
  T0       : Int64;
  Ignored  : string;
begin
  Key := NormalizePathForKey(AFile);
  Stamp := LinesStamp(AFile);
  Switched := not FEditorFiles.TryGetValue(AEditorWnd, Shown) or (Shown <> Key);
  if FFileLines.TryGetValue(Key, Entry) and (Entry.Stamp = Stamp) then
  begin
    // Kandidaten aktuell; nur der Editor zeigt (wieder) diese Datei.
    if Switched then
    begin
      FEditorFiles.AddOrSetValue(AEditorWnd, Key);
      PublishLines;
      InvalidateBulbLines(AEditor, Entry.Map.Lines);
      PruneLines;
    end;
    Exit;
  end;
  T0 := 0;
  if EditorPerfOn then
    T0 := EditorPerfStamp;
  Found := FFileFindings(AFile, True, Ignored);
  Msgs := nil;
  Store := CompilerMessageStore;
  if Assigned(Store) then
    Msgs := Store.MessagesForFile(AFile);
  NewMap := BuildBulbLineMap(Found, Msgs, RegistryFindingProbe(),
    RegistryNumberProbe());
  OldEntry := nil;
  FFileLines.TryGetValue(Key, OldEntry);
  if Assigned(OldEntry) then
    Changed := ChangedBulbLines(OldEntry.Map, NewMap)
  else
    Changed := NewMap.Lines;
  // Erst veroeffentlichen, dann neu malen lassen, zuletzt das Alte frei -
  // malt die IDE synchron, sieht der Malpfad schon die neuen Kandidaten.
  FFileLines.AddOrSetValue(Key, TBulbFileLines.Create(AFile, Stamp, NewMap));
  FEditorFiles.AddOrSetValue(AEditorWnd, Key);
  PublishLines;
  for Pair in FEditorFiles.ToArray do
    if Pair.Value = Key then
    begin
      if (Pair.Key = AEditorWnd) and Switched then
        InvalidateBulbLines(AEditor, NewMap.Lines)
      else
        InvalidateBulbLines(EditorOf(Pair.Key), Changed);
    end;
  OldEntry.Free;
  PruneLines;
  if T0 <> 0 then
    EditorPerfEventUs('bulb.map', EditorPerfUs(T0, EditorPerfStamp));
end;

procedure TFindingBulbManager.PublishLines;
// GBulbLines neu aus FEditorFiles und FFileLines - nur lebende Editoren.
var
  Pair  : TPair<HWND, string>;
  Entry : TBulbFileLines;
  Ed    : TWinControl;
  Views : TArray<TBulbLinesView>;
  V     : TBulbLinesView;
begin
  Views := nil;
  for Pair in FEditorFiles do
  begin
    if not FFileLines.TryGetValue(Pair.Value, Entry) then Continue;
    Ed := EditorOf(Pair.Key);
    if not Assigned(Ed) then Continue;
    V.Editor   := Ed;
    V.FileName := Entry.FileName;
    V.Map      := Entry.Map;
    Views := Views + [V];
  end;
  GBulbLines := Views;
end;

procedure TFindingBulbManager.PruneLines;
// Kandidaten von Dateien, die kein Editor mehr zeigt, freigeben - erst
// NACH PublishLines (das Abbild verweist nur auf gezeigte Dateien).
var
  Key  : string;
  Used : Boolean;
  Pair : TPair<HWND, string>;
  E    : TBulbFileLines;
begin
  for Key in FFileLines.Keys.ToArray do
  begin
    Used := False;
    for Pair in FEditorFiles do
      if Pair.Value = Key then
      begin
        Used := True;
        Break;
      end;
    if Used then Continue;
    E := FFileLines[Key];
    FFileLines.Remove(Key);
    E.Free;
  end;
end;

procedure TFindingBulbManager.DropLines(AEditorWnd: HWND; AEditor: TWinControl);
// Der Editor zeigt keine Datei (mehr): seine Kandidaten-Birnen weg; mit
// AEditor ihre Zeilen neu malen lassen.
var
  Key   : string;
  Entry : TBulbFileLines;
  Lines : TArray<Integer>;
begin
  if not FEditorFiles.TryGetValue(AEditorWnd, Key) then Exit;
  Lines := nil;
  if FFileLines.TryGetValue(Key, Entry) then
    Lines := Entry.Map.Lines;
  FEditorFiles.Remove(AEditorWnd);
  PublishLines;
  if Assigned(AEditor) then
    InvalidateBulbLines(AEditor, Lines);
  PruneLines;
end;

procedure TFindingBulbManager.DropAllLines;
// Alle Kandidaten-Birnen weg (kein Anbieter mehr, Abbau): erst das Abbild
// leeren, dann die Zeilen jedes lebenden Editors neu malen lassen, dann
// freigeben. Einzeln geschuetzt wie RetireSpotsOnTeardown.
var
  Pair  : TPair<HWND, string>;
  Entry : TBulbFileLines;
begin
  GBulbLines := nil;
  for Pair in FEditorFiles.ToArray do
  try
    if FFileLines.TryGetValue(Pair.Value, Entry) then
      InvalidateBulbLines(EditorOf(Pair.Key), Entry.Map.Lines);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('DropAllLines ' + E.Message);
  end;
  FEditorFiles.Clear;
  for Entry in FFileLines.Values do
    Entry.Free;
  FFileLines.Clear;
end;

function TFindingBulbManager.HitPaintedBulb(AEditorWnd: HWND;
  AEditor: TWinControl; X, Y: Integer; out AFile: string; out ALine: Integer;
  out ARect: TRect): Boolean;
var
  Spot : TBulbSpot;
  i    : Integer;
begin
  Result := False;
  AFile := '';
  ALine := -1;
  ARect := Rect(0, 0, 0, 0);
  // Die Birne der Caret-Zeile (genau bestimmt) zuerst.
  if FSpots.TryGetValue(AEditorWnd, Spot) and (Spot.Editor = AEditor)
     and PaintedBulbRect(AEditor, Spot.Line, ARect)
     and BulbHit(ARect, X, Y) then
  begin
    AFile := Spot.FileName;
    ALine := Spot.Line;
    Exit(True);
  end;
  for i := 0 to High(GBulbLines) do
    if GBulbLines[i].Editor = AEditor then
    begin
      Result := HitLinesBulb(AEditor, GBulbLines[i].Map, X, Y, ALine, ARect);
      if Result then
        AFile := GBulbLines[i].FileName;
      Exit;
    end;
end;

function TFindingBulbManager.HandleMouse(AEditor: TWinControl;
  AButton: TBulbMouseButton; X, Y: Integer; ADown,
  ACanSwallow: Boolean): Boolean;
// Treffer gegen das Rechteck der gemerkten Zeile, dann die Klickregel
// (uEditorBulbGeometry.BulbClickActions). Ein Druecken ausserhalb vergisst
// einen gemerkten Linksklick-Druck.
var
  H       : HWND;
  R       : TRect;
  Acts    : TBulbClickActions;
  Pressed : Boolean;
  HitFile : string;
  HitLine : Integer;
begin
  Result := False;
  if (FMode <> ebmPaint) or FDestroying
     or ((FSpots.Count = 0) and (Length(GBulbLines) = 0))
     or not Assigned(AEditor) or not AEditor.HandleAllocated then
  begin
    if ADown then FPressWnd := 0;
    Exit;
  end;
  H := AEditor.Handle;
  Pressed := FPressWnd = H;
  if ADown or (AButton = bmbLeft) then
    FPressWnd := 0;
  if not HitPaintedBulb(H, AEditor, X, Y, HitFile, HitLine, R) then Exit;
  Acts := BulbClickActions(AButton, ADown, ACanSwallow, Pressed);
  if bcaRememberPress in Acts then
    FPressWnd := H;
  if bcaOpenMenu in Acts then
  begin
    // Unter der Birne, wie bei der Fenster-Birne (ShowMenu); das Menue
    // gehoert zur getroffenen Zeile, nicht zwingend zur Caret-Zeile.
    FMenuWnd  := H;
    FMenuFile := HitFile;
    FMenuLine := HitLine;
    FMenuAt   := AEditor.ClientToScreen(Point(R.Left, R.Bottom));
    PostMessage(FWnd, WM_SCA_BULB_MENU, 0, 0);
  end;
  Result := Acts <> [];
end;

// Caret von AEditor an den Anfang der Zeile ALine von AFile setzen, wenn
// er auf einer anderen Zeile derselben Datei steht (Klick auf die Birne
// einer anderen Zeile; Funde tragen keine Spalte). True, wenn versetzt.
// Zeigt der Editor inzwischen eine andere Datei, bleibt der Caret.
function MoveCaretToBulbLine(AEditor: TWinControl; const AFile: string;
  ALine: Integer): Boolean;
var
  Svc     : INTACodeEditorServices;
  View    : IOTAEditView;
  CurFile : string;
  CurLine : Integer;
  EdPos   : TOTAEditPos;
begin
  Result := False;
  if not Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then Exit;
  View := Svc.GetViewForEditor(AEditor);
  if not TIDEEditor.ViewFileAndLine(View, CurFile, CurLine) then Exit;
  if not SameText(CurFile, AFile) or (CurLine = ALine) then Exit;
  EdPos.Col  := 1;
  EdPos.Line := ALine;
  View.CursorPos := EdPos;
  View.Paint;
  Result := True;
end;

procedure TFindingBulbManager.OpenPaintedMenu;
// Aus der Nachrichtenschleife (WM_SCA_BULB_MENU), nicht aus dem
// Maus-Rueckruf des Editors. Die Funde kommen von der getroffenen Zeile
// (FMenuFile/FMenuLine), nicht vom Caret: Delphi 12 hat ihn beim Klick
// versetzt, und die Birne kann zu einer anderen Zeile gehoeren (immer an)
// - dann wird der Caret erst dorthin gesetzt. Die Antwort des Menues geht
// nur in die Entscheidung, wenn das Menue zur gemerkten Caret-Birne
// gehoert; sonst rechnet UpdateEditor die Caret-Zeile neu.
var
  H     : HWND;
  Ed    : TWinControl;
  FName : string;
  Line  : Integer;
  Spot  : TBulbSpot;
  Moved : Boolean;
  Note  : Boolean;
begin
  H := FMenuWnd;
  FMenuWnd := 0;
  FName := FMenuFile;
  Line  := FMenuLine;
  if (H = 0) or FDestroying or (Line < 1) then Exit;
  Ed := EditorOf(H);
  if not Assigned(Ed) then Exit;
  Moved := False;
  try
    Moved := MoveCaretToBulbLine(Ed, FName, Line);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      BulbLog('OpenPaintedMenu caret ' + E.Message);
  end;
  Note := not Moved and FSpots.TryGetValue(H, Spot) and (Spot.Line = Line)
    and SameText(Spot.FileName, FName);
  if not Note then
    FDecisions.Remove(H);
  FillBulbMenu(H, Ed, FName, Line, Note);
  FMenu.PopupComponent := nil;
  FMenu.Popup(FMenuAt.X, FMenuAt.Y);
end;

{ ---- Menue ---- }

// Die Helfer halten BulbBeforeMenu unter der SCA176-Grenze; keine
// Methoden, weil der Manager an der Methodengrenze steht (SCA138). Der
// dritte, LogProviderErrors, steht oben bei BulbLog - die Birne braucht
// ihn schon in HasAvailableFixes.

// Schluessel (Editorfenster) der Birne ABulb in ABulbs; 0, wenn sie dort
// nicht steht - EditorOf(0) liefert dann nil.
function EditorKeyOfBulb(ABulbs: TDictionary<HWND, TSCABulbButton>;
  ABulb: TObject): HWND;
var
  Pair : TPair<HWND, TSCABulbButton>;
begin
  Result := 0;
  for Pair in ABulbs do
    if Pair.Value = ABulb then
      Exit(Pair.Key);
end;

// Die frische Antwort der Anbieter (AHasActions) in die gemerkte
// Entscheidung des Editors AEditorWnd uebernehmen - nur, wenn es dort
// schon eine gibt; ohne Eintrag bleibt ADecisions unveraendert.
procedure NoteProviderAnswerIn(ADecisions: TDictionary<HWND, TBulbDecision>;
  AEditorWnd: HWND; AHasActions: Boolean);
var
  D : TBulbDecision;
begin
  if not ADecisions.TryGetValue(AEditorWnd, D) then Exit;
  D.NoteProviderAnswer(AHasActions);
  ADecisions.AddOrSetValue(AEditorWnd, D);
end;

// Vor dem Oeffnen: zu welchem Editor gehoert die geklickte Birne? Dessen
// Caret-Zeile bestimmt die Funde; die Aktionen werden JETZT erfragt -
// frisch, damit die Objekte der Anbieter zum Menue passen. Nur verfuegbare
// Hilfen (moAvailableFixesOnly); die frische Antwort korrigiert zugleich
// die gemerkte - ist nichts mehr da, geht die Birne danach aus.
procedure TFindingBulbManager.BulbBeforeMenu(Sender: TObject);
// Fenster-Birne: die Caret-Zeile ihres Editors.
var
  EditorWnd : HWND;
  Ed        : TWinControl;
  FileName  : string;
  Line      : Integer;
begin
  FileName := '';
  Line     := -1;
  EditorWnd := EditorKeyOfBulb(FBulbs, Sender);
  Ed := EditorOf(EditorWnd);
  try
    if not (Assigned(Ed) and CaretOf(Ed, FileName, Line)) then
      Line := -1;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
    begin
      Line := -1;
      BulbLog('BulbBeforeMenu ' + E.Message);
    end;
  end;
  FillBulbMenu(EditorWnd, Ed, FileName, Line, True);
end;

procedure TFindingBulbManager.FillBulbMenu(AEditorWnd: HWND;
  AEditor: TWinControl; const AFile: string; ALine: Integer;
  ANoteAnswer: Boolean);
var
  Model     : TFindingMenuModel;
  Item      : TMenuItem;
  T0        : Int64;
begin
  T0 := 0;
  if EditorPerfOn then
    T0 := EditorPerfStamp;
  FMenu.Items.Clear;
  FActions := nil;
  try
    if Assigned(AEditor) and Assigned(FFindingsAt) and (ALine >= 1) then
    begin
      Model := BuildFindingMenuModel(FFindingsAt(AFile, ALine),
        [moHeaders, moAvailableFixesOnly]);
      AppendCompilerMessageActions(Model,
        CompilerMessagesAtEditorLine(AFile, ALine),
        [moHeaders, moAvailableFixesOnly]);
      LogProviderErrors(Model.Errors);
      FActions := Model.Actions;
      FillPopupFromModel(FMenu, Model, ActionClick, 0, FMenu, nil);
      if ANoteAnswer then
        NoteProviderAnswerIn(FDecisions, AEditorWnd, not Model.IsEmpty);
      if Model.IsEmpty then
        Schedule(AEditor);
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // Sonst bleibt das Menue mit 'Keine Aktionen' stehen.
    on E: Exception do
      BulbLog('FillBulbMenu ' + E.Message);
  end;
  if FMenu.Items.Count = 0 then
  begin
    Item := TMenuItem.Create(FMenu);
    Item.Caption := _('No actions for this line');
    Item.Enabled := False;
    FMenu.Items.Add(Item);
  end;
  // Laufzeit-Log: Aufbau des Menues (Planung aller Hilfen der Zeile).
  if T0 <> 0 then
    EditorPerfEventUs('bulb.menu', EditorPerfUs(T0, EditorPerfStamp));
end;

procedure TFindingBulbManager.ActionClick(Sender: TObject);
var
  Idx : Integer;
  Act : TFindingAction;
begin
  if not (Sender is TMenuItem) then Exit;
  Idx := TMenuItem(Sender).Tag;
  if (Idx < 0) or (Idx > High(FActions)) then Exit;
  Act := FActions[Idx];
  if not Assigned(Act.Execute) then Exit;
  try
    Act.Execute(Sender);
  except
    on EStackExhausted do raise;
    on EAbort do raise;   // ein stiller Abbruch ist keine Warnung wert
    on E: Exception do
      Application.MessageBox(
        PChar(Format(_('Finding action failed: %s'), [E.Message])),
        'Static Code Analyser', MB_OK or MB_ICONWARNING);
  end;
  // Die Aktion hat den Text geaendert (auch ausserhalb der Zeile, etwa die
  // uses-Klausel): keine gemerkte Entscheidung gilt mehr.
  FDecisions.Clear;
end;

{ ---- Anmeldung ---- }

procedure RegisterFindingBulb(const AFindingsAt: TBulbFindingsAt;
  const AFileFindings: TBulbFileFindings);
var
  Mode   : TEditorBulbMode;
  Always : Boolean;
begin
  if Assigned(GBulbManager) then Exit;
  // [UI] EditorBulbMode (s. Kopf): paint (Standard) oder window. Eine
  // unlesbare ini heisst Standard.
  try
    Mode := ParseEditorBulbMode(TRepoSettings.QuickReadStr('UI',
      'EditorBulbMode', EDITOR_BULB_MODE_PAINT));
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
    begin
      Mode := ebmPaint;
      BulbLog('EditorBulbMode ' + E.Message);
    end;
  end;
  // [UI] EditorBulbAlways (s. Kopf, Not-Aus): 1 (Standard) = Birne auf
  // jeder Zeile mit moeglicher Hilfe, 0 = nur die Caret-Zeile wie bisher.
  try
    Always := TRepoSettings.QuickReadBool('UI', 'EditorBulbAlways', True);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
    begin
      Always := True;
      BulbLog('EditorBulbAlways ' + E.Message);
    end;
  end;
  GBulbManager := TFindingBulbManager.Create(AFindingsAt, AFileFindings, Mode,
    Always);
end;

procedure UnregisterFindingBulb;
begin
  FreeAndNil(GBulbManager);
end;

procedure FindingBulbEditorChanged(const AEditor: TWinControl);
begin
  if Assigned(GBulbManager) then
    GBulbManager.Schedule(AEditor);
end;

// Malpfad: die Caret-Birne von AEditor auf ALine (GBulbSpots). Nur
// Zeigervergleich und Zahl.
function SpotAtLine(AEditor: TWinControl; ALine: Integer;
  out ASpot: TBulbSpot): Boolean;
var
  i : Integer;
begin
  for i := 0 to High(GBulbSpots) do
    if (GBulbSpots[i].Editor = AEditor) and (GBulbSpots[i].Line = ALine) then
    begin
      ASpot := GBulbSpots[i];
      Exit(True);
    end;
  Result := False;
end;

// Malpfad: die Kandidaten-Birne von AEditor auf ALine (GBulbLines) - ein
// Zeigervergleich je Editor und ein Nachschlagen in den Kandidaten.
function LinesAtLine(AEditor: TWinControl; ALine: Integer;
  out AFileName: string; out ASeverity: TFindingSeverity): Boolean;
var
  i : Integer;
begin
  for i := 0 to High(GBulbLines) do
    if GBulbLines[i].Editor = AEditor then
    begin
      Result := GBulbLines[i].Map.TryGet(ALine, ASeverity);
      if Result then
        AFileName := GBulbLines[i].FileName;
      Exit;
    end;
  Result := False;
end;

function FindingBulbPaintGutter(const AContext: INTACodeEditorPaintContext;
  const ASegment: TRect): Boolean;
// Je Gutter-Zeile und Malrunde gerufen: ohne Birne nur zwei
// Laengenvergleiche, sonst zuerst Editor und Zeile (Zeigervergleich, Zahl,
// ein Nachschlagen), erst bei einem Treffer Datei und Zeilenzustand. Die
// Datei wird ueber den NAMEN verglichen - ob Buffer.FileName (Merker) und
// Context.FileName immer gleich geschrieben sind, ist ungemessen; derselbe
// Name im selben Editor auf derselben Zeile ist kein realistischer
// Fehlgriff. Caret-Birne und Kandidaten-Birne derselben Zeile sind EINE
// Birne in der staerkeren Farbe (CombineBulbSeverity).
var
  Ed       : TWinControl;
  Line     : Integer;
  Spot     : TBulbSpot;
  HasSpot  : Boolean;
  InMap    : Boolean;
  MapFile  : string;
  MapSev   : TFindingSeverity;
  Sev      : TFindingSeverity;
  CtxName  : string;
  LS       : INTACodeEditorLineState;
  LineR    : TRect;
  CodeLeft : Integer;
  R        : TRect;
begin
  Result := False;
  if (Length(GBulbSpots) = 0) and (Length(GBulbLines) = 0) then Exit;
  try
    Ed   := AContext.EditControl;
    Line := AContext.LogicalLineNum;
    if not Assigned(Ed) then Exit;
    HasSpot := SpotAtLine(Ed, Line, Spot);
    InMap   := LinesAtLine(Ed, Line, MapFile, MapSev);
    if not HasSpot and not InMap then Exit;
    CtxName := ExtractFileName(AContext.FileName);
    if HasSpot and not SameText(ExtractFileName(Spot.FileName), CtxName) then
      HasSpot := False;
    if InMap and not SameText(ExtractFileName(MapFile), CtxName) then
      InMap := False;
    if not CombineBulbSeverity(HasSpot, Spot.Severity, InMap, MapSev, Sev) then
      Exit;
    LS := AContext.LineState;
    if not Assigned(LS) then Exit;
    // Senkrecht die Zeile, die gerade gemalt wird (frisch); waagerecht wie
    // das Fenster vor der Code-Kante.
    LineR := LS.WholeRect;
    if LineR.Bottom <= LineR.Top then
      LineR := LS.GutterRect;
    CodeLeft := AContext.EditorState.CodeLeftEdge;
    if CodeLeft <= 0 then
      CodeLeft := LS.GutterRect.Right;
    if not BulbPaintBounds(BulbInputFor(Ed, LineR.Top,
         LineR.Bottom - LineR.Top, CodeLeft), R) then Exit;
    if not BulbInSegment(ASegment, R) then Exit;
    DrawPaintedBulb(AContext.Canvas, R, BulbColorOf(Sev));
    Result := True;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // Malpfad der IDE: ein Fehler kostet nur die Birne dieser Runde.
    on E: Exception do
      BulbLog('paint ' + E.Message);
  end;
end;

function FindingBulbMouse(const AEditor: TWinControl; AButton: TMouseButton;
  X, Y: Integer; ADown, ACanSwallow: Boolean): Boolean;
begin
  Result := False;
  if not Assigned(GBulbManager) then Exit;
  try
    Result := GBulbManager.HandleMouse(AEditor, BulbButtonOf(AButton), X, Y,
      ADown, ACanSwallow);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // Maus-Rueckruf der IDE: ein Fehler kostet nur diesen Klick.
    on E: Exception do
      BulbLog('mouse ' + E.Message);
  end;
end;

function FindingBulbModeName: string;
begin
  if not Assigned(GBulbManager) then
    Exit('off');
  Result := EditorBulbModeName(GBulbManager.FMode);
  if GBulbManager.FMode = ebmPaint then
    Result := Result + ' always=' + IntToStr(Ord(GBulbManager.FAlways));
end;

// Ein finalization-Abschnitt ist nur hinter einem initialization-Abschnitt
// erlaubt (E2029) - deshalb der leere davor.
initialization

finalization
  // NUR Sicherheitsnetz: regulaer baut die UI-Registry die Birne ab
  // (uIDEExpert.TeardownUiElements -> UnregisterFindingBulb, vor dem
  // LineHighlighter). Hierher kommt ein lebender Manager nur, wenn die
  // Registry nie lief (die IDE entlaedt das Paket ohne Wizard-Destruktor).
  // Dann ist das Freigeben das kleinere Uebel gegenueber dem Leck: die
  // Birnen sind Kinder lebender Editoren, und ihre VMT liegt in diesem
  // Paket - stehen sie, zeichnet der naechste Paint in entladenen Code.
  if Assigned(GBulbManager) then
  begin
    BulbLog('finalization: manager still alive - the UI registry did not '
      + 'tear it down');
    FreeAndNil(GBulbManager);
  end;
  // Spur: den Rest anhaengen und den Puffer freigeben - Ereigniszeilen des
  // LineHighlighters koennen nach dem Abbau des Managers gekommen sein.
  FlushBulbTrace;
  FreeAndNil(GTraceBuf);

end.
