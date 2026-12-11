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
  strict private
    class procedure CollectProjects(const AProjectFile: string;
      AMemberProjects, AProjects: TStrings); static;
    // Fundart, Profil (DetectorEnabledKinds) und Mindestschwere.
    class function Admitted(const AIssue: TProjRefIssue;
      out AKind: TFindingKind): Boolean; static;
    class function EmitAdmitted(AIssues: TList<TProjRefIssue>;
      AResults: TObjectList<TLeakFinding>): Integer; static;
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

// Schluessel einer Meldung: Datei und Zeile (SCA209 gegen SCA214/215).
function LineKey(const AIssue: TProjRefIssue): string;
begin
  Result := LowerCase(AIssue.FileName) + '|' + IntToStr(AIssue.Line);
end;

class procedure TProjectDesignerRefsDetector.CollectProjects(
  const AProjectFile: string; AMemberProjects, AProjects: TStrings);
var
  M : string;
begin
  if SameText(ExtractFileExt(AProjectFile), '.dproj') then
    AProjects.Add(AProjectFile)
  else if SameText(ExtractFileExt(AProjectFile), '.groupproj') and
          (AMemberProjects <> nil) then
    for M in AMemberProjects do
      if SameText(ExtractFileExt(M), '.dproj') then
        AProjects.Add(M);
end;

class function TProjectDesignerRefsDetector.Admitted(
  const AIssue: TProjRefIssue; out AKind: TFindingKind): Boolean;
var
  Sev : TLeakSeverity;
begin
  Result := False;
  if not KindOfRule(AIssue.Rule, AKind) then Exit;
  // Per-Kind-Gating: Profil und Schwelle entscheidet dieser Pfad selbst.
  if (uSCAConsts.DetectorEnabledKinds <> []) and
     not (AKind in uSCAConsts.DetectorEnabledKinds) then
    Exit;
  Sev := KIND_META[AKind].DefaultSeverity;
  if AIssue.IsHint then
    Sev := lsHint;
  Result := Ord(Sev) <= Ord(uSCAConsts.DetectorMinSeverity);
end;

// SCA214/SCA215 gewinnen (Nico 2026-12-11): fehlt einer Frame- bzw.
// Vorfahren-Unit nur der .dpr-Kommentar, melden SCA209 und SCA214/215
// dieselbe .dpr-Zeile mit derselben Korrektur - SCA214/215 nennen
// zusaetzlich die Folge (das Formular oeffnet nicht). Erst nach dem Gating
// pruefen: ist SCA214/215 im Profil aus, bleibt SCA209 stehen.
class function TProjectDesignerRefsDetector.EmitAdmitted(
  AIssues: TList<TProjRefIssue>; AResults: TObjectList<TLeakFinding>): Integer;
var
  Kinds   : TArray<TFindingKind>;
  Admit   : TArray<Boolean>;
  OwnedAt : TStringList;
  i       : Integer;
begin
  Result := 0;
  SetLength(Kinds, AIssues.Count);
  SetLength(Admit, AIssues.Count);
  OwnedAt := TStringList.Create;
  try
    OwnedAt.Sorted := True;
    OwnedAt.Duplicates := dupIgnore;
    for i := 0 to AIssues.Count - 1 do
    begin
      Admit[i] := Admitted(AIssues[i], Kinds[i]);
      if Admit[i] and
         (Kinds[i] in [fkFrameUnitNotInProject, fkFormAncestorNotInProject]) then
        OwnedAt.Add(LineKey(AIssues[i]));
    end;
    for i := 0 to AIssues.Count - 1 do
    begin
      if not Admit[i] then Continue;
      if (Kinds[i] = fkDprFormRefMissing) and
         (OwnedAt.IndexOf(LineKey(AIssues[i])) >= 0) then
        Continue;
      AResults.Add(FindingOf(AIssues[i], Kinds[i]));
      Inc(Result);
    end;
  finally
    OwnedAt.Free;
  end;
end;

class function TProjectDesignerRefsDetector.Detect(const AProjectFile: string;
  AMemberProjects: TStrings; AResults: TObjectList<TLeakFinding>;
  AIgnore: TIgnoreList): Integer;
var
  Projects : TStringList;
  Issues   : TList<TProjRefIssue>;
  Pred     : TPathPredicate;
  P        : string;
begin
  Result := 0;
  if (AResults = nil) or (AProjectFile = '') then Exit;
  Projects := TStringList.Create;
  Issues := TList<TProjRefIssue>.Create;
  try
    CollectProjects(AProjectFile, AMemberProjects, Projects);
    Pred := nil;
    if Assigned(AIgnore) then
      Pred := AIgnore.IsIgnored;
    for P in Projects do
      TProjectDesignerFacts.AnalyzeProject(P, Issues, Pred);
    Result := EmitAdmitted(Issues, AResults);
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
