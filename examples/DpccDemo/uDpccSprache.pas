unit uDpccSprache;

// dpcc-Vorführung, Teil „Liste und Sprache“. Anleitung: DPCC.md, Abschnitt S.
// Jede Vorführstelle trägt eine Marke „dpcc Snn“ (mit Strg+F suchen). Dort steht, was man löscht und neu
// tippt bzw. was man in die leere Zeile darunter tippt. Der Code übersetzt; zum Zurücksetzen „git checkout“.

interface

uses
  System.SysUtils, System.Classes, uDpccKlassen;

// dpcc S29 Dateinamen: „dpcc\dpccSchalter.inc“ löschen, „dpcc\“ tippen, Strg+Leertaste → .inc-Dateien des
//   Unterordners. In einer neuen Zeile „{$R “ → *.dfm, *.res und DpccDemo.res (Zeile danach wieder löschen).
//   Strg+Klick auf den Dateinamen (Delphi 13) öffnet die Include-Datei.
{$I dpcc\dpccSchalter.inc}

type
  /// <summary>Meldet einen Text.</summary>
  TDpccMeldung = procedure(const AText: string) of object;
  /// <summary>Rechnet einen Wert um.</summary>
  TDpccRechner = reference to function(AWert: Integer): Integer;

const
  /// <summary>Grundwert der Vorführung.</summary>
  cBasis = 10;
  // Obergrenze, doppelt so groß wie der Grundwert
  cMax = cBasis * 2;
  cGruss = 'Hallo' + ', ' + 'Welt';

/// <summary>Addiert zwei ganze Zahlen.</summary>
/// <param name="AErster">erster Summand</param>
/// <param name="AZweiter">zweiter Summand</param>
/// <returns>die Summe</returns>
function Summe(AErster: Integer; AZweiter: Integer = 0): Integer; overload;
/// <summary>Addiert alle Werte.</summary>
/// <param name="AWerte">die Summanden</param>
function Summe(const AWerte: array of Integer): Integer; overload;
/// <summary>Addiert zwei Gleitkommazahlen.</summary>
function Summe(AErster, AZweiter: Double): Double; overload;

// dpcc S28 Hover und Liste bei Besonderheiten: Maus auf „AlteSumme“ → „deprecated“ samt Text; „Alte“ tippen und
//   Strg+Leertaste → rechts „deprecated“. Maus auf „NieAktiv“ (im Zweig DPCC_NIE) → Kopf und Kommentar mit dem
//   Hinweis „Nicht aktiv“ und der Bedingung.
/// <summary>Alte Fassung von Summe.</summary>
function AlteSumme(AErster, AZweiter: Integer): Integer; deprecated 'Summe verwenden';

// Verbindet Texte mit einem Trenner; leere Texte bleiben weg, wenn AMitLeeren False ist.
function Verbinde(const ATrenner: string;
  const AWerte: array of string;
  AMitLeeren: Boolean = False): string;

{$IFDEF DPCC_NIE}
/// <summary>Gibt es nur, wenn DPCC_NIE gesetzt ist.</summary>
procedure NieAktiv;
{$ENDIF}

/// <summary>Farbe eines Kunden, aktive Kunden grün.</summary>
function FarbeVon(AKunde: TDpccKunde): TDpccFarbe;

/// <summary>Eine Routine ohne Inhalt für die Schlüsselwort-Vorwahl.</summary>
procedure LeereRoutine;

/// <summary>Die meisten Stellen der Liste: Mitglieder, erwarteter Typ, Parameterhilfe, Hover …</summary>
procedure SprachVorfuehrung(AKunde: TDpccKunde; AMeldung: TDpccMeldung; const ARechner: TDpccRechner);

implementation

// dpcc S30 uses: hinter „System.Generics.Collections“ „, uDpcc“ tippen, Strg+Leertaste → Projekt-Units
//   (uDpccRoutinen, uDpccDaten …) vor RTL/VCL; uDpccKlassen fehlt, sie steht schon im interface-Teil.
//   „, FireDAC.Phys.SQ“ → Units, die es nur als .dcu gibt, rechts „.dcu“.
uses
  System.Generics.Collections;

function Summe(AErster: Integer; AZweiter: Integer): Integer;
begin
  Result := AErster + AZweiter;
end;

function Summe(const AWerte: array of Integer): Integer;
var
  Wert: Integer;
begin
  Result := 0;
  for Wert in AWerte do
    Inc(Result, Wert);
end;

function Summe(AErster, AZweiter: Double): Double;
begin
  Result := AErster + AZweiter;
end;

function AlteSumme(AErster, AZweiter: Integer): Integer;
begin
  Result := Summe(AErster, AZweiter);
end;

function Verbinde(const ATrenner: string; const AWerte: array of string; AMitLeeren: Boolean): string;
var
  Wert: string;
begin
  Result := '';
  for Wert in AWerte do
  begin
    if AMitLeeren or (Wert <> '') then
    begin
      if Result <> '' then
        Result := Result + ATrenner;
      Result := Result + Wert;
    end;
  end;
end;

{$IFDEF DPCC_NIE}
procedure NieAktiv;
begin
end;
{$ENDIF}

function FarbeVon(AKunde: TDpccKunde): TDpccFarbe;
begin
  // dpcc S26 Exit: „dfGruen“ in „Exit(dfGruen)“ löschen, Strg+Leertaste → Werte des Rückgabetyps TDpccFarbe zuerst.
  if AKunde.Aktiv then
    Exit(dfGruen);
  Result := AKunde.Farbe;
end;

// dpcc S27 Schlüsselwort am Anfang einer Deklaration: unter „procedure LeereRoutine;“ die Zeile „begin“ löschen,
//   „b“ tippen → begin steht vorn und ist vorgewählt; eine Zeile „v“ → var.
procedure LeereRoutine;
begin
end;

procedure SprachVorfuehrung(AKunde: TDpccKunde; AMeldung: TDpccMeldung; const ARechner: TDpccRechner);
var
  Liste: TStringList;
  Woerter: TDictionary<string, Integer>;
  Premium: TDpccPremiumKunde;
  Zaehler: array[TDpccFarbe] of Integer;
  Farbe: TDpccFarbe;
  Farben: TDpccFarben;
  Fertig: Boolean;
  Anzahl: Integer;
  I: Integer;
  Text: string;
  Ort: string;
  Punkt: TDpccPunkt;
  Zeiger: ^TDpccPunkt;
  Objekt: TObject;
begin
  Liste := TStringList.Create;
  Woerter := TDictionary<string, Integer>.Create;
  Premium := TDpccPremiumKunde.Create;
  Objekt := AKunde;
  try
    // ------------------------------------------------------------------ Mitglieder und Ausdrücke vor dem Punkt
    // dpcc S01 Mitglieder: „.Name“ löschen, „.“ tippen → Mitglieder von TDpccKunde, ohne getippten Anfang die
    //   eigenen zuerst, dann die Gruppe „Geerbt von TObject“. Mit „Premium.“ zwei Gruppen.
    Text := AKunde.Name;
    // dpcc S02 Gestufte Liste: „Nummer“ löschen, zweimal Strg+Leertaste → dazu FName, FNummer … und GetAnzeige
    //   gedämpft mit ihrer Sichtbarkeit am Ende; ein drittes Strg+Leertaste zeigt wieder die übliche Liste.
    Anzahl := AKunde.Nummer;
    // dpcc S03 Nach einem Typnamen: „ClassName“ löschen → nur, was über den Typ aufrufbar ist (Create, ClassName …).
    Text := Text + TDpccKunde.ClassName;
    // dpcc S04 Ausdrücke vor dem Punkt: jeweils den Namen hinter dem letzten „.“ löschen, Strg+Leertaste.
    Liste.Add(cGruss);
    Text := Text + Liste[0].Trim;                 // a) Default-Property → Helper von string
    Text := Text + (Objekt as TDpccKunde).Name;   // b) as-Umwandlung
    Text := Text + TDpccKunde(Objekt).Name;       // c) harte Umwandlung
    Punkt := cUrsprung;
    Zeiger := @Punkt;
    Anzahl := Anzahl + Zeiger^.X + Zeiger.Y;      // d) Zeiger auf einen Record, mit und ohne „^“
    Anzahl := Anzahl + 'abc'.Length;              // e) Literal → Helper von string
    Text := Text + Summe(1, 2).ToString;          // f) Aufruf der passenden Überladung → Helper von Integer
    Text := Text + ARechner(Anzahl).ToString;     // g) Aufruf über „reference to“
    Woerter.AddOrSetValue(Text, Anzahl);
    Anzahl := Anzahl + Woerter.Values.Count;      // h) verschachtelter Typ (TValueCollection)

    // ------------------------------------------------------------------ Erwarteter Typ
    // dpcc S05 Werte nach „:=“: „dfBlau“ löschen, Strg+Leertaste → die Werte von TDpccFarbe ganz oben, schon
    //   ohne Buchstaben, in der Reihenfolge der Deklaration; die Zielvariable Farbe steht dahinter.
    Farbe := dfBlau;
    // dpcc S06 Boolean nach „:=“: „AKunde.Aktiv“ löschen → False und True oben; „t“ wählt True.
    Fertig := AKunde.Aktiv;
    // dpcc S07 Bedingung und Vergleich: hinter „and “ löschen → oben „Passt zu Boolean“ (Fertig, True, False …);
    //   hinter „Farbe = “ löschen → Werte von TDpccFarbe zuerst.
    if Fertig and (Farbe = dfBlau) then
      Inc(Anzahl);
    // dpcc S08 Mengenmodus: Schreibmarke hinter „dfRot, “, Strg+Leertaste → alle Farben mit Kontrollkästchen,
    //   dfRot und dfBlau angehakt; Leertaste hakt an oder ab, Enter schreibt die Klammer neu, Esc verwirft.
    Farben := [dfRot, dfBlau];
    // dpcc S09 Elementtyp und Index: in „[…]“ hinter „Farbe in “ und in „Zaehler[“ → Werte von TDpccFarbe zuerst.
    if Farbe in [dfRot, dfGelb] then
      Farben := Farben + [Farbe];
    Zaehler[dfRot] := Anzahl;
    Zaehler[dfGruen] := 0;
    Zaehler[dfBlau] := 0;
    Zaehler[dfGelb] := Ord(dfGelb in Farben);
    // dpcc S10 Laufvariable und Operator: hinter „to “ bzw. hinter dem letzten „+ “ löschen → Integer zuerst.
    for I := 0 to cMax do
      Zaehler[dfBlau] := Zaehler[dfBlau] + I;
    // dpcc S11 case: in die leere Zeile unter dem Zweig „dfRot“, Strg+Leertaste → „Fehlende Werte ergänzen (3)“
    //   ganz oben, darunter nur dfGruen, dfBlau, dfGelb. Für „Alle Werte einfügen“: in einer leeren Zeile
    //   „case Farbe of“ tippen, Enter, Strg+Leertaste.
    case Farbe of
      dfRot:
        Text := Text + 'rot';

    end;
    // dpcc S12 Ketten: „AKunde.Adresse.Ort“ löschen, Strg+Leertaste zweimal → Gruppe „Ketten zu string“ mit
    //   AKunde.Adresse.Ort (Marke „Kette“); „ort“ filtert über jedes Glied.
    Ort := AKunde.Adresse.Ort;

    // ------------------------------------------------------------------ Format und Parameterhilfe
    // dpcc S13 Format-Platzhalter: das „d“ hinter dem ersten „%“ löschen, Strg+Leertaste (Delphi 13 auch beim
    //   Tippen von „%“) → Platzhalter mit Beschreibung, %d zuerst (Anzahl ist Integer). Strg+Umschalt+Leertaste
    //   in „[…]“ → Zeile „Platzhalter 1 von 2 erwartet ganzzahlig“, Platzhalter und Argument gleich eingefärbt.
    Text := Text + Format('%d Kunden in %s', [Anzahl, Ort]);
    // dpcc S14 Parameterhilfe: Schreibmarke in die Klammer, Strg+Umschalt+Leertaste.
    //   a) drei Überladungen, aktiver Parameter fett, Text aus der XMLDoc, „optional, Standard 0“;
    //      Strg+Alt+↑/↓ wechselt die Überladung. „, 3, 4“ anhängen → „Keine Überladung mit 4 Parametern.“
    Anzahl := Summe(Anzahl, 2);
    //   b) verschachtelt: Pfadzeile „Format › Summe“
    Text := Text + Format('%d', [Summe(Anzahl)]);
    //   c) Prozedurtyp und reference to: Signatur von TDpccMeldung bzw. TDpccRechner
    AMeldung(Text);
    Anzahl := ARechner(Anzahl);
    //   d) geerbte Überladungen: Speichern(AKopien) und die beiden Speichern von TDpccKunde
    Premium.Speichern(1);
    //   e) Typargument vor der Klammer: nur die generische Routine, T = Integer eingesetzt
    Anzahl := TDpccWerkzeug.Groesser<Integer>(Anzahl, cMax);
    //   f) Index-Property: hinter „Liste.Strings[“ bzw. „Liste[“ der Indexparameter
    Text := Text + Liste.Strings[0] + Liste[0];
    // dpcc S15 Argumente vorbelegen (Einstellung an): die Zeile löschen, „Uebert“ tippen, übernehmen →
    //   „Uebertrage(AKunde, AZiel)“: AKunde vorbelegt, AKopien (Vorgabewert) fehlt; Tab springt weiter.
    Uebertrage(AKunde, Ort);
    // dpcc S16 Übernehmen: „IntToStr“ löschen, „inttostr“ tippen und übernehmen → Schreibweise IntToStr, Klammern
    //   samt Parameterhilfe; ein „)“ direkt vor der ergänzten Klammer überspringt sie. „Liste.Cle“ → Clear ohne
    //   Klammern; „(“, „;“ und „.“ übernehmen einen eindeutigen Eintrag.
    Text := Text + IntToStr(Anzahl);

    // ------------------------------------------------------------------ Leere Zeilen zum Tippen
    // dpcc S17 Schlüsselwort-Vorwahl: in der leeren Zeile darunter tippen, danach wieder löschen:
    //   „for var S i“ → in · „case Farbe o“ → of · „if Anzahl = 1 t“ → then · „if Fertig an“ → and ·
    //   „if Fertig then b“ → begin · „if n“ → not · „tr“ → try vor Trim

    // dpcc S18 Postfix-Vorlagen: in der leeren Zeile darunter tippen und übernehmen:
    //   „Liste.tr“ → tryf · „Premium.ifa“, „Premium.nil“ · „Fertig.if“, „Fertig.not“ · „Text.fmt“ ·
    //   „Liste.free“ → FreeAndNil · „TStringList.Create.try“ · „Ort.var“ · „Liste.for“ (Platzhalter mit Tab)

    // dpcc S19 Code-Vorlagen der IDE: in der leeren Zeile „forb“ tippen → Eintrag der Art „template“ mit
    //   Beschreibung; Enter setzt die Vorlage über die IDE ein. „for“ zeigt Schlüsselwort und Vorlage.

    // dpcc S20 „+ Unit“: in der leeren Zeile „TStopw“ tippen, Strg+Leertaste → TStopwatch „+ System.Diagnostics“;
    //   Enter setzt den Namen und trägt die Unit ins uses ein (ein Rückgängig-Schritt). Ebenso „TPa“ → TPath
    //   „+ System.IOUtils“, „fsBo“ → fsBold „+ Vcl.Graphics“, „TDpccVer“ → TDpccVerborgen „+ uDpccRoutinen“.

    // dpcc S21 Ausschlussliste: nach „System.Diagnostics; *.TDpccVerborgen“ im Feld „Nie vorschlagen …“ fehlen
    //   TStopwatch und TDpccVerborgen in der Liste von S20; TPath bleibt.

    // dpcc S22 Meintest du: in der leeren Zeile „Lenght“ tippen, Strg+Leertaste → Length unter „Meintest du“.

    // dpcc S23 Anweisung vervollständigen: in der leeren Zeile tippen, dann Alt+Eingabe:
    //   „AMeldung(Format('%d', [Summe(1“ · „Text := Ort“ · „if Anzahl > 0“ · „while Fertig“ · „case Farbe“ ·
    //   „try“ · „repeat“

    // dpcc S31 Units als Einstieg: in der leeren Zeile „SysU“ tippen, Strg+Leertaste → System.SysUtils als ein
    //   Eintrag; „System.“ → die Units SysUtils, Classes … und die Symbole der Unit System.

    // dpcc S32 Hinweise der Liste: in „'Vorführung'“ unten Strg+Leertaste → leer, Fußzeile „Strg+Leertaste erneut
    //   für die Liste der IDE“ (Delphi 12). In der leeren Zeile „if (“ tippen und in der Zeile darunter
    //   Strg+Leertaste → Leiste „Ergebnisse möglicherweise unvollständig · Syntaxfehler in Zeile n“.

    // dpcc S24 Hover (Maus 500 ms auf dem Namen): cMax → Wert 20 · cGruss → 'Hallo, Welt' · Verbinde → Kopf
    //   in einer Zeile, Kommentar als Doku · Summe → XMLDoc · Gruss, Haelfte, Zeile → abgeleiteter Typ
    //   (string, Extended, string) · Premium.Anzeige → <inheritdoc/> aufgelöst.
    var Gruss := cGruss + IntToStr(cMax);
    var Haelfte := Anzahl / 2;
    Text := Text + Verbinde(', ', [Gruss, FloatToStr(Haelfte), Premium.Anzeige]);
    for var Zeile in Liste do
      AMeldung(Zeile);
    // dpcc S25 Direktiven: „DPCC_VORFUEHRUNG“ hinter „{$IFDEF “ löschen, Strg+Leertaste → bedingte Symbole;
    //   in einer neuen Zeile „{$“ → Compilerdirektiven.
    {$IFDEF DPCC_VORFUEHRUNG}
    AMeldung('Vorführung');
    {$ENDIF}
    Anzahl := Anzahl + Zaehler[dfRot] + Zaehler[dfGruen] + Zaehler[dfBlau] + Zaehler[dfGelb];
    AMeldung(Text + IntToStr(Anzahl));
  finally
    Premium.Free;
    Woerter.Free;
    Liste.Free;
  end;
end;

end.
