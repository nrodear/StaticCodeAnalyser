unit uFindingFingerprint;

// Context-Hash fuer Findings - stabilisiert SARIF-partialFingerprints und
// Baseline-Matching gegen Code-Refactors.
//
// Phase-1-Quick-Win C.2 aus Konzept_ScannerQualitaet:
//
// Problem: heutiger Baseline-Fingerprint (uBaseline.Fingerprint) nutzt
// File+Kind+Method+Detail. Methoden-Rename, Verschieben in andere Methode
// oder ein Detail-Wording-Change -> Baseline matched nicht mehr -> Finding
// zaehlt als "neu" trotz identischem Bug.
//
// Loesung: zusaetzlicher Hash ueber den CODE-KONTEXT um die Fund-Stelle
// (+/- Radius Zeilen, whitespace-normalisiert). Whitespace-Normalisierung
// macht den Hash unempfindlich gegen Re-Indent / Trailing-WS-Cleanup.
//
// Verwendung:
//   - uExportSARIF schreibt partialFingerprints.contextHash/v1
//   - uBaseline schreibt zusaetzlich contextHash pro Finding und matched
//     beim Apply EITHER contextHash OR legacy-Fingerprint (backward-compat)
//
// Wenn Datei nicht lesbar / LineNumber 0 / Radius 0 -> liefert '' (kein
// Hash). Caller faellt dann auf den Legacy-Fingerprint zurueck.

interface

uses
  System.SysUtils, System.Generics.Collections,
  uSCAConsts,   // TFindingKinds (PrefillContextHashMemo) - VOR uMethodd12,
                // damit deren Bezeichner wie bisher gewinnen
  uMethodd12;

const
  CONTEXT_HASH_VERSION = 'v1';
  CONTEXT_HASH_RADIUS  = 3;          // +/- Zeilen um die Fund-Stelle

type
  TFindingFingerprint = class
  public
    // Liefert SHA256 ueber den normalisierten Code-Snippet rund um die
    // Fund-Stelle. Leerer String wenn kein Snippet gebildet werden konnte
    // (Datei fehlt, LineNumber unparsbar, leere Datei, ...).
    class function ContextHash(const F: TLeakFinding;
      Radius: Integer = CONTEXT_HASH_RADIUS): string; static;

    // Variante mit expliziten Parametern - fuer Tests + direkte Aufrufer.
    // AForceStat: Default True (mtime+Size-Recheck pro Zugriff) - Kontrakt
    // fuer Baseline-Drift-Matching ueber Datei-Ueberschreibungen hinweg.
    // Perf P3 (Konzept_Performance25, 2026-07-19): der SARIF-Export im
    // Scan-Prozess (Dateien seit dem Einlesen unveraendert) darf False
    // uebergeben und den Cache-Snapshot nutzen (spart 2 Syscalls pro
    // Finding-Zeile, ~0,6-1 Mio Stats pro Korpus-Export).
    class function ContextHashFor(const FileName: string; LineNo: Integer;
      Radius: Integer = CONTEXT_HASH_RADIUS;
      AForceStat: Boolean = True): string; static;

    // Perf (2026-07-05): P3 ContextHash-Memo - memoisierte Variante fuer
    // Schleifen ueber viele Findings (SARIF-Export, Baseline Write/Apply).
    // AMemo ist ein CALLER-SCOPED Dictionary (kein Global, kein Lifecycle-
    // Problem): Key ist LowerCase(Datei)+'|'+Zeile, Value der fertige Hash.
    // Mehrere Findings auf derselben (Datei,Zeile) bezahlen Snippet-Join +
    // Normalize + SHA256 (und im kalten Cache den File-Read) nur einmal;
    // auch '' (Datei nicht lesbar) wird memoisiert. Gilt nur fuer den
    // DEFAULT-Radius. AMemo=nil faellt auf ContextHash(F) zurueck.
    // Verhaltensneutral: ContextHashFor ist deterministisch in
    // (Datei,Zeile) bei stabilem Datei-Inhalt - dieselbe Annahme, die der
    // bestehende gFileTextCache-Snapshot bereits macht.
    // AForceStat wird an ContextHashFor durchgereicht (siehe dort);
    // Baseline Write/Apply lassen den Default True, SARIF-Export gibt
    // False (Perf P3).
    class function ContextHashMemo(const F: TLeakFinding;
      AMemo: TDictionary<string, string>;
      AForceStat: Boolean = True): string; static;

    // E4 C (Nico-Entscheid 2026-11-14): fuellt AMemo fuer alle Funde vor,
    // DATEI FUER DATEI - die Zeilen einer Datei liegen nur so lange im
    // Text-Cache, bis alle ihre Funde gehasht sind, dann gibt
    // ReleaseCachedFileText sie frei. Danach liefert ContextHashMemo fuer
    // dieselben Funde reine Memo-Treffer ohne Datei-I/O. Bis dahin fuellte
    // jeder Hash-Lauf (SARIF, Baseline Write/Apply/Prepare) den Cache mit
    // dem Text JEDER Fund-Datei und liess ihn stehen (Realworld-Korpus:
    // ~0,6 GB im 32-Bit-Prozess).
    // Gruppiert wird in der Reihenfolge des ersten Auftretens je Dateiname
    // (stabil innerhalb der Datei) - die Liste darf beliebig sortiert sein,
    // jede Datei wird trotzdem einmal gelesen. Die Hash-Werte haengen nur an
    // (Datei, Zeile) und bleiben identisch.
    // ASkipKinds: Funde dieser Arten weder hashen noch zaehlen - die
    // Baseline uebergibt [fkFileReadError] (ihre Leser ueberspringen
    // Lesefehler ebenso), der SARIF-Export []. Result = Zahl der Funde mit
    // nicht-leerem Hash - dieselbe Zaehlung wie bisher in
    // TBaselineSet.ComputeContextHashes.
    class function PrefillContextHashMemo(AFindings: TObjectList<TLeakFinding>;
      AMemo: TDictionary<string, string>; AForceStat: Boolean;
      const ASkipKinds: TFindingKinds): Integer; static;

    // Der Schluessel, unter dem ContextHashMemo ablegt: LowerCase(Datei)
    // + '|' + Zeile. Oeffentlich, seit ein Aufrufer das Memo VORAB
    // befuellt und spaeter OHNE Datei-I/O darin nachschlagen will
    // (TBaselineSet - der Anzeige-Filter in EXE und IDE darf pro Fund
    // keine Datei lesen). Die Schluessel-Regel muss an EINER Stelle
    // stehen: ein zweiter Bauer, der '07' anders behandelt als '7',
    // traefe still daneben - der Nachschlag liefe ins Leere, und niemand
    // saehe etwas anderes als "matcht halt nicht".
    class function MemoKey(const F: TLeakFinding): string; static;

    // Die beiden Haelften derselben Regel, damit sie niemand nachbaut:
    //   MemoKeyFile   - Pfad       -> Datei-Anteil des Schluessels
    //   FileOfMemoKey - Schluessel -> Datei-Anteil zurueck
    // Gebraucht von TBaselineSet.RefreshContextHashesForFile: der
    // Watch-Nachzug muss die Eintraege ganzer DATEIEN wegwerfen und dafuer
    // beide Richtungen treffen - die zu leerenden Pfade kommen aus den
    // Funden, die Kandidaten aus den vorhandenen Schluesseln. Getrennt
    // wird am LETZTEN '|', weil die Zeile hinten steht.
    class function MemoKeyFile(const AFileName: string): string; static;
    class function FileOfMemoKey(const AMemoKey: string): string; static;

    // Normalisierungs-Helper (public fuer Tests):
    // Tabs -> Space, kollabiert Whitespace-Runs zu einem Space, trim,
    // verwirft leere Zeilen.
    class function Normalize(const Snippet: string): string; static;
  end;

implementation

// noinspection-file BeginEndRequired, CanBeStrictPrivate, ConcatToFormat, CyclomaticComplexity, GroupedDeclaration, MultipleExit, NestedTry, NilComparison, TooLongLine
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

uses
  System.Classes, System.Hash, System.StrUtils,
  uFileTextCache;

function CollapseWhitespace(const Line: string; Sb: TStringBuilder): string;
// '   a\tb   c ' -> 'a b c'
// Tabs zu Space, Runs kollabiert, leading + trailing WS weg.
// Sb wird vom Caller wiederverwendet (Performance: spart Allocation
// pro Zeile bei langen Snippet-Listen).
var
  i      : Integer;
  C      : Char;
  PrevWs : Boolean;
begin
  Sb.Clear;
  PrevWs := True;                        // suppress leading WS
  for i := 1 to Length(Line) do
  begin
    C := Line[i];
    if (C = ' ') or (C = #9) then
    begin
      if not PrevWs then Sb.Append(' ');
      PrevWs := True;
    end
    else
    begin
      Sb.Append(C);
      PrevWs := False;
    end;
  end;
  Result := TrimRight(Sb.ToString);
end;

class function TFindingFingerprint.Normalize(const Snippet: string): string;
// In: roher Snippet aus mehreren Zeilen
// Out: jede Zeile getrimmt + Whitespace-Runs auf 1 Space kollabiert,
//      leere Zeilen verworfen, Zeilen mit LF verbunden.
//
// Damit ist der Hash stabil gegen:
//   - Re-Indent (Leading-WS aendert sich)
//   - Tab/Space-Mix-Aenderung
//   - Trailing-WS-Cleanup
//   - Leerzeilen-Cleanup
//   - CRLF vs LF
// Perf P9 (Konzept_Performance25, 2026-07-19): direkter Ein-Pass-Split statt
// 2x TStringList + ToStringArray + Join pro Aufruf (~300-500k Aufrufe pro
// Korpus-Export). Byte-identisch zum frueheren TStringList.Text-Split:
// CR, LF und CRLF trennen Zeilen; Randfaelle (LF+CR, trailing Umbruch)
// erzeugen dort nur zusaetzliche LEERE Zeilen - und leere Zeilen werden
// hier ohnehin verworfen.
var
  OutSb : TStringBuilder;
  Sb    : TStringBuilder;
  i, n  : Integer;
  s     : Integer;
  Line  : string;
begin
  if Snippet = '' then Exit('');
  Sb    := TStringBuilder.Create;
  OutSb := TStringBuilder.Create;
  try
    n := Length(Snippet);
    i := 1;
    while i <= n do
    begin
      s := i;
      while (i <= n) and (Snippet[i] <> #10) and (Snippet[i] <> #13) do
        Inc(i);
      Line := CollapseWhitespace(Copy(Snippet, s, i - s), Sb);
      if Line <> '' then
      begin
        if OutSb.Length > 0 then OutSb.Append(#10);
        OutSb.Append(Line);
      end;
      // Zeilenumbruch konsumieren: CRLF zaehlt als EIN Umbruch.
      if (i <= n) and (Snippet[i] = #13) then
      begin
        Inc(i);
        if (i <= n) and (Snippet[i] = #10) then Inc(i);
      end
      else if (i <= n) and (Snippet[i] = #10) then
        Inc(i);
    end;
    Result := OutSb.ToString;
  finally
    OutSb.Free;
    Sb.Free;
  end;
end;

function LineToZeroIndex(LineNo: Integer): Integer; inline;
// 1-basierte Compiler/Editor-Zeilen -> 0-basierter TStringList-Index.
begin
  Result := LineNo - 1;
end;

class function TFindingFingerprint.ContextHashFor(const FileName: string;
  LineNo, Radius: Integer; AForceStat: Boolean): string;
var
  Lines     : TStringList;
  Cached    : Boolean;
  Sb        : TStringBuilder;
  i, Lo, Hi : Integer;
  Snippet   : string;
  Norm      : string;
begin
  Result := '';
  if (FileName = '') or (LineNo < 1) or (Radius < 0) then Exit;

  // AForceStat=True (Default): der contextHash MUSS auf dem AKTUELLEN
  // Datei-Inhalt rechnen - Baseline-Drift-Matching vergleicht Kontexte
  // UEBER Datei-Ueberschreibungen hinweg, auch ohne zwischenzeitliches
  // Cache-Clear (Kontrakt-Test: Baseline_MatchesViaContextHashAfterLine-
  // Drift). Nur der SARIF-Export im Scan-Prozess reicht False durch
  // (Perf P3) - dort sind die Dateien seit dem Einlesen unveraendert.
  Lines := AcquireLines(FileName, Cached, nil, AForceStat);
  if Lines = nil then Exit;
  try
    if Lines.Count = 0 then Exit;
    Lo := LineToZeroIndex(LineNo) - Radius;
    Hi := LineToZeroIndex(LineNo) + Radius;
    if Lo < 0 then Lo := 0;
    if Hi > Lines.Count - 1 then Hi := Lines.Count - 1;
    Sb := TStringBuilder.Create;
    try
      for i := Lo to Hi do
      begin
        if Sb.Length > 0 then Sb.Append(#10);
        Sb.Append(Lines[i]);
      end;
      Snippet := Sb.ToString;
    finally
      Sb.Free;
    end;
  finally
    ReleaseLines(Lines, Cached);
  end;

  Norm := Normalize(Snippet);
  if Norm = '' then Exit;
  Result := CONTEXT_HASH_VERSION + ':' +
            THashSHA2.GetHashString(Norm);
end;

class function TFindingFingerprint.ContextHash(const F: TLeakFinding;
  Radius: Integer): string;
var
  LineNo : Integer;
begin
  if F = nil then Exit('');
  if not TryStrToInt(F.LineNumber, LineNo) then LineNo := 0;
  Result := ContextHashFor(F.FileName, LineNo, Radius);
end;

class function TFindingFingerprint.MemoKeyFile(
  const AFileName: string): string;
// Datei-Anteil des Schluessels. LowerCase auf den Pfad: Windows-FS ist
// case-insensitiv, gleiche Datei in anderer Schreibweise soll nicht
// doppelt gelesen werden.
begin
  Result := LowerCase(AFileName);
end;

class function TFindingFingerprint.FileOfMemoKey(
  const AMemoKey: string): string;
// Rueckweg: Schluessel -> Datei-Anteil. Getrennt wird am LETZTEN '|' -
// die Zeile steht hinten. Kein '|' im Schluessel (leerer String, fremdes
// Format) -> '' statt eines halben Pfads: ein leerer Datei-Anteil trifft
// beim Aufrufer nichts, ein halber koennte falsch treffen.
var
  P : Integer;
begin
  P := LastDelimiter('|', AMemoKey);
  if P <= 0 then Exit('');
  Result := Copy(AMemoKey, 1, P - 1);
end;

class function TFindingFingerprint.MemoKey(const F: TLeakFinding): string;
// Key-Bildung: LineNumber wird wie in ContextHash geparst (unparsbar -> 0,
// liefert dann wie bisher ''), damit '7' und '07' denselben Eintrag
// treffen. Der Datei-Anteil kommt aus MemoKeyFile, damit ein Aufrufer, der
// nur einen PFAD hat, denselben Anteil bilden kann.
var
  LineNo : Integer;
begin
  if F = nil then Exit('');
  if not TryStrToInt(F.LineNumber, LineNo) then LineNo := 0;
  Result := MemoKeyFile(F.FileName) + '|' + IntToStr(LineNo);
end;

class function TFindingFingerprint.ContextHashMemo(const F: TLeakFinding;
  AMemo: TDictionary<string, string>; AForceStat: Boolean): string;
// Perf (2026-07-05): P3 ContextHash-Memo - siehe Interface-Kommentar.
// Der Schluessel kommt aus MemoKey, damit ein Vorab-Befueller und ein
// spaeterer Nachschlager dieselbe Regel benutzen.
var
  LineNo : Integer;
  Key    : string;
begin
  if F = nil then Exit('');
  if AMemo = nil then Exit(ContextHash(F));
  Key := MemoKey(F);
  if AMemo.TryGetValue(Key, Result) then Exit;
  if not TryStrToInt(F.LineNumber, LineNo) then LineNo := 0;
  Result := ContextHashFor(F.FileName, LineNo, CONTEXT_HASH_RADIUS, AForceStat);
  AMemo.Add(Key, Result);
end;

function GroupFindingsByFile(AFindings: TObjectList<TLeakFinding>;
  const ASkipKinds: TFindingKinds; AGroupFile: TList<string>;
  AGroupCount: TList<Integer>): TArray<Integer>;
// E4 C: Zaehlsortierung fuer PrefillContextHashMemo (s. dort). Fuellt
// AGroupFile/AGroupCount mit Datei und Fundzahl je Gruppe - in der
// Reihenfolge des ersten Auftretens - und liefert die Fund-Indizes Gruppe
// fuer Gruppe, innerhalb einer Gruppe in Listenreihenfolge. nil-Funde und
// Funde einer Art aus ASkipKinds fehlen.
var
  GroupOf : TDictionary<string, Integer>;
  Member  : TArray<Integer>;   // Gruppe je Fund, -1 = uebersprungen
  Start   : TArray<Integer>;   // naechster freier Platz je Gruppe in Result
  F       : TLeakFinding;
  i, g, k : Integer;
begin
  SetLength(Member, AFindings.Count);
  GroupOf := TDictionary<string, Integer>.Create;
  try
    // 1) Gruppe je Fund, in der Reihenfolge des ersten Auftretens.
    for i := 0 to AFindings.Count - 1 do
    begin
      Member[i] := -1;
      F := AFindings[i];
      if (F = nil) or (F.Kind in ASkipKinds) then Continue;
      if not GroupOf.TryGetValue(F.FileName, g) then
      begin
        g := AGroupFile.Count;
        GroupOf.Add(F.FileName, g);
        AGroupFile.Add(F.FileName);
        AGroupCount.Add(0);
      end;
      Member[i] := g;
      AGroupCount[g] := AGroupCount[g] + 1;
    end;
  finally
    GroupOf.Free;
  end;
  // 2) Praefixsummen, dann stabil einsortieren.
  SetLength(Start, AGroupFile.Count);
  k := 0;
  for g := 0 to AGroupFile.Count - 1 do
  begin
    Start[g] := k;
    Inc(k, AGroupCount[g]);
  end;
  SetLength(Result, k);
  for i := 0 to AFindings.Count - 1 do
  begin
    g := Member[i];
    if g < 0 then Continue;
    Result[Start[g]] := i;
    Start[g] := Start[g] + 1;
  end;
end;

class function TFindingFingerprint.PrefillContextHashMemo(
  AFindings: TObjectList<TLeakFinding>; AMemo: TDictionary<string, string>;
  AForceStat: Boolean; const ASkipKinds: TFindingKinds): Integer;
// E4 C - s. Interface. Zaehlsortierung nach Datei statt Sortieren
// (GroupFindingsByFile): die Gruppen entstehen in der Reihenfolge des ersten
// Auftretens, innerhalb einer Gruppe bleibt die Listenreihenfolge. Speicher:
// zwei Integer je Fund plus ein Eintrag je Datei - KEIN Schluessel-String je
// Fund (bei 770.000 Funden waeren das ~150 MB gewesen, genau was diese
// Routine sparen soll). Der Dateiname dient unveraendert als
// Gruppenschluessel (dieselbe String-Instanz, keine Kopie); zwei
// Schreibweisen derselben Datei werden zwei Gruppen - die Datei wird dann
// zweimal gelesen, die Hashes bleiben gleich (der Memo-Schluessel faltet die
// Schreibweise selbst).
var
  GroupFile  : TList<string>;
  GroupCount : TList<Integer>;
  Order      : TArray<Integer>;   // Fund-Indizes, Gruppe fuer Gruppe
  Hash       : string;
  g, j, k    : Integer;
begin
  Result := 0;
  if (AFindings = nil) or (AMemo = nil) then Exit;
  GroupFile  := TList<string>.Create;
  GroupCount := TList<Integer>.Create;
  try
    Order := GroupFindingsByFile(AFindings, ASkipKinds, GroupFile, GroupCount);
    // Datei fuer Datei hashen, danach ihren Text freigeben. Die Gruppen
    // liegen in Order hintereinander - k laeuft einfach durch.
    k := 0;
    for g := 0 to GroupFile.Count - 1 do
    begin
      for j := 1 to GroupCount[g] do
      begin
        Hash := ContextHashMemo(AFindings[Order[k]], AMemo, AForceStat);
        if Hash <> '' then
          Inc(Result);
        Inc(k);
      end;
      ReleaseCachedFileText(GroupFile[g]);
    end;
  finally
    GroupCount.Free;
    GroupFile.Free;
  end;
end;

end.
