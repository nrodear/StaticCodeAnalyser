unit uDpccKlassen;

// dpcc-Vorführung, Teil „Klassen und Deklarationen“. Anleitung: DPCC.md, Abschnitt K.
// Jede Vorführstelle trägt eine Marke „dpcc Knn“ (mit Strg+F suchen). Dort steht, was man löscht und neu
// tippt bzw. was man in eine leere Zeile tippt. Der Code übersetzt; zum Zurücksetzen „git checkout“.

interface

// dpcc K14 uses: hinter „System.Classes“ „, System.Ma“ tippen, Strg+Leertaste → System.Math mit dem Hinweis,
//   dass die Unit im implementation-Teil steht; „, uDpccSp“ → uDpccSprache mit „Zirkelbezug“.
uses
  System.SysUtils, System.Classes;

type
  /// <summary>Farbe, mit der ein Kunde in Listen erscheint.</summary>
  TDpccFarbe = (dfRot, dfGruen, dfBlau, dfGelb);
  /// <summary>Menge von Farben.</summary>
  TDpccFarben = set of TDpccFarbe;

  /// <summary>Ein Kunde besteht die Prüfung nicht.</summary>
  EDpccPruefFehler = class(Exception);
  /// <summary>Ein Kunde ist nicht vorhanden.</summary>
  EDpccNichtGefunden = class(Exception);

  /// <summary>Markiert eine Eigenschaft für den Export.</summary>
  TDpccExportAttribute = class(TCustomAttribute)
  strict private
    FSpalte: string;
  public
    constructor Create(const ASpalte: string);
    property Spalte: string read FSpalte;
  end;

  /// <summary>Markiert ein Pflichtfeld.</summary>
  TDpccPflichtAttribute = class(TCustomAttribute);

  /// <summary>Anschrift eines Kunden.</summary>
  TDpccAdresse = class
  strict private
    FOrt: string;
    FPlz: string;
    FStrasse: string;
  public
    property Ort: string read FOrt write FOrt;
    property Plz: string read FPlz write FPlz;
    property Strasse: string read FStrasse write FStrasse;
  end;

  /// <summary>Ein Kunde mit Anschrift, Farbe und Umsatz.</summary>
  /// <remarks>Grundlage der meisten Vorführstellen.</remarks>
  TDpccKunde = class
  strict private
    FName: string;
    FNummer: Integer;
    FAdresse: TDpccAdresse;
    FAktiv: Boolean;
    FFarbe: TDpccFarbe;
    FUmsatz: Currency;
  protected
    /// <summary>Text für Listen: Nummer und Name.</summary>
    function GetAnzeige: string; virtual;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Prüft den Kunden.</summary>
    /// <exception cref="EDpccPruefFehler">wenn der Name leer ist</exception>
    procedure Pruefen;
    /// <summary>Speichert den Kunden in eine Datei.</summary>
    /// <param name="AZiel">Name der Zieldatei</param>
    procedure Speichern(const AZiel: string); overload;
    /// <summary>Speichert den Kunden in einen Strom.</summary>
    /// <param name="AStrom">Zielstrom</param>
    /// <param name="AMitAdresse">auch die Anschrift schreiben</param>
    procedure Speichern(AStrom: TStream; AMitAdresse: Boolean = True); overload;
    // dpcc K08 Attribute: in einer neuen Zeile über „[TDpccPflicht]“ „[“ tippen, Strg+Leertaste →
    //   Attributklassen ohne die Endung „Attribute“ (TDpccExport, TDpccPflicht …).
    [TDpccPflicht]
    [TDpccExport('KUNDE_NAME')]
    property Name: string read FName write FName;
    property Nummer: Integer read FNummer write FNummer;
    property Adresse: TDpccAdresse read FAdresse;
    property Aktiv: Boolean read FAktiv write FAktiv;
    property Farbe: TDpccFarbe read FFarbe write FFarbe;
    property Umsatz: Currency read FUmsatz write FUmsatz;
    property Anzeige: string read GetAnzeige;
  end;

  /// <summary>Kunde mit Rabatt.</summary>
  TDpccPremiumKunde = class(TDpccKunde)
  strict private
    FRabatt: Double;
  protected
    /// <inheritdoc/>
    function GetAnzeige: string; override;
  public
    /// <summary>Speichert mehrere Kopien.</summary>
    /// <param name="AKopien">Zahl der Kopien</param>
    procedure Speichern(AKopien: Integer); overload;
    property Rabatt: Double read FRabatt write FRabatt;
  end;

  /// <summary>Kontaktdaten; Vorführung der property-Zugriffe.</summary>
  TDpccKontakt = class
  strict private
    FTelefon: string;
    FMail: string;
    function GetMail: string;
    procedure SetMail(const AValue: string);
  public
    // dpcc K03a property read: in der nächsten Zeile alles hinter „read “ löschen, Strg+Leertaste → FTelefon
    //   vorn und vorgewählt; hinter „write “ ebenso.
    property Telefon: string read FTelefon write FTelefon;
    // dpcc K03b Zugriffsmethoden: hinter „read “ löschen → GetMail vorn; hinter „write “ → SetMail vorn.
    property Mail: string read GetMail write SetMail;
    // dpcc K03c anlegen: in der leeren Zeile „property Fax: string read “ tippen, Strg+Leertaste → nichts passt,
    //   „Feld FFax anlegen“ und „GetFax anlegen“ stehen vorn, das erste vorgewählt.

  end;

  /// <summary>Kunden als Komponente.</summary>
  TDpccKundenListe = class(TComponent)
  strict private
    FAnzahl: Integer;
    // dpcc K14 + Unit nach oben: in der leeren Zeile „FKunden: TObjectL“ tippen, Strg+Leertaste → TObjectList<T>
    //   „+ System.Generics.Collections“; Enter holt die Unit aus dem uses des implementation-Teils herauf.

    // dpcc K13 Namensvorschläge: in der leeren Zeile „: TDpccAdresse;“ tippen, Schreibmarke vor den
    //   Doppelpunkt, Strg+Leertaste → FAdresse, FDpccAdresse … (Namen aus dem Typ, Präfix F wie im Projekt).

  protected
    procedure Loaded; override;
    // dpcc K01 Überschreiben: in der leeren Zeile „procedure “ tippen → überschreibbare Methoden der Vorfahren
    //   (Notification, SetName …); „destructor “ → Destroy, Rumpf mit inherited; „constructor “ → hier keiner
    //   mehr, Create(AOwner) ist schon überschrieben (nach Löschen der Zeile unten erscheint er).

  public
    constructor Create(AOwner: TComponent); override;
    property Anzahl: Integer read FAnzahl;
  end;

  /// <summary>Gibt Kunden aus.</summary>
  IDpccDrucker = interface
    ['{6F1C2B9A-3D4E-4F5A-8B7C-1D2E3F4A5B6C}']
    /// <summary>Druckt einen Kunden.</summary>
    procedure Drucke(AKunde: TDpccKunde);
    /// <summary>Zahl der gedruckten Seiten.</summary>
    function Seiten: Integer;
  end;

  // dpcc K04 Interface implementieren: den Kopf zu „class(TInterfacedObject, IDpccDrucker)“ erweitern, dann in
  //   die leere Zeile unter „public“ und Strg+Leertaste → fehlende Methoden mit Kontrollkästchen, alle angehakt;
  //   Enter legt Deklarationen und Rümpfe an. Mit angefangenem Wort: Hinweis „2 Methoden von IDpccDrucker fehlen“.
  TDpccDrucker = class(TInterfacedObject)
  public

  end;

  /// <summary>Basis aller Einträge eines Speichers.</summary>
  TDpccEintrag = class
  end;

  /// <summary>Eintrag für einen Kunden.</summary>
  TDpccKundenEintrag = class(TDpccEintrag)
  end;

  /// <summary>Speicher für Einträge; T muss von TDpccEintrag erben.</summary>
  TDpccSpeicher<T: TDpccEintrag, constructor> = class
  public
    /// <summary>Legt einen neuen Eintrag an.</summary>
    function Neu: T;
  end;

  /// <summary>Hilfsroutinen mit Typparametern.</summary>
  TDpccWerkzeug = class
  public
    /// <summary>Liefert den größeren von zwei Werten.</summary>
    /// <typeparam name="T">Typ der Werte</typeparam>
    class function Groesser<T>(const A, B: T): T; static;
  end;

  /// <summary>Punkt mit Farbe.</summary>
  TDpccPunkt = record
    X: Integer;
    Y: Integer;
    Farbe: TDpccFarbe;
    Sichtbar: Boolean;
  end;

  /// <summary>Wert mit variantem Teil.</summary>
  TDpccWert = record
    Name: string;
    case Art: Integer of
      0: (Zahl: Integer);
      1: (Betrag: Double);
  end;

const
  // dpcc K07a Record-Konstante: den Text in der Klammer hinter „X: 0; “ löschen, Strg+Leertaste → nur die
  //   fehlenden Felder Y, Farbe, Sichtbar in der Reihenfolge der Deklaration.
  // dpcc K07b Wert eines Felds: hinter „Farbe: “ löschen → Werte von TDpccFarbe zuerst; hinter „Sichtbar: “
  //   → False und True.
  cUrsprung: TDpccPunkt = (X: 0; Y: 0; Farbe: dfRot; Sichtbar: True);

// dpcc K10 Parameter abgleichen: Schreibmarke in eine der „///“-Zeilen darunter, Strg+Leertaste →
//   „Parameter abgleichen“ (AKundeNr gibt es nicht, AKunde und ABis fehlen).
/// <summary>Zählt die Aufträge eines Kunden.</summary>
/// <param name="AKundeNr">Nummer des Kunden</param>
function ZaehleAuftraege(AKunde: TDpccKunde; ABis: TDateTime): Integer;

// dpcc K09 XMLDoc: in der leeren „///“-Zeile darunter „<“ tippen → Tags, vorn fertige Einträge
//   „param name="AKunde"“ usw.; „</“ → das offene Tag; in name="…" die Parameter; in cref="…" die Namen.
///
procedure Uebertrage(AKunde: TDpccKunde; const AZiel: string; AKopien: Integer = 1);

/// <summary>Ruft AAktion für jeden Kunden auf.</summary>
/// <param name="AKunden">die Kunden</param>
/// <param name="AAktion">was mit jedem Kunden geschieht</param>
procedure FuerAlle(const AKunden: array of TDpccKunde; const AAktion: TProc<TDpccKunde>);

/// <summary>Stellen für Generics, Records, Exceptions und anonyme Methoden.</summary>
procedure KlassenVorfuehrung;

implementation

uses
  System.Generics.Collections, System.Generics.Defaults, System.Math;

{ TDpccExportAttribute }

constructor TDpccExportAttribute.Create(const ASpalte: string);
begin
  inherited Create;
  FSpalte := ASpalte;
end;

{ TDpccKunde }

constructor TDpccKunde.Create;
begin
  inherited Create;
  FAdresse := TDpccAdresse.Create;
  FFarbe := dfRot;
end;

destructor TDpccKunde.Destroy;
begin
  FAdresse.Free;
  // dpcc K02a Strg+Klick auf „inherited“ (Delphi 13, dpcc als Anbieter) → TObject.Destroy im Vorfahren.
  inherited;
end;

function TDpccKunde.GetAnzeige: string;
begin
  Result := Format('%d %s', [FNummer, FName]);
end;

procedure TDpccKunde.Pruefen;
begin
  // dpcc K11a raise: alles hinter „raise “ löschen, Strg+Leertaste → Exception-Klassen (EDpccPruefFehler,
  //   EDpccNichtGefunden, Exception …).
  if FName = '' then
    raise EDpccPruefFehler.CreateFmt('Kunde %d ohne Namen', [FNummer]);
end;

procedure TDpccKunde.Speichern(const AZiel: string);
var
  Strom: TFileStream;
begin
  Strom := TFileStream.Create(AZiel, fmCreate);
  try
    Speichern(Strom);
  finally
    Strom.Free;
  end;
end;

procedure TDpccKunde.Speichern(AStrom: TStream; AMitAdresse: Boolean);
var
  Zeile: TBytes;
begin
  Zeile := TEncoding.UTF8.GetBytes(FName + sLineBreak);
  AStrom.WriteBuffer(Zeile, Length(Zeile));
  if AMitAdresse then
  begin
    Zeile := TEncoding.UTF8.GetBytes(FAdresse.Ort + sLineBreak);
    AStrom.WriteBuffer(Zeile, Length(Zeile));
  end;
end;

// dpcc K05 Methodenkopf: in der leeren Zeile „procedure TDpccKunde.“ tippen → Pruefen, Speichern …; noch nicht
//   implementierte zuerst (dafür vorher in der Klasse etwa „procedure Sperren;“ ergänzen). Übernommen wird der
//   ganze Kopf wie in der Deklaration.


{ TDpccPremiumKunde }

function TDpccPremiumKunde.GetAnzeige: string;
begin
  // dpcc K02b inherited: „inherited GetAnzeige“ löschen, „inherited “ tippen → GetAnzeige zuerst.
  Result := inherited GetAnzeige + Format(' (%.0f %%)', [FRabatt]);
end;

procedure TDpccPremiumKunde.Speichern(AKopien: Integer);
var
  I: Integer;
begin
  for I := 1 to AKopien do
    Speichern(Format('kunde_%d.txt', [I]));
end;

{ TDpccKontakt }

function TDpccKontakt.GetMail: string;
begin
  Result := LowerCase(FMail);
end;

procedure TDpccKontakt.SetMail(const AValue: string);
begin
  FMail := Trim(AValue);
end;

{ TDpccKundenListe }

constructor TDpccKundenListe.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAnzahl := 0;
end;

procedure TDpccKundenListe.Loaded;
begin
  inherited;
  Inc(FAnzahl);
end;

{ TDpccSpeicher<T> }

function TDpccSpeicher<T>.Neu: T;
begin
  Result := T.Create;
end;

{ TDpccWerkzeug }

class function TDpccWerkzeug.Groesser<T>(const A, B: T): T;
begin
  if TComparer<T>.Default.Compare(A, B) >= 0 then
    Result := A
  else
    Result := B;
end;

function ZaehleAuftraege(AKunde: TDpccKunde; ABis: TDateTime): Integer;
var
  Werte: TList<Integer>;
begin
  Werte := TList<Integer>.Create;
  try
    Werte.Add(AKunde.Nummer);
    Werte.Add(Trunc(ABis));
    Result := Max(Werte.Count, 0);
  finally
    Werte.Free;
  end;
end;

procedure Uebertrage(AKunde: TDpccKunde; const AZiel: string; AKopien: Integer);
var
  I: Integer;
begin
  for I := 1 to AKopien do
    AKunde.Speichern(AZiel);
end;

procedure FuerAlle(const AKunden: array of TDpccKunde; const AAktion: TProc<TDpccKunde>);
var
  Kunde: TDpccKunde;
begin
  for Kunde in AKunden do
    AAktion(Kunde);
end;

procedure KlassenVorfuehrung;
var
  Kunde: TDpccKunde;
  // dpcc K06 Generics: „TDpccKundenEintrag“ in der Zeile darunter löschen (die spitzen Klammern bleiben),
  //   Strg+Leertaste → nur Typen, die die Constraints erfüllen (TDpccEintrag, TDpccKundenEintrag).
  Speicher: TDpccSpeicher<TDpccKundenEintrag>;
  Eintrag: TDpccKundenEintrag;
  Punkt: TDpccPunkt;
  Wert: TDpccWert;
begin
  Punkt := cUrsprung;
  Wert.Name := 'Probe';
  Wert.Art := 0;
  // dpcc K07c Zweige: „Zahl“ hinter „Wert.“ löschen, Strg+Leertaste → Zahl mit „Zweig 0“, Betrag mit „Zweig 1“.
  Wert.Zahl := Punkt.X;
  Kunde := TDpccKunde.Create;
  Speicher := TDpccSpeicher<TDpccKundenEintrag>.Create;
  try
    Kunde.Nummer := Wert.Zahl;
    Eintrag := Speicher.Neu;
    Eintrag.Free;
    try
      Kunde.Pruefen;
    except
      // dpcc K11b on E: „EDpccPruefFehler“ löschen, Strg+Leertaste → EDpccPruefFehler zuerst (laut XMLDoc von
      //   Pruefen löst der try-Block sie aus), dann die übrigen Exception-Klassen.
      on E: EDpccPruefFehler do
        Kunde.Name := E.Message;
    end;
    // dpcc K12 Anonyme Methode: alles ab „procedure(AKunde“ bis vor „);“ löschen, Strg+Leertaste → Gerüst einer
    //   anonymen Methode mit passender Signatur ganz oben; Tab springt zwischen den Platzhaltern.
    FuerAlle([Kunde],
      procedure(AKunde: TDpccKunde)
      begin
        AKunde.Aktiv := True;
      end);
  finally
    Speicher.Free;
    Kunde.Free;
  end;
end;

end.
