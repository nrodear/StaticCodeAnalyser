unit uEditorBulbGeometry;

// Editor-Gluehbirne - reine Geometrie, ohne VCL und ohne ToolsAPI
// (Konzept_GluehbirneAnzeige_2026-10-08, Arbeitsplan Stufe 1).
//
// Aus der Lage der Caret-Zeile im Editor wird das Rechteck der Birne:
// quadratisch, senkrecht mittig in der Zeile, im Gutter rechtsbuendig vor
// dem Code (dort steht sie nie ueber Text oder Caret). Passt sie nicht
// ganz in den sichtbaren Bereich, wird sie nicht gezeigt - eine halb
// abgeschnittene Birne am Rand sieht nach Fehler aus.
//
// Uebernommen aus dem Prototyp EditorLamp (mess/editor-bulb f8917083), dort
// in der IDE gemessen: C2/C3/C7/C8 gruen (Nico 2026-10-08). Getestet in
// TestProject (uTestEditorBulbGeometry).
//
// OBERKANTE DER CARET-ZEILE (PickCaretLineTop, 2026-11-14): beim schnellen
// Mausrad blieb die Birne auf ihrer Bildschirmhoehe stehen, waehrend die
// Zeile wegscrollte. Vermutung, noch ungemessen: der Editor schiebt beim
// Scrollen den Inhalt per GDI-Blit und malt die Caret-Zeile nicht neu - ihr
// Zeilenzustand (LogicalLineState[..].WholeRect) nennt dann die Lage der
// LETZTEN Malung, also die alte Hoehe. GetCharacterPosPx rechnet die Lage
// eines Zeichens vermutlich aus dem aktuellen Bildausschnitt.
//
// Die Regel verschiebt den Zeilenzustand nur um GANZE Zeilen - um so viele,
// wie das Zeichenrechteck der Caret-Zeile daneben liegt, auf die naechste
// ganze Zeile gerundet. Die Pixellage innerhalb der Zeile bleibt die des
// Zeilenzustands.
//   * Erstzeilen-Pruefung: das Zeichenrechteck der OBERSTEN sichtbaren
//     Zeile (GetCharacterPosPx(LeftColumn, TopLine)) muss im obersten
//     Zeilenband beginnen, |Top| < Zeilenabstand. Zaehlte die Funktion die
//     Zeilen ab der obersten Bildschirmzeile (1, 2, ...) statt wie
//     EditorLineNum, oder lieferte sie Bildschirmkoordinaten, laege dieser
//     Wert weit daneben, und es gilt der Zeilenzustand. Ohne die Pruefung
//     gaelte im ersten Fall ein Versatz von (TopLine - 1) ganzen Zeilen -
//     die Birne verschwaende nach dem Scrollen.
//   * Rundung: ein fester Abstand zwischen Zeichen- und Zeilenrechteck
//     (Innenrand) unter einer halben Zeile kostet nichts; bei genau einer
//     halben Zeile wird von null weg gerundet.
//   * NICHT erkannt: ein Innenrand ab einer halben Zeile (die Birne sitzt
//     dann eine Zeile daneben); ein anderer Zeilenabstand in
//     GetCharacterPosPx als im Zeilenzustand (der Fehler waechst mit dem
//     Abstand zur obersten Zeile); Bildschirmkoordinaten bei einem Editor,
//     der weniger als eine Zeile unter dem oberen Bildschirmrand beginnt;
//     ein Zeichenrechteck, das genauso veraltet ist wie der Zeilenzustand
//     (dann 0 Zeilen - kein Gewinn, kein Schaden).
// Faellt eine Pruefung durch, gilt der Zeilenzustand wie bis 2026-11-13,
// ebenso bei einem Ergebnis ausserhalb von Integer (nur bei wilden Werten;
// unter $R+ waere es sonst ein Bereichsfehler).
//
// GEMALTE BIRNE (2026-12-18, Nico "Gleich malen"): auf dem schwachen
// Rechner ruckelte das Scrollen nur, solange die Birne als Kindfenster im
// Editor stand - jedes Versetzen kostete bis 17 ms. Seitdem malt der
// Editor-Notifier sie wie die Fundmarken in den Gutter (ini [UI]
// EditorBulbMode, Standard paint; window = der alte Fensterweg). Dazu
// hier, ohne VCL und ToolsAPI und deshalb getestet:
//   * BulbPaintBounds - dasselbe Rechteck wie BulbBounds, aber auch fuer
//     eine nur teilweise sichtbare Zeile: der Editor verschiebt beim
//     Scrollen die Pixel per Blit, eine am Rand ohne Birne gemalte Zeile
//     truege sonst nach dem Hochscrollen keine.
//   * BulbInSegment - malt ein Aufruf nur, wenn sein Rechteck die Birne
//     schneidet (wie DecoPartsForSegment fuer die Fundmarken).
//   * BulbHit - Klick-Treffer auf das gemalte Rechteck.
//   * BulbClickActions - was ein Klick auf die Birne tut: Delphi 13 kann
//     ihn schlucken (Handled), Delphi 12 nicht.
//   * ParseEditorBulbMode - der ini-Schalter.

interface

uses
  System.Types;

const
  // Kantenlaenge der Birne bei 96 DPI; skaliert wird mit ScaleBulbSize.
  BULB_SIZE_96 = 14;
  // Abstand zur Code-Kante (Pixel bei 96 DPI).
  BULB_GAP_96 = 2;
  // Kleiner als das ist keine Gluehbirne mehr zu erkennen - dann lieber gar
  // keine Birne.
  BULB_MIN_VISIBLE = 6;
  // Untergrenze der skalierten Kantenlaenge.
  BULB_MIN_SCALED = 8;

type
  TEditorBulbInput = record
    LineTop      : Integer;  // Oberkante der Caret-Zeile im Client; < 0 = nicht sichtbar
    LineHeight   : Integer;  // Zeilenhoehe in Pixeln
    GutterLeft   : Integer;  // X-Bereich des Gutters im Client
    GutterRight  : Integer;  // erste Spalte HINTER dem Gutter (= Code-Kante)
    ClientHeight : Integer;  // Hoehe des Editors
    BulbSize     : Integer;  // gewuenschte Kantenlaenge (schon skaliert)
    Gap          : Integer;  // Abstand zur Code-Kante (schon skaliert)
  end;

  // Woher die Oberkante der Caret-Zeile stammt (PickCaretLineTop).
  TCaretLineTopSource = (
    ltsLineState,   // Zeilenzustand (WholeRect.Top) - das Verhalten bis 2026-11-13
    ltsCharPos      // Zeilenzustand, um Rows ganze Zeilen nach GetCharacterPosPx verschoben
  );

  TCaretLineTop = record
    Top    : Integer;              // Oberkante der Caret-Zeile im Client
    Source : TCaretLineTopSource;  // ... und woher sie stammt
    Rows   : Integer;              // um so viele Zeilen verschoben (0 bei ltsLineState)
  end;

// Pixel bei 96 DPI -> Pixel bei APPI (kaufmaennisch gerundet); APPI <= 0
// gilt als 96.
function ScaleBulbValue(AValue96, APPI: Integer): Integer;

// Kantenlaenge fuer eine Bildschirmdichte; nie kleiner als BULB_MIN_SCALED.
function ScaleBulbSize(ABase96, APPI: Integer): Integer;

// True und das Rechteck, wenn die Birne ganz sichtbar Platz hat.
function BulbBounds(const AIn: TEditorBulbInput; out ARect: TRect): Boolean;

// Oberkante der Caret-Zeile (s. Kopf): ALineStateTop ist die Oberkante laut
// Zeilenzustand, ACharPosRect das Rechteck eines Zeichens der Caret-Zeile,
// AFirstLineRect das eines Zeichens der obersten sichtbaren Zeile (beide
// GetCharacterPosPx), APitch der Zeilenabstand. Es gilt der Zeilenzustand
// (Top = ALineStateTop, Rows = 0), wenn ACharPosRect oder AFirstLineRect
// leer ist (Bottom <= Top), APitch <= 0 oder |AFirstLineRect.Top| >= APitch.
// Sonst ist Rows = (ACharPosRect.Top - ALineStateTop) / APitch, auf die
// naechste ganze Zahl gerundet (genau halb: von null weg), Top =
// ALineStateTop + Rows * APitch und Source = ltsCharPos - ausser Top oder
// Rows passen nicht in Integer.
function PickCaretLineTop(ALineStateTop: Integer; const ACharPosRect,
  AFirstLineRect: TRect; APitch: Integer): TCaretLineTop;

{ ---- Gemalte Birne (s. Kopf) ---- }

type
  // [UI] EditorBulbMode: paint = gemalt im Gutter (Standard), window = das
  // Kindfenster TSCABulbButton wie bis 2026-12-18 (Vergleich, Not-Aus).
  TEditorBulbMode = (ebmPaint, ebmWindow);

  // Maustaste eines Klicks auf die Birne (ohne Vcl.Controls).
  TBulbMouseButton = (bmbLeft, bmbRight, bmbOther);

  // Was ein Klick auf die gemalte Birne ausloest (BulbClickActions).
  TBulbClickAction = (
    bcaOpenMenu,      // Birnen-Menue oeffnen (verzoegert, per PostMessage)
    bcaRememberPress, // Linksklick-Druck merken, das Menue kommt beim Loslassen
    bcaSwallow        // dem Editor den Klick nehmen (nur Delphi 13: Handled)
  );
  TBulbClickActions = set of TBulbClickAction;

const
  EDITOR_BULB_MODE_KEY    = 'EditorBulbMode';
  EDITOR_BULB_MODE_PAINT  = 'paint';
  EDITOR_BULB_MODE_WINDOW = 'window';

// 'window' (Gross/Klein egal, Leerzeichen am Rand egal) -> ebmWindow; alles
// andere, auch leer oder ein Tippfehler, -> ebmPaint (der Standard).
function ParseEditorBulbMode(const AText: string): TEditorBulbMode;
// 'paint' bzw. 'window' - fuer den Kopf des Laufzeit-Logs.
function EditorBulbModeName(AMode: TEditorBulbMode): string;

// Rechteck der GEMALTEN Birne: wie BulbBounds (Groesse, rechtsbuendig vor
// der Code-Kante, senkrecht mittig), aber ohne die Sichtbarkeitspruefung
// gegen LineTop < 0 und ClientHeight - eine teilweise sichtbare Zeile
// bekommt ihren Teil der Birne (der Editor schneidet ab). False nur, wenn
// die Zeile keine Hoehe hat, kein Gutter da ist oder die Birne unter
// BULB_MIN_VISIBLE schrumpfen muesste.
function BulbPaintBounds(const AIn: TEditorBulbInput; out ARect: TRect): Boolean;

// True, wenn ein Malaufruf mit dem Rechteck ASegment die Birne ABulb
// malen muss: ASegment leer (der Editor nennt keinen Abschnitt) oder es
// schneidet ABulb. Eine leere Birne malt nie.
function BulbInSegment(const ASegment, ABulb: TRect): Boolean;

// Klick-Treffer: (X, Y) liegt im Rechteck der Birne (rechts und unten
// ausschliesslich, wie PtInRect). Eine leere Birne trifft nie.
function BulbHit(const ABulb: TRect; X, Y: Integer): Boolean;

// Was ein Klick AUF die Birne tut. ADown: Druecken (sonst Loslassen);
// ACanSwallow: der Editor laesst den Klick schlucken (Delphi 13,
// INTACodeEditorEvents370); APressedOnBulb: der Linksklick wurde auf der
// Birne gedrueckt (bcaRememberPress beim Druecken).
//   Delphi 13: Druecken links/rechts -> Menue + schlucken; Loslassen ->
//              nur schlucken (das Menue ist schon unterwegs).
//   Delphi 12: rechts beim Druecken -> Menue (die verzoegerte Nachricht
//              laeuft vor dem Loslassen, das Menue nimmt das Loslassen
//              auf - das Editor-Kontextmenue entsteht erst beim
//              Loslassen); links beim Druecken nur merken, beim Loslassen
//              -> Menue (der Editor hat seinen Klick - Caret - dann
//              abgeschlossen und haelt keine Maus mehr fest).
//   Andere Tasten: nichts.
function BulbClickActions(AButton: TBulbMouseButton; ADown, ACanSwallow,
  APressedOnBulb: Boolean): TBulbClickActions;

implementation

uses
  System.SysUtils;

const
  PPI_DEFAULT = 96;

function ScaleBulbValue(AValue96, APPI: Integer): Integer;
begin
  if APPI <= 0 then APPI := PPI_DEFAULT;
  Result := (AValue96 * APPI + PPI_DEFAULT div 2) div PPI_DEFAULT;
end;

function ScaleBulbSize(ABase96, APPI: Integer): Integer;
begin
  Result := ScaleBulbValue(ABase96, APPI);
  if Result < BULB_MIN_SCALED then Result := BULB_MIN_SCALED;
end;

// Gemeinsamer Kern von BulbBounds und BulbPaintBounds; AWhole verlangt,
// dass die Birne ganz im sichtbaren Bereich liegt (Fensterweg).
function BulbRect(const AIn: TEditorBulbInput; AWhole: Boolean;
  out ARect: TRect): Boolean;
var
  Size, X, Y : Integer;
begin
  ARect := Rect(0, 0, 0, 0);
  Result := False;
  if AIn.LineHeight <= 0 then
    Exit;
  if AWhole and ((AIn.LineTop < 0) or (AIn.ClientHeight <= 0)) then
    Exit;
  if AIn.GutterRight <= AIn.GutterLeft then
    Exit;

  // Nie hoeher als die Zeile, nie breiter als der Gutter.
  Size := AIn.BulbSize;
  if Size > AIn.LineHeight then Size := AIn.LineHeight;
  if Size > AIn.GutterRight - AIn.GutterLeft then
    Size := AIn.GutterRight - AIn.GutterLeft;
  if Size < BULB_MIN_VISIBLE then
    Exit;

  // Rechtsbuendig vor der Code-Kante; reicht der Platz fuer den Abstand
  // nicht, buendig an den linken Gutter-Rand.
  X := AIn.GutterRight - AIn.Gap - Size;
  if X < AIn.GutterLeft then
    X := AIn.GutterLeft;

  Y := AIn.LineTop + (AIn.LineHeight - Size) div 2;
  if AWhole and ((Y < 0) or (Y + Size > AIn.ClientHeight)) then
    Exit;

  ARect := Rect(X, Y, X + Size, Y + Size);
  Result := True;
end;

function BulbBounds(const AIn: TEditorBulbInput; out ARect: TRect): Boolean;
begin
  Result := BulbRect(AIn, True, ARect);
end;

function BulbPaintBounds(const AIn: TEditorBulbInput; out ARect: TRect): Boolean;
begin
  Result := BulbRect(AIn, False, ARect);
end;

function BulbInSegment(const ASegment, ABulb: TRect): Boolean;
begin
  if (ABulb.Right <= ABulb.Left) or (ABulb.Bottom <= ABulb.Top) then
    Exit(False);
  if (ASegment.Right <= ASegment.Left) or (ASegment.Bottom <= ASegment.Top) then
    Exit(True);
  Result := (ASegment.Left < ABulb.Right) and (ABulb.Left < ASegment.Right)
    and (ASegment.Top < ABulb.Bottom) and (ABulb.Top < ASegment.Bottom);
end;

function BulbHit(const ABulb: TRect; X, Y: Integer): Boolean;
begin
  Result := (X >= ABulb.Left) and (X < ABulb.Right)
    and (Y >= ABulb.Top) and (Y < ABulb.Bottom);
end;

function BulbClickActions(AButton: TBulbMouseButton; ADown, ACanSwallow,
  APressedOnBulb: Boolean): TBulbClickActions;
begin
  Result := [];
  if AButton = bmbOther then
    Exit;
  if ACanSwallow then
  begin
    Result := [bcaSwallow];
    if ADown then
      Include(Result, bcaOpenMenu);
    Exit;
  end;
  if ADown then
  begin
    if AButton = bmbRight then
      Result := [bcaOpenMenu]
    else
      Result := [bcaRememberPress];
    Exit;
  end;
  if (AButton = bmbLeft) and APressedOnBulb then
    Result := [bcaOpenMenu];
end;

function ParseEditorBulbMode(const AText: string): TEditorBulbMode;
begin
  if SameText(Trim(AText), EDITOR_BULB_MODE_WINDOW) then
    Result := ebmWindow
  else
    Result := ebmPaint;
end;

function EditorBulbModeName(AMode: TEditorBulbMode): string;
begin
  if AMode = ebmWindow then
    Result := EDITOR_BULB_MODE_WINDOW
  else
    Result := EDITOR_BULB_MODE_PAINT;
end;

function PickCaretLineTop(ALineStateTop: Integer; const ACharPosRect,
  AFirstLineRect: TRect; APitch: Integer): TCaretLineTop;
// Gerechnet wird in Int64: auch wilde Rechtecke laufen nicht ueber ($Q+ in
// den Paketen), und was am Ende nicht in Integer passt, gilt nicht ($R+).
var
  D, Rows, Top : Int64;
begin
  Result.Top    := ALineStateTop;
  Result.Source := ltsLineState;
  Result.Rows   := 0;
  if ACharPosRect.Bottom <= ACharPosRect.Top then
    Exit;
  if APitch <= 0 then
    Exit;
  if AFirstLineRect.Bottom <= AFirstLineRect.Top then
    Exit;
  if Abs(Int64(AFirstLineRect.Top)) >= APitch then
    Exit;
  // Naechste ganze Zeilenzahl, genau halb von null weg. div schneidet gegen
  // null ab - deshalb wird ein negativer Abstand als Betrag gerundet.
  D := Int64(ACharPosRect.Top) - ALineStateTop;
  if D >= 0 then
    Rows := (D + APitch div 2) div APitch
  else
    Rows := -((APitch div 2 - D) div APitch);
  Top := ALineStateTop + Rows * APitch;
  if (Top < Low(Integer)) or (Top > High(Integer))
     or (Rows < Low(Integer)) or (Rows > High(Integer)) then
    Exit;
  Result.Top    := Top;
  Result.Source := ltsCharPos;
  Result.Rows   := Rows;
end;

end.
