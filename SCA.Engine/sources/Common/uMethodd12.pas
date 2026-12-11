unit uMethodd12;

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  uSCAConsts, uLocalization,  // _() — SeverityText/TypeText lokalisierbar
  uFixArgs;                   // TFixArgs (TLeakFinding.FixArgs)

const
  // Trenner der Verschachtelungskette (TLeakFinding.StructureChain).
  // EIN Ort fuer ALLE Erzeuger und Leser: SCA018 und SCA176 fuellen
  // die Kette, Editor/HTML/Export zeigen sie. Mit einer zweiten
  // Schreibweise saehe dieselbe Kette je nach Quelle anders aus.
  // Zeichen als CODE, nicht als Literal - dieselbe Konvention wie in
  // uHintTextLayout: die Quelltexte sind nicht durchgaengig
  // UTF-8-markiert, ein rohes Pfeil-Literal koennte beim Speichern
  // in der IDE kippen.
  CHAIN_SEP = ' ' + #$2192 + ' ';

  // Suffix, den uLeakDetector2 an MissingVar haengt, wenn nicht eine
  // Variable leckt, sondern ein Funktions-RUECKGABEWERT, den der Aufrufer
  // nicht freigibt. Deutsch, weil er seit jeher so im Fund steht - und
  // MissingVar geht in den Baseline-Fingerprint, eine Uebersetzung wuerde
  // bestehende Baselines fuer jeden dieser Funde entwerten.
  LEAK_RETURN_VALUE_SUFFIX = ' - R'#$00FC'ckgabewert';

type
  TMethodInfo = class
  public
    Name: string;
    Signatur: string;
    LineNumber: string;
    Variables: TStringList;
    SourceBody: TStringList;

    constructor Create;
    destructor Destroy; override;
    procedure GetVarNamesByFilter(const myClazz: string; out vars: TStringList);
    procedure GetVarNamesByClasses(const classes: TStringList; out vars: TStringList);
  end;

  TLeakFinding = class
  public
    FileName:   string;
    MethodName: string;
    LineNumber: string;
    MissingVar: string;
    Severity:   TLeakSeverity;
    // Von einem Post-Filter gesicherte DETEKTOR-Schwere. Nicht direkt
    // lesen - OriginalSeverity nehmen, die den Fall "nie ueberschrieben"
    // mit abdeckt.
    SavedDetectorSeverity : TLeakSeverity;
    SeverityWasOverridden : Boolean;
    Kind:       TFindingKind;
    // Letzte Quelltext-Zeile des Befund-Bereichs. 0 = nicht gesetzt =
    // einzeilig - und das ist der Default fuer ALLE Detektoren.
    //
    // Bewusst 0 statt "= LineNumber": so bleibt "nie gesetzt" von "bewusst
    // einzeilig" unterscheidbar, und keiner der 152 Detektoren muss
    // angefasst werden, nur weil das Feld existiert.
    //
    // Ein Bereich aendert AUSSCHLIESSLICH, wieviel Flaeche ein Befund
    // markiert - NIEMALS, wieviele Befunde es gibt. Ein DuplicateBlock ueber
    // 59-61 ist EIN Fund mit Anker 59, nicht drei Funde. Wer hier
    // aufspaltet, blaeht die Fundzahl auf und bricht jede Baseline.
    // Nicht direkt lesen - SpanEnd/IsMultiLine benutzen, die klemmen.
    EndLine:    Integer;
    // Konfidenz des Befundes (FP-Wahrscheinlichkeit). Default fcHigh - im
    // Constructor gesetzt, damit JEDER Befund (auch ohne SetKind) als
    // hochkonfident startet. Detektoren mit heuristischen Treffern setzen
    // .Confidence danach explizit herab (z.B. := fcLow). Der Post-Filter
    // uConfidenceFilter wirft Befunde unter FindingMinConfidence raus.
    Confidence: TFindingConfidence;
    // Optionale Custom-Rule-ID (z.B. 'PROJ001'). Bei built-in-Rules leer
    // gelassen - SARIF-Export holt dann die ID aus TRuleCatalog via Kind.
    // Wenn gesetzt, gewinnt RuleID gegen den Catalog-Lookup.
    RuleID:     string;
    // Weitere Zeilen DERSELBEN Sache - heute nur SCA015/SCA021, die
    // einen Fund je Duplikat-GRUPPE melden und deren Partnerstellen
    // sonst nirgends stehen. Komma-getrennte 1-basierte Zeilennummern,
    // aufsteigend, OHNE die Ankerzeile; leer bei allen anderen Regeln.
    //
    // Bewusst NICHT im Meldetext: der SARIF-Fingerprint hasht RuleID +
    // Pfad + Zeile + Meldung, der Baseline-Fingerprint zusaetzlich
    // MissingVar - eine Textaenderung liesse bestehende Baselines
    // einmalig alle Funde als 'neu' sehen. Ein eigenes Feld nicht.
    // Die Anzeige entscheidet, WIE VIELE davon sie zeigt.
    RelatedLines: string;
    // K1 (2026-09-20): Verschachtelungskette zur Fundstelle, von aussen
    // nach innen, z. B. 'if → for → while → if'. Fuellt heute nur
    // SCA018 (uDeepNesting), leer bei allen anderen Regeln.
    //
    // WOFUER: die reduzierte Vorher/Nachher-Darstellung im
    // Editor-Overlay (Konzept_ReduzierteFixKette_2026-09-20). Die
    // Kette IST bei dieser Regel der Befund - die gemeldete Tiefe ist
    // genau ihre Gliederzahl.
    //
    // AUS DEMSELBEN GRUND WIE RelatedLines NICHT IM MELDETEXT: der
    // SARIF-Fingerprint hasht die Meldung, der Baseline-Fingerprint
    // zusaetzlich MissingVar. Ein eigenes Feld laesst bestehende
    // Baselines unberuehrt - und genau deshalb bewegt dieses Feld
    // AUCH KEINE Fundzahl.
    StructureChain: string;
    // S4 (Messplan 2026-09-23): explizit gesetzte SCA001-Variante.
    // Noetig, weil die Ableitung in MemoryLeakVariant die Formen
    // aus OriginalSeverity+Suffix DEKODIERT - seit dem Tier-Umbau
    // traegt aber auch freed-outside-finally lsError, und eine
    // vierte Form (proven-leak) kam dazu. Leer = Ableitungs-
    // Fallback (uFieldLeak und Altpfade setzen nichts).
    // NICHT im Fingerprint - dieselbe Politik wie StructureChain.
    LeakVariant: string;
    // Fix-Hinweis, den die REGEL selbst mitbringt: heute nur fkCustomRule,
    // das Feld fix-hint aus analyser-rules.yml (uCustomRuleDetector).
    // Leer = kein eigener Hinweis, TFixHintResolver nimmt dann seinen
    // generischen Text. Gesetzt gewinnt er dort die Description - die
    // eine Zeile, die HTML-Report, Fundbericht V2, Jira-/Claude-Text und
    // IDE-Hilfe-Panel als "Hinweis zu diesem Fund" zeigen.
    //
    // WARUM AM FUND und nicht per Nachschlagen im geladenen Regelsatz:
    // die Output-Schicht bliebe sonst an den Detektor gebunden, und der
    // Regelsatz lebt kuerzer als die Funde (der INI-Weg ruft ClearRules,
    // die IDE zeigt Funde eines frueheren Laufs weiter an).
    // Benutzertext, NIE durch _() - und wie StructureChain NICHT im
    // Fingerprint: die Fundidentitaet bleibt unberuehrt.
    CustomFixHint: string;
    // S0 (Konzept_FixDatenfeld_2026-10-28.md): Fix-Weg des Regel-Treffers
    // (Spalte, Bezeichner, Wert, Form), direkt vom Detektor gefuellt - noch
    // OHNE Aufrufer (kein Detektor setzt es, kein Leser in reDelphix nimmt
    // es). Wie StructureChain/LeakVariant NICHT im Meldetext, NICHT im
    // Fingerprint, NICHT im Export - ein Werttyp, keine Fundbewegung.
    FixArgs: TFixArgs;
    // NEUES FELD -> CopyFrom ergaenzen. uTestFindingCopy zaehlt die
    // Felder per RTTI und wird sonst rot.

    // Setzt Confidence := fcHigh (Default). Bestehende Detektoren erzeugen
    // Befunde binaer und gelten damit als hochkonfident.
    constructor Create;
    // Uebernimmt ALLE Felder von ASource (nicht nil) - die EINE Kopie
    // eines Funds. Bis 2026-10-28 stand sie dreimal feldweise von Hand
    // (Properties-Cache im Dock, IDE-Formular, Silent-Kopien je Datei in
    // uEditorFindingStore) und verlor dabei Felder: den Silent-Kopien
    // fehlte LeakVariant, reDelphix sperrte dort den SCA001-Fix "Free
    // ausserhalb finally" (Befund B1); allen dreien fehlten
    // SavedDetectorSeverity/SeverityWasOverridden, OriginalSeverity der
    // Kopie war die gedeckelte Schwere.
    //
    // VERTRAG: ein neues Feld kommt HIER dazu. uTestFindingCopy zaehlt
    // die Felder per RTTI, fuellt jedes mit einem Nicht-Vorgabewert und
    // vergleicht die Kopie - ein vergessenes Feld macht ihn rot. Alle
    // Felder sind Strings oder Werttypen, die Kopie ist damit tief; ein
    // Feld mit Objekt oder dynamischem Array braucht hier eine eigene
    // Kopie (und der Test einen eigenen Typzweig, er lehnt unbekannte
    // Typen ab).
    procedure CopyFrom(ASource: TLeakFinding);
    // Neuer TLeakFinding mit allen Feldern von Self (CopyFrom); gehoert
    // dem Aufrufer. Immer TLeakFinding, auch fuer eine Unterklasse.
    function Clone: TLeakFinding;
    // Fluent-Helfer fuer FixArgs (S0, noch ohne Aufrufer) - geben Self
    // zurueck, damit die Ein-Ausdruck-Form aus New() erhalten bleibt, z.B.
    // Results.Add(TLeakFinding.New(..).WithFixCol(Col)).
    function WithFixCol(ACol: Integer): TLeakFinding;
    function WithFixArg(const AKey, AValue: string): TLeakFinding;
    // Setzt Kind UND Severity in einem Schritt - Severity wird aus
    // KIND_META.DefaultSeverity gezogen (single source of truth). Detektoren
    // die einen kontext-abhaengigen Severity brauchen (z.B. uLeakDetector2,
    // uDivByZero - Confidence-basiert) setzen .Severity weiterhin manuell.
    procedure SetKind(K: TFindingKind); overload;
    // Wie SetKind(K), aber mit explizit gesetzter Confidence statt
    // KindDefaultConfidence. Schuetzt vor der fragilen Reihenfolge
    //   F.SetKind(K);                 // -> Confidence aus KIND_META
    //   F.Confidence := fcLow;        // muss DANACH passieren, sonst weg
    // die heute in uCommandInjection und uDivByZero implizit gilt.
    procedure SetKind(K: TFindingKind; AConfidence: TFindingConfidence);
      overload;
    function SeverityText: string;
    // Die Schwere, die der DETEKTOR vergeben hat. Zwei Post-Filter
    // schreiben Severity nachtraeglich um: uEvidenceTiering deckelt sie
    // nach Konfidenz, uPathOverrides setzt sie laut analyser.ini. Wer die
    // AUSSAGE DES DETEKTORS braucht, muss diese Funktion nehmen.
    //
    // WOFUER DAS NOETIG IST: bei SCA001 unterscheidet allein die Schwere
    // die Fund-Varianten - lsError heisst "nie freigegeben", lsWarning
    // heisst "Free vorhanden, aber ausserhalb des finally". Da
    // KindDefaultConfidence(fkMemoryLeak) fcMedium ist, deckelt die
    // Evidenz-Politik JEDEN dieser Funde auf lsWarning (am Korpus
    // gemessen: 568 von 568). Wer danach Severity liest, haelt jedes echte
    // Leck fuer den finally-Fall und zeigt dem Nutzer einen Hinweis auf
    // ein Free, das es gar nicht gibt.
    function OriginalSeverity: TLeakSeverity;
    // Der EINZIGE Weg, auf dem ein Post-Filter Severity aendern darf: er
    // sichert dabei die Detektor-Aussage. Wer stattdessen Severity direkt
    // zuweist, macht OriginalSeverity fuer diesen Fund wertlos.
    procedure OverrideSeverity(ANew: TLeakSeverity);
    // Welche der drei Formen von fkMemoryLeak dieser Fund ist:
    //   never-freed            - gar kein Free (Detektor-Schwere lsError)
    //   freed-outside-finally  - Free vorhanden, aber neben dem finally
    //   return-value-not-freed - Aufrufer gibt den Rueckgabewert nicht frei
    // Im Fund selbst stehen diese Formen NUR in der Detektor-Schwere und
    // im MissingVar-Suffix - der Meldetext traegt bloss den
    // Variablennamen. Leere Zeichenkette fuer jede andere Fundart.
    function MemoryLeakVariant: string;
    // Variante eines Fundes fuer SARIF properties.variant: bei fkMemoryLeak
    // MemoryLeakVariant (mit Ableitungs-Fallback), bei jeder anderen Art
    // das vom Detektor gesetzte LeakVariant (heute nur die Projektdatei-
    // Familie SCA209/211/214-217, uProjectDesignerRefs). Leer = kein Feld.
    function FindingVariant: string;
    function FindingType: TFindingType;
    function TypeText: string;

    // ---- Phase-1 API-Komfort (additiv, 2026-06-26) -----------------------
    // Sprechende Aliase fuer die Legacy-Feldnamen, damit ein Fremd-Consumer
    // die Datengrenze ohne Quelltext-Studium versteht
    // (Konzept_EngineApiSchnittstelle.md, Luecken G4/G8). Bestehende Felder
    // bleiben unveraendert - rein additiv.
    //
    // 'Message' = die Befund-/Detailmeldung (Legacy-Feld 'MissingVar').
    property Message: string read MissingVar write MissingVar;
    // Die Meldung in der aktiven UI-Sprache - NUR fuer die ANZEIGE
    // (Nico-Entscheid 2026-11-05). MissingVar selbst bleibt englisch: es
    // geht in den Baseline-Fingerprint (Datei|Kind|Methode|Detail) und in
    // den SARIF-Hash (RuleID|Pfad|Zeile|Msg); eine Uebersetzung dort
    // machte jeden Fund je nach Oberflaechensprache zu einem anderen.
    // Uebersetzt werden die festen Meldungen, die ein Detektor mit
    // N_('...') als msgid markiert; jede andere Meldung (Format-Meldung
    // mit Bezeichnern, eigene Regel, unbekannter Satz) und jede Sprache
    // ohne Eintrag liefert MissingVar unveraendert (Identity von _()).
    // NICHT verwenden fuer SARIF, JSON, CSV, Sonar, Baseline, LSP, CLI
    // und Fingerprints - die sprechen das englische Original.
    function DisplayMessage: string;
    // 'LineInt' = LineNumber als Integer (das Legacy-Feld ist ein String).
    function LineInt: Integer;
    // Letzte Zeile des Bereichs, GEKLEMMT: nie kleiner als die Startzeile.
    // Faengt sowohl den Normalfall EndLine=0 (nicht gesetzt) als auch einen
    // Detektorfehler EndLine < LineInt ab. JEDER Konsument nimmt diese
    // Funktion, niemand rechnet selbst mit dem Rohfeld.
    function SpanEnd: Integer;
    // True wenn der Befund mehr als eine Zeile umfasst.
    function IsMultiLine: Boolean;
    // Anzahl der umfassten Zeilen (>= 1).
    function SpanLineCount: Integer;
    // Aufgeloeste SCAxxx-Regel-ID: das explizite RuleID-Feld falls gesetzt
    // (Custom-Rule), sonst der Catalog-Lookup ueber Kind. Damit muss der
    // Consumer nicht selbst TRuleCatalog.GetRuleCanonical(Kind).ID aufrufen.
    function ResolvedRuleId: string;

    // Convenience-Constructor: kapselt das 7-Zeilen-Boilerplate-Pattern
    // (Create + 5 Field-Sets + SetKind) das in 30+ Detector-Files
    // dupliziert war. Vorher:
    //   F := TLeakFinding.Create;
    //   F.FileName := FN; F.MethodName := M;
    //   F.LineNumber := IntToStr(L);
    //   F.MissingVar := Msg;
    //   F.SetKind(K);
    //   Results.Add(F);
    // Jetzt:
    //   Results.Add(TLeakFinding.New(FN, M, L, Msg, K));
    class function New(const AFileName, AMethodName: string; ALine: Integer;
      const AMissingVar: string; AKind: TFindingKind): TLeakFinding; overload; static;
    // Variante mit expliziter Confidence (z.B. fcLow fuer heuristische
    // Treffer in uLeakDetector2 / uDivByZero).
    class function New(const AFileName, AMethodName: string; ALine: Integer;
      const AMissingVar: string; AKind: TFindingKind;
      AConfidence: TFindingConfidence): TLeakFinding; overload; static;
    // Wie New, aber mit Positions- statt Zeilenangabe: loest AAtPos
    // ueber die LineFor-Tabelle auf (TDetectorUtils.LineForPos,
    // Fallback Zeile 1) und traegt KEINEN MethodName - exakt die
    // Emit-Form, die vor dem Voll-Review 2026-09-12 dreimal
    // zeichenidentisch in uPerfHotspots/uConcurrencyExt/
    // uRestHttpSecurity stand.
    class function NewAtPos(const AFileName: string;
      const ALineFor: TArray<Integer>; AAtPos: Integer;
      const AMissingVar: string; AKind: TFindingKind)
      : TLeakFinding; static;
  end;

implementation

// noinspection-file AvoidOut, CanBeClassMethod, CanBeStrictPrivate, ClassPerFile, GroupedDeclaration, LowercaseKeyword, MissingUnitHeader, PublicField, PublicMemberWithoutDoc, TooLongLine, UnsortedUses, UnusedPublicMember
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

uses
  // Nur fuer ResolvedRuleId (Kind -> SCAxxx). Bewusst in der IMPLEMENTATION,
  // damit das Interface uMethodd12 schlank bleibt und kein Interface-Zyklus
  // entsteht (uRuleCatalog nutzt uMethodd12 NICHT).
  uRuleCatalog,
  // Nur fuer NewAtPos (LineForPos). Ebenfalls implementation-seitig -
  // uDetectorUtils haengt interface-seitig an uAstNode, nicht an
  // dieser Unit; ein Interface-Zyklus entsteht nicht.
  uDetectorUtils;

{ TMethodInfo }

constructor TMethodInfo.Create;
begin
  inherited;
  Name := '';
  SourceBody := TStringList.Create;
  Variables := TStringList.Create;
  Variables.clear;
  SourceBody.clear;
end;

destructor TMethodInfo.Destroy;
begin
  freeAndNil(SourceBody);
  freeAndNil(Variables);
  inherited;
end;

procedure TMethodInfo.GetVarNamesByFilter(const myClazz: string;
  out vars: TStringList);
var
  temps: TStringList;
  line, inputString: string;

begin
  temps := TStringList.Create;
  try
    for line in Variables do
    begin
      if line.Contains(myClazz) then
      begin
        inputString := Trim(Copy(line, 1, Pos(':', line) - 1));
        temps.clear;
        temps.Delimiter     := ',';
        temps.DelimitedText := inputString;
        for var t := 0 to temps.Count - 1 do
          temps[t] := Trim(temps[t]);
        vars.AddStrings(temps);
      end;
    end;
  finally
    FreeAndNil(temps);
  end;
end;

procedure TMethodInfo.GetVarNamesByClasses(const classes: TStringList;
  out vars: TStringList);
var
  clazz: string;
begin
  for clazz in classes do
    GetVarNamesByFilter(clazz, vars);
end;

constructor TLeakFinding.Create;
begin
  inherited Create;
  Confidence := fcHigh; // sicherer Default - Detektoren senken bei Bedarf
end;

procedure TLeakFinding.CopyFrom(ASource: TLeakFinding);
// Vertrag siehe Deklaration: JEDES Feld, in Deklarationsreihenfolge.
begin
  FileName              := ASource.FileName;
  MethodName            := ASource.MethodName;
  LineNumber            := ASource.LineNumber;
  MissingVar            := ASource.MissingVar;
  Severity              := ASource.Severity;
  SavedDetectorSeverity := ASource.SavedDetectorSeverity;
  SeverityWasOverridden := ASource.SeverityWasOverridden;
  Kind                  := ASource.Kind;
  EndLine               := ASource.EndLine;
  Confidence            := ASource.Confidence;
  RuleID                := ASource.RuleID;
  RelatedLines          := ASource.RelatedLines;
  StructureChain        := ASource.StructureChain;
  LeakVariant           := ASource.LeakVariant;
  CustomFixHint         := ASource.CustomFixHint;
  FixArgs               := ASource.FixArgs;
end;

function TLeakFinding.Clone: TLeakFinding;
begin
  Result := TLeakFinding.Create;
  try
    Result.CopyFrom(Self);
  except
    Result.Free;
    raise;
  end;
end;

function TLeakFinding.WithFixCol(ACol: Integer): TLeakFinding;
begin
  FixArgs.Col := ACol;
  Result := Self;
end;

function TLeakFinding.WithFixArg(const AKey, AValue: string): TLeakFinding;
begin
  FixArgs.Put(AKey, AValue);
  Result := Self;
end;

procedure TLeakFinding.SetKind(K: TFindingKind);
// Setzt Kind + Severity + Confidence aus KIND_META / KindDefaultConfidence.
// Detektoren die einen anderen Confidence-Level brauchen, nutzen die
// SetKind(K, AConfidence)-Overload um Override + Default-Reihenfolge
// nicht zu verwechseln.
begin
  Kind       := K;
  Severity   := KindDefaultSeverity(K);
  Confidence := KindDefaultConfidence(K);
end;

procedure TLeakFinding.SetKind(K: TFindingKind;
  AConfidence: TFindingConfidence);
begin
  Kind       := K;
  Severity   := KindDefaultSeverity(K);
  Confidence := AConfidence;
end;

class function TLeakFinding.New(const AFileName, AMethodName: string;
  ALine: Integer; const AMissingVar: string;
  AKind: TFindingKind): TLeakFinding;
begin
  Result := TLeakFinding.Create;
  Result.FileName   := AFileName;
  Result.MethodName := AMethodName;
  Result.LineNumber := IntToStr(ALine);
  Result.MissingVar := AMissingVar;
  Result.SetKind(AKind);
end;

class function TLeakFinding.New(const AFileName, AMethodName: string;
  ALine: Integer; const AMissingVar: string; AKind: TFindingKind;
  AConfidence: TFindingConfidence): TLeakFinding;
begin
  Result := TLeakFinding.Create;
  Result.FileName   := AFileName;
  Result.MethodName := AMethodName;
  Result.LineNumber := IntToStr(ALine);
  Result.MissingVar := AMissingVar;
  Result.SetKind(AKind, AConfidence);
end;

class function TLeakFinding.NewAtPos(const AFileName: string;
  const ALineFor: TArray<Integer>; AAtPos: Integer;
  const AMissingVar: string; AKind: TFindingKind): TLeakFinding;
var
  LineNo : Integer;
begin
  LineNo := TDetectorUtils.LineForPos(ALineFor, AAtPos);
  if LineNo <= 0 then LineNo := 1;
  Result := New(AFileName, '', LineNo, AMissingVar, AKind);
end;

function TLeakFinding.FindingVariant: string;
begin
  if Kind = fkMemoryLeak then
    Result := MemoryLeakVariant
  else
    Result := LeakVariant;
end;

function TLeakFinding.MemoryLeakVariant: string;
// OriginalSeverity und nicht Severity - die Evidenz-Politik deckelt jeden
// fkMemoryLeak auf lsWarning, danach waere never-freed nicht mehr
// erkennbar (am Referenzkorpus: 568 von 568 Funden gedeckelt).
begin
  if Kind <> fkMemoryLeak then Exit('');
  // S4: der Detektor setzt die Variante seit dem Tier-Umbau
  // explizit - die Dekodierung unten bleibt als Fallback fuer
  // Funde, die das Feld nicht fuellen (uFieldLeak, Direktbau in
  // Tests). Sie kann proven-leak und das neue FOF-Error-Tier
  // nicht unterscheiden, der Fallback ist also nur historisch
  // korrekt.
  if LeakVariant <> '' then Exit(LeakVariant);
  if OriginalSeverity = lsError then
    Result := 'never-freed'
  else if Pos(LEAK_RETURN_VALUE_SUFFIX, MissingVar) > 0 then
    Result := 'return-value-not-freed'
  else
    Result := 'freed-outside-finally';
end;

procedure TLeakFinding.OverrideSeverity(ANew: TLeakSeverity);
// Mehrfachaufrufe halten die ERSTE Sicherung: Evidenz-Politik und
// PathOverrides koennen nacheinander greifen, aber die Aussage des
// Detektors gibt es nur einmal.
begin
  if not SeverityWasOverridden then
  begin
    SavedDetectorSeverity := Severity;
    SeverityWasOverridden := True;
  end;
  Severity := ANew;
end;

function TLeakFinding.OriginalSeverity: TLeakSeverity;
// Vertrag siehe Deklaration. Ohne Ueberschreibung ist Severity selbst
// die Detektor-Aussage - das deckt auch den Fall ab, dass die
// Evidenz-Politik ausgeschaltet ist ([Rules] EvidenceTiering=0).
begin
  if SeverityWasOverridden then
    Result := SavedDetectorSeverity
  else
    Result := Severity;
end;

function TLeakFinding.SeverityText: string;
// Liefert lokalisierten Severity-Text fuer UI-Anzeige (Grid, Hover-Overlay,
// Export). Source-Strings sind ENGLISCH (Konvention von uLocalization),
// uLocalization._() mappt bei aktiver DE-Sprache auf 'Fehler'/'Warnung'/etc.
// uAnalyserTypes.SeverityFromText akzeptiert beide Sprachen parallel,
// daher bleiben Sort + Grid-Filter intakt.
begin
  // FileReadError ist ein Sonderfall: kein Code-Befund sondern Parser-Fehler.
  if Kind = fkFileReadError then
    Exit(_('Read Error'));

  case Severity of
    lsError   : Result := _('Error');
    lsWarning : Result := _('Warning');
    lsHint    : Result := _('Hint');
  else
    Result := '';
  end;
end;

function TLeakFinding.FindingType: TFindingType;
// Delegiert an KIND_META in uSCAConsts (single source of truth fuer
// Kind -> Sonar-Type-Mapping). Vorher: case-Statement das gegen die
// Mappings in uExport/uClaudePrompt/uSuppression driften konnte.
begin
  Result := KindFindingType(Kind);
end;

function TLeakFinding.TypeText: string;
// SonarQube-typische Type-Bezeichnungen — Source-Strings englisch (etabliert),
// fuer DE-UI via _() uebersetzbar (default Pass-Through bleibt englisch
// solange kein DE-Mapping fuer 'Bug'/'Code Smell' im Dictionary steht).
begin
  case FindingType of
    ftBug             : Result := _('Bug');
    ftCodeSmell       : Result := _('Code Smell');
    ftVulnerability   : Result := _('Vulnerability');
    ftSecurityHotspot : Result := _('Security Hotspot');
    ftCodeDuplication : Result := _('Code Duplication');
    ftFileError       : Result := _('Read Error');
  else
    Result := '';
  end;
end;

function TLeakFinding.DisplayMessage: string;
// Ein Dictionary-Lookup wie bei TypeText (Hot-Path-tauglich: die Grids
// rufen das je sichtbarer Zelle). Der Schluessel ist der GANZE Meldetext -
// eine Format-Meldung mit Bezeichner trifft keine msgid und bleibt
// englisch, bis die Format-Meldungen eigene msgids bekommen.
// Nur SAETZE (mit Leerzeichen): viele Detektoren liefern als MissingVar
// einen blossen Bezeichner ('Count', 'Errors', 'Name'), und fuer solche
// Woerter gibt es Oberflaechen-msgids - ohne die Grenze zeigte die
// deutsche Oberflaeche 'Fehler' statt der Variablen 'Errors'.
begin
  if Pos(' ', MissingVar) = 0 then
    Exit(MissingVar);
  Result := _(MissingVar);
end;

function TLeakFinding.LineInt: Integer;
begin
  Result := StrToIntDef(LineNumber, 0);
end;

function TLeakFinding.SpanEnd: Integer;
// Einzige Stelle, an der das Rohfeld EndLine interpretiert wird. Klemmt
// nach unten auf die Startzeile - damit ist 0 (nicht gesetzt) und ein
// fehlerhaftes EndLine < LineInt derselbe, harmlose Fall: einzeilig.
var
  Start : Integer;
begin
  Start  := LineInt;
  Result := EndLine;
  if Result < Start then Result := Start;
end;

function TLeakFinding.IsMultiLine: Boolean;
begin
  Result := SpanEnd > LineInt;
end;

function TLeakFinding.SpanLineCount: Integer;
begin
  Result := SpanEnd - LineInt + 1;
  if Result < 1 then Result := 1;
end;

function TLeakFinding.ResolvedRuleId: string;
begin
  if RuleID <> '' then
    Result := RuleID                       // explizite Custom-Rule-ID gewinnt
  else
    // KANONISCH: die Rule-ID ist ein Token (SARIF, Baseline, Sonar) und
    // in keiner Sprache - Overlay-Texte haben hier nichts zu suchen.
    Result := TRuleCatalog.GetRuleCanonical(Kind).ID;
end;

end.
