unit uPathOverrides;

// Per-Pfad-Filter / Severity-Override (siehe README "PathOverrides").
//
// Loest das "Test-Code-Noise"-Problem ohne Profile-Schwund: Findings auf
// bestimmten Pfaden werden runtergestuft oder komplett unterdrueckt,
// waehrend das Profile alle Detektoren scharf laesst.
//
// INI-Format (analyser.ini):
//
//   [PathOverrides]
//   ; Glob-Pattern (Forward- oder Backslashes; case-insensitive). Erste
//   ; Match-Zeile gewinnt. GENAU EINE Aktion je Zeile (Load nimmt den
//   ; ganzen Wert als eine Aktion); eine Zeile mit anderer Aktion
//   ; ueberspringt Load still:
//   ;
//   ;   drop:*                 - Alle Findings auf diesem Pfad droppen
//   ;   drop:KindA,KindB,...   - Nur diese Kinds droppen
//   ;   severity:hint:Kind     - Severity downgrade fuer diese Kinds
//   ;   severity:warn:Kind     - "
//   ;   severity:error:Kind    - " (eskaliert nur falls niedriger)
//   ;
//   ; Beispiele (stehen gleichlautend in der Vorlage, uRepoSettings):
//   **\tests\**                = drop:*
//   **\test_*.pas              = drop:MissingFinally,MagicNumber
//   **\demos\legacy\**         = drop:LongMethod,DeepNesting,CyclomaticComplexity
//   **\src\generated\**        = severity:hint:*
//
// Der Glob laeuft gegen F.FileName, und das ist der ABSOLUTE Pfad
// (C:\repo\tests\uFoo.pas). MatchesMask verankert das Muster am Anfang -
// ein relatives Muster wie tests\** trifft deshalb nie. Ein Ordner-Muster
// beginnt mit **\.
//
// Apply-Reihenfolge im Analyzer-Pipeline:
//   1. Detector-Loop emittiert Findings
//   2. uSuppression.ApplyToFindings (// noinspection)
//   3. uEvidenceTiering.ApplyToFindings (Severity-Deckel nach Konfidenz;
//      laeuft BEWUSST davor - poaSeverityError ist eine explizite
//      Nutzer-Hochstufung und behaelt das letzte Wort gegen die Politik)
//   4. uPathOverrides.ApplyToFindings (diese Unit)
//
// Globs werden ueber System.Masks.TMask geprueft. Backslash <-> Slash
// werden normalisiert. `**` wird zu `*`, und schon `*` matcht ueber
// Ordnergrenzen hinweg - beide bedeuten dasselbe.

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  uSCAConsts, uMethodd12;

type
  TPathOverrideAction = (poaDrop, poaSeverityHint, poaSeverityWarn, poaSeverityError);

  TPathOverrideRule = record
    Glob       : string;              // Original-Glob (zur Diagnose)
    Action     : TPathOverrideAction;
    Kinds      : TFindingKinds;       // leer = alle (Wildcard "*")
    KindsAll   : Boolean;             // True wenn "*"
  end;

  TPathOverrides = class
  public
    // Laed [PathOverrides]-Section aus analyser.ini.
    // Idempotent: vorhandene Rules werden ueberschrieben.
    class procedure Load(const IniPath: string); static;

    // Wendet alle Rules auf die Finding-Liste an. Findings auf
    // Match-Pfaden werden je nach Action entfernt oder die Severity
    // angepasst. Idempotent; mehrmaliger Aufruf ist sicher.
    class procedure ApplyToFindings(Findings: TObjectList<TLeakFinding>); static;

    // Manuelles Hinzufuegen (fuer Tests).
    class procedure AddRule(const Glob: string;
      Action: TPathOverrideAction; const Kinds: TFindingKinds;
      KindsAll: Boolean); static;

    // Komplett-Reset (Tests).
    class procedure Clear; static;

    // Anzahl Rules - hauptsaechlich fuer Tests / Diagnose.
    class function RuleCount: Integer; static;
  end;

implementation

// noinspection-file AvoidOut, BeginEndRequired, CanBeStrictPrivate, CyclomaticComplexity, GroupedDeclaration, MagicNumber, MultipleExit, NilComparison, PublicField, RedundantJump, TooLongLine, UnsortedUses, UnusedPublicMember
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

uses
  System.Masks, System.StrUtils, System.IniFiles,
  uCrashDiag;   // IsFatalScanException (E3), ReadSourceTextPortable

var
  GRules : TList<TPathOverrideRule> = nil;

function NormalizePath(const APath: string): string;
// Backslash-zu-Slash damit ein einziger Glob beide OS-Konventionen
// matched. Auch ToLower fuer case-insensitive Match (Windows-Default).
//
// ACHTUNG, GEGENRICHTUNG: diese Funktion macht "\" -> "/", die
// gleichnamige Konvention in SCA.SharedUI/uPathNormalize macht das
// UMGEKEHRTE ("/" -> "\", fuer Cache-Schluessel), und
// uSymbolReferenceIndex.NormalizeUnitPath expandiert stattdessen auf
// einen absoluten Pfad. Drei Zwecke, drei Ergebnisse - der Name
// allein sagt nicht, welches man bekommt. Nicht vereinheitlichen,
// ohne alle drei Aufruferkreise zu pruefen.
begin
  Result := LowerCase(StringReplace(APath, '\', '/', [rfReplaceAll]));
end;

function ParseAction(const Token: string; out Action: TPathOverrideAction;
  out KindsList: string): Boolean;
// Parsed "drop:..." / "severity:hint:..." / "severity:warn:..." /
// "severity:error:...".
var
  Parts : TArray<string>;
begin
  Result := False;
  Parts := Token.Split([':']);
  if Length(Parts) < 2 then Exit;

  if SameText(Parts[0], 'drop') then
  begin
    Action := poaDrop;
    KindsList := Parts[1];
    Exit(True);
  end;

  if SameText(Parts[0], 'severity') and (Length(Parts) >= 3) then
  begin
    if SameText(Parts[1], 'hint')  then Action := poaSeverityHint
    else if SameText(Parts[1], 'warn')  then Action := poaSeverityWarn
    else if SameText(Parts[1], 'error') then Action := poaSeverityError
    else Exit;
    KindsList := Parts[2];
    Exit(True);
  end;
end;

procedure ParseKindList(const Raw: string; out Kinds: TFindingKinds;
  out KindsAll: Boolean);
var
  Item    : string;
  Trimmed : string;
  K       : TFindingKind;
begin
  Kinds    := [];
  KindsAll := False;
  if Trim(Raw) = '*' then begin KindsAll := True; Exit; end;
  for Item in Raw.Split([',', ';']) do
  begin
    Trimmed := Trim(Item);
    if Trimmed = '' then Continue;
    if Trimmed = '*' then begin KindsAll := True; Exit; end;
    if KindFromName(Trimmed, K) then
      Include(Kinds, K);
    // Unbekannte Kinds werden still ignoriert - User-INI darf vorausschauend
    // Rules fuer noch-nicht-implementierte Detektoren enthalten.
  end;
end;

class procedure TPathOverrides.Load(const IniPath: string);
var
  Ini       : TMemIniFile;
  Section   : TStringList;
  KeyName   : string;
  RawValue  : string;
  Token     : string;
  Action    : TPathOverrideAction;
  KindsList : string;
  Rule      : TPathOverrideRule;
begin
  if GRules = nil then GRules := TList<TPathOverrideRule>.Create;
  GRules.Clear;
  if (IniPath = '') or not FileExists(IniPath) then Exit;

  // Tolerant statt TEncoding.UTF8 (SCA220): eine UTF-16- oder ANSI-ini
  // warf sonst EEncodingError aus dem Scan-Start; gueltiges UTF-8 liest
  // sich wie vorher.
  Ini := TMemIniFile.Create('');
  Section := TStringList.Create;
  try
    Section.Text := ReadSourceTextPortable(IniPath);
    Ini.SetStrings(Section);
    Section.Clear;
    Ini.ReadSection('PathOverrides', Section);
    for KeyName in Section do
    begin
      RawValue := Ini.ReadString('PathOverrides', KeyName, '');
      if Trim(RawValue) = '' then Continue;

      // Mehrere Aktionen kommasepariert moeglich (z.B.
      //   path = drop:LongMethod,severity:hint:MissingFinally)
      // wird wegen Komma-Konflikt mit Kind-Liste komplexer - fuer MVP
      // erstmal NUR eine Aktion pro Pfad. Erste passende gewinnt.
      Token := Trim(RawValue);
      if not ParseAction(Token, Action, KindsList) then Continue;

      Rule.Glob   := KeyName;
      Rule.Action := Action;
      ParseKindList(KindsList, Rule.Kinds, Rule.KindsAll);
      GRules.Add(Rule);
    end;
  finally
    Section.Free;
    Ini.Free;
  end;
end;

function MatchesGlob(const Glob, Path: string): Boolean;
// `**` als Tiefen-Wildcard erfordert Sonder-Behandlung - System.Masks
// kennt nur `*` als single-segment-Wildcard. Trick: ersetze `**` durch
// einen Marker, dann `*` durch was-auch-immer, dann den Marker zurueck.
// Praktisch matcht der Code:
//   **/tests/**   ->  */tests/* - jede Datei unter einem Ordner tests,
//                     gleich wie tief, gemessen am absoluten Pfad
var
  GlobN, PathN : string;
begin
  GlobN := NormalizePath(Glob);
  PathN := NormalizePath(Path);

  // Heuristik: wenn `**` im Pattern -> nutze MatchesMask mit `*`
  //            das matcht segment-uebergreifend.
  if Pos('**', GlobN) > 0 then
    GlobN := StringReplace(GlobN, '**', '*', [rfReplaceAll]);

  try
    Result := MatchesMask(PathN, GlobN);
  except
    if IsFatalScanException(ExceptObject) then raise;   // E3: kein Masken-Defekt
    Result := False; // Defekt-Mask -> kein Match (defensiv)
  end;
end;

class procedure TPathOverrides.ApplyToFindings(Findings: TObjectList<TLeakFinding>);
var
  r, w    : Integer;
  F       : TLeakFinding;
  Rule    : TPathOverrideRule;
  DoDrop  : Boolean;
  OldOwns : Boolean;
begin
  if (GRules = nil) or (GRules.Count = 0) then Exit;
  if Findings = nil then Exit;

  // Perf (2026-07-05): P5-postfilter-compact - Single-Pass-Kompaktierung
  // statt Delete(i)-Schleife (Delete memmoved den Tail, quadratisch bei
  // ~700k Findings). Die Rule-Entscheidung ist pro Finding unabhaengig
  // (erste Match-Rule gewinnt), daher identisches Ergebnis in Vorwaerts-
  // Richtung; Reihenfolge der verbleibenden Findings bleibt exakt.
  // OwnsObjects temporaer aus, sonst wuerde Items[w] := Items[r] das
  // ueberschriebene Objekt freigeben (Notify).
  w := 0;
  OldOwns := Findings.OwnsObjects;
  Findings.OwnsObjects := False;
  try
    for r := 0 to Findings.Count - 1 do
    begin
      F := Findings[r];
      DoDrop := False;

      // fkFileReadError ist ein Diagnose-Befund (I/O-/Suppression-Lese-
      // fehler) und darf von poaDrop-Rules nicht entfernt werden - sonst
      // waere der Fehler wieder unsichtbar (Audit #10b; konsistent zur
      // Ausnahme im ConfidenceFilter und in uBaseline).
      if (F.FileName <> '') and (F.Kind <> fkFileReadError) then
        for Rule in GRules do
        begin
          if not MatchesGlob(Rule.Glob, F.FileName) then Continue;
          // Kinds-Filter
          if not Rule.KindsAll then
            if not (F.Kind in Rule.Kinds) then Continue;

          case Rule.Action of
            poaDrop:
              DoDrop := True;
            // OverrideSeverity statt Direktzuweisung - sie sichert die
            // Detektor-Aussage, die sonst hier verlorenginge (s.
            // TLeakFinding.OriginalSeverity).
            poaSeverityHint:
              F.OverrideSeverity(lsHint);
            poaSeverityWarn:
              F.OverrideSeverity(lsWarning);
            poaSeverityError:
              F.OverrideSeverity(lsError);
          end;
          Break; // Erste Match-Rule gewinnt
        end;

      if DoDrop then
      begin
        if OldOwns then F.Free; // wie Delete bei owning-Liste
      end
      else
      begin
        if w <> r then Findings[w] := F;
        Inc(w);
      end;
    end;
    // Tail = nur noch Duplikat-Referenzen; OwnsObjects=False -> kein Free.
    Findings.Count := w;
  finally
    Findings.OwnsObjects := OldOwns;
  end;
end;

class procedure TPathOverrides.AddRule(const Glob: string;
  Action: TPathOverrideAction; const Kinds: TFindingKinds; KindsAll: Boolean);
var
  Rule : TPathOverrideRule;
begin
  if GRules = nil then GRules := TList<TPathOverrideRule>.Create;
  Rule.Glob     := Glob;
  Rule.Action   := Action;
  Rule.Kinds    := Kinds;
  Rule.KindsAll := KindsAll;
  GRules.Add(Rule);
end;

class procedure TPathOverrides.Clear;
begin
  if Assigned(GRules) then GRules.Clear;
end;

class function TPathOverrides.RuleCount: Integer;
begin
  if Assigned(GRules) then Result := GRules.Count else Result := 0;
end;

initialization
  GRules := TList<TPathOverrideRule>.Create;

finalization
  FreeAndNil(GRules);

end.
