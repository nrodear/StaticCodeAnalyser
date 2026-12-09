# Neu in dpcc seit dem 8.12.2026 abends

Alles hier ist gebaut, durch automatische Tests geprüft (letzter Gesamtlauf
2608 gefunden, 2602 bestanden, 6 stillgelegt) und veröffentlicht, aber
**noch in keiner IDE gesehen**. Die Marken führen zur Stelle im DpccDemo
(Strg+F `dpcc S05` usw.), was zu sehen ist, steht in [DPCC.md](DPCC.md).

## Formularwissen in Zeichenketten

| Neu | Seit | Ausprobieren |
|---|---|---|
| Feldnamen in `FieldValues['`, Kurzform `DS['` (nur mit Strg+Leertaste), Parameternamen in `ParamValues['` | `7d733b2` | D20–D22 |
| `Locate`/`Lookup` mit `;`-Listen: nur das Stück am Cursor wird ersetzt, schon genannte Felder fehlen | `7d733b2` | D23, D24 |
| Feldnamen in `DataField`, `IndexFieldNames`, `MasterFields`, `KeyFields`, Lookup-Eigenschaften, `KeyField`/`ListField` | `7d733b2` | F07–F09, D30–D33 |
| `FindParam`, `Params.ParamByName`, gespeicherte Prozeduren | `7d733b2` | D12, D14 |
| Komponentennamen in `FindComponent('` und `FindChildControl('` | `7d733b2` | F05, F06 |
| Eigene Hilfsroutinen über `completion.fieldNameRoutines` | `7d733b2` | D70–D72 |
| SQL aus dem Quelltext der Routine: `SQL.Text`, `SQL.Clear`/`Add`, Konstanten, `Open('…')`, `ExecSQL('…')`, `CommandText`, unbekannte Stücke | `7d733b2` | D40–D46 |
| Passende `As…`-Eigenschaft nach der Feldart vorgewählt (`AsCurrency` bei `TCurrencyField`) | `7d733b2` | D02, D11, D61 |
| Hover: Block „Formular“ an Komponenten, Herkunft des Namens im String | `7d733b2` | F15, D04, D05, D10, D13 |
| `select *` mit Schema aus SQL-Skripten (`completion.schemaFiles`), auch `ALTER TABLE` und `JOIN` | `7d733b2` | D60–D63 |
| Hover im Namensstring nennt das SQL aus dem Quelltext samt Zeile (Block „Quelltext“) | `f469053` | D40 |
| `with Q do … FieldByName('…')` bei genau einem Namensziel | `f469053` | D50 |
| `**` in `completion.schemaFiles` für Ordner beliebiger Tiefe | `f469053` | D60 |

## Liste und Sprache

| Neu | Seit | Ausprobieren |
|---|---|---|
| Kettenvorschläge zum erwarteten Typ auf der zweiten Stufe (`Customer.Address.City`) | `c4d91e6` | S12 |
| Gestufte Liste: zweites Strg+Leertaste zeigt alles, drittes schaltet zurück | `ab7e674` | S02 |
| Format-Platzhalter hinter `%`, passender zuerst | `2d5f2f5` | S13, F12 |
| Dateinamen hinter `{$R`, `{$I`, `{$L`; in anderen Zeichenketten keine allgemeine Liste mehr | `2d5f2f5` | S29 |
| XMLDoc: Tags nach `<`, offenes Tag nach `</`, Parameter in `name="…"`, Typen in `cref="…"` | `78e205c` | K09, K10 |
| Ausschlussliste `completion.exclude` (Units und Symbole nie vorschlagen, nie in uses) | `7181231` | S21 |
| Schlüsselwort der Stelle vorgewählt (`in`, `of`, `to`, `do`, `then`, `begin`, `not`) | `9bca981` | S10, S11, S17 |
| Erwarteter Typ auch hinter Aufrufen und Indexzugriffen; Klasse des Ziels samt Nachfahren passt | `9bca981` | D03, S09 |
| `finally`/`except` nur im offenen `try`, kein Destruktor hinter dem Typnamen | `9bca981` | S17, S03 |
| Vorhandene Zugriffe vor „… anlegen“ bei einer Property | `9bca981` | K03b |
| Vergebene `case`-Werte kommen nicht erneut | `9bca981` | S11 |
| Postfix-Vorlagen erst zum getippten Kürzel, nicht zwischen den Membern | `9bca981` | S18 |
| Typ aus dem implementation-uses im interface, Unit wandert beim Übernehmen nach oben | `9bca981` | K14 |
| Variable im `on E:`-Zweig bekannt (`E.` zeigt die Member) | `5d37155` | K11b |
| `Destroy` und virtuelle Konstruktoren zum Überschreiben, Liste folgt dem Getippten | `5d37155` | K01 |
| Ereignis-Zuweisung: Handler der Komponente vorn, `nil`, neue Methode heißt wie in Delphi | `5d37155` | F01, F02 |
| Gebräuchliche Grundtypen vorn (`Integer` vor `Int64`, `string`) | `5d37155` | K06 |
| Komponenten des Formulars zählen wie Felder (vorn nur bei passendem Wortanfang) | `aef1743` | F03 |
| Werte des erwarteten Typs vor den Formular-Komponenten | `40d2a32` | S05, S06 |

## Bedienung

| Neu | Seit | Ausprobieren |
|---|---|---|
| Strg+Klick in Delphi 12 hilft nach, wenn die IDE nicht springt | `c6d0b47` | Szene G |
| Liste bleibt offen, wenn nur Leerraum am Zeilenende wegfällt (`test := `) | `9b81882` | S05 |
| Ende des Platzhalter-Modus schreibt nicht mehr in den Editor | `b5e2c99` | S15, S18 |
| Zwischenspeicher von `fieldNameRoutines` wird beim Entladen freigegeben | `f469053` | – (Packages installieren: dpcc ab- und anschalten) |
