unit uExportSARIF;

// SARIF v2.1.0 Export.
//
// SARIF (Static Analysis Results Interchange Format) ist der OASIS-Standard
// fuer Static-Analysis-Tool-Output. Wird nativ verarbeitet von:
//   * GitHub Code-Scanning (Findings als PR-Annotationen)
//   * Azure DevOps Pipelines
//   * Visual Studio Code (mit SARIF-Extension)
//   * SonarCloud / SonarQube (via Plugin)
//
// Schema-Referenz: https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html
// JSON-Schema:     https://raw.githubusercontent.com/oasis-tcs/sarif-spec/master/Schemata/sarif-schema-2.1.0.json
//
// Output-Struktur (Minimal-Variante, alle Pflichtfelder):
//   runs[0].tool.driver { name, version, informationUri, rules[] }
//   runs[0].results[]   { ruleId, level, message, locations[], partialFingerprints }
//
// `partialFingerprints` ist optional aber HOCHEMPFOHLEN: GitHub nutzt das
// fuer Cross-Commit-Deduplizierung, damit Findings nicht doppelt erscheinen
// wenn ein File auf einer Branch in mehreren Commits vorkommt.
//
// Perf (2026-07-05): P12-sarif-streaming - der Export baut KEINEN JSON-DOM
// (TJSONObject-Baum) plus Format(2)-Gesamtstring mehr, sondern streamt pro
// Rule/Finding direkt ueber einen Chunk-Puffer (Datei-Modus: Flush in den
// FileStream ab ~64K). Vorher lagen DOM + formatierter Gesamtstring +
// UTF8-Byte-Array gleichzeitig im Speicher - bei Real-World-Scans (770k
// Findings, ~900MB SARIF) mehrere GB Peak. Der Byte-Output ist EXAKT
// identisch zur alten System.JSON-Serialisierung, siehe TSarifJsonEmitter.

interface

uses
  System.SysUtils, System.Generics.Collections,
  uMethodd12;

type
  // Zuschnitt EINES SARIF-Exports (Nico 2026-10-28). Ein Record statt
  // eines weiteren Boolean-Parameters - Muster THtmlReportOptions.
  //   ConfidenceProps - wie AConfidenceProps unten (properties.confidence)
  //   EditorHelp      - properties.editorHelp je Fund und in rules[] (die
  //                     Editorhilfen der Regel aus dem Katalog). OPTIONAL,
  //                     Voreinstellung AUS: ohne den Schalter ist das SARIF
  //                     byte-gleich zum Stand davor (Byte-A/B gegen alte
  //                     Referenzen). Einschalten nur die CLI
  //                     (--sarif-editor-help); GUI-Export und IDE nie.
  // Startwert IMMER ueber Default(TSarifOptions) (beide aus) oder
  // TSARIFWriter.DefaultOptions (Scan-Stempel) - eine rohe Deklaration
  // ist uninitialisiert.
  //
  // BEWUSST KEIN 'class operator Initialize' (Compilerfehler, Nico-Bau
  // 2026-10-29, TestProject Win64 Release): ein Custom Managed Record von
  // hoechstens 8 Byte als const-Parameter auf dem STACK (hier der sechste
  // Parameter von ToJsonString/WriteFile) wird per Referenz uebergeben,
  // der Aufgerufene kopiert die 8-Byte-Adresse aber in einen Rahmenplatz
  // von Record-Groesse (2 Byte). Die naechste lokale Variable ueberschreibt
  // die oberen 6 Byte, weitergereicht wird ein Zeigerrest ($F5AE) -
  // Zugriffsverletzung in HelpTokensJeArt bei jedem SARIF-Export. Ohne
  // Initialize ist der Record unverwaltet und geht als Wert (2 Byte im
  // Register bzw. Stapelplatz) - der gewoehnliche Weg wie bei TPoint.
  // THtmlReportOptions/TBaselineScope sind groesser als 8 Byte und nicht
  // betroffen.
  TSarifOptions = record
  public
    ConfidenceProps : Boolean;
    EditorHelp      : Boolean;
  end;

  TSARIFWriter = class
  public
    // Voreinstellung wie die Ueberladungen ohne Optionen: ConfidenceProps
    // aus dem Scan-Stempel uSCAConsts.LastScanEvidenceTiering, EditorHelp
    // aus.
    class function DefaultOptions: TSarifOptions; static;
    // Schreibt einen kompletten SARIF-Report nach FileName.
    //   AFindings   - die gefundenen Befunde (Caller behaelt Ownership)
    //   ABaseDir    - Wurzelverzeichnis fuer relative Datei-Pfade
    //                 (typisch: das --path-Argument). Pfade in den
    //                 Findings die NICHT mit ABaseDir beginnen, werden
    //                 als absolute Pfade ausgegeben (file:// URI).
    //   AToolVersion- Version-String fuer tool.driver.version
    //   AToolName   - Name-String fuer tool.driver.name
    //   AConfidenceProps - ob je Result properties.confidence geschrieben
    //                 wird (Evidenz-Politik). Die Ueberladungen OHNE den
    //                 Parameter lesen den SCAN-STEMPEL
    //                 uSCAConsts.LastScanEvidenceTiering - also den
    //                 Politik-Zustand des Scans, der die Funde erzeugt
    //                 hat, NICHT den Live-Schalter zur Export-Zeit
    //                 (Gegenpruefungs-MINOR 2026-08-26: ini-Wechsel
    //                 zwischen Scan und Export mischte zwei Welten).
    //                 TScanResult reicht seinen eigenen Kohorten-Stempel
    //                 explizit durch.
    class procedure WriteFile(const AFileName: string;
      const AFindings: TObjectList<TLeakFinding>;
      const ABaseDir, AToolVersion, AToolName: string); overload; static;
    class procedure WriteFile(const AFileName: string;
      const AFindings: TObjectList<TLeakFinding>;
      const ABaseDir, AToolVersion, AToolName: string;
      AConfidenceProps: Boolean); overload; static;
    // Mit vollem Zuschnitt (TSarifOptions); die Ueberladungen oben
    // schreiben nie properties.editorHelp.
    class procedure WriteFile(const AFileName: string;
      const AFindings: TObjectList<TLeakFinding>;
      const ABaseDir, AToolVersion, AToolName: string;
      const AOptions: TSarifOptions); overload; static;

    // Variante die direkt einen JSON-String liefert (fuer Tests).
    class function ToJsonString(
      const AFindings: TObjectList<TLeakFinding>;
      const ABaseDir, AToolVersion, AToolName: string): string; overload; static;
    class function ToJsonString(
      const AFindings: TObjectList<TLeakFinding>;
      const ABaseDir, AToolVersion, AToolName: string;
      AConfidenceProps: Boolean): string; overload; static;
    class function ToJsonString(
      const AFindings: TObjectList<TLeakFinding>;
      const ABaseDir, AToolVersion, AToolName: string;
      const AOptions: TSarifOptions): string; overload; static;
  end;

implementation

// noinspection-file BeginEndRequired, CanBeStrictPrivate, ClassPerFile, ConcatToFormat, ConsecutiveSection, DuplicateString, GroupedDeclaration, LongMethod, TooLongLine, UnsortedUses, UnusedParameter
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

uses
  System.Classes, System.IOUtils, System.Hash,
  // StrUtils (StartsStr, IfThen) gehoert hierher. Es stand vom 2026-10-04
  // (AH7) bis 2026-10-13 INTERFACE-seitig: AD6 (2026-09-29) hatte
  // EmitUriBaseId inline deklariert, und dcc32 meldete H2445 ("Inline-
  // Funktion nicht expandiert, Unit nicht in der uses-Liste"). Die SCA201-
  // Charge (aaecac77, 2026-10-09) nahm das inline wieder weg; der
  // Kommentar vom 2026-10-10 hielt die H2445-Begruendung danach
  // irrtuemlich fuer falsch - er sah die Prozedur nur ohne inline. Der
  // Grund ist weg, die Unit wieder dort, wo ihre Aufrufer sind (Review
  // 2026-10-13).
  System.StrUtils,
  uSCAConsts, uRuleCatalog, uFindingFingerprint,
  uReportFileWriter;   // atomarer Stream (C-Charge 2026-09-19)

{ ---- Helpers ---- }

function SeverityToSarifLevel(S: TLeakSeverity; K: TFindingKind): string;
// SARIF level: "error" | "warning" | "note" | "none".
// FileReadError ist immer Error (Tool kommt nicht weiter).
begin
  if K = fkFileReadError then Exit('error');
  case S of
    lsError   : Result := 'error';
    lsWarning : Result := 'warning';
    lsHint    : Result := 'note';
  else
    Result := 'warning';
  end;
end;

function MakeRelative(const AFileName, ABaseDir: string): string;
// Liefert AFileName relativ zu ABaseDir wenn moeglich, sonst unveraendert.
// Forward-Slashes (SARIF-Konvention, GitHub erwartet das fuer File-Annotation).
var
  Base, Full, Rel : string;
begin
  if (ABaseDir = '') or (AFileName = '') then
    Exit(StringReplace(AFileName, '\', '/', [rfReplaceAll]));
  Base := IncludeTrailingPathDelimiter(TPath.GetFullPath(ABaseDir));
  Full := TPath.GetFullPath(AFileName);
  if SameText(Copy(Full, 1, Length(Base)), Base) then
    Rel := Copy(Full, Length(Base) + 1, MaxInt)
  else
    Rel := Full;
  Result := StringReplace(Rel, '\', '/', [rfReplaceAll]);
end;

function PercentEncodeUriPath(const APath: string): string;
// RFC-3986-Prozentkodierung fuer den uri-EMIT - und NUR dort. Der
// unkodierte RelPath bleibt Eingang von FingerprintHash: eine Kodierung
// VOR dem Hash haette jeden betroffenen primaryLocationLineHash bewegt
// und GitHub-Alerts einmalig als "neu" gemeldet (Audit Fundbewegend
// 2026-09-15, Posten 3 - die Falle sitzt in MakeRelative, nicht hier).
//
// Kodiersatz bewusst minimal: '%' (zuerst, sonst wuerde ein echtes
// '%20' im Dateinamen ambig), Leerzeichen, '#' (Fragment-Trenner),
// '?' (Query-Trenner). Am Referenzkorpus kommt davon ausschliesslich
// das Leerzeichen vor (406 uris, 19.09.); Klammern & Co. sind
// sub-delims und in Pfaden erlaubt. Forward-Slashes sind Trenner und
// bleiben roh.
begin
  Result := StringReplace(APath,  '%', '%25', [rfReplaceAll]);
  Result := StringReplace(Result, ' ', '%20', [rfReplaceAll]);
  Result := StringReplace(Result, '#', '%23', [rfReplaceAll]);
  Result := StringReplace(Result, '?', '%3F', [rfReplaceAll]);
end;

function UriFromPath(const APath: string): string;
// Teil B des URI-Postens (Audit Fundbewegend 2026-09-15, in der
// A-Charge bewusst vertagt, D2 2026-09-19): RelPath kann absolut
// geblieben sein - eine Datei AUSSERHALB der BaseDir ist in
// --project/--project-group der NORMALFALL, nicht die Ausnahme.
// SARIF verlangt in artifactLocation.uri eine URI, und ein roher
// Windows-Pfad ('C:/...') ist keine:
//   Laufwerk  'C:/x'        -> 'file:///C:/x'
//   UNC       '//srv/sh/x'  -> 'file://srv/sh/x'
//   relativ   'src/x'       -> unveraendert (nur Prozentkodierung)
// Der Doppelpunkt bleibt ROH: RFC 3986 erlaubt ':' im Pfadsegment,
// und file:///C:/... ist die Form, die GitHub und die SARIF-Viewer
// erwarten. Fingerprint-Eingang bleibt der unkodierte RelPath
// (dieselbe Falle wie bei der Prozentkodierung - s. dort).
begin
  Result := PercentEncodeUriPath(APath);
  if (Length(APath) >= 2) and (APath[2] = ':') then
    Result := 'file:///' + Result
  else if (Length(APath) >= 2) and (APath[1] = '/') and (APath[2] = '/') then
    Result := 'file:' + Result
  {$IFNDEF MSWINDOWS}
  // POSIX (Linux-CLI): '/home/x' -> 'file:///home/x'.
  else if (Length(APath) >= 1) and (APath[1] = '/') then
    Result := 'file://' + Result
  {$ENDIF}
  ;
end;

function ParseLineNumber(const S: string): Integer;
// LineNumber kommt im TLeakFinding als String - SARIF braucht Integer.
// Bei Parse-Fehler 1 (SARIF erlaubt nicht 0).
begin
  if not TryStrToInt(S, Result) or (Result < 1) then
    Result := 1;
end;

function FingerprintHash(const RuleID, RelPath: string; LineNo: Integer;
  const Message: string): string;
// SHA256 ueber RuleID + Pfad + Zeile + Message - GitHub nutzt das fuer
// Cross-Commit-Dedup. Identische Findings auf demselben Pfad/Zeile
// werden nicht doppelt angezeigt.
//
// KEIN UTF-8-ROUND-TRIP MEHR (2026-09-15). Hier stand ein
// GetBytes/GetString-Paar vor dem Hashen. Es war WIRKUNGSLOS:
// THashSHA2.GetHashString(string) ruft ueber Update(const Input:
// string) selbst TEncoding.UTF8.GetBytes (System.Hash.pas:1254-1257) -
// der Round-Trip erzeugte also nur dieselbe Zeichenkette noch einmal.
//
// DAS IST EINE VEREINFACHUNG, KEIN FIX - und diese Unterscheidung ist
// hier der ganze Punkt. Der Voll-Review vermutete, die Wandlung
// veraendere fehlerhaftes UTF-16 VOR dem Hashen und koenne so zwei
// verschiedene Funde auf denselben Fingerprint werfen. Nachgemessen am
// Referenzlauf: 752.457 Funde, 752.412 verschiedene Fingerprints,
// ECHTE Kollisionen (gleicher Hash, verschiedenes Identitaetstupel):
// NULL. Der Export bleibt byte-identisch.
//
// DIE GRENZE BLEIBT, sie sitzt nur woanders: ein unpaariges Surrogat
// wird von TEncoding.UTF8 durch U+FFFD ersetzt, und das passiert IN
// GetHashString - also auch ohne diese Zeilen. Zwei Meldetexte, die
// sich nur in einem kaputten Surrogat unterscheiden, haetten weiterhin
// denselben Fingerprint. Wer das wirklich beheben will, muss ueber
// UTF-16-Bytes hashen (TEncoding.BigEndianUnicode) - das bewegt dann
// ALLE 752.457 Fingerprints auf einen Schlag und ist ein eigenes
// Paket.
//
// Nachtrag 2026-09-19: der hier notierte Folgeposten (acht Abschnitt-
// Stellen, die ein Surrogatpaar durchschneiden konnten) ist umgesetzt -
// alle acht kuerzen jetzt ueber TDetectorUtils.TruncateSurrogateSafe.
// Die damals gemessene 16er-Zahl war am Referenzlauf vom 19.09. nicht
// mehr reproduzierbar (drei Messwege, null Treffer; Details im
// C1-Vertrag der A-Charge) - die Haertung gilt darum als Null-Bewegung.
begin
  Result := THashSHA2.GetHashString(
    RuleID + '|' + RelPath + '|' + IntToStr(LineNo) + '|' + Message);
end;

{ ---- Streaming-Emitter ---- }

const
  // Perf (2026-07-05): P12-sarif-streaming - Flush-Schwelle des Chunk-
  // Puffers im Datei-Modus (in Zeichen; UTF-8-Bytes koennen mehr sein).
  SARIF_FLUSH_CHARS = 64 * 1024;

type
  // Perf (2026-07-05): P12-sarif-streaming - Streaming-Serialisierer.
  // Bildet die Byte-Ausgabe von System.JSON `Root.Format(2)` EXAKT nach
  // (verifiziert gegen die Delphi-12-RTL-Quelle System.JSON.pas):
  //   * String-Escapes wie TJSONString.ToChars mit Options=[] (der Pfad,
  //     den TJSONValue.Format nimmt): " \ / #8 #9 #10 #12 #13 werden
  //     zu \" \\ \/ \b \t \n \f \r. Gilt auch fuer Pair-NAMEN (deshalb
  //     steht im Output "contextHash\/v1" und "https:\/\/...").
  //     EINE bewusste Abweichung vom RTL-Vorbild (2026-08-06): die
  //     restlichen Steuerzeichen #0..#7 #11 #14..#31 gehen als \u00XX
  //     raus statt roh. Roh sind sie nach RFC 8259 ungueltiges JSON -
  //     ein Fund, dessen Meldung z.B. ein #0 aus einem gescannten
  //     Literal zitiert (PasswordChar := #0), machte sonst die GANZE
  //     Datei fuer strikte Parser unlesbar. Der Sonar-Export hatte
  //     denselben Defekt und ist seit fb18279 dicht; Nicht-ASCII ab #128
  //     bleibt weiterhin roh (gueltiges JSON, identisch zur RTL).
  //   * Layout wie TJSONObject/TJSONArray.Format: '{' bzw. '[' + CRLF,
  //     Items mit 2 Spaces Einrueckung pro offener Ebene, ': ' nach dem
  //     Namen, Komma nach jedem Item ausser dem letzten, schliessende
  //     Klammer auf eigener Zeile mit Parent-Einrueckung. Leerer
  //     Container = '{' + CRLF + Parent-Einrueckung + '}'. CRLF kommt
  //     von TStringBuilder.AppendLine (sLineBreak) - wie im RTL-Pfad.
  //   * Zahlen wie TJSONNumber.Create(Integer) -> IntToStr.
  //   * Datei-Modus: Chunks werden mit TEncoding.UTF8.GetBytes kodiert.
  //     Chunk-Grenzen liegen immer auf Item-Grenzen (nie innerhalb eines
  //     Strings), daher kann kein Surrogat-Paar zerschnitten werden und
  //     die Byte-Folge ist identisch zur Ein-Stueck-Kodierung von
  //     TFile.WriteAllText.
  TSarifJsonEmitter = class
  private
    FSb      : TStringBuilder;   // Chunk-Puffer (String-Modus: Gesamttext)
    FStream  : TStream;          // nil => String-Modus (ToJsonString)
    FHasItem : TArray<Boolean>;  // pro offener Container-Ebene: schon Items?
    FDepth   : Integer;          // Anzahl offener Container
    // '"' + S mit den 8 RTL-Escapes + '"'. Unveraenderte Runs werden als
    // Substring-Block appended (kein Char-fuer-Char im Normalfall).
    procedure AppendEscaped(const S: string);
    // Vor jedem Item: [Komma] + CRLF + Einrueckung. Entspricht exakt der
    // RTL-Reihenfolge "Item, Komma-wenn-nicht-letztes, CRLF" - nur als
    // Praefix des Folge-Items statt Suffix des Vorgaengers formuliert
    // (gleiche Byte-Folge, aber ohne Lookahead moeglich).
    procedure ItemSeparator;
    procedure PushContainer;
    // CRLF + Parent-Einrueckung + '}' bzw. ']'.
    procedure CloseContainer(AClose: Char);
  public
    constructor Create(AStream: TStream);
    destructor Destroy; override;

    // '{' als Wert an aktueller Position (Root oder Array-Element).
    procedure BeginObjValue;
    // '"AName": {' - Objekt als Pair-Wert.
    procedure BeginObjPair(const AName: string);
    // '"AName": [' - Array als Pair-Wert.
    procedure BeginArrPair(const AName: string);
    procedure EndObj;
    procedure EndArr;
    // '"AName": "AValue"' (AValue escaped).
    procedure PairStr(const AName, AValue: string);
    // '"AName": 123' (wie TJSONNumber -> IntToStr).
    procedure PairInt(const AName: string; AValue: Integer);
    // '"AName": true' - echtes JSON-Boolean. executionSuccessful ist im
    // SARIF-Schema ein Boolean; PairStr wuerde "true" als String schreiben
    // und das Pflichtfeld typwidrig fuellen.
    procedure PairBool(const AName: string; AValue: Boolean);
    // String-Element in einem Array.
    procedure ArrStr(const AValue: string);
    // '"AName": ["a","b"]' - String-Array auf EINER Zeile (Form von
    // TJSONArray.ToJSON, nicht von Format(2)). Zweite bewusste Abweichung
    // vom RTL-Vorbild (neben \u00XX, s. oben), nur im Layout, nicht im
    // JSON-Wert: properties.editorHelp (2026-10-28) steht so je Fund
    // auf einer Zeile, und die zeilenweisen SARIF-Leser (rw_audit_sample,
    // fp_uebersicht, sites_from_sarif, perf_rdx/gen_harness) sehen keine
    // neuen Zeilen mit Werten, die sie fuer ihre Schluessel halten koennten.
    procedure PairStrArrInline(const AName: string;
      const AValues: TArray<string>);
    // Datei-Modus: Puffer ab Schwelle (AForce: immer) UTF-8-kodiert in
    // den Stream schreiben. String-Modus: No-op.
    procedure FlushChunk(AForce: Boolean);
    // String-Modus: kompletter akkumulierter JSON-Text.
    function AsString: string;
  end;

constructor TSarifJsonEmitter.Create(AStream: TStream);
begin
  inherited Create;
  FStream := AStream;
  FSb     := TStringBuilder.Create(SARIF_FLUSH_CHARS + 4096);
  SetLength(FHasItem, 16);
  FDepth  := 0;
end;

destructor TSarifJsonEmitter.Destroy;
begin
  FSb.Free;
  inherited;
end;

procedure TSarifJsonEmitter.AppendEscaped(const S: string);
var
  i, RunStart, L : Integer;
begin
  FSb.Append('"');
  L := Length(S);
  RunStart := 1;
  for i := 1 to L do
  begin
    case S[i] of
      '"', '\', '/', #0..#31:
      begin
        // Unveraenderten Run vor dem Sonderzeichen als Block anhaengen
        // (StartIndex des Append-Overloads ist 0-basiert).
        if i > RunStart then
          FSb.Append(S, RunStart - 1, i - RunStart);
        case S[i] of
          '"' : FSb.Append('\"');
          '\' : FSb.Append('\\');
          '/' : FSb.Append('\/');
          #8  : FSb.Append('\b');
          #9  : FSb.Append('\t');
          #10 : FSb.Append('\n');
          #12 : FSb.Append('\f');
          #13 : FSb.Append('\r');
        else
          // Restliche Steuerzeichen: \u00XX - roh waeren sie ungueltiges
          // JSON (s. Kopfkommentar der Klasse).
          FSb.Append('\u00').Append(IntToHex(Ord(S[i]), 2));
        end;
        RunStart := i + 1;
      end;
    end;
  end;
  if L >= RunStart then
    FSb.Append(S, RunStart - 1, L - RunStart + 1);
  FSb.Append('"');
end;

procedure TSarifJsonEmitter.ItemSeparator;
begin
  // Auf Root-Ebene (kein offener Container) steht kein Separator - der
  // Root-'{' ist das erste Byte des Dokuments (wie im RTL-Format).
  if FDepth > 0 then
  begin
    if FHasItem[FDepth - 1] then
      FSb.Append(',');
    FSb.AppendLine;
    FSb.Append(' ', FDepth * 2);       // LIdent = 2 Spaces je offener Ebene
    FHasItem[FDepth - 1] := True;
  end;
end;

procedure TSarifJsonEmitter.PushContainer;
begin
  if FDepth = Length(FHasItem) then
    SetLength(FHasItem, FDepth + 8);
  FHasItem[FDepth] := False;
  Inc(FDepth);
end;

procedure TSarifJsonEmitter.CloseContainer(AClose: Char);
begin
  // Unterlauf-Schutz (Audit 2026-08-04): ein End-Aufruf mehr als Begin-
  // Aufrufe hiesse FDepth = -1, und der naechste PushContainer schriebe
  // FHasItem[-1] - ein Byte VOR das Array, mitten ins Laengenfeld des
  // dynamischen Arrays. Heute ist EmitSarifDocument statisch balanciert
  // (ItemSeparator hat denselben Guard laengst); dieser hier haelt die
  // Invariante auch fuer kuenftige Emitter-Aenderungen. Die schliessende
  // Klammer wird trotzdem geschrieben - das JSON ist dann sichtbar
  // kaputt statt der Speicher.
  if FDepth > 0 then
    Dec(FDepth);
  FSb.AppendLine;
  FSb.Append(' ', FDepth * 2);         // Parent-Einrueckung
  FSb.Append(AClose);
end;

procedure TSarifJsonEmitter.BeginObjValue;
begin
  ItemSeparator;
  FSb.Append('{');
  PushContainer;
end;

procedure TSarifJsonEmitter.BeginObjPair(const AName: string);
begin
  ItemSeparator;
  AppendEscaped(AName);
  FSb.Append(': ');
  FSb.Append('{');
  PushContainer;
end;

procedure TSarifJsonEmitter.BeginArrPair(const AName: string);
begin
  ItemSeparator;
  AppendEscaped(AName);
  FSb.Append(': ');
  FSb.Append('[');
  PushContainer;
end;

procedure TSarifJsonEmitter.EndObj;
begin
  CloseContainer('}');
end;

procedure TSarifJsonEmitter.EndArr;
begin
  CloseContainer(']');
end;

procedure TSarifJsonEmitter.PairStr(const AName, AValue: string);
begin
  ItemSeparator;
  AppendEscaped(AName);
  FSb.Append(': ');
  AppendEscaped(AValue);
end;

procedure TSarifJsonEmitter.PairInt(const AName: string; AValue: Integer);
begin
  ItemSeparator;
  AppendEscaped(AName);
  FSb.Append(': ');
  FSb.Append(IntToStr(AValue));
end;

// noinspection BooleanParam
// AValue IST der zu schreibende JSON-Wert, kein Verhaltensschalter - der
// Parameter steuert nicht, WAS die Methode tut, sondern ist das Datum.
// Schwester von PairStr/PairInt; ein PairTrue/PairFalse-Paar waere hier
// Unsinn.
procedure TSarifJsonEmitter.PairBool(const AName: string; AValue: Boolean);
begin
  ItemSeparator;
  AppendEscaped(AName);
  FSb.Append(': ');
  // Kleinschreibung wie TJSONBool.Format - die Byte-Aequivalenz-Zusage im
  // Unit-Kopf soll weiter tragen.
  if AValue then FSb.Append('true') else FSb.Append('false');
end;

procedure TSarifJsonEmitter.ArrStr(const AValue: string);
begin
  ItemSeparator;
  AppendEscaped(AValue);
end;

procedure TSarifJsonEmitter.PairStrArrInline(const AName: string;
  const AValues: TArray<string>);
var
  i : Integer;
begin
  ItemSeparator;
  AppendEscaped(AName);
  FSb.Append(': [');
  for i := 0 to High(AValues) do
  begin
    if i > 0 then
      FSb.Append(',');
    AppendEscaped(AValues[i]);
  end;
  FSb.Append(']');
end;

procedure TSarifJsonEmitter.FlushChunk(AForce: Boolean);
var
  Bytes : TBytes;
begin
  if (FStream = nil) or (FSb.Length = 0) then Exit;
  if AForce or (FSb.Length >= SARIF_FLUSH_CHARS) then
  begin
    Bytes := TEncoding.UTF8.GetBytes(FSb.ToString);
    if Length(Bytes) > 0 then
      FStream.WriteBuffer(Bytes, Length(Bytes));
    FSb.Clear;
  end;
end;

function TSarifJsonEmitter.AsString: string;
begin
  Result := FSb.ToString;
end;

{ ---- Dokument-Emission ---- }

procedure EmitUriBaseId(E: TSarifJsonEmitter;
  const ABaseDir, AUri: string);
// AD5: benennt die Wurzel eines RELATIVEN uri (runs[0].
// originalUriBaseIds.SRCROOT). Zwei Emit-Stellen brauchen exakt diese
// Bedingung - results und die Invocation-Diagnosen -, und beide
// muessen dieselbe Antwort geben, sonst zeigen sie auf verschiedene
// Wurzeln.
//
// Absolute Pfade (Datei ausserhalb der BaseDir - in
// --project/--project-group der Normalfall) macht UriFromPath zu
// file://...; die tragen ihre Wurzel selbst. Bewusst am URI-PRAEFIX
// geprueft statt an TPath.IsPathRooted: das warf im Analysepfad schon
// einmal (H5, 2026-09-20).
begin
  if (ABaseDir <> '') and not StartsStr('file:', AUri) then
    E.PairStr('uriBaseId', 'SRCROOT');
end;

procedure EmitRunDiagnostics(E: TSarifJsonEmitter;
  const AFindings: TObjectList<TLeakFinding>; const ABaseDir: string);
// runs[0].invocations[] - Lauf-Diagnosen als toolExecutionNotifications.
//
// Ein Lesefehler ist keine Eigenschaft des Quelltexts, sondern eine Aussage
// darueber, wie VOLLSTAENDIG der Lauf war. SARIF hat dafuer einen eigenen
// Ort; bisher stand er nur als result zwischen den echten Befunden. Das
// result BLEIBT bewusst zusaetzlich bestehen (Entscheid 2026-08-08) -
// GitHub zeigt dann beides, Alert und Run-Notification. Wer eines davon
// "aufraeumt", faellt in uTestExportSarifDiagnostics auf.
//
// executionSuccessful ist IMMER True: der Writer laeuft erst, wenn der Scan
// durch ist. False faerbt bei GitHub Code Scanning den kompletten Lauf als
// fehlgeschlagen - eine einzelne unlesbare Datei rechtfertigt das nicht,
// dafuer sind die Notifications da.
//
// Nur fkFileReadError, literaler Kind-Vergleich. KEIN Praedikat ueber
// FindingType: ftFileError traegt auch SCA186/187/191 (Encoding), das sind
// echte Inhaltsbefunde mit Position und wuerden hier faelschlich dupliziert.
// Der Gegenpart steht in uExportSonarGeneric.
//
// Eigene Routine statt inline in EmitSarifDocument: die Schleife hat der
// ohnehin grenzwertigen Zyklomatik dort einen Zweig zu viel gegeben.
var
  F       : TLeakFinding;
  Msg     : string;
  RelPath : string;
begin
  E.BeginArrPair('invocations');
  E.BeginObjValue;
  E.PairBool('executionSuccessful', True);
  E.BeginArrPair('toolExecutionNotifications');
  if Assigned(AFindings) then
    for F in AFindings do
    begin
      if F.Kind <> fkFileReadError then Continue;
      Msg := F.MissingVar;
      if Msg = '' then
        // KANONISCH, niemals lokalisiert: dieser Text geht in message.text
        // UND in den partialFingerprints-Hash - ein uebersetzter Text
        // liesse GitHub Code Scanning jeden Alert als neu melden.
        Msg := TRuleCatalog.GetRuleCanonical(F.Kind).ShortDescription;
      E.BeginObjValue;
      E.PairStr('level', 'error');
      E.BeginObjPair('message');
      E.PairStr('text', Msg);
      E.EndObj;                                        // message
      // Keine region: alle Erzeuger setzen LineNumber '0', und SARIF
      // erlaubt in region.startLine keine 0 - eine erfundene Zeile 1 waere
      // schlechter als gar keine Angabe.
      RelPath := MakeRelative(F.FileName, ABaseDir);
      if RelPath <> '' then
      begin
        E.BeginArrPair('locations');
        E.BeginObjValue;
        E.BeginObjPair('physicalLocation');
        E.BeginObjPair('artifactLocation');
        var DiagUri := UriFromPath(RelPath);
        E.PairStr('uri', DiagUri);
        EmitUriBaseId(E, ABaseDir, DiagUri);
        E.EndObj;                                      // artifactLocation
        E.EndObj;                                      // physicalLocation
        E.EndObj;                                      // location
        E.EndArr;                                      // locations
      end;
      E.EndObj;                                        // notification
      E.FlushChunk(False);
    end;
  E.EndArr;                                            // toolExecutionNotifications
  E.EndObj;                                            // invocation
  E.EndArr;                                            // invocations
end;

type
  // properties.editorHelp je Art ('id:effect:slug', s. EditorHelpTokens).
  THelpTokensJeArt = array[TFindingKind] of TArray<string>;

function HelpTokensJeArt(const AOptions: TSarifOptions): THelpTokensJeArt;
// Die Editorhilfen aller Arten, einmal je Export aus dem Katalog gebaut -
// je Fund dann nur ein Lookup statt Katalogkopie und String-Bau. Ohne
// AOptions.EditorHelp alle leer (Voreinstellung): dann schreibt weder ein
// Fund noch rules[] das Feld, das SARIF ist byte-gleich zum Stand davor.
var
  K : TFindingKind;
begin
  Result := Default(THelpTokensJeArt);
  if not AOptions.EditorHelp then Exit;
  for K := Low(TFindingKind) to High(TFindingKind) do
    Result[K] := EditorHelpTokens(TRuleCatalog.GetRuleCanonical(K));
end;

procedure EmitEditorHelp(E: TSarifJsonEmitter; const ATokens: TArray<string>);
// properties.editorHelp (Nico 2026-10-28) - je Fund und je Regel in
// rules[]. Nur, wenn die Regel Hilfen hat: wie variant keine leeren
// Felder.
begin
  if Length(ATokens) > 0 then
    E.PairStrArrInline('editorHelp', ATokens);
end;

procedure EmitSarifDocument(E: TSarifJsonEmitter;
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir, AToolVersion, AToolName: string;
  const AOptions: TSarifOptions);
// Emittiert das komplette SARIF-Dokument in exakt der Pair-Reihenfolge,
// die vorher der TJSONObject-Aufbau (ToJsonString + BuildRulesArray +
// BuildResultsArray) erzeugt hat.
var
  F       : TLeakFinding;
  Meta    : TRuleMeta;
  RelPath : string;
  LineNo  : Integer;
  Msg     : string;
  RuleID  : string;
  CtxHash : string;
  CtxMemo : TDictionary<string, string>;
  // Perf P4 (Konzept_Performance25, 2026-07-19): MakeRelative machte 2x
  // TPath.GetFullPath PRO FINDING (~1,5 Mio Aufrufe bei 770k Findings),
  // obwohl ABaseDir konstant ist und nur ~10k eindeutige FileNames existieren.
  // Caller-scoped Memo FileName->RelPath (reine Funktion -> byte-identisch).
  RelMemo : TDictionary<string, string>;
  // properties.editorHelp je Art (leer ohne AOptions.EditorHelp, s.
  // HelpTokensJeArt). Zwei Kopien derselben Liste: RegelTokens liest nur
  // die anonyme Methode des rules[]-Blocks, HelpTokens nur die
  // geschachtelte WriteResultProperties - keine Variable steht in beiden.
  HelpTokens  : THelpTokensJeArt;
  RegelTokens : THelpTokensJeArt;

  procedure WriteResultProperties(AFinding: TLeakFinding);
  // Der properties-Bag eines Results: Konfidenz (nur bei aktiver
  // Evidenz-Politik), die Leck-Variante (nur bei fkMemoryLeak) und die
  // Editorhilfen der Regel (nur bei einer Regel mit Hilfe).
  // Eigene Routine, weil die Ergebnis-Schleife mit den drei zusaetzlichen
  // Verzweigungen sonst ueber die McCabe-Schwelle geht - der Bag ist eine
  // abgeschlossene Sache und liest sich hier besser als eingebettet.
  //
  // editorHelp (Nico 2026-10-28, nur mit AOptions.EditorHelp - CLI
  // --sarif-editor-help): welche Code-Aktionen von reDelphix es
  // fuer den Fund gibt, je Menueeintrag 'id:effect:slug' aus dem Katalog
  // (TRuleMeta.EditorHelps - die CLI linkt reDelphix nicht). Ob die Hilfe
  // an genau diesem Fund greift, entscheidet das Modul; das Feld sagt nur,
  // was die Regel anbietet. Steht HINTER confidence/variant und auf einer
  // Zeile (PairStrArrInline) - die zeilenweisen Leser suchen confidence
  // dort, wo es war. Byte-Identitaet: OHNE den Schalter ist das ganze
  // SARIF byte-gleich zum Stand vor editorHelp (HelpTokens leer, auch
  // rules[] schreibt nichts); MIT ihm bleiben nur die Funde der Regeln
  // ohne Hilfe unveraendert - wie variant kein leeres Feld. Die Texte
  // kommen aus HelpTokens (je Art einmal gebaut, nicht je Fund).
  var
    LeakVariant : string;
    Helps       : TArray<string>;
  begin
    LeakVariant := AFinding.FindingVariant;
    Helps       := HelpTokens[AFinding.Kind];
    if not (AOptions.ConfidenceProps or (LeakVariant <> '') or (Length(Helps) > 0)) then
      Exit;
    E.BeginObjPair('properties');
    if AOptions.ConfidenceProps then
      E.PairStr('confidence', ConfidenceName(AFinding.Confidence));
    if LeakVariant <> '' then
      E.PairStr('variant', LeakVariant);
    EmitEditorHelp(E, Helps);
    E.EndObj;
  end;

begin
  // Vor rules[]: der Regel-Block liest dieselben Tokens.
  HelpTokens  := HelpTokensJeArt(AOptions);
  RegelTokens := HelpTokens;

  E.BeginObjValue;                                     // Root {
  E.PairStr('$schema',
    'https://raw.githubusercontent.com/oasis-tcs/sarif-spec/master/Schemata/sarif-schema-2.1.0.json');
  E.PairStr('version', '2.1.0');
  E.BeginArrPair('runs');
  E.BeginObjValue;                                     // runs[0] {
  E.BeginObjPair('tool');
  E.BeginObjPair('driver');
  E.PairStr('name',
    IfThen(AToolName <> '', AToolName, TRuleCatalog.ToolName));
  E.PairStr('version',
    IfThen(AToolVersion <> '', AToolVersion, TRuleCatalog.ToolVersion));
  if TRuleCatalog.ToolUri <> '' then
    E.PairStr('informationUri', TRuleCatalog.ToolUri);

  // runs[0].tool.driver.rules[] - alle Catalog-Eintraege als SARIF-Rules.
  E.BeginArrPair('rules');
  TRuleCatalog.ForEach(
    procedure(M: TRuleMeta)
    var
      S : string;
    begin
      E.BeginObjValue;
      E.PairStr('id', M.ID);
      E.PairStr('name', IfThen(M.Name <> '', M.Name, KindName(M.Kind)));

      E.BeginObjPair('shortDescription');
      E.PairStr('text', IfThen(M.ShortDescription <> '',
                               M.ShortDescription, M.Name));
      E.EndObj;

      if M.FullDescription <> '' then
      begin
        E.BeginObjPair('fullDescription');
        E.PairStr('text', M.FullDescription);
        E.EndObj;
      end;

      // Default-Configuration: Severity-Level
      E.BeginObjPair('defaultConfiguration');
      E.PairStr('level', SeverityToSarifLevel(M.DefaultSeverity, M.Kind));
      E.EndObj;

      // Properties: tags + cwe + owasp
      E.BeginObjPair('properties');
      E.BeginArrPair('tags');
      for S in M.Tags  do E.ArrStr(S);
      for S in M.CWE   do E.ArrStr(S);
      for S in M.OWASP do E.ArrStr(S);
      E.EndArr;
      if M.DetectorUnit <> '' then
        E.PairStr('detectorUnit', M.DetectorUnit);
      if M.ConfigKey <> '' then
        E.PairStr('configKey', M.ConfigKey);
      // Dieselbe Liste wie je Fund (WriteResultProperties) - hier fuer
      // Konsumenten, die die Regel statt des Funds ansehen; leer ohne
      // AOptions.EditorHelp.
      EmitEditorHelp(E, RegelTokens[M.Kind]);
      E.EndObj;

      // Help-URI: GitHub zeigt das im Detail-Panel - Anker auf konsoli-
      // dierte docs/rules.md (per-file SCA001.md generiert tools/gen-rules-
      // docs.py wenn Python verfuegbar; bis dahin Anker-Links).
      //
      // DERSELBE LEER-GUARD wie bei tool.driver.informationUri am Anfang
      // von EmitSarifDocument (Zeilennummern wandern - der Anker ist der
      // Schluesselname), und aus demselben Grund: ToolUri kommt aus dem
      // Katalog, und
      // informationUri ist dort nach rules/sca-rules.schema.json
      // OPTIONAL - Pflicht sind nur name und version. Fehlt der
      // Schluessel, entstand hier die relative Referenz
      // "/blob/main/docs/rules.md#scaXXX"; SARIF verlangt fuer helpUri
      // aber eine absolute URI. Weglassen ist erlaubt, am
      // reportingDescriptor ist einzig id Pflicht.
      //
      // PRAEZISIERUNG ZUM REVIEW-WORTLAUT: der Defekt waere eine
      // UNVOLLSTAENDIGE URI, keine LEERE - der Pfadrest kommt immer
      // mit. Wer nach einem leeren String sucht, findet nichts.
      //
      // Am Referenzlauf ist der Zweig kalt: 198 von 198 Regeln tragen
      // einen vollstaendigen helpUri, 0 leer, 0 mit falschem Anker. Mit
      // dem ausgelieferten Katalog aendert der Guard kein einziges Byte;
      // mit einem Katalog OHNE informationUri fielen 198 unvollstaendige
      // Links weg statt falsch dazustehen.
      if TRuleCatalog.ToolUri <> '' then
        E.PairStr('helpUri', Format('%s/blob/main/docs/rules.md#%s',
          [TRuleCatalog.ToolUri, LowerCase(M.ID)]));

      E.EndObj;
      E.FlushChunk(False);
    end);
  E.EndArr;                                            // rules
  E.EndObj;                                            // driver
  E.EndObj;                                            // tool

  // AD5 (29.09.): runs[0].originalUriBaseIds. Die uris der Funde sind
  // relativ zu ABaseDir - ohne eine benannte Wurzel ist ein relativer
  // SARIF-uri fuer den Konsumenten nicht aufloesbar, er muss raten
  // (SARIF 2.1.0 par.3.4.4). SRCROOT ist der Name, den die
  // SARIF-Viewer und GitHub erwarten.
  // NUR wenn ABaseDir gesetzt ist: ohne BaseDir laesst MakeRelative die
  // Pfade ABSOLUT, eine Wurzelangabe waere dann schlicht falsch.
  // Der Fingerprint bleibt unberuehrt - er haengt am unkodierten
  // RelPath, nicht am uri (dieselbe Falle wie bei der Prozentkodierung).
  if ABaseDir <> '' then
  begin
    E.BeginObjPair('originalUriBaseIds');
    E.BeginObjPair('SRCROOT');
    E.PairStr('uri', UriFromPath(
      StringReplace(IncludeTrailingPathDelimiter(
        TPath.GetFullPath(ABaseDir)), '\', '/', [rfReplaceAll])));
    E.EndObj;                                          // SRCROOT
    E.EndObj;                                          // originalUriBaseIds
  end;

  EmitRunDiagnostics(E, AFindings, ABaseDir);

  // runs[0].results[] - pro Finding direkt streamen, kein DOM.
  E.BeginArrPair('results');
  // Perf (2026-07-05): P3 ContextHash-Memo - caller-scoped Memo fuer die
  // Dauer dieses Exports (kein Global): identische (Datei,Zeile) wird nur
  // einmal gelesen + gehasht.
  // RelMemo-Create INNERHALB des try: wirft es (OOM), freed das finally
  // CtxMemo trotzdem; Free auf RelMemo=nil ist no-op.
  RelMemo := nil;
  CtxMemo := TDictionary<string, string>.Create;
  try
    RelMemo := TDictionary<string, string>.Create;
    // E4 C (2026-11-14): contextHashes VORAB Datei fuer Datei - jede Datei
    // liegt dabei nur kurz im Text-Cache, statt dass der Export den Text
    // aller Fund-Dateien aufhaeuft (Realworld-Korpus ~0,6 GB im 32-Bit-
    // Prozess). Die Schleife trifft danach nur das Memo; Werte identisch.
    // AForceStat=False wie unten (Perf P3).
    TFindingFingerprint.PrefillContextHashMemo(AFindings, CtxMemo, False, []);
    if Assigned(AFindings) then
      for F in AFindings do
      begin
        Meta    := TRuleCatalog.GetRuleCanonical(F.Kind);  // s. Fingerprint-Hinweis oben
        if not RelMemo.TryGetValue(F.FileName, RelPath) then
        begin
          RelPath := MakeRelative(F.FileName, ABaseDir);
          RelMemo.Add(F.FileName, RelPath);
        end;
        LineNo  := ParseLineNumber(F.LineNumber);
        Msg     := F.MissingVar;
        if Msg = '' then
          Msg := Meta.ShortDescription;
        // Custom-Rule-IDs (z.B. 'PROJ001') gewinnen gegen Catalog-Lookup -
        // sonst built-in Rule-ID aus dem Catalog.
        if F.RuleID <> '' then RuleID := F.RuleID
        else RuleID := Meta.ID;

        E.BeginObjValue;                               // result {
        E.PairStr('ruleId', RuleID);
        E.PairStr('level', SeverityToSarifLevel(F.Severity, F.Kind));

        E.BeginObjPair('message');
        E.PairStr('text', Msg);
        E.EndObj;

        // physicalLocation/artifactLocation/region
        E.BeginArrPair('locations');
        E.BeginObjValue;
        E.BeginObjPair('physicalLocation');
        E.BeginObjPair('artifactLocation');
        // Kodiert NUR hier am Emit - RelPath selbst bleibt roh, er ist
        // Fingerprint-Eingang (s. PercentEncodeUriPath).
        var LocUri := UriFromPath(RelPath);
        E.PairStr('uri', LocUri);
        EmitUriBaseId(E, ABaseDir, LocUri);
        E.EndObj;
        E.BeginObjPair('region');
        E.PairInt('startLine', LineNo);
        // endLine NUR bei echten Mehrzeilen-Befunden. Ein einzeiliger Fund
        // bekommt kein endLine - SARIF definiert dessen Abwesenheit bereits
        // als "endet in startLine". Wuerde man es immer schreiben, blaehte
        // das jede Zeile eines 600-MB-Exports ohne Informationsgewinn.
        //
        // Verglichen wird gegen LineNo, NICHT gegen F.LineInt: bei einer
        // unparsbaren LineNumber klemmt ParseLineNumber auf 1 (SARIF
        // verbietet 0), F.LineInt liefert dort aber 0. Der Vergleich muss
        // an dem Wert haengen, der tatsaechlich als startLine rausgeht -
        // sonst koennte endLine < startLine entstehen und das SARIF waere
        // schema-widrig.
        if F.SpanEnd > LineNo then
          E.PairInt('endLine', F.SpanEnd);
        E.EndObj;
        E.EndObj;                                      // physicalLocation
        E.EndObj;                                      // location
        E.EndArr;                                      // locations

        // partialFingerprints fuer GitHub-Dedup
        //   primaryLocationLineHash : line-dependent, fuer Cross-Commit-Dedup
        //   contextHash/v1          : Code-Snippet-basiert (Konzept C.2), stabil
        //                             gegen Line-Drift + Whitespace-Refactor
        E.BeginObjPair('partialFingerprints');
        E.PairStr('primaryLocationLineHash',
          FingerprintHash(RuleID, RelPath, LineNo, Msg));
        // Perf P3: AForceStat=False - der Export laeuft im Scan-Prozess,
        // die Dateien sind seit dem Einlesen unveraendert; der Cache-
        // Snapshot spart die 2 Stat-Syscalls pro Finding-Zeile.
        CtxHash := TFindingFingerprint.ContextHashMemo(F, CtxMemo, False);
        if CtxHash <> '' then
          E.PairStr('contextHash/' + CONTEXT_HASH_VERSION, CtxHash);
        E.EndObj;

        // Evidenz-Politik sichtbar machen (K2 Stufe 1, 2026-08-26): die
        // Konfidenz je Fund als property-Bag, damit CI-Konsumenten den
        // Severity-Deckel NACHVOLLZIEHEN koennen (level=warning bei einer
        // Katalog-Error-Regel erklaert sich ueber confidence<high). NUR
        // wenn die Politik aktiv ist: mit [Rules] EvidenceTiering=0
        // bleibt das SARIF byte-identisch zum Bestand - das haelt die
        // A/B-Vergleichbarkeit sauber (ein Politik-Wechsel ist ein
        // bewusster Baseline-Schnitt, kein Detektor-Drift; die 650-MB-
        // Korpus-Exports wachsen nur im Politik-Modus).
        //
        // Kohorten-Fix (Gegenpruefungs-MINOR, umgesetzt 2026-08-26):
        // AOptions.ConfidenceProps kommt vom Aufrufer - TScanResult traegt den
        // Stempel seines Scans, die parameterlosen Ueberladungen lesen
        // uSCAConsts.LastScanEvidenceTiering (Politik-Zustand des letzten
        // Scans dieses Prozesses, gestempelt in uStaticAnalyzer2). Damit
        // passen Properties und Levels immer zur selben Welt, auch wenn
        // die ini zwischen Scan und Export umgeschaltet wurde.
        // Fund-VARIANTE bei SCA001 (2026-08-29). Der Meldetext eines
        // Leck-Funds ist nur der Variablenname; WELCHE der drei Formen
        // vorliegt, steckt allein in der Detektor-Schwere plus dem
        // MissingVar-Suffix - und beides sieht ein SARIF-Konsument nicht:
        // die Schwere ist hier laengst von der Evidenz-Politik auf
        // warning gedeckelt (am Referenzkorpus 568 von 568 Funden). Bei
        // der Vollzaehlung vom 28.08. haben drei Pruefer deshalb gegen die
        // REGELBESCHREIBUNG argumentiert ("never freed", obwohl das Free
        // im Rumpf steht) und Funde verworfen; 59 Funde wurden dadurch
        // uneinheitlich bewertet.
        //
        // Nur wo eine Variante gesetzt ist (fkMemoryLeak und die
        // Projektdatei-Familie, FindingVariant): jede andere Fundart
        // liefert eine leere Zeichenkette, und das SARIF soll nicht um
        // 782.000 leere Felder wachsen.
        WriteResultProperties(F);

        E.EndObj;                                      // result
        E.FlushChunk(False);
      end;
  finally
    CtxMemo.Free;
    RelMemo.Free;
  end;
  E.EndArr;                                            // results

  E.EndObj;                                            // runs[0]
  E.EndArr;                                            // runs
  E.EndObj;                                            // Root
  E.FlushChunk(True);
end;

{ ---- Public API ---- }

class function TSARIFWriter.DefaultOptions: TSarifOptions;
begin
  Result := Default(TSarifOptions);
  Result.ConfidenceProps := uSCAConsts.LastScanEvidenceTiering;
  Result.EditorHelp      := False;
end;

class function TSARIFWriter.ToJsonString(
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir, AToolVersion, AToolName: string): string;
begin
  Result := ToJsonString(AFindings, ABaseDir, AToolVersion, AToolName,
    uSCAConsts.LastScanEvidenceTiering);
end;

class function TSARIFWriter.ToJsonString(
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir, AToolVersion, AToolName: string;
  AConfidenceProps: Boolean): string;
var
  Opts : TSarifOptions;
begin
  Opts := Default(TSarifOptions);                      // EditorHelp aus
  Opts.ConfidenceProps := AConfidenceProps;
  Result := ToJsonString(AFindings, ABaseDir, AToolVersion, AToolName, Opts);
end;

class function TSARIFWriter.ToJsonString(
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir, AToolVersion, AToolName: string;
  const AOptions: TSarifOptions): string;
var
  E : TSarifJsonEmitter;
begin
  E := TSarifJsonEmitter.Create(nil);                  // String-Modus
  try
    EmitSarifDocument(E, AFindings, ABaseDir, AToolVersion, AToolName,
      AOptions);
    Result := E.AsString;
  finally
    E.Free;
  end;
end;

class procedure TSARIFWriter.WriteFile(const AFileName: string;
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir, AToolVersion, AToolName: string);
begin
  WriteFile(AFileName, AFindings, ABaseDir, AToolVersion, AToolName,
    uSCAConsts.LastScanEvidenceTiering);
end;

class procedure TSARIFWriter.WriteFile(const AFileName: string;
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir, AToolVersion, AToolName: string;
  AConfidenceProps: Boolean);
var
  Opts : TSarifOptions;
begin
  Opts := Default(TSarifOptions);                      // EditorHelp aus
  Opts.ConfidenceProps := AConfidenceProps;
  WriteFile(AFileName, AFindings, ABaseDir, AToolVersion, AToolName, Opts);
end;

class procedure TSARIFWriter.WriteFile(const AFileName: string;
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir, AToolVersion, AToolName: string;
  const AOptions: TSarifOptions);
var
  FS       : TFileStream;
  E        : TSarifJsonEmitter;
begin
  // Perf (2026-07-05): P12-sarif-streaming - direkt in den FileStream
  // statt Gesamtstring + TFile.WriteAllText. Byte-identisch zum alten
  // Verhalten: TFile.WriteAllText(..., TEncoding.UTF8) schrieb IMMER die
  // UTF-8-Preamble (BOM) vor den Inhalt (System.IOUtils DoWriteAllText,
  // WriteBOM=True) - der fruehere Kommentar "ohne BOM" war falsch.
  // Exception-Kontrakt wie TFile.WriteAllText erhalten (Review 2026-07-05):
  // dort kam bei nicht schreibbarem Pfad EInOutError an, TFileStream wirft
  // roh EFCreateError - fuer Aufrufer-Kompat auf die alte Klasse mappen.
  // Zielverzeichnis bei Bedarf anlegen. Ohne das brach ein
  // `--report-sarif build\reports\sca.sarif` in einen frischen Ordner
  // hart ab (Exit 99), waehrend der Schwesterpfad --write-baseline
  // denselben Ordner anlegt - eine Asymmetrie, ueber die genau in CI
  // gestolpert wird (Audit 2026-08-08, am Release-Binary reproduziert).
  var Dir := ExtractFilePath(AFileName);
  if (Dir <> '') and not DirectoryExists(Dir) then
    ForceDirectories(Dir);
  // ATOMAR seit der C-Charge 2026-09-19: der Emitter schreibt auf die
  // .sca-tmp des Writers; erst CommitAtomic tauscht aufs Ziel. Ein
  // Abbruch mitten im Chunk-Strom (Platte voll, Kill) hinterlaesst
  // damit NIE einen halben Report unter dem Zielnamen - vorher war
  // genau das der Charge-22-Restposten.
  try
    FS := TReportFileWriter.BeginAtomic(AFileName);
  except
    on Ex: EFCreateError do
      raise EInOutError.Create(Ex.Message);
  end;
  try
    // KEIN UTF-8-BOM (2026-08-08). RFC 8259 par.8.1 verbietet es fuer
    // JSON-Austausch, und in der Praxis stolpert genau die Kette darueber,
    // die diesen Report konsumiert: Nodes JSON.parse scheitert am BOM -
    // und github/codeql-action/upload-sarif liest ueber Node. SonarQube
    // und Pythons utf-8-sig vertragen es, aber "die meisten kommen damit
    // klar" ist kein Grund, ein spezifikationswidriges Byte zu schreiben.
    E := TSarifJsonEmitter.Create(FS);
    try
      EmitSarifDocument(E, AFindings, ABaseDir, AToolVersion, AToolName,
        AOptions);
    finally
      E.Free;
    end;
  except
    TReportFileWriter.RollbackAtomic(FS, AFileName);
    raise;
  end;
  TReportFileWriter.CommitAtomic(FS, AFileName);
end;

end.
