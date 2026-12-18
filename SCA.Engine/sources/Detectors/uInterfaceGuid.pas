unit uInterfaceGuid;

// SCA197 InterfaceWithoutGuid + SCA198 DuplicateInterfaceGuid.
//
// SCA197 - Interface ohne GUID
//   Ein Interface ohne GUID laesst sich nicht zur Laufzeit erfragen.
//   `Supports(Obj, IFoo, X)` und `Obj.QueryInterface(IFoo, X)` brauchen
//   beide die GUID; ohne sie ist der Typ nur zur Uebersetzungszeit da.
//   Der Compiler sagt dazu nichts - man merkt es erst, wenn jemand das
//   Interface abfragen will und der Aufruf nicht uebersetzt.
//
//   In der IDE: Cursor in die Interface-Deklaration, Strg+Umschalt+G.
//
// SCA198 - dieselbe GUID an zwei Interfaces
//   Der teurere Fall, und der Grund, warum dieses Regelpaar zusammen
//   gehoert: wer ein Interface durch Kopieren des vorigen anlegt und die
//   GUID stehen laesst, bekommt KEINEN Fehler. Er bekommt ein Programm,
//   in dem `Supports(Obj, IZweites, X)` das ERSTE Interface liefert.
//   Gefunden wird das ueblicherweise Wochen spaeter und woanders.
//
//   Die Meldung nennt deshalb die anderen Fundstellen mit Datei und
//   Zeile - eine Meldung "GUID doppelt" ohne den zweiten Ort waere hier
//   fast wertlos, weil die Suche danach die eigentliche Arbeit ist.
//
// SCOPE
//   "Doppelt" ist eine Aussage ueber den gescannten Umfang. Der Index
//   (uInterfaceGuidIndex) wird aus derselben Datei-Liste gebaut, die
//   auch analysiert wird - also Verzeichnis, Projekt (.dproj) oder
//   Projektgruppe (.groupproj), je nach Auswahl. Fehlt der Index
//   (Einzeldatei-Modus, Tests), vergleicht der Detektor nur innerhalb
//   der eigenen Datei: eine Aussage ueber das Projekt waere ohne
//   Projekt schlicht nicht gedeckt.
//
// ABGRENZUNG
//   * `IFoo = interface;` (Vorwaertsdeklaration) wird uebergangen - sie
//     DARF keine GUID tragen.
//   * `dispinterface` bleibt aussen vor (eigene Automations-Regeln).
//   * Steht in den eckigen Klammern etwas, das keine GUID-Form hat
//     (eine Konstante etwa), meldet der Detektor gar nichts: weder
//     "fehlt" noch "doppelt" waere belegbar.

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  uAstNode, uSCAConsts, uMethodd12, uAnalyzeContext,
  uDetectorUtils;   // H2445: inline-Expansion braucht iface-Sichtbarkeit

type
  TInterfaceGuidDetector = class
  public
    class procedure AnalyzeUnit(UnitNode: TAstNode; const FileName: string;
      Results: TObjectList<TLeakFinding>; AContext: TAnalyzeContext = nil);
  end;

implementation

// noinspection-file BeginEndRequired, IfElseBegin, TooLongLine, UnsortedUses, UnusedParameter
// UnusedParameter: UnitNode bleibt ungenutzt - dieser Detektor liest den
// Quelltext, nicht den AST (der Parser fuehrt die GUID nicht). Die
// Signatur ist von der Detektor-Registry vorgegeben.

uses
  uFixArgs, uFileTextCache, uInterfaceGuidIndex;

const
  // So viele andere Fundstellen stehen im Meldungstext, dann folgt
  // "+N more". Drei reichen, um die Suche zu eroeffnen; eine Meldung mit
  // zwanzig Pfaden liest niemand, und in SARIF-Viewern bricht sie das
  // Layout.
  MAX_ORTE = 3;

function NurDateiname(const APfad: string): string;
// ExtractFileName trennt unter Windows NUR am '\' (LastDelimiter ueber
// DriveDelim + PathDelim). Die CLI nimmt aber auch Vorwaertsschraegstriche
// entgegen - jedes Skript, jede CI-Zeile, jede aus einer POSIX-Shell
// kopierte Zeile bringt sie mit. Mit ExtractFileName stand dann der GANZE
// Pfad im Meldetext, und Meldetexte gehen in den Fingerprint (RuleID +
// Pfad + Zeile + Meldung): derselbe Quelltext lieferte zwei verschiedene
// Funde, je nachdem wie der Aufrufer den Pfad geschrieben hat.
//
// An der Exe belegt (2026-09-14, Posten 162), dieselbe Datei zweimal:
//   --file C:\...\e5.pas   ->  'with IB (e5.pas:8), ...'
//   --file C:/.../e5.pas   ->  'with IB (/Users/ngerlach/AppData/...'
//
// Korpuswirkung 0: der Referenzlauf hat 196 SCA198-Meldungen, keine
// einzige mit '/' im Ortsteil - er laeuft mit Backslash-Wurzel.
var
  i : Integer;
begin
  Result := APfad;
  for i := Length(Result) downto 1 do
    if CharInSet(Result[i], ['\', '/']) then
      Exit(Copy(Result, i + 1, MaxInt));
end;

function OrtText(const D: TInterfaceDecl): string;
begin
  Result := Format('%s (%s:%d)',
    [D.Name, NurDateiname(D.FileName), D.Line]);
end;

function SelbeStelle(const A, B: TInterfaceDecl): Boolean;
begin
  Result := (A.Line = B.Line) and SameText(A.FileName, B.FileName);
end;

function SelbeDeklaration(const A, B: TInterfaceDecl): Boolean;
// GLEICHNAMIGKEITS-GATE (Korpusmessung 2026-08-25).
//
// Traegt dieselbe GUID an beiden Stellen auch DENSELBEN Interface-Namen,
// dann ist es nicht ein zweites Interface mit geklauter GUID, sondern
// DIESELBE Deklaration ein zweites Mal im Baum: eine mitgelieferte
// Bibliothek, ein Untermodul, ein Sicherungsordner.
//
// Das ist kein blosses Rauschen, es macht den RAT DER MELDUNG falsch.
// "Generate a new GUID with Ctrl+Shift+G" ist bei einer doppelten Unit
// genau der verkehrte Schritt - er wuerde die beiden Kopien auch noch
// unvertraeglich machen. Eine Regel, deren Empfehlung schadet, darf in
// diesem Fall nicht feuern.
//
// Gemessen am Referenzkorpus (27 Projekte, 13.268 Dateien): 1.505 der
// 1.705 SCA198-Funde waren von dieser Art, also 88 Prozent. Die doppelte
// Unit selbst bleibt unentdeckt - das ist eine andere Frage als die nach
// der GUID und braucht eine eigene Regel.
begin
  Result := SameText(A.Name, B.Name);
end;

function AndereOrte(const ADecl: TInterfaceDecl;
  const AStellen: TArray<TInterfaceDecl>): string;
// Der Meldungsteil "... with IBar (uOther.pas:42), IBaz (uX.pas:7)".
// Leerstring, wenn es keine andere Stelle gibt - dann hat der Aufrufer
// nichts zu melden.
//
// Sortiert, damit zwei Laeufe ueber denselben Quelltext denselben Text
// liefern: die Reihenfolge im Index haengt sonst an der Datei-Reihenfolge
// des Scans, und ein Fund, dessen Text sich ohne Quelltextaenderung
// aendert, bricht jede Baseline. Plattformfest sortiert (nicht
// TStringList.Sort): Windows und Linux ordnen '.' und '_' sonst
// verschieden - siehe TDetectorUtils.CompareTextPortable.
var
  Andere : TInterfaceDecl;
  Namen  : TStringList;
begin
  Result := '';
  Namen := TStringList.Create;
  try
    for Andere in AStellen do
    begin
      if Andere.Guid <> ADecl.Guid then Continue;
      if SelbeStelle(Andere, ADecl) then Continue;
      if SelbeDeklaration(Andere, ADecl) then Continue;
      Namen.Add(OrtText(Andere));
    end;
    if Namen.Count = 0 then Exit;
    TDetectorUtils.SortTextPortable(Namen);
    if Namen.Count <= MAX_ORTE then
      Result := string.Join(', ', Namen.ToStringArray)
    else
      Result := string.Join(', ', Copy(Namen.ToStringArray, 0, MAX_ORTE)) +
                Format(', +%d more', [Namen.Count - MAX_ORTE]);
  finally
    Namen.Free;
  end;
end;

class procedure TInterfaceGuidDetector.AnalyzeUnit(UnitNode: TAstNode;
  const FileName: string; Results: TObjectList<TLeakFinding>;
  AContext: TAnalyzeContext);
var
  Lines   : TStringList;
  Cached  : Boolean;
  Code    : string;
  LineFor : TArray<Integer>;
  Decls   : TArray<TInterfaceDecl>;
  Index   : TInterfaceGuidIndex;
  Decl    : TInterfaceDecl;
  Stellen : TArray<TInterfaceDecl>;
  Text    : string;
begin
  Lines := AcquireLines(FileName, Cached, CtxFileTextCache(AContext));
  if Lines = nil then Exit;
  try
    // Ueber den Context-Cache: dieselbe Datei wird von vielen Detektoren
    // gestrippt, der Slot ist genau dafuer da.
    Code := TDetectorUtils.StripFileCommentsKeepStringsCached(
              Lines, LineFor, AContext, FileName);
    Decls := TInterfaceGuidIndex.ScanCode(FileName, Code, LineFor);
  finally
    ReleaseLines(Lines, Cached);
  end;
  if Length(Decls) = 0 then Exit;

  Index := CtxInterfaceGuidIndex(AContext);

  for Decl in Decls do
  begin
    // Eckige Klammern mit Nicht-GUID-Inhalt: nichts entscheidbar.
    if Decl.GuidUnparsed then Continue;

    if Decl.Guid = '' then
    begin
      Results.Add(TLeakFinding.New(FileName, '', Decl.Line,
        Format('Interface "%s" has no GUID - Supports() and QueryInterface() ' +
               'cannot ask for it at run time. Add one with Ctrl+Shift+G.',
               [Decl.Name]),
        fkInterfaceWithoutGuid).WithFixArg(FA_NAME, Decl.Name));
      Continue;
    end;

    // Andere Stellen mit derselben GUID. Mit Index: projektweit. Ohne:
    // nur diese Datei - siehe SCOPE im Kopf.
    if Assigned(Index) and not Index.IsEmpty then
      Stellen := Index.SitesOf(Decl.Guid)
    else
      Stellen := Decls;

    Text := AndereOrte(Decl, Stellen);
    if Text = '' then Continue;

    Results.Add(TLeakFinding.New(FileName, '', Decl.Line,
      Format('Interface "%s" shares its GUID {%s} with %s - Supports() ' +
             'returns whichever was registered first. Generate a new GUID ' +
             'with Ctrl+Shift+G.',
             [Decl.Name, Decl.Guid, Text]),
      fkDuplicateInterfaceGuid));
  end;
end;

end.
