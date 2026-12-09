# Drehbuch: dpcc am DpccDemo

Vorführ-Anleitung für die Vervollständigung von dpcc (Delphi Pascal Code
Completion) im Projekt `examples/DpccDemo`. Maßgeblich für den Umfang
sind die Seiten „Bedienung“ und „Einstellungen“ der dpcc-Doku: Jede dort
beschriebene Tippsituation, die sich in Delphi-Code zeigen lässt, hat hier
mindestens eine Vorführstelle (Übersicht in Anhang A, was fehlt in
Anhang B).

Das Projekt steht bewusst neben dem SCA-Vorführprojekt `examples/ShowcaseDemo`:
Dessen Fundzahlen und Zeilennummern (`DREHBUCH.md`) bleiben so unberührt.
Was seit dem 8.12.2026 abends neu ist, steht mit den Marken in [NEU.md](NEU.md).

| Datei | Inhalt | Marken |
|---|---|---|
| `uDpccSprache.pas` | Liste, erwarteter Typ, Parameterhilfe, Vorlagen, Hover | S01–S32 |
| `uDpccKlassen.pas` | Klassen, Überschreiben, property, Interface, Generics, Records, XMLDoc, Exceptions | K01–K15 |
| `uDpccKunden.pas` / `.dfm` | Formular: Ereignisse, Komponenten, Formularwissen | F01–F16 |
| `uDpccDaten.pas` / `.dfm` | Datenmodul: FireDAC-Abfragen, persistente Felder, Params, Master-Detail, Lookup | D01–D72 |
| `uDpccRoutinen.pas` | eigene Hilfsroutinen für `completion.fieldNameRoutines`, Typ für die Ausschlussliste | (D70–D72, S20, S21) |
| `dpcc\schema\kunde.sql`, `dpcc\schema\auftrag\auftrag.sql` | Schema für `select *` | D60–D63 |
| `dpcc\dpccSchalter.inc` | Include-Datei mit `{$DEFINE DPCC_VORFUEHRUNG}` | S25, S29 |
| `dpcc\settings.beispiel.json` | Ausschnitt für `%APPDATA%\dpcc\settings.json` | – |

## Grundregeln für die Aufnahme

- **Stellen über die Marke finden**, nicht über Zeilennummern: Strg+F
  `dpcc S05` (bzw. `K`, `F`, `D` und die Nummer). Der Kommentar an der
  Marke sagt kurz, was man löscht und tippt; diese Anleitung sagt dazu,
  was zu sehen ist.
- **Löschen und neu tippen**: Steht die Marke über einer fertigen Zeile,
  löscht man den genannten Teil (meist hinter `.`, `:=` oder zwischen den
  Hochkommas) und tippt neu bzw. drückt Strg+Leertaste. Steht unter der
  Marke eine leere Zeile, wird dort getippt und danach wieder gelöscht.
- **Delphi 12 und 13**: In Delphi 12 erkennt dpcc „.“, „(“ und „,“ im Code
  selbst; das „'“ in `FieldByName(`, „[“, „%“ und „;“ hinter einem
  Konstruktor öffnen dort nichts – dann Strg+Leertaste. In Delphi 13 öffnen
  sie die Liste von selbst. Strg+Leertaste geht immer.
- **Bauen** ist nicht nötig; dpcc arbeitet ohne Übersetzung und ohne
  Datenbankverbindung. Das Projekt übersetzt trotzdem.
- **Zurücksetzen**: `git checkout examples/DpccDemo`.

## Szene 0: Vorbereitung

1. dpcc installiert, Betriebsart **Server** oder **Plugin**
   (Tools › Optionen › Drittanbieter › dpcc). Das Meldungsfenster, Reiter
   **dpcc**, nennt, wer antwortet.
2. `%APPDATA%\dpcc\settings.json`: die Schlüssel aus
   `dpcc\settings.beispiel.json` in die vorhandene Datei übernehmen (nicht
   ersetzen; andere Schlüssel bleiben). Sie wirken nach dem Speichern ohne
   Neustart:
   - `completion.schemaFiles` = `["dpcc/**/*.sql"]` – relativ zum
     Projektordner; `**` findet auch `dpcc\schema\auftrag\auftrag.sql`.
   - `completion.fieldNameRoutines` – `GetStr`, `TDpccDataSetHelper.Str`
     und `SetParam` aus `uDpccRoutinen.pas`.
3. Für einzelne Szenen auf der Seite dpcc umschalten (sonst Vorgabe):
   - „Argumente beim Übernehmen vorbelegen“ an (S15),
   - „Beim Tippen öffnen ab Zeichen“ = 5 (Szene A),
   - Feld „Nie vorschlagen und nie in uses eintragen“ (S21) erst in der
     Szene füllen.
4. `DpccDemo.dproj` öffnen. Für Szene F das Datenmodul `uDpccDaten`
   einmal im Designer öffnen, damit das Formular `uDpccKunden` seine
   Verweise auf `dmDpccDaten` findet.

## Szene S: Liste und Sprache (`uDpccSprache.pas`)

Die Stellen S01–S25 liegen in `SprachVorfuehrung`, der Rest am Anfang der
Unit und in den kleinen Routinen davor.

- **S01 Mitglieder** – `.Name` hinter `AKunde` löschen, „.“ tippen. Liste
  der Mitglieder von `TDpccKunde`: links die Art, der Name fett, dahinter
  die Signatur. Ohne Anfang erst die eigenen, dann „Geerbt von TObject“;
  mit `Premium.` zwei Gruppen. Rechts neben der Liste der Bereich „Doku
  zum gewählten Eintrag“ (etwa die XMLDoc von `Pruefen`, bei `Speichern`
  die Zahl der Überladungen).
- **S02 Gestufte Liste** – hinter `AKunde.` zweimal Strg+Leertaste:
  `FName`, `FNummer` … und `GetAnzeige` gedämpft mit ihrer Sichtbarkeit am
  Ende; Fußzeile „Alle Einträge · Strg+Leertaste: weniger“. Ein drittes
  Strg+Leertaste zeigt die übliche Liste. Ohne Punkt zeigt die Stufe
  Bezeichner aller Units schon ab dem ersten Zeichen.
- **S03 Nach einem Typnamen** – hinter `TDpccKunde.`: nur `Create`,
  `ClassName` und andere Klassenmitglieder.
- **S04 Ausdrücke vor dem Punkt** – a) `Liste[0].` Helper von `string`,
  b) `(Objekt as TDpccKunde).`, c) `TDpccKunde(Objekt).`, d) `Zeiger^.`
  und `Zeiger.`, e) `'abc'.`, f) `Summe(1, 2).` Helper von `Integer`,
  g) `ARechner(Anzahl).`, h) `Woerter.Values.` (`TValueCollection`).
- **S05 Werte nach `:=`** – `dfBlau` löschen, Strg+Leertaste: die vier
  Werte von `TDpccFarbe` ganz oben unter „Passt zu TDpccFarbe“, schon ohne
  Buchstaben; `Farbe` selbst steht hinter den passenden Einträgen.
- **S06 Boolean** – `AKunde.Aktiv` löschen: `False` und `True` oben; „t“
  wählt `True`.
- **S07 Bedingung und Vergleich** – hinter `and `: Gruppe „Passt zu
  Boolean“ mit `Fertig`, `True`, `False`; hinter `Farbe = `: die Werte von
  `TDpccFarbe` zuerst.
- **S08 Mengenmodus** – Schreibmarke hinter `dfRot, `, Strg+Leertaste:
  alle Farben mit Kontrollkästchen, `dfRot` und `dfBlau` angehakt,
  Überschrift „TDpccFarben · Menge von TDpccFarbe“. Leertaste hakt
  `dfGelb` an, Enter schreibt `[dfRot, dfBlau, dfGelb]`.
- **S09 Elementtyp und Index** – in `Farbe in [` und in `Zaehler[`: Werte
  von `TDpccFarbe` zuerst.
- **S10 Laufvariable und Operator** – hinter `to ` bzw. hinter dem
  letzten `+ `: Integer-Einträge vorn.
- **S11 case** – leere Zeile unter `dfRot:`, Strg+Leertaste: ganz oben
  „Fehlende Werte ergänzen (3)“, darunter nur `dfGruen`, `dfBlau`,
  `dfGelb`. Enter auf dem ersten Eintrag legt alle drei Zweige an. In
  einer neuen Zeile `case Farbe of` + Enter + Strg+Leertaste: „Alle Werte
  einfügen“.
- **S12 Ketten zum erwarteten Typ** – `AKunde.Adresse.Ort` löschen,
  zweimal Strg+Leertaste: Gruppe „Ketten zu string“ mit
  `AKunde.Adresse.Ort` (Marke „Kette“, Ergebnistyp daneben). „ort“ filtert
  über jedes Glied, Enter setzt die ganze Kette ein.
- **S13 Format-Platzhalter** – das `d` hinter dem ersten `%` löschen,
  Strg+Leertaste (Delphi 13: auch Tippen von `%`): `%s`, `%d`, `%.2f` …
  mit Beschreibung, `%d` zuerst, weil `Anzahl` ganzzahlig ist.
  Strg+Umschalt+Leertaste in `[…]`: Zeile „Platzhalter 1 von 2 erwartet
  ganzzahlig“, Platzhalter und Argument in derselben Farbe.
- **S14 Parameterhilfe** (Strg+Umschalt+Leertaste in der Klammer) –
  a) `Summe(`: drei Überladungen, aktiver Parameter fett und
  unterstrichen, darunter Name und Text aus der XMLDoc und „optional,
  Standard 0“; Strg+Alt+↑/↓ wechselt. `, 3, 4` anhängen: „Keine Überladung
  mit 4 Parametern.“ b) `Summe(` in `Format(`: Pfadzeile „Format ›
  Summe“. c) `AMeldung(` und `ARechner(`: Signatur des Prozedurtyps bzw.
  von `reference to`. d) `Premium.Speichern(`: die eigene und die zwei
  geerbten Überladungen. e) `Groesser<Integer>(`: nur die generische
  Routine, `T` als `Integer`. f) `Liste.Strings[` und `Liste[`: der
  Indexparameter.
- **S15 Argumente vorbelegen** (Einstellung an) – Zeile löschen, `Uebert`
  tippen, übernehmen: `Uebertrage(AKunde, AZiel)`, `AKunde` als passende
  lokale Variable, `AKopien` (Vorgabewert) fehlt; Parameterhilfe offen, Tab
  springt zum nächsten Argument, Enter hinter die Klammer.
- **S16 Übernehmen** – `inttostr` tippen, übernehmen: `IntToStr(` in der
  Schreibweise der Deklaration, Klammern ergänzt, Parameterhilfe offen;
  ein getipptes „)“ überspringt die ergänzte. `Liste.Cle` → `Clear` ohne
  Klammern. Commit-Zeichen: `inttost(` übernimmt `IntToStr` mit dem „(“.
- **S17 Schlüsselwort-Vorwahl** (leere Zeile) – `for var S i` → `in`,
  `case Farbe o` → `of`, `if Anzahl = 1 t` → `then`, `if Fertig an` →
  `and`, `if Fertig then b` → `begin`, `if n` → `not`, `tr` → `try` vor
  `Trim`.
- **S18 Postfix-Vorlagen** (leere Zeile) – `Liste.tr` → `tryf` (try …
  finally Liste.Free), `Premium.ifa` / `Premium.nil`, `Fertig.if` /
  `Fertig.not`, `Text.fmt`, `Liste.free` → `FreeAndNil(Liste);`,
  `TStringList.Create.try`, `Ort.var`, `Liste.for`. Die Platzhalter führt
  dpcc selbst: Tab, Umschalt+Tab, Enter, Esc; Zeile „Platzhalter 1 / 2 ·
  Tab weiter · Esc fertig“.
- **S19 Code-Vorlagen der IDE** (leere Zeile) – `forb`: Eintrag der Art
  `template` mit Beschreibung, Doku-Bereich zeigt den Code; Enter setzt
  die Vorlage über die IDE ein. `for` zeigt Schlüsselwort und Vorlage,
  das Schlüsselwort zuerst.
- **S20 „+ Unit“** (leere Zeile) – `TStopw`, Strg+Leertaste: `TStopwatch`
  mit „+ System.Diagnostics“; Enter fügt den Namen ein und trägt die Unit
  ins `uses` ein, ein Rückgängig-Schritt. Ebenso `TPa` → `TPath`
  „+ System.IOUtils“, `fsBo` → `fsBold` „+ Vcl.Graphics“ (Aufzählungswert),
  `TDpccVer` → `TDpccVerborgen` „+ uDpccRoutinen“ (Projekt-Unit vor
  Bibliotheken).
- **S21 Ausschlussliste** – im Feld „Nie vorschlagen und nie in uses
  eintragen“ `System.Diagnostics; *.TDpccVerborgen` eintragen, OK, S20
  wiederholen: `TStopwatch` und `TDpccVerborgen` fehlen, `TPath` bleibt.
  Danach das Feld wieder leeren.
- **S22 Meintest du** – `Lenght`, Strg+Leertaste: `Length` unter der
  Überschrift „Meintest du“ (Tippfehler-Treffer; steht nicht in der
  Bedienungsseite, ist aber eingebaut).
- **S23 Anweisung vervollständigen** (leere Zeile, Alt+Eingabe) –
  `AMeldung(Format('%d', [Summe(1` → alle Klammern und `;`, Schreibmarke
  in der Zeile darunter; `Text := Ort` → `;`; `if Anzahl > 0` → `then`,
  `begin`, `end;`; `while Fertig` → `do` …; `case Farbe` → `of` …
  `end;`; `try` → `finally` … `end;`; `repeat` → `until ;`.
- **S24 Hover** – Maus 500 ms über: `cMax` → Wert 20 (aus `cBasis * 2`),
  Kommentar darüber als Doku; `cGruss` → `'Hallo, Welt'`; `Verbinde` →
  der dreizeilige Kopf als eine Zeile, der `//`-Kommentar als Doku;
  `Summe` → XMLDoc mit Parametern und Rückgabe; `Gruss`, `Haelfte`,
  `Zeile` → `var Gruss: string := …`, `Extended`, `string`;
  `Premium.Anzeige` bzw. `GetAnzeige` in `uDpccKlassen` → `<inheritdoc/>`
  aufgelöst. Strg gedrückt halten: Klicks gehen durch den Tooltip.
- **S25 Direktiven** – `DPCC_VORFUEHRUNG` hinter `{$IFDEF ` löschen,
  Strg+Leertaste: bedingte Symbole; in einer neuen Zeile `{$`:
  Compilerdirektiven.
- **S26 Exit** (`FarbeVon`) – in `Exit(`: Werte des Rückgabetyps zuerst.
- **S27 Anfang einer Deklaration** (`LeereRoutine`) – `begin` löschen,
  `b`: `begin` vorn und vorgewählt; eine Zeile `v`: `var`.
- **S28 deprecated und nicht aktiver Zweig** – Maus auf `AlteSumme`:
  „deprecated“ samt Text; `Alte` + Strg+Leertaste: rechts „deprecated“.
  Maus auf `NieAktiv`: Kopf und Kommentar mit „Nicht aktiv“ und der
  Bedingung `DPCC_NIE`.
- **S29 Dateinamen** – in `{$I dpcc\dpccSchalter.inc}` den Namen löschen,
  `dpcc\` tippen: `.inc`-Dateien des Unterordners. In einer neuen Zeile
  `{$R `: `*.dfm`, `*.res`, `DpccDemo.res`. Zeile danach löschen.
- **S30 uses** (implementation-Teil) – hinter `System.Generics.Collections`
  `, uDpcc`: Projekt-Units in eigener Gruppe, `uDpccKlassen` fehlt (steht
  im interface-Teil); `, FireDAC.Phys.SQ`: Units nur als `.dcu`, rechts
  „.dcu“.
- **S31 Units als Einstieg** (leere Zeile) – `SysU`: `System.SysUtils`
  als ein Eintrag; `System.`: die Units darunter und die Symbole von
  `System`.
- **S32 Hinweise der Liste** – in `'Vorführung'` Strg+Leertaste: nichts;
  in Delphi 12 Fußzeile „Strg+Leertaste erneut für die Liste der IDE“, das
  zweite Strg+Leertaste öffnet die Liste von DelphiLSP. `if (` in eine
  leere Zeile, darunter Strg+Leertaste: Leiste „Ergebnisse möglicherweise
  unvollständig · Syntaxfehler in Zeile n“.

## Szene K: Klassen und Deklarationen (`uDpccKlassen.pas`)

- **K01 Überschreiben** – in `TDpccKundenListe` (protected, leere Zeile)
  `procedure `: überschreibbare Methoden der Vorfahren; Übernehmen setzt
  die Deklaration mit `override` und legt den Rumpf mit `inherited` an.
  `destructor `: `Destroy` mit `inherited;`. `constructor ` bietet
  `Create(AOwner)` an, sobald die vorhandene Zeile fehlt.
- **K02 inherited** – a) Strg+Klick auf `inherited;` in
  `TDpccKunde.Destroy` springt zu `TObject.Destroy` (siehe Szene G).
  b) in `TDpccPremiumKunde.GetAnzeige` `inherited ` neu tippen:
  `GetAnzeige` zuerst.
- **K03 property** – a) hinter `read ` von `Telefon`: `FTelefon` vorn
  und vorgewählt; b) bei `Mail`: `GetMail` bzw. hinter `write ` `SetMail`
  vorn; c) neue Zeile `property Fax: string read `: „Feld FFax anlegen“
  und „GetFax anlegen“ vorn, das erste vorgewählt.
- **K04 Interface implementieren** – Kopf von `TDpccDrucker` zu
  `class(TInterfacedObject, IDpccDrucker)` erweitern, leere Zeile unter
  `public`, Strg+Leertaste: `Drucke` und `Seiten` mit Kontrollkästchen,
  angehakt; Enter legt Deklarationen und Rümpfe an. Mit angefangenem Wort
  statt dessen oben der Hinweis „2 Methoden von IDpccDrucker fehlen“.
- **K05 Methodenkopf** – leere Zeile im implementation-Teil,
  `procedure TDpccKunde.`: die Methoden der Klasse, die zum Schlüsselwort
  passen; noch nicht implementierte zuerst (vorher in der Klasse
  `procedure Sperren;` ergänzen). Übernommen wird der ganze Kopf.
- **K06 Generics** – in `TDpccSpeicher<…>` das Typargument löschen:
  nur `TDpccEintrag` und `TDpccKundenEintrag` (Constraint).
- **K07 Record-Konstante** – a) in `cUrsprung` hinter `X: 0; ` löschen:
  nur die fehlenden Felder `Y`, `Farbe`, `Sichtbar`; b) hinter `Farbe: `:
  Werte von `TDpccFarbe`, hinter `Sichtbar: ` `False`/`True`; c) hinter
  `Wert.`: `Zahl` mit „Zweig 0“, `Betrag` mit „Zweig 1“.
- **K08 Attribute** – neue Zeile `[` vor `property Name`: `TDpccExport`,
  `TDpccPflicht` ohne die Endung `Attribute`.
- **K09 XMLDoc** – in der leeren `///`-Zeile über `Uebertrage` `<`: vorn
  `param name="AKunde"` usw. für die noch nicht dokumentierten Parameter,
  dann die Tags; Übernehmen setzt das Paar, Schreibmarke dazwischen. `</`
  bringt das offene Tag; in `name="` die Parameter; in `cref="` die Namen,
  nach einem Punkt die Mitglieder.
- **K10 Parameter abgleichen** – Schreibmarke in die `///`-Zeilen über
  `ZaehleAuftraege` (dokumentiert ist `AKundeNr`, den es nicht gibt),
  Strg+Leertaste: „Parameter abgleichen“ als erster Eintrag.
- **K11 Exceptions** – a) hinter `raise ` in `Pruefen`: Exception-Klassen;
  b) in `KlassenVorfuehrung` hinter `on E: `: `EDpccPruefFehler` zuerst,
  weil `Pruefen` sie laut XMLDoc auslöst.
- **K12 Anonyme Methode** – zweites Argument von `FuerAlle(` löschen,
  Strg+Leertaste: Gerüst `procedure(AKunde: TDpccKunde) begin … end` ganz
  oben, Platzhalter mit Tab.
- **K13 Namensvorschläge** – leere Zeile in `TDpccKundenListe`,
  `: TDpccAdresse;` tippen, Schreibmarke vor den Doppelpunkt,
  Strg+Leertaste: Namen aus dem Typ mit Präfix `F`.
- **K14 uses und Unit nach oben** – a) leere Zeile in
  `TDpccKundenListe`: `FKunden: TObjectL` → `TObjectList<T>` „+
  System.Generics.Collections“; Enter holt die Unit aus dem `uses` des
  implementation-Teils ins interface-`uses` (samt Komma). b) Im
  interface-`uses` `, System.Ma`: `System.Math` mit Hinweis auf den
  implementation-Teil; `, uDpccSp`: `uDpccSprache` mit „Zirkelbezug“.
- **K15 Hover in Klassen** – Maus auf `TDpccPremiumKunde`:
  Vererbungskette; auf `Pruefen`: XMLDoc mit dem Abschnitt Ausnahmen; auf
  `TDpccKunde`: Zusammenfassung und Hinweise (`remarks`).

## Szene F: Formular (`uDpccKunden.pas` / `.dfm`)

- **F01 Ereignis zuweisen** – `KnopfClick` hinter `btnLaden.OnClick := `
  löschen: passende Methoden, dann `nil` und zuletzt „Neue Methode …
  btnLadenClick“; Übernehmen legt die Methode an.
- **F02 Formular selbst** – hinter `Self.OnResize := `: „Neue Methode …
  FormResize“.
- **F03 Komponenten** – `edt`: `edtSuche`, `edtName`, `edtBezeichnung`
  mit der Marke „Formular …“; `button`: `btnSpeichern`, `btnLaden` über
  den Typ, hinter den Namenstreffern.
- **F04 Menge eines VCL-Typs** – hinter `akLeft, `: „TAnchors · Menge von
  TAnchorKind“.
- **F05 FindComponent** – zwischen den Hochkommas: alle Komponenten.
- **F06 FindChildControl** – nur `lblTitel` und `edtSuche`.
- **F07 DataField** – Felder von `qryArtikel` über `dsArtikel`.
- **F08 DataField über ein anderes Datenmodul** – `edtName` →
  `dmDpccDaten.dsKunden` → `qryKunden`.
- **F09 KeyField / ListField** – Felder von `qryKunden` über
  `ListSource`; in `'NAME;ORT'` hinter dem „;“ ohne `NAME`.
- **F10 SQL aus der .dfm** – `qryArtikel.FieldByName('`: `ART_NR`,
  `BEZEICHNUNG` … aus `SQL.Strings`; `ParamByName('`: `GRUPPE`.
- **F11 Fremdes Datenmodul** – `dmDpccDaten.qryKunden.FieldByName('`: die
  persistenten Felder aus `uDpccDaten.dfm`.
- **F12 ShowMessageFmt** – Platzhalter hinter `%`.
- **F13 Sender.** – `(Sender as TButton).Caption` löschen, `Sender.`:
  Mitglieder von `TButton`; Übernehmen setzt `(Sender as TButton).`
  davor.
- **F14 Gleicher Name in zwei Units** – `TBitm`: `TBitmap` aus
  `Vcl.Graphics` mit „aktiv“ zuerst, `TBitmap` aus `Winapi.Windows` mit
  der Unit dahinter.
- **F15 Hover über Komponenten** – `qryArtikel`: Block „Formular“ mit
  dem SQL (umbrochen vor `from`, `where`), Parametern, `Connection`;
  `dsArtikel`: `DataSet`; `edtBezeichnung`: `dsArtikel → qryArtikel`,
  `DataField`; `cbxKunde`: `ListSource`, `KeyField`, `ListField`;
  `btnSpeichern`: `Caption`, `Hint`. `TDBLookupComboBox`: published
  Properties und Ereignisse samt geerbter. Die Überschrift verweist auf
  die Zeile in der `.dfm`.
- **F16 Geerbte Gruppen** – `Self.`: eigene Mitglieder, dann „Geerbt von
  TForm“, „Geerbt von TCustomForm“ …

## Szene D: Datenmodul (`uDpccDaten.pas` / `.dfm`)

In Delphi 12 die Schreibmarke zwischen die Hochkommas setzen und
Strg+Leertaste drücken; in Delphi 13 öffnet schon das Tippen von „'“.

- **D01 FieldByName** – `NR`, `NAME`, `ORT`, `PLZ`, `UMSATZ`, `SEIT`,
  `AKTIV`: persistente Felder von `qryKunden`.
- **D02 As…-Vorwahl** – hinter `FieldByName('UMSATZ').`: `AsCurrency`
  vorgewählt, Detail „Feld UMSATZ: TCurrencyField“; ebenso `SEIT` →
  `AsDateTime`, `AKTIV` → `AsBoolean`, `NR` → `AsInteger`.
- **D03 Erwarteter Typ** – in `Nummer := …FieldByName('NR').`: die zu
  `Integer` passenden Einträge vorn, `AsInteger` am Anfang davon.
- **D04 FindField, Fields.FieldByName** – Namen wie D01. Hover auf `ORT`
  im String: „Persistentes Feld `qryKundenORT: TStringField` von
  `qryKunden`“.
- **D05 Spalten aus SQL.Strings** – `qryUmsatz` ohne persistente Felder:
  `ORT`, `GESAMT`, `ANZAHL` (Aliasnamen). Hover auf `GESAMT`: „Spalte der
  SQL-Anweisung von `qryUmsatz`“ mit der Anweisung.
- **D06 Master-Detail mit Lookup-Feld** – `qryAuftraege`: `NR`,
  `KUNDE_NR`, `DATUM`, `SUMME`, `STATUS`, `KUNDENNAME`; `SUMME`
  (`TBCDField`) → `AsCurrency`, `DATUM` → `AsDateTime`.
- **D10 ParamByName** – `ORT`, `AB`. Hover auf `AB`: „Eintrag der
  Params-Sammlung von `qryKunden` (ftInteger)“.
- **D11 As… bei Parametern** – hinter `ParamByName('AB').`: `AsInteger`.
- **D12 FindParam, Params.ParamByName** – wie D10.
- **D13 Platzhalter** – `qryUmsatz.ParamByName('`: `MINDEST`; Hover:
  „Platzhalter `:MINDEST` der Anweisung von `qryUmsatz`“.
- **D14 Gespeicherte Prozedur** – `spSperren.ParamByName('`: `KUNDE_NR`,
  `GRUND` aus der Params-Sammlung.
- **D20 FieldValues** – Feldnamen.
- **D21 Kurzform `qryKunden['`** – nur mit Strg+Leertaste.
- **D22 ParamValues** – `qryKunden.Params.ParamValues['`: Parameternamen
  (FireDAC führt `ParamValues` an `Params`, nicht an der Abfrage).
- **D23 Locate** – hinter `ORT;`: die Felder ohne `ORT`; Übernehmen
  ersetzt nur das Stück zwischen den „;“.
- **D24 Lookup** – erstes und drittes Argument: Feldnamen, auch als Liste.
- **D30 IndexFieldNames** – Felder von `qryKunden`, auch hinter „;“.
- **D31 MasterFields** – Felder der Master-Datenmenge (`MasterSource`
  `dsKunden` → `qryKunden`).
- **D32 KeyFields** – Felder von `qryAuftraege`, zu der das Lookup-Feld
  gehört.
- **D33 LookupKeyFields, LookupResultField** – Felder von `qryKunden`
  (`LookupDataSet`).
- **D40 SQL.Text im Quelltext** – Laufzeit-Abfrage `Q`: `ART_NR`,
  `BEZEICHNUNG`, `PREIS`, Parameter `GRUPPE`; zwei Literale mit `+`
  zusammengesetzt. Hover auf `BEZEICHNUNG`: Block „Quelltext“ mit der
  Zeile der Zuweisung.
- **D41 SQL.Clear, SQL.Add** – ab `Clear` gilt die neue Anweisung: `NR`,
  `NAME`, `MAIL`, Parameter `NR`.
- **D42 Konstante und sLineBreak** – `cSqlArtikel` wird eingesetzt.
- **D43 Open('…')** – `NR`, `DATUM`, `BETRAG`.
- **D44 ExecSQL('…')** – `ParamByName('`: `STATUS`, `NR`.
- **D45 Unbekanntes Stück** – Bedingung aus `Format(…)`: Spalten `NR`,
  `NAME` gelten, die Herkunft zeigt „…“.
- **D46 CommandText** – `TClientDataSet` zur Laufzeit: `NR`, `NAME`,
  `ORT`; `Params.ParamByName('`: `ORT`.
- **D50 with Q do** – im Rumpf von `with qryUmsatz do`: `FieldByName('`
  ohne Datenmenge → `ORT`, `KUNDEN` aus dem `SQL.Text` im `with`.
- **D60 select \*** (`completion.schemaFiles`) – `qryAlle`: Spalten von
  `KUNDE`, Detail „Spalte von KUNDE: VARCHAR(40)“. Ohne Einstellung leer.
- **D61 Feldart aus dem Typtext** – hinter `('UMSATZ').`: `AsCurrency`
  (`NUMERIC(15,2)`).
- **D62 ALTER TABLE** – `MAIL` steht in der Liste.
- **D63 Mehrere Sterne, `**`** – `qryKundeAuftrag` (`k.*, a.*`): erst
  `KUNDE`, dann `AUFTRAG`; `AUFTRAG` liegt in
  `dpcc\schema\auftrag\auftrag.sql` und wird nur über `**` gefunden.
- **D70 GetStr(DS, '…')** – Felder von `qryKunden`
  (`completion.fieldNameRoutines`).
- **D71 Helper-Methode** – `qryKunden.Str('`: Felder des Objekts vor dem
  Punkt.
- **D72 Art „param“** – `SetParam(qryKunden, '`: `ORT`, `AB`.

## Szene A: Bedienung an jeder Stelle

Ohne eigene Marke; jede offene Liste, etwa S01, genügt.

- **Tasten** – ↑/↓, Bild↑/↓, Pos1/Ende, Enter/Tab übernehmen, Esc,
  Rücktaste lockert den Filter.
- **Filtern und Reihenfolge** – `TSL` findet `TStringList`
  (Wortanfänge), `pr` bringt `Pred` vor `printf` aus einer nicht
  eingebundenen Unit.
- **Favoriten** – Strg+D auf einem Eintrag (etwa `Open` hinter
  `qryKunden.`): angeheftet, steht vorn; noch einmal Strg+D löst.
- **Häufig gewählt** – einen Eintrag fünfmal übernehmen, er rückt vor.
- **Listenmodus** – „Beim Tippen zeigen“ auf „Treffer, darunter gedämpft
  der Rest“: hinter `AKunde.` bleiben die übrigen Mitglieder unter
  „Weitere Einträge“ sichtbar.
- **Breite und Höhe** – rechten Rand ziehen, Doppelklick unten rechts
  stellt die automatische Breite her; „Sichtbare Zeilen der Liste“.
- **Öffnen beim Tippen** – mit 5 Zeichen: `Uebert` öffnet die Liste von
  selbst, nach Esc nicht wieder im selben Wort.
- **Hinweise** – `xyzq` + Strg+Leertaste: „Keine Treffer für „xyzq““.
  Direkt nach „Index neu aufbauen“ (Seite dpcc): „eingeschränkt (Index
  wird aufgebaut)“.
- **Darstellung der Popups** – Intensiv, Dezent, Unscheinbar umschalten
  und eine Liste öffnen.

## Szene G: Strg+Klick

Delphi 13 mit dpcc als Anbieter; in Delphi 12 springt die IDE über
DelphiLSP, dpcc hilft nur nach, wenn sie nicht springt („Strg+Klick:
nachhelfen“, Log `dpcc.log`).

- `inherited;` (K02a) → `TObject.Destroy`.
- `{$I dpcc\dpccSchalter.inc}` (S29) → Anfang der Include-Datei.
- `uDpccKlassen` im `uses` von `uDpccSprache` → Anfang der Unit.
- `Liste.Add` (S04) → `TStringList.Add` im interface, noch einmal → Rumpf.
- `Speichern` in `TDpccPremiumKunde.Speichern` → die passende Überladung.
- `TFDQuery` in `uDpccDaten` → kein Sprung, Meldung im Meldungsfenster
  (FireDAC liegt in dieser Edition nur als `.dcu` vor).

## Anhang A: Abdeckung

| Funktion (Bedienungsseite) | Marken |
|---|---|
| Liste, Aufbau der Zeile, Doku zum gewählten Eintrag | S01 |
| Mehr zeigen, nicht sichtbare Mitglieder | S02 |
| Ketten zum erwarteten Typ | S12 |
| Filtern, Reihenfolge, Favoriten, Lernen, Listenmodus, Breite | A |
| Schlüsselwort-Vorwahl | S17, S27 |
| Erwarteter Typ (`:=`, Boolean, Bedingung, `Exit`, `[…]`, Index, `to`, Operator) | S05–S10, S26 |
| Geerbte Member gruppiert | S01, F16 |
| Ausdrücke vor dem Punkt, nach Typnamen, Inline-Variablen | S03, S04, S24 |
| „+ Unit“, Unit nach oben, Aufzählungswerte | S20, K14 |
| Ausschlussliste | S21 |
| uses-Abschnitt (Gruppen, implementation, .dcu, Zirkelbezug) | S30, K14 |
| Units als Einstieg | S31 |
| `inherited` | K02 |
| nach `class(`, `is`, `as`, `:` nur Typen | S04b (`as`), K06 |
| Typargumente mit Constraints | K06 |
| Attribute | K08 |
| `raise` / `on E:` | K11 |
| Aufzählung, `case` mit fehlenden Werten, „Alle Werte einfügen“ | S05, S11 |
| Mengenmodus | S08, F04 |
| Interface implementieren | K04 |
| Überschreiben (procedure, destructor, constructor) | K01 |
| Methodenkopf `procedure TKlasse.` | K05 |
| Record-Konstanten, Zweige | K07 |
| property read/write, Feld/Methode anlegen | K03 |
| Ereignis-Zuweisung, „Neue Methode …“ | F01, F02 |
| Gerüst einer anonymen Methode | K12 |
| Namensvorschläge | K13 |
| Direktiven, bedingte Symbole | S25 |
| `{$I`, `{$R` | S29 |
| Format-Platzhalter | S13, F12 |
| XMLDoc-Tags, Parameter abgleichen | K09, K10 |
| Komponenten des Formulars, über ihren Typ | F03 |
| `Sender.` | F13 |
| FieldByName, FindField, ParamByName, FindParam (auch `.Fields`, `.Params`) | D01–D14, F10 |
| As…-Vorwahl, erwarteter Typ | D02, D03, D06, D11, D61 |
| FieldValues, `DS['`, ParamValues | D20–D22 |
| Locate, Lookup mit „;“ | D23, D24 |
| DataField, IndexFieldNames, MasterFields, KeyFields, Lookup-Eigenschaften, KeyField, ListField | F07–F09, D30–D33 |
| FindComponent, FindChildControl | F05, F06 |
| SQL im Quelltext (`SQL.Text`, `Add`, `Clear`, `CommandText`, `Open`, `ExecSQL`, Konstante, unbekanntes Stück) | D40–D46 |
| `with Q do` | D50 |
| Fremdes Datenmodul | F08, F11 |
| Gespeicherte Prozeduren | D14 |
| `completion.fieldNameRoutines` | D70–D72 |
| `completion.schemaFiles`, `**` | D60–D63 |
| Gleicher Name in mehreren Units („aktiv“) | F14 |
| Postfix-Vorlagen, Platzhalter | S18 |
| Code-Vorlagen der IDE | S19 |
| Argumente vorbelegen | S15 |
| Übernehmen (Klammern, Schreibweise, Commit-Zeichen) | S16 |
| Anweisung vervollständigen | S23 |
| Parameterhilfe (Überladungen, Pfad, geerbte, Prozedurtypen, Typargumente, Index-Properties, Format) | S13, S14 |
| Hover (Signatur, Kommentare, Werte, deprecated, nicht aktiv, inheritdoc, Vererbung, published) | S24, S28, K15, F15 |
| Hover Formularwerte, Herkunft im Namensstring (Formular, Quelltext) | F15, D04, D05, D10, D13, D40 |
| Hinweise der Liste, Liste der IDE | S32, A |
| „Meintest du“ (eingebaut, nicht in der Bedienungsseite) | S22 |
| Strg+Klick, Nachhelfen in Delphi 12 | G |

## Anhang B: Bewusst nicht vorgeführt

- **Werte beim Debuggen** im Tooltip: braucht ein angehaltenes Programm;
  `DpccDemo` übersetzt, ist aber ohne Datenbank nicht zum Ausführen gedacht.
- **`{$L `**: Das Projekt hat keine `.obj`-Dateien.
- **Vorschau** des gewählten Eintrags im Editor: entfallen.
- Was keine Stelle im Code hat: Betriebsart und ihr Wechsel, „Was dpcc an
  der IDE umstellt“, Help Insight, Ablaufprotokoll, Sprache der Texte,
  Index-Optionen (zusätzliche Quellordner).
- Keine Diagnosen oder Warnungen: dpcc liefert keine.
