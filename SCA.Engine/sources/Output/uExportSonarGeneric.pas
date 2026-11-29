unit uExportSonarGeneric;

// SonarQube Generic Issue Format Writer.
//
// Spec: https://docs.sonarsource.com/sonarqube-server/analyzing-source-code/
//       importing-external-issues/generic-issue-import-format
//
// Schreibt eine JSON-Datei mit zwei Top-Level-Arrays:
//   "rules":  Rule-Definitions inkl. cleanCodeAttribute + impacts (MQR-Mode)
//   "issues": pro Finding ein Eintrag mit ruleId + Location
//
// Wird vom sonar-scanner ueber sonar.externalIssuesReportPaths eingelesen.
// Sonar zeigt die Findings als "external_static-code-analyser:SCA001",
// neben Findings aus SonarDelphi / anderen externen Tools.
//
// SARIF parallel: in sonar-project.properties kann zusaetzlich
//   sonar.sarifReportPaths=sca-findings.sarif
// gesetzt werden - Sonar dedupliziert die beiden NICHT, also genau eine
// Quelle nutzen (uExportSARIF ODER diese Unit, nicht beide gleichzeitig).
//
// NICHT exportiert werden Lauf-Diagnosen (fkFileReadError): weder als
// issue noch als rule. Sie sagen etwas ueber die Vollstaendigkeit des
// Laufs, nicht ueber den Quelltext, und niemand kann sie im Dashboard
// beheben - dort waren sie reines INFO-Rauschen. Unberuehrt bleiben
// Konsolen-Ausgabe, Exit-Code 4, HTML-Report und Health-Score; SARIF
// fuehrt sie zusaetzlich in invocations[].toolExecutionNotifications.
//
// EBENFALLS NICHT exportiert werden HERABGESTUFTE Funde (Voreinstellung;
// AKeepDowngraded schaltet es ab). Herabgestuft heisst: ein NUTZER hat die
// Severity abgeschwaecht, per Pfad-Ueberschreibung ("generierter Code
// zaehlt nur als Hinweis"). Der Deckel der Evidenz-Politik zaehlt NICHT
// dazu (Nico-Entscheid 2026-10-29, s. IsDowngraded) - gedeckelte Funde
// gehen mit, ihre Regel traegt die gedeckelte Schwere als Impact. Von einer
// Nutzer-Herabstufung kommt in Sonar nichts an: das Generic-Format kennt
// Severity nur je REGEL, nicht je Fund (Details und Belege an
// BuildIssueObject). Der Fund wuerde dort
// also in voller Katalog-Schwere erscheinen und das Quality Gate reissen -
// das Gegenteil dessen, was die Herabstufung ausdruecken sollte. Lieber
// gar nicht melden als falsch melden; in SARIF, HTML, CSV, JSON und
// Konsole bleibt er vollstaendig erhalten.
// HOCHgestufte Funde sind davon NIE betroffen - sie gehen unveraendert
// durch (mit der Katalog-Severity, mehr gibt das Format nicht her).
// Ein Lauf, der NUR Lesefehler hat, ergibt {"rules":[],"issues":[]} -
// gueltiges JSON, das Sonar akzeptiert.

interface

uses
  System.SysUtils, System.Generics.Collections,
  uMethodd12, uSCAConsts;

const
  SONAR_ENGINE_ID = 'static-code-analyser';

type
  TSonarGenericWriter = class
  public
    // Schreibt einen kompletten Generic-Issue-Report nach FileName.
    //   AFindings - die gefundenen Befunde (Caller behaelt Ownership)
    //   ABaseDir  - Wurzelverzeichnis fuer relative Datei-Pfade.
    //               Sonar loest filePath relativ zu sonar.projectBaseDir
    //               auf (= Ordner der sonar-project.properties), NICHT
    //               relativ zu sonar.sources - beide fallen nur zusammen,
    //               wenn sonar.sources=. ist.
    // Liefert die Anzahl der Issues, deren Pfad ausserhalb von ABaseDir lag
    // und deshalb absolut blieb - Sonar verwirft die still als "unknown
    // files", der Aufrufer sollte das melden.
    //   AKeepDowngraded - True exportiert auch Funde, deren Severity ein
    //               Nutzer HERABgestuft hat (Pfad-Ueberschreibung; der
    //               Konfidenz-Deckel zaehlt nicht dazu). Voreinstellung
    //               False: sie bleiben draussen.
    //               Grund steht im Kopf der Unit; kurz: Sonar kann keine
    //               Severity je Fund, ein herabgestufter Fund wuerde dort
    //               in voller Schwere ankommen und das Quality Gate
    //               reissen. Hochgestufte sind NIE betroffen.
    class function WriteFile(const AFileName: string;
      const AFindings: TObjectList<TLeakFinding>;
      const ABaseDir: string;
      AKeepDowngraded: Boolean = False): Integer; static;

    // Variante die direkt einen JSON-String liefert (fuer Tests).
    class function ToJsonString(
      const AFindings: TObjectList<TLeakFinding>;
      const ABaseDir: string;
      AKeepDowngraded: Boolean = False): string; static;
  end;

  // Helpers (public fuer Tests).
  function SeverityToSonarImpactSev(S: TLeakSeverity): string;
  function EffortMinutesFor(T: TFindingType): Integer;

implementation

// noinspection-file BeginEndRequired, CanBeStrictPrivate, ConsecutiveSection, DuplicateString, GroupedDeclaration, TooLongLine, UnsortedUses, UnusedParameter
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

uses
  System.Classes,          // TStream/TFileStream/TStringStream fuer EmitReport
  System.IOUtils, System.JSON, System.StrUtils,
  uRuleCatalog,
  uEvidenceTiering,    // MaxSeverityFor: der Konfidenz-Deckel (IsDowngraded)
  uReportFileWriter;   // atomarer Stream (C-Charge 2026-09-19)

{ ---- Helpers ---- }

function MakeRelative(const AFileName, ABaseDir: string): string;
// Mirrors uExportSARIF.MakeRelative: forward slashes, base-prefix-strip.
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

function ParseLineNumber(const S: string): Integer;
begin
  if not TryStrToInt(S, Result) or (Result < 1) then Result := 1;
end;

function SoftwareQualityName(Q: TSonarSoftwareQuality): string;
begin
  case Q of
    sqSecurity        : Result := 'SECURITY';
    sqReliability     : Result := 'RELIABILITY';
    sqMaintainability : Result := 'MAINTAINABILITY';
  else
    Result := 'MAINTAINABILITY';
  end;
end;

function ImpactSeverityName(S: TSonarImpactSeverity): string;
begin
  case S of
    isBlocker : Result := 'BLOCKER';
    isHigh    : Result := 'HIGH';
    isMedium  : Result := 'MEDIUM';
    isLow     : Result := 'LOW';
    isInfo    : Result := 'INFO';
  else
    Result := 'MEDIUM';
  end;
end;

function SeverityToSonarImpactSev(S: TLeakSeverity): string;
// Per-Finding Severity-Mapping. Wird nur als Fallback genutzt wenn die Rule
// keinen impacts-Array hat (sollte nach P2 nie passieren - der Test
// EveryFindingKindHasMqrMapping enforced das).
begin
  case S of
    lsError   : Result := 'HIGH';
    lsWarning : Result := 'MEDIUM';
    lsHint    : Result := 'LOW';
  else
    Result := 'MEDIUM';
  end;
end;

function EffortMinutesFor(T: TFindingType): Integer;
// Grobe Schaetzungen pro Sonar-Type. Bewusst konservativ - Sonar-Dashboards
// zeigen das als "Technical Debt", zu hohe Werte verzerren das Total.
begin
  case T of
    ftBug             : Result := 20;
    ftVulnerability   : Result := 30;
    ftSecurityHotspot : Result := 30;
    ftCodeSmell       : Result := 10;
    ftCodeDuplication : Result := 15;
    ftFileError       : Result := 0;
  else
    Result := 10;
  end;
end;

function FallbackSoftwareQuality(T: TFindingType): string;
// Software-Quality fuer den Fallback-Pfad (Catalog liefert keine impacts).
// Hotspot mappt auf SECURITY - Sonar trennt Hotspot vs. Vulnerability nur
// fuer eigene Detektoren; FileError/CodeDuplication auf MAINTAINABILITY.
begin
  case T of
    ftBug             : Result := 'RELIABILITY';
    ftVulnerability   : Result := 'SECURITY';
    ftSecurityHotspot : Result := 'SECURITY';
  else
    Result := 'MAINTAINABILITY';
  end;
end;

function FallbackCleanCodeAttribute(T: TFindingType): string;
// Clean-Code-Attribut fuer den Fallback-Pfad. Bewusst grob: die feine
// Zuordnung steht im Katalog, hier geht es nur darum, ein GUELTIGES
// Pflichtfeld zu liefern statt gar keins.
begin
  case T of
    ftBug             : Result := 'LOGICAL';
    ftVulnerability   : Result := 'TRUSTWORTHY';
    ftSecurityHotspot : Result := 'TRUSTWORTHY';
  else
    Result := 'CONVENTIONAL';
  end;
end;

{ ---- Rule + Issue Builders ---- }

function EffectiveRuleID(const F: TLeakFinding; const M: TRuleMeta): string;
// Die Regel-ID eines Fundes: eine Custom-Rule-ID (z.B. 'PROJ001') gewinnt
// gegen den Catalog-Lookup, sonst gilt die built-in ID.
//
// Steht seit 08.09. als eigene Funktion da, weil dieselben zwei Zeilen an
// DREI Stellen gebraucht werden - BuildIssueObject, EmitRules und der
// Gleichheits-Guard in EmitIssues. Laufen die auseinander, koppelt Sonar
// Issue und Regel nicht mehr, und der Importer ignoriert die MQR-Felder
// oder verwirft den Report ganz.
begin
  if F.RuleID <> '' then
    Result := F.RuleID
  else
    Result := M.ID;
end;

function BuildRuleObject(const M: TRuleMeta; const ARuleID: string): TJSONObject;
// ARuleID ist die FERTIGE Regel-ID, die der Aufrufer mit EffectiveRuleID
// bestimmt hat - hier wird nicht mehr entschieden.
//
// Bis 08.09. hiess der Parameter IdOverride und traf die Entscheidung
// "Custom-ID gewinnt, sonst Katalog-ID" ein VIERTES Mal selbst, waehrend
// EmitRules denselben Wert daneben schon fuer den Dedup-Schluessel
// berechnete. Heute lieferten beide dasselbe, aber damit war genau die
// Drift offen, gegen die EffectiveRuleID angetreten ist: eine Aenderung
// dort (Trim, Praefix, Uppercase) haette den Dedup-Schluessel und
// issue.ruleId verschoben, rule.id aber nicht - und Sonar verwirft bei
// checkRuleExistsInReport den GANZEN Report (Chargen-Review 08.09.).
var
  Impacts : TJSONArray;
  IObj    : TJSONObject;
  I       : TSonarImpact;
begin
  Result := TJSONObject.Create;
  Result.AddPair('id', ARuleID);
  Result.AddPair('name',         IfThen(M.Name <> '', M.Name, KindName(M.Kind)));
  Result.AddPair('description',  IfThen(M.FullDescription <> '',
                                         M.FullDescription, M.ShortDescription));
  Result.AddPair('engineId',     SONAR_ENGINE_ID);

  // MQR-Felder (P2: in jedem Catalog-Eintrag vorhanden)
  if M.CleanCodeAttribute <> '' then
    Result.AddPair('cleanCodeAttribute', M.CleanCodeAttribute);

  // M.Impacts ist Field-Access auf den Catalog-Eintrag, nicht die lokale
  // Var Impacts - SCA166-Identifier-Recognition unterscheidet das nicht.
  if Length(M.Impacts) > 0 then
  begin
    Impacts := TJSONArray.Create;
    for I in M.Impacts do
    begin
      IObj := TJSONObject.Create;
      IObj.AddPair('softwareQuality', SoftwareQualityName(I.SoftwareQuality));
      IObj.AddPair('severity',        ImpactSeverityName(I.Severity));
      Impacts.AddElement(IObj);
    end;
    Result.AddPair('impacts', Impacts);
  end
  else
  begin
    // Fallback: Catalog hat keinen Impact-Eintrag fuer diese Rule - typisch
    // wenn rules/sca-rules.json beim Lauf nicht gefunden wurde und
    // LoadFallback eingesprungen ist. GENAU DAS ist der Auslieferungs-
    // zustand des Release-ZIPs (nur die EXE, kein rules/).
    //
    // Hier stand bis 2026-08-08 das Legacy-Feld 'type'. Das reicht NICHT:
    // gegen die echten Scanner-Engine-Validatoren geprueft lehnt SonarQube
    // den GESAMTEN Report ab - 10.7 mit "missing mandatory field
    // 'cleanCodeAttribute'", 2025.x mit "missing mandatory field
    // 'severity'". Von den getesteten Varianten validiert nur diese auf
    // ALLEN Engine-Generationen: dieselben MQR-Felder wie im Normalpfad,
    // nur aus FindingType/DefaultSeverity abgeleitet statt aus dem Katalog.
    Result.AddPair('cleanCodeAttribute',
      FallbackCleanCodeAttribute(M.FindingType));
    Impacts := TJSONArray.Create;
    IObj := TJSONObject.Create;
    IObj.AddPair('softwareQuality', FallbackSoftwareQuality(M.FindingType));
    IObj.AddPair('severity',        SeverityToSonarImpactSev(M.DefaultSeverity));
    Impacts.AddElement(IObj);
    Result.AddPair('impacts', Impacts);
  end;
end;

type
  // Wie Sonar eine Quelldatei sieht - genau so viel, wie der Export fuer
  // eine gueltige textRange braucht.
  TSonarFileView = record
    Readable : Boolean;   // Datei gelesen; sonst bleibt der Fund unveraendert
    Binary   : Boolean;   // NUL im Inhalt (binaere DFM, UTF-16 ohne BOM ...)
    Lines    : Integer;   // Zeilenzahl nach Sonar-Zaehlung
  end;

  // Alles, was der Export je DATEI wissen muss - einmal bestimmt, dann je
  // Fund nur noch ein Dictionary-Lookup (EmitIssues). Bei 770.000 Funden in
  // 15.000 Dateien spart das je Fund GetFullPath, die Schreibweisen-
  // Nachfrage und den Lookup der Datei-Sicht (Review e/SonarFix).
  TSonarFileEntry = record
    RelPath : string;          // filePath fuer Sonar (relativ, Platten-Schreibweise)
    Outside : Boolean;         // ausserhalb von ABaseDir, absolut geblieben
    View    : TSonarFileView;
  end;

function ReadSonarFileView(const AFileName: string): TSonarFileView;
// Zaehlt Zeilen wie SonarQube (FileMetadata): CR, LF und CRLF beenden je
// EINE Zeile, die Zeilenzahl ist Terminatoren + 1 - eine abschliessende
// leere Zeile zaehlt also mit. Bytebasiert: fuer UTF-8 und jede
// ANSI-Codepage dasselbe, weil CR und LF dort einbytig sind.
//
// UTF-16 MIT BOM (FF FE / FE FF) ist Text, nicht binaer: Sonar erkennt die
// Kodierung am BOM und liest die Datei richtig. Gezaehlt wird dann in
// 16-Bit-Einheiten - bytebasiert waere jedes ASCII-Zeichen von einem
// NUL-Byte begleitet (faelschlich "binaer") und CRLF als zwei Zeilenenden
// gezaehlt (Review e/SonarFix). UTF-16 OHNE BOM bleibt "binaer"
// (Dateiebene) - welche Zeile Sonar dort sieht, haengt an
// sonar.sourceEncoding.
//
// Eine Datei, die nicht zu lesen ist (fehlt, gesperrt, Lesefehler), liefert
// Readable = False - dann aendert der Export nichts am Fund. Das ist auch
// der Fall aller Unit-Tests mit erfundenen Pfaden.
//
// LESEFEHLER (Review 2026-10-31): FS.Read meldet sie nicht. FileRead liefert
// -1, THandleStream.Read macht daraus 0 (System.Classes, Delphi 37) - fuer
// den Aufrufer sieht ein Fehler aus wie das Dateiende. Eine Pruefung auf
// N < 0 waere deshalb toter Code, ein Abbruch bei N = 0 wuerde die leere
// Datei treffen. Verlaesslich ist nur der Vergleich mit der Dateigroesse:
// wurde weniger gelesen, als die Datei hat, ist die Zeilenzahl zu klein,
// und jeder Fund dahinter landete auf Dateiebene. Der Vergleich deckt auch
// den ersten Read, den Read in der Schleife und den Abbruch bei N <
// BUF_SIZE ab; 'Total' und 'Size' laufen auf Int64, die Datei kann groesser
// sein als ein Integer.
const
  // Gerade: eine 16-Bit-Einheit steht nie ueber einer Puffergrenze.
  BUF_SIZE = 65536;
var
  FS     : TFileStream;
  Buf    : TBytes;
  N, I   : Integer;
  Wide   : Integer;   // 0 = Bytes, 1 = UTF-16LE, 2 = UTF-16BE
  Lines  : Integer;
  Binary : Boolean;
  Prev   : Word;
  Size   : Int64;     // Dateigroesse beim Oeffnen
  Total  : Int64;     // davon wirklich gelesen

  procedure Count(U: Word);
  begin
    case U of
      0  : Binary := True;
      13 : Inc(Lines);
      10 : if Prev <> 13 then Inc(Lines);
    end;
    Prev := U;
  end;

begin
  Result := Default(TSonarFileView);
  if (AFileName = '') or not FileExists(AFileName) then Exit;
  try
    FS := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  except
    // Von einem anderen Prozess exklusiv gesperrt: den Fund unveraendert
    // exportieren statt den ganzen Report abzubrechen.
    on EFOpenError do Exit;
  end;
  try
    SetLength(Buf, BUF_SIZE);
    Lines  := 1;
    Binary := False;
    Prev   := 0;
    Size   := FS.Size;
    Total  := 0;
    N := FS.Read(Buf[0], BUF_SIZE);
    Wide := 0;
    if (N >= 2) and (Buf[0] = $FF) and (Buf[1] = $FE) then
      Wide := 1
    else if (N >= 2) and (Buf[0] = $FE) and (Buf[1] = $FF) then
      Wide := 2;
    if Wide = 0 then
      I := 0
    else
      I := 2;   // BOM ueberspringen
    while N > 0 do
    begin
      Inc(Total, N);
      if Wide = 0 then
      begin
        while I < N do
        begin
          Count(Buf[I]);
          Inc(I);
        end;
      end
      else
      begin
        while I + 1 < N do
        begin
          if Wide = 1 then
            Count(Word(Buf[I]) or (Word(Buf[I + 1]) shl 8))
          else
            Count((Word(Buf[I]) shl 8) or Word(Buf[I + 1]));
          Inc(I, 2);
        end;
      end;
      if N < BUF_SIZE then Break;
      N := FS.Read(Buf[0], BUF_SIZE);
      I := 0;
    end;
    // Lesefehler: wie die gesperrte Datei oben. Result ist noch der
    // Default, der Fund geht unveraendert mit (s. Funktionskopf).
    if Total < Size then Exit;
    Result.Lines    := Lines;
    Result.Binary   := Binary;
    Result.Readable := True;
  finally
    FS.Free;
  end;
end;

function BuildIssueObject(const F: TLeakFinding; const ARelPath: string;
  const M: TRuleMeta; const AView: TSonarFileView): TJSONObject;
// WARUM HIER KEINE SEVERITY DES EINZELNEN FUNDES STEHT (Recherche
// 2026-08-22, Engine-Quelltext geprueft) - bitte nicht "nachruesten":
//
// Ein Review hat zu Recht bemerkt, dass F.Severity hier nirgends gelesen
// wird und die Laufzeit-Severity damit verlorengeht: Pfad-Ueberschreibungen
// ("generierter Code zaehlt nur als Hinweis", uPathOverrides) und
// konfidenzabhaengige Herabstufungen kommen in Sonar nicht an. Der
// naheliegende Fix ist aber genau der eine, der alles kaputt macht:
//
//   * 'severity' und 'type' auf ISSUE-Ebene gibt es nur im deprecateten
//     Alt-Format (das per Definition KEIN rules[] haben darf). Sobald ein
//     rules[]-Array vorhanden ist - wie hier - ruft der Validator
//     checkNoField() und wirft "Deprecated 'severity' field found in the
//     following report". Das ist keine Warnung: der GESAMTE Report wird
//     verworfen.
//   * Einen 'impacts'-Block je Issue gibt es in KEINER Formatgeneration;
//     das Datenmodell ExternalIssueReport.Issue kennt kein solches Feld.
//   * Ein frei erfundenes Feld waere folgenlos: der Parser benutzt ein
//     nacktes 'new Gson()' ohne Strict-Mode und ueberliest Unbekanntes -
//     ungefaehrlich und wirkungslos.
//   * ExternalIssueImporter.importIssue baut das Issue ausschliesslich aus
//     dem REGEL-Objekt (severity/type/engineId von dort); aus dem Issue
//     kommen nur effortMinutes und die Locations. Es gibt also gar keinen
//     Pfad, ueber den eine Per-Fund-Severity ankommen koennte.
//
// Und der naheliegende Ausweg traegt ebenfalls nicht: SARIF verliert sie
// beim Import genauso. RulesSeverityDetector sammelt die Ergebnisse zu
// einer Map ruleId -> level mit "der Letzte gewinnt"; im MQR-Modus werden
// die Per-Result-Level vollstaendig ignoriert. Die gesamte
// External-Issue-Aufnahme von SonarQube ist regelbasiert.
//
// Wer die Herabstufung in Sonar wirklich sichtbar machen will, hat zwei
// gangbare Wege, beide eine PRODUKTENTSCHEIDUNG und keine Fehlerbehebung:
// entweder herabgestufte Funde gar nicht erst exportieren (einzeilig,
// analog zum fkFileReadError-Ausschluss weiter unten - der Fund bleibt in
// SARIF und HTML), oder je Severity-Auspraegung eine eigene ruleId
// emittieren (regelkonform, externe Regeln stehen ohnehin in keinem
// Quality Profile - aber der Fund wechselt dabei die Regel und Sonar
// zaehlt ihn als geschlossen plus neu eroeffnet, was die New-Code-Periode
// trifft; nur fuer STABILE Kriterien wie eine Pfadeigenschaft vertretbar,
// nie fuer einen Konfidenzwert nahe der Schwelle).
//
// ARelPath statt ABaseDir: der Aufrufer hat MakeRelative ohnehin schon
// gerufen, um Pfade ausserhalb der Wurzel zu zaehlen. Zweimal relativieren
// hiesse zweimal TPath.GetFullPath pro Fund - genau die Arbeit, die P4
// aus dem Hot-Path entfernt hat.
//
// AView: die Datei, wie Sonar sie zaehlt (ReadSonarFileView). Steht der Fund
// auf einer Zeile, die Sonar nicht kennt, oder ist die Datei binaer, gibt es
// KEINE textRange - das Issue landet auf Dateiebene (textRange ist an der
// primaryLocation optional). Eine Zeile hinter dem Dateiende laesst den
// Scanner sonst mit "N is not a valid line for pointer"
// (IllegalArgumentException) aussteigen. Gemessen am Realwelt-Korpus 2026-10-29:
// 1.232 solche Issues - 1.223 in binaeren DFMs (die Engine zaehlt Zeilen der
// TEXT-Umwandlung, Sonar die der Binaerdatei) und 9 von SCA029, das die
// .pas-Zeile des Handlers an die .dfm haengt. Bei binaeren DFMs ist auch eine
// Zeile INNERHALB der Grenzen bedeutungslos, deshalb dort immer Dateiebene.
// endLine hinter dem Dateiende wird auf die letzte Zeile geklemmt.
var
  Loc, Range : TJSONObject;
  RuleID : string;
  LineNo : Integer;
  EndLn  : Integer;
  Msg    : string;
begin
  RuleID := EffectiveRuleID(F, M);
  LineNo := ParseLineNumber(F.LineNumber);
  Msg := F.MissingVar;
  if Msg = '' then Msg := M.ShortDescription;

  Result := TJSONObject.Create;
  // KEIN engineId je Issue (2026-10-29, Sonar-Roundtrip-Pruefung). Bis dahin
  // stand es hier mit der Begruendung "im neuen Format erlaubt, aber
  // wirkungslos". Die aktuelle Spezifikation (SonarQube Server 10.3 bis
  // 2025.x, Community Build) fuehrt am Issue nur noch ruleId,
  // effortMinutes, primaryLocation und secondaryLocations; engineId steht
  // dort allein an der Regel. Am Issue ist es ein Feld des Altformats - und
  // das Altformat erkennt der Scanner an genau solchen Issue-Feldern
  // (severity/type verwirft er mit rules[] sogar hart). Ein Feld, das
  // bestenfalls nichts bewirkt und schlimmstenfalls den Report in den
  // Altformat-Pfad schiebt (dort gilt fuer JEDE Regel MAINTAINABILITY/
  // MEDIUM), gehoert nicht in den Export. Der Importer nimmt die Engine
  // ohnehin aus rule.engineId.
  Result.AddPair('ruleId',   RuleID);

  if EffortMinutesFor(M.FindingType) > 0 then
    Result.AddPair('effortMinutes',
      TJSONNumber.Create(EffortMinutesFor(M.FindingType)));

  // primaryLocation - Pflichtfeld
  Loc := TJSONObject.Create;
  Loc.AddPair('message',  Msg);
  Loc.AddPair('filePath', ARelPath);
  Result.AddPair('primaryLocation', Loc);

  // Dateiebene statt einer Zeile, die Sonar nicht hat (s. Kopf).
  if AView.Readable and (AView.Binary or (LineNo > AView.Lines)) then Exit;

  Range := TJSONObject.Create;
  Range.AddPair('startLine', TJSONNumber.Create(LineNo));
  // endLine nur, wenn der Fund wirklich mehrzeilig ist. Sonar erlaubt
  // endLine < startLine nicht, und ein endLine = startLine waere reines
  // Rauschen. Gleiche Bedingung wie im SARIF-Pfad - dort kam sie mit der
  // Mehrzeilen-Welle, der Sonar-Report hatte sie nie und zeigte jeden
  // mehrzeiligen Fund als Einzeiler.
  // SpanEnd statt Rohfeld EndLine: der Vertrag in uMethodd12 ("nicht
  // direkt lesen - SpanEnd/IsMultiLine benutzen, die klemmen") gilt
  // auch hier; der SARIF-Schwesterpfad haelt sich laengst daran.
  // Ausgabe byte-identisch, solange EndLine geklemmt gueltig ist (G3-2).
  //
  // OFFEN (2026-10-29): ohne startColumn markiert der Importer nach allem,
  // was die Doku hergibt, nur die startLine (ganze Zeile) - endLine waere
  // dann wirkungslos. Ob das stimmt, zeigt erst der Roundtrip gegen einen
  // echten Server (sca_sonar_reconcile.py zaehlt "endLine angekommen/
  // verloren"); bis dahin bleibt das Feld unveraendert.
  EndLn := F.SpanEnd;
  if AView.Readable and (EndLn > AView.Lines) then
    EndLn := AView.Lines;
  if EndLn > LineNo then
    Range.AddPair('endLine', TJSONNumber.Create(EndLn));
  Loc.AddPair('textRange', Range);
end;

function PathLeftAbsolute(const ARelPath: string): Boolean;
// True, wenn MakeRelative den Pfad NICHT relativieren konnte - die Datei
// liegt ausserhalb von --base-dir. Sonar verwirft solche Issues still als
// "unknown files"; der Fund ist dann weg, ohne dass irgendwo etwas steht.
// MakeRelative liefert Vorwaerts-Schraegstriche, ein absoluter Windows-Pfad
// beginnt also mit 'X:/' oder mit '//' (UNC).
begin
  Result := ((Length(ARelPath) >= 3) and (ARelPath[2] = ':')) or
            StartsStr('//', ARelPath)
            {$IFNDEF MSWINDOWS}
            // POSIX (Linux-CLI): jeder Pfad ab '/' ist absolut.
            or StartsStr('/', ARelPath)
            {$ENDIF}
            ;
end;

function TrueCaseRelPath(const ABaseFull, ARelPath: string;
  ACache: TDictionary<string, string>): string;
// Der relative Pfad in der Schreibweise, die auf der PLATTE steht.
//
// WARUM (Sonar-Roundtrip-Pruefung 2026-10-29): Sonar ordnet ein Issue
// seiner Datei per exaktem, gross-/kleinschreibungsTREUEM Vergleich des
// relativen Pfads zu - auch unter Windows. Der Scanner kennt die Datei so,
// wie sie im Verzeichnis steht; weicht der filePath nur in der Schreibweise
// ab, verwirft Sonar das Issue still als "unknown file". Genau das passiert
// bei Formdateien: die Engine bildet den DFM-Namen aus dem Unit-Namen
// (TStaticFiles.PairedFormFile, ChangeFileExt(.., '.dfm')), unter Windows
// findet TFile.Exists die 'ABOUT.DFM' auch als 'ABOUT.dfm'. Gemessen am
// Realwelt-Korpus: 960 DFM-Issues in 48 Dateien mit falscher Endung.
//
// Repariert wird hier am Export und nicht an der Quelle: eine andere
// Schreibweise im Fund aendert dessen Identitaet in SARIF, Baseline und
// A/B-Referenzen; der Sonar-Export dagegen braucht die Platten-Schreibweise
// zwingend und kann sie billig nachschlagen.
//
// ABaseFull: GetFullPath der Wurzel MIT abschliessendem Trenner. ARelPath
// mit '/' (Ausgabe von MakeRelative). Je Verzeichnisebene EIN FindFirst,
// zwischengespeichert in ACache - bei einem grossen Korpus sind das so
// viele Abfragen wie es verschiedene Ordner und Dateien mit Funden gibt.
// Was FindFirst nicht findet, bleibt wie es war.
var
  Parts  : TArray<string>;
  Dir    : string;
  Key    : string;
  Actual : string;
  SR     : TSearchRec;
  I      : Integer;
begin
  Parts := ARelPath.Split(['/']);
  Dir   := ABaseFull;
  for I := 0 to High(Parts) do
  begin
    Key := AnsiUpperCase(Dir + Parts[I]);
    if not ACache.TryGetValue(Key, Actual) then
    begin
      Actual := Parts[I];
      if (Actual <> '') and (Actual <> '.') and (Actual <> '..') and
         (FindFirst(Dir + Actual, faAnyFile, SR) = 0) then
      begin
        Actual := SR.Name;
        FindClose(SR);
      end;
      ACache.Add(Key, Actual);
    end;
    Parts[I] := Actual;
    Dir := Dir + Actual + PathDelim;
  end;
  Result := string.Join('/', Parts);
end;

{ ---- TSonarGenericWriter ---- }

procedure WStr(AStream: TStream; const S: string);
// Rohe UTF-8-Bytes in den Stream. Kein BOM, keine Praeambel.
var
  B : TBytes;
begin
  B := TEncoding.UTF8.GetBytes(S);
  if Length(B) > 0 then AStream.WriteBuffer(B[0], Length(B));
end;

procedure WObj(AStream: TStream; AObj: TJSONObject);
// Serialisiert EIN Element und gibt es sofort frei.
//
// NICHT Format(2) und NICHT ToJSON([]) (2026-08-05): Format ruft ToChars mit
// LEEREN Options (System.JSON.pas:1609), und ToChars escaped Unicode-Escapes
// nur, wenn EncodeBelow32 gesetzt ist (:2629). Ohne die Option gehen #0..#7,
// #$B und #$E..#$1F ROH in die Datei - RFC 8259 verlangt fuer
// U+0000..U+001F aber Escaping, und SonarQube bricht beim ERSTEN solchen
// Zeichen ab. Nicht das eine Issue faellt dann weg, sondern der GESAMTE
// Report.
//
// Belegt im Repo: ein Fund aus unserer eigenen Quelle trug als Meldung
// "edToken.PasswordChar = '<U+0000>'" (aus 'edToken.PasswordChar := #0;').
// Der Lexer loest Char-Literale in echte Zeichen auf (uLexer.pas:531),
// uHardcodedSecret uebernimmt den Wert unveraendert. Ein einziges #0
// irgendwo im Kundencode genuegt.
begin
  try
    WStr(AStream, AObj.ToJSON([TJSONAncestor.TJSONOutputOption.EncodeBelow32]));
  finally
    AObj.Free;
  end;
end;

function Weaker(A, B: TLeakSeverity): TLeakSeverity;
// Die schwaechere zweier Schweren. TLeakSeverity ist ABSTEIGEND nach
// Schwere deklariert (lsError = 0, lsWarning = 1, lsHint = 2): ein
// groesserer Ord-Wert heisst schwaecher.
begin
  if Ord(A) >= Ord(B) then
    Result := A
  else
    Result := B;
end;

function PolicySeverity(const F: TLeakFinding): TLeakSeverity;
// Die Schwere, die der Fund OHNE Nutzer-Eingriff traegt: die Aussage des
// Detektors (OriginalSeverity), gedeckelt nach seiner Konfidenz, wenn der
// Lauf die Evidenz-Politik angewandt hat. Massgeblich ist der Scan-Stempel
// LastScanEvidenceTiering, nicht der Live-Schalter - dieselbe Regel wie im
// SARIF-Export (TSARIFWriter.DefaultOptions).
begin
  Result := F.OriginalSeverity;
  if uSCAConsts.LastScanEvidenceTiering then
    Result := Weaker(Result, TEvidenceTiering.MaxSeverityFor(F.Confidence));
end;

function RuleSeverityOf(const F: TLeakFinding): TLeakSeverity;
// Was dieser Fund zur Schwere seiner REGEL beitraegt: PolicySeverity, und
// eine Nutzer-HOCHstufung zaehlt mit. poaSeverityError hat das letzte Wort
// gegen die Evidenz-Politik (s. Kopf von uEvidenceTiering); ein so
// hochgestufter Fund ist im Lauf wirklich ein Error, seine Regel darf ihn
// in Sonar nicht auf MEDIUM druecken. Eine HERABstufung zaehlt dagegen nicht:
// mit --sonar-keep-downgraded bleibt die Regel, wie sie ohne den Pfad waere.
begin
  Result := PolicySeverity(F);
  if F.SeverityWasOverridden and (Ord(F.Severity) < Ord(Result)) then
    Result := F.Severity;
end;

function IsDowngraded(const F: TLeakFinding): Boolean;
// True, wenn ein NUTZER die Severity dieses Fundes abgeschwaecht hat - per
// Pfad-Ueberschreibung ("generierter Code zaehlt nur als Hinweis",
// uPathOverrides). Massstab ist PolicySeverity: Detektor-Aussage, gedeckelt
// nach Konfidenz.
//
// DER KONFIDENZ-DECKEL IST KEINE HERABSTUFUNG (Nico-Entscheid 2026-10-29).
// Bis dahin war der Massstab die Katalog-Severity; die Evidenz-Politik
// deckelt aber jede Fehler-Regel mit Konfidenz medium auf Warning - deren
// Funde galten damit fast ALLE als herabgestuft und fehlten in Sonar: JVCL
// SCA001 51 von 53, SCA003 10 von 10, Realwelt-Korpus 726 Funde
// (Sonar-Roundtrip-Pruefung). Gedeckelte Funde gehen jetzt mit; ihre Regel
// traegt die gedeckelte Schwere als Impact (RunCappedMeta), damit Sonar
// sie nicht in voller Katalog-Schwere zeigt.
//
// Ebenso keine Herabstufung ist eine Schwere, die der DETEKTOR selbst
// niedriger als der Katalog vergibt (z. B. SCA001 "Free ausserhalb
// finally"): auch das ist keine Nutzer-Entscheidung. Deshalb ist die Basis
// OriginalSeverity und nicht die Katalog-Severity des Kinds - fuer einen
// Fund mit Katalog-Schwere und Standard-Konfidenz ist beides dasselbe.
//
// CUSTOM-REGELN brauchen damit keinen Sonderfall mehr: ihre
// OriginalSeverity IST die YAML-Severity. 'hint' ist keine Abschwaechung
// (bis 2026-10-29 fiel jede hint-Regel gegen den Platzhalter SCA023 =
// Warning still heraus, Mini-Roundtrip MINI001 6/0); eine Pfad-
// Ueberschreibung stuft auch sie herab und bleibt draussen.
//
// BEWUSST NUR DIESE EINE RICHTUNG: poaSeverityError stuft HOCH, und ein
// hochgestufter Fund gehoert selbstverstaendlich in den Report. Ein
// blosser Ungleichheitsvergleich haette ihn mitverschluckt.
//
// VORAUSSETZUNG: Post-Filter aendern Severity nur per OverrideSeverity
// (Vertrag in uMethodd12) - eine Direktzuweisung waere hier von einer
// Detektor-Aussage nicht zu unterscheiden.
begin
  Result := Ord(F.Severity) > Ord(PolicySeverity(F));
end;

function MaxImpactFor(S: TLeakSeverity): TSonarImpactSeverity;
// Staerkster Impact, den eine Schwere traegt: Error unbegrenzt (BLOCKER),
// Warning hoechstens MEDIUM, Hint hoechstens LOW - dieselbe Abbildung wie
// SeverityToSonarImpactSev.
begin
  case S of
    lsError   : Result := isBlocker;
    lsWarning : Result := isMedium;
  else
    Result := isLow;
  end;
end;

function CapImpacts(const AImpacts: TArray<TSonarImpact>;
  ACap: TSonarImpactSeverity): TArray<TSonarImpact>;
// Kopie, jede Severity hoechstens ACap. TSonarImpactSeverity steht wie
// TLeakSeverity absteigend (isBlocker = 0 ... isInfo = 4); INFO bleibt INFO.
var
  I : Integer;
begin
  Result := Copy(AImpacts);
  for I := 0 to High(Result) do
    if Ord(Result[I].Severity) < Ord(ACap) then
      Result[I].Severity := ACap;
end;

function RunCappedMeta(const M: TRuleMeta;
  AStrongest: TLeakSeverity): TRuleMeta;
// Regel-Metadaten, gedeckelt auf das, was der LAUF fuer diese Regel hergibt.
// AStrongest ist die staerkste Schwere ihrer Funde in diesem Export
// (RuleSeverityOf, gesammelt in EmitRules).
//
// Sonar kennt die Schwere nur je Regel. Mit den Katalog-Impacts erschiene
// SCA004 dort als SECURITY/BLOCKER, obwohl der Lauf seine Funde als Warning
// fuehrt. Liegt AStrongest unter der Katalog-Schwere, werden die Impacts
// deshalb darauf begrenzt (Warning -> hoechstens MEDIUM, Hint -> hoechstens
// LOW) und DefaultSeverity mitgezogen (sie speist den Fallback-Impact in
// BuildRuleObject). Ohne Deckel - Politik aus, oder mindestens ein Fund mit
// voller Schwere - bleibt der Katalog unveraendert. Angehoben wird nie.
//
// Je Lauf, nicht je Kind (Review 2026-10-31): bis dahin entschied die
// Standard-Konfidenz des Kinds (KindDefaultConfidence). Regeln mit Default
// fcHigh, deren Detektor unbewiesene Funde selbst absenkt (SCA202, SCA203,
// SCA205: Warning/fcMedium ohne Beleg; SCA097, SCA166: fcMedium), trugen
// dann die vollen Impacts, auch wenn der Lauf NUR solche Funde hatte.
// Massstab ist die Schwere, nicht die Konfidenz allein: eine Warning-Regel
// mit Katalog-HIGH (SCA008, SCA138, SCA162) bleibt unveraendert, die Politik
// senkt ihre Funde nicht unter die Katalog-Schwere.
//
// Je Regel, nicht je Fund: EIN voller Fund traegt die ganze Regel, auch eine
// medium-Regel (SCA001 proven-leak, SCA109, SCA121, SCA004 mit Beleg, alle
// fcHigh). Ihre unbewiesenen Funde zeigen dann in Sonar ebenfalls die volle
// Schwere - mehr als eine Schwere je Regel gibt das Format nicht her, und
// eigene Regel-IDs je Variante scheiden aus: ein Fund wechselte die Regel,
// Sonar zaehlte ihn als geschlossen und neu (s. BuildIssueObject). Der Preis:
// die Schwere der Regel kann zwischen zwei Laeufen wechseln, wenn der letzte
// volle Fund verschwindet oder der erste dazukommt. Die Issue-Historie
// bleibt, die Regel-ID ist dieselbe.
var
  Capped : TLeakSeverity;
begin
  Result := M;
  if not uSCAConsts.LastScanEvidenceTiering then Exit;
  Capped := Weaker(M.DefaultSeverity, AStrongest);
  if Capped = M.DefaultSeverity then Exit;
  Result.DefaultSeverity := Capped;
  Result.Impacts := CapImpacts(M.Impacts, MaxImpactFor(Capped));
end;

function CustomRuleMeta(const M: TRuleMeta; const F: TLeakFinding;
  const ARuleID: string; AStrongest: TLeakSeverity): TRuleMeta;
// Regel-Metadaten fuer eine Custom-Regel (fkCustomRule, eigene Regel-ID).
//
// Der Katalog kennt fuer ALLE Custom-Regeln nur EINEN Platzhalter (SCA023,
// "User-defined custom rule", MAINTAINABILITY/MEDIUM). Ohne Anpassung
// hiessen in Sonar alle Custom-Regeln gleich, und eine als 'error'
// deklarierte Regel kaeme dort als MEDIUM an. Name und Impact-Severity
// kommen deshalb aus dem Fund: die Regel-ID und die in der YAML deklarierte
// Severity (error -> HIGH, warning -> MEDIUM, hint -> LOW, wie der
// Fallback SeverityToSonarImpactSev). Die Software-Qualitaet bleibt die
// des Platzhalters - die YAML hat dafuer kein ausgewertetes Feld.
//
// Massgeblich ist der ERSTE Fund der Regel (EmitRules dedupliziert nach
// Regel-ID), und zwar seine OriginalSeverity: die ist bei allen Funden
// einer Regel die YAML-Severity. F.Severity dagegen kann eine Pfad-
// Ueberschreibung verschoben haben - stuende der erste Fund in so einer
// Datei, bekaeme sonst die GANZE Regel deren Schwere (Review 2026-10-29).
// Gedeckelt wie jede Regel auf AStrongest (s. RunCappedMeta); Custom-Funde
// tragen heute fcHigh (KindDefaultConfidence), der Deckel greift also nicht.
// Eine Pfad-Hochstufung in AStrongest hebt die Regel nicht ueber die YAML.
var
  Imp : TSonarImpact;
  Sev : TLeakSeverity;
begin
  Result := M;
  Result.Name := Format('%s %s', [M.Name, ARuleID]);
  if Length(M.Impacts) > 0 then
    Imp.SoftwareQuality := M.Impacts[0].SoftwareQuality
  else
    Imp.SoftwareQuality := sqMaintainability;
  Sev := F.OriginalSeverity;
  if uSCAConsts.LastScanEvidenceTiering then
    Sev := Weaker(Sev, AStrongest);
  case Sev of
    lsError   : Imp.Severity := isHigh;
    lsWarning : Imp.Severity := isMedium;
  else
    Imp.Severity := isLow;
  end;
  Result.DefaultSeverity := Sev;
  Result.Impacts := [Imp];
end;

// noinspection BooleanParam
// Zwei Methoden mit sprechenden Namen waeren hier keine Verbesserung: der
// Wert wird nur DURCHGEREICHT (WriteFile -> EmitReport -> EmitRules) und
// entscheidet an genau einer Stelle eine Zeile. Ein Methodenpaar muesste
// durch dieselben drei Ebenen dupliziert werden.
procedure EmitRules(AStream: TStream;
  const AFindings: TObjectList<TLeakFinding>; AKeepDowngraded: Boolean);
// rules[] in der Reihenfolge des ersten Auftretens - genau die Reihenfolge,
// die der fruehere DOM-Aufbau erzeugte, weil der die Regeln waehrend der
// Issue-Schleife einsammelte.
//
// Zwei Schritte: rules[] steht im Stream VOR issues[], die Schwere einer
// Regel haengt aber an ALLEN ihren Funden im Lauf (RunCappedMeta). Der erste
// Schritt laeuft ueber die Funde und merkt sich je Regel den ersten Fund und
// die staerkste Schwere, der zweite schreibt je Regel ein Objekt. Das bleibt
// EIN Durchlauf ueber die Funde wie bisher.
var
  Strongest : TDictionary<string, TLeakSeverity>;
  Firsts    : TList<TLeakFinding>;
  F         : TLeakFinding;
  Meta      : TRuleMeta;
  RuleID    : string;
  Sev       : TLeakSeverity;
  Known     : TLeakSeverity;
  First     : Boolean;
begin
  // Lokaler nil-Guard, obwohl EmitReport schon einen hat: die Zusage
  // "eine nil-Liste ist ein leerer Report, keine AV" soll hier gelten
  // und nicht an genau einem Aufrufer haengen (Chargen-Review 08.09.).
  if not Assigned(AFindings) then Exit;
  First     := True;
  Firsts    := nil;
  Strongest := TDictionary<string, TLeakSeverity>.Create;
  try
    Firsts := TList<TLeakFinding>.Create;
    for F in AFindings do
    begin
      if F.Kind = fkFileReadError then Continue;
      // KANONISCH: SonarQube braucht stabile Regeltexte (MQR-Abgleich).
      Meta := TRuleCatalog.GetRuleCanonical(F.Kind);
      // Herabgestufte Funde bleiben draussen - Begruendung an IsDowngraded
      // und im Kopf der Unit. Auch hier, nicht nur bei den Issues: eine
      // Regel ohne Fund waere ein toter Eintrag im rules-Array.
      if not AKeepDowngraded and IsDowngraded(F) then Continue;
      RuleID := EffectiveRuleID(F, Meta);
      if RuleID = '' then Continue;
      Sev := RuleSeverityOf(F);
      if not Strongest.TryGetValue(RuleID, Known) then
      begin
        Firsts.Add(F);
        Strongest.Add(RuleID, Sev);
      end
      else if Ord(Sev) < Ord(Known) then
        Strongest[RuleID] := Sev;
    end;
    for F in Firsts do
    begin
      Meta   := TRuleCatalog.GetRuleCanonical(F.Kind);
      RuleID := EffectiveRuleID(F, Meta);
      if not First then WStr(AStream, ',');
      First := False;
      // Custom-Regel: Name und Impact aus der YAML-Regel statt aus dem
      // gemeinsamen Katalog-Platzhalter (s. CustomRuleMeta); jede andere
      // Regel mit der Schwere, die ihre Funde im Lauf tragen
      // (s. RunCappedMeta).
      if F.Kind = fkCustomRule then
        Meta := CustomRuleMeta(Meta, F, RuleID, Strongest[RuleID])
      else
        Meta := RunCappedMeta(Meta, Strongest[RuleID]);
      // Dieselbe ID, die oben schon der Dedup-Schluessel war und die
      // EmitIssues fuer issue.ruleId bekommt - EINE Quelle, sonst
      // koppelt Sonar die beiden Eintraege nicht.
      WObj(AStream, BuildRuleObject(Meta, RuleID));
    end;
  finally
    Firsts.Free;
    Strongest.Free;
  end;
end;

// noinspection BooleanParam
// Durchgereichter Schalter, gleiche Begruendung wie an EmitRules.
function EmitIssues(AStream: TStream;
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir: string; AKeepDowngraded: Boolean): Integer;
// issues[]. Liefert die Anzahl der Pfade, die ausserhalb von ABaseDir lagen
// und deshalb absolut blieben.
var
  F         : TLeakFinding;
  Meta      : TRuleMeta;
  First     : Boolean;
  BaseFull  : string;
  CaseCache : TDictionary<string, string>;
  Files     : TDictionary<string, TSonarFileEntry>;
  Entry     : TSonarFileEntry;
begin
  Result := 0;
  First  := True;
  // s. EmitRules - der Guard steht auch hier lokal, damit die Zusage
  // nicht am Aufrufer haengt.
  if not Assigned(AFindings) then Exit;
  // Ohne Wurzel gibt es keinen relativen Pfad, dessen Schreibweise man
  // nachschlagen koennte (MakeRelative reicht den Pfad dann durch).
  if ABaseDir <> '' then
    BaseFull := IncludeTrailingPathDelimiter(TPath.GetFullPath(ABaseDir))
  else
    BaseFull := '';
  Files     := nil;
  CaseCache := TDictionary<string, string>.Create;
  try
    // Je Datei EINMAL Pfad, Schreibweise und Zeilenzahl (TSonarFileEntry).
    Files := TDictionary<string, TSonarFileEntry>.Create;
    for F in AFindings do
    begin
      if F.Kind = fkFileReadError then Continue;
      Meta    := TRuleCatalog.GetRuleCanonical(F.Kind);  // kanonisch, s.o.
      // s. EmitRules - beide Schleifen muessen dieselbe Menge sehen, sonst
      // zeigt der Report Regeln ohne Funde oder Funde ohne Regel (letzteres
      // lehnt der Validator ab: checkRuleExistsInReport).
      if not AKeepDowngraded and IsDowngraded(F) then Continue;
      // Die DRITTE Bedingung aus EmitRules, die hier bis 08.09. fehlte: dort
      // faellt ein Fund ohne Regel-ID raus, hier nicht - das Ergebnis waere
      // ein Issue ohne zugehoerige Regel, und genau das lehnt der Validator
      // ab (checkRuleExistsInReport). Nicht ein Fund fehlt dann, sondern der
      // ganze Report wird verworfen.
      //
      // HEUTE IST DER ZWEIG EIN NO-OP, und das ist so gemessen: die
      // Fallback-Metadaten bauen die ID aus dem Ordinalwert des Kinds
      // (Format('SCA%.3d', [Ord(K) + 1]) in TRuleCatalog.MakeFallbackMeta),
      // sie kann also nicht leer werden. Er steht hier, weil die Zusage
      // "beide Schleifen sehen dieselbe Menge" sonst nur im Kommentar
      // darueber steht und nicht im Code - und weil der Preis eines
      // Irrtums der komplette Report ist.
      if EffectiveRuleID(F, Meta) = '' then Continue;
      if not Files.TryGetValue(F.FileName, Entry) then
      begin
        Entry.RelPath := MakeRelative(F.FileName, ABaseDir);
        Entry.Outside := PathLeftAbsolute(Entry.RelPath);
        if (not Entry.Outside) and (BaseFull <> '') then
          Entry.RelPath := TrueCaseRelPath(BaseFull, Entry.RelPath, CaseCache);
        Entry.View := ReadSonarFileView(F.FileName);
        Files.Add(F.FileName, Entry);
      end;
      // Gezaehlt wird je ISSUE, nicht je Datei - der Rueckgabewert war
      // schon immer "Anzahl der Issues ausserhalb der Wurzel".
      if Entry.Outside then Inc(Result);
      if not First then WStr(AStream, ',');
      First := False;
      WObj(AStream, BuildIssueObject(F, Entry.RelPath, Meta, Entry.View));
    end;
  finally
    Files.Free;
    CaseCache.Free;
  end;
end;

procedure EmitReport(AStream: TStream;
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir: string; AKeepDowngraded: Boolean;
  out AOutsideBase: Integer);
// Schreibt den kompletten Report direkt in AStream, ohne ihn vorher als
// Ganzes im Speicher zu halten.
//
// WARUM elementweise und nicht als eigener Emitter: die Escaping-Regeln der
// RTL sind nicht nachbaubar - TJSONObject escaped unter anderem den
// Schraegstrich (im Referenz-Report von 2026-08-09 nachgewiesen). Ein
// handgeschriebener Serialisierer haette gueltiges, aber ANDERES JSON
// erzeugt, und jeder Byte-Vergleich gegen aeltere Reports waere wertlos
// geworden. Deshalb serialisiert weiterhin TJSONObject jedes einzelne
// Element - im Speicher liegt nur noch EIN Issue statt aller. Das Geruest
// ist trivial und byte-identisch zum frueheren Root.ToJSON.
//
// Zwei Durchlaeufe ueber die Findings: der erste schreibt die Regeln, der
// zweite die Issues. Der Preis ist ein Enum-Vergleich und ein
// Katalog-Lookup pro Fund - gemessen an einem kompletten zweiten Abbild im
// Speicher ist das nichts.
//
// NIL-LISTE: liefert einen leeren, aber GUELTIGEN Report. Der Guard steht
// hier statt in den beiden Emittern, damit sie ihn garantiert gleich
// sehen - das ist dieselbe Zusage wie oben. Alle Geschwister im Modul
// pruefen auf nil (uExportSARIF, die ganze uExport-Familie); der Sonar-
// Writer tat es als einziger nicht und lief in eine AV, wo die anderen
// einen leeren Report schreiben (Modul-Codereview 08.09.).
begin
  AOutsideBase := 0;
  WStr(AStream, '{"rules":[');
  if Assigned(AFindings) then
    EmitRules(AStream, AFindings, AKeepDowngraded);
  WStr(AStream, '],"issues":[');
  if Assigned(AFindings) then
    AOutsideBase := EmitIssues(AStream, AFindings, ABaseDir,
                               AKeepDowngraded);
  WStr(AStream, ']}');
end;

class function TSonarGenericWriter.ToJsonString(
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir: string; AKeepDowngraded: Boolean): string;
// String-Variante fuer Tests und GUI-Pfade. Hier liegt der Report
// naturgemaess komplett im Speicher - das ist der Sinn eines Strings.
// Entscheidend ist, dass beide Wege DENSELBEN Emitter benutzen: sonst
// pruefen die Tests eine Ausgabe, die so nie in einer Datei landet.
var
  SS      : TStringStream;
  Dummy   : Integer;
begin
  SS := TStringStream.Create('', TEncoding.UTF8);
  try
    EmitReport(SS, AFindings, ABaseDir, AKeepDowngraded, Dummy);
    Result := SS.DataString;
  finally
    SS.Free;
  end;
end;

class function TSonarGenericWriter.WriteFile(const AFileName: string;
  const AFindings: TObjectList<TLeakFinding>;
  const ABaseDir: string; AKeepDowngraded: Boolean): Integer;
// Liefert die Anzahl der Issues, deren Pfad NICHT relativiert werden konnte.
var
  FS  : TFileStream;
  Dir : string;
begin
  // Zielverzeichnis bei Bedarf anlegen - dieselbe Asymmetrie, ueber die der
  // SARIF-Pfad gestolpert ist: --sonar-export in einen frischen build/-Ordner
  // brach sonst hart ab.
  Dir := ExtractFilePath(AFileName);
  if (Dir <> '') and not TDirectory.Exists(Dir) then
    ForceDirectories(Dir);

  // Direkt in den Stream statt ueber ToJsonString: der Report entsteht damit
  // elementweise. Vorher lag er zweimal komplett im Speicher (einmal als
  // TJSONObject-Baum, einmal als String) - bei einem grossen Korpus ist das
  // genau die Klasse Problem, an der der 32-Bit-Build bei 2 GB abbricht.
  //
  // KEIN BOM (2026-08-08): RFC 8259 par.8.1 verbietet die Praeambel fuer
  // JSON-Austausch. SonarQube verzeiht sie, jedes jq/Node-Skript in der
  // Kette nicht. Wir schreiben rohe UTF-8-Bytes, also entsteht gar keine.
  //
  // ATOMAR seit der C-Charge 2026-09-19 (Muster SARIF-Writer): erst
  // .sca-tmp, Commit tauscht - ein Abbruch laesst nie einen halben
  // Report unter dem Zielnamen.
  FS := TReportFileWriter.BeginAtomic(AFileName);
  try
    EmitReport(FS, AFindings, ABaseDir, AKeepDowngraded, Result);
  except
    TReportFileWriter.RollbackAtomic(FS, AFileName);
    raise;
  end;
  TReportFileWriter.CommitAtomic(FS, AFileName);
end;

end.
