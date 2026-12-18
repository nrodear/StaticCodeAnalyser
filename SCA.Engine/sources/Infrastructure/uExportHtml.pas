unit uExportHtml;

// Self-contained HTML-Code-Review-Report. Aus uExport ausgelagert weil
// die HTML-Generierung mit eingebettetem CSS + JavaScript der mit Abstand
// groesste Output-Format ist (Filter, Sort, Snippet-Toggle).
//
// Public API:
//   TExporterHtml.Run(...)          - schreibt die HTML-Datei
//   TExporterHtml.DefaultFileName(..) - liefert den Standard-Dateinamen
//
// Aufrufer rufen TExporterHtml DIREKT (CLI, Engine-Facade, GUI-Menu).
// Die frueheren Delegationen TExporter.ExportHtml /
// TExporter.DefaultHtmlFileName sind in AD2 (29.09.) entfallen: sie
// hatten keinen Aufrufer und verschluckten ABaseDir/AMaxRows.
//
// HTML-spezifische Helper: BuildCodeSnippet liegt privat in dieser
// Unit, HtmlEscape ist public (geteilt mit uDetectorInfoExport).
// Querschnittsfunktionen (KindToName, SameSourceFile, JsonEscape und
// der Stromschreiber SaveBuilderUtf8) kommen via uExport.
// SaveUtf8WithBom stand hier bis 08.09. in der Liste, wird von dieser
// Unit aber nirgends gerufen - der HTML-Report geht seit dem
// OOM-Umbau ueber den Builder.

interface

uses
  System.SysUtils, System.Classes, System.Math,
  System.Generics.Collections, System.Generics.Defaults,
  uSCAConsts, uMethodd12,
  // TRuleEditorHelp in der Signatur von EditorHelpListHtml. Seit
  // 2026-10-29 im Interface (vorher nur implementation); uRuleCatalog
  // selbst braucht im Interface nur uSCAConsts - kein Kreis.
  uRuleCatalog;

type
  // Editorhilfen einer Regel im Bericht (Nico 2026-10-29), je Art EINMAL
  // gebaut (TExporterHtml.EditorHelpHtmlJeArt) - wie HelpTokensJeArt im
  // SARIF-Export, nicht je Fund. Geteilt von beiden Fundberichten: dem
  // CLI-Bericht (diese Unit) und der Workbench-Seite
  // (uFindingsWorkbenchExport, nimmt nur Liste - ihr Verweis je Fund ist
  // das data-rid, das jede Fundzeile ohnehin traegt).
  TEditorHelpHtml = record
    // <ul class="eh-list" data-eh="..."> - '' fuer eine Regel ohne Hilfe.
    Liste   : string;
    // <div class="eh-ref" data-eh="..."></div> - der Verweis, den jede
    // Fundzeile des CLI-Berichts im Detail traegt; dessen openDrawer
    // haengt die Liste aus dem Regel-Report dort ein. '' ohne Liste.
    Verweis : string;
  end;
  THelpHtmlJeArt = array[TFindingKind] of TEditorHelpHtml;

  // AE (29.09.): der Zuschnitt EINES HTML-Berichts. Ersetzt die fuenf
  // Einzelparameter, zu denen TExporterHtml.Run ueber drei Chargen
  // gewachsen war (SCA013, zuletzt per noinspection begruendet).
  //
  // WARUM EIN RECORD MIT Initialize und nicht bloss Default-Parameter:
  // MaxRows hat die Voreinstellung -1, NICHT 0 - und 0 heisst
  // 'unbegrenzt'. Eine rohe Deklaration ('var O: THtmlReportOptions;')
  // laesst nicht-verwaltete Felder uninitialisiert (dieselbe Falle wie
  // bei TBaselineScope, s. uBaseline); MaxRows waere dann zufaellig 0
  // und der Bericht eines Korpuslaufs ein Gigabyte-Dokument. Initialize
  // legt deshalb den sicheren Ausgangszustand fest.
  THtmlReportOptions = record
  public
    // Einzeldatei-Bericht: nur Befunde dieser Datei, mit
    // Quellausschnitt. Leer = alle Befunde (Repo-Modus).
    SourceFile : string;
    // Wurzel fuer die ANZEIGE der Dateipfade. Leer = nur der
    // Basisdateiname (bisheriges Verhalten). Mit Wurzel steht der
    // Relativpfad im Report - sonst sind gleichnamige Units aus
    // verschiedenen Ordnern nicht unterscheidbar (Audit 2026-08-08:
    // zwei uSame.pas erschienen beide als 'uSame.pas', die Ordnernamen
    // kamen im ganzen Report nicht vor).
    BaseDir    : string;
    // Name des Regelprofils, mit dem gescannt wurde - er landet im
    // sca-meta-Block. LEER heisst 'kein Profil benannt' (weder --profile
    // noch [Rules] Profile). Was dann lief, haengt am Konfigurationsweg:
    // CLI, EXE und Plugin (INI-Modus) fahren 'default'
    // (TRepoSettings.EffectiveProfileName), nur der Direkt-Modus der
    // Engine-API ohne INI faehrt alle Detektoren.
    Profile    : string;
    // Obergrenze der in die Tabelle gerenderten Zeilen.
    //   -1 = Voreinstellung (HTML_MAX_ROWS_DEFAULT), 0 = unbegrenzt.
    // Ohne Grenze ist der Bericht eines grossen Korpus ein OOM: der
    // Umfang waechst linear mit der Fundzahl (gemessen 4,3 KB je Fund),
    // und niemand liest 560.000 Tabellenzeilen. Wird gekuerzt, sagt das
    // ein Banner im Bericht - stillschweigend zu kuerzen waere
    // schlimmer als der Absturz, weil der Leser die Luecke nicht sieht.
    MaxRows    : Integer;
    // Editorhilfen der Regeln zeigen (Nico 2026-10-29): je Fund im
    // Detail eine Zeile 'Editorhilfen: ...' und im Regel-Report eine
    // Spalte mit derselben Liste (TRuleMeta.EditorHelps - Id, Wirkung,
    // lesbarer Slug). Voreinstellung AN (Initialize); False laesst den
    // Bericht genau so, wie er vor dem Feld war. Abschaltbar per CLI
    // --html-no-editor-help; Engine-Facade (WriteHtml) nimmt die
    // Voreinstellung. Die Liste steht je Regel EINMAL im Bericht, je
    // Fund nur ein Verweis darauf (Bericht waechst nicht mit der
    // Fundzahl um die Liste).
    EditorHelp : Boolean;
    // noinspection AvoidOut
    // 'out' ist hier nicht gewaehlt, sondern vom Compiler vorgeschrieben
    // (Signatur von class operator Initialize) - dieselbe Lage wie bei
    // TBaselineScope; es ruft niemand auf.
    class operator Initialize(out Dest: THtmlReportOptions);
  end;

  TExporterHtml = class
  public
    // Schreibt den Bericht nach FileName. Zuschnitt s.
    // THtmlReportOptions - eine rohe Deklaration reicht, Initialize
    // setzt die Voreinstellungen.
    class procedure Run(Findings: TObjectList<TLeakFinding>;
      const FileName: string;
      const AOptions: THtmlReportOptions); static;
    class function DefaultFileName(const SourceFile: string;
      const TargetDir: string): string; static;
    // Schreibt den Inhalt eines TStringBuilder als UTF-8 mit BOM,
    // OHNE ihn vorher zu einem String und einer TStringList zu
    // verdoppeln. Fuer grosse Berichte ist das der Unterschied
    // zwischen 'laeuft' und 'out of memory'.
    //
    // Seit 08.09. reine Delegation - die Stueckelung samt Surrogat-
    // Behandlung steht seit der C-Charge 2026-09-19 in
    // TReportFileWriter.SaveBuilderUtf8 (Output, ATOMAR), weil CSV und
    // JSON denselben Weg gehen. Hier bleibt der Einstiegspunkt, weil
    // "mit BOM" fuer HTML eine Vertragsaussage ist und nicht bei jedem
    // Aufruf neu entschieden werden soll.
    //
    // Aufrufer: Run, der V2-Fundbericht (uFindingsWorkbenchExport) und
    // der Waechtertest der Stueckgrenze (uTestExportHtml).
    class procedure SaveBuilderUtf8WithBom(ABuilder: TStringBuilder;
      const FileName: string); static;
    // Public seit 2026-09-06: zweiter Konsument ist der Detector-Info-
    // Export (uDetectorInfoExport) - eine dritte Escape-Kopie neben
    // Json/Csv/JiraEscape in uExport waere die falsche Richtung.
    // VERTRAG: escapet & < > " ' und bildet #10 auf ein LITERALES
    // '<br>' ab (#13 wird verschluckt) - gedacht fuer ELEMENTINHALTE.
    // Wer in ein Attribut schreibt, muss Zeilenumbrueche vorher selbst
    // behandeln, sonst landen '<br>'-Tokens im Attributwert (genau das
    // fing das Chargen-Review 06.09. beim zweiten Konsumenten).
    class function HtmlEscape(const S: string): string; static;
    // Attributsichere Variante fuer MEHRZEILIGE Werte (data-copy der
    // Codekarten beider Workbench-Seiten): wie HtmlEscape, aber
    // Umbrueche als '&#10;' - der HTML-Parser stellt im dataset echte
    // LF her, waehrend das literale '<br>' des Element-Vertrags im
    // Attribut Datenmuell in der Zwischenablage waere (Chargen-Review
    // 07.09., MAJOR). Fuer EINZEILIGE Attributwerte genuegt HtmlEscape.
    class function HtmlAttrEscapeMultiline(const S: string): string;
      static;
    // Liefert ein HTML-Fragment (<div class="src-snippet">) mit
    // ContextSize Zeilen vor und nach AroundLine. Die Fund-Zeile ist
    // optisch hervorgehoben. Liefert leeren String wenn SourceLines
    // nil/leer oder AroundLine ungueltig.
    //
    // Aufrufer ist seit 09.09. wieder nur diese Unit: der Funde-Export
    // V2 schreibt seine Ausschnitte nicht mehr aus, sondern legt den
    // rohen Quelltext ab und baut das Geruest erst beim Oeffnen - das
    // spart ihm rund 765 Byte je Fund.
    //
    // TROTZDEM public und trotzdem ein GETEILTER VERTRAG: das Markup,
    // das V2 im Browser baut, ist Zeichen fuer Zeichen dieses hier, und
    // beide Seiten haengen am selben CSS. Wer die Klassen
    // src-line/src-line-active umbenennt oder den Aufbau aendert, fasst
    // baueAusschnitt in uFindingsWorkbenchExport mit an. Die Sichtbarkeit
    // haelt diese Kopplung sichtbar; privat wuerde sie vergessen.
    class function BuildCodeSnippet(SourceLines: TStringList;
      AroundLine, ContextSize: Integer): string; static;
    // Ein JSON-String MIT Anfuehrungszeichen, sicher fuer den Einbau in
    // ein <script>. Escapet zusaetzlich '<' zu \u003c: der Browser
    // beendet das Element beim ersten '</script>' im Textinhalt, ganz
    // unabhaengig von JSON-Syntax, und alles danach waere ausfuehrbares
    // Skript. JSON.parse macht daraus wieder '<' - der INHALT bleibt
    // unveraendert, nur seine Textform ist harmlos.
    //
    // PUBLIC seit 09.09.: zweiter Konsument ist der Funde-Export V2
    // (Regel-Zusatztabelle RSUCH). Dieselbe Ueberlegung wie bei
    // HtmlEscape - eine zweite Escape-Implementierung waere eine
    // zweite Stelle, an der diese Falle wieder aufgehen kann.
    class function JsonForScript(const S: string): string; static;
    // Laedt eine Quelldatei fuer die Ausschnitt-Anzeige: UTF-8 zuerst,
    // bei Dekodierfehler System-Default (ANSI); nil, wenn die Datei
    // fehlt oder in keiner der beiden Lesarten lesbar ist. Der
    // Aufrufer BESITZT das Ergebnis (beide Konsumenten legen es in
    // einen eigenen Cache, nil eingeschlossen - ein fehlgeschlagener
    // Zugriff soll nicht je Fund neu versucht werden).
    //
    // WARUM UTF-8 ZUERST: LoadFromFile ohne Encoding erkennt nur ein
    // BOM und faellt sonst auf die ANSI-Codepage zurueck - UTF-8 OHNE
    // BOM (der Normalfall in fremden Repos; das eigene brauchte am
    // 20.08. einen BOM-Fix fuer 743 Dateien) dekodiert dann STILL
    // falsch, und jedes 'ae'/'é' im Ausschnitt wird zu
    // Zwei-Zeichen-Muell. Falsch dekodiertes UTF-8 wirft dagegen, und
    // der Fallback greift.
    //
    // PUBLIC seit 10.09.: zweiter Konsument ist der Quell-Ausschnitt
    // des Workbench-Fundberichts. Der lud ohne Encoding und zeigte
    // fuer denselben Fund einen ANDEREN Ausschnitt als diese Seite
    // (Chargen-Review 10.09., Blocker) - dieselbe Ueberlegung wie bei
    // HtmlEscape: eine zweite Ladelogik ist eine zweite Stelle, an
    // der die Falle wieder aufgeht.
    class function LadeQuellzeilen(const APath: string): TStringList;
      static;
    // Editorhilfen (Nico 2026-10-29). Lesbarer Text eines Slugs: '-'
    // wird zum Leerzeichen, der erste Buchstabe gross - aus
    // 'free-in-try-finally-block' wird 'Free in try finally block'. Der
    // Slug ist der Kurzname des ENGLISCHEN Menuetexts von reDelphix; die
    // CLI linkt reDelphix nicht und kennt den Menuetext selbst nicht,
    // also bleibt es bei dieser Lesart (Gross-/Kleinschreibung von
    // Eigennamen wie 'ifdef' oder 'enotimplemented' geht dabei verloren -
    // die Id daneben fuehrt eindeutig zum Eintrag in docs/rules.md).
    class function EditorHelpSlugText(const ASlug: string): string; static;
    // Die Liste der Editorhilfen EINER Regel als Element-Fragment
    //   <ul class="eh-list" data-eh="SCA017"><li>...</li></ul>
    // je Eintrag Id, lesbarer Slug und die Wirkung als
    // <span class="eh-eff" data-i18n="eh-eff-<effect>">Text</span>. Der
    // Text kommt in der Sprache ALang aus TWorkbenchI18n (wtWirkung*,
    // EINE Quelle fuer beide Berichte): der CLI-Bericht baut 'de' (wie
    // all seine Vorgabetexte, sein Sprachumschalter ersetzt sie ueber
    // data-i18n), die Workbench-Seite ihre gebackene Sprache (dort ist
    // data-i18n ohne Wirkung). Eine Wirkung ausserhalb der vier Werte
    // (nur ueber eine verdriftete einkompilierte Tabelle denkbar) steht
    // roh und escapet da, ohne i18n-Schluessel. '' bei leerer Liste.
    // AKey ist der Verweisschluessel (Regel-Id), den die Fundzeilen des
    // CLI-Berichts in data-eh tragen.
    class function EditorHelpListHtml(const AKey: string;
      const AHelps: TArray<TRuleEditorHelp>;
      const ALang: string): string; static;
    // Liste und Verweis je Art (s. TEditorHelpHtml) aus
    // TRuleCatalog.GetRuleCanonical. Ohne AAn alles leer - dann schreibt
    // kein Bericht etwas, und er ist der von vor dem Feld.
    class function EditorHelpHtmlJeArt(AAn: Boolean;
      const ALang: string): THelpHtmlJeArt; static;
  private
    // Report-Zeitstempel. Ist die Umgebungsvariable SCA_REPORT_TIMESTAMP
    // gesetzt, wird deren Wert VERBATIM zurueckgegeben (deterministische
    // CI-Builds -> byte-stabile Diffs), sonst FormatDateTime(AFmt, Now)
    // mit INVARIANTEN FormatSettings - der Wert geht als generatedAt in
    // den JSON-Block und darf nicht am Zeittrenner des Bauservers
    // haengen.
    //
    // Das Verbatim gilt fuer den INHALT. Fuer den Dateinamen saeubert
    // DefaultFileName zusaetzlich die unter Windows verbotenen Zeichen -
    // ein ISO-Zeitstempel mit ':' erzeugte dort sonst einen alternativen
    // Datenstrom.
    class function ReportTimestamp(const AFmt: string): string; static;
  end;

implementation

// noinspection-file BeginEndRequired, ConcatToFormat, ConsecutiveSection, CyclomaticComplexity, DateFormatSettings, DeepNesting, GroupedDeclaration, MagicNumber, NestedTry, NilComparison, StringConcatInLoop, TooLongLine, UnsortedUses, UnusedLocalVar, UnusedParameter, UnusedPublicMember
// HTML-Export baut HTML-Fragmente pro Finding via String-Concat - typische
// Findings-Liste ist klein (~100-500 Eintraege), kein Perf-Hot-Path.

uses
  System.IOUtils,          // TPath (Relativpfad-Anzeige, HtmlDisplayPath)
  uExport, uReportFileWriter, uFixHint, uBaseline,
  uDetectorUtils,          // SortTextPortable - Dateiliste plattformfest
  uLocalization,           // CurrentLanguage - Regeltexte folgen der App-Sprache
  uWorkbenchStyle,         // geteilter CSS-Kern beider HTML-Exporte (07.09.)
  uWorkbenchI18n;          // Texte der Editorhilfen (wtEditorhilfen, wtWirkung*)

const
  // Die vier Werte von editorHelps[].effect (Schema-enum; in uRuleCatalog
  // KNOWN_HELP_EFFECTS, dort implementation-privat) und ihr Text in
  // TWorkbenchI18n - EINE Zuordnung fuer die Liste (EditorHelpListHtml)
  // und das I18N-Woerterbuch des CLI-Berichts (EditorHelpI18nZeilen).
  HILFE_WIRKUNG : array[0..3] of string = ('same', 'changes', 'depends',
    'template');
  HILFE_WIRKUNG_TEXT : array[0..3] of TWbText = (wtWirkungSame,
    wtWirkungChanges, wtWirkungDepends, wtWirkungTemplate);

type
  // Per-Datei-Aggregat fuer das Top-Dateien-Risiko-Ranking (#11).
  TFileAgg = record
    Err, Warn, Hint: Integer;
  end;

  // Aggregierter Regel-Report (2026-08-26): eine Zeile JE REGEL statt der
  // Einzelfunde - auf dem Referenzkorpus stehen 800k Funde 144 Regeln
  // gegenueber, und die Frage "was meldet dieser Scan eigentlich" ist auf
  // Regel-Ebene in Sekunden beantwortet, in der Fundtabelle nie.
  // BEWUSST OHNE Datei-Menge je Regel: dafuer braeuchte es ein Set pro
  // Regel ueber alle Funde - der HTML-Export hat eine OOM-Historie
  // (8,4 GB auf dem Korpus, Fix 2026-08-21), und der Speicher dieses
  // Blocks bleibt so konstant bei 144 Records statt mit der Fundzahl zu
  // wachsen.
  TRuleAgg = record
    N, Err, Warn, Hint: Integer;
    CHigh, CMed, CLow : Integer;
  end;

class function TExporterHtml.DefaultFileName(const SourceFile: string;
  const TargetDir: string): string;

  // Alles, was Windows im Dateinamen verbietet, wird zu '-'.
  //
  // WARUM HIER UND NICHT IN ReportTimestamp: im INHALT des Reports muss
  // der gepinnte Wert verbatim erscheinen, sonst taugt er nicht als
  // Determinismus-Anker. Nur der DATEINAME hat zusaetzliche Regeln.
  //
  // Der praktische Fall ist der Doppelpunkt aus einem ISO-Zeitstempel:
  // SCA_REPORT_TIMESTAMP=2026-09-08T14:30:00Z landete bis 08.09.
  // VERBATIM im Namen, und alles ab dem ':' interpretiert Windows als
  // alternativen Datenstrom. Der Report war damit nicht falsch benannt,
  // sondern schlicht nicht mehr auffindbar (Modul-Codereview 08.09.).
  function DateinamenTauglich(const S: string): string;
  var
    i : Integer;
  begin
    Result := S;
    for i := 1 to Length(Result) do
      if CharInSet(Result[i], ['<', '>', ':', '"', '/', '\', '|', '?', '*'])
         or (Ord(Result[i]) < 32) then
        Result[i] := '-';
  end;

var
  Base, DateStr: string;
begin
  if SourceFile = '' then
    Base := 'analyse'
  else
    // Auch der Basisname geht durch den Sanitizer, nicht nur der
    // Zeitstempel: ExtractFileName schneidet unter Windows nur an '\'
    // und ':' ab, ein uebergebenes 'src/uFoo.pas' behaelt seinen
    // Vorwaerts-Schraegstrich - und der stuende dann MITTEN im
    // Dateinamen. Heute erreicht kein Produktionsaufrufer das (die
    // Engine liefert Backslash-Pfade, uExportMenu uebergibt ''), aber
    // die Methode ist public und ein Test uebergibt sehr wohl einen
    // Pfad (Chargen-Review 08.09.).
    Base := DateinamenTauglich(
              ChangeFileExt(ExtractFileName(SourceFile), ''));
  DateStr := DateinamenTauglich(ReportTimestamp('yyyy-mm-dd'));
  if TargetDir <> '' then
    Result := IncludeTrailingPathDelimiter(TargetDir) +
              Base + '_codereview_' + DateStr + '.html'
  else
    Result := Base + '_codereview_' + DateStr + '.html';
end;

class function TExporterHtml.JsonForScript(const S: string): string;
// JSON-Escaping PLUS Schutz gegen den Abbruch des umgebenden
// <script type="application/json">-Blocks.
//
// TExporter.JsonEscape ist RFC-8259-korrekt, escaped aber '<' nicht - und
// muss das auch nicht: in einer .json-DATEI ist '<' harmlos. In einem
// EINGEBETTETEN script-Block ist es das nicht. Der Browser beendet das
// Element beim ersten '</script>' im Textinhalt, ganz unabhaengig von
// JSON-Syntax; alles danach ist ausfuehrbares Skript.
//
// Erreichbar ueber SCA_REPORT_TIMESTAMP: der Wert kommt ungeprueft aus der
// Umgebung (s. ResolveWhen) und landet als 'generatedAt' hier. Ein
// CI-Job, der die Variable aus Fremddaten speist, waere ein Einfallstor -
// in einem Produkt, dessen Zweck Privatsphaere ist, der schwerste
// denkbare Fehler dieser Art.
//
// '\u003c' ist gueltiges JSON und wird von JSON.parse wieder zu '<' -
// der INHALT bleibt unveraendert, nur seine Textform ist harmlos.
begin
  Result := StringReplace(TExporter.JsonEscape(S), '<', '\u003c',
                          [rfReplaceAll]);
end;

class function TExporterHtml.LadeQuellzeilen(const APath: string): TStringList;
// Vertrag und Begruendung an der Deklaration. Gehoben aus dem
// SourceCache-Lader dieser Unit (10.09.), wortgleiche Semantik.
begin
  Result := nil;
  if (APath = '') or not FileExists(APath) then Exit;
  Result := TStringList.Create;
  try
    Result.LoadFromFile(APath, TEncoding.UTF8);
  except
    // UTF-8 fehlgeschlagen - mit System-Default (ANSI) versuchen.
    // NACKTES except mit Absicht: hier ist jeder Fehler dieselbe
    // Aussage ("diese Lesart liefert nichts"), und der zweite Versuch
    // bzw. das nil ist die Antwort - ein fehlender Ausschnitt darf
    // keinen Export scheitern lassen.
    Result.Clear;
    try
      Result.LoadFromFile(APath);
    except
      FreeAndNil(Result);
    end;
  end;
end;

class function TExporterHtml.HtmlEscape(const S: string): string;
// HTML-Escaping mit Robustheit gegen Steuerzeichen und Lone-Surrogates:
//   - &, <, >, ", ' (apos auch escapen, sonst gefaehrlich in attribute-Kontext)
//   - Newline -> <br>, CR ueberspringen
//   - Tab beibehalten
//   - andere Steuerzeichen (U+0000..U+001F, U+007F) als &#xx;-NCR
//   - lone surrogates ersetzen durch U+FFFD (REPLACEMENT CHARACTER)
var
  i  : Integer;
  Ch : Char;
  SB : TStringBuilder;
begin
  SB := TStringBuilder.Create;
  try
    i := 1;
    while i <= Length(S) do
    begin
      Ch := S[i];
      case Ch of
        '&'  : SB.Append('&amp;');
        '<'  : SB.Append('&lt;');
        '>'  : SB.Append('&gt;');
        '"'  : SB.Append('&quot;');
        '''' : SB.Append('&#39;');
        #9   : SB.Append(#9); // Tab beibehalten
        #10  : SB.Append('<br>');
        #13  : ;              // CR ueberspringen
      else
        if (Ord(Ch) < 32) or (Ord(Ch) = 127) then
          SB.Append(Format('&#%d;', [Ord(Ch)]))
        else if (Ord(Ch) >= $D800) and (Ord(Ch) <= $DBFF)
                and (i < Length(S))
                and (Ord(S[i + 1]) >= $DC00) and (Ord(S[i + 1]) <= $DFFF) then
        begin
          // Gueltiges Surrogate-Pair - beide unveraendert ausgeben
          SB.Append(Ch);
          SB.Append(S[i + 1]);
          Inc(i, 2);
          Continue;
        end
        else if (Ord(Ch) >= $D800) and (Ord(Ch) <= $DFFF) then
          SB.Append(#$FFFD) // Lone Surrogate -> Replacement
        else
          SB.Append(Ch);
      end;
      Inc(i);
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

class function TExporterHtml.HtmlAttrEscapeMultiline(
  const S: string): string;
// Nachbearbeitung des HtmlEscape-Ergebnisses statt eigener Escape-
// Kette: ein '<br>' im OUTPUT kann nur vom #10-Mapping stammen -
// echte '<' sind dort bereits '&lt;' -, der Replace ist also
// kollisionsfrei (Vertrag s. Deklaration).
begin
  Result := StringReplace(HtmlEscape(S), '<br>', '&#10;',
    [rfReplaceAll]);
end;

class function TExporterHtml.BuildCodeSnippet(SourceLines: TStringList;
  AroundLine, ContextSize: Integer): string;
var
  SB                 : TStringBuilder;
  i, FromIdx, ToIdx  : Integer;
  CssClass           : string;
  IsActive           : Boolean;
begin
  Result := '';
  if (SourceLines = nil) or (SourceLines.Count = 0) then Exit;
  if AroundLine <= 0 then Exit;

  // 0-basierter Index in der StringList
  FromIdx := AroundLine - 1 - ContextSize;
  ToIdx   := AroundLine - 1 + ContextSize;
  if FromIdx < 0 then FromIdx := 0;
  if ToIdx > SourceLines.Count - 1 then ToIdx := SourceLines.Count - 1;
  if FromIdx > ToIdx then Exit;

  SB := TStringBuilder.Create;
  try
    SB.Append('<div class="src-snippet">');
    for i := FromIdx to ToIdx do
    begin
      IsActive := (i + 1) = AroundLine;
      if IsActive then
        CssClass := 'src-line src-line-active'
      else
        CssClass := 'src-line';
      SB.Append('<div class="' + CssClass + '">');
      SB.Append('<span class="src-line-num">');
      SB.Append(Format('%4d', [i + 1]));
      SB.Append('</span>');
      SB.Append(' <span class="src-line-bar">');
      if IsActive then
        SB.Append('&#9658;') // ASCII Pfeil rechts
      else
        SB.Append('&nbsp;');
      SB.Append('</span> ');
      SB.Append(HtmlEscape(SourceLines[i]));
      SB.Append('</div>');
    end;
    SB.Append('</div>');
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

class function TExporterHtml.ReportTimestamp(const AFmt: string): string;
var
  Env : string;
begin
  // GetEnvironmentVariable liefert '' wenn die Variable nicht existiert.
  Env := GetEnvironmentVariable('SCA_REPORT_TIMESTAMP');
  if Env <> '' then
    Exit(Env);

  // INVARIANT, nicht Systemgebietsschema: FormatDateTime ersetzt das ':'
  // im Muster durch den TimeSeparator des Systems. Auf einer Maschine,
  // die '.' als Zeittrenner fuehrt, wurde aus '2026-09-08 14:30' still
  // '2026-09-08 14.30' - und der Wert geht als generatedAt in den
  // JSON-Block, ist also ausdruecklich als maschinenlesbar deklariert.
  // Der Report haette sich je nach Regionaleinstellung des Bauservers
  // anders geparst (Modul-Codereview 08.09.).
  //
  // Auf deutschen und englischen Systemen aendert das nichts - dort ist
  // der Trenner ohnehin ':'.
  Result := FormatDateTime(AFmt, Now, TFormatSettings.Invariant);
end;

function HtmlDisplayPath(const AFileName, ABaseDir: string): string;
// Anzeigepfad einer Fundstelle: relativ zur Wurzel (Forward Slashes,
// wie in SARIF und Sonar), sonst der blosse Dateiname. Liegt die Datei
// nicht unterhalb der Wurzel, faellt es ebenfalls auf den Dateinamen
// zurueck - ein absoluter Pfad im Report brauchte niemand.
var
  Base, Full : string;
begin
  Result := ExtractFileName(AFileName);
  if (ABaseDir = '') or (AFileName = '') then Exit;
  Base := IncludeTrailingPathDelimiter(TPath.GetFullPath(ABaseDir));
  Full := TPath.GetFullPath(AFileName);
  if SameText(Copy(Full, 1, Length(Base)), Base) then
    Result := StringReplace(Copy(Full, Length(Base) + 1, MaxInt),
                            '\', '/', [rfReplaceAll]);
end;

class procedure TExporterHtml.SaveBuilderUtf8WithBom(
  ABuilder: TStringBuilder; const FileName: string);
// Reine Delegation seit 08.09.: die stueckweise Kodierung samt der
// Surrogat-Behandlung steht seit der C-Charge 2026-09-19 in
// TReportFileWriter.SaveBuilderUtf8 (Output, ATOMAR), weil CSV und
// JSON sie genauso brauchen (urspruenglich Modul-Codereview, MAJOR
// zum OOM-Muster). Begruendung dort an der Deklaration.
//
// Der Einstiegspunkt bleibt bestehen, weil ihn ausser dem HTML-Report
// auch der V2-Fundbericht und uTestExportHtml rufen - und weil "mit
// BOM" fuer HTML eine Vertragsaussage ist, keine Option.
begin
  TReportFileWriter.SaveBuilderUtf8(ABuilder, FileName, True);
end;

class operator THtmlReportOptions.Initialize(out Dest: THtmlReportOptions);
// Sicherer Ausgangszustand. MaxRows MUSS hier gesetzt werden: -1 ist
// die Voreinstellung, 0 hiesse 'unbegrenzt' - ein uninitialisiertes Feld
// waere also nicht bloss falsch, sondern genau die teure Richtung
// (Gigabyte-Bericht bei einem Korpuslauf). Die Strings sind verwaltet
// und ohnehin leer; sie stehen der Vollstaendigkeit halber hier.
begin
  Dest.SourceFile := '';
  Dest.BaseDir    := '';
  Dest.Profile    := '';
  Dest.MaxRows    := -1;
  // Voreinstellung AN (Nico 2026-10-29): CLI ohne Schalter und die
  // Engine-Facade zeigen die Editorhilfen; aus nur ausdruecklich.
  Dest.EditorHelp := True;
end;

class function TExporterHtml.EditorHelpSlugText(const ASlug: string): string;
// Vertrag an der Deklaration.
begin
  Result := StringReplace(Trim(ASlug), '-', ' ', [rfReplaceAll]);
  if Result <> '' then
    Result := UpperCase(Copy(Result, 1, 1)) + Copy(Result, 2, MaxInt);
end;

class function TExporterHtml.EditorHelpListHtml(const AKey: string;
  const AHelps: TArray<TRuleEditorHelp>; const ALang: string): string;
// Vertrag an der Deklaration. Escaping: Id, Slug und Wirkung kommen aus
// rules/sca-rules.json (eine Datei, die der Nutzer tauschen kann) -
// Elementinhalt also ueber HtmlEscape, der Attributwert data-eh ueber
// HtmlAttrEscapeMultiline (Element-Vertrag reicht im Attribut nicht,
// s. HtmlEscape). Die Fundzeilen escapen ihren Verweis genauso, damit
// der Abgleich im Skript Zeichen fuer Zeichen derselbe Wert ist. Der
// Wirkungstext aus TWorkbenchI18n.T traegt HTML-Entities und geht wie
// alle Texte der Tabelle direkt ins Markup.
var
  SB   : TStringBuilder;
  i, w : Integer;
  Idx  : Integer;
begin
  Result := '';
  if Length(AHelps) = 0 then Exit;
  SB := TStringBuilder.Create;
  try
    SB.Append('<ul class="eh-list" data-eh="');
    SB.Append(HtmlAttrEscapeMultiline(AKey));
    SB.Append('">');
    for i := 0 to High(AHelps) do
    begin
      SB.Append('<li><span class="eh-id">');
      SB.Append(HtmlEscape(AHelps[i].Id));
      SB.Append('</span> ');
      SB.Append(HtmlEscape(EditorHelpSlugText(AHelps[i].Slug)));
      SB.Append(' (');
      Idx := -1;
      for w := Low(HILFE_WIRKUNG) to High(HILFE_WIRKUNG) do
        if AHelps[i].Effect = HILFE_WIRKUNG[w] then
        begin
          Idx := w;
          Break;
        end;
      if Idx >= 0 then
      begin
        // Der Schluessel ist ein Wert der festen Liste - kein Escaping.
        SB.Append('<span class="eh-eff" data-i18n="eh-eff-');
        SB.Append(HILFE_WIRKUNG[Idx]);
        SB.Append('">');
        SB.Append(TWorkbenchI18n.T(HILFE_WIRKUNG_TEXT[Idx], ALang));
        SB.Append('</span>');
      end
      else
      begin
        SB.Append('<span class="eh-eff">');
        SB.Append(HtmlEscape(AHelps[i].Effect));
        SB.Append('</span>');
      end;
      SB.Append(')</li>');
    end;
    SB.Append('</ul>');
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

class function TExporterHtml.EditorHelpHtmlJeArt(AAn: Boolean;
  const ALang: string): THelpHtmlJeArt;
// Vertrag an der Deklaration.
var
  K    : TFindingKind;
  Meta : TRuleMeta;
begin
  Result := Default(THelpHtmlJeArt);
  if not AAn then Exit;
  for K := Low(TFindingKind) to High(TFindingKind) do
  begin
    Meta := TRuleCatalog.GetRuleCanonical(K);
    Result[K].Liste := EditorHelpListHtml(Meta.ID, Meta.EditorHelps, ALang);
    if Result[K].Liste <> '' then
      Result[K].Verweis := '<div class="eh-ref" data-eh="' +
        HtmlAttrEscapeMultiline(Meta.ID) + '"></div>';
  end;
end;

function ReportLangOf(const AAppLang: string): string;
// Vorgabesprache der Beschriftung im CLI-Report (i18n-Luecken
// 2026-11-03, C12). Die Regeltexte backt der Report in der Sprache der
// erzeugenden Anwendung (TRuleCatalog.GetRule(K, CurrentLanguage)); die
// Labels muessen dieselbe Sprache vorgeben, sonst stehen deutsche Labels
// ueber englischen Regeltexten - genau das passierte, als der Report die
// Browsersprache nahm (und jede andere als en/fr auf "de" fiel, auch
// unter der CLI, die nie eine Sprache setzt und damit englisch backt).
// Die Browsersprache entfaellt GANZ: auch eine unterstuetzte waere nur
// dann richtig, wenn sie zufaellig der Erzeugungssprache gleicht - dann
// liefert diese Regel dasselbe Ergebnis. Eine Sprache ohne I18N-Block
// (z.B. eine externe es.po) faellt auf "en", wie GetRule und
// TWorkbenchI18n auch.
begin
  Result := NormalizeLangCode(AAppLang);
  if not TWorkbenchI18n.IstBekannt(Result) then
    Result := 'en';
end;

function BerichtI18nZeilen(const ALang: string): string;
// Schluessel fuer Texte, die bis 2026-11-03 NUR deutsch im DOM standen und
// in jeder Sprache deutsch blieben (i18n-Luecken, Nachtrag zu C13):
// Tooltips/aria-labels der Kopfknoepfe (Theme, Baseline speichern/laden),
// die Quick-Wins-Option, der QF-Tooltip, Ueberschrift und Zaehler der
// Quick-Wins in der Sprint-Liste, die aria-labels des Drawers (der Donut
// nutzt chart-sev-title mit). Je Schluessel eine Zeile mit Komma, wie EditorHelpI18nZeilen.
// Werte sind JS-String-Inhalt: Umlaute/Akzente als \uXXXX, KEINE
// HTML-Entities in title-/aria-Werten - applyLanguage streicht dort jede
// Entity (sonst stuende '&uuml;' als Luecke im Tooltip). Theme und
// Drawer kommen aus TWorkbenchI18n: dieselben Woerter wie auf den
// Workbench-Seiten, EINE Quelle.
const
  KEYS : array[0..7] of string = (
    'btn-base-save', 'ttl-base-save', 'btn-base-load', 'ttl-base-load',
    'opt-qf', 'ttl-qf', 'sprint-qf-hdr', 'sprint-occ');
  // 0 = de, 1 = en, 2 = fr (Reihenfolge wie TWorkbenchI18n).
  TEXTE : array[0..7] of array[0..2] of string = (
    ('&#128190; Baseline speichern', '&#128190; Save baseline',
     '&#128190; Enregistrer la r\u00e9f\u00e9rence'),
    ('Aktuelle Funde als Baseline-JSON speichern (Download)',
     'Save the current findings as baseline JSON (download)',
     'Enregistrer les r\u00e9sultats actuels comme r\u00e9f\u00e9rence JSON (t\u00e9l\u00e9chargement)'),
    ('&#128193; Baseline laden', '&#128193; Load baseline',
     '&#128193; Charger une r\u00e9f\u00e9rence'),
    ('Baseline-JSON laden und Funde als neu/bestehend/behoben markieren',
     'Load a baseline JSON and mark findings as new/existing/fixed',
     'Charger une r\u00e9f\u00e9rence JSON et marquer les r\u00e9sultats comme nouveaux/existants/corrig\u00e9s'),
    ('Quick-Wins (Quick-Fix verf\u00fcgbar)', 'Quick wins (quick-fix available)',
     'Quick-Wins (Quick-Fix disponible)'),
    ('Quick-Fix verf\u00fcgbar (Gl\u00fchbirne / Ctrl+Alt+F im IDE-Plugin mit reDelphix)',
     'Quick-fix available (light bulb / Ctrl+Alt+F in the IDE plugin with reDelphix)',
     'Quick-Fix disponible (ampoule / Ctrl+Alt+F dans le plugin IDE avec reDelphix)'),
    ('Quick-Wins (Quick-Fix: Gl\u00fchbirne / Ctrl+Alt+F im IDE-Plugin)',
     'Quick wins (quick-fix: light bulb / Ctrl+Alt+F in the IDE plugin)',
     'Quick-Wins (Quick-Fix : ampoule / Ctrl+Alt+F dans le plugin IDE)'),
    ('{0} Vorkommen', '{0} occurrences', '{0} occurrences'));
var
  SB : TStringBuilder;
  i  : Integer;
  L  : Integer;
begin
  if SameText(ALang, 'de') then
    L := 0
  else if SameText(ALang, 'fr') then
    L := 2
  else
    L := 1;
  SB := TStringBuilder.Create;
  try
    for i := Low(KEYS) to High(KEYS) do
      SB.AppendLine('        "' + KEYS[i] + '": "' + TEXTE[i][L] + '",');
    SB.AppendLine('        "btn-theme": "&#9681; '
      + TWorkbenchI18n.TJs(wtThema, ALang) + '",');
    SB.AppendLine('        "ttl-theme": "'
      + TWorkbenchI18n.TJs(wtThemaWechseln, ALang) + '",');
    SB.AppendLine('        "aria-theme": "'
      + TWorkbenchI18n.TJs(wtThema, ALang) + '",');
    SB.AppendLine('        "aria-drawer": "'
      + TWorkbenchI18n.TJs(wtDrawerAriaFunde, ALang) + '",');
    SB.AppendLine('        "aria-drawer-close": "'
      + TWorkbenchI18n.TJs(wtDrawerSchliessen, ALang) + '",');
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function EditorHelpI18nZeilen(const ALang: string): string;
// Die sechs Schluessel der Editorhilfen im I18N-Woerterbuch des
// CLI-Berichts, je eine Zeile mit Komma (es folgen weitere Eintraege).
// Werte aus TWorkbenchI18n.TJs: Entities werden \uXXXX - der Wert wird
// sowohl per innerHTML (applyLanguage) als auch per textContent
// (fillEditorHelps) gesetzt, und textContent kennt keine Entities.
var
  SB : TStringBuilder;
  w  : Integer;
begin
  SB := TStringBuilder.Create;
  try
    SB.AppendLine('        "rr-eh": "'
      + TWorkbenchI18n.TJs(wtEditorhilfen, ALang) + '",');
    SB.AppendLine('        "hint-eh": "'
      + TWorkbenchI18n.TJs(wtEditorhilfen, ALang) + '",');
    for w := Low(HILFE_WIRKUNG) to High(HILFE_WIRKUNG) do
      SB.AppendLine('        "eh-eff-' + HILFE_WIRKUNG[w] + '": "'
        + TWorkbenchI18n.TJs(HILFE_WIRKUNG_TEXT[w], ALang) + '",');
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

// Die Regeln, fuer die ein IDE-Modul eine Editorhilfe hat (Katalogfeld
// editorHelp, Beschluss 2026-10-10) - einmal je Bericht, nicht je Fundzeile.
// Bis 2026-10-10 fragte der Bericht uQuickFix (vier Regeln, nur Ctrl+Alt+F).
function EditorHelpKinds: TFindingKinds;
var
  K : TFindingKind;
begin
  Result := [];
  for K := Low(TFindingKind) to High(TFindingKind) do
    if TRuleCatalog.GetRuleCanonical(K).EditorHelp then
      Include(Result, K);
end;

class procedure TExporterHtml.Run(Findings: TObjectList<TLeakFinding>;
  const FileName: string; const AOptions: THtmlReportOptions);
const
  SNIPPET_CONTEXT = 3;  // Zeilen vor und nach der Befund-Zeile
  TOP_DETECTORS_N = 10; // Anzahl Eintraege in der Top-Liste und im "Top10"-Filter
  TOP_FILES_N     = 10; // Anzahl Eintraege im Top-Dateien-Risiko-Ranking (#11)
  TOOL_NAME       = 'StaticCodeAnalyser'; // Audit-Header + JSON-Meta (#10)
  // Health-Score (#5): gewichteter Score + Ampel. Dokumentierte Schwellen:
  //   Score = Err*100 + Warn*10 + Hint*1
  //   gruen  : Score <=  49  (keine Fehler, hoechstens ein paar Warnungen)
  //   gelb   : Score 50..499 (mind. 1 Fehler oder viele Warnungen)
  //   rot    : Score >= 500  (>= 5 Fehler-Aequivalente)
  // Voreingestellte Obergrenze der Tabellenzeilen (T1). 20.000 Zeilen
  // sind rund 55 MB HTML - gross, aber von Browsern beherrschbar.
  HTML_MAX_ROWS_DEFAULT = 20000;
  HEALTH_W_ERR      = 100;
  HEALTH_W_WARN     = 10;
  HEALTH_W_HINT     = 1;
  HEALTH_GREEN_MAX  = 49;
  HEALTH_YELLOW_MAX = 499;
var
  // AE: Aliase auf AOptions. Der Rumpf ist ueber 3.000 Zeilen lang und
  // liest diese Werte an rund zwanzig Stellen - ihn dafuer flaechig
  // umzuschreiben waere reines Regressionsrisiko ohne Gegenwert. Die
  // drei Zuweisungen unten sind die ganze Anbindung.
  SourceFile : string;
  ABaseDir   : string;
  AProfile   : string;
  SB        : TStringBuilder;
  F         : TLeakFinding;
  // T1: Zeilenbudget. RowsDropped steht VOR der Tabelle fest, damit
  // der Banner oberhalb stehen kann - nTotal zaehlt bereits genau die
  // Funde, die die Tabelle betreffen (SourceFile-Filter inklusive).
  MaxRows     : Integer;
  RowsEmitted : Integer;
  RowsDropped : Integer;
  Files     : TStringList;
  // Bitmask je Datei: 1=Error, 2=Warning, 4=Hint. Gefuettert in der ersten
  // Schleife unten, ausgewertet beim <option data-sev="...">-Emit, sodass
  // der JS-Severity-Filter passende Files im Dropdown verstecken kann.
  FilesSev  : TDictionary<string, Cardinal>;
  // Abgeleiteter Dark-Block fuer prefers-color-scheme, s. #9d weiter unten.
  DarkAuto  : TStringList;
  SevMask   : Cardinal;
  DataSev   : string;
  SourceCache : TObjectDictionary<string, TStringList>;
  SevCl     : string;
  Title     : string;
  fnDisp    : string;
  nTotal, nErr, nWarn, nHint: Integer;
  // Per-Detektor-Counter. Wird in der ersten Schleife gefuettert,
  // danach absteigend nach Count sortiert fuer die Top-N-Liste +
  // den Top10-Filter im HTML-Export.
  KindCount : TDictionary<TFindingKind, Integer>;
  KindPairs : TList<TPair<TFindingKind, Integer>>;
  KindEntry : TPair<TFindingKind, Integer>;
  CurKindCnt : Integer;
  // Aggregierter Regel-Report (2026-08-26): je Regel Severity- und
  // Konfidenz-Aufteilung. Wird in derselben ersten Schleife gefuellt
  // (kein zweiter Durchlauf ueber die Fundliste) und in der Reihenfolge
  // von KindPairs gerendert - also ohne eigene Sortierung.
  RuleAgg  : TDictionary<TFindingKind, TRuleAgg>;
  CurAgg   : TRuleAgg;
  Top10Set  : TStringList;  // KindName -> in Top10
  i         : Integer;
  // Per-Datei-Aggregat (err/warn/hint) fuer das Risiko-Ranking (#11) und den
  // Health-Score (#5). FileRank = daraus abgeleitete, nach Score absteigend
  // sortierte Liste (Determinismus: stabiler Tiebreak ueber den Dateinamen).
  FileAgg   : TDictionary<string, TFileAgg>;
  FileRank  : TList<TPair<string, Integer>>;
  Agg       : TFileAgg;
  // Health-Score (#5) + deterministischer Report-Zeitstempel (#2/#10).
  WhenStr     : string;
  HealthScore : Integer;
  HealthLevel : string;   // 'green' / 'yellow' / 'red'
  TopCat      : string;   // Kind-Name des staerksten Detektors (Schwerpunkt)
  HelpKinds   : TFindingKinds;   // Regeln mit Editorhilfe (QF-Badge)
  // Liste + Verweis der Editorhilfen je Art (leer ohne
  // AOptions.EditorHelp, s. EditorHelpHtmlJeArt).
  HelpHtml    : THelpHtmlJeArt;

  function GetSourceLines(const APath: string): TStringList;
  // Liest die Datei genau einmal, cached die Zeilen.
  // Liefert nil wenn die Datei nicht (mehr) existiert oder nicht
  // lesbar ist. Die LADE-Logik (UTF-8 zuerst, ANSI-Fallback) liegt
  // seit 10.09. im geteilten LadeQuellzeilen - der Workbench-Bericht
  // laedt jetzt identisch, derselbe Fund zeigt in beiden Berichten
  // denselben Ausschnitt.
  begin
    if APath = '' then Exit(nil);
    if SourceCache.TryGetValue(APath, Result) then Exit;
    Result := LadeQuellzeilen(APath);
    // Auch nil ablegen, damit wir nicht jedes Mal neu probieren
    SourceCache.Add(APath, Result);
  end;

begin
  SourceFile := AOptions.SourceFile;
  ABaseDir   := AOptions.BaseDir;
  AProfile   := AOptions.Profile;
  HelpKinds  := EditorHelpKinds;
  // 'de': die Vorgabetexte des Berichts sind deutsch, sein
  // Sprachumschalter ersetzt sie (data-i18n).
  HelpHtml   := EditorHelpHtmlJeArt(AOptions.EditorHelp, 'de');

  if SourceFile = '' then
    Title := 'Code Review'
  else
    Title := 'Code Review - ' + ExtractFileName(SourceFile);

  // Erste Schleife: Zaehler + eindeutige Dateinamen + pro Datei das Set
  // der vorkommenden Severities (fuer den dropdown-internen Severity-Filter).
  // SourceCache haelt geladene Quelldatei-Inhalte (TStringList je Pfad), wird
  // beim Cleanup automatisch alle TStringLists freigeben (doOwnsValues).
  Files       := nil;
  FilesSev    := nil;
  SourceCache := nil;
  KindCount   := nil;
  RuleAgg     := nil;
  KindPairs   := nil;
  Top10Set    := nil;
  FileAgg     := nil;
  FileRank    := nil;
  try
    Files := TStringList.Create;
    Files.Duplicates := dupIgnore;
    Files.Sorted := True;
    Files.CaseSensitive := False;
    FilesSev := TDictionary<string, Cardinal>.Create;
    SourceCache := TObjectDictionary<string, TStringList>.Create([doOwnsValues]);
    KindCount := TDictionary<TFindingKind, Integer>.Create;
    RuleAgg   := TDictionary<TFindingKind, TRuleAgg>.Create;
    FileAgg := TDictionary<string, TFileAgg>.Create;
    Top10Set := TStringList.Create;
    Top10Set.CaseSensitive := False;
    Top10Set.Sorted := True;
    Top10Set.Duplicates := dupIgnore;
    nTotal := 0; nErr := 0; nWarn := 0; nHint := 0;
    if Assigned(Findings) then
      for F in Findings do
      begin
        if (SourceFile <> '') and not TExporter.SameSourceFile(F.FileName, SourceFile) then
          Continue;
        Inc(nTotal);
        // fkFileReadError ist KEIN Fehler im geprueften Quelltext, sondern
        // eine Diagnose ueber den Lauf selbst ("Datei nicht lesbar"). Er
        // traegt zwar lsError, darf aber weder die Fehlerzahl noch den
        // Health-Score und damit die Ampel bewegen - sonst meldet der
        // Bericht einen roten Fehler fuer eine gesperrte Datei.
        // Konsole, Exit-Code, SARIF (toolExecutionNotifications) und der
        // Sonar-Export trennen das laengst; der HTML-Bericht war der
        // letzte, der es nicht tat (Export-Audit A3, behoben 2026-08-22).
        // In nTotal und in der Fundtabelle bleibt er sichtbar - dort ist
        // er die Information, die der Nutzer braucht (Sortierrang 3, s.
        // SevRank weiter unten).
        if F.Kind <> fkFileReadError then
          case F.Severity of
            lsError   : Inc(nErr);
            lsWarning : Inc(nWarn);
            lsHint    : Inc(nHint);
          end;
        // Detektor-Counter fuer Top-N-Liste.
        if not KindCount.TryGetValue(F.Kind, CurKindCnt) then CurKindCnt := 0;
        KindCount.AddOrSetValue(F.Kind, CurKindCnt + 1);
        // Aggregierter Regel-Report: Severity + Konfidenz je Regel.
        // Severity-Zaehlung MIT demselben fkFileReadError-Guard wie die
        // Summenkacheln oben (A3) - ein Lesefehler ist kein Befund des
        // Codes; N zaehlt ihn wie nTotal mit, damit die Regel-Zeile die
        // Diagnose nicht verschweigt.
        if not RuleAgg.TryGetValue(F.Kind, CurAgg) then
          CurAgg := Default(TRuleAgg);
        Inc(CurAgg.N);
        if F.Kind <> fkFileReadError then
          case F.Severity of
            lsError   : Inc(CurAgg.Err);
            lsWarning : Inc(CurAgg.Warn);
            lsHint    : Inc(CurAgg.Hint);
          end;
        case F.Confidence of
          fcHigh   : Inc(CurAgg.CHigh);
          fcMedium : Inc(CurAgg.CMed);
        else
          Inc(CurAgg.CLow);
        end;
        RuleAgg.AddOrSetValue(F.Kind, CurAgg);
        if F.FileName <> '' then
        begin
          fnDisp := HtmlDisplayPath(F.FileName, ABaseDir);
          Files.Add(fnDisp);
          // DERSELBE Kind-Guard wie bei nErr/nWarn/nHint oben (A3):
          // ein Lesefehler ist kein Befund des Codes. Die Vorfassung
          // schuetzte nur die Summenkacheln - in der Dateiliste und im
          // Risiko-Ranking zaehlte der Lesefehler weiter als Error, und
          // der Kommentar am data-sev-Emit ('Leer wenn die Datei nur
          // Read-Errors enthaelt') war dadurch gelogen (G3-1).
          if F.Kind <> fkFileReadError then
          begin
            // Severity-Bit pro Datei akkumulieren.
            if not FilesSev.TryGetValue(fnDisp, SevMask) then SevMask := 0;
            case F.Severity of
              lsError   : SevMask := SevMask or 1;
              lsWarning : SevMask := SevMask or 2;
              lsHint    : SevMask := SevMask or 4;
            end;
            FilesSev.AddOrSetValue(fnDisp, SevMask);
            // Per-Datei-Aggregat fuer Top-Dateien-Risiko-Ranking (#11).
            if not FileAgg.TryGetValue(fnDisp, Agg) then
            begin
              Agg.Err := 0; Agg.Warn := 0; Agg.Hint := 0;
            end;
            case F.Severity of
              lsError   : Inc(Agg.Err);
              lsWarning : Inc(Agg.Warn);
              lsHint    : Inc(Agg.Hint);
            end;
            FileAgg.AddOrSetValue(fnDisp, Agg);
          end;
        end;
      end;
    // Die Dateiliste geht in dieser Reihenfolge in den Bericht. Die
    // sortierte Liste (AnsiCompareText) entdoppelt nur - ihre Ordnung
    // haengt an der Kollation des Betriebssystems ('.' gegen '_').
    TDetectorUtils.SortTextPortable(Files);

    // Top-N-Detektoren: absteigend nach Count, Tiebreak: Kind-Name aufsteigend.
    KindPairs := TList<TPair<TFindingKind, Integer>>.Create;
    for KindEntry in KindCount do
      KindPairs.Add(KindEntry);
    KindPairs.Sort(TComparer<TPair<TFindingKind, Integer>>.Construct(
      function(const A, B: TPair<TFindingKind, Integer>): Integer
      begin
        Result := B.Value - A.Value; // count desc
        if Result = 0 then
          Result := CompareText(KindName(A.Key), KindName(B.Key));
      end));
    for i := 0 to Min(TOP_DETECTORS_N, KindPairs.Count) - 1 do
      Top10Set.Add(KindName(KindPairs[i].Key));

    // Top-Dateien nach gewichtetem Risiko-Score (#11). Score = Err*100 +
    // Warn*10 + Hint. DETERMINISMUS: FileAgg-Iteration ist Hash-Order, daher
    // in eine Liste kopieren und mit TOTALEM Comparator sortieren (Score
    // absteigend, Tiebreak Dateiname aufsteigend).
    FileRank := TList<TPair<string, Integer>>.Create;
    for var FA in FileAgg do
      FileRank.Add(TPair<string, Integer>.Create(FA.Key,
        FA.Value.Err * HEALTH_W_ERR + FA.Value.Warn * HEALTH_W_WARN +
        FA.Value.Hint * HEALTH_W_HINT));
    FileRank.Sort(TComparer<TPair<string, Integer>>.Construct(
      function(const A, B: TPair<string, Integer>): Integer
      begin
        Result := B.Value - A.Value; // Score absteigend
        if Result = 0 then
          Result := CompareText(A.Key, B.Key); // Dateiname aufsteigend
      end));

    // Health-Score (#5): gewichteter Gesamt-Score -> Ampel + Schwerpunkt.
    HealthScore := nErr * HEALTH_W_ERR + nWarn * HEALTH_W_WARN + nHint * HEALTH_W_HINT;
    if HealthScore <= HEALTH_GREEN_MAX then
      HealthLevel := 'green'
    else if HealthScore <= HEALTH_YELLOW_MAX then
      HealthLevel := 'yellow'
    else
      HealthLevel := 'red';
    if (KindPairs <> nil) and (KindPairs.Count > 0) then
      TopCat := KindName(KindPairs[0].Key)
    else
      TopCat := '-';

    // #14 Security-Aggregation: Summe der Funde, deren Regel CWE/OWASP traegt
    // (RuleCatalog) - Zahl fuer das Security-Uebersichts-Panel oben.
    var SecCount := 0;
    if Assigned(KindPairs) then
      for KindEntry in KindPairs do
      begin
        var SM := TRuleCatalog.GetRuleCanonical(KindEntry.Key);  // zaehlt nur CWE/OWASP
        if (Length(SM.CWE) > 0) or (Length(SM.OWASP) > 0) then
          Inc(SecCount, KindEntry.Value);
      end;

  MaxRows := AOptions.MaxRows;
  if MaxRows < 0 then
    MaxRows := HTML_MAX_ROWS_DEFAULT;
  RowsEmitted := 0;
  RowsDropped := 0;
  if (MaxRows > 0) and (nTotal > MaxRows) then
    RowsDropped := nTotal - MaxRows;

  SB := TStringBuilder.Create;
  try
    SB.AppendLine('<!DOCTYPE html>');
    // lang-Attribut setzt applyLanguage per JS (gespeicherte Wahl, sonst
    // die Erzeugungssprache, s. SCA_LANG unten). 'de' gilt nur fuer den
    // Pre-JS-Render, weil die DOM-Vorgabetexte deutsch sind.
    SB.AppendLine('<html lang="de">');
    SB.AppendLine('<head>');
    SB.AppendLine('  <meta charset="UTF-8">');
    SB.Append    ('  <title>'); SB.Append(HtmlEscape(Title)); SB.AppendLine('</title>');
    SB.AppendLine('  <style>');
    // Workbench-Designsystem (07.09., "alles soll sich gleich
    // anfuehlen"): geteilter Kern zuerst, dann restylen die folgenden
    // Report-Regeln ihre Klassen auf die Tokens/Optik. JS-Klassen und
    // Test-Strings bleiben unveraendert (CSS-Landkarte der Charge 18).
    SB.Append(TWorkbenchStyle.BasisCss);
    SB.AppendLine('    main { padding: 14px 20px; }');
    SB.AppendLine('    header.kopf .meta { color: #b9c6d2; font-size: 12px; margin: 2px 0 0 0; }');
    SB.AppendLine('    .summary { display: flex; gap: 10px; margin-bottom: 14px; flex-wrap: wrap; }');
    // Aggregierter Regel-Report (2026-08-26). Eigene Klassen statt der
    // Fund-Tabellen-Styles: die Fundtabelle traegt Filter-/Sortier-Logik,
    // die hier nichts zu suchen hat. overflow-x, damit neun Spalten auch
    // im schmalen IDE-Dock scrollen statt die Seite zu sprengen.
    SB.AppendLine('    .rule-report { margin: 12px 0 18px; background: var(--karte); border: 1px solid var(--rand); border-radius: 8px; box-shadow: 0 1px 2px rgba(16,32,48,0.06); padding: 2px 10px 8px 10px; }');
    SB.AppendLine('    .rule-report > summary { cursor: pointer; font-weight: 600; padding: 6px 0; }');
    SB.AppendLine('    .rule-table { border-collapse: collapse; font-size: 12px; width: 100%; display: block; overflow-x: auto; }');
    SB.AppendLine('    .rule-table th, .rule-table td { border: 0; border-bottom: 1px solid var(--rand); padding: 3px 8px; text-align: left; white-space: nowrap; }');
    SB.AppendLine('    .rule-table th { position: sticky; top: 0; background: #eef2f6; box-shadow: inset 0 -1px 0 var(--rand); }');
    SB.AppendLine('    .rule-table td.num, .rule-table th.num { text-align: right; }');
    SB.AppendLine('    .rule-table .rr-id { font-family: Consolas, monospace; }');
    SB.AppendLine('    .rule-table .rr-e { color: #9c2317; }');
    SB.AppendLine('    .rule-table .rr-w { color: #8a5a00; }');
    SB.AppendLine('    .rule-table .rr-h { color: var(--dezent); }');
    SB.AppendLine('    .rule-table .rr-share { color: var(--dezent); }');
    // Editorhilfen (Nico 2026-10-29): Liste je Regel im Regel-Report,
    // Verweis je Fund im Drawer. Die Listen-Optik teilt diese Seite mit
    // der Workbench-Seite (TWorkbenchStyle.EditorHilfenCss, opt-in -
    // der Detektor-Katalog bindet es nicht ein); hier nur der Verweis.
    // Nur Token-Farben, dark/sepia brauchen also keine eigenen Zeilen.
    // Nur mit AOptions.EditorHelp - ohne bleibt das Stylesheet das alte.
    if AOptions.EditorHelp then
    begin
      SB.Append(TWorkbenchStyle.EditorHilfenCss);
      SB.AppendLine('    .eh-ref { margin: 0 0 6px 0; }');
      SB.AppendLine('    .eh-ref:empty { display: none; }');
    end;
    // Summenkarten in Kachel-Optik: Karte statt Vollfarbflaeche, die
    // Severity sitzt in der Farbe der grossen Zahl (Workbench-Palette).
    // Klassen b-*/sev-filter/sev-active sind JS-Vertrag und bleiben.
    SB.AppendLine('    .summary .badge { background: var(--karte); border: 1px solid var(--rand); border-radius: 8px; padding: 8px 14px; min-width: 104px; font-size: 0.85em; color: var(--dezent); box-shadow: 0 1px 2px rgba(16,32,48,0.06); white-space: normal; }');
    SB.AppendLine('    .summary .badge b { font-size: 1.6em; display: block; font-weight: 600; }');
    SB.AppendLine('    .b-err  b { color: #9c2317; }');
    SB.AppendLine('    .b-warn b { color: #8a5a00; }');
    SB.AppendLine('    .b-hint b { color: #1a5da6; }');
    SB.AppendLine('    .b-tot  b { color: var(--tinte); }');
    SB.AppendLine('    /* Klickbare Severity-Kacheln */');
    SB.AppendLine('    .sev-filter { cursor: pointer; user-select: none; transition: border-color 0.15s; }');
    SB.AppendLine('    .sev-filter:hover { border-color: var(--akzent); }');
    SB.AppendLine('    .sev-filter.sev-active { border-color: var(--akzent); box-shadow: inset 3px 0 0 var(--akzent); }');
    SB.AppendLine('    table { border-collapse: collapse; width: 100%; font-size: 12px; background: var(--karte); border: 1px solid var(--rand); }');
    SB.AppendLine('    th, td { border: 0; border-bottom: 1px solid var(--rand); padding: 7px 10px; text-align: left; vertical-align: top; }');
    SB.AppendLine('    th { background: #eef2f6; font-weight: 600; position: sticky; top: 0; box-shadow: inset 0 -1px 0 var(--rand); }');
    SB.AppendLine('    tr.err  td.sev { color: #9c2317; font-weight: 600; }');
    SB.AppendLine('    tr.readerr td.sev { color: #9c2317; font-weight: 600; }');
    SB.AppendLine('    tr.warn td.sev { color: #8a5a00; font-weight: 600; }');
    SB.AppendLine('    tr.hint td.sev { color: #1a5da6; font-weight: 600; }');
    SB.AppendLine('    tr.err  { background: #fdecea; }');
    SB.AppendLine('    tr.readerr { background: #fdecea; }');
    SB.AppendLine('    tr.warn { background: #fef4e5; }');
    SB.AppendLine('    .num { text-align: right; font-variant-numeric: tabular-nums; color: var(--dezent); }');
    SB.AppendLine('    /* Klickbare Befund-Zeile + Folgezeile mit Hint */');
    SB.AppendLine('    tr.finding { cursor: pointer; }');
    SB.AppendLine('    tr.finding:hover { filter: brightness(0.97); }');
    SB.AppendLine('    tr.finding.open { box-shadow: inset 3px 0 0 var(--akzent); }');
    SB.AppendLine('    tr.finding td.toggle { width: 18px; text-align: center; color: var(--dezent);');
    SB.AppendLine('       font-size: 10px; user-select: none; }');
    SB.AppendLine('    tr.finding.open td.toggle { color: var(--tinte); transform: rotate(0); }');
    // Die Hint-Zeile bleibt als DATENQUELLE im DOM, sichtbar wird ihr
    // Inhalt nur noch im Detail-Drawer (Nutzerwunsch 07.09.: Details
    // kommen seitlich heraus wie im Detektor-Katalog). Deshalb gibt es
    // keinen .open-Anzeigezustand der Zeile mehr.
    SB.AppendLine('    tr.finding-hint { display: none; }');
    // Detail-Drawer: Optik-Zwilling des Katalog-Drawers
    // (uDetectorInfoExport, zweite Kopie - bei einer dritten Seite in
    // uWorkbenchStyle heben). Nur Token-Farben, dadurch brauchen
    // dark/sepia KEINE eigenen Drawer-Zeilen.
    SB.AppendLine('    #drawer { position: fixed; top: 0; right: 0; height: 100%; width: 40%;');
    SB.AppendLine('       min-width: 340px; max-width: 44em; background: var(--karte);');
    SB.AppendLine('       border-left: 1px solid var(--rand); box-shadow: -4px 0 16px rgba(16,32,48,0.12);');
    SB.AppendLine('       transform: translateX(102%); transition: transform 180ms ease;');
    SB.AppendLine('       overflow-y: auto; padding: 14px 18px; z-index: 10; }');
    SB.AppendLine('    #drawer.offen { transform: translateX(0); }');
    SB.AppendLine('    #drawer h2 { margin: 0 0 2px 0; font-size: 1.12em; }');
    SB.AppendLine('    #drawer h3 { margin: 14px 0 4px 0; font-size: 0.98em; }');
    SB.AppendLine('    #drawer-schliessen { float: right; border: 1px solid var(--rand);');
    SB.AppendLine('       background: var(--karte); color: var(--tinte); border-radius: 6px;');
    SB.AppendLine('       cursor: pointer; font-size: 1em; padding: 2px 9px; }');
    SB.AppendLine('    .drawer-status { margin: 6px 0 4px 0; display: flex; gap: 6px; flex-wrap: wrap; }');
    SB.AppendLine('    .drawer-ort { color: var(--dezent); font-size: 0.88em; margin-bottom: 8px;');
    SB.AppendLine('       font-family: Consolas,monospace; word-break: break-all; }');
    SB.AppendLine('    @media (max-width: 900px) { #drawer { width: 100%; min-width: 0; max-width: none; } }');
    SB.AppendLine('    .hint-desc { color: var(--tinte); margin: 0 0 6px 0; background: #fbfcfe; border: 1px solid var(--rand); border-radius: 8px; padding: 6px 10px; }');
    // #3/#4: Regel-Erklaerung-Fallback, CWE/OWASP-Badges, Regel-Beispiel-Note.
    SB.AppendLine('    .hint-rule-desc { border-left: 3px solid var(--akzent); }');
    SB.AppendLine('    .sec-badges { margin: 0 0 6px 0; }');
    SB.AppendLine('    .sec-badge { display: inline-block; font-size: 10px; font-weight: 600;');
    SB.AppendLine('      padding: 0 6px; border-radius: 4px; margin-right: 5px; }');
    SB.AppendLine('    .cwe-badge { background: #f3ecfb; color: #5b2d91; border: 1px solid #dcc9f0; }');
    SB.AppendLine('    .owasp-badge { background: #eef2f6; color: #3d4a58; border: 1px solid var(--rand); }');
    SB.AppendLine('    .rule-example-note { font-size: 11px; color: var(--dezent); font-style: italic; margin: 6px 0 2px 0; }');
    // Untereinander statt nebeneinander (Nutzerwunsch 07.09.): beim
    // Vergleich springt das Auge zeilenweise, nicht spaltenweise.
    SB.AppendLine('    .code-pair { display: block; margin-top: 4px; }');
    // Codekarten-Optik der Workbench: farbige Titelzeile (h5) auf
    // Karten-Kopf, Code einheitlich dunkel - die dark/sepia-pre-
    // Overrides weiter hinten gewinnen in ihren Themes weiterhin.
    SB.AppendLine('    .code-block { min-width: 0; border: 1px solid var(--rand); border-radius: 8px; overflow: hidden; }');
    SB.AppendLine('    .code-block + .code-block { margin-top: 10px; }');
    SB.AppendLine('    .code-block h5 { margin: 0; font-size: 11px; padding: 4px 8px; }');
    SB.AppendLine('    .code-before h5 { color: #9c2317; background: #fdecea; }');
    SB.AppendLine('    .code-after  h5 { color: #1d6b2a; background: #e7f4e8; }');
    SB.AppendLine('    .code-block pre { margin: 0; padding: 6px 8px; font-size: 11px;');
    SB.AppendLine('       font-family: Consolas, "Courier New", monospace; overflow-x: auto;');
    SB.AppendLine('       white-space: pre; }');
    SB.AppendLine('    .code-before pre { background: #23272e; color: #e6e6e6; }');
    SB.AppendLine('    .code-after  pre { background: #23272e; color: #e6e6e6; }');
    SB.AppendLine('    /* Code-Snippet aus der echten Quelldatei */');
    SB.AppendLine('    .src-snippet { background: #fafafa; border: 1px solid var(--rand);');
    SB.AppendLine('       padding: 4px 0; margin: 0 0 8px 0; font-size: 11px;');
    SB.AppendLine('       font-family: Consolas, "Courier New", monospace; overflow-x: auto;');
    SB.AppendLine('       border-radius: 8px; }');
    SB.AppendLine('    .src-line { white-space: pre; padding: 0 8px; }');
    SB.AppendLine('    .src-line-num { color: #999; user-select: none; }');
    SB.AppendLine('    .src-line-bar { color: #ccc; user-select: none; }');
    SB.AppendLine('    .src-line-active { background: #fff5dc; }');
    SB.AppendLine('    .src-line-active .src-line-num,');
    SB.AppendLine('    .src-line-active .src-line-bar { color: #b08000; font-weight: 600; }');
    SB.AppendLine('    .src-snippet-hdr { font-size: 11px; color: #666; margin: 0 0 2px 0; }');
    SB.AppendLine('    /* Controls-Bar: Command-Bar-Optik der Workbench */');
    SB.AppendLine('    .controls { display: flex; gap: 12px; align-items: center; flex-wrap: wrap;');
    SB.AppendLine('       margin: 8px 0 12px 0; font-size: 12px; }');
    SB.AppendLine('    .controls label { color: var(--dezent); }');
    SB.AppendLine('    .controls select { font-size: 12px; padding: 6px 8px; background: var(--karte);');
    SB.AppendLine('       border: 1px solid var(--rand); border-radius: 8px; min-width: 200px; }');
    SB.AppendLine('    .controls input[type=search] { padding: 7px 10px; border: 1px solid var(--rand);');
    SB.AppendLine('       border-radius: 8px; background: var(--karte); font-size: 12px; }');
    SB.AppendLine('    .controls .hint { color: var(--dezent); font-style: italic; }');
    SB.AppendLine('    .controls .row-count { color: var(--tinte); font-weight: 600; }');
    SB.AppendLine('    .trunc-banner { margin: 8px 0; padding: 8px 12px; border-radius: 8px;');
    SB.AppendLine('      background: #fef4e5; border: 1px solid #f1d9ad; color: #8a5a00; font-weight: 600; }');
    SB.AppendLine('    /* Sortierbare Header */');
    SB.AppendLine('    th.sortable { cursor: pointer; user-select: none; }');
    SB.AppendLine('    th.sortable:hover { background: #e3eaf2; }');
    SB.AppendLine('    th.sortable .sort-ind { color: var(--dezent); margin-left: 4px; font-size: 10px; }');
    SB.AppendLine('    th.sortable.sort-asc  .sort-ind::before { content: "\25B2"; color: #1a5da6; }');
    SB.AppendLine('    th.sortable.sort-desc .sort-ind::before { content: "\25BC"; color: #1a5da6; }');
    SB.AppendLine('    /* Top-Detektoren-Panel */');
    SB.AppendLine('    .top-detectors { background: var(--karte); border: 1px solid var(--rand);');
    SB.AppendLine('       border-radius: 8px; padding: 8px 12px; margin-bottom: 12px;');
    SB.AppendLine('       box-shadow: 0 1px 2px rgba(16,32,48,0.06); font-size: 12px; }');
    SB.AppendLine('    .top-detectors h2 { font-size: 13px; margin: 0 0 6px 0; color: #444;');
    SB.AppendLine('       font-weight: 600; }');
    SB.AppendLine('    .top-detectors ol { margin: 0; padding-left: 22px; columns: 2;');
    SB.AppendLine('       column-gap: 24px; }');
    SB.AppendLine('    .top-detectors li { padding: 2px 0; cursor: pointer;');
    SB.AppendLine('       user-select: none; }');
    SB.AppendLine('    .top-detectors li:hover { color: #06c; text-decoration: underline; }');
    SB.AppendLine('    .top-detectors .td-name { font-family: Consolas, "Courier New", monospace; }');
    SB.AppendLine('    .top-detectors .td-count { color: #666; font-variant-numeric: tabular-nums; }');
    SB.AppendLine('    /* QF-Badge: markiert Detektoren mit Quick-Fix (Code-Aktion zum Fund, Katalogfeld editorHelp). */');
    SB.AppendLine('    /* Tech-Lead-Hint: das sind die "low-hanging fruit" beim Refactoring-Sprint. */');
    SB.AppendLine('    .top-detectors .td-qf { color: #1a5da6; font-size: 10px; margin-left: 6px;');
    SB.AppendLine('       border: 1px solid #c4dbf2; border-radius: 4px; padding: 0 4px;');
    SB.AppendLine('       background: #eaf3fd; font-weight: 600; letter-spacing: 0.5px; }');
    SB.AppendLine('    /* Audience-Hint als Rollen-Karte der Workbench */');
    SB.AppendLine('    .audience-hint { background: var(--karte); border: 1px solid var(--rand);');
    SB.AppendLine('       border-left: 3px solid var(--akzent); border-radius: 8px;');
    SB.AppendLine('       box-shadow: 0 1px 2px rgba(16,32,48,0.06);');
    SB.AppendLine('       padding: 8px 12px; margin: 0 0 12px 0; font-size: 12px; color: var(--tinte); }');
    SB.AppendLine('    .audience-hint b { color: #1a5da6; }');
    // #14 Security-Sektion-Panel
    SB.AppendLine('    .sec-panel { background: #fdecea; border: 1px solid #f2c4bf;');
    SB.AppendLine('      border-left: 3px solid #9c2317; border-radius: 8px;');
    SB.AppendLine('      padding: 8px 12px; margin: 0 0 12px 0; font-size: 13px; }');
    SB.AppendLine('    .sec-panel-icon { font-size: 15px; }');
    SB.AppendLine('    .sec-panel b { color: #9c2317; }');
    SB.AppendLine('    :root[data-theme="dark"] .sec-panel { background: #331e1e; border-color: #d04040; color: #e0c0c0; }');
    SB.AppendLine('    :root[data-theme="dark"] .sec-panel b { color: #ff8080; }');
    SB.AppendLine('    /* Health-Score-Panel (#5): Ampel gruen/gelb/rot, reuse Severity-Farben */');
    SB.AppendLine('    .health-panel { display: flex; align-items: center; gap: 16px;');
    SB.AppendLine('       border-radius: 8px; padding: 10px 14px; margin: 0 0 12px 0;');
    SB.AppendLine('       border: 1px solid var(--rand); box-shadow: 0 1px 2px rgba(16,32,48,0.06); }');
    SB.AppendLine('    .health-panel.health-green  { background: #e7f4e8; border-color: #bcd9bf; }');
    SB.AppendLine('    .health-panel.health-yellow { background: #fef4e5; border-color: #f1d9ad; }');
    SB.AppendLine('    .health-panel.health-red    { background: #fdecea; border-color: #f2c4bf; }');
    // #6: Uebersicht-Charts (Donut + Kategorie-Balken)
    SB.AppendLine('    .chart-panel { display: flex; gap: 24px; flex-wrap: wrap; align-items: flex-start; margin: 0 0 14px 0; }');
    SB.AppendLine('    .chart-box { background: var(--karte); border: 1px solid var(--rand); border-radius: 8px; box-shadow: 0 1px 2px rgba(16,32,48,0.06); padding: 10px 14px; }');
    SB.AppendLine('    .chart-box h3 { font-size: 13px; margin: 0 0 8px 0; color: var(--tinte); font-weight: 600; }');
    SB.AppendLine('    .donut-wrap { display: flex; align-items: center; gap: 14px; }');
    SB.AppendLine('    .donut { width: 110px; height: 110px; }');
    SB.AppendLine('    .donut-total { font-size: 26px; font-weight: 700; fill: #333; }');
    SB.AppendLine('    .chart-legend { font-size: 12px; line-height: 1.7; }');
    SB.AppendLine('    .chart-legend span { display: block; }');
    SB.AppendLine('    .chart-legend i { display: inline-block; width: 10px; height: 10px;');
    SB.AppendLine('       border-radius: 2px; margin-right: 6px; vertical-align: middle; }');
    SB.AppendLine('    .chart-bars { min-width: 320px; flex: 1; }');
    SB.AppendLine('    .cbar { display: flex; align-items: center; gap: 8px; font-size: 12px; padding: 1px 0; }');
    SB.AppendLine('    .cbar-lbl { width: 160px; font-family: Consolas, "Courier New", monospace;');
    SB.AppendLine('       white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }');
    SB.AppendLine('    .cbar-track { flex: 0 0 190px; background: #eef2f6; border-radius: 4px; height: 12px; }');
    SB.AppendLine('    .cbar-fill { display: block; height: 12px; background: #1a5da6; border-radius: 4px; }');
    SB.AppendLine('    .cbar-num { color: var(--dezent); font-variant-numeric: tabular-nums; }');
    // #7 Baseline-Diff: NEU-Zeilen mit gruenem Balken, bestehende leicht gedimmt.
    SB.AppendLine('    .base-summary { font-size: 12px; color: #555; margin-left: 4px; align-self: center; }');
    SB.AppendLine('    tr.finding[data-bstatus="new"] { box-shadow: inset 3px 0 0 #2a9d2a; }');
    SB.AppendLine('    tr.finding[data-bstatus="seen"] { opacity: 0.7; }');
    SB.AppendLine('    :root[data-theme="dark"] .base-summary { color: #aaa; }');
    SB.AppendLine('    .health-badge { display: flex; flex-direction: column; align-items: center;');
    SB.AppendLine('       min-width: 92px; }');
    SB.AppendLine('    .health-label { font-size: 10px; text-transform: uppercase;');
    SB.AppendLine('       letter-spacing: 0.5px; color: #666; }');
    SB.AppendLine('    .health-num { font-size: 26px; font-weight: 700; line-height: 1.1;');
    SB.AppendLine('       font-variant-numeric: tabular-nums; }');
    SB.AppendLine('    .health-status { font-size: 12px; font-weight: 600; }');
    SB.AppendLine('    .health-green  .health-num, .health-green  .health-status { color: #1d6b2a; }');
    SB.AppendLine('    .health-yellow .health-num, .health-yellow .health-status { color: #8a5a00; }');
    SB.AppendLine('    .health-red    .health-num, .health-red    .health-status { color: #9c2317; }');
    SB.AppendLine('    .health-line { font-size: 13px; color: var(--tinte); }');
    SB.AppendLine('    /* Top-Dateien-Risiko-Ranking (#11): analog zu .top-detectors */');
    SB.AppendLine('    .top-files { background: var(--karte); border: 1px solid var(--rand);');
    SB.AppendLine('       border-radius: 8px; padding: 8px 12px; margin-bottom: 12px;');
    SB.AppendLine('       box-shadow: 0 1px 2px rgba(16,32,48,0.06); font-size: 12px; }');
    SB.AppendLine('    .top-files h2 { font-size: 13px; margin: 0 0 6px 0; color: #444;');
    SB.AppendLine('       font-weight: 600; }');
    SB.AppendLine('    .top-files ol { margin: 0; padding-left: 22px; columns: 2;');
    SB.AppendLine('       column-gap: 24px; }');
    SB.AppendLine('    .top-files li { padding: 2px 0; cursor: pointer; user-select: none; }');
    SB.AppendLine('    .top-files li:hover { color: #1a5da6; text-decoration: underline; }');
    SB.AppendLine('    .top-files .tf-name { font-family: Consolas, "Courier New", monospace; }');
    SB.AppendLine('    .top-files .tf-score { color: var(--tinte); font-weight: 600;');
    SB.AppendLine('       font-variant-numeric: tabular-nums; margin-left: 4px; }');
    SB.AppendLine('    .top-files .tf-counts { margin-left: 6px;');
    SB.AppendLine('       font-variant-numeric: tabular-nums; }');
    SB.AppendLine('    .top-files .tf-e { color: #9c2317; font-weight: 600; }');
    SB.AppendLine('    .top-files .tf-w { color: #8a5a00; font-weight: 600; }');
    SB.AppendLine('    .top-files .tf-h { color: #1a5da6; font-weight: 600; }');
    SB.AppendLine('    /* Konfidenz-Badge (#1): Workbench-neutral (Konfidenz ist');
    SB.AppendLine('       bewusst sekundaer zur Severity, s. Designsystem-Konzept) */');
    SB.AppendLine('    .conf-badge { font-size: 10px; padding: 0 5px; border-radius: 5px;');
    SB.AppendLine('       border: 1px solid var(--rand); font-weight: 600; }');
    SB.AppendLine('    .conf-high   { background: #f0f1f4; color: #3d4a58; }');
    SB.AppendLine('    .conf-medium { background: #f0f1f4; color: #3d4a58; }');
    // #777 auf #eee waren 3,86:1 - unter AA (4,5:1) fuer normalen Text, und
    // die Badges sind klein. Die beiden Geschwister lagen mit 7,8 bzw. 7,9
    // deutlich darueber; nur diese eine Stufe fiel durch (Review 2026-08-19).
    // #5f5f5f: 5,50:1, gleiche Grau-Familie, kein Farbwechsel.
    SB.AppendLine('    .conf-low    { background: #f0f1f4; color: #5f5f5f; }');
    SB.AppendLine('    .controls .conf-toggle { display: inline-flex; align-items: center;');
    SB.AppendLine('       gap: 4px; color: var(--dezent); cursor: pointer; }');
    SB.AppendLine('    /* Header-Actions: Workbench-Buttons (Primaeraktion akzent-gefuellt) */');
    SB.AppendLine('    .header-actions { display: flex; gap: 8px; margin: 8px 0 12px 0; }');
    SB.AppendLine('    .tl-btn { background: var(--akzent); color: white; border: 1px solid var(--akzent);');
    SB.AppendLine('       padding: 5px 12px; border-radius: 8px; cursor: pointer;');
    SB.AppendLine('       font-size: 12px; font-family: inherit; }');
    SB.AppendLine('    .tl-btn:hover { background: #14497f; }');
    SB.AppendLine('    .tl-btn.secondary { background: var(--karte); color: var(--tinte); border-color: var(--rand); }');
    SB.AppendLine('    .tl-btn.secondary:hover { border-color: var(--akzent); background: var(--karte); }');
    SB.AppendLine('    /* Search-Input */');
    SB.AppendLine('    .controls input[type="search"] { font-size: 12px;');
    SB.AppendLine('       width: 220px;');
    SB.AppendLine('       font-family: inherit; }');
    SB.AppendLine('    /* Quick-Wins-Option im Profile-Dropdown abheben */');
    SB.AppendLine('    #ruleFilter option[value="qf"] { color: #1a5da6; font-weight: 600; }');
    SB.AppendLine('    /* Keyboard-Shortcuts-Help-Overlay */');
    SB.AppendLine('    .kbd-overlay { position: fixed; inset: 0; background: rgba(0,0,0,0.4);');
    SB.AppendLine('       z-index: 999; display: none; }');
    SB.AppendLine('    .kbd-overlay.open { display: block; }');
    SB.AppendLine('    .kbd-help { position: fixed; top: 50%; left: 50%;');
    SB.AppendLine('       transform: translate(-50%,-50%); background: var(--karte);');
    SB.AppendLine('       border: 1px solid var(--rand); border-radius: 8px; padding: 16px 22px;');
    SB.AppendLine('       box-shadow: 0 4px 16px rgba(16,32,48,0.25); z-index: 1000;');
    SB.AppendLine('       display: none; font-size: 12px; min-width: 360px; }');
    SB.AppendLine('    .kbd-help.open { display: block; }');
    SB.AppendLine('    .kbd-help h3 { margin: 0 0 12px 0; font-size: 14px; color: #1a5da6; }');
    SB.AppendLine('    .kbd-help table { width: 100%; border: none; background: transparent; }');
    SB.AppendLine('    .kbd-help td { padding: 4px 8px; border: none; }');
    SB.AppendLine('    .kbd-help td.k { width: 110px; text-align: right; }');
    SB.AppendLine('    .kbd-help kbd { background: #eef2f6; border: 1px solid var(--rand);');
    SB.AppendLine('       border-bottom-width: 2px;');
    SB.AppendLine('       border-radius: 4px; padding: 1px 6px; font-family: Consolas,');
    SB.AppendLine('       "Courier New", monospace; font-size: 11px; color: var(--tinte); }');
    SB.AppendLine('    .kbd-help-close { position: absolute; top: 8px; right: 12px;');
    SB.AppendLine('       background: none; border: none; font-size: 18px; cursor: pointer;');
    SB.AppendLine('       color: var(--dezent); }');
    SB.AppendLine('    /* Copy-Toast - kurze Bestaetigung beim Clipboard-Kopieren */');
    SB.AppendLine('    .toast { position: fixed; bottom: 30px; left: 50%;');
    SB.AppendLine('       transform: translateX(-50%); background: #20303f; color: white;');
    SB.AppendLine('       padding: 8px 18px; border-radius: 999px; font-size: 12px;');
    SB.AppendLine('       opacity: 0; transition: opacity 0.25s; pointer-events: none;');
    SB.AppendLine('       z-index: 1001; }');
    SB.AppendLine('    .toast.show { opacity: 1; }');
    // #8 A11y: sichtbarer Fokus-Ring (Tastatur) + reduced-motion.
    SB.AppendLine('    *:focus-visible { outline: 2px solid #1a5da6; outline-offset: 1px; border-radius: 2px; }');
    SB.AppendLine('    @media (prefers-reduced-motion: reduce) { * { transition: none !important; animation: none !important; } }');
    // #9 Dark-Mode: EIN Regelsatz; JS setzt data-theme aus localStorage bzw.
    // prefers-color-scheme (keine @media-Duplikation). health-panel bleibt
    // farbkodiert (Status). Nur Schluessel-Flaechen ueberschrieben.
    // Workbench-Token-Overrides ZUERST: alles, was in der Basis auf
    // var(--...) haengt, kippt damit automatisch mit. Die folgenden
    // Einzelregeln bleiben fuer alles, was Tokens nicht abdecken.
    // ABLEITUNGS-INVARIANTE: der Selektor steht auf JEDER Zeile.
    SB.AppendLine('    :root[data-theme="dark"] { --grund: #1e1e1e; --karte: #262626; }');
    SB.AppendLine('    :root[data-theme="dark"] { --tinte: #d6d6d6; --dezent: #9aa4ad; }');
    SB.AppendLine('    :root[data-theme="dark"] { --rand: #3a3a3a; --akzent: #6cb0ff; }');
    SB.AppendLine('    :root[data-theme="dark"] body { background: #1e1e1e; color: #d6d6d6; }');
    SB.AppendLine('    :root[data-theme="dark"] a { color: #6cb0ff; }');
    SB.AppendLine('    :root[data-theme="dark"] th { background: #2c2c2c; box-shadow: inset 0 -1px 0 #3a3a3a; }');
    SB.AppendLine('    :root[data-theme="dark"] .code-before h5 { background: #331e1e; }');
    SB.AppendLine('    :root[data-theme="dark"] .code-after h5 { background: #1e301e; }');
    SB.AppendLine('    :root[data-theme="dark"] .meta { color: #999; }');
    SB.AppendLine('    :root[data-theme="dark"] th, :root[data-theme="dark"] td { border-bottom-color: #3a3a3a; }');
    SB.AppendLine('    :root[data-theme="dark"] th { background: #2c2c2c; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.err  { background: #322020; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.readerr { background: #322020; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.warn { background: #322d1c; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.hint { background: #20301c; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.err  td.sev { color: #ff7373; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.readerr td.sev { color: #ff7373; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.warn td.sev { color: #e6b45a; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.hint td.sev { color: #a8d878; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.finding:hover { filter: brightness(1.25); }');
    SB.AppendLine('    :root[data-theme="dark"] .code-block pre { background: #262626; color: #d0d0d0; }');
    SB.AppendLine('    :root[data-theme="dark"] .code-before pre { background: #331e1e; color: #f0b0b0; }');
    SB.AppendLine('    :root[data-theme="dark"] .code-after  pre { background: #1e301e; color: #b0e0a0; }');
    SB.AppendLine('    :root[data-theme="dark"] .src-snippet { background: #262626; border-color: #444; }');
    SB.AppendLine('    :root[data-theme="dark"] .chart-box, :root[data-theme="dark"] .top-detectors,');
    SB.AppendLine('      :root[data-theme="dark"] .top-files, :root[data-theme="dark"] .audience-hint { background: #262626; border-color: #444; color: #cfcfcf; }');
    SB.AppendLine('    :root[data-theme="dark"] .chart-box h3, :root[data-theme="dark"] .top-detectors h2, :root[data-theme="dark"] .top-files h2 { color: #ccc; }');
    SB.AppendLine('    :root[data-theme="dark"] .cbar-track { background: #3a3a3a; }');
    SB.AppendLine('    :root[data-theme="dark"] .hint-desc { color: #b8b8b8; }');
    SB.AppendLine('    :root[data-theme="dark"] .donut-total { fill: #e0e0e0; }');
    SB.AppendLine('    :root[data-theme="dark"] input, :root[data-theme="dark"] select,');
    SB.AppendLine('      :root[data-theme="dark"] .tl-btn { background: #2c2c2c; color: #ddd; border-color: #555; }');
    // #9b Dark-Mode Kontrast-Nachtrag: Elemente mit eigener dunkler Text-Farbe,
    // die im Dark-Block bisher ungedeckt waren (dunkel-auf-dunkel) -> aufhellen.
    SB.AppendLine('    :root[data-theme="dark"] .num { color: #b0b0b0; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.finding td.toggle { color: #999; }');
    SB.AppendLine('    :root[data-theme="dark"] tr.finding.open td.toggle { color: #e0e0e0; }');
    SB.AppendLine('    :root[data-theme="dark"] .controls label { color: #bbb; }');
    SB.AppendLine('    :root[data-theme="dark"] .controls .hint { color: #999; }');
    SB.AppendLine('    :root[data-theme="dark"] .controls .row-count { color: #e0e0e0; }');
    SB.AppendLine('    :root[data-theme="dark"] .trunc-banner { background: #3a2c12; border-color: #d98600; color: #ffd28a; }');
    SB.AppendLine('    :root[data-theme="dark"] th.sortable .sort-ind { color: #888; }');
    SB.AppendLine('    :root[data-theme="dark"] th.sortable.sort-asc .sort-ind::before,');
    SB.AppendLine('      :root[data-theme="dark"] th.sortable.sort-desc .sort-ind::before { color: #e0e0e0; }');
    SB.AppendLine('    :root[data-theme="dark"] .top-detectors .td-count { color: #aaa; }');
    // Regel-Report im Dunkelmodus (2026-08-26): Zeilentrenner und der
    // sticky Kopf tragen im Hellmodus feste Hellwerte - ohne diese
    // Ueberschreibung stuende weisser Kopf auf dunklem Grund.
    SB.AppendLine('    :root[data-theme="dark"] .rule-table th { background: #2b2b2b; color: #ccc; }');
    SB.AppendLine('    :root[data-theme="dark"] .rule-table th, :root[data-theme="dark"] .rule-table td { border-bottom-color: #3a3a3a; }');
    SB.AppendLine('    :root[data-theme="dark"] .rule-table .rr-e { color: #ff8080; }');
    SB.AppendLine('    :root[data-theme="dark"] .rule-table .rr-w { color: #e0b060; }');
    SB.AppendLine('    :root[data-theme="dark"] .rule-table .rr-h,');
    SB.AppendLine('      :root[data-theme="dark"] .rule-table .rr-share { color: #999; }');
    SB.AppendLine('    :root[data-theme="dark"] .top-detectors .td-qf { color: #5ab0f0; }');
    SB.AppendLine('    :root[data-theme="dark"] .cbar-num { color: #aaa; }');
    SB.AppendLine('    :root[data-theme="dark"] .src-line-num { color: #8a8a8a; }');
    SB.AppendLine('    :root[data-theme="dark"] .src-snippet-hdr { color: #aaa; }');
    SB.AppendLine('    :root[data-theme="dark"] .rule-example-note { color: #a0a0a0; }');
    SB.AppendLine('    :root[data-theme="dark"] .top-files .tf-score { color: #e0e0e0; }');
    SB.AppendLine('    :root[data-theme="dark"] .kbd-help { background: #262626; color: #ddd; border-color: #555; }');
    SB.AppendLine('    :root[data-theme="dark"] .kbd-help h3 { color: #6cb0ff; }');
    SB.AppendLine('    :root[data-theme="dark"] .kbd-help kbd { background: #3a3a3a; color: #ddd; border-color: #666; }');
    SB.AppendLine('    :root[data-theme="dark"] .kbd-help-close { color: #bbb; }');
    // #9c Dark-Mode Kontrast-Nachtrag 2 (Review 2026-08-18): die vier vom
    // Review belegten Reste von #9b - Kinder von Containern, die im Dark-
    // Block dunkel werden, deren eigene Hell-Farben aber stehen blieben.
    // Der Dark-Mode greift via prefers-color-scheme AUTOMATISCH, die
    // Luecken trafen also jeden OS-Dark-Nutzer ohne Zutun.
    // (a) Die FUND-Zeile des Quell-Snippets: #fff5dc-Highlight behielt im
    //     Dark-Mode die helle Flaeche, der Text erbte Dark-#d6d6d6 -
    //     Kontrast ~1,34:1, die wichtigste Zeile des Reports war unlesbar
    //     (Nutzer-Screenshot 2026-08-19). Dunkles Bernstein statt Hellgelb;
    //     Zeilennummer/Balken in den Dark-Warn-Ton.
    SB.AppendLine('    :root[data-theme="dark"] .src-line-active { background: #3a3218; }');
    SB.AppendLine('    :root[data-theme="dark"] .src-line-active .src-line-num,');
    SB.AppendLine('      :root[data-theme="dark"] .src-line-active .src-line-bar { color: #e6b45a; }');
    // (b) Err/Warn/Hint-Zaehler im Top-10-Panel: dieselben Werte wie die
    //     Tabellen-Severities im Dark-Block - EINE Farbwelt, kein Sonderweg.
    SB.AppendLine('    :root[data-theme="dark"] .top-files .tf-e { color: #ff7373; }');
    SB.AppendLine('    :root[data-theme="dark"] .top-files .tf-w { color: #e6b45a; }');
    SB.AppendLine('    :root[data-theme="dark"] .top-files .tf-h { color: #a8d878; }');
    // (c) Kernbotschaft des Audience-Banners: Dunkelblau auf #262626 war
    //     1,35:1 - dieselbe Blau-Stufe wie die Dark-Links.
    SB.AppendLine('    :root[data-theme="dark"] .audience-hint b { color: #6cb0ff; }');
    // (d) Vorher/Nachher-Ueberschriften: rot/gruen in die Dark-Familien
    //     der zugehoerigen pre-Bloecke.
    SB.AppendLine('    :root[data-theme="dark"] .code-before h5 { color: #ff8080; }');
    SB.AppendLine('    :root[data-theme="dark"] .code-after  h5 { color: #a8d878; }');
    // (e) Konfidenz-Badges: bis 2026-08-19 die einzigen Flaechen der
    //     Befund-Tabelle ohne Dark-Regel - drei helle Inseln (#eee/#e8f0d8/
    //     #fff5d0) mitten in einer dunklen Zeile. Farbfamilie wie die
    //     Severity-Spalte, damit die Tabelle EINE Sprache spricht:
    //     8,5 / 7,2 / 5,7:1.
    SB.AppendLine('    :root[data-theme="dark"] .conf-high   { background: #1e301e; color: #a8d878; }');
    SB.AppendLine('    :root[data-theme="dark"] .conf-medium { background: #322d1c; color: #e6b45a; }');
    SB.AppendLine('    :root[data-theme="dark"] .conf-low    { background: #2c2c2c; color: #a5a5a5; }');

    // Nacharbeit der Sepia-Pruefung (2026-08-19), auf Dark angewandt:
    // die klickbaren Top-10-Zeilen hatten im Hover 2,72:1 (#06c auf
    // #262626), die Quick-Wins-Option 3,39:1 - beide jetzt >= 6:1. Die
    // qf-Zeile TRAEGT die ID, weil die Basisregel (#ruleFilter ...) mit
    // 1,1,1 jeden ID-losen Theme-Override schlaegt. Der Trennbalken der
    // Snippet-Zeilen stand mangels Override ungewollt KRAEFTIG da
    // (9,42:1, Basis-Absicht ist dezent ~1,5:1) - jetzt 1,76:1.
    // th-/Button-Hover waren von den flaechigen Theme-Regeln
    // plattgedrueckt; die vier Summary-Badges waren die letzten hellen
    // Inseln der Befund-Tabelle (dieselbe Klasse wie die conf-Badges am
    // 2026-08-19 vormittags).
    SB.AppendLine('    :root[data-theme="dark"] .top-detectors li:hover, :root[data-theme="dark"] .top-files li:hover { color: #6cb0ff; }');
    SB.AppendLine('    :root[data-theme="dark"] #ruleFilter option[value="qf"] { color: #4db8d4; }');
    SB.AppendLine('    :root[data-theme="dark"] .src-line-bar { color: #4c4c4c; }');
    SB.AppendLine('    :root[data-theme="dark"] th.sortable:hover { background: #383838; }');
    SB.AppendLine('    :root[data-theme="dark"] .tl-btn:hover { background: #3a3a3a; }');
    SB.AppendLine('    :root[data-theme="dark"] .b-err  { background: #3a2424; color: #ff9d9d; }');
    SB.AppendLine('    :root[data-theme="dark"] .b-warn { background: #38301c; color: #e6c47c; }');
    SB.AppendLine('    :root[data-theme="dark"] .b-hint { background: #243320; color: #b5dc8c; }');
    SB.AppendLine('    :root[data-theme="dark"] .b-tot  { background: #333333; color: #d0d0d0; }');

    // ---- #9e Drittes Theme: Sepia (2026-08-19) --------------------------
    // Warmes Lese-Theme als dritte Wahl neben Hell und Dunkel - der
    // Report ist langes Lesematerial, und die Wahl haengt wie bisher am
    // data-theme-Attribut (Toggle-Zyklus light -> dark -> sepia).
    // Abdeckung deckungsgleich zum Dark-Block: dieselben Flaechen,
    // dieselbe Auflage, dass JEDE Zeile ihren Selektor selbst traegt.
    // Alle TEXT-Farbpaare sind vorab nach WCAG gerechnet (>= 4,5:1;
    // schwaechstes Paar die aktive Zeilennummer mit 4,88:1), der
    // Fokus-Ring gegen alle drei Sepia-Flaechen >= 3:1. Bewusst darunter
    // liegt nur der dekorative Zeilen-Trennbalken (1,46:1) - die Basis
    // haelt ihn mit 1,54:1 genauso dezent, das ist Absicht, kein Verstoss.
    // Die #9d-Ableitung darunter filtert auf den DARK-Selektor und
    // kopiert diese Zeilen deshalb nicht in den @media-Block.
    // GRENZEN, beide bewusst: (1) ohne JavaScript ist Sepia nicht
    // erreichbar - der Zustand ohne Attribut kennt nur Basis-Hell und
    // den @media-Dark-Block; Sepia ist eine reine Opt-in-Wahl ueber den
    // Button, und der ist ohne JS ohnehin tot. (2) Der localStorage-
    // Schluessel ist mit ALT-Reports derselben Herkunft geteilt
    // (file://-Seiten teilen sich unter Chromium einen Origin): ein
    // Alt-Report der Zwei-Themes-Fassung kennt 'sepia' nicht, rendert
    // damit bei OS-Dunkel dunkel, und sein Toggle ueberschreibt den
    // Wert mit 'dark'. Selbstheilend, kein Crash - der Preis dafuer,
    // dass die Wahl ueber Reports hinweg erhalten bleibt.
    // Workbench-Token-Overrides ZUERST (wie im Dark-Block; Sepia wird
    // nie per @media abgeleitet, die Zeilenform bleibt zur Symmetrie).
    SB.AppendLine('    :root[data-theme="sepia"] { --grund: #f4ead2; --karte: #faf3e0; }');
    SB.AppendLine('    :root[data-theme="sepia"] { --tinte: #3d2e1a; --dezent: #7a6648; }');
    SB.AppendLine('    :root[data-theme="sepia"] { --rand: #d9c9a8; --akzent: #7a4a1f; }');
    SB.AppendLine('    :root[data-theme="sepia"] body { background: #f4ead2; color: #3d2e1a; }');
    SB.AppendLine('    :root[data-theme="sepia"] th { background: #ead9b8; box-shadow: inset 0 -1px 0 #d9c9a8; }');
    SB.AppendLine('    :root[data-theme="sepia"] .code-before h5 { background: #f0d5c6; }');
    SB.AppendLine('    :root[data-theme="sepia"] .code-after h5 { background: #e0e4bf; }');
    SB.AppendLine('    :root[data-theme="sepia"] a { color: #8a4a00; }');
    SB.AppendLine('    :root[data-theme="sepia"] .meta { color: #6b5942; }');
    SB.AppendLine('    :root[data-theme="sepia"] th, :root[data-theme="sepia"] td { border-bottom-color: #d8c7a4; }');
    SB.AppendLine('    :root[data-theme="sepia"] th { background: #eadcba; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.err  { background: #f2d9cb; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.readerr { background: #f2d9cb; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.warn { background: #f0e2bd; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.hint { background: #e5e6c6; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.err  td.sev { color: #a81c00; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.readerr td.sev { color: #a81c00; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.warn td.sev { color: #7d5200; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.hint td.sev { color: #47661a; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.finding:hover { filter: brightness(0.96); }');
    SB.AppendLine('    :root[data-theme="sepia"] .code-block pre { background: #ece0bf; color: #33270f; }');
    SB.AppendLine('    :root[data-theme="sepia"] .code-before pre { background: #f0d5c6; color: #7a2810; }');
    SB.AppendLine('    :root[data-theme="sepia"] .code-after  pre { background: #e0e4bf; color: #324c10; }');
    SB.AppendLine('    :root[data-theme="sepia"] .src-snippet { background: #ece0bf; border-color: #c9b78d; }');
    SB.AppendLine('    :root[data-theme="sepia"] .chart-box, :root[data-theme="sepia"] .top-detectors, :root[data-theme="sepia"] .top-files, :root[data-theme="sepia"] .audience-hint { background: #eee2c2; border-color: #c9b78d; color: #3d2e1a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .chart-box h3, :root[data-theme="sepia"] .top-detectors h2, :root[data-theme="sepia"] .top-files h2 { color: #5a4527; }');
    SB.AppendLine('    :root[data-theme="sepia"] .cbar-track { background: #d8c7a4; }');
    SB.AppendLine('    :root[data-theme="sepia"] .hint-desc { color: #5f4d33; }');
    SB.AppendLine('    :root[data-theme="sepia"] .donut-total { fill: #3d2e1a; }');
    SB.AppendLine('    :root[data-theme="sepia"] input, :root[data-theme="sepia"] select, :root[data-theme="sepia"] .tl-btn { background: #ece0bf; color: #3d2e1a; border-color: #b6a27a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .num { color: #55432a; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.finding td.toggle { color: #6b5942; }');
    SB.AppendLine('    :root[data-theme="sepia"] tr.finding.open td.toggle { color: #3d2e1a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .controls label { color: #55432a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .controls .hint { color: #6b5942; }');
    SB.AppendLine('    :root[data-theme="sepia"] .controls .row-count { color: #3d2e1a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .trunc-banner { background: #f2e4c9; border-color: #a5732a; color: #4a3413; }');
    SB.AppendLine('    :root[data-theme="sepia"] th.sortable .sort-ind { color: #6b5942; }');
    SB.AppendLine('    :root[data-theme="sepia"] th.sortable.sort-asc .sort-ind::before, :root[data-theme="sepia"] th.sortable.sort-desc .sort-ind::before { color: #3d2e1a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .top-detectors .td-count { color: #6b5942; }');
    SB.AppendLine('    :root[data-theme="sepia"] .top-detectors .td-qf { color: #8a4a00; }');
    SB.AppendLine('    :root[data-theme="sepia"] .cbar-num { color: #6b5942; }');
    SB.AppendLine('    :root[data-theme="sepia"] .src-line-num { color: #6b5942; }');
    SB.AppendLine('    :root[data-theme="sepia"] .src-snippet-hdr { color: #6b5942; }');
    SB.AppendLine('    :root[data-theme="sepia"] .rule-example-note { color: #6b5942; }');
    SB.AppendLine('    :root[data-theme="sepia"] .top-files .tf-score { color: #3d2e1a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .kbd-help { background: #eee2c2; color: #3d2e1a; border-color: #b6a27a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .kbd-help h3 { color: #8a4a00; }');
    SB.AppendLine('    :root[data-theme="sepia"] .kbd-help kbd { background: #e0d2ac; color: #3d2e1a; border-color: #a08a5e; }');
    SB.AppendLine('    :root[data-theme="sepia"] .kbd-help-close { color: #55432a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .src-line-active { background: #ecd9a2; }');
    SB.AppendLine('    :root[data-theme="sepia"] .src-line-active .src-line-num, :root[data-theme="sepia"] .src-line-active .src-line-bar { color: #7d5200; }');
    SB.AppendLine('    :root[data-theme="sepia"] .top-files .tf-e { color: #a81c00; }');
    SB.AppendLine('    :root[data-theme="sepia"] .top-files .tf-w { color: #7d5200; }');
    SB.AppendLine('    :root[data-theme="sepia"] .top-files .tf-h { color: #47661a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .audience-hint b { color: #8a4a00; }');
    SB.AppendLine('    :root[data-theme="sepia"] .code-before h5 { color: #8b2513; }');
    SB.AppendLine('    :root[data-theme="sepia"] .code-after  h5 { color: #3c5a10; }');
    SB.AppendLine('    :root[data-theme="sepia"] .sec-panel { background: #f2d9cb; border-color: #b0472a; color: #5c281a; }');
    SB.AppendLine('    :root[data-theme="sepia"] .sec-panel b { color: #8a2f16; }');
    SB.AppendLine('    :root[data-theme="sepia"] .base-summary { color: #6b5942; }');
    SB.AppendLine('    :root[data-theme="sepia"] .conf-high   { background: #e0e4bf; color: #324c10; }');
    SB.AppendLine('    :root[data-theme="sepia"] .conf-medium { background: #f0e2bd; color: #6e4a00; }');
    SB.AppendLine('    :root[data-theme="sepia"] .conf-low    { background: #e7dcc0; color: #55452e; }');

    // Nacharbeit der adversarischen Pruefung (4 Majors): der globale
    // Fokus-Ring #4a90e2 fiel auf den warmen Flaechen unter 3:1
    // (2,51-2,75) - Sepia ist das einzige Theme, das ihn umfaerben muss.
    // li:hover 4,32->5,32; qf-Option mit ID-Spezifitaet 3,13->5,51;
    // Trennbalken von unsichtbar (1,22) auf Basis-Dezenz 1,46; die
    // cbar-Fuellung stand mit 1,65:1 auf dem abgedunkelten Track
    // (jetzt 3,12); Hover-Stufen und Badges wie im Dark-Block.
    SB.AppendLine('    :root[data-theme="sepia"] *:focus-visible { outline-color: #8a4a00; }');
    SB.AppendLine('    :root[data-theme="sepia"] .top-detectors li:hover, :root[data-theme="sepia"] .top-files li:hover { color: #8a4a00; }');
    SB.AppendLine('    :root[data-theme="sepia"] #ruleFilter option[value="qf"] { color: #00606e; }');
    SB.AppendLine('    :root[data-theme="sepia"] .src-line-bar { color: #cdb98e; }');
    SB.AppendLine('    :root[data-theme="sepia"] th.sortable:hover { background: #e2d2a8; }');
    SB.AppendLine('    :root[data-theme="sepia"] .tl-btn:hover { background: #e4d6ae; }');
    SB.AppendLine('    :root[data-theme="sepia"] .cbar-fill { background: #4a7096; }');
    SB.AppendLine('    :root[data-theme="sepia"] .b-err  { background: #f2d9cb; color: #8b2513; }');
    SB.AppendLine('    :root[data-theme="sepia"] .b-warn { background: #f0e2bd; color: #6e4a00; }');
    SB.AppendLine('    :root[data-theme="sepia"] .b-hint { background: #e0e4bf; color: #324c10; }');
    SB.AppendLine('    :root[data-theme="sepia"] .b-tot  { background: #e7dcc0; color: #3d2e1a; }');

    // ---- #9d Dark-Mode auch OHNE JavaScript (Review 2026-08-19) ---------
    // Bis hierher haengt der gesamte Dark-Block an data-theme, und gesetzt
    // wird das Attribut erst vom Script am Ende des <body>. Fuer einen
    // Nutzer mit OS-Dunkelmodus heisst das: der Report baut sich WEISS auf
    // und kippt erst am Schluss um (bei grossen Berichten sichtbar als
    // Blitz) - und ohne JavaScript bleibt er dauerhaft hell, obwohl die
    // Regeln alle da sind.
    //
    // Der Kommentar an #9 begruendete das mit "keine @media-Duplikation".
    // Das Ziel bleibt richtig, der Schluss war falsch: es gibt hier keine
    // zweite Pflegestelle. Der Block unten wird AUS DEM SOEBEN ERZEUGTEN
    // CSS abgeleitet - jede Zeile, die den Dark-Selektor traegt, kommt mit
    // ausgetauschtem Wurzel-Guard noch einmal. Wer oben eine Dark-Regel
    // ergaenzt, hat sie hier automatisch mit.
    //
    // Der Guard ist ':root:not([data-theme="light"]):not([data-theme="sepia"])':
    // er greift, solange der Nutzer NICHT ausdruecklich ein helles
    // Theme (light oder sepia) gewaehlt hat. Mit ZWEI :not() hat der
    // Guard die Spezifitaet 0,3,0 (jedes :not zaehlt sein Argument mit)
    // gegen 0,2,0 der data-theme-Regeln - er gewinnt bei OS-Dunkel also
    // per SPEZIFITAET, nicht per Reihenfolge; harmlos, weil sein Inhalt
    // die Byte-Kopie der Dark-Regeln ist und explizite Wahlen per
    // Matching ausgeschlossen sind. Wer das vierte Theme anlegt, hebt
    // die Spezifitaet mit dem naechsten :not() weiter an - eine kuenftige
    // 0,2,0-Regel, die der Guard NICHT ausschliesst, verliert bei
    // OS-Dunkel unabhaengig von ihrer Position.
    //
    // Ableitbar ist das nur, weil JEDE Dark-Zeile ihren Selektor selbst
    // traegt, auch die Fortsetzungszeilen mehrteiliger Selektorlisten.
    // Wer eine Dark-Regel ueber zwei Zeilen bricht, MUSS den Selektor in
    // beiden wiederholen - sonst faellt die Fortsetzung hier heraus und
    // die Regel wird im Media-Block syntaktisch kaputt.
    DarkAuto := TStringList.Create;
    try
      DarkAuto.Text := SB.ToString;   // bis hier nur <head> und CSS
      for i := DarkAuto.Count - 1 downto 0 do
      begin
        if Pos(':root[data-theme="dark"]', DarkAuto[i]) = 0 then
        begin
          DarkAuto.Delete(i);
        end
        else
        begin
          // Seit dem Sepia-Theme schliesst der Guard JEDE explizite
          // Nicht-Dark-Wahl aus, nicht nur 'light': sonst wuerde ein
          // OS im Dunkelmodus die ausdrueckliche Sepia-Wahl mit den
          // Dark-Regeln ueberschreiben - dieselbe Fehlerklasse, gegen
          // die der Guard gebaut wurde. Wer ein VIERTES Theme anlegt,
          // MUSS hier ein weiteres :not() ergaenzen.
          DarkAuto[i] := StringReplace(DarkAuto[i],
            ':root[data-theme="dark"]',
            ':root:not([data-theme="light"]):not([data-theme="sepia"])',
            [rfReplaceAll]);
        end;
      end;
      if DarkAuto.Count > 0 then
      begin
        SB.AppendLine('    @media (prefers-color-scheme: dark) {');
        SB.Append(DarkAuto.Text);
        SB.AppendLine('    }');
      end;
    finally
      DarkAuto.Free;
    end;

    SB.AppendLine('  </style>');
    // Anti-Blitz (Pruefung 2026-08-19): die gespeicherte Theme-Wahl muss
    // VOR dem ersten Paint am <html>-Element stehen. Das grosse Skript am
    // Body-Ende reicht nicht - bis dahin hat der abgeleitete @media-Block
    // laengst gemalt: Light-/Sepia-Waehler auf Dunkel-OS sahen den Report
    // erst dunkel aufbauen und umkippen, Dark-Waehler auf Hell-OS
    // umgekehrt weiss. Whitelist statt Blindanwendung, damit ein
    // korrupter localStorage-Wert nicht als Attribut-Muell endet.
    // Absichtlich winzig und try/catch-gekapselt: scheitert es, gilt
    // wieder der bisherige Weg (Body-Skript + @media).
    SB.AppendLine('  <script>try{var t=localStorage.getItem("sca-html-theme");');
    SB.AppendLine('  if(["light","dark","sepia"].indexOf(t)>=0)');
    SB.AppendLine('    document.documentElement.setAttribute("data-theme",t);}catch(e){}</script>');
    SB.AppendLine('</head>');
    SB.AppendLine('<body>');
    // Dunkler Workbench-Kopf (07.09.): Titel + Meta-Zeile im
    // header.kopf-Balken, der restliche Inhalt in <main> (traegt das
    // Seiten-Padding; body ist seit dem Token-Umbau randlos).
    SB.AppendLine('<header class="kopf">');
    SB.Append    ('  <h1>'); SB.Append(HtmlEscape(Title)); SB.AppendLine('</h1>');
    // meta-Zeile mit zwei i18n-Spans + datums-Daten als Attribute, damit
    // applyLanguage die "Erstellt:" / "Datei:"-Labels neu rendern kann
    // (die Werte selbst sind dynamisch und stehen in data-* drin).
    // Deterministischer Report-Zeitstempel (#2): einmal berechnen, fuer
    // data-when, das lesbare Datum UND generatedAt im JSON-Meta-Block nutzen.
    // Mit SCA_REPORT_TIMESTAMP kann CI den Wert pinnen (byte-stabiles Diff).
    WhenStr := ReportTimestamp('yyyy-mm-dd hh:nn');
    SB.Append    ('  <div class="meta"><span data-i18n="meta-created" data-when="');
    SB.Append    (HtmlEscape(WhenStr));
    SB.Append    ('">Erstellt: ');
    SB.Append    (HtmlEscape(WhenStr));
    SB.Append    ('</span>');
    // Audit-Header (#10): Tool + Version, dann Scope (Fund-/Datei-Zahl).
    SB.Append    (' &middot; <span data-i18n="meta-tool" data-tool="');
    SB.Append    (HtmlEscape(TOOL_NAME + ' ' + SCA_VERSION));
    SB.Append    ('">Tool: ');
    SB.Append    (HtmlEscape(TOOL_NAME + ' ' + SCA_VERSION));
    SB.Append    ('</span>');
    SB.Append    (' &middot; <span data-i18n="meta-scope" data-total="');
    SB.Append    (IntToStr(nTotal));
    SB.Append    ('" data-files="');
    SB.Append    (IntToStr(Files.Count));
    SB.Append    ('">');
    SB.Append    (IntToStr(nTotal));
    SB.Append    (' Funde in ');
    SB.Append    (IntToStr(Files.Count));
    SB.Append    (' Dateien</span>');
    if SourceFile <> '' then
    begin
      SB.Append('  &middot; <span data-i18n="meta-file" data-file="');
      SB.Append(HtmlEscape(SourceFile));
      SB.Append('">Datei: ');
      SB.Append(HtmlEscape(SourceFile));
      SB.Append('</span>');
    end;
    SB.AppendLine('</div>');
    SB.AppendLine('</header>');
    SB.AppendLine('<main>');

    // Maschinenlesbarer Meta-Block (#10) - kein Rendering (application/json),
    // nur zum Parsen durch die Pipeline. generatedAt = derselbe deterministische
    // Zeitstempel wie data-when. Werte via JsonEscape (RFC 8259).
    SB.Append    ('  <script type="application/json" id="sca-meta">');
    SB.Append    ('{"tool":"');
    SB.Append    (JsonForScript(TOOL_NAME));
    SB.Append    ('","version":"');
    SB.Append    (JsonForScript(SCA_VERSION));
    SB.Append    ('","generatedAt":"');
    SB.Append    (JsonForScript(WhenStr));
    SB.Append    ('","profile":"');
    SB.Append    (JsonForScript(AProfile));  // AD1: leer = kein Profilfilter
    SB.Append    ('","counts":{"total":');
    SB.Append    (IntToStr(nTotal));
    SB.Append    (',"error":');
    SB.Append    (IntToStr(nErr));
    SB.Append    (',"warning":');
    SB.Append    (IntToStr(nWarn));
    SB.Append    (',"hint":');
    SB.Append    (IntToStr(nHint));
    SB.Append    ('},"files":');
    SB.Append    (IntToStr(Files.Count));
    SB.AppendLine('}</script>');

    // Health-Score-Panel (#5): grosse Kennzahl + Ampel + Klartext-Satz.
    // Alles server-seitig (deterministisch); data-i18n laesst applyLanguage
    // Label/Status/Satz spaeter uebersetzen (dynamische Werte in data-*).
    SB.Append    ('  <div class="health-panel health-');
    SB.Append    (HealthLevel);
    SB.AppendLine('">');
    SB.AppendLine('    <div class="health-badge">');
    SB.AppendLine('      <span class="health-label" data-i18n="health-label">Gesundheitswert</span>');
    SB.Append    ('      <span class="health-num">');
    SB.Append    (IntToStr(HealthScore));
    SB.AppendLine('</span>');
    SB.Append    ('      <span class="health-status" data-i18n="health-');
    SB.Append    (HealthLevel);
    SB.Append    ('">');
    if HealthLevel = 'green' then
      SB.Append('Gesund')
    else if HealthLevel = 'yellow' then
      SB.Append('Achtung')
    else
      SB.Append('Kritisch');
    SB.AppendLine('</span>');
    SB.AppendLine('    </div>');
    SB.Append    ('    <div class="health-line" data-i18n="health-summary" data-nerr="');
    SB.Append    (IntToStr(nErr));
    SB.Append    ('" data-nwarn="');
    SB.Append    (IntToStr(nWarn));
    SB.Append    ('" data-nfiles="');
    SB.Append    (IntToStr(Files.Count));
    SB.Append    ('" data-topcat="');
    SB.Append    (HtmlEscape(TopCat));
    SB.Append    ('">');
    SB.Append    (IntToStr(nErr));
    SB.Append    (' Fehler, ');
    SB.Append    (IntToStr(nWarn));
    SB.Append    (' Warnungen in ');
    SB.Append    (IntToStr(Files.Count));
    SB.Append    (' Dateien; Schwerpunkt <b>');
    SB.Append    (HtmlEscape(TopCat));
    SB.AppendLine('</b></div>');
    SB.AppendLine('  </div>');

    // #6: Uebersicht-Charts - Severity-Donut (Inline-SVG) + Kategorie-Balken.
    // Serverseitig, DETERMINISTISCH (nur Integer via pathLength=100 -> keine
    // Float/Locale-Dezimaltrenner-Fallen), self-contained (kein JS/CDN). Die
    // Legende traegt die exakten Counts (Daten unabhaengig von der Geometrie).
    if nTotal > 0 then
    begin
      var DoffWarn := Round(nErr / nTotal * 100);          // Start-% Warnungen
      var DoffHint := Round((nErr + nWarn) / nTotal * 100); // Start-% Hinweise
      var DdErr  := DoffWarn;               // Segment-Laenge Fehler (%)
      var DdWarn := DoffHint - DoffWarn;    // Warnungen
      var DdHint := 100 - DoffHint;         // Hinweise (Rest schliesst den Ring)
      SB.AppendLine('  <div class="chart-panel">');
      SB.AppendLine('    <div class="chart-box">');
      SB.AppendLine('      <h3 data-i18n="chart-sev-title">Schweregrad-Verteilung</h3>');
      SB.AppendLine('      <div class="donut-wrap">');
      SB.AppendLine('      <svg viewBox="0 0 120 120" class="donut" role="img" aria-label="Schweregrad-Verteilung" data-i18n-aria="chart-sev-title">');
      SB.AppendLine('        <circle cx="60" cy="60" r="45" fill="none" stroke="#eee" stroke-width="18"/>');
      if nErr > 0 then
      begin
        SB.Append('        <circle cx="60" cy="60" r="45" fill="none" stroke="#E81123" stroke-width="18" pathLength="100" transform="rotate(-90 60 60)" stroke-dasharray="');
        SB.Append(IntToStr(DdErr)); SB.Append(' '); SB.Append(IntToStr(100 - DdErr));
        SB.AppendLine('" stroke-dashoffset="0"/>');
      end;
      if nWarn > 0 then
      begin
        SB.Append('        <circle cx="60" cy="60" r="45" fill="none" stroke="#FF8C00" stroke-width="18" pathLength="100" transform="rotate(-90 60 60)" stroke-dasharray="');
        SB.Append(IntToStr(DdWarn)); SB.Append(' '); SB.Append(IntToStr(100 - DdWarn));
        SB.Append('" stroke-dashoffset="-'); SB.Append(IntToStr(DoffWarn)); SB.AppendLine('"/>');
      end;
      if nHint > 0 then
      begin
        SB.Append('        <circle cx="60" cy="60" r="45" fill="none" stroke="#0078D4" stroke-width="18" pathLength="100" transform="rotate(-90 60 60)" stroke-dasharray="');
        SB.Append(IntToStr(DdHint)); SB.Append(' '); SB.Append(IntToStr(100 - DdHint));
        SB.Append('" stroke-dashoffset="-'); SB.Append(IntToStr(DoffHint)); SB.AppendLine('"/>');
      end;
      SB.Append('        <text x="60" y="66" text-anchor="middle" class="donut-total">');
      SB.Append(IntToStr(nTotal)); SB.AppendLine('</text>');
      SB.AppendLine('      </svg>');
      SB.AppendLine('      <div class="chart-legend">');
      SB.Append('        <span><i style="background:#E81123"></i><span data-i18n="sev-err">Fehler</span> '); SB.Append(IntToStr(nErr)); SB.AppendLine('</span>');
      SB.Append('        <span><i style="background:#FF8C00"></i><span data-i18n="sev-warn">Warnungen</span> '); SB.Append(IntToStr(nWarn)); SB.AppendLine('</span>');
      SB.Append('        <span><i style="background:#0078D4"></i><span data-i18n="sev-hint">Hinweise</span> '); SB.Append(IntToStr(nHint)); SB.AppendLine('</span>');
      SB.AppendLine('      </div>');
      SB.AppendLine('      </div>');
      SB.AppendLine('    </div>');
      if (KindPairs <> nil) and (KindPairs.Count > 0) then
      begin
        var MaxCnt := KindPairs[0].Value;   // KindPairs ist absteigend sortiert
        if MaxCnt < 1 then MaxCnt := 1;
        SB.AppendLine('    <div class="chart-box chart-bars">');
        SB.AppendLine('      <h3 data-i18n="chart-cat-title">Top-Kategorien</h3>');
        for i := 0 to Min(8, KindPairs.Count) - 1 do
        begin
          var W := Round(KindPairs[i].Value / MaxCnt * 180);
          if W < 2 then W := 2;
          SB.Append('      <div class="cbar"><span class="cbar-lbl">');
          SB.Append(HtmlEscape(KindName(KindPairs[i].Key)));
          SB.Append('</span><span class="cbar-track"><span class="cbar-fill" style="width:');
          SB.Append(IntToStr(W));
          SB.Append('px"></span></span><span class="cbar-num">');
          SB.Append(IntToStr(KindPairs[i].Value));
          SB.AppendLine('</span></div>');
        end;
        SB.AppendLine('    </div>');
      end;
      SB.AppendLine('  </div>');
    end;

    // #14 Security-Sektion: hebt den sonst zwischen Code-Smells vergrabenen
    // Sicherheits-Cluster hervor (nur wenn Security-Funde da sind). Der Button
    // aktiviert den bestehenden sec-Filter (#3) im Regel-Dropdown.
    if SecCount > 0 then
    begin
      SB.Append('  <div class="sec-panel"><span class="sec-panel-icon">&#128274;</span> ');
      SB.Append('<span data-i18n="sec-panel-lbl">Security-relevante Funde</span>: <b>');
      SB.Append(IntToStr(SecCount));
      SB.AppendLine('</b> &middot; <button class="tl-btn" id="btnShowSec" data-i18n="sec-panel-btn">nur Security zeigen</button></div>');
    end;

    // Audience-Hint: macht im Brief sichtbar fuer welche Rolle der Report
    // optimiert ist. Tech-Lead / Senior-Dev brauchen die Top-Detektoren
    // (Volumen) plus Severity-Sortierung (Risiko) - genau das ist der
    // Aufbau dieser Seite. Volltext wird im I18N-Dict gehalten -
    // data-i18n=audience-hint laesst applyLanguage den kompletten HTML-
    // Block durch T() schreiben.
    // DOM-Vorgaben dieser Seite: Umlaute als HTML-Entities (die Quelle
    // bleibt ASCII, im Markup sind Entities gueltig), Wortwahl wie der
    // de-Block des I18N-Woerterbuchs (Fund, Schweregrad, unpersoenlich -
    // i18n-Luecken 2026-11-03, C13).
    SB.AppendLine('  <div class="audience-hint" data-i18n="audience-hint">');
    SB.AppendLine('    <b>Optimiert f&uuml;r Tech-Lead / Senior-Dev Review</b> ' +
                  '&middot; Refactoring-Priorisierung. ' +
                  'Oben mit den Top-Detektoren beginnen (gr&ouml;&szlig;tes Volumen, ' +
                  '<span class="td-qf">QF</span> = Quick-Fix vorhanden); ' +
                  'die Tabelle ist nach Schweregrad sortiert (Fehler &rarr; Hinweis).');
    SB.AppendLine('  </div>');

    // Header-Actions: zwei Tech-Lead-Tools direkt unter dem Hint.
    //   * Sprint-Liste kopieren: erzeugt Markdown-Liste der Top-Befunde fuer
    //     Issue-Tracker (Linear/Jira). Nutzt aktuell sichtbaren Scope (also
    //     Datei/Severity/Profile-Filter werden respektiert).
    //   * Shortcuts: oeffnet Hilfe-Overlay mit Tastatur-Bindings.
    SB.AppendLine('  <div class="header-actions">');
    SB.AppendLine('    <button class="tl-btn" id="btnSprintCopy" ' +
                  'data-i18n="btn-sprint" data-i18n-title="ttl-sprint" ' +
                  'title="Sichtbare Top-Funde als Markdown-Liste in die Zwischenablage">' +
                  '&#128203; Sprint-Liste kopieren</button>');
    SB.AppendLine('    <button class="tl-btn" id="btnShareLink" ' +
                  'data-i18n="btn-share" data-i18n-title="ttl-share" ' +
                  'title="Aktuelle Filter-Sicht als URL in die Zwischenablage (zum Teilen)">' +
                  '&#128279; Sicht teilen</button>');
    SB.AppendLine('    <button class="tl-btn secondary" id="btnKbdHelp" ' +
                  'data-i18n="btn-kbd" data-i18n-title="ttl-kbd" ' +
                  'title="Tastatur-Shortcuts anzeigen (?)">&#9000; Shortcuts</button>');
    // Theme/Baseline: bis 2026-11-03 ohne i18n-Schluessel, also in jeder
    // Sprache deutsch. Muster wie Sprint/Teilen/Shortcuts: data-i18n fuer
    // den Text, data-i18n-title fuer den Tooltip, data-i18n-aria fuer das
    // aria-label. Der Text von "Baseline laden" steht in einem eigenen
    // span: applyLanguage setzt innerHTML, und am label haengt das
    // versteckte file-input - ein innerHTML am label loeschte es.
    // Theme-Woerter aus TWorkbenchI18n (wie die Workbench-Seiten).
    SB.AppendLine('    <button class="tl-btn secondary" id="btnTheme" ' +
                  'data-i18n="btn-theme" data-i18n-title="ttl-theme" data-i18n-aria="aria-theme" ' +
                  'title="' + TWorkbenchI18n.T(wtThemaWechseln, 'de') + '" ' +
                  'aria-label="' + TWorkbenchI18n.T(wtThema, 'de') + '">&#9681; ' +
                  TWorkbenchI18n.T(wtThema, 'de') + '</button>');
    SB.AppendLine('    <button class="tl-btn secondary" id="btnBaseSave" ' +
                  'data-i18n="btn-base-save" data-i18n-title="ttl-base-save" ' +
                  'title="Aktuelle Funde als Baseline-JSON speichern (Download)">&#128190; Baseline speichern</button>');
    SB.AppendLine('    <label class="tl-btn secondary" id="btnBaseLoad" ' +
                  'data-i18n-title="ttl-base-load" ' +
                  'title="Baseline-JSON laden und Funde als neu/bestehend/behoben markieren">' +
                  '<span data-i18n="btn-base-load">&#128193; Baseline laden</span><input type="file" id="baseFile" accept=".json,application/json" style="display:none"></label>');
    SB.AppendLine('  </div>');

    SB.AppendLine('  <div class="summary">');
    // Klickbare Severity-Badges - data-sev gibt den Wert fuer den JS-Filter
    // ("err"/"warn"/"hint"/"" fuer alle). Counts haben eigene IDs, damit
    // applyFilter() sie live updaten kann wenn Datei-/Rule-Filter wechseln
    // (Severity-Klick selbst aendert die Counts NICHT - sie zeigen immer
    // den Master-Scope, sonst wuerden die anderen Badges auf 0 fallen
    // sobald man eine Severity klickt).
    SB.AppendLine('    <div class="badge b-err sev-filter" data-sev="err"><b id="count-err">'   + IntToStr(nErr)  + '</b><span data-i18n="sev-err">Fehler</span></div>');
    SB.AppendLine('    <div class="badge b-warn sev-filter" data-sev="warn"><b id="count-warn">' + IntToStr(nWarn) + '</b><span data-i18n="sev-warn">Warnungen</span></div>');
    SB.AppendLine('    <div class="badge b-hint sev-filter" data-sev="hint"><b id="count-hint">' + IntToStr(nHint) + '</b><span data-i18n="sev-hint">Hinweise</span></div>');
    SB.AppendLine('    <div class="badge b-tot sev-filter sev-active" data-sev=""><b id="count-tot">'   + IntToStr(nTotal)+ '</b><span data-i18n="sev-total">Gesamt</span></div>');
    SB.AppendLine('  </div>');

    // Top-Detektoren-Panel - zeigt die Top-N Detektoren nach Befund-Anzahl.
    // Klick auf einen Eintrag setzt den Rule-Filter auf "nur dieser Detektor"
    // (data-rule-Match via "kind:<Name>"). Liste ist absteigend nach Count.
    if (KindPairs <> nil) and (KindPairs.Count > 0) then
    begin
      SB.AppendLine('  <div class="top-detectors">');
      // Top-N-Heading mit i18n: applyLanguage liest data-top-n und data-top-total
      // und baut den Heading-Text aus dem Template fuer die Sprache zusammen.
      SB.Append    ('    <h2 data-i18n="hdr-top-detectors" data-top-n="');
      SB.Append    (IntToStr(Min(TOP_DETECTORS_N, KindPairs.Count)));
      SB.Append    ('" data-top-total="');
      SB.Append    (IntToStr(KindPairs.Count));
      SB.Append    ('">Top ');
      SB.Append    (IntToStr(Min(TOP_DETECTORS_N, KindPairs.Count)));
      SB.Append    (' Detektoren (von ');
      SB.Append    (IntToStr(KindPairs.Count));
      SB.AppendLine(')</h2>');
      SB.AppendLine('    <ol>');
      for i := 0 to Min(TOP_DETECTORS_N, KindPairs.Count) - 1 do
      begin
        var KindNm := KindName(KindPairs[i].Key);
        var HasQf  := KindPairs[i].Key in HelpKinds;
        SB.Append('      <li data-kind="');
        SB.Append(HtmlEscape(KindNm));
        SB.Append('"><span class="td-name">');
        SB.Append(HtmlEscape(KindNm));
        SB.Append('</span> <span class="td-count">');
        SB.Append(IntToStr(KindPairs[i].Value));
        SB.Append('</span>');
        if HasQf then
          SB.Append(' <span class="td-qf" data-i18n-title="ttl-qf" title="Quick-Fix verf&uuml;gbar (Gl&uuml;hbirne / Ctrl+Alt+F im IDE-Plugin mit reDelphix)">QF</span>');
        SB.AppendLine('</li>');
      end;
      SB.AppendLine('    </ol>');
      SB.AppendLine('  </div>');
    end;

    // Aggregierter Regel-Report (2026-08-26): eine Zeile JE REGEL, ALLE
    // Regeln (nicht Top-N) - die Frage "was meldet dieser Scan" ist damit
    // auf einen Blick beantwortet, auch wenn die Fundtabelle 800k Zeilen
    // haette. Reihenfolge = KindPairs (bereits absteigend nach Anzahl
    // sortiert), also deterministisch und ohne zweite Sortierung.
    // <details> zugeklappt: der Block ist Zusatzinformation und soll den
    // Bericht oben nicht aufblaehen. Kosten im Dokument: ~1 Zeile je
    // Regel (144 auf dem Referenzkorpus), unabhaengig von der Fundzahl.
    if (KindPairs <> nil) and (KindPairs.Count > 0) then
    begin
      SB.AppendLine('  <details class="rule-report">');
      SB.Append    ('    <summary data-i18n="hdr-rule-report" data-rules="');
      SB.Append    (IntToStr(KindPairs.Count));
      SB.Append    ('" data-total="');
      SB.Append    (IntToStr(nTotal));
      SB.Append    ('">Regel-Report: ');
      SB.Append    (IntToStr(KindPairs.Count));
      SB.Append    (' Regeln, ');
      SB.Append    (IntToStr(nTotal));
      SB.AppendLine(' Funde</summary>');
      SB.AppendLine('    <table class="rule-table">');
      SB.AppendLine('      <thead><tr>');
      SB.AppendLine('        <th data-i18n="rr-rule">Regel</th>');
      SB.AppendLine('        <th data-i18n="rr-detector">Detektor</th>');
      SB.AppendLine('        <th class="num" data-i18n="rr-total">Summe</th>');
      SB.AppendLine('        <th class="num" data-i18n="sev-err">Fehler</th>');
      SB.AppendLine('        <th class="num" data-i18n="sev-warn">Warnungen</th>');
      SB.AppendLine('        <th class="num" data-i18n="sev-hint">Hinweise</th>');
      SB.AppendLine('        <th class="num" data-i18n="rr-conf-high">hoch</th>');
      SB.AppendLine('        <th class="num" data-i18n="rr-conf-med">mittel</th>');
      SB.AppendLine('        <th class="num" data-i18n="rr-share">Anteil</th>');
      // Editorhilfen (Nico 2026-10-29): eigene Spalte nur mit
      // AOptions.EditorHelp - ohne bleibt die Tabelle Zeichen fuer
      // Zeichen die alte.
      if AOptions.EditorHelp then
        SB.AppendLine('        <th data-i18n="rr-eh">'
          + TWorkbenchI18n.T(wtEditorhilfen, 'de') + '</th>');
      SB.AppendLine('      </tr></thead>');
      SB.AppendLine('      <tbody>');
      for i := 0 to KindPairs.Count - 1 do
      begin
        if not RuleAgg.TryGetValue(KindPairs[i].Key, CurAgg) then Continue;
        var KindNm := KindName(KindPairs[i].Key);
        SB.Append('        <tr data-kind="');
        SB.Append(HtmlEscape(KindNm));
        SB.Append('"><td class="rr-id">');
        SB.Append(HtmlEscape(TRuleCatalog.GetRuleCanonical(
                    KindPairs[i].Key).ID));
        SB.Append('</td><td>');
        SB.Append(HtmlEscape(KindNm));
        SB.Append('</td><td class="num"><b>');
        SB.Append(IntToStr(CurAgg.N));
        SB.Append('</b></td><td class="num rr-e">');
        SB.Append(IntToStr(CurAgg.Err));
        SB.Append('</td><td class="num rr-w">');
        SB.Append(IntToStr(CurAgg.Warn));
        SB.Append('</td><td class="num rr-h">');
        SB.Append(IntToStr(CurAgg.Hint));
        SB.Append('</td><td class="num">');
        SB.Append(IntToStr(CurAgg.CHigh));
        SB.Append('</td><td class="num">');
        SB.Append(IntToStr(CurAgg.CMed));
        SB.Append('</td><td class="num rr-share">');
        // Ganzzahl-Promille -> "x,y %" ohne Float/Locale-Falle (dieselbe
        // Regel wie beim Donut: kein Dezimaltrenner aus der Laufzeit).
        if nTotal > 0 then
        begin
          var Promille := Round(CurAgg.N * 1000 / nTotal);
          SB.Append(IntToStr(Promille div 10));
          SB.Append(',');
          SB.Append(IntToStr(Promille mod 10));
          SB.Append(' %');
        end
        else
          SB.Append('-');
        SB.Append('</td>');
        // Die Liste steht HIER einmal je Regel; die Fundzeilen verweisen
        // nur darauf (data-eh), openDrawer klont sie in die Details.
        if AOptions.EditorHelp then
        begin
          SB.Append('<td class="rr-eh">');
          SB.Append(HelpHtml[KindPairs[i].Key].Liste);
          SB.Append('</td>');
        end;
        SB.AppendLine('</tr>');
      end;
      SB.AppendLine('      </tbody>');
      SB.AppendLine('    </table>');
      SB.AppendLine('  </details>');
    end;

    // Top-Dateien-Risiko-Ranking (#11): analog zum Detektoren-Panel, aber
    // absteigend nach gewichtetem Score (Err*100+Warn*10+Hint). Klick setzt
    // den Datei-Filter (dispatch 'change' -> gleicher Handler wie das Dropdown).
    // Nur im Repo-Modus (SourceFile=''); im Einzeldatei-Modus waere ein
    // Datei-Ranking redundant. Ausgabe ueber die vorsortierte FileRank-Liste.
    if (SourceFile = '') and (FileRank <> nil) and (FileRank.Count > 0) then
    begin
      SB.AppendLine('  <div class="top-files">');
      SB.Append    ('    <h2 data-i18n="hdr-top-files" data-top-n="');
      SB.Append    (IntToStr(Min(TOP_FILES_N, FileRank.Count)));
      SB.Append    ('" data-top-total="');
      SB.Append    (IntToStr(FileRank.Count));
      SB.Append    ('">Top ');
      SB.Append    (IntToStr(Min(TOP_FILES_N, FileRank.Count)));
      SB.Append    (' Risiko-Dateien (von ');
      SB.Append    (IntToStr(FileRank.Count));
      SB.AppendLine(')</h2>');
      SB.AppendLine('    <ol>');
      for i := 0 to Min(TOP_FILES_N, FileRank.Count) - 1 do
      begin
        var FName := FileRank[i].Key;
        var FSc   := FileRank[i].Value;
        var FAg   : TFileAgg;
        if not FileAgg.TryGetValue(FName, FAg) then
        begin
          FAg.Err := 0; FAg.Warn := 0; FAg.Hint := 0;
        end;
        SB.Append('      <li data-file="');
        SB.Append(HtmlEscape(FName));
        SB.Append('"><span class="tf-name">');
        SB.Append(HtmlEscape(FName));
        SB.Append('</span> <span class="tf-score">');
        SB.Append(IntToStr(FSc));
        SB.Append('</span> <span class="tf-counts"><span class="tf-e">');
        SB.Append(IntToStr(FAg.Err));
        SB.Append('</span> <span class="tf-w">');
        SB.Append(IntToStr(FAg.Warn));
        SB.Append('</span> <span class="tf-h">');
        SB.Append(IntToStr(FAg.Hint));
        SB.AppendLine('</span></span></li>');
      end;
      SB.AppendLine('    </ol>');
      SB.AppendLine('  </div>');
    end;

    // Controls-Bar mit Datei-Filter (zeigt alle eindeutigen Dateinamen).
    SB.AppendLine('  <div class="controls">');
    SB.AppendLine('    <label for="ruleFilter" data-i18n="lbl-profile">Profil:</label>');
    SB.AppendLine('    <select id="ruleFilter">');
    SB.AppendLine('      <option value="all" data-i18n="opt-all">Alle</option>');
    SB.Append    ('      <option value="top10">Top ');
    SB.Append    (IntToStr(TOP_DETECTORS_N));
    SB.AppendLine('</option>');
    // Quick-Wins: alle Befunde, deren Regel eine Editorhilfe hat.
    // Tech-Lead-Workflow: "was kann das Team per Gluehbirne / Ctrl+Alt+F im
    // IDE-Plugin beheben?". Die Regeln liefert das Katalogfeld editorHelp
    // (HelpKinds); konkretes Matching passiert im JS gegen ALL_KINDS[*].qf.
    SB.AppendLine('      <option value="qf" data-i18n="opt-qf">Quick-Wins (Quick-Fix verf&uuml;gbar)</option>');
    SB.AppendLine('      <option value="sec">Security (CWE / OWASP)</option>');
    // Profile-Optionen aus rules/sca-rules.json (TRuleCatalog.ProfileNames).
    // Werte: "profile:<Name>", damit der JS-Filter Profile von "all"/"top10"
    // unterscheiden kann.
    for var ProfileName in TRuleCatalog.ProfileNames do
    begin
      SB.Append('      <option value="profile:');
      SB.Append(HtmlEscape(ProfileName));
      SB.Append('">');
      SB.Append(HtmlEscape(ProfileName));
      SB.AppendLine('</option>');
    end;
    SB.AppendLine('    </select>');
    // Language-Switcher: EN / DE / FR. Default-Caption ist Deutsch (matched
    // den Pre-JS-Render); applyLanguage(lang) updated alles auf data-i18n-
    // Attribut. Auswahl wird in localStorage gespeichert, beim Reload
    // automatisch aktiviert.
    SB.AppendLine('    <label for="langSelect" data-i18n="lbl-lang">Sprache:</label>');
    SB.AppendLine('    <select id="langSelect">');
    SB.AppendLine('      <option value="en">English</option>');
    SB.AppendLine('      <option value="de" selected>Deutsch</option>');
    SB.AppendLine('      <option value="fr">Fran' + #$00E7 + 'ais</option>');
    SB.AppendLine('    </select>');
    SB.AppendLine('    <label for="fileFilter" data-i18n="lbl-file">Datei:</label>');
    SB.AppendLine('    <select id="fileFilter">');
    // "Alle (N Dateien)" - der Text ist data-i18n-kontrolliert,
    // applyLanguage updated ihn (mit Counter).
    SB.Append    ('      <option value="" data-i18n="opt-all-files" data-count="');
    SB.Append    (IntToStr(Files.Count));
    SB.Append    ('">Alle (');
    SB.Append    (IntToStr(Files.Count));
    SB.AppendLine(' Dateien)</option>');

    // Basename-Gruppen aufbauen: wenn 'uMainForm.dfm' UND 'uMainForm.pas'
    // beide existieren, emittieren wir zusaetzlich eine Gruppen-Option
    // 'base:uMainForm' obendrueber. Der JS-Filter erkennt den 'base:'-
    // Praefix und matcht dann gegen das data-base-Attribut jeder Zeile.
    var Bases    := TDictionary<string, Integer>.Create;       // base -> count
    var BasesSev := TDictionary<string, Cardinal>.Create;      // base -> sev mask
    try
      for fnDisp in Files do
      begin
        var BaseName := ChangeFileExt(fnDisp, '');
        var Cur : Integer  := 0; Bases.TryGetValue(BaseName, Cur);
        Bases.AddOrSetValue(BaseName, Cur + 1);
        var Sev : Cardinal := 0; FilesSev.TryGetValue(fnDisp, Sev);
        var Acc : Cardinal := 0; BasesSev.TryGetValue(BaseName, Acc);
        BasesSev.AddOrSetValue(BaseName, Acc or Sev);
      end;

      // Gruppen-Optionen zuerst (nur wenn mind. 2 Files mit gleichem Base).
      // DETERMINISMUS: TDictionary-Iteration ist Hash-Order -> qualifizierende
      // Basisnamen erst in eine sortierte Liste kopieren, dann stabil emittieren.
      var GroupBases := TStringList.Create;
      try
        GroupBases.Sorted := True;
        GroupBases.CaseSensitive := False;
        GroupBases.Duplicates := dupIgnore;
        for var BasePair in Bases do
          if BasePair.Value >= 2 then
            GroupBases.Add(BasePair.Key);
        TDetectorUtils.SortTextPortable(GroupBases);   // plattformfest
        for var gi := 0 to GroupBases.Count - 1 do
        begin
          var GBase := GroupBases[gi];
          var GAcc : Cardinal := 0; BasesSev.TryGetValue(GBase, GAcc);
          DataSev := '';
          if (GAcc and 1) <> 0 then DataSev := DataSev + 'err,';
          if (GAcc and 2) <> 0 then DataSev := DataSev + 'warn,';
          if (GAcc and 4) <> 0 then DataSev := DataSev + 'hint,';
          if DataSev <> '' then
            SetLength(DataSev, Length(DataSev) - 1);

          SB.Append('      <option value="base:');
          SB.Append(HtmlEscape(GBase));
          SB.Append('" data-sev="');
          SB.Append(DataSev);
          SB.Append('">[+] ');
          SB.Append(HtmlEscape(GBase));
          SB.Append(' (.pas + .dfm)</option>'#13#10);
        end;
      finally
        GroupBases.Free;
      end;
    finally
      BasesSev.Free;
      Bases.Free;
    end;

    for fnDisp in Files do
    begin
      // data-sev = Komma-Liste der Severities die in DIESER Datei
      // vorkommen ('err'/'warn'/'hint'). Leer wenn die Datei nur
      // Read-Errors o.ae. enthaelt - der JS-Filter versteckt sie dann
      // sobald ein Severity-Filter aktiv ist.
      SevMask := 0;
      FilesSev.TryGetValue(fnDisp, SevMask);
      DataSev := '';
      if (SevMask and 1) <> 0 then DataSev := DataSev + 'err,';
      if (SevMask and 2) <> 0 then DataSev := DataSev + 'warn,';
      if (SevMask and 4) <> 0 then DataSev := DataSev + 'hint,';
      if DataSev <> '' then
        SetLength(DataSev, Length(DataSev) - 1);

      SB.Append('      <option value="');
      SB.Append(HtmlEscape(fnDisp));
      SB.Append('" data-sev="');
      SB.Append(DataSev);
      SB.Append('">');
      SB.Append(HtmlEscape(fnDisp));
      SB.AppendLine('</option>');
    end;
    SB.AppendLine('    </select>');
    // Text-Suche - matched gegen data-search-Attribut jeder Befund-Zeile
    // (zusammengesetzt aus Methode + Datei + Detail). Vorher gab es im
    // HTML-Export keine Volltextsuche - Tech-Lead musste die Browser-Suche
    // (Strg+F) nutzen, die aber durch geklappte Hint-Zeilen scrollt und
    // nicht filtert.
    SB.AppendLine('    <label for="searchInput" data-i18n="lbl-search">Suche:</label>');
    SB.AppendLine('    <input type="search" id="searchInput" placeholder="Methode, Datei, Detail..." data-i18n-placeholder="ph-search">');
    // Konfidenz-Filter (#1): blendet fcLow-Befunde aus ("nur belastbare Funde").
    // Haengt in das bestehende applyFilter-Modell ein (kein zweites System).
    SB.AppendLine('    <label class="conf-toggle"><input type="checkbox" id="confFilter"> <span data-i18n="lbl-conf-filter">nur belastbare Funde</span></label>');
    SB.AppendLine('    <label class="conf-toggle"><input type="checkbox" id="baseNewFilter" disabled> <span data-i18n="lbl-base-new">nur NEU seit Baseline</span></label>');
    SB.AppendLine('    <span id="baseSummary" class="base-summary"></span>');
    SB.Append    ('    <span class="row-count" id="rowCount" data-i18n="row-count" data-count="');
    SB.Append    (IntToStr(nTotal));
    SB.Append    ('">');
    SB.Append    (IntToStr(nTotal));
    SB.AppendLine(' Funde</span>');
    SB.AppendLine('    <span class="hint" data-i18n="hint-bar">Spalte sortieren &middot; Zeile zeigt Hinweis &middot; <kbd>?</kbd> Shortcuts</span>');
    SB.AppendLine('  </div>');

    // T1: die Kuerzung MUSS sichtbar sein, und zwar ohne JavaScript -
    // der Text steht im DOM, data-i18n tauscht ihn nur aus.
    if RowsDropped > 0 then
    begin
      SB.Append    ('  <div class="trunc-banner" role="status" data-i18n="trunc-banner" data-hidden="');
      SB.Append    (IntToStr(RowsDropped));
      SB.Append    ('">');
      SB.Append    (IntToStr(RowsDropped));
      SB.Append    (' weitere Funde sind nicht in diesem Report. ');
      SB.Append    ('Filter, Suche und Sortierung arbeiten nur auf den ');
      SB.Append    ('angezeigten Zeilen; die Zusammenfassung z&auml;hlt alle Funde.');
      SB.AppendLine('</div>');
    end;

    SB.AppendLine('  <table id="findingsTable">');
    SB.AppendLine('    <thead><tr>');
    SB.AppendLine('      <th></th>'); // Toggle-Spalte (nicht sortierbar)
    // Headers: label-Span hat data-i18n damit applyLanguage nur den
    // Text-Teil aktualisiert, ohne die <span class="sort-ind"> zu zerstoeren.
    if SourceFile = '' then
      SB.AppendLine('      <th class="sortable" data-col="file"><span data-i18n="th-file">Datei</span><span class="sort-ind"></span></th>');
    SB.AppendLine('      <th class="sortable" data-col="sev"><span data-i18n="th-sev">Schweregrad</span><span class="sort-ind"></span></th>');
    SB.AppendLine('      <th class="sortable" data-col="conf"><span data-i18n="th-conf">Konfidenz</span><span class="sort-ind"></span></th>');
    SB.AppendLine('      <th class="sortable" data-col="type"><span data-i18n="th-type">Typ</span><span class="sort-ind"></span></th>');
    SB.AppendLine('      <th class="sortable num" data-col="line"><span data-i18n="th-line">Zeile</span><span class="sort-ind"></span></th>');
    SB.AppendLine('      <th class="sortable" data-col="method"><span data-i18n="th-method">Methode</span><span class="sort-ind"></span></th>');
    SB.AppendLine('      <th class="sortable" data-col="rule"><span data-i18n="th-rule">Regel</span><span class="sort-ind"></span></th>');
    SB.AppendLine('      <th class="sortable" data-col="detail"><span data-i18n="th-detail">Detail</span><span class="sort-ind"></span></th>');
    SB.AppendLine('    </tr></thead>');
    SB.AppendLine('    <tbody>');

    if Assigned(Findings) then
      for F in Findings do
      begin
        if (SourceFile <> '') and not TExporter.SameSourceFile(F.FileName, SourceFile) then
          Continue;
        // T1: Budget erschoepft. Break statt Continue - die restlichen
        // Funde koennen nichts mehr beitragen, und der Banner oben nennt
        // ihre Zahl bereits.
        if (MaxRows > 0) and (RowsEmitted >= MaxRows) then
          Break;
        Inc(RowsEmitted);

        // Lesefehler bekommen eine EIGENE Zeilenklasse: 'readerr' erbt
        // die Error-Optik per CSS, aber der JS-Recount der Kacheln
        // (classList.contains('err')) und der Severity-Filter zaehlen
        // bzw. treffen ihn nicht mehr - konsistent zu A3, wo er aus den
        // Summenkacheln schon draussen war. Sichtbar bleibt er unter
        // "alle" und ueber seinen Sortierrang 3 am Tabellenende.
        if F.Kind = fkFileReadError then
          SevCl := 'readerr'
        else
        case F.Severity of
          lsError   : SevCl := 'err';
          lsWarning : SevCl := 'warn';
          lsHint    : SevCl := 'hint';
        else
          SevCl := '';
        end;

        // Severity-Rang fuer JS-Sortierung: Fehler=0 (oben), Hinweis=2 (unten),
        // Lesefehler=3 ans Ende. Wird per data-sort am Severity-<td> abgelegt.
        var SevRank: Integer;
        if F.Kind = fkFileReadError then SevRank := 3
        else case F.Severity of
          lsError   : SevRank := 0;
          lsWarning : SevRank := 1;
          lsHint    : SevRank := 2;
        else
          SevRank := 9;
        end;

        var Hint := TFixHintResolver.FixHint(F);
        // Source-Snippet: ContextSize Zeilen vor und nach der Befund-Zeile
        // direkt aus der Quelldatei lesen, falls die noch existiert.
        var Snippet := '';
        var LineNo := StrToIntDef(F.LineNumber, 0);
        if (F.FileName <> '') and (LineNo > 0) then
        begin
          var SrcLines := GetSourceLines(F.FileName);
          if SrcLines <> nil then
            Snippet := BuildCodeSnippet(SrcLines, LineNo, SNIPPET_CONTEXT);
        end;
        // Regel-Metadaten (#3/#4): Fallback-Erklaerung (fullDescription) +
        // kanonisches bad/good-Beispiel + CWE/OWASP aus dem RuleCatalog, falls
        // der per-Finding-FixHint nichts liefert. GetRule liefert nie nil
        // (MakeFallbackMeta), leere Felder werden unten einfach uebersprungen.
        // LOKALISIERT: der Report wird in der Sprache der erzeugenden
        // Anwendung gebacken (CurrentLanguage). Der Sprachumschalter im
        // Report selbst wechselt nur die UI-Labels (I18N-Woerterbuch) -
        // die Regeltexte sind serverseitig fest. data-rule und der
        // Such-Blob bleiben Token (s. SearchBlob unten).
        var Meta := TRuleCatalog.GetRule(F.Kind, CurrentLanguage);
        var HasCwe := (Length(Meta.CWE) > 0) or (Length(Meta.OWASP) > 0);
        var HasHint := (Hint.Description <> '') or
                       (Hint.Before <> '') or (Hint.After <> '') or
                       (Snippet <> '') or
                       (Meta.FullDescription <> '') or
                       (Meta.BadExample <> '') or (Meta.GoodExample <> '') or
                       HasCwe or
                       // Editorhilfen: leer ohne AOptions.EditorHelp, aendert
                       // dann also nichts.
                       (HelpHtml[F.Kind].Verweis <> '');
        var FileShort := HtmlDisplayPath(F.FileName, ABaseDir);
        // data-base = Basename ohne Extension. Dient dem Gruppen-Filter
        // ('base:uMainForm') im Datei-Dropdown, der .pas und .dfm mit
        // gleichem Basename gemeinsam ein-/ausblenden soll.
        var FileBase := ChangeFileExt(FileShort, '');

        // Sichtbare Befund-Zeile - data-file fuer Filter, ganze Zeile klickbar.
        // data-rule = KindName (Catalog-Token), gegen das der Profile-Filter
        // im JS prueft (PROFILES[<name>].kinds[rule]).
        // data-search = lowercased Methode/Datei/Detail/Regel - wird vom JS
        // searchInput.value gegen substring-gematcht. Lowercase einmal hier
        // statt N-mal pro Tastendruck. Meta.Name gehoert dazu, seit die
        // Regel-Spalte den lokalisierten Klarnamen ZEIGT: was der Nutzer
        // sieht, muss das Suchfeld finden - der Token bleibt daneben
        // suchbar (data-rule-Filter und Exporte sprechen weiter Token).
        var KindNm := KindName(F.Kind);
        // AnsiLowerCase, NICHT LowerCase: die JS-Suche senkt die Eingabe
        // Unicode-korrekt (toLowerCase) - mit ASCII-LowerCase blieben
        // grosse Umlaute (lokalisierte Regelnamen, Methodennamen) im
        // Blob stehen und die Funde waren ueber diese Woerter in keiner
        // Schreibweise findbar. Schwesterfall zum Detector-Info-Major
        // des Chargen-Reviews 06.09.
        var SearchBlob := AnsiLowerCase(Format('%s %s %s %s %s',
          [F.MethodName, FileShort, F.MissingVar, KindNm, Meta.Name]));
        // #7 Baseline-Fingerprint: JETZT der GETEILTE Engine-Fingerprint
        // (TBaseline.Fingerprint = SHA2 aus datei|kind|methode|detail, ohne
        // Zeilennummer) statt eines eigenen Ad-hoc-Strings. Damit ist eine im
        // HTML gespeicherte Baseline mit dem CLI --baseline kompatibel und
        // umgekehrt - EIN Fingerprint ueber CLI/HTML/(IDE).
        // GRENZE (TBaselineScope Schritt-6-Teilumfang): dies ist der letzte
        // Produktionsaufrufer der parameterlosen Fassung - der Zuschnitt
        // kommt hier noch aus den Prozess-Globals, die die Consumer vor dem
        // Export spiegeln. Faellt, sobald Run einen Zuschnitt-Parameter
        // traegt.
        var Fpid := TBaseline.Fingerprint(F);
        // Konfidenz (#1): Name ('high'/'medium'/'low') als data-conf (Filter)
        // + Rang als data-sort der Konfidenz-Spalte (0=high oben). data-qf
        // dient als Tertiaer-Kriterium im Default-Sort (Severity->Konf->QF).
        var ConfNm := ConfidenceName(F.Confidence);
        var ConfRank : Integer;
        case F.Confidence of
          fcHigh:   ConfRank := 0;
          fcMedium: ConfRank := 1;
          fcLow:    ConfRank := 2;
        else
          ConfRank := 0;
        end;
        var RowQf : Integer;
        if F.Kind in HelpKinds then RowQf := 1 else RowQf := 0;
        SB.Append('      <tr class="finding ' + SevCl + '" data-file="');
        SB.Append(HtmlEscape(FileShort));
        SB.Append('" data-base="');
        SB.Append(HtmlEscape(FileBase));
        SB.Append('" data-rule="');
        SB.Append(HtmlEscape(KindNm));
        SB.Append('" data-search="');
        // Voll-Review, umgesetzt 2026-09-15: hier stand HtmlEscape, also
        // der ELEMENT-Vertrag. Der macht aus einem Umbruch ein literales
        // '<br>' - im Attribut waere das Datenmuell, und die JS-Suche
        // faende danach '<br>' statt des Umbruchs. HtmlAttrEscapeMultiline
        // gibt es fuer genau diesen Fall; es setzt '&#10;', woraus der
        // Parser im dataset ein echtes LF macht.
        //
        // Latent wie die Nachbarstelle: kein einziger der 752.457
        // Meldetexte des Referenzlaufs traegt einen Zeilenumbruch.
        // MissingVar ist der Teil des Blobs, der einen bekommen koennte.
        SB.Append(HtmlAttrEscapeMultiline(SearchBlob));
        SB.Append('" data-conf="');
        SB.Append(ConfNm);
        SB.Append('" data-qf="');
        SB.Append(IntToStr(RowQf));
        SB.Append('" data-sec="');       // #3: 1 = Regel hat CWE/OWASP -> Security-Filter
        if HasCwe then SB.Append('1') else SB.Append('0');
        SB.Append('" data-fpid="');      // #7 Baseline-Fingerprint (zeilenunabhaengig)
        SB.Append(HtmlEscape(Fpid));
        SB.Append('">');
        // Toggle-Indikator: Pfeil rechts (oder leer wenn kein Hint)
        if HasHint then
          SB.Append('<td class="toggle">&#9656;</td>')
        else
          SB.Append('<td class="toggle"></td>');
        if SourceFile = '' then
        begin
          SB.Append('<td>');
          SB.Append(HtmlEscape(FileShort));
          SB.Append('</td>');
        end;
        // Severity mit data-sort = Rang (numerisch sortierbar)
        SB.Append('<td class="sev" data-sort="' + IntToStr(SevRank) + '">');
        SB.Append(HtmlEscape(F.SeverityText));
        SB.Append('</td>');
        // Konfidenz-Spalte (#1): data-sort = Rang, Badge via data-i18n lokalisiert.
        SB.Append('<td class="conf" data-sort="' + IntToStr(ConfRank) + '">');
        SB.Append('<span class="conf-badge conf-' + ConfNm + '" data-i18n="conf-' + ConfNm + '">');
        SB.Append(ConfNm);
        SB.Append('</span></td>');
        SB.Append('<td>'); SB.Append(HtmlEscape(F.TypeText)); SB.Append('</td>');
        // Zeile mit data-sort als rein numerischer Wert.
        //
        // Voll-Review, umgesetzt 2026-09-15: F.LineNumber ging hier
        // UNGEPRUEFT in einen Attributwert, waehrend die Anzeige eine
        // Zeile darunter escapet wird - ein Anfuehrungszeichen im Wert
        // haette das Attribut aufgebrochen. Statt zu escapen wird der
        // Wert jetzt NORMALISIERT: der Kommentar oben sagt "rein
        // numerischer Wert", also soll dort auch garantiert eine Zahl
        // stehen. StrToIntDef ist dieselbe Technik, die diese Unit
        // wenige Zeilen weiter oben (LineNo) schon benutzt.
        //
        // Am Korpus ist der Fall latent: 231.571 Zeilen eines
        // CSV-Exports, das Line-Feld IMMER rein numerisch. Der Fix ist
        // Haertung gegen kuenftige Detektoren, kein Reparieren eines
        // laufenden Schadens - die ANZEIGE darunter behaelt bewusst den
        // Originaltext.
        SB.Append('<td class="num" data-sort="' +
                  IntToStr(StrToIntDef(F.LineNumber, 0)) + '">');
        SB.Append(HtmlEscape(F.LineNumber));
        SB.Append('</td>');
        SB.Append('<td>'); SB.Append(HtmlEscape(F.MethodName)); SB.Append('</td>');
        // Sichtbare Regel-Spalte: der lokalisierte Klarname statt des
        // CamelCase-Tokens - ohne das waere von der Uebersetzung im
        // Report praktisch nichts zu sehen (Bauplan-Empfehlung). Das
        // title-Attribut traegt den Token fuer die Zuordnung zu
        // noinspection/SARIF; data-rule (Filter) blieb ohnehin Token.
        SB.Append('<td title="');
        SB.Append(HtmlEscape(TExporter.KindToName(F.Kind)));
        SB.Append('">');
        SB.Append(HtmlEscape(Meta.Name));
        SB.Append('</td>');
        SB.Append('<td>'); SB.Append(HtmlEscape(F.MissingVar)); SB.Append('</td>');
        SB.AppendLine('</tr>');

        // Versteckte Hint-Zeile: dauerhaft unsichtbare Datenquelle -
        // openDrawer klont ihren Zelleninhalt in den Detail-Drawer.
        if HasHint then
        begin
          // colspan = 8 oder 9 je nachdem ob Datei-Spalte da ist
          // (Toggle + [Datei] + Sev + Konfidenz + Typ + Zeile + Methode + Regel + Detail)
          var Cols := 8;
          if SourceFile = '' then Cols := 9;
          SB.Append('      <tr class="finding-hint"><td colspan="' + IntToStr(Cols) + '">');
          // Katalog-Parallele (Nutzerwunsch 07.09.): dieselben zwei
          // Abschnitte wie im Detektor-Katalog-Drawer, in derselben
          // Reihenfolge. Der fruehere Fallback "FullDescription nur bei
          // leerer Hint.Description" entfaellt - das WARUM steht jetzt
          // IMMER da, der fundspezifische Hinweis kommt gelabelt danach.
          if Meta.ShortDescription <> '' then
          begin
            SB.Append('<h3 data-i18n="hint-what">Was wird erkannt?</h3>');
            SB.Append('<div class="hint-desc">');
            SB.Append(HtmlEscape(Meta.ShortDescription));
            SB.Append('</div>');
          end;
          if Meta.FullDescription <> '' then
          begin
            SB.Append('<h3 data-i18n="hint-why">Warum ist das relevant?</h3>');
            SB.Append('<div class="hint-desc hint-rule-desc">');
            SB.Append(HtmlEscape(Meta.FullDescription));
            SB.Append('</div>');
          end;
          if Hint.Description <> '' then
          begin
            SB.Append('<h3 data-i18n="hint-this">Hinweis zu diesem Fund</h3>');
            SB.Append('<div class="hint-desc">');
            SB.Append(HtmlEscape(Hint.Description));
            SB.Append('</div>');
          end;

          // Editorhilfen (Nico 2026-10-29): je Fund NUR der Verweis auf
          // die Liste der Regel (rund 40 Byte) - die Liste selbst steht
          // einmal je Regel im Regel-Report, openDrawer haengt sie samt
          // Zeilenkopf 'Editorhilfen:' hier ein. Leer ohne
          // AOptions.EditorHelp und fuer Regeln ohne Hilfe.
          SB.Append(HelpHtml[F.Kind].Verweis);

          // #3: CWE/OWASP-Badges (Standard-IDs, sprachneutral) - nur wenn die
          // Regel klassifiziert ist. CWE/OWASP sind TArray<string>.
          if HasCwe then
          begin
            SB.Append('<div class="sec-badges">');
            for var CweId in Meta.CWE do
            begin
              SB.Append('<span class="sec-badge cwe-badge">');
              SB.Append(HtmlEscape(CweId));
              SB.Append('</span>');
            end;
            for var OwaspId in Meta.OWASP do
            begin
              SB.Append('<span class="sec-badge owasp-badge">');
              SB.Append(HtmlEscape(OwaspId));
              SB.Append('</span>');
            end;
            SB.Append('</div>');
          end;

          // Echter Code-Auszug aus der Quelldatei mit hervorgehobener Zeile.
          // Header benutzt data-i18n=src-snippet-hdr mit data-file und data-line -
          // applyLanguage rendert den ganzen Header via T("src-snippet-hdr", file, line).
          //
          // data-line NORMALISIERT wie data-sort oben (StrToIntDef): der
          // Auszug existiert nur, wenn LineNo > 0 ist, also traegt das
          // Attribut die Zahl, die den Auszug bestimmt hat - nicht den
          // Rohtext ('$2' parst als 2). Die Anzeige escapet wie jede
          // Zelle (Review 2026-10-13; vorher beides roh).
          if Snippet <> '' then
          begin
            SB.Append('<div class="src-snippet-hdr" data-i18n="src-snippet-hdr" data-file="');
            SB.Append(HtmlEscape(FileShort));
            SB.Append('" data-line="');
            SB.Append(IntToStr(LineNo));
            SB.Append('">Quelle: ');
            SB.Append(HtmlEscape(FileShort));
            SB.Append(', Zeile ');
            SB.Append(HtmlEscape(F.LineNumber));
            SB.Append('</div>');
            SB.Append(Snippet);
          end;

          if (Hint.Before <> '') or (Hint.After <> '') then
          begin
            SB.Append('<div class="code-pair">');
            if Hint.Before <> '' then
            begin
              SB.Append('<div class="code-block code-before"><h5 data-i18n="hint-before">Vorher (Problem)</h5><pre>');
              SB.Append(HtmlEscape(Hint.Before));
              // Zwei Leerzeilen Luft am Blockende (Nutzerwunsch 07.09.,
              // gilt fuer ALLE vier Vorher/Nachher-Emits).
              SB.Append(#10#10);
              SB.Append('</pre></div>');
            end;
            if Hint.After <> '' then
            begin
              SB.Append('<div class="code-block code-after"><h5 data-i18n="hint-after">Nachher (L&ouml;sung)</h5><pre>');
              SB.Append(HtmlEscape(Hint.After));
              SB.Append(#10#10);
              SB.Append('</pre></div>');
            end;
            SB.Append('</div>');
          end
          else if (Meta.BadExample <> '') or (Meta.GoodExample <> '') then
          begin
            // #4: Fallback auf das kanonische bad/good-Regel-Beispiel, wenn der
            // FixHint kein per-Finding Vorher/Nachher hat. Note kennzeichnet es
            // als generisches Regel-Beispiel (nicht auf diesen Fund zugeschnitten).
            SB.Append('<div class="rule-example-note" data-i18n="rule-example-note">Kanonisches Regel-Beispiel</div>');
            SB.Append('<div class="code-pair">');
            if Meta.BadExample <> '' then
            begin
              SB.Append('<div class="code-block code-before"><h5 data-i18n="hint-before">Vorher (Problem)</h5><pre>');
              SB.Append(HtmlEscape(Meta.BadExample));
              SB.Append(#10#10);
              SB.Append('</pre></div>');
            end;
            if Meta.GoodExample <> '' then
            begin
              SB.Append('<div class="code-block code-after"><h5 data-i18n="hint-after">Nachher (L&ouml;sung)</h5><pre>');
              SB.Append(HtmlEscape(Meta.GoodExample));
              SB.Append(#10#10);
              SB.Append('</pre></div>');
            end;
            SB.Append('</div>');
          end;
          SB.AppendLine('</td></tr>');
        end;
      end;

    SB.AppendLine('    </tbody>');
    SB.AppendLine('  </table>');
    SB.AppendLine('  <script>');
    // ---- i18n: Sprach-Wahlmoeglichkeit EN / DE / FR -----------------------
    // Strings die im DOM stehen werden via data-i18n-Attribut markiert;
    // dynamische Strings (im JS gebaut) gehen ueber T(key, ...args).
    // Auswahl wird in localStorage["sca-html-lang"] persistiert. Ohne
    // gespeicherte Wahl gilt die Erzeugungssprache (SCA_LANG_DEFAULT, s.
    // ReportLangOf), Ersatz "en".
    SB.AppendLine('    var I18N = {');
    SB.AppendLine('      en: {');
    SB.AppendLine('        "lbl-lang": "Language:",');
    SB.AppendLine('        "lbl-profile": "Profile:",');
    SB.AppendLine('        "lbl-file": "File:",');
    SB.AppendLine('        "lbl-search": "Search:",');
    SB.AppendLine('        "ph-search": "Method, file, detail...",');
    SB.AppendLine('        "opt-all": "All",');
    SB.AppendLine('        "opt-all-files": "All ({0} files)",');
    SB.AppendLine('        "row-count": "{0} findings",');
    SB.AppendLine('        "trunc-banner": "{0} further findings are not in this report. Filters, search and sorting only apply to the rows shown; the summary counts all findings.",');
    SB.AppendLine('        "hint-bar": "Click column to sort &middot; row toggles hint &middot; <kbd>?</kbd> shortcuts",');
    SB.AppendLine('        "th-file": "File",');
    SB.AppendLine('        "th-sev": "Severity",');
    SB.AppendLine('        "th-type": "Type",');
    SB.AppendLine('        "th-line": "Line",');
    SB.AppendLine('        "th-method": "Method",');
    SB.AppendLine('        "th-rule": "Rule",');
    SB.AppendLine('        "th-detail": "Detail",');
    SB.AppendLine('        "sev-err": "Errors",');
    SB.AppendLine('        "sev-warn": "Warnings",');
    SB.AppendLine('        "sev-hint": "Hints",');
    SB.AppendLine('        "sev-total": "Total",');
    SB.AppendLine('        "th-conf": "Confidence",');
    SB.AppendLine('        "rule-example-note": "Canonical rule example",');
    SB.AppendLine('        "chart-sev-title": "Severity distribution",');
    SB.AppendLine('        "chart-cat-title": "Top categories",');
    SB.AppendLine('        "conf-high": "high",');
    SB.AppendLine('        "conf-medium": "medium",');
    SB.AppendLine('        "conf-low": "low",');
    SB.AppendLine('        "lbl-conf-filter": "reliable findings only",');
    SB.AppendLine('        "lbl-base-new": "new since baseline",');
    SB.AppendLine('        "sec-panel-lbl": "Security-relevant findings",');
    SB.AppendLine('        "sec-panel-btn": "show security only",');
    SB.AppendLine('        "health-label": "Health score",');
    SB.AppendLine('        "health-green": "Healthy",');
    SB.AppendLine('        "health-yellow": "Attention",');
    SB.AppendLine('        "health-red": "Critical",');
    SB.AppendLine('        "health-summary": "{0} errors, {1} warnings in {2} files; focus <b>{3}</b>",');
    SB.AppendLine('        "hdr-top-files": "Top {0} risk files (of {1})",');
    SB.AppendLine('        "meta-tool": "Tool: {0}",');
    SB.AppendLine('        "meta-scope": "{0} findings in {1} files",');
    SB.AppendLine('        "btn-sprint": "&#128203; Copy sprint list",');
    SB.AppendLine('        "ttl-sprint": "Visible top findings as Markdown list to the clipboard",');
    SB.AppendLine('        "btn-share": "&#128279; Share view",');
    SB.AppendLine('        "ttl-share": "Current filter view as URL to the clipboard (for sharing)",');
    SB.AppendLine('        "btn-kbd":   "&#9000; Shortcuts",');
    SB.AppendLine('        "ttl-kbd":   "Show keyboard shortcuts (?)",');
    SB.AppendLine('        "hdr-top-detectors": "Top {0} detectors (of {1})",');
    SB.AppendLine('        "hdr-rule-report": "Rule report: {0} rules, {1} findings",');
    SB.AppendLine('        "rr-rule": "Rule",');
    SB.AppendLine('        "rr-detector": "Detector",');
    SB.AppendLine('        "rr-total": "Total",');
    SB.AppendLine('        "rr-conf-high": "high",');
    SB.AppendLine('        "rr-conf-med": "medium",');
    SB.AppendLine('        "rr-share": "Share",');
    // Editorhilfen (Nico 2026-10-29): Schluessel nur mit
    // AOptions.EditorHelp - ohne bleibt das Woerterbuch das alte. Dieselben
    // sechs Schluessel in allen drei Bloecken, Werte aus TWorkbenchI18n
    // (EditorHelpI18nZeilen).
    if AOptions.EditorHelp then
      SB.Append(EditorHelpI18nZeilen('en'));
    SB.Append(BerichtI18nZeilen('en'));
    SB.AppendLine('        "kbd-help-title": "Keyboard shortcuts",');
    SB.AppendLine('        "kbd-help-close": "Close",');
    SB.AppendLine('        "sprint-header": "Total visible: {0} findings. Top {1} priorities:",');
    SB.AppendLine('        "meta-created": "Generated: {0}",');
    SB.AppendLine('        "meta-file":    "File: {0}",');
    SB.AppendLine('        "audience-hint": "<b>Optimised for Tech-Lead / Senior-Dev review</b> &middot; ' +
      'refactoring prioritisation. Start at the top with the Top Detectors (highest volume, <span class=\"td-qf\">QF</span> = quick-fix available); the table is sorted by severity (Errors &rarr; Hints).",');
    SB.AppendLine('        "src-snippet-hdr": "Source: {0}, line {1}",');
    SB.AppendLine('        "hint-what": "What is detected?",');
    SB.AppendLine('        "hint-why":  "Why does it matter?",');
    SB.AppendLine('        "hint-this": "Note on this finding",');
    SB.AppendLine('        "hint-before": "Before (Problem)",');
    SB.AppendLine('        "hint-after":  "After (Fix)"');
    SB.AppendLine('      },');
    // DE-Block (i18n-Luecken 2026-11-03, C13): Umlaute wie im FR-Block als
    // \uXXXX mit EINEM Backslash (Quelle bleibt ASCII; s. Kommentar am
    // FR-Block). Wortwahl nach den Hausregeln der de.po: "Fund" (nicht
    // "Befund"), "Schweregrad" (nicht "Severity"), "Report" (nicht
    // "Bericht"), unpersoenliche Anrede.
    SB.AppendLine('      de: {');
    SB.AppendLine('        "lbl-lang": "Sprache:",');
    SB.AppendLine('        "lbl-profile": "Profil:",');
    SB.AppendLine('        "lbl-file": "Datei:",');
    SB.AppendLine('        "lbl-search": "Suche:",');
    SB.AppendLine('        "ph-search": "Methode, Datei, Detail...",');
    SB.AppendLine('        "opt-all": "Alle",');
    SB.AppendLine('        "opt-all-files": "Alle ({0} Dateien)",');
    SB.AppendLine('        "row-count": "{0} Funde",');
    SB.AppendLine('        "trunc-banner": "{0} weitere Funde sind nicht in diesem Report. Filter, Suche und Sortierung arbeiten nur auf den angezeigten Zeilen; die Zusammenfassung z\u00e4hlt alle Funde.",');
    SB.AppendLine('        "hint-bar": "Spalte sortieren &middot; Zeile zeigt Hinweis &middot; <kbd>?</kbd> Shortcuts",');
    SB.AppendLine('        "th-file": "Datei",');
    SB.AppendLine('        "th-sev": "Schweregrad",');
    SB.AppendLine('        "th-type": "Typ",');
    SB.AppendLine('        "th-line": "Zeile",');
    SB.AppendLine('        "th-method": "Methode",');
    SB.AppendLine('        "th-rule": "Regel",');
    SB.AppendLine('        "th-detail": "Detail",');
    SB.AppendLine('        "sev-err": "Fehler",');
    SB.AppendLine('        "sev-warn": "Warnungen",');
    SB.AppendLine('        "sev-hint": "Hinweise",');
    SB.AppendLine('        "sev-total": "Gesamt",');
    SB.AppendLine('        "th-conf": "Konfidenz",');
    SB.AppendLine('        "rule-example-note": "Kanonisches Regel-Beispiel",');
    SB.AppendLine('        "chart-sev-title": "Schweregrad-Verteilung",');
    SB.AppendLine('        "chart-cat-title": "Top-Kategorien",');
    SB.AppendLine('        "conf-high": "hoch",');
    SB.AppendLine('        "conf-medium": "mittel",');
    SB.AppendLine('        "conf-low": "niedrig",');
    SB.AppendLine('        "lbl-conf-filter": "nur belastbare Funde",');
    SB.AppendLine('        "lbl-base-new": "nur NEU seit Baseline",');
    SB.AppendLine('        "sec-panel-lbl": "Security-relevante Funde",');
    SB.AppendLine('        "sec-panel-btn": "nur Security zeigen",');
    SB.AppendLine('        "health-label": "Gesundheitswert",');
    SB.AppendLine('        "health-green": "Gesund",');
    SB.AppendLine('        "health-yellow": "Achtung",');
    SB.AppendLine('        "health-red": "Kritisch",');
    SB.AppendLine('        "health-summary": "{0} Fehler, {1} Warnungen in {2} Dateien; Schwerpunkt <b>{3}</b>",');
    SB.AppendLine('        "hdr-top-files": "Top {0} Risiko-Dateien (von {1})",');
    SB.AppendLine('        "meta-tool": "Tool: {0}",');
    SB.AppendLine('        "meta-scope": "{0} Funde in {1} Dateien",');
    SB.AppendLine('        "btn-sprint": "&#128203; Sprint-Liste kopieren",');
    SB.AppendLine('        "ttl-sprint": "Sichtbare Top-Funde als Markdown-Liste in die Zwischenablage",');
    SB.AppendLine('        "btn-share": "&#128279; Sicht teilen",');
    SB.AppendLine('        "ttl-share": "Aktuelle Filter-Sicht als URL in die Zwischenablage (zum Teilen)",');
    SB.AppendLine('        "btn-kbd":   "&#9000; Shortcuts",');
    SB.AppendLine('        "ttl-kbd":   "Tastatur-Shortcuts anzeigen (?)",');
    SB.AppendLine('        "hdr-top-detectors": "Top {0} Detektoren (von {1})",');
    SB.AppendLine('        "hdr-rule-report": "Regel-Report: {0} Regeln, {1} Funde",');
    SB.AppendLine('        "rr-rule": "Regel",');
    SB.AppendLine('        "rr-detector": "Detektor",');
    SB.AppendLine('        "rr-total": "Summe",');
    SB.AppendLine('        "rr-conf-high": "hoch",');
    SB.AppendLine('        "rr-conf-med": "mittel",');
    SB.AppendLine('        "rr-share": "Anteil",');
    if AOptions.EditorHelp then
      SB.Append(EditorHelpI18nZeilen('de'));
    SB.Append(BerichtI18nZeilen('de'));
    SB.AppendLine('        "kbd-help-title": "Tastatur-Shortcuts",');
    SB.AppendLine('        "kbd-help-close": "Schlie\u00dfen",');
    SB.AppendLine('        "sprint-header": "Gesamt sichtbar: {0} Funde. Top {1} Priorit\u00e4ten:",');
    SB.AppendLine('        "meta-created": "Erstellt: {0}",');
    SB.AppendLine('        "meta-file":    "Datei: {0}",');
    SB.AppendLine('        "audience-hint": "<b>Optimiert f\u00fcr Tech-Lead / Senior-Dev Review</b> &middot; ' +
      'Refactoring-Priorisierung. Oben mit den Top-Detektoren beginnen (gr\u00f6\u00dftes Volumen, <span class=\"td-qf\">QF</span> = Quick-Fix vorhanden); die Tabelle ist nach Schweregrad sortiert (Fehler &rarr; Hinweis).",');
    SB.AppendLine('        "src-snippet-hdr": "Quelle: {0}, Zeile {1}",');
    SB.AppendLine('        "hint-what": "Was wird erkannt?",');
    SB.AppendLine('        "hint-why":  "Warum ist das relevant?",');
    SB.AppendLine('        "hint-this": "Hinweis zu diesem Fund",');
    SB.AppendLine('        "hint-before": "Vorher (Problem)",');
    SB.AppendLine('        "hint-after":  "Nachher (L\u00f6sung)"');
    SB.AppendLine('      },');
    // FR-Block: Nicht-ASCII-Zeichen als JS-Unicode-Escapes (\uXXXX), damit die
    // Pascal-Quelle ASCII-rein bleibt. ACHTUNG: Delphi-Strings kennen KEIN
    // Backslash-Escaping - im Literal steht deshalb genau EIN Backslash
    // ('\u00e9'). Ein doppelter Backslash ('\\u00e9') landet 1:1 im JS und
    // wird dort zum literalen Text "\u00e9" im Report (Bug FR-i18n,
    // Doku_06_CLI_LSP_Reporting.md #21, behoben 2026-07-25).
    // Verifikation: Report erzeugen, Sprache FR waehlen bzw. Output auf
    // '\\u00' greppen - es darf kein Treffer mit Doppel-Backslash existieren.
    // Wortwahl (i18n-Luecken 2026-11-03, fr-Entscheide): finding =
    // "resultat", severite (nicht gravite), Quick-Fix, normales
    // Leerzeichen vor : ; ? ! (kein geschuetztes Leerzeichen), gerader Apostroph.
    SB.AppendLine('      fr: {');
    SB.AppendLine('        "lbl-lang": "Langue :",');
    SB.AppendLine('        "lbl-profile": "Profil :",');
    SB.AppendLine('        "lbl-file": "Fichier :",');
    SB.AppendLine('        "lbl-search": "Rechercher :",');
    SB.AppendLine('        "ph-search": "M\u00e9thode, fichier, d\u00e9tail...",');
    SB.AppendLine('        "opt-all": "Tous",');
    SB.AppendLine('        "opt-all-files": "Tous ({0} fichiers)",');
    SB.AppendLine('        "row-count": "{0} r\u00e9sultats",');
    SB.AppendLine('        "trunc-banner": "{0} r\u00e9sultats suppl\u00e9mentaires ne figurent pas dans ce rapport. Les filtres, la recherche et le tri ne s''appliquent qu''aux lignes affich\u00e9es ; le r\u00e9sum\u00e9 compte tous les r\u00e9sultats.",');
    SB.AppendLine('        "hint-bar": "Cliquez sur une colonne pour trier &middot; ligne ouvre l''indice &middot; <kbd>?</kbd> raccourcis",');
    SB.AppendLine('        "th-file": "Fichier",');
    SB.AppendLine('        "th-sev": "S\u00e9v\u00e9rit\u00e9",');
    SB.AppendLine('        "th-type": "Type",');
    SB.AppendLine('        "th-line": "Ligne",');
    SB.AppendLine('        "th-method": "M\u00e9thode",');
    SB.AppendLine('        "th-rule": "R\u00e8gle",');
    SB.AppendLine('        "th-detail": "D\u00e9tail",');
    SB.AppendLine('        "sev-err": "Erreurs",');
    SB.AppendLine('        "sev-warn": "Avertissements",');
    SB.AppendLine('        "sev-hint": "Indices",');
    SB.AppendLine('        "sev-total": "Total",');
    SB.AppendLine('        "th-conf": "Confiance",');
    SB.AppendLine('        "rule-example-note": "Exemple canonique de r\u00e8gle",');
    SB.AppendLine('        "chart-sev-title": "R\u00e9partition par s\u00e9v\u00e9rit\u00e9",');
    SB.AppendLine('        "chart-cat-title": "Cat\u00e9gories principales",');
    SB.AppendLine('        "conf-high": "\u00e9lev\u00e9e",');
    SB.AppendLine('        "conf-medium": "moyenne",');
    SB.AppendLine('        "conf-low": "faible",');
    SB.AppendLine('        "lbl-conf-filter": "r\u00e9sultats fiables uniquement",');
    SB.AppendLine('        "lbl-base-new": "nouveaux depuis la r\u00e9f\u00e9rence",');
    SB.AppendLine('        "sec-panel-lbl": "R\u00e9sultats li\u00e9s \u00e0 la s\u00e9curit\u00e9",');
    SB.AppendLine('        "sec-panel-btn": "afficher uniquement la s\u00e9curit\u00e9",');
    SB.AppendLine('        "health-label": "Score de sant\u00e9",');
    SB.AppendLine('        "health-green": "Sain",');
    SB.AppendLine('        "health-yellow": "Attention",');
    SB.AppendLine('        "health-red": "Critique",');
    SB.AppendLine('        "health-summary": "{0} erreurs, {1} avertissements dans {2} fichiers ; point cl\u00e9 <b>{3}</b>",');
    SB.AppendLine('        "hdr-top-files": "Top {0} fichiers \u00e0 risque (sur {1})",');
    SB.AppendLine('        "meta-tool": "Outil : {0}",');
    SB.AppendLine('        "meta-scope": "{0} r\u00e9sultats dans {1} fichiers",');
    SB.AppendLine('        "btn-sprint": "&#128203; Copier la liste sprint",');
    SB.AppendLine('        "ttl-sprint": "R\u00e9sultats visibles comme liste Markdown dans le presse-papiers",');
    SB.AppendLine('        "btn-share": "&#128279; Partager la vue",');
    SB.AppendLine('        "ttl-share": "Vue de filtre actuelle comme URL dans le presse-papiers (\u00e0 partager)",');
    SB.AppendLine('        "btn-kbd":   "&#9000; Raccourcis",');
    SB.AppendLine('        "ttl-kbd":   "Afficher les raccourcis clavier (?)",');
    SB.AppendLine('        "hdr-top-detectors": "Top {0} d\u00e9tecteurs (sur {1})",');
    SB.AppendLine('        "hdr-rule-report": "Rapport par r\u00e8gle : {0} r\u00e8gles, {1} r\u00e9sultats",');
    SB.AppendLine('        "rr-rule": "R\u00e8gle",');
    SB.AppendLine('        "rr-detector": "D\u00e9tecteur",');
    SB.AppendLine('        "rr-total": "Total",');
    SB.AppendLine('        "rr-conf-high": "haute",');
    SB.AppendLine('        "rr-conf-med": "moyenne",');
    SB.AppendLine('        "rr-share": "Part",');
    if AOptions.EditorHelp then
      SB.Append(EditorHelpI18nZeilen('fr'));
    SB.Append(BerichtI18nZeilen('fr'));
    SB.AppendLine('        "kbd-help-title": "Raccourcis clavier",');
    SB.AppendLine('        "kbd-help-close": "Fermer",');
    SB.AppendLine('        "sprint-header": "Visibles au total : {0} r\u00e9sultats. Top {1} priorit\u00e9s :",');
    SB.AppendLine('        "meta-created": "G\u00e9n\u00e9r\u00e9 : {0}",');
    SB.AppendLine('        "meta-file":    "Fichier : {0}",');
    SB.AppendLine('        "audience-hint": "<b>Optimis\u00e9 pour la revue Tech-Lead / Senior-Dev</b> &middot; ' +
      'priorisation du refactoring. Commencez par les Top D\u00e9tecteurs (volume le plus important, <span class=\"td-qf\">QF</span> = Quick-Fix disponible) ; le tableau est tri\u00e9 par s\u00e9v\u00e9rit\u00e9 (erreurs &rarr; indices).",');
    SB.AppendLine('        "src-snippet-hdr": "Source : {0}, ligne {1}",');
    SB.AppendLine('        "hint-what": "Qu''est-ce qui est d\u00e9tect\u00e9 ?",');
    SB.AppendLine('        "hint-why":  "Pourquoi est-ce pertinent ?",');
    SB.AppendLine('        "hint-this": "Remarque sur ce r\u00e9sultat",');
    SB.AppendLine('        "hint-before": "Avant (probl\u00e8me)",');
    SB.AppendLine('        "hint-after":  "Apr\u00e8s (solution)"');
    SB.AppendLine('      }');
    SB.AppendLine('    };');
    // Sprachwahl (C12, s. ReportLangOf): 1. die gespeicherte Wahl des
    // Lesers - er hat bewusst umgeschaltet und weiss, dass die Regeltexte
    // gebacken sind; 2. die Erzeugungssprache, in der auch die Regeltexte
    // stehen; 3. "en". Die Browsersprache zaehlt nicht mehr.
    // ReportLangOf liefert nur de/en/fr - als JS-Literal unbedenklich.
    SB.AppendLine('    var SCA_LANG_DEFAULT = "' + ReportLangOf(CurrentLanguage) + '";');
    SB.AppendLine('    var SCA_LANG = (function() {');
    SB.AppendLine('      try {');
    SB.AppendLine('        var s = localStorage.getItem("sca-html-lang");');
    SB.AppendLine('        if (s && I18N[s]) return s;');
    SB.AppendLine('      } catch(e) {}');
    SB.AppendLine('      return I18N[SCA_LANG_DEFAULT] ? SCA_LANG_DEFAULT : "en";');
    SB.AppendLine('    })();');
    SB.AppendLine('    function T(key) {');
    SB.AppendLine('      var s = (I18N[SCA_LANG] && I18N[SCA_LANG][key]) || (I18N["en"] && I18N["en"][key]) || key;');
    SB.AppendLine('      for (var i = 1; i < arguments.length; i++) {');
    SB.AppendLine('        s = s.replace(new RegExp("\\{" + (i-1) + "\\}", "g"), arguments[i]);');
    SB.AppendLine('      }');
    SB.AppendLine('      return s;');
    SB.AppendLine('    }');
    // aria-labels: Muster wie data-i18n-title (Entities gestrichen - der
    // Wert ist kein Markup). root darf selbst das Element sein.
    SB.AppendLine('    function i18nAria(root) {');
    SB.AppendLine('      var els = Array.prototype.slice.call(root.querySelectorAll("[data-i18n-aria]"));');
    SB.AppendLine('      if (root.getAttribute && root.getAttribute("data-i18n-aria")) els.push(root);');
    SB.AppendLine('      els.forEach(function(el) {');
    SB.AppendLine('        el.setAttribute("aria-label", T(el.getAttribute("data-i18n-aria")).replace(/&[#a-z0-9]+;/g, ""));');
    SB.AppendLine('      });');
    SB.AppendLine('    }');
    SB.AppendLine('    function applyLanguage(lang) {');
    SB.AppendLine('      if (!I18N[lang]) return;');
    SB.AppendLine('      SCA_LANG = lang;');
    SB.AppendLine('      try { localStorage.setItem("sca-html-lang", lang); } catch(e) {}');
    SB.AppendLine('      document.documentElement.lang = lang;');
    SB.AppendLine('      // Text-Nodes: data-i18n-Attribute');
    SB.AppendLine('      document.querySelectorAll("[data-i18n]").forEach(function(el) {');
    SB.AppendLine('        var key = el.getAttribute("data-i18n");');
    SB.AppendLine('        // Dynamische Counter-Strings: data-count / data-top-n / data-top-total');
    SB.AppendLine('        if (key === "row-count")        el.innerHTML = T(key, el.dataset.count || "0");');
    SB.AppendLine('        else if (key === "trunc-banner") el.innerHTML = T(key, el.dataset.hidden || "0");');
    SB.AppendLine('        else if (key === "opt-all-files") el.textContent = T(key, el.dataset.count || "0");');
    SB.AppendLine('        else if (key === "hdr-top-detectors") el.textContent = T(key, el.dataset.topN || "0", el.dataset.topTotal || "0");');
    SB.AppendLine('        else if (key === "hdr-rule-report") el.textContent = T(key, el.dataset.rules || "0", el.dataset.total || "0");');
    SB.AppendLine('        // meta-Zeile: Datum/Datei stehen in data-when / data-file');
    SB.AppendLine('        else if (key === "meta-created") el.textContent = T(key, el.dataset.when || "");');
    SB.AppendLine('        else if (key === "meta-file")    el.textContent = T(key, el.dataset.file || "");');
    SB.AppendLine('        // src-snippet-Header: file + line stehen in data-file / data-line');
    SB.AppendLine('        else if (key === "src-snippet-hdr") el.textContent = T(key, el.dataset.file || "", el.dataset.line || "");');
    SB.AppendLine('        // Audit-Header (#10): Tool + Scope stehen in data-*');
    SB.AppendLine('        else if (key === "meta-tool")    el.textContent = T(key, el.dataset.tool || "");');
    SB.AppendLine('        else if (key === "meta-scope")   el.textContent = T(key, el.dataset.total || "0", el.dataset.files || "0");');
    SB.AppendLine('        // Top-Dateien-Heading (#11) analog zu hdr-top-detectors');
    SB.AppendLine('        else if (key === "hdr-top-files") el.textContent = T(key, el.dataset.topN || "0", el.dataset.topTotal || "0");');
    SB.AppendLine('        // Health-Klartext (#5): enthaelt <b>{3}</b> -> innerHTML');
    SB.AppendLine('        else if (key === "health-summary") el.innerHTML = T(key, el.dataset.nerr || "0", el.dataset.nwarn || "0", el.dataset.nfiles || "0", el.dataset.topcat || "");');
    SB.AppendLine('        // audience-hint enthaelt eingebettetes Markup (<b>, <span>, &rarr;) -');
    SB.AppendLine('        // T() darf den Wert nicht escapen, T(key) liefert ihn 1:1 ins innerHTML.');
    SB.AppendLine('        else                            el.innerHTML = T(key);');
    SB.AppendLine('      });');
    SB.AppendLine('      // Placeholder-Attribute');
    SB.AppendLine('      document.querySelectorAll("[data-i18n-placeholder]").forEach(function(el) {');
    SB.AppendLine('        el.placeholder = T(el.getAttribute("data-i18n-placeholder"));');
    SB.AppendLine('      });');
    SB.AppendLine('      // Title-Attribute (Tooltip-Texte)');
    SB.AppendLine('      document.querySelectorAll("[data-i18n-title]").forEach(function(el) {');
    SB.AppendLine('        el.title = T(el.getAttribute("data-i18n-title")).replace(/&[#a-z0-9]+;/g, "");');
    SB.AppendLine('      });');
    SB.AppendLine('      // aria-label-Attribute (Screenreader-Texte)');
    SB.AppendLine('      i18nAria(document);');
    SB.AppendLine('      // Sprach-Select selbst auf den aktiven Wert ziehen');
    SB.AppendLine('      var sel = document.getElementById("langSelect");');
    SB.AppendLine('      if (sel) sel.value = lang;');
    SB.AppendLine('    }');
    SB.AppendLine('');
    // TOP10_KINDS: Set-Lookup fuer den Row-Filter "Top 10" (Bedeutung:
    // "zeige nur Zeilen aus den unfiltered Top-10"). Bleibt fix, unabhaengig
    // vom Rule-Filter - sonst waere "Top 10" doppelt-konditional.
    SB.Append    ('    var TOP10_KINDS = {');
    for i := 0 to Top10Set.Count - 1 do
    begin
      if i > 0 then SB.Append(',');
      SB.Append(' "');
      // T2: JS-Kontext, also JS-Escaping. KindNames sind ASCII, aber
      // der Escaper richtet sich nach dem ZIEL, nicht nach der Quelle.
      SB.Append(JsonForScript(Top10Set[i]));
      SB.Append('": 1');
    end;
    SB.AppendLine(' };');
    // ALL_KINDS: vollstaendige Liste aller getroffenen Kinds, absteigend
    // sortiert. JS rebuildet daraus die Top-Detektoren-Liste in
    // Abhaengigkeit vom Profile-Filter.
    SB.AppendLine('    var ALL_KINDS = [');
    if (KindPairs <> nil) then
      for i := 0 to KindPairs.Count - 1 do
      begin
        var KindNm := KindName(KindPairs[i].Key);
        var QfFlag : Integer;
        if KindPairs[i].Key in HelpKinds then QfFlag := 1 else QfFlag := 0;
        SB.Append('      {n:"');
        SB.Append(JsonForScript(KindNm));   // T2: JS-Kontext
        SB.Append('", c:');
        SB.Append(IntToStr(KindPairs[i].Value));
        SB.Append(', qf:');
        SB.Append(IntToStr(QfFlag));
        SB.Append('}');
        if i < KindPairs.Count - 1 then SB.Append(',');
        SB.AppendLine;
      end;
    SB.AppendLine('    ];');
    SB.Append    ('    var TOP_N = ');
    SB.Append    (IntToStr(TOP_DETECTORS_N));
    SB.AppendLine(';');
    // PROFILES: Profile-Name -> Set der enthaltenen Kind-Namen. "all":true
    // ist ein Wildcard-Marker (default/strict aus rules/sca-rules.json
    // listen "*"); JS-Filter behandelt das als "kein Filter". Andere
    // Profile listen die enthaltenen Kinds explizit auf, JS-Lookup ist
    // dann O(1) ueber die Objekt-Property.
    SB.AppendLine('    var PROFILES = {');
    var ProfileNames := TRuleCatalog.ProfileNames;
    for var pi := 0 to High(ProfileNames) do
    begin
      var PName := ProfileNames[pi];
      var PSet  := TRuleCatalog.GetProfile(PName);
      // Wildcard-Heuristik: wenn das Set alle Kinds enthaelt, behandeln
      // wir es als "all" (sparen das Inline-Listing aller ~107 Namen).
      var IsAll : Boolean := True;
      for var K := Low(TFindingKind) to High(TFindingKind) do
        if not (K in PSet) then begin IsAll := False; Break; end;
      SB.Append('      "');
      // T2: HIER war der scharfe Fall. Profilnamen kommen aus
      // rules/sca-rules.json; HtmlEscape laesst den Backslash durch,
      // und ein Profil 'win32\' beendete das Literal nicht mehr.
      SB.Append(JsonForScript(PName));
      SB.Append('": {all:');
      if IsAll then SB.Append('true,') else SB.Append('false,');
      SB.Append(' kinds:{');
      if not IsAll then
      begin
        var First : Boolean := True;
        for var K := Low(TFindingKind) to High(TFindingKind) do
          if K in PSet then
          begin
            if not First then SB.Append(',');
            SB.Append('"');
            SB.Append(JsonForScript(KindName(K)));   // T2: JS-Kontext
            SB.Append('":1');
            First := False;
          end;
      end;
      SB.Append('}}');
      if pi < High(ProfileNames) then SB.Append(',');
      SB.AppendLine;
    end;
    SB.AppendLine('    };');
    SB.AppendLine('  (function() {');
    SB.AppendLine('    var table  = document.getElementById(''findingsTable'');');
    SB.AppendLine('    var tbody  = table.querySelector(''tbody'');');
    SB.AppendLine('    var rowCnt = document.getElementById(''rowCount'');');
    SB.AppendLine('    var fileSel = document.getElementById(''fileFilter'');');
    SB.AppendLine('    var ruleSel = document.getElementById(''ruleFilter'');');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Detail-Drawer: Klick auf Befund-Zeile oeffnet die Details ----');
    SB.AppendLine('    // seitlich (gleiches Bediengefuehl wie der Detektor-Katalog). Die');
    SB.AppendLine('    // versteckte Hint-Zeile ist nur noch Datenquelle: ihr Zelleninhalt');
    SB.AppendLine('    // wird beim Oeffnen in den Drawer geklont. Lazy-Lookup statt');
    SB.AppendLine('    // Init-Cache: das Drawer-Markup steht hinter </main>, also NACH');
    SB.AppendLine('    // diesem Skript im Dokument.');
    SB.AppendLine('    function drawerEl() { return document.getElementById(''drawer''); }');
    SB.AppendLine('    function closeDrawer() {');
    SB.AppendLine('      var dw = drawerEl(); if (!dw) return;');
    SB.AppendLine('      dw.classList.remove(''offen'');');
    SB.AppendLine('      document.querySelectorAll(''tr.finding.open'').forEach(function(r) {');
    SB.AppendLine('        r.classList.remove(''open'');');
    SB.AppendLine('        var t = r.querySelector(''td.toggle'');');
    SB.AppendLine('        if (t && t.textContent.length > 0) t.innerHTML = ''&#9656;'';');
    SB.AppendLine('      });');
    SB.AppendLine('    }');
    // Editorhilfen (Nico 2026-10-29): die Liste je Regel steht EINMAL im
    // Regel-Report (ul.eh-list[data-eh]); eine Fundzeile traegt nur
    // div.eh-ref[data-eh]. Beim Oeffnen haengt fillEditorHelps die Liste
    // mit dem Zeilenkopf 'Editorhilfen:' in den Klon. Kein Wert im
    // Selektor: die Listen werden einmal ueber ihr Attribut in eine
    // Tabelle gelesen (Lehre UrlHash_NoValueInsideSelector). Nur mit
    // AOptions.EditorHelp - ohne bleibt das Skript das alte.
    if AOptions.EditorHelp then
    begin
      SB.AppendLine('    var EH_LISTS = null;');
      SB.AppendLine('    function fillEditorHelps(root) {');
      SB.AppendLine('      if (!EH_LISTS) {');
      SB.AppendLine('        EH_LISTS = Object.create(null);');
      SB.AppendLine('        document.querySelectorAll("ul.eh-list").forEach(function(u) {');
      SB.AppendLine('          var k = u.getAttribute("data-eh");');
      SB.AppendLine('          if (k && !EH_LISTS[k]) EH_LISTS[k] = u;');
      SB.AppendLine('        });');
      SB.AppendLine('      }');
      SB.AppendLine('      root.querySelectorAll("div.eh-ref").forEach(function(ref) {');
      SB.AppendLine('        var ul = EH_LISTS[ref.getAttribute("data-eh") || ""];');
      SB.AppendLine('        if (!ul) return;');
      SB.AppendLine('        ref.classList.add("eh-zeile");');
      SB.AppendLine('        var lbl = document.createElement("span");');
      SB.AppendLine('        lbl.className = "eh-lbl";');
      SB.AppendLine('        lbl.setAttribute("data-i18n", "hint-eh");');
      SB.AppendLine('        lbl.textContent = T("hint-eh");');
      SB.AppendLine('        ref.appendChild(lbl);');
      SB.AppendLine('        ref.appendChild(document.createTextNode(": "));');
      SB.AppendLine('        ref.appendChild(ul.cloneNode(true));');
      SB.AppendLine('      });');
      SB.AppendLine('    }');
    end;
    SB.AppendLine('    function openDrawer(row, hint) {');
    SB.AppendLine('      var dw = drawerEl(); if (!dw) return;');
    SB.AppendLine('      i18nAria(dw);');
    SB.AppendLine('      var kopf   = document.getElementById(''drawer-kopf'');');
    SB.AppendLine('      var inhalt = document.getElementById(''drawer-inhalt'');');
    SB.AppendLine('      if (!kopf || !inhalt) return;');
    SB.AppendLine('      // Kopf aus den Zellen der Zeile - kein zusaetzliches Markup je');
    SB.AppendLine('      // Fund noetig (Report kann sehr gross sein). DOM-API statt');
    SB.AppendLine('      // innerHTML-Bau, damit Zellentexte nicht re-escaped werden muessen.');
    SB.AppendLine('      var sevCls = row.classList.contains(''err'')  ? ''sev-err''');
    SB.AppendLine('                 : row.classList.contains(''warn'') ? ''sev-warn''');
    SB.AppendLine('                 : row.classList.contains(''hint'') ? ''sev-hint'' : ''typ'';');
    SB.AppendLine('      function cellTxt(col) {');
    SB.AppendLine('        var c = row.children[colIndex[col]];');
    SB.AppendLine('        return c ? c.textContent : '''';');
    SB.AppendLine('      }');
    SB.AppendLine('      kopf.innerHTML = '''';');
    SB.AppendLine('      var h = document.createElement(''h2'');');
    SB.AppendLine('      h.textContent = cellTxt(''rule'');');
    SB.AppendLine('      kopf.appendChild(h);');
    SB.AppendLine('      var st = document.createElement(''div'');');
    SB.AppendLine('      st.className = ''drawer-status'';');
    SB.AppendLine('      function badge(cls, txt) {');
    SB.AppendLine('        if (!txt) return;');
    SB.AppendLine('        var s = document.createElement(''span'');');
    SB.AppendLine('        s.className = ''badge '' + cls;');
    SB.AppendLine('        s.textContent = txt;');
    SB.AppendLine('        st.appendChild(s);');
    SB.AppendLine('      }');
    SB.AppendLine('      badge(sevCls, cellTxt(''sev''));');
    SB.AppendLine('      badge(''konf'', cellTxt(''conf''));');
    SB.AppendLine('      badge(''typ'', cellTxt(''type''));');
    SB.AppendLine('      kopf.appendChild(st);');
    SB.AppendLine('      // Fundort rein symbolisch (Datei:Zeile + Methode) - keine Woerter,');
    SB.AppendLine('      // damit der Kopf ohne i18n-Eintraege auskommt.');
    SB.AppendLine('      var fileTxt = row.getAttribute(''data-file'') || '''';');
    SB.AppendLine('      var ortTxt  = fileTxt ? fileTxt + '':'' + cellTxt(''line'') : cellTxt(''line'');');
    SB.AppendLine('      if (cellTxt(''method'')) ortTxt += '' '' + String.fromCharCode(183) + '' '' + cellTxt(''method'');');
    SB.AppendLine('      if (ortTxt) {');
    SB.AppendLine('        var ort = document.createElement(''div'');');
    SB.AppendLine('        ort.className = ''drawer-ort'';');
    SB.AppendLine('        ort.textContent = ortTxt;');
    SB.AppendLine('        kopf.appendChild(ort);');
    SB.AppendLine('      }');
    SB.AppendLine('      // Inhalt = Klon der Hint-Zelle. Der Klon haengt im Dokument,');
    SB.AppendLine('      // applyLanguage uebersetzt seine data-i18n-Knoten also mit.');
    SB.AppendLine('      inhalt.innerHTML = hint.cells[0] ? hint.cells[0].innerHTML : '''';');
    if AOptions.EditorHelp then
      SB.AppendLine('      fillEditorHelps(inhalt);');
    SB.AppendLine('      dw.classList.add(''offen'');');
    SB.AppendLine('      dw.scrollTop = 0;');
    SB.AppendLine('    }');
    SB.AppendLine('    // Close-Button per Delegation - der Drawer steht im DOM hinter');
    SB.AppendLine('    // diesem Skript, ein Init-Listener faende ihn noch nicht.');
    SB.AppendLine('    document.addEventListener(''click'', function(e) {');
    SB.AppendLine('      if (e.target && e.target.id === ''drawer-schliessen'') closeDrawer();');
    SB.AppendLine('    });');
    SB.AppendLine('    function wireToggle(row) {');
    SB.AppendLine('      var hint = row.nextElementSibling;');
    SB.AppendLine('      if (!hint || !hint.classList.contains(''finding-hint'')) return;');
    SB.AppendLine('      row.addEventListener(''click'', function() {');
    SB.AppendLine('        // Zweiter Klick auf dieselbe Zeile schliesst (Toggle-Gefuehl).');
    SB.AppendLine('        if (row.classList.contains(''open'')) { closeDrawer(); return; }');
    SB.AppendLine('        closeDrawer();');
    SB.AppendLine('        row.classList.add(''open'');');
    SB.AppendLine('        var t = row.querySelector(''td.toggle'');');
    SB.AppendLine('        if (t) t.innerHTML = ''&#9662;'';');
    SB.AppendLine('        openDrawer(row, hint);');
    SB.AppendLine('      });');
    SB.AppendLine('    }');
    SB.AppendLine('    document.querySelectorAll(''tr.finding'').forEach(wireToggle);');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Sortierung: Klick auf Spaltenheader ----');
    SB.AppendLine('    // Spalten-Index im finding-tr - Toggle-Spalte ist immer Index 0,');
    SB.AppendLine('    // die optionale Datei-Spalte (Multi-File-Modus) schiebt alles ab Sev');
    SB.AppendLine('    // um eins nach rechts.');
    SB.AppendLine('    //   Multi-File:  Toggle=0, Datei=1, Sev=2, Konf=3, Typ=4, Zeile=5, Methode=6, Regel=7, Detail=8');
    SB.AppendLine('    //   Single-File: Toggle=0,           Sev=1, Konf=2, Typ=3, Zeile=4, Methode=5, Regel=6, Detail=7');
    SB.AppendLine('    var hasFile = !!table.querySelector(''th[data-col="file"]'');');
    SB.AppendLine('    var SEV_BASE = hasFile ? 2 : 1; // erste Spalte nach Toggle (+ ggf. Datei)');
    SB.AppendLine('    var colIndex = {');
    SB.AppendLine('      file:   1, // nur valide wenn hasFile - sortBy(''file'') wird nur wired wenn die Spalte existiert');
    SB.AppendLine('      sev:    SEV_BASE + 0,');
    SB.AppendLine('      conf:   SEV_BASE + 1,'); // Konfidenz-Spalte (#1) direkt nach Severity
    SB.AppendLine('      type:   SEV_BASE + 2,');
    SB.AppendLine('      line:   SEV_BASE + 3,');
    SB.AppendLine('      method: SEV_BASE + 4,');
    SB.AppendLine('      rule:   SEV_BASE + 5,');
    SB.AppendLine('      detail: SEV_BASE + 6');
    SB.AppendLine('    };');
    SB.AppendLine('    var numericCols = { line: true, sev: true, conf: true };');
    SB.AppendLine('    var currentSort = { col: null, desc: false };');
    SB.AppendLine('');
    SB.AppendLine('    function getKey(row, col) {');
    SB.AppendLine('      var idx = colIndex[col];');
    SB.AppendLine('      var cell = row.children[idx];');
    SB.AppendLine('      if (!cell) return '''';');
    SB.AppendLine('      // data-sort hat Vorrang (numerisch o. Rang), sonst textContent');
    SB.AppendLine('      var k = cell.getAttribute(''data-sort'');');
    SB.AppendLine('      return k !== null ? k : cell.textContent;');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    function compareRows(a, b, col, desc) {');
    SB.AppendLine('      var ka = getKey(a, col);');
    SB.AppendLine('      var kb = getKey(b, col);');
    SB.AppendLine('      var cmp;');
    SB.AppendLine('      if (numericCols[col]) {');
    SB.AppendLine('        cmp = (parseFloat(ka) || 0) - (parseFloat(kb) || 0);');
    SB.AppendLine('      } else {');
    SB.AppendLine('        cmp = ka.localeCompare(kb, ''de'', { sensitivity: ''base'' });');
    SB.AppendLine('      }');
    SB.AppendLine('      // Default-Prio-Sort (#1): beim Severity-Sort sekundaer nach Konfidenz');
    SB.AppendLine('      // (hoch=0 zuerst), tertiaer nach Quick-Fix-Verfuegbarkeit (QF zuerst).');
    SB.AppendLine('      if (cmp === 0 && col === ''sev'') {');
    SB.AppendLine('        var ca = parseInt(getKey(a, ''conf''), 10); if (isNaN(ca)) ca = 0;');
    SB.AppendLine('        var cb = parseInt(getKey(b, ''conf''), 10); if (isNaN(cb)) cb = 0;');
    SB.AppendLine('        cmp = ca - cb;');
    SB.AppendLine('        if (cmp === 0) {');
    SB.AppendLine('          var qa = (a.getAttribute(''data-qf'') === ''1'') ? 0 : 1;');
    SB.AppendLine('          var qb = (b.getAttribute(''data-qf'') === ''1'') ? 0 : 1;');
    SB.AppendLine('          cmp = qa - qb;');
    SB.AppendLine('        }');
    SB.AppendLine('      }');
    SB.AppendLine('      return desc ? -cmp : cmp;');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    function sortBy(col) {');
    SB.AppendLine('      // Bei zweitem Klick auf gleiche Spalte: Richtung umdrehen.');
    SB.AppendLine('      var desc = (currentSort.col === col) ? !currentSort.desc : false;');
    SB.AppendLine('      currentSort = { col: col, desc: desc };');
    SB.AppendLine('');
    SB.AppendLine('      // Header-Indikator');
    SB.AppendLine('      table.querySelectorAll(''th.sortable'').forEach(function(th) {');
    SB.AppendLine('        th.classList.remove(''sort-asc'', ''sort-desc'');');
    SB.AppendLine('        if (th.getAttribute(''data-col'') === col) {');
    SB.AppendLine('          th.classList.add(desc ? ''sort-desc'' : ''sort-asc'');');
    // aria-sort: die Richtung steckte bisher nur in der CSS-Klasse
    // und im daraus erzeugten Pfeil-Zeichen - fuer Screenreader
    // unsichtbar. Derselbe A11y-Restpunkt wie auf den beiden
    // Workbench-Seiten, hier gleich mit erledigt (08.09.).
    SB.AppendLine('          th.setAttribute(''aria-sort'', '
      + 'desc ? ''descending'' : ''ascending'');');
    SB.AppendLine('        } else th.removeAttribute(''aria-sort'');');
    SB.AppendLine('      });');
    SB.AppendLine('');
    SB.AppendLine('      // Pairs (finding, finding-hint?) zusammenhalten');
    SB.AppendLine('      var pairs = [];');
    SB.AppendLine('      var rows = Array.from(tbody.children);');
    SB.AppendLine('      for (var i = 0; i < rows.length; i++) {');
    SB.AppendLine('        var r = rows[i];');
    SB.AppendLine('        if (!r.classList.contains(''finding'')) continue;');
    SB.AppendLine('        var nxt = rows[i + 1];');
    SB.AppendLine('        if (nxt && nxt.classList.contains(''finding-hint''))');
    SB.AppendLine('          pairs.push([r, nxt]);');
    SB.AppendLine('        else');
    SB.AppendLine('          pairs.push([r, null]);');
    SB.AppendLine('      }');
    SB.AppendLine('      pairs.sort(function(p1, p2) {');
    SB.AppendLine('        return compareRows(p1[0], p2[0], col, desc);');
    SB.AppendLine('      });');
    SB.AppendLine('      // Re-attach in sortierter Reihenfolge');
    SB.AppendLine('      pairs.forEach(function(p) {');
    SB.AppendLine('        tbody.appendChild(p[0]);');
    SB.AppendLine('        if (p[1]) tbody.appendChild(p[1]);');
    SB.AppendLine('      });');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    table.querySelectorAll(''th.sortable'').forEach(function(th) {');
    SB.AppendLine('      th.addEventListener(''click'', function() {');
    SB.AppendLine('        sortBy(th.getAttribute(''data-col''));');
    SB.AppendLine('      });');
    SB.AppendLine('    });');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Datei- und Severity-Filter (kombinierbar) ----');
    SB.AppendLine('    var activeSev = ''''; // '''' = alle, sonst ''err''/''warn''/''hint''');
    SB.AppendLine('');
    SB.AppendLine('    // Bei Filter-Wechsel: offenen Drawer schliessen (samt Zeilen-');
    SB.AppendLine('    // Markierung), damit er nicht die Details eines Fundes aus einer');
    SB.AppendLine('    // anderen, jetzt weggefilterten Problem-Gruppe zeigt. Der Name');
    SB.AppendLine('    // bleibt aus der Klappzeilen-Aera - die Aufrufer sind dieselben.');
    SB.AppendLine('    function collapseAll() {');
    SB.AppendLine('      closeDrawer();');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    // QF_KINDS: Lookup-Set aller Kinds mit Quick-Fix.');
    SB.AppendLine('    // Wird einmalig aus ALL_KINDS aufgebaut, vom QF-Filter und vom');
    SB.AppendLine('    // Sprint-Snapshot benutzt.');
    SB.AppendLine('    var QF_KINDS = {};');
    SB.AppendLine('    ALL_KINDS.forEach(function(k) { if (k.qf === 1) QF_KINDS[k.n] = 1; });');
    SB.AppendLine('');
    SB.AppendLine('    var searchInput = document.getElementById(''searchInput'');');
    SB.AppendLine('    var confFilter  = document.getElementById(''confFilter''); // #1: "nur belastbare Funde"');
    SB.AppendLine('    var baseNewFilter = document.getElementById(''baseNewFilter''); // #7: nur NEU seit Baseline');
    SB.AppendLine('');
    SB.AppendLine('    function applyFilter() {');
    SB.AppendLine('      var fileVal = fileSel ? fileSel.value : '''';');
    SB.AppendLine('      // Gruppen-Filter: "base:<Basename>" matcht alle Files mit gleichem');
    SB.AppendLine('      // Basename (z.B. uMainForm.pas + uMainForm.dfm). Sonst exact match.');
    SB.AppendLine('      var isGroup = fileVal && fileVal.indexOf(''base:'') === 0;');
    SB.AppendLine('      var groupVal = isGroup ? fileVal.substring(5) : '''';');
    SB.AppendLine('      // Rule-Filter: all / top10 / qf / profile:<Name> /');
    SB.AppendLine('      // kind:<Name> (Klick auf Eintrag in Top-Detektoren-Liste).');
    SB.AppendLine('      var ruleVal = ruleSel ? ruleSel.value : ''all'';');
    SB.AppendLine('      var pinnedKind = (ruleVal.indexOf(''kind:'') === 0) ? ruleVal.substring(5) : '''';');
    SB.AppendLine('      var profileName = (ruleVal.indexOf(''profile:'') === 0) ? ruleVal.substring(8) : '''';');
    SB.AppendLine('      var profileDef = profileName ? PROFILES[profileName] : null;');
    SB.AppendLine('      var q = searchInput ? searchInput.value.trim().toLowerCase() : '''';');
    SB.AppendLine('      var confOn = confFilter && confFilter.checked; // fcLow ausblenden');
    SB.AppendLine('      var baseOn = baseNewFilter && baseNewFilter.checked; // #7 nur NEU');
    SB.AppendLine('      var visible = 0;');
    SB.AppendLine('      // Master-Scope-Counts pro Severity. Werden in den Top-Kacheln');
    SB.AppendLine('      // angezeigt und reflektieren NUR Datei-+Rule-Filter, NICHT die');
    SB.AppendLine('      // Sev-Klick-Auswahl (sonst wuerden die anderen Badges auf 0');
    SB.AppendLine('      // fallen sobald man "Fehler" klickt - verwirrend).');
    SB.AppendLine('      var nErr = 0, nWarn = 0, nHint = 0, nRead = 0;');
    SB.AppendLine('      document.querySelectorAll(''tr.finding'').forEach(function(row) {');
    SB.AppendLine('        var fileOk;');
    SB.AppendLine('        if (!fileVal) fileOk = true;');
    SB.AppendLine('        else if (isGroup) fileOk = row.getAttribute(''data-base'') === groupVal;');
    SB.AppendLine('        else fileOk = row.getAttribute(''data-file'') === fileVal;');
    SB.AppendLine('        var sevOk  = !activeSev || row.classList.contains(activeSev);');
    SB.AppendLine('        var rk = row.getAttribute(''data-rule'') || '''';');
    SB.AppendLine('        var ruleOk;');
    SB.AppendLine('        if (pinnedKind)                     ruleOk = (rk === pinnedKind);');
    SB.AppendLine('        else if (ruleVal === ''top10'')      ruleOk = TOP10_KINDS[rk] === 1;');
    SB.AppendLine('        else if (ruleVal === ''qf'')         ruleOk = QF_KINDS[rk] === 1;');
    SB.AppendLine('        else if (ruleVal === ''sec'')        ruleOk = row.getAttribute(''data-sec'') === ''1''; // #3 Security-Filter');
    SB.AppendLine('        else if (profileDef)                ruleOk = profileDef.all || (profileDef.kinds[rk] === 1);');
    SB.AppendLine('        else ruleOk = true; // ''all''');
    SB.AppendLine('        // Volltextsuche - matched gegen data-search (Methode + Datei + Detail + Regel).');
    SB.AppendLine('        var searchOk = !q || ((row.getAttribute(''data-search'') || '''').indexOf(q) !== -1);');
    SB.AppendLine('        // Konfidenz-Filter (#1): blendet fcLow aus wenn aktiv.');
    SB.AppendLine('        var confOk = !confOn || (row.getAttribute(''data-conf'') !== ''low'');');
    SB.AppendLine('        // Baseline-Filter (#7): nur NEU-Zeilen wenn aktiv (data-bstatus=new).');
    SB.AppendLine('        var baseOk = !baseOn || (row.getAttribute(''data-bstatus'') === ''new'');');
    SB.AppendLine('        // Master-Scope = fileOk && ruleOk && searchOk && confOk && baseOk (ohne sev). Daraus die Kacheln.');
    SB.AppendLine('        if (fileOk && ruleOk && searchOk && confOk && baseOk) {');
    SB.AppendLine('          if      (row.classList.contains(''err''))  nErr++;');
    SB.AppendLine('          else if (row.classList.contains(''warn'')) nWarn++;');
    SB.AppendLine('          else if (row.classList.contains(''hint'')) nHint++;');
    SB.AppendLine('          // Lesefehler zaehlen in KEINE Severity-Kachel, aber in die');
    SB.AppendLine('          // Gesamtzahl - das server-seitige nTotal enthaelt sie auch.');
    SB.AppendLine('          // Ohne diesen Zaehler sprang die Gesamt-Kachel bei der');
    SB.AppendLine('          // ersten Filter-Interaktion (finales Review, R6).');
    SB.AppendLine('          else if (row.classList.contains(''readerr'')) nRead++;');
    SB.AppendLine('        }');
    SB.AppendLine('        var match  = fileOk && sevOk && ruleOk && searchOk && confOk && baseOk;');
    SB.AppendLine('        row.style.display = match ? '''' : ''none'';');
    SB.AppendLine('        // Die Hint-Zeile braucht kein Display-Management mehr - sie ist');
    SB.AppendLine('        // per CSS dauerhaft unsichtbar und nur Datenquelle des Drawers.');
    SB.AppendLine('        if (match) visible++;');
    SB.AppendLine('      });');
    SB.AppendLine('      // Wird der gerade gezeigte Fund weggefiltert (z.B. Live-Suche,');
    SB.AppendLine('      // die ohne collapseAll laeuft), schliesst der Drawer mit - er');
    SB.AppendLine('      // zeigte sonst die Details eines unsichtbaren Fundes.');
    SB.AppendLine('      var opened = document.querySelector(''tr.finding.open'');');
    SB.AppendLine('      if (opened && opened.style.display === ''none'') closeDrawer();');
    SB.AppendLine('      if (rowCnt) { rowCnt.dataset.count = visible; rowCnt.innerHTML = T("row-count", visible); }');
    SB.AppendLine('      // Master-Kacheln updaten - reflektieren den Datei-+Rule-Scope.');
    SB.AppendLine('      var cErr  = document.getElementById(''count-err'');');
    SB.AppendLine('      var cWarn = document.getElementById(''count-warn'');');
    SB.AppendLine('      var cHint = document.getElementById(''count-hint'');');
    SB.AppendLine('      var cTot  = document.getElementById(''count-tot'');');
    SB.AppendLine('      if (cErr)  cErr.textContent  = nErr;');
    SB.AppendLine('      if (cWarn) cWarn.textContent = nWarn;');
    SB.AppendLine('      if (cHint) cHint.textContent = nHint;');
    SB.AppendLine('      if (cTot)  cTot.textContent  = (nErr + nWarn + nHint + nRead);');
    SB.AppendLine('      // URL-Hash aktualisieren (replaceState = kein History-Eintrag,');
    SB.AppendLine('      // sonst wuerde jeder Tastendruck im Search-Feld die Back-Button-');
    SB.AppendLine('      // History fluten).');
    SB.AppendLine('      syncUrlHash();');
    SB.AppendLine('    }');
    SB.AppendLine('    if (fileSel) fileSel.addEventListener(''change'', function() {');
    SB.AppendLine('      collapseAll();');
    SB.AppendLine('      applyFilter();');
    SB.AppendLine('    });');
    SB.AppendLine('    if (ruleSel) ruleSel.addEventListener(''change'', function() {');
    SB.AppendLine('      collapseAll();');
    SB.AppendLine('      rebuildTopDetectors();');
    SB.AppendLine('      applyFilter();');
    SB.AppendLine('    });');
    SB.AppendLine('    if (searchInput) {');
    SB.AppendLine('      // input statt change - liveupdate beim Tippen, ohne Enter abzuwarten.');
    SB.AppendLine('      var searchTimer = null;');
    SB.AppendLine('      searchInput.addEventListener(''input'', function() {');
    SB.AppendLine('        // Mini-Debounce: vermeidet bei jedem Buchstaben einen Full-Pass');
    SB.AppendLine('        // ueber alle Befund-Zeilen wenn die Tabelle gross ist.');
    SB.AppendLine('        if (searchTimer) clearTimeout(searchTimer);');
    SB.AppendLine('        searchTimer = setTimeout(applyFilter, 120);');
    SB.AppendLine('      });');
    SB.AppendLine('    }');
    SB.AppendLine('    if (confFilter) confFilter.addEventListener(''change'', function() {');
    SB.AppendLine('      collapseAll();');
    SB.AppendLine('      applyFilter();');
    SB.AppendLine('    });');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Top-Detektoren-Liste live aus ALL_KINDS + Profile-Filter ----');
    SB.AppendLine('    // profile:<Name> reduziert den Pool auf die Profile-Kinds (Wildcard');
    SB.AppendLine('    // "all" durchlaesst alles). all/top10/kind:X zeigen die volle Top-N');
    SB.AppendLine('    // (damit der User immer pivotieren kann).');
    SB.AppendLine('    function rebuildTopDetectors() {');
    SB.AppendLine('      var ol = document.querySelector(''.top-detectors ol'');');
    SB.AppendLine('      var h2 = document.querySelector(''.top-detectors h2'');');
    SB.AppendLine('      if (!ol) return;');
    SB.AppendLine('      var rv = ruleSel ? ruleSel.value : ''all'';');
    SB.AppendLine('      var profileName = (rv.indexOf(''profile:'') === 0) ? rv.substring(8) : '''';');
    SB.AppendLine('      var profileDef = profileName ? PROFILES[profileName] : null;');
    SB.AppendLine('      var pool;');
    SB.AppendLine('      if (profileDef && !profileDef.all) {');
    SB.AppendLine('        pool = ALL_KINDS.filter(function(k){ return profileDef.kinds[k.n] === 1; });');
    SB.AppendLine('      } else {');
    SB.AppendLine('        pool = ALL_KINDS;');
    SB.AppendLine('      }');
    SB.AppendLine('      var topN = pool.slice(0, TOP_N);');
    SB.AppendLine('      var html = '''';');
    SB.AppendLine('      topN.forEach(function(k) {');
    SB.AppendLine('        var qfHtml = (k.qf === 1)');
    SB.AppendLine('          ? '' <span class="td-qf" data-i18n-title="ttl-qf" title="'' + T("ttl-qf").replace(/&[#a-z0-9]+;/g, "") + ''">QF</span>''');
    SB.AppendLine('          : '''';');
    SB.AppendLine('        html += ''<li data-kind="'' + k.n + ''">'' +');
    SB.AppendLine('                ''<span class="td-name">'' + k.n + ''</span> '' +');
    SB.AppendLine('                ''<span class="td-count">'' + k.c + ''</span>'' +');
    SB.AppendLine('                qfHtml + ''</li>'';');
    SB.AppendLine('      });');
    SB.AppendLine('      ol.innerHTML = html;');
    // i18n-treu: dieselbe Ueberschrift traegt data-i18n="hdr-top-detectors";
    // ein deutsches Literal hier hat sie beim ersten Rebuild fuer JEDE
    // Sprache ueberschrieben, und applyLanguage las danach stale
    // data-top-n-Werte (G3-4). Jetzt pflegen wir die data-Attribute und
    // rendern ueber T(...) - der naechste Sprachwechsel bleibt korrekt.
    SB.AppendLine('      if (h2) {');
    SB.AppendLine('        h2.dataset.topN = topN.length;');
    SB.AppendLine('        h2.dataset.topTotal = pool.length;');
    SB.AppendLine('        h2.textContent = T(''hdr-top-detectors'', h2.dataset.topN, h2.dataset.topTotal);');
    SB.AppendLine('      }');
    SB.AppendLine('      ol.querySelectorAll(''li[data-kind]'').forEach(wireTopDetectorClick);');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    // Klick auf einen Eintrag in der Top-Detektoren-Liste setzt');
    SB.AppendLine('    // den Rule-Filter auf "kind:<Name>" (Einzel-Detektor).');
    SB.AppendLine('    // Erneuter Klick auf den gleichen Eintrag setzt zurueck.');
    SB.AppendLine('    function wireTopDetectorClick(li) {');
    SB.AppendLine('      li.addEventListener(''click'', function() {');
    SB.AppendLine('        if (!ruleSel) return;');
    SB.AppendLine('        var kind = li.getAttribute(''data-kind'');');
    SB.AppendLine('        var pinned = ''kind:'' + kind;');
    SB.AppendLine('        if (ruleSel.value === pinned) {');
    SB.AppendLine('          ruleSel.value = ''all'';');
    SB.AppendLine('        } else {');
    SB.AppendLine('          var existing = ruleSel.querySelector(''option[value="'' + pinned + ''"]'');');
    SB.AppendLine('          if (!existing) {');
    SB.AppendLine('            var opt = document.createElement(''option'');');
    SB.AppendLine('            opt.value = pinned;');
    SB.AppendLine('            opt.textContent = ''Nur: '' + kind;');
    SB.AppendLine('            ruleSel.appendChild(opt);');
    SB.AppendLine('          }');
    SB.AppendLine('          ruleSel.value = pinned;');
    SB.AppendLine('        }');
    SB.AppendLine('        collapseAll();');
    SB.AppendLine('        rebuildTopDetectors();');
    SB.AppendLine('        applyFilter();');
    SB.AppendLine('      });');
    SB.AppendLine('    }');
    SB.AppendLine('    document.querySelectorAll(''.top-detectors li[data-kind]'').forEach(wireTopDetectorClick);');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Klick auf Top-Datei setzt den Datei-Filter (#11) ----');
    SB.AppendLine('    // Reuse des vorhandenen Dropdown-Handlers via dispatch(''change'') -');
    SB.AppendLine('    // kein zweites Filtersystem. Falls die Option per Sev-Filter versteckt');
    SB.AppendLine('    // ist, vorher sichtbar schalten, damit die Auswahl greift.');
    SB.AppendLine('    function wireTopFileClick(li) {');
    SB.AppendLine('      li.addEventListener(''click'', function() {');
    SB.AppendLine('        if (!fileSel) return;');
    SB.AppendLine('        var fn = li.getAttribute(''data-file'');');
    SB.AppendLine('        var opt = fileSel.querySelector(''option[value="'' + fn.replace(/"/g, ''\\"'') + ''"]'');');
    SB.AppendLine('        if (opt) opt.hidden = false;');
    SB.AppendLine('        fileSel.value = fn;');
    SB.AppendLine('        fileSel.dispatchEvent(new Event(''change''));');
    SB.AppendLine('      });');
    SB.AppendLine('    }');
    SB.AppendLine('    document.querySelectorAll(''.top-files li[data-file]'').forEach(wireTopFileClick);');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Datei-Dropdown auf Severity-Filter abstimmen ----');
    SB.AppendLine('    // Wenn ein Severity-Filter aktiv ist, blendet diese Funktion alle');
    SB.AppendLine('    // <option>-Eintraege aus, deren data-sev den activeSev nicht enthaelt.');
    SB.AppendLine('    // Die "Alle"-Option (value="") bleibt immer sichtbar. Wenn das aktuell');
    SB.AppendLine('    // gewaehlte File durch den Filter verschwindet, wird auf "Alle"');
    SB.AppendLine('    // zurueckgesetzt - das verhindert verwirrende leere Tabellen-Ansichten.');
    SB.AppendLine('    function applyFileDropdownVisibility() {');
    SB.AppendLine('      if (!fileSel) return;');
    SB.AppendLine('      var opts = fileSel.querySelectorAll(''option'');');
    SB.AppendLine('      var visible = 0;');
    SB.AppendLine('      for (var i = 0; i < opts.length; i++) {');
    SB.AppendLine('        var opt = opts[i];');
    SB.AppendLine('        if (!opt.value) {');
    SB.AppendLine('          // "Alle"-Option immer sichtbar lassen');
    SB.AppendLine('          opt.hidden = false;');
    SB.AppendLine('          continue;');
    SB.AppendLine('        }');
    SB.AppendLine('        if (!activeSev) {');
    SB.AppendLine('          opt.hidden = false;');
    SB.AppendLine('          visible++;');
    SB.AppendLine('          continue;');
    SB.AppendLine('        }');
    SB.AppendLine('        var ds = opt.getAttribute(''data-sev'') || '''';');
    SB.AppendLine('        var sevList = (ds.length > 0) ? ds.split('','') : [];');
    SB.AppendLine('        var match = sevList.indexOf(activeSev) !== -1;');
    SB.AppendLine('        opt.hidden = !match;');
    SB.AppendLine('        if (match) visible++;');
    SB.AppendLine('      }');
    SB.AppendLine('      // "Alle (N Dateien)" - Counter aktualisieren (i18n via T)');
    SB.AppendLine('      var allOpt = fileSel.querySelector(''option[value=""]'');');
    SB.AppendLine('      if (allOpt) {');
    SB.AppendLine('        var cnt = activeSev ? visible : (opts.length - 1);');
    SB.AppendLine('        allOpt.dataset.count = cnt;');
    SB.AppendLine('        allOpt.textContent   = T("opt-all-files", cnt);');
    SB.AppendLine('      }');
    SB.AppendLine('      // Aktuelle Auswahl unsichtbar geworden -> auf "Alle" zuruecksetzen');
    SB.AppendLine('      var sel = fileSel.selectedOptions && fileSel.selectedOptions[0];');
    SB.AppendLine('      if (sel && sel.hidden) fileSel.value = '''';');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    // Klick auf Severity-Badge filtert die Tabelle. Erneuter Klick auf');
    SB.AppendLine('    // bereits aktive Badge schaltet zurueck auf Gesamt.');
    SB.AppendLine('    document.querySelectorAll(''.sev-filter'').forEach(function(badge) {');
    SB.AppendLine('      badge.addEventListener(''click'', function() {');
    SB.AppendLine('        var newSev = badge.getAttribute(''data-sev'') || '''';');
    SB.AppendLine('        if (newSev === activeSev && newSev !== '''') {');
    SB.AppendLine('          // gleiche Badge erneut -> auf Gesamt zuruecksetzen');
    SB.AppendLine('          newSev = '''';');
    SB.AppendLine('        }');
    SB.AppendLine('        activeSev = newSev;');
    SB.AppendLine('        document.querySelectorAll(''.sev-filter'').forEach(function(b) {');
    SB.AppendLine('          var bSev = b.getAttribute(''data-sev'') || '''';');
    SB.AppendLine('          b.classList.toggle(''sev-active'', bSev === activeSev);');
    SB.AppendLine('        });');
    SB.AppendLine('        collapseAll();');
    SB.AppendLine('        applyFileDropdownVisibility();');
    SB.AppendLine('        applyFilter();');
    SB.AppendLine('      });');
    SB.AppendLine('    });');
    SB.AppendLine('');
    SB.AppendLine('    // ============================================================');
    SB.AppendLine('    // Tech-Lead-Tools: URL-Hash, Keyboard, Sprint-Export, Help-Overlay');
    SB.AppendLine('    // ============================================================');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Toast: kurze Bestaetigung bei Clipboard-Aktionen ----');
    SB.AppendLine('    var toastEl = null;');
    SB.AppendLine('    function showToast(msg) {');
    SB.AppendLine('      if (!toastEl) {');
    SB.AppendLine('        toastEl = document.createElement(''div'');');
    SB.AppendLine('        toastEl.className = ''toast'';');
    SB.AppendLine('        document.body.appendChild(toastEl);');
    SB.AppendLine('      }');
    SB.AppendLine('      toastEl.textContent = msg;');
    SB.AppendLine('      toastEl.classList.add(''show'');');
    SB.AppendLine('      clearTimeout(toastEl._t);');
    SB.AppendLine('      toastEl._t = setTimeout(function() { toastEl.classList.remove(''show''); }, 1800);');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    function copyToClipboard(text) {');
    SB.AppendLine('      // Clipboard-API mit Fallback. Synchrones execCommand-Fallback fuer');
    SB.AppendLine('      // file:// Origin wo navigator.clipboard nicht immer verfuegbar ist.');
    SB.AppendLine('      if (navigator.clipboard && navigator.clipboard.writeText) {');
    SB.AppendLine('        navigator.clipboard.writeText(text).then(');
    SB.AppendLine('          function() { showToast(''In Zwischenablage kopiert''); },');
    SB.AppendLine('          function()  { fallbackCopy(text); });');
    SB.AppendLine('      } else { fallbackCopy(text); }');
    SB.AppendLine('    }');
    SB.AppendLine('    function fallbackCopy(text) {');
    SB.AppendLine('      var ta = document.createElement(''textarea'');');
    SB.AppendLine('      ta.value = text;');
    SB.AppendLine('      ta.style.position = ''fixed'';');
    SB.AppendLine('      ta.style.opacity  = ''0'';');
    SB.AppendLine('      document.body.appendChild(ta);');
    SB.AppendLine('      ta.select();');
    SB.AppendLine('      try { document.execCommand(''copy''); showToast(''In Zwischenablage kopiert''); }');
    SB.AppendLine('      catch(e) { showToast(''Kopieren fehlgeschlagen''); }');
    SB.AppendLine('      document.body.removeChild(ta);');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    // ---- URL-Hash-Sync (Sicht teilen / Bookmark-Restore) ----');
    SB.AppendLine('    // Format: #sev=err&rule=kind:fkXyz&file=foo.pas&q=text');
    SB.AppendLine('    // sev/rule/file/q sind alle optional. Tech-Lead kopiert die URL,');
    SB.AppendLine('    // schickt sie ans Team - Empfaenger oeffnet sie und sieht exakt');
    SB.AppendLine('    // den gleichen Filter-Zustand.');
    SB.AppendLine('    var suspendHashSync = false;');
    SB.AppendLine('    function syncUrlHash() {');
    SB.AppendLine('      if (suspendHashSync) return;');
    SB.AppendLine('      var parts = [];');
    SB.AppendLine('      if (activeSev) parts.push(''sev='' + encodeURIComponent(activeSev));');
    SB.AppendLine('      if (ruleSel && ruleSel.value && ruleSel.value !== ''all'')');
    SB.AppendLine('        parts.push(''rule='' + encodeURIComponent(ruleSel.value));');
    SB.AppendLine('      if (fileSel && fileSel.value)');
    SB.AppendLine('        parts.push(''file='' + encodeURIComponent(fileSel.value));');
    SB.AppendLine('      if (searchInput && searchInput.value.trim())');
    SB.AppendLine('        parts.push(''q='' + encodeURIComponent(searchInput.value.trim()));');
    SB.AppendLine('      if (confFilter && confFilter.checked) parts.push(''conf=1''); // #1');
    SB.AppendLine('      var hash = parts.length ? (''#'' + parts.join(''&'')) : ''#'';');
    SB.AppendLine('      // replaceState statt assign-to-hash, sonst rufen wir uns selbst');
    SB.AppendLine('      // via hashchange wieder auf.');
    SB.AppendLine('      try { history.replaceState(null, '''', hash); }');
    SB.AppendLine('      catch(e) { /* file:// in manchen Browsern */ }');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    function loadFromUrlHash() {');
    SB.AppendLine('      var h = location.hash.replace(/^#/, '''');');
    SB.AppendLine('      if (!h) return;');
    SB.AppendLine('      suspendHashSync = true;');
    SB.AppendLine('      try {');
    SB.AppendLine('        var params = {};');
    SB.AppendLine('        h.split(''&'').forEach(function(kv) {');
    SB.AppendLine('          var eq = kv.indexOf(''='');');
    SB.AppendLine('          if (eq < 0) return;');
    SB.AppendLine('          params[kv.substring(0, eq)] = decodeURIComponent(kv.substring(eq + 1));');
    SB.AppendLine('        });');
    SB.AppendLine('        if (params.sev) {');
    SB.AppendLine('          activeSev = params.sev;');
    SB.AppendLine('          document.querySelectorAll(''.sev-filter'').forEach(function(b) {');
    SB.AppendLine('            var bSev = b.getAttribute(''data-sev'') || '''';');
    SB.AppendLine('            b.classList.toggle(''sev-active'', bSev === activeSev);');
    SB.AppendLine('          });');
    SB.AppendLine('        }');
    SB.AppendLine('        if (params.rule && ruleSel) {');
    SB.AppendLine('          // Falls die Option noch nicht existiert (kind:X), erstellen.');
    SB.AppendLine('          // T6: KEIN querySelector mit eingesetztem Wert - der Wert');
    SB.AppendLine('          // kommt aus dem URL-Hash und ist beliebig. Ueber die options');
    SB.AppendLine('          // laufen und value vergleichen laesst sich nicht injizieren.');
    SB.AppendLine('          var opt = null;');
    SB.AppendLine('          for (var oi = 0; oi < ruleSel.options.length; oi++)');
    SB.AppendLine('            if (ruleSel.options[oi].value === params.rule)');
    SB.AppendLine('              { opt = ruleSel.options[oi]; break; }');
    SB.AppendLine('          if (!opt && params.rule.indexOf(''kind:'') === 0) {');
    SB.AppendLine('            opt = document.createElement(''option'');');
    SB.AppendLine('            opt.value = params.rule;');
    SB.AppendLine('            opt.textContent = ''Nur: '' + params.rule.substring(5);');
    SB.AppendLine('            ruleSel.appendChild(opt);');
    SB.AppendLine('          }');
    SB.AppendLine('          if (opt) ruleSel.value = params.rule;');
    SB.AppendLine('        }');
    SB.AppendLine('        if (params.file && fileSel) {');
    SB.AppendLine('          // T6: derselbe Weg wie bei params.rule. Der bisherige');
    SB.AppendLine('          // Ersatz von '''' half gegen Anfuehrungszeichen, nicht gegen');
    SB.AppendLine('          // Backslashes - Dateinamen unter Windows sind voll davon.');
    SB.AppendLine('          var fopt = null;');
    SB.AppendLine('          for (var fi = 0; fi < fileSel.options.length; fi++)');
    SB.AppendLine('            if (fileSel.options[fi].value === params.file)');
    SB.AppendLine('              { fopt = fileSel.options[fi]; break; }');
    SB.AppendLine('          if (fopt) fileSel.value = params.file;');
    SB.AppendLine('        }');
    SB.AppendLine('        if (params.q && searchInput) searchInput.value = params.q;');
    SB.AppendLine('        if (params.conf === ''1'' && confFilter) confFilter.checked = true; // #1');
    SB.AppendLine('      } catch(e) {');
    SB.AppendLine('        // T6: ein unbrauchbarer Teilen-Link darf hoechstens');
    SB.AppendLine('        // bedeuten, dass KEIN Filter gesetzt wird. Vorher verliess');
    SB.AppendLine('        // die Ausnahme loadFromUrlHash() und riss Sprache, Theme,');
    SB.AppendLine('        // Tastaturbedienung und Baseline mit - die Seite stand still');
    SB.AppendLine('        // auf Deutsch und hell da, ohne dass etwas darauf hinwies.');
    SB.AppendLine('      } finally {');
    SB.AppendLine('        suspendHashSync = false;');
    SB.AppendLine('      }');
    SB.AppendLine('      rebuildTopDetectors();');
    SB.AppendLine('      applyFileDropdownVisibility();');
    SB.AppendLine('      applyFilter();');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Sprint-Snapshot: Top-N sichtbare Befunde als Markdown ----');
    SB.AppendLine('    // Output-Format gezielt fuer Issue-Tracker (Linear/Jira/GitHub):');
    SB.AppendLine('    //   ## Sprint-Backlog: Static Code Analysis');
    SB.AppendLine('    //   - [ ] **Error** uMainForm.pas:42 - fkNilDeref - <detail>');
    SB.AppendLine('    //   ...');
    SB.AppendLine('    // Plus Top-N Detektor-Aggregat fuer Sprint-Themen.');
    SB.AppendLine('    function buildSprintMarkdown() {');
    SB.AppendLine('      var MAX = 20; // Top-20 ist eine machbare Sprint-Liste');
    SB.AppendLine('      var rows = Array.from(document.querySelectorAll(''tr.finding''))');
    SB.AppendLine('        .filter(function(r) { return r.style.display !== ''none''; });');
    SB.AppendLine('      // Severity-Reihenfolge: rows sind schon sortiert via sortBy(''sev''),');
    SB.AppendLine('      // falls aber der User umgesortet hat: explizit nach Rang sortieren');
    SB.AppendLine('      // (Errors zuerst, fuer das Sprint-Backlog ist das die richtige Prio).');
    SB.AppendLine('      rows.sort(function(a, b) {');
    SB.AppendLine('        var ra = parseInt(a.querySelector(''td.sev'').getAttribute(''data-sort''), 10) || 9;');
    SB.AppendLine('        var rb = parseInt(b.querySelector(''td.sev'').getAttribute(''data-sort''), 10) || 9;');
    SB.AppendLine('        return ra - rb;');
    SB.AppendLine('      });');
    SB.AppendLine('      var picks = rows.slice(0, MAX);');
    SB.AppendLine('      var md = ''## Sprint-Backlog: Static Code Analysis\n\n'';');
    SB.AppendLine('      md += T("sprint-header", rows.length, picks.length) + ''\n\n'';');
    SB.AppendLine('      picks.forEach(function(r) {');
    SB.AppendLine('        var sev    = r.querySelector(''td.sev'') ? r.querySelector(''td.sev'').textContent.trim() : '''';');
    SB.AppendLine('        var file   = r.getAttribute(''data-file'') || '''';');
    SB.AppendLine('        var rule   = r.getAttribute(''data-rule'') || '''';');
    SB.AppendLine('        var qf     = (QF_KINDS[rule] === 1) ? '' [QF]'' : '''';');
    SB.AppendLine('        // Spalten-Reihenfolge: Toggle | (Datei?) | Sev | Typ | Zeile | Methode | Regel | Detail');
    SB.AppendLine('        var cells  = r.children;');
    SB.AppendLine('        var lineIdx   = colIndex.line;');
    SB.AppendLine('        var methIdx   = colIndex.method;');
    SB.AppendLine('        var detIdx    = colIndex.detail;');
    SB.AppendLine('        var line   = cells[lineIdx] ? cells[lineIdx].textContent.trim() : '''';');
    SB.AppendLine('        var meth   = cells[methIdx] ? cells[methIdx].textContent.trim() : '''';');
    SB.AppendLine('        var det    = cells[detIdx]  ? cells[detIdx].textContent.trim()  : '''';');
    SB.AppendLine('        // Detail koennte mehrere Saetze haben - auf 160 Zeichen kuerzen.');
    SB.AppendLine('        if (det.length > 160) det = det.substring(0, 157) + ''...'';');
    SB.AppendLine('        md += ''- [ ] **'' + sev + ''** `'' + file + '':'' + line + ''`'';');
    SB.AppendLine('        if (meth) md += '' in `'' + meth + ''()`'';');
    SB.AppendLine('        md += '' - '' + rule + qf + '' - '' + det + ''\n'';');
    SB.AppendLine('      });');
    SB.AppendLine('      // Detektor-Aggregat fuer Sprint-Themen.');
    SB.AppendLine('      var byKind = {};');
    SB.AppendLine('      rows.forEach(function(r) {');
    SB.AppendLine('        var k = r.getAttribute(''data-rule'') || '''';');
    SB.AppendLine('        byKind[k] = (byKind[k] || 0) + 1;');
    SB.AppendLine('      });');
    SB.AppendLine('      var aggList = Object.keys(byKind).map(function(k) { return {n:k, c:byKind[k]}; });');
    SB.AppendLine('      aggList.sort(function(a, b) { return b.c - a.c; });');
    SB.AppendLine('      var qfAgg = aggList.filter(function(k){ return QF_KINDS[k.n] === 1; });');
    SB.AppendLine('      if (qfAgg.length) {');
    SB.AppendLine('        md += ''\n### '' + T("sprint-qf-hdr") + ''\n\n'';');
    SB.AppendLine('        qfAgg.slice(0, 10).forEach(function(k) {');
    SB.AppendLine('          md += ''- [ ] '' + k.n + '' ('' + T("sprint-occ", k.c) + '')\n'';');
    SB.AppendLine('        });');
    SB.AppendLine('      }');
    SB.AppendLine('      return md;');
    SB.AppendLine('    }');
    SB.AppendLine('');
    SB.AppendLine('    var btnSprint = document.getElementById(''btnSprintCopy'');');
    SB.AppendLine('    if (btnSprint) btnSprint.addEventListener(''click'', function() {');
    SB.AppendLine('      copyToClipboard(buildSprintMarkdown());');
    SB.AppendLine('    });');
    SB.AppendLine('');
    SB.AppendLine('    var btnShare = document.getElementById(''btnShareLink'');');
    SB.AppendLine('    if (btnShare) btnShare.addEventListener(''click'', function() {');
    SB.AppendLine('      syncUrlHash(); // sicherstellen dass der aktuelle Zustand drin ist');
    SB.AppendLine('      copyToClipboard(location.href);');
    SB.AppendLine('    });');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Keyboard-Shortcuts ----');
    SB.AppendLine('    // 1/2/3   - Severity-Filter (Error/Warning/Hint)');
    SB.AppendLine('    // 0       - alle Severities');
    SB.AppendLine('    // /       - Suche fokussieren');
    SB.AppendLine('    // Esc     - Hilfe/Drawer schliessen, sonst Filter zuruecksetzen (oder Suche leeren)');
    SB.AppendLine('    // ?       - Shortcuts-Hilfe');
    SB.AppendLine('    function activateSev(sev) {');
    SB.AppendLine('      activeSev = sev;');
    SB.AppendLine('      document.querySelectorAll(''.sev-filter'').forEach(function(b) {');
    SB.AppendLine('        var bSev = b.getAttribute(''data-sev'') || '''';');
    SB.AppendLine('        b.classList.toggle(''sev-active'', bSev === activeSev);');
    SB.AppendLine('      });');
    SB.AppendLine('      collapseAll();');
    SB.AppendLine('      applyFileDropdownVisibility();');
    SB.AppendLine('      applyFilter();');
    SB.AppendLine('    }');
    SB.AppendLine('    function resetAllFilters() {');
    SB.AppendLine('      if (ruleSel) ruleSel.value = ''all'';');
    SB.AppendLine('      if (fileSel) fileSel.value = '''';');
    SB.AppendLine('      if (searchInput) searchInput.value = '''';');
    SB.AppendLine('      if (confFilter) confFilter.checked = false; // #1');
    SB.AppendLine('      activateSev('''');');
    SB.AppendLine('      rebuildTopDetectors();');
    SB.AppendLine('    }');
    SB.AppendLine('    document.addEventListener(''keydown'', function(e) {');
    SB.AppendLine('      // Wenn der User in einem Input-Feld tippt: nur Esc abfangen,');
    SB.AppendLine('      // alles andere durchlassen (sonst kann er kein "1" ins Search-Feld).');
    SB.AppendLine('      var inField = (e.target.tagName === ''INPUT'' || e.target.tagName === ''TEXTAREA'' || e.target.tagName === ''SELECT'');');
    SB.AppendLine('      if (e.key === ''Escape'') {');
    SB.AppendLine('        if (kbdOverlay && kbdOverlay.classList.contains(''open'')) { closeKbdHelp(); return; }');
    SB.AppendLine('        // Drawer vor den Filtern: erst die Detailansicht schliessen,');
    SB.AppendLine('        // ein zweites Esc setzt dann die Filter zurueck.');
    SB.AppendLine('        var dwEsc = drawerEl();');
    SB.AppendLine('        if (dwEsc && dwEsc.classList.contains(''offen'')) { closeDrawer(); return; }');
    SB.AppendLine('        if (inField && e.target === searchInput) {');
    SB.AppendLine('          if (searchInput.value) { searchInput.value = ''''; applyFilter(); return; }');
    SB.AppendLine('          searchInput.blur(); return;');
    SB.AppendLine('        }');
    SB.AppendLine('        resetAllFilters();');
    SB.AppendLine('        return;');
    SB.AppendLine('      }');
    SB.AppendLine('      if (inField) return;');
    SB.AppendLine('      if (e.key === ''1'') { activateSev(activeSev === ''err''  ? '''' : ''err''); }');
    SB.AppendLine('      else if (e.key === ''2'') { activateSev(activeSev === ''warn'' ? '''' : ''warn''); }');
    SB.AppendLine('      else if (e.key === ''3'') { activateSev(activeSev === ''hint'' ? '''' : ''hint''); }');
    SB.AppendLine('      else if (e.key === ''0'') { activateSev(''''); }');
    SB.AppendLine('      else if (e.key === ''/'') { e.preventDefault(); if (searchInput) searchInput.focus(); }');
    SB.AppendLine('      else if (e.key === ''?'') { openKbdHelp(); }');
    SB.AppendLine('    });');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Help-Overlay (lazy gebaut, oeffnen via ? / Button) ----');
    SB.AppendLine('    var kbdOverlay = null, kbdHelp = null;');
    SB.AppendLine('    function ensureKbdHelp() {');
    SB.AppendLine('      if (kbdHelp) return;');
    SB.AppendLine('      kbdOverlay = document.createElement(''div'');');
    SB.AppendLine('      kbdOverlay.className = ''kbd-overlay'';');
    SB.AppendLine('      kbdOverlay.addEventListener(''click'', closeKbdHelp);');
    SB.AppendLine('      kbdHelp = document.createElement(''div'');');
    SB.AppendLine('      kbdHelp.className = ''kbd-help'';');
    SB.AppendLine('      kbdHelp.innerHTML = ');
    SB.AppendLine('        ''<button class="kbd-help-close" title="'' + T("kbd-help-close") + ''">&times;</button>'' +');
    SB.AppendLine('        ''<h3>'' + T("kbd-help-title") + ''</h3>'' +');
    SB.AppendLine('        ''<table>'' +');
    SB.AppendLine('        ''<tr><td class="k"><kbd>1</kbd></td><td>nur Fehler</td></tr>'' +');
    SB.AppendLine('        ''<tr><td class="k"><kbd>2</kbd></td><td>nur Warnungen</td></tr>'' +');
    SB.AppendLine('        ''<tr><td class="k"><kbd>3</kbd></td><td>nur Hinweise</td></tr>'' +');
    SB.AppendLine('        ''<tr><td class="k"><kbd>0</kbd></td><td>alle Severities</td></tr>'' +');
    SB.AppendLine('        ''<tr><td class="k"><kbd>/</kbd></td><td>Suche fokussieren</td></tr>'' +');
    SB.AppendLine('        ''<tr><td class="k"><kbd>Esc</kbd></td><td>Detail schliessen / Filter zuruecksetzen</td></tr>'' +');
    SB.AppendLine('        ''<tr><td class="k"><kbd>?</kbd></td><td>diese Hilfe</td></tr>'' +');
    SB.AppendLine('        ''</table>'';');
    SB.AppendLine('      kbdHelp.querySelector(''.kbd-help-close'').addEventListener(''click'', closeKbdHelp);');
    SB.AppendLine('      document.body.appendChild(kbdOverlay);');
    SB.AppendLine('      document.body.appendChild(kbdHelp);');
    SB.AppendLine('    }');
    SB.AppendLine('    function openKbdHelp()  { ensureKbdHelp(); kbdOverlay.classList.add(''open''); kbdHelp.classList.add(''open''); }');
    SB.AppendLine('    function closeKbdHelp() { if (kbdOverlay) kbdOverlay.classList.remove(''open''); if (kbdHelp) kbdHelp.classList.remove(''open''); }');
    SB.AppendLine('    var btnHelp = document.getElementById(''btnKbdHelp'');');
    SB.AppendLine('    if (btnHelp) btnHelp.addEventListener(''click'', openKbdHelp);');
    SB.AppendLine('');
    SB.AppendLine('    // ---- Initialer Sort: Severity (Fehler -> Hinweis) ----');
    SB.AppendLine('    // Tech-Lead-Default: hoechstes Risiko zuerst. data-sort der Sev-Spalte');
    SB.AppendLine('    // ist der numerische Rang (0=Error, 1=Warning, 2=Hint, 3=Read-Error),');
    SB.AppendLine('    // sortBy(''sev'') sortiert asc und stellt damit Errors an den Anfang.');
    SB.AppendLine('    sortBy(''sev'');');
    SB.AppendLine('');
    SB.AppendLine('    // URL-Hash beim Laden auswerten - wenn die Seite mit Filter-Hash');
    SB.AppendLine('    // geoeffnet wurde, stellt das die Sicht wieder her.');
    SB.AppendLine('    loadFromUrlHash();');
    SB.AppendLine('');
    SB.AppendLine('    // ---- i18n: initiale Sprache anwenden + Listener auf langSelect ----');
    SB.AppendLine('    applyLanguage(SCA_LANG);');
    SB.AppendLine('    var langSel = document.getElementById("langSelect");');
    SB.AppendLine('    if (langSel) langSel.addEventListener("change", function(){ applyLanguage(this.value); });');
    // #9 Dark-Mode: gespeicherte Wahl oder OS-Praeferenz anwenden + Toggle.
    SB.AppendLine('    (function(){');
    SB.AppendLine('      var KEY = "sca-html-theme";');
    SB.AppendLine('      function apply(t){ document.documentElement.setAttribute("data-theme", t); }');
    SB.AppendLine('      var stored = null; try { stored = localStorage.getItem(KEY); } catch(e){}');
    SB.AppendLine('      // Whitelist: ein fremder/korrupter Wert soll weder als Attribut-');
    SB.AppendLine('      // Muell enden noch den ersten Toggle-Klick verwirren.');
    SB.AppendLine('      if (["light", "dark", "sepia"].indexOf(stored) < 0) stored = null;');
    SB.AppendLine('      apply(stored || ((window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches) ? "dark" : "light"));');
    SB.AppendLine('      var bt = document.getElementById("btnTheme");');
    SB.AppendLine('      if (bt) bt.addEventListener("click", function(){');
    SB.AppendLine('        // Drei-Wege-Zyklus statt Flip. Ein unbekannter oder fehlender');
    SB.AppendLine('        // gespeicherter Wert landet auf light (indexOf -1 + 1 = 0).');
    SB.AppendLine('        var THEMES = ["light", "dark", "sepia"];');
    SB.AppendLine('        var cur = document.documentElement.getAttribute("data-theme");');
    SB.AppendLine('        var nxt = THEMES[(THEMES.indexOf(cur) + 1) % THEMES.length];');
    SB.AppendLine('        apply(nxt); try { localStorage.setItem(KEY, nxt); } catch(e){}');
    SB.AppendLine('      });');
    SB.AppendLine('    })();');
    // #8 A11y: Custom-Controls fokussierbar + Tastatur (Enter/Space) + aria-live.
    SB.AppendLine('    (function(){');
    SB.AppendLine('      var SEL = ".sev-filter, th.sortable, .top-detectors li[data-kind], .top-files li[data-file]";');
    SB.AppendLine('      document.querySelectorAll(".sev-filter, .top-detectors li[data-kind], .top-files li[data-file]").forEach(function(el){');
    SB.AppendLine('        el.setAttribute("tabindex","0"); el.setAttribute("role","button"); });');
    SB.AppendLine('      document.querySelectorAll("th.sortable").forEach(function(el){ el.setAttribute("tabindex","0"); });');
    SB.AppendLine('      document.addEventListener("keydown", function(e){');
    SB.AppendLine('        if ((e.key === "Enter" || e.key === " ") && e.target && e.target.matches && e.target.matches(SEL)) {');
    SB.AppendLine('          e.preventDefault(); e.target.click(); }');
    SB.AppendLine('      });');
    SB.AppendLine('      var rc = document.getElementById("rowCount");');
    SB.AppendLine('      if (rc) { rc.setAttribute("aria-live","polite"); rc.setAttribute("role","status"); }');
    SB.AppendLine('    })();');
    // #7 Baseline-Diff: speichern (Download aller data-fpid) + laden (FileReader
    // -> Zaehler je Fingerprint -> Zeilen als neu/bestehend markieren + Summary
    // + "nur NEU"-Filter).
    // Rein client-seitig (Blob/FileReader/localStorage-frei) -> HTML deterministisch.
    SB.AppendLine('    (function(){');
    SB.AppendLine('      function collectFindings(){ var a=[]; document.querySelectorAll("tr.finding[data-fpid]").forEach(function(r){ a.push({ fingerprint: r.getAttribute("data-fpid"), file: r.getAttribute("data-file"), kind: r.getAttribute("data-rule") }); }); return a; }');
    SB.AppendLine('      var bs = document.getElementById("btnBaseSave");');
    SB.AppendLine('      if (bs) bs.addEventListener("click", function(){');
    SB.AppendLine('        var fs = collectFindings(); var data = JSON.stringify({ version: "1", tool: "StaticCodeAnalyser", count: fs.length, findings: fs });');
    SB.AppendLine('        var blob = new Blob([data], { type: "application/json" });');
    SB.AppendLine('        var a = document.createElement("a"); a.href = URL.createObjectURL(blob); a.download = "sca-baseline.json";');
    SB.AppendLine('        document.body.appendChild(a); a.click(); document.body.removeChild(a); URL.revokeObjectURL(a.href);');
    SB.AppendLine('      });');
    SB.AppendLine('      var TPL = { en: "Baseline: {0} new, {1} existing, {2} fixed", de: "Baseline: {0} neu, {1} bestehend, {2} behoben", fr: "Base: {0} nouveaux, {1} existants, {2} corrig\u00e9s" };');
    // Fehlertext fuer eine Datei, die JSON.parse nicht annimmt. Bis
    // 2026-08-28 stand hier ein leeres catch mit blossem return: der
    // Nutzer waehlte seine Baseline, der Dialog schloss, und es passierte
    // NICHTS - keine Meldung, kein Konsoleneintrag. Er sah weiter alle
    // Funde als "neu" und musste annehmen, das Feature sei kaputt.
    // Aufgefallen ist es an unseren EIGENEN Baselines, die ein roher
    // Steuerzeichen-Fund ungueltig gemacht hat (uBaseline.TBaseline.Write,
    // seit 2026-08-28 behoben); der stille Zweig bleibt aber fuer jede
    // fremde oder von Hand bearbeitete Datei erreichbar - deshalb sagt er
    // jetzt Bescheid, statt zu schweigen. Umlaut und Akzent als \uXXXX
    // wie in TPL darueber (i18n-Luecken C13; vorher bewusst ohne, was
    // "ungueltiges"/"chargee" ergab).
    SB.AppendLine('      var TPLERR = { en: "Baseline: not loaded - invalid JSON", de: "Baseline: nicht geladen - ung\u00fcltiges JSON", fr: "Base: non charg\u00e9e - JSON invalide" };');
    SB.AppendLine('      var bf = document.getElementById("baseFile");');
    SB.AppendLine('      if (bf) bf.addEventListener("change", function(){');
    SB.AppendLine('        var f = bf.files && bf.files[0]; if (!f) return;');
    SB.AppendLine('        var rd = new FileReader();');
    SB.AppendLine('        rd.onload = function(){');
    SB.AppendLine('          var base;');
    SB.AppendLine('          try { base = JSON.parse(rd.result); }');
    SB.AppendLine('          catch(e){');
    SB.AppendLine('            var se = document.getElementById("baseSummary");');
    SB.AppendLine('            if (se) { var le = document.documentElement.lang || "de"; se.textContent = TPLERR[le] || TPLERR.de; }');
    SB.AppendLine('            return;');
    SB.AppendLine('          }');
    SB.AppendLine('          var arr = (base && base.findings) ? base.findings.map(function(x){ return x.fingerprint; }) : (base && base.fpids) ? base.fpids : (Array.isArray(base) ? base : []);');
    // ZAEHLEND seit 2026-10-30 (wie uBaseline.TBaselineMatcher, Entscheid
    // "Apply zaehlt"): jeder Baseline-Eintrag deckt hoechstens EINE Zeile
    // gleichen Fingerprints, in Dokument-Reihenfolge; "behoben" sind die
    // Eintraege, die keine Zeile verbraucht hat. Bis dahin war die
    // Baseline hier eine Menge - ein Eintrag deckte jede Zeile mit seinem
    // Fingerprint, auch eine neu hinzugekommene. Die Seite kennt nur den
    // Fingerprint (kein contextHash), also nur Stufe 3 des Matchers.
    SB.AppendLine('          var cnt = Object.create(null); arr.forEach(function(id){ cnt[id] = (cnt[id] || 0) + 1; });');
    SB.AppendLine('          var nNew = 0, nExist = 0;');
    SB.AppendLine('          document.querySelectorAll("tr.finding[data-fpid]").forEach(function(r){');
    SB.AppendLine('            var id = r.getAttribute("data-fpid");');
    SB.AppendLine('            if (cnt[id] > 0) { cnt[id]--; r.setAttribute("data-bstatus","seen"); nExist++; }');
    SB.AppendLine('            else { r.setAttribute("data-bstatus","new"); nNew++; }');
    SB.AppendLine('          });');
    SB.AppendLine('          var nFixed = 0; for (var k in cnt) { nFixed += cnt[k]; }');
    SB.AppendLine('          var bn = document.getElementById("baseNewFilter"); if (bn) bn.disabled = false;');
    SB.AppendLine('          var sm = document.getElementById("baseSummary");');
    SB.AppendLine('          if (sm) { var lang = document.documentElement.lang || "de"; var tpl = TPL[lang] || TPL.de;');
    SB.AppendLine('            sm.textContent = tpl.replace("{0}", nNew).replace("{1}", nExist).replace("{2}", nFixed); }');
    SB.AppendLine('          if (typeof applyFilter === "function") applyFilter();');
    SB.AppendLine('        };');
    SB.AppendLine('        rd.readAsText(f);');
    SB.AppendLine('      });');
    SB.AppendLine('      var bnf = document.getElementById("baseNewFilter");');
    SB.AppendLine('      if (bnf) bnf.addEventListener("change", function(){ if (typeof applyFilter === "function") applyFilter(); });');
    SB.AppendLine('    })();');
    // #14 Security-Panel-Button: aktiviert den bestehenden sec-Filter (#3).
    SB.AppendLine('    (function(){');
    SB.AppendLine('      var b = document.getElementById("btnShowSec"); var rs = document.getElementById("ruleFilter");');
    SB.AppendLine('      if (b && rs) b.addEventListener("click", function(){ rs.value = "sec"; rs.dispatchEvent(new Event("change")); });');
    SB.AppendLine('    })();');
    SB.AppendLine('  })();');
    SB.AppendLine('  </script>');
    SB.AppendLine('</main>');
    // Detail-Drawer (leer; Kopf und Inhalt fuellt openDrawer aus der
    // jeweils angeklickten Befund-Zeile). Steht bewusst NACH dem
    // Skript - das JS greift deshalb lazy zu (drawerEl) und verdrahtet
    // den Close-Button per Delegation.
    // aria-labels aus TWorkbenchI18n (wie die Workbench-Seiten); data-
    // i18n-aria schaltet sie um. Weil der Drawer HINTER dem Skript steht,
    // erreicht ihn das applyLanguage beim Laden nicht - openDrawer ruft
    // i18nAria deshalb selbst.
    SB.AppendLine('<aside id="drawer" aria-label="' + TWorkbenchI18n.T(wtDrawerAriaFunde, 'de') +
                  '" data-i18n-aria="aria-drawer">');
    SB.AppendLine('  <button id="drawer-schliessen" aria-label="' + TWorkbenchI18n.T(wtDrawerSchliessen, 'de') +
                  '" data-i18n-aria="aria-drawer-close">&times;</button>');
    SB.AppendLine('  <div id="drawer-kopf"></div>');
    SB.AppendLine('  <div id="drawer-inhalt"></div>');
    SB.AppendLine('</aside>');
    SB.AppendLine('</body>');
    SB.AppendLine('</html>');

    // T1: stueckweise schreiben statt ToString + TStringList. Das war
    // der eigentliche OOM - drei Vollkopien vor dem ersten Byte.
    SaveBuilderUtf8WithBom(SB, FileName);
  finally
    SB.Free;
  end;
  finally
    Files.Free;
    FilesSev.Free;
    SourceCache.Free;
    KindCount.Free;
    KindPairs.Free;
    RuleAgg.Free;
    Top10Set.Free;
    FileAgg.Free;
    FileRank.Free;
  end;
end;

end.
