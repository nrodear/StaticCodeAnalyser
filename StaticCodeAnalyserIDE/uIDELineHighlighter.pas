unit uIDELineHighlighter;

// Editor-Line-Highlight und Annotation-Overlay via INTACodeEditorEvents
// (kanonische ToolsAPI.Editor-Loesung fuer RAD Studio 12+).
//
// MULTI-MARKER-MODELL:
//   Klick auf einen Befund im Findings-Panel markiert ALLE Befunde der
//   gleichen Datei mit einem roten Stripe. Hover ueber jeden einzelnen
//   Marker zeigt den jeweiligen Annotation-Hint (Title/Desc/Badge).
//   Nur die "aktive Datei" hat Markierungen — Klick auf einen Befund in
//   einer anderen Datei laesst die alten Marker verschwinden und markiert
//   die neue Datei komplett.
//
// ARCHITEKTUR:
//   TFindingEditorEvents  – implementiert INTACodeEditorEvents. Wird einmalig
//                           global ueber INTACodeEditorServices registriert
//                           und empfaengt Paint-Callbacks fuer ALLE Views.
//                           Haelt FRenderedRects (Line -> CodeRect) als
//                           Hit-Test-Cache fuer Hover.
//
//   TFindingHighlighter   – Singleton (GHighlighter). Haelt die Marker
//                           ALLER Dateien gleichzeitig in einem
//                           FMarksByFile: TObjectDictionary<NormalizedPath,
//                           TDictionary<Line, TFindingMark>>. SetAllFindings
//                           ersetzt den gesamten Zustand atomar und loest
//                           per InvalidateTopEditor EINEN Repaint des
//                           sichtbaren Editors aus (P11a: vorher ein
//                           Invalidate-Call pro Marker-Zeile).
//                           PaintLine dispatcht ueber Context.FileName,
//                           damit der User beim Tab-Wechsel die Befunde
//                           der neuen Datei sieht ohne weiteren API-Call.
//
// PAINT-ZYKLUS (pro Editor):
//   BeginPaint  -> FRenderedRects leeren NUR bei ForceFullRepaint
//                  (partielle Repaints wie Caret-Blink wuerden sonst den
//                  Hit-Test-Cache zerstoeren).
//   PaintLine   -> Nur Stage=plsBackground, BeforeEvent=False.
//                  Trifft eine markierte Zeile: Stripe zeichnen, CodeRect
//                  in FRenderedRects[Line] speichern.
//   EndPaint    -> Verbirgt das Overlay wenn nach einem Full-Repaint keine
//                  Marker mehr sichtbar sind (alle aus dem Sichtbereich
//                  gescrollt). Zeigt das Overlay NICHT proaktiv.
//
// HOVER-MODUS:
//   SetAllFindings setzt nur den Markierungszustand (rote Stripes). Die
//   Overlays erscheinen erst wenn die Maus ueber EINE der markierten
//   Zeilen schwebt. EditorMouseMove macht Hit-Test gegen alle Eintraege
//   in FRenderedRects und zeigt den Hint fuer die getroffene Zeile.
//   FHoveredLine cached die zuletzt angezeigte Zeile, damit Mouse-Move
//   innerhalb derselben Zeile keine ShowAt-Calls triggert.
//   Voraussetzung: cevMouseEvents + cevWindowEvents in AllowedEvents.
//
// HIDE-ON-MOUSE-LEAVE (TTimer in TFindingEditorEvents):
//   Sobald die Maus den Editor verlaesst, feuert EditorMouseMove nicht mehr.
//   Der Timer pollt alle 200ms GetCursorPos und versteckt das Overlay wenn
//   der Cursor nicht mehr ueber EINER der markierten Zeilen ist.

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes,
  System.Generics.Collections, System.Generics.Defaults,
  Vcl.Controls, Vcl.Graphics, Vcl.ExtCtrls,
  ToolsAPI, ToolsAPI.Editor,
  uMethodd12, uAnalyserTypes, uLocalization,
  uIDEAnnotationOverlay,
  uHitCacheRepair;      // F1: Trefferspeicher nur einmal je Sichtzustand nachfuellen

type
  TFindingHighlighter = class;  // forward

  // Pro Befund-Eintrag in einer Datei: Annotation-Texte + Stripe-Farbe.
  // Die Zeilennummer ist der TDictionary-Key (nicht im Record selbst).
  // Wenn mehrere Befunde auf der gleichen Zeile liegen, wird in
  // TFindingHighlighter.SetAllFindings ein Summary-Mark synthetisiert
  // (IsMulti=True, Desc als Bullet-Liste staerkste->schwaechste, Fix
  // unterdrueckt, Color/Badge/Severity = staerkster Eintrag).
  // Rolle einer Zeile innerhalb eines Mehrzeilen-Befundes.
  // Ein DuplicateBlock ueber 59-61 ist EIN Fund; er belegt drei Zeilen mit
  // srFirst/srMiddle/srLast. Die Rolle steuert ausschliesslich das MALEN -
  // an der Fundzahl aendert sie nichts.
  TSpanRole = (srSingle, srFirst, srMiddle, srLast);

  // Welche Kante der Bereichs-Klammer gezeichnet wird. Bewusst ein Enum
  // statt eines Boolean-Parameters: 'DrawSpanCap(..., True)' zwingt am
  // Aufrufort zum Nachschlagen, 'sceTop' nicht.
  TSpanCapEdge = (sceTop, sceBottom);

  TFindingMark = record
    Title    : string;
    Desc     : string;
    Badge    : string;
    // Kurzer Regelname (KindName) fuer die Kurzform des Nur-Text-Hints
    // ('Badge <Em-Dash> Regelname'). Der TITEL passt laut Messung 0.3
    // (2026-08-12) mehrheitlich nicht in die Restbreite rechts vom Code
    // - er bleibt dem Findings-Panel ueberlassen.
    RuleName : string;
    // Weitere Fundstellen (SCA015/SCA021), Rohwert aus
    // TLeakFinding.RelatedLines - der Nur-Text-Hint zeigt sie in seiner
    // laengsten Stufe, s. DrawTextHint.
    RelatedLines : string;
    // Verschachtelungskette zur Fundstelle (K1/L1), Rohwert aus
    // TLeakFinding.StructureChain - heute nur SCA018 und SCA176.
    // Der Nur-Text-Hint zeigt sie als Breadcrumb in seiner laengsten
    // Stufe, s. DrawTextHint. Leer bei allen anderen Regeln; dann
    // faellt der Hint auf die bisherige Kurzform zurueck.
    StructureChain : string;
    // N2 (2026-09-21): das Gegenstueck - die NACHHER-Kette aus
    // dem Beispieltext (TFixHint.AfterChain). Zusammen ergeben die
    // beiden die VORHER/NACHHER-Darstellung im Overlay; einzeln
    // wird nur die vorhandene Zeile gezeigt.
    AfterChain : string;
    Color    : TColor;          // Stripe-Farbe (staerkste Severity)
    Fix      : string;          // After-Code (leer im Multi-Mode)
    Severity : TFindingSeverity;// fuer Stripe-Ranking
    IsMulti  : Boolean;         // True = synthetisierter Multi-Summary
    // ---- Mehrzeilen-Befund (Konzept_MehrzeiligeFundmarkierung) ----------
    // Ein Bereich wird BEIM SETZEN in Einzelzeilen aufgeloest, nicht beim
    // Malen gesucht. Dadurch bleiben PaintLine, TryGetMark, ShouldHighlight
    // und der Hover-Hit-Test (FRenderedRects) unveraendert zeilenindiziert -
    // in einem Hot Path, der diesem Plugin schon mehrere IDE-Abstuerze
    // gekostet hat, wird nichts umgebaut, was nicht umgebaut werden muss.
    SpanRole : TSpanRole;
    // Ankerzeile des Bereichs. Nicht redundant: RemoveMark muss beim Klick
    // auf eine BELIEBIGE Bereichszeile den GANZEN Bereich loeschen, sonst
    // bleibt ein zerfledderter Rest stehen.
    SpanFirst: Integer;
    SpanLast : Integer;
    // Identitaet des Bereichs, vergeben beim Aufloesen in Einzelzeilen
    // (ApplySpanCoverage) und von OnLineMoved NIE angefasst.
    //
    // WOZU, wo es doch SpanFirst/SpanLast gibt: RemoveSpanSiblings hat die
    // Geschwister frueher ueber die exakte Gleichheit dieser beiden
    // Zeilennummern gesucht - und OnLineMoved verschiebt sie PRO MARKE um
    // das Delta der jeweiligen Zeile. Nach einem Enter MITTEN im Block
    // tragen die Zeilen davor (100,140), die danach (101,141): dieselbe
    // Gruppe, zwei Kennungen. Ein Klick oder eine Textaenderung raeumte
    // dann nur die halbe Markierung ab, und an den Rest kam der Nutzer
    // nicht mehr heran (Fortsetzungszeilen sind nicht anklickbar).
    // Eine Kennung, die der Editor nicht verschiebt, ueberlebt das.
    //
    // 0 = gehoert zu keinem Bereich.
    SpanId   : Integer;
    // True, wenn auf DIESER Zeile ein Bereich ENDET, die Zeile aber einen
    // EIGENEN Befund traegt und deshalb keine Fortsetzungsmarke bekommen
    // hat. Traegt allein die schliessende Klammer-Kappe.
    //
    // Warum ein eigenes Feld und nicht einfach SpanRole := srLast: srLast
    // schaltet die Zeile auf "Fortsetzung" - keine Infobar (PaintLine) und
    // kein Hover-Treffer (HitTestLine liefert -1). Ein echter Befund wuerde
    // damit unsichtbar. Die Rolle gehoert dem eigenen Befund, die Kappe dem
    // fremden Bereich; das sind zwei Aussagen und brauchen zwei Felder.
    SpanEndsHere : Boolean;
    // ---- "Zeile wurde bearbeitet" (Konzept 2026-08-09, Ziel 2) ------
    // Schnappschuss des Zeilentextes, genommen beim ERSTEN Anblick im
    // Zeichenpfad und dort bei jedem Repaint verglichen; Kodierung und
    // Vergleich liegen testbar in uHintTextLayout (EncodeLineSnapshot /
    // LineWasEdited), '' heisst "noch nie gesehen".
    //
    // Das Feld gehoert an die MARKE und nicht in einen Render-Cache
    // neben FRenderedRects: die Caches werden bei jedem Full-Repaint und
    // bei jedem Tab-Wechsel geleert, der Schnappschuss waere danach neu
    // - und eine Bearbeitung ueber so ein Ereignis hinweg unsichtbar. An
    // der Marke lebt er genau so lange wie der Fund und startet nach
    // jedem Scan leer, weil die Marken neu gebaut werden.
    //
    // Es fuellt es NIEMAND beim Setzen der Marken: der Wert kommt aus dem
    // Editor, nicht aus dem Analysator.
    SrcText  : string;
  end;
  // Eintrag fuer SetAllFindings — die FileName-Property machte den
  // vorher impliziten "alle Eintraege gehoeren zur gleichen Datei"-
  // Vertrag explizit. Damit kann ein einziger SetAllFindings-Call
  // Marker fuer beliebig viele Dateien gleichzeitig setzen.
  // Severity wird vom Aufrufer gesetzt und steuert in der internen
  // Multi-Mark-Synthese die Reihenfolge (staerkste zuerst) und die
  // Stripe-Farbe der Summary-Markierung.
  TFindingMarkEntry = record
    FileName : string;
    Line     : Integer;
    Title    : string;
    Desc     : string;
    Badge    : string;
    // Kurzer Regelname (KindName), s. TFindingMark.RuleName.
    RuleName : string;
    // s. TFindingMark.RelatedLines.
    RelatedLines : string;
    // s. TFindingMark.StructureChain.
    StructureChain : string;
    // s. TFindingMark.AfterChain.
    AfterChain : string;
    Color    : TColor;
    Fix      : string;
    Severity : TFindingSeverity;
    // Letzte Zeile des Befundes. 0 oder <= Line = einzeilig (Default fuer
    // alle Befunde ausser SCA021). Wird in SetAllFindings/
    // ReplaceMarksForFile in Einzelzeilen-Marks aufgeloest.
    EndLine  : Integer;
  end;

  // Ein Mausereignis im Editor (Druecken oder Loslassen), zum Erkennen
  // desselben Klicks: Delphi 13 kennt EditorMouseDown/-Up in zwei Fassungen
  // (INTACodeEditorEvents und ...370 mit Handled). Ob die IDE fuer einen
  // Klick eine oder beide ruft, ist ungemessen - gezaehlt wird er einmal.
  TEditorMouseStamp = record
    Valid  : Boolean;
    Down   : Boolean;
    Button : TMouseButton;
    X, Y   : Integer;
    Time   : Integer;      // GetMessageTime der Mausnachricht
    OnBulb : Boolean;      // der Klick gehoerte der gemalten Birne
  end;

  // WICHTIG: Basisklasse TNotifierObject, NUR INTACodeEditorEvents listen.
  // Ab Delphi 13 zusaetzlich INTACodeEditorEvents370 (abgeleitet davon):
  // nur darueber laesst sich ein Klick auf die gemalte Birne schlucken.
  TFindingEditorEvents = class(TNotifierObject, INTACodeEditorEvents
    {$IF CompilerVersion >= 37.0}, INTACodeEditorEvents370{$IFEND})
  private
    // s. TEditorMouseStamp - das letzte Druecken bzw. Loslassen.
    FLastMouseDown : TEditorMouseStamp;
    FLastMouseUp   : TEditorMouseStamp;
    // Editor der zuletzt markierte Zeilen gemalt hat — nur dieser Editor
    // bekommt Hover-Behandlung. (Andere Editoren werden ignoriert.)
    FSavedEditor     : TWinControl;
    // HWND-Snapshot des EditControls (Welle 1, 2026-07-20): der 200ms-
    // HoverWatch-Timer darf FSavedEditor NICHT dereferenzieren (rohes
    // TWinControl; ein geschlossenes Floating-Edit-Window feuert KEIN
    // ofnFileClosing) - er prueft stattdessen IsWindow(FSavedEditorWnd).
    FSavedEditorWnd  : HWND;
    FSavedCharHeight : Integer;      // DPI-aware Zeilenhoehe aus Context.EditorState
    // M1: Zeichenbreite derselben Quelle. Die 100-Zeichen-Deckelung
    // beider Hint-Stufen wird daraus GEMESSEN statt in Pixeln geraten -
    // so haelt sie bei jeder DPI und jeder Editor-Schriftgroesse.
    FSavedCharWidth  : Integer;
    // Pro markierter Zeile der zuletzt gerenderte CodeRect (Editor-Client-
    // Koordinaten). Wird in BeginPaint geleert (nur bei ForceFullRepaint),
    // in PaintLine fuer jede markierte Zeile aktualisiert.
    FRenderedRects   : TDictionary<Integer, TRect>;
    // Pro markierter Zeile die X-Pixel-Koordinate (Editor-Client-System) wo
    // der sichtbare Code-Text endet. Aus LineState.VisibleTextRect.Right
    // in PaintLine. Wird im 'sameline'-OverlayPosition-Modus genutzt um die
    // Title-Bar direkt rechts neben dem Code zu platzieren. Fuer Zeilen
    // ohne Eintrag faellt EditorMouseMove auf CodeRect.Left + Fallback zurueck.
    FRenderedTextEnds : TDictionary<Integer, Integer>;
    // Pro Ankerzeile das Rechteck des zuletzt gezeichneten Nur-Text-Hints
    // (Editor-Client-Koordinaten) - der Klick-Treffer fuer das Verwerfen
    // (Konzept 2026-08-09, Entscheidung 3). Pflege exakt wie
    // FRenderedTextEnds einschliesslich der Stale-Bereinigung in EndPaint,
    // sonst sammeln sich Rechtecke ausgescrollter Zeilen an und ein Klick
    // an der alten Bildschirmposition traefe einen Geist.
    FRenderedHintRects : TDictionary<Integer, TRect>;
    // Erster Klick auf einen Nur-Text-Hint (Ankerzeile, Zeit, Position):
    // verworfen wird erst beim Doppelklick (Nico 2026-10-29). Der eigene
    // Abgleich deckt den Fall ab, dass der Editor kein ssDouble liefert.
    FHintClickLine : Integer;
    FHintClickMs   : UInt64;
    FHintClickPt   : TPoint;
    // Zeilen, deren Text sich seit dem ersten Anblick geaendert hat -
    // eingesammelt in PaintLine, abgeraeumt in EndPaint (Konzept
    // 2026-08-09, Ziel 2). Die Trennung ist Pflicht und kein Stil:
    // RemoveMark veraendert das Dictionary, aus dem PaintLine gerade
    // malt. Immer nur Zeilen von FLastPaintedFile - der Dateiwechsel in
    // PaintLine leert die Liste mit den Render-Caches zusammen.
    FStaleLines      : TList<Integer>;
    // Hide-on-mouse-leave Timer: alle 200ms pruefen ob Cursor noch ueber
    // EINER der markierten Zeilen ist — sonst Overlay verbergen. Notwendig
    // weil EditorMouseMove nicht mehr feuert sobald die Maus den Editor
    // verlaesst (Hover-UX bei topmost-Overlay).
    FHoverWatch    : TTimer;
    // Aktuell im Overlay angezeigte Zeile, um redundante ShowAt-Calls zu
    // vermeiden wenn die Maus innerhalb derselben Zeile bewegt wird.
    FHoveredLine   : Integer;
    // Pfad der zuletzt von PaintLine gemalten Datei. Notwendig fuer den
    // Tab-Switch-Detection-Pfad: wenn der User auf einen anderen Editor-Tab
    // wechselt, feuert PaintLine fuer den neuen Pfad. Differenz zu
    // FLastPaintedFile -> FRenderedRects (Hit-Test-Daten der alten Datei)
    // sind stale und muessen vor dem ersten Mouse-Move geleert werden,
    // sonst zeigt das Hover-Overlay den Befund der vorigen Datei auf einer
    // unrelated Zeile der neuen Datei.
    FLastPaintedFile : string;
    // Nachfuellen des Trefferspeichers nach einem Fehltreffer (siehe
    // EditorMouseMove). Ersetzt FLastInvalidateTick: die 500-ms-Drossel
    // allein liess JEDEN Fehltreffer einen Voll-Repaint ausloesen, und
    // jeder Voll-Repaint startet die Blinkphase des Carets neu
    // (Caret-Untersuchung 2026-10-12, H1/F1). Jetzt hoechstens einmal je
    // Sichtzustand - Vertrag und Begruendung in uHitCacheRepair.
    FHitRepair : THitCacheRepair;
    // Kopie von FHitRepair vor dem letzten NoteFullRepaintRequested, fuer
    // RetractFullRepaintRequest (M-F1b): der Record ist klein, die Kopie
    // exakt - ein "Pending := False" verloere eine aeltere Anforderung.
    FHitRepairBeforeRequest : THitCacheRepair;
    FRequestNoted           : Boolean;
    // Buendelt den Re-Invalidate nach dem Scrollen. Eine Mausrad-Raste
    // liefert mehrere Scroll-Ereignisse; ohne Buendelung kostet jedes
    // davon einen zusaetzlichen Voll-Repaint. Siehe EditorScrolled.
    FScrollSettle : TTimer;
    // Laufzeit-Log ([Diagnostics] EditorPerfLog, uEditorPerfLog): je
    // Malrunde BeginPaint..EndPaint die Wanduhr, die Zeit in den eigenen
    // Rueckrufen und wie viele Zeilen und Gutter-Zeilen sie malten. FPerfOn
    // setzt BeginPaint; ohne Schalter fragt niemand die Uhr.
    FPerfOn      : Boolean;
    FPerfStart   : Int64;
    FPerfOwn     : Int64;      // Stempel-Ticks in PaintLine/PaintGutter
    FPerfLines   : Integer;
    FPerfGutters : Integer;
    FPerfDeco    : Integer;    // Aufrufe von PaintMarkDecorations
    FPerfDecoT   : Int64;      // Stempel-Ticks darin
    FPerfFrame   : Int64;      // Beginn der letzten Malrunde mit Zeilen ('frame')
    procedure PaintLineCore(const Rect: TRect; const Stage: TPaintLineStage;
      const BeforeEvent: Boolean; var AllowDefaultPainting: Boolean;
      const Context: INTACodeEditorPaintContext);
    procedure PaintGutterCore(const Rect: TRect; const Stage: TPaintGutterStage;
      const BeforeEvent: Boolean; var AllowDefaultPainting: Boolean;
      const Context: INTACodeEditorPaintContext);
    procedure EndPaintCore(const Editor: TWinControl);
    procedure EditorScrolledCore(const Editor: TWinControl);
    // Beide Fassungen von EditorMouseDown/-Up landen hier (ACanSwallow:
    // die 370er mit Handled). Erst die gemalte Birne (uIDEFindingBulb),
    // dann - beim Druecken - der bisherige Weg (MouseDownCore).
    procedure HandleEditorMouse(const Editor: TWinControl;
      Button: TMouseButton; Shift: TShiftState; X, Y: Integer;
      ADown, ACanSwallow: Boolean; var Handled: Boolean);
    procedure MouseDownCore(const Editor: TWinControl; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    // Gutter-Stufe pgsEndPaint: die gemalte Gluehbirne
    // (uIDEFindingBulb.FindingBulbPaintGutter), Laufzeit als 'bulb.paint'.
    procedure PaintBulbStage(const ASegment: TRect;
      const Context: INTACodeEditorPaintContext);
    procedure DoHoverWatch(Sender: TObject);
    // Feuert einmal, wenn die Scroll-Bewegung steht.
    procedure DoScrollSettled(Sender: TObject);
    // Findet welche markierte Zeile die Maus aktuell trifft. Liefert -1
    // wenn keine Zeile getroffen wird.
    function HitTestLine(X, Y: Integer): Integer;
    // Berechnet Geometrie + ruft GAnnotationOverlay.ShowAt fuer eine
    // bestimmte markierte Zeile. Wird vom Hover-Pfad (EditorMouseMove,
    // wenn die User-Option ShowOnHover aktiv ist) UND vom Click-Pfad
    // (EditorMouseDown, immer wenn der User auf eine markierte Zeile
    // klickt) genutzt. Setzt FHoveredLine + FHoverWatch-Timer.
    procedure ShowOverlayForLine(AHitLine: Integer);
    // Liest den Modulcache GShowOnHover, NICHT die INI - die Funktion
    // sitzt im MouseMove-Pfad und wird pro Maus-Nachricht ueber einer
    // Ankerzeile gefragt. Ein Toggle in Tools > Options wirkt trotzdem
    // sofort: die Options-Seite schiebt den neuen Wert ueber
    // RefreshShowOnHoverCache nach (per WERT, weil SaveToSettings vor dem
    // INI-Write laeuft). Hier stand bis 2026-08-19 noch "Settings frisch
    // lesen" aus der Zeit vor dem Cache.
    function IsShowOnHoverEnabled: Boolean;
    // True wenn der Cursor (Screen-Koordinaten) gerade ueber dem
    // GAnnotationOverlay-Fenster steht. Wird vor jedem HideOverlay-Aufruf
    // gefragt - sonst koennte der User den Close-[x]-Button nicht klicken,
    // weil das Overlay beim Mouse-Leave der Codezeile sofort verschwindet,
    // BEVOR die Maus den Overlay-Bereich erreicht.
    function IsCursorOverOverlay: Boolean;
    // Sichtzustand des Editors fuer uHitCacheRepair: TopRow und LeftColumn
    // aus der IOTAEditView. Nur aus EditorMouseMove (nach der Drossel) und
    // EndPaint (nach einer Anforderung) gerufen, nie je Zeile.
    function HitCacheKeyOf(const Editor: TWinControl): THitCacheViewKey;
    // Fehltreffer der Maus: True heisst "jetzt EINEN Voll-Repaint".
    function WantsHitCacheRepair(const Editor: TWinControl): Boolean;
    // Leerer Trefferspeicher bei vorhandenen Marken: Reparatur wie beim
    // Fehltreffer (M-F1a).
    procedure RepairEmptyHitCache(const Editor: TWinControl);
    // True, wenn InvalidateTopEditor den Editor des Trefferspeichers
    // erreicht (FSavedEditor ist der oberste Editor oder noch keiner).
    function RepaintReachesSavedEditor: Boolean;
    // Groesse oder Faltung des Editors haben sich geaendert: der
    // Trefferspeicher kann veraltet sein, obwohl TopRow gleich blieb.
    procedure NoteEditorViewChanged(const Editor: TWinControl);
    // PaintLine einer markierten Zeile: andere Zeichenmasse im selben
    // Editor (Strg+Mausrad-Zoom, neue Schrift) machen die gecachten
    // Rechtecke ungueltig, obwohl TopRow und LeftColumn gleich bleiben.
    procedure NoteCharMetrics(const Editor: TWinControl;
      ACharHeight, ACharWidth: Integer);
  protected
    // INTACodeEditorEvents — nur BeginPaint/EndPaint/PaintLine relevant.
    procedure EditorScrolled(const Editor: TWinControl; const Direction: TCodeEditorScrollDirection);
    procedure EditorResized(const Editor: TWinControl);
    procedure EditorElided(const Editor: TWinControl; const LogicalLineNum: Integer);
    procedure EditorUnElided(const Editor: TWinControl; const LogicalLineNum: Integer);
    procedure EditorMouseDown(const Editor: TWinControl; Button: TMouseButton; Shift: TShiftState; X, Y: Integer); overload;
    procedure EditorMouseMove(const Editor: TWinControl; Shift: TShiftState; X, Y: Integer);
    procedure EditorMouseUp(const Editor: TWinControl; Button: TMouseButton; Shift: TShiftState; X, Y: Integer); overload;
    {$IF CompilerVersion >= 37.0}
    // INTACodeEditorEvents370 (Delphi 13): Klick schluckbar. Tasten und
    // Caret-Ereignisse fordert AllowedEvents nicht an (kein
    // cevKeyboardEvents) - die drei Rueckrufe sind leer.
    procedure EditorMouseDown(const Editor: TWinControl; Button: TMouseButton; Shift: TShiftState; X, Y: Integer; var Handled: Boolean); overload;
    procedure EditorMouseUp(const Editor: TWinControl; Button: TMouseButton; Shift: TShiftState; X, Y: Integer; var Handled: Boolean); overload;
    procedure EditorKeyDown(const Editor: TWinControl; Key: Word; Shift: TShiftState; var Handled: Boolean);
    procedure EditorKeyUp(const Editor: TWinControl; Key: Word; Shift: TShiftState; var Handled: Boolean);
    procedure EditorSetCaretPos(const Editor: TWinControl; X, Y: Integer);
    {$IFEND}
    procedure BeginPaint(const Editor: TWinControl; const ForceFullRepaint: Boolean);
    procedure EndPaint(const Editor: TWinControl);
    // Streifen + Infobar einer markierten Zeile - aus PaintLine gezogen.
    // ASegment: das Rechteck des PaintLine-Aufrufs; gemalt wird nur, was
    // es schneidet (uHintTextLayout.DecoPartsForSegment).
    procedure PaintMarkDecorations(
      const Context: INTACodeEditorPaintContext;
      const ASegment, ACodeRect: TRect; ALine, ATextEndX: Integer);
    // Weiche der Ankerzeilen-Annotation: Nur-Text-Hint (transparent,
    // Rechteck-Cache fuer den Klick-Treffer) oder Mini-Infobar - aus
    // PaintMarkDecorations gezogen (Komplexitaets-Schwelle).
    procedure PaintAnchorBadge(
      const Context: INTACodeEditorPaintContext; const AMark: TFindingMark;
      AStripeCol: TColor; const ACodeRect: TRect; ALine, ATextEndX: Integer);
    // Klick-Treffer gegen die gezeichneten Text-Hints: ein DOPPELKLICK auf
    // denselben Hint verwirft den Fund (RemoveMark loest Bereiche auf und
    // invalidiert selbst); ein Einfachklick merkt sich nur den Treffer.
    procedure DismissTextHintAt(X, Y: Integer; Shift: TShiftState);
    // Raeumt die in PaintLine eingesammelten bearbeiteten Fundzeilen ab.
    // Aus EndPaint gezogen - der eigene Detektor meldete die Routine
    // sonst als zu komplex (zerlegt statt unterdrueckt, wie schon bei
    // PaintMarkDecorations).
    procedure SweepEditedLines;
    // Wirft die Zeilentext-Schnappschuesse der aktuellen Datei weg. Vertrag
    // und Begruendung am Rumpf.
    procedure ForgetSnapshotsAround(ALine: Integer);
    procedure PaintLine(const Rect: TRect; const Stage: TPaintLineStage;
      const BeforeEvent: Boolean; var AllowDefaultPainting: Boolean;
      const Context: INTACodeEditorPaintContext);
    procedure PaintGutter(const Rect: TRect; const Stage: TPaintGutterStage;
      const BeforeEvent: Boolean; var AllowDefaultPainting: Boolean;
      const Context: INTACodeEditorPaintContext);
    procedure PaintText(const Rect: TRect; const ColNum: SmallInt; const Text: string;
      const SyntaxCode: TOTASyntaxCode; const Hilight, BeforeEvent: Boolean;
      var AllowDefaultPainting: Boolean; const Context: INTACodeEditorPaintContext);
    function AllowedEvents: TCodeEditorEvents;
    function AllowedGutterStages: TPaintGutterStages;
    function AllowedLineStages: TPaintLineStages;
    function UIOptions: TCodeEditorUIOptions;
  public
    constructor Create;
    destructor Destroy; override;
    procedure ResetState;  // Zustand leeren wenn Selektion aufgehoben wird
    // PUBLIC fuer TFindingHighlighter.InvalidateAllLines: ein Voll-Repaint
    // ist angefordert. Erreicht er FSavedEditor, fuellt er den
    // Trefferspeicher wie eine Reparatur - der naechste EndPaint bestaetigt
    // ihn, ein Fehltreffer danach malt nicht noch einmal (uHitCacheRepair).
    // VOR dem InvalidateTopEditor zu rufen (M-F1b, Review 2026-10-14):
    // malt die IDE synchron, laeuft EndPaint sonst vor dem Vormerken und
    // bestaetigt nichts. Wirft der Aufruf danach, nimmt
    // RetractFullRepaintRequest das Vormerken zurueck.
    procedure NoteFullRepaintRequested;
    // Stellt den Stand vor dem letzten NoteFullRepaintRequested wieder her
    // (kein Repaint gekommen - die Anforderung darf nicht stehen bleiben).
    // Wirkt nur zwischen Note und Commit; sonst nichts.
    procedure RetractFullRepaintRequest;
    // Der Aufruf nach NoteFullRepaintRequested lief durch: die gemerkte
    // Kopie ist ab hier veraltet, ein spaeteres Retract darf sie nicht mehr
    // zurueckspielen (Review Woche G04-09).
    procedure CommitFullRepaintRequest;
    // PUBLIC fuer TFindingHighlighter.OnLineMoved: Marken sind gewandert,
    // die gecachten Rechtecke koennen an falschen Zeilen haengen.
    procedure NoteMarksMoved;
  end;

  // Marker einer einzelnen Datei: Line -> Mark-Daten.
  TFileMarks = TDictionary<Integer, TFindingMark>;

  // Per-File-Slot fuer den Save-Auto-Clear-Notifier. IOTAModule + Cookie
  // werden beim Detach gebraucht; den Notifier selbst halten wir als
  // strong ref am Leben (der Cookie alleine reicht nicht, ohne ref wuerde
  // der TNotifierObject-Refcount auf 0 sinken und das Objekt freigegeben).
  TSaveNotifierSlot = record
    Module    : IOTAModule;
    Notifier  : IOTAModuleNotifier;
    Cookie    : Integer;
  end;

  // Per-File-Slot fuer den IOTAEditLineTracker. Der Tracker laesst die IDE
  // unsere Marker-Line-Nummern automatisch durch User-Edits mitwandern -
  // beim Insert/Delete oberhalb einer markierten Zeile feuert die IDE
  // LineChanged(Old, New, Data). Tracker + Notifier sind beide an einen
  // konkreten IOTAEditBuffer gebunden; geht das Buffer (Tab-Close), wird
  // der Slot beim naechsten Detach geleert.
  //
  // Detach-Strategie: der IDE-interne Tracker indiziert Eintraege neu
  // (Add/Remove/Shift), waehrend wir die Indices halten. Deshalb merken
  // wir uns NICHT die Indices sondern die Data-Tags (= Line zur Add-Zeit).
  // Detach scannt den Tracker und loescht alle Eintraege deren Data zu
  // einem unserer Tags passt - das ueberlebt Foreign-Plugin-Edits in
  // demselben Tracker.
  TLineTrackerSlot = record
    // KEIN IOTAEditBuffer-Feld (2026-07-20): der Buffer wird nur beim
    // Attach lokal gebraucht (GetEditLineTracker); ihn persistent zu
    // halten verlaengerte die Editor-Buffer-Lebensdauer ueber den
    // ProjectGroup-Close hinaus (TOTAClass.BeforeDestruction-Risiko).
    Tracker      : IOTAEditLineTracker;
    Notifier     : IOTAEditLineNotifier;
    NotifierIdx  : Integer;
    DataTags     : TList<IntPtr>;
  end;

  TFindingHighlighter = class
  private
    // Multi-File-Marker-Storage: normalisierter Pfad -> TFileMarks.
    // Vorher: FActiveFile + FMarks (genau eine Datei). Jetzt traegt der
    // Highlighter Markierungen fuer beliebig viele Dateien gleichzeitig,
    // so dass der User beim Tab-Wechsel sofort die Befunde der neuen
    // Datei sieht ohne dass irgendwer SetActiveFile aufrufen muss.
    FMarksByFile     : TObjectDictionary<string, TFileMarks>;
    // 1-Slot-Memo fuer NormalizePath. Beim Scrollen kommt derselbe
    // Pfad hunderte Male hintereinander - siehe Kommentar an
    // NormalizePath.
    FNormRaw         : string;
    FNormKey         : string;
    // Save-Auto-Clear: pro markierter Datei wird ein IOTAModuleNotifier
    // angehaengt der bei AfterSave die Marker dieser Datei loescht
    // (Fallback fuer Faelle in denen der LineTracker nicht greift -
    // z.B. external file modification).
    // Key ist NormalizePath(filename); leerer Slot = keine Datei dieses
    // Namens aktuell im Editor offen (Attach scheitert dann still).
    FSaveNotifiers   : TDictionary<string, TSaveNotifierSlot>;
    // Live-Line-Tracking: pro markierter Datei ein IOTAEditLineTracker +
    // IOTAEditLineNotifier. Damit wandern Marker waehrend des Tippens mit
    // (Insert/Delete oberhalb shifted die Line-Nummer in FMarksByFile).
    FLineTrackers    : TDictionary<string, TLineTrackerSlot>;
    FEditorEvents    : INTACodeEditorEvents;  // haelt Refcount am Leben
    // Lebensdauer haengt an der Interface-Referenz FEditorEvents
    // (INTACodeEditorEvents), die das Objekt refcounted haelt und
    // freigibt - ein eigenes Free waere ein Double-Free. (Der frueher
    // noetige noinspection-MemoryLeak-Marker entfiel 2026-08-08: das
    // SCA001-Ownership-Gate erkennt die Interface-Uebergabe inzwischen
    // auch bei Feldern.)
    //
    // 2026-08-16 meldete SCA001 hier erneut, 2026-08-17 geklaert und
    // behoben - die erste Vermutung war falsch. Das Ownership-Gate ist NICHT
    // blind geworden: gemeldet hat hier nie uLeakDetector2, sondern
    // uFieldLeak (beide liegen unter fkMemoryLeak). uFieldLeak hatte das
    // Interface-Refcount-Praedikat schlicht nie gerufen; die Klasse war fuer
    // FELDER seit jeher offen und wurde erst sichtbar, als die Parser-Fixes
    // der Stufe A den Konstruktor vollstaendig parsbar machten. uFieldLeak
    // ruft das Praedikat jetzt - ein Marker ist hier nicht mehr noetig.
    FEditorEventsObj : TFindingEditorEvents;   // Refcount via FEditorEvents (siehe Create)
    FEditorEventsIdx : Integer;               // Index aus AddEditorEventsNotifier; -1 = nicht registriert
    function NormalizePath(const APath: string): string;
    // Save-Notifier-Verwaltung. Attach scheitert still wenn die Datei
    // (noch) nicht als IOTAModule offen ist - das ist OK, beim naechsten
    // Editor-Open kommt SetAllFindings ja sowieso erneut.
    procedure AttachSaveNotifier(const AKey: string);
    procedure DetachSaveNotifier(const AKey: string);
    procedure DetachAllSaveNotifiers;

    // Line-Tracker-Verwaltung. Attach holt den IOTAEditLineTracker des
    // Buffers + registriert pro markierter Zeile ein Tracker.AddLine plus
    // einen LineNotifier der LineChanged() in OnLineMoved umsetzt.
    // Rebuild wirft den alten Slot weg und baut neu auf - noetig wenn
    // sich der Marker-Set fuer eine Datei aendert (SetAllFindings /
    // ReplaceMarksForFile).
    procedure AttachLineTracker(const AKey: string);
    procedure DetachLineTracker(const AKey: string);
    procedure DetachAllLineTrackers;
    procedure RebuildLineTracker(const AKey: string);
    // Group-Synthese aus einer (file, line)-Gruppe in eine TFindingMark.
    // Geteilt zwischen SetAllFindings (Multi-File-Variante) und
    // ReplaceMarksForFile (Single-File-Variante) - vorher 80% duplizierter
    // Code (Dedup -> Sort -> Single-vs-Multi-Mark-Synthese).
    function BuildMarkForLineGroup(Group: TList<TFindingMarkEntry>): TFindingMark;
    // Loest Mehrzeilen-Befunde eines fertigen Buckets in Einzelzeilen-Marks
    // auf. MUSS nach BuildMarkForLineGroup laufen - Begruendung am Rumpf.
    procedure ApplySpanCoverage(Bucket: TFileMarks);
  public
    // PUBLIC fuer TFindingEditorEvents — forciert Repaint aller markierten
    // Zeilen via InvalidateTopEditor (EIN Call fuer den ganzen sichtbaren
    // Editor statt einem pro Marker, siehe Perf-Kommentar in der
    // Implementation). Wird in EditorScrolled gerufen damit FRenderedRects
    // nach dem Scroll wieder vollstaendig ist. Meldet den Aufruf als
    // Reparatur des Trefferspeichers, sofern er FSavedEditor erreicht
    // (NoteFullRepaintRequested, F1).
    procedure InvalidateAllLines;
    // PUBLIC fuer TLineTrackerNotifier — wird gerufen wenn die IDE einen
    // unserer Tracker.AddLine-Eintraege als geshifted meldet. ANewLine=-1
    // (oder 0) heisst "Zeile wurde geloescht", sonst ist es die neue
    // Position. Re-keyt FMarksByFile[AFile] entsprechend und triggert
    // Repaint.
    procedure OnLineMoved(const AFile: string;
      AOldLine, ANewLine: Integer);
    // PUBLIC fuer TFindingEditorEvents.PaintLine — lazy-Attach Hook. Wird
    // pro markierter Zeile gerufen die gerade gemalt wird; ist der Tracker
    // schon angehaengt, ist's ein O(1)-No-Op. Sonst attache jetzt, wo
    // wir wissen dass die Datei wirklich in einem Editor offen ist.
    procedure EnsureLineTracker(const AFileName: string);
    // Wird vom Save-Notifier (IOTAModuleNotifier.Destroyed) gerufen wenn ein
    // Modul zerstoert wird - Tab-Close ODER Projektgruppen-Close beim IDE-
    // Beenden. Gibt unsere gehaltenen Editor-Referenzen (Tracker/Notifier
    // im Line-Tracker-Slot, IOTAModule im Save-Slot) SOFORT frei, damit beim
    // anschliessenden TEditBuffer.Destroy der IDE-interne "TEditSource
    // Referenzzaehler = 1"-Assert nicht feuert (Crash beim IDE-Schliessen).
    procedure OnModuleDestroyed(const AKey: string);
    // BUGFIX 2026-07-20: Wird vom zentralen IOTAIDENotifier bei
    // ofnFileClosing gerufen (feuert pro Modul AUCH beim ProjectGroup-
    // Close/-Wechsel via WMCopyData). Loest die per-File-OTA-Anhaenge
    // (Line-Tracker + Save-Notifier) SOFORT, bevor der EditBuffer stirbt,
    // und raeumt die VCL-Seite (Hover-Timer/EditControl-Pointer, Overlay-
    // Parent) fuer Dateien mit Marks. Belt-and-Suspenders zusaetzlich zu
    // OnModuleDestroyed - deckt auch Pfade, in denen die per-File-
    // Destroyed-Callbacks bereits abgemeldet wurden.
    procedure HandleFileClosing(const AFileName: string);

    /// <summary>
    ///   Rechnet die Streifenfarbe ALLER vorhandenen Marken neu und loest
    ///   einen Repaint aus. Wird beim Theme- und Farbschema-Wechsel gerufen.
    /// </summary>
    /// <remarks>
    ///   TFindingMark.Color wird zur SCAN-Zeit eingefroren (uIDEAnalyserForm
    ///   setzt Entry.Color := EditorAccent(DispSev, ...)). Ohne diesen
    ///   Aufruf behalten bereits gesetzte Marken ihre alte Farbe bis zum
    ///   naechsten Scan - man schaltet auf Dunkel um und die Marker bleiben
    ///   auf der Helligkeit von vorhin.
    ///
    ///   Die Neuberechnung ist verlustfrei: Severity liegt an der Marke,
    ///   und Entry.Color und Entry.Severity stammen an der Setzstelle aus
    ///   demselben DispSev. Es wird also genau das gerechnet, was ein neuer
    ///   Scan auch rechnen wuerde.
    ///
    ///   BEWUSST HIER und nicht im Zeichenpfad: eine einmalige Schleife beim
    ///   Theme-Wechsel ist billiger als eine Farbaufloesung pro markierter
    ///   Zeile pro Repaint - und PaintLine ist der Pfad, der diesem Projekt
    ///   schon eine spuerbare Bremse eingebracht hat.
    /// </remarks>
    procedure RecolorAllMarks;

    // Setzt den Zustand des Editor-Event-Objekts zurueck (Hit-Test-
    // Caches, Hover). Fuer den Moduswechsel der Nur-Text-Variante: die
    // Caches des alten Modus duerfen den neuen nicht ueberleben
    // (Klick-Geister). Duennes Public-Pendant zum internen ResetState,
    // Muster HandleFileClosing.
    procedure ResetEditorEventState;

    constructor Create;
    destructor Destroy; override;

    // Setzt die komplette Marker-Liste fuer ALLE Dateien atomar. Eintraege
    // werden intern nach FileName gruppiert; ein einziger Aufruf reicht
    // pro Analyse-Run / Filter-Wechsel. AEntries[i].FileName muss gesetzt
    // sein (leerer FileName -> Eintrag wird geskippt).
    procedure SetAllFindings(const AEntries: array of TFindingMarkEntry);
    // Pro-File-Variante: ERSETZT NUR die Marker fuer AFileName, alle
    // anderen Dateien bleiben unangetastet. Wird vom Silent-Scan-Pfad
    // (Auto-Scan bei Tab-Wechsel, Reload-Button) genutzt - sonst wuerde
    // jeder Single-File-Scan die Marker aller anderen Dateien wegfegen.
    // Wenn AEntries leer ist, wird der File-Eintrag in FMarksByFile
    // entfernt (= dieselbe Wirkung wie ClearFile).
    procedure ReplaceMarksForFile(const AFileName: string;
      const AEntries: array of TFindingMarkEntry);
    procedure Clear;

    // Loescht alle Marker fuer EINE Datei. Wird vom Save-Auto-Clear
    // gerufen (Edit+Save invalidiert Zeilen-Nummern). Idempotent;
    // unbekannte Datei = no-op. Triggert Repaint im sichtbaren Editor.
    procedure ClearFile(const AFileName: string);

    // Loescht einen einzelnen Marker (Datei + Zeile). Wird vom [x]-Button
    // im Hover-Overlay gerufen (User dismissed eine spezifische Markierung).
    // Idempotent; unbekannte Datei/Zeile = no-op. Triggert Repaint.
    procedure RemoveMark(const AFileName: string; ALineNo: Integer);

    // Mengen-Variante fuer den Sweep bearbeiteter Fundzeilen (Review
    // 2026-08-21). Sie ist NICHT nur Bequemlichkeit: RemoveMark zahlt je
    // Aufruf einen kompletten Neuaufbau des IOTAEditLineTracker der Datei
    // (RebuildLineTracker = Detach + Attach, also Modul-Scan ueber
    // ModuleFileEditors, RemoveNotifier, N x Tracker.Delete, AddNotifier,
    // N x Tracker.AddLine) plus ein InvalidateAllLines und ein ResetState.
    // Ein Mehrzeilen-Befund liefert dem Sweep aber leicht mehrere stale
    // Zeilen auf einmal - das waere N-mal dieselbe schwere OTA-Chirurgie
    // im selben Zeichendurchgang. Hier faellt sie genau EINMAL an,
    // nachdem alle Zeilen aus dem Bucket sind.
    //
    // Zeilen, die es nicht (mehr) gibt, werden still uebergangen; ist am
    // Ende nichts entfernt worden, unterbleiben auch Invalidate, Overlay-
    // Hide und ResetState.
    procedure RemoveMarks(const AFileName: string;
      const ALines: TArray<Integer>);

    // True wenn IRGENDEINE Datei Marker hat.
    function HasMarks: Boolean;
    // True wenn die spezifische Datei (normalisierter Pfad-Vergleich)
    // mindestens einen Marker hat.
    function HasMarksForFile(const AFileName: string): Boolean;
    function ShouldHighlight(const AFilePath: string; ALine: Integer): Boolean;
    // PUBLIC fuer TFindingEditorEvents.PaintLine (Konzept 2026-08-09,
    // Ziel 2). Nimmt beim ERSTEN Anblick einer markierten Zeile den
    // Schnappschuss ihres Textes und meldet ab dann jede Abweichung -
    // True heisst "bearbeitet, Marke abraeumen". Der Aufrufer raeumt in
    // EndPaint ab, nicht sofort: RemoveMark waehrend des Malens
    // veraendert das Dictionary, aus dem gemalt wird.
    //
    // Unbekannte Datei oder unmarkierte Zeile liefern False - der
    // Zeichenpfad fragt nur fuer markierte Zeilen, ein Fehlschlag ist
    // also ein Wettlauf mit einem neuen Scan und kein Grund, irgendetwas
    // zu loeschen.
    function NoteLineText(const AFile: string; ALine: Integer;
      const AText: string): Boolean;

    // Wirft die Zeilentext-Schnappschuesse EINER Datei weg. Der naechste
    // Zeichendurchgang nimmt sie neu. Gerufen, wenn sich der Faltzustand
    // aendert - dann sagt ein alter Schnappschuss nichts mehr ueber eine
    // Bearbeitung aus.
    procedure ForgetLineSnapshots(const AFile: string);
    // Liefert die Annotation-Texte fuer eine markierte Zeile in einer
    // bestimmten Datei. False wenn die Datei keine Marks hat oder die
    // Zeile nicht markiert ist.
    function TryGetMark(const AFile: string; ALine: Integer;
                        out AMark: TFindingMark): Boolean;
  end;

var
  GHighlighter : TFindingHighlighter = nil;
  // Zusaetzlicher ofnFileClosing-Abonnent (Welle 1, 2026-07-20):
  // uIDEWatchMode haengt sich hier ein, ohne dass diese Unit uIDEWatchMode
  // kennen muss (kein uses-Zyklus). Der TFileClosingNotifier ruft ihn NACH
  // GHighlighter.HandleFileClosing; Setzen/Nilen uebernimmt
  // RegisterWatchMode/UnregisterWatchMode.
  GFileClosingSubscriber : TProc<string> = nil;
  // Theme-Abo des Highlighters (Refcount-RAII). Auf nil setzen meldet ab -
  // siehe RegisterLineHighlighter / UnregisterLineHighlighter.
  GThemeSub : IInterface = nil;

procedure RegisterLineHighlighter;
procedure UnregisterLineHighlighter;

// Modulcache fuer [UI] OverlayTextOnly. PaintLine ist der heisseste Pfad
// des Plugins - ein INI-Zugriff pro Repaint verbietet sich (Muster
// GCachedEditorScheme in uAnalyserTheme).
//   * Ohne Parameter: frisch aus der analyser.ini lesen (Plugin-Start,
//     WarmUpCaches-Element).
//   * Mit Wert: direkt setzen - fuer die Options-Seite, deren
//     SaveToSettings VOR dem Schreiben der INI laeuft (ein INI-Read dort
//     laese den ALTEN Wert; gleiche Falle, gleiches Muster wie
//     RefreshEditorColorSchemeCache mit Wert-Uebergabe).
procedure RefreshTextOnlyHintCache; overload;
procedure RefreshTextOnlyHintCache(AValue: Boolean); overload;

// Modulcache fuer [UI] OverlayShowOnHover - gleicher Grund, gleiches
// Muster. IsShowOnHoverEnabled las den Wert bis 2026-08-18 bei JEDER
// Mausbewegung ueber einer Ankerzeile frisch aus der INI
// (QuickReadBool -> ResolvedConfigPath + TMemIniFile.Create, also eine
// vollstaendige Ladung der ~20-KB-Datei pro Nachricht; bei umgeleitetem
// APPDATA mit Netz-Roundtrip). QuickReadBool warnt im eigenen Kopf genau
// davor.
//
// Der Cache wird beim Plugin-Start gefuellt und beim Speichern der
// Options-Seite nachgezogen (Checkbox chkOverlayShowOnHover in
// uIDESCAOptions - die erste Fassung dieses Kommentars bestritt deren
// Existenz; Review 2026-08-18). Eine Hand-Aenderung an der INI wirkt ab
// dem naechsten Start - derselbe Handel, den der TextOnly-Cache eingeht.
procedure RefreshShowOnHoverCache; overload;
procedure RefreshShowOnHoverCache(AValue: Boolean); overload;

const
  // Obergrenze fuer die Zeilen, die EIN Befund markieren darf. Reine
  // Schadensbegrenzung gegen ein fehlerhaftes EndLine, kein fachliches
  // Limit. Der Wert ist bewusst weit ueber allem angesetzt, was eine
  // Bereichsmarkierung noch sinnvoll macht - wer 500 Zeilen hervorhebt,
  // hebt nichts mehr hervor. Greift die Grenze, ist das ein Datenfehler
  // und keine Darstellungsfrage. Oeffentlich seit 2026-10-14: dieselbe
  // Schranke deckelt in uIDEAnalyserForm.FindingsAtEditorLine, wie weit
  // ein Fund fuer Kontextmenue und Gluehbirne reicht.
  MAX_SPAN_LINES   = 500;

implementation

// noinspection-file BeginEndRequired, CanBeClassMethod, CanBeUnitPrivate, ClassPerFile, ConcatToFormat, ConsecutiveSection, CyclomaticComplexity, DeepNesting, EmptyExcept, EmptyMethod, GodClass, GroupedDeclaration, LargeClass, LongMethod, LongParamList, MagicNumber, MultipleExit, NestedRoutine, NestedTry, PublicMemberWithoutDoc, RedundantJump, TooLongLine, UnsortedUses, UnusedParameter, UnusedPublicMember
// OTAPI-Plugin: empty-except schluckt IDE-API-Failures (sonst killt jeder
// transienter OTAPI-Glitch das Plugin). LargeClass/GodClass = IDE-Plugin
// braucht alle Highlight-Routinen in einer Klasse fuer Notifier-Lifecycle.
// MultipleExit = guard-clauses fuer OTAPI-Nil-Checks (Standard-Pattern).

uses
  uAnalyserPalette,     // ACCENT_ERROR als zentrale Stripe-Default-Farbe
  uAnalyserTheme,       // IsLightColor, EnsureHintContrast, Farb-Cache
  uHintTextLayout,      // Kurzform + Kuerzung des Nur-Text-Hints (testbar)
  uIDEEditorIntegration, // NavTrace - ofnFileClosing in der Ablaufspur
  uIDEFindingBulb,      // Gluehbirne an der Caret-Zeile: Editor vormerken, Spur
  uEditorPerfLog,       // Laufzeit-Log [Diagnostics] EditorPerfLog
  uIDETheme,            // Subscribe - Marken beim Theme-Wechsel neu faerben
  uPathNormalize,       // SPOT fuer Pfad-Normalisierung (Cache-Keys)
  System.IniFiles,      // TMemIniFile - Kopf des Laufzeit-Logs (nur lesen)
  uCrashDiag,           // DebugTrace, DescribeException, EStackExhausted (SCA219)
  uRepoSettings;        // OverlayPosition aus [UI]

const
  STRIPE_WIDTH_PX  = 3;
  // M1 (2026-09-20, Nicos Vorgabe): beide Hint-Stufen werden auf diese
  // Zeichenzahl gedeckelt. EIN Ort fuer beide - Level 1 (Breadcrumb im
  // Editor) und Level 2 (Panel) sollen dieselbe Kante haben, sonst
  // wirkt das Aufklappen wie ein Sprung.
  MAX_HINT_CHARS  = 100;
  // (MAX_SPAN_LINES steht seit 2026-10-14 in der Schnittstelle.)
  // Klammer-Enden eines Mehrzeilen-Befundes: Laenge und Dicke der
  // Querbalken auf der ersten und letzten Zeile. Fest in Pixeln, wie
  // STRIPE_WIDTH_PX - die Markierung soll bei jeder Schriftgroesse gleich
  // aussehen und nicht mit dem Text mitwachsen.
  // Breite des senkrechten Strichs im Gutter. Schmaler als der Streifen im
  // Code-Bereich: der Gutter ist eng, und die Klammer soll Zeilennummern
  // und Haltepunkte nicht bedraengen.
  GUTTER_BAR_W      = 2;
  SPAN_CAP_WIDTH_PX = 9;
  SPAN_CAP_THICK_PX = 2;
  // Zone von Streifen UND Kappen ab ACodeRect.Left (die Kappen sind die
  // breiteren) - fuer DecoPartsForSegment.
  DECO_STRIPE_ZONE_PX = SPAN_CAP_WIDTH_PX;

// IsLightColor lag hier wortgleich ein zweites Mal (die andere Kopie stand
// in uIDEAnnotationOverlay) und kommt jetzt aus uAnalyserTheme - dort, wo
// auch BlendColor und die Severity-Farben wohnen. Zwei Kopien einer
// Kontrastregel koennen auseinanderlaufen, ohne dass es auffaellt.

procedure DrawSpanCap(ACanvas: TCanvas; const ACodeRect: TRect;
  AEdge: TSpanCapEdge);
// Querbalken der Bereichs-Klammer: oben auf der ersten, unten auf der
// letzten Zeile. Erwartet einen bereits gesetzten Brush (dieselbe Farbe
// wie der Streifen).
//
// GEKLEMMT auf ACodeRect, senkrecht UND waagerecht.
//
// Senkrecht: bei sehr kleiner Schrift oder gestauchten Zeilen kann die
// Zeilenhoehe unter SPAN_CAP_THICK_PX liegen. Ungeklemmt liefe der Balken
// dann in die Nachbarzeile - und wuerde dort als deren Markierung gelesen.
//
// Waagerecht: die Kappe waechst von SR.Left nach rechts. Ist das
// uebergebene Rechteck schmaler als SPAN_CAP_WIDTH_PX - im Gutter der
// Normalfall, sobald jemand die Zeilennummern abschaltet - liefe sie
// darueber hinaus. Ein Zeichenfehler in der IDE ist teurer als eine um
// zwei Pixel gestutzte Kappe, also wird gestutzt.
var
  SR : TRect;
begin
  SR := ACodeRect;
  SR.Right := SR.Left + SPAN_CAP_WIDTH_PX;
  if SR.Right > ACodeRect.Right then SR.Right := ACodeRect.Right;
  if AEdge = sceTop then
  begin
    SR.Bottom := SR.Top + SPAN_CAP_THICK_PX;
    if SR.Bottom > ACodeRect.Bottom then SR.Bottom := ACodeRect.Bottom;
  end
  else
  begin
    SR.Top := SR.Bottom - SPAN_CAP_THICK_PX;
    if SR.Top < ACodeRect.Top then SR.Top := ACodeRect.Top;
  end;
  if (SR.Bottom > SR.Top) and (SR.Right > SR.Left) then
    ACanvas.FillRect(SR);
end;

type
  // Schnappschuss der Canvas-Attribute, die die Annotations-Zeichner
  // anfassen. Der Editor malt nach uns weiter - Save/Restore ist Pflicht
  // und lag als Kopie in DrawMiniInfoBar UND DrawTextHint; eine Kopie
  // dieser Liste kann still unvollstaendig werden (neues Attribut nur an
  // einer Stelle gesichert), deshalb EIN Record und zwei Helfer.
  TCanvasTextState = record
    BrushColor : TColor;
    BrushStyle : TBrushStyle;
    FontColor  : TColor;
    FontName   : string;
    FontSize   : Integer;
    FontStyle  : TFontStyles;
  end;

function SaveCanvasTextState(ACanvas: TCanvas): TCanvasTextState;
begin
  Result.BrushColor := ACanvas.Brush.Color;
  Result.BrushStyle := ACanvas.Brush.Style;
  Result.FontColor  := ACanvas.Font.Color;
  Result.FontName   := ACanvas.Font.Name;
  Result.FontSize   := ACanvas.Font.Size;
  Result.FontStyle  := ACanvas.Font.Style;
end;

procedure RestoreCanvasTextState(ACanvas: TCanvas;
  const AState: TCanvasTextState);
begin
  ACanvas.Brush.Color := AState.BrushColor;
  ACanvas.Brush.Style := AState.BrushStyle;
  ACanvas.Font.Color  := AState.FontColor;
  ACanvas.Font.Name   := AState.FontName;
  ACanvas.Font.Size   := AState.FontSize;
  ACanvas.Font.Style  := AState.FontStyle;
end;

procedure DrawMiniInfoBar(ACanvas: TCanvas; const AMark: TFindingMark;
  ABgColor: TColor; const ACodeRect: TRect; ATextEndX: Integer);
// Permanente Mini-Inline-Badge rechts vom Code: "<- Type . Severity"
// im Severity-Akzent als Hintergrund + kontrastreicher Schrift.
// Wird bei jedem PaintLine-Tick neu gemalt.
// Position: ATextEndX + 8px Gap; Y zentriert in ACodeRect.
// Wenn der Code so lang ist dass keine 60px mehr passen, wird die
// Badge weggelassen (kein unleserliches Stub).
const
  GAP_AFTER_CODE = 8;
  PAD_H          = 6;
  PAD_V          = 1;
  MIN_BADGE_W    = 60;
var
  Text   : string;
  Icon   : string;
  Sz     : TSize;
  BX, BY : Integer;
  BW, BH : Integer;
  R      : TRect;
  Saved  : TCanvasTextState;
begin
  // Type-Emoji + Badge: '🐞 Bug · Error'. Wenn TypeText unbekannt
  // bleibt der Icon-Prefix leer, dann nur Badge-Text.
  // Astral-Plane-Glyphen (🐞 = D83D DC1E surrogate-pair) werden via
  // OS-Font-Linking (Segoe UI -> Segoe UI Emoji) gerendert.
  Icon := BadgeIcon(AMark.Badge);
  if Icon <> '' then
    Text := Icon + ' ' + AMark.Badge
  else
    Text := AMark.Badge;
  if Trim(Text) = '' then Exit;  // leer

  // Canvas-State sichern (Editor zeichnet danach noch Text - wir
  // duerfen die Font-/Brush-Einstellungen nicht permanent veraendern).
  Saved := SaveCanvasTextState(ACanvas);
  try
    ACanvas.Font.Name  := 'Segoe UI';
    ACanvas.Font.Size  := 8;
    ACanvas.Font.Style := [fsBold];
    Sz := ACanvas.TextExtent(Text);

    BW := Sz.cx + 2 * PAD_H;
    BH := Sz.cy + 2 * PAD_V;
    BX := ATextEndX + GAP_AFTER_CODE;
    BY := ACodeRect.Top + (ACodeRect.Bottom - ACodeRect.Top - BH) div 2;
    if BY < ACodeRect.Top then BY := ACodeRect.Top;
    // 1px mehr Hoehe unten (User-Request) - Text-Position bleibt
    // gleich, nur die Box waechst nach unten. Boden minimal "atmen
    // lassen" damit die Schrift nicht direkt am Rand klebt.
    Inc(BH);

    // Kein Platz mehr fuer eine sinnvolle Badge? -> weglassen.
    if BX + MIN_BADGE_W > ACodeRect.Right then Exit;
    // Width clampen falls Badge ueber Code-Rand laufen wuerde.
    if BX + BW > ACodeRect.Right then
      BW := ACodeRect.Right - BX;

    R := Rect(BX, BY, BX + BW, BY + BH);
    ACanvas.Brush.Color := ABgColor;
    ACanvas.Brush.Style := bsSolid;
    ACanvas.FillRect(R);

    // Auto-Kontrast: Schwarz auf hellem Akzent, Weiss auf dunklem.
    if IsLightColor(ABgColor) then
      ACanvas.Font.Color := clBlack
    else
      ACanvas.Font.Color := clWhite;
    ACanvas.Brush.Style := bsClear;   // transparent fuer Text
    ACanvas.TextOut(BX + PAD_H, BY + PAD_V, Text);
  finally
    RestoreCanvasTextState(ACanvas, Saved);
  end;
end;

var
  GHintFitCache : THintFitCache = nil;   // s. HintFitCache

// Merker fuer DrawTextHint (s. THintFitCache): lebt mit dem Paket, wird
// beim ersten Hint angelegt und in der finalization freigegeben.
function HintFitCache: THintFitCache;
begin
  if not Assigned(GHintFitCache) then
    GHintFitCache := THintFitCache.Create;
  Result := GHintFitCache;
end;

function DrawTextHint(ACanvas: TCanvas; const AMark: TFindingMark;
  AAccent: TColor; const ACodeRect: TRect; ATextEndX: Integer;
  out ADrawnRect: TRect; ACharWidth: Integer = 0): Boolean;
// Nur-Text-Variante der Mini-Infobar (Konzept AnnotationHint_NurText
// 2026-08-09, Weg B): EINE Zeile Text rechts vom Code - und KEIN
// FillRect. Genau das macht den Hint echt transparent: der Editor-
// Hintergrund samt Zeilenhervorhebung und Auswahl bleibt hinter dem
// Text sichtbar (das Fenster-Overlay kann das konstruktionsbedingt
// nicht, s. Konzept par.1.2).
//
// Gezeichnet wird die KURZFORM 'Badge <Em-Dash> Regelname' - laut
// Messung 0.3 (2026-08-12, Median 96 Zeichen) passt der Titel
// mehrheitlich nicht in die Restbreite; er bleibt dem Findings-Panel
// ueberlassen. Farbe = Severity-Akzent mit Mindest-Luminanzabstand zum
// Editor-Hintergrund (EnsureHintContrast) - ohne Balken ist die Farbe
// das einzige Signal des Texts.
//
// True + Rechteck, wenn gezeichnet wurde: das Rechteck ist der
// Klick-Treffer fuer das Verwerfen (Ersatz des Close-Glyphs,
// Entscheidung 3). Bei zu wenig Platz (MIN_HINT_W, Muster MIN_BADGE_W)
// wird gar nicht gezeichnet - nie ein abgeschnittener Rest.
const
  GAP_AFTER_CODE = 8;
  MIN_HINT_W     = 60;
var
  Text  : string;
  Icon  : string;
  Sz    : TSize;
  BX,BY : Integer;
  Verf  : Integer;   // M1: verfuegbare Breite, auf 100 Zeichen gedeckelt
  Saved : TCanvasTextState;
  Stufen: TArray<string>;
  Key   : string;
  Fit   : THintFit;
  Hit   : Boolean;
  Perf  : Boolean;
  T0    : Int64;
  Ev    : TPerfEvent;
begin
  Result     := False;
  ADrawnRect := TRect.Empty;

  Icon := BadgeIcon(AMark.Badge);
  if Icon <> '' then
    Icon := Icon + ' ';
  // Stufe 1 traegt die Fundstellen, Stufe 2 ist die bisherige Kurzform -
  // FitStagedHint nimmt die erste, die in die Restbreite passt, und
  // kuerzt sonst die kuerzeste per Ellipse (bisheriges Verhalten).
  Text := ComposeTextHint(Icon + AMark.Badge, AMark.RuleName);
  if Text = '' then Exit;

  BX := ATextEndX + GAP_AFTER_CODE;
  if BX + MIN_HINT_W > ACodeRect.Right then Exit;

  // Canvas-State sichern (Editor zeichnet danach noch Text - wir
  // duerfen Font-/Brush-Einstellungen nicht permanent veraendern).
  Saved := SaveCanvasTextState(ACanvas);
  try
    // Dieselbe Schrift wie die Mini-Infobar - die Variante soll die
    // Stelle wechseln, nicht die Typografie.
    ACanvas.Font.Name  := 'Segoe UI';
    ACanvas.Font.Size  := 8;
    ACanvas.Font.Style := [fsBold];

    // Kuerzung ueber den testbaren Helfer. Die anonyme Messfunktion
    // allokiert EINE Closure je gezeichnetem Hint und Repaint - bewusst
    // in Kauf genommen: das ist eine Handvoll Allokationen pro Repaint
    // (nur Ankerzeilen), in derselben Groessenordnung wie die String-
    // Konkatenationen dieses Pfads; die Heap-Storm-Lehre betraf eine
    // Closure JE ZELLE eines Grids.
    // M1 (2026-09-20): laengste Stufe ist jetzt der BREADCRUMB
    // (Badge > Regel > Verschachtelungskette). Ohne Kette liefert
    // ComposeBreadcrumbHint die bisherige Kurzform zurueck - fuer
    // die 95 % Regeln ohne Kette aendert sich also nichts.
    // Die Fundstellen-Stufe bleibt dahinter: sie und die Kette
    // schliessen einander aus (SCA015/021 fuehren keine Kette).
    Verf := ACodeRect.Right - BX;
    if (ACharWidth > 0) and (Verf > MAX_HINT_CHARS * ACharWidth) then
      Verf := MAX_HINT_CHARS * ACharWidth;
    Stufen := [ComposeBreadcrumbHint(Icon + AMark.Badge, AMark.RuleName,
                                     AMark.StructureChain),
               ComposeTextHint(Icon + AMark.Badge, AMark.RuleName,
                               FormatRelatedLines(AMark.RelatedLines)),
               Text];
    // Laufzeit (2026-12-18): Messen und Kuerzen nur beim ersten Anblick
    // dieser Stufen bei dieser Breite und Schrift - s. THintFitCache.
    Key := HintFitKey(Verf, ACanvas.Font.Height, Stufen);
    Perf := EditorPerfOn;
    T0 := 0;
    if Perf then
      T0 := EditorPerfStamp;
    Hit := HintFitCache.TryGet(Key, Fit);
    if not Hit then
    begin
      Fit.Text := FitStagedHint(Stufen, Verf,
        function(S: string): Integer
        begin
          Result := ACanvas.TextWidth(S);
        end);
      Fit.Width  := 0;
      Fit.Height := 0;
      if Fit.Text <> '' then
      begin
        Sz := ACanvas.TextExtent(Fit.Text);
        Fit.Width  := Sz.cx;
        Fit.Height := Sz.cy;
      end;
      HintFitCache.Put(Key, Fit);
    end;
    if Perf then
    begin
      Ev := PerfEvent('hint.fit', EditorPerfUs(T0, EditorPerfStamp));
      if Hit then Ev.Cache := 'hit' else Ev.Cache := 'miss';
      EditorPerfEvent(Ev);
    end;
    Text := Fit.Text;
    if Text = '' then Exit;

    Sz.cx := Fit.Width;
    Sz.cy := Fit.Height;
    BY := ACodeRect.Top + (ACodeRect.Bottom - ACodeRect.Top - Sz.cy) div 2;
    if BY < ACodeRect.Top then BY := ACodeRect.Top;

    // KEIN FillRect - der Kern der Variante.
    ACanvas.Brush.Style := bsClear;
    ACanvas.Font.Color  := EnsureHintContrast(AAccent, GCachedEditorBgDark);
    ACanvas.TextOut(BX, BY, Text);

    ADrawnRect := Rect(BX, BY, BX + Sz.cx, BY + Sz.cy);
    Result := True;
  finally
    RestoreCanvasTextState(ACanvas, Saved);
  end;
end;

var
  // [UI] OverlayShowOnHover als Modulcache - Vertrag an der Deklaration von
  // RefreshShowOnHoverCache (interface). Steht BEWUSST hier oben und nicht
  // beim Zwilling GTextOnlyHint weiter unten: IsShowOnHoverEnabled liest ihn
  // direkt darunter, und Delphi verlangt die Deklaration vor der Verwendung.
  // Vorbelegung = derselbe Default, den QuickReadBool bisher benutzt hat,
  // damit ein Aufruf VOR dem ersten Refresh sich unveraendert verhaelt.
  GShowOnHover : Boolean = DEF_OVERLAY_SHOW_ON_HOVER;

function TFindingEditorEvents.IsShowOnHoverEnabled: Boolean;
begin
  // Modulcache statt INI-Read - Begruendung an RefreshShowOnHoverCache.
  // Diese Funktion sitzt im MouseMove-Pfad (EditorMouseMove) und wird pro
  // Maus-Nachricht ueber einer Ankerzeile gefragt.
  Result := GShowOnHover;
end;

var
  // [UI] OverlayTextOnly als Modulcache - Vertrag an der Deklaration von
  // RefreshTextOnlyHintCache (interface).
  // ZWEITE Kopie des Musters "Boolean-INI-Wert als Modulcache, per WERT von
  // der Options-Seite nachgeschoben" - Zwilling ist GShowOnHover weiter
  // oben. Bleibt bewusst dupliziert (Rule of Three); wer eine DRITTE Kopie
  // anlegt, extrahiert stattdessen einen gemeinsamen Halter.
  GTextOnlyHint : Boolean = False;

procedure RefreshShowOnHoverCache;
begin
  GShowOnHover := TRepoSettings.QuickReadBool('UI', 'OverlayShowOnHover',
                                              DEF_OVERLAY_SHOW_ON_HOVER);
end;

// Wie beim TextOnly-Zwilling: der Wert IST die Information - ein
// Zwei-Wert-Enum waere Zeremonie. Anders als dort steht hier KEIN
// '// noinspection BooleanParam': mit Marker meldete der Selbstscan
// UnusedSuppression, ohne ihn meldet er nichts - der Detektor greift an
// dieser Stelle also gar nicht. Ein Marker, der nichts unterdrueckt, ist
// selbst ein Fund.
procedure RefreshShowOnHoverCache(AValue: Boolean);
// Ohne Seiteneffekte - anders als der TextOnly-Zwilling, der beim
// Moduswechsel Overlay und Klick-Rechtecke aufraeumen muss. Hier wechselt
// nur, WANN das Overlay erscheint; ein bereits sichtbares bleibt gueltig.
begin
  GShowOnHover := AValue;
end;

procedure RefreshTextOnlyHintCache;
begin
  GTextOnlyHint := TRepoSettings.QuickReadBool('UI', 'OverlayTextOnly',
                                               DEF_OVERLAY_TEXT_ONLY);
end;

// noinspection BooleanParam
// Der Wert IST die Information (der neue Modus) - er kommt woertlich aus
// TRepoSettings.OverlayTextOnly; ein Zwei-Wert-Enum waere Zeremonie.
procedure RefreshTextOnlyHintCache(AValue: Boolean);
begin
  // MODUSWECHSEL-HOOK (Review 2026-08-13): beim Umschalten darf weder ein
  // sichtbares Fenster-Overlay stehen bleiben (Fenster->Text: niemand
  // versteckte es mehr, der Textmodus kennt kein HideOverlay) noch duerfen
  // die Klick-Rechtecke des Textmodus den Fenster-Modus ueberleben
  // (Text->Fenster->Text: stale Rechtecke waeren sofort wieder scharfe
  // Klick-Ziele). Der Gleichheits-Guard haelt Options-Saves OHNE
  // Moduswechsel frei von Seiteneffekten.
  if GTextOnlyHint = AValue then Exit;
  GTextOnlyHint := AValue;
  if Assigned(GAnnotationOverlay) then
    GAnnotationOverlay.HideOverlay;
  if Assigned(GHighlighter) then
    GHighlighter.ResetEditorEventState;
end;

function GetOverlayPositionSetting: string;
// Liefert [UI] OverlayPosition aus analyser.ini. Frische Read pro Aufruf,
// aber nur einmal pro Hover-Enter (= neue Finding-Zeile) - nicht im
// MouseMove-Hot-Path.
//
// Der Rueckfall bei unlesbarer INI kommt aus DEF_OVERLAY_POSITION statt
// aus einem zweiten Literal: vor J1 (2026-09-20) standen hier
// 'sameline' und in uRepoSettings der Default - zwei Quellen fuer
// dieselbe Aussage, und beim Default-Wechsel faellt genau eine davon
// durchs Raster.
var
  S : TRepoSettings;
begin
  Result := DEF_OVERLAY_POSITION;
  S := TRepoSettings.Create;
  try
    try
      S.Load;
      if S.OverlayPosition <> '' then
        Result := S.OverlayPosition;
    except
      // INI nicht lesbar -> Default-String greift.
    end;
  finally
    S.Free;
  end;
end;

type
  // Per-File-Notifier fuer den Line-Tracker. Wird vom IOTAEditLineTracker
  // gerufen wenn die IDE ein User-Edit als Line-Shift unserer Eintraege
  // erkennt. Wir leiten an GHighlighter.OnLineMoved weiter (FFileName
  // ist Compile-time fest pro Instanz - ein Notifier kennt nur EINE
  // Datei).
  TLineTrackerNotifier = class(TNotifierObject, IInterface,
    IOTANotifier, IOTAEditLineNotifier)
  private
    FFileName : string;       // NormalizePath-form
  protected
    procedure LineChanged(OldLine, NewLine: Integer; Data: IntPtr);
  public
    constructor Create(const ANormalizedFileName: string);
  end;

  // Wird beim Save (durch den IDE-Kern) gerufen. Wir delegieren an
  // GHighlighter.ClearFile damit die Marker dieser Datei verschwinden -
  // sie sind potenziell veraltet weil der User Zeilen verschoben hat.
  //
  // KRITISCH: alle 3 IOTAModuleNotifier-Versionen explizit listen +
  // implementieren (siehe ausfuehrlicher Kommentar in uIDEWatchMode -
  // Delphi 12 fragt via QueryInterface den neusten verfuegbaren Typ ab,
  // sonst AV in coreide290.bpl).
  TSaveAutoClearNotifier = class(TNotifierObject, IInterface,
    IOTANotifier, IOTAModuleNotifier80, IOTAModuleNotifier90,
    IOTAModuleNotifier)
  private
    FFileName : string;   // normalisiert (gleiche Form wie GHighlighter-Keys)
  protected
    // IOTANotifier
    procedure AfterSave;
    procedure BeforeSave;
    procedure Destroyed;
    procedure Modified;
    // IOTAModuleNotifier
    function CheckOverwrite: Boolean;
    procedure ModuleRenamed(const NewName: string); overload;
    // IOTAModuleNotifier80
    function AllowSave: Boolean;
    function GetOverwriteFileNameCount: Integer;
    function GetOverwriteFileName(Index: Integer): string;
    procedure SetSaveFileName(const FileName: string);
    // IOTAModuleNotifier90
    procedure BeforeRename(const OldFileName, NewFileName: string);
    procedure AfterRename(const OldFileName, NewFileName: string);
  public
    constructor Create(const ANormalizedFileName: string);
  end;

{ ---- TLineTrackerNotifier ---- }

constructor TLineTrackerNotifier.Create(const ANormalizedFileName: string);
begin
  inherited Create;
  FFileName := ANormalizedFileName;
end;

procedure TLineTrackerNotifier.LineChanged(OldLine, NewLine: Integer;
  Data: IntPtr);
begin
  try
    // GHighlighter koennte zwischenzeitlich freigegeben sein (Plugin-Unload-
    // Race). Defensiv pruefen wie SaveAutoClear.
    if Assigned(GHighlighter) then
      GHighlighter.OnLineMoved(FFileName, OldLine, NewLine);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TLineTrackerNotifier.LineChanged: ' + DescribeException(E));
  end;
end;

{ ---- TSaveAutoClearNotifier ---- }

constructor TSaveAutoClearNotifier.Create(const ANormalizedFileName: string);
begin
  inherited Create;
  FFileName := ANormalizedFileName;
end;

procedure TSaveAutoClearNotifier.AfterSave;
begin
  // No-op seit 2026-06-20: der Line-Tracker (IOTAEditLineTracker) haelt
  // die Marker-Line-Nummern waehrend des Tippens auf dem aktuellen Stand.
  // Beim Save sind sie bereits korrekt - kein ClearFile mehr noetig.
  // Klasse + AttachSaveNotifier-Infrastruktur bleibt fuer evtl. spaetere
  // Save-Trigger (z.B. Re-Scan-on-Save) stehen.
end;

// IOTANotifier
procedure TSaveAutoClearNotifier.BeforeSave; begin end;
procedure TSaveAutoClearNotifier.Destroyed;
begin
  try
    // Modul wird zerstoert (Tab-Close ODER Projektgruppen-Close beim IDE-
    // Beenden). Unsere gehaltenen Tracker-/IOTAModule-Referenzen fuer
    // diese Datei JETZT freigeben - sonst feuert beim TEditBuffer.Destroy
    // der IDE-interne "TEditSource Referenzzaehler = 1"-Assert (Crash beim
    // IDE-Schliessen nach Navigation). GHighlighter koennte beim Plugin-
    // Unload-Race schon weg sein -> defensiv pruefen.
    if Assigned(GHighlighter) then
      GHighlighter.OnModuleDestroyed(FFileName);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TSaveAutoClearNotifier.Destroyed: ' + DescribeException(E));
  end;
end;
procedure TSaveAutoClearNotifier.Modified;   begin end;
// IOTAModuleNotifier
function  TSaveAutoClearNotifier.CheckOverwrite: Boolean; begin Result := True; end;
procedure TSaveAutoClearNotifier.ModuleRenamed(const NewName: string); begin end;
// IOTAModuleNotifier80
function  TSaveAutoClearNotifier.AllowSave: Boolean;            begin Result := True; end;
function  TSaveAutoClearNotifier.GetOverwriteFileNameCount: Integer; begin Result := 0; end;
function  TSaveAutoClearNotifier.GetOverwriteFileName(Index: Integer): string; begin Result := ''; end;
procedure TSaveAutoClearNotifier.SetSaveFileName(const FileName: string); begin end;
// IOTAModuleNotifier90
procedure TSaveAutoClearNotifier.BeforeRename(const OldFileName, NewFileName: string); begin end;
procedure TSaveAutoClearNotifier.AfterRename (const OldFileName, NewFileName: string); begin end;

{ ---- TFindingHighlighter ---- }

constructor TFindingHighlighter.Create;
begin
  inherited;
  // doOwnsValues: die inneren TFileMarks-Dictionaries werden bei Remove
  // / Clear / Destroy automatisch freigegeben.
  FMarksByFile     := TObjectDictionary<string, TFileMarks>.Create([doOwnsValues]);
  FSaveNotifiers   := TDictionary<string, TSaveNotifierSlot>.Create;
  FLineTrackers    := TDictionary<string, TLineTrackerSlot>.Create;
  FEditorEventsIdx := -1;
  // TFindingEditorEvents erbt TInterfacedObject - der Refcount wird ueber
  // FEditorEvents (INTACodeEditorEvents) gehalten, und das Nil-Setzen in
  // Destroy released das Objekt. Kein expliziter Free noetig.
  FEditorEventsObj := TFindingEditorEvents.Create;
  FEditorEvents    := FEditorEventsObj as INTACodeEditorEvents;
end;

destructor TFindingHighlighter.Destroy;
begin
  FEditorEvents := nil;  // Refcount sinkt; nach RemoveEditorEventsNotifier (in UnregisterLineHighlighter) -> 0 -> Objekt freigegeben
  // ALLE Notifier abmelden BEVOR FMarksByFile weg ist, sonst koennte
  // ein verspaeteter AfterSave/LineChanged-Callback in ein freed Dict
  // greifen. Line-Trackers FIRST (sie referenzieren TList<Integer>
  // die wir mitfreigeben).
  DetachAllLineTrackers;
  FreeAndNil(FLineTrackers);
  DetachAllSaveNotifiers;
  FreeAndNil(FSaveNotifiers);
  FreeAndNil(FMarksByFile);
  inherited;
end;

function TFindingHighlighter.NormalizePath(const APath: string): string;
// Delegiert an die zentrale Implementation (uPathNormalize) damit Cache-
// Keys hier mit denen in Frame + Watch-Mode + Properties-Wrapper matchen.
//
// 1-SLOT-MEMO (2026-08-03, Scroll-Regression). NormalizePathForKey ist
//   LowerCase(StringReplace(APath, '/', '\', [rfReplaceAll])).Trim
// also DREI String-Allokationen je Aufruf. Im Zeichenpfad faellt das
// mehrfach PRO SICHTBARER ZEILE an:
//
//   ShouldHighlight       jede Zeile              1x
//   PaintGutter/TryGetMark jede Zeile             1x   (neu seit 6d74b74)
//   EnsureLineTracker     jede MARKIERTE Zeile    1x
//   TryGetMark (Deko)     jede MARKIERTE Zeile    1x
//
// Zwei Dinge haben das zusammen zur spuerbaren Bremse gemacht: die
// Gutter-Klammer fragt fuer JEDE Zeile, auch unmarkierte, und seit der
// Mehrzeilen-Markierung sind Fortsetzungszeilen ebenfalls Marken - ein
// DuplicateBlock ueber 21 Zeilen macht aus einer markierten Zeile
// einundzwanzig. Beim Scrollen wird der ganze sichtbare Bereich mehrmals
// je Sekunde neu gemalt.
//
// Der Pfad ist waehrend eines Bildaufbaus konstant, das Memo faellt also
// auf EINE Normalisierung je Datei zusammen. Der Vergleich selbst
// allokiert nicht.
//
// KEIN Invalidieren noetig - und das ist der Grund, warum das Memo hier
// sitzt und nicht eine Ebene hoeher: gecacht wird die reine
// Zeichenketten-Umformung, nicht das Ergebnis einer Suche. Sie haengt
// allein am Pfad. Ein Cache auf den BUCKET muesste bei jedem
// SetAllFindings/Clear/ClearFile verworfen werden - und genau das
// vergisst man beim naechsten Umbau.
//
// THREADING: unbedenklich, weil der Highlighter ausschliesslich auf dem
// UI-Thread benutzt wird - der Analyse-Worker liefert seine Ergebnisse per
// Synchronize(DeliverResults), siehe Kopf von uIDEAnalyseRunner. Zwei
// nicht-atomar zusammengehoerende Strings waeren sonst genau die Art
// Zustand, die man nicht teilen darf.
begin
  if (APath <> '') and (APath = FNormRaw) then Exit(FNormKey);
  Result   := uPathNormalize.NormalizePathForKey(APath);
  FNormRaw := APath;
  FNormKey := Result;
end;

procedure TFindingHighlighter.AttachSaveNotifier(const AKey: string);
// AKey ist bereits normalisiert (NormalizePath). Sucht das IOTAModule
// dazu - wenn die Datei nicht im IDE-Editor offen ist, bleibt der Slot
// leer und wir attachen nichts (das ist OK; sobald SetAllFindings das
// naechste mal laeuft - z.B. nach Filter-Wechsel - versuchen wir erneut).
var
  Slot      : TSaveNotifierSlot;
  ModSvc    : IOTAModuleServices;
  Module    : IOTAModule;
  i         : Integer;
  ModFile   : string;
begin
  if FSaveNotifiers.ContainsKey(AKey) then Exit; // schon attached
  if not Supports(BorlandIDEServices, IOTAModuleServices, ModSvc) then Exit;

  Module := nil;
  for i := 0 to ModSvc.ModuleCount - 1 do
  begin
    ModFile := NormalizePath(ModSvc.Modules[i].FileName);
    if ModFile = AKey then
    begin
      Module := ModSvc.Modules[i];
      Break;
    end;
  end;
  if not Assigned(Module) then Exit;

  Slot.Module    := Module;
  Slot.Notifier  := TSaveAutoClearNotifier.Create(AKey);
  Slot.Cookie    := Module.AddNotifier(Slot.Notifier);
  FSaveNotifiers.Add(AKey, Slot);
end;

procedure TFindingHighlighter.DetachSaveNotifier(const AKey: string);
var
  Slot : TSaveNotifierSlot;
begin
  if not FSaveNotifiers.TryGetValue(AKey, Slot) then Exit;
  try
    if Assigned(Slot.Module) and (Slot.Cookie >= 0) then
      Slot.Module.RemoveNotifier(Slot.Cookie);
  except
    // Module evtl. schon geschlossen; Slot trotzdem entfernen.
  end;
  FSaveNotifiers.Remove(AKey);  // strong refs (Module, Notifier) sinken
end;

procedure TFindingHighlighter.DetachAllSaveNotifiers;
var
  Keys : TArray<string>;
  K    : string;
begin
  if not Assigned(FSaveNotifiers) or (FSaveNotifiers.Count = 0) then Exit;
  Keys := FSaveNotifiers.Keys.ToArray;  // Kopie, damit wir waehrend
                                        // des Loops modifizieren duerfen
  for K in Keys do DetachSaveNotifier(K);
end;

procedure DropSnapshotsOf(Bucket: TFileMarks; const ALines: TArray<Integer>);
// Nimmt den genannten Marken ihren Zeilentext-Schnappschuss (Ziel 2,
// Konzept 2026-08-09). Ohne SrcText gilt eine Marke wieder als "noch nie
// gesehen" und wird beim naechsten Anblick frisch aufgenommen, statt
// gegen den Text einer FREMDEN Zeile verglichen und geloescht zu werden.
//
// Freie Routine und keine Methode: sie braucht nichts vom Highlighter
// ausser dem Bucket, und TFindingHighlighter steht bereits an der
// GodClass-Schwelle.
var
  Ln    : Integer;
  Stale : TFindingMark;
begin
  for Ln in ALines do
    if Bucket.TryGetValue(Ln, Stale) and (Stale.SrcText <> '') then
    begin
      Stale.SrcText := '';
      Bucket.AddOrSetValue(Ln, Stale);
    end;
end;

procedure TFindingHighlighter.AttachLineTracker(const AKey: string);
// Holt den IOTAEditLineTracker des EditBuffers fuer AKey, registriert
// pro markierter Zeile einen Tracker-Eintrag plus einen LineNotifier.
// Wenn die Datei aktuell nicht in einem Editor offen ist, gibt's keinen
// Buffer -> still skippen (re-versucht beim naechsten SetAllFindings).
//
// Re-Attach: bereits existierender Slot wird VOR dem Neuanlegen detached
// (RebuildLineTracker-Pattern).
var
  Slot     : TLineTrackerSlot;
  ModSvc   : IOTAModuleServices;
  Module   : IOTAModule;
  Editor   : IOTAEditor;
  Buffer   : IOTAEditBuffer;
  Bucket   : TFileMarks;
  i        : Integer;
  ModFile  : string;
  Ln       : Integer;
  // Zeilen, deren Tracker.AddLine geworfen hat - erst NACH der
  // Bucket-Enumeration behandelbar, Begruendung an der Fangstelle.
  // Dynamisches Array und keine TList: die Routine hat sechs
  // Fruehausstiege, ein Objekt braeuchte try/finally um alles.
  Untracked : TArray<Integer>;
begin
  if FLineTrackers.ContainsKey(AKey) then DetachLineTracker(AKey);
  if not FMarksByFile.TryGetValue(AKey, Bucket) or (Bucket.Count = 0) then Exit;
  if not Supports(BorlandIDEServices, IOTAModuleServices, ModSvc) then Exit;

  Module := nil;
  for i := 0 to ModSvc.ModuleCount - 1 do
  begin
    ModFile := NormalizePath(ModSvc.Modules[i].FileName);
    if ModFile = AKey then begin Module := ModSvc.Modules[i]; Break; end;
  end;
  if not Assigned(Module) then Exit;

  // EditBuffer aus erstem Source-Editor holen. Files koennen mehrere
  // Editors (Form-Designer + Source) haben; wir wollen den ersten der
  // ein IOTAEditBuffer ist.
  Buffer := nil;
  for i := 0 to Module.ModuleFileCount - 1 do
  begin
    Editor := Module.ModuleFileEditors[i];
    if Supports(Editor, IOTAEditBuffer, Buffer) then Break;
  end;
  if not Assigned(Buffer) then Exit;

  Slot.Tracker := Buffer.GetEditLineTracker;
  if not Assigned(Slot.Tracker) then Exit;   // Buffer kann temporaer kein
                                             // Tracker liefern (Designer-Tab,
                                             // Read-Only-Modus, ...).
  Slot.Notifier    := TLineTrackerNotifier.Create(AKey);
  Slot.NotifierIdx := Slot.Tracker.AddNotifier(Slot.Notifier);
  Slot.DataTags    := TList<IntPtr>.Create;

  // Pro markierter Zeile: AddLine mit Data = OriginalLine. Die Data-IntPtrs
  // identifizieren UNSERE Eintraege beim Detach-Scan, damit wir keine
  // Foreign-Plugin-Eintraege im selben Tracker treffen.
  for Ln in Bucket.Keys do
  begin
    try
      Slot.Tracker.AddLine(Ln, IntPtr(Ln));
      Slot.DataTags.Add(IntPtr(Ln));
    except
      // AddLine kann werfen wenn Ln > Buffer-Linecount (z.B. Marker auf
      // Zeile 500 aber Datei wurde inzwischen auf 200 Zeilen verkleinert).
      // Skippen statt crashen; die zugehoerige Marker bleibt im Dict, wird
      // beim naechsten Scan korrigiert.
      //
      // Diese Marke wandert jetzt NICHT mehr mit, waehrend alle anderen es
      // tun - ihre Zeilennummer zeigt nach dem naechsten Einfuegen
      // oberhalb auf fremden Text. Fuer Ziel 2 (Konzept 2026-08-09) ist
      // das der einzige Weg, auf dem der Schnappschuss-Vergleich gegen
      // eine FREMDE Zeile laufen und einen unberuehrten Fund loeschen
      // koennte. Die Zeile wird deshalb vorgemerkt und NACH der
      // Enumeration entschaerft - hier laeuft gerade Bucket.Keys, und in
      // dieser Unit wird waehrend einer Enumeration nichts mutiert
      // (Review 2026-08-21).
      Untracked := Untracked + [Ln];
    end;
  end;

  // Jetzt ist die Enumeration vorbei: den Marken, deren AddLine geworfen
  // hat, den Schnappschuss nehmen. Ohne SrcText gilt die Marke als "noch
  // nie gesehen" und wird beim naechsten Anblick frisch aufgenommen,
  // statt gegen fremden Text verglichen und geloescht zu werden.
  DropSnapshotsOf(Bucket, Untracked);

  FLineTrackers.Add(AKey, Slot);
end;

procedure TFindingHighlighter.DetachLineTracker(const AKey: string);
var
  Slot     : TLineTrackerSlot;
  Idx      : Integer;
  TagSet   : TDictionary<IntPtr, Boolean>;
begin
  if not FLineTrackers.TryGetValue(AKey, Slot) then Exit;
  try
    if Assigned(Slot.Tracker) then
    begin
      if Slot.NotifierIdx >= 0 then
        Slot.Tracker.RemoveNotifier(Slot.NotifierIdx);
      // Tracker-Eintraege identifizieren: durch unsere Data-Tags. Andere
      // Plugin-Eintraege (mit fremden Data) bleiben unangetastet.
      TagSet := TDictionary<IntPtr, Boolean>.Create;
      try
        for Idx := 0 to Slot.DataTags.Count - 1 do
          TagSet.AddOrSetValue(Slot.DataTags[Idx], True);
        for Idx := Slot.Tracker.Count - 1 downto 0 do
        begin
          try
            if TagSet.ContainsKey(Slot.Tracker.GetData(Idx)) then
              Slot.Tracker.Delete(Idx);
          except
          end;
        end;
      finally
        TagSet.Free;
      end;
    end;
  except
    // Buffer evtl. schon geschlossen; Slot trotzdem entfernen.
  end;
  Slot.DataTags.Free;
  FLineTrackers.Remove(AKey);   // strong refs sinken
end;

procedure TFindingHighlighter.DetachAllLineTrackers;
var
  Keys : TArray<string>;
  K    : string;
begin
  if not Assigned(FLineTrackers) or (FLineTrackers.Count = 0) then Exit;
  Keys := FLineTrackers.Keys.ToArray;
  for K in Keys do DetachLineTracker(K);
end;

procedure TFindingHighlighter.OnModuleDestroyed(const AKey: string);
// SOFT-Release waehrend Modul-Teardown (IOTAModuleNotifier.Destroyed):
// KEIN Tracker.RemoveNotifier und KEIN Module.RemoveNotifier - das Modul
// raeumt seine Notifier gerade selbst ab, ein RemoveNotifier von hier waere
// re-entrant/gefaehrlich. Wir lassen nur unsere Dictionary-Slots fallen,
// damit die gehaltenen strong refs (Tracker/Notifier im
// Line-Slot, IOTAModule im Save-Slot) SOFORT sinken - noch vor dem
// TEditBuffer.Destroy, das sonst "TEditSource Refcount=1" asserted.
var
  LT : TLineTrackerSlot;
begin
  if Assigned(FLineTrackers) and FLineTrackers.TryGetValue(AKey, LT) then
  begin
    if Assigned(LT.DataTags) then LT.DataTags.Free;
    FLineTrackers.Remove(AKey);   // Tracker/Notifier-Refs sinken
  end;
  if Assigned(FSaveNotifiers) then
    FSaveNotifiers.Remove(AKey);  // IOTAModule/Notifier-Refs sinken
end;

procedure TFindingHighlighter.RecolorAllMarks;
// Vertrag und Begruendung stehen an der Deklaration.
var
  Bucket : TFileMarks;
  Line   : Integer;
  Mark   : TFindingMark;
  Keys   : TArray<Integer>;
begin
  if FMarksByFile.Count = 0 then Exit;
  for Bucket in FMarksByFile.Values do
  begin
    // Schluessel-Schnappschuss: TFindingMark ist ein RECORD, TryGetValue
    // liefert eine Kopie, und das Zurueckschreiben laeuft ueber
    // AddOrSetValue. Ueber Keys statt ueber den Enumerator zu gehen haelt
    // Lesen und Schreiben sauber getrennt.
    Keys := Bucket.Keys.ToArray;
    for Line in Keys do
      if Bucket.TryGetValue(Line, Mark) then
      begin
        Mark.Color := EditorAccent(Mark.Severity,
                        GCachedEditorScheme, GCachedEditorBgDark);
        Bucket.AddOrSetValue(Line, Mark);
      end;
  end;
  // Ein Aufruf fuer alles Sichtbare - siehe Kommentar an InvalidateAllLines,
  // pro Zeile zu invalidieren war hier schon einmal die teurere Variante.
  InvalidateAllLines;
end;

procedure TFindingHighlighter.ResetEditorEventState;
begin
  if Assigned(FEditorEventsObj) then
    FEditorEventsObj.ResetState;
end;

procedure TFindingHighlighter.HandleFileClosing(const AFileName: string);
// BUGFIX 2026-07-20: siehe Interface-Kommentar. Anders als OnModuleDestroyed
// laeuft dieser Hook VOR dem Modul-Teardown (ofnFileClosing) - der harte
// Detach inkl. Tracker.RemoveNotifier/Module.RemoveNotifier ist hier noch
// gefahrlos und raeumt vollstaendig (kein Soft-Release noetig).
var
  Key : string;
begin
  Key := NormalizePath(AFileName);
  DetachLineTracker(Key);    // idempotent: unbekannter Key = no-op
  DetachSaveNotifier(Key);
  if FMarksByFile.ContainsKey(Key) then
  begin
    // VCL-Seite: der Hover-Timer haelt einen rohen EditControl-Pointer,
    // das Overlay ist ggf. ins sterbende Editor-HWND geparentet.
    if Assigned(FEditorEventsObj) then
      FEditorEventsObj.ResetState;
    if Assigned(GAnnotationOverlay) then
      GAnnotationOverlay.HideOverlay;
  end;
end;

procedure TFindingHighlighter.RebuildLineTracker(const AKey: string);
begin
  // Convenience: Detach + Attach. Wird gerufen wenn der Marker-Set
  // dieser Datei sich aendert (SetAllFindings / ReplaceMarksForFile -
  // alte Tracker-Eintraege koennten auf nicht mehr existierende
  // Marker zeigen).
  DetachLineTracker(AKey);
  AttachLineTracker(AKey);
end;

procedure TFindingHighlighter.EnsureLineTracker(const AFileName: string);
// Lazy-Attach Hook: aus PaintLine gerufen. Wenn die Datei jetzt im
// Editor offen ist (sonst wuerde PaintLine nicht feuern) aber kein
// Tracker existiert (Datei wurde nach SetAllFindings erst geoeffnet),
// dann jetzt attachen. Idempotenter Fast-Path via FLineTrackers-Lookup.
var
  Key : string;
begin
  if AFileName = '' then Exit;
  Key := NormalizePath(AFileName);
  if FLineTrackers.ContainsKey(Key) then Exit;   // schon attached
  if not FMarksByFile.ContainsKey(Key) then Exit; // keine Marker -> kein Tracker noetig
  // Save-Notifier MIT-anhaengen (idempotent): nur er liefert via Destroyed
  // den Modul-Teardown-Hook, der die Tracker-/Notifier-Refs rechtzeitig
  // freigibt (sonst "TEditSource Refcount=1"-Crash beim IDE-Schliessen fuer
  // lazy-attachte Dateien, die SetAllFindings noch nicht erfasst hatte).
  AttachSaveNotifier(Key);
  AttachLineTracker(Key);
end;

procedure TFindingHighlighter.OnLineMoved(const AFile: string;
  AOldLine, ANewLine: Integer);
// Wird vom TLineTrackerNotifier.LineChanged gerufen wenn die IDE einen
// unserer Tracker-Eintraege beim User-Edit verschoben hat. Wir re-key'en
// das FMarksByFile-Dict entsprechend.
//
// ANewLine = -1 oder 0 (laut Delphi-OTAPI-Konvention) bedeutet
// "Zeile wurde geloescht" - dann fliegt der Marker raus.
// Sonst: Marker von AOldLine auf ANewLine umheben.
var
  Bucket : TFileMarks;
  Mark   : TFindingMark;
  Svc    : INTACodeEditorServices;
begin
  if not FMarksByFile.TryGetValue(AFile, Bucket) then Exit;
  if not Bucket.TryGetValue(AOldLine, Mark) then Exit;
  Bucket.Remove(AOldLine);
  if ANewLine > 0 then
  begin
    // Bereichs-Felder MITVERSCHIEBEN. Ohne das driften Schluessel und
    // SpanFirst/SpanLast auseinander: nach einem Einfuegen oberhalb eines
    // Blocks liegt die Marke auf Zeile 99, behauptet aber weiter den
    // Bereich 100..140. RemoveMark sucht dann in 100..140 und trifft die
    // angeklickte Zeile 99 nie - das [x] wird zum stillen No-Op, und weil
    // Fortsetzungszeilen nicht anklickbar sind, bleibt der Marker bis zum
    // naechsten Scan haengen.
    //
    // Der Line-Tracker meldet jede Zeile EINZELN. Beim haeufigen Fall
    // (Einfuegen/Loeschen OBERHALB des Blocks) verschieben sich alle Zeilen
    // um dasselbe Delta, der Bereich bleibt also in sich stimmig. Bei einer
    // Aenderung INNERHALB des Blocks driften die Zeilen auseinander; der
    // Bereich ist dann zerrissen, aber jede Marke bleibt fuer sich
    // konsistent und loeschbar. Genau reparieren liesse sich das nur mit
    // einem Re-Scan - und den macht ohnehin das naechste Speichern.
    var Delta : Integer := ANewLine - AOldLine;
    if Mark.SpanFirst > 0 then Inc(Mark.SpanFirst, Delta);
    if Mark.SpanLast  > 0 then Inc(Mark.SpanLast,  Delta);
    // Collision: zwei Marker landen auf derselben Zeile (z.B. User
    // joined zwei Zeilen). TDictionary[]:=value ersetzt den existierenden
    // Eintrag - akzeptabel, naechster Scan-Run merged die echten Befunde.
    Bucket.AddOrSetValue(ANewLine, Mark);
  end;
  // F1: die gecachten Rechtecke haengen jetzt womoeglich an der alten
  // Zeilennummer, Sichtzustand und TopRow sind aber gleich - ohne das
  // Hochzaehlen der Generation duerfte der naechste Fehltreffer den
  // Trefferspeicher nicht mehr nachfuellen.
  if Assigned(FEditorEventsObj) then
    FEditorEventsObj.NoteMarksMoved;
  // Repaint anstossen - aktive Datei zeigt jetzt die korrigierten Stripes.
  try
    if Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then
    begin
      Svc.InvalidateTopEditorLogicalLine(AOldLine);
      if ANewLine > 0 then
        Svc.InvalidateTopEditorLogicalLine(ANewLine);
    end;
  except
  end;
end;

procedure TFindingHighlighter.InvalidateAllLines;
var
  Svc      : INTACodeEditorServices;
  T0       : Int64;
begin
  // Laufzeit-Log: jede Voll-Invalidierung als 'invalidate' (malt die IDE
  // synchron, steckt die Malrunde mit drin).
  T0 := 0;
  if EditorPerfOn then
    T0 := EditorPerfStamp;
  // Forciert Repaint aller markierten Zeilen quer ueber alle Dateien.
  // Perf (2026-07-05): P11a - vorher ein InvalidateTopEditorLogicalLine
  // pro Marker-Zeile ueber ALLE Dateien, d.h. O(Gesamt-Marker) einzelne
  // IDE-Calls pro Scroll-Tick (nach einem Bulk-Scan schnell tausende).
  // Jetzt EIN InvalidateTopEditor: invalidiert den kompletten sichtbaren
  // Editor - ein Superset der frueheren Line-Rects, gezeichnet wird exakt
  // dasselbe (PaintLine filtert weiterhin pro Zeile via ShouldHighlight,
  // unmarkierte Zeilen malen nur ihren Default-Hintergrund neu). Der
  // Filename-Filter passiert dadurch unveraendert in PaintLine - wir
  // muessen nicht wissen, welche Datei gerade vor dem User liegt.
  if FMarksByFile.Count = 0 then Exit;
  try
    if not Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then Exit;
    // F1 (Gegenpruefung 2.8, Ergaenzung 2): JEDER Voll-Repaint fuellt den
    // Trefferspeicher - Scroll-Settle, neue oder abgeraeumte Marken,
    // Umfaerben -, sofern er FSavedEditor erreicht (das prueft
    // NoteFullRepaintRequested). Ungemeldet folgte nach jedem Scroll beim
    // ersten Fehltreffer der Maus noch ein ueberfluessiger Voll-Repaint und
    // damit ein Neustart der Caret-Blinkphase.
    // Gemeldet wird VOR dem Aufruf (M-F1b, Review 2026-10-14): malt die
    // IDE synchron, laeuft EndPaint noch innerhalb von InvalidateTopEditor
    // und faende die Anforderung sonst nicht vor. Wirft der Aufruf, kommt
    // kein Repaint - dann wird das Vormerken zurueckgenommen.
    if Assigned(FEditorEventsObj) then
      FEditorEventsObj.NoteFullRepaintRequested;
    try
      Svc.InvalidateTopEditor;
      if Assigned(FEditorEventsObj) then
        FEditorEventsObj.CommitFullRepaintRequest;
    except
      if Assigned(FEditorEventsObj) then
        FEditorEventsObj.RetractFullRepaintRequest;
      raise;
    end;
  except
    // OTA-Beruehrung im Maus- und Zeichenpfad: still, wie ueberall in
    // dieser Unit (s. file-weiten EmptyExcept-Vermerk).
  end;
  if T0 <> 0 then
    EditorPerfEventUs('invalidate', EditorPerfUs(T0, EditorPerfStamp));
end;

function SeverityRank(S: TFindingSeverity): Integer;
// Ranking fuer Multi-Mark-Sortierung: kleinerer Rank = staerker.
// fsError staerker als fsWarning staerker als fsHint staerker als
// fsFileError; fsUnknown ans Ende.
begin
  case S of
    fsError     : Result := 0;
    fsWarning   : Result := 1;
    fsHint      : Result := 2;
    fsFileError : Result := 3;
  else
    Result := 4;
  end;
end;

function SeverityLabel(S: TFindingSeverity): string;
// Klammer-Marke der Mehrfach-Zusammenfassung im Hover-Overlay. Die
// Ueberschrift darueber ('%d findings on this line') war uebersetzt, die
// Marke nicht (i18n-Luecken C3). ERROR/WARNING/HINT sind dieselben
// msgids wie in uFindingCopyText; READ ERROR ist neu.
begin
  case S of
    fsError     : Result := _('ERROR');
    fsWarning   : Result := _('WARNING');
    fsHint      : Result := _('HINT');
    fsFileError : Result := _('READ ERROR');
  else
    Result := '';
  end;
end;

function WidestSpanEnd(Group: TList<TFindingMarkEntry>;
  AAnchorLine: Integer): Integer;
// Weitester Bereich einer (Datei, Zeile)-Gruppe. Liegen auf der Ankerzeile
// mehrere Befunde und spannt einer davon einen Bereich auf, gewinnt der
// WEITESTE - die Markierung soll den ganzen betroffenen Code abdecken.
//
// Kappt zugleich auf MAX_SPAN_LINES: SpanEnd klemmt engine-seitig nur nach
// UNTEN. Ein Detektorfehler mit EndLine = 1.000.000 wuerde sonst in
// ApplySpanCoverage eine Million Dictionary-Eintraege anlegen und in
// RemoveMark eine Million Lookups machen - beides friert die IDE ein.
// Die Schranke sitzt hier, an der EINZIGEN Stelle, an der ein Span-Feld
// entsteht; damit erbt sie jeder Verbraucher automatisch.
var
  j : Integer;
begin
  Result := AAnchorLine;
  for j := 0 to Group.Count - 1 do
    if Group[j].EndLine > Result then Result := Group[j].EndLine;
  if Result > AAnchorLine + MAX_SPAN_LINES then
    Result := AAnchorLine + MAX_SPAN_LINES;
end;

function TFindingHighlighter.BuildMarkForLineGroup(
  Group: TList<TFindingMarkEntry>): TFindingMark;
// Dedup (Title + Severity) -> Sort by Severity -> Single oder Multi-Mark.
// Group muss mindestens 1 Eintrag enthalten (Caller pruefen).
var
  j         : Integer;
  Strongest : TFindingMarkEntry;
  DescSB    : TStringBuilder;
begin
  // Result vollstaendig nullen, BEVOR irgendein Feld gesetzt wird.
  //
  // Delphi initialisiert von einem Funktions-Result nur die VERWALTETEN
  // Felder (Strings); Integer, Boolean und Enums starten mit dem, was
  // gerade auf dem Stack lag. Die Routine setzt danach nicht jedes Feld
  // in jedem Zweig - RelatedLines etwa nur, wenn der staerkste Eintrag
  // welche hat. Ohne dieses Nullen trug eine Marke gelegentlich Werte des
  // vorigen Aufrufs (Review 2026-08-21). Mit SpanId kaeme ein Feld dazu,
  // dessen Muellwert Marken FALSCHEN Bereichen zuordnen wuerde - deshalb
  // hier und nicht an den einzelnen Zuweisungen.
  Result := Default(TFindingMark);

  // Duplikate zusammenfassen. Key = Title + Severity (Title allein wuerde
  // zwei Findings mit gleichem Variablen-Namen aber unterschiedlichem
  // Severity faelschlich zusammenfassen).
  if Group.Count > 1 then
  begin
    var SeenKeys : TDictionary<string, Boolean>;
    SeenKeys := TDictionary<string, Boolean>.Create;
    try
      for var k := Group.Count - 1 downto 0 do
      begin
        var Key := Trim(Group[k].Title) + '|' +
                   IntToStr(Ord(Group[k].Severity));
        if SeenKeys.ContainsKey(Key) then
          Group.Delete(k)
        else
          SeenKeys.Add(Key, True);
      end;
    finally
      SeenKeys.Free;
    end;
  end;

  // Bereich der ANKERZEILE bestimmen, bevor sortiert wird. Alle Eintraege
  // einer Gruppe liegen per Konstruktion auf derselben Zeile; liegen dort
  // mehrere Befunde und spannt einer davon einen Bereich auf, gewinnt der
  // WEITESTE - die Markierung soll den ganzen betroffenen Code abdecken.
  var AnchorLine : Integer := Group[0].Line;
  var WidestEnd  : Integer := WidestSpanEnd(Group, AnchorLine);

  // Staerkste Severity zuerst (stabiles Sort seit RAD12).
  Group.Sort(TComparer<TFindingMarkEntry>.Construct(
    function(const A, B: TFindingMarkEntry): Integer
    begin
      Result := SeverityRank(A.Severity) - SeverityRank(B.Severity);
    end));
  Strongest := Group[0];

  // Span-Felder gelten fuer BEIDE Zweige (Single wie Multi) und werden
  // unten nicht mehr angefasst.
  Result.SpanFirst    := AnchorLine;
  Result.SpanLast     := WidestEnd;
  Result.SpanEndsHere := False;   // setzt ggf. ApplySpanCoverage nachtraeglich
  if WidestEnd > AnchorLine then
    Result.SpanRole := srFirst
  else
    Result.SpanRole := srSingle;

  if Group.Count = 1 then
  begin
    Result.Title    := Strongest.Title;
    Result.Desc     := Strongest.Desc;
    Result.Badge    := Strongest.Badge;
    Result.RelatedLines := Strongest.RelatedLines;
    Result.StructureChain := Strongest.StructureChain;
    Result.AfterChain := Strongest.AfterChain;
    Result.RuleName := Strongest.RuleName;
    Result.Color    := Strongest.Color;
    Result.Fix      := Strongest.Fix;
    Result.Severity := Strongest.Severity;
    Result.IsMulti  := False;
    Exit;
  end;

  // Multi-Mark: Summary mit Bullet-Liste pro Befund. Color/Badge/Severity
  // vom staerksten Eintrag, sodass der Editor-Stripe die staerkste Severity
  // zeigt. Beispiel:
  //   • PointerArithmeticOnString  [Warning]
  //      String + integer addition treated as pointer arithmetic ...
  //   • UseAfterFree  [Error]
  //      Variable accessed after FreeAndNil ...
  DescSB := TStringBuilder.Create;
  try
    for j := 0 to Group.Count - 1 do
    begin
      if j > 0 then DescSB.AppendLine;
      // Bullet als #$2022-Escape, nicht als Literal-Char: das File hat
      // kein UTF-8-BOM, Delphi 12 liest Source als ANSI/CP-1252.
      DescSB.Append(#$2022 + ' ');
      if Group[j].Title <> '' then
        DescSB.Append(Group[j].Title)
      else
        DescSB.Append(_('(unnamed)'));
      if Group[j].Severity <> fsUnknown then
      begin
        DescSB.Append('  [');
        DescSB.Append(SeverityLabel(Group[j].Severity));
        DescSB.Append(']');
      end;
      if Group[j].Desc <> '' then
      begin
        DescSB.AppendLine;
        DescSB.Append('   ');           // 3 spaces = Indent unter Bullet
        DescSB.Append(Group[j].Desc);
      end;
    end;
    Result.Desc := DescSB.ToString;
  finally
    DescSB.Free;
  end;
  Result.Title    := Format(_('%d findings on this line'), [Group.Count]);
  Result.Badge    := Strongest.Badge;
  // Kurzform des Nur-Text-Hints: statt eines einzelnen Regelnamens die
  // Anzahl - mehrere Regeln auf einer Zeile lassen sich nicht in eine
  // Restbreite quetschen, die Details stehen im Findings-Panel.
  Result.RuleName := Format(_('%d findings'), [Group.Count]);
  Result.Color    := Strongest.Color;
  Result.Fix      := '';
  Result.Severity := Strongest.Severity;
  Result.IsMulti  := True;
end;

function MakeContinuationMark(const AAnchor: TFindingMark;
  ALine: Integer): TFindingMark;
// Fortsetzungszeile eines Mehrzeilen-Befundes. Sie ist KEIN Fund und
// traegt deshalb KEINEN Fund-Inhalt: Titel, Beschreibung, Badge und Fix
// werden geleert. Uebrig bleibt nur, was zum Malen des Bereichs noetig ist
// - Farbe, Rolle, Bereichsgrenzen.
//
// Bewusst strukturell geloest statt per Fallunterscheidung beim Rendern:
// was nicht da ist, kann auch keine kuenftige Auswertung versehentlich als
// Befund anzeigen. Der Hit-Test blendet diese Zeilen zusaetzlich aus
// (Guertel und Hosentraeger), aber die Datenlage allein reicht schon.
begin
  Result          := AAnchor;
  Result.Title    := '';
  Result.Desc     := '';
  Result.Badge    := '';
  Result.RuleName := '';
  Result.Fix      := '';
  // Das letzte Fund-Inhaltsfeld: die weiteren Fundstellen gehoeren der
  // Ankerzeile. Eine Fortsetzungszeile ist kein Fund und darf sie nicht
  // fuehren (Review 2026-08-21).
  Result.RelatedLines := '';
  // Dieselbe Begruendung: die Kette beschreibt die Fundstelle, und
  // die liegt in der Ankerzeile.
  Result.StructureChain := '';
  Result.AfterChain := '';
  Result.IsMulti  := False;
  // Ebenfalls NICHT erben: der Zeilentext-Schnappschuss von Ziel 2 gehoert
  // der ANKERZEILE. Eine Fortsetzungszeile mit fremdem Schnappschuss
  // meldete sich beim ersten Anblick sofort als "bearbeitet" und loeschte
  // den ganzen Bereich. Heute traegt der Anker hier ohnehin nichts (die
  // Marken kommen frisch vom Scan), aber das ist eine Eigenschaft der
  // Aufrufreihenfolge und keine Zusicherung - also explizit (Review
  // 2026-08-21).
  Result.SrcText  := '';
  // NICHT vom Anker erben: der koennte selbst das Ende eines FREMDEN
  // Bereichs sein. Sonst traegt jede Fortsetzungszeile eine Schluss-Kappe.
  Result.SpanEndsHere := False;
  if ALine = AAnchor.SpanLast then
    Result.SpanRole := srLast
  else
    Result.SpanRole := srMiddle;
end;

procedure FlagSpanEnd(Bucket: TFileMarks; ALine: Integer);
// Vermerkt auf einer FREMDEN Marke, dass hier ein Bereich endet - sie
// bekommt dadurch die schliessende Klammer-Kappe, behaelt aber ihre eigene
// Rolle, Infobar und Anklickbarkeit.
//
// Ohne diesen Vermerk haengt die Kappe von der Reihenfolge ab, in der die
// Anker aus dem Dictionary kommen: bei zwei ueberlappenden Bereichen
// bekaeme mal der eine, mal der andere seine Schlusszeile - die
// Darstellung waere nicht reproduzierbar.
var
  Owner : TFindingMark;
begin
  if not Bucket.TryGetValue(ALine, Owner) then Exit;
  if Owner.SpanEndsHere then Exit;
  Owner.SpanEndsHere := True;
  Bucket.AddOrSetValue(ALine, Owner);   // Record = Wertkopie, zurueckschreiben
end;

function SpanOrderCompare(const A, B: TFindingMark): Integer;
// Start aufsteigend, bei gleichem Start das LAENGERE zuerst. Legt fest,
// welcher Bereich bei Ueberschneidung die Klammer bekommt - und macht die
// Auswahl unabhaengig von der Reihenfolge, in der die Anker aus dem
// Dictionary kommen.
begin
  Result := A.SpanFirst - B.SpanFirst;
  if Result = 0 then Result := B.SpanLast - A.SpanLast;
end;

procedure DemoteOverlappingSpans(Bucket: TFileMarks;
  const AAnchors: TArray<Integer>);
// EIN Balken je Region.
//
// Der Marker-Speicher ist "Zeile -> EINE Marke". Ueberlappende Bereiche
// lassen sich darin nicht getrennt darstellen: am Referenzkorpus gemessen
// beruehren 24,7 % aller DuplicateBlock-Funde einen anderen, bis zu acht
// uebereinander. Ohne diese Stufe entstand ein durchgehender Balken mit
// mehreren Ober- und Unterkappen darin, aus dem sich nicht mehr ablesen
// liess, welche Zeile zu welchem Befund gehoert.
//
// Nur EINSCHLUSS zu behandeln reicht nicht - das waren gemessen bloss
// 1,5 %; der Normalfall (23,2 %) sind TEIL-Ueberlappungen, bei denen
// keiner den anderen enthaelt. Deshalb greedy nach SpanOrderCompare: der
// erste Bereich einer Region behaelt die Klammer, jeder weitere, der ihn
// beruehrt, verliert sie. Danach ueberlagert sich kein Balken mehr;
// korpusweit behalten 86,3 % der Befunde ihre Klammer.
//
// Zurueckgestuft wird auf srSingle - Titel, Badge, Infobar, Hover und der
// Eintrag in der Fundliste bleiben. Es verschwindet NUR die Klammer,
// niemals ein Befund.
//
// BEWUSST NICHT srMiddle/srLast: das sind Fortsetzungsrollen und wuerden
// Infobar und Hover unterdruecken - ein eigenstaendiger Befund waere weg.
var
  Spans    : TList<TFindingMark>;
  Accepted : TList<TFindingMark>;
  i, k     : Integer;
  M        : TFindingMark;
  Clash    : Boolean;
begin
  Spans    := TList<TFindingMark>.Create;
  Accepted := TList<TFindingMark>.Create;
  try
    for i := 0 to High(AAnchors) do
      if Bucket.TryGetValue(AAnchors[i], M) and (M.SpanRole = srFirst)
         and (M.SpanLast > M.SpanFirst) then
        Spans.Add(M);
    if Spans.Count < 2 then Exit;

    // Anonyme Huelle statt der Funktion direkt: dasselbe Muster wie in
    // BuildMarkForLineGroup, und unabhaengig davon ob der Compiler eine
    // globale Funktion an 'reference to' bindet.
    Spans.Sort(TComparer<TFindingMark>.Construct(
      function(const A, B: TFindingMark): Integer
      begin
        Result := SpanOrderCompare(A, B);
      end));

    for i := 0 to Spans.Count - 1 do
    begin
      M := Spans[i];
      Clash := False;
      for k := 0 to Accepted.Count - 1 do
        if (M.SpanFirst <= Accepted[k].SpanLast)
           and (Accepted[k].SpanFirst <= M.SpanLast) then
        begin
          Clash := True;
          Break;
        end;
      if Clash then
      begin
        M.SpanRole := srSingle;
        Bucket.AddOrSetValue(M.SpanFirst, M);
      end
      else
      begin
        Accepted.Add(M);
      end;
    end;
  finally
    Accepted.Free;
    Spans.Free;
  end;
end;

procedure CoverOneSpan(Bucket: TFileMarks; const AAnchor: TFindingMark);
// Legt die Fortsetzungsmarken EINES Bereichs an.
//
// Zeilen, die bereits einen eigenen Befund tragen, bleiben unangetastet -
// der gewinnt samt Rolle, Farbe, Infobar und Anklickbarkeit. Faellt das
// Bereichs-ENDE auf so eine Zeile, bekommt sie nur den Vermerk fuer die
// schliessende Klammer-Kappe.
var
  L : Integer;
begin
  for L := AAnchor.SpanFirst + 1 to AAnchor.SpanLast do
    if Bucket.ContainsKey(L) then
    begin
      if L = AAnchor.SpanLast then FlagSpanEnd(Bucket, L);
    end
    else
    begin
      Bucket.Add(L, MakeContinuationMark(AAnchor, L));
    end;
end;

procedure TFindingHighlighter.ApplySpanCoverage(Bucket: TFileMarks);
// Loest Mehrzeilen-Befunde in Einzelzeilen-Marks auf.
//
// Laeuft NACH der Gruppen-Synthese, nie davor. Grund: BuildMarkForLineGroup
// zaehlt die Eintraege einer Zeile und titelt bei mehreren "N findings on
// this line". Wuerde man Folgezeilen schon als Eintraege einspeisen, wuerde
// aus einer Fortsetzungszeile ein zweiter Befund - genau das, was ein
// Bereichs-Fund NICHT tun darf.
//
// Kollision: liegt auf einer Fortsetzungszeile bereits ein eigener Befund,
// GEWINNT DIESER. Er behaelt seine Rolle, seine Farbe und seine Infobar.
// Ein Einzelfund darf nicht unsichtbar werden, nur weil er zufaellig in
// einem Duplikat-Block liegt; der Streifen ist dort ohnehin durchgehend.
var
  Anchors : TArray<Integer>;
  Line    : Integer;
  Anchor  : TFindingMark;
begin
  if not Assigned(Bucket) or (Bucket.Count = 0) then Exit;

  // Schluessel-Snapshot: die Schleife fuegt Eintraege in dasselbe
  // Dictionary ein, ueber das sie sonst iterieren wuerde.
  Anchors := Bucket.Keys.ToArray;

  // Erst entscheiden, WELCHE Bereiche ueberhaupt einen Balken bekommen -
  // sich ueberschneidende fallen raus, sonst ueberlagern sich die Balken.
  DemoteOverlappingSpans(Bucket, Anchors);

  // Fortlaufend je Bereich, nur innerhalb dieses Buckets eindeutig - mehr
  // braucht RemoveSpanSiblings nicht, das arbeitet immer auf EINEM Bucket.
  var NextSpanId : Integer := 0;

  for Line in Anchors do
  begin
    if not Bucket.TryGetValue(Line, Anchor) then Continue;
    if Anchor.SpanRole <> srFirst then Continue;
    if Anchor.SpanLast <= Anchor.SpanFirst then Continue;

    // Kennung VOR dem Auflegen setzen und am Anker zurueckschreiben: die
    // Fortsetzungsmarken kopieren den Anker und erben sie dadurch.
    Inc(NextSpanId);
    Anchor.SpanId := NextSpanId;
    Bucket.AddOrSetValue(Line, Anchor);

    // SpanLast ist bereits in BuildMarkForLineGroup auf MAX_SPAN_LINES
    // gekappt - hier wird bewusst NICHT ein zweites Mal geklemmt, damit es
    // genau eine Stelle gibt, an der die Schranke gilt.
    CoverOneSpan(Bucket, Anchor);
  end;
end;

procedure TFindingHighlighter.SetAllFindings(
  const AEntries: array of TFindingMarkEntry);
var
  i         : Integer;
  Mark      : TFindingMark;
  FileKey   : string;
  Bucket    : TFileMarks;
  // Pro (file, line) sammeln wir zuerst ALLE Eintraege; danach
  // entscheidet sich pro Gruppe ob 1:1 oder als Summary-Mark gespeichert.
  PerLine   : TObjectDictionary<string,
                TObjectDictionary<Integer,
                  TList<TFindingMarkEntry>>>;
  LineMap   : TObjectDictionary<Integer, TList<TFindingMarkEntry>>;
  EntryList : TList<TFindingMarkEntry>;
  Group     : TList<TFindingMarkEntry>;
  // Alter Satz ZUERST frei, Neuaufbau in einen LOKALEN Satz, Tausch am Ende
  // (2026-11-14, Review-Runde m5). Bis 2026-11-14 wurde direkt in
  // FMarksByFile gebaut - ein Wurf mittendrin (EOutOfMemory beim Marker-
  // Neubau ueber alle Funde) liess einen halb gebauten Satz stehen, zu dem
  // der uebersprungene Rest (ResetState, Save-Notifier, Line-Tracker) nicht
  // mehr passte. Die erste Abhilfe (alten Satz bis zum Tausch behalten)
  // hielt alt + neu zugleich - genau die Spitze, an der der Speicher
  // ausgeht. Jetzt: wirft der Neubau, ist der Satz LEER statt halb, und der
  // Aufrufer (HighlightDebounceFire) raeumt mit Clear auch Notifier und
  // Tracker ab.
  NewMarks  : TObjectDictionary<string, TFileMarks>;
  OldMarks  : TObjectDictionary<string, TFileMarks>;
begin
  // Overlay sofort verbergen — im Hover-Modus erscheint es erst wieder,
  // wenn die Maus eine markierte Zeile beruehrt.
  if Assigned(GAnnotationOverlay) then
    GAnnotationOverlay.HideOverlay;

  // Alte Markierungen invalidieren BEVOR die neue Liste gesetzt wird,
  // damit die alten Stripes weggemalt werden.
  InvalidateAllLines;

  // Alten Satz frei, BEVOR der neue entsteht (m5, s. NewMarks oben).
  FMarksByFile.Clear;

  NewMarks := TObjectDictionary<string, TFileMarks>.Create([doOwnsValues]);
  try
    // Phase 1: Eintraege nach (file, line) gruppieren ohne zu mergen.
    // doOwnsValues kaskadiert: aeusseres -> mittleres -> innere TList.
    PerLine := TObjectDictionary<string,
                TObjectDictionary<Integer,
                  TList<TFindingMarkEntry>>>.Create([doOwnsValues]);
    try
      for i := 0 to High(AEntries) do
      begin
        if AEntries[i].Line <= 0 then Continue;
        FileKey := NormalizePath(AEntries[i].FileName);
        if FileKey = '' then Continue;

        if not PerLine.TryGetValue(FileKey, LineMap) then
        begin
          LineMap := TObjectDictionary<Integer,
                       TList<TFindingMarkEntry>>.Create([doOwnsValues]);
          PerLine.Add(FileKey, LineMap);
        end;

        if not LineMap.TryGetValue(AEntries[i].Line, EntryList) then
        begin
          EntryList := TList<TFindingMarkEntry>.Create;
          LineMap.Add(AEntries[i].Line, EntryList);
        end;
        EntryList.Add(AEntries[i]);
      end;

      // Phase 2: pro Gruppe Mark synthetisieren und im neuen Satz ablegen.
      for FileKey in PerLine.Keys do
      begin
        LineMap := PerLine[FileKey];
        Bucket := TFileMarks.Create;
        // Wirft das Add, gehoert der Eimer noch niemandem (bis 2026-11-14
        // ein Leck je Datei) - selbst freigeben und weiterreichen.
        try
          NewMarks.Add(FileKey, Bucket);
        except
          Bucket.Free;
          raise;
        end;

        for var LineNo in LineMap.Keys do
        begin
          Group := LineMap[LineNo];
          if Group.Count = 0 then Continue;
          Mark := BuildMarkForLineGroup(Group);
          Bucket.AddOrSetValue(LineNo, Mark);
        end;

        ApplySpanCoverage(Bucket);
      end;
    finally
      PerLine.Free;
    end;

    // Tausch: der fertige Satz wird DER Satz; der alte ist oben schon
    // geleert, sein Objekt geht hier frei.
    OldMarks     := FMarksByFile;
    FMarksByFile := NewMarks;
    NewMarks     := nil;
    OldMarks.Free;
  finally
    NewMarks.Free;   // nil nach dem Tausch; sonst der halbe Neubau
  end;

  if Assigned(FEditorEventsObj) then
    FEditorEventsObj.ResetState;

  // Save-Notifier sync: alte abmelden die nicht mehr in FMarksByFile sind,
  // neue attachen fuer Dateien die jetzt erstmals Marker haben. Wird beim
  // Frame-First-Run leer (FSaveNotifiers ist leer); beim Filter-Wechsel /
  // Re-Analyse adjustiert es delta-basiert ohne unnoetige IDE-Calls.
  var ExistingKeys : TArray<string>;
  ExistingKeys := FSaveNotifiers.Keys.ToArray;
  // 1) Abmelden was nicht mehr Marker hat
  for var K in ExistingKeys do
    if not FMarksByFile.ContainsKey(K) then
      DetachSaveNotifier(K);
  // 2) Anmelden was neu hinzugekommen ist
  for var K in FMarksByFile.Keys do
    if not FSaveNotifiers.ContainsKey(K) then
      AttachSaveNotifier(K);

  // 3) Line-Tracker: bei JEDEM SetAllFindings rebuild fuer alle Files
  // mit Markern (der Marker-Set hat sich potentiell veraendert).
  for var K in FMarksByFile.Keys do RebuildLineTracker(K);
  // Files die ihre Marker verloren haben - Tracker abklemmen.
  var TrackerKeys : TArray<string>;
  TrackerKeys := FLineTrackers.Keys.ToArray;
  for var K in TrackerKeys do
    if not FMarksByFile.ContainsKey(K) then
      DetachLineTracker(K);

  // Neue Markierungen einmal repainten damit Stripes in allen sichtbaren
  // Editoren erscheinen.
  InvalidateAllLines;
end;

procedure TFindingHighlighter.ReplaceMarksForFile(const AFileName: string;
  const AEntries: array of TFindingMarkEntry);
// Pro-File-Variante zu SetAllFindings. Group-Synthese geteilt via
// BuildMarkForLineGroup; Scope hier auf EINE Datei begrenzt - Marker
// anderer Dateien bleiben unangetastet.
var
  i         : Integer;
  Mark      : TFindingMark;
  FileKey   : string;
  Bucket    : TFileMarks;
  OldBucket : TFileMarks;
  LineMap   : TObjectDictionary<Integer, TList<TFindingMarkEntry>>;
  EntryList : TList<TFindingMarkEntry>;
  Group     : TList<TFindingMarkEntry>;
  Svc       : INTACodeEditorServices;
  HasSvc    : Boolean;
begin
  FileKey := NormalizePath(AFileName);
  if FileKey = '' then Exit;

  HasSvc := Supports(BorlandIDEServices, INTACodeEditorServices, Svc);

  // Hover-Overlay verstecken - auch wenn es eine andere Datei zeigt.
  // Der Overlay hat keine CurrentFile-Property zum Vergleichen; pragma-
  // tisch ist immer-verstecken besser als veralteten Inhalt anzulassen
  // (Re-Hover auf der markierten Zeile bringt es sofort zurueck).
  if Assigned(GAnnotationOverlay) then
    GAnnotationOverlay.HideOverlay;

  // 1) Alte Markierungs-Lines fuer FileKey invalidieren, damit die
  //    bisherigen Stripes weggemalt werden. Andere Dateien bleiben
  //    unberuehrt.
  if FMarksByFile.TryGetValue(FileKey, OldBucket) then
  begin
    if HasSvc then
      for var OldLn in OldBucket.Keys do
        try Svc.InvalidateTopEditorLogicalLine(OldLn); except end;
    FMarksByFile.Remove(FileKey);   // OwnsValues -> Bucket freed
  end;

  // 2) Wenn keine neuen Eintraege: Save-Notifier + Line-Tracker abklemmen + raus.
  //    Identisch zu ClearFile fuer diese Datei.
  if Length(AEntries) = 0 then
  begin
    if FSaveNotifiers.ContainsKey(FileKey) then
      DetachSaveNotifier(FileKey);
    if FLineTrackers.ContainsKey(FileKey) then
      DetachLineTracker(FileKey);
    if Assigned(FEditorEventsObj) then
      FEditorEventsObj.ResetState;
    Exit;
  end;

  // 3) Eintraege nach Line gruppieren.
  LineMap := TObjectDictionary<Integer, TList<TFindingMarkEntry>>.Create([doOwnsValues]);
  try
    // Caller (RunSilentAnalysisForFile via BuildMarkEntries) garantiert
    // dass alle AEntries dieselbe Datei haben - kein Per-Entry-NormalizePath
    // mehr (war O(N) String-Op pro Scan, jetzt 0).
    for i := 0 to High(AEntries) do
    begin
      if AEntries[i].Line <= 0 then Continue;
      if not LineMap.TryGetValue(AEntries[i].Line, EntryList) then
      begin
        EntryList := TList<TFindingMarkEntry>.Create;
        LineMap.Add(AEntries[i].Line, EntryList);
      end;
      EntryList.Add(AEntries[i]);
    end;

    // 4) Pro Gruppe Mark synthetisieren (identisch zu SetAllFindings).
    Bucket := TFileMarks.Create;
    FMarksByFile.Add(FileKey, Bucket);

    for var LineNo in LineMap.Keys do
    begin
      Group := LineMap[LineNo];
      if Group.Count = 0 then Continue;
      Mark := BuildMarkForLineGroup(Group);
      Bucket.AddOrSetValue(LineNo, Mark);
    end;

    ApplySpanCoverage(Bucket);
  finally
    LineMap.Free;
  end;

  if Assigned(FEditorEventsObj) then
    FEditorEventsObj.ResetState;

  // 5) Save-Notifier + Line-Tracker nur fuer DIESE Datei sync.
  if Bucket.Count > 0 then
  begin
    if not FSaveNotifiers.ContainsKey(FileKey) then
      AttachSaveNotifier(FileKey);
    RebuildLineTracker(FileKey);   // Marker-Set hat sich geaendert
  end
  else
  begin
    if FSaveNotifiers.ContainsKey(FileKey) then
      DetachSaveNotifier(FileKey);
    if FLineTrackers.ContainsKey(FileKey) then
      DetachLineTracker(FileKey);
    // Bucket leer -> Eintrag wieder rausnehmen, sonst stets-leeres File
    // im Dictionary.
    FMarksByFile.Remove(FileKey);
  end;

  // 6) Neue Markierungs-Lines invalidieren - sichtbar im aktiven Editor.
  if HasSvc and FMarksByFile.TryGetValue(FileKey, Bucket) then
    for var NewLn in Bucket.Keys do
      try Svc.InvalidateTopEditorLogicalLine(NewLn); except end;
end;

procedure TFindingHighlighter.Clear;
begin
  if Assigned(GAnnotationOverlay) then
    GAnnotationOverlay.HideOverlay;
  if Assigned(FEditorEventsObj) then
    FEditorEventsObj.ResetState;
  InvalidateAllLines;
  FMarksByFile.Clear;
  // BUGFIX 2026-07-20 (IDE-Crash beim ProjectGroup-Close): Line-Tracker
  // ZUERST detachen - jeder Slot haelt strong refs auf IOTAEditLineTracker/
  // IOTAEditLineNotifier (die den EditBuffer IDE-intern am Leben halten). Ohne diesen Aufruf blieben
  // die Refs nach Clear stehen, und mit DetachAllSaveNotifiers starb
  // gleichzeitig der einzige Teardown-Hook (TSaveAutoClearNotifier.
  // Destroyed -> OnModuleDestroyed), der sie beim Modul-Close rechtzeitig
  // freigab -> TOTAClass.BeforeDestruction-Raise in TEditBuffer.Destroy.
  // Invariante seither: kein FLineTrackers-Slot ohne FSaveNotifiers-Slot.
  DetachAllLineTrackers;
  // Save-Notifiers fuer alle Dateien abmelden (kein Auto-Clear mehr).
  DetachAllSaveNotifiers;
end;

procedure TFindingHighlighter.ClearFile(const AFileName: string);
// Wird vom Auto-Save-Pfad gerufen: Datei wurde editiert + gespeichert,
// die Zeilen-Nummern der Marker sind potenziell veraltet -> komplett raus.
// Auch vom [x]-Button im Overlay wenn der User die letzte Markierung
// einer Datei dismissed.
var
  Key : string;
begin
  if AFileName = '' then Exit;
  Key := NormalizePath(AFileName);

  // Overlay sofort verbergen falls es gerade diese Datei zeigt.
  if Assigned(GAnnotationOverlay) then
    GAnnotationOverlay.HideOverlay;

  // Bestehende Stripes invalidieren BEVOR die Daten weg sind, sonst
  // bleibt der alte Stripe sichtbar bis zum naechsten Repaint-Trigger.
  if FMarksByFile.ContainsKey(Key) then
  begin
    InvalidateAllLines;
    FMarksByFile.Remove(Key);  // doOwnsValues -> inner Dictionary auto-free
    DetachSaveNotifier(Key);
    DetachLineTracker(Key);
  end;

  if Assigned(FEditorEventsObj) then
    FEditorEventsObj.ResetState;
end;

procedure RemoveBySpanIds(Bucket: TFileMarks; ASpanIds: TList<Integer>);
// Raeumt ALLE Marken der genannten Bereiche ab - unabhaengig davon, wo im
// Bucket sie liegen.
//
// WARUM NICHT ueber SpanFirst..SpanLast des Opfers: genau diese beiden
// Zahlen verschiebt OnLineMoved PRO MARKE um das Delta der jeweiligen
// Zeile. Nach einem Enter mitten in einem Block 100..140 tragen die Zeilen
// davor (100,140), die dahinter (101,141) - die Gruppe driftet
// auseinander. Eine Schleife ueber das Zahlenfenster des Opfers besucht
// die abgedrifteten Geschwister dann gar nicht erst, und es bleibt ein
// Rest stehen, an den der Nutzer nicht mehr herankommt: Fortsetzungszeilen
// sind nicht anklickbar. Die Kennung ueberlebt das Verschieben, also wird
// ueber sie gesucht (Review 2026-08-21 - die erste Fassung tauschte nur
// das Vergleichspraedikat aus und liess die Schleifengrenzen stehen, was
// den Fehler unberuehrt liess).
//
// Schluessel-Schnappschuss, weil in derselben Schleife entfernt wird.
var
  L     : Integer;
  Other : TFindingMark;
begin
  for L in Bucket.Keys.ToArray do
    if Bucket.TryGetValue(L, Other) then
      if (Other.SpanId <> 0) and (ASpanIds.IndexOf(Other.SpanId) >= 0) then
        Bucket.Remove(L);
end;

procedure RemoveSpanSiblings(Bucket: TFileMarks; const AVictim: TFindingMark);
// Loescht die uebrigen Zeilen DESSELBEN Bereichs - der Weg fuer Marken
// OHNE Kennung (SpanId = 0).
//
// Das ist KEIN Altlastenpfad, sondern ein dauerhaft lebender: eine
// Kennung vergibt ApplySpanCoverage nur an Anker mit SpanRole = srFirst.
// Was DemoteOverlappingSpans vorher zurueckgestuft hat, steht auf
// srSingle, behaelt aber SpanLast > SpanFirst und landet hier. Marken MIT
// Kennung nimmt RemoveBySpanIds, das den ganzen Bucket durchsieht statt
// nur das - verschiebbare - Zahlenfenster.
//
// Der [x]-Klick trifft irgendeine Zeile des Bereichs, gemeint ist aber
// immer der ganze Befund. Wuerde nur die angeklickte Zeile fliegen, bliebe
// ein zerfledderter Rest markiert - und weil Fortsetzungszeilen nicht
// anklickbar sind, kaeme der Nutzer an den Rest nicht mehr heran.
//
// Entfernt werden nur Zeilen, die zu DIESEM Bereich gehoeren. Ein eigener
// Befund, der zufaellig im Bereich liegt, hat andere Span-Grenzen und
// bleibt deshalb stehen - genau richtig.
var
  Other : TFindingMark;
  L     : Integer;
begin
  if (AVictim.SpanLast <= AVictim.SpanFirst) or (AVictim.SpanFirst <= 0) then
    Exit;

  // Bewusst verschachtelt statt als ein and-Ausdruck: bei aktivem
  // {$BOOLEVAL ON} wuerde die zweite Bedingung auch dann ausgewertet, wenn
  // TryGetValue False lieferte - Other traegt dann den Wert der vorigen
  // Iteration und der Vergleich waere Zufall.
  for L := AVictim.SpanFirst to AVictim.SpanLast do
    if Bucket.TryGetValue(L, Other) then
      if (Other.SpanFirst = AVictim.SpanFirst) and
         (Other.SpanLast = AVictim.SpanLast) then
        Bucket.Remove(L);
end;

procedure TFindingHighlighter.RemoveMark(const AFileName: string;
  ALineNo: Integer);
// Einzelzeilen-Fassung von RemoveMarks - der [x]-Klick im Overlay und der
// Klick auf den Nur-Text-Hint kommen hier herein.
//
// Bis zum Review 2026-08-21 stand hier eine zweite, fast wortgleiche
// Kopie der Abraeum-Logik. Sie ist aufgegangen: RemoveMarks tut fuer eine
// einelementige Menge exakt dasselbe, und zwei Kopien derselben
// Bucket-, Span- und Notifier-Behandlung waeren genau die Sorte
// Duplikat, die in dieser Unit schon einmal auseinandergelaufen ist.
begin
  RemoveMarks(AFileName, [ALineNo]);
end;

function TakeVictims(Bucket: TFileMarks; const ALines: TArray<Integer>;
  ASpanIds: TList<Integer>): Boolean;
// Nimmt die genannten Zeilen aus dem Bucket und sammelt dabei ein, welche
// BEREICHE mit abzuraeumen sind. Liefert True, wenn ueberhaupt etwas
// entfernt wurde - nur dann lohnen die teuren Seiteneffekte beim Aufrufer.
//
// Bereiche MIT Kennung werden nur vorgemerkt: sie koennen ueberall im
// Bucket liegen, und ein Durchlauf am Ende ist billiger als einer je
// Zeile. Bereiche OHNE Kennung raeumt der Zahlenweg sofort ab.
//
// Aus RemoveMarks gezogen - zusammen war die Routine dem eigenen Detektor
// zu komplex.
var
  Line   : Integer;
  Victim : TFindingMark;
begin
  Result := False;
  for Line in ALines do
  begin
    if Line <= 0 then Continue;
    if not Bucket.TryGetValue(Line, Victim) then Continue;
    Bucket.Remove(Line);
    if Victim.SpanId <> 0 then
    begin
      if ASpanIds.IndexOf(Victim.SpanId) < 0 then
        ASpanIds.Add(Victim.SpanId);
    end
    else
    begin
      RemoveSpanSiblings(Bucket, Victim);
    end;
    Result := True;
  end;
end;

procedure TFindingHighlighter.ForgetLineSnapshots(const AFile: string);
// Vertrag an der Deklaration.
//
// Nutzt DropSnapshotsOf - dieselbe Arbeit, die AttachLineTracker fuer
// einzelne Zeilen braucht, hier fuer alle Schluessel des Buckets. Der
// Schluessel-Schnappschuss (ToArray) ist Pflicht: DropSnapshotsOf schreibt
// in dasselbe Dictionary zurueck.
var
  Bucket : TFileMarks;
begin
  if AFile = '' then Exit;
  if not FMarksByFile.TryGetValue(NormalizePath(AFile), Bucket) then Exit;
  DropSnapshotsOf(Bucket, Bucket.Keys.ToArray);
end;

procedure TFindingHighlighter.RemoveMarks(const AFileName: string;
  const ALines: TArray<Integer>);
// Vertrag an der Deklaration.
//
// Reihenfolge ist Absicht: ERST alle Bucket-Mutationen, DANACH die
// teuren Seiteneffekte genau einmal. RemoveSpanSiblings kann Zeilen
// mitnehmen, die weiter hinten in ALines noch einmal auftauchen - der
// TryGetValue-Test faengt das ab, ein zweiter Durchlauf ueber dieselbe
// Zeile ist damit ein stiller No-op und kein doppelter Rebuild.
var
  Key     : string;
  Bucket  : TFileMarks;
  Removed : Boolean;
  SpanIds : TList<Integer>;
begin
  if (AFileName = '') or (Length(ALines) = 0) then Exit;
  Key := NormalizePath(AFileName);
  if not FMarksByFile.TryGetValue(Key, Bucket) then Exit;

  // Bereichs-Kennungen erst sammeln und GANZ AM ENDE einmal abraeumen.
  // RemoveBySpanIds sieht den kompletten Bucket durch; je Opferzeile
  // gerufen waere das O(Zeilen x Bucket), einmal gerufen ist es O(Bucket).
  SpanIds := TList<Integer>.Create;
  try
    Removed := TakeVictims(Bucket, ALines, SpanIds);
    if SpanIds.Count > 0 then
      RemoveBySpanIds(Bucket, SpanIds);
  finally
    SpanIds.Free;
  end;
  if not Removed then Exit;

  if Assigned(GAnnotationOverlay) then
    GAnnotationOverlay.HideOverlay;
  InvalidateAllLines;

  if Bucket.Count = 0 then
  begin
    FMarksByFile.Remove(Key);
    DetachSaveNotifier(Key);
    DetachLineTracker(Key);
  end
  else
    RebuildLineTracker(Key);

  if Assigned(FEditorEventsObj) then
    FEditorEventsObj.ResetState;
end;

function TFindingHighlighter.HasMarks: Boolean;
begin
  Result := FMarksByFile.Count > 0;
end;

function TFindingHighlighter.HasMarksForFile(const AFileName: string): Boolean;
var
  Bucket: TFileMarks;
begin
  Result := FMarksByFile.TryGetValue(NormalizePath(AFileName), Bucket)
        and (Bucket.Count > 0);
end;

function TFindingHighlighter.ShouldHighlight(const AFilePath: string;
  ALine: Integer): Boolean;
var
  Bucket: TFileMarks;
begin
  Result := FMarksByFile.TryGetValue(NormalizePath(AFilePath), Bucket)
        and Bucket.ContainsKey(ALine);
end;

function TFindingHighlighter.TryGetMark(const AFile: string; ALine: Integer;
  out AMark: TFindingMark): Boolean;
var
  Bucket: TFileMarks;
begin
  Result := FMarksByFile.TryGetValue(NormalizePath(AFile), Bucket)
        and Bucket.TryGetValue(ALine, AMark);
end;

function TFindingHighlighter.NoteLineText(const AFile: string;
  ALine: Integer; const AText: string): Boolean;
// Vertrag an der Deklaration.
//
// Der Rueckschreib-Weg (TryGetValue -> Feld setzen -> AddOrSetValue) ist
// noetig, weil TFindingMark ein RECORD ist: TryGetMark liefert eine
// Kopie, ein Schreiben daran ginge ins Leere. AddOrSetValue auf einen
// BEREITS vorhandenen Schluessel tauscht nur den Wert - es waechst
// nichts, es wird nicht neu gehasht, und es laeuft hier ausserhalb jeder
// Enumeration dieses Buckets (PaintLine malt EINE Zeile).
//
// Geschrieben wird genau einmal je Marke, beim ersten Anblick. Danach
// ist der Pfad ein Vergleich zweier Strings.
var
  Bucket : TFileMarks;
  Mark   : TFindingMark;
begin
  Result := False;
  if not FMarksByFile.TryGetValue(NormalizePath(AFile), Bucket) then Exit;
  if not Bucket.TryGetValue(ALine, Mark) then Exit;

  if Mark.SrcText = '' then
  begin
    Mark.SrcText := EncodeLineSnapshot(AText);
    Bucket.AddOrSetValue(ALine, Mark);
    Exit;
  end;

  Result := LineWasEdited(Mark.SrcText, AText);
end;

{ ---- TFindingEditorEvents ---- }

constructor TFindingEditorEvents.Create;
begin
  inherited;
  FRenderedRects     := TDictionary<Integer, TRect>.Create;
  FRenderedTextEnds  := TDictionary<Integer, Integer>.Create;
  FRenderedHintRects := TDictionary<Integer, TRect>.Create;
  FHintClickLine     := -1;
  FStaleLines        := TList<Integer>.Create;
  FHoverWatch := TTimer.Create(nil);
  FHoverWatch.Interval := 200;
  FHoverWatch.Enabled  := False;
  FHoverWatch.OnTimer  := DoHoverWatch;
  // 90 ms: kuerzer als eine bewusste Mausbewegung zum Hovern, laenger als
  // der Abstand zwischen den Scroll-Ereignissen einer Rad-Raste. Beim
  // Dauerscrollen wird der Timer immer wieder neu bewaffnet und feuert
  // genau einmal, wenn die Bewegung steht.
  FScrollSettle := TTimer.Create(nil);
  FScrollSettle.Interval := 90;
  FScrollSettle.Enabled  := False;
  FScrollSettle.OnTimer  := DoScrollSettled;
  FHoveredLine := -1;
  // Das Feld ist schon genullt; Reset macht den Ausgangszustand nur
  // ausdruecklich (noch nichts bestaetigt, keine Drossel).
  FHitRepair.Reset;
end;

destructor TFindingEditorEvents.Destroy;
begin
  FreeAndNil(FScrollSettle);
  FreeAndNil(FHoverWatch);
  FreeAndNil(FRenderedRects);
  FreeAndNil(FRenderedTextEnds);
  FreeAndNil(FRenderedHintRects);
  FreeAndNil(FStaleLines);
  inherited;
end;

procedure TFindingEditorEvents.ResetState;
begin
  FSavedEditor     := nil;
  FSavedEditorWnd  := 0;
  FSavedCharHeight := 0;
  FSavedCharWidth  := 0;
  FHoveredLine     := -1;
  // FLastPaintedFile leeren, damit der naechste PaintLine-Tick als
  // "neue Datei" detektiert wird und sauber neu startet. Sonst koennten
  // alte Hit-Test-Rects einer vorherigen Datei kurzzeitig matchen.
  FLastPaintedFile := '';
  if Assigned(FRenderedRects) then
    FRenderedRects.Clear;
  if Assigned(FRenderedTextEnds) then
    FRenderedTextEnds.Clear;
  if Assigned(FRenderedHintRects) then
    FRenderedHintRects.Clear;
  // Die Stale-Liste gehoert zu FLastPaintedFile, das hier geleert wird -
  // sie darf den Reset nicht ueberleben, sonst raeumte der naechste
  // EndPaint Zeilennummern in einer anderen Datei ab.
  if Assigned(FStaleLines) then
    FStaleLines.Clear;
  if Assigned(FHoverWatch) then
    FHoverWatch.Enabled := False;
  // F1: der Trefferspeicher ist leer, der Sichtzustand bleibt - der erste
  // Fehltreffer nach dem Neubefuellen darf einmal reparieren. Bewusst NICHT
  // FHitRepair.Reset: RemoveMarks ruft erst InvalidateAllLines und dann
  // hierher. Reset vergaesse diese Anforderung, der folgende EndPaint
  // bestaetigte nichts, und es folgte ein zweiter, ueberfluessiger
  // Voll-Repaint.
  FHitRepair.BumpGeneration;
end;

procedure TFindingEditorEvents.NoteFullRepaintRequested;
// Nur ein Repaint, der FSavedEditor erreicht, fuellt dessen Speicher. Ging
// er an einen anderen Editor, bestaetigte sonst der naechste PARTIELLE
// Paint von FSavedEditor die Anforderung - und der Speicher bliebe auch
// dann unvollstaendig, wenn FSavedEditor spaeter oben liegt.
// Der Stand davor wird als Kopie gemerkt (THitCacheRepair ist ein
// Record): so nimmt RetractFullRepaintRequest exakt diesen Aufruf zurueck,
// ohne eine aeltere, noch offene Anforderung zu verlieren.
begin
  FHitRepairBeforeRequest := FHitRepair;
  FRequestNoted := True;
  if RepaintReachesSavedEditor then
    FHitRepair.NoteInvalidateAll(GetTickCount64);
end;

procedure TFindingEditorEvents.RetractFullRepaintRequest;
begin
  if not FRequestNoted then Exit;
  FHitRepair    := FHitRepairBeforeRequest;
  FRequestNoted := False;
end;

procedure TFindingEditorEvents.CommitFullRepaintRequest;
// Vorher blieb FRequestNoted nach dem ersten Note fuer immer True, und der
// Guard in RetractFullRepaintRequest war wirkungslos.
begin
  FRequestNoted := False;
end;

function TFindingEditorEvents.RepaintReachesSavedEditor: Boolean;
// Vertrag an der Deklaration. InvalidateTopEditor malt nur den OBERSTEN
// Editor (geteilte Ansicht, zweites Editorfenster: nicht FSavedEditor).
// Reiner Zeigervergleich - FSavedEditor wird nicht dereferenziert (Welle
// 1). Dass TopEditor dasselbe Objekt liefert wie die Editor-Ereignisse,
// setzt auch die Gluehbirne voraus (uIDEFindingBulb: TopEditor und
// Ereignis-Editor teilen sich eine Tabelle je HWND).
// Ohne FSavedEditor (nach ResetState) zaehlt jeder Repaint: wer danach
// markierte Zeilen malt, wird FSavedEditor - in aller Regel der oberste.
var
  Svc : INTACodeEditorServices;
begin
  if FSavedEditor = nil then Exit(True);
  Result := False;
  try
    if Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then
      Result := Svc.TopEditor = FSavedEditor;
  except
    // OTA-Beruehrung im Maus- und Zeichenpfad: still, wie ueberall in
    // dieser Unit (s. file-weiten EmptyExcept-Vermerk).
  end;
end;

procedure TFindingEditorEvents.NoteMarksMoved;
begin
  FHitRepair.BumpGeneration;
end;

procedure TFindingEditorEvents.NoteEditorViewChanged(
  const Editor: TWinControl);
// Nur der Editor, aus dem der Trefferspeicher stammt. Reiner
// Zeigervergleich - FSavedEditor wird nicht dereferenziert.
begin
  if Editor = FSavedEditor then
    FHitRepair.BumpGeneration;
end;

procedure TFindingEditorEvents.NoteCharMetrics(const Editor: TWinControl;
  ACharHeight, ACharWidth: Integer);
// Vertrag an der Deklaration. Nur fuer denselben Editor: ein anderer
// aendert den Schluessel ohnehin (HWND), und zwei Editoren mit
// verschiedener Schrift duerfen die Generation nicht im Wechsel
// hochtreiben. Zeigervergleich, keine Dereferenzierung.
begin
  if (Editor = FSavedEditor)
     and ((ACharHeight <> FSavedCharHeight)
          or (ACharWidth <> FSavedCharWidth)) then
    FHitRepair.BumpGeneration;
end;

function TFindingEditorEvents.HitCacheKeyOf(
  const Editor: TWinControl): THitCacheViewKey;
// Vertrag an der Deklaration. Gerufen wird nur mit Editor = FSavedEditor
// (EditorMouseMove und EndPaint pruefen das vorher), deshalb stehen
// FSavedEditorWnd und FLastPaintedFile fuer denselben Editor.
//
// KEIN INTACodeEditorState.Refresh: TopRow und LeftColumn liefert die
// IOTAEditView direkt. Ob ein Refresh malen laesst (Synthese H6), ist seit
// der Gluehbirne belegt: NEIN - uIDEFindingBulb.FindCaretRect ruft
// Refresh nach jedem EndPaint ohne Schleife, und die IDE zeigt dabei
// keinen Dauer-Repaint (gemessen 2026-10-08). Hier bleibt die View
// trotzdem die Quelle: sie reicht, und ein Zustandsobjekt je Mausnachricht
// waere Aufwand ohne Nutzen.
//
// Ohne View bleibt der Schluessel bei -1/-1 gueltig; Scrollen erkennt F1
// dann nur noch ueber die Generation (EditorScrolled).
var
  Svc   : INTACodeEditorServices;
  View  : IOTAEditView;
  Top   : Integer;
  Left  : Integer;
begin
  Top  := -1;
  Left := -1;
  try
    if Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then
    begin
      View := Svc.GetViewForEditor(Editor);
      if Assigned(View) then
      begin
        Top  := View.TopRow;
        Left := View.LeftColumn;
      end;
    end;
  except
    // OTA-Beruehrung im Maus- und Zeichenpfad: still, wie ueberall in
    // dieser Unit (s. file-weiten EmptyExcept-Vermerk).
  end;
  Result := FHitRepair.MakeKey(NativeUInt(FSavedEditorWnd),
    FLastPaintedFile, Top, Left);
end;

function TFindingEditorEvents.WantsHitCacheRepair(
  const Editor: TWinControl): Boolean;
var
  NowMs : UInt64;
begin
  NowMs := GetTickCount64;
  // Erst die Drossel, dann die ToolsAPI: der Sichtzustand wird hoechstens
  // zweimal je Sekunde erfragt, nicht bei jeder Mausnachricht.
  if FHitRepair.IsThrottled(NowMs) then Exit(False);
  // Liegt ein anderer Editor oben, malte InvalidateTopEditor DEN neu - mit
  // Caret, aber ohne Nutzen fuer diesen Speicher. Der alte Code tat genau
  // das alle 500 ms (H1 in der geteilten Ansicht).
  if not RepaintReachesSavedEditor then
  begin
    FHitRepair.NoteRepairUnreachable(NowMs);
    Exit(False);
  end;
  Result := FHitRepair.ShouldRepair(HitCacheKeyOf(Editor), NowMs);
end;

function TFindingEditorEvents.IsCursorOverOverlay: Boolean;
// Pruefung wurde verengt: Overlay bleibt nur sichtbar wenn die Maus in
// einem 50x50-Quadrat um den Close-[x]-Button steht (nicht mehr ueber
// dem GANZEN Overlay). Hintergrund: User soll dem Close-Button zielsicher
// nachfahren koennen, aber nicht versehentlich auf dem Overlay "haengen
// bleiben" wenn er eigentlich anderswo klicken wollte.
//
// Funktionsname bleibt aus Backwards-Kompat (die zwei Aufrufer
// EditorMouseMove + DoHoverWatch fragen damit "soll ich noch sichtbar
// halten?" - die genaue Geometrie ist eine Implementierungs-Detail).
const
  HOVER_ZONE_PX = 50;
var
  CursorScr : TPoint;
begin
  Result := False;
  if not Assigned(GAnnotationOverlay) then Exit;
  if not GAnnotationOverlay.Visible then Exit;
  if not Winapi.Windows.GetCursorPos(CursorScr) then Exit;
  Result := GAnnotationOverlay.IsCursorNearClose(CursorScr, HOVER_ZONE_PX);
end;

function TFindingEditorEvents.HitTestLine(X, Y: Integer): Integer;
var
  Pair : TPair<Integer, TRect>;
  Mark : TFindingMark;
begin
  // Lineare Suche durch alle aktuell gerenderten Marker-Rects.
  // FRenderedRects.Count ist <= sichtbare-Zeilen-mit-Marker, typisch < 20.
  for Pair in FRenderedRects do
    if PtInRect(Pair.Value, Point(X, Y)) then
    begin
      // Fortsetzungszeilen eines Mehrzeilen-Befundes sind KEINE Funde. Sie
      // tragen die Markierung, damit der Nutzer den Umfang des Blocks sieht
      // - aber sie duerfen sich nirgends als Befund ausgeben. Hier gilt
      // deshalb "kein Treffer": der Aufrufer laeuft in denselben Zweig wie
      // bei einer unmarkierten Zeile und blendet ein offenes Overlay
      // sauber aus. Ein Exit im Overlay selbst waere schlechter - dann
      // bliebe ein zuvor gezeigtes Overlay beim Ueberfahren stehen.
      if Assigned(GHighlighter)
         and GHighlighter.TryGetMark(FLastPaintedFile, Pair.Key, Mark)
         and (Mark.SpanRole in [srMiddle, srLast]) then
        Exit(-1);
      Exit(Pair.Key);
    end;
  Result := -1;
end;

procedure TFindingEditorEvents.DoHoverWatch(Sender: TObject);
var
  CursorPos : TPoint;
  EditorPt  : TPoint;
begin
  // Wenn keine Marker mehr gerendert sind oder der Editor verschwunden ist,
  // Timer abschalten — kein Hover-Kontext mehr.
  // Welle 1 (2026-07-20): FSavedEditor NIE dereferenzieren - das Control
  // kann mit einem geschlossenen (Floating-)Edit-Window bereits zerstoert
  // sein, ohne dass ofnFileClosing/ResetState lief. IsWindow auf den
  // HWND-Snapshot ist der einzig sichere Liveness-Check im Timer.
  if (FRenderedRects.Count = 0) or not Assigned(FSavedEditor) or
     (FSavedEditorWnd = 0) or not IsWindow(FSavedEditorWnd) then
  begin
    FHoverWatch.Enabled := False;
    FHoveredLine := -1;
    if Assigned(GAnnotationOverlay) then
      GAnnotationOverlay.HideOverlay;
    Exit;
  end;
  // Cursor-Position in Editor-Client-Koordinaten umrechnen und gegen ALLE
  // gerenderten Marker-Rects testen.
  if not GetCursorPos(CursorPos) then Exit;
  EditorPt := CursorPos;
  Winapi.Windows.ScreenToClient(FSavedEditorWnd, EditorPt);
  if HitTestLine(EditorPt.X, EditorPt.Y) < 0 then
  begin
    // Cursor verlaesst die markierte Zeile - aber NICHT verstecken wenn er
    // gerade ueber dem Overlay schwebt (User will den Close-[x]-Button
    // klicken). Timer laeuft weiter, beim naechsten Tick re-prueft er.
    if IsCursorOverOverlay then Exit;
    if Assigned(GAnnotationOverlay) then
      GAnnotationOverlay.HideOverlay;
    FHoveredLine := -1;
    FHoverWatch.Enabled := False;
  end;
end;

function TFindingEditorEvents.AllowedEvents: TCodeEditorEvents;
begin
  // BeginPaint/EndPaint + PaintLine: Stripe zeichnen + Sichtbarkeits-Tracking.
  // cevMouseEvents: EditorMouseMove fuer Hover-Show/Hide des Overlays.
  // cevWindowEvents: EditorScrolled -> Overlay sofort ausblenden.
  // Hinweis: AllowedEvents wird von der IDE pro Event-Dispatch (mehrfach
  // pro Sekunde) aufgerufen — KEIN Logging hier, sonst flutet die Datei.
  Result := [cevBeginEndPaintEvents, cevPaintLineEvents,
             cevPaintGutterEvents,
             cevMouseEvents, cevWindowEvents];
end;

function TFindingEditorEvents.AllowedLineStages: TPaintLineStages;
begin
  // Nur Background-Stage: nach dem Default-Hintergrund unseren Stripe drauf.
  Result := [plsBackground];
end;

function TFindingEditorEvents.AllowedGutterStages: TPaintGutterStages;
begin
  // pgsAnnotate ist die vom Editor dafuer vorgesehene Stufe - Lesezeichen,
  // Haltepunkte, Zeilennummern und der Faltbereich haben ihre eigenen und
  // bleiben unangetastet.
  // pgsEndPaint (2026-12-18): die gemalte Gluehbirne. Sie sitzt im Gutter
  // rechtsbuendig vor dem Code - dort, wo der Editor in seinen eigenen
  // Stufen Faltmarken und Aenderungsbalken malt. Erst NACH allen Stufen
  // gemalt liegt sie obenauf (Vorbild DelphiColorPreview, Konzept
  // GluehbirneAnzeige 3.2). Immer angefordert, auch im Fensterweg: ob die
  // IDE diese Menge je Ereignis oder nur beim Anmelden liest, ist
  // ungemessen, und ohne Birne kostet der Aufruf einen Laengenvergleich.
  Result := [pgsAnnotate, pgsEndPaint];
end;

function TFindingEditorEvents.UIOptions: TCodeEditorUIOptions;
begin
  Result := [];
end;

// Ereignisse ohne eigene Markierungsarbeit (bis 2026-10 No-ops): sie
// melden nur der Gluehbirne den Editor und F1 den veraenderten
// Sichtzustand.
procedure TFindingEditorEvents.EditorResized(const Editor: TWinControl);
begin
  try
    FindingBulbEditorChanged(Editor);   // Gluehbirne: nur vormerken
    NoteEditorViewChanged(Editor);      // F1: Rechtecke ggf. veraltet
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.EditorResized: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.EditorElided(const Editor: TWinControl;
  const LogicalLineNum: Integer);
begin
  try
    ForgetSnapshotsAround(LogicalLineNum);
    FindingBulbEditorChanged(Editor);   // Gluehbirne: nur vormerken
    NoteEditorViewChanged(Editor);      // F1: Zeilen darunter verschoben
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.EditorElided: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.EditorUnElided(const Editor: TWinControl;
  const LogicalLineNum: Integer);
begin
  try
    ForgetSnapshotsAround(LogicalLineNum);
    FindingBulbEditorChanged(Editor);   // Gluehbirne: nur vormerken
    NoteEditorViewChanged(Editor);      // F1: Zeilen darunter verschoben
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.EditorUnElided: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.ForgetSnapshotsAround(ALine: Integer);
// Faltung auf- oder zugeklappt: den Zeilentext-Schnappschuss der Marken
// dieser Datei wegwerfen, damit Ziel 2 den Faltungswechsel nicht fuer eine
// Bearbeitung haelt (Review 2026-08-21).
//
// WARUM HIER und nicht als Guard im Zeichenpfad: ein 'wenn gefaltet, dann
// nicht vergleichen' in PaintLine haette ein Loch gerissen - NoteLineText
// ist die EINZIGE Stelle, die den Schnappschuss ueberhaupt anlegt. Eine
// Zeile, die erstmals im zugeklappten Zustand gemalt wird, haette dann gar
// keinen bekommen und waere bis zum naechsten Scan blind fuer echte
// Bearbeitungen gewesen. Hier faellt nur der ALTE Schnappschuss; den neuen
// nimmt der naechste Zeichendurchgang im nun gueltigen Zustand.
//
// Bewusst die GANZE Datei und nicht nur ALine: der Editor meldet die
// Kopfzeile der Faltung, die verborgenen Zeilen darunter nennt er nicht.
// Ein Schnappschuss weniger kostet nichts - er wird sofort neu genommen.
begin
  if not Assigned(GHighlighter) then Exit;
  if FLastPaintedFile = '' then Exit;
  GHighlighter.ForgetLineSnapshots(FLastPaintedFile);
end;
// Derselbe Klick (s. TEditorMouseStamp)? Zeit der Mausnachricht, Taste,
// Lage und Richtung gleich.
function SameMouseStamp(const AStamp: TEditorMouseStamp; ADown: Boolean;
  AButton: TMouseButton; X, Y, ATime: Integer): Boolean;
begin
  Result := AStamp.Valid and (AStamp.Down = ADown)
    and (AStamp.Button = AButton) and (AStamp.X = X) and (AStamp.Y = Y)
    and (AStamp.Time = ATime);
end;

procedure TFindingEditorEvents.HandleEditorMouse(const Editor: TWinControl;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer;
  ADown, ACanSwallow: Boolean; var Handled: Boolean);
// Die gemalte Birne zuerst: trifft der Klick sie, gehoert er ihr (Menue,
// verzoegert - uIDEFindingBulb), und in Delphi 13 nimmt Handled ihn dem
// Editor. Sonst laeuft beim Druecken der bisherige Weg (Overlay,
// Text-Hint). Ruft die IDE beide Fassungen fuer denselben Klick, zaehlt
// nur die erste; die zweite schluckt hoechstens noch, wenn er der Birne
// gehoerte.
var
  Stamp : TEditorMouseStamp;
  Prev  : TEditorMouseStamp;
begin
  if ADown then
    Prev := FLastMouseDown
  else
    Prev := FLastMouseUp;
  Stamp.Valid  := True;
  Stamp.Down   := ADown;
  Stamp.Button := Button;
  Stamp.X      := X;
  Stamp.Y      := Y;
  Stamp.Time   := GetMessageTime;
  Stamp.OnBulb := False;
  if SameMouseStamp(Prev, ADown, Button, X, Y, Stamp.Time) then
  begin
    if Prev.OnBulb and ACanSwallow then
      Handled := True;
    Exit;
  end;
  // Wirft nicht (ausser Stapel/EAbort, s. uIDEFindingBulb).
  Stamp.OnBulb := FindingBulbMouse(Editor, Button, X, Y, ADown, ACanSwallow);
  if ADown then
    FLastMouseDown := Stamp
  else
    FLastMouseUp := Stamp;
  if Stamp.OnBulb then
  begin
    if ACanSwallow then
      Handled := True;
    Exit;
  end;
  if ADown then
    MouseDownCore(Editor, Button, Shift, X, Y);
end;

procedure TFindingEditorEvents.EditorMouseDown(const Editor: TWinControl;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Handled : Boolean;
begin
  try
    Handled := False;
    HandleEditorMouse(Editor, Button, Shift, X, Y, True, False, Handled);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.EditorMouseDown: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.EditorMouseUp(const Editor: TWinControl;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Handled : Boolean;
begin
  try
    Handled := False;
    HandleEditorMouse(Editor, Button, Shift, X, Y, False, False, Handled);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.EditorMouseUp: ' + DescribeException(E));
  end;
end;

{$IF CompilerVersion >= 37.0}
procedure TFindingEditorEvents.EditorMouseDown(const Editor: TWinControl;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer;
  var Handled: Boolean);
begin
  try
    HandleEditorMouse(Editor, Button, Shift, X, Y, True, True, Handled);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.EditorMouseDown: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.EditorMouseUp(const Editor: TWinControl;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer;
  var Handled: Boolean);
begin
  try
    HandleEditorMouse(Editor, Button, Shift, X, Y, False, True, Handled);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.EditorMouseUp: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.EditorKeyDown(const Editor: TWinControl;
  Key: Word; Shift: TShiftState; var Handled: Boolean);
begin
end;

procedure TFindingEditorEvents.EditorKeyUp(const Editor: TWinControl;
  Key: Word; Shift: TShiftState; var Handled: Boolean);
begin
end;

procedure TFindingEditorEvents.EditorSetCaretPos(const Editor: TWinControl;
  X, Y: Integer);
begin
end;
{$IFEND}

procedure TFindingEditorEvents.MouseDownCore(const Editor: TWinControl;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
// Click-Trigger fuer das Annotation-Overlay wenn die User-Option
// ShowOnHover deaktiviert ist (Default). Linksklick auf eine markierte
// Zeile zeigt das Overlay, das automatisch bis zur vollen Hint-Ansicht
// auffaltet (UX-Entscheid 2026-07-05: die fruehere Collapsed-Zwischenstufe
// mit Klick-zum-Auffalten ist entfallen). Im ShowOnHover-True-Modus ist
// dieser Pfad no-op weil das Overlay bereits beim Hover sichtbar wird.
var
  HitLine : Integer;
begin
  if Button <> mbLeft then Exit;
  if Editor <> FSavedEditor then Exit;

  // Nur-Text-Modus: DOPPELKLICK auf den gezeichneten Text-Hint VERWIRFT den
  // Fund (Konzept 2026-08-09, Entscheidung 3 - Ersatz des Close-Glyphs;
  // seit 2026-10-29 Doppel- statt Einfachklick, Nico: ein Einfachklick soll
  // nichts tun). RemoveMark loest Mehrzeilen-Bereiche ueber SpanFirst/
  // SpanLast komplett auf und invalidiert selbst; der naechste
  // Zeichendurchgang malt ohne Markierung auch keinen Text mehr - es gibt
  // nichts zu "verstecken". Kein Fenster-Pfad in diesem Modus.
  if GTextOnlyHint then
  begin
    DismissTextHintAt(X, Y, Shift);
    Exit;
  end;

  if not Assigned(GAnnotationOverlay) then Exit;
  if FRenderedRects.Count = 0 then Exit;
  if IsShowOnHoverEnabled then Exit;   // alter Pfad regelt das

  HitLine := HitTestLine(X, Y);
  if HitLine < 0 then
  begin
    // Klick auf nicht-markierte Zeile -> falls Overlay sichtbar ist (vom
    // vorherigen Marker-Klick), verstecken.
    if GAnnotationOverlay.Visible then
      GAnnotationOverlay.HideOverlay;
    FHoveredLine := -1;
    Exit;
  end;
  ShowOverlayForLine(HitLine);
end;
procedure TFindingEditorEvents.PaintGutter(const Rect: TRect;
  const Stage: TPaintGutterStage; const BeforeEvent: Boolean;
  var AllowDefaultPainting: Boolean;
  const Context: INTACodeEditorPaintContext);
// Laufzeit-Spur: ohne Schalter nur der Aufruf (FPerfOn aus BeginPaint).
var
  T0 : Int64;
begin
  try
    if not FPerfOn then
    begin
      PaintGutterCore(Rect, Stage, BeforeEvent, AllowDefaultPainting, Context);
      Exit;
    end;
    T0 := EditorPerfStamp;
    try
      PaintGutterCore(Rect, Stage, BeforeEvent, AllowDefaultPainting, Context);
    finally
      Inc(FPerfOwn, EditorPerfStamp - T0);
      if not BeforeEvent then
        Inc(FPerfGutters);
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.PaintGutter: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.PaintBulbStage(const ASegment: TRect;
  const Context: INTACodeEditorPaintContext);
// Dieselbe Malrunde wie die Fundmarken (BeginPaint..EndPaint, derselbe
// Notifier): die Birne ist eine weitere Dekoration der Caret-Zeile. Ohne
// gemalte Birne kostet der Aufruf einen Laengenvergleich; die Zeit steckt
// ohnehin in 'paint.own' (PaintGutter), 'bulb.paint' nennt sie einzeln.
var
  T0 : Int64;
begin
  if not Assigned(Context) then Exit;
  if not FPerfOn then
  begin
    FindingBulbPaintGutter(Context, ASegment);
    Exit;
  end;
  T0 := EditorPerfStamp;
  if FindingBulbPaintGutter(Context, ASegment) then
    EditorPerfEventUs('bulb.paint', EditorPerfUs(T0, EditorPerfStamp));
end;

procedure TFindingEditorEvents.PaintGutterCore(const Rect: TRect;
  const Stage: TPaintGutterStage; const BeforeEvent: Boolean;
  var AllowDefaultPainting: Boolean;
  const Context: INTACodeEditorPaintContext);
// Bereichs-Klammer im Gutter: senkrechter Strich ueber alle Zeilen des
// Blocks, Querbalken an der ersten und der letzten.
//
// WARUM ZUSAETZLICH ZUM STREIFEN IM CODE-BEREICH: der Streifen sitzt am
// linken Rand des CODES und wandert beim horizontalen Scrollen mit. Der
// Gutter steht fest - die Klammer bleibt also sichtbar, auch wenn der
// Nutzer nach rechts gescrollt hat.
//
// DEFENSIV: der Gutter ist neue OTA-Flaeche fuer dieses Plugin. Jeder
// Fehler hier landet im Zeichenpfad der IDE, deshalb frueh und oft raus,
// und AllowDefaultPainting bleibt unberuehrt - wir malen NEBEN die
// Standard-Anzeige, nie statt ihrer.
var
  Line : Integer;
  Mark : TFindingMark;
  GR   : TRect;
  CapR : TRect;
begin
  if BeforeEvent then Exit;
  if Stage = pgsEndPaint then
  begin
    PaintBulbStage(Rect, Context);
    Exit;
  end;
  if Stage <> pgsAnnotate then Exit;
  if not Assigned(GHighlighter) then Exit;
  if not Assigned(Context) then Exit;

  Line := Context.LogicalLineNum;
  if not GHighlighter.TryGetMark(Context.FileName, Line, Mark) then Exit;
  // Nur Bereichsfunde bekommen eine Klammer; einzeilige Funde haben im
  // Gutter nichts verloren - dort ist der Streifen im Code eindeutig.
  if Mark.SpanLast <= Mark.SpanFirst then Exit;
  if Mark.Color = clNone then Exit;

  Context.Canvas.Brush.Color := Mark.Color;
  Context.Canvas.Brush.Style := bsSolid;

  // Senkrechter Strich am RECHTEN Rand des Gutters, direkt neben dem Code.
  GR := Rect;
  GR.Left := GR.Right - GUTTER_BAR_W;
  if GR.Left < Rect.Left then GR.Left := Rect.Left;
  Context.Canvas.FillRect(GR);

  // Querbalken oben bzw. unten - dieselbe Logik wie im Code-Bereich,
  // inklusive SpanEndsHere fuer Zeilen, auf denen ein fremder Bereich
  // endet.
  //
  // ABER NICHT DASSELBE RECHTECK: DrawSpanCap laesst die Kappe von .Left
  // nach RECHTS wachsen. Im Code-Bereich stimmt das, weil der Streifen
  // dort linksbuendig sitzt. Im Gutter sitzt er RECHTSbuendig - uebergaebe
  // man GR (nur GUTTER_BAR_W breit), laege die Kappe im Gutter genau auf
  // den zwei Pixeln, die FillRect gerade in derselben Farbe gefuellt hat,
  // waere also unsichtbar, und ihr Rest liefe jenseits von Rect.Right aus
  // der zugewiesenen Flaeche heraus. Deshalb ein eigenes Rechteck, das vom
  // rechten Rand nach LINKS aufgezogen wird: die Kappe endet dann buendig
  // am senkrechten Strich, statt in ihm zu verschwinden.
  CapR := Rect;
  CapR.Left := Rect.Right - SPAN_CAP_WIDTH_PX;
  if CapR.Left < Rect.Left then CapR.Left := Rect.Left;

  if Mark.SpanRole = srFirst then
    DrawSpanCap(Context.Canvas, CapR, sceTop);
  if (Mark.SpanRole = srLast) or Mark.SpanEndsHere then
    DrawSpanCap(Context.Canvas, CapR, sceBottom);
end;
procedure TFindingEditorEvents.PaintText(const Rect: TRect; const ColNum: SmallInt; const Text: string; const SyntaxCode: TOTASyntaxCode; const Hilight, BeforeEvent: Boolean; var AllowDefaultPainting: Boolean; const Context: INTACodeEditorPaintContext); begin end;

procedure TFindingEditorEvents.EditorScrolled(const Editor: TWinControl;
  const Direction: TCodeEditorScrollDirection);
// Laufzeit-Log: ohne Schalter nur die Abfrage.
var
  T0 : Int64;
begin
  try
    if not EditorPerfOn then
    begin
      EditorScrolledCore(Editor);
      Exit;
    end;
    T0 := EditorPerfStamp;
    try
      EditorScrolledCore(Editor);
    finally
      EditorPerfEventUs('scroll', EditorPerfUs(T0, EditorPerfStamp));
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.EditorScrolled: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.EditorScrolledCore(const Editor: TWinControl);
begin
  // Beim Scroll wandern alle markierten Zeilen — gespeicherte Rects sind
  // sofort veraltet. Cache leeren, Overlay verbergen.
  // Die Gluehbirne zuerst und fuer JEDEN Editor (nicht nur FSavedEditor):
  // sie merkt nur vor und wandert danach aus ihrem Hilfsfenster mit.
  BulbTraceEditorEvent('scrolled', Editor);   // Spur der Birne, aus ohne Schalter
  FindingBulbEditorChanged(Editor);
  if Editor <> FSavedEditor then Exit;
  // F1: der Speicher wird gleich geleert - der Sichtzustand gilt als neu,
  // auch wenn TopRow danach wieder gleich ist (hin und zurueck gescrollt).
  FHitRepair.BumpGeneration;
  FRenderedRects.Clear;
  FRenderedTextEnds.Clear;
  // AUCH die Hint-Rechtecke (Review-Blocker 2026-08-13): sie zeigen nach
  // dem Scrollen auf die alten Bildschirmpositionen, und ein Klick dort
  // haette per DismissTextHintAt still den AUSGESCROLLTEN Fund verworfen
  // (bei Bereichsmarken den ganzen Block). Der Settle-Repaint fuellt die
  // Rechtecke sichtbarer Ankerzeilen ueber PaintAnchorBadge neu.
  FRenderedHintRects.Clear;
  FHoveredLine := -1;
  if Assigned(GAnnotationOverlay) then
    GAnnotationOverlay.HideOverlay;
  if Assigned(FHoverWatch) then
    FHoverWatch.Enabled := False;
  // KRITISCH fuer Hover nach Scroll: Markierte Zeilen explizit re-invalidieren
  // damit PaintLine sie neu malt und FRenderedRects beim naechsten
  // EditorMouseMove vollstaendig ist. Sonst trifft der Hit-Test eine vom
  // Editor schon gerenderte aber bei uns nicht mehr gecachte Zeile nicht
  // — das Hover-Overlay erscheint dann nicht.
  //
  // GEBUENDELT (2026-08-03): hier stand ein SOFORTIGES InvalidateAllLines.
  // Eine einzige Mausrad-Raste liefert mehrere Scroll-Ereignisse, und jedes
  // erzwang einen ZUSAETZLICHEN Voll-Repaint - zusaetzlich zu dem, den der
  // Editor durch das Scrollen ohnehin macht. Zusammen mit den Bereichsmarken,
  // seit denen fast jede sichtbare Zeile markiert ist und den teuren Zweig
  // durchlaeuft, war das die spuerbare Bremse.
  //
  // Der Aufruf selbst bleibt noetig: der Editor BLITTET beim Scrollen die
  // verschobenen Zeilen, unser Pro-Zeile-Callback feuert fuer sie also gar
  // nicht - der Repaint des Editors allein fuellt FRenderedRects nicht.
  //
  // Der Timer wird von jedem weiteren Scroll-Ereignis neu bewaffnet und
  // feuert genau einmal, wenn die Bewegung steht. Waehrend des Scrollens ist
  // der Cache ohnehin geleert und das Overlay verborgen (siehe oben) - in
  // diesem Fenster braucht ihn niemand.
  if Assigned(FScrollSettle) then
  begin
    FScrollSettle.Enabled := False;   // neu bewaffnen
    FScrollSettle.Enabled := True;
  end
  else if Assigned(GHighlighter) then
    GHighlighter.InvalidateAllLines;  // Notnagel ohne Timer
end;

procedure TFindingEditorEvents.DoScrollSettled(Sender: TObject);
// Die Scroll-Bewegung steht - jetzt der EINE Re-Invalidate.
begin
  FScrollSettle.Enabled := False;
  if Assigned(GHighlighter) then
    GHighlighter.InvalidateAllLines;
end;

procedure TFindingEditorEvents.RepairEmptyHitCache(const Editor: TWinControl);
// M-F1a (Review 2026-10-14): ein leerer Trefferspeicher heisst nicht
// "nichts zu tun". Nach Force/Dateiwechsel mit nur partiellem Paint ohne
// markierte Zeile blieb er leer, und der Count-Ausstieg in EditorMouseMove
// lag VOR dem Reparaturpfad - bis zum naechsten Sichtwechsel kein Hover,
// kein Klick. Fuer den Editor des Speichers mit vorhandenen Marken laeuft
// deshalb dieselbe Reparatur wie beim Fehltreffer (gedrosselt, einmal je
// Sichtzustand). Zeigervergleich - FSavedEditor wird nicht dereferenziert
// (Welle 1). Gate auf die Marken DIESER Datei (FLastPaintedFile), nicht
// auf irgendwelche: Marken in einer anderen Datei fuellten den Speicher
// dieses Editors nie, der Voll-Repaint waere umsonst (Gegen-Review
// Welle 1, Minor 7). FLastPaintedFile folgt JEDER gemalten Zeile, nicht nur
// markierten: PaintLine setzt es vor dem ShouldHighlight-Filter. Ein
// partieller Paint der neuen Datei ohne markierte Zeile stellt es also
// schon um (Review Woche G04-02, Verdacht nicht bestaetigt).
begin
  if (Editor = FSavedEditor) and Assigned(GHighlighter)
     and GHighlighter.HasMarksForFile(FLastPaintedFile)
     and WantsHitCacheRepair(Editor) then
    GHighlighter.InvalidateAllLines;
end;

procedure TFindingEditorEvents.EditorMouseMove(const Editor: TWinControl;
  Shift: TShiftState; X, Y: Integer);
var
  HitLine       : Integer;
begin
  try
    // Hot path: erst die billigsten Bailouts, dann Hit-Test, dann Show/Hide.
    // Nur-Text-Modus: es gibt kein Fenster zu zeigen oder zu verstecken -
    // ohne diesen Ausstieg bewaffnete jeder Hover den 200ms-FHoverWatch,
    // der nur ein nie gezeigtes Fenster verstecken kann (Review 2026-08-13).
    if GTextOnlyHint then Exit;
    if not Assigned(GAnnotationOverlay) or not Assigned(GHighlighter) then Exit;
    if FRenderedRects.Count = 0 then
    begin
      RepairEmptyHitCache(Editor);               // M-F1a, s. dort
      Exit;
    end;
    if Editor <> FSavedEditor then               // Maus in anderem Editor
    begin
      GAnnotationOverlay.HideOverlay;
      FHoveredLine := -1;
      Exit;
    end;
    // Defense-in-Depth: Tab-Switch ohne PaintLine-Trigger (rare, aber kommt
    // beim Show-without-Repaint vor). Wenn die zuletzt gemalte Datei nicht
    // dieselbe ist, die der GHighlighter aktiv haelt, sind FRenderedRects
    // stale - kein Overlay.
    if not GHighlighter.HasMarksForFile(FLastPaintedFile) then
    begin
      GAnnotationOverlay.HideOverlay;
      FHoveredLine := -1;
      FRenderedRects.Clear;
      FRenderedTextEnds.Clear;
      FRenderedHintRects.Clear;
      FHoverWatch.Enabled := False;
      // F1: jedes Leeren des Speichers zaehlt die Generation hoch - sonst
      // passte der Schluessel nach dem naechsten partiellen Paint wieder auf
      // den bestaetigten, und der Speicher bliebe unvollstaendig.
      FHitRepair.BumpGeneration;
      Exit;
    end;

    // Hit-Test gegen alle gerenderten Marker-Rects.
    HitLine := HitTestLine(X, Y);
    if HitLine < 0 then
    begin
      // Maus hat die markierte Zeile verlassen - aber wenn sie gerade ueber
      // dem Overlay schwebt, NICHT verstecken (sonst kann der Close-[x]-
      // Button nie erreicht werden). HoverWatch-Timer laeuft weiter; sobald
      // der User Editor + Overlay verlaesst, kicked DoHoverWatch das Hide.
      if IsCursorOverOverlay then Exit;
      GAnnotationOverlay.HideOverlay;
      FHoveredLine := -1;
      FHoverWatch.Enabled := False;
      // STALE-CACHE-WORKAROUND: Wenn wir Marks haben aber FRenderedRects
      // weniger Eintraege als FMarks hat, koennten Rects fuer sichtbare
      // Marker fehlen (passiert nach Wheel-Scroll bei dem EditorScrolled
      // nicht zuverlaessig feuert). Re-Invalidate forciert PaintLine, damit
      // FRenderedRects beim naechsten MouseMove vollstaendig ist.
      //
      // F1 (Caret-Untersuchung 2026-10-12): hier stand nur eine Drossel
      // ("max alle 500ms"). Jeder Fehltreffer - auch ueber Fortsetzungszeilen
      // eines Bereichsfunds, im Gutter oder bei einem von Windows
      // synthetisierten WM_MOUSEMOVE - malte damit alle 500 ms den ganzen
      // Editor neu, und jeder dieser Paints startete die Blinkphase des
      // Carets neu: er blinkte unregelmaessig, und das Blink-Ende nach ~5 s
      // kam nie. Jetzt repariert der Fehltreffer nur, wenn sich der
      // Sichtzustand seit dem letzten bestaetigten Voll-Repaint geaendert hat
      // (uHitCacheRepair) - ein zweiter im selben Zustand kann dem Speicher
      // nichts hinzufuegen. Die Drossel bleibt als Obergrenze.
      if Assigned(GHighlighter) and GHighlighter.HasMarks
         and WantsHitCacheRepair(Editor) then
        GHighlighter.InvalidateAllLines;
      Exit;
    end;

    // Schon dieselbe Zeile UND Overlay sichtbar -> nichts zu tun (Cache hit
    // vermeidet redundante ShowAt-Calls bei Mausbewegung INNERHALB der Zeile).
    // Wichtig: nur wenn Overlay tatsaechlich sichtbar ist, sonst wuerden wir
    // verpassen es zu re-zeigen wenn es zwischendurch versteckt wurde
    // (Window-Deactivate, Hide-on-Mouse-Leave, Editor-Repaint, ...).
    if (HitLine = FHoveredLine) and GAnnotationOverlay.Visible then
    begin
      FHoverWatch.Enabled := True;
      Exit;
    end;

    // User-Option: Overlay erscheint NUR beim Klick (Default), nicht beim
    // Hover. EditorMouseDown ruft denselben ShowOverlayForLine-Helper.
    if not IsShowOnHoverEnabled then
    begin
      // Hover-Path deaktiviert - HoverWatch-Timer trotzdem laufen lassen
      // damit das Overlay nach Leave wieder versteckt wird (User klickte
      // vorher, jetzt verlaesst er die Zeile).
      FHoverWatch.Enabled := True;
      Exit;
    end;

    ShowOverlayForLine(HitLine);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.EditorMouseMove: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.ShowOverlayForLine(AHitLine: Integer);
// Zentraler Entry-Point fuer Overlay-Show. Wird von EditorMouseMove (Hover-
// Modus) und EditorMouseDown (Click-Modus) gleichermassen genutzt - der
// gesamte Geometrie- + ShowAt-Code lebt hier.
var
  P             : TPoint;
  AWidth, LineH : Integer;
  Mark          : TFindingMark;
  HitRect       : TRect;
begin
  // Nur-Text-Modus: der Hint steht permanent auf der Canvas - kein
  // Fenster, kein Hover-Timer, keine Show/Hide-Logik (Konzept
  // 2026-08-09, Entscheidung 1). Der Kurzschluss sitzt bewusst HIER,
  // der einen Stelle, durch die Klick- UND Hover-Pfad laufen.
  if GTextOnlyHint then Exit;
  if not Assigned(GAnnotationOverlay) or not Assigned(GHighlighter) then Exit;
  if AHitLine < 0 then Exit;

  // Annotation-Texte fuer die getroffene Zeile holen.
  if not GHighlighter.TryGetMark(FLastPaintedFile, AHitLine, Mark) then Exit;
  if not FRenderedRects.TryGetValue(AHitLine, HitRect) then Exit;

  // WS_CHILD-Modus: Position = Editor-Client-Koordinaten.
  // OverlayPosition aus analyser.ini steuert die Geometrie:
  //   sameline (Default): Title-Bar erscheint INLINE am rechten Zeilenende
  //                       (rechts neben dem Code-Text), P.Y = HitRect.Top.
  //                       Die Auffalt-Animation waechst nach unten in die
  //                       Code-Zeilen darunter. P.X kommt aus
  //                       FRenderedTextEnds (LineState.VisibleTextRect.Right);
  //                       Fallback CodeRect.Left + 60% wenn nicht erfasst.
  //   below             : Overlay startet eine Zeile UNTER der Finding-Zeile
  //                       in voller Code-Breite (alte Default, Befund-Zeile
  //                       bleibt sichtbar).
  // Wert wird hier pro Hover-Enter (= rare) frisch gelesen; kein Cache
  // noetig - der Hot-Path EditorMouseMove cached bereits via FHoveredLine.
  if SameText(GetOverlayPositionSetting, 'sameline') then
  begin
    // X = TextEnd + 8px Gap; nach links clampen wenn der Code rechts ueber
    // das Fenster hinausragt (mindestens MIN_INLINE_W vom rechten Rand).
    const MIN_INLINE_W = 320;
    const GAP_AFTER_CODE = 8;
    var TextEndX : Integer;
    if not FRenderedTextEnds.TryGetValue(AHitLine, TextEndX) then
      TextEndX := HitRect.Left + ((HitRect.Right - HitRect.Left) * 6) div 10;
    P.X := TextEndX + GAP_AFTER_CODE;
    if P.X > HitRect.Right - MIN_INLINE_W then
      P.X := HitRect.Right - MIN_INLINE_W;
    if P.X < HitRect.Left then P.X := HitRect.Left;
    P.Y := HitRect.Top;
    AWidth := HitRect.Right - P.X;
    if AWidth < MIN_INLINE_W then AWidth := MIN_INLINE_W;
  end
  else
  begin
    P.X := HitRect.Left;
    P.Y := HitRect.Bottom;
    AWidth := HitRect.Right - HitRect.Left;
    if AWidth < 200 then AWidth := 200;
  end;
  // M1 (2026-09-20): Breite auf MAX_HINT_CHARS Zeichen deckeln. Auf
  // einem breiten Bildschirm zog sich das Panel sonst ueber die volle
  // Code-Breite - Text, den niemand zeilenweise verfolgt. Gemessen an
  // der ZEICHENBREITE des Editors statt in Pixeln: so gilt dieselbe
  // Grenze bei jeder DPI und jeder Schriftgroesse.
  if (FSavedCharWidth > 0) and
     (AWidth > MAX_HINT_CHARS * FSavedCharWidth) then
    AWidth := MAX_HINT_CHARS * FSavedCharWidth;
  // M6 (2026-09-20): und in den SICHTBAREN Editor hinein deckeln. AWidth
  // kommt aus HitRect (dem CodeRect), das bei horizontalem Scrollen ueber
  // den Client hinausreichen kann. Das Overlay ist ein WS_CHILD des
  // Editors und wird an dessen Rand HART abgeschnitten (s. Kopf von
  // uIDEAnnotationOverlay) - die letzte Pixelspalte faellt dann weg, und
  // mit ihr die rechte Rahmenkante. Genau das war am Bau vom 20.09. zu
  // sehen ("unten und rechts fehlt").
  if Assigned(FSavedEditor) and (FSavedEditor.ClientWidth > 0) and
     (P.X + AWidth > FSavedEditor.ClientWidth) then
    AWidth := FSavedEditor.ClientWidth - P.X;
  LineH := FSavedCharHeight;
  if LineH < 16 then LineH := 20;  // Fallback wenn CharHeight nicht gesetzt
  try
    // Mini-Badge-W (PaintLine zeichnet sie aus BadgeIcon + ' ' + Mark.Badge
    // in Segoe UI 8 bold + 12px Padding). Schaetzung: 6px pro Badge-Char
    // + 18px fuer das Emoji-Icon (Surrogate-Pair = 2 UTF-16 Chars, aber
    // Emoji rendert breiter als ein Text-Char). +12px Box-Padding. Wenn
    // BadgeIcon='' (unbekannter TypeText) entfaellt der Icon-Anteil.
    // Nur im sameline-Modus relevant.
    var EstBadgeW : Integer := 0;
    if SameText(GetOverlayPositionSetting, 'sameline') then
    begin
      EstBadgeW := Length(Mark.Badge) * 6 + 12;
      if BadgeIcon(Mark.Badge) <> '' then
        Inc(EstBadgeW, 18);
    end;

    GAnnotationOverlay.ShowAt(FSavedEditor, P.X, P.Y, AWidth, LineH,
      Mark.Title, Mark.Desc, Mark.Badge, Mark.Color, Mark.Fix,
      FLastPaintedFile, AHitLine, EstBadgeW,
      Mark.StructureChain, Mark.AfterChain);
    FHoveredLine := AHitLine;
    // Hide-on-mouse-leave Timer aktivieren.
    FHoverWatch.Enabled := True;
  except
  end;
end;

procedure TFindingEditorEvents.BeginPaint(const Editor: TWinControl;
  const ForceFullRepaint: Boolean);
begin
  try
    // Laufzeit-Log (s. FPerfOn): ohne Schalter nur diese Abfrage.
    FPerfOn := EditorPerfOn;
    if FPerfOn then
    begin
      FPerfOwn     := 0;
      FPerfLines   := 0;
      FPerfGutters := 0;
      FPerfDeco    := 0;
      FPerfDecoT   := 0;
      FPerfStart   := EditorPerfStamp;
    end;
    // WICHTIG: FRenderedRects NUR bei ForceFullRepaint leeren!
    //
    // Caret-Blink + jeder MouseMove triggern partielle Repaints
    // (ForceFullRepaint=False) bei denen PaintLine NICHT fuer alle markierten
    // Zeilen gerufen wird (nur der Caret-Bereich wird neu gemalt). Wuerden
    // wir hier unbedingt leeren, bliebe der Hit-Test-Cache leer und Hover
    // wuerde nicht greifen.
    //
    // Bei partiellen Repaints bleiben die markierten Zeilen sichtbar auf
    // dem Bildschirm — also bleiben die gespeicherten Rects gueltig.
    if (Editor = FSavedEditor) and ForceFullRepaint then
    begin
      FRenderedRects.Clear;
      FRenderedTextEnds.Clear;
      FRenderedHintRects.Clear;
      // F1 (Gegenpruefung 2.8, Ergaenzung 1): der Speicher ist leer, der
      // Sichtzustand aber unveraendert. War dieser Paint nur partiell, muss
      // der naechste Fehltreffer noch EINMAL reparieren duerfen. Laeuft er im
      // Auftrag einer Reparatur, bestaetigt EndPaint gleich den neuen Stand
      // mit - eine Repaint-Schleife entsteht daraus nicht.
      FHitRepair.BumpGeneration;
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.BeginPaint: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.PaintMarkDecorations(
  const Context: INTACodeEditorPaintContext;
  const ASegment, ACodeRect: TRect; ALine, ATextEndX: Integer);
// Streifen + Mini-Infobar einer markierten Zeile. Aus PaintLine gezogen,
// weil der eigene Detektor die Routine nach der Mehrzeilen-Erweiterung als
// zu komplex gemeldet hat - zerlegt statt unterdrueckt.
var
  SR        : TRect;
  Mark      : TFindingMark;
  StripeCol : TColor;
  HasMark   : Boolean;
  Parts     : TDecoParts;
begin
  // Laufzeit (2026-12-18): der D13-Editor ruft je Zeile einmal je
  // Abschnitt (s. DecoPartsForSegment). Ein Aufruf, dessen Abschnitt
  // weder Streifen noch Hint schneidet, malt nichts - das war der
  // groesste Posten der eigenen Zeit beim Scrollen.
  Parts := DecoPartsForSegment(ASegment, ACodeRect, ATextEndX,
                               DECO_STRIPE_ZONE_PX);
  if Parts = [] then Exit;

  // Stripe-Farbe + Mark fuer Mini-Infobar holen.
  HasMark := GHighlighter.TryGetMark(Context.FileName, ALine, Mark);
  StripeCol := ACCENT_ERROR;
  if HasMark and (Mark.Color <> clNone) then
    StripeCol := Mark.Color;

  // ---- Mehrzeilen-Befund: Fortsetzungszeilen ------------------------------
  // Ein DuplicateBlock ueber 59-61 belegt drei Zeilen, ist aber EIN Befund.
  // Der Streifen laeuft in VOLLER Akzentfarbe ueber alle Bereichszeilen -
  // als durchgehender Balken. Den Anker unterscheidet die Infobar, die es
  // nur dort gibt; der Streifen selbst traegt keine Hierarchie.
  //
  // GESCHEITERT und zurueckgenommen: die erste Fassung mischte die
  // Fortsetzungszeilen zu 45 % Richtung Schwarz/Weiss ab. Nachgerechnet
  // ergibt das auf dunklen Themes Luminanz 56-73 gegen einen
  // Editor-Hintergrund von ~30-45 - beim Gray-Schema war #3A3A3A auf
  // #2D2D30 schlicht unsichtbar. Da Fortsetzungszeilen bewusst kein Badge
  // tragen, war der Streifen ihr EINZIGES Signal: die Bereichsmarkierung
  // existierte, ohne wahrnehmbar zu sein ("die range wird nicht markiert").
  // Ein 3px-Streifen hat keine Reserve fuer Abstufung - wenn er da ist,
  // dann ganz.
  var IsContinuation : Boolean :=
        HasMark and (Mark.SpanRole in [srMiddle, srLast]);

  // 3px Stripe am linken Rand des Code-Bereichs.
  // Hinweis: Parameter 'Rect' verdeckt Winapi.Windows.Rect, deshalb SR direkt nutzen.
  if dpStripe in Parts then
  begin
    SR := ACodeRect;
    SR.Right := SR.Left + STRIPE_WIDTH_PX;
    Context.Canvas.Brush.Color := StripeCol;
    Context.Canvas.Brush.Style := bsSolid;
    Context.Canvas.FillRect(SR);
  end;

  // ---- Klammer-Enden bei Mehrzeilen-Befunden ------------------------------
  // Auf der ERSTEN und der LETZTEN Zeile des Bereichs bekommt der Streifen
  // einen kurzen Querbalken nach rechts. Aus dem senkrechten Strich wird
  // damit eine Klammer, die Anfang und Ende des Blocks benennt statt ihn
  // nur einzufaerben.
  //
  // BEWUSST RECHTECKE, KEINE ZEICHEN. Ein '#$250C' waere schriftart- und
  // DPI-abhaengig (fehlendes Glyph -> Ersatzkaestchen, 150 % -> unscharf)
  // und saehe am Ende genauso aus. Zeichen im Code-Bereich waeren hier
  // ohnehin nicht darstellbar: wir haengen in plsBackground, die IDE malt
  // den Code-Text DANACH darueber. Die Mini-Infobar funktioniert nur, weil
  // sie rechts HINTER dem Textende sitzt.
  //
  // Die Querbalken liegen unter der Einrichtung der Zeile. Bei Code ohne
  // jede Einrueckung schieben sie sich unter das erste Zeichen - deshalb
  // sind sie kurz (CAP_WIDTH_PX) und nicht breiter.
  //
  // Eine Zeile kann BEIDE Kappen brauchen: wenn dort ein eigener Bereich
  // beginnt und zugleich ein fremder endet. Deshalb zwei getrennte ifs und
  // kein if/else.
  if HasMark and (dpStripe in Parts) then
  begin
    if Mark.SpanRole = srFirst then
      DrawSpanCap(Context.Canvas, ACodeRect, sceTop);
    if (Mark.SpanRole = srLast) or Mark.SpanEndsHere then
      DrawSpanCap(Context.Canvas, ACodeRect, sceBottom);
  end;

  // ---- Mini-Infobar am rechten Zeilenende ----
  // Format: ◀ <Badge>  (z.B. "◀ BUG · ERROR")
  // Permanent sichtbar - jeder PaintLine-Tick zeichnet sie neu.
  // Background = Severity-Akzent, Foreground = Kontrast (weiss/schwarz
  // je nach Luminanz). 8px Gap nach dem Code, ~10px Padding.
  //
  // NUR auf der Ankerzeile. Das ist die Regel, an der die ganze
  // Mehrzeilen-Darstellung haengt: ein 7-Zeilen-Block mit sieben Badges
  // liest sich wie sieben Befunde und waere schlechter als der Zustand
  // vorher. Genau eine Infobar macht aus sieben markierten Zeilen optisch
  // einen Befund.
  if HasMark and (dpHint in Parts) and (Mark.Badge <> '')
     and (ATextEndX > 0) and not IsContinuation then
    PaintAnchorBadge(Context, Mark, StripeCol, ACodeRect, ALine, ATextEndX);
end;

procedure TFindingEditorEvents.PaintAnchorBadge(
  const Context: INTACodeEditorPaintContext; const AMark: TFindingMark;
  AStripeCol: TColor; const ACodeRect: TRect; ALine, ATextEndX: Integer);
// Nur-Text-Variante (Konzept 2026-08-09): der transparente Text ersetzt
// die Mini-Infobar DAUERHAFT an der Ankerzeile - kein Trigger, kein
// Fenster (Entscheidung 1). Die Ankerzeilen-Regel (not IsContinuation)
// prueft der Aufrufer - sonst zerfiele ein Mehrzeilen-Befund optisch in
// mehrere. Das gezeichnete Rechteck wandert in den Klick-Cache; ein
// Fehlschlag (kein Platz) raeumt den Eintrag, sonst traefe ein Klick
// den Geist der letzten Position.
var
  HintR : TRect;
begin
  if GTextOnlyHint then
  begin
    if DrawTextHint(Context.Canvas, AMark, AStripeCol, ACodeRect,
                    ATextEndX, HintR,
                    Context.EditorState.CharWidth) then
      FRenderedHintRects.AddOrSetValue(ALine, HintR)
    else
      FRenderedHintRects.Remove(ALine);
  end
  else
  begin
    DrawMiniInfoBar(Context.Canvas, AMark, AStripeCol, ACodeRect, ATextEndX);
  end;
end;

procedure TFindingEditorEvents.DismissTextHintAt(X, Y: Integer;
  Shift: TShiftState);
// Vertrag an der Deklaration. Klick NEBEN alle Texte: bewusst kein
// Verhalten - der Klick setzt nur die Schreibmarke (und vergisst einen
// gemerkten ersten Klick).
//
// Doppelklick = ssDouble vom Editor ODER zweiter Klick auf DENSELBEN Hint
// innerhalb der System-Doppelklickzeit und -flaeche. Der eigene Abgleich
// ist der Normalweg, falls das Editorfenster ohne CS_DBLCLKS laeuft und
// nie ssDouble meldet; liefert es ssDouble, endet der Weg gleich.
//
// ZWEIPHASIG (Review 2026-08-13): erst den Treffer suchen, DANN
// RemoveMark - nie waehrend einer aktiven Dictionary-Enumeration
// mutieren. RemoveMark raeumt ueber ResetState inzwischen auch
// FRenderedHintRects; ein Aufruf im Schleifenrumpf leerte damit das
// gerade enumerierte Dictionary (Delphis Enumerator wirft nicht, er
// iteriert undefiniert weiter - im Krisenpfad dieses Plugins kein
// Zustand, auf den man baut).
var
  HintHit  : TPair<Integer, TRect>;
  HitKey   : Integer;
  Found    : Boolean;
  NowMs    : UInt64;
  IsDouble : Boolean;
begin
  if not Assigned(GHighlighter) then Exit;
  Found  := False;
  HitKey := 0;
  for HintHit in FRenderedHintRects do
    if PtInRect(HintHit.Value, Point(X, Y)) then
    begin
      HitKey := HintHit.Key;
      Found  := True;
      Break;
    end;
  if not Found then
  begin
    FHintClickLine := -1;
    Exit;
  end;
  NowMs := GetTickCount64;
  IsDouble := (ssDouble in Shift) or
    ((FHintClickLine = HitKey) and
     (NowMs - FHintClickMs <= UInt64(GetDoubleClickTime)) and
     (Abs(X - FHintClickPt.X) <= GetSystemMetrics(SM_CXDOUBLECLK)) and
     (Abs(Y - FHintClickPt.Y) <= GetSystemMetrics(SM_CYDOUBLECLK)));
  if IsDouble then
  begin
    FHintClickLine := -1;
    GHighlighter.RemoveMark(FLastPaintedFile, HitKey);
  end
  else
  begin
    FHintClickLine := HitKey;
    FHintClickMs   := NowMs;
    FHintClickPt   := Point(X, Y);
  end;
end;

procedure TFindingEditorEvents.PaintLine(const Rect: TRect;
  const Stage: TPaintLineStage; const BeforeEvent: Boolean;
  var AllowDefaultPainting: Boolean;
  const Context: INTACodeEditorPaintContext);
// Laufzeit-Spur: ohne Schalter nur der Aufruf (FPerfOn aus BeginPaint).
var
  T0 : Int64;
begin
  try
    if not FPerfOn then
    begin
      PaintLineCore(Rect, Stage, BeforeEvent, AllowDefaultPainting, Context);
      Exit;
    end;
    T0 := EditorPerfStamp;
    try
      PaintLineCore(Rect, Stage, BeforeEvent, AllowDefaultPainting, Context);
    finally
      Inc(FPerfOwn, EditorPerfStamp - T0);
      if not BeforeEvent then
        Inc(FPerfLines);
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.PaintLine: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.PaintLineCore(const Rect: TRect;
  const Stage: TPaintLineStage; const BeforeEvent: Boolean;
  var AllowDefaultPainting: Boolean;
  const Context: INTACodeEditorPaintContext);
var
  CodeRect  : TRect;
  Line      : Integer;
  CharH     : Integer;
  CharW     : Integer;
begin
  if not Assigned(GHighlighter) then Exit;
  if not Assigned(Context) or not Assigned(Context.EditControl) then Exit;
  // AllowedLineStages = [plsBackground] -> Stage ist immer plsBackground hier.
  // BeforeEvent=False: Default-Hintergrund bereits gemalt, Stripe drueber legen.
  if BeforeEvent then Exit;

  // Tab-Switch-Detection: wenn die jetzt gemalte Datei nicht dieselbe ist
  // wie die letzte, sind die in FRenderedRects gespeicherten Hit-Test-
  // Rechtecke der alten Datei stale. Beim ersten MouseMove auf der neuen
  // Datei wuerde das Hover-Overlay sonst eine Stripe-Zeile der alten
  // Datei anhand der Y-Koordinate falsch matchen und einen unrelated
  // Befund anzeigen. Vor dem Befuellen der Rects fuer die neue Datei
  // einmalig den Stale-Cache leeren.
  if not SameText(Context.FileName, FLastPaintedFile) then
  begin
    FRenderedRects.Clear;
    FRenderedTextEnds.Clear;
    FRenderedHintRects.Clear;
    // Eingesammelte Stale-Zeilen gehoeren zur ALTEN Datei. Bleiben sie
    // liegen, raeumt EndPaint sie gegen die NEUE ab - dieselbe
    // Zeilennummer, ein fremder Fund.
    FStaleLines.Clear;
    FHoveredLine := -1;
    FLastPaintedFile := Context.FileName;
    if Assigned(GAnnotationOverlay) then
      GAnnotationOverlay.HideOverlay;
    if Assigned(FHoverWatch) then
      FHoverWatch.Enabled := False;
    // F1 (Review F1 2026-10-12): der Speicher ist leer. Kehrt dieselbe
    // Datei zurueck (zweiter Editor malt C, dann wieder A), waere der
    // Schluessel ohne Hochzaehlen wieder der bestaetigte - und ein
    // partieller Paint von A liesse Hover und Klick auf den uebrigen
    // markierten Zeilen tot. Laeuft der Wechsel im angeforderten Repaint,
    // bestaetigt EndPaint den neuen Stand gleich mit.
    FHitRepair.BumpGeneration;
  end;

  Line := Context.LogicalLineNum;
  if not GHighlighter.ShouldHighlight(Context.FileName, Line) then Exit;

  // Lazy-Attach des Line-Trackers: dieselbe Datei wird gerade gemalt,
  // also ist sie definitiv in einem Editor offen. AttachLineTracker
  // findet den Buffer und haengt sich ein. Cheaper Idempotenz-Check
  // ueber FLineTrackers - ein vorhandener Slot wird nicht neu gebaut.
  GHighlighter.EnsureLineTracker(Context.FileName);

  // CharHeight fuer DPI-bewusstes Overlay-Sizing in EditorMouseMove verwenden.
  CharH := Context.EditorState.CharHeight;
  CharW := Context.EditorState.CharWidth;
  // F1: VOR dem Ueberschreiben von FSavedEditor und den Massen vergleichen.
  NoteCharMetrics(Context.EditControl, CharH, CharW);
  FSavedEditor     := Context.EditControl;
  FSavedEditorWnd  := Context.EditControl.Handle;  // im Paint sicher allokiert
  CodeRect         := Context.LineState.CodeRect;
  FSavedCharHeight := CharH;
  FSavedCharWidth  := CharW;
  // Rect cachen damit EditorMouseMove pro Zeile den Hit-Test machen kann.
  FRenderedRects.AddOrSetValue(Line, CodeRect);
  // VisibleTextRect.Right = X-Pixel wo der sichtbare Code-Text endet.
  // Wird im 'sameline'-OverlayPosition-Modus genutzt um die Title-Bar
  // direkt rechts neben dem Code zu platzieren statt drueber zu legen.
  // ZUSAETZLICH: Mini-Infobar (Type / Severity) wird beim PaintLine
  // direkt hier rechts neben dem Code gezeichnet.
  var TextEndX : Integer := -1;
  try
    TextEndX := Context.LineState.VisibleTextRect.Right;
    FRenderedTextEnds.AddOrSetValue(Line, TextEndX);
  except
    // VisibleTextRect kann bei manchen Edge-Cases (gefoldete Zeilen, leere
    // Files) nicht verfuegbar sein - EditorMouseMove faellt dann auf
    // CodeRect.Left zurueck.
  end;

  // Ziel 2 des Konzepts 2026-08-09: hat sich der Text dieser Zeile seit
  // dem ersten Anblick geaendert, ist der Fund bis zum naechsten Scan
  // nicht mehr belegt - die MARKIERUNG faellt, nicht nur der Hint (nur
  // verstecken hiesse: Streifen bleibt, naechste Mausbewegung holt den
  // Hint zurueck, fuer den Nutzer "passiert nichts").
  //
  // Hier wird nur EINGESAMMELT. Das Abraeumen macht EndPaint.
  //
  // Zwei Dinge sind an diesem Weg ungemessen geblieben und stehen im
  // Todo (Punkte 0.1 und 0.2), weil hier niemand laufen lassen kann:
  //   * ob PaintLine beim Tippen ueberhaupt feuert und LineState.Text
  //     dann schon den neuen Text traegt. Faellt das negativ aus, wirkt
  //     die Loeschung erst beim naechsten Repaint (Scrollen, Fokus) -
  //     spaeter, nie falsch.
  //   * was der Text-Zugriff im Repaint kostet. Er ist der einzige
  //     Zusatzaufwand dieses Merkmals; wird das Scrollen zaeh, ist das
  //     die Stelle (Konzept 4.4 schlaegt dann einen 32-Bit-Hash statt
  //     des Strings vor - der String muss trotzdem geholt werden).
  //
  // Der Vergleich laeuft gegen den eigenen frueheren Schnappschuss aus
  // derselben Quelle: liefert LineState.Text dauerhaft Unsinn, ist es
  // derselbe Unsinn, und es passiert nichts.
  //
  // Das gilt aber nur, SOLANGE die Marke synchron mit ihrer Zeile
  // wandert (Review 2026-08-21 - die erste Fassung behauptete hier
  // pauschal "kann NICHT falsch ausloesen", und das ist zu viel). Zwei
  // Bestandspfade brechen die Kopplung, danach vergleicht der Test den
  // Schnappschuss von Zeile A gegen den Text von Zeile B:
  //   * AttachLineTracker ueberspringt eine Zeile still, wenn
  //     Tracker.AddLine wirft (Marke jenseits des Dateiendes). Diese
  //     Marke wandert bei einem Einfuegen OBERHALB nicht mit, alle
  //     anderen schon.
  //   * OnLineMoved laesst zwei Marken auf derselben Zeile kollidieren
  //     (zusammengefuegte Zeilen), AddOrSetValue behaelt eine davon.
  // Pfad 1 ist unten in AttachLineTracker entschaerft (uebersprungene
  // Zeilen verlieren ihren Schnappschuss und gelten wieder als "nie
  // gesehen"); bei Pfad 2 ist die Loeschung inhaltlich vertretbar.
  try
    if GHighlighter.NoteLineText(Context.FileName, Line,
                                 Context.LineState.Text)
       and (FStaleLines.IndexOf(Line) < 0) then
      FStaleLines.Add(Line);
  except
    // Wie oben: LineState kann in Randfaellen werfen. Ein Fund, der
    // deshalb stehen bleibt, ist der harmlose Ausgang.
  end;

  if FPerfOn then
  begin
    var T0 : Int64 := EditorPerfStamp;
    PaintMarkDecorations(Context, Rect, CodeRect, Line, TextEndX);
    Inc(FPerfDeco);
    Inc(FPerfDecoT, EditorPerfStamp - T0);
  end
  else
    PaintMarkDecorations(Context, Rect, CodeRect, Line, TextEndX);
end;

procedure TFindingEditorEvents.SweepEditedLines;
// Vertrag an der Deklaration.
begin
  // ---- Ziel 2 (Konzept 2026-08-09): bearbeitete Fundzeilen fallen ----
  // Eingesammelt hat PaintLine. Abgeraeumt wird HIER, weil RemoveMark
  // das Dictionary veraendert, aus dem waehrend des Malens gelesen wird.
  //
  // Zwei Fallen, beide von RemoveMark selbst gestellt: es ruft am Ende
  // ResetState, und das leert FLastPaintedFile UND FStaleLines. Deshalb
  // wird der Dateiname vorher gesichert - sonst bekaeme der ZWEITE
  // Aufruf einen leeren Namen und traefe nichts - und die Liste vorher
  // in ein lokales Array umgehaengt, sonst iterierte die Schleife ueber
  // eine Liste, die ihr unter den Fuessen geleert wird.
  //
  // Mehrzeilige Befunde nimmt RemoveMarks als GANZES mit - eine Aenderung
  // in der mittleren Zeile raeumt den kompletten Bereich ab. Gesucht wird
  // ueber die Bereichskennung im ganzen Bucket, nicht ueber das
  // Zahlenfenster SpanFirst..SpanLast: das verschiebt OnLineMoved pro
  // Marke um unterschiedliche Deltas, und nach einem Enter mitten im Block
  // lagen die abgedrifteten Geschwister ausserhalb des Fensters.
  // Ausnahme sind Bereiche OHNE Kennung (von DemoteOverlappingSpans
  // zurueckgestuft) - fuer die gilt weiter das Zahlenfenster.
  //
  // Das Overlay versteckt RemoveMarks selbst - im Textmodus gibt es
  // nichts zu verstecken, ohne Marke zeichnet der naechste Durchgang
  // nichts.
  //
  // EIN Aufruf fuer ALLE stale Zeilen, nicht einer pro Zeile: jeder
  // kostet einen kompletten Neuaufbau des IOTAEditLineTracker plus
  // Invalidate plus ResetState. Bei einem Mehrzeilen-Befund waere das
  // N-mal dieselbe OTA-Chirurgie in EINEM Zeichendurchgang.
  //
  // try/except ist der Hausstandard dieser Unit an jeder OTA-Beruehrung
  // (TFileClosingNotifier, InvalidateAllLines, OnLineMoved, beide
  // Detach-Routinen): eine Exception aus dem Tracker-Umbau darf den
  // EndPaint-Callback der IDE nicht verlassen. Genau diese Klasse hat
  // dem Plugin schon zwei Abstuerze gekostet.
  if FStaleLines.Count > 0 then
  begin
    var StaleFile : string := FLastPaintedFile;
    var Stale : TArray<Integer> := FStaleLines.ToArray;
    FStaleLines.Clear;
    if Assigned(GHighlighter) and (StaleFile <> '') then
      try
        GHighlighter.RemoveMarks(StaleFile, Stale);
      except
        // Bewusst still: siehe file-weiten EmptyExcept-Vermerk oben.
      end;
  end;
end;

procedure TFindingEditorEvents.EndPaint(const Editor: TWinControl);
// Laufzeit-Log: je Malrunde 'paint' (Wanduhr BeginPaint..EndPaint, also
// IDE + Plugin), 'paint.own' (eigene Zeit in PaintLine/PaintGutter/
// EndPaint), 'paint.deco' (davon die Fundmarkierungen) und - fuer Runden,
// die Zeilen malten - 'frame', den Abstand zur vorigen solchen Runde: so
// zeigt das Log Ruckler auch dann, wenn kein Plugin-Teil teuer ist.
var
  T0   : Int64;
  T1   : Int64;
  Wall : TPerfEvent;
begin
  try
    if not FPerfOn then
    begin
      EndPaintCore(Editor);
      Exit;
    end;
    FPerfOn := False;
    T0 := EditorPerfStamp;
    try
      EndPaintCore(Editor);
    finally
      T1 := EditorPerfStamp;
      Wall := PerfEvent('paint', EditorPerfUs(FPerfStart, T1));
      Wall.FileName := FLastPaintedFile;
      EditorPerfEvent(Wall);
      EditorPerfEventUs('paint.own', EditorPerfUs(0, FPerfOwn + (T1 - T0)));
      if FPerfDeco > 0 then
        EditorPerfEventUs('paint.deco', EditorPerfUs(0, FPerfDecoT));
      if FPerfLines > 0 then
      begin
        if (FPerfFrame <> 0) and (EditorPerfUs(FPerfFrame, FPerfStart)
              <= Int64(PERF_FRAME_GAP_MAX_MS) * 1000) then
          EditorPerfEventUs(PERF_KIND_FRAME, EditorPerfUs(FPerfFrame, FPerfStart));
        FPerfFrame := FPerfStart;
      end;
      EditorPerfTick;
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFindingEditorEvents.EndPaint: ' + DescribeException(E));
  end;
end;

procedure TFindingEditorEvents.EndPaintCore(const Editor: TWinControl);
var
  Line : Integer;
  Mark : TFindingMark;
  ToRemove : TList<Integer>;
begin
  // Gluehbirne: fuer JEDEN Editor vormerken, bewegt wird ausserhalb des
  // Zeichenpfads (uIDEFindingBulb).
  BulbTraceEditorEvent('endpaint', Editor);   // Spur der Birne, aus ohne Schalter
  FindingBulbEditorChanged(Editor);
  if Editor <> FSavedEditor then Exit;

  // F1: ein angeforderter Voll-Repaint ist gelaufen - der Trefferspeicher
  // gilt fuer den Sichtzustand von JETZT, nicht fuer den der Anforderung
  // (ein ForceFullRepaint dazwischen hat die Generation schon erhoeht).
  // Die View wird nur nach einer Anforderung gefragt, nicht je Paint.
  // VOR SweepEditedLines: das kann ueber RemoveMarks ResetState rufen,
  // danach waeren FSavedEditor und FLastPaintedFile leer.
  if FHitRepair.HasPendingRequest then
    FHitRepair.NotePaintCompleted(HitCacheKeyOf(Editor));

  SweepEditedLines;

  // Stale-Cache-Cleanup: FRenderedRects/FRenderedTextEnds bekommen pro
  // PaintLine Eintraege fuer SICHTBARE markierte Zeilen dazu. Wenn der
  // User aus einem Bereich rausscrollt oder ein Marker durch einen
  // neuen Scan verschwindet, liegen alte Eintraege bis zum naechsten
  // ForceFullRepaint (BeginPaint-Branch) brach. Bei langen IDE-Sessions
  // ohne Full-Repaint summiert sich das. Hier in EndPaint pruefen ob
  // jede gecachte Line noch einen Mark hat - sonst raus.
  // Kosten: O(N) Dictionary-Lookups, N typisch ~100; in praxi negligible.
  if Assigned(GHighlighter) and (FRenderedRects.Count > 0)
     and (FLastPaintedFile <> '') then
  begin
    ToRemove := TList<Integer>.Create;
    try
      for Line in FRenderedRects.Keys do
        if not GHighlighter.TryGetMark(FLastPaintedFile, Line, Mark) then
          ToRemove.Add(Line);
      for Line in ToRemove do
      begin
        FRenderedRects.Remove(Line);
        FRenderedTextEnds.Remove(Line);
        FRenderedHintRects.Remove(Line);
      end;
    finally
      ToRemove.Free;
    end;
  end;

  // Bei Full-Repaint (BeginPaint hat FRenderedRects geleert) wurden alle
  // tatsaechlich sichtbaren markierten Zeilen via PaintLine wieder
  // hinzugefuegt. Wenn FRenderedRects danach leer ist, gibt es keine
  // sichtbaren Marker mehr -> Overlay verbergen.
  if not Assigned(GAnnotationOverlay) then Exit;
  if FRenderedRects.Count = 0 then
  begin
    GAnnotationOverlay.HideOverlay;
    FHoveredLine := -1;
  end;
end;

{ ---- Register/Unregister ---- }

type
  // BUGFIX 2026-07-20: zentraler IDE-Notifier - die IDE feuert
  // ofnFileClosing pro Modul auch beim ProjectGroup-Close/-Wechsel
  // (WMCopyData-Szenario). Wir loesen dann die per-File-OTA-Anhaenge
  // SOFORT, statt uns allein auf die per-File-Destroyed-Callbacks zu
  // verlassen (die z.B. nach einem 'Clear' bereits abgemeldet waren ->
  // TOTAClass.BeforeDestruction-Crash in TEditBuffer.Destroy).
  TFileClosingNotifier = class(TNotifierObject, IOTANotifier, IOTAIDENotifier)
  public
    procedure FileNotification(NotifyCode: TOTAFileNotification;
      const FileName: string; var Cancel: Boolean);
    procedure BeforeCompile(const Project: IOTAProject; var Cancel: Boolean);
    procedure AfterCompile(Succeeded: Boolean);
  end;

var
  GFileClosingIdx : Integer = -1;

procedure TFileClosingNotifier.FileNotification(
  NotifyCode: TOTAFileNotification; const FileName: string;
  var Cancel: Boolean);
begin
  try
    // Spur: in welchem Zustand die IDE eine Unit oder DFM oeffnet - gemessen
    // gleicht der Puffer hier noch der Datei; "geaendert" wird eine Unit erst
    // spaeter (uIDEEditorIntegration, "Vergleichsstand").
    if (NotifyCode = ofnFileOpened)
       and (SameText(ExtractFileExt(FileName), '.pas')
         or SameText(ExtractFileExt(FileName), '.dfm')) then
      NavTraceState('ide: FileOpened ' + ExtractFileName(FileName), FileName);
    if NotifyCode <> ofnFileClosing then Exit;
    // Belegt in der Spur, dass ein Schliessen aus der Fund-Navigation
    // (TIDEEditor.ShowDfmAsTextAtLine) diese Abraeum-Haken wirklich erreicht.
    NavTrace('ide: FileClosing ' + ExtractFileName(FileName));
    // Der Vergleichsstand der Fund-Navigation gilt nur fuer dieses Oeffnen.
    try
      TIDEEditor.NoteFileClosing(FileName);
    except
      // IDE-Teardown-Pfad: nie eine Exception in die IDE propagieren.
    end;
    if Assigned(GHighlighter) then
      try
        GHighlighter.HandleFileClosing(FileName);
      except
        // IDE-Teardown-Pfad: nie eine Exception in die IDE propagieren.
      end;
    if Assigned(GFileClosingSubscriber) then
      try
        GFileClosingSubscriber(FileName);
      except
      end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    // noinspection ExceptionTooGeneral
    // SCA219: nichts darf die IDE erreichen; Diagnose nur an DebugView
    on E: Exception do
      DebugTrace('SCA notifier TFileClosingNotifier.FileNotification: ' + DescribeException(E));
  end;
end;

procedure TFileClosingNotifier.BeforeCompile(const Project: IOTAProject;
  var Cancel: Boolean);
begin
end;

procedure TFileClosingNotifier.AfterCompile(Succeeded: Boolean);
begin
end;

// Kopf des Laufzeit-Logs (uEditorPerfLog), IDE-Teil: Version (BDS-
// Registry-Schluessel), Theme, Editor-Schrift und die Schalter, die das
// Malen im Editor beeinflussen. Nur Namen und Zahlen, kein Pfad.
function EditorPerfIdeHeader: TArray<string>;
const
  ELEMENTS : array[0..5] of string = ('LineHighlighter', 'EditorBulb',
    'AnnotationOverlay', 'CompilerMessages', 'EditorContextMenu',
    'EditorContextActions');
var
  L      : TList<string>;
  IdeSvc : IOTAServices;
  Theme  : IOTAIDEThemingServices;
  EdSvc  : IOTAEditorServices;
  Opts   : IOTAEditOptions;
  Ini    : TMemIniFile;
  Path   : string;
  Els    : string;
  Name   : string;
  On_    : Boolean;
begin
  L := TList<string>.Create;
  try
    if Supports(BorlandIDEServices, IOTAServices, IdeSvc) then
      L.Add('ide=bds-' + PerfValue(ExtractFileName(IdeSvc.GetBaseRegistryKey)));
    if Supports(BorlandIDEServices, IOTAIDEThemingServices, Theme) then
      L.Add('theme=' + PerfValue(Theme.ActiveTheme) + ' theming='
        + IntToStr(Ord(Theme.IDEThemingEnabled)));
    if Supports(BorlandIDEServices, IOTAEditorServices, EdSvc) then
    begin
      Opts := EdSvc.EditOptions;
      if Assigned(Opts) then
        L.Add('editor_font=' + PerfValue(Opts.FontName) + ' size='
          + IntToStr(Opts.FontSize));
    end;
    Path := TRepoSettings.ResolvedConfigPath;
    if FileExists(Path) then
    begin
      Ini := TMemIniFile.Create(Path);
      try
        Els := '';
        for Name in ELEMENTS do
        begin
          On_ := Ini.ReadBool('UI', 'Element.' + Name,
                              Name <> 'CompilerMessages');
          if (Name = 'CompilerMessages')
             and (GetEnvironmentVariable('SCA_COMPILER_MESSAGES') = '1') then
            On_ := True;
          Els := Els + ' ' + Name + '=' + IntToStr(Ord(On_));
        end;
        L.Add('elements' + Els);
        L.Add('overlay text_only=' + IntToStr(Ord(GTextOnlyHint))
          + ' show_on_hover=' + IntToStr(Ord(GShowOnHover)));
        L.Add('bulb mode=' + FindingBulbModeName);
      finally
        Ini.Free;
      end;
    end;
    Result := L.ToArray;
  finally
    L.Free;
  end;
end;

procedure RegisterLineHighlighter;
var
  Svc    : INTACodeEditorServices;
  IdeSvc : IOTAServices;
begin
  if Assigned(GHighlighter) then Exit;
  // Laufzeit-Log: IDE-Teil des Kopfs. Abgemeldet in
  // UnregisterLineHighlighter - SCA.SharedUI darf keinen Zeiger in dieses
  // Paket ueber dessen Entladen hinaus halten.
  SetEditorPerfHeaderProvider(EditorPerfIdeHeader);
  GHighlighter := TFindingHighlighter.Create;
  // Theme-Wechsel: die Farbe bestehender Marken nachziehen. Refcount-RAII,
  // kein OTA-Slot - TIDETheme haelt bereits genau EINEN Notifier fuer alle
  // Abonnenten. Abgemeldet wird in UnregisterLineHighlighter, indem die
  // Referenz auf nil geht.
  //
  // Reihenfolge stimmt: RegisterLineHighlighter laeuft in
  // RegisterEditorLayer, also NACH InstallSharedUiHooks, wo TIDETheme.Prime
  // den Singleton samt Notifiern bereits aufgebaut hat.
  GThemeSub := TIDETheme.Subscribe(GHighlighter.RecolorAllMarks);
  try
    if Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then
      GHighlighter.FEditorEventsIdx :=
        Svc.AddEditorEventsNotifier(GHighlighter.FEditorEvents);
  except
  end;
  try
    if (GFileClosingIdx < 0) and
       Supports(BorlandIDEServices, IOTAServices, IdeSvc) then
      GFileClosingIdx := IdeSvc.AddNotifier(TFileClosingNotifier.Create);
  except
  end;
end;

procedure UnregisterLineHighlighter;
var
  Svc    : INTACodeEditorServices;
  IdeSvc : IOTAServices;
begin
  SetEditorPerfHeaderProvider(nil);   // Laufzeit-Log: s. RegisterLineHighlighter
  if not Assigned(GHighlighter) then Exit;
  // ZUERST das Theme-Abo loesen: die Callback-Methode gehoert GHighlighter,
  // das unten freigegeben wird. Bliebe das Abo stehen, feuerte der naechste
  // Theme-Wechsel in eine tote Instanz.
  GThemeSub := nil;
  try
    if (GFileClosingIdx >= 0) and
       Supports(BorlandIDEServices, IOTAServices, IdeSvc) then
    begin
      IdeSvc.RemoveNotifier(GFileClosingIdx);
      GFileClosingIdx := -1;
    end;
  except
  end;
  try
    if (GHighlighter.FEditorEventsIdx >= 0) and
       Supports(BorlandIDEServices, INTACodeEditorServices, Svc) then
      Svc.RemoveEditorEventsNotifier(GHighlighter.FEditorEventsIdx);
  except
  end;
  // Nach RemoveEditorEventsNotifier: IDE hat ihre Ref freigegeben.
  // FreeAndNil loest den Destructor aus der FEditorEvents := nil setzt ->
  // Refcount sinkt auf 0 -> TFindingEditorEvents wird automatisch freigegeben.
  FreeAndNil(GHighlighter);
end;

initialization

finalization
  FreeAndNil(GHintFitCache);

end.
