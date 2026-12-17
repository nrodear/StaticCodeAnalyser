unit uTestHintTextLayout;

// Tests fuer uHintTextLayout (SCA.SharedUI) - die Kuerzungs- und
// Kompositionsregeln des Nur-Text-Annotation-Hints und die
// Schnappschuss-Regel "die Fundzeile wurde bearbeitet" (Ziel 2).
//
// Der Zeichenpfad selbst (uIDELineHighlighter.DrawTextHint) bleibt
// ungedeckt - uIDE*-Units liegen in keinem Testprojekt. Deshalb ist die
// Logik dort so duenn wie moeglich und die Regeln leben hier: die Breite
// kommt als Mess-Callback herein, im Test eine feste Breite je
// UTF-16-Einheit.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestHintTextLayout = class
  public
    [Test] procedure Compose_BadgeAndRule_JoinedWithEmDash;
    [Test] procedure Compose_MissingParts_FallBackToTheOther;
    [Test] procedure Shorten_FittingText_StaysUntouched;
    [Test] procedure Shorten_LongText_GetsPrefixPlusEllipsis;
    [Test] procedure Shorten_TooNarrow_YieldsEmpty;
    [Test] procedure Shorten_NoSpaceBeforeEllipsis;
    [Test] procedure Shorten_CutAtSurrogatePair_DropsHalfChar;
    [Test] procedure Shorten_CutAtSurrogateAfterSpace_TrimsAgain;
    // Fundstellen im Nur-Text-Hint (2026-08-20, SCA015/SCA021)
    [Test] procedure Sites_UpToFourNumbers_ThenEllipsis;
    [Test] procedure Sites_EmptyOrBlank_YieldsNothing;
    [Test] procedure Sites_StripsBlanksAndEmptyParts;
    [Test] procedure Staged_LongestStageWins_WhenItFits;
    [Test] procedure Staged_FallsBackToShorterStage_WhenTooNarrow;
    [Test] procedure Staged_NoStageFits_ShortensTheLastOne;
    // ---- M1 (2026-09-20): Breadcrumb-Form fuer Level 1 ----
    [Test] procedure Crumb_WithChain_UsesAngleSeparators;
    [Test] procedure Crumb_WithoutChain_FallsBackToShortForm;
    [Test] procedure Crumb_OnlyChain_StandsAlone;
  end;

  // Eigene Fixture, nicht bloss Ordnungsliebe: die Schnappschuss-Regel
  // ("wurde die Fundzeile bearbeitet?", Ziel 2 des Konzepts 2026-08-09)
  // ist eine andere Verantwortlichkeit als das Text-Layout des Hints -
  // sie kennt weder Breiten noch Canvas noch einen Mess-Callback.
  // Zusammen in einer Klasse waren es 22 Testroutinen, und der eigene
  // GodClass-Detektor hat sie zu Recht gemeldet.
  [TestFixture]
  TTestLineSnapshot = class
  public
    [Test] procedure Snapshot_OfAnyLine_IsNeverEmpty;
    [Test] procedure Snapshot_Missing_MeansNeverEdited;
    [Test] procedure Snapshot_SameText_MeansNotEdited;
    [Test] procedure Snapshot_ChangedText_MeansEdited;
    [Test] procedure Snapshot_EmptyLine_IsWatchedLikeAnyOther;
    [Test] procedure Snapshot_IndentationChange_CountsAsEdit;
    [Test] procedure Snapshot_RawTextAsSnapshot_CountsAsEdited;
    [Test] procedure Snapshot_LineStartingWithSentinel_StaysDistinguishable;
  end;

  // Laufzeit des Zeichenpfads (2026-12-18): der Merker fuer das Ergebnis
  // von FitStagedHint und die Entscheidung, welche Teile der Markierung
  // ein PaintLine-Aufruf malen muss. Beide sind die einzigen
  // ENTSCHEIDUNGEN der Beschleunigung - uIDELineHighlighter ruft sie nur.
  [TestFixture]
  TTestHintPaintCost = class
  public
    [Test] procedure Key_SameInputs_SameKey;
    [Test] procedure Key_EachInputCounts;
    [Test] procedure Key_StageBoundaryCounts;
    [Test] procedure Cache_MissThenHit_ReturnsStoredFit;
    [Test] procedure Cache_AtCapacity_ClearsBeforeNewKey;
    [Test] procedure Cache_AtCapacity_KeepsWhenKeyKnown;
    [Test] procedure Parts_EmptySegment_MeansEverything;
    [Test] procedure Parts_WholeLine_StripeAndHint;
    [Test] procedure Parts_GutterSegment_Nothing;
    [Test] procedure Parts_TextSegment_OnlyStripe;
    [Test] procedure Parts_RestOfLine_OnlyHint;
    [Test] procedure Parts_UnknownTextEnd_NeverHint;
    [Test] procedure Parts_SegmentInsideCapZone_Stripe;
  end;

implementation

// noinspection-file ClassPerFile
// Zwei Fixtures in einer Datei, und zwar bewusst: sie pruefen dieselbe
// Unit uHintTextLayout, nur ihre zwei getrennten Verantwortlichkeiten
// (Text-Layout des Hints und die Schnappschuss-Regel von Ziel 2). Sie
// zu trennen war der Punkt - sie auf zwei DATEIEN zu verteilen brachte
// nichts ausser einem zweiten Projektdatei-Eintrag. Dasselbe Muster
// tragen sechs weitere Testunits dieses Projekts.

uses
  System.SysUtils, System.Types, uHintTextLayout;

const
  PX_PER_CHAR = 7;
  RULE_NAME   = 'MemoryLeak';
  // Beispiel-Fundzeile der Schnappschuss-Tests. Als Konstante, weil der
  // Selbst-Scan sie sonst als DuplicateString meldet - und die Baseline
  // anzufassen waere hier die falsche Antwort.
  SRC_LINE    = '  Foo.Free;';

function FixedMeasure(S: string): Integer;
// Deterministische Messfunktion: 7 px je UTF-16-Einheit. Monoton in der
// Praefixlaenge - genau die Eigenschaft, die die Binaersuche braucht.
begin
  Result := Length(S) * PX_PER_CHAR;
end;

procedure TTestHintTextLayout.Compose_BadgeAndRule_JoinedWithEmDash;
begin
  Assert.AreEqual('BUG ' + HINT_SEP + ' ' + RULE_NAME,
    ComposeTextHint('BUG', RULE_NAME));
end;

procedure TTestHintTextLayout.Compose_MissingParts_FallBackToTheOther;
begin
  Assert.AreEqual('BUG', ComposeTextHint('BUG', '   '),
    'Leerer Regelname -> nur Badge');
  Assert.AreEqual(RULE_NAME, ComposeTextHint('', RULE_NAME),
    'Leerer Badge -> nur Regelname');
  Assert.AreEqual('', ComposeTextHint(' ', ''), 'Beides leer -> leer');
end;

procedure TTestHintTextLayout.Shorten_FittingText_StaysUntouched;
begin
  Assert.AreEqual('kurz',
    ShortenToWidth('kurz', 10 * PX_PER_CHAR, FixedMeasure));
end;

procedure TTestHintTextLayout.Shorten_LongText_GetsPrefixPlusEllipsis;
var
  S : string;
begin
  // 20 Zeichen Budget: laengstes Praefix + Ellipse = 19 + 1 Zeichen.
  S := ShortenToWidth(StringOfChar('a', 40), 20 * PX_PER_CHAR, FixedMeasure);
  Assert.AreEqual(StringOfChar('a', 19) + HINT_ELLIPSIS, S);
  Assert.IsTrue(FixedMeasure(S) <= 20 * PX_PER_CHAR,
    'Das Ergebnis muss in das Budget passen');
end;

procedure TTestHintTextLayout.Shorten_TooNarrow_YieldsEmpty;
begin
  // Budget unter 2 Zeichen: nicht mal 1 Zeichen + Ellipse passt ->
  // leer, der Aufrufer zeichnet gar nicht (nie ein abgeschnittener Rest).
  Assert.AreEqual('',
    ShortenToWidth('irgendwas', PX_PER_CHAR, FixedMeasure));
end;

procedure TTestHintTextLayout.Shorten_NoSpaceBeforeEllipsis;
var
  S : string;
begin
  // Der Schnitt landet direkt hinter 'ab ' - das Leerzeichen vor der
  // Ellipse muss weg (Leerzeichen+Ellipse saehe wie ein Wortrest aus).
  S := ShortenToWidth('ab cdefghij', 4 * PX_PER_CHAR, FixedMeasure);
  Assert.AreEqual('ab' + HINT_ELLIPSIS, S);
end;

procedure TTestHintTextLayout.Shorten_CutAtSurrogatePair_DropsHalfChar;
const
  EMOJI = #$D83D#$DC1E;   // Marienkaefer, 2 UTF-16-Einheiten
var
  S : string;
begin
  // Budget 4 Einheiten: Praefix (3) + Ellipse (1). Einheit 3 ist die
  // ERSTE Haelfte des Emojis - sie darf nicht als halbes Zeichen vor
  // der Ellipse stehen bleiben.
  S := ShortenToWidth('ab' + EMOJI + 'cdef', 4 * PX_PER_CHAR, FixedMeasure);
  Assert.AreEqual('ab' + HINT_ELLIPSIS, S);
end;

procedure TTestHintTextLayout.Shorten_CutAtSurrogateAfterSpace_TrimsAgain;
// REGRESSION (Review 2026-08-13): TrimRight lief VOR dem Surrogat-Drop.
// Endet der Schnitt auf Weissraum + High-Surrogate ('ab ' + halbes
// Emoji), entfernte TrimRight nichts (das Surrogate schirmt ab), der
// Drop legte das Leerzeichen frei - und vor der Ellipse stand genau der
// Wortrest, den der Vertrag ausschliesst.
const
  EMOJI = #$D83D#$DC1E;
var
  S : string;
begin
  // 9 Einheiten, Budget 5: Praefix (4) + Ellipse = 'ab ' + High-Surrogate.
  S := ShortenToWidth('ab ' + EMOJI + 'cdef', 5 * PX_PER_CHAR, FixedMeasure);
  Assert.AreEqual('ab' + HINT_ELLIPSIS, S);
end;

procedure TTestHintTextLayout.Sites_UpToFourNumbers_ThenEllipsis;
// Nutzervorgabe: hoechstens VIER Nummern; der Rest wird zur Ellipse,
// BEWUSST keine Zahl - RelatedLines ist im Detektor gedeckelt, ein
// Zaehler daraus wuerde dem '26x' im Meldetext widersprechen.
var
  S : string;
begin
  S := FormatRelatedLines('6,7,12,45,99,120');
  Assert.IsTrue(S.Contains('6, 7, 12, 45'),
    'die ersten vier Nummern muessen erscheinen: ' + S);
  Assert.IsFalse(S.Contains('99'),
    'die fuenfte Nummer darf NICHT erscheinen: ' + S);
  Assert.IsTrue(S.Contains(HINT_ELLIPSIS),
    'bei mehr als vier muss eine Ellipse folgen: ' + S);
end;

procedure TTestHintTextLayout.Sites_EmptyOrBlank_YieldsNothing;
// Alle anderen Regeln liefern ein leeres RelatedLines - dann darf der
// Hint keine leere Beschriftung tragen.
begin
  Assert.AreEqual('', FormatRelatedLines(''));
  Assert.AreEqual('', FormatRelatedLines('   '));
  Assert.AreEqual('', FormatRelatedLines(',,'));
end;

procedure TTestHintTextLayout.Sites_StripsBlanksAndEmptyParts;
// Leere Stuecke ('6,,7') und Endkommata duerfen keine Luecken oder
// haengenden Trenner erzeugen.
var
  S : string;
begin
  S := FormatRelatedLines(' 6 , ,7, ');
  Assert.IsTrue(S.Contains('6, 7'), 'erwartet 6, 7 - war: ' + S);
  Assert.IsFalse(S.Contains(HINT_ELLIPSIS),
    'zwei Nummern brauchen keine Ellipse: ' + S);
end;

procedure TTestHintTextLayout.Staged_LongestStageWins_WhenItFits;
// Stufe 1 traegt die Fundstellen und gewinnt, solange sie passt.
const
  STUFE1 = 'Hint mit Stellen';
  STUFE2 = 'Hint';
begin
  Assert.AreEqual(STUFE1,
    FitStagedHint([STUFE1, STUFE2], 40 * PX_PER_CHAR, FixedMeasure));
end;

procedure TTestHintTextLayout.Staged_FallsBackToShorterStage_WhenTooNarrow;
// Zu schmal fuer Stufe 1: die naechste Stufe kommt UNGEKUERZT - genau
// dafuer gibt es die Leiter. Stumpfes Kuerzen haette stattdessen die
// Ellipse in den Regelnamen geschoben.
const
  STUFE1 = 'viel zu lang fuer das Budget';
  STUFE2 = 'passt';
begin
  Assert.AreEqual(STUFE2,
    FitStagedHint([STUFE1, STUFE2], 6 * PX_PER_CHAR, FixedMeasure));
end;

procedure TTestHintTextLayout.Staged_NoStageFits_ShortensTheLastOne;
// Passt keine Stufe, wird die KUERZESTE per Ellipse gekuerzt -
// bisheriges Verhalten, nur eine Stufe tiefer.
var
  S : string;
begin
  S := FitStagedHint([StringOfChar('a', 40), StringOfChar('b', 20)],
                     10 * PX_PER_CHAR, FixedMeasure);
  Assert.AreEqual(StringOfChar('b', 9) + HINT_ELLIPSIS, S);
  Assert.IsTrue(FixedMeasure(S) <= 10 * PX_PER_CHAR,
    'auch die Rueckfall-Kuerzung muss ins Budget passen');
end;

{ ---- Schnappschuss der Fundzeile (Ziel 2) ---- }

procedure TTestLineSnapshot.Snapshot_OfAnyLine_IsNeverEmpty;
// Traegt der Vertrag: '' heisst "kein Schnappschuss". Eine Kodierung, die
// fuer irgendeine Eingabe '' liefert, macht diese Zeile blind.
begin
  Assert.AreNotEqual('', EncodeLineSnapshot(''),
    'auch die leere Zeile bekommt einen Schnappschuss');
  Assert.AreNotEqual('', EncodeLineSnapshot(SRC_LINE));
end;

procedure TTestLineSnapshot.Snapshot_Missing_MeansNeverEdited;
// Eine Zeile, die noch nie gemalt wurde, kann nicht bearbeitet worden
// sein. Andersherum waere jede frisch gesetzte Marke beim ersten Repaint
// weg - das Merkmal haette sich selbst aufgefressen.
begin
  Assert.IsFalse(LineWasEdited('', 'x := 1;'));
  Assert.IsFalse(LineWasEdited('', ''));
end;

procedure TTestLineSnapshot.Snapshot_SameText_MeansNotEdited;
var
  Snap : string;
begin
  Snap := EncodeLineSnapshot(SRC_LINE);
  Assert.IsFalse(LineWasEdited(Snap, SRC_LINE));
end;

procedure TTestLineSnapshot.Snapshot_ChangedText_MeansEdited;
var
  Snap : string;
begin
  Snap := EncodeLineSnapshot(SRC_LINE);
  Assert.IsTrue(LineWasEdited(Snap, SRC_LINE + ' // weg'),
    'ein getipptes Zeichen genuegt');
  Assert.IsTrue(LineWasEdited(Snap, ''),
    'Zeile leergeraeumt ist auch bearbeitet');
end;

procedure TTestLineSnapshot.Snapshot_EmptyLine_IsWatchedLikeAnyOther;
// Der Grund fuer die Kodierung. In einem Mehrzeilen-Befund traegt jede
// Zeile eine eigene Marke, Leerzeilen eingeschlossen. Ohne Sentinel waere
// ihr Schnappschuss '' und damit von "nie gesehen" nicht zu trennen - die
// Zeile bliebe fuer immer unbeobachtet.
var
  Snap : string;
begin
  Snap := EncodeLineSnapshot('');
  Assert.IsFalse(LineWasEdited(Snap, ''), 'unveraendert leer');
  Assert.IsTrue(LineWasEdited(Snap, 'a'), 'in die Leerzeile getippt');
end;

procedure TTestLineSnapshot.Snapshot_IndentationChange_CountsAsEdit;
// Entscheidung 2 des Konzepts: ROH vergleichen. Bewusst in Kauf genommen,
// dass ein Formatierer ueber die Datei alle Marken abraeumt; der naechste
// Scan stellt sie wieder her.
var
  Snap : string;
begin
  Snap := EncodeLineSnapshot(SRC_LINE);
  Assert.IsTrue(LineWasEdited(Snap, '  ' + SRC_LINE), 'tiefer eingerueckt');
  Assert.IsTrue(LineWasEdited(Snap, TrimLeft(SRC_LINE)), 'Einrueckung weg');
end;

procedure TTestLineSnapshot.Snapshot_RawTextAsSnapshot_CountsAsEdited;
// Pinnt den VERTRAG, nicht eine Schoenheit: Argument 1 muss kodiert sein.
// Roher Text dort meldet 'bearbeitet', obwohl beide Texte gleich sind -
// das ist gewollt (ein fehlendes Praefix IST ein Unterschied), aber es
// muss festgenagelt sein, damit ein spaeterer Umbau es nicht still dreht.
begin
  Assert.IsTrue(LineWasEdited(SRC_LINE, SRC_LINE),
    'unkodierter Schnappschuss gilt als bearbeitet - Aufrufer muss kodieren');
end;

procedure TTestLineSnapshot.Snapshot_LineStartingWithSentinel_StaysDistinguishable;
// Die tragende Eigenschaft des Sentinels ist Injektivitaet, nicht die
// Annahme '#1 kommt im Quelltext nicht vor'. Eine Zeile, die selbst mit
// dem Sentinel beginnt, muss sauber durchlaufen: unveraendert = nicht
// bearbeitet, veraendert = bearbeitet, und sie darf nicht mit der
// Kodierung ihres eigenen Rumpfes verwechselt werden.
var
  Snap : string;
begin
  Snap := EncodeLineSnapshot(SNAPSHOT_MARK + 'x');
  Assert.IsFalse(LineWasEdited(Snap, SNAPSHOT_MARK + 'x'), 'unveraendert');
  Assert.IsTrue(LineWasEdited(Snap, 'x'), 'anderer Text');
  Assert.AreNotEqual(Snap, EncodeLineSnapshot('x'),
    'Encode muss injektiv bleiben - sonst kollidieren die beiden Zeilen');
end;

{ ---- M1 (2026-09-20): Breadcrumb-Form ---------------------------- }

procedure TTestHintTextLayout.Crumb_WithChain_UsesAngleSeparators;
// Mit Kette: dreiteiliger Breadcrumb mit Winkel-Trennern.
begin
  Assert.AreEqual(
    '!' + ' ' + HINT_CRUMB + ' DeepNesting ' + HINT_CRUMB + ' if ' + #$2192 + ' for',
    ComposeBreadcrumbHint('!', 'DeepNesting',
      'if ' + #$2192 + ' for'),
    'Badge, Regel und Kette mit Winkel-Trenner');
end;

procedure TTestHintTextLayout.Crumb_WithoutChain_FallsBackToShortForm;
// OHNE Kette MUSS die bisherige Kurzform herauskommen - samt
// Em-Dash. 95 % der Regeln fuehren keine Kette, die sollen
// unveraendert aussehen. Waere das nicht so, aenderte diese Charge
// das Bild fuer fast alle Funde.
begin
  Assert.AreEqual(ComposeTextHint('!', 'DeepNesting'),
    ComposeBreadcrumbHint('!', 'DeepNesting', ''),
    'ohne Kette identisch zur Kurzform');
  Assert.AreEqual(ComposeTextHint('!', 'DeepNesting'),
    ComposeBreadcrumbHint('!', 'DeepNesting', '   '),
    'auch reine Leerzeichen zaehlen als keine Kette');
end;

procedure TTestHintTextLayout.Crumb_OnlyChain_StandsAlone;
// Ohne Badge und Regelname bleibt die Kette allein stehen - ohne
// fuehrenden Trenner.
begin
  Assert.AreEqual('if ' + #$2192 + ' for',
    ComposeBreadcrumbHint('', '', 'if ' + #$2192 + ' for'),
    'kein fuehrender Trenner, wenn die Kette allein steht');
end;


{ TTestHintPaintCost }

// Masse wie im D13-Lasttest gemessen (trace_deco, Zeile 849): Code ab
// x=109, Textende bei 262, Zeile bis 1503, Hoehe 20.
const
  CODE_R   : TRect = (Left: 109; Top: 380; Right: 1503; Bottom: 400);
  TEXT_END = 262;
  ZONE     = 9;

procedure TTestHintPaintCost.Key_SameInputs_SameKey;
begin
  Assert.AreEqual(HintFitKey(300, -11, ['a', 'b', 'c']),
                  HintFitKey(300, -11, ['a', 'b', 'c']));
end;

procedure TTestHintPaintCost.Key_EachInputCounts;
var
  K : string;
begin
  K := HintFitKey(300, -11, ['a', 'b', 'c']);
  Assert.AreNotEqual(K, HintFitKey(301, -11, ['a', 'b', 'c']), 'Breite');
  Assert.AreNotEqual(K, HintFitKey(300, -13, ['a', 'b', 'c']), 'Schrift');
  Assert.AreNotEqual(K, HintFitKey(300, -11, ['a', 'b', 'd']), 'Stufe');
  Assert.AreNotEqual(K, HintFitKey(300, -11, ['a', 'b']), 'Stufenzahl');
end;

procedure TTestHintPaintCost.Key_StageBoundaryCounts;
begin
  Assert.AreNotEqual(HintFitKey(300, -11, ['ab', 'c']),
                     HintFitKey(300, -11, ['a', 'bc']));
  Assert.AreNotEqual(HintFitKey(300, -11, ['a|1:b']),
                     HintFitKey(300, -11, ['a', 'b']));
end;

function MakeFit(const AText: string; AW, AH: Integer): THintFit;
begin
  Result.Text   := AText;
  Result.Width  := AW;
  Result.Height := AH;
end;

procedure TTestHintPaintCost.Cache_MissThenHit_ReturnsStoredFit;
var
  C   : THintFitCache;
  Fit : THintFit;
begin
  C := THintFitCache.Create(4);
  try
    Assert.IsFalse(C.TryGet('k', Fit), 'leer: kein Treffer');
    C.Put('k', MakeFit('Hint', 40, 13));
    Assert.IsTrue(C.TryGet('k', Fit), 'abgelegt: Treffer');
    Assert.AreEqual('Hint', Fit.Text);
    Assert.AreEqual(40, Fit.Width);
    Assert.AreEqual(13, Fit.Height);
    // Auch "passt nicht" ('') ist ein Ergebnis und wird gemerkt.
    C.Put('leer', MakeFit('', 0, 0));
    Assert.IsTrue(C.TryGet('leer', Fit));
    Assert.AreEqual('', Fit.Text);
  finally
    C.Free;
  end;
end;

procedure TTestHintPaintCost.Cache_AtCapacity_ClearsBeforeNewKey;
var
  C   : THintFitCache;
  Fit : THintFit;
begin
  C := THintFitCache.Create(2);
  try
    C.Put('a', MakeFit('A', 1, 1));
    C.Put('b', MakeFit('B', 1, 1));
    C.Put('c', MakeFit('C', 1, 1));
    Assert.AreEqual(1, C.Count, 'voll -> geleert, dann der neue');
    Assert.IsTrue(C.TryGet('c', Fit));
    Assert.IsFalse(C.TryGet('a', Fit));
  finally
    C.Free;
  end;
end;

procedure TTestHintPaintCost.Cache_AtCapacity_KeepsWhenKeyKnown;
var
  C   : THintFitCache;
  Fit : THintFit;
begin
  C := THintFitCache.Create(2);
  try
    C.Put('a', MakeFit('A', 1, 1));
    C.Put('b', MakeFit('B', 1, 1));
    C.Put('b', MakeFit('B2', 2, 2));
    Assert.AreEqual(2, C.Count, 'bekannter Schluessel leert nicht');
    Assert.IsTrue(C.TryGet('b', Fit));
    Assert.AreEqual('B2', Fit.Text);
  finally
    C.Free;
  end;
end;

procedure TTestHintPaintCost.Parts_EmptySegment_MeansEverything;
begin
  Assert.IsTrue(DecoPartsForSegment(TRect.Empty, CODE_R, TEXT_END, ZONE)
                = [dpStripe, dpHint]);
end;

procedure TTestHintPaintCost.Parts_WholeLine_StripeAndHint;
begin
  // plsEndPaint kommt mit der ganzen Zeile.
  Assert.IsTrue(DecoPartsForSegment(Rect(0, 380, 1503, 400), CODE_R,
                TEXT_END, ZONE) = [dpStripe, dpHint]);
end;

procedure TTestHintPaintCost.Parts_GutterSegment_Nothing;
begin
  Assert.IsTrue(DecoPartsForSegment(Rect(0, 380, 25, 400), CODE_R,
                TEXT_END, ZONE) = []);
  // Bis an den Codebereich heran, aber nicht hinein (halboffen).
  Assert.IsTrue(DecoPartsForSegment(Rect(106, 380, 109, 400), CODE_R,
                TEXT_END, ZONE) = []);
end;

procedure TTestHintPaintCost.Parts_TextSegment_OnlyStripe;
begin
  Assert.IsTrue(DecoPartsForSegment(Rect(109, 380, 262, 400), CODE_R,
                TEXT_END, ZONE) = [dpStripe]);
end;

procedure TTestHintPaintCost.Parts_RestOfLine_OnlyHint;
begin
  Assert.IsTrue(DecoPartsForSegment(Rect(262, 380, 1503, 400), CODE_R,
                TEXT_END, ZONE) = [dpHint]);
end;

procedure TTestHintPaintCost.Parts_UnknownTextEnd_NeverHint;
begin
  Assert.IsTrue(DecoPartsForSegment(Rect(0, 380, 1503, 400), CODE_R,
                -1, ZONE) = [dpStripe]);
  Assert.IsTrue(DecoPartsForSegment(Rect(262, 380, 1503, 400), CODE_R,
                0, ZONE) = []);
end;

procedure TTestHintPaintCost.Parts_SegmentInsideCapZone_Stripe;
begin
  // Rechts vom 3-px-Streifen, aber noch unter der 9 px breiten Kappe.
  Assert.IsTrue(DecoPartsForSegment(Rect(115, 380, 117, 400), CODE_R,
                TEXT_END, ZONE) = [dpStripe]);
  Assert.IsTrue(DecoPartsForSegment(Rect(118, 380, 120, 400), CODE_R,
                TEXT_END, ZONE) = []);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestHintTextLayout);
  TDUnitX.RegisterTestFixture(TTestLineSnapshot);
  TDUnitX.RegisterTestFixture(TTestHintPaintCost);

end.
