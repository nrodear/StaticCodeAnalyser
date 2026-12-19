unit uRuleCatalog;

// Single Source of Truth fuer alle Detector-Rule-Metadaten. Liest
// rules/sca-rules.json beim ersten Zugriff (lazy) und stellt typisierte
// Lookups bereit.
//
// Verwendung:
//   Meta := TRuleCatalog.GetRuleCanonical(fkMemoryLeak);      // immer Englisch
//   Meta := TRuleCatalog.GetRule(fkMemoryLeak, 'de');         // Anzeige-Sprache
//   WriteLn(Meta.ID, ' ', Meta.Name);
//
// SPRACH-TRENNUNG (2026-08-19): GetRuleCanonical liefert IMMER die
// englischen Katalogtexte - SARIF, Sonar und alles andere, was Maschinen
// lesen, ruft ausschliesslich diese Seite (GitHub Code Scanning hasht den
// Meldetext in den Dedup-Fingerprint; eine Uebersetzung dort liesse jeden
// Alert als neu erscheinen). GetRule(K, Lang) legt die Felder eines
// Sprach-Overlays (rules/sca-rules.<lang>.json bzw. die einkompilierte
// Tabelle) UEBER DIE RECORD-KOPIE; FRules selbst bleibt englisch und wird
// nach dem Laden nie mutiert.
//
// Konsistenz: pro TFindingKind muss genau ein Eintrag in der JSON
// existieren - der Konsistenz-Test in uTestRuleCatalog stellt das sicher.
//
// File-Lookup-Reihenfolge (Details in FindRulesFile; die Overlays
// sca-rules.<lang>.json nutzen dieselbe Kette, nur ohne Schritt 1):
//   1. Pfad in TRuleCatalog.JsonFilePath (Override, NUR der Katalog)
//   2. Aufwaertswalk ab dem Exe-Verzeichnis, bis 8 Ebenen: rules\...
//   3. derselbe Walk ab dem Modul-Verzeichnis (HInstance) - im
//      IDE-Plugin das BPL-Verzeichnis, nicht bds.exe
//   4. %APPDATA%\StaticCodeAnalyser\rules\...
// Wenn keine Datei gefunden wird: TRuleCatalog liefert minimale
// Fallback-Metadaten (ID = 'SCAxxx', Name = KindName) damit der Code
// nicht crashed - Tools wie SARIF-Export funktionieren weiter, nur
// ohne reichhaltige Beschreibungen.

interface

uses
  {$IFDEF POSIX}
  Posix.Unistd,  // ZUERST: SysUtils.DeleteFile/RenameFile sind unter POSIX inline
  {$ENDIF}            // (H2443); dahinter gewinnt z. B. SysUtils.Sleep gegen libc sleep
  System.SysUtils, System.Classes, System.Generics.Collections,
  uSCAConsts;

type
  // SonarQube MQR (Multi-Quality-Rating) Klassifikation. Die Werte werden
  // direkt aus rules/sca-rules.json (cleanCodeAttribute + impacts) geladen
  // und sind Voraussetzung fuer den Sonar Generic Issue Export. SARIF
  // kennt MQR nicht und ignoriert diese Felder.
  TSonarSoftwareQuality = (
    sqSecurity,         // Sicherheits-relevant (Injection, Creds, ...)
    sqReliability,      // Korrektheits-relevant (Crashes, Datenverlust)
    sqMaintainability   // Wartbarkeit (Lesbarkeit, Dead Code, Duplikation)
  );

  TSonarImpactSeverity = (
    isBlocker,          // Blockiert Release / Production
    isHigh,
    isMedium,
    isLow,
    isInfo              // Reine Info, kein Aufwands-Mass
  );

  TSonarImpact = record
    SoftwareQuality : TSonarSoftwareQuality;
    Severity        : TSonarImpactSeverity;
  end;

  // Ein Eintrag der Editorhilfen einer Regel (Katalogfeld "editorHelps",
  // Nico 2026-10-28): EIN Menueeintrag einer Code-Aktion zum Fund. Die CLI
  // linkt reDelphix nicht - der Katalog sagt dem SARIF-Export, welche
  // Hilfen es gibt; tools/gen-quickfix-doc.py --check haelt die Liste
  // deckungsgleich mit FIX_ROWS und den Rezepten von reDelphix.
  TRuleEditorHelp = record
    Id     : string;   // 'SCA017' (erster Eintrag), 'SCA017.2' (zweiter)
    Effect : string;   // 'same' | 'changes' | 'depends' | 'template'
    Slug   : string;   // Kurzname aus dem englischen Menuetext
  end;

  TRuleMeta = record
    ID                 : string;        // 'SCA001'
    Kind               : TFindingKind;
    Name               : string;        // 'Object created without try/finally'
    ShortDescription   : string;
    FullDescription    : string;
    DefaultSeverity    : TLeakSeverity;
    FindingType        : TFindingType;
    Tags               : TArray<string>;
    CWE                : TArray<string>;
    OWASP              : TArray<string>;
    ConfigKey          : string;
    DetectorUnit       : string;
    GoodExample        : string;
    BadExample         : string;
    // SonarQube MQR-Felder. Leer/nil wenn Rule nicht gemappt - der
    // Sonar-Generic-Issue-Exporter (uExportSonarGeneric, TODO P1) faellt
    // dann auf Sonar-Defaults zurueck. Test in uTestRuleCatalog
    // EveryFindingKindHasMqrMapping enforced dass alle Kinds gemappt sind.
    CleanCodeAttribute : string;        // 'LAWFUL'/'LOGICAL'/'FOCUSED'/...
    Impacts            : TArray<TSonarImpact>;
    // Quellstellen-Dienst (Konzept_SourceRefactor_Quellstellen Abschnitt 4):
    // worauf die Funde dieser Regel ankern und ob ein Umschreiber auf ihrem
    // Signal schreiben darf. Reine Datenseite - kein Detektor liest das.
    //   Anchor : 'statement' | 'assign' | 'call' | 'assign-or-call'
    //            | 'uses-item'; leer = nicht angegeben (wie 'statement').
    //            'uses-item' ist RESERVIERT: keine Regel fuehrt ihn, kein
    //            Konsument wertet ihn aus. reDelphix unterscheidet nur
    //            'assign' und 'call', jeder andere Wert sucht beides.
    //   FixMode: 'none' | 'assisted' | 'auto'; leer = nicht angegeben.
    //            'assisted': ein Modul bietet Vorlage/Vorschau an, schreibt
    //            nie; 'auto': es darf schreiben. Leer: die Rezepte auf der
    //            Anweisung (Format()/SQL) bieten nichts an, zeilenbasierte
    //            Hilfen eines Moduls entscheiden selbst. 'none' AUSDRUECKLICH
    //            schaltet jede Schreibhilfe auf dem Signal dieser Regel ab
    //            (Review reDelphiX nach Bereichen 2026-10-10, Minor 5).
    // Immer leer oder einer dieser Werte, klein geschrieben: der Lader
    // nimmt nur einen bekannten JSON-String, alles andere wird leer.
    // Leer kommt dann aus der einkompilierten Tabelle (uRuleCatalogData.inc,
    // Minor 40) - eine aeltere Katalogdatei ohne die zwei Felder schaltet
    // einen Umschreiber also nicht still ab. Abschalten geht ausdruecklich
    // mit fixMode 'none'.
    Anchor             : string;
    FixMode            : string;
    // Hat ein IDE-Modul fuer die Funde dieser Regel eine Editorhilfe (eine
    // Ersetzung im Editor: reDelphix-Gluehbirne, Ctrl+Alt+F)? Nur fuer
    // Berichte (HTML: QF-Badge, Filter Quick-Wins) - ob die Hilfe an einem
    // Fund greift, entscheidet das Modul. Fehlt das Feld in der Datei oder
    // ist es kein Boolean: der einkompilierte Wert (wie anchor/fixMode).
    // reDelphix.Test haelt es deckungsgleich mit den Hilfen des Moduls
    // (Beschluss 2026-10-10; vorher fragte der Bericht uQuickFix).
    EditorHelp         : Boolean;
    // Die Hilfen dahinter, je Menueeintrag einer (s. TRuleEditorHelp) -
    // Quelle des SARIF-Felds properties.editorHelp. Invariante: nicht
    // leer nur bei EditorHelp (fixMode 'none' und editorHelp false leeren
    // sie); fehlt das Feld in der Datei oder ist es unbrauchbar, der
    // einkompilierte Wert (wie editorHelp).
    EditorHelps        : TArray<TRuleEditorHelp>;
  end;

  // Uebersetzbare Textfelder einer Regel - der Inhalt eines Sprach-Overlays
  // (rules/sca-rules.<lang>.json, Schema sca-rules.overlay.schema.json).
  // Ein leeres Feld bedeutet: englischer Rueckfall, kein Fehler.
  TRuleTextOverlay = record
    Name             : string;
    ShortDescription : string;
    FullDescription  : string;
  end;

  // Rule-ID ('SCA001') -> uebersetzte Felder EINER Sprache. Jeder
  // Zugriff auf den Cache UND seine Maps laeuft unter dem Katalog-
  // Monitor FGuard - Vertrag und Begruendung s. EnsureOverlay.
  TOverlayMap = TDictionary<string, TRuleTextOverlay>;

  TRuleCatalog = class
  strict private
    class var FRules        : TDictionary<TFindingKind, TRuleMeta>;
    class var FRulesByID    : TDictionary<string, TRuleMeta>;
    class var FProfiles     : TDictionary<string, TFindingKinds>;
    // Merkliste der EINGEBAUTEN Profilnamen, gefuellt direkt nach dem
    // Laden des ausgelieferten Katalogs. Alles, was danach dazukommt,
    // ist ein eigenes Profil des Anwenders. Diese Unterscheidung
    // entscheidet zweierlei: was das Profil-Fenster schreibgeschuetzt
    // zeigt, und was in profiles.json geschrieben wird.
    class var FBuiltIn      : TDictionary<string, Boolean>;
    class var FUserProfPath : string;
    class var FLoaded       : Boolean;
    class var FJsonFilePath : string;
    class var FToolName     : string;
    class var FToolVersion  : string;
    class var FToolUri      : string;
    // Overlay-Infrastruktur (2026-08-19). FResolvedJsonPath haelt fest, WO
    // der Katalog gefunden wurde - die Overlays suchen zuerst dort, damit
    // Katalog und Uebersetzung nicht aus zwei Ablagen kommen.
    // FCatalogVersion ist Root.version der JSON ('1.5') fuer die
    // basedOn-Drift-Warnung. FOverlays cached eine Map je Sprache,
    // Befuellung unter TMonitor, auch negativ (leere Map = "keine
    // Uebersetzung vorhanden", sonst greift jeder Fund auf die Platte).
    class var FResolvedJsonPath : string;
    class var FCatalogVersion   : string;
    class var FOverlays         : TObjectDictionary<string, TOverlayMap>;
    // EIN Monitor fuer Katalog, Profile UND Overlays (Review Bereich C
    // Engine-Kern, Blocker 2, 2026-10-14). Vorher lief nur FOverlays
    // unter TMonitor(FOverlays), Reload leerte FRules/FProfiles ohne
    // Sperre - und Reload ruft nicht nur der Test, sondern auch das
    // Profil-Fenster (uProfileViewer 'Neu laden'), waehrend Worker eines
    // Massenscans GetRuleCanonical/GetProfile lesen (Dictionary-Lesen
    // waehrend Clear: AV oder Fallback-Metadaten im SARIF). Jeder
    // oeffentliche Zugriff haelt diesen Monitor von EnsureLoaded bis zur
    // Kopie des Ergebnisses; TMonitor ist reentrant, verschachtelte
    // Katalogzugriffe (GetRule -> GetRuleCanonical -> ApplyOverlayTo ->
    // EnsureOverlay -> EnsureLoaded) kosten nur den Zaehler. Ein
    // einziger Monitor statt zweier: so gibt es keine Sperr-Reihenfolge,
    // die Reload (Katalog, dann Overlays) und ApplyOverlayTo (Overlays,
    // dann Katalog) gegeneinander verklemmen koennte. Unkontent kostet
    // Enter/Exit wenige Nanosekunden; je Fund laeuft er nur in den
    // Exportern (ResolvedRuleId) und in der HTML-Fundzeile (GetRule) -
    // die Detektoren selbst (TLeakFinding.SetKind liest KIND_META)
    // beruehren den Katalog nicht.
    // Lebensdauer: Init bis Done (initialization/finalization). Danach
    // ist FGuard nil, und JEDER Zugriff - Reload eingeschlossen - ist ein
    // Programmierfehler wie der Zugriff auf ein freigegebenes Objekt;
    // keine Methode faengt das ab (vorher tat es nur Reload, still).
    class var FGuard            : TObject;
    // Projekt-Profile (Nico-Entscheid 2026-11-07): <Wurzel>\.sca\
    // profiles.json kommt zu Katalog und eigenen Profilen dazu.
    // FProjectRoot ist die normalisierte Wurzel ('' = keine), sie
    // ueberlebt Reload - das Profil-Fenster liest mit 'Neu laden' auch
    // die Projektdatei neu. FProjectNames merkt, welche Eintraege in
    // FProfiles aus der Projektdatei stammen (Projekt-Profile werden nie
    // geschrieben). FShadowedUser haelt eigene Profile, die ein
    // gleichnamiges Projekt-Profil verdeckt - sie muessen beim
    // Schreiben von profiles.json erhalten bleiben und kehren zurueck,
    // wenn die Wurzel wechselt. FProjectNotes sind die Hinweise des
    // letzten Ladens (kaputte Datei, Namenskollision) fuer den Aufrufer.
    class var FProjectRoot      : string;
    class var FProjectNames     : TDictionary<string, Boolean>;
    class var FShadowedUser     : TDictionary<string, TFindingKinds>;
    class var FProjectNotes     : TArray<string>;
    class procedure EnsureLoaded; static;
    class procedure LoadFromJsonFile(const FileName: string); static;
    // Der Profile-Block der Katalogdatei samt 'default'-Garantie. Nimmt
    // Name -> Token-Liste als Strings (die JSON-Seite liest die
    // Unit-Funktion ProfileListenVon), aus demselben Grund wie
    // ParseProfileTokens: kein JSON-Typ in der Klassendeklaration.
    class procedure LoadProfiles(
      const AProfiles: TArray<TPair<string, TArray<string>>>); static;
    class procedure LoadFallback; static;
    class function FindJsonFile: string; static;
    class function AllKinds: TFindingKinds; static;
    class function MakeFallbackMeta(K: TFindingKind): TRuleMeta; static;
    class function ParseProfileTokens(const ATokens: TArray<string>): TFindingKinds; static;
    class procedure LoadUserProfiles; static;
    class procedure LoadProjectProfiles; static;
    class procedure AdoptProjectProfile(const AName, AFile: string;
      const AKinds: TFindingKinds); static;
    class procedure DropProjectProfiles; static;
    class procedure AddProjectNote(const ANote: string); static;
    class function ProfileNamesKey: string; static;
    class function WriteUserProfiles(out AError: string): Boolean; static;
    class function FindRulesFile(const ARelName: string): string; static;
    class function FindOverlayFile(const ANorm: string): string; static;
    class function EnsureOverlay(const ANorm: string): TOverlayMap; static;
    class function LoadOverlayFile(const AFileName: string): TOverlayMap; static;
    class function EmbeddedOverlay(const ANorm: string): TOverlayMap; static;
    class procedure ApplyOverlayTo(var Meta: TRuleMeta; const ALang: string); static;
  public
    // Optional: Caller-seitig den Pfad ueberschreiben (z.B. Tests).
    // Muss VOR dem ersten GetRule-Call gesetzt werden.
    class property JsonFilePath: string read FJsonFilePath write FJsonFilePath;

    // Tool-Info aus JSON (fuer SARIF tool.driver-Block).
    class function ToolName    : string; static;
    class function ToolVersion : string; static;
    class function ToolUri     : string; static;

    // KANONISCH = immer Englisch. Fuer alles, was MASCHINEN lesen: SARIF,
    // Sonar, Baseline, Severity-Gates. Die Umbenennung (2026-08-19, vorher
    // GetRule) ist Absicht: die lokalisierte GetRule hat ZWEI Parameter,
    // damit beim Umbau JEDE Alt-Stelle zum Compile-Fehler wurde und einmal
    // bewusst kanonisch/lokalisiert entschieden ist. Eine GetRuleLocalized
    // DANEBEN haette den SARIF-Pfad still auf der falschen Seite gelassen.
    // Niemals nil - bei fehlendem Eintrag kommen Fallback-Werte.
    class function GetRuleCanonical(K: TFindingKind): TRuleMeta; static;

    // Kanonischer ID-Lookup (case-sensitive, 'SCA001'). False = unbekannt.
    class function GetRuleByIDCanonical(const ID: string; out Meta: TRuleMeta): Boolean; static;

    // LOKALISIERT fuer Anzeige-Publikum: die kanonische Regel mit den
    // Feldern des Sprach-Overlays darueber (Name, ShortDescription;
    // FullDescription nur, falls je uebersetzt). Fehlendes Overlay oder
    // Feld faellt still auf Englisch zurueck. Der Sprachcode laeuft durch
    // uLocalization.NormalizeLangCode ('de-DE' -> 'de') - dieselbe
    // Normalisierung wie SetLanguage, keine zweite. ABSICHTLICH kein
    // Default-Argument mit CurrentLanguage: SARIF/Sonar duerfen nie an
    // einer globalen Sprachvariablen haengen, und die Katalog-Tests
    // wuerden sonst reihenfolgeabhaengig gegen fremde Fixtures.
    class function GetRule(K: TFindingKind; const ALang: string): TRuleMeta; static;
    class function GetRuleByID(const ID, ALang: string; out Meta: TRuleMeta): Boolean; static;

    // Iteriere alle bekannten Rules (Reihenfolge = TFindingKind ordinal).
    // BLEIBT KANONISCH: einziger Massen-Konsument ist der SARIF-rules[]-
    // Block, und der muss englisch sein.
    class procedure ForEach(AProc: TProc<TRuleMeta>); static;
    // Zahl der geladenen Regeln. Mit Katalogdatei: die Eintraege, deren
    // 'kind' dieses Binary kennt (unbekannte werden uebersprungen); im
    // Fallback: alle TFindingKind-Werte. Fuer den SARIF-rules[]-Block
    // und die Konsistenz-Tests.
    class function Count: Integer; static;

    // Liefert die Kind-Menge fuer ein Profile aus profiles.<Name> in der
    // JSON. '*' im Array expandiert zu allen TFindingKind-Werten, weitere
    // Eintraege nach '*' werden additiv hinzugefuegt. Unbekanntes Profile
    // -> liefert AllKinds (kein Filter) + OutputDebugString-Warnung.
    // 'default' liefert immer AllKinds, auch wenn nicht im JSON definiert.
    class function GetProfile(const Name: string): TFindingKinds; static;

    // Liste aller bekannten Profile-Namen (fuer UI-Dropdowns, Tests).
    // Enthaelt eingebaute, eigene UND die Projekt-Profile der aktuellen
    // Wurzel (UseProjectRoot) - ein selbst angelegtes Profil soll im
    // Combo stehen und mit --profile funktionieren.
    class function ProfileNames: TArray<string>; static;

    // ---- Eigene Profile (2026-08-24) ------------------------------------
    // Die eingebauten stammen aus rules/sca-rules.json und werden bei
    // jedem Update ueberschrieben - deshalb sind sie unveraenderlich.
    // Eigene liegen daneben in profiles.json im Konfigverzeichnis und
    // ueberleben ein Update.
    // True fuer einen Profilnamen, den der ausgelieferte Katalog (bzw. der
    // Fallback) mitbringt - case-insensitiv wie alle Profilnamen (G5-4),
    // getrimmt. Solche Profile zeigt das Profil-Fenster schreibgeschuetzt,
    // SaveUserProfile/DeleteUserProfile weisen sie ab.
    class function IsBuiltInProfile(const AName: string): Boolean; static;
    class function UserProfilesFilePath: string; static;
    /// <summary>Liest eine Profildatei nach ADest, OHNE etwas zu
    /// uebernehmen. Damit kann eine Oberflaeche eine fremde Datei
    /// zeigen und den Anwender entscheiden lassen, bevor irgendetwas
    /// gespeichert wird.</summary>
    /// <remarks>Nimmt beide Formen: die volle Datei ({"profiles":{...}})
    /// und die blosse Abbildung Name -> Token-Liste. Ein von Hand
    /// weitergereichtes Regelwerk kommt mal so, mal so.</remarks>
    class function ReadProfilesFile(const AFileName: string;
      ADest: TDictionary<string, TFindingKinds>;
      out AError: string): Boolean; static;
    // Legt an oder ueberschreibt ein EIGENES Profil. Verweigert jeden
    // Namen, den der ausgelieferte Katalog schon fuehrt, und jeden Namen
    // eines Projekt-Profils der aktuellen Wurzel (die gehoeren der
    // Projektdatei). False + AError bei ungueltigem oder so belegtem
    // Namen und bei Schreibfehler.
    class function SaveUserProfile(const AName: string;
      const AKinds: TFindingKinds; out AError: string): Boolean; static;
    // Loescht ein EIGENES Profil aus Speicher und profiles.json. False +
    // AError bei eingebautem, unbekanntem oder Projekt-Profil-Namen und
    // bei Schreibfehler
    // (dann bleibt das Profil im Speicher - die Datei ist die Wahrheit).
    class function DeleteUserProfile(const AName: string;
      out AError: string): Boolean; static;
    // Nur fuer Tests: Ablageort umbiegen. Vor dem ersten Zugriff setzen.
    class property UserProfilesPath: string
      read FUserProfPath write FUserProfPath;

    // ---- Projekt-Profile (2026-11-07) -----------------------------------
    // Ein Projekt bringt seine Profile in <Wurzel>\.sca\profiles.json mit
    // (dasselbe Format wie die eigene profiles.json) - so laeuft z. B.
    // ein Demo-Projekt auf jedem Rechner und im CI mit demselben Profil,
    // ohne dass jemand etwas importiert. Die Konsumenten liefern nur die
    // Wurzel; Laden, Kollisionen und Hinweise liegen hier.

    /// <summary>Setzt die Projektwurzel und laedt deren
    /// .sca\profiles.json zu den eingebauten und eigenen Profilen dazu.
    /// Die Projekt-Profile der vorigen Wurzel fallen dabei weg.</summary>
    /// <remarks>ARoot darf ein Ordner oder eine Datei sein (.dproj,
    /// .groupproj, .pas - dann zaehlt ihr Ordner); '' heisst "kein
    /// Projekt". Gesucht wird nur in der Wurzel selbst, nicht aufwaerts.
    /// Eingebaute Namen bleiben reserviert (Hinweis, Eintrag ignoriert);
    /// bei gleichem Namen gewinnt das Projekt-Profil gegen das eigene
    /// (Hinweis) - das eigene geht dabei nicht verloren, es bleibt in
    /// profiles.json und gilt wieder, sobald die Wurzel wechselt. Eine fehlende Datei
    /// aendert nichts, eine kaputte kostet nur die Projekt-Profile
    /// (Hinweis, keine Exception). Die Hinweise liefert
    /// ProjectProfileNotes. Liest die Datei bei jedem Aufruf neu -
    /// eine von Hand geaenderte Datei wirkt beim naechsten Lauf.
    /// Result: True, wenn sich die Menge der Profilnamen geaendert hat
    /// (ein Profil-Combo muss dann neu befuellt werden).</remarks>
    class function UseProjectRoot(const ARoot: string): Boolean; static;

    /// <summary>Die normalisierte Wurzel des letzten UseProjectRoot
    /// (absolut, ohne abschliessenden Trenner); '' = kein
    /// Projekt.</summary>
    class function ProjectRoot: string; static;

    /// <summary>Wo die Projekt-Profile zu ARoot liegen:
    /// &lt;Wurzel&gt;\.sca\profiles.json. '' fuer eine leere
    /// Wurzel.</summary>
    /// <remarks>Fuer Meldungen ("gesucht in ...") - sagt nichts
    /// darueber, ob die Datei existiert.</remarks>
    class function ProjectProfilesFileFor(const ARoot: string): string; static;

    /// <summary>True fuer einen Profilnamen, der aus der Projektdatei der
    /// aktuellen Wurzel stammt - case-insensitiv und getrimmt wie alle
    /// Profilnamen.</summary>
    /// <remarks>Solche Profile sind schreibgeschuetzt:
    /// SaveUserProfile/DeleteUserProfile weisen sie ab.</remarks>
    class function IsProjectProfile(const AName: string): Boolean; static;

    /// <summary>Die Hinweise des letzten Ladens der Projektdatei
    /// (uebersetzt, je einer pro Zeile); leer, wenn alles glatt ging oder
    /// keine Datei da ist.</summary>
    /// <remarks>Dieselben Texte gehen beim Laden auch an
    /// OutputDebugString - die CLI gibt sie zusaetzlich auf stderr
    /// aus.</remarks>
    class function ProjectProfileNotes: TArray<string>; static;

    // Die Katalogdatei, die der Lader gewaehlt hat; '' = keine gefunden,
    // alles kommt aus der einkompilierten Tabelle. Fuer Tests, die die
    // ROHE Datei pruefen muessen - der Lader normalisiert anchor/fixMode,
    // ueber GetRuleCanonical ist ein Tippfehler dort nicht mehr sichtbar.
    class function ResolvedJsonPath: string; static;

    // Manuell triggern (z.B. nach JsonFilePath-Aenderung). Ueblicherweise
    // nicht noetig - der erste GetRule-Call laed lazy. Aufrufer: die
    // Tests (Setup) und das Profil-Fenster ('Neu laden'); laeuft wie
    // jeder Zugriff unter dem Katalog-Monitor, ein paralleler Leser
    // sieht den alten oder den neuen Stand, nie einen halben. Die Zusage
    // gilt der NEBENLAEUFIGKEIT, nicht dem Lesefehler: wirft das Lesen
    // der Datei (gesperrt, keine Rechte), ist der alte Stand schon
    // verworfen - die Exception geht an den Aufrufer, und jeder weitere
    // Zugriff versucht das Laden erneut, bis die Datei wieder lesbar ist.
    class procedure Reload; static;

    // Setup / Teardown (im initialization / finalization gerufen).
    class procedure Init; static;
    class procedure Done; static;
  end;

// Je Editorhilfe der Regel 'id:effect:slug' ('SCA017.2:changes:delete-
// debug-output') - die Form, in der der SARIF-Export sie schreibt
// (properties.editorHelp) und in der uRuleCatalogData.inc sie traegt.
// Leer ohne Hilfe.
function EditorHelpTokens(const AMeta: TRuleMeta): TArray<string>;

implementation

// noinspection-file AvoidOut, BeginEndRequired, GodClass, GroupedDeclaration, StringConcatInLoop, TodoComment, TooLongLine, UnsortedUses, UnusedPublicMember
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,                  // GetModuleFileName/MAX_PATH (ModuleDir)
  {$ENDIF}
  System.IOUtils,
  System.JSON,                     // nur hier, nie im Interface: die
                                   // Lader-Helfer sind Unit-Funktionen
                                   // (E2003-Falle, s. OverlayFromJson)
  System.Generics.Defaults,        // TIStringComparer - Profilnamen (G5-4)
  uJsonFormat,                     // JsonFormatEscaped (WriteUserProfiles)
  uAtomicFile,                     // TAtomicFile.Swap (WriteUserProfiles)
  uScaConfigDir,                   // ScaConfigDir - EINE Ablage fuer
                                   // profiles.json und den Regelkatalog
  uCrashDiag,                      // DebugTrace - Diagnose plattformneutral
  uLocalization;               // NormalizeLangCode - EINE Normalisierung
                                   // fuer SetLanguage und Overlay-Lookup

// Werte eines JSON-Arrays als Strings. Zwei Aufrufer: der ausgelieferte
// Katalog und profiles.json - beide muessen ParseProfileTokens mit
// derselben Eingabe fuettern. Steht hier oben, weil eine Datei-Funktion
// vor ihrer ersten Verwendung deklariert sein muss.
function IstTokenListe(AArr: TJSONArray): Boolean;
// Ein Profil ist "Name -> Liste von Token-STRINGS". Alles andere ist
// keine Profilzeile, auch wenn es zufaellig ein Array ist.
//
// ANLASS (Test ReadProfilesFileSkipsNonArrayValues, 2026-08-25): der
// Rueckfall auf das blanke Wurzelobjekt - fuer von Hand
// weitergereichte Regelwerke ohne "profiles"-Rahmen - nahm aus einem
// versehentlich gewaehlten sca-rules.json das Feld "rules" als Profil
// an. Das IST ein Array, nur eben eines aus Objekten; JsonArrayToStrings
// macht daraus lauter Leerstrings und uebrig blieb ein Profil namens
// "rules" ohne eine einzige Regel. Der Test hatte recht, der Leser
// nicht.
var
  i : Integer;
begin
  Result := False;
  for i := 0 to AArr.Count - 1 do
    if not (AArr.Items[i] is TJSONString) then Exit;
  Result := True;
end;

function JsonArrayToStrings(AArr: TJSONArray): TArray<string>;
var
  i : Integer;
begin
  SetLength(Result, AArr.Count);
  for i := 0 to AArr.Count - 1 do
    Result[i] := AArr.Items[i].Value;
end;

// Safe-Lookups fuer den Lader: FindValue liefert nil bei fehlendem Key,
// GetValue<T> wirft EJSONPathException. Letzteres hat den 'owasp not
// found'-Crash produziert, weil die meisten Rules kein owasp-Feld haben.
// Ein Wert des falschen Typs (String statt Objekt) zaehlt wie fehlend.
function FindObject(O: TJSONObject; const Name: string): TJSONObject;
var V: TJSONValue;
begin
  if O = nil then Exit(nil);
  V := O.FindValue(Name);
  if V is TJSONObject then Result := TJSONObject(V) else Result := nil;
end;

function FindArray(O: TJSONObject; const Name: string): TJSONArray;
var V: TJSONValue;
begin
  if O = nil then Exit(nil);
  V := O.FindValue(Name);
  if V is TJSONArray then Result := TJSONArray(V) else Result := nil;
end;

// Werte des Arrays Name als Strings (tags/cwe/owasp einer Regel); nil,
// wenn das Feld fehlt oder kein Array ist - FindArray ist nil-safe.
function JsonStringsVon(O: TJSONObject; const Name: string): TArray<string>;
var
  Arr : TJSONArray;
begin
  Result := nil;
  Arr := FindArray(O, Name);
  if Arr <> nil then
    Result := JsonArrayToStrings(Arr);
end;

const
  // 'name' liest der Tool-Block, jede Regel UND jedes Overlay -
  // drei Stellen, eine Konstante (DuplicateString-Schwelle).
  JSON_FLD_NAME = 'name';

type
  // Einkompilierte Katalog-Texte (2026-07-26). Traeger fuer
  // uRuleCatalogData.inc - siehe dortigen Kopf und MakeFallbackMeta.
  TRuleFallbackData = record
    RuleID    : string;
    Name      : string;
    ShortDesc : string;
    BadEx     : string;
    GoodEx    : string;
    // AH8 (2026-10-05): Anker und Fix-Politik des Quellstellen-Dienstes
    // auch einkompiliert. Im IDE-Plugin ist der Fallback der NORMALFALL
    // (s. MakeFallbackMeta) - ohne diese zwei Felder sah ein Modul wie
    // reDelphix dort bei JEDER Regel fixMode '' und bot nichts an.
    Anchor    : string;
    FixMode   : string;
    // Beschluss 2026-10-10 (s. TRuleMeta.EditorHelp).
    EditorHelp : Boolean;
    // Nico 2026-10-28 (s. TRuleMeta.EditorHelps): 'id:effect:slug' je
    // Eintrag, mit ',' getrennt: ein String-Feld wie alle anderen, kein
    // Array-Literal in der Record-Konstante. Zerlegt von
    // EditorHelpsAusText.
    EditorHelps : string;
  end;

{$I uRuleCatalogData.inc}

type
  // Einkompilierte Overlay-Texte (2026-08-19). Traeger fuer
  // uRuleCatalogOverlay.inc - im IDE-Plugin der Normalfall, weil die BPL
  // die losen rules\-JSONs meist nicht findet (s. MakeFallbackMeta).
  TRuleOverlayData = record
    RuleID    : string;
    Name      : string;
    ShortDesc : string;
    // Langtext (2026-11-05). Leer, solange das Overlay ihn nicht
    // uebersetzt - ApplyOverlayTo nimmt dann den englischen. Ohne das
    // Feld blieb die Langbeschreibung ueberall dort unuebersetzt, wo
    // die losen Overlays nicht gefunden werden (IDE-Plugin ohne Setup).
    FullDesc  : string;
  end;

{$I uRuleCatalogOverlay.inc}

const
  // Wertemengen von anchor/fixMode - dieselben wie die enums in
  // rules/sca-rules.schema.json. 'uses-item' ist reserviert (Nit 18,
  // Review reDelphiX 2026-10-07: keine Regel, kein Konsument), bleibt
  // aber gueltig - ein Katalog, der ihn setzt, faellt hier nicht still
  // auf leer.
  KNOWN_ANCHORS   : array[0..4] of string = ('statement', 'assign', 'call',
    'assign-or-call', 'uses-item');
  KNOWN_FIX_MODES : array[0..2] of string = ('none', 'assisted', 'auto');

function RuleIdAt(AIdx: Integer): string;
// Die Regel-ID zum 0-basierten Index (= Ord des TFindingKind): Index 0
// ist 'SCA001'. EINE Formel fuer Fallback-ID, Tabellen-Drift-Guard und
// Overlay-Positionscheck (Review Bereich C, Major 6) - vorher stand sie
// dreimal woertlich im Code, und die Drift-Guards verglichen jeder fuer
// sich gegen ihre eigene Kopie.
begin
  Result := Format('SCA%.3d', [AIdx + 1]);
end;

function FallbackZeileVon(K: TFindingKind; out AIdx: Integer): Boolean;
// Zeile der einkompilierten Tabelle zu K - nur wenn Index UND RuleID zum
// Kind passen (Drift-Guard, Begruendung s. MakeFallbackMeta). Zwei
// Nutzer: MakeFallbackMeta und der anchor/fixMode-Rueckfall in
// LoadFromJsonFile - eine Pruefung, nicht zwei.
begin
  AIdx   := Ord(K);
  Result := (AIdx >= Low(RULE_CATALOG_DATA)) and
            (AIdx <= High(RULE_CATALOG_DATA)) and
            SameText(RULE_CATALOG_DATA[AIdx].RuleID, RuleIdAt(AIdx));
end;

function EditorHelpVon(AObj: TJSONObject; K: TFindingKind;
  const ARuleID, AFixMode: string): Boolean;
// editorHelp einer Regel: nur ein JSON-Boolean zaehlt; fehlt er oder ist
// er etwas anderes, der einkompilierte Wert - dieselbe Regel wie fuer
// anchor/fixMode (Minor 40). fixMode 'none' (AFixMode, schon aufgeloest)
// schaltet JEDE Schreibhilfe ab - dann darf der Bericht auch kein
// Quick-Win-Badge zeigen, egal was editorHelp sagt (Review Bereich C,
// Major 7; dieselbe Regel in MakeFallbackMeta). Ein vorhandener, aber falsch getypter Wert
// ("editorHelp": "ja") geht wie bei BekannterWert als Diagnose raus
// (Review Bereich C, Major 7) - vorher fiel er stumm auf die Tabelle.
var
  V   : TJSONValue;
  Idx : Integer;
begin
  if AFixMode = 'none' then Exit(False);
  V := AObj.FindValue('editorHelp');
  if V is TJSONBool then
    Exit(TJSONBool(V).AsBoolean);
  if V <> nil then
    // noinspection DebugOutput (Diagnose-Kanal, Politik s. Overlay-Warnung)
    DebugTrace(Format(
      'TRuleCatalog: %s editorHelp=%s ungueltig - ignoriert',
      [ARuleID, V.ToString]));
  Result := FallbackZeileVon(K, Idx) and RULE_CATALOG_DATA[Idx].EditorHelp;
end;

const
  // Wertemenge von editorHelps[].effect - dasselbe enum wie in
  // rules/sca-rules.schema.json.
  KNOWN_HELP_EFFECTS : array[0..3] of string = ('same', 'changes', 'depends',
    'template');
  // Teile eines Eintrags der einkompilierten Form: id, effect, slug.
  HELP_TEXT_TEILE = 3;

function EditorHelpsAusText(const AText: string): TArray<TRuleEditorHelp>;
// Die einkompilierte Form 'id:effect:slug,id:effect:slug'
// (uRuleCatalogData.inc, gen-rules-inc.py helps_text) als Liste; '' =
// keine. Ein Eintrag ohne genau drei Teile faellt weg - die Tabelle ist
// generiert, das kaeme nur bei Drift vor (gen-rules-inc.py --check).
var
  Eintraege : TArray<string>;
  Teile     : TArray<string>;
  i, n      : Integer;
begin
  // '' (Regel ohne Hilfe) liefert hoechstens einen leeren Eintrag - den
  // verwirft die Drei-Teile-Pruefung unten.
  Eintraege := AText.Split([',']);
  SetLength(Result, Length(Eintraege));
  n := 0;
  for i := 0 to High(Eintraege) do
  begin
    Teile := Eintraege[i].Split([':']);
    if Length(Teile) <> HELP_TEXT_TEILE then Continue;
    Result[n].Id     := Teile[0];
    Result[n].Effect := Teile[1];
    Result[n].Slug   := Teile[2];
    Inc(n);
  end;
  SetLength(Result, n);
end;

function JsonTextFeld(AObj: TJSONObject; const AName: string): string;
// Ein String-Feld von AObj, getrimmt; '' wenn es fehlt oder kein String ist.
var
  V : TJSONValue;
begin
  V := AObj.FindValue(AName);
  if V is TJSONString then
    Result := Trim(TJSONString(V).Value)
  else
    Result := '';
end;

function HilfeIdPasst(const AId, ARuleID: string): Boolean;
// Die id eines Eintrags gehoert zur Regel: 'SCA017' oder 'SCA017.2'..'.9'
// (Schema-Muster, ohne Regex).
var
  L : Integer;
begin
  if AId = ARuleID then Exit(True);
  L := Length(ARuleID);
  Result := (Length(AId) = L + 2) and (Copy(AId, 1, L + 1) = ARuleID + '.')
            and CharInSet(AId[L + 2], ['2'..'9']);
end;

function EditorHelpAusJson(AVal: TJSONValue; const ARuleID: string;
  out AHelp: TRuleEditorHelp): Boolean;
// Ein Eintrag von "editorHelps": ein Objekt mit drei nicht-leeren Strings
// id/effect/slug. Die id gehoert zur Regel (HilfeIdPasst), effect ist
// einer aus KNOWN_HELP_EFFECTS - Gross/klein egal wie bei BekannterWert,
// geliefert in der Schreibweise der Liste -, der slug traegt kein ':' und
// kein ',' (die Trenner von EditorHelpTokens und der einkompilierten
// Form). Alles andere: False.
var
  Obj : TJSONObject;
  i   : Integer;
begin
  Result := False;
  AHelp  := Default(TRuleEditorHelp);
  if not (AVal is TJSONObject) then Exit;
  Obj := TJSONObject(AVal);
  AHelp.Id     := JsonTextFeld(Obj, 'id');
  AHelp.Effect := JsonTextFeld(Obj, 'effect');
  AHelp.Slug   := JsonTextFeld(Obj, 'slug');
  if not HilfeIdPasst(AHelp.Id, ARuleID) or (AHelp.Slug = '')
     or (Pos(':', AHelp.Slug) > 0) or (Pos(',', AHelp.Slug) > 0) then
    Exit;
  for i := Low(KNOWN_HELP_EFFECTS) to High(KNOWN_HELP_EFFECTS) do
    if SameText(AHelp.Effect, KNOWN_HELP_EFFECTS[i]) then
    begin
      AHelp.Effect := KNOWN_HELP_EFFECTS[i];
      Exit(True);
    end;
end;

function EditorHelpsVon(AObj: TJSONObject; K: TFindingKind;
  const ARuleID: string): TArray<TRuleEditorHelp>;
// "editorHelps" einer Regel MIT Editorhilfe (der Aufrufer prueft
// EditorHelp - so bleibt die Invariante 'Hilfen nur bei editorHelp' auch
// bei fixMode 'none' und bei einer Datei mit "editorHelp": false ohne
// Liste). Ein NICHT-LEERES Array, dessen Eintraege alle brauchbar sind,
// gilt. Fehlt das Feld, der einkompilierte Wert; ist es da, aber kein
// solches Array - auch [] (Schema minItems 1, gen-rules-inc.py
// validate_helps; die Regel hat ja editorHelp) -, ebenfalls, mit Diagnose
// wie bei editorHelp.
var
  V      : TJSONValue;
  Arr    : TJSONArray;
  Idx, i : Integer;
  Gut    : Boolean;
begin
  V := AObj.FindValue('editorHelps');
  if V is TJSONArray then
  begin
    Arr := TJSONArray(V);
    SetLength(Result, Arr.Count);
    Gut := True;
    for i := 0 to Arr.Count - 1 do
      Gut := Gut and EditorHelpAusJson(Arr.Items[i], ARuleID, Result[i]);
    if Gut and (Arr.Count > 0) then Exit;
  end;
  if Assigned(V) then
    // noinspection DebugOutput (Diagnose-Kanal, Politik s. Overlay-Warnung)
    DebugTrace(Format(
      'TRuleCatalog: %s editorHelps=%s ungueltig - ignoriert',
      [ARuleID, V.ToString]));
  Result := nil;
  if FallbackZeileVon(K, Idx) then
    Result := EditorHelpsAusText(RULE_CATALOG_DATA[Idx].EditorHelps);
  // editorHelp ohne eine einzige Hilfe (weder in der Datei noch in der
  // Tabelle): der Bericht zeigt das QF-Badge, das SARIF nennt nichts -
  // laut melden statt still (gen-quickfix-doc.py --check verhindert es im
  // ausgelieferten Katalog). Nur hier moeglich: eine gueltige Liste der
  // Datei ist nie leer.
  if Length(Result) = 0 then
    // noinspection DebugOutput (Diagnose-Kanal, Politik s. Overlay-Warnung)
    DebugTrace(Format(
      'TRuleCatalog: %s editorHelp=true ohne editorHelps', [ARuleID]));
end;

function EditorHelpTokens(const AMeta: TRuleMeta): TArray<string>;
var
  i : Integer;
begin
  SetLength(Result, Length(AMeta.EditorHelps));
  for i := 0 to High(AMeta.EditorHelps) do
    Result[i] := Format('%s:%s:%s', [AMeta.EditorHelps[i].Id,
      AMeta.EditorHelps[i].Effect, AMeta.EditorHelps[i].Slug]);
end;

function BekannterWert(AObj: TJSONObject; const AName, ARuleID: string;
  const AKnown: array of string): string;
// anchor/fixMode einer Regel: nur ein JSON-STRING aus der bekannten
// Wertemenge zaehlt, geliefert in der Schreibweise der Liste; sonst ''.
//
// ANLASS (Minor 40, Review reDelphiX 2026-10-07): GetValue<string> warf
// bei Objekt oder Array (von Hand gepflegt, "fixMode": ["auto"])
// EJSONException. EnsureLoaded setzt FLoaded erst am Ende - danach warf
// also JEDER Katalogzugriff erneut, bis in SARIF-Export und Fundliste.
// Dasselbe Muster wie bei 'impacts' (GITLAK 5).
//
// Gross/klein egal: reDelphix vergleicht ohnehin auf LowerCase, "Auto"
// wirkte schon vorher wie 'auto'. Ein vorhandener, aber unbrauchbarer
// Wert geht als Diagnose raus; der Aufrufer faellt dann auf die
// einkompilierte Tabelle zurueck.
var
  V   : TJSONValue;
  Roh : string;
  i   : Integer;
begin
  Result := '';
  V := AObj.FindValue(AName);
  if V = nil then Exit;               // nicht angegeben - der Normalfall
  if V is TJSONString then
  begin
    Roh := Trim(TJSONString(V).Value);
    if Roh = '' then Exit;            // leer = nicht angegeben
    for i := Low(AKnown) to High(AKnown) do
      if SameText(Roh, AKnown[i]) then
        Exit(AKnown[i]);
  end
  else
    Roh := V.ToString;                // Objekt, Array, true/false, null
  // noinspection DebugOutput (Diagnose-Kanal, Politik s. Overlay-Warnung)
  DebugTrace(Format(
    'TRuleCatalog: %s %s=%s ungueltig - ignoriert', [ARuleID, AName, Roh]));
end;

// Lader-Helfer als UNIT-Funktionen (Review Woche G03-07): ihre
// Signaturen tragen JSON-Typen, und eine Deklaration in der Klasse
// zoege System.JSON in die interface-uses (E2003-Falle) - dieselbe
// Regel wie bei OverlayFromJson und ParseProfileTokens. Erst die
// Wert-Mapper (triviale String-Switches), dann die Impacts, eine
// Regel, zuletzt die Token-Listen des Profile-Blocks - jede steht
// vor ihrem ersten Aufrufer (keine forward-Deklaration).

function ParseSeverity(const S: string): TLeakSeverity;
var
  L : string;
begin
  L := LowerCase(S);
  if L = 'error'   then Exit(lsError);
  if L = 'warning' then Exit(lsWarning);
  if L = 'hint'    then Exit(lsHint);
  Result := lsWarning; // default
end;

function ParseFindingType(const S: string): TFindingType;
var
  L : string;
begin
  L := LowerCase(S);
  if L = 'bug'                then Exit(ftBug);
  if L = 'code smell'         then Exit(ftCodeSmell);
  if L = 'vulnerability'      then Exit(ftVulnerability);
  if L = 'security hotspot'   then Exit(ftSecurityHotspot);
  if L = 'code duplication'   then Exit(ftCodeDuplication);
  if L = 'file error'         then Exit(ftFileError);
  Result := ftCodeSmell;
end;

function ParseSoftwareQuality(const S: string): TSonarSoftwareQuality;
// Case-insensitive Match auf den 3 SonarQube-MQR-Software-Quality-Werten.
// Default bei unbekanntem/leeren Wert: sqMaintainability (am breitesten
// anwendbar; Sonar wirft Unbekanntes ohnehin spaeter bei Import zurueck).
var
  L : string;
begin
  L := LowerCase(S);
  if L = 'security'         then Exit(sqSecurity);
  if L = 'reliability'      then Exit(sqReliability);
  if L = 'maintainability'  then Exit(sqMaintainability);
  Result := sqMaintainability;
end;

function ParseImpactSeverity(const S: string): TSonarImpactSeverity;
// Case-insensitive Match auf den 5 SonarQube-MQR-Severity-Werten. Default
// bei unbekanntem Wert: isMedium (entspricht Sonar-Default im MQR-Mode).
var
  L : string;
begin
  L := LowerCase(S);
  if L = 'blocker' then Exit(isBlocker);
  if L = 'high'    then Exit(isHigh);
  if L = 'medium'  then Exit(isMedium);
  if L = 'low'     then Exit(isLow);
  if L = 'info'    then Exit(isInfo);
  Result := isMedium;
end;

function ParseImpacts(RObj: TJSONObject): TArray<TSonarImpact>;
// Die Sonar-Impacts einer Regel: nil ohne 'impacts'-Array; ein Eintrag,
// der kein Objekt ist, bleibt leer statt zu werfen.
var
  ArrVal : TJSONArray;
  IxImp  : Integer;
  IObj   : TJSONObject;
begin
  Result := nil;   // ohne 'impacts'-Array bleibt das Feld leer (nil)
  ArrVal := FindArray(RObj, 'impacts');
  if ArrVal = nil then Exit;
  SetLength(Result, ArrVal.Count);
  for IxImp := 0 to ArrVal.Count - 1 do
  begin
    // UPSTREAM-BEFUND 5 (GITLAK): 'as' liefert nie nil, es wirft
    // EInvalidCast - der Guard darunter konnte also nie greifen.
    // Ein handgepflegtes "impacts": ["high"] in sca-rules.json riss
    // damit EnsureLoaded auf, ueber GetRule und ResolvedRuleId bis in
    // jeden Exporter: der Lauf starb beim EXPORT, nach getaner
    // Analyse. Jede andere Umwandlung im Lader ist is-gepruefft; das
    // hier war die einzige Ausnahme.
    if not (ArrVal.Items[IxImp] is TJSONObject) then Continue;
    IObj := ArrVal.Items[IxImp] as TJSONObject;
    Result[IxImp].SoftwareQuality :=
      ParseSoftwareQuality(IObj.GetValue<string>('softwareQuality', ''));
    Result[IxImp].Severity :=
      ParseImpactSeverity(IObj.GetValue<string>('severity', ''));
  end;
end;

function ParseRule(RObj: TJSONObject; K: TFindingKind;
  const KindName: string): TRuleMeta;
// Eine Regel aus ihrem JSON-Objekt - K/KindName hat der Lader schon
// aufgeloest - samt Fix-Metadaten und Rueckfall auf die
// einkompilierte Tabelle.
var
  Examples : TJSONObject;
  Idx      : Integer;
begin
  Result := Default(TRuleMeta);
  Result.ID               := RObj.GetValue<string>('id', '');
  Result.Kind             := K;
  Result.Name             := RObj.GetValue<string>(JSON_FLD_NAME, KindName);
  Result.ShortDescription := RObj.GetValue<string>('shortDescription', '');
  Result.FullDescription  := RObj.GetValue<string>('fullDescription', '');
  Result.DefaultSeverity  := ParseSeverity(RObj.GetValue<string>('defaultSeverity', ''));
  Result.FindingType      := ParseFindingType(RObj.GetValue<string>('type', ''));
  Result.ConfigKey        := RObj.GetValue<string>('configKey', '');
  Result.DetectorUnit     := RObj.GetValue<string>('detectorUnit', '');

  // Arrays (tags / cwe / owasp) - JsonStringsVon ist nil-safe, GetValue<T>
  // wuerde EJSONPathException werfen wenn der Key fehlt (z.B. die
  // meisten Rules haben kein owasp-Feld).
  Result.Tags  := JsonStringsVon(RObj, 'tags');
  Result.CWE   := JsonStringsVon(RObj, 'cwe');
  Result.OWASP := JsonStringsVon(RObj, 'owasp');

  // Examples (optional - Rules ohne examples haben kein 'examples'-Feld)
  Examples := FindObject(RObj, 'examples');
  if Examples <> nil then
  begin
    Result.BadExample  := Examples.GetValue<string>('bad', '');
    Result.GoodExample := Examples.GetValue<string>('good', '');
  end;

  // Quellstellen-Dienst: Anker und Fix-Politik, optional. Nur ein
  // bekannter String zaehlt (BekannterWert) - ein Objekt oder Array
  // riss mit GetValue<string> das Laden auf. Test
  // AnchorAndFixModeUseKnownValues haelt die Wertemenge der Datei.
  Result.Anchor  := BekannterWert(RObj, 'anchor', Result.ID, KNOWN_ANCHORS);
  Result.FixMode := BekannterWert(RObj, 'fixMode', Result.ID, KNOWN_FIX_MODES);
  // Leer -> einkompilierter Wert (Minor 40). Eine aeltere oder von
  // Hand gekuerzte sca-rules.json ohne die zwei Felder (gefunden ueber
  // den Exe-/Modul-Aufwaertswalk oder %APPDATA%) schaltete reDelphix
  // sonst still ab: kein Fund bot mehr eine Umformung an. Abschalten
  // geht ausdruecklich mit fixMode 'none' - das ist nicht leer.
  if FallbackZeileVon(K, Idx) then
  begin
    if Result.Anchor = '' then
      Result.Anchor := RULE_CATALOG_DATA[Idx].Anchor;
    if Result.FixMode = '' then
      Result.FixMode := RULE_CATALOG_DATA[Idx].FixMode;
  end;
  Result.EditorHelp := EditorHelpVon(RObj, K, Result.ID, Result.FixMode);
  // Die Hilfen dahinter nur MIT editorHelp (Invariante, s. TRuleMeta).
  if Result.EditorHelp then
    Result.EditorHelps := EditorHelpsVon(RObj, K, Result.ID);

  // SonarQube MQR-Felder (cleanCodeAttribute + impacts). Optional in der
  // JSON - Rules ohne diese Felder bekommen leere Werte. Test
  // EveryFindingKindHasMqrMapping schreit wenn welche fehlen.
  Result.CleanCodeAttribute := RObj.GetValue<string>('cleanCodeAttribute', '');
  Result.Impacts := ParseImpacts(RObj);
end;

function ProfileListenVon(Root: TJSONObject): TArray<TPair<string, TArray<string>>>;
// Der Profile-Block als Name -> Token-Liste, in Datei-Reihenfolge; ein
// Eintrag, der kein Array ist, faellt weg. Die Token-Semantik und die
// 'default'-Garantie liegen in TRuleCatalog.LoadProfiles.
var
  Profiles : TJSONObject;
  ProfPair : TJSONPair;
  i, n     : Integer;
begin
  Result := nil;
  Profiles := FindObject(Root, 'profiles');
  if Profiles = nil then Exit;
  SetLength(Result, Profiles.Count);
  n := 0;
  for i := 0 to Profiles.Count - 1 do
  begin
    ProfPair := Profiles.Pairs[i];
    if not (ProfPair.JsonValue is TJSONArray) then Continue;
    Result[n] := TPair<string, TArray<string>>.Create(
      ProfPair.JsonString.Value,
      JsonArrayToStrings(TJSONArray(ProfPair.JsonValue)));
    Inc(n);
  end;
  SetLength(Result, n);
end;

{ ---- Setup ---- }

class procedure TRuleCatalog.Init;
begin
  FRules     := TDictionary<TFindingKind, TRuleMeta>.Create;
  FRulesByID := TDictionary<string, TRuleMeta>.Create;
  // Profilnamen vergleichen CASE-INSENSITIV (G5-4). Vorher war das
  // Dictionary case-sensitiv, die Import-Vorschau verglich aber
  // case-insensitiv: "Will be overwritten" legte bei anderer
  // Schreibweise in Wahrheit ein ZWEITES Profil an ('myteam' neben
  // 'MyTeam'), und welches davon --profile trifft, hing an der
  // Schreibweise in der INI. Ein Name ist ein Name - Windows-Dateinamen
  // und INI-Schluessel sind es auch nicht scharf.
  FProfiles  := TDictionary<string, TFindingKinds>.Create(
                  TIStringComparer.Ordinal);
  FBuiltIn   := TDictionary<string, Boolean>.Create(
                  TIStringComparer.Ordinal);
  // Dieselbe Vergleichsschaerfe wie FProfiles: die Merklisten muessen
  // genau die Namen treffen, die FProfiles als gleich ansieht.
  FProjectNames := TDictionary<string, Boolean>.Create(
                     TIStringComparer.Ordinal);
  FShadowedUser := TDictionary<string, TFindingKinds>.Create(
                     TIStringComparer.Ordinal);
  FOverlays  := TObjectDictionary<string, TOverlayMap>.Create([doOwnsValues]);
  FGuard     := TObject.Create;
  FLoaded    := False;
end;

class procedure TRuleCatalog.Done;
begin
  FreeAndNil(FRules);
  FreeAndNil(FRulesByID);
  FreeAndNil(FProfiles);
  FreeAndNil(FBuiltIn);
  FreeAndNil(FProjectNames);
  FreeAndNil(FShadowedUser);
  FreeAndNil(FOverlays);
  FreeAndNil(FGuard);
end;

class procedure TRuleCatalog.Reload;
begin
  // Alles UNTER dem Monitor, vom Leeren bis zum Neuladen: ein Leser sieht
  // entweder den alten oder den neuen Stand, nie ein halb geleertes
  // Dictionary. Overlays mitleeren - sonst schleppt ein Test (Setup ruft
  // Reload) die Sprach-Map des vorigen mit, und ein JsonFilePath-Wechsel
  // wuerde Katalog und Uebersetzung aus zwei Staenden mischen. Clear gibt
  // die Maps frei (doOwnsValues); der Leser (ApplyOverlayTo) haelt
  // denselben Monitor ueber Lookup UND Anwendung - so zieht Reload keine
  // Map unter einem laufenden Zugriff weg (Use-after-free). Wirft
  // EnsureLoaded (Datei gesperrt), bleibt der Katalog leer mit FLoaded =
  // False - der naechste Zugriff laedt neu (s. Deklaration). Kein
  // Nil-Guard fuer FGuard: nach Done ist jeder Zugriff ein Fehler (s.
  // FGuard), Reload wird nicht still anders behandelt als der Rest.
  TMonitor.Enter(FGuard);
  try
    if Assigned(FRules)     then FRules.Clear;
    if Assigned(FRulesByID) then FRulesByID.Clear;
    if Assigned(FProfiles)  then FProfiles.Clear;
    if Assigned(FBuiltIn)   then FBuiltIn.Clear;
    if Assigned(FOverlays)  then FOverlays.Clear;
    FResolvedJsonPath := '';
    FCatalogVersion   := '';
    FLoaded := False;
    EnsureLoaded;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.ResolvedJsonPath: string;
begin
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;   // erst danach steht fest, welche Datei es war
    Result := FResolvedJsonPath;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.AllKinds: TFindingKinds;
var
  K : TFindingKind;
begin
  Result := [];
  for K := Low(TFindingKind) to High(TFindingKind) do
    Include(Result, K);
end;

{ ---- Loader ---- }

class function TRuleCatalog.FindRulesFile(const ARelName: string): string;
// Sucht eine Katalog-Datei (relativer Name, z.B. 'rules\sca-rules.json'
// oder 'rules\sca-rules.de.json') in dieser Reihenfolge:
//   1. <Exe-Dir>             - ParamStr(0); im Standalone der Tool-Pfad,
//                              im IDE-Plugin aber bds.exe (greift selten).
//   2. <HInstance-Dir>       - GetModuleFileName(HInstance) liefert die
//                              PFADE DER LADENDEN DLL/BPL. Im IDE-Plugin
//                              ist das das Plugin-Verzeichnis - genau wo
//                              der User typischerweise rules\ daneben legt.
//   3. %APPDATA%\StaticCodeAnalyser\<ARelName>
//                            - portable + benutzerspezifisch, ueblicher
//                              Speicherort fuer das IDE-Plugin.
// Der FJsonFilePath-Override liegt bewusst NICHT hier, sondern in
// FindJsonFile - er gilt nur fuer den Katalog selbst.
// Walked vom BaseDir bis zu 8 Ebenen nach oben - deckt sowohl Release-Layouts
// (bin\..\rules) als auch tief geschachtelte Test-Layouts (tests\Win32\Debug
// braucht 4 Ebenen bis zum Repo-Root) ab. Stop bei Drive-Root (z.B. C:\).
var
  // Cands wird nach Z248 erstellt, AddRoots/etc. greifen erst nach dem
  // Create darauf zu - SCA166 erkennt das Nested-Closure-Pattern nicht.
  Cands : TList<string>;

  procedure AddRoots(const BaseDir: string);
  var
    Dir, Parent : string;
    i           : Integer;
  begin
    if BaseDir = '' then Exit;
    Dir := IncludeTrailingPathDelimiter(BaseDir);
    for i := 0 to 8 do
    begin
      Cands.Add(TPath.Combine(Dir, ARelName));
      // Eine Ebene hoch. TPath.GetFullPath kanonisiert die '..' und gibt
      // einen sauberen Pfad mit trailing slash zurueck. Bei Drive-Root
      // (C:\) liefert GetFullPath denselben Pfad - dann abbrechen.
      Parent := TPath.GetFullPath(Dir + '..' + PathDelim);   // Windows wie bisher '..\'
      if SameText(Parent, Dir) then Break;
      Dir := Parent;
    end;
  end;

  function ModuleDir: string;
  // Liefert das Verzeichnis der ladenden BPL/EXE. Im Standalone identisch
  // zu ParamStr(0); im IDE-Plugin abweichend (= Plugin-Pfad, nicht bds.exe).
  {$IFDEF MSWINDOWS}
  var
    Buf : array[0..MAX_PATH] of Char;
  begin
    if GetModuleFileName(HInstance, Buf, Length(Buf)) > 0 then
      Result := ExtractFilePath(Buf)
    else
      Result := '';
  end;
  {$ELSE}
  begin
    // POSIX: GetModuleName liefert den Pfad des Moduls (Exe bzw. .so).
    Result := ExtractFilePath(GetModuleName(HInstance));
  end;
  {$ENDIF}

  function AppDataDir: string;
  // %APPDATA%\StaticCodeAnalyser\<ARelName> - die Ablage aus uScaConfigDir
  // (Review Woche G05-21). Nur MIT APPDATA ein Kandidat: der Temp-
  // Rueckfall von ScaConfigDir war hier nie ein Suchort.
  begin
    {$IFDEF MSWINDOWS}
    if GetEnvironmentVariable('APPDATA') <> '' then
    {$ELSE}
    // POSIX: dieselbe Ablage wie ScaConfigDir ($XDG_CONFIG_HOME bzw.
    // $HOME/.config) - wie unter Windows nur, wenn es sie wirklich gibt.
    if (GetEnvironmentVariable('XDG_CONFIG_HOME') <> '')
       or (GetEnvironmentVariable('HOME') <> '') then
    {$ENDIF}
      Result := ScaConfigDir + ARelName
    else
      Result := '';
  end;

var
  C : string;
begin
  Cands := TList<string>.Create;
  try
    AddRoots(ExtractFilePath(ParamStr(0)));
    AddRoots(ModuleDir);
    C := AppDataDir;
    if C <> '' then Cands.Add(C);

    for C in Cands do
      if (C <> '') and TFile.Exists(C) then
        Exit(TPath.GetFullPath(C));
  finally
    Cands.Free;
  end;
  Result := '';
end;

class function TRuleCatalog.FindJsonFile: string;
// Der Katalog selbst: erst der Caller-Override (Tests!), dann dieselbe
// Kandidatenkette, die auch die Overlays benutzen. Der Override gilt
// BEWUSST nur fuer den Katalog - ein Test, der eine kaputte JSON
// unterschiebt, soll damit nicht zugleich die Overlays verstecken.
begin
  if (FJsonFilePath <> '') and TFile.Exists(FJsonFilePath) then
    Exit(FJsonFilePath);
  Result := FindRulesFile('rules' + PathDelim + 'sca-rules.json');
end;

class procedure TRuleCatalog.EnsureLoaded;
var
  Path : string;
begin
  if FLoaded then Exit;
  Path := FindJsonFile;
  // Fundort merken - die Overlays suchen zuerst NEBEN dem gefundenen
  // Katalog, damit Uebersetzung und Katalog aus derselben Ablage kommen.
  FResolvedJsonPath := Path;
  if Path <> '' then
    LoadFromJsonFile(Path)
  else
    LoadFallback;

  // Ab hier steht fest, was "eingebaut" heisst: alles, was der
  // ausgelieferte Katalog mitbringt. Erst DANACH duerfen eigene Profile
  // dazukommen - sonst waere nach einem Reload nicht mehr zu
  // unterscheiden, was aus welcher Quelle stammt.
  FBuiltIn.Clear;
  for var BuiltInName in FProfiles.Keys do
    FBuiltIn.AddOrSetValue(BuiltInName, True);
  LoadUserProfiles;
  // Zuletzt das Projekt: es darf eigene Profile verdecken, also muessen
  // die schon dastehen. Ohne gesetzte Wurzel (der Normalfall bis zum
  // ersten UseProjectRoot) ist das ein leerer Schritt.
  LoadProjectProfiles;

  FLoaded := True;
end;

function KatalogTextVon(const AFileName: string): string;
// Der Katalog als UTF-8, wie die Overlays (LoadOverlayFile): ReadAllText
// ohne Encoding nimmt bei fehlender BOM ANSI an - eine ohne BOM
// gespeicherte Datei lieferte dann Mojibake in den Nicht-ASCII-Feldern,
// und der SARIF-rules[]-Block saehe anders aus als beim Kollegen.
// TEncoding.UTF8 ist strikt und wirft bei ungueltigen Sequenzen; eine von
// Hand als ANSI gespeicherte Datei liest dann wie bisher der
// ANSI-Rueckfall, statt jeden Katalogzugriff mit einer Exception
// abzubrechen (s. Reload).
begin
  try
    Result := TFile.ReadAllText(AFileName, TEncoding.UTF8);
  except
    on EEncodingError do
      Result := TFile.ReadAllText(AFileName);
  end;
end;

class procedure TRuleCatalog.LoadFromJsonFile(const FileName: string);
// Rahmen des Laders: Datei, Tool-Block, Regelschleife, Profile. Die Felder
// einer Regel liest ParseRule (mit ParseImpacts), den Profile-Block
// ProfileListenVon und LoadProfiles - in derselben Reihenfolge wie vorher in dieser Routine,
// damit auch die Diagnosen (BekannterWert, EditorHelpVon) in derselben
// Folge kommen. Laeuft unter dem Katalog-Monitor des Aufrufers (s. FGuard).
var
  Json     : TJSONValue;
  Root     : TJSONObject;
  Tool     : TJSONObject;
  Rules    : TJSONArray;
  R        : TJSONValue;
  RObj     : TJSONObject;
  Meta     : TRuleMeta;
  K        : TFindingKind;
  KindName : string;
  i        : Integer;
begin
  Json := TJSONObject.ParseJSONValue(KatalogTextVon(FileName));
  if not (Json is TJSONObject) then
  begin
    // Gueltiges JSON, aber kein Objekt (Array/Skalar - z.B. versehentlich
    // eine Token-Liste gespeichert): ParseJSONValue lieferte dann ein
    // non-nil Geflecht, und der fruehe Exit lag VOR dem try/finally -
    // das komplette geparste Objekt leakte (G1-3). Free ist nil-sicher.
    Json.Free;
    LoadFallback;
    Exit;
  end;
  try
    Root := Json as TJSONObject;

    // Katalogversion (Root-Ebene, '1.5') - Referenz fuer die
    // basedOn-Warnung der Sprach-Overlays.
    FCatalogVersion := Root.GetValue<string>('version', '');

    // Tool-Block
    Tool := FindObject(Root, 'tool');
    if Tool <> nil then
    begin
      FToolName    := Tool.GetValue<string>(JSON_FLD_NAME, 'StaticCodeAnalyser');
      FToolVersion := Tool.GetValue<string>('version', '0.0.0');
      FToolUri     := Tool.GetValue<string>('informationUri', '');
    end;

    Rules := FindArray(Root, 'rules');
    if Rules = nil then begin LoadFallback; Exit; end;

    for i := 0 to Rules.Count - 1 do
    begin
      R := Rules.Items[i];
      if not (R is TJSONObject) then Continue;
      RObj := R as TJSONObject;

      KindName := RObj.GetValue<string>('kind', '');
      if not KindFromName(KindName, K) then Continue; // unbekannter Kind -> skip

      Meta := ParseRule(RObj, K, KindName);
      FRules.AddOrSetValue(K, Meta);
      if Meta.ID <> '' then
        FRulesByID.AddOrSetValue(Meta.ID, Meta);
    end;

    LoadProfiles(ProfileListenVon(Root));
  finally
    Json.Free;
  end;
end;

class procedure TRuleCatalog.LoadProfiles(
  const AProfiles: TArray<TPair<string, TArray<string>>>);
// ---- Profile-Block (optional; AProfiles liefert ProfileListenVon) ----
// Format: "profiles": { "<name>": ["Kind1","Kind2","*","!Style", ...], ... }
// Token-Semantik (Reihenfolge zaehlt - links nach rechts angewandt):
//   * '*'                  expandiert zu allen Kinds
//   * 'Kind'               fuegt Kind hinzu
//   * '!Kind' bzw. '-Kind' entfernt Kind aus dem aktuellen Set
// Beispiel "selftest-quiet": ["*","!BeginEndRequired","!TooLongLine"]
// = "alle Detektoren AUSSER zwei Style-Regeln".
// Unbekannte Kind-Tokens werden still ignoriert - kein Crash, der
// Rest des Profils greift weiter. (Aelteres Tool, neueres JSON.)
var
  i : Integer;
begin
  for i := 0 to High(AProfiles) do
    FProfiles.AddOrSetValue(AProfiles[i].Key,
                            ParseProfileTokens(AProfiles[i].Value));
  // 'default' garantieren - falls die JSON ihn nicht hat, immer AllKinds.
  if not FProfiles.ContainsKey('default') then
    FProfiles.AddOrSetValue('default', AllKinds);
end;

class function TRuleCatalog.MakeFallbackMeta(K: TFindingKind): TRuleMeta;
// Gemeinsamer Kern der Fallback-Metadaten (2026-07-04 dedupliziert aus
// LoadFallback + GetRule-Notfallpfad).
//
// 2026-07-26: Beispiele/Texte kommen jetzt aus der EINKOMPILIERTEN Tabelle
// RULE_CATALOG_DATA (uRuleCatalogData.inc, generiert aus rules/sca-rules.json).
// Vorher blieben BadExample/GoodExample hier LEER - und weil 19 Kinds
// (SCA167-SCA184, SCA194, u.a. SCA176) ihren Vorher/Nachher-Hinweis
// AUSSCHLIESSLICH ueber den Katalog beziehen (uFixHint-Fallback), zeigte das
// IDE-Plugin bei ihnen gar keinen Hinweis, sobald die JSON zur Laufzeit nicht
// gefunden wurde. Genau das ist im Plugin der Normalfall: die BPL liegt im
// Embarcadero-BPL-Verzeichnis, das Repo auf einem anderen Laufwerk - der
// 8-Ebenen-Aufwaertswalk der Pfadsuche kann die Datei dort nie erreichen.
//
// Defensiv: die Tabelle wird nur genutzt, wenn Index UND RuleID zum Kind
// passen. Bei Drift (neues Kind in der Enum-MITTE eingefuegt, .inc nicht
// regeneriert) faellt alles auf das alte Verhalten zurueck, statt falsche
// Texte zu zeigen.
var
  Idx : Integer;
begin
  Result := Default(TRuleMeta);
  Result.ID              := RuleIdAt(Ord(K));
  Result.Kind            := K;
  Result.Name            := KindName(K);
  // BEIDE aus KIND_META, nicht nur der Typ.
  //
  // Hier stand bis zum 2026-08-24 ein pauschales lsWarning, waehrend die
  // Zeile darunter den Typ laengst korrekt aus KIND_META zog - eine von
  // zwei Angaben war verdrahtet, die andere nicht. Im IDE-Plugin ist der
  // Fallback der NORMALFALL (die BPL liegt im Embarcadero-Verzeichnis,
  // die JSON wird nie gefunden - s. Kommentar oben), also zeigte das
  // Profil-Fenster dort bei JEDER Regel "Warning", waehrend die
  // Standalone Error/Warning/Hint auseinanderhielt. Aufgefallen an genau
  // diesem Unterschied zwischen den beiden Oberflaechen.
  //
  // Betrifft nicht nur die Anzeige: die Katalog-Severity speist die
  // SARIF-Level und den Sonar-Export.
  Result.DefaultSeverity := KindDefaultSeverity(K);
  Result.FindingType     := KindFindingType(K);

  if FallbackZeileVon(K, Idx) then   // Index UND RuleID passen zu K
  begin
    if RULE_CATALOG_DATA[Idx].Name <> '' then
      Result.Name := RULE_CATALOG_DATA[Idx].Name;
    Result.ShortDescription := RULE_CATALOG_DATA[Idx].ShortDesc;
    Result.BadExample       := RULE_CATALOG_DATA[Idx].BadEx;
    Result.GoodExample      := RULE_CATALOG_DATA[Idx].GoodEx;
    Result.Anchor           := RULE_CATALOG_DATA[Idx].Anchor;
    Result.FixMode          := RULE_CATALOG_DATA[Idx].FixMode;
    Result.EditorHelp       := RULE_CATALOG_DATA[Idx].EditorHelp
                               and (Result.FixMode <> 'none');
    if Result.EditorHelp then
      Result.EditorHelps    := EditorHelpsAusText(RULE_CATALOG_DATA[Idx].EditorHelps);
  end;
end;

class procedure TRuleCatalog.LoadFallback;
// Wird gerufen wenn rules/sca-rules.json fehlt oder kaputt ist. Erzeugt
// Minimal-Metadaten pro TFindingKind aus KIND_META, damit der restliche
// Code (SARIF-Export, Reports) ohne Crash weiterlaeuft.
var
  K    : TFindingKind;
  Meta : TRuleMeta;
begin
  FToolName    := 'StaticCodeAnalyser';
  FToolVersion := '0.0.0';
  FToolUri     := 'https://github.com/nrodear/StaticCodeAnalyser';

  for K := Low(TFindingKind) to High(TFindingKind) do
  begin
    Meta := MakeFallbackMeta(K);
    // ShortDescription: MakeFallbackMeta liefert sie seit 2026-07-26 aus der
    // einkompilierten Tabelle. Nur wenn die nichts hergibt (Drift-Guard hat
    // abgelehnt), auf den Kind-Namen zurueckfallen - vorher stand hier eine
    // unbedingte Zuweisung, die den Katalogtext ueberschrieben haette.
    if Meta.ShortDescription = '' then
      Meta.ShortDescription := KindName(K);
    FRules.AddOrSetValue(K, Meta);
    FRulesByID.AddOrSetValue(Meta.ID, Meta);
  end;

  // Bundled-Profile auch im Fallback-Mode anbieten - sonst zeigt der
  // Combo im IDE-Plugin nur "default" wenn die JSON nicht ladbar war.
  // Inhalte muessen mit rules/sca-rules.json profiles-Block synchron
  // bleiben - bei Aenderungen DORT auch hier nachziehen. Wie gut das
  // abgesichert ist, ist je Profil verschieden: fuer 'strict', 'default'
  // und 'style' pruefen die drei Profile*-Tests in uTestRuleCatalog auch
  // die MENGEN; fuer die uebrigen deckt ProfileNamesIncludesBundled nach
  // wie vor nur die Namen ab. Genau diese Luecke hat den C1-Beschluss am
  // 2026-08-02 hier zunaechst nicht ankommen lassen.
  // 'strict' ist das Profil, das ALLES bedeutet - hier und nur hier haengt
  // die Vollstaendigkeits-Zusage.
  FProfiles.AddOrSetValue('strict', AllKinds);
  // 'style' = die reinen Konventions-Regeln, die seit dem C1-Beschluss
  // (2026-08-02) nicht mehr im Default stecken: zusammen 48,1 % aller
  // Funde auf dem Referenzkorpus bei 0-4 % FP-Quote. Sie sind richtig,
  // aber sie sind das Erste, was ein Neuanwender sieht.
  //
  // fkIfElseBegin kam am 2026-08-03 dazu. Die Analyse vom 2026-08-01
  // nannte SIEBEN solche Regeln, C1 verschob sechs - diese blieb ohne
  // Grund liegen. Sie ist dieselbe Bauart wie fkBeginEndRequired
  // daneben: Code Smell, Hint, reine Frage der Schreibweise.
  //
  // fkFunctionNameAsResult (SCA204) seit 2026-10-25 (Nico: "Stil
  // entscheidet das Team-Profil"): 'GetCount := ..' statt 'Result := ..'
  // ist richtig, nur altmodisch - nicht in den Default.
  FProfiles.AddOrSetValue('style',
    [fkPublicMemberWithoutDoc, fkNilComparison, fkBeginEndRequired,
     fkWithStatement, fkClassPerFile, fkDfmHardcodedCaption,
     fkIfElseBegin, fkFunctionNameAsResult]);
  // 'default' = alles ausser 'style'. Bewusst als Differenz gebildet und
  // nicht als zweite Liste: so kann ein neues Kind hier gar nicht erst
  // durchfallen, und der Fallback bleibt automatisch synchron mit der
  // style-Menge darueber.
  FProfiles.AddOrSetValue('default',
    AllKinds - FProfiles['style']);
  FProfiles.AddOrSetValue('ide-fast',
    [fkMemoryLeak, fkSQLInjection, fkHardcodedSecret, fkFormatMismatch,
     fkNilDeref, fkMissingFinally, fkDivByZero, fkDeadCode,
     fkDebugOutput, fkFileReadError,
     fkDfmHardcodedDbCreds, fkDfmDeadEvent, fkDfmDuplicateBinding,
     fkDfmSchemaMismatch, fkDfmCircularDataSource, fkDfmSqlFromUserInput,
     fkDfmRequiredFieldUnbound, fkDfmRequiredFieldNotVisible,
     fkDfmCrossFormCoupling, fkDfmActionMismatch, fkParamNameMismatch]);
  FProfiles.AddOrSetValue('security',
    [fkSQLInjection, fkHardcodedSecret, fkHardcodedPath,
     fkInsecureCryptoAlgorithm, fkCommandInjection,
     fkDfmHardcodedDbCreds, fkDfmSqlFromUserInput,
     fkHardcodedIpAddress, fkHardcodedIpInConfig,
     // SCA218 DataSetFilterInjection (Konzept_FilterInjection E1, 2026-12-11).
     fkDataSetFilterInjection]);
  FProfiles.AddOrSetValue('bugs-only',
    [fkMemoryLeak, fkFormatMismatch, fkNilDeref, fkDivByZero,
     fkSQLInjection, fkHardcodedSecret, fkFileReadError,
     fkDfmDuplicateBinding, fkDfmDeadEvent, fkDfmSchemaMismatch,
     fkDfmCircularDataSource, fkDfmRequiredFieldUnbound,
     fkDfmRequiredFieldNotVisible, fkDfmCrossFormCoupling,
     fkDfmActionMismatch, fkDuplicateInterfaceGuid, fkParamNameMismatch, fkComparisonPrecedence, fkLoopPastHighBound,
     fkFunctionNameRecursion,
     // SCA207 FragileNonAsciiIdentifier (Nico-Entscheid 2026-11-06): ein
     // latenter Baubruch (Formatter zerlegt den Namen, FPC lehnt ihn ab).
     fkFragileNonAsciiIdentifier,
     // SCA219 IdeNotifierExceptionEscape (Nico-Entscheid 2026-12-19): eine
     // Ausnahme, die einen IDE-Callback verlaesst, bricht den IDE-Ablauf ab.
     fkIdeNotifierExceptionEscape]);
  FProfiles.AddOrSetValue('code-quality',
    [fkEmptyExcept, fkUnusedUses, fkMissingFinally, fkDeadCode,
     fkLongMethod, fkLongParamList, fkMagicNumber, fkDebugOutput,
     fkDeepNesting, fkTodoComment, fkEmptyMethod, fkCyclomaticComplexity,
     fkDuplicateString, fkDuplicateBlock,
     fkDfmDefaultName, fkDfmHardcodedCaption, fkDfmOrphanHandler,
     fkDfmEmptyBoundEvent, fkDfmFieldTypeMismatch, fkDfmTabOrderConflict,
     fkDfmForbiddenClass, fkDfmDbInUiForm, fkDfmLayerViolation,
     fkDfmGodHandler,
     // Review 2026-07-30: beide Projekt-Hygiene-Kinds - die JSON fuehrte
     // NotIncludedInProject schon, der Fallback keines von beiden; seit
     // dem 194/195-Split verschwand ein per uses gezogener Orphan unter
     // diesem Profil sonst ersatzlos (Emit195=False frisst den Fund).
     fkNotIncludedInProject, fkUsedButNotInProject,
     // SCA206 FormatterMarker (Nico-Entscheid E7, 2026-11-06): Pflege des
     // Formatter-Bereichs, kein Bug - code-quality, nicht ide-fast/bugs-only.
     fkFormatterMarker]);
  FProfiles.AddOrSetValue('dfm-only',
    [fkDfmDefaultName, fkDfmHardcodedCaption, fkDfmHardcodedDbCreds,
     fkDfmDuplicateBinding, fkDfmDeadEvent, fkDfmOrphanHandler,
     fkDfmEmptyBoundEvent, fkDfmSchemaMismatch, fkDfmCircularDataSource,
     fkDfmSqlFromUserInput, fkDfmRequiredFieldUnbound,
     fkDfmRequiredFieldNotVisible, fkDfmFieldTypeMismatch,
     fkDfmTabOrderConflict, fkDfmForbiddenClass, fkDfmDbInUiForm,
     fkDfmCrossFormCoupling, fkDfmLayerViolation, fkDfmGodHandler,
     fkDfmActionMismatch]);
end;

{ ---- Public API ---- }

class function TRuleCatalog.GetRuleCanonical(K: TFindingKind): TRuleMeta;
begin
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    if not FRules.TryGetValue(K, Result) then
    begin
      // Should not happen wenn LoadFallback alles fuellt.
      Result := MakeFallbackMeta(K);
    end;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.GetRuleByIDCanonical(const ID: string;
  out Meta: TRuleMeta): Boolean;
begin
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    Result := FRulesByID.TryGetValue(ID, Meta);
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.GetRule(K: TFindingKind;
  const ALang: string): TRuleMeta;
begin
  Result := GetRuleCanonical(K);   // Record-KOPIE - FRules bleibt englisch
  ApplyOverlayTo(Result, ALang);
end;

class function TRuleCatalog.GetRuleByID(const ID, ALang: string;
  out Meta: TRuleMeta): Boolean;
begin
  Result := GetRuleByIDCanonical(ID, Meta);
  if Result then
    ApplyOverlayTo(Meta, ALang);
end;

{ ---- Sprach-Overlays (2026-08-19) ---- }

class procedure TRuleCatalog.ApplyOverlayTo(var Meta: TRuleMeta;
  const ALang: string);
// Legt die uebersetzten Felder UEBER die Kopie. Feldweise Rueckfaelle sind
// Vertrag (Overlay-Schema): ein leeres Feld heisst Englisch, kein Fehler.
var
  Ov    : TOverlayMap;
  Txt   : TRuleTextOverlay;
  ANorm : string;
begin
  ANorm := NormalizeLangCode(ALang);
  if (ANorm = '') or (ANorm = 'en') or not Assigned(FOverlays) then Exit;
  // Lookup UND Feld-Anwendung unter dem Monitor: Reload leert FOverlays
  // (doOwnsValues gibt die Maps frei) - ein sperrfreier TryGetValue auf
  // der zurueckgegebenen Map waere gegen ein paralleles Reload ein
  // Use-after-free. TMonitor ist reentrant, EnsureOverlay darf ihn
  // darunter erneut nehmen. Kosten: ein Dictionary-Get pro Anzeige-
  // Zugriff unter Lock - kein Scan-Pfad, das traegt. Seit 2026-10-14
  // ist es DERSELBE Monitor wie fuer den Katalog (FGuard, s. dort).
  TMonitor.Enter(FGuard);
  try
    Ov := EnsureOverlay(ANorm);
    if not Assigned(Ov) or not Ov.TryGetValue(Meta.ID, Txt) then Exit;
    if Txt.Name             <> '' then Meta.Name             := Txt.Name;
    if Txt.ShortDescription <> '' then Meta.ShortDescription := Txt.ShortDescription;
    if Txt.FullDescription  <> '' then Meta.FullDescription  := Txt.FullDescription;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.EnsureOverlay(const ANorm: string): TOverlayMap;
// Ein Ladeversuch pro Sprache pro Prozess; auch "keine Uebersetzung"
// wird als LEERE Map gecacht (Negativ-Cache) - sonst griffe jeder Fund
// erneut auf die Platte. Rangfolge: lose Datei schlaegt einkompilierte
// Tabelle, dieselbe wie bei den externen .po-Dateien.
//
// Nebenlaeufigkeit: JEDER Zugriff auf FOverlays und seine Maps laeuft
// unter TMonitor(FGuard) - der Leser (ApplyOverlayTo) genauso wie das
// Clear in Reload. Ein sperrfreier Lesepfad waere gegen Reload ein
// Use-after-free, denn doOwnsValues gibt die Maps beim Clear frei.
// Denselben Monitor haelt seit 2026-10-14 auch der Katalog (FRules,
// FProfiles): Reload ruft nicht nur der Test, sondern auch das Profil-
// Fenster (uProfileViewer 'Neu laden') - waehrend eines Massenscans
// lesen die Worker gleichzeitig (Review Bereich C, Blocker 2). Ein
// Sprachwechsel fasst FRules trotzdem nie an: er legt die Overlay-
// Felder nur ueber die RECORD-KOPIE.
begin
  Result := nil;
  if (ANorm = '') or (ANorm = 'en') or not Assigned(FOverlays) then Exit;
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;   // FResolvedJsonPath muss stehen, bevor gesucht wird
    if FOverlays.TryGetValue(ANorm, Result) then Exit;
    Result := LoadOverlayFile(FindOverlayFile(ANorm));
    if not Assigned(Result) then
      Result := EmbeddedOverlay(ANorm);
    if not Assigned(Result) then
      Result := TOverlayMap.Create;   // Negativ-Cache
    FOverlays.Add(ANorm, Result);
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.FindOverlayFile(const ANorm: string): string;
// Erst NEBEN dem gefundenen Katalog (dieselbe rules\-Ablage), dann die
// volle Kandidatenkette. Der JsonFilePath-Override zaehlt hier bewusst
// nicht (s. FindJsonFile).
var
  Kandidat : string;
begin
  if FResolvedJsonPath <> '' then
  begin
    Kandidat := Format('%ssca-rules.%s.json',
      [ExtractFilePath(FResolvedJsonPath), ANorm]);
    if TFile.Exists(Kandidat) then Exit(Kandidat);
  end;
  Result := FindRulesFile('rules' + PathDelim + 'sca-rules.' + ANorm + '.json');
end;

function OverlayFromJson(Root: TJSONObject;
  const AFileName, ACatalogVersion: string): TOverlayMap;
// Feld-Extraktion aus dem geparsten Overlay; nil, wenn die Struktur
// nicht passt. Typfehler (GetValue<string> wirft) verlassen die
// Funktion per Exception - dann raeumt das except die halbe Map ab und
// re-raist; LoadOverlayFile uebersetzt jede Exception in nil.
// Eigene Funktion statt zweitem try in LoadOverlayFile: eine
// Schachtelung faellt unter die NestedTry-Regel des Self-Scans.
// UNIT-Funktion statt Klassenmethode: die Signatur braucht
// TJSONObject, und eine Deklaration in der Klasse zoege System.JSON
// in die interface-uses (E2003-Falle) - die Katalogversion kommt
// deshalb als Parameter, strict private ist hier unsichtbar.
var
  RulesO  : TJSONObject;
  RObj    : TJSONObject;
  V       : TJSONValue;
  BasedOn : string;
  i       : Integer;
  Pair    : TJSONPair;
  Txt     : TRuleTextOverlay;
begin
  Result := nil;
  // basedOn-Drift: Overlay TROTZDEM verwenden (veralteter Text ist
  // besser als keiner), aber sichtbar machen. Der harte Riegel
  // sitzt im CI (tools/rules_doc_gate.py prueft basedOn gegen die
  // Katalogversion und Fremd-IDs als Fehler). Bewusste Luecke: die
  // Warnung braucht BEIDE Versionen - laeuft der Katalog im
  // Fallback (Katalogversion leer), wird ein beliebig altes
  // Overlay stumm genutzt. Auch dann gilt: veralteter Text
  // schlaegt keinen Text.
  BasedOn := Root.GetValue<string>('basedOn', '');
  if (BasedOn <> '') and (ACatalogVersion <> '') and
     (BasedOn <> ACatalogVersion) then
    // noinspection DebugOutput
    // Diagnose-Kanal wie bei der Profil-Warnung in GetProfile:
    // die Engine hat keine UI, und ein veraltetes Overlay soll
    // sichtbar sein, ohne den Lauf zu stoeren.
    DebugTrace(Format(
      'TRuleCatalog: Overlay %s basedOn=%s, Katalog=%s - Texte evtl. veraltet',
      [ExtractFileName(AFileName), BasedOn, ACatalogVersion]));
  V := Root.FindValue('rules');
  if not (V is TJSONObject) then Exit;
  RulesO := TJSONObject(V);
  Result := TOverlayMap.Create;
  try
    for i := 0 to RulesO.Count - 1 do
    begin
      Pair := RulesO.Pairs[i];
      if not (Pair.JsonValue is TJSONObject) then Continue;
      RObj := TJSONObject(Pair.JsonValue);
      Txt.Name             := RObj.GetValue<string>(JSON_FLD_NAME, '');
      Txt.ShortDescription := RObj.GetValue<string>('shortDescription', '');
      Txt.FullDescription  := RObj.GetValue<string>('fullDescription', '');
      Result.AddOrSetValue(Pair.JsonString.Value, Txt);
    end;
  except
    // Halbe Map einsammeln, Fehler weiterreichen - nicht verschlucken:
    // die nil-Uebersetzung ist Sache von LoadOverlayFile.
    FreeAndNil(Result);
    raise;
  end;
end;

class function TRuleCatalog.LoadOverlayFile(const AFileName: string): TOverlayMap;
// nil bei JEDEM Problem - der Aufrufer faellt auf die einkompilierte
// Tabelle zurueck. Explizit TEncoding.UTF8: ReadAllText ohne Encoding
// nimmt bei fehlendem BOM ANSI an - Mojibake in genau den Umlauten und
// Akzenten, die der Sinn des Features sind. Groessendeckel wie bei den
// externen .po-Dateien: die Overlays sind ~40 KB, alles jenseits von
// 4 MB ist keine Uebersetzung.
const
  MAX_OVERLAY_BYTES = 4 * 1024 * 1024;
var
  Json : TJSONValue;
begin
  Result := nil;
  if (AFileName = '') or not TFile.Exists(AFileName) then Exit;
  Json := nil;
  try
    if TFile.GetSize(AFileName) > MAX_OVERLAY_BYTES then Exit;
    Json := TJSONObject.ParseJSONValue(
      TFile.ReadAllText(AFileName, TEncoding.UTF8));
    if Json is TJSONObject then
      Result := OverlayFromJson(TJSONObject(Json), AFileName, FCatalogVersion);
  except
    // Breiter Fang mit Absicht: die lose Datei ist der dokumentierte
    // Editierweg fuer Uebersetzer - neben Lese- und Parse-Fehlern
    // werfen auch TYPfehler ("name": null, Objekt statt String) erst
    // in OverlayFromJson. Der Vertrag oben heisst "nil bei JEDEM
    // Problem": zurueck auf die einkompilierte Tabelle, statt den
    // Fehler in den Anzeigepfad durchzureichen. (Die halbe Map raeumt
    // OverlayFromJson vor dem re-raise selbst ab.)
    Result := nil;
  end;
  Json.Free;   // Exit oben laeuft nur VOR der Zuweisung (Json = nil)
end;

class function TRuleCatalog.EmbeddedOverlay(const ANorm: string): TOverlayMap;
// Einkompilierte Uebersetzungen aus uRuleCatalogOverlay.inc - im
// IDE-Plugin der Normalfall (die BPL findet die losen JSONs meist nicht,
// s. MakeFallbackMeta). Der Positions-Check unten faengt nur GROBE
// Verrutscher (Luecken, kaputte Generator-Ausgabe): eine STALE Tabelle
// nach einer Enum-Einfuegung in der Mitte besteht ihn, weil der
// Generator immer dicht durchnummeriert - sie truege dann den Text des
// ALTEN Kinds unter der neuen ID. Der wirksame Schutz dagegen sind der
// Konsistenz-Test KindOrdinalMatchesID plus das CI-Gate
// gen-rules-inc.py --check (beide .inc muessen byte-aktuell sein).

  function MapAus(const Tbl: array of TRuleOverlayData): TOverlayMap;
  var
    Idx : Integer;
    Txt : TRuleTextOverlay;
  begin
    Result := TOverlayMap.Create;
    for Idx := 0 to High(Tbl) do
      if SameText(Tbl[Idx].RuleID, RuleIdAt(Idx)) then
      begin
        Txt.Name             := Tbl[Idx].Name;
        Txt.ShortDescription := Tbl[Idx].ShortDesc;
        Txt.FullDescription  := Tbl[Idx].FullDesc;
        Result.AddOrSetValue(Tbl[Idx].RuleID, Txt);
      end;
  end;

begin
  if ANorm = 'de' then
    Result := MapAus(RULE_OVERLAY_DE)
  else if ANorm = 'fr' then
    Result := MapAus(RULE_OVERLAY_FR)
  else
    Result := nil;
end;

class procedure TRuleCatalog.ForEach(AProc: TProc<TRuleMeta>);
// Der Rueckruf laeuft AUSSERHALB des Monitors (er darf beliebig lange
// dauern und selbst den Katalog fragen); jede Kopie holt sich
// GetRuleCanonical einzeln unter dem Monitor.
var
  K : TFindingKind;
begin
  for K := Low(TFindingKind) to High(TFindingKind) do
    AProc(GetRuleCanonical(K));
end;

class function TRuleCatalog.Count: Integer;
begin
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    Result := FRules.Count;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.ToolName: string;
begin
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    Result := FToolName;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.ToolVersion: string;
begin
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    Result := FToolVersion;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.ToolUri: string;
begin
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    Result := FToolUri;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.GetProfile(const Name: string): TFindingKinds;
// Unbekannte oder leere Namen liefern AllKinds (= kein Filter). 'default'
// ist garantiert vorhanden (siehe LoadFromJsonFile / LoadFallback).
var
  Lookup : string;
begin
  Lookup := Trim(Name);
  if Lookup = '' then Exit(AllKinds);
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    if not FProfiles.TryGetValue(Lookup, Result) then
    begin
      // noinspection DebugOutput (Diagnose-Kanal, Politik s. Overlay-Warnung)
      DebugTrace(Format(
        'TRuleCatalog: profile "%s" nicht gefunden, fallback auf AllKinds',
        [Lookup]));
      Result := AllKinds;
    end;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.ParseProfileTokens(const ATokens: TArray<string>): TFindingKinds;
// Token-Semantik EINES Profil-Arrays, von links nach rechts:
//   '*'                  alle Kinds
//   'Kind'               aufnehmen
//   '!Kind' bzw. '-Kind' entfernen
// Unbekannte Tokens werden still ignoriert - eine neuere JSON darf
// Detektornamen fuehren, die dieses Binary noch nicht kennt.
//
// Nimmt Strings, nicht das TJSONArray: die Klasse steht im
// interface-Abschnitt, System.JSON aber erst im implementation-uses -
// ein JSON-Typ in der Deklaration zoege eine E2003-Kaskade nach sich.
//
// Stand 2026-08-24 aus LoadFromJsonFile herausgezogen: die eigenen
// Profile brauchen exakt dieselbe Semantik, und zwei Kopien davon
// waeren genau die Art Drift, die man erst bemerkt, wenn ein Profil in
// der Oberflaeche anders wirkt als in der CLI.
var
  i     : Integer;
  Token : string;
  KK    : TFindingKind;
begin
  Result := [];
  for i := 0 to High(ATokens) do
  begin
    Token := ATokens[i];
    if Token = '*' then
      Result := Result + AllKinds
    else if (Length(Token) >= 2) and ((Token[1] = '!') or (Token[1] = '-')) and
            KindFromName(Copy(Token, 2, MaxInt), KK) then
      Exclude(Result, KK)
    else if KindFromName(Token, KK) then
      Include(Result, KK);
  end;
end;

class function TRuleCatalog.UserProfilesFilePath: string;
// Dasselbe Verzeichnis wie TIgnoreList.ConfigDir: beide nehmen es aus
// uScaConfigDir (Common-Blatt-Unit, Review Woche G05-21) - uRuleCatalog
// liegt in Common und darf nicht nach Infrastructure greifen.
begin
  if FUserProfPath <> '' then Exit(FUserProfPath);
  Result := ScaConfigDir + 'profiles.json';
end;

class function TRuleCatalog.IsBuiltInProfile(const AName: string): Boolean;
begin
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    Result := FBuiltIn.ContainsKey(Trim(AName));
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.ReadProfilesFile(const AFileName: string;
  ADest: TDictionary<string, TFindingKinds>; out AError: string): Boolean;
var
  Text     : string;
  Root     : TJSONValue;
  Obj      : TJSONObject;
  Profiles : TJSONObject;
  Pair     : TJSONPair;
  i        : Integer;
  Name     : string;
begin
  Result := False;
  AError := '';
  if not TFile.Exists(AFileName) then
  begin
    AError := Format(_('File not found: %s'), [AFileName]);
    Exit;
  end;

  try
    Text := TFile.ReadAllText(AFileName, TEncoding.UTF8);
    // TFile.WriteAllText stellt der Datei mit TEncoding.UTF8 eine BOM
    // voran. Ob der Leser sie schluckt, haengt am Verhalten von
    // TStreamReader; bleibt sie stehen, liefert ParseJSONValue nil - und
    // die Profile waeren still weg, ohne Fehler, ohne Hinweis.
    if (Text <> '') and (Text[1] = #$FEFF) then
      Delete(Text, 1, 1);
    Root := TJSONObject.ParseJSONValue(Text);
  except
    // noinspection ExceptionTooGeneral (Lade-Robustheitsgrenze: defekte Konfig darf den Lauf nicht stoppen; Diagnose via DebugOutput-Kanal)
    on E: Exception do
    begin
      AError := Format(_('Cannot read %s: %s'), [AFileName, E.Message]);
      Exit;
    end;
  end;

  if not (Root is TJSONObject) then
  begin
    Root.Free;
    AError := Format(_('%s is not a valid JSON object.'), [AFileName]);
    Exit;
  end;

  Obj := TJSONObject(Root);
  try
    // Volle Datei oder blosse Abbildung: fehlt "profiles", nehmen wir
    // das Wurzelobjekt selbst. Nicht-Array-Werte werden dabei ohnehin
    // uebersprungen, ein versehentlich uebergebenes sca-rules.json
    // liefert also einfach nichts statt Unsinn.
    if Obj.FindValue('profiles') is TJSONObject then
      Profiles := TJSONObject(Obj.FindValue('profiles'))
    else
      Profiles := Obj;

    for i := 0 to Profiles.Count - 1 do
    begin
      Pair := Profiles.Pairs[i];
      if not (Pair.JsonValue is TJSONArray) then Continue;
      if not IstTokenListe(TJSONArray(Pair.JsonValue)) then Continue;
      Name := Trim(Pair.JsonString.Value);
      if Name = '' then Continue;
      ADest.AddOrSetValue(Name,
        ParseProfileTokens(JsonArrayToStrings(Pair.JsonValue as TJSONArray)));
    end;
    Result := True;
  finally
    Root.Free;
  end;
end;

procedure SortiereOrdinal(AListe: TStringList);
// Stellt AListe auf ordinalen, gross/klein-scharfen Vergleich. Noetig fuer
// die Lader der Profildateien: TStringList vergleicht sonst per
// AnsiCompareText, und dort sind 'MyTeam' und 'myteam' GLEICH - welche
// Schreibweise "die alphabetisch letzte" ist, entschieden dann
// Dictionary-Reihenfolge und QuickSort-Pivot statt des Alphabets
// (Review p/projekt-profil). Ordinal steht 'MyTeam' fest vor 'myteam'.
begin
  AListe.CaseSensitive := True;
  AListe.UseLocale     := False;
end;

class procedure TRuleCatalog.LoadUserProfiles;
// Liest profiles.json, falls vorhanden. Fehler sind hier NIE fatal: eine
// kaputte oder halb geschriebene Datei darf das Werkzeug nicht am Start
// hindern, sie kostet nur die eigenen Profile.
var
  Gelesen : TDictionary<string, TFindingKinds>;
  Fehler  : string;
  Eintrag : TPair<string, TFindingKinds>;
begin
  if not TFile.Exists(UserProfilesFilePath) then Exit;

  Gelesen := TDictionary<string, TFindingKinds>.Create;
  try
    if not ReadProfilesFile(UserProfilesFilePath, Gelesen, Fehler) then
    begin
      // noinspection DebugOutput (Diagnose-Kanal, Politik s. Overlay-Warnung)
      DebugTrace('TRuleCatalog: ' + Fehler +
        ' - eigene Profile fehlen');
      Exit;
    end;
    // SORTIERT uebernehmen, nicht in Dictionary-Reihenfolge: seit dem
    // case-insensitiven Katalog (G5-4) kollidieren Alt-Duplikate wie
    // 'myteam'/'MyTeam' aus der Datei auf DENSELBEN Schluessel - ohne
    // feste Reihenfolge bestimmte die Hash-Ordnung willkuerlich den
    // Gewinner, und der Verlierer fiel beim naechsten Schreiben still
    // aus der Datei (finales Review, R7). Jetzt gewinnt deterministisch
    // der alphabetisch letzte, und jede Kollision wird gemeldet.
    var Namen := TStringList.Create;
    try
      SortiereOrdinal(Namen);
      for Eintrag in Gelesen do
        Namen.Add(Eintrag.Key);
      Namen.Sort;
      for var i := 0 to Namen.Count - 1 do
      begin
        // Ein eigenes Profil darf ein eingebautes NICHT verdecken. Sonst
        // haette derselbe Name je nach Rechner eine andere Bedeutung,
        // und ein SARIF-Vergleich zweier Maschinen waere wertlos. Seit
        // G5-4 greift das auch fuer 'Default' vs. 'default' - so ein
        // Altbestand wird NICHT mehr geladen und faellt beim naechsten
        // Schreiben aus der Datei. Das passiert jetzt LAUT statt stumm.
        if FBuiltIn.ContainsKey(Namen[i]) then
        begin
          // noinspection DebugOutput (Diagnose-Kanal, Politik s. Overlay-Warnung)
          DebugTrace(Format(
            'TRuleCatalog: eigenes Profil "%s" kollidiert (case-insensitiv) ' +
            'mit einem eingebauten und wird ignoriert', [Namen[i]]));
          Continue;
        end;
        if FProfiles.ContainsKey(Namen[i]) and not FBuiltIn.ContainsKey(Namen[i]) then
          // noinspection DebugOutput (Diagnose-Kanal, Politik s. Overlay-Warnung)
          DebugTrace(Format(
            'TRuleCatalog: profiles.json enthaelt "%s" in mehreren ' +
            'Schreibweisen - die alphabetisch letzte gewinnt', [Namen[i]]));
        FProfiles.AddOrSetValue(Namen[i], Gelesen[Namen[i]]);
      end;
    finally
      Namen.Free;
    end;
  finally
    Gelesen.Free;
  end;
end;

function ProjektWurzelVon(const ARoot: string): string;
// Normalform der Projektwurzel: eine Datei (.dproj, .groupproj, .pas)
// steht fuer ihren Ordner, der Pfad wird absolut und verliert den
// abschliessenden Trenner - ausser an der Laufwerkswurzel, wo 'C:' ein
// anderer Ort waere als 'C:\'. TFile.Exists ist fuer Ordner False, ein
// Ordner bleibt also Ordner.
begin
  Result := Trim(ARoot);
  if Result = '' then Exit;
  if TFile.Exists(Result) then
    Result := ExtractFileDir(Result);
  Result := ExpandFileName(Result);
  if Length(Result) > 3 then
    Result := ExcludeTrailingPathDelimiter(Result);
end;

function ProfilSchluesselVon(ADict: TDictionary<string, TFindingKinds>;
  const AName: string): string;
// Der Schluessel in der Schreibweise, in der ihn ADict fuehrt. Das
// Dictionary vergleicht case-insensitiv, TryGetValue liefert aber nur den
// Wert - wer ein eigenes Profil beiseitelegt, muss es unter SEINEM Namen
// zurueckschreiben ('MyTeam'), nicht unter dem der Projektdatei
// ('myteam'), sonst aendert ein Speichern die Datei des Anwenders.
var
  Key : string;
begin
  for Key in ADict.Keys do
    if SameText(Key, AName) then Exit(Key);
  Result := AName;
end;

class function TRuleCatalog.ProjectProfilesFileFor(const ARoot: string): string;
// Ordner '.sca' wie die lokale Baseline (uBaseline, SCA_DIR): die
// Projektablage des Werkzeugs ist EIN Ordner, nicht eine Datei je
// Zweck in der Wurzel.
var
  Wurzel : string;
begin
  Wurzel := ProjektWurzelVon(ARoot);
  if Wurzel = '' then Exit('');
  Result := IncludeTrailingPathDelimiter(Wurzel) + '.sca' + PathDelim +
    'profiles.json';
end;

class procedure TRuleCatalog.AddProjectNote(const ANote: string);
// Ein Hinweis geht an BEIDE Kanaele: an den Aufrufer (ProjectProfileNotes,
// die CLI schreibt ihn auf stderr) und an OutputDebugString wie jede
// andere Ladediagnose des Katalogs - EXE und IDE-Plugin haben keine
// Konsole, dort ist das der Kanal (s. LoadUserProfiles).
begin
  FProjectNotes := FProjectNotes + [ANote];
  // noinspection DebugOutput (Diagnose-Kanal, Politik s. Overlay-Warnung)
  DebugTrace('TRuleCatalog: ' + ANote);
end;

class procedure TRuleCatalog.DropProjectProfiles;
// Nimmt die Projekt-Profile aus FProfiles und setzt die verdeckten
// eigenen in ihrer Schreibweise zurueck. Danach sieht FProfiles aus wie
// direkt nach LoadUserProfiles. Laeuft unter FGuard (UseProjectRoot).
var
  Name    : string;
  Eintrag : TPair<string, TFindingKinds>;
begin
  for Name in FProjectNames.Keys do
    FProfiles.Remove(Name);
  for Eintrag in FShadowedUser do
    FProfiles.AddOrSetValue(Eintrag.Key, Eintrag.Value);
  FProjectNames.Clear;
  FShadowedUser.Clear;
  FProjectNotes := nil;
end;

class procedure TRuleCatalog.AdoptProjectProfile(const AName, AFile: string;
  const AKinds: TFindingKinds);
// Uebernimmt EIN Profil der Projektdatei nach FProfiles - samt der
// Kollisionsregeln und ihrer Hinweise. Laeuft unter FGuard
// (LoadProjectProfiles), Namen kommen sortiert herein.
var
  Key : string;
begin
  // Eingebaute Namen sind reserviert, aus demselben Grund wie bei den
  // eigenen Profilen: derselbe Name haette sonst je Projekt eine andere
  // Bedeutung, und ein SARIF-Vergleich waere wertlos.
  if FBuiltIn.ContainsKey(AName) then
  begin
    AddProjectNote(Format(
      _('Project profile "%s" in %s is ignored: the name belongs to a built-in profile.'),
      [AName, AFile]));
    Exit;
  end;
  if FProjectNames.ContainsKey(AName) then
    AddProjectNote(Format(
      _('%s contains "%s" in several spellings - the alphabetically last one wins.'),
      [AFile, AName]))
  else if FProfiles.ContainsKey(AName) then
  begin
    // Das Projekt gewinnt - das eigene Profil wird beiseitegelegt, nicht
    // verworfen (WriteUserProfiles schreibt es weiter, DropProjectProfiles
    // setzt es zurueck).
    Key := ProfilSchluesselVon(FProfiles, AName);
    FShadowedUser.AddOrSetValue(Key, FProfiles[Key]);
    AddProjectNote(Format(
      _('Project profile "%s" from %s replaces your own profile of the same name for this project.'),
      [AName, AFile]));
  end;
  // Leer heisst fuer die Engine "kein Filter" (DetectorEnabledKinds = []):
  // ein Profil aus lauter unbekannten Namen faehrt ALLE Regeln. Bei
  // profiles.json ist das genauso; hier wird es wenigstens gesagt, weil
  // eine Projektdatei durch viele Haende und SCA-Versionen geht.
  if AKinds = [] then
    AddProjectNote(Format(
      _('Project profile "%s" in %s names no rule this version knows - it runs all rules.'),
      [AName, AFile]));
  // Remove vor Add: AddOrSetValue behielte die Schreibweise des eigenen
  // Profils, im Combo soll aber die der Projektdatei stehen.
  FProfiles.Remove(AName);
  FProfiles.Add(AName, AKinds);
  FProjectNames.Remove(AName);
  FProjectNames.Add(AName, True);
end;

class procedure TRuleCatalog.LoadProjectProfiles;
// Liest die Projektdatei der aktuellen Wurzel zu FProfiles dazu. Laeuft
// unter FGuard, nach LoadUserProfiles (EnsureLoaded) bzw. nach
// DropProjectProfiles (UseProjectRoot) - in beiden Faellen enthaelt
// FProfiles kein Projekt-Profil mehr, die Merklisten werden deshalb nur
// geleert, nicht zurueckgespielt.
//
// Derselbe Leser wie fuer profiles.json (ReadProfilesFile): dasselbe
// Format, dieselbe Token-Semantik, unbekannte Kind-Namen werden wie dort
// still uebergangen - eine Projektdatei, die mit einer neueren SCA-Version
// geschrieben wurde, darf Regeln nennen, die dieses Binary noch nicht
// kennt. SORTIERT uebernommen aus demselben Grund wie in LoadUserProfiles:
// bei zwei Schreibweisen desselben Namens gewinnt deterministisch die
// alphabetisch letzte.
var
  Datei   : string;
  Gelesen : TDictionary<string, TFindingKinds>;
  Namen   : TStringList;
  Eintrag : TPair<string, TFindingKinds>;
  Fehler  : string;
  i       : Integer;
begin
  FProjectNames.Clear;
  FShadowedUser.Clear;
  FProjectNotes := nil;
  if FProjectRoot = '' then Exit;
  Datei := ProjectProfilesFileFor(FProjectRoot);
  // Keine Datei ist der Normalfall jedes Projekts - kein Hinweis, und
  // FProfiles bleibt, wie es ohne Projekt-Profile war.
  if not TFile.Exists(Datei) then Exit;

  Gelesen := TDictionary<string, TFindingKinds>.Create;
  Namen   := TStringList.Create;
  try
    if not ReadProfilesFile(Datei, Gelesen, Fehler) then
    begin
      AddProjectNote(Format(
        _('Project profiles not loaded, the scan runs without them: %s'),
        [Fehler]));
      Exit;
    end;
    SortiereOrdinal(Namen);
    for Eintrag in Gelesen do
      Namen.Add(Eintrag.Key);
    Namen.Sort;
    for i := 0 to Namen.Count - 1 do
      AdoptProjectProfile(Namen[i], Datei, Gelesen[Namen[i]]);
  finally
    Namen.Free;
    Gelesen.Free;
  end;
end;

class function TRuleCatalog.ProfileNamesKey: string;
// Alle Profilnamen sortiert in einem String - zum Vergleich vorher/nachher
// in UseProjectRoot. Gross/klein zaehlt hier: eine andere Schreibweise
// ist im Combo ein anderer Eintrag.
var
  L    : TStringList;
  Name : string;
begin
  L := TStringList.Create;
  try
    L.CaseSensitive := True;
    for Name in FProfiles.Keys do
      L.Add(Name);
    L.Sort;
    Result := L.Text;
  finally
    L.Free;
  end;
end;

class function TRuleCatalog.UseProjectRoot(const ARoot: string): Boolean;
var
  Vorher : string;
begin
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    Vorher := ProfileNamesKey;
    DropProjectProfiles;
    FProjectRoot := ProjektWurzelVon(ARoot);
    LoadProjectProfiles;
    Result := ProfileNamesKey <> Vorher;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.ProjectRoot: string;
begin
  TMonitor.Enter(FGuard);
  try
    Result := FProjectRoot;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.IsProjectProfile(const AName: string): Boolean;
begin
  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    Result := FProjectNames.ContainsKey(Trim(AName));
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.ProjectProfileNotes: TArray<string>;
begin
  TMonitor.Enter(FGuard);
  try
    // Kopie: der Aufrufer liest ausserhalb des Monitors, ein paralleles
    // UseProjectRoot ersetzt das Feld.
    Result := Copy(FProjectNotes);
  finally
    TMonitor.Exit(FGuard);
  end;
end;

function KindListeAlsJson(const AKinds: TFindingKinds): TJSONArray;
// Ausgeschriebene Kind-Liste, kein '*' mit Ausnahmen: was die Oberflaeche
// zeigt, steht dann Wort fuer Wort in der Datei. Der Aufrufer
// (WriteUserProfiles) haengt das Array in sein Objekt und gibt es mit
// diesem frei.
var
  K : TFindingKind;
begin
  Result := TJSONArray.Create;
  for K := Low(TFindingKind) to High(TFindingKind) do
    if K in AKinds then
      Result.Add(KindName(K));
end;

class function TRuleCatalog.WriteUserProfiles(out AError: string): Boolean;
// Schreibt ALLE eigenen Profile neu - die Datei ist klein, und ein
// Voll-Schreiben laesst keinen Teil-Update-Zustand zurueck. ATOMAR ueber
// eine Nachbardatei + TAtomicFile.Swap (MoveFileEx mit REPLACE_EXISTING,
// uAtomicFile): WriteAllText direkt
// auf das Ziel haette die Datei zuerst geleert - ein Absturz oder
// Stromausfall dazwischen liess alle eigenen Profile verschwinden (der
// Kommentar behauptete bis 2026-10-14 das Gegenteil; Review Bereich C,
// Minor). Aufrufer halten FGuard (SaveUserProfile/DeleteUserProfile).
var
  FileName : string;
  TmpName  : string;
  Root     : TJSONObject;
  Profs    : TJSONObject;
  Name     : string;
begin
  Result   := False;
  AError   := '';
  FileName := UserProfilesFilePath;
  Root     := TJSONObject.Create;
  try
    Profs := TJSONObject.Create;
    Root.AddPair('version', TJSONNumber.Create(1));
    Root.AddPair('profiles', Profs);
    for Name in FProfiles.Keys do
    begin
      if FBuiltIn.ContainsKey(Name) then Continue;
      // Projekt-Profile gehoeren der Projektdatei: in profiles.json
      // stuenden sie sonst nach dem ersten Speichern auf jedem Projekt.
      if FProjectNames.ContainsKey(Name) then Continue;
      Profs.AddPair(Name, KindListeAlsJson(FProfiles[Name]));
    end;
    // Eigene Profile, die ein gleichnamiges Projekt-Profil gerade
    // verdeckt, stehen nicht in FProfiles - ohne diese Schleife fielen
    // sie beim Speichern eines ANDEREN Profils still aus der Datei.
    for Name in FShadowedUser.Keys do
      Profs.AddPair(Name, KindListeAlsJson(FShadowedUser[Name]));
    try
      ForceDirectories(ExtractFilePath(FileName));
      // NICHT Root.Format(2): das escaped keine Steuerzeichen unter 0x20
      // (System.JSON.pas:1609 ruft ToChars mit leeren Optionen). Hier
      // sind die Paar-NAMEN Nutzereingaben - ein Profilname aus der
      // Zwischenablage kann ein Steuerzeichen tragen, und profiles.json
      // waere danach fuer jeden strikten Parser kaputt. Vorsorge, kein
      // belegter Fall: der belegte Fall stand im Baseline-Writer
      // (2026-08-28), und dies ist sein Schwesterpfad - die letzte
      // verbliebene Format(2)-Stelle im Repo.
      // Nachbardatei je PROZESS: IDE-Plugin, GUI und CLI speichern
      // unabhaengig voneinander (FGuard sperrt nur im eigenen Prozess) -
      // ein fester Name liesse den zweiten Schreiber in die Datei des
      // ersten schreiben oder dessen Inhalt verschieben.
      // POSIX: GetCurrentProcessId ist Winapi (Review M3) - getpid ueber
      // uCrashDiag. Windows-Zweig wortgleich.
      {$IFDEF MSWINDOWS}
      TmpName := Format('%s.%d.tmp', [FileName, GetCurrentProcessId]);
      {$ELSE}
      TmpName := Format('%s.%d.tmp', [FileName, CurrentProcessId]);
      {$ENDIF}
      TFile.WriteAllText(TmpName, JsonFormatEscaped(Root, 2),
        TEncoding.UTF8);
      // Derselbe Tausch wie fuer Reports und Quelldateien (uAtomicFile);
      // die Nachbardatei bleibt je Prozess benannt (s. oben).
      TAtomicFile.Swap(TmpName, FileName);
      Result := True;
    except
      // noinspection ExceptionTooGeneral (Lade-Robustheitsgrenze: defekte Konfig darf den Lauf nicht stoppen; Diagnose via DebugOutput-Kanal)
      on E: Exception do
      begin
        AError := E.Message;
        // Schreib- oder Tauschfehler: die Nachbardatei darf nicht im
        // Konfigverzeichnis liegen bleiben (Ziel schreibgeschuetzt,
        // gesperrt). DeleteFile wirft nicht; fehlt sie, ist es False.
        if TmpName <> '' then
          System.SysUtils.DeleteFile(TmpName);
      end;
    end;
  finally
    Root.Free;
  end;
end;

class function TRuleCatalog.SaveUserProfile(const AName: string;
  const AKinds: TFindingKinds; out AError: string): Boolean;
var
  Name  : string;
  i     : Integer;
  Vorher: TFindingKinds;
  Gab    : Boolean;
begin
  Result := False;
  AError := '';
  Name   := Trim(AName);

  if Name = '' then
  begin
    AError := _('The profile name must not be empty.');
    Exit;
  end;
  // Der Name landet als JSON-Schluessel, als INI-Wert ([Rules] Profile)
  // und als CLI-Argument. Deshalb eng halten statt spaeter drei
  // Escaping-Fragen zu haben.
  for i := 1 to Length(Name) do
    if not CharInSet(Name[i], ['a'..'z', 'A'..'Z', '0'..'9', '-', '_', '.']) then
    begin
      AError := _('Allowed characters: letters, digits, hyphen, underscore and dot.');
      Exit;
    end;
  if AKinds = [] then
  begin
    AError := _('A profile without rules would find nothing.');
    Exit;
  end;

  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    if FBuiltIn.ContainsKey(Name) then
    begin
      AError := Format(_('"%s" is a built-in profile and cannot be changed.'),
                       [Name]);
      Exit;
    end;
    // Projekt-Profile werden nur gelesen: geaendert werden sie in der
    // Projektdatei, die mit dem Projekt versioniert ist. Ein Speichern
    // nach profiles.json stuende dort unsichtbar hinter dem Projekt.
    if FProjectNames.ContainsKey(Name) then
    begin
      AError := Format(_('"%s" comes from the project file %s and is read-only.'),
                       [Name, ProjectProfilesFileFor(FProjectRoot)]);
      Exit;
    end;
    // Vorstand merken: diese Funktion legt NEU AN und AENDERT. Beim
    // Aendern waere ein blindes Remove nach einem Schreibfehler schlimmer
    // als der Fehler - es haette das zuvor gespeicherte Profil aus dem
    // Speicher geworfen, obwohl es in der Datei noch steht.
    Gab    := FProfiles.TryGetValue(Name, Vorher);
    FProfiles.AddOrSetValue(Name, AKinds);
    Result := WriteUserProfiles(AError);
    if not Result then
    begin
      // Die Datei ist die Wahrheit. Konnte sie nicht geschrieben werden,
      // darf der Speicher nicht so tun, als sei gespeichert worden.
      if Gab then
        FProfiles.AddOrSetValue(Name, Vorher)
      else
        FProfiles.Remove(Name);
    end;
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.DeleteUserProfile(const AName: string;
  out AError: string): Boolean;
var
  Name  : string;
  Saved : TFindingKinds;
begin
  Result := False;
  AError := '';
  Name   := Trim(AName);

  TMonitor.Enter(FGuard);
  try
    EnsureLoaded;
    if FBuiltIn.ContainsKey(Name) then
    begin
      AError := Format(_('"%s" is a built-in profile.'), [Name]);
      Exit;
    end;
    // Wie in SaveUserProfile: ein Projekt-Profil gehoert der Projektdatei.
    if FProjectNames.ContainsKey(Name) then
    begin
      AError := Format(_('"%s" comes from the project file %s and is read-only.'),
                       [Name, ProjectProfilesFileFor(FProjectRoot)]);
      Exit;
    end;
    if not FProfiles.TryGetValue(Name, Saved) then
    begin
      AError := Format(_('There is no profile "%s".'), [Name]);
      Exit;
    end;

    FProfiles.Remove(Name);
    Result := WriteUserProfiles(AError);
    if not Result then
      FProfiles.AddOrSetValue(Name, Saved);
  finally
    TMonitor.Exit(FGuard);
  end;
end;

class function TRuleCatalog.ProfileNames: TArray<string>;
var
  K : string;
  L : TList<string>;
begin
  L := TList<string>.Create;
  try
    TMonitor.Enter(FGuard);
    try
      EnsureLoaded;
      for K in FProfiles.Keys do L.Add(K);
    finally
      TMonitor.Exit(FGuard);
    end;
    Result := L.ToArray;
  finally
    L.Free;
  end;
end;

initialization
  TRuleCatalog.Init;
finalization
  TRuleCatalog.Done;

end.
