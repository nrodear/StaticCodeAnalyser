unit uFuzzyMatch;

// Fuzzy- und Teilstring-Matcher der Analyser-Oberflaechen - ohne VCL.
//
// WARUM EINE EIGENE UNIT (Review-Befund m8): die Routinen standen in
// uFuzzyComboSearch, die als Combo-Helfer an Vcl.StdCtrls, Vcl.Controls,
// Vcl.ExtCtrls und Winapi.* haengt. uFindingFilter - die Filter- und
// Sortierlogik beider Wirte, selbst ohne jede VCL-Abhaengigkeit - zog
// diese Units nur fuer FuzzyMatchTerms mit herein. Dazu stand die
// Zeichenfaltung doppelt: LowerCharBmp in uFindingFilter, FoldLower in
// uFuzzyComboSearch - zweimal derselbe Code, zweimal dieselbe
// #128-Falle (2026-11-15), zweimal derselbe Fix.
//
// Hier steht die Faltung EINMAL (FoldLower). Teilstring-Suche der EXE
// (uFindingFilter, ContainsFolded), Fuzzy-Suche des Haupt-Grids
// (FuzzyMatchTerms), Datei-Fund-Panel (FuzzyMatchRow) und die tippbare
// Combo (FuzzyMatch) falten damit zeichengleich.
//
// Nur RTL: System.Character, System.SysUtils. Kein Vcl.*, kein Winapi.* -
// bitte so lassen, sonst ist der Zweck der Unit dahin.

interface

uses
  // System.Character traegt TCharHelper - Char.ToLower in FoldLower fuer
  // Zeichen jenseits von ASCII. INTERFACE-seitig, weil FoldLower inline
  // exportiert ist: der Rumpf wird beim Aufrufer expandiert (Falle H2445/
  // H2443 - ein Aufrufer ausserhalb dieser Unit braucht System.Character
  // auch in seiner eigenen uses, sonst ruft er FoldLower nur normal auf).
  // Der Detektor fuer ungenutzte uses zaehlt Helper-Methoden nicht als
  // Nutzung; ohne die Unit bricht der Bau mit E2018 ab.
  // noinspection UnusedUses
  System.Character;

// Kleinschreibung EINES UTF-16-Zeichens, ohne Kopie eines Strings: ASCII
// direkt, alles andere ueber Char.ToLower (Umlaute, Akzente). BEWUSST
// NICHT locale-sensitiv wie TStringHelper.ToLower (LCMapString): die
// Treffermenge soll nicht von der Windows-Locale abhaengen (Review
// 2026-07-05; Abweichung nur auf Sonder-Locales wie tr/az). Die EINE
// Faltung aller Suchen - Begruendung im Unit-Kopf.
function FoldLower(const AChar: Char): Char; inline;

// FoldLower fuer einen ganzen String - fuer Muster und Anfragen, die EINMAL
// gefaltet werden. Die Texte, gegen die verglichen wird, faltet der
// Vergleich Zeichen fuer Zeichen.
function FoldLowerStr(const AText: string): string;

// Steht ATermLow (schon mit FoldLower gefaltet) als Teilstring in ACell?
// Ohne Kopie von ACell - dasselbe Ergebnis wie
// Pos(ATermLow, FoldLowerStr(ACell)) > 0. Leerer Begriff -> False
// (Pos-Konvention).
function ContainsFolded(const ATermLow, ACell: string): Boolean;

// Der Kern von FuzzyMatch fuer ein schon gefaltetes Muster, ab dem Zeichen
// AStart (1 = ganzer Text). Vertrag an der Implementierung.
function FuzzyScoreFolded(const APatternLow, AText: string; AStart: Integer;
  var AScore: Integer): Boolean;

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
  System.SysUtils;   // CharInSet, Trim, LastDelimiter, PathDelim, TStringSplitOptions

const
  SCORE_CONSECUTIVE = 8;   // direkt an den vorigen Treffer angeschlossen
  SCORE_WORD_START  = 6;   // Zeichen beginnt ein Wort (Anfang, nach Trenner)
  SCORE_CAMEL       = 4;   // Grossbuchstabe mitten im Wort (CamelCase-Grenze)
  PENALTY_GAP       = 1;   // je uebersprungenem Zeichen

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

function FoldLower(const AChar: Char): Char;
// Vertrag an der Deklaration. Bis 2026-11-14 faltete der Fuzzy-Matcher mit
// LowerCase nur A..Z - ein kleines u-Umlaut traf das grosse nicht. Bis
// 2026-11-28 stand dasselbe Mapping ein zweites Mal als LowerCharBmp in
// uFindingFilter (Teilstring-Suche); jetzt ruft die hierher.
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

end.
