unit uTestCustomRuleDetector;

// Tests fuer TCustomRuleDetector. Strategie: Rules direkt via AddRule
// registrieren, Source-String an AnalyzeFile geben, Findings pruefen.
// Spart YAML-Parser-Roundtrip in den meisten Tests (separat in
// uTestYamlSubsetParser abgedeckt).
//
// SCAN-LOG (2026-11-15): PipelineWithRepoIni_RulesSurviveConfig faehrt die
// Facade im INI-Modus - der Lauf schreibt und kappt
// %APPDATA%\StaticCodeAnalyser\StaticCodeAnalyser_scan.log und liest die
// analyser.ini daneben (TRepoSettings.Load legt sie an bzw. ergaenzt
// fehlende Abschnitte). Setup lenkt APPDATA des Prozesses je Test in ein
// eigenes Temp-Verzeichnis um, TearDown stellt sie wieder her - wie
// uTestStaticFiles. Der Test laeuft damit gegen die Vorlage der analyser.ini
// statt gegen die des Entwicklers (Profil default, Schwelle hint - dieselben
// Werte, mit denen er bisher gruen war).

interface

uses
  DUnitX.TestFramework,
  Winapi.Windows,   // SetEnvironmentVariable (APPDATA-Umleitung) - VOR
                    // System.SysUtils, damit dessen gleichnamige Routinen
                    // (GetEnvironmentVariable u. a.) gewinnen
  System.SysUtils, System.IOUtils, System.Classes,
  System.RegularExpressions, System.Generics.Collections,
  uMethodd12, uSCAConsts, uCustomRuleDetector, uEngineApi;

type
  [TestFixture]
  TTestCustomRuleDetector = class
  strict private
    // APPDATA-Umleitung (s. Unit-Kopf): Ziel, alter Wert, und ob Setup sie
    // gesetzt hat - nur dann stellt TearDown zurueck.
    FAppDataDir : string;
    FAppDataAlt : string;
    FAppDataSet : Boolean;
    function MakeRule(const ID: string; const Pattern: string;
      PatternType: TPatternType = ptSubstring;
      Severity: TLeakSeverity = lsWarning): TCustomRule;
    function CountByRule(Findings: TObjectList<TLeakFinding>;
      const RuleID: string): Integer;
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;

    [Test] procedure SubstringPattern_Matches;
    [Test] procedure SubstringPattern_NoMatch;
    [Test] procedure WordPattern_OnlyMatchesFullWord;
    // Posten 233: der ptWord-Regex liegt seit AddRule vorkompiliert
    [Test] procedure WordPattern_RegexMetacharIsEscaped;
    [Test] procedure WordPattern_AddRuleAndYaml_SameHits;
    [Test] procedure RegexPattern_Matches;
    [Test] procedure InvalidRegex_ThrowsAtLoad;
    // Posten 234: ein gescheiterter Load laesst nichts Halbes stehen
    [Test] procedure InvalidRegex_LeavesNoPartialRuleSet;
    [Test] procedure ValidYaml_PublishesAllRules;
    [Test] procedure FindingHasRuleIdAndKindCustomRule;
    [Test] procedure FindingHasCorrectLineNumber;
    [Test] procedure FileExclude_SkipsExcludedFiles;
    // Voll-Review 2026-09-12 (Major 53): Windows-Pfade sind case-insensitiv
    [Test] procedure FileExclude_MatchesCaseInsensitive;
    [Test] procedure FileInclude_OnlyScansIncludedFiles;
    [Test] procedure NoRules_NoFindings;
    [Test] procedure FullYamlRoundtrip_ViaTempFile;
    // End-to-End ueber die Facade: die uebrigen Tests rufen den Detektor
    // DIREKT auf und konnten deshalb nie bemerken, dass der
    // Konfigurationsschritt die geladenen Regeln wieder loescht.
    [Test] procedure PipelineWithRepoIni_RulesSurviveConfig;
    // Voll-Review 2026-09-12 (Testluecke 106): target wird NICHT
    // ausgewertet - dokumentierende Pin
    [Test] procedure TargetComment_IsNotEvaluated_KnownLimit;
    // fix-hint (2026-11-03): bis dahin geparst und verworfen - jetzt
    // reist er als CustomFixHint am Fund (Anzeige: uFixHint).
    [Test] procedure FixHint_FromYaml_TravelsOnFinding;
    [Test] procedure FixHint_SurroundingWhitespaceIsTrimmed;
    // Rot ohne Fix: Trim liess die inneren Umbrueche stehen.
    [Test] procedure FixHint_InnerLineBreaksBecomeOneSpace;
  end;

implementation

const
  // Die Variable, aus der ScaConfigDir die Ablage des Scan-Logs und der
  // analyser.ini bildet.
  APPDATA_VAR = 'APPDATA';

{ ---- Helpers ---- }

procedure TTestCustomRuleDetector.Setup;
begin
  TCustomRuleDetector.ClearRules;
  // Scan-Log und analyser.ini umlenken (s. Unit-Kopf).
  FAppDataDir := TPath.Combine(TPath.GetTempPath, 'sca_customrule_appdata_' +
    TGuid.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(FAppDataDir);
  FAppDataAlt := GetEnvironmentVariable(APPDATA_VAR);
  FAppDataSet := SetEnvironmentVariable(APPDATA_VAR, PChar(FAppDataDir));
end;

procedure TTestCustomRuleDetector.TearDown;
begin
  TCustomRuleDetector.ClearRules;
  if FAppDataSet then
  begin
    if FAppDataAlt <> '' then
      SetEnvironmentVariable(APPDATA_VAR, PChar(FAppDataAlt))
    else
      SetEnvironmentVariable(APPDATA_VAR, nil);
    FAppDataSet := False;
  end;
  try
    if (FAppDataDir <> '') and TDirectory.Exists(FAppDataDir) then
      TDirectory.Delete(FAppDataDir, True);
  except
    // Aufraeumen ist Komfort - ein gesperrtes Log darf den Test nicht
    // rot machen.
  end;
end;

function TTestCustomRuleDetector.MakeRule(const ID, Pattern: string;
  PatternType: TPatternType; Severity: TLeakSeverity): TCustomRule;
begin
  Result := Default(TCustomRule);
  Result.ID          := ID;
  Result.Name        := ID + '-name';
  Result.Description := ID + '-desc';
  Result.Severity    := Severity;
  Result.Pattern     := Pattern;
  Result.PatternType := PatternType;
  Result.Target      := rtAny;
  Result.Message     := ID + '-msg';
  if PatternType = ptRegex then
    Result.PatternRegex := TRegEx.Create(Pattern, [roCompiled]);
end;

function TTestCustomRuleDetector.CountByRule(
  Findings: TObjectList<TLeakFinding>; const RuleID: string): Integer;
var F: TLeakFinding;
begin
  Result := 0;
  for F in Findings do
    if F.RuleID = RuleID then Inc(Result);
end;

{ ---- Tests ---- }

procedure TTestCustomRuleDetector.SubstringPattern_Matches;
var
  Findings : TObjectList<TLeakFinding>;
begin
  TCustomRuleDetector.AddRule(MakeRule('R001', 'TADOQuery'));
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('test.pas',
      'unit Foo;'#10'  q := TADOQuery.Create;'#10, Findings);
    Assert.AreEqual<Integer>(1, CountByRule(Findings, 'R001'));
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.SubstringPattern_NoMatch;
var
  Findings : TObjectList<TLeakFinding>;
begin
  TCustomRuleDetector.AddRule(MakeRule('R001', 'TADOQuery'));
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('test.pas',
      'unit Foo;'#10'  q := TFDQuery.Create;'#10, Findings);
    Assert.AreEqual<Integer>(0, CountByRule(Findings, 'R001'));
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.WordPattern_OnlyMatchesFullWord;
// Word-Pattern darf NICHT in 'Sleeper' / 'OverSleep' triggern.
var
  Findings : TObjectList<TLeakFinding>;
begin
  TCustomRuleDetector.AddRule(MakeRule('R002', 'Sleep', ptWord));
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('test.pas',
      'var Sleeper: TFoo;'#10'  Sleep(100);'#10'OverSleep := True;'#10,
      Findings);
    Assert.AreEqual<Integer>(1, CountByRule(Findings, 'R002'),
      'Nur das echte Sleep( als Wort - Sleeper / OverSleep nicht');
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.RegexPattern_Matches;
var
  Findings : TObjectList<TLeakFinding>;
begin
  TCustomRuleDetector.AddRule(MakeRule('R003', '\bDeprecated\w+\b', ptRegex));
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('test.pas',
      'DeprecatedFoo := 1;'#10'DeprecatedBar := 2;'#10'Other := 3;'#10,
      Findings);
    Assert.AreEqual<Integer>(2, CountByRule(Findings, 'R003'));
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.InvalidRegex_ThrowsAtLoad;
// Kaputter Regex muss schon beim YAML-Load auffallen, nicht erst zur
// AnalyzeFile-Zeit (sonst kommt der Fehler pro Datei).
const SRC =
  'rules:'#10+
  '  - id: R001'#10+
  '    pattern: "[unbalanced"'#10+
  '    pattern-type: regex'#10;
var
  TempFile : string;
begin
  TempFile := TPath.GetTempFileName;
  try
    TFile.WriteAllText(TempFile, SRC, TEncoding.UTF8);
    Assert.WillRaise(
      procedure begin TCustomRuleDetector.LoadFromYaml(TempFile) end,
      Exception,
      'Invalid regex muss beim Load eine Exception werfen');
  finally
    TFile.Delete(TempFile);
  end;
end;

procedure TTestCustomRuleDetector.FindingHasRuleIdAndKindCustomRule;
var
  Findings : TObjectList<TLeakFinding>;
  F        : TLeakFinding;
begin
  TCustomRuleDetector.AddRule(MakeRule('PROJ001', 'Foo'));
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('test.pas', 'x := Foo;'#10, Findings);
    Assert.AreEqual<Integer>(1, Findings.Count);
    F := Findings[0];
    Assert.AreEqual('PROJ001',     F.RuleID);
    Assert.AreEqual<TFindingKind>(fkCustomRule, F.Kind);
    Assert.AreEqual('PROJ001-msg', F.MissingVar);
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.FindingHasCorrectLineNumber;
var
  Findings : TObjectList<TLeakFinding>;
begin
  TCustomRuleDetector.AddRule(MakeRule('R001', 'XYZ'));
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('test.pas',
      'line1'#10+
      'line2 XYZ here'#10+
      'line3'#10+
      'line4 XYZ again'#10,
      Findings);
    Assert.AreEqual<Integer>(2, Findings.Count);
    Assert.AreEqual('2', Findings[0].LineNumber);
    Assert.AreEqual('4', Findings[1].LineNumber);
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.FileExclude_SkipsExcludedFiles;
var
  Rule     : TCustomRule;
  Findings : TObjectList<TLeakFinding>;
begin
  Rule := MakeRule('R001', 'XYZ');
  Rule.FileExclude := ['**/*Test*.pas'];
  TCustomRuleDetector.AddRule(Rule);
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    // Datei matcht Exclude -> kein Finding
    TCustomRuleDetector.AnalyzeFile('src/uMyTest.pas',
      'XYZ here'#10, Findings);
    Assert.AreEqual<Integer>(0, Findings.Count,
      'Excluded Datei darf KEIN Finding produzieren');
    // Andere Datei matcht nicht Exclude -> Finding kommt
    TCustomRuleDetector.AnalyzeFile('src/Production.pas',
      'XYZ here'#10, Findings);
    Assert.AreEqual<Integer>(1, Findings.Count);
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.FileExclude_MatchesCaseInsensitive;
// Voll-Review 2026-09-12 (Major 53): der Glob-Match lief case-sensitiv
// gegen Windows-Pfade - ein klein geschriebenes Exclude-Glob griff
// gegen gemischt-gecaste Dateinamen nicht, die Regel lief still ins
// Leere.
var
  Rule     : TCustomRule;
  Findings : TObjectList<TLeakFinding>;
begin
  Rule := MakeRule('R001', 'XYZ');
  Rule.FileExclude := ['**/*test*.pas'];   // klein geschrieben
  TCustomRuleDetector.AddRule(Rule);
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    // Gemischt-gecaste Datei matcht das kleine Glob case-insensitiv.
    TCustomRuleDetector.AnalyzeFile('Src/uMyTEST.pas',
      'XYZ here'#10, Findings);
    Assert.AreEqual<Integer>(0, Findings.Count,
      'Exclude muss case-insensitiv greifen (Windows-Pfade)');
    // Gegenrichtung: Nicht-Test-Datei liefert weiter.
    TCustomRuleDetector.AnalyzeFile('Src/Production.pas',
      'XYZ here'#10, Findings);
    Assert.AreEqual<Integer>(1, Findings.Count);
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.FileInclude_OnlyScansIncludedFiles;
var
  Rule     : TCustomRule;
  Findings : TObjectList<TLeakFinding>;
begin
  Rule := MakeRule('R001', 'XYZ');
  Rule.FileInclude := ['src/production/**/*.pas'];
  TCustomRuleDetector.AddRule(Rule);
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    // Inkludiert: matcht
    TCustomRuleDetector.AnalyzeFile('src/production/foo.pas',
      'XYZ here'#10, Findings);
    Assert.AreEqual<Integer>(1, Findings.Count);
    // Nicht inkludiert: skip
    TCustomRuleDetector.AnalyzeFile('src/test/bar.pas',
      'XYZ here'#10, Findings);
    Assert.AreEqual<Integer>(1, Findings.Count,
      'Datei ausserhalb der Include-Globs muss ignoriert werden');
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.NoRules_NoFindings;
var
  Findings : TObjectList<TLeakFinding>;
begin
  // Keine Rules registriert -> AnalyzeFile darf nichts melden.
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('test.pas',
      'voller Pascal-Code'#10, Findings);
    Assert.AreEqual<Integer>(0, Findings.Count);
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.FullYamlRoundtrip_ViaTempFile;
// Vollstaendiger Roundtrip: YAML schreiben, parsen, Rule anwenden.
const SRC =
  'rules:'#10+
  '  - id: PROJ001'#10+
  '    name: "kein TADOQuery"'#10+
  '    severity: error'#10+
  '    pattern: "TADOQuery"'#10+
  '    pattern-type: substring'#10+
  '    message: "Use TFDQuery"'#10;
var
  TempFile : string;
  Findings : TObjectList<TLeakFinding>;
  F        : TLeakFinding;
begin
  TempFile := TPath.GetTempFileName;
  try
    TFile.WriteAllText(TempFile, SRC, TEncoding.UTF8);
    TCustomRuleDetector.LoadFromYaml(TempFile);
    Assert.AreEqual<Integer>(1, TCustomRuleDetector.RuleCount);

    Findings := TObjectList<TLeakFinding>.Create(True);
    try
      TCustomRuleDetector.AnalyzeFile('foo.pas',
        'q := TADOQuery.Create;'#10, Findings);
      Assert.AreEqual<Integer>(1, Findings.Count);
      F := Findings[0];
      Assert.AreEqual('PROJ001',    F.RuleID);
      Assert.AreEqual<TLeakSeverity>(lsError, F.Severity);
      Assert.AreEqual('Use TFDQuery', F.MissingVar);
    finally Findings.Free; end;
  finally
    TFile.Delete(TempFile);
  end;
end;

function RunFacadeAndCountRule(const APasFile, AYamlFile, AConfigRoot,
  ARuleID: string): Integer;
// Faehrt einen Single-File-Scan ueber die Facade mit ApplyRepoIni=True und
// explizitem CustomRulesPath - genau die Konstellation des CLI - und
// zaehlt die Funde der angegebenen Regel.
var
  Req : TScanRequest;
  Ses : TAnalysisSession;
  Res : TScanResult;
  i   : Integer;
begin
  Result := 0;
  Req := TScanRequest.Init;
  Req.Scope           := ssSingleFile;
  Req.Path            := APasFile;
  Req.CustomRulesPath := AYamlFile;
  Req.ApplyRepoIni    := True;      // der Zustand, in dem die Regeln starben
  Req.ConfigRoot      := AConfigRoot;
  Ses := TAnalysisSession.Create;
  try
    Res := Ses.Run(Req);
  finally
    Ses.Free;
  end;
  try
    for i := 0 to Res.FindingCount - 1 do
    begin
      if Res.Findings[i].RuleID = ARuleID then
      begin
        Inc(Result);
      end;
    end;
  finally
    Res.Free;
  end;
end;

procedure TTestCustomRuleDetector.PipelineWithRepoIni_RulesSurviveConfig;
// Regressionsnetz fuer den CLI-Weg (Audit 2026-08-08): der Lauf meldete
// "Loaded N custom rule(s)" und erzeugte NULL Funde. Ursache war nicht
// der Detektor, sondern die Reihenfolge - der CLI lud die YAML vorab,
// liess Req.CustomRulesPath aber leer, und ApplyConfig ->
// ApplyDetectorThresholds rief ClearRules, weil in der analyser.ini kein
// [Detectors] CustomRulesFile stand (uRepoSettings:1608).
//
// Genau diese Kombination wird hier gefahren: ApplyRepoIni=True UND ein
// expliziter CustomRulesPath. Alle anderen Tests dieser Unit rufen den
// Detektor direkt und haetten den Defekt nie gesehen.
const
  RULE_YAML =
    'rules:'#10 +
    '  - id: PROJ777'#10 +
    '    name: "kein Zebra"'#10 +
    '    severity: error'#10 +
    '    pattern: "Zebra"'#10 +
    '    pattern-type: substring'#10 +
    '    message: "Zebra ist verboten"'#10;
  PAS_SRC =
    'unit uZebra;'#13#10 +
    'interface'#13#10 +
    'implementation'#13#10 +
    'procedure P;'#13#10 +
    'begin'#13#10 +
    '  Writeln(''Zebra'');'#13#10 +
    'end;'#13#10 +
    'end.';
var
  Dir    : string;
  YamlFn : string;
  PasFn  : string;
  Hits   : Integer;
begin
  Dir := TPath.Combine(TPath.GetTempPath,
    'sca_cr_' + TGuid.NewGuid.ToString);
  TDirectory.CreateDirectory(Dir);
  try
    YamlFn := TPath.Combine(Dir, 'rules.yml');
    PasFn  := TPath.Combine(Dir, 'uZebra.pas');
    TFile.WriteAllText(YamlFn, RULE_YAML, TEncoding.UTF8);
    TFile.WriteAllText(PasFn,  PAS_SRC,   TEncoding.UTF8);
    Hits := RunFacadeAndCountRule(PasFn, YamlFn, Dir, 'PROJ777');
    Assert.IsTrue(Hits >= 1,
      'Custom-Rule muss den Konfigurationsschritt ueberleben und feuern');
  finally
    TCustomRuleDetector.ClearRules;
    if TDirectory.Exists(Dir) then
    begin
      TDirectory.Delete(Dir, True);
    end;
  end;
end;

procedure TTestCustomRuleDetector.TargetComment_IsNotEvaluated_KnownLimit;
// Testluecke 106 (Voll-Review 2026-09-12): der Unit-Kopf sagt
// ausdruecklich 'das Regelfeld target wird geparst und NICHT
// ausgewertet' - festgehalten war das nirgends. Dieser Test
// DOKUMENTIERT die Grenze: eine Regel mit Target rtComment trifft
// trotzdem im CODE.
//
// Er haelt eine LUECKE fest, keinen Wunschzustand. Wird
// Target-Filtering nachgeruestet, wird er rot und muss bewusst auf 0
// umgestellt werden - genau das soll er leisten, damit die Aenderung
// nicht unbemerkt an der Doku vorbeilaeuft.
var
  Rule     : TCustomRule;
  Findings : TObjectList<TLeakFinding>;
begin
  TCustomRuleDetector.ClearRules;
  // Bewusst NICHT das sonst uebliche 'TADOQuery': es steht in dieser
  // Datei schon zweimal, ein drittes Vorkommen loeste SCA015 aus.
  Rule := MakeRule('R900', 'TIdHTTP');
  Rule.Target := rtComment;   // laut Doku wirkungslos
  TCustomRuleDetector.AddRule(Rule);
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('probe.pas',
      'unit Foo;'#10'  h := TIdHTTP.Create;'#10, Findings);
    Assert.AreEqual<Integer>(1, CountByRule(Findings, 'R900'),
      'BEKANNTE GRENZE: target wird geparst, aber nicht ausgewertet');
  finally
    Findings.Free;
    TCustomRuleDetector.ClearRules;
  end;
end;

{ --- Posten 233: Vorkompilierung des Wort-Regex ------------------- }
//
// Der ptWord-Zweig baute sich seinen Regex bis zum Voll-Review in
// MatchPattern - also JE DATEI neu. Die Vorkompilierung sitzt jetzt in
// AddRule, dem einzigen Schreiber von FRules.
//
// Die beiden Tests halten die zwei Dinge fest, die dabei kaputtgehen
// koennen: das Escaping (sonst wird aus dem Wort ein Regex) und die
// Gleichheit beider Eintragswege (AddRule und LoadFromYaml).
// Der bestehende WordPattern_OnlyMatchesFullWord ist das dritte Netz:
// er geht ueber AddRule mit ptWord und OHNE gefuelltes PatternRegex -
// haette man in LoadFromYaml vorkompiliert, liefe er auf einen leeren
// TRegEx-Record.

procedure TTestCustomRuleDetector.WordPattern_RegexMetacharIsEscaped;
// Das Muster enthaelt einen Punkt. Escapt trifft es nur den echten
// 'Foo.Bar'; ohne Escaping traefe der Punkt jedes Zeichen und damit
// auch 'FooXBar' - der Test waere dann 2 statt 1.
var
  Findings : TObjectList<TLeakFinding>;
begin
  TCustomRuleDetector.AddRule(MakeRule('R010', 'Foo.Bar', ptWord));
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('test.pas',
      'a := Foo.Bar;'#10'b := FooXBar;'#10, Findings);
    Assert.AreEqual<Integer>(1, CountByRule(Findings, 'R010'),
      'der Punkt im Wortmuster ist ein Punkt, kein Regex-Platzhalter');
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.WordPattern_AddRuleAndYaml_SameHits;
// Dieselbe Wortregel auf beiden Eintragswegen, dieselbe Quelle,
// dieselbe Trefferzahl. Wird rot, wenn nur einer der Wege
// vorkompiliert.
const
  SRC =
    'rules:'#10+
    '  - id: R011'#10+
    '    pattern: "Sleep"'#10+
    '    pattern-type: word'#10;
  PAS = 'var Sleeper: TFoo;'#10'  Sleep(100);'#10'OverSleep := True;'#10;
var
  TempFile : string;
  ViaAdd   : Integer;
  Findings : TObjectList<TLeakFinding>;
begin
  TCustomRuleDetector.AddRule(MakeRule('R011', 'Sleep', ptWord));
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('test.pas', PAS, Findings);
    ViaAdd := CountByRule(Findings, 'R011');
  finally Findings.Free; end;
  Assert.AreEqual<Integer>(1, ViaAdd,
    'Vorbedingung: der AddRule-Weg findet genau das echte Sleep');

  TCustomRuleDetector.ClearRules;
  TempFile := TPath.GetTempFileName;
  try
    TFile.WriteAllText(TempFile, SRC, TEncoding.UTF8);
    TCustomRuleDetector.LoadFromYaml(TempFile);
    Findings := TObjectList<TLeakFinding>.Create(True);
    try
      TCustomRuleDetector.AnalyzeFile('test.pas', PAS, Findings);
      Assert.AreEqual<Integer>(ViaAdd,
        CountByRule(Findings, 'R011'),
        'AddRule und LoadFromYaml muessen gleich viele Treffer liefern');
    finally Findings.Free; end;
  finally
    TFile.Delete(TempFile);
  end;
end;

{ --- Posten 234: alles oder nichts beim Laden -------------------- }
//
// InvalidRegex_ThrowsAtLoad prueft NUR, dass geworfen wird. Was danach
// in FRules steht, hat bis zum Voll-Review niemand nachgesehen - und
// es stand dort der Teilsatz bis zur kaputten Regel.
//
// Der erste Test ist der Nachweis: er war VOR dem Fix rot (RuleCount
// = 1 statt 0), am gebauten Stand nachgemessen. Der zweite ist die
// Gegenrichtung - er wird rot, wenn beim Staging-Umbau jemand die
// Veroeffentlichung am Ende der Routine vergisst.

procedure TTestCustomRuleDetector.InvalidRegex_LeavesNoPartialRuleSet;
// Drei Regeln, die mittlere kaputt. Nach der Exception darf KEINE
// stehengeblieben sein - auch nicht die gueltige davor.
const SRC =
  'rules:'#10+
  '  - id: OK1'#10+
  '    pattern: "Alpha"'#10+
  '    pattern-type: substring'#10+
  '  - id: BAD'#10+
  '    pattern: "[unbalanced"'#10+
  '    pattern-type: regex'#10+
  '  - id: OK2'#10+
  '    pattern: "Beta"'#10+
  '    pattern-type: substring'#10;
var
  TempFile : string;
begin
  TempFile := TPath.GetTempFileName;
  try
    TFile.WriteAllText(TempFile, SRC, TEncoding.UTF8);
    Assert.WillRaise(
      procedure begin TCustomRuleDetector.LoadFromYaml(TempFile) end,
      Exception);
    Assert.AreEqual<Integer>(0, TCustomRuleDetector.RuleCount,
      'ein gescheiterter Load hinterlaesst keinen halben Regelsatz');
  finally
    TFile.Delete(TempFile);
  end;
end;

procedure TTestCustomRuleDetector.ValidYaml_PublishesAllRules;
// Die Gegenprobe zum Staging: drei gueltige Regeln muessen vollstaendig
// ankommen UND anschliessend wirklich matchen.
const
  SRC =
    'rules:'#10+
    '  - id: T001'#10+
    '    pattern: "Alpha"'#10+
    '  - id: T002'#10+
    '    pattern: "Beta"'#10+
    '  - id: T003'#10+
    '    pattern: "Gamma"'#10;
  PAS = 'a := Alpha;'#10'b := Beta;'#10'c := Gamma;'#10;
var
  TempFile : string;
  Findings : TObjectList<TLeakFinding>;
begin
  TempFile := TPath.GetTempFileName;
  try
    TFile.WriteAllText(TempFile, SRC, TEncoding.UTF8);
    TCustomRuleDetector.LoadFromYaml(TempFile);
    Assert.AreEqual<Integer>(3, TCustomRuleDetector.RuleCount,
      'alle drei Regeln muessen veroeffentlicht sein');

    Findings := TObjectList<TLeakFinding>.Create(True);
    try
      TCustomRuleDetector.AnalyzeFile('test.pas', PAS, Findings);
      Assert.AreEqual<Integer>(1, CountByRule(Findings, 'T001'));
      Assert.AreEqual<Integer>(1, CountByRule(Findings, 'T002'));
      Assert.AreEqual<Integer>(1, CountByRule(Findings, 'T003'));
    finally Findings.Free; end;
  finally
    TFile.Delete(TempFile);
  end;
end;

{ --- fix-hint (2026-11-03) ---------------------------------------- }
//
// Bis zu diesem Stand las LoadFromYaml das Feld fix-hint in die Regel,
// und danach las es niemand mehr: AnalyzeFile setzte am Fund nur
// Meldung, Schwere und RuleID. Beide Tests sind ohne die Zuweisung an
// CustomFixHint in AnalyzeFile rot (das Feld bliebe leer).

procedure TTestCustomRuleDetector.FixHint_FromYaml_TravelsOnFinding;
// Der ganze Nutzerweg: YAML-Datei mit fix-hint -> LoadFromYaml ->
// AnalyzeFile -> der Fund traegt den Text unveraendert.
const
  HINT = 'Swap TBDETable for TFDTable (FireDAC.Comp.Client)';
  SRC =
    'rules:'#10+
    '  - id: PROJ042'#10+
    '    pattern: "TBDETable"'#10+
    '    pattern-type: word'#10+
    '    message: "BDE ist abgekuendigt"'#10+
    '    fix-hint: "' + HINT + '"'#10;
var
  TempFile : string;
  Findings : TObjectList<TLeakFinding>;
begin
  TempFile := TPath.GetTempFileName;
  try
    TFile.WriteAllText(TempFile, SRC, TEncoding.UTF8);
    TCustomRuleDetector.LoadFromYaml(TempFile);
    Findings := TObjectList<TLeakFinding>.Create(True);
    try
      TCustomRuleDetector.AnalyzeFile('test.pas',
        't := TBDETable.Create(nil);'#10, Findings);
      Assert.AreEqual<Integer>(1, Findings.Count,
        'Vorbedingung: die Regel trifft genau einmal');
      Assert.AreEqual(HINT, Findings[0].CustomFixHint,
        'der fix-hint der Regel haengt am Fund');
      Assert.AreEqual('BDE ist abgekuendigt', Findings[0].MissingVar,
        'die Meldung bleibt die Meldung - fix-hint ist ein eigenes Feld');
    finally Findings.Free; end;
  finally
    TFile.Delete(TempFile);
  end;
end;

procedure TTestCustomRuleDetector.FixHint_SurroundingWhitespaceIsTrimmed;
// Ein Zeilenumbruch am Ende (z.B. '\n' am Schluss des YAML-Werts) stuende
// in Hilfe-Panel und Claude-Prompt als Leerzeile. Ueber AddRule
// direkt gesetzt, damit der Test nicht vom YAML-Leser abhaengt.
var
  Rule     : TCustomRule;
  Findings : TObjectList<TLeakFinding>;
begin
  Rule := MakeRule('R043', 'XYZ');
  Rule.FixHint := '  Rename XYZ to Xyz'#13#10;
  TCustomRuleDetector.AddRule(Rule);
  Findings := TObjectList<TLeakFinding>.Create(True);
  try
    TCustomRuleDetector.AnalyzeFile('test.pas', 'XYZ here'#10, Findings);
    Assert.AreEqual<Integer>(1, Findings.Count);
    Assert.AreEqual('Rename XYZ to Xyz', Findings[0].CustomFixHint,
      'Rand-Leerraum und Zeilenumbruch fallen weg');
  finally Findings.Free; end;
end;

procedure TTestCustomRuleDetector.FixHint_InnerLineBreaksBecomeOneSpace;
// Ein Umbruch MITTEN im fix-hint ueber den ganzen Nutzerweg: im
// double-quoted Wert macht der YAML-Leser aus \n und \r ein echtes
// LF bzw. CR (UnquoteScalar). Einen Block-Scalar (fix-hint: |) kennt
// uYamlSubsetParser trotz seines Kopfkommentars nicht - die Folgezeilen
// enden dort in 'Unerwartete Einrueckung'. Ohne Fix stand
// 'Replace TBDEQuery'#10'with TFDQuery ...' am Fund; in der
// Zwischenablage ('  Hint: ' + AppendLine) begann die zweite Haelfte
// dann uneingerueckt am Zeilenanfang. Die Leerzeichen-Probe am Ende:
// Leerraum innerhalb einer Zeile bleibt, wie er steht. Vergleich mit
// ignoreCase = False (die Ueberladung ohne den Schalter vergleicht in
// DUnitX ohne Gross-/Kleinschreibung).
const
  SRC =
    'rules:'#10+
    '  - id: PROJ043'#10+
    '    pattern: "TBDEQuery"'#10+
    '    pattern-type: word'#10+
    '    fix-hint: "Replace TBDEQuery\nwith TFDQuery \r\n  ' +
      '(FireDAC.Comp.Client,  FireDAC.DApt)"'#10;
var
  TempFile : string;
  Findings : TObjectList<TLeakFinding>;
begin
  TempFile := TPath.GetTempFileName;
  try
    TFile.WriteAllText(TempFile, SRC, TEncoding.UTF8);
    TCustomRuleDetector.LoadFromYaml(TempFile);
    Findings := TObjectList<TLeakFinding>.Create(True);
    try
      TCustomRuleDetector.AnalyzeFile('test.pas',
        'q := TBDEQuery.Create(nil);'#10, Findings);
      Assert.AreEqual<Integer>(1, Findings.Count,
        'Vorbedingung: die Regel trifft genau einmal');
      Assert.AreEqual(
        'Replace TBDEQuery with TFDQuery (FireDAC.Comp.Client,  FireDAC.DApt)',
        Findings[0].CustomFixHint, False,
        'innere Umbrueche werden zu je einem Leerzeichen');
      Assert.IsFalse(
        Findings[0].CustomFixHint.Contains(#10) or
        Findings[0].CustomFixHint.Contains(#13),
        'kein CR/LF mehr im Hinweis');
    finally Findings.Free; end;
  finally
    TFile.Delete(TempFile);
  end;
end;

end.
