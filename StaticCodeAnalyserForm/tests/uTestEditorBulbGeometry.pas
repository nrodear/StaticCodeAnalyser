unit uTestEditorBulbGeometry;

// Tests fuer uEditorBulbGeometry (Konzept_GluehbirneAnzeige_2026-10-08,
// Arbeitsplan Stufe 1): wo die Gluehbirne an der Caret-Zeile sitzt und wann sie
// gar nicht erscheint. Die Faelle stammen aus dem FPC-Pruefstand des
// Prototyps EditorLamp (14/14).
//
// UNGEDECKT bleibt die IDE-Seite (uIDEFindingBulb: Editorzustand,
// Hilfsfenster, Menue) - sie ist im Prototyp gemessen und wird mit dem
// Produktivcode nachgemessen, nicht getestet. Das gilt auch fuer
// PickCaretLineTop (2026-11-14): die Tests pruefen nur die Regel; ob
// GetCharacterPosPx in der IDE die frischere Lage liefert, zeigt die
// Diagnose-Spur in uIDEFindingBulb.

interface

uses
  DUnitX.TestFramework, uEditorBulbGeometry;

type
  [TestFixture]
  TTestEditorBulbGeometry = class
  private
    // Zeile 100..118, Gutter 0..60, Editor 500 hoch, Birne 14, Abstand 2;
    // jeder Test aendert nur, worum es ihm geht.
    function Base: TEditorBulbInput;
  public
    // Normalfall: rechtsbuendig vor der Code-Kante, senkrecht mittig.
    [Test] procedure NormalLineIsRightAlignedAndCentered;
    // Zeile niedriger als die Birne: die Birne schrumpft auf Zeilenhoehe.
    [Test] procedure LowLineShrinksBulbToLineHeight;
    // Caret-Zeile nicht sichtbar: keine Birne.
    [Test] procedure InvisibleLineHasNoBulb;
    // Unten abgeschnitten: keine halbe Birne.
    [Test] procedure ClippedAtBottomHasNoBulb;
    // Schmaler Gutter: Birne passt sich an, buendig links.
    [Test] procedure NarrowGutterShrinksAndAlignsLeft;
    // Kein Gutter: keine Birne.
    [Test] procedure NoGutterHasNoBulb;
    // Unter der Erkennbarkeitsgrenze: keine Birne.
    [Test] procedure TooSmallHasNoBulb;
    // DPI-Skalierung, Untergrenze und PPI 0.
    [Test] procedure ScalesWithPpiAndHasMinimum;
    // PickCaretLineTop - wenn nicht anders genannt: Zeilenzustand 100,
    // Zeilenabstand 18, Zeichenrechteck 18 hoch, oberste Zeile bei 0.
    // Gleiche Oberkante: Zeichenrechteck, 0 Zeilen verschoben.
    [Test] procedure SameTopPicksCharPos;
    // Um ganze Zeilen versetzt (+3, -2).
    [Test] procedure ThreeLinesDownPicksCharPos;
    [Test] procedure TwoLinesUpPicksCharPos;
    // Innenrand: ein paar Pixel daneben runden auf ganze Zeilen.
    [Test] procedure InnerMarginRoundsToWholeLines;
    // Mehr als eine halbe Zeile daneben: die naechste ganze Zeile.
    [Test] procedure PartLineRoundsToNearestLine;
    // Genau eine halbe Zeile: von null weg; knapp darunter: 0 Zeilen.
    [Test] procedure HalfLineRoundsAwayFromZero;
    // Leeres oder verkehrtes Zeichenrechteck: Zeilenzustand.
    [Test] procedure EmptyCharPosKeepsLineState;
    // Zeilenabstand 0 oder negativ: Zeilenzustand (und keine Division
    // durch 0).
    [Test] procedure NoPitchKeepsLineState;
    // Oberste Zeile weit unten (Bildschirmzeilen ab 1 gezaehlt):
    // Zeilenzustand.
    [Test] procedure FirstLineFarOffKeepsLineState;
    // Oberste Zeile im obersten Band (17, -17): Zeichenrechteck ...
    [Test] procedure FirstLineInsideTopBandPicksCharPos;
    // ... auf der Bandgrenze (18, -18): Zeilenzustand.
    [Test] procedure FirstLineOnBandEdgeKeepsLineState;
    // Leeres oder verkehrtes Rechteck der obersten Zeile: Zeilenzustand.
    [Test] procedure EmptyFirstLineKeepsLineState;
    // Ergebnis ausserhalb von Integer: Zeilenzustand statt Bereichsfehler.
    [Test] procedure HugeOffsetKeepsLineState;

    // ---- Gemalte Birne (2026-12-18) ----
    // Wo die Birne sitzt, bei 96/144/192 DPI: dieselbe Stelle wie das
    // Fenster (BulbBounds), Kante und Abstand skaliert.
    [Test]
    [TestCase('96',  '96,14,2')]
    [TestCase('144', '144,21,3')]
    [TestCase('192', '192,28,4')]
    procedure PaintBoundsMatchWindowAtDpi(APPI, ASize, AGap: Integer);
    // Teilweise sichtbare Zeile oben und unten: gemalt wird trotzdem (der
    // Editor schneidet ab), das Fenster verzichtet.
    [Test] procedure PaintBoundsAllowPartlyVisibleLine;
    // Gutter-Grenzen: schmaler Gutter schrumpft und buendig links, zu
    // schmal oder kein Gutter oder keine Zeilenhoehe -> keine Birne.
    [Test] procedure PaintBoundsGutterLimits;
    // Segment: leer = alles; schneidet / beruehrt nur / daneben.
    [Test] procedure SegmentIntersectsBulb;
    [Test] procedure SegmentEmptyMeansAll;
    [Test] procedure SegmentEmptyBulbNever;
    // Treffer: Ecken innen, rechte und untere Kante ausserhalb.
    [Test] procedure HitInsideAndEdges;
    // Klick: Delphi 13 (schluckbar) und Delphi 12, je Taste.
    [Test] procedure ClickD13OpensOnDownAndSwallowsBoth;
    [Test] procedure ClickD12RightOpensOnDown;
    [Test] procedure ClickD12LeftOpensOnReleaseAfterPress;
    [Test] procedure ClickOtherButtonDoesNothing;
    // ini-Schalter [UI] EditorBulbMode.
    [Test] procedure ModeParsesWindowElsePaint;
    [Test] procedure ModeNamesRoundTrip;
  end;

implementation

uses
  System.Types;

function TTestEditorBulbGeometry.Base: TEditorBulbInput;
begin
  Result.LineTop      := 100;
  Result.LineHeight   := 18;
  Result.GutterLeft   := 0;
  Result.GutterRight  := 60;
  Result.ClientHeight := 500;
  Result.BulbSize     := 14;
  Result.Gap          := 2;
end;

procedure TTestEditorBulbGeometry.NormalLineIsRightAlignedAndCentered;
var
  R : TRect;
begin
  Assert.IsTrue(BulbBounds(Base, R));
  Assert.AreEqual(44, R.Left, 'Left = 60 - 2 - 14');
  Assert.AreEqual(58, R.Right);
  Assert.AreEqual(102, R.Top, 'Top = 100 + (18 - 14) div 2');
  Assert.AreEqual(116, R.Bottom);
end;

procedure TTestEditorBulbGeometry.LowLineShrinksBulbToLineHeight;
var
  I : TEditorBulbInput;
  R : TRect;
begin
  I := Base;
  I.LineTop    := 10;
  I.LineHeight := 12;
  Assert.IsTrue(BulbBounds(I, R));
  Assert.AreEqual(12, R.Bottom - R.Top);
  Assert.AreEqual(10, R.Top);
end;

procedure TTestEditorBulbGeometry.InvisibleLineHasNoBulb;
var
  I : TEditorBulbInput;
  R : TRect;
begin
  I := Base;
  I.LineTop := -1;
  Assert.IsFalse(BulbBounds(I, R));
end;

procedure TTestEditorBulbGeometry.ClippedAtBottomHasNoBulb;
var
  I : TEditorBulbInput;
  R : TRect;
begin
  I := Base;
  I.LineTop := 490;
  Assert.IsFalse(BulbBounds(I, R));
end;

procedure TTestEditorBulbGeometry.NarrowGutterShrinksAndAlignsLeft;
var
  I : TEditorBulbInput;
  R : TRect;
begin
  I := Base;
  I.LineTop     := 0;
  I.GutterRight := 10;
  Assert.IsTrue(BulbBounds(I, R));
  Assert.AreEqual(0, R.Left);
  Assert.AreEqual(10, R.Right);
end;

procedure TTestEditorBulbGeometry.NoGutterHasNoBulb;
var
  I : TEditorBulbInput;
  R : TRect;
begin
  I := Base;
  I.GutterLeft  := 20;
  I.GutterRight := 20;
  Assert.IsFalse(BulbBounds(I, R));
end;

procedure TTestEditorBulbGeometry.TooSmallHasNoBulb;
var
  I : TEditorBulbInput;
  R : TRect;
begin
  I := Base;
  I.LineHeight := BULB_MIN_VISIBLE - 2;
  Assert.IsFalse(BulbBounds(I, R));
end;

procedure TTestEditorBulbGeometry.ScalesWithPpiAndHasMinimum;
begin
  Assert.AreEqual(14, ScaleBulbSize(14, 96));
  Assert.AreEqual(21, ScaleBulbSize(14, 144));
  Assert.AreEqual(28, ScaleBulbSize(14, 192));
  Assert.AreEqual(BULB_MIN_SCALED, ScaleBulbSize(4, 96));
  Assert.AreEqual(14, ScaleBulbSize(14, 0), 'PPI 0 gilt als 96');
  Assert.AreEqual(3, ScaleBulbValue(2, 144));
end;

// Rechteck eines Zeichens (Spalte 64..73); fuer PickCaretLineTop zaehlen
// nur Top und Bottom.
function CharRect(ATop, ABottom: Integer): TRect;
begin
  Result := Rect(64, ATop, 73, ABottom);
end;

// Zeichenzelle, 18 hoch ab ATop.
function Cell(ATop: Integer): TRect;
begin
  Result := CharRect(ATop, ATop + 18);
end;

// Der Regelfall: Zeilenzustand 100, Zeilenabstand 18, oberste Zeile bei 0,
// das Zeichen der Caret-Zeile ab ACharTop.
function PickAt(ACharTop: Integer): TCaretLineTop;
begin
  Result := PickCaretLineTop(100, Cell(ACharTop), Cell(0), 18);
end;

// Quelle, Oberkante und Zeilenzahl eines Ergebnisses; AWhat nennt den Fall.
procedure ExpectPick(const AGot: TCaretLineTop; ASource: TCaretLineTopSource;
  ATop, ARows: Integer; const AWhat: string);
begin
  Assert.AreEqual<Integer>(Ord(ASource), Ord(AGot.Source), 'Quelle, ' + AWhat);
  Assert.AreEqual<Integer>(ATop, AGot.Top, 'Oberkante, ' + AWhat);
  Assert.AreEqual<Integer>(ARows, AGot.Rows, 'Zeilen, ' + AWhat);
end;

procedure TTestEditorBulbGeometry.SameTopPicksCharPos;
begin
  // d = 100 - 100 = 0 -> 0 Zeilen, Oberkante 100, Quelle Zeichenrechteck.
  ExpectPick(PickAt(100), ltsCharPos, 100, 0, 'T=100');
end;

procedure TTestEditorBulbGeometry.ThreeLinesDownPicksCharPos;
begin
  // d = 154 - 100 = 54 = 3 * 18 -> 3 Zeilen, 100 + 54 = 154.
  ExpectPick(PickAt(154), ltsCharPos, 154, 3, 'T=154');
end;

procedure TTestEditorBulbGeometry.TwoLinesUpPicksCharPos;
begin
  // d = 64 - 100 = -36 = -2 * 18 -> -2 Zeilen, 100 - 36 = 64.
  ExpectPick(PickAt(64), ltsCharPos, 64, -2, 'T=64');
end;

procedure TTestEditorBulbGeometry.InnerMarginRoundsToWholeLines;
begin
  // d = 57 (3 Zeilen und 3 px): 57 / 18 = 3,17 -> 3 Zeilen, 154.
  ExpectPick(PickAt(157), ltsCharPos, 154, 3, 'T=157');
  // d = 51 (3 Zeilen weniger 3 px): 2,83 -> 3 Zeilen, 154.
  ExpectPick(PickAt(151), ltsCharPos, 154, 3, 'T=151');
  // d = 7: 0,39 -> 0 Zeilen, 100 - die Quelle ist trotzdem das
  // Zeichenrechteck (bis 2026-11-14 galt hier der Zeilenzustand).
  ExpectPick(PickAt(107), ltsCharPos, 100, 0, 'T=107');
end;

procedure TTestEditorBulbGeometry.PartLineRoundsToNearestLine;
begin
  // d = 75 - 100 = -25: -1,39 -> -1 Zeile, 100 - 18 = 82.
  ExpectPick(PickAt(75), ltsCharPos, 82, -1, 'T=75');
end;

procedure TTestEditorBulbGeometry.HalfLineRoundsAwayFromZero;
begin
  // d = 9, genau eine halbe Zeile -> von null weg: 1 Zeile, 118.
  ExpectPick(PickAt(109), ltsCharPos, 118, 1, 'T=109');
  // d = -9 -> -1 Zeile, 82.
  ExpectPick(PickAt(91), ltsCharPos, 82, -1, 'T=91');
  // Knapp darunter, d = 8 und -8: 0 Zeilen, 100.
  ExpectPick(PickAt(108), ltsCharPos, 100, 0, 'T=108');
  ExpectPick(PickAt(92), ltsCharPos, 100, 0, 'T=92');
end;

procedure TTestEditorBulbGeometry.EmptyCharPosKeepsLineState;
begin
  // Bottom = Top: leer, obwohl Top 154 genau 3 Zeilen daneben laege.
  ExpectPick(PickCaretLineTop(100, CharRect(154, 154), Cell(0), 18),
    ltsLineState, 100, 0, 'leer');
  // Bottom 136 < Top 154: verkehrt, ebenso leer.
  ExpectPick(PickCaretLineTop(100, CharRect(154, 136), Cell(0), 18),
    ltsLineState, 100, 0, 'verkehrt');
end;

procedure TTestEditorBulbGeometry.NoPitchKeepsLineState;
begin
  ExpectPick(PickCaretLineTop(100, Cell(154), Cell(0), 0),
    ltsLineState, 100, 0, 'Pitch 0');
  ExpectPick(PickCaretLineTop(100, Cell(154), Cell(0), -18),
    ltsLineState, 100, 0, 'Pitch -18');
end;

procedure TTestEditorBulbGeometry.FirstLineFarOffKeepsLineState;
begin
  // 8982 = 499 * 18: dort laege die oberste Zeile, zaehlte GetCharacterPosPx
  // Bildschirmzeilen ab 1 und stuende TopLine auf 500. Ohne die Pruefung
  // gaelte T=154 als 3 Zeilen.
  ExpectPick(PickCaretLineTop(100, Cell(154), Cell(8982), 18),
    ltsLineState, 100, 0, 'First.Top 8982');
end;

procedure TTestEditorBulbGeometry.FirstLineInsideTopBandPicksCharPos;
begin
  // |17| < 18: im obersten Band -> wie T=154 sonst, 3 Zeilen, 154.
  ExpectPick(PickCaretLineTop(100, Cell(154), Cell(17), 18),
    ltsCharPos, 154, 3, 'First.Top 17');
  ExpectPick(PickCaretLineTop(100, Cell(154), Cell(-17), 18),
    ltsCharPos, 154, 3, 'First.Top -17');
end;

procedure TTestEditorBulbGeometry.FirstLineOnBandEdgeKeepsLineState;
begin
  // |18| >= 18: nicht mehr im obersten Band -> Zeilenzustand.
  ExpectPick(PickCaretLineTop(100, Cell(154), Cell(18), 18),
    ltsLineState, 100, 0, 'First.Top 18');
  ExpectPick(PickCaretLineTop(100, Cell(154), Cell(-18), 18),
    ltsLineState, 100, 0, 'First.Top -18');
end;

procedure TTestEditorBulbGeometry.EmptyFirstLineKeepsLineState;
begin
  ExpectPick(PickCaretLineTop(100, Cell(154), CharRect(0, 0), 18),
    ltsLineState, 100, 0, 'First leer');
  ExpectPick(PickCaretLineTop(100, Cell(154), CharRect(0, -18), 18),
    ltsLineState, 100, 0, 'First verkehrt');
end;

procedure TTestEditorBulbGeometry.HugeOffsetKeepsLineState;
begin
  // d = (High(Integer) - 1) - 5 = 2147483641 -> 119304647 Zeilen (Rest 13,
  // aufgerundet); Top = 5 + 2147483646 = 2147483651 > High(Integer).
  ExpectPick(PickCaretLineTop(5, CharRect(High(Integer) - 1, High(Integer)),
    Cell(0), 18), ltsLineState, 5, 0, 'Top zu gross');
  // Zeilenabstand 1: Top = 2147483646 passt, Rows = d = 4294967293 nicht.
  ExpectPick(PickCaretLineTop(-High(Integer), CharRect(High(Integer) - 1,
    High(Integer)), CharRect(0, 1), 1), ltsLineState, -High(Integer), 0,
    'Rows zu gross');
end;

{ ---- Gemalte Birne ---- }

procedure TTestEditorBulbGeometry.PaintBoundsMatchWindowAtDpi(APPI, ASize,
  AGap: Integer);
var
  I      : TEditorBulbInput;
  R, RW  : TRect;
begin
  I := Base;
  I.LineHeight := 40;   // hoch genug fuer 28 px
  I.BulbSize   := ScaleBulbSize(BULB_SIZE_96, APPI);
  I.Gap        := ScaleBulbValue(BULB_GAP_96, APPI);
  Assert.AreEqual(ASize, I.BulbSize, 'Kante');
  Assert.AreEqual(AGap, I.Gap, 'Abstand');
  Assert.IsTrue(BulbPaintBounds(I, R));
  Assert.IsTrue(BulbBounds(I, RW));
  Assert.IsTrue(RW = R, 'gemalt an derselben Stelle wie das Fenster');
  Assert.AreEqual(60 - AGap, R.Right, 'rechtsbuendig vor der Code-Kante');
  Assert.AreEqual(100 + (40 - ASize) div 2, R.Top, 'senkrecht mittig');
end;

procedure TTestEditorBulbGeometry.PaintBoundsAllowPartlyVisibleLine;
var
  I : TEditorBulbInput;
  R : TRect;
begin
  I := Base;
  I.LineTop := -10;
  Assert.IsFalse(BulbBounds(I, R), 'Fenster: oben abgeschnitten -> keins');
  Assert.IsTrue(BulbPaintBounds(I, R), 'gemalt: Teil der Birne');
  Assert.AreEqual(-8, R.Top, '-10 + (18 - 14) div 2');
  I.LineTop := 490;
  Assert.IsFalse(BulbBounds(I, R), 'Fenster: unten abgeschnitten -> keins');
  Assert.IsTrue(BulbPaintBounds(I, R), 'gemalt: Teil der Birne');
  Assert.AreEqual(492, R.Top);
  I.ClientHeight := 0;
  Assert.IsTrue(BulbPaintBounds(I, R), 'Editorhoehe spielt keine Rolle');
end;

procedure TTestEditorBulbGeometry.PaintBoundsGutterLimits;
var
  I : TEditorBulbInput;
  R : TRect;
begin
  I := Base;
  I.GutterRight := 10;
  Assert.IsTrue(BulbPaintBounds(I, R), 'schmal');
  Assert.IsTrue(R = Rect(0, 104, 10, 114), 'auf 10 geschrumpft, links buendig');
  I.GutterRight := BULB_MIN_VISIBLE - 1;
  Assert.IsFalse(BulbPaintBounds(I, R), 'unter der Erkennbarkeitsgrenze');
  I.GutterRight := 0;
  Assert.IsFalse(BulbPaintBounds(I, R), 'kein Gutter');
  I := Base;
  I.LineHeight := 0;
  Assert.IsFalse(BulbPaintBounds(I, R), 'Zeile ohne Hoehe');
  I := Base;
  I.GutterLeft  := 30;
  Assert.IsTrue(BulbPaintBounds(I, R));
  Assert.AreEqual(44, R.Left, 'linke Gutter-Grenze stoert nicht, solange Platz ist');
end;

procedure TTestEditorBulbGeometry.SegmentIntersectsBulb;
var
  B : TRect;
begin
  B := Rect(44, 102, 58, 116);
  Assert.IsTrue(BulbInSegment(Rect(0, 100, 60, 118), B), 'Gutter der Zeile');
  Assert.IsTrue(BulbInSegment(Rect(50, 0, 51, 500), B), 'schmaler Streifen mitten durch');
  Assert.IsFalse(BulbInSegment(Rect(58, 100, 900, 118), B),
    'Code ab der rechten Kante: beruehrt nur');
  Assert.IsFalse(BulbInSegment(Rect(0, 100, 44, 118), B),
    'Zeilennummern links davon: beruehrt nur');
  Assert.IsFalse(BulbInSegment(Rect(0, 116, 60, 134), B), 'Zeile darunter');
end;

procedure TTestEditorBulbGeometry.SegmentEmptyMeansAll;
begin
  Assert.IsTrue(BulbInSegment(Rect(0, 0, 0, 0), Rect(44, 102, 58, 116)));
  Assert.IsTrue(BulbInSegment(Rect(10, 10, 5, 20), Rect(44, 102, 58, 116)),
    'verkehrtes Rechteck gilt als leer');
end;

procedure TTestEditorBulbGeometry.SegmentEmptyBulbNever;
begin
  Assert.IsFalse(BulbInSegment(Rect(0, 0, 0, 0), Rect(0, 0, 0, 0)));
  Assert.IsFalse(BulbInSegment(Rect(0, 0, 100, 100), Rect(5, 5, 5, 20)));
end;

procedure TTestEditorBulbGeometry.HitInsideAndEdges;
var
  B : TRect;
begin
  B := Rect(44, 102, 58, 116);
  Assert.IsTrue(BulbHit(B, 44, 102), 'linke obere Ecke');
  Assert.IsTrue(BulbHit(B, 57, 115), 'rechte untere Ecke innen');
  Assert.IsFalse(BulbHit(B, 58, 110), 'rechte Kante gehoert dem Code');
  Assert.IsFalse(BulbHit(B, 50, 116), 'untere Kante gehoert der naechsten Zeile');
  Assert.IsFalse(BulbHit(B, 43, 110), 'links daneben');
  Assert.IsFalse(BulbHit(Rect(0, 0, 0, 0), 0, 0), 'leere Birne');
end;

procedure TTestEditorBulbGeometry.ClickD13OpensOnDownAndSwallowsBoth;
begin
  Assert.IsTrue(BulbClickActions(bmbLeft, True, True, False)
    = [bcaOpenMenu, bcaSwallow], 'links druecken');
  Assert.IsTrue(BulbClickActions(bmbRight, True, True, False)
    = [bcaOpenMenu, bcaSwallow], 'rechts druecken');
  Assert.IsTrue(BulbClickActions(bmbLeft, False, True, False)
    = [bcaSwallow], 'links loslassen: nur schlucken');
  Assert.IsTrue(BulbClickActions(bmbRight, False, True, True)
    = [bcaSwallow], 'rechts loslassen: nur schlucken');
end;

procedure TTestEditorBulbGeometry.ClickD12RightOpensOnDown;
begin
  Assert.IsTrue(BulbClickActions(bmbRight, True, False, False) = [bcaOpenMenu]);
  Assert.IsTrue(BulbClickActions(bmbRight, False, False, True) = [],
    'Loslassen: das Menue ist schon offen');
end;

procedure TTestEditorBulbGeometry.ClickD12LeftOpensOnReleaseAfterPress;
begin
  Assert.IsTrue(BulbClickActions(bmbLeft, True, False, False)
    = [bcaRememberPress], 'Druecken nur merken');
  Assert.IsTrue(BulbClickActions(bmbLeft, False, False, True) = [bcaOpenMenu],
    'Loslassen nach Druck auf der Birne');
  Assert.IsTrue(BulbClickActions(bmbLeft, False, False, False) = [],
    'Loslassen ohne Druck auf der Birne (Ziehen von woanders)');
end;

procedure TTestEditorBulbGeometry.ClickOtherButtonDoesNothing;
begin
  Assert.IsTrue(BulbClickActions(bmbOther, True, True, True) = []);
  Assert.IsTrue(BulbClickActions(bmbOther, False, False, True) = []);
end;

procedure TTestEditorBulbGeometry.ModeParsesWindowElsePaint;
begin
  Assert.IsTrue(ParseEditorBulbMode('window') = ebmWindow);
  Assert.IsTrue(ParseEditorBulbMode('  Window ') = ebmWindow);
  Assert.IsTrue(ParseEditorBulbMode('WINDOW') = ebmWindow);
  Assert.IsTrue(ParseEditorBulbMode('paint') = ebmPaint);
  Assert.IsTrue(ParseEditorBulbMode('') = ebmPaint, 'leer = Standard');
  Assert.IsTrue(ParseEditorBulbMode('windows') = ebmPaint, 'Tippfehler = Standard');
end;

procedure TTestEditorBulbGeometry.ModeNamesRoundTrip;
begin
  Assert.AreEqual('paint', EditorBulbModeName(ebmPaint));
  Assert.AreEqual('window', EditorBulbModeName(ebmWindow));
  Assert.IsTrue(ParseEditorBulbMode(EditorBulbModeName(ebmWindow)) = ebmWindow);
  Assert.IsTrue(ParseEditorBulbMode(EditorBulbModeName(ebmPaint)) = ebmPaint);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestEditorBulbGeometry);

end.
