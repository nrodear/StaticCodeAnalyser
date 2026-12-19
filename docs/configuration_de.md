# Konfigurationsreferenz (`analyser.ini`)

🇬🇧 [English version](configuration.md) · 🇫🇷 [Version française](configuration_fr.md)

Alle Schluessel, die das Werkzeug aus `analyser.ini` liest, an einer Stelle.
Die Datei liegt unter

```
%APPDATA%\StaticCodeAnalyser\analyser.ini
```

neben `ignore.txt`. Sie wird beim ersten Start angelegt; eine aeltere
`repo.ini` wird automatisch uebernommen. Alle Schluessel sind optional - ein
fehlender Schluessel bedeutet den unten genannten Standardwert.

**Bool-Schlüssel nehmen `1` (an) oder `0` (aus).** `True`, `False` oder
`yes` werden nicht als Zahl gelesen: Der Schlüssel behält dann ohne
Meldung seinen Standardwert.

Dieselbe Datei lesen die eigenstaendige EXE, das IDE-Plugin und die CLI.
Manche Schlüssel tragen den Konsumenten im Namen (`IdeProfile`,
`IdeMinSeverity`); andere lesen nicht alle drei, und ihre Zeile sagt es
(`IncludeTests`, `UsesCheck`, `OnlyNew`, `[Baseline] File`,
`[Scan] Dialect`). CLI-Schalter schlagen die Datei fuer den Lauf, in dem
sie angegeben werden.

> SCA fuehrt keine SonarQube-Einstellungen: Server, Token und Projektschluessel
> gehoeren zu `sonar-scanner`, siehe [sonarHowto_de.md](../sonarHowto_de.md).
> Abschnitte `[Sonar]` und `[SonarTokens]` aus aelteren Versionen werden
> ignoriert und koennen geloescht werden.

> reDelphix, die Code-Aktionen des IDE-Plugins, hat eigene Einstellungen in
> `redelphix.ini` neben dieser Datei und legt sie beim ersten Gebrauch mit
> kommentierter Vorlage an. Mit der Vorgabe `[UI] Language=auto` folgen die
> reDelphix-Texte dem Schluessel `Language` unten - siehe
> [reDelphix/README.md](../reDelphix/README.md#sprache-und-redelphixini).


## `[Scan]`

| Schlüssel | Typ | Default | Bedeutung |
|---|---|---|---|
| `Dialect` | String | _(leer)_ | Quelltext-Dialekt ohne `--dialect`-Schalter: `delphi` oder `fpc` (Lazarus/Free Pascal: sammelt `*.pp`/`*.lpr`, paart `.lfm`, FPC/LCL-Defines, überspringt die Delphi-spezifischen Regeln SCA041/SCA129/SCA185). Leer = delphi. `auto` versteht nur die CLI: Von der Scan-Wurzel aufwärts entscheidet der erste Ordner mit `*.dpr`/`*.dproj` oder `*.lpi`/`*.lpk`, bei Gleichstand gewinnt Delphi; die eigenständige EXE behandelt `auto` wie delphi. Der CLI-Schalter und ein `.lpi`/`.lpk`/`.lpg`-Projekt-Scan gewinnen immer; die GUI schaltet den Schlüssel per Rechtsklick auf die Statusleiste um. |

## `[Rules]`

| Schluessel | Typ | Standard | Bedeutung |
|---|---|---|---|
| `Profile` | String | _(leer)_ | Regelprofil fuer CLI und Standalone. Leer = `default` (197 Regeln); die Vorlage schreibt `Profile=default`. Neben den eingebauten und den eigenen Profilen ist auch ein Profil aus `<Projektwurzel>\.sca\profiles.json` ein gueltiger Name, siehe [profiles_de.md](profiles_de.md#profile-die-das-projekt-mitbringt). |
| `MinSeverity` | String | `hint` | Niedrigste gemeldete Schwere: `error`, `warning`, `hint`. |
| `MinConfidence` | String | `medium` | Konfidenz-Untergrenze: `low` schaltet den Filter aus, `medium` ist Auslieferungsstand. |
| `EvidenceTiering` | Bool | `1` | Evidenz-Politik "Error = bewiesen": die Severity jedes Funds wird auf seine Konfidenz gedeckelt (high → `error` erlaubt, medium → höchstens `warning`, low → höchstens `hint`). `0` stellt das Verhalten vor 0.9.18 wieder her, z. B. für CI-Gates, die auf den alten Error-Zahlen stehen. |
| `IdeProfile` | String | `ide-fast` | Profil des IDE-Plugins. Wird je Lauf nach `Profile` gespiegelt, ueberschreibt es aber nicht. |
| `IdeMinSeverity` | String | `hint` | Schwere-Untergrenze des IDE-Plugins, gleich gespiegelt. |
| `EnableDetectorReviewFilter` | Bool | `0` | Internes Prüfwerkzeug: ergänzt die Schwere-Auswahl um den Eintrag "Detector-Review (1 zufaelliger Befund pro Detector)". Nur in Builds mit `DEBUG`; Release-Builds ignorieren den Schlüssel. |

## `[Detectors]`

| Schluessel | Typ | Standard | Bedeutung |
|---|---|---|---|
| `LeakyClasses` | String | _(leer)_ | Zusaetzliche Klassen, die SCA001 als leck-faehig behandelt, kommagetrennt. |
| `ExcludeLeakyClasses` | String | _(leer)_ | Klassen, die aus dieser Liste wieder entfernt werden. |
| `OwnershipSinks` | String | _(leer)_ | Routinen, die die Ownership eines uebergebenen Objekts uebernehmen (nackte Routinennamen, kommagetrennt). Standardmaessig leer - siehe DETECTORS. Am Korpus belegte Kandidaten fuer Framework-Code (S4-Audit 2026-09-23): `AddItem` (mORMot `TPdfDictionary`/`TPdfArray` besitzen ihre Elemente), `Add` an Alcinoe `TALXMLNodeList` / doublecmd `TDirectoryHotlist` / fpjson-Objekten. VORSICHT: Namen wirken global - ein gelisteter Name unterdrueckt SCA001 fuer JEDE gleichnamige Routine; genau deshalb bleibt der Default leer. |
| `AutoDiscoverClasses` | Bool | `0` | Leck-faehige Klassen waehrend des Scans entdecken und protokollieren. |
| `CustomRulesFile` | String | _(leer)_ | YAML-Datei mit eigenen Regeln. |
| `FormatFunctions` | String | `Format,FormatUtf8,FormatString` | Format-artige Funktionen fuer die Platzhalter-Pruefung (SCA005), kommagetrennt. Ein Wert **ersetzt** diese Liste: die drei Vorgaben mit aufführen, wenn sie bleiben sollen. |
| `MagicNumberTrivials` | String | `0,1,2,-1,10,100` | Zahlen, die SCA014 ohne benannte Konstante durchgehen laesst, kommagetrennt. Ein Wert **ersetzt** diese Liste. |
| `IncludeTests` | Bool | `0` | Testverzeichnisse mitscannen. Standardmaessig aus - Fixtures erzeugen Rauschen. Nur eigenständige EXE und IDE-Plugin; die CLI nimmt `--hide-test-fixtures` / `--show-test-fixtures`. |
| `UsesCheck` | Bool | `0` | Den teuren Unused-Uses-Detektor (SCA007) einschalten. In der CLI aktiviert ihn das Profil `strict` (`--profile strict` oder `Profile=strict`) unabhängig von diesem Schlüssel; eigenständige EXE und IDE-Plugin lesen nur diesen Schlüssel. |
| `MaxFileMB` | Integer | `5` | Groessere Dateien werden uebersprungen - vom Scan und von den Cross-Unit-Indizes. |
| `LongMethodMaxBodyLines` | Integer | `50` | Schwelle SCA012: Rumpfzeilen. |
| `LongMethodMaxStatements` | Integer | `30` | Schwelle SCA012: Anweisungen. |
| `LongParamListMaxParams` | Integer | `5` | Schwelle SCA013: Parameter. |
| `DeepNestingMaxDepth` | Integer | `4` | Schwelle SCA018: Verschachtelungstiefe. |
| `CyclomaticMax` | Integer | `10` | Schwelle SCA022: McCabe-Komplexitaet. |
| `CognitiveLimit` | Integer | `15` | Schwelle SCA176: kognitive Komplexitaet (Verschachtelung zaehlt staerker als bei McCabe). |
| `MaxCaseBranches` | Integer | `10` | Schwelle SCA091: case-Zweige. |
| `MaxLineLength` | Integer | `120` | Schwelle fuer die Zeilenlaengen-Regel (SCA062). Die Regel meldet mit Konfidenz low und erscheint daher nur mit `[Rules] MinConfidence=low`. |
| `DuplicateBlockMinLines` | Integer | `8` | Mindestlaenge eines Blocks, bevor Duplikate gemeldet werden. |

## `[Components]`

| Schluessel | Typ | Default | Bedeutung |
|---|---|---|---|
| `ForbiddenClasses` | String | _(leer)_ | Komponentenklassen, die in keiner DFM vorkommen duerfen; jede Verwendung wird als SCA038 gemeldet. Kommagetrennt, unabhaengig von Gross-/Kleinschreibung. Leer laesst die Regel stumm. |

## `[Baseline]`

| Schluessel | Typ | Standard | Bedeutung |
|---|---|---|---|
| `File` | String | _(leer)_ | Baseline-JSON. Ein relativer Pfad löst gegen das Verzeichnis des Projekts oder der Gruppe auf, sonst gegen die Scan-Wurzel; die CLI fällt auf das Arbeitsverzeichnis zurück, wenn die Datei nur dort liegt, und sagt das. Leer = `.sca`-Standardort. Die CLI liest den Schlüssel nur mit `--baseline-scan y`. |
| `OnlyNew` | Bool | `0` | Nur Funde anzeigen, die nicht in der Baseline stehen. Nur eigenständige EXE und IDE-Plugin; die CLI nimmt `--baseline` / `--baseline-scan`. |
| `PathInFingerprint` | Bool | `0` | Den Relativpfad in den Fingerprint aufnehmen - trennt gleichnamige Dateien in verschiedenen Ordnern. |

**Eine Baseline zählt.** Die Datei hält je Fund einen Eintrag, und jeder
Eintrag deckt höchstens einen Fund: zwei Einträge mit demselben
Fingerprint decken zwei Funde, ein dritter ist neu. Einträge greifen in
drei Durchgängen, jeder wird einmal verbraucht: Fingerprint und
Kontext-Hash, dann der Kontext-Hash allein, dann der Fingerprint allein.
Wo eine Datei mehr Funde einer Art hat als die Baseline Einträge, gelten
die übrigen also als neu.

**Funde außerhalb einer Routine** haben eine leere Methode, und die
Methode gehört zum Fingerprint. Eine Baseline von vor v0.9.19 trifft sie
über ihren Kontext-Hash weiter, solange die Zeilen um sie herum
unverändert sind; eine Baseline ohne Kontext-Hashes zeigt sie einmal als
neu.

### Welche Schwellwerte sich aendern lassen, ohne eine Baseline zu entwerten

Der Fingerprint hasht den Meldetext eines Funds, und die meisten
Schwellwert-Regeln schreiben die eingestellte Grenze in diesen Meldetext.
Wer an einer solchen Schraube dreht, aendert damit den *Fingerprint* jedes
Funds dieser Regel, ohne einen einzigen Fund zu aendern. Fuenf der neun
`[Detectors]`-Schwellwerte weiter oben sind davon ausgenommen, vier nicht -
die Tabelle sagt welche, und der Absatz darunter sagt, was das "Nein"
tatsaechlich kostet, naemlich weniger als es klingt.

| Schluessel | Regel | Bleibt der Fingerprint beim Umstellen? |
|---|---|---|
| `[Detectors] LongMethodMaxBodyLines` | SCA012 | **Ja** |
| `[Detectors] LongMethodMaxStatements` | SCA012 | **Ja** |
| `[Detectors] DeepNestingMaxDepth` | SCA018 | **Ja** |
| `[Detectors] CyclomaticMax` | SCA022 | **Ja** |
| `[Detectors] CognitiveLimit` | SCA176 | **Ja** |
| `[Detectors] LongParamListMaxParams` | SCA013 | Nein - aber siehe unten, der Kontext-Hash trifft meist trotzdem |
| `[Detectors] MaxCaseBranches` | SCA091 | Nein - aber siehe unten, der Kontext-Hash trifft meist trotzdem |
| `[Detectors] MaxLineLength` | SCA062 | Nein - aber siehe unten, der Kontext-Hash trifft meist trotzdem |
| `[Detectors] DuplicateBlockMinLines` | SCA021 | Nein - aber siehe unten, der Kontext-Hash trifft meist trotzdem |

**Was die "Nein"-Zeilen bedeuten und was nicht.** Sie betreffen den
Fingerprint, und der Fingerprint ist nur eine von zwei Trefferquellen.
Jeder Eintrag einer Baseline ab v0.9.8 traegt zusaetzlich einen
*Kontext-Hash* (`contextHash`) ueber die Quelltextzeilen rund um den Fund,
und ein geaenderter Schwellwert aendert nur den Wortlaut der Meldung -
nicht die Zeile des Funds und nicht den Code darum herum. Im Normalfall
passen diese Funde also weiterhin, und man sieht nichts. Einmalig als neu
tauchen sie erst auf, wenn der Kontext-Hash nicht helfen kann: bei einer
Baseline aelter als v0.9.8 (die traegt keinen Kontext-Hash), wenn sich der
Code im Umkreis von drei Zeilen ebenfalls geaendert hat, oder wenn die
Baseline mit der anderen `PathInFingerprint`-Einstellung geschrieben wurde
(dann passt gar nichts mehr, und der Lauf sagt das auch). In diesen
Faellen die Baseline neu schreiben (`--write-baseline`, oder "Write
baseline" in Oberflaeche und Plugin) - wobei ein Neuschreiben *alle*
aktuellen Funde uebernimmt, nicht nur die zuvor akzeptierten. Bitte
**nicht** vorsorglich neu schreiben, nur weil eine dieser vier Schrauben
verstellt wurde.

Genau das macht die "Ja"-Zeilen zur staerkeren Zusage, nicht zur
schwaecheren: sie gelten auch dann, wenn der Kontext-Hash *nicht* passt,
denn fuer diese fuenf Schluessel geht ueberhaupt keine Zahl aus dem
Meldetext in den Fingerprint ein. `CyclomaticMax` zu aendern aendert,
welche Funde *gemeldet* werden, nie welche davon die Baseline bereits
*akzeptiert* hat.

Der eine Fall, den die ausgenommenen fuenf nicht auseinanderhalten
koennen: bei SCA012, SCA018, SCA022 und SCA176 teilen sich zwei
gleichnamige Methoden einer Datei - Overloads, oder derselbe Name in zwei
Klassen einer Unit - einen Fingerprint. Jede behält ihren eigenen
Baseline-Eintrag, die Zählung stimmt also; nur sagen die Einträge nicht,
welche Methode welche ist. Auf dem Referenzkorpus mit 783.105 Funden betrifft das **183 bis 185 von 37.990
Funden (0,49 %) bei `PathInFingerprint=1`** und **rund 1.450 (3,8 %) im
Standardmodus**, wo das Datei-Token der blosse Dateiname ist und
gleichnamige Dateien in verschiedenen Ordnern es sich teilen (der Korpus
enthaelt von einigen JVCL-Units vier Kopien und von einer CEF4Delphi-Unit
sechs). Beide Zahlen gelten je Repository. Die Spanne der ersten stammt
aus der Methodennamen-Heuristik, mit der sie gezaehlt wurde, siehe
CHANGELOG.

Die anderen vier Regeln blieben mit Absicht aussen vor, nicht aus
Vergesslichkeit. Naehme man die Zahlen aus *ihren* Meldetexten heraus,
wuerden Funde verschmelzen, die sonst nichts unterscheidet - auf
demselben Korpus und im selben Pfadmodus gemessen verloere SCA013 455
von 10.099 Identitaeten (4,5 %, das Neunfache der ausgenommenen fuenf,
weil sich Overloads genau in der Parameterzahl unterscheiden, die
wegfiele) und SCA091 621 von 1.944 (31,9 %, weil diese Regel keinen
Methodennamen festhaelt und ihr Meldetext sonst ueberall gleich lautet).
Im Standardmodus schrumpft der Abstand bei SCA013 auf 4,4 % gegen 3,8 % -
dort traegt der strukturelle Grund, nicht die Rate.

## `[Score]`

| Schluessel | Typ | Standard | Bedeutung |
|---|---|---|---|
| `GradeBMax` | Integer | `50` | Obere Punktgrenze fuer Note B. |
| `GradeCMax` | Integer | `200` | Obere Punktgrenze fuer Note C. |
| `GradeDMax` | Integer | `500` | Obere Punktgrenze fuer Note D; darueber gilt E. |

## `[UI]`

| Schluessel | Typ | Standard | Bedeutung |
|---|---|---|---|
| `Language` | String | `en` | Oberflaechensprache: `de`, `en`, `fr`. Leer oder unbekannt = Englisch. reDelphix folgt dem Schluessel, solange seine eigene `redelphix.ini` nichts anderes sagt (siehe oben). |
| `Theme` | String | `system` | Design der EXE: `system` (Windows folgen), `light`, `dark`. |
| `Element.<Name>` | Bool | `1` | **Not-Aus je UI-Element des IDE-Plugins.** `0` legt genau dieses Element still, ohne Deinstallation - fuer den Fall, dass eines die IDE stoert. Wirkt erst nach IDE-Neustart; uebersprungene Elemente meldet das Plugin per Debug-Ausgabe (Praefix `SCA-UI`). Gueltige Namen: `SharedUiHooks`, `DockForm`, `LineHighlighter`, `EditorBulb` (Gluehbirne mit den Fund-Aktionen an der Caret-Zeile; sie bekommt ihre Editor-Ereignisse vom `LineHighlighter`, `LineHighlighter=0` legt sie also mit still), `AnnotationOverlay`, `WatchMode`, `WarmUpCaches`, `ViewMenuItem`, `EditorContextMenu`, `EditorContextActions` (Code-Aktionen ohne Fund im Editor-Kontextmenue, flacher Abschnitt unter den Fund-Aktionen mit der deaktivierten Kopfzeile "Code-Aktionen"; die Fund-Aktionen bleiben; ohne `EditorContextMenu` wirkungslos), `OptionsPageSCA`, `FindingsProperties`, `AboutBox`, `ToolsMenuItem`, `CompilerMessages` (seit 2026-12-19 wie alle Elemente standardmaessig an; `Element.CompilerMessages=0` schaltet es aus: nach jedem Compilieren liest es die Compiler-Meldungen mit H/W-Nummer aus dem Meldungsfenster und bietet dazu Editorhilfen in der Gluehbirne und im Editor-Kontextmenue an - H2443 fuegt die Unit am Anfang der uses-Klausel des Abschnitts ein, H2164 entfernt die unbenutzte lokale Variable, W1010 ergaenzt `reintroduce` (und `override` nur, wenn der Basistyp in derselben Datei eine virtuelle Methode derselben Signatur hat), W1035 initialisiert `Result` am Anfang der Funktion, W1036 die lokale Variable am Anfang der Routine, W1000 ersetzt eine veraltete Routine nur mit Beweis (TThread.Resume -> Start wie SCA113, oder `deprecated 'use X'` mit beiden Routinen gleicher Signatur in derselben Datei; sonst zeigt ein gesperrter Eintrag den Text der Direktive), H2219 entfernt eine unbenutzte private Methode samt Rumpf, W1050 macht aus `C in [...]` `CharInSet(C, [...])` (mit `System.SysUtils`, falls sie fehlt), H2077 entfernt eine Zuweisung mit Literal rechts, W1057/W1058 machen eine schlichte String-Umwandlung `X := Y;` ausdruecklich; Eintraege, die das Verhalten aendern, sind so gekennzeichnet; fuer Warnungen mit belegtem Bezeichner bietet das Kontextmenue (nie die Gluehbirne) "Diese Warnung in dieser Zeile unterdruecken" mit `{$WARN <Bezeichner> OFF}` / `{$WARN <Bezeichner> DEFAULT}` an (gesperrt fuer W1035 in einer lokalen Routine oder anonymen Methode: die prueft der Compiler mit der Routine aussen herum und uebergeht die Direktive dort). Dieselbe Ersetzung von SCA und Compiler steht nur einmal da. Compiler-Meldungen werden nie Funde - keine Fundliste, kein SARIF, keine Baseline, keine Zaehlung. Ist die Datei geaendert und die Zeile nicht sicher wiederzufinden, steht nur der gesperrte Eintrag "Compiler-Meldung veraltet - neu compilieren" da. Testinstanzen erzwingen es auch gegen `=0` in der ini mit der Umgebungsvariable `SCA_COMPILER_MESSAGES=1` im IDE-Prozess). `PackageWizard` ist bewusst NICHT abschaltbar - er traegt den Abbau aller uebrigen. Die eigenstaendige EXE liest diese Schluessel nicht. |
| `ClipboardOnClick` | Integer | `1` | Was ein Zeilenklick kopiert: `1` nichts, `2` Jira-Mini-Ticket, `3` Markdown-Prompt. |
| `EditorColorScheme` | String | `default` | Farbschema von Editor-Markerstreifen und Overlay-Titelleiste. |
| `OverlayPosition` | String | `below` | Wo sich das Hover-Overlay relativ zur Fundzeile verankert. `below` (Standard) beginnt eine Zeile darunter am Zeilenanfang; `sameline` legt sich ueber die Fundzeile. |
| `OverlayShowOnHover` | Bool | `0` | Overlay beim Ueberfahren statt beim Klick zeigen. |
| `EditorBulbMode` | String | `paint` | Wie das IDE-Plugin die Glühbirne an der Caret-Zeile zeigt: `paint` malt sie wie die Fundmarken in den Gutter (ruckelt auch auf schwacher Grafik nicht); `window` nimmt das kleine Kindfenster der Releases bis 0.9.19.2 - zum Vergleich oder falls das Malen Probleme macht. Jeder andere Wert heißt `paint`. Klick oder Rechtsklick auf die gemalte Birne öffnet ihr Menü; in Delphi 12 setzt der Klick zusätzlich den Caret in diese Zeile (der Editor lässt ein Plugin den Klick nicht schlucken), Delphi 13 nicht. Wirkt nach einem IDE-Neustart. |
| `EditorBulbAlways` | Bool | `1` | Mit `EditorBulbMode=paint`: `1` malt die Glühbirne auf **jeder** sichtbaren Zeile, deren Fund oder Compiler-Meldung eine Editorhilfe haben kann (entschieden je Regel bzw. Meldungsnummer, billig, ohne Parsen), nicht nur an der Caret-Zeile. Ob dort wirklich eine Hilfe greift, prüft erst der Klick: dann zeigt das Menü die Hilfen oder "Keine Aktionen für diese Zeile". Ein Klick auf die Birne einer anderen Zeile setzt den Caret an deren Anfang und öffnet ihr Menü. Code-Aktionen ohne Meldung (Kontextaktionen) bleiben an der Caret-Zeile. `0` = Birne nur an der Caret-Zeile wie bisher (Not-Aus). Die Birne hat die Farbe der schwersten Meldung mit Hilfe auf ihrer Zeile (Fehler, Warnung, Hinweis), im Editor-Farbschema der Fundmarken (`EditorColorScheme`); ohne Meldung gelb. Die Birnen anderer Zeilen folgen den Zeilen des letzten Scans bzw. Compilierens, wie das Kontextmenü. Wirkt nach einem IDE-Neustart. |
| `DpccKnowledge` | Bool | `1` | Mit eingeschaltetem Element `CompilerMessages` (Standard) und dem DelphiCodeCompletion-Plugin (dpcc) in derselben **32-Bit**-IDE: Zu **E2003** (undeklarierter Bezeichner; erkannt in deutschen, englischen und franzoesischen Meldungstexten) zeigt die Gluehbirne sich auf der Zeile und fragt dpcc, welche Units den Bezeichner deklarieren (hoechstens 250 ms Wartezeit; nach jedem Compilieren fragt das Plugin fuer bis zu 50 Bezeichner vorab). Das Menue bietet "Unit X in die uses-Klausel aufnehmen" fuer hoechstens 5 Units in der Reihenfolge von dpcc (Projekt, Suchpfad, Bibliothek, IDE-Package) an, bei mehr mit einem gesperrten Rest-Eintrag; Units, die schon im uses des Abschnitts stehen, fallen weg. Auf einer interface-Zeile bekommt eine Unit, die nur im implementation-uses steht, statt dessen "Unit X aus dem implementation- in das interface-uses verschieben". Solange dpcc noch indexiert, sagt das ein gesperrter Eintrag. Units, die es nur als `.dcu` gibt, kennt dpcc nicht. Ohne dpcc, in der 64-Bit-IDE oder mit `0` aendert sich nichts. Nach drei fehlgeschlagenen Aufrufen in fuenf Minuten fragt das Plugin bis zum naechsten IDE-Start nicht mehr. Wirkt nach einem IDE-Neustart. |
| `OverlayTextOnly` | Bool | `0` | Das Overlay-Fenster durch einen transparenten Einzeiler ersetzen. |

## `[Silent]`

| Schluessel | Typ | Standard | Bedeutung |
|---|---|---|---|
| `Enabled` | Bool | `1` | Zeigt im Editor-Rechtsklick-Menü des IDE-Plugins den Eintrag "Aktuelle Datei analysieren (Silent)": Er analysiert die bearbeitete Datei und markiert die Funde im Editor, ohne das Dock-Fenster zu öffnen. `0` blendet den Eintrag aus. Auch auf der Optionsseite des Plugins. |

## `[Diagnostics]`

| Schluessel | Typ | Standard | Bedeutung |
|---|---|---|---|
| `EditorPerfLog` | Bool | `0` | **Laufzeit-Log des IDE-Plugins im Code-Editor** - für den Fall, dass Scrollen oder die Glühbirne auf einem bestimmten Rechner zäh wirken. `1` schreibt `editor-perf.log` neben die `analyser.ini` (`%APPDATA%\StaticCodeAnalyser\`). Wirkt **ohne IDE-Neustart**: Das Plugin prüft den Zeitstempel der `analyser.ini` höchstens alle 3 Sekunden - also einschalten, scrollen, wieder ausschalten. Jede Zeile trägt die Prozess-ID (`pid=`), so können zwei IDEs in dieselbe Datei schreiben; die Auswertung trennt sie. Inhalt: ein Kopf je Sitzung (erneut als `session=resume`, wenn die Datei während der Sitzung gelöscht oder rotiert wurde; Windows, CPU und Kerne, Grafikkarte mit Auflösung und Bildwiederholrate je Anzeige, DPI je Monitor, IDE-Version, Theme, Editor-Schrift, eingeschaltete UI-Elemente); Einzelzeilen (`EVT`) für jedes Ereignis ab `EditorPerfLogThresholdMs` - Malrunde des Editors (`paint`, Wanduhr samt IDE), eigene Zeit darin (`paint.own`, `paint.deco`), Scrollen (`scroll`), Glühbirne (`bulb.update`, `bulb.plan`, `bulb.dcc`, `bulb.place` - Fenster versetzen bzw. mit `EditorBulbMode=paint` alte und neue Zeile neu malen lassen -, `bulb.paint` für das Malen, `bulb.menu`, `caret`), Hover-Overlay (`overlay.show`), vom Plugin angeforderte Voll-Repaints (`invalidate`), Hint-Layout (`hint.fit` mit Cache-Treffer/-Fehlschlag) - mit Datei**name** (nie ein Pfad), Zeile, Zeilenzahl des Puffers und Zahl der Funde/Hilfen, wo bekannt; eine Einzelzeile für den Abstand zweier Malrunden (`frame`) erst ab 50 ms; und alle 5 Sekunden eine Zusammenfassung je Ereignisart (`SUM`: Anzahl, Mittel, p95, Max, Summe), damit auch viele kleine Kosten sichtbar werden. Kein Quelltext. Ab 10 MB wird die Datei zu `editor-perf.log.prev`. Mit `0` vergleicht das Plugin nur einen Zeitgeberwert. Auswerten mit `python tools/editor_perf_report.py editor-perf.log`. |
| `EditorPerfLogThresholdMs` | Integer | `4` | Ab wie vielen Millisekunden ein Ereignis eine eigene Zeile in `editor-perf.log` bekommt. `0` schreibt jedes Ereignis (große Datei); negative Werte bedeuten `4`. Die Zusammenfassungen zählen immer alle Ereignisse. |

## `[Repo]`

| Schluessel | Typ | Standard | Bedeutung |
|---|---|---|---|
| `BaseBranch` | String | _(leer)_ | Basiszweig fuer Branch-Changes. Leer = automatisch. |
| `IncludeWorkingTree` | Bool | `1` | Nicht committete Aenderungen in den Diff aufnehmen. |

## `[Paths]`

| Schluessel | Typ | Standard | Bedeutung |
|---|---|---|---|
| `GitExe` | String | _(leer)_ | Pfad zu `git.exe`. Leer = Suche im `PATH`. |
| `SvnExe` | String | _(leer)_ | Pfad zu `svn.exe`. Leer = Suche im `PATH`. |


## `[Editor]` — womit ein Befund geoeffnet wird (nur EXE)

Das IDE-Plugin springt ueber die ToolsAPI direkt an die Stelle und liest
diesen Abschnitt nicht - mit einer Ausnahme: Funde in `.dproj`/`.groupproj`
(Regeln SCA211/SCA212/SCA216). Die IDE kann diese Dateien nur als Projekt
laden, deshalb oeffnet das Plugin sie in `ExternalEditor`, falls gesetzt,
sonst in dem Programm, mit dem Windows `.txt`-Dateien oeffnet. Die
Standalone-EXE zeigt Funde in `.dpr`, `.dpk`, `.dproj` und `.groupproj` ohne
externen Editor im eingebauten Textbetrachter; die Delphi-IDE luede sie als
Projekt.

| Schluessel | Typ | Standard | Bedeutung |
|---|---|---|---|
| `ExternalEditor` | String | _(leer)_ | Voller Pfad zu einem Editor. Ist er gesetzt, uebernimmt er **alle** Dateiarten - auch `.dfm` - und die Delphi-IDE wird nicht mehr angesprochen. |
| `ExternalEditorArgs` | String | `-g "%file%:%line%"` | Argumente. Platzhalter: `%file%`, `%line%`, `%col%`, `%dir%`, `%%`. Der Standard passt zu Visual Studio Code. Die Lazarus-IDE nimmt nur einen Dateinamen - dort `%file%` verwenden; einen Zeilensprung kann sie nicht. |
| `DfmTarget` | String | `ide` | Was ein `.dfm`-Befund oeffnet, wenn kein externer Editor gesetzt ist: `ide` oder `viewer` (eingebauter Textbetrachter, der zuverlaessig zur Zeile springt). |

## Automatisch geschrieben - nicht von Hand aendern

Diese Abschnitte pflegt die Anwendung selbst. Eine Handaenderung haelt nicht;
das naechste Schliessen des Fensters ueberschreibt sie.

| Abschnitt | Schluessel | Geschrieben von |
|---|---|---|
| `[Window]` | `Left`, `Top`, `Width`, `Height`, `Maximized` | EXE, beim Schliessen |
| `[FindingsPropertiesPanel]` | `Left`, `Top`, `Width`, `Height` | IDE-Plugin, beim Schliessen |

## `[PathOverrides]`

Verwirft oder stuft Funde je Pfad um. So bleibt zugelieferter, generierter
oder Test-Code im Scan, ohne dass das Profil leidet. Die Sektion wird nur
aus der `analyser.ini` in `%APPDATA%\StaticCodeAnalyser\` gelesen (EXE,
IDE-Plugin und CLI gleichermassen); eine Kopie je Repository gibt es nicht.

Jede Zeile lautet `<Glob> = <Aktion>`:

- **Glob:** wird gegen den **vollen, absoluten** Dateipfad des Fundes
  geprueft, ohne Gross-/Kleinschreibung, `\` und `/` gleichwertig, `*` und
  `**` greifen beide ueber Ordner hinweg. Das Muster mit `**\` beginnen -
  ein relatives Muster wie `third_party\**` trifft nie.
- **Aktion:** `drop:*` (alle Funde verwerfen), `drop:KindA,KindB` (nur diese
  Arten), `severity:hint:<Arten>`, `severity:warn:<Arten>`,
  `severity:error:<Arten>` (`<Arten>` = `*` oder eine Kommaliste). Arten sind
  die Regelnamen, die auch `// noinspection` nimmt, etwa `MagicNumber`.
- Die erste passende Zeile gewinnt. Eine Zeile mit anderem Wert (etwa
  `third_party=hint`) wird ohne Meldung ignoriert.

```ini
[PathOverrides]
**\third_party\** = severity:hint:*
**\generated\**   = drop:*
**\legacy\**      = drop:MagicNumber,BeginEndRequired
```

Lesefehler (`FileReadError`) werden nie verworfen. Herabgestufte Funde fehlen
im Sonar-Export, ausser mit `--sonar-keep-downgraded`.

---

_Schluessel erhoben durch einen Scan ueber **alle** INI-Leser des Baums
(`uRepoSettings`, `uAppTheme`, `uEditorCommand`, `uCognitiveComplexity`,
`uUiElementRegistry`, …). Die erste Fassung dieser Seite wertete nur zwei
davon aus und uebersah 22 Schluessel. Wer einen Schluessel ergaenzt,
ergaenzt ihn bitte hier - fuer diese Seite gibt es noch keinen Generator._
