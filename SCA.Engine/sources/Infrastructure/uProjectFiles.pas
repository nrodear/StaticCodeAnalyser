unit uProjectFiles;

// Scan-Scope-Variation (Konzept_ScanScope_2026-07-20): loest .dproj- und
// .groupproj-Dateien in die Liste der zu scannenden .pas-Dateien auf.
//
// Design-Entscheidungen (siehe Konzept §3.1):
//   * MSBuild-XML via IXMLDocument (Xml.XMLDoc) - kein Regex-Scraping,
//     Includes koennen XML-Escapes enthalten. Traversal ueber ChildNodes +
//     LocalName-Vergleich, damit der MSBuild-Namespace
//     (xmlns="http://schemas.microsoft.com/developer/msbuild/2003") egal ist.
//   * Nur explizite <DCCReference Include="*.pas">-Eintraege zaehlen - exakt
//     das, was das Projekt kompiliert. Search-Path-/uses-Schliessung ist
//     bewusst NICHT Scope (Konzept-Limitation v1). .dpk-Packages listen ihre
//     Units ebenfalls als DCCReference in der .dproj - der .dpk-Fall laeuft
//     also ueber dieselbe .dproj-Schiene.
//   * Tolerant wie der Verzeichnis-Walk: fehlende Dateien und unaufloesbare
//     $(Makro)-Includes werden als Warnung gemeldet und geskippt, der Scan
//     laeuft weiter. AErrorMsg nur, wenn die Datei selbst unlesbar/kaputt ist
//     (bzw. bei Gruppen: wenn KEIN Projekt aufloesbar war).
//   * COM-Guard: MSXML braucht CoInitialize im rufenden Thread. Der Guard
//     ist lokal und tolerant gegen bereits initialisierte Threads
//     (S_FALSE -> Host besitzt COM, NICHT uninitialisieren; RPC_E_CHANGED_MODE ->
//     Thread ist schon anders initialisiert, NICHT uninitialisieren).
//     Damit ist die Unit sowohl im CLI-Main-Thread als auch in kuenftigen
//     Worker-Threads (Plugin Phase 4) nutzbar.

interface

uses
  System.SysUtils, System.Classes;

type
  TProjectFiles = class
  public
    // .dproj -> absolute, deduplizierte .pas-Liste. Caller besitzt Result
    // (auch im Fehlerfall wird eine - dann leere - Liste geliefert).
    // AWarnings (optional): fehlende Dateien / geskippte Makro-Includes.
    class function FromDproj(const ADprojFile: string;
      out AErrorMsg: string; AWarnings: TStrings = nil): TStringList; static;

    // .groupproj -> Union der Projekt-Listen, case-insensitiv dedupliziert
    // (shared Units nur 1x). Einzelne kaputte Projekte -> Warnung; Fehler
    // nur wenn gar nichts aufloesbar war.
    // AMemberProjects (opt., Review 2026-07-30): sammelt die aufgeloesten
    // .dproj-Vollpfade der ERFOLGREICH gelesenen Member - der SCA194/195-
    // Detektor zieht daraus die .dpr/.dpk-uses-Wurzeln nach (bei
    // .groupproj existiert keine gleichnamige .dpr).
    class function FromGroupproj(const AGroupFile: string;
      out AErrorMsg: string; AWarnings: TStrings = nil;
      AMemberProjects: TStrings = nil): TStringList; static;

    // Lazarus-Paket A5 (2026-09-17). Alle drei Leser liefern wie die
    // Delphi-Pendants absolute, deduplizierte Quelldatei-Listen; der
    // Caller besitzt Result (im Fehlerfall leer, AErrorMsg gesetzt).
    //
    // .lpi -> Units der CONFIG/ProjectOptions/Units-Liste mit
    // IsPartOfProject=True (die Liste fuehrt auch Editor-Session-
    // Reste OHNE das Flag - 133 von 1.687 Eintraegen im Korpus).
    // BEIDE Formate: Legacy '<Units Count="N"><Unit0>..' (380 Dateien
    // im Korpus, NULL-basiert) und Modern '<Units><Unit>..' (131) -
    // der Sammler nimmt alle Element-Kinder, deren Name mit 'Unit'
    // beginnt, und ist damit basisfrei.
    class function FromLpi(const ALpiFile: string;
      out AErrorMsg: string; AWarnings: TStrings = nil): TStringList; static;

    // .lpk -> CONFIG/Package/Files-Items (Legacy '<Files Count>
    // <Item1>..' EINS-basiert / Modern '<Item>'); Type=Include-Items
    // (.inc) werden uebersprungen - .inc ist per Produktentscheid
    // kein Scanziel (Scope-Pin-Test in uTestStaticFiles).
    class function FromLpk(const ALpkFile: string;
      out AErrorMsg: string; AWarnings: TStrings = nil): TStringList; static;

    // .lpg -> Union der Target-.lpi/.lpk-Listen (CONFIG/ProjectGroup/
    // Targets/Target@FileName), Semantik wie FromGroupproj inkl.
    // AMemberProjects (aufgeloeste Member-Vollpfade).
    class function FromLpg(const ALpgFile: string;
      out AErrorMsg: string; AWarnings: TStrings = nil;
      AMemberProjects: TStrings = nil): TStringList; static;
  end;

implementation

// noinspection-file NestedTry, TooLongLine

uses
  System.IOUtils, System.Variants, System.StrUtils,
  {$IFDEF MSWINDOWS}
  Winapi.ActiveX,
  {$ELSE}
  // POSIX (Linux-CLI): kein MSXML - ADOM/OmniXML der RTL als DOM-Anbieter.
  Xml.xmldom, Xml.omnixmldom,
  {$ENDIF}
  Xml.XMLDoc, Xml.XMLIntf,
  uCrashDiag;   // IsFatalScanException (E3)

type
  // COM-Init-Guard (siehe Unit-Header). Init stellt sicher, dass COM auf dem
  // Thread oben ist; Done ist bewusst ein NO-OP.
  //
  // WARUM NIE CoUninitialize (AV-Fix 2026-07-22): dieser Helper laeuft in
  // Hosts, die COM selbst nutzen (VCL-GUI, TestInsight/DUnitX-Runner via
  // IPC, IDE-Plugin/ToolsAPI). CoUninitialize per From*-Aufruf reisst - bei
  // wiederholten Aufrufen (Testsuite: 12x FromDproj) oder wenn der Host COM
  // zwischen Aufrufen nutzt - die COM-Apartment ab -> AccessViolation in
  // fremdem Code (TestProject.exe c0000005). COM einmal hochziehen und bis
  // Prozessende oben lassen ist fuer Library-Helper das robuste Muster; die
  // eine Init-Ref gibt das OS beim Prozessende ohnehin frei. RPC_E_CHANGED_MODE
  // (Host im anderen Apartment-Modus) ist egal - MSXML/IXMLDocument arbeiten
  // in beiden Modi.
  TComGuard = record
    procedure Init;
    procedure Done;
  end;

procedure TComGuard.Init;
begin
  {$IFDEF MSWINDOWS}
  CoInitializeEx(nil, COINIT_APARTMENTTHREADED);   // Ergebnis bewusst ignoriert
  {$ENDIF}
  // POSIX: kein COM; der DOM-Vendor wird EINMAL in initialization gesetzt.
end;

procedure TComGuard.Done;
begin
  // Bewusst NO-OP: COM bleibt fuer die Prozess-Lebensdauer oben (siehe
  // TComGuard-Kommentar) - nie per-Aufruf abbauen.
end;

function ResolveInclude(const ABaseDir, AInclude: string;
  AWarnings: TStrings; out AResolved: string): Boolean;
// Include-Attribut -> absoluter Pfad. False = skippen (mit Warnung).
var
  Raw : string;
begin
  Result    := False;
  AResolved := '';
  Raw := Trim(AInclude);
  if Raw = '' then Exit;
  // MSBuild-Makros koennen wir ohne Property-Evaluation nicht aufloesen -
  // Warnung + Skip (Konzept-Limitation v1; bei DCCReference unueblich).
  if Pos('$(', Raw) > 0 then
  begin
    if Assigned(AWarnings) then
      AWarnings.Add(Format('Include mit MSBuild-Makro uebersprungen: %s', [Raw]));
    Exit;
  end;
  // MSBuild nutzt '\' wie Windows; '/' defensiv mitnehmen.
  {$IFDEF MSWINDOWS}
  Raw := Raw.Replace('/', '\');
  {$ELSE}
  // POSIX (Linux-CLI): die .dproj nennt Windows-Pfade - auf '/' umstellen.
  Raw := Raw.Replace('\', '/');
  {$ENDIF}
  if TPath.IsRelativePath(Raw) then
    Raw := TPath.Combine(ABaseDir, Raw);
  // GetFullPath loest '..'-Segmente auf und normalisiert Separatoren.
  try
    // Windows: unveraendert; Linux: die .dproj-Schreibweise auf die der
    // Platte abbilden (Linux-Paritaet 2026-12-17).
    AResolved := TPathCase.OnDisk(TPath.GetFullPath(Raw));
  except
    on E: Exception do
    begin
      if IsFatalScanException(E) then raise;   // E3
      if Assigned(AWarnings) then
        AWarnings.Add(Format('Include nicht aufloesbar (%s): %s',
          [E.Message, AInclude]));
      Exit;
    end;
  end;
  Result := True;
end;

procedure CollectIncludes(const ANode: IXMLNode; const AElementLocalName: string;
  AInto: TStrings);
// Sammelt rekursiv alle Include-Attribute von Elementen mit dem gegebenen
// LocalName (DCCReference bzw. Projects). Rekursiv statt ItemGroup-fixiert:
// MSBuild erlaubt die Items in beliebigen/verschachtelten Gruppen.
var
  i     : Integer;
  Child : IXMLNode;
begin
  if ANode = nil then Exit;
  for i := 0 to ANode.ChildNodes.Count - 1 do
  begin
    Child := ANode.ChildNodes[i];
    if Child.NodeType <> ntElement then Continue;
    if SameText(Child.LocalName, AElementLocalName) and
       Child.HasAttribute('Include') then
      AInto.Add(VarToStr(Child.Attributes['Include']))
    else
      CollectIncludes(Child, AElementLocalName, AInto);
  end;
end;

function LoadIncludes(const AXmlFile, AElementLocalName: string;
  out AErrorMsg: string): TStringList;
// Gemeinsamer XML-Teil von FromDproj/FromGroupproj: Datei laden, alle
// Include-Attribute der Ziel-Elemente einsammeln. nil bei Lade-/Parse-Fehler.
var
  Com : TComGuard;
  Doc : IXMLDocument;
begin
  Result    := nil;
  AErrorMsg := '';
  if not FileExists(AXmlFile) then
  begin
    AErrorMsg := Format('Datei nicht gefunden: %s', [AXmlFile]);
    Exit;
  end;
  Com.Init;
  try
    try
      Doc := LoadXMLDocument(AXmlFile);
      Result := TStringList.Create;
      CollectIncludes(Doc.DocumentElement, AElementLocalName, Result);
    except
      on E: Exception do
      begin
        FreeAndNil(Result);
        // E3: erschoepfter Stapel/Speicher ist kein 'nicht lesbar' der
        // Projektdatei, sondern ein Abbruch des Laufs.
        if IsFatalScanException(E) then raise;
        AErrorMsg := Format('%s nicht lesbar: %s', [AXmlFile, E.Message]);
      end;
    end;
  finally
    // Doc-Interface hier freigeben (COM-Objekt haengt am Apartment); Com.Done
    // ist ein No-op (COM bleibt prozessweit oben, s. TComGuard-Kommentar).
    Doc := nil;
    Com.Done;
  end;
end;

procedure NimmQuelldateiAuf(ASeen, AInto: TStrings; const AFull: string;
  AWarnings: TStrings);
// Gemeinsamer Aufnahme-Schritt aller Listen-Leser (Dedup, Existenz-
// Warnung, Add) - Rule of Three: mit FromLpi/FromLpk waere das die
// dritte Kopie des FromDproj-Blocks gewesen (Selbstscan A5).
begin
  if ASeen.IndexOf(AFull) >= 0 then Exit;   // Dedup (case-insensitiv)
  ASeen.Add(AFull);
  if not FileExists(AFull) then
  begin
    if Assigned(AWarnings) then
      AWarnings.Add(Format('Referenzierte Datei fehlt: %s', [AFull]));
    Exit;
  end;
  AInto.Add(AFull);
end;

class function TProjectFiles.FromDproj(const ADprojFile: string;
  out AErrorMsg: string; AWarnings: TStrings): TStringList;
var
  Includes : TStringList;
  Seen     : TStringList;
  BaseDir  : string;
  Inc0     : string;
  Full     : string;
begin
  Result := TStringList.Create;
  Includes := LoadIncludes(ADprojFile, 'DCCReference', AErrorMsg);
  if Includes = nil then Exit;   // AErrorMsg gesetzt, leere Liste zurueck

  Seen := TStringList.Create;
  Seen.CaseSensitive := False;
  Seen.Sorted := True;
  Seen.Duplicates := dupIgnore;
  try
    BaseDir := ExtractFilePath(TPath.GetFullPath(ADprojFile));
    for Inc0 in Includes do
    begin
      // Nur Pascal-Quellen; DCCReference listet auch .dcu-/Lib-Referenzen.
      if not SameText(ExtractFileExt(Inc0), '.pas') then Continue;
      if not ResolveInclude(BaseDir, Inc0, AWarnings, Full) then Continue;
      NimmQuelldateiAuf(Seen, Result, Full, AWarnings);
    end;
  finally
    Seen.Free;
    Includes.Free;
  end;
end;

class function TProjectFiles.FromGroupproj(const AGroupFile: string;
  out AErrorMsg: string; AWarnings: TStrings;
  AMemberProjects: TStrings): TStringList;
var
  Projects  : TStringList;
  Seen      : TStringList;
  BaseDir   : string;
  ProjRef   : string;
  ProjFull  : string;
  ProjErr   : string;
  ProjFiles : TStringList;
  F         : string;
  OkCount   : Integer;
begin
  Result := TStringList.Create;
  Projects := LoadIncludes(AGroupFile, 'Projects', AErrorMsg);
  if Projects = nil then Exit;

  Seen := TStringList.Create;
  Seen.CaseSensitive := False;
  Seen.Sorted := True;
  Seen.Duplicates := dupIgnore;
  try
    BaseDir := ExtractFilePath(TPath.GetFullPath(AGroupFile));
    OkCount := 0;
    for ProjRef in Projects do
    begin
      if not SameText(ExtractFileExt(ProjRef), '.dproj') then Continue;
      if not ResolveInclude(BaseDir, ProjRef, AWarnings, ProjFull) then Continue;
      ProjFiles := FromDproj(ProjFull, ProjErr, AWarnings);
      try
        if ProjErr <> '' then
        begin
          if Assigned(AWarnings) then
            AWarnings.Add(Format('Projekt uebersprungen: %s', [ProjErr]));
          Continue;
        end;
        Inc(OkCount);
        if Assigned(AMemberProjects) then
          AMemberProjects.Add(ProjFull);
        for F in ProjFiles do
          if Seen.IndexOf(F) < 0 then
          begin
            Seen.Add(F);        // Union-Dedup: shared Units nur 1x
            Result.Add(F);
          end;
      finally
        ProjFiles.Free;
      end;
    end;
    if (OkCount = 0) and (Projects.Count > 0) then
      AErrorMsg := Format(
        'Kein Projekt der Gruppe aufloesbar: %s', [AGroupFile]);
  finally
    Seen.Free;
    Projects.Free;
  end;
end;

{ ---- Lazarus-Leser (A5, 2026-09-17) ---- }

function LoadLazDocument(const AXmlFile: string; out ADoc: IXMLDocument;
  out AErrorMsg: string): Boolean;
// Wie LoadIncludes, aber liefert das DOKUMENT: die Lazarus-Formate
// adressieren Werte ueber VERANKERTE Pfade + Value-Attribute, nicht
// ueber einen Element-Namen mit Include-Attribut.
var
  Com : TComGuard;
begin
  Result    := False;
  ADoc      := nil;
  AErrorMsg := '';
  if not FileExists(AXmlFile) then
  begin
    AErrorMsg := Format('Datei nicht gefunden: %s', [AXmlFile]);
    Exit;
  end;
  Com.Init;
  try
    ADoc := LoadXMLDocument(AXmlFile);
    Result := ADoc <> nil;
  except
    on E: Exception do
    begin
      ADoc := nil;
      if IsFatalScanException(E) then
      begin
        Com.Done;   // wie auf dem normalen Weg, dann Abbruch (E3)
        raise;
      end;
      AErrorMsg := Format('%s nicht lesbar: %s', [AXmlFile, E.Message]);
    end;
  end;
  Com.Done;
end;

function KindMitNamen(const AParent: IXMLNode;
  const ALocal: string): IXMLNode;
// Erstes Element-Kind mit diesem LocalName; nil wenn keins. Der
// verankerte Abstieg (CONFIG -> ProjectOptions -> Units) statt einer
// rekursiven Filename-Suche - sonst fischt man Fremdknoten mit
// (Konzept P4.1).
var
  i : Integer;
  C : IXMLNode;
begin
  Result := nil;
  if AParent = nil then Exit;
  for i := 0 to AParent.ChildNodes.Count - 1 do
  begin
    C := AParent.ChildNodes[i];
    if (C.NodeType = ntElement) and SameText(C.LocalName, ALocal) then
      Exit(C);
  end;
end;

function AttrValue(const ANode: IXMLNode; const AAttr: string): string;
begin
  Result := '';
  if (ANode <> nil) and ANode.HasAttribute(AAttr) then
    Result := VarToStr(ANode.Attributes[AAttr]);
end;

function IstLazarusQuellEndung(const AFileName: string): Boolean;
// Was aus .lpi/.lpk in die SCANLISTE darf: die unit-artigen Endungen
// des fpc-Dialekts (vgl. TStaticFiles.IsUnitLikeFile). .inc bleibt
// draussen (Produktentscheid, Scope-Pin-Test), .lfm kommt ueber die
// Formdatei-PAARUNG statt ueber die Projektliste.
var
  Ext : string;
begin
  Ext := LowerCase(ExtractFileExt(AFileName));
  Result := (Ext = '.pas') or (Ext = '.pp') or (Ext = '.lpr');
end;

class function TProjectFiles.FromLpi(const ALpiFile: string;
  out AErrorMsg: string; AWarnings: TStrings): TStringList;
var
  Doc      : IXMLDocument;
  UnitsN   : IXMLNode;
  Child    : IXMLNode;
  Seen     : TStringList;
  BaseDir  : string;
  FN, Full : string;
  i        : Integer;
begin
  Result := TStringList.Create;
  AErrorMsg := '';
  if not LoadLazDocument(ALpiFile, Doc, AErrorMsg) then Exit;
  Seen := TStringList.Create;
  Seen.CaseSensitive := False;
  Seen.Sorted := True;
  Seen.Duplicates := dupIgnore;
  try
    UnitsN := KindMitNamen(KindMitNamen(Doc.DocumentElement,
      'ProjectOptions'), 'Units');
    if UnitsN = nil then
    begin
      // 1 Korpusfall ohne Units-Liste: leere Liste + Warnung, kein
      // harter Fehler (Muster: FromDproj ohne DCCReference).
      if Assigned(AWarnings) then
        AWarnings.Add(Format('Keine Units-Liste in %s', [ALpiFile]));
      Exit;
    end;
    BaseDir := ExtractFilePath(TPath.GetFullPath(ALpiFile));
    for i := 0 to UnitsN.ChildNodes.Count - 1 do
    begin
      Child := UnitsN.ChildNodes[i];
      if Child.NodeType <> ntElement then Continue;
      // Legacy 'Unit0'..'UnitN' (NULL-basiert) wie Modern 'Unit' -
      // der Praefix-Match ist basisfrei.
      if not StartsText('Unit', Child.LocalName) then Continue;
      // Editor-Session-Reste tragen KEIN IsPartOfProject.
      if not SameText(AttrValue(KindMitNamen(Child, 'IsPartOfProject'),
        'Value'), 'True') then Continue;
      FN := AttrValue(KindMitNamen(Child, 'Filename'), 'Value');
      if FN = '' then Continue;
      if not IstLazarusQuellEndung(FN) then Continue;
      if not ResolveInclude(BaseDir, FN, AWarnings, Full) then Continue;
      NimmQuelldateiAuf(Seen, Result, Full, AWarnings);
    end;
  finally
    Seen.Free;
    Doc := nil;
  end;
end;

class function TProjectFiles.FromLpk(const ALpkFile: string;
  out AErrorMsg: string; AWarnings: TStrings): TStringList;
var
  Doc      : IXMLDocument;
  FilesN   : IXMLNode;
  Child    : IXMLNode;
  Seen     : TStringList;
  BaseDir  : string;
  FN, Full : string;
  i        : Integer;
begin
  Result := TStringList.Create;
  AErrorMsg := '';
  if not LoadLazDocument(ALpkFile, Doc, AErrorMsg) then Exit;
  Seen := TStringList.Create;
  Seen.CaseSensitive := False;
  Seen.Sorted := True;
  Seen.Duplicates := dupIgnore;
  try
    FilesN := KindMitNamen(KindMitNamen(Doc.DocumentElement,
      'Package'), 'Files');
    if FilesN = nil then
    begin
      if Assigned(AWarnings) then
        AWarnings.Add(Format('Keine Files-Liste in %s', [ALpkFile]));
      Exit;
    end;
    BaseDir := ExtractFilePath(TPath.GetFullPath(ALpkFile));
    for i := 0 to FilesN.ChildNodes.Count - 1 do
    begin
      Child := FilesN.ChildNodes[i];
      if Child.NodeType <> ntElement then Continue;
      // Legacy 'Item1'..'ItemN' (EINS-basiert - die andere Basis als
      // .lpi, Konzept P4.2!) wie Modern 'Item' - Praefix-Match.
      if not StartsText('Item', Child.LocalName) then Continue;
      FN := AttrValue(KindMitNamen(Child, 'Filename'), 'Value');
      if FN = '' then Continue;
      // Type=Include (.inc) faellt schon am Endungsfilter; der Filter
      // hier ist die Politik, nicht das Type-Attribut - ein Item ohne
      // Type-Knoten (Modern) wird gleich behandelt.
      if not IstLazarusQuellEndung(FN) then Continue;
      if not ResolveInclude(BaseDir, FN, AWarnings, Full) then Continue;
      NimmQuelldateiAuf(Seen, Result, Full, AWarnings);
    end;
  finally
    Seen.Free;
    Doc := nil;
  end;
end;

class function TProjectFiles.FromLpg(const ALpgFile: string;
  out AErrorMsg: string; AWarnings: TStrings;
  AMemberProjects: TStrings): TStringList;
var
  Doc       : IXMLDocument;
  TargetsN  : IXMLNode;
  Child     : IXMLNode;
  Seen      : TStringList;
  BaseDir   : string;
  Ref, Full : string;
  ProjErr   : string;
  ProjFiles : TStringList;
  F         : string;
  i, OkCount: Integer;
begin
  Result := TStringList.Create;
  AErrorMsg := '';
  if not LoadLazDocument(ALpgFile, Doc, AErrorMsg) then Exit;
  Seen := TStringList.Create;
  Seen.CaseSensitive := False;
  Seen.Sorted := True;
  Seen.Duplicates := dupIgnore;
  try
    TargetsN := KindMitNamen(KindMitNamen(Doc.DocumentElement,
      'ProjectGroup'), 'Targets');
    if TargetsN = nil then
    begin
      AErrorMsg := Format('Keine Targets-Liste in %s', [ALpgFile]);
      Exit;
    end;
    BaseDir := ExtractFilePath(TPath.GetFullPath(ALpgFile));
    OkCount := 0;
    for i := 0 to TargetsN.ChildNodes.Count - 1 do
    begin
      Child := TargetsN.ChildNodes[i];
      if Child.NodeType <> ntElement then Continue;
      if not SameText(Child.LocalName, 'Target') then Continue;
      Ref := AttrValue(Child, 'FileName');
      if Ref = '' then Continue;
      if not ResolveInclude(BaseDir, Ref, AWarnings, Full) then Continue;
      if SameText(ExtractFileExt(Full), '.lpi') then
        ProjFiles := FromLpi(Full, ProjErr, AWarnings)
      else if SameText(ExtractFileExt(Full), '.lpk') then
        ProjFiles := FromLpk(Full, ProjErr, AWarnings)
      else
      begin
        if Assigned(AWarnings) then
          AWarnings.Add(Format('Target uebersprungen (Endung): %s', [Full]));
        Continue;
      end;
      try
        if ProjErr <> '' then
        begin
          if Assigned(AWarnings) then
            AWarnings.Add(Format('Projekt uebersprungen: %s', [ProjErr]));
          Continue;
        end;
        Inc(OkCount);
        if Assigned(AMemberProjects) then
          AMemberProjects.Add(Full);
        for F in ProjFiles do
          if Seen.IndexOf(F) < 0 then
          begin
            Seen.Add(F);
            Result.Add(F);
          end;
      finally
        ProjFiles.Free;
      end;
    end;
    if (OkCount = 0) and (TargetsN.ChildNodes.Count > 0) then
      AErrorMsg := Format(
        'Kein Projekt der Gruppe aufloesbar: %s', [ALpgFile]);
  finally
    Seen.Free;
    Doc := nil;
  end;
end;

{$IFNDEF MSWINDOWS}
initialization
  // POSIX (Linux-CLI): kein MSXML/COM. LoadXMLDocument nimmt
  // DefaultDOMVendor - EINMAL beim Laden der Unit auf OmniXML setzen statt
  // je TComGuard.Init aus parallelen Workern (globale Variable, Review m6).
  DefaultDOMVendor := sOmniXmlVendor;
{$ENDIF}

end.
