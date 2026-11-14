unit uFuzzyComboSearch;

// Macht eine TComboBox tippbar und filtert ihre Liste per Fuzzy-Suche.
//
// WARUM: die Severity-/Filter-Combo traegt nicht drei Eintraege, sondern
// rund 200 - 'All', die drei Sammel-Eintraege und dazu JEDE Regel als
// 'SCAxxx  KindName', gruppiert durch Sektions-Trenner. Darin zu scrollen
// ist die falsche Bedienung; wer 'sqlinj' tippt, will SCA003 sehen.
//
// ANSATZ: der Helfer haengt sich an eine bestehende Combo, uebernimmt
// deren Ereignisse und legt einen Schnappschuss ihrer Eintraege an
// (Text UND Objects-Tag). Beim Tippen wird die sichtbare Liste auf die
// Treffer reduziert, bei der Auswahl die volle Liste wiederhergestellt.
//
// DIE HOSTS BLEIBEN UNVERAENDERT: beide lesen ihre Auswahl ueber
// Items.Objects[ItemIndex], nicht ueber den Index. Weil AddObject den Tag
// mitfuehrt, stimmt er auch in der gefilterten Liste. Der OnChange des
// Hosts wird NUR bei einer echten Auswahl gerufen, nie beim Tippen -
// sonst wuerde jede Taste einen Filterlauf ueber alle Befunde ausloesen.
//
// Ohne Eingabe verhaelt sich die Combo exakt wie vorher.

interface

uses
  System.Classes, System.SysUtils, System.Generics.Collections,
  System.Generics.Defaults,          // TComparer fuer die Treffer-Sortierung
  Vcl.StdCtrls, Vcl.Controls, Vcl.ExtCtrls,
  Winapi.Windows, Winapi.Messages;

type
  // Ein Eintrag des Schnappschusses.
  TFuzzyComboEntry = record
    Display : string;
    Tag     : NativeInt;
  end;

  // Wer einen Commit ausloest, entscheidet ueber das eindeutige
  // Tipp-Ziel: nur explizite Uebernahme-Gesten (Enter, Fokusverlust -
  // cgAccept) duerfen es committen. Ein Zuklappen (cgCloseUp) kommt
  // auch von Escape und je nach Windows-Fassung vom programmatischen
  // Listen-Umbau - dort wuerde der Einzeltreffer-Commit einen ABBRUCH
  // in eine Auswahl verwandeln (Chargen-Review 06.09.).
  TCommitGesture = (cgCloseUp, cgAccept);

  // noinspection LargeClass, GodClass
  // Ein Bauteil, eine Verantwortung: die Klasse kapselt den kompletten
  // Ereignis-Vertrag einer tippbaren Combo (Schnappschuss, Entprellung,
  // Commit-Gate) - eine Aufspaltung wuerde nur privaten Zustand ueber
  // Units verteilen. Die Laenge kommt aus den Begruendungs-Kommentaren
  // der Windows-Eigenheiten, nicht aus Logik-Masse. GodClass seit dem
  // Event-Review 06.09. (Notification/Trenner-Sprung/Einzeltreffer
  // hoben die Methodenzahl knapp ueber die 20) - gleiche Begruendung:
  // alles Glieder EINES Ereignis-Vertrags.
  TFuzzyComboSearch = class(TComponent)
  private
    FCombo      : TComboBox;
    FAll        : TList<TFuzzyComboEntry>;
    FHostChange : TNotifyEvent;
    FHostSelect : TNotifyEvent;
    FHostKeyUp  : TKeyEvent;
    FHostKeyDown: TKeyEvent;
    // E4-Aufloesung (D6, 2026-09-19): True zwischen Escape-KeyDOWN und
    // dem dadurch ausgeloesten CBN_CLOSEUP. Der Blaetter-Fall (Liste
    // offen, cursel per Pfeil verschoben, dann Escape) haengt sonst an
    // der Windows-Fassung: stellt sie die cursel beim Escape-Zuklappen
    // nicht zurueck, wuerde der CLOSEUP-Commit den ABBRUCH in eine
    // Auswahl verwandeln. Das Flag macht Escape deterministisch zur
    // Nicht-Geste - unabhaengig vom Revert-Verhalten. cgCloseUp
    // generell zu entschaerfen ging nicht: der MAUS-Klick-Commit
    // laeuft ueber dieselbe Notification (Live-Vorrang-Kommentar).
    FEscapeCloseUp : Boolean;
    FHostCloseUp: TNotifyEvent;
    FHostExit   : TNotifyEvent;
    // Auswahl, die beim Blaettern entsteht, aber noch NICHT an den Host
    // gemeldet ist. Committed wird erst beim Zuklappen - siehe ComboSelect.
    FPendingTag : NativeInt;
    FHasPending : Boolean;
    // Zuletzt an den Host gemeldeter Tag. Verhindert, dass ein Zuklappen
    // ohne echte Aenderung einen Filterlauf ausloest.
    FCommitted  : NativeInt;
    FUpdating   : Boolean;   // Reentranz-Sperre waehrend wir Items umbauen
    FIsFiltering: Boolean;   // True solange eine Eingabe die Liste reduziert
    FLastQuery  : string;
    FPending    : string;    // zuletzt getippte, noch nicht angewandte Eingabe
    FTimer      : TTimer;    // Entprellung - siehe TimerTick
    procedure TimerTick(Sender: TObject);
    function  IsListDropped: Boolean;
    procedure SetListDropped(AOpen: Boolean);
    procedure ComboChange(Sender: TObject);
    procedure ComboSelect(Sender: TObject);
    procedure ComboCloseUp(Sender: TObject);
    procedure ComboKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure ComboExit(Sender: TObject);
    procedure CommitSelection(AGesture: TCommitGesture);
    procedure ComboKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ApplyQuery(const AQuery: string);
    procedure FillFromSnapshot;
    procedure RestoreAll;
    procedure RestoreAllAndSelect(ATag: NativeInt);
    function  SelectedTag(var ATag: NativeInt): Boolean;
    function  NextRealTagAfter(AIndex: Integer): NativeInt;
    function  SingleVisibleTarget(var ATag: NativeInt): Boolean;
    function  ResolveSeparatorJump(var ATag: NativeInt): Boolean;
  protected
    // Loest FCombo, wenn die Combo VOR dem Helfer stirbt. Ohne das traf
    // die Handler-Restauration in Destroy freigegebenen Speicher: im
    // VCL-Teardown zerstoert TWinControl.Destroy seine Kind-CONTROLS
    // (die Combo) BEVOR DestroyComponents die besessenen Komponenten
    // (diesen Helfer) erreicht - die Reihenfolge ist also der NORMALFALL,
    // nicht die Ausnahme (Event-Review 06.09.2026).
    procedure Notification(AComponent: TComponent;
      Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // Haengt sich an ACombo. Die Combo wird dabei auf csDropDown
    // umgestellt - csDropDownList laesst keine Eingabe zu.
    procedure Attach(ACombo: TComboBox);
    // Nach jedem Umbau der Items durch den Host aufrufen (z.B. nach
    // RebuildFilterCombos). Ohne das filtert der Helfer gegen einen
    // veralteten Schnappschuss. Uebernimmt ausserdem die aktuelle
    // Auswahl als Commit-Stand - das Tag-Gate in CommitSelection misst
    // sonst gegen die Auswahl von VOR dem Umbau und verschluckt deren
    // erste Wieder-Auswahl.
    procedure Resync;
    // Nach jedem PROGRAMMATISCHEN ItemIndex-Setzen durch den Host rufen
    // (Kachel-Klicks): uebernimmt die angezeigte Auswahl als Commit-Stand,
    // ohne den Schnappschuss anzufassen. Sonst misst das Tag-Gate in
    // CommitSelection gegen einen Stand, den der Host laengst ueberholt
    // hat, und verschluckt die naechste Wieder-Auswahl (Review
    // 2026-08-12, Kachel-Pfad). Resync waere hier FALSCH: steht gerade
    // eine getippte Fuzzy-Reduktion offen, wuerde die REDUZIERTE Liste
    // als Voll-Schnappschuss eingefroren - hier wird sie stattdessen
    // tag-treu zurueckgelegt.
    procedure NoteHostSelection;
    // Entprellung ueberspringen und sofort filtern. Fuer Tests - im
    // Betrieb macht das der Timer.
    procedure FilterNow;
    // True wenn gerade eine Eingabe die Liste reduziert - der Host kann
    // damit einen Filterlauf unterdruecken, falls er OnChange selbst
    // abgreift.
    property IsFiltering: Boolean read FIsFiltering;
  end;

// Fuzzy-Treffer: alle Zeichen von APattern kommen in AText in dieser
// Reihenfolge vor (nicht notwendig zusammenhaengend), Gross-/Kleinschreibung
// egal. AScore ist hoeher fuer zusammenhaengende Treffer und fuer Treffer
// am Wortanfang - damit 'sql' bei 'SQLInjection' vor 'MssqlHelper' landet.
// Kleinschreibung je UTF-16-Zeichen, auch jenseits von ASCII (A-Umlaut
// gleich a-Umlaut), wie die Teilstring-Suche des Haupt-Grids
// (uFindingFilter).
function FuzzyMatch(const APattern, AText: string; var AScore: Integer): Boolean;

// Zeilen-Filter fuer ein Grid: AQuery wird an Leerraum in Begriffe zerlegt,
// JEDER Begriff muss in MINDESTENS EINER Zelle treffen (UND ueber Begriffe,
// ODER ueber Zellen). Ein Begriff trifft eine Zelle, wenn er dort als
// Teilstring steht ODER per FuzzyMatch mit ausreichender Guete - die
// Schwelle (FUZZY_ROW_MIN_PER_CHAR je Zeichen) haelt verstreute
// Zufallstreffer in langen Meldetexten draussen: ohne sie traefe 'abc'
// jede Zeile, deren Meldung irgendwo a..b..c enthaelt. Leere Anfrage
// trifft alles.
function FuzzyMatchRow(const AQuery: string;
  const ACells: array of string): Boolean;

// Die Begriffe einer Suchanfrage, wie FuzzyMatchRow sie bildet: getrimmt,
// an Leerzeichen und Tab zerlegt, leere entfallen, klein geschrieben
// (dieselbe Faltung wie beim Vergleich). Fuer Filterlaeufe ueber viele
// Zeilen: die Anfrage EINMAL zerlegen, dann je Zeile FuzzyMatchTerms.
function FuzzySearchTerms(const AQuery: string): TArray<string>;

// FuzzyMatchRow mit vorab zerlegter Anfrage (FuzzySearchTerms): dieselbe
// Treffer-Regel, und der Vergleich selbst allokiert je Zeile nichts - das
// Haupt-Grid filtert damit bis zu 500.000 Funde je Lauf (Nico-Entscheid
// 2026-11-14: dieselbe Fuzzy-Suche wie das Datei-Fund-Panel). Ohne
// Begriffe True.
// APathCell: Index einer Zelle, die einen Dateipfad traegt (-1 = keine).
// Dort zaehlt der Teilstring im GANZEN Pfad (ein Ordnername filtert), der
// unscharfe Treffer aber nur im Dateinamen - wie ihn die Datei-Spalte zeigt.
// Ueber den ganzen Pfad traefe ein kurzer Begriff verstreut jeden Fund
// unter einem passenden Ordner ('fm' unter 'FooModule').
function FuzzyMatchTerms(const ATermsLow: TArray<string>;
  const ACells: array of string; APathCell: Integer = -1): Boolean;

implementation

uses
  // System.Character traegt TCharHelper - Char.ToLower in FoldLower fuer
  // Zeichen jenseits von ASCII. Der Detektor fuer ungenutzte uses zaehlt
  // Helper-Methoden nicht als Nutzung (derselbe Fehlalarm wie bei
  // uFindingFilter); ohne die Unit bricht der Bau mit E2018 ab.
  // noinspection UnusedUses
  System.Character,
  uLocalization;   // _() - die beiden Dropdown-Hinweise sprachen hart deutsch

const
  SCORE_CONSECUTIVE = 8;   // direkt an den vorigen Treffer angeschlossen
  SCORE_WORD_START  = 6;   // Zeichen beginnt ein Wort (Anfang, nach Trenner)
  SCORE_CAMEL       = 4;   // Grossbuchstabe mitten im Wort (CamelCase-Grenze)
  PENALTY_GAP       = 1;   // je uebersprungenem Zeichen
  SEPARATOR_TAG     = -1;  // Sektions-Trenner der Filterliste
  // Entprellung: erst wenn der Nutzer kurz innehaelt, wird gefiltert.
  // Ohne das wurde bei JEDEM Tastendruck die komplette Liste (rund 200
  // Eintraege = 200 Fenster-Nachrichten) neu aufgebaut - spuerbar traege.
  //
  // ZUR CURSOR-FRAGE, in zwei Stufen geklaert:
  //
  // (1) Dass der Zeiger beim Tippen VERSCHWINDET, ist kein Fehler: das
  //     ist Windows' "Zeiger beim Schreiben ausblenden"
  //     (SPI_SETMOUSEVANISH, per Default an). Die Funktion sitzt IM
  //     USER32-EDIT-Control - csDropDownList hat gar kein Edit-Kind,
  //     csDropDown erzeugt eines. Jedes Windows-Textfeld verhaelt sich
  //     so, auch die Pfad-Combo und das Such-Feld daneben. Nicht
  //     wegprogrammieren: ShowCursor(TRUE) im Key-Handler wuerde den
  //     thread-weiten Show-Count lecken.
  //
  // (2) Dass er bei MAUSBEWEGUNG nicht zurueckkam, war sehr wohl unsere
  //     Schuld - siehe die Begruendung in TimerTick. Windows stellt den
  //     Zeiger bei der naechsten Bewegung wieder her; ein offenes
  //     Dropdown, dem man die Eintraege darunter wegbaut, verschluckt
  //     genau das.
  DEBOUNCE_MS       = 160;
  // Mehr Treffer als das liest ohnehin niemand ab, und jeder weitere
  // kostet eine Fenster-Nachricht beim Aufbau. Wird gedeckelt, sagt die
  // letzte Zeile das ausdruecklich - stillschweigend abschneiden waere
  // schlimmer als langsam sein.
  MAX_HITS          = 50;

function IsWordBoundary(const AText: string; AIndex: Integer): Boolean;
var
  P : Char;
begin
  if AIndex <= 1 then
  begin
    Result := True;
    Exit;
  end;
  P := AText[AIndex - 1];
  Result := CharInSet(P, [' ', '-', '_', '.', ':', '/', '\', '(', ')', '[', ']']);
end;

function IsCamelStart(const AText: string; AIndex: Integer): Boolean;
begin
  Result := (AIndex > 1)
        and CharInSet(AText[AIndex], ['A'..'Z'])
        and CharInSet(AText[AIndex - 1], ['a'..'z', '0'..'9']);
end;

function PositionBonus(const AText: string; AIndex: Integer): Integer;
// Wie wertvoll ist ein Treffer an dieser Stelle? Wortanfaenge und
// CamelCase-Grenzen sind das, wonach ein Mensch sucht.
begin
  if IsWordBoundary(AText, AIndex) then
  begin
    Result := SCORE_WORD_START;
  end
  else if IsCamelStart(AText, AIndex) then
  begin
    Result := SCORE_CAMEL;
  end
  else
  begin
    Result := 0;
  end;
end;

function FoldLower(const AChar: Char): Char; inline;
// Kleinschreibung EINES UTF-16-Zeichens, ohne Kopie eines Strings: ASCII
// direkt, alles andere ueber Char.ToLower (Umlaute, Akzente). Dasselbe
// Mapping wie LowerCharBmp in uFindingFilter, auf dem die Teilstring-Suche
// des Haupt-Grids steht. Bis 2026-11-14 faltete der Fuzzy-Matcher mit
// LowerCase nur A..Z - ein kleines u-Umlaut traf das grosse nicht.
// ASCII-Grenze als Ord-Vergleich, NIE als "AChar < #128": unter
// $HIGHCHARUNICODE OFF (Vorgabe) ist #128 (ebenso #$80..#$FF) ein AnsiChar,
// den der Compiler ueber cp1252 nach U+20AC wandelt - dann blieben alle
// Zeichen unter dem Euro-Zeichen ungefaltet (gemessen 2026-11-15).
begin
  if (AChar >= 'A') and (AChar <= 'Z') then
  begin
    Result := Char(Word(AChar) + 32);
  end
  else if Ord(AChar) < $80 then
  begin
    Result := AChar;
  end
  else
  begin
    Result := AChar.ToLower;
  end;
end;

function FoldLowerStr(const AText: string): string;
// FoldLower fuer einen ganzen String - fuer Muster und Anfragen, die EINMAL
// gefaltet werden. Die Texte, gegen die verglichen wird, faltet der
// Vergleich Zeichen fuer Zeichen.
var
  i : Integer;
begin
  SetLength(Result, Length(AText));
  for i := 1 to Length(AText) do
  begin
    Result[i] := FoldLower(AText[i]);
  end;
end;

function FuzzyScoreFolded(const APatternLow, AText: string; AStart: Integer;
  var AScore: Integer): Boolean;
// Der Kern von FuzzyMatch fuer ein schon gefaltetes Muster: AText wird
// nicht kopiert, verglichen wird je Zeichen ueber FoldLower. Treffer und
// Score wie FuzzyMatch (die Boni lesen den Originaltext - CamelCase braucht
// die Grossbuchstaben).
//
// AStart: erstes Zeichen, das zaehlt (1 = ganzer Text). Ab AStart rechnet
// der Score genau so, als stuende dort ein eigener String: der erste Treffer
// AM Start schliesst an (wie Position 1), vor dem ersten Treffer gibt es
// keinen Lueckenabzug, und der Wortanfang erkennt das Zeichen hinter dem
// Pfadtrenner. So ist "unscharf im Dateinamen eines Pfads" dasselbe wie
// unscharf in ExtractFileName - ohne die Kopie.
var
  PatPos, TxtPos, LastHit, PatLen : Integer;
begin
  AScore := 0;
  PatLen := Length(APatternLow);
  if PatLen = 0 then
  begin
    Result := True;
    Exit;
  end;
  if AStart > Length(AText) then
  begin
    Result := False;
    Exit;
  end;

  PatPos  := 1;
  LastHit := AStart - 1;
  for TxtPos := AStart to Length(AText) do
  begin
    if PatPos > PatLen then Break;
    if FoldLower(AText[TxtPos]) <> APatternLow[PatPos] then Continue;

    if LastHit = TxtPos - 1 then
    begin
      Inc(AScore, SCORE_CONSECUTIVE);
    end
    else if LastHit >= AStart then
    begin
      Dec(AScore, (TxtPos - LastHit - 1) * PENALTY_GAP);
    end;

    Inc(AScore, PositionBonus(AText, TxtPos));
    LastHit := TxtPos;
    Inc(PatPos);
  end;

  Result := PatPos > PatLen;
  if not Result then
  begin
    AScore := 0;
  end
  else if AScore < 0 then
  begin
    AScore := 0;
  end;
end;

function FuzzyMatch(const APattern, AText: string; var AScore: Integer): Boolean;
begin
  Result := FuzzyScoreFolded(FoldLowerStr(APattern), AText, 1, AScore);
end;

const
  // Mindest-Score je Begriffszeichen, ab dem ein reiner Fuzzy-Treffer
  // (kein Teilstring) eine Grid-Zeile durchlaesst. 4 = im Schnitt jedes
  // zweite Zeichen schliesst direkt an (SCORE_CONSECUTIVE = 8).
  FUZZY_ROW_MIN_PER_CHAR = 4;

function ContainsFolded(const ATermLow, ACell: string): Boolean;
// Steht ATermLow (gefaltet) als Teilstring in ACell? Ohne Kopie von ACell -
// dasselbe Ergebnis wie Pos(ATermLow, FoldLowerStr(ACell)) > 0.
var
  LenT, LenC : Integer;
  i, j       : Integer;
  First      : Char;
begin
  Result := False;
  LenT := Length(ATermLow);
  if LenT = 0 then Exit;
  LenC := Length(ACell);
  if LenC < LenT then Exit;
  First := ATermLow[1];
  for i := 1 to LenC - LenT + 1 do
  begin
    if FoldLower(ACell[i]) <> First then Continue;
    j := 2;
    while (j <= LenT) and (FoldLower(ACell[i + j - 1]) = ATermLow[j]) do
    begin
      Inc(j);
    end;
    if j > LenT then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

function FuzzyHitsCell(const ATermLow, ACell: string;
  AStart: Integer): Boolean;
// Ein Fuzzy-Treffer mit ausreichender Guete ab AStart (der Teilstring-Fall
// ist vorher geprueft).
var
  Score : Integer;
begin
  Score := 0;
  Result := FuzzyScoreFolded(ATermLow, ACell, AStart, Score)
        and (Score >= FUZZY_ROW_MIN_PER_CHAR * Length(ATermLow));
end;

function FileNameStart(const APath: string): Integer;
// Erstes Zeichen des Dateinamens in APath - dieselben Trenner wie
// ExtractFileName (PathDelim, DriveDelim), also das, was die Datei-Spalte
// zeigt. Ohne Trenner 1.
begin
  Result := LastDelimiter(PathDelim + DriveDelim, APath) + 1;
end;

function TermHitsAnyCell(const ATermLow: string;
  const ACells: array of string; APathCell: Integer): Boolean;
// ODER ueber die Zellen. Erst der billige Teilstring-Test in ALLEN Zellen,
// dann die Fuzzy-Laeufe: die Antwort ist dieselbe wie je Zelle "Teilstring
// oder Fuzzy" (bis 2026-11-14 so geprueft), ein Teilstring-Treffer in einer
// spaeteren Zelle erspart nur die Fuzzy-Laeufe davor. Die Pfad-Zelle
// (APathCell) prueft unscharf nur ihren Dateinamen.
var
  i     : Integer;
  Start : Integer;
begin
  Result := True;
  for i := Low(ACells) to High(ACells) do
  begin
    if ContainsFolded(ATermLow, ACells[i]) then Exit;
  end;
  for i := Low(ACells) to High(ACells) do
  begin
    Start := 1;
    if i = APathCell then
    begin
      Start := FileNameStart(ACells[i]);
    end;
    if FuzzyHitsCell(ATermLow, ACells[i], Start) then Exit;
  end;
  Result := False;
end;

function FuzzySearchTerms(const AQuery: string): TArray<string>;
begin
  Result := FoldLowerStr(Trim(AQuery)).Split([' ', #9],
    TStringSplitOptions.ExcludeEmpty);
end;

function FuzzyMatchTerms(const ATermsLow: TArray<string>;
  const ACells: array of string; APathCell: Integer): Boolean;
var
  i : Integer;
begin
  Result := True;
  for i := 0 to High(ATermsLow) do
  begin
    if not TermHitsAnyCell(ATermsLow[i], ACells, APathCell) then
    begin
      Result := False;
      Exit;
    end;
  end;
end;

function FuzzyMatchRow(const AQuery: string;
  const ACells: array of string): Boolean;
begin
  Result := FuzzyMatchTerms(FuzzySearchTerms(AQuery), ACells);
end;

{ TFuzzyComboSearch }

constructor TFuzzyComboSearch.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAll := TList<TFuzzyComboEntry>.Create;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled  := False;
  FTimer.Interval := DEBOUNCE_MS;
  FTimer.OnTimer  := TimerTick;
end;

procedure TFuzzyComboSearch.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FCombo) then
  begin
    FCombo := nil;
  end;
end;

destructor TFuzzyComboSearch.Destroy;
begin
  // Ereignisse zurueckgeben, falls die Combo uns ueberlebt (der Host
  // besitzt sie, nicht wir). Stirbt sie ZUERST - der Normalfall im
  // Form-Teardown - hat Notification FCombo bereits auf nil gesetzt.
  if Assigned(FTimer) then
  begin
    FTimer.Enabled := False;
  end;
  if Assigned(FCombo) then
  begin
    FCombo.OnChange  := FHostChange;
    FCombo.OnSelect  := FHostSelect;
    FCombo.OnCloseUp := FHostCloseUp;
    FCombo.OnExit    := FHostExit;
    FCombo.OnKeyUp   := FHostKeyUp;
    FCombo.OnKeyDown := FHostKeyDown;
  end;
  FAll.Free;
  inherited;
end;

procedure TFuzzyComboSearch.Attach(ACombo: TComboBox);
begin
  if not Assigned(ACombo) then Exit;
  FCombo := ACombo;
  // Begruendung am Notification-Override: die Combo stirbt im Teardown
  // VOR dem Helfer, Destroy darf sie dann nicht mehr anfassen.
  ACombo.FreeNotification(Self);
  FHostChange  := ACombo.OnChange;
  FHostSelect  := ACombo.OnSelect;
  FHostKeyUp   := ACombo.OnKeyUp;
  FHostKeyDown := ACombo.OnKeyDown;
  FHostCloseUp := ACombo.OnCloseUp;
  FHostExit    := ACombo.OnExit;

  // csDropDownList kann nicht tippen. csDropDown erlaubt Eingabe; die
  // Auswahl selbst laeuft weiterhin ueber die Liste.
  ACombo.Style        := csDropDown;
  ACombo.AutoComplete := False;   // wuerde gegen unsere Filterung arbeiten
  ACombo.OnChange     := ComboChange;
  ACombo.OnSelect     := ComboSelect;
  ACombo.OnCloseUp    := ComboCloseUp;
  ACombo.OnExit       := ComboExit;
  ACombo.OnKeyUp      := ComboKeyUp;
  ACombo.OnKeyDown    := ComboKeyDown;

  // Commit-Gedaechtnis und Schnappschuss zieht Resync aus dem
  // Ist-Zustand der Combo - Attach ist nur der Sonderfall "erster Sync".
  Resync;
end;

procedure TFuzzyComboSearch.NoteHostSelection;
var
  Tag : NativeInt;
begin
  if not Assigned(FCombo) then Exit;
  if Assigned(FTimer) then
  begin
    FTimer.Enabled := False;
  end;
  FPending    := '';
  FHasPending := False;
  // Offene Fuzzy-Reduktion erst tag-treu zuruecklegen - der Host hat
  // seine Auswahl gegen die VOLLE Liste gesetzt.
  if FIsFiltering then
  begin
    if SelectedTag(Tag) then
    begin
      RestoreAllAndSelect(Tag);
    end
    else
    begin
      RestoreAll;
    end;
  end;
  // Das Gedaechtnis folgt IMMER der Anzeige (Konvention wie in Resync):
  // steht nach dem Zuruecklegen KEINE Auswahl (ItemIndex=-1, etwa weil
  // der Host sein Ziel in einer reduzierten Liste nicht fand), faellt
  // der Host auf seinen Default zurueck (Tag 0 = All) - bliebe hier der
  // alte Tag stehen, verschluckte das Gate die naechste Wieder-Auswahl
  // genau dieses Eintrags (Review 2026-08-12, Logik-Dimension).
  FCommitted := 0;
  if SelectedTag(Tag) then
  begin
    FCommitted := Tag;
  end;
end;

procedure TFuzzyComboSearch.FilterNow;
// Simuliert den ABLAUF des Entprell-Timers: gefiltert wird der
// Pending-Stand, den ComboChange hinterlassen hat - NICHT stumpf
// FCombo.Text. Die Vorfassung ueberschrieb FPending mit dem Text und
// lief damit am Auswahl-Echo-Waechter vorbei (Bau-Rotlauf 06.09.:
// die MouseOrder-Tests bewiesen den Fix nicht, sie hebelten ihn aus).
// Ein geleertes Pending ('' = Waechter hat das Echo verworfen)
// filtert folgerichtig NICHTS.
begin
  FLastQuery := '';          // Gleichheits-Kurzschluss in TimerTick umgehen
  if FPending = '' then Exit;
  TimerTick(nil);
end;

procedure TFuzzyComboSearch.Resync;
var
  i : Integer;
  E : TFuzzyComboEntry;
begin
  if not Assigned(FCombo) then Exit;
  if FUpdating then Exit;
  FAll.Clear;
  for i := 0 to FCombo.Items.Count - 1 do
  begin
    E.Display := FCombo.Items[i];
    E.Tag     := NativeInt(FCombo.Items.Objects[i]);
    FAll.Add(E);
  end;
  // Der Umbau durch den Host ist auch ein neuer AUSWAHL-Stand: das
  // Commit-Gedaechtnis muss der Anzeige folgen, sonst verschluckt das
  // Tag-Gate in CommitSelection die erste Wieder-Auswahl des zuletzt
  // gemeldeten Eintrags. Genau so trat es auf (2026-08-12): der Scan
  // setzt die Combo auf 'All' zurueck, der Nutzer waehlt seinen alten
  // Filter erneut - Combo zeigt ihn an, der Host erfaehrt nichts, das
  // Grid bleibt auf dem All-Stand. Eine vor dem Umbau gemerkte, noch
  // nicht committete Auswahl zeigt auf die ALTE Liste und ist damit
  // ebenfalls gegenstandslos.
  FHasPending := False;
  FCommitted  := 0;
  if (FCombo.Items.Count > 0) and (FCombo.ItemIndex >= 0)
     and (FCombo.ItemIndex < FCombo.Items.Count) then
  begin
    FCommitted := NativeInt(FCombo.Items.Objects[FCombo.ItemIndex]);
  end;
  FIsFiltering := False;
  FLastQuery := '';
  FPending := '';
  if Assigned(FTimer) then
  begin
    FTimer.Enabled := False;
  end;
end;

function TFuzzyComboSearch.SelectedTag(var ATag: NativeInt): Boolean;
begin
  ATag := 0;
  // ItemIndex >= 0 allein GENUEGT NICHT: bei leerer Liste wirft
  // Items.Objects[] eine Listenindex-Ausnahme, und ItemIndex kann in
  // Randlagen (Handle-Neuaufbau) trotzdem >= 0 melden. Die Anzahl ist die
  // belastbare Bedingung.
  Result := Assigned(FCombo)
        and (FCombo.Items.Count > 0)
        and (FCombo.ItemIndex >= 0)
        and (FCombo.ItemIndex < FCombo.Items.Count);
  if Result then
  begin
    ATag := NativeInt(FCombo.Items.Objects[FCombo.ItemIndex]);
  end;
end;

procedure TFuzzyComboSearch.ApplyQuery(const AQuery: string);
// Reduziert die sichtbare Liste auf die Fuzzy-Treffer, nach Score
// sortiert. Sektions-Trenner fallen dabei weg - sie sind keine waehlbaren
// Ziele und wuerden die Trefferliste nur verduennen.
var
  Hits        : TList<TPair<Integer, Integer>>;   // Score, Index in FAll
  i, Sc, Shown: Integer;
begin
  if not Assigned(FCombo) then Exit;
  Hits := TList<TPair<Integer, Integer>>.Create;
  try
    Sc := 0;
    for i := 0 to FAll.Count - 1 do
    begin
      if FAll[i].Tag = SEPARATOR_TAG then Continue;
      if not FuzzyMatch(AQuery, FAll[i].Display, Sc) then Continue;
      Hits.Add(TPair<Integer, Integer>.Create(Sc, i));
    end;

    // Bester Treffer zuerst; bei gleichem Score die urspruengliche
    // Reihenfolge, damit die Liste zwischen Tastendruecken stabil bleibt.
    Hits.Sort(TComparer<TPair<Integer, Integer>>.Construct(
      function(const A, B: TPair<Integer, Integer>): Integer
      begin
        Result := B.Key - A.Key;
        if Result = 0 then
        begin
          Result := A.Value - B.Value;
        end;
      end));

    FUpdating := True;
    try
      // BeginUpdate/EndUpdate als eigenes try/finally: wirft AddObject
      // (praktisch nur OOM/Handle-Fehler), bliebe die Combo sonst
      // dauerhaft im BeginUpdate-Zustand und zeichnete nie mehr
      // (Bestandsfund, Chargen-Review 06.09.).
      FCombo.Items.BeginUpdate;
      try
      FCombo.Items.Clear;
      Shown := Hits.Count;
      if Shown > MAX_HITS then
      begin
        Shown := MAX_HITS;
      end;
      for i := 0 to Shown - 1 do
      begin
        FCombo.Items.AddObject(FAll[Hits[i].Value].Display,
                               TObject(FAll[Hits[i].Value].Tag));
      end;
      // Nicht stillschweigend abschneiden: wer 137 Treffer hat, soll das
      // sehen und die Eingabe schaerfen. Der Eintrag traegt den
      // Trenner-Tag, ist also kein waehlbares Ziel - die Hosts behandeln
      // Trenner bereits (die Regel-Liste enthaelt sie ohnehin).
      if Hits.Count > Shown then
      begin
        FCombo.Items.AddObject(
          Format(_('   ... %d more matches - refine the search'),
                 [Hits.Count - Shown]),
          TObject(SEPARATOR_TAG));
      end;

      // KEINE TREFFER: die Liste darf trotzdem NICHT leer bleiben.
      //
      // Zwei Gruende. Fachlich ist eine leere Aufklappliste nicht von
      // "kaputt" zu unterscheiden - der Nutzer sieht nicht, ob seine
      // Eingabe nichts trifft oder das Feld defekt ist. Technisch ist eine
      // leere TComboBox ein Minenfeld: TCustomComboBoxStrings.GetObject
      // wirft bei Count = 0 "Listenindex ausserhalb des gueltigen
      // Bereichs (0)", und JEDE Stelle - hier wie in beiden Hosts - prueft
      // nur ItemIndex >= 0, nicht die Anzahl. Genau diese Ausnahme trat
      // beim Tippen einer Zeichenfolge ohne Treffer auf. Mit einer immer
      // vorhandenen Zeile ist die ganze Fehlerklasse weg, unabhaengig
      // davon, welcher Zugriff sie ausgeloest hat.
      if FCombo.Items.Count = 0 then
      begin
        FCombo.Items.AddObject(_('   (no matches)'), TObject(SEPARATOR_TAG));
      end;
      finally
        FCombo.Items.EndUpdate;
      end;
    finally
      FUpdating := False;
    end;
  finally
    Hits.Free;
  end;
end;

procedure TFuzzyComboSearch.FillFromSnapshot;
// Volle Liste aus dem Schnappschuss zuruecklegen.
//
// Wie ApplyQuery: NIE bei offener Liste umbauen (Begruendung in
// TimerTick). Hier faellt das kaum auf, weil der haeufigste Aufrufer der
// Commit beim ZUKLAPPEN ist - aber Escape und Fokusverlust koennen die
// Liste offen antreffen.
var
  i          : Integer;
  WasDropped : Boolean;
begin
  WasDropped := IsListDropped;
  if WasDropped then
  begin
    SetListDropped(False);
  end;
  // EndUpdate im finally - Begruendung am ApplyQuery-Pendant.
  FCombo.Items.BeginUpdate;
  try
    FCombo.Items.Clear;
    for i := 0 to FAll.Count - 1 do
    begin
      FCombo.Items.AddObject(FAll[i].Display, TObject(FAll[i].Tag));
    end;
  finally
    FCombo.Items.EndUpdate;
  end;
  if WasDropped then
  begin
    SetListDropped(True);
  end;
end;

procedure TFuzzyComboSearch.RestoreAll;
begin
  if Assigned(FTimer) then
  begin
    FTimer.Enabled := False;
  end;
  FPending := '';
  if not Assigned(FCombo) then Exit;
  FUpdating := True;
  try
    FillFromSnapshot;
  finally
    FUpdating := False;
  end;
  FIsFiltering := False;
  FLastQuery := '';
end;

procedure TFuzzyComboSearch.RestoreAllAndSelect(ATag: NativeInt);
// Auswahl ueber den TAG wiederherstellen, nicht ueber den Index - der
// verschiebt sich beim Zuruecklegen der vollen Liste.
var
  i : Integer;
begin
  if not Assigned(FCombo) then Exit;
  FUpdating := True;
  try
    FillFromSnapshot;
    for i := 0 to FCombo.Items.Count - 1 do
    begin
      if NativeInt(FCombo.Items.Objects[i]) = ATag then
      begin
        FCombo.ItemIndex := i;
        Break;
      end;
    end;
  finally
    FUpdating := False;
  end;
  FIsFiltering := False;
  FLastQuery := '';
end;

function TFuzzyComboSearch.SingleVisibleTarget(var ATag: NativeInt): Boolean;
// Genau EIN waehlbares Ziel (Tag <> SEPARATOR_TAG) in der ANZEIGE?
// Die Hinweiszeilen der reduzierten Liste ('... more matches',
// '(no matches)') tragen den Trenner-Tag und zaehlen nicht mit.
var
  i, Hits : Integer;
begin
  ATag := SEPARATOR_TAG;
  Hits := 0;
  for i := 0 to FCombo.Items.Count - 1 do
  begin
    if NativeInt(FCombo.Items.Objects[i]) = SEPARATOR_TAG then Continue;
    Inc(Hits);
    if Hits > 1 then Break;
    ATag := NativeInt(FCombo.Items.Objects[i]);
  end;
  Result := Hits = 1;
end;

function TFuzzyComboSearch.ResolveSeparatorJump(var ATag: NativeInt): Boolean;
// Trenner-Klick -> erster Eintrag der Sektion darunter (vorher nur als
// Host-Sonderweg im Plugin, den das Robustheits-Gate vom 06.09. mittags
// unerreichbar machte - jetzt springen beide Wirte hier). False, wenn
// es kein Sprungziel gibt (Hinweiszeile der reduzierten Liste, Trenner
// am Listenende) - der Aufrufer legt dann die vorige Auswahl zurueck.
//
// Der Klick-Index zaehlt NUR, wenn die ANZEIGE der volle Schnappschuss
// ist (Count-Vergleich): ein not-FIsFiltering-Gate liess zwei
// Bestandsfenster offen, in denen die Anzeige noch reduziert war
// (Echo-Waechter beim Blaettern; die 160 ms nach dem Textloeschen) -
// ein Klick auf die Hinweiszeile haette dort einen willkuerlichen
// Schnappschuss-Eintrag committet (Chargen-Review 06.09.).
var
  SepIdx : Integer;
begin
  SepIdx := -1;
  if FCombo.Items.Count = FAll.Count then
    SepIdx := FCombo.ItemIndex;
  ATag := NextRealTagAfter(SepIdx);
  Result := ATag <> SEPARATOR_TAG;
end;

function TFuzzyComboSearch.NextRealTagAfter(AIndex: Integer): NativeInt;
// Erster waehlbarer Tag im Schnappschuss NACH AIndex - das Sprungziel
// eines Trenner-Klicks. SEPARATOR_TAG, wenn es keinen gibt (auch bei
// AIndex < 0, dem "kein echter Trenner geklickt"-Signal des Aufrufers).
var
  i : Integer;
begin
  Result := SEPARATOR_TAG;
  if AIndex < 0 then Exit;
  for i := AIndex + 1 to FAll.Count - 1 do
  begin
    if FAll[i].Tag <> SEPARATOR_TAG then
    begin
      Result := FAll[i].Tag;
      Exit;
    end;
  end;
end;

function TFuzzyComboSearch.IsListDropped: Boolean;
begin
  Result := Assigned(FCombo) and FCombo.HandleAllocated
        and (SendMessage(FCombo.Handle, CB_GETDROPPEDSTATE, 0, 0) <> 0);
end;

procedure TFuzzyComboSearch.SetListDropped(AOpen: Boolean);
begin
  if not Assigned(FCombo) then Exit;
  if not FCombo.HandleAllocated then Exit;
  SendMessage(FCombo.Handle, CB_SHOWDROPDOWN, WPARAM(Ord(AOpen)), 0);
end;

procedure TFuzzyComboSearch.TimerTick(Sender: TObject);
// Entprellte Filterung: laeuft erst, wenn der Nutzer kurz innehaelt.
// Beim schnellen Tippen wird die Liste damit EINMAL aufgebaut statt je
// Zeichen - vorher waren das rund 200 Fenster-Nachrichten pro Taste.
var
  Q         : string;
  CaretPos  : Integer;
begin
  FTimer.Enabled := False;
  if FUpdating then Exit;
  if not Assigned(FCombo) then Exit;

  Q := FPending;
  if Q = FLastQuery then Exit;
  FLastQuery := Q;

  CaretPos := FCombo.SelStart;

  if Q = '' then
  begin
    RestoreAll;
    Exit;
  end;

  // DIE LISTE WIRD NIE UMGEBAUT, WAEHREND SIE OFFEN IST.
  //
  // Ein offenes Combo-Dropdown haelt die Maus-Capture und verarbeitet
  // Mausbewegungen in einer eigenen Tracking-Schleife. Baut man ihm die
  // Eintraege darunter weg, bleibt dieser Zustand zurueck - und die
  // Wiederanzeige des Zeigers, die Windows normalerweise bei der naechsten
  // MAUSBEWEGUNG macht, kommt nicht mehr an. Genau das war der Unterschied
  // zur Pfad-Combo: die fasst ihre Items nie an und klappt nie von selbst
  // auf, dort taucht der Zeiger beim Bewegen wieder auf.
  //
  // Also: war die Liste offen, wird sie zugeklappt, neu befuellt und
  // wieder aufgeklappt. War sie zu, bleibt sie zu - von selbst
  // aufzuklappen ist nichts, was eine gewoehnliche Combo tut.
  // Beide SetListDropped-Aufrufe unter FUpdating: ein programmatisches
  // Zuklappen KANN je nach Windows-Fassung ein CBN_CLOSEUP nachziehen -
  // das darf nicht als Nutzer-Commit in CommitSelection einschlagen
  // (Reentranz mitten im Tick; Chargen-Review 06.09., Verdachtsfall).
  // FUpdating laesst den Commit-Pfad dann folgenlos abtropfen.
  var WasDropped : Boolean := IsListDropped;
  if WasDropped then
  begin
    FUpdating := True;
    try
      SetListDropped(False);
    finally
      FUpdating := False;
    end;
  end;

  ApplyQuery(Q);

  if WasDropped then
  begin
    FUpdating := True;
    try
      SetListDropped(True);
    finally
      FUpdating := False;
    end;
  end;

  // Der Neuaufbau der Liste setzt den Cursor an den Anfang - zuruecksetzen,
  // sonst tippt man rueckwaerts.
  if FCombo.HandleAllocated then
  begin
    FCombo.SelStart  := CaretPos;
    FCombo.SelLength := 0;
  end;
end;

procedure TFuzzyComboSearch.ComboChange(Sender: TObject);
// Feuert beim Tippen. Hier wird NICHT gefiltert - nur die Eingabe
// gemerkt und der Entprell-Timer neu gestartet. Der OnChange des Hosts
// bleibt still; er laeuft erst bei echter Auswahl (ComboSelect), sonst
// wuerde jede Taste einen Filterlauf ueber alle Befunde ausloesen.
//
// Die frueher hier stehende Heuristik "Text entspricht einem Eintrag ->
// als Auswahl behandeln" ist RAUS: sie konnte beim Tippen zuschlagen und
// dann mitten in der Eingabe einen kompletten Host-Filterlauf starten.
// Die verlaessliche Quelle fuer eine Auswahl ist CBN_SELCHANGE, also
// OnSelect.
begin
  if FUpdating then Exit;
  if not Assigned(FCombo) then Exit;

  // AUSWAHL-ECHO, kein Tippen (Bugfix 06.09.2026): Windows sendet bei
  // einer MAUS-Auswahl CBN_CLOSEUP VOR CBN_SELCHANGE - der Commit
  // stoppt den Timer also BEVOR das EN_CHANGE des Text-Updates hier
  // eintrifft und ihn wieder armiert. Der spaeter feuernde Timer
  // reduzierte dann die Liste STILL per Fuzzy auf den vollen
  // Anzeigetext der Auswahl; das naechste Dropdown zeigte fast nur
  // noch den gewaehlten Eintrag, dessen Wieder-Auswahl das Tag-Gate
  // schluckte - "Dropdown aktualisiert das Grid nicht mehr, sobald
  // einmal gewaehlt wurde" (beide Oberflaechen, gemeldet von Nico).
  // Erkennung bewusst ENG: der Text entspricht EXAKT dem Display des
  // aktuell selektierten Eintrags - wer von Hand den vollen Text eines
  // ANDEREN Eintrags tippt, filtert weiterhin.
  if (FCombo.ItemIndex >= 0) and (FCombo.ItemIndex < FCombo.Items.Count)
     and SameText(FCombo.Text, FCombo.Items[FCombo.ItemIndex]) then
  begin
    FPending := '';
    FIsFiltering := False;
    FTimer.Enabled := False;
    Exit;
  end;

  FPending := FCombo.Text;
  FIsFiltering := FPending <> '';
  FTimer.Enabled := False;
  FTimer.Enabled := True;
end;

procedure TFuzzyComboSearch.ComboSelect(Sender: TObject);
// CBN_SELCHANGE - und das ist NICHT gleichbedeutend mit "der Nutzer hat
// gewaehlt". Windows sendet es auch beim Blaettern mit den Pfeiltasten;
// MSDN empfiehlt darum ausdruecklich, auf CBN_CLOSEUP zu warten, wenn am
// Ereignis nennenswerte Verarbeitung haengt.
//
// Genau daran lag die gemeldete Traegheit: hier wurde frueher die volle
// Liste (rund 200 Eintraege) neu aufgebaut UND der Host benachrichtigt -
// dessen OnChange filtert bis zu 500.000 Befunde und baut das Grid neu.
// Ein Druck auf Pfeil-Runter kostete damit rund 400 Fenster-Nachrichten
// plus einen kompletten Filterlauf; durch fuenf Treffer blaettern
// entsprechend fuenfmal.
//
// Jetzt wird die Auswahl nur GEMERKT. Blaettern ist damit wieder so
// billig, wie es sein soll.
begin
  if FUpdating then Exit;
  if not Assigned(FCombo) then Exit;
  // Eine noch anstehende Entprellung ist mit der Auswahl gegenstandslos -
  // sonst baut sie danach die gefilterte Liste wieder auf.
  FTimer.Enabled := False;
  FPending := '';
  FHasPending := SelectedTag(FPendingTag);
  // NACHZUEGLER-SELCHANGE der Maus-Reihenfolge (Bugfix 06.09.2026,
  // Teil 2): bei Maus-Auswahl trifft SELCHANGE erst NACH dem
  // CLOSEUP-Commit ein. Bliebe das Pending stehen, committete der
  // NAECHSTE Vorgang den ALTEN Tag und setzte die Combo darauf
  // zurueck. Ein Tag, der bereits Commit-Stand ist, ist keine
  // anstehende Auswahl.
  if FHasPending and (FPendingTag = FCommitted) then
    FHasPending := False;
  // Ein Trenner ist NIE eine anstehende Auswahl (Event-Review 06.09.2026):
  // der Nachzuegler-SELCHANGE eines Maus-Klicks auf die Trennzeile traegt
  // Tag -1, das der Gleichheits-Verwurf oben nicht fasst (-1 wird nie
  // Commit-Stand). Das stale Pending haette den NAECHSTEN Klick
  // verschluckt und die Combo auf die Trennzeile zurueckgesetzt. Der
  // Trenner-SPRUNG selbst laeuft in CommitSelection ueber den ItemIndex.
  if FHasPending and (FPendingTag = SEPARATOR_TAG) then
    FHasPending := False;
end;

procedure TFuzzyComboSearch.CommitSelection(AGesture: TCommitGesture);
// Der eine Ort, an dem der Host erfaehrt, dass sich etwas geaendert hat.
//
// Das Tag-Gate ist kein Luxus: Zuklappen ohne Auswahl-Aenderung (Escape,
// Klick daneben, Enter auf dem bereits gewaehlten Eintrag) darf keinen
// Filterlauf ausloesen.
//
// AGesture: siehe TCommitGesture - nur cgAccept darf das eindeutige
// Ziel einer getippten Reduktion committen (Escape-Regression des
// Chargen-Reviews 06.09.).
var
  Tag, LiveTag : NativeInt;
begin
  if FUpdating then Exit;
  if not Assigned(FCombo) then Exit;

  FTimer.Enabled := False;
  FPending := '';

  if FHasPending then
  begin
    Tag := FPendingTag;
    // LIVE-VORRANG (Bestandsfix, Chargen-Review 06.09.): blaettert der
    // Nutzer in der offenen Liste auf B und KLICKT dann C, laeuft der
    // Maus-Commit (CLOSEUP zuerst) mit cursel=C, waehrend das Pending
    // noch B traegt - ohne den Vorrang gewann B und der Klick auf C
    // verschwand spurlos (der Nachzuegler-Verwurf las danach
    // C=FCommitted-fremd, aber die Anzeige stand schon auf B). Die
    // SICHTBARE Auswahl ist die juengere Willensaeusserung. Ohne
    // gueltige Live-Auswahl (Pfeiltasten bei geschlossener Liste)
    // traegt das Pending; ein Live-Trenner faellt in den Sprung unten.
    if SelectedTag(LiveTag) and (LiveTag <> FPendingTag) then
      Tag := LiveTag;
  end
  else if not SelectedTag(Tag)
       and not ((AGesture = cgAccept) and FIsFiltering
                and SingleVisibleTarget(Tag)) then
  begin
    // Weder Auswahl noch (erlaubtes) eindeutiges Tipp-Ziel. Der
    // Einzeltreffer-Fall dahinter: Tippen erzeugt kein CBN_SELCHANGE
    // und der Listen-Neuaufbau laesst ItemIndex=-1 - ohne den
    // SingleVisibleTarget-Zweig verwarf Enter Eingabe UND Reduktion,
    // "Enter tat nichts" (Event-Review 06.09.). Mehrdeutige Eingaben
    // verwerfen weiterhin: Auto-Auswahl aus mehreren waere geraten.
    RestoreAll;
    Exit;                       // nichts gewaehlt -> nichts zu melden
  end;
  FHasPending := False;

  // Ein Sektions-Trenner ist keine Auswahl - ResolveSeparatorJump
  // liefert den ersten Eintrag der Sektion darunter (User-Wunsch;
  // Details und Gate-Begruendung dort). Ohne Sprungziel wird die
  // vorige Auswahl zurueckgelegt und nichts gemeldet: ein Commit auf
  // SEPARATOR_TAG wuerde FCommitted vergiften und den Host mit einem
  // unwaehlbaren Eintrag melden.
  if (Tag = SEPARATOR_TAG) and not ResolveSeparatorJump(Tag) then
  begin
    RestoreAllAndSelect(FCommitted);
    Exit;
  end;

  RestoreAllAndSelect(Tag);

  if Tag = FCommitted then Exit;
  FCommitted := Tag;

  if Assigned(FHostSelect) then
  begin
    FHostSelect(FCombo);
  end;
  if Assigned(FHostChange) then
  begin
    FHostChange(FCombo);
  end;
end;

procedure TFuzzyComboSearch.ComboKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
// Escape-KeyDOWN laeuft VOR dem CBN_CLOSEUP, das Windows daraufhin
// schickt - nur hier laesst sich das Zuklappen als ABBRUCH markieren
// (Vertrag am Feld FEscapeCloseUp). Kein IsListDropped-Gate: bei
// geschlossener Liste folgt kein CloseUp, und das KeyUp-Netz raeumt
// das Flag synchron wieder ab, bevor eine fremde Geste es saehe.
begin
  if Key = VK_ESCAPE then
    FEscapeCloseUp := True;
  if Assigned(FHostKeyDown) then
  begin
    FHostKeyDown(Sender, Key, Shift);
  end;
end;

procedure TFuzzyComboSearch.ComboCloseUp(Sender: TObject);
// CBN_CLOSEUP - die dokumentierte Stelle fuer teure Verarbeitung.
// OHNE Einzeltreffer-Annahme: ein Zuklappen kommt auch von Escape.
begin
  if FEscapeCloseUp then
  begin
    // Escape-induziert (E4/D6): der Abbruch legt den committeten
    // Zustand zurueck und meldet NICHTS - egal ob diese Windows-
    // Fassung die cursel selbst revertet oder nicht.
    FEscapeCloseUp := False;
    FTimer.Enabled := False;
    FPending       := '';
    FHasPending    := False;
    RestoreAllAndSelect(FCommitted);
  end
  else
    CommitSelection(cgCloseUp);
  if Assigned(FHostCloseUp) then
  begin
    FHostCloseUp(FCombo);
  end;
end;

procedure TFuzzyComboSearch.ComboExit(Sender: TObject);
// Fokusverlust bei OFFENER Eingabe: der Nutzer hat getippt und klickt
// weg. Ohne diesen Commit bliebe die gefilterte Liste stehen und die
// Auswahl waere nie gemeldet worden.
begin
  if FIsFiltering or FHasPending then
  begin
    // Explizite Geste: ein eindeutiges Tipp-Ziel wird uebernommen.
    CommitSelection(cgAccept);
  end;
  if Assigned(FHostExit) then
  begin
    FHostExit(FCombo);
  end;
end;

procedure TFuzzyComboSearch.ComboKeyUp(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  // Netz zum Escape-Flag (E4/D6): war die Liste geschlossen, kam kein
  // CloseUp als Konsument - das KeyUp desselben Escape raeumt synchron
  // ab, bevor irgendeine andere Geste das Flag sehen koennte.
  if Key = VK_ESCAPE then
    FEscapeCloseUp := False;
  if Assigned(FCombo) and (Key = VK_ESCAPE) and FIsFiltering then
  begin
    // Escape verwirft die Eingabe und stellt den vorigen Zustand her.
    FHasPending := False;
    RestoreAll;
    Key := 0;
  end
  else if Assigned(FCombo) and (Key = VK_RETURN) then
  begin
    // Enter schliesst die Liste nicht ueberall verlaesslich, und
    // Pfeiltasten bei GESCHLOSSENER Liste erzeugen gar kein CBN_CLOSEUP.
    // Das Tag-Gate in CommitSelection macht einen Doppel-Commit harmlos.
    //
    // Kommt Enter SCHNELLER als die Entprellung (FPending noch offen),
    // wird die Reduktion erst angewandt - sonst saehe der
    // Einzeltreffer-Zweig in CommitSelection noch die alte Liste.
    // Nur bei GESCHLOSSENER Liste - ein Listen-Umbau von hier aus
    // wuerde die CLOSEUP-Nachrichtenfolge kreuzen. BEKANNTE GRENZE
    // (Chargen-Review 06.09.): bei OFFENER Liste raeumt der
    // CLOSEUP-Leercommit die Eingabe bereits vor dem KeyUp - Enter
    // committet den Einzeltreffer dort nicht. Der Standard-Tippweg
    // ist die geschlossene Liste (sie oeffnet sich beim Tippen nicht
    // von selbst, s. TimerTick).
    if (FPending <> '') and not IsListDropped then
    begin
      FilterNow;
    end;
    // Explizite Geste: ein eindeutiges Tipp-Ziel wird uebernommen.
    CommitSelection(cgAccept);
  end;
  if Assigned(FHostKeyUp) then
  begin
    FHostKeyUp(Sender, Key, Shift);
  end;
end;

end.
