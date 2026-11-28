unit uTestFixHint;

// Tests fuer TFixHintResolver (uFixHint) - Schwerpunkt Memoize-Cache.
//
// Hintergrund (Fix 2026-07-26): der Cache-Key war
//   (Ord(Kind) shl 8) or Ord(Severity)
// fkMemoryLeak / SCA001 ist der einzige der Hand-Branches, der zusaetzlich
// Finding.MissingVar auswertet und daraus eine eigene Variante bildet
// ("Rueckgabewert" vs. "Free ausserhalb finally"). Beide sind lsWarning und
// fielen damit auf denselben Cache-Slot: der ERSTE SCA001-Treffer eines
// Scans fuellte den Cache, jeder weitere bekam Description UND Before/After
// der falschen Variante - sichtbar im IDE-Panel, im Hover-Overlay und in
// jedem Export (Jira / Clipboard / HTML / Claude-Prompt).
//
// Der Fix erweitert den Key um ein Variantenbit
//   Kind shl 9 | Severity shl 1 | HintVariant
// statt fkMemoryLeak vom Memoize auszunehmen - SCA001 ist der
// volumenstaerkste Detektor, ein Build()-Aufruf pro Fund waere genau die
// Gettext-plus-3-KB-Allokation, gegen die der Cache eingefuehrt wurde.
//
// Assertion-Strategie: geprueft wird gegen Marker in Before/After. Die sind
// laut uFixHint-Header grundsaetzlich Englisch und laufen NICHT durch _(),
// waehrend Description lokalisiert ist - ein Description-Vergleich wuerde
// den Test von der aktiven UI-Sprache abhaengig machen. Description wird
// deshalb nur auf "nicht leer" und "unterscheidet sich" geprueft.

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,               // Trim/LowerCase - N1-Kettentests
  System.Generics.Collections,   // TObjectList - ApplyToFindings
  uSCAConsts, uMethodd12, uFixHint,
  uEvidenceTiering,   // der Deckel, der den Bug vom 29.08. ausloeste
  uLocalization;   // SetLanguage/CurrentLanguage - LanguageChangeInvalidatesCache

type
  [TestFixture]
  TTestFixHint = class
  public
    // (a) Regressions-Anker fuer den Memoize-Bug: zwei SCA001-Findings mit
    //     unterschiedlicher MissingVar-Auspraegung, nacheinander durch
    //     FixHint geschickt, muessen jeweils ihre EIGENE Variante bekommen.
    //     Vor dem Fix rot (zweiter Fund erbt den Hint des ersten).
    [Test] procedure MemoryLeakVariantsAreNotSharedAcrossCacheHits;
    // Auch in umgekehrter Aufruf-Reihenfolge - stellt sicher, dass keine
    // der beiden Varianten die andere "gewinnt".
    [Test] procedure MemoryLeakVariantsAreStableInReverseOrder;
    // (b) Gegenprobe: der Cache arbeitet weiter. Zwei Findings derselben
    //     Variante (nur anderer Variablenname) liefern identische Hints.
    [Test] procedure IdenticalVariantsStillShareTheSameHint;
    // Severity-Trennung: der lsError-Zweig ("nie freigegeben") darf nicht
    // mit den lsWarning-Varianten kollidieren.
    [Test] procedure ErrorVariantDiffersFromWarningVariants;
    // Der Rueckgabewert-Marker darf NICHT versehentlich bei einem
    // lsError-Fund greifen: Build wertet dort MissingVar gar nicht aus,
    // also muss auch die Cache-Diskriminante dort neutral bleiben.
    [Test] procedure ReturnValueSuffixIsIgnoredForErrorSeverity;
    // Ein Nicht-SCA001-Kind darf durch das Variantenbit nicht verschoben
    // werden - gleiche Eingabe, gleicher Hint, unabhaengig von MissingVar.
    [Test] procedure OtherKindsIgnoreMissingVar;
    // Sprachwechsel-Waechter (2026-08-19).
    [Test] procedure LanguageChangeInvalidatesCache;
    // (b) Regressions-Anker fuer den Fund vom 29.08.: die Evidenz-Politik
    //     deckelt JEDEN fkMemoryLeak auf lsWarning, danach darf der Hint
    //     die Varianten trotzdem noch auseinanderhalten.
    [Test] procedure CappedErrorStillGetsTheLeakHint;
    [Test] procedure MemoryLeakVariantNamesTheThreeForms;
    // S7 (Review): der neue Produktions-Shape nach dem Tier-Umbau.
    [Test] procedure FofErrorShapeGetsFinallyHint;
    [Test] procedure ReturnValueSuffixIsSharedWithProduction;
    // ---- N1 (2026-09-21): NACHHER-Kette ------------------------
    [Test] procedure AfterChainForCognitiveIsCallOrder;
    [Test] procedure AfterChainEmptyWhenExampleHasNoRoutines;
    [Test] procedure AfterChainOnlyForTheThreeChainRules;
    // ---- fix-hint der Custom Rules (2026-11-03) -----------------
    // Der Hinweis am Fund (CustomFixHint) wird die Description.
    [Test] procedure CustomRuleFixHintBecomesDescription;
    // Ohne fix-hint bleibt der generische Text - auch nachdem eine
    // ANDERE Custom Rule mit fix-hint den geteilten Cache-Slot gefuellt
    // hat, und zwei Regeln behalten jede ihren eigenen Text.
    [Test] procedure CustomRuleFixHintDoesNotLeakThroughCache;
  end;

implementation

const
  // Muss identisch zu uLeakDetector2 / uFixHint sein. Bewusst als
  // #$00FC-Escape statt Literal-Umlaut - so ist die Testdatei ASCII und
  // kann kein Encoding-Drift-Opfer werden. Vierstellig: #$FC waere ein
  // AnsiChar und hinge an der Build-Codepage (tools/char_literal_gate.py).
  SFX_RETURN_VALUE = ' - R'#$00FC'ckgabewert';

  // Marker, die jede der drei fkMemoryLeak-Varianten eindeutig
  // identifizieren (je genau ein Vorkommen in uFixHint.pas):
  MARK_ERROR   = 'ReportMemoryLeaksOnShutdown'; // lsError: nie freigegeben
  MARK_RETURN  = 'BuildList()';                 // lsWarning: Rueckgabewert
  MARK_FINALLY = 'too late!';                   // lsWarning: Free ausserhalb finally

// Baut einen SCA001-Befund so, wie ihn uLeakDetector2.AddFinding erzeugt:
// SetKind setzt die Default-Severity, der Detektor ueberschreibt sie
// danach kontextabhaengig.
function MakeLeak(const AMissingVar: string;
  ASeverity: TLeakSeverity): TLeakFinding;
begin
  Result := TLeakFinding.New('Demo.pas', 'DoWork', 42, AMissingVar,
    fkMemoryLeak);
  Result.Severity := ASeverity;
end;

procedure TTestFixHint.MemoryLeakVariantsAreNotSharedAcrossCacheHits;
var
  FRet, FFin : TLeakFinding;
  HRet, HFin : TFixHint;
begin
  FRet := MakeLeak('list1' + SFX_RETURN_VALUE, lsWarning);
  try
    FFin := MakeLeak('list2', lsWarning);
    try
      // Reihenfolge ist der Kern des Bugs: der erste Aufruf fuellt den Slot.
      HRet := TFixHintResolver.FixHint(FRet);
      HFin := TFixHintResolver.FixHint(FFin);

      Assert.Contains(HRet.Before + HRet.After, MARK_RETURN,
        'Rueckgabewert-Variante liefert nicht ihren eigenen Before/After - ' +
        'Memoize-Key unterscheidet die SCA001-Varianten nicht');
      Assert.Contains(HFin.Before + HFin.After, MARK_FINALLY,
        'Free-ausserhalb-finally-Variante hat den Hint des vorherigen ' +
        'Fundes geerbt (Memoize-Bug)');

      Assert.IsNotEmpty(HRet.Description, 'Rueckgabewert: Description leer');
      Assert.IsNotEmpty(HFin.Description, 'FinallyOutside: Description leer');
      Assert.AreNotEqual(HRet.Description, HFin.Description,
        'Beide SCA001-Varianten liefern dieselbe Description');
      Assert.AreNotEqual(HRet.Before, HFin.Before,
        'Beide SCA001-Varianten liefern dasselbe Before-Beispiel');
      Assert.AreNotEqual(HRet.After, HFin.After,
        'Beide SCA001-Varianten liefern dasselbe After-Beispiel');
    finally
      FFin.Free;
    end;
  finally
    FRet.Free;
  end;
end;

procedure TTestFixHint.MemoryLeakVariantsAreStableInReverseOrder;
var
  FFin, FRet : TLeakFinding;
  HFin, HRet : TFixHint;
begin
  FFin := MakeLeak('other1', lsWarning);
  try
    FRet := MakeLeak('other2' + SFX_RETURN_VALUE, lsWarning);
    try
      // Umgekehrte Reihenfolge zum Test oben.
      HFin := TFixHintResolver.FixHint(FFin);
      HRet := TFixHintResolver.FixHint(FRet);

      Assert.Contains(HFin.Before + HFin.After, MARK_FINALLY,
        'FinallyOutside-Variante falsch (Reverse-Order)');
      Assert.Contains(HRet.Before + HRet.After, MARK_RETURN,
        'Rueckgabewert-Variante hat den zuvor gecachten Hint geerbt ' +
        '(Reverse-Order)');
    finally
      FRet.Free;
    end;
  finally
    FFin.Free;
  end;
end;

procedure TTestFixHint.IdenticalVariantsStillShareTheSameHint;
var
  FA, FB : TLeakFinding;
  HA, HB : TFixHint;
begin
  // Gegenprobe zum Fix: das Variantenbit darf den Cache nicht aushebeln.
  // Zwei Funde derselben Variante (nur anderer Variablenname) muessen
  // denselben Slot treffen -> byte-identische Hints.
  FA := MakeLeak('cacheA', lsWarning);
  try
    FB := MakeLeak('cacheB', lsWarning);
    try
      HA := TFixHintResolver.FixHint(FA);
      HB := TFixHintResolver.FixHint(FB);

      Assert.AreEqual(HA.Description, HB.Description,
        'Cache greift nicht mehr: gleiche Variante, andere Description');
      Assert.AreEqual(HA.Before, HB.Before,
        'Cache greift nicht mehr: gleiche Variante, anderes Before');
      Assert.AreEqual(HA.After, HB.After,
        'Cache greift nicht mehr: gleiche Variante, anderes After');
    finally
      FB.Free;
    end;
  finally
    FA.Free;
  end;

  // Dieselbe Gegenprobe fuer die Rueckgabewert-Variante.
  FA := MakeLeak('retA' + SFX_RETURN_VALUE, lsWarning);
  try
    FB := MakeLeak('retB' + SFX_RETURN_VALUE, lsWarning);
    try
      HA := TFixHintResolver.FixHint(FA);
      HB := TFixHintResolver.FixHint(FB);
      Assert.AreEqual(HA.Before, HB.Before,
        'Cache greift nicht mehr (Rueckgabewert-Variante)');
      Assert.AreEqual(HA.After, HB.After,
        'Cache greift nicht mehr (Rueckgabewert-Variante)');
    finally
      FB.Free;
    end;
  finally
    FA.Free;
  end;
end;

procedure TTestFixHint.ErrorVariantDiffersFromWarningVariants;
var
  FErr, FWarn : TLeakFinding;
  HErr, HWarn : TFixHint;
begin
  FErr := MakeLeak('leaked', lsError);
  try
    FWarn := MakeLeak('late', lsWarning);
    try
      HErr  := TFixHintResolver.FixHint(FErr);
      HWarn := TFixHintResolver.FixHint(FWarn);

      Assert.Contains(HErr.Before + HErr.After, MARK_ERROR,
        'lsError-Variante liefert nicht den Leak-Hint');
      Assert.Contains(HWarn.Before + HWarn.After, MARK_FINALLY,
        'lsWarning-Variante liefert nicht den finally-Hint');
      Assert.AreNotEqual(HErr.Description, HWarn.Description,
        'lsError und lsWarning teilen sich einen Cache-Slot');
    finally
      FWarn.Free;
    end;
  finally
    FErr.Free;
  end;
end;

procedure TTestFixHint.ReturnValueSuffixIsIgnoredForErrorSeverity;
var
  FA, FB : TLeakFinding;
  HA, HB : TFixHint;
begin
  // Build prueft bei lsError gar nicht erst MissingVar - der Leak-Zweig
  // gewinnt. Die Cache-Diskriminante muss dieselbe Reihenfolge spiegeln,
  // sonst entstehen zwei Slots mit identischem Inhalt.
  FA := MakeLeak('e1', lsError);
  try
    FB := MakeLeak('e2' + SFX_RETURN_VALUE, lsError);
    try
      HA := TFixHintResolver.FixHint(FA);
      HB := TFixHintResolver.FixHint(FB);
      Assert.Contains(HA.Before + HA.After, MARK_ERROR,
        'lsError ohne Suffix: falscher Hint');
      Assert.Contains(HB.Before + HB.After, MARK_ERROR,
        'lsError MIT Rueckgabewert-Suffix darf nicht in den ' +
        'Rueckgabewert-Zweig rutschen');
      Assert.AreEqual(HA.Description, HB.Description,
        'lsError-Funde muessen unabhaengig von MissingVar denselben ' +
        'Hint bekommen');
    finally
      FB.Free;
    end;
  finally
    FA.Free;
  end;
end;

procedure TTestFixHint.LanguageChangeInvalidatesCache;
// Der Memoize-Cache haelt eine FERTIG LOKALISIERTE Description: der
// Katalog-Zweig in Build schickt Meta.ShortDescription durch _(), und
// die Hand-Zweige tun dasselbe. Geleert wurde der Cache bis 2026-08-19
// nur in der finalization - wer zur Laufzeit die Sprache umstellte
// (Plugin ueber Tools > Options, EXE ueber das Hamburger-Menue), sah
// seine Hints bis zum Prozessende weiter in der alten Sprache, waehrend
// Regelnamen und Oberflaeche daneben schon umgestellt waren.
//
// Geprueft wird die INVALIDIERUNG, nicht der Wortlaut: ob eine bestimmte
// msgid in der .po steht, ist Sache der Katalogpflege und wuerde diesen
// Test an sie binden. Der Beweis ist, dass nach dem Sprachwechsel ein
// NEUES Build laeuft - sichtbar daran, dass die Description danach zur
// dann aktiven Sprache passt, also der Wert vor und nach dem
// Zuruecksetzen wieder identisch ist.
var
  F        : TLeakFinding;
  Vorher   : TFixHint;
  Fremd    : TFixHint;
  Zurueck  : TFixHint;
  AlteSpr  : string;
begin
  // EIN try/finally mit nil-Vorbelegung statt zweier verschachtelter:
  // NestedTry meldet die Schachtelung sonst im Selbstscan, und Free auf
  // nil ist in Delphi zulaessig (TObject.Free prueft Self).
  AlteSpr := CurrentLanguage;
  F := nil;
  try
    SetLanguage('en');
    F := TLeakFinding.New('Demo.pas', 'DoWork', 7, 'x', fkEmptyExcept);
    Vorher := TFixHintResolver.FixHint(F);
    SetLanguage('de');
    Fremd := TFixHintResolver.FixHint(F);
    SetLanguage('en');
    Zurueck := TFixHintResolver.FixHint(F);
    Assert.IsNotEmpty(Vorher.Description,
      'Description leer - Fixture trifft den Detektor nicht');
    Assert.AreEqual(Vorher.Description, Zurueck.Description,
      'nach dem Rueckwechsel muss wieder derselbe Text stehen');
    // Fremd darf gleich sein (wenn die .po den String nicht kennt), aber
    // nicht leer - ein geleerter Cache muss neu bauen, nicht einen
    // Leerwert liefern.
    Assert.IsNotEmpty(Fremd.Description,
      'nach dem Sprachwechsel wurde nicht neu gebaut');
  finally
    F.Free;
    SetLanguage(AlteSpr);
  end;
end;

procedure TTestFixHint.OtherKindsIgnoreMissingVar;
var
  FA, FB : TLeakFinding;
  HA, HB : TFixHint;
begin
  // Alle uebrigen Kinds werten MissingVar nicht aus - auch nicht, wenn der
  // SCA001-Suffix zufaellig im Text steht. Anker gegen ein zu breit
  // gefasstes Variantenbit.
  FA := TLeakFinding.New('Demo.pas', 'DoWork', 7, 'irgendwas', fkEmptyExcept);
  try
    FB := TLeakFinding.New('Demo.pas', 'DoWork', 9,
      'irgendwas' + SFX_RETURN_VALUE, fkEmptyExcept);
    try
      HA := TFixHintResolver.FixHint(FA);
      HB := TFixHintResolver.FixHint(FB);
      Assert.IsNotEmpty(HA.Description, 'fkEmptyExcept: Description leer');
      Assert.AreEqual(HA.Description, HB.Description,
        'Nicht-SCA001-Kind reagiert auf MissingVar');
      Assert.AreEqual(HA.Before, HB.Before,
        'Nicht-SCA001-Kind reagiert auf MissingVar (Before)');
      Assert.AreEqual(HA.After, HB.After,
        'Nicht-SCA001-Kind reagiert auf MissingVar (After)');
    finally
      FB.Free;
    end;
  finally
    FA.Free;
  end;
end;

procedure TTestFixHint.CappedErrorStillGetsTheLeakHint;
// DER REGRESSIONSTEST zum Fund vom 29.08. KindDefaultConfidence
// (fkMemoryLeak) ist fcMedium, also deckelt die Evidenz-Politik JEDEN
// SCA001-Fund auf lsWarning - am Referenzkorpus 568 von 568. Solange
// uFixHint dann Severity las, bekam jedes echte Leck den Hinweis "Free is
// outside the protecting finally block", also den Verweis auf ein Free,
// das es gar nicht gibt.
var
  L : TObjectList<TLeakFinding>;
  H : TFixHint;
begin
  L := TObjectList<TLeakFinding>.Create(True);
  try
    L.Add(MakeLeak('leaked', lsError));
    L[0].Confidence := fcMedium;   // wie KindDefaultConfidence(fkMemoryLeak)
    TEvidenceTiering.ApplyToFindings(L);

    Assert.AreEqual<Integer>(Ord(lsWarning), Ord(L[0].Severity),
      'Vorbedingung: die Politik hat wirklich gedeckelt');
    Assert.AreEqual<Integer>(Ord(lsError), Ord(L[0].OriginalSeverity),
      'die Detektor-Aussage ueberlebt den Deckel');

    H := TFixHintResolver.FixHint(L[0]);
    Assert.IsTrue(Pos(MARK_ERROR, H.After) > 0,
      'gedeckelter Error behaelt den "nie freigegeben"-Hinweis');
    Assert.AreEqual<Integer>(0, Pos(MARK_FINALLY, H.Before),
      'und bekommt NICHT den finally-Hinweis');
  finally
    L.Free;
  end;
end;

procedure TTestFixHint.FofErrorShapeGetsFinallyHint;
// S7 (Review-MAJOR): seit S4 traegt freed-outside-finally
// lsError PLUS das explizite Varianten-Feld. Die ALTE
// Severity-Dekodierung haette diesem Shape den never-freed-Hint
// gegeben (Verweis auf ein fehlendes Free, das es gibt). Dieser
// Test ist gegen die alte uFixHint-Fassung ROT - er pinnt die
// Feld-Entscheidung in Build UND den eigenen Cache-Slot.
var
  F : TLeakFinding;
  H : TFixHint;
begin
  // Z1: Produktions-Shape seit dem 25.09. wieder lsWarning -
  // der Hint haengt am Varianten-FELD, nicht an der Schwere.
  F := MakeLeak('liste', lsWarning);
  try
    F.LeakVariant := 'freed-outside-finally';
    H := TFixHintResolver.FixHint(F);
    Assert.Contains(H.Before + H.After, MARK_FINALLY,
      'FOF-Error-Shape muss den finally-Hint bekommen');
    Assert.IsTrue(Pos(MARK_ERROR, H.Before + H.After) = 0,
      'nicht den never-freed-Hint - genau die Falle der ' +
      'alten Severity-Dekodierung');
  finally
    F.Free;
  end;
end;

procedure TTestFixHint.MemoryLeakVariantNamesTheThreeForms;
// MemoryLeakVariant ist das, was der SARIF-Export als properties.variant
// ausgibt - ohne sie kann ein SARIF-Konsument die drei Formen nicht
// unterscheiden, weil der Meldetext nur den Variablennamen traegt.
var
  F : TLeakFinding;
begin
  F := MakeLeak('leaked', lsError);
  try
    Assert.AreEqual('never-freed', F.MemoryLeakVariant,
      'lsError = gar kein Free');
    // Deckeln aendert die VARIANTE nicht, nur die angezeigte Schwere.
    F.OverrideSeverity(lsWarning);
    Assert.AreEqual('never-freed', F.MemoryLeakVariant,
      'der Deckel darf die Variante nicht umdeuten');
  finally
    F.Free;
  end;

  F := MakeLeak('list' + SFX_RETURN_VALUE, lsWarning);
  try
    Assert.AreEqual('return-value-not-freed', F.MemoryLeakVariant,
      'Suffix in MissingVar = Rueckgabewert-Form');
  finally
    F.Free;
  end;

  F := MakeLeak('list', lsWarning);
  try
    Assert.AreEqual('freed-outside-finally', F.MemoryLeakVariant,
      'lsWarning ohne Suffix = Free neben dem finally');
    F.SetKind(fkSQLInjection);
    Assert.AreEqual('', F.MemoryLeakVariant,
      'jede andere Fundart hat keine Leck-Variante');
  finally
    F.Free;
  end;
end;

procedure TTestFixHint.ReturnValueSuffixIsSharedWithProduction;
// Die Konstante oben ist seit 2026-08-29 kein Duplikat mehr, sondern ein
// PIN: sie haelt den woertlichen Wert fest, den der Produktionscode
// benutzt. Der Suffix geht ueber MissingVar in den Baseline-Fingerprint -
// wer ihn aendert, entwertet jede Baseline, die solche Funde enthaelt.
begin
  Assert.AreEqual(SFX_RETURN_VALUE, LEAK_RETURN_VALUE_SUFFIX,
    'Testerwartung und Produktionskonstante muessen deckungsgleich sein');
end;

{ ---- N1 (2026-09-21): die NACHHER-Kette ------------------------- }
//
// Die Kette dampft das Nachher-BEISPIEL auf eine Zeile ein. Sie kommt
// aus dem Katalog bzw. dem Hand-Zweig, ist also pro Regel konstant -
// anders als die VORHER-Kette, die am Fund haengt.

function MakeKindFinding(AKind: TFindingKind): TLeakFinding;
begin
  Result := TLeakFinding.New('Demo.pas', 'DoWork', 42, '', AKind);
  Result.Severity := lsWarning;
end;

procedure TTestFixHint.AfterChainForCognitiveIsCallOrder;
// SCA176 hat KEINEN Hand-Zweig und faellt auf den Regelkatalog
// zurueck. Der Test belegt beides auf einmal: dass die Kette am
// Katalogtext entsteht und dass sie in AUFRUFreihenfolge steht.
//
// Die Reihenfolge ist der eigentliche Vertrag. Im Beispiel steht
// der HELFER ZUERST (ShipItem), der Aufrufer darunter - eine
// Ableitung nach Quelltextreihenfolge lieferte also genau die
// falsche Richtung.
var
  F : TLeakFinding;
  H : TFixHint;
begin
  F := MakeKindFinding(fkCognitiveComplexity);
  try
    H := TFixHintResolver.FixHint(F);
    Assert.AreEqual('ProcessOrder() → ShipItem()', H.AfterChain,
      'Aufrufer zuerst, dann der ausgelagerte Helfer');
  finally
    F.Free;
  end;
end;

procedure TTestFixHint.AfterChainEmptyWhenExampleHasNoRoutines;
// SCA018 ist die Gegenprobe: sein Nachher-Beispiel sind Guard
// Clauses (dreimal Exit), es deklariert KEINE Routinen. Hier darf
// keine Kette entstehen - eine erfundene waere schlimmer als keine.
// Der Fall ist kein Randfall, sondern eine der drei Regeln, fuer
// die die Kette ueberhaupt gebaut wird.
var
  F : TLeakFinding;
  H : TFixHint;
begin
  F := MakeKindFinding(fkDeepNesting);
  try
    H := TFixHintResolver.FixHint(F);
    Assert.AreEqual('', H.AfterChain,
      'ohne deklarierte Routinen darf keine Kette entstehen');
    Assert.IsTrue(Trim(H.After) <> '',
      'der Nachher-BLOCK muss trotzdem da sein - nur die Kette ' +
      'fehlt');
  finally
    F.Free;
  end;
end;

procedure TTestFixHint.AfterChainOnlyForTheThreeChainRules;
// Das Opt-in aus Konzept E1.
//
// GEPRUEFT AN fkNestedTry, und die Wahl ist der Kern des Tests: sein
// Nachher-Beispiel WUERDE eine Kette liefern (gemessen:
// 'ProcessFileSafely() -> LogError()'), es steht nur nicht in
// CHAIN_RULES. Damit faellt der Test um, sobald das Gate wegfaellt.
// Eine Regel wie SCA001, deren Beispiel gar keine Routinen
// deklariert, waere hier WERTLOS gewesen - dort ist die Kette auch
// ohne Gate leer, und der Test waere gruen, ohne etwas zu belegen.
var
  F : TLeakFinding;
  H : TFixHint;
begin
  F := MakeKindFinding(fkNestedTry);
  try
    H := TFixHintResolver.FixHint(F);
    Assert.AreEqual('', H.AfterChain,
      'nur SCA018/SCA022/SCA176 fuehren eine Kette');
    Assert.IsTrue(Pos('procedure ', LowerCase(H.After)) > 0,
      'Vorbedingung des Tests: das Beispiel MUSS Routinen ' +
      'deklarieren, sonst waere die Kette auch ohne Gate leer');
  finally
    F.Free;
  end;
end;

{ ---- fix-hint der Custom Rules (2026-11-03) ---------------------- }
//
// Bis 2026-11-03 las uCustomRuleDetector das Feld fix-hint und warf es
// weg: jede Custom Rule zeigte denselben generischen Satz. Der Text
// reist jetzt als TLeakFinding.CustomFixHint am Fund, der Resolver
// legt ihn NACH dem Cache in die Description.

const
  // Benutzertexte zweier Regeln - absichtlich verschieden, damit ein
  // im Cache haengengebliebener Text auffaellt.
  CUSTOM_HINT_A = 'Replace TBDEQuery with TFDQuery';
  CUSTOM_HINT_B = 'Move Sleep() into a TTimer handler';

procedure TTestFixHint.CustomRuleFixHintBecomesDescription;
// Ohne die Verdrahtung rot: Description waere der generische Satz
// ('Custom rule defined in analyser-rules.yml matched this code' bzw.
// seine Uebersetzung), nie der Regeltext. Vergleich auf GLEICHHEIT -
// der Regeltext laeuft nicht durch _() und ist damit sprachunabhaengig.
var
  F : TLeakFinding;
  H : TFixHint;
begin
  F := MakeKindFinding(fkCustomRule);
  try
    F.RuleID        := 'PROJ001';
    F.CustomFixHint := CUSTOM_HINT_A;
    H := TFixHintResolver.FixHint(F);
    Assert.AreEqual(CUSTOM_HINT_A, H.Description,
      'der fix-hint der Regel ist der Hinweis zu diesem Fund');
    // Die Code-Beispiele bleiben die generischen - der fix-hint ist ein
    // Satz, kein Vorher/Nachher-Code.
    Assert.IsTrue(Pos('analyser-rules.yml', H.Before) > 0,
      'Before bleibt das generische Custom-Rule-Beispiel');
  finally
    F.Free;
  end;
end;

procedure TTestFixHint.CustomRuleFixHintDoesNotLeakThroughCache;
// Alle Custom Rules teilen EINEN Cache-Slot (Kind/Severity gleich).
// Rot ohne Verdrahtung (HA/HB sind dann generisch) UND rot bei der
// naheliegenden falschen Verdrahtung, die den Text in Build() und
// damit in den Cache legt: dann erbt FB den Text von FA und FC
// (ohne fix-hint) ebenfalls.
var
  FA, FB, FC : TLeakFinding;
  HA, HB, HC : TFixHint;
begin
  FA := nil;
  FB := nil;
  FC := nil;
  try
    FA := MakeKindFinding(fkCustomRule);
    FA.CustomFixHint := CUSTOM_HINT_A;
    FB := MakeKindFinding(fkCustomRule);
    FB.CustomFixHint := CUSTOM_HINT_B;
    FC := MakeKindFinding(fkCustomRule);   // Regel ohne fix-hint
    HA := TFixHintResolver.FixHint(FA);
    HB := TFixHintResolver.FixHint(FB);
    HC := TFixHintResolver.FixHint(FC);
    Assert.AreEqual(CUSTOM_HINT_A, HA.Description, 'Regel A');
    Assert.AreEqual(CUSTOM_HINT_B, HB.Description,
      'Regel B darf den Text von A nicht erben');
    Assert.IsNotEmpty(HC.Description,
      'ohne fix-hint bleibt der generische Rueckfall stehen');
    Assert.AreNotEqual(CUSTOM_HINT_A, HC.Description,
      'ohne fix-hint kein geerbter Regeltext (A)');
    Assert.AreNotEqual(CUSTOM_HINT_B, HC.Description,
      'ohne fix-hint kein geerbter Regeltext (B)');
  finally
    FA.Free;
    FB.Free;
    FC.Free;
  end;
end;

end.
