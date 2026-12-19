unit uIDEExpert;

// Delphi IDE Expert: registriert "Static Code Analysis Tool for Delphi"
//   * Tools-Menu-Eintrag mit Icon (via INTAServices.AddImages + TAction)
//   * Splash-Screen-Eintrag waehrend IDE-Start
//   * Help -> About -> Plugins-Eintrag
//
// Tools-Menu-Pattern (canonical Embarcadero, OTAPI-Docs Kap. 15):
//   IOTAMenuWizard wird absichtlich NICHT verwendet - die kann keinen Icon.
//   Stattdessen direkt INTAServices.MainMenu manipulieren: BMP laden ->
//   in TImageList -> AddImages liefert ImageIndex in der IDE-Shared-Liste ->
//   TAction mit OnExecute + ImageIndex -> TMenuItem mit Action -> in das
//   ToolsMenu einhaengen.

interface

uses
  ToolsAPI;

type
  TStaticCodeAnalyserExpert = class(TNotifierObject, IOTAWizard)
  public
    destructor Destroy; override;
    { IOTAWizard }
    function GetIDString: string;
    function GetName: string;
    function GetState: TWizardState;
    procedure Execute;
  end;

procedure Register;

implementation

// noinspection-file ClassPerFile, ConcatToFormat, FreeAndNilHint, LowercaseKeyword, NestedRoutine, NestedTry, NilComparison, PublicMemberWithoutDoc, RedundantJump, TooLongLine, UnsortedUses, UnusedLocalVar, UnusedParameter, UnusedPublicMember
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

uses
  Winapi.Windows, System.SysUtils,
  Vcl.Graphics, Vcl.ImgList, Vcl.Controls, Vcl.Menus, Vcl.ActnList,
  uSCAConsts,           // SCA_VERSION - eine Quelle fuer die Versionsnummer
  uUiElementRegistry,   // das Verzeichnis der UI-Elemente (SCA.SharedUI)
  uIDEAnalyseRunner,    // JoinAllBulkWorkers - Barriere vor dem Abbau (A.4)
  uIDEAnalyserForm,
  uIDECompilerMessages, // Leser der Compiler-Meldungen (Element CompilerMessages)
  uIDEFindingsPropertiesForm;

const
  PLUGIN_TITLE   = 'Static Code Analysis';
  PLUGIN_DESC    = 'Static Code Analysis Tool for Delphi - findings, ' +
                   'metrics, leak detection, Sonar export.';
  // Aus SCA_VERSION abgeleitet. Bis 2026-08-23 stand hier eine
  // zweite, von Hand gepflegte Nummer - beim Release 0.9.17 war sie
  // prompt die einzige Stelle, die haengengeblieben ist.
  PLUGIN_VERSION = 'v' + SCA_VERSION;
  PLUGIN_LICENSE = 'Freeware / Open Source';

  // Resource-Namen aus branding\sca_branding.rc (BITMAP-Type).
  // 24x24 fuer Splash + About-Box (groesserer Header-Space).
  SCA_APP_BMP_RES   = 'SCA_APP_BMP';
  // 16x16 fuer das IDE-Tools-Menu (Standard-Menu-Icon-Groesse).
  SCA_APP_BMP16_RES = 'SCA_APP_BMP16';

type
  // Tiny Wrapper-Klasse weil TAction.OnExecute eine Methode (procedure of
  // object) erwartet, KEINE freie Prozedur. Lebt waehrend der gesamten
  // BPL-Laufzeit und wird in finalization freigegeben.
  TToolsMenuHandler = class
  public
    procedure MenuClick(Sender: TObject);
  end;

var
  // Index in der About-Box; gebraucht zum Unregister beim BPL-Unload.
  // -1 = nicht registriert (z.B. wenn IDE keine AboutBoxServices liefert).
  GAboutBoxIndex : Integer = -1;
  // Branding-HBITMAP fuer Splash + About-Box, gecached fuer BPL-Laufzeit.
  // 0 = nicht geladen (Resource fehlt oder LoadBitmap failed). Lebensdauer
  // an die BPL gekoppelt - die IDE haelt das Handle waehrend Splash + About-
  // Box, ein verfruehter DeleteObject wuerde dangling references erzeugen.
  GBrandingHBmp  : HBITMAP = 0;
  // Tools-Menu-Eintrag (TMenuItem in INTAServices.MainMenu) + die zugrunde
  // liegende TAction. Beide bei BPL-Unload freigeben sonst Dangling-Eintrag
  // im IDE-Menue bis IDE-Neustart.
  GToolsMenuItem : TMenuItem = nil;
  GToolsAction   : TAction   = nil;
  GToolsHandler  : TToolsMenuHandler = nil;
  // DAS Verzeichnis der UI-Elemente (A.3). Gebaut und gefuellt in
  // Register, freigegeben in finalization. Sein RegisterAll ist die EINE
  // Stelle, an der die Oberflaeche des Plugins entsteht - die Liste der
  // Elemente steht in uIDEAnalyserForm.AddUiElements (elf) und
  // AddExpertUiElements unten (fuenf).
  //
  // Der ABBAU (A.4) laeuft ueber TeardownUiElements: Worker-Join als
  // Barriere, dann UnregisterAll strikt RUECKWAERTS. Gerufen aus
  // Wizard.Destroy und - idempotent, als Sicherheitsnetz - erneut aus
  // finalization.
  GUiRegistry : TUiElementRegistry = nil;

procedure TToolsMenuHandler.MenuClick(Sender: TObject);
// OnExecute-Methode der TAction - identisch zum vormaligen IOTAMenuWizard.
// Execute-Pfad: zeigt das Dockable-Form.
begin
  ShowAnalyserDockableForm;
end;

function BrandingHBitmap: HBITMAP;
// Canonical Embarcadero-Pattern (OTAPI-Docs Kap. 9): LoadBitmap(HInstance,
// '<resname>') liefert HBITMAP direkt aus der BITMAP-Resource. Null wenn
// Resource fehlt - dann fallen Splash/About auf Text-only zurueck.
begin
  if GBrandingHBmp = 0 then
    GBrandingHBmp := LoadBitmap(HInstance, SCA_APP_BMP_RES);
  Result := GBrandingHBmp;
end;

procedure RegisterSplashScreen;
// Erscheint waehrend des IDE-Starts unter "Loaded plugins" im Splash.
// HBITMAP = 0: kein Icon - der Eintrag wird trotzdem als Text gerendert.
begin
  if not Assigned(SplashScreenServices) then Exit;
  SplashScreenServices.AddPluginBitmap(
    PLUGIN_TITLE + ' ' + PLUGIN_VERSION,
    BrandingHBitmap,
    False,         // IsUnregistered
    PLUGIN_LICENSE,
    '');           // SKUBuild
end;

procedure RegisterAboutBox;
// Eintrag unter Help -> About -> Plugins.
var
  Svc : IOTAAboutBoxServices;
begin
  if not Supports(BorlandIDEServices, IOTAAboutBoxServices, Svc) then Exit;
  GAboutBoxIndex := Svc.AddPluginInfo(
    PLUGIN_TITLE + ' ' + PLUGIN_VERSION,
    PLUGIN_DESC,
    BrandingHBitmap,
    False,
    PLUGIN_LICENSE,
    '');
end;

procedure UnregisterAboutBox;
var
  Svc : IOTAAboutBoxServices;
begin
  if (GAboutBoxIndex >= 0)
     and Supports(BorlandIDEServices, IOTAAboutBoxServices, Svc) then
    Svc.RemovePluginInfo(GAboutBoxIndex);
  GAboutBoxIndex := -1;
end;

// ---------------------------------------------------------------------------
// Tools-Menu-Eintrag mit Icon
// ---------------------------------------------------------------------------

function FindIDEToolsMenu(MainMenu: TMainMenu): TMenuItem;
// Suche rekursiv nach dem ToolsMenu-Item im IDE-Hauptmenue. Embarcadero
// benennt es 'ToolsMenu' (siehe OTAPI-Docs Kap. 15). Fallback bei sehr
// alten Delphi-Versionen: name='Tools1Item' o.ae. - im Zweifel via
// Top-Level-Walk nach Caption '&Tools'.
var
  i : Integer;
  M : TMenuItem;

  function WalkSub(AParent: TMenuItem): TMenuItem;
  var
    k : Integer;
  begin
    Result := nil;
    for k := 0 to AParent.Count - 1 do
    begin
      if SameText(AParent[k].Name, 'ToolsMenu') then Exit(AParent[k]);
      Result := WalkSub(AParent[k]);
      if Result <> nil then Exit;
    end;
  end;

begin
  Result := nil;
  if not Assigned(MainMenu) then Exit;
  // Erste Welle: rekursiver Name-Match auf 'ToolsMenu'.
  for i := 0 to MainMenu.Items.Count - 1 do
  begin
    M := MainMenu.Items[i];
    if SameText(M.Name, 'ToolsMenu') then Exit(M);
    Result := WalkSub(M);
    if Result <> nil then Exit;
  end;
  // Fallback: Top-Level nach Caption '&Tools' / 'Tools' suchen.
  for i := 0 to MainMenu.Items.Count - 1 do
  begin
    M := MainMenu.Items[i];
    if SameText(M.Caption, '&Tools') or SameText(M.Caption, 'Tools') then
      Exit(M);
  end;
end;

procedure RegisterToolsMenuItem;
// 1) BMP-Resource laden + in TImageList -> INTAServices.AddImages liefert
//    den IDE-globalen ImageIndex.
// 2) TAction mit OnExecute + ImageIndex erzeugen.
// 3) TMenuItem mit der Action ans Ende des ToolsMenu haengen.
// Fehlerpfade still: wenn AddImages oder FindIDEToolsMenu nichts liefert,
// kein Menue-Eintrag - das Plugin bleibt aber ueber den Splash erreichbar.
var
  NTAS       : INTAServices;
  IL         : TImageList;
  BM         : TBitmap;
  ImageIndex : Integer;
  ToolsMenu  : TMenuItem;
begin
  if not Supports(BorlandIDEServices, INTAServices, NTAS) then Exit;
  ToolsMenu := FindIDEToolsMenu(NTAS.MainMenu);
  if not Assigned(ToolsMenu) then Exit;

  ImageIndex := -1;
  // ImageList nur als Transport-Vehikel - AddImages kopiert intern.
  IL := TImageList.Create(nil);
  try
    BM := TBitmap.Create;
    try
      try
        BM.LoadFromResourceName(HInstance, SCA_APP_BMP16_RES);
        // clWhite -> transparent (24-bit BMP hat keinen Alpha-Channel,
        // wir mappen den weissen Hintergrund per Mask zu Transparenz).
        IL.AddMasked(BM, clWhite);
        ImageIndex := NTAS.AddImages(IL);
      except
        // Resource-Load oder AddImages fehlgeschlagen - ImageIndex bleibt
        // -1, MenuItem laeuft ohne Icon (immer noch besser als kein Eintrag).
      end;
    finally
      BM.Free;
    end;
  finally
    IL.Free;
  end;

  // TAction in der IDE-eigenen ActionList registrieren (Wichtig - sonst
  // gilt der ShortCut-Code nicht und das ImageIndex-Mapping greift nicht).
  // OnExecute ist TNotifyEvent (procedure of object) - braucht eine
  // Methode an einer Instanz, nicht eine freie Prozedur. Daher der
  // GToolsHandler-Wrapper.
  if GToolsHandler = nil then
    GToolsHandler := TToolsMenuHandler.Create;
  GToolsAction := TAction.Create(nil);
  GToolsAction.ActionList := NTAS.ActionList;
  GToolsAction.Caption    := PLUGIN_TITLE;
  GToolsAction.OnExecute  := GToolsHandler.MenuClick;
  GToolsAction.Hint       := PLUGIN_DESC;
  GToolsAction.Category   := 'SCA';
  if ImageIndex >= 0 then
    GToolsAction.ImageIndex := ImageIndex;

  GToolsMenuItem := TMenuItem.Create(NTAS.MainMenu);
  GToolsMenuItem.Action := GToolsAction;
  GToolsMenuItem.Name   := 'SCAToolsMenuItem';
  ToolsMenu.Add(GToolsMenuItem);
end;

procedure UnregisterToolsMenuItem;
// MenuItem zuerst (sonst Dangling-Reference im IDE-Menue), dann Action,
// dann Handler. Action darf NUR freigegeben werden NACHDEM MenuItem keine
// Referenz mehr haelt - sonst AV beim naechsten IDE-Repaint.
begin
  if Assigned(GToolsMenuItem) then
  begin
    GToolsMenuItem.Free;        // entfernt aus dem Parent automatisch
    GToolsMenuItem := nil;
  end;
  if Assigned(GToolsAction) then
  begin
    GToolsAction.Free;
    GToolsAction := nil;
  end;
  if Assigned(GToolsHandler) then
  begin
    GToolsHandler.Free;
    GToolsHandler := nil;
  end;
end;

procedure UiRegistryLog(const AMessage: string);
// Die EINE Ausgabestelle der Registry-Diagnose. Immer aktiv, nie hinter
// {$IFDEF DEBUG} - bei CnWizards verschwindet im Release ein Element
// spurlos, dessen Konstruktor scheitert (Fremdvergleich, Konzept §3.3).
// OutputDebugString ist im Normalbetrieb ein No-op und kostet nichts,
// solange kein Debugger mitliest.
begin
  // noinspection DebugOutput
  OutputDebugString(PChar('SCA-UI ' + AMessage));
end;

procedure TeardownUiElements;
// A.4: DER Abbau der Plugin-Oberflaeche - strikt rueckwaerts, aus der
// Datenstruktur statt von Hand. Idempotent: der zweite Aufruf (aus
// finalization, als Sicherheitsnetz falls die IDE den Wizard nie
// freigibt) findet eine leere Abmeldeliste vor und tut nichts.
//
// DIE BARRIERE ZUERST, und zwar ausserhalb der Registry: WaitFor pumpt
// CheckSynchronize, waehrend des Joins laufen gequeuete Worker-Closures
// also noch aus - und die duerfen auf alles treffen (Highlighter,
// Overlay, Frame). Der Join muss deshalb laufen, solange noch ALLES
// lebt; erst danach darf rueckwaerts abgebaut werden. Vor A.4 hing der
// Join mitten in der Abbausequenz - das ging nur gut, weil die damals
// vorwaerts lief und der Highlighter zufaellig noch stand.
//
// Was sich gegenueber der gemessenen Legacy-Reihenfolge aendert
// (Referenz: Protokoll 2026-08-10, Abnahme = Messung wiederholen):
//   * ToolsMenuItem und AboutBox fallen jetzt ZUERST statt zuletzt in
//     der finalization - zu einem Zeitpunkt, an dem die IDE-ActionList
//     sicher noch lebt. GExperts musste seinen Menue-Manager in der
//     finalization absichtlich LECKEN, weil die ActionList dort schon
//     tot war; genau dieses Fenster verlassen wir.
//   * FindingsProperties faellt weiterhin frueh (vor DockForm/Editor-
//     Layer) - sein EditServices-Notifier ist weg, bevor der Frame
//     stirbt, wie es der alte Wizard-Destruktor-Kommentar verlangte.
//   * Der Editor-Layer faellt jetzt VOR dem DockForm (Umkehrung),
//     WatchMode -> Overlay -> Gluehbirne (EditorBulb, seit 2026-10-08) ->
//     Highlighter. Die Birne faellt VOR dem Highlighter, weil dessen
//     Editor-Notifier ihre Ereignisse liefert; ihre finalization in
//     uIDEFindingBulb ist nur das Netz, falls dieser Abbau nie lief.
//     Nach der Barriere ist der Hintergrund still; die Unregister-
//     Prozeduren sind einzeln idempotent und gegeneinander per
//     Assigned-Waechter abgesichert.
begin
  if not Assigned(GUiRegistry) then Exit;
  JoinAllBulkWorkers;
  GUiRegistry.UnregisterAll;
end;

procedure RegisterWizardElement;
// Adapter-Huelle: RegisterPackageWizard braucht die frische Instanz als
// Argument, deshalb passt der Aufruf nicht direkt in eine TUiElementProc.
begin
  RegisterPackageWizard(TStaticCodeAnalyserExpert.Create);
end;

function CompilerMessagesEnabled: TUiElementEnabledFunc;
// Element CompilerMessages (Editorhilfen fuer Compiler-Meldungen) ist seit
// 2026-12-19 Standard AN wie alle Elemente (vorher AUS bis Stufe 0 gruen);
// aus mit [UI] Element.CompilerMessages=0. SCA_COMPILER_MESSAGES=1 im
// IDE-Prozess erzwingt es weiter auch gegen ein =0 in der analyser.ini.
// Eigene Funktion, weil AddExpertUiElements verschachtelte Routinen hat.
var
  FromIni : TUiElementEnabledFunc;
begin
  FromIni := UiElementEnabledFromIni('CompilerMessages', True);
  Result :=
    function: Boolean
    begin
      Result := CompilerMessagesForcedByEnvironment
        or (Assigned(FromIni) and FromIni());
    end;
end;

procedure AddExpertUiElements(ARegistry: TUiElementRegistry);
// Die fuenf Elemente dieser Unit bzw. der Nachbar-Units, SortKeys in der
// am 2026-08-10 gemessenen Reihenfolge hinter den elf Elementen aus
// uIDEAnalyserForm.AddUiElements (deren Schluessel enden bei 90);
// CompilerMessages (2026-12-17) davor auf 100.
const
  SK_COMPILER_MSGS  = 100;
  SK_FINDINGS_PROPS = 110;
  SK_PACKAGE_WIZARD = 120;
  SK_ABOUT_BOX      = 130;
  SK_TOOLS_MENU     = 140;

  procedure AddEl(const AName: string; ASortKey: Integer;
    const AReg, AUnreg: TUiElementProc);
  // Wie in uIDEAnalyserForm.AddUiElements: Element und Not-Aus-Schalter
  // (A.5) an EINEM Namen - beide koennen nicht auseinanderlaufen.
  begin
    ARegistry.Add(TDelegatedUiElement.Create(AName, ASortKey, AReg, AUnreg,
      UiElementEnabledFromIni(AName)));
  end;

begin
  // Leser der Compiler-Meldungen: IOTACompileNotifier + Hilfsfenster,
  // haengt an keinem anderen Element. Standard AN, s. CompilerMessagesEnabled.
  ARegistry.Add(TDelegatedUiElement.Create('CompilerMessages',
    SK_COMPILER_MSGS, RegisterCompilerMessages, UnregisterCompilerMessages,
    CompilerMessagesEnabled()));  // () - die Funktion LIEFERT den Schalter
  // Findings-Properties-Panel: registriert NACH dem WatchMode-Element
  // (SortKey 50), damit GWatchMode schon lebt - der Wrapper-FrameCreated
  // subscribed GWatchMode.SubscribeFindings beim ersten Dock-Open. Die
  // Abhaengigkeit stand frueher nur als Kommentar an einer Aufrufzeile;
  // jetzt haengt sie an der Position des Elements.
  AddEl('FindingsProperties', SK_FINDINGS_PROPS,
    RegisterFindingsPropertiesDockableForm,
    UnregisterFindingsPropertiesDockableForm);
  // Der Wizard ist BEWUSST nicht abschaltbar (keine Enabled-Funktion,
  // absichtlich NICHT ueber AddEl): sein Destroy ist der Ausloeser des
  // ganzen Abbaus. Ein abgeschalteter Wizard waere ein Leck aller anderen
  // Elemente.
  ARegistry.Add(TDelegatedUiElement.Create(
    'PackageWizard', SK_PACKAGE_WIZARD,
    RegisterWizardElement,
    nil));  // Abbau gehoert der IDE: sie gibt den Wizard frei
  AddEl('AboutBox', SK_ABOUT_BOX,
    RegisterAboutBox, UnregisterAboutBox);
  AddEl('ToolsMenuItem', SK_TOOLS_MENU,
    RegisterToolsMenuItem, UnregisterToolsMenuItem);
end;

procedure Register;
// Seit A.3 die EINE Stelle, an der die Plugin-Oberflaeche entsteht:
// sechzehn Elemente, sortiert nach SortKey, jedes einzeln gekapselt.
// Die Reihenfolge ist die am 2026-08-10 gemessene (Messung 0.5).
var
  Order : string;
begin
  if not Assigned(GUiRegistry) then
  begin
    GUiRegistry := TUiElementRegistry.Create;
  end;

  // Waechter gegen doppeltes BEFUELLEN, nicht nur doppeltes Erzeugen: die
  // IDE ruft Register vertragsgemaess genau einmal pro Paketladen, aber
  // ein zweiter Aufruf wuerde alle sechzehn Elemente erneut adden und
  // registrieren - doppeltes Dockfenster, doppelter Menuepunkt. Der
  // Einzeiler macht aus der Annahme eine Zusicherung; der Protokolleintrag
  // macht den Verstoss sichtbar statt ihn still zu schlucken.
  if GUiRegistry.Count > 0 then
  begin
    UiRegistryLog('Register erneut gerufen - ignoriert, Elemente stehen schon');
    Exit;
  end;

  GUiRegistry.OnLog := UiRegistryLog;

  uIDEAnalyserForm.AddUiElements(GUiRegistry);
  AddExpertUiElements(GUiRegistry);
  GUiRegistry.RegisterAll;

  // Die tatsaechliche Reihenfolge einmal ausgeben - dauerhafte Diagnose,
  // kein Provisorium: damit ist ohne Sonde pruefbar, in welcher Folge die
  // Elemente angemeldet wurden (Referenz: Protokoll vom 2026-08-10).
  Order := string.Join(' -> ', GUiRegistry.NamesInRegisterOrder);
  UiRegistryLog('Anmeldereihenfolge: ' + Order);
end;

{ TStaticCodeAnalyserExpert }

destructor TStaticCodeAnalyserExpert.Destroy;
begin
  // A.4: ein Aufruf statt zweier Legacy-Sequenzen. Reihenfolge und
  // Begruendung stehen an TeardownUiElements.
  TeardownUiElements;
  inherited;
end;

function TStaticCodeAnalyserExpert.GetIDString: string;
begin
  Result := 'StaticCodeAnalyser';
end;

function TStaticCodeAnalyserExpert.GetName: string;
begin
  Result := 'Static Code Analysis';
end;

function TStaticCodeAnalyserExpert.GetState: TWizardState;
begin
  Result := [wsEnabled];
end;

procedure TStaticCodeAnalyserExpert.Execute;
begin
  ShowAnalyserDockableForm;
end;

initialization
  // Splash-Screen-Eintrag: muss in initialization stehen, NICHT in Register -
  // Register feuert nach Komponenten-Registrierung, da ist der Splash i.d.R.
  // schon weg. initialization feuert beim BPL-Load - bei "Load on Startup"-
  // Packages waehrend der IDE-Start-Sequenz, also rechtzeitig fuer den Splash.
  RegisterSplashScreen;

finalization
  // A.4: Sicherheitsnetz. Im Normalfall hat Wizard.Destroy den Abbau
  // laengst erledigt (gemessen: finalization folgt 2 ms darauf) und
  // dieser Aufruf findet eine leere Abmeldeliste vor. Gibt die IDE den
  // Wizard aber nie frei, ist das hier die letzte Gelegenheit, die
  // Elemente abzumelden - spaeter waere Paket-Code weg.
  TeardownUiElements;
  // Branding-HBITMAP erst NACH dem Abbau freigeben - die IDE haelt das
  // Handle waehrend des AboutBox/Splash-Lifecycle, und der Abbau meldet
  // die AboutBox ab.
  if GBrandingHBmp <> 0 then
  begin
    DeleteObject(GBrandingHBmp);
    GBrandingHBmp := 0;
  end;
  // Das Verzeichnis zuletzt: sein Destroy meldet BEWUSST nichts ab
  // (dokumentiert an TUiElementRegistry.Destroy) - abgemeldet hat der
  // TeardownUiElements-Aufruf oben.
  FreeAndNil(GUiRegistry);
end.
