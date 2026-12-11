unit uProjectDesignerRefs;

// Bruecke der Projektdatei-Familie SCA209-SCA217 zur Engine
// (Konzept_ProjektFormEintraege_2026-12-11, Entscheide E1-E5).
//
// Die Regeln selbst stehen in uProjectDesignerFacts (rein, FPC-tauglich).
// Hier passiert nur, was die Engine braucht:
//   * Regel -> TFindingKind, Schwere je Fund (SCA211 "heals-on-save" und
//     SCA216 "only-in-dpr" sind Hints, weil die IDE sie beim Speichern
//     selbst repariert; die Regel-Schwere aus KIND_META ist die hoehere),
//     Variante nach SARIF properties.variant (TLeakFinding.LeakVariant).
//   * Selbst-Gating auf Profil (DetectorEnabledKinds) und MinSeverity: der
//     Aufruf aus uEngineApi laeuft wie SCA194/195 am ParseLeaks-Post-Filter
//     vorbei.
//   * Gruppen-Scan: jede Member-.dproj fuer sich.
//
// Nur Projekt-Scans (E1): ohne .dproj gibt es keine .dpr-/.dproj-Eintraege
// zu pruefen. Fund-Ort ist die .dpr bzw. .dproj an der Zeile des Eintrags.
// Ausnahme SCA213 (fehlendes {$R *.dfm}): die Aussage betrifft nur die Unit
// und ihre Formdatei, deshalb laeuft sie als normaler Detektor in JEDEM
// Scan (TDfmResourceMissingDetector, Registry in uStaticAnalyzer2).
// Keine Code-Aktionen (E3/E5): der Meldetext nennt die fehlende bzw.
// ueberfluessige Zeile woertlich.

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  uAstNode, uAnalyzeContext,
  uMethodd12, uSCAConsts, uIgnoreList, uProjectDesignerFacts;

type
  TProjectDesignerRefsDetector = class
  public
    // AProjectFile: .dproj, oder .groupproj mit den Member-.dproj in
    // AMemberProjects (uProjectFiles.FromGroupproj). Andere Endungen
    // (.lpi/.lpk/.lpg) liefern nichts - das Lazarus-Pendant (C7) ist
    // zurueckgestellt. Liefert die Zahl der angehaengten Funde.
    class function Detect(const AProjectFile: string; AMemberProjects: TStrings;
      AResults: TObjectList<TLeakFinding>; AIgnore: TIgnoreList = nil): Integer; static;
    // Regel des Faktenmodells -> Fundart. prResourceMissing (SCA213) liefert
    // AnalyzeProject nicht - sie kommt aus TDfmResourceMissingDetector.
    class function KindOfRule(ARule: TProjRefRule; out AKind: TFindingKind): Boolean; static;
    // Fund aus einer Regel-Meldung, ohne Gating (Tests, Detect).
    class function FindingOf(const AIssue: TProjRefIssue;
      AKind: TFindingKind): TLeakFinding; static;
  end;

  // SCA213 DfmResourceMissing: Unit deklariert die Wurzelklasse ihrer
  // gleichnamigen .dfm/.fmx, bindet sie aber nicht per {$R *.dfm} ein -
  // EResNotFound beim Erzeugen. Dateitext-Detektor wie SCA206; der AST
  // bleibt ungenutzt, die Formdatei liest TProjectDesignerFacts.
  TDfmResourceMissingDetector = class
  public
    class procedure AnalyzeUnit(UnitNode: TAstNode; const FileName: string;
      Results: TObjectList<TLeakFinding>; AContext: TAnalyzeContext = nil);
  end;

implementation

uses
  uFileTextCache;

class function TProjectDesignerRefsDetector.KindOfRule(ARule: TProjRefRule;
  out AKind: TFindingKind): Boolean;
begin
  Result := True;
  case ARule of
    prDprEntry         : AKind := fkDprFormRefMissing;
    prDprSuperfluous   : AKind := fkDprFormRefSuperfluous;
    prDprojEntry       : AKind := fkDprojDesignInfoMissing;
    prDprojSuperfluous : AKind := fkDprojDesignInfoSuperfluous;
    prResourceMissing  : AKind := fkDfmResourceMissing;
    prFrameUnit        : AKind := fkFrameUnitNotInProject;
    prAncestorUnit     : AKind := fkFormAncestorNotInProject;
    prUnitListMismatch : AKind := fkDprDprojUnitListMismatch;
    prCreateForm       : AKind := fkCreateFormMismatch;
  else
    AKind := fkDprFormRefMissing;
    Result := False;
  end;
end;

class function TProjectDesignerRefsDetector.FindingOf(
  const AIssue: TProjRefIssue; AKind: TFindingKind): TLeakFinding;
begin
  Result := TLeakFinding.New(AIssue.FileName, '', AIssue.Line, AIssue.Msg, AKind);
  // Schwere je Fund ist die Aussage des Detektors (wie SCA205), kein
  // Post-Filter - deshalb direkt und nicht ueber OverrideSeverity.
  if AIssue.IsHint then
    Result.Severity := lsHint;
  Result.LeakVariant := AIssue.Variant;
end;

class function TProjectDesignerRefsDetector.Detect(const AProjectFile: string;
  AMemberProjects: TStrings; AResults: TObjectList<TLeakFinding>;
  AIgnore: TIgnoreList): Integer;
var
  Projects : TStringList;
  Issues   : TList<TProjRefIssue>;
  Issue    : TProjRefIssue;
  Kind     : TFindingKind;
  Sev      : TLeakSeverity;
  Pred     : TPathPredicate;
  F        : TLeakFinding;
  P        : string;
  i        : Integer;
begin
  Result := 0;
  if (AResults = nil) or (AProjectFile = '') then Exit;
  Projects := TStringList.Create;
  Issues := TList<TProjRefIssue>.Create;
  try
    if SameText(ExtractFileExt(AProjectFile), '.dproj') then
      Projects.Add(AProjectFile)
    else if SameText(ExtractFileExt(AProjectFile), '.groupproj') and
            (AMemberProjects <> nil) then
      for i := 0 to AMemberProjects.Count - 1 do
        if SameText(ExtractFileExt(AMemberProjects[i]), '.dproj') then
          Projects.Add(AMemberProjects[i]);
    if Assigned(AIgnore) then
      Pred := AIgnore.IsIgnored
    else
      Pred := nil;
    for P in Projects do
      TProjectDesignerFacts.AnalyzeProject(P, Issues, Pred);
    for Issue in Issues do
    begin
      if not KindOfRule(Issue.Rule, Kind) then Continue;
      // Per-Kind-Gating: Profil und Schwelle entscheidet dieser Pfad selbst.
      if (uSCAConsts.DetectorEnabledKinds <> []) and
         not (Kind in uSCAConsts.DetectorEnabledKinds) then
        Continue;
      Sev := KIND_META[Kind].DefaultSeverity;
      if Issue.IsHint then
        Sev := lsHint;
      if Ord(Sev) > Ord(uSCAConsts.DetectorMinSeverity) then Continue;
      F := FindingOf(Issue, Kind);
      AResults.Add(F);
      Inc(Result);
    end;
  finally
    Issues.Free;
    Projects.Free;
  end;
end;

class procedure TDfmResourceMissingDetector.AnalyzeUnit(UnitNode: TAstNode;
  const FileName: string; Results: TObjectList<TLeakFinding>;
  AContext: TAnalyzeContext);
var
  Lines    : TStringList;
  Cached   : Boolean;
  FormType : string;
  Issue    : TProjRefIssue;
begin
  if (Results = nil) or not SameText(ExtractFileExt(FileName), '.pas') then Exit;
  // Ohne gleichnamige Formdatei gibt es nichts einzubinden - die Abfrage
  // kostet nur zwei FileExists und spart das Lesen des Textes.
  if TProjectDesignerFacts.FormFileOf(FileName, FormType) = '' then Exit;
  Lines := AcquireLines(FileName, Cached, CtxFileTextCache(AContext));
  if Lines = nil then Exit;
  try
    if TProjectDesignerFacts.CheckResourceMissing(FileName, Lines.Text, Issue) then
      Results.Add(TLeakFinding.New(FileName, '', Issue.Line, Issue.Msg,
        fkDfmResourceMissing));
  finally
    ReleaseLines(Lines, Cached);
  end;
end;

end.
