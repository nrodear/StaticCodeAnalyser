unit uProjectDesignerFacts;

// Faktenmodell, Leser und Regeln der Projektdatei-Familie SCA209-SCA217
// (Konzept_ProjektFormEintraege_2026-12-11, Handtest H1 in RAD Studio 13).
//
// WARUM EINE EIGENE, REINE UNIT: die Regeln lesen .dpr/.dpk, .dproj, .pas
// und .dfm/.fmx eines ganzen Projekts und vergleichen sie miteinander. Das
// ist kein Pro-Datei-Detektor (AnalyzeUnit sieht nur die gescannte Datei),
// sondern laeuft wie SCA194/195 aus dem Projekt-Zweig von uEngineApi. Die
// Unit haengt nur an SysUtils/Classes/Generics.Collections - kein
// uSCAConsts, kein uMethodd12, kein VCL/Winapi -, damit der FPC-Pruefstand
// sie samt Tests uebersetzt und der Linux-Bau mitlaeuft. Die Bruecke zu
// TLeakFinding (Kinds, Schwere, Gating) liegt in uProjectDesignerRefs.
//
// Belegtes Format (RAD Studio 13, Nicos Beispielprojekt):
//   .dpr    Unit1 in 'Unit1.pas' {Form1},
//           Unit2 in 'Unit2.pas' {Frame2: TFrame},
//           Unit3 in 'Unit3.pas' {DataModule3: TDataModule},
//   .dproj  <DCCReference Include="Unit2.pas">
//               <Form>Frame2</Form>
//               <FormType>dfm</FormType>
//               <DesignClass>TFrame</DesignClass>
//           </DCCReference>
// Der Name im Kommentar ist der Name der DFM-Wurzel, der Teil hinter ':'
// die Designer-Basisklasse; bei Formularen fehlt er (und <DesignClass>).
//
// Ergebnis H1 (Konzept 6a), auf dem die Regeln stehen:
//   * Die .dpr fuehrt: fehlt dort der Kommentar, haelt die IDE die Unit
//     fuer eine reine Unit, auch wenn die .dproj den Designer nennt.
//   * Eine fehlende .dproj-Angabe repariert die IDE beim Speichern aus der
//     .dpr; widerspricht <DesignClass> der .dpr, gewinnt die .dproj.
//   * Falsche .dpr-Eintraege breiten sich beim Speichern in die .dproj aus.
//   * Unit nur in der .dproj: die IDE loescht sie still; nur in der .dpr:
//     die IDE ergaenzt die DCCReference.
//
// Ground Truth je Unit:
//   * Designer: .dfm/.fmx neben der .pas, deren Wurzelklasse die .pas
//     deklariert ODER die {$R *.dfm} traegt. Eine DFM, die zu keiner
//     Klasse der Unit passt und nicht eingebunden ist, ist ein Rest und
//     loest keine Regel aus (sonst meldete A1 "Eintrag fehlt" fuer eine
//     verwaiste Datei).
//   * Wurzelname: erste Zeile der DFM (object|inherited|inline Name: Klasse),
//     binaere DFMs ueber ObjectBinaryToText.
//   * Art: Klassenkette der Wurzelklasse ueber die Klassen ALLER
//     Projekt-Units; endet sie bei TForm/TCustomForm, TFrame/TCustomFrame
//     oder TDataModule, ist die Art bekannt. Endet sie bei einer fremden
//     Basis (TcxForm, TService, TWebModule ...), ist sie unbekannt: dann
//     melden nur die Regeln "Eintrag fehlt", nie "Art falsch" (Konzept
//     4.3; ein Name wie TMyBaseForm ist kein Beweis).
//
// Lexik: Kommentare und Strings zaehlen nie als Code. Der {...}-Kommentar
// hinter "in '...'" ist der einzige Kommentar, den der .dpr-Leser auswertet
// - er ist dort Daten der IDE, nicht Code. Bedingte Uses-Eintraege
// ({$IFDEF}) zaehlen in beiden Zweigen (wie TDetectorUtils.UsesNamesOfText).
// {$I}-Dateien werden nicht gelesen.

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections;

type
  // dkUnknown: Designer vorhanden, Basis nicht aufloesbar.
  TDesignerKind = (dkUnknown, dkForm, dkFrame, dkDataModule);

  // Eine Regel je Eintrag; die Zuordnung zu TFindingKind (SCA209-217)
  // macht uProjectDesignerRefs.
  TProjRefRule = (
    prDprEntry,          // SCA209 .dpr-Kommentar fehlt / falsch
    prDprSuperfluous,    // SCA210 .dpr-Kommentar ueberfluessig
    prDprojEntry,        // SCA211 .dproj-Angabe fehlt / widerspricht
    prDprojSuperfluous,  // SCA212 .dproj-Angabe ueberfluessig
    prResourceMissing,   // SCA213 {$R *.dfm} fehlt
    prFrameUnit,         // SCA214 eingebetteter Frame ohne Projekt-Unit
    prAncestorUnit,      // SCA215 Vorfahr einer geerbten Form fehlt
    prUnitListMismatch,  // SCA216 Unit nur in .dpr oder nur in .dproj
    prCreateForm         // SCA217 CreateForm fuer Frame / Klasse ohne Eintrag
  );

  TProjRefIssue = record
    Rule     : TProjRefRule;
    FileName : string;
    Line     : Integer;
    Col      : Integer;
    Msg      : string;
    Variant  : string;
    // True: Hint statt der Regel-Schwere (SCA211 heals-on-save, SCA216
    // only-in-dpr) - die IDE repariert diese Faelle beim Speichern selbst.
    IsHint   : Boolean;
  end;

  TPasTokKind = (ptIdent, ptString, ptNumber, ptSymbol, ptComment, ptDirective);

  TPasTok = record
    Kind : TPasTokKind;
    // ptIdent ohne fuehrendes '&'; ptComment der ganze Kommentar samt
    // Klammern; ptDirective der Inhalt ohne Klammern ('$R *.dfm').
    Text : string;
    Line : Integer;
    Col  : Integer;
  end;

  // Ein Eintrag der uses- (.dpr) bzw. contains-Klausel (.dpk).
  TDprEntry = record
    UnitName    : string;
    InPath      : string;    // '' ohne in-Klausel
    HasComment  : Boolean;
    CommentText : string;    // '{Frame2: TFrame}'
    CommentName : string;    // 'Frame2'
    CommentKind : string;    // 'TFrame', '' bei Formularen
    Line        : Integer;
    Col         : Integer;
    CommentLine : Integer;
    CommentCol  : Integer;
  end;

  TDprCreateForm = record
    ClassName : string;
    VarName   : string;
    Line      : Integer;
    Col       : Integer;
  end;

  TDprojRef = record
    Include        : string;
    HasForm        : Boolean;
    HasFormType    : Boolean;
    HasDesignClass : Boolean;
    Form           : string;
    FormType       : string;
    DesignClass    : string;
    Line           : Integer;   // Zeile von '<DCCReference'
  end;

  TDfmHeader = record
    Ok        : Boolean;
    Keyword   : string;   // lowercase: object / inherited / inline
    Name      : string;
    ClassName : string;
  end;

  TDfmInline = record
    Name      : string;
    ClassName : string;
    Line      : Integer;  // 0 bei binaeren DFMs
  end;

  TPasClassDecl = record
    Name   : string;
    Parent : string;   // letzter Teil eines qualifizierten Namens
    Line   : Integer;
  end;

  TPasFacts = class
  public
    HasDfmRes   : Boolean;   // {$R ...dfm} (auch *.DFM, Unit1.dfm)
    HasFmxRes   : Boolean;
    HasOtherRes : Boolean;   // .xfm/.nfm/.lfm - andere Formdatei-Endungen
    HasInclude  : Boolean;   // {$I datei} - Inhalt ungelesen
    ImplLine    : Integer;   // 0 = kein implementation-Teil gefunden
    ClassDecls  : TDictionary<string, TPasClassDecl>;  // lowercase Name
    UsesNames   : TStringList;                         // wie geschrieben
    constructor Create;
    destructor Destroy; override;
    function DeclaresClass(const AName: string): Boolean;
  end;

  TDesignerUnitFacts = class
  public
    UnitName     : string;
    PasPath      : string;
    PasExists    : Boolean;
    Pas          : TPasFacts;     // nil, wenn die .pas fehlt
    FormPath     : string;        // '' ohne .dfm/.fmx daneben
    FormType     : string;        // 'dfm' / 'fmx'
    Header       : TDfmHeader;
    Inlines      : TList<TDfmInline>;
    RootDeclared : Boolean;
    HasDesigner  : Boolean;
    Kind         : TDesignerKind;
    InMain       : Boolean;
    MainEntry    : TDprEntry;
    InDproj      : Boolean;
    DprojRef     : TDprojRef;
    // ignore.txt: keine Regel spricht ueber diese Unit.
    Ignored      : Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

  TPathPredicate = function(const APath: string): Boolean of object;

  TProjectDesignerFacts = class
  public
    // Bytes -> Text: UTF-8-/UTF-16-BOM, sonst UTF-8 wenn gueltig, sonst
    // ANSI. Die BOM faellt weg - Zeilen zaehlen ab dem ersten Zeichen.
    class function DecodeBytes(const ABytes: TBytes): string; static;
    class function ReadTextFile(const APath: string; out AText: string): Boolean; static;
    class procedure Tokenize(const AText: string; AToks: TList<TPasTok>); static;
    // AClauseWord: 'uses' (.dpr) oder 'contains' (.dpk). ACreateForms darf
    // nil sein.
    class procedure ParseMainText(const AText, AClauseWord: string;
      AEntries: TList<TDprEntry>; ACreateForms: TList<TDprCreateForm>); static;
    class procedure ParseDprojText(const AText: string;
      ARefs: TList<TDprojRef>; out AMainSource: string); static;
    class procedure ParseDfmText(const AText: string; out AHeader: TDfmHeader;
      AInlines: TList<TDfmInline>); static;
    class function ReadDfmFile(const APath: string; out AHeader: TDfmHeader;
      AInlines: TList<TDfmInline>): Boolean; static;
    class procedure ParsePasText(const AText: string; AFacts: TPasFacts); static;
    // .dfm bzw. .fmx neben der .pas ('' ohne); AFormType 'dfm'/'fmx'.
    class function FormFileOf(const APasPath: string; out AFormType: string): string; static;
    // SCA213 fuer EINE Unit (kein Projekt noetig): True + AIssue, wenn
    // neben der .pas eine .dfm/.fmx liegt, deren Wurzelklasse die Unit
    // deklariert, und keine Formdatei-Ressource eingebunden wird.
    class function CheckResourceMissing(const APasPath, APasText: string;
      out AIssue: TProjRefIssue): Boolean; static;
    // SCA209-212 und SCA214-217 fuer eine .dproj (mit der .dpr/.dpk aus
    // <MainSource> bzw. gleichnamig). Funde nach Datei, Zeile, Regel
    // sortiert. AIsIgnored (opt.) blendet Units aus (ignore.txt).
    class procedure AnalyzeProject(const AProjectFile: string;
      AIssues: TList<TProjRefIssue>; AIsIgnored: TPathPredicate = nil); static;
    // Art aus einer Angabe ('' / TForm -> Formular, TFrame, TDataModule;
    // alles andere unbekannt).
    class function KindOfClaim(const AClaim: string): TDesignerKind; static;
  end;

implementation

uses
  System.Math,
  uCrashDiag;   // TPathCase.OnDisk, SourceAnsiEncoding (Linux-Paritaet)

const
  MAX_CHAIN = 32;

// ---------------------------------------------------------------------------
// Hilfen
// ---------------------------------------------------------------------------

function IsIdentStart(C: Char): Boolean;
begin
  // Nicht-ASCII-Buchstaben duerfen in Delphi-Bezeichnern stehen (SCA207).
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or
            (C = '_') or (Ord(C) >= $80);
end;

function IsIdentChar(C: Char): Boolean;
begin
  Result := IsIdentStart(C) or ((C >= '0') and (C <= '9'));
end;

function NormPath(const APath: string): string;
begin
  // Projektdateien schreiben '\'; unter Linux traegt der Pfad '/'.
  Result := StringReplace(APath, '\', PathDelim, [rfReplaceAll]);
  Result := StringReplace(Result, '/', PathDelim, [rfReplaceAll]);
end;

function JoinPath(const ADir, ARel: string): string;
begin
  // OnDisk: unter Linux die Schreibweise der Platte (die .dproj schreibt,
  // wie sie will); unter Windows die Identitaet.
  Result := TPathCase.OnDisk(
    ExpandFileName(IncludeTrailingPathDelimiter(ADir) + NormPath(ARel)));
end;

function UnitKey(const AName: string): string;
begin
  Result := LowerCase(Trim(AName));
end;

function LastSegment(const AName: string): string;
var
  P : Integer;
begin
  Result := AName;
  P := LastDelimiter('.', Result);
  if P > 0 then
    Result := Copy(Result, P + 1, MaxInt);
end;

function IsValidUtf8(const B: TBytes; AStart: Integer): Boolean;
var
  i, n, Need : Integer;
  C          : Byte;
begin
  Result := False;
  i := AStart;
  n := Length(B);
  while i < n do
  begin
    C := B[i];
    if C < $80 then begin Inc(i); Continue; end;
    if (C and $E0) = $C0 then Need := 1
    else if (C and $F0) = $E0 then Need := 2
    else if (C and $F8) = $F0 then Need := 3
    else Exit;
    Inc(i);
    while Need > 0 do
    begin
      if (i >= n) or ((B[i] and $C0) <> $80) then Exit;
      Inc(i);
      Dec(Need);
    end;
  end;
  Result := True;
end;

function XmlDecode(const S: string): string;
begin
  Result := StringReplace(S, '&lt;', '<', [rfReplaceAll]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll]);
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll]);
  Result := StringReplace(Result, '&apos;', '''', [rfReplaceAll]);
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll]);
end;

// ---------------------------------------------------------------------------
// TPasFacts / TDesignerUnitFacts
// ---------------------------------------------------------------------------

constructor TPasFacts.Create;
begin
  inherited Create;
  ClassDecls := TDictionary<string, TPasClassDecl>.Create;
  UsesNames := TStringList.Create;
end;

destructor TPasFacts.Destroy;
begin
  UsesNames.Free;
  ClassDecls.Free;
  inherited;
end;

function TPasFacts.DeclaresClass(const AName: string): Boolean;
begin
  Result := (AName <> '') and ClassDecls.ContainsKey(LowerCase(AName));
end;

constructor TDesignerUnitFacts.Create;
begin
  inherited Create;
  Inlines := TList<TDfmInline>.Create;
  Kind := dkUnknown;
end;

destructor TDesignerUnitFacts.Destroy;
begin
  Inlines.Free;
  Pas.Free;
  inherited;
end;

// ---------------------------------------------------------------------------
// Lesen
// ---------------------------------------------------------------------------

class function TProjectDesignerFacts.DecodeBytes(const ABytes: TBytes): string;
var
  n : Integer;
begin
  n := Length(ABytes);
  if n = 0 then Exit('');
  if (n >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
    Exit(TEncoding.UTF8.GetString(ABytes, 3, n - 3));
  if (n >= 2) and (ABytes[0] = $FF) and (ABytes[1] = $FE) then
    Exit(TEncoding.Unicode.GetString(ABytes, 2, n - 2));
  if (n >= 2) and (ABytes[0] = $FE) and (ABytes[1] = $FF) then
    Exit(TEncoding.BigEndianUnicode.GetString(ABytes, 2, n - 2));
  if IsValidUtf8(ABytes, 0) then
    Result := TEncoding.UTF8.GetString(ABytes)
  else
    // Windows unveraendert; POSIX: TEncoding.ANSI haengt dort an der
    // Locale - dieselbe CP-1252-Lesart wie der Scan (E5).
    Result := {$IFDEF MSWINDOWS}TEncoding.ANSI{$ELSE}SourceAnsiEncoding{$ENDIF}.GetString(ABytes);
end;

function ReadBytes(const APath: string; out ABytes: TBytes): Boolean;
var
  FS : TFileStream;
begin
  Result := False;
  SetLength(ABytes, 0);
  if not FileExists(APath) then Exit;
  try
    FS := TFileStream.Create(APath, fmOpenRead or fmShareDenyWrite);
    try
      SetLength(ABytes, FS.Size);
      if Length(ABytes) > 0 then
        FS.ReadBuffer(ABytes[0], Length(ABytes));
      Result := True;
    finally
      FS.Free;
    end;
  except
    // Gesperrte oder verschwundene Datei: die Regel schweigt fuer sie,
    // statt den Projekt-Scan abzubrechen. Nur Stream-Fehler - Speicher-
    // und Stapelfehler gehen weiter.
    on EStreamError do Result := False;
    on EInOutError do Result := False;
  end;
end;

class function TProjectDesignerFacts.ReadTextFile(const APath: string;
  out AText: string): Boolean;
var
  B : TBytes;
begin
  AText := '';
  Result := ReadBytes(APath, B);
  if Result then
    AText := DecodeBytes(B);
end;

class procedure TProjectDesignerFacts.Tokenize(const AText: string;
  AToks: TList<TPasTok>);
var
  i, n, Line, LineStart : Integer;
  StartI, StartLine, StartCol : Integer;
  C : Char;
  T : TPasTok;

  procedure NewLineAt(var AIdx: Integer);
  begin
    // CRLF, LF und CR allein zaehlen je als ein Zeilenwechsel.
    if (AText[AIdx] = #13) and (AIdx < n) and (AText[AIdx + 1] = #10) then
      Inc(AIdx);
    Inc(Line);
    LineStart := AIdx + 1;
    Inc(AIdx);
  end;

  procedure Add(AKind: TPasTokKind; const AStr: string);
  begin
    T.Kind := AKind;
    T.Text := AStr;
    T.Line := StartLine;
    T.Col := StartCol;
    AToks.Add(T);
  end;

  // Laeuft bis AClose (eingeschlossen) und zaehlt die Zeilenwechsel.
  procedure SkipUntil(const AClose: string);
  begin
    while i <= n do
    begin
      if (AText[i] = AClose[1]) and
         ((Length(AClose) = 1) or ((i < n) and (AText[i + 1] = AClose[2]))) then
      begin
        Inc(i, Length(AClose));
        Exit;
      end;
      if (AText[i] = #13) or (AText[i] = #10) then
        NewLineAt(i)
      else
        Inc(i);
    end;
  end;

  function RestOfLineBlank(AIdx: Integer): Boolean;
  begin
    while (AIdx <= n) and (AText[AIdx] <> #13) and (AText[AIdx] <> #10) do
    begin
      if AText[AIdx] > ' ' then Exit(False);
      Inc(AIdx);
    end;
    Result := True;
  end;

begin
  n := Length(AText);
  i := 1;
  Line := 1;
  LineStart := 1;
  while i <= n do
  begin
    C := AText[i];
    if (C = #13) or (C = #10) then
    begin
      NewLineAt(i);
      Continue;
    end;
    if C <= ' ' then
    begin
      Inc(i);
      Continue;
    end;
    StartI := i;
    StartLine := Line;
    StartCol := i - LineStart + 1;
    if (C = '/') and (i < n) and (AText[i + 1] = '/') then
    begin
      // Zeilenkommentar: fuer keinen Leser von Belang, kein Token.
      while (i <= n) and (AText[i] <> #13) and (AText[i] <> #10) do Inc(i);
      Continue;
    end;
    if C = '{' then
    begin
      Inc(i);
      SkipUntil('}');
      if (StartI < n) and (AText[StartI + 1] = '$') then
        Add(ptDirective, Copy(AText, StartI + 1, i - StartI - 2))
      else
        Add(ptComment, Copy(AText, StartI, i - StartI));
      Continue;
    end;
    if (C = '(') and (i < n) and (AText[i + 1] = '*') then
    begin
      Inc(i, 2);
      SkipUntil('*)');
      if (StartI + 2 <= n) and (AText[StartI + 2] = '$') then
        Add(ptDirective, Copy(AText, StartI + 2, i - StartI - 4))
      else
        Add(ptComment, Copy(AText, StartI, i - StartI));
      Continue;
    end;
    if C = '''' then
    begin
      // Delphi-12-Mehrzeilenstring: ''' am Zeilenende oeffnet, die naechste
      // ''' schliesst. Sonst gewoehnliches Literal mit ''-Escape, endet
      // spaetestens am Zeilenende.
      if (i + 2 <= n) and (AText[i + 1] = '''') and (AText[i + 2] = '''') and
         RestOfLineBlank(i + 3) then
      begin
        Inc(i, 3);
        while i <= n do
        begin
          if (AText[i] = '''') and (i + 2 <= n) and (AText[i + 1] = '''') and
             (AText[i + 2] = '''') then
          begin
            Inc(i, 3);
            Break;
          end;
          if (AText[i] = #13) or (AText[i] = #10) then NewLineAt(i) else Inc(i);
        end;
        Add(ptString, '');
        Continue;
      end;
      Inc(i);
      while (i <= n) and (AText[i] <> #13) and (AText[i] <> #10) do
      begin
        if AText[i] = '''' then
        begin
          if (i < n) and (AText[i + 1] = '''') then
            Inc(i, 2)
          else
          begin
            Inc(i);
            Break;
          end;
        end
        else
          Inc(i);
      end;
      // Text ohne die Hochkommas, '' -> '.
      Add(ptString, StringReplace(Copy(AText, StartI + 1,
        Max(0, i - StartI - 2)), '''''', '''', [rfReplaceAll]));
      Continue;
    end;
    if C = '#' then
    begin
      Inc(i);
      while (i <= n) and (IsIdentChar(AText[i]) or (AText[i] = '$')) do Inc(i);
      Add(ptString, '');
      Continue;
    end;
    if (C = '&') and (i < n) and IsIdentStart(AText[i + 1]) then
    begin
      Inc(i);
      StartI := i;
    end;
    if IsIdentStart(AText[i]) then
    begin
      while (i <= n) and IsIdentChar(AText[i]) do Inc(i);
      Add(ptIdent, Copy(AText, StartI, i - StartI));
      Continue;
    end;
    if ((C >= '0') and (C <= '9')) or (C = '$') then
    begin
      Inc(i);
      while (i <= n) and IsIdentChar(AText[i]) do Inc(i);
      Add(ptNumber, Copy(AText, StartI, i - StartI));
      Continue;
    end;
    Inc(i);
    Add(ptSymbol, C);
  end;
end;

function IsIdent(const T: TPasTok; const AWord: string): Boolean;
begin
  Result := (T.Kind = ptIdent) and SameText(T.Text, AWord);
end;

function IsSym(const T: TPasTok; const ASym: string): Boolean;
begin
  Result := (T.Kind = ptSymbol) and (T.Text = ASym);
end;

// Zerlegt '{Frame2: TFrame}' in Name und Art. Leerzeichen um ':' sind
// erlaubt; ein leerer Name bleibt leer.
procedure SplitDesignerComment(const AComment: string; out AName, AKind: string);
var
  S : string;
  P : Integer;
begin
  S := AComment;
  if (S <> '') and (S[1] = '{') then Delete(S, 1, 1);
  if (S <> '') and (S[Length(S)] = '}') then Delete(S, Length(S), 1);
  P := Pos(':', S);
  if P > 0 then
  begin
    AName := Trim(Copy(S, 1, P - 1));
    AKind := Trim(Copy(S, P + 1, MaxInt));
  end
  else
  begin
    AName := Trim(S);
    AKind := '';
  end;
end;

class procedure TProjectDesignerFacts.ParseMainText(const AText,
  AClauseWord: string; AEntries: TList<TDprEntry>;
  ACreateForms: TList<TDprCreateForm>);
var
  Toks : TList<TPasTok>;
  i, k : Integer;
  E    : TDprEntry;
  CF   : TDprCreateForm;
  Name : string;
  ClauseEnd : Integer;

  // Naechstes Token ab AIdx, das weder Kommentar noch Direktive ist.
  function NextCode(AIdx: Integer): Integer;
  begin
    Result := AIdx;
    while (Result < Toks.Count) and
          (Toks[Result].Kind in [ptComment, ptDirective]) do
      Inc(Result);
  end;

begin
  Toks := TList<TPasTok>.Create;
  try
    Tokenize(AText, Toks);
    // Erste Klausel (uses in der .dpr, contains in der .dpk). Die .dpr hat
    // genau eine uses-Klausel direkt hinter 'program X;'.
    i := 0;
    while (i < Toks.Count) and not IsIdent(Toks[i], AClauseWord) do Inc(i);
    ClauseEnd := Toks.Count;
    if i < Toks.Count then
    begin
      Inc(i);
      while i < Toks.Count do
      begin
        i := NextCode(i);
        if i >= Toks.Count then Break;
        if IsSym(Toks[i], ';') then
        begin
          ClauseEnd := i + 1;
          Break;
        end;
        if IsSym(Toks[i], ',') then begin Inc(i); Continue; end;
        if Toks[i].Kind <> ptIdent then begin Inc(i); Continue; end;
        E := Default(TDprEntry);
        E.Line := Toks[i].Line;
        E.Col := Toks[i].Col;
        Name := Toks[i].Text;
        Inc(i);
        // Gepunkteter Name: Vcl.Forms, My.Unit.
        while (i + 1 < Toks.Count) and IsSym(Toks[i], '.') and
              (Toks[i + 1].Kind = ptIdent) do
        begin
          Name := Name + '.' + Toks[i + 1].Text;
          Inc(i, 2);
        end;
        E.UnitName := Name;
        k := NextCode(i);
        if (k < Toks.Count) and IsIdent(Toks[k], 'in') then
        begin
          k := NextCode(k + 1);
          if (k < Toks.Count) and (Toks[k].Kind = ptString) then
          begin
            E.InPath := Toks[k].Text;
            i := k + 1;
            // Der Designer-Kommentar steht zwischen Pfad und ',' bzw. ';'.
            // Nur {..}-Kommentare - die IDE schreibt keine anderen.
            while (i < Toks.Count) and (Toks[i].Kind in [ptComment, ptDirective]) do
            begin
              if (not E.HasComment) and (Toks[i].Kind = ptComment) and
                 (Copy(Toks[i].Text, 1, 1) = '{') then
              begin
                E.HasComment := True;
                E.CommentText := Toks[i].Text;
                E.CommentLine := Toks[i].Line;
                E.CommentCol := Toks[i].Col;
                SplitDesignerComment(E.CommentText, E.CommentName, E.CommentKind);
              end;
              Inc(i);
            end;
          end;
        end;
        AEntries.Add(E);
      end;
    end;

    if ACreateForms = nil then Exit;
    // Application.CreateForm(TForm1, Form1) im Programmrumpf. Gesucht wird
    // jedes 'CreateForm' mit '(' Klasse ',' Variable - der Empfaenger
    // (Application oder ein eigener) spielt keine Rolle.
    i := ClauseEnd;
    while i < Toks.Count do
    begin
      if IsIdent(Toks[i], 'CreateForm') and (i + 1 < Toks.Count) and
         IsSym(Toks[i + 1], '(') then
      begin
        CF := Default(TDprCreateForm);
        CF.Line := Toks[i].Line;
        CF.Col := Toks[i].Col;
        k := i + 2;
        while (k < Toks.Count) and (Toks[k].Kind = ptIdent) do
        begin
          CF.ClassName := Toks[k].Text;   // letzter Teil eines Unit1.TForm1
          if (k + 1 < Toks.Count) and IsSym(Toks[k + 1], '.') then
            Inc(k, 2)
          else
          begin
            Inc(k);
            Break;
          end;
        end;
        if (CF.ClassName <> '') and (k + 1 < Toks.Count) and
           IsSym(Toks[k], ',') and (Toks[k + 1].Kind = ptIdent) then
        begin
          CF.VarName := Toks[k + 1].Text;
          ACreateForms.Add(CF);
        end;
      end;
      Inc(i);
    end;
  finally
    Toks.Free;
  end;
end;

// Ersetzt Kommentare und CDATA durch Leerraum, Zeilenwechsel bleiben -
// so stimmen die Zeilennummern, und ein auskommentierter DCCReference
// zaehlt nicht.
function BlankXmlComments(const S: string): string;
var
  i, j : Integer;

  procedure BlankRange(AFrom, ATo: Integer);
  var
    k : Integer;
  begin
    for k := AFrom to ATo do
      if (Result[k] <> #13) and (Result[k] <> #10) then
        Result[k] := ' ';
  end;

begin
  Result := S;
  i := 1;
  while i <= Length(Result) do
  begin
    if Copy(Result, i, 4) = '<!--' then
    begin
      j := Pos('-->', Copy(Result, i + 4, MaxInt));
      if j = 0 then j := Length(Result) - i + 1 else j := j + 4 + 2;
      BlankRange(i, Min(Length(Result), i + j - 1));
      Inc(i, j);
    end
    else if Copy(Result, i, 9) = '<![CDATA[' then
    begin
      j := Pos(']]>', Copy(Result, i + 9, MaxInt));
      if j = 0 then j := Length(Result) - i + 1 else j := j + 9 + 2;
      BlankRange(i, Min(Length(Result), i + j - 1));
      Inc(i, j);
    end
    else
      Inc(i);
  end;
end;

function LineAt(const S: string; APos: Integer): Integer;
var
  i : Integer;
begin
  Result := 1;
  for i := 1 to APos - 1 do
    if (S[i] = #10) or ((S[i] = #13) and ((i = Length(S)) or (S[i + 1] <> #10))) then
      Inc(Result);
end;

// Wert eines Attributs im Start-Tag (doppelte oder einfache Anfuehrung).
function AttrValue(const ATag, AName: string): string;
var
  L, P, Q : Integer;
  QC      : Char;
  S       : string;
begin
  Result := '';
  L := Length(AName);
  P := 1;
  S := LowerCase(ATag);
  while P <= Length(S) do
  begin
    Q := Pos(LowerCase(AName), Copy(S, P, MaxInt));
    if Q = 0 then Exit;
    P := P + Q - 1;
    if (P > 1) and IsIdentChar(S[P - 1]) then begin Inc(P, L); Continue; end;
    Inc(P, L);
    while (P <= Length(S)) and (S[P] <= ' ') do Inc(P);
    if (P > Length(S)) or (S[P] <> '=') then Continue;
    Inc(P);
    while (P <= Length(S)) and (S[P] <= ' ') do Inc(P);
    if (P > Length(S)) or ((S[P] <> '"') and (S[P] <> '''')) then Exit;
    QC := S[P];
    Inc(P);
    Result := Copy(ATag, P, MaxInt);
    if Pos(QC, Result) > 0 then
      Result := Copy(Result, 1, Pos(QC, Result) - 1);
    Result := XmlDecode(Result);
    Exit;
  end;
end;

// Inhalt des ersten Kindelements <AName>..</AName> in ABody.
function ChildValue(const ABody, AName: string; out AFound: Boolean): string;
var
  LowS, OpenTag : string;
  P, Q, E      : Integer;
begin
  Result := '';
  AFound := False;
  LowS := LowerCase(ABody);
  OpenTag := '<' + LowerCase(AName);
  P := Pos(OpenTag, LowS);
  while P > 0 do
  begin
    Q := P + Length(OpenTag);
    if (Q <= Length(LowS)) and ((LowS[Q] = '>') or (LowS[Q] = '/') or (LowS[Q] <= ' ')) then
      Break;
    E := Pos(OpenTag, Copy(LowS, Q, MaxInt));
    if E = 0 then Exit;
    P := Q + E - 1;
  end;
  if P = 0 then Exit;
  Q := P + Length(OpenTag);
  E := Pos('>', Copy(LowS, Q, MaxInt));
  if E = 0 then Exit;
  Q := Q + E;   // erstes Zeichen nach '>'
  AFound := True;
  if LowS[Q - 2] = '/' then Exit;   // <Form/>
  E := Pos('</' + LowerCase(AName), Copy(LowS, Q, MaxInt));
  if E = 0 then Exit;
  Result := XmlDecode(Trim(Copy(ABody, Q, E - 1)));
end;

class procedure TProjectDesignerFacts.ParseDprojText(const AText: string;
  ARefs: TList<TDprojRef>; out AMainSource: string);
const
  TAG = '<dccreference';
var
  S, Low   : string;
  P, Q, E  : Integer;
  StartTag : string;
  Body     : string;
  R        : TDprojRef;
  Found    : Boolean;
  M        : string;
begin
  AMainSource := '';
  S := BlankXmlComments(AText);
  Low := LowerCase(S);
  M := ChildValue(S, 'MainSource', Found);
  if Found then AMainSource := M;
  P := Pos(TAG, Low);
  while P > 0 do
  begin
    Q := P + Length(TAG);
    if (Q <= Length(Low)) and (Low[Q] <= ' ') then
    begin
      E := Pos('>', Copy(Low, Q, MaxInt));
      if E = 0 then Break;
      StartTag := Copy(S, P, Q - P + E);
      R := Default(TDprojRef);
      R.Line := LineAt(S, P);
      R.Include := AttrValue(StartTag, 'Include');
      Q := Q + E;   // hinter '>'
      if (Length(StartTag) >= 2) and (StartTag[Length(StartTag) - 1] <> '/') then
      begin
        E := Pos('</dccreference', Copy(Low, Q, MaxInt));
        if E > 0 then
        begin
          Body := Copy(S, Q, E - 1);
          R.Form := ChildValue(Body, 'Form', R.HasForm);
          R.FormType := ChildValue(Body, 'FormType', R.HasFormType);
          R.DesignClass := ChildValue(Body, 'DesignClass', R.HasDesignClass);
          Q := Q + E - 1;
        end;
      end;
      if R.Include <> '' then
        ARefs.Add(R);
    end;
    E := Pos(TAG, Copy(Low, Q, MaxInt));
    if E = 0 then Break;
    P := Q + E - 1;
  end;
end;

// 'object Form1: TForm1' -> Keyword, Name, Klasse. Ohne ':' gilt das Wort
// als Klasse (alte DFMs ohne Namen).
function ParseObjectLine(const ALine: string; out AKeyword, AName, AClass: string): Boolean;
var
  S, W : string;
  P    : Integer;
begin
  Result := False;
  AKeyword := '';
  AName := '';
  AClass := '';
  S := Trim(ALine);
  P := Pos(' ', S);
  if P = 0 then Exit;
  W := LowerCase(Copy(S, 1, P - 1));
  if (W <> 'object') and (W <> 'inherited') and (W <> 'inline') then Exit;
  AKeyword := W;
  S := Trim(Copy(S, P + 1, MaxInt));
  P := Pos(':', S);
  if P > 0 then
  begin
    AName := Trim(Copy(S, 1, P - 1));
    S := Trim(Copy(S, P + 1, MaxInt));
  end;
  P := 1;
  while (P <= Length(S)) and (IsIdentChar(S[P]) or (S[P] = '.')) do Inc(P);
  AClass := LastSegment(Copy(S, 1, P - 1));
  Result := AClass <> '';
end;

class procedure TProjectDesignerFacts.ParseDfmText(const AText: string;
  out AHeader: TDfmHeader; AInlines: TList<TDfmInline>);
var
  Lines : TStringList;
  i     : Integer;
  First : Boolean;
  K, N, C : string;
  Inl   : TDfmInline;
begin
  AHeader := Default(TDfmHeader);
  Lines := TStringList.Create;
  try
    Lines.Text := AText;
    First := True;
    for i := 0 to Lines.Count - 1 do
    begin
      if Trim(Lines[i]) = '' then Continue;
      if First then
      begin
        First := False;
        AHeader.Ok := ParseObjectLine(Lines[i], K, N, C);
        AHeader.Keyword := K;
        AHeader.Name := N;
        AHeader.ClassName := C;
        if not AHeader.Ok then Exit;
        Continue;
      end;
      if AInlines = nil then Exit;
      // Eingebettete Frames: 'inline Frame21: TFrame2'. Eigenschaftswerte
      // stehen nie unquotiert am Zeilenanfang mit diesem Wort.
      if SameText(Copy(TrimLeft(Lines[i]), 1, 7), 'inline ') and
         ParseObjectLine(Lines[i], K, N, C) then
      begin
        Inl.Name := N;
        Inl.ClassName := C;
        Inl.Line := i + 1;
        AInlines.Add(Inl);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

class function TProjectDesignerFacts.ReadDfmFile(const APath: string;
  out AHeader: TDfmHeader; AInlines: TList<TDfmInline>): Boolean;
var
  B      : TBytes;
  Src    : TBytesStream;
  Dst    : TMemoryStream;
  Txt    : TBytes;
  Offset : Integer;
  Binary : Boolean;
  Text   : string;
  i      : Integer;
  Inl    : TDfmInline;
begin
  AHeader := Default(TDfmHeader);
  Result := ReadBytes(APath, B);
  if not Result then Exit;
  // Binaer: 'TPF0' am Anfang oder hinter dem Ressourcen-Kopf $FF $0A $00.
  Offset := -1;
  Binary := (Length(B) >= 4) and (B[0] = $54) and (B[1] = $50) and
            (B[2] = $46) and (B[3] = $30);
  if Binary then
    Offset := 0
  else if (Length(B) >= 3) and (B[0] = $FF) and (B[1] = $0A) and (B[2] = $00) then
    for i := 3 to Length(B) - 4 do
      if (B[i] = $54) and (B[i + 1] = $50) and (B[i + 2] = $46) and (B[i + 3] = $30) then
      begin
        Offset := i;
        Binary := True;
        Break;
      end;
  if Binary then
  begin
    Src := TBytesStream.Create(Copy(B, Offset, Length(B) - Offset));
    Dst := TMemoryStream.Create;
    try
      try
        ObjectBinaryToText(Src, Dst);
      except
        // Kaputte Binaer-DFM: keine Fakten, keine Regel.
        on EStreamError do Exit(False);
        on EConvertError do Exit(False);
      end;
      SetLength(Txt, Dst.Size);
      if Length(Txt) > 0 then
        Move(Dst.Memory^, Txt[0], Length(Txt));
    finally
      Dst.Free;
      Src.Free;
    end;
    Text := DecodeBytes(Txt);
  end
  else
    Text := DecodeBytes(B);
  ParseDfmText(Text, AHeader, AInlines);
  if Binary and (AInlines <> nil) then
    for i := 0 to AInlines.Count - 1 do
    begin
      // Zeilen einer konvertierten Binaer-DFM gibt es auf der Platte nicht.
      Inl := AInlines[i];
      Inl.Line := 0;
      AInlines[i] := Inl;
    end;
end;

class procedure TProjectDesignerFacts.ParsePasText(const AText: string;
  AFacts: TPasFacts);
var
  Toks : TList<TPasTok>;
  i, k : Integer;
  D    : TPasClassDecl;
  Dir, Name, Arg, ArgLow : string;
  P    : Integer;
  UName : string;
begin
  Toks := TList<TPasTok>.Create;
  try
    Tokenize(AText, Toks);
    for i := 0 to Toks.Count - 1 do
    begin
      case Toks[i].Kind of
        ptDirective:
          begin
            // '$R *.dfm' -> Name 'R', Argument '*.dfm'. '$R+'/'$I-' sind
            // Schalter, keine Ressource bzw. Include-Datei.
            Dir := Toks[i].Text;
            if (Dir = '') or (Dir[1] <> '$') then Continue;
            P := 2;
            while (P <= Length(Dir)) and IsIdentChar(Dir[P]) do Inc(P);
            Name := UpperCase(Copy(Dir, 2, P - 2));
            Arg := Trim(Copy(Dir, P, MaxInt));
            ArgLow := LowerCase(Arg);
            if (Name = 'R') or (Name = 'RESOURCE') then
            begin
              if Pos('.dfm', ArgLow) > 0 then AFacts.HasDfmRes := True;
              if Pos('.fmx', ArgLow) > 0 then AFacts.HasFmxRes := True;
              if (Pos('.xfm', ArgLow) > 0) or (Pos('.nfm', ArgLow) > 0) or
                 (Pos('.lfm', ArgLow) > 0) then
                AFacts.HasOtherRes := True;
            end
            else if ((Name = 'I') or (Name = 'INCLUDE')) and (Arg <> '') and
                    (Arg[1] <> '+') and (Arg[1] <> '-') then
              AFacts.HasInclude := True;
          end;
        ptIdent:
          begin
            if (AFacts.ImplLine = 0) and SameText(Toks[i].Text, 'implementation') then
              AFacts.ImplLine := Toks[i].Line
            else if SameText(Toks[i].Text, 'uses') then
            begin
              // uses-Liste bis ';' - Namen ohne in-Pfad.
              k := i + 1;
              while (k < Toks.Count) and not IsSym(Toks[k], ';') do
              begin
                if (Toks[k].Kind = ptIdent) and not SameText(Toks[k].Text, 'in') and
                   ((k = 0) or not IsSym(Toks[k - 1], '.')) then
                begin
                  UName := Toks[k].Text;
                  while (k + 2 < Toks.Count) and IsSym(Toks[k + 1], '.') and
                        (Toks[k + 2].Kind = ptIdent) do
                  begin
                    UName := UName + '.' + Toks[k + 2].Text;
                    Inc(k, 2);
                  end;
                  AFacts.UsesNames.Add(UName);
                end;
                Inc(k);
              end;
            end
            else if (i + 3 < Toks.Count) and IsSym(Toks[i + 1], '=') and
                    ((i = 0) or not IsSym(Toks[i - 1], '.')) then
            begin
              // TForm1 = class(TForm) | = class sealed(..) | = packed class(..)
              k := i + 2;
              if IsIdent(Toks[k], 'packed') then Inc(k);
              if (k < Toks.Count) and IsIdent(Toks[k], 'class') then
              begin
                Inc(k);
                while (k < Toks.Count) and (IsIdent(Toks[k], 'sealed') or
                      IsIdent(Toks[k], 'abstract')) do
                  Inc(k);
                if (k + 1 < Toks.Count) and IsSym(Toks[k], '(') and
                   (Toks[k + 1].Kind = ptIdent) then
                begin
                  D.Name := Toks[i].Text;
                  D.Line := Toks[i].Line;
                  D.Parent := Toks[k + 1].Text;
                  Inc(k, 2);
                  while (k + 1 < Toks.Count) and IsSym(Toks[k], '.') and
                        (Toks[k + 1].Kind = ptIdent) do
                  begin
                    D.Parent := Toks[k + 1].Text;
                    Inc(k, 2);
                  end;
                  // Generische Basis (TList<T>) ist nie ein Designer.
                  if (k < Toks.Count) and IsSym(Toks[k], '<') then
                    D.Parent := D.Parent + '<>';
                  if not AFacts.ClassDecls.ContainsKey(LowerCase(D.Name)) then
                    AFacts.ClassDecls.Add(LowerCase(D.Name), D);
                end;
              end;
            end;
          end;
      end;
    end;
  finally
    Toks.Free;
  end;
end;

class function TProjectDesignerFacts.FormFileOf(const APasPath: string;
  out AFormType: string): string;
begin
  // Linux unterscheidet Gross/Klein: TPathCase.OnDisk findet jede
  // Schreibweise ('.Dfm' ebenso wie '.DFM'); unter Windows ist es die
  // Identitaet, und FileExists faltet wie bisher selbst.
  AFormType := 'dfm';
  Result := TPathCase.OnDisk(ChangeFileExt(APasPath, '.dfm'));
  if FileExists(Result) then Exit;
  AFormType := 'fmx';
  Result := TPathCase.OnDisk(ChangeFileExt(APasPath, '.fmx'));
  if FileExists(Result) then Exit;
  AFormType := '';
  Result := '';
end;

class function TProjectDesignerFacts.KindOfClaim(const AClaim: string): TDesignerKind;
var
  S : string;
begin
  S := LowerCase(LastSegment(Trim(AClaim)));
  if (S = '') or (S = 'tform') or (S = 'tcustomform') then
    Result := dkForm
  else if (S = 'tframe') or (S = 'tcustomframe') then
    Result := dkFrame
  else if S = 'tdatamodule' then
    Result := dkDataModule
  else
    Result := dkUnknown;
end;

function KindOfBase(const AParent: string): TDesignerKind;
var
  S : string;
begin
  // Nur die Basisklassen selbst entscheiden; ein leerer Name nie.
  S := LowerCase(AParent);
  if (S = 'tform') or (S = 'tcustomform') then Result := dkForm
  else if (S = 'tframe') or (S = 'tcustomframe') then Result := dkFrame
  else if S = 'tdatamodule' then Result := dkDataModule
  else Result := dkUnknown;
end;

function KindWord(AKind: TDesignerKind): string;
begin
  case AKind of
    dkForm       : Result := 'form';
    dkFrame      : Result := 'frame';
    dkDataModule : Result := 'data module';
  else
    Result := 'designer unit';
  end;
end;

function DesignClassOf(AKind: TDesignerKind): string;
begin
  case AKind of
    dkFrame      : Result := 'TFrame';
    dkDataModule : Result := 'TDataModule';
  else
    Result := '';
  end;
end;

class function TProjectDesignerFacts.CheckResourceMissing(const APasPath,
  APasText: string; out AIssue: TProjRefIssue): Boolean;
var
  Facts    : TPasFacts;
  FormPath : string;
  FormType : string;
  Header   : TDfmHeader;
  Line     : Integer;
begin
  Result := False;
  AIssue := Default(TProjRefIssue);
  FormPath := FormFileOf(APasPath, FormType);
  if FormPath = '' then Exit;
  if not ReadDfmFile(FormPath, Header, nil) then Exit;
  if (not Header.Ok) or (Header.ClassName = '') then Exit;
  Facts := TPasFacts.Create;
  try
    ParsePasText(APasText, Facts);
    // Die DFM gehoert zu dieser Unit nur, wenn sie ihre Wurzelklasse
    // deklariert. Jede Formdatei-Ressource zaehlt ({$R Unit1.dfm},
    // *.DFM, *.fmx) - auch in einem {$IFDEF}-Zweig. Eine {$I}-Datei kann
    // die Direktive tragen: dann schweigt die Regel.
    if not Facts.DeclaresClass(Header.ClassName) then Exit;
    if Facts.HasDfmRes or Facts.HasFmxRes or Facts.HasOtherRes then Exit;
    if Facts.HasInclude then Exit;
    Line := Facts.ImplLine;
    if Line <= 0 then
      Line := Facts.ClassDecls[LowerCase(Header.ClassName)].Line;
    AIssue.Rule := prResourceMissing;
    AIssue.FileName := APasPath;
    AIssue.Line := Line;
    AIssue.Col := 1;
    AIssue.Msg := Format(
      '%s belongs to %s, but the unit has no {$R *.%s} - creating %s ' +
      'raises EResNotFound at runtime; add {$R *.%s} below "implementation"',
      [ExtractFileName(FormPath), Header.ClassName, FormType,
       Header.Name, FormType]);
    Result := True;
  finally
    Facts.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Projekt-Analyse (SCA209-212, SCA214-217)
// ---------------------------------------------------------------------------

type
  TProjectAnalysis = class
  private
    FIssues      : TList<TProjRefIssue>;
    FIsIgnored   : TPathPredicate;
    FDproj       : string;
    FDprojDir    : string;
    FDprojName   : string;
    FMain        : string;     // '' ohne .dpr/.dpk
    FMainDir     : string;
    FMainName    : string;
    FClause      : string;     // 'uses' / 'contains'
    FEntries     : TList<TDprEntry>;
    FCreateForms : TList<TDprCreateForm>;
    FRefs        : TList<TDprojRef>;
    FUnits       : TObjectList<TDesignerUnitFacts>;
    FByName      : TDictionary<string, TDesignerUnitFacts>;
    FMainNames   : TDictionary<string, Boolean>;
    FClassUnit   : TDictionary<string, TDesignerUnitFacts>;
    FDirs        : TStringList;
    FDiskFacts   : TObjectList<TPasFacts>;
    FDiskByPath  : TDictionary<string, TPasFacts>;
    procedure Add(ARule: TProjRefRule; const AFile: string; ALine, ACol: Integer;
      const AMsg, AVariant: string; AHint: Boolean);
    function UnitFor(const AName: string): TDesignerUnitFacts;
    function ClassUnit(const AClass: string): TDesignerUnitFacts;
    function Load: Boolean;
    procedure LoadUnitFacts(U: TDesignerUnitFacts);
    function ResolveKind(U: TDesignerUnitFacts; const AClass: string): TDesignerKind;
    function ExpectedComment(U: TDesignerUnitFacts): string;
    function RelToMain(const APath: string): string;
    function EntryText(const AUnitName, APath, AComment: string): string;
    function UnitEntryText(U: TDesignerUnitFacts): string;
    function DprVariant(U: TDesignerUnitFacts): string;
    function HasFrameEntry(FU: TDesignerUnitFacts): Boolean;
    function DiskFacts(const APath: string): TPasFacts;
    function FindOnDisk(U: TDesignerUnitFacts; const AClass: string;
      out APath: string): TPasFacts;
    function DiskEntryText(const APath, AClass: string; AFacts: TPasFacts): string;
    procedure RuleDpr(U: TDesignerUnitFacts);
    procedure RuleDproj(U: TDesignerUnitFacts);
    procedure RuleInlineFrames(U: TDesignerUnitFacts);
    procedure RuleAncestor(U: TDesignerUnitFacts);
    procedure RuleUnitLists;
    procedure RuleCreateForms;
    procedure SortIssues;
  public
    constructor Create(const AProjectFile: string; AIssues: TList<TProjRefIssue>;
      AIsIgnored: TPathPredicate);
    destructor Destroy; override;
    procedure Run;
  end;

constructor TProjectAnalysis.Create(const AProjectFile: string;
  AIssues: TList<TProjRefIssue>; AIsIgnored: TPathPredicate);
begin
  inherited Create;
  FIssues := AIssues;
  FIsIgnored := AIsIgnored;
  FDproj := ExpandFileName(AProjectFile);
  FDprojDir := ExtractFilePath(FDproj);
  FDprojName := ExtractFileName(FDproj);
  FEntries := TList<TDprEntry>.Create;
  FCreateForms := TList<TDprCreateForm>.Create;
  FRefs := TList<TDprojRef>.Create;
  FUnits := TObjectList<TDesignerUnitFacts>.Create(True);
  FByName := TDictionary<string, TDesignerUnitFacts>.Create;
  FMainNames := TDictionary<string, Boolean>.Create;
  FClassUnit := TDictionary<string, TDesignerUnitFacts>.Create;
  FDirs := TStringList.Create;
  FDiskFacts := TObjectList<TPasFacts>.Create(True);
  FDiskByPath := TDictionary<string, TPasFacts>.Create;
end;

destructor TProjectAnalysis.Destroy;
begin
  FDiskByPath.Free;
  FDiskFacts.Free;
  FDirs.Free;
  FClassUnit.Free;
  FMainNames.Free;
  FByName.Free;
  FUnits.Free;
  FRefs.Free;
  FCreateForms.Free;
  FEntries.Free;
  inherited;
end;

procedure TProjectAnalysis.Add(ARule: TProjRefRule; const AFile: string;
  ALine, ACol: Integer; const AMsg, AVariant: string; AHint: Boolean);
var
  I : TProjRefIssue;
begin
  I.Rule := ARule;
  I.FileName := AFile;
  I.Line := Max(1, ALine);
  I.Col := Max(1, ACol);
  I.Msg := AMsg;
  I.Variant := AVariant;
  I.IsHint := AHint;
  FIssues.Add(I);
end;

function TProjectAnalysis.UnitFor(const AName: string): TDesignerUnitFacts;
begin
  if not FByName.TryGetValue(UnitKey(AName), Result) then
  begin
    Result := TDesignerUnitFacts.Create;
    Result.UnitName := AName;
    FUnits.Add(Result);
    FByName.Add(UnitKey(AName), Result);
  end;
end;

function TProjectAnalysis.ClassUnit(const AClass: string): TDesignerUnitFacts;
begin
  if not FClassUnit.TryGetValue(LowerCase(AClass), Result) then
    Result := nil;
end;

procedure TProjectAnalysis.LoadUnitFacts(U: TDesignerUnitFacts);
var
  Text : string;
  Res  : Boolean;
begin
  U.PasExists := (U.PasPath <> '') and FileExists(U.PasPath);
  if not U.PasExists then Exit;
  if not TProjectDesignerFacts.ReadTextFile(U.PasPath, Text) then
  begin
    U.PasExists := False;
    Exit;
  end;
  U.Pas := TPasFacts.Create;
  TProjectDesignerFacts.ParsePasText(Text, U.Pas);
  U.FormPath := TProjectDesignerFacts.FormFileOf(U.PasPath, U.FormType);
  if U.FormPath = '' then Exit;
  if not TProjectDesignerFacts.ReadDfmFile(U.FormPath, U.Header, U.Inlines) then
    Exit;
  U.RootDeclared := U.Header.Ok and U.Pas.DeclaresClass(U.Header.ClassName);
  if U.FormType = 'fmx' then
    Res := U.Pas.HasFmxRes
  else
    Res := U.Pas.HasDfmRes;
  // Designer nur, wenn die Formdatei nachweislich zu dieser Unit gehoert
  // (Wurzelklasse deklariert oder eingebunden) - sonst ist sie ein Rest.
  U.HasDesigner := U.Header.Ok and (U.Header.Name <> '') and
                   (U.RootDeclared or Res);
end;

function TProjectAnalysis.Load: Boolean;
var
  Text, MainSrc, Ext, Name : string;
  E    : TDprEntry;
  R    : TDprojRef;
  U    : TDesignerUnitFacts;
  D    : TPasClassDecl;
  Dir  : string;
begin
  Result := False;
  if not TProjectDesignerFacts.ReadTextFile(FDproj, Text) then Exit;
  TProjectDesignerFacts.ParseDprojText(Text, FRefs, MainSrc);

  // Hauptdatei: <MainSource> der .dproj, sonst gleichnamige .dpr/.dpk.
  FMain := '';
  if MainSrc <> '' then
  begin
    FMain := JoinPath(FDprojDir, MainSrc);
    Ext := LowerCase(ExtractFileExt(FMain));
    if ((Ext <> '.dpr') and (Ext <> '.dpk')) or not FileExists(FMain) then
      FMain := '';
  end;
  if FMain = '' then
  begin
    FMain := TPathCase.OnDisk(ChangeFileExt(FDproj, '.dpr'));
    if not FileExists(FMain) then
      FMain := TPathCase.OnDisk(ChangeFileExt(FDproj, '.dpk'));
    if not FileExists(FMain) then
      FMain := '';
  end;
  if FMain <> '' then
  begin
    FMainDir := ExtractFilePath(FMain);
    FMainName := ExtractFileName(FMain);
    if SameText(ExtractFileExt(FMain), '.dpk') then
      FClause := 'contains'
    else
      FClause := 'uses';
    if TProjectDesignerFacts.ReadTextFile(FMain, Text) then
    begin
      if FClause = 'uses' then
        TProjectDesignerFacts.ParseMainText(Text, FClause, FEntries, FCreateForms)
      else
        TProjectDesignerFacts.ParseMainText(Text, FClause, FEntries, nil);
    end
    else
      FMain := '';
  end;

  for E in FEntries do
  begin
    FMainNames.AddOrSetValue(UnitKey(E.UnitName), True);
    if E.InPath = '' then Continue;   // Suchpfad-Unit, nicht projektverwaltet
    U := UnitFor(E.UnitName);
    if U.InMain then Continue;        // Dublette: erster Eintrag zaehlt
    U.InMain := True;
    U.MainEntry := E;
    U.PasPath := JoinPath(FMainDir, E.InPath);
  end;
  for R in FRefs do
  begin
    // Nur Units: .dcp (requires), .res, .rc und Makro-Pfade bleiben aussen.
    if not SameText(ExtractFileExt(R.Include), '.pas') then Continue;
    if Pos('$(', R.Include) > 0 then Continue;
    Name := ChangeFileExt(ExtractFileName(NormPath(R.Include)), '');
    U := UnitFor(Name);
    if U.InDproj then Continue;
    U.InDproj := True;
    U.DprojRef := R;
    if U.PasPath = '' then
      U.PasPath := JoinPath(FDprojDir, R.Include);
  end;

  FDirs.Sorted := True;
  FDirs.Duplicates := dupIgnore;
  FDirs.CaseSensitive := False;
  if FMainDir <> '' then FDirs.Add(FMainDir);
  for U in FUnits do
  begin
    U.Ignored := Assigned(FIsIgnored) and (U.PasPath <> '') and FIsIgnored(U.PasPath);
    if U.Ignored then Continue;
    LoadUnitFacts(U);
    if U.PasPath <> '' then
    begin
      Dir := ExtractFilePath(U.PasPath);
      FDirs.Add(Dir);
    end;
    if U.Pas = nil then Continue;
    for D in U.Pas.ClassDecls.Values do
      if not FClassUnit.ContainsKey(LowerCase(D.Name)) then
        FClassUnit.Add(LowerCase(D.Name), U);
  end;
  for U in FUnits do
    if U.HasDesigner and U.RootDeclared then
      U.Kind := ResolveKind(U, U.Header.ClassName);
  Result := True;
end;

function TProjectAnalysis.ResolveKind(U: TDesignerUnitFacts;
  const AClass: string): TDesignerKind;
var
  Cls   : string;
  Owner : TDesignerUnitFacts;
  D     : TPasClassDecl;
  Depth : Integer;
begin
  Result := dkUnknown;
  Cls := LowerCase(AClass);
  Owner := U;
  for Depth := 1 to MAX_CHAIN do
  begin
    // Erst die eigene Unit (Namensvetter in fremden Units verdecken sie
    // nicht), dann der Projektindex.
    if (Owner = nil) or (Owner.Pas = nil) or
       not Owner.Pas.ClassDecls.TryGetValue(Cls, D) then
    begin
      Owner := ClassUnit(Cls);
      if (Owner = nil) or not Owner.Pas.ClassDecls.TryGetValue(Cls, D) then
        Exit;
    end;
    Result := KindOfBase(D.Parent);
    if Result <> dkUnknown then Exit;
    Cls := LowerCase(D.Parent);
  end;
end;

function TProjectAnalysis.ExpectedComment(U: TDesignerUnitFacts): string;
var
  Suffix : string;
begin
  case U.Kind of
    dkForm       : Suffix := '';
    dkFrame      : Suffix := ': TFrame';
    dkDataModule : Suffix := ': TDataModule';
  else
    // Art unbekannt (fremde Basis): die vorhandene Angabe uebernehmen,
    // .dpr vor .dproj - beide kennen den Designer besser als die Kette.
    Suffix := '';
    if U.InMain and U.MainEntry.HasComment and (U.MainEntry.CommentKind <> '') then
      Suffix := ': ' + U.MainEntry.CommentKind
    else if U.InDproj and U.DprojRef.HasDesignClass and (U.DprojRef.DesignClass <> '') then
      Suffix := ': ' + U.DprojRef.DesignClass;
  end;
  Result := '{' + U.Header.Name + Suffix + '}';
end;

function TProjectAnalysis.RelToMain(const APath: string): string;
begin
  // Die .dpr schreibt Windows-Pfade, auch wenn der Scan unter Linux laeuft.
  Result := ExtractRelativePath(IncludeTrailingPathDelimiter(FMainDir), APath);
  Result := StringReplace(Result, '/', '\', [rfReplaceAll]);
end;

function TProjectAnalysis.EntryText(const AUnitName, APath, AComment: string): string;
begin
  Result := AUnitName + ' in ''' + APath + '''';
  if AComment <> '' then
    Result := Result + ' ' + AComment;
end;

function TProjectAnalysis.UnitEntryText(U: TDesignerUnitFacts): string;
var
  Path, Comment : string;
begin
  if U.InMain then
    Path := U.MainEntry.InPath
  else
    Path := RelToMain(U.PasPath);
  Comment := '';
  if U.HasDesigner then
    Comment := ExpectedComment(U);
  Result := EntryText(U.UnitName, Path, Comment);
end;

function TProjectAnalysis.DprVariant(U: TDesignerUnitFacts): string;
var
  Claim : TDesignerKind;
begin
  Result := '';
  if not (U.HasDesigner and U.InMain) then Exit;
  if not U.MainEntry.HasComment then Exit('missing');
  if not SameText(U.MainEntry.CommentName, U.Header.Name) then Exit('wrong-name');
  // Art nur vergleichen, wenn beide Seiten bekannt sind: eine eigene
  // Designer-Klasse (TService, TWebModule) ist kein Widerspruch.
  Claim := TProjectDesignerFacts.KindOfClaim(U.MainEntry.CommentKind);
  if (U.Kind <> dkUnknown) and (Claim <> dkUnknown) and (Claim <> U.Kind) then
    Exit('wrong-kind');
end;

procedure TProjectAnalysis.RuleDpr(U: TDesignerUnitFacts);
var
  E       : TDprEntry;
  V, Want : string;
begin
  if (FMain = '') or not U.InMain or not U.PasExists then Exit;
  E := U.MainEntry;
  if U.HasDesigner then
  begin
    V := DprVariant(U);
    if V = '' then Exit;
    Want := EntryText(E.UnitName, E.InPath, ExpectedComment(U));
    if V = 'missing' then
      Add(prDprEntry, FMain, E.Line, E.Col, Format(
        'Designer comment missing in %s: expected "%s" - without it the ' +
        'IDE treats %s as a plain unit, not as a %s',
        [FMainName, Want, E.UnitName, KindWord(U.Kind)]), V, False)
    else if V = 'wrong-name' then
      Add(prDprEntry, FMain, E.CommentLine, E.CommentCol, Format(
        'Designer comment %s names "%s", but the root of %s is "%s": ' +
        'expected "%s" - the IDE writes the wrong name into the .dproj on save',
        [E.CommentText, E.CommentName, ExtractFileName(U.FormPath),
         U.Header.Name, Want]), V, False)
    else
      Add(prDprEntry, FMain, E.CommentLine, E.CommentCol, Format(
        'Designer comment %s does not match the unit (a %s): expected "%s"',
        [E.CommentText, KindWord(U.Kind), Want]), V, False);
  end
  else if E.HasComment and (U.FormPath = '') then
    Add(prDprSuperfluous, FMain, E.CommentLine, E.CommentCol, Format(
      'Designer comment %s is superfluous - %s has no form file (.dfm/.fmx); ' +
      'the IDE keeps a phantom form and writes it into the .dproj on save: ' +
      'expected "%s"',
      [E.CommentText, ExtractFileName(U.PasPath),
       EntryText(E.UnitName, E.InPath, '')]), '', False);
end;

procedure TProjectAnalysis.RuleDproj(U: TDesignerUnitFacts);
var
  R             : TDprojRef;
  Tag, Against  : string;
  Fix, Parts, Present : string;
  Lacks         : string;
  Claim, Other  : TDesignerKind;

  procedure Part(const AText: string);
  begin
    if Parts <> '' then Parts := Parts + '; ';
    Parts := Parts + AText;
  end;

  procedure Lack(const AText: string);
  begin
    if Lacks <> '' then Lacks := Lacks + ' and ';
    Lacks := Lacks + AText;
  end;

  procedure Item(var AList: string; const AText: string);
  begin
    if AList <> '' then AList := AList + ', ';
    AList := AList + AText;
  end;

begin
  if not U.InDproj or not U.PasExists then Exit;
  R := U.DprojRef;
  Tag := '<DCCReference Include="' + R.Include + '">';
  if U.HasDesigner then
  begin
    // Widerspruch der Art: die .dproj gewinnt und wird nicht repariert
    // (H1 B3) - Warning unabhaengig vom Zustand der .dpr.
    if R.HasDesignClass and (R.DesignClass <> '') then
    begin
      Claim := TProjectDesignerFacts.KindOfClaim(R.DesignClass);
      Other := dkUnknown;
      Against := '';
      if U.Kind <> dkUnknown then
      begin
        Other := U.Kind;
        Against := 'the unit (a ' + KindWord(U.Kind) + ')';
      end
      else if U.InMain and U.MainEntry.HasComment and
              (U.MainEntry.CommentKind <> '') then
      begin
        Other := TProjectDesignerFacts.KindOfClaim(U.MainEntry.CommentKind);
        Against := U.MainEntry.CommentText + ' in ' + FMainName;
      end;
      if (Claim <> dkUnknown) and (Other <> dkUnknown) and (Claim <> Other) then
      begin
        if Other = dkForm then
          Fix := 'remove <DesignClass>' + R.DesignClass + '</DesignClass>'
        else
          Fix := 'expected <DesignClass>' + DesignClassOf(Other) + '</DesignClass>';
        Add(prDprojEntry, FDproj, R.Line, 1, Format(
          '<DesignClass>%s</DesignClass> in %s contradicts %s - the IDE ' +
          'follows the .dproj and opens %s as a %s; %s',
          [R.DesignClass, Tag, Against, U.Header.Name, KindWord(Claim), Fix]),
          'disagrees', False);
        Exit;
      end;
    end;
    // Fehlende oder abweichende Angaben stellt die IDE beim Speichern aus
    // der .dpr wieder her (H1 B1) - aber nur, wenn die .dpr stimmt. Sonst
    // ist SCA209 der Fund, und die .dproj folgt nach dessen Behebung.
    if not U.InMain or (DprVariant(U) <> '') then Exit;
    Parts := '';
    Lacks := '';
    if not R.HasForm then
      Lack('<Form>' + U.Header.Name + '</Form>');
    if (U.Kind in [dkFrame, dkDataModule]) and not R.HasDesignClass then
      Lack('<DesignClass>' + DesignClassOf(U.Kind) + '</DesignClass>');
    if Lacks <> '' then
      Part('lacks ' + Lacks);
    if R.HasForm and not SameText(R.Form, U.Header.Name) then
      Part('has <Form>' + R.Form + '</Form> instead of <Form>' +
           U.Header.Name + '</Form>');
    if R.HasFormType and not SameText(R.FormType, U.FormType) then
      Part('has <FormType>' + R.FormType + '</FormType> instead of <FormType>' +
           U.FormType + '</FormType>');
    if Parts <> '' then
      Add(prDprojEntry, FDproj, R.Line, 1, Format(
        '%s %s - the IDE restores the entry from %s on save',
        [Tag, Parts, FMainName]), 'heals-on-save', True);
  end
  else if (U.FormPath = '') and (R.HasForm or R.HasDesignClass) then
  begin
    Present := '';
    if R.HasForm then Item(Present, '<Form>' + R.Form + '</Form>');
    if R.HasFormType then Item(Present, '<FormType>' + R.FormType + '</FormType>');
    if R.HasDesignClass then
      Item(Present, '<DesignClass>' + R.DesignClass + '</DesignClass>');
    Add(prDprojSuperfluous, FDproj, R.Line, 1, Format(
      '%s carries %s although %s has no form file (.dfm/.fmx) - remove the ' +
      'superfluous lines', [Tag, Present, ExtractFileName(U.PasPath)]),
      '', False);
  end;
end;

function TProjectAnalysis.HasFrameEntry(FU: TDesignerUnitFacts): Boolean;
var
  E : TDprEntry;
begin
  // Frame-Eintrag: Kommentar mit ': TFrame', oder ohne Art, wenn die
  // .dproj TFrame nennt (H1 A3 "Art fehlt": die Art kommt dann von dort).
  Result := False;
  if not FU.InMain then Exit;
  E := FU.MainEntry;
  if not E.HasComment then Exit;
  if E.CommentKind <> '' then
    Result := TProjectDesignerFacts.KindOfClaim(E.CommentKind) <> dkForm
  else
    Result := FU.InDproj and FU.DprojRef.HasDesignClass and
              (TProjectDesignerFacts.KindOfClaim(FU.DprojRef.DesignClass) = dkFrame);
end;

function TProjectAnalysis.DiskFacts(const APath: string): TPasFacts;
var
  Key, Text : string;
begin
  Key := LowerCase(APath);
  if FDiskByPath.TryGetValue(Key, Result) then Exit;
  Result := nil;
  if TProjectDesignerFacts.ReadTextFile(APath, Text) then
  begin
    Result := TPasFacts.Create;
    FDiskFacts.Add(Result);
    TProjectDesignerFacts.ParsePasText(Text, Result);
  end;
  FDiskByPath.Add(Key, Result);
end;

function TProjectAnalysis.FindOnDisk(U: TDesignerUnitFacts;
  const AClass: string; out APath: string): TPasFacts;
var
  N, Cand : string;
  i       : Integer;
begin
  // Die Unit der Klasse steht in der uses-Liste der einbettenden bzw.
  // erbenden Unit. Gesucht wird nur in den Verzeichnissen des Projekts:
  // eine Klasse aus einem installierten Paket (Komponenten-Frames,
  // Basisformulare) liegt dort nicht und loest keine Regel aus.
  Result := nil;
  APath := '';
  if U.Pas = nil then Exit;
  for N in U.Pas.UsesNames do
  begin
    if FByName.ContainsKey(UnitKey(N)) then Continue;
    for i := 0 to FDirs.Count - 1 do
    begin
      Cand := TPathCase.OnDisk(IncludeTrailingPathDelimiter(FDirs[i]) + N + '.pas');
      if not FileExists(Cand) then Continue;
      Result := DiskFacts(Cand);
      if (Result <> nil) and Result.DeclaresClass(AClass) then
      begin
        APath := ExpandFileName(Cand);
        Exit;
      end;
    end;
  end;
  Result := nil;
end;

function TProjectAnalysis.DiskEntryText(const APath, AClass: string;
  AFacts: TPasFacts): string;
var
  FormPath, FormType, Comment : string;
  H    : TDfmHeader;
  K    : TDesignerKind;
  D    : TPasClassDecl;
begin
  Comment := '';
  FormPath := TProjectDesignerFacts.FormFileOf(APath, FormType);
  if (FormPath <> '') and TProjectDesignerFacts.ReadDfmFile(FormPath, H, nil) and
     H.Ok and (H.Name <> '') then
  begin
    K := dkUnknown;
    if AFacts.ClassDecls.TryGetValue(LowerCase(H.ClassName), D) then
      K := KindOfBase(D.Parent);
    if K = dkUnknown then
      K := dkForm;
    Comment := '{' + H.Name;
    if DesignClassOf(K) <> '' then
      Comment := Comment + ': ' + DesignClassOf(K);
    Comment := Comment + '}';
  end;
  Result := EntryText(ChangeFileExt(ExtractFileName(APath), ''),
    RelToMain(APath), Comment);
end;

procedure TProjectAnalysis.RuleInlineFrames(U: TDesignerUnitFacts);
var
  Inl    : TDfmInline;
  FU     : TDesignerUnitFacts;
  Seen   : TStringList;
  Cand   : string;
  CFacts : TPasFacts;
  Want   : string;
begin
  if (FMain = '') or not U.HasDesigner or not U.InMain or (U.Inlines.Count = 0) then
    Exit;
  Seen := TStringList.Create;
  try
    Seen.CaseSensitive := False;
    for Inl in U.Inlines do
    begin
      if Seen.IndexOf(Inl.ClassName) >= 0 then Continue;
      Seen.Add(Inl.ClassName);
      FU := ClassUnit(Inl.ClassName);
      if FU = U then Continue;
      if (FU <> nil) and FU.Ignored then Continue;
      if (FU <> nil) and FU.InMain then
      begin
        if HasFrameEntry(FU) then Continue;
        if FU.HasDesigner then
          Want := EntryText(FU.UnitName, FU.MainEntry.InPath,
            '{' + FU.Header.Name + ': TFrame}')
        else
          Want := EntryText(FU.UnitName, FU.MainEntry.InPath, '');
        Add(prFrameUnit, FMain, FU.MainEntry.Line, FU.MainEntry.Col, Format(
          '%s embeds frame %s: %s, but %s has no frame entry in %s - the IDE ' +
          'cannot open %s ("class %s not found"); expected "%s"',
          [ExtractFileName(U.FormPath), Inl.Name, Inl.ClassName, FU.UnitName,
           FMainName, U.Header.Name, Inl.ClassName, Want]),
          'no-frame-entry', False);
        Continue;
      end;
      // Nicht in der .dpr: auch eine Unit, die nur die .dproj fuehrt,
      // gehoert fuer die IDE nicht zum Projekt (H1 C4).
      if FU <> nil then
      begin
        Cand := FU.PasPath;
        CFacts := FU.Pas;
      end
      else
      begin
        CFacts := FindOnDisk(U, Inl.ClassName, Cand);
        if CFacts = nil then Continue;
      end;
      if CFacts = nil then Continue;
      Add(prFrameUnit, FMain, U.MainEntry.Line, U.MainEntry.Col, Format(
        '%s embeds frame %s: %s from %s, which is not part of the project - ' +
        'the IDE cannot open %s ("class %s not found"); add "%s" to %s',
        [ExtractFileName(U.FormPath), Inl.Name, Inl.ClassName,
         ExtractFileName(Cand), U.Header.Name, Inl.ClassName,
         DiskEntryText(Cand, Inl.ClassName, CFacts), FMainName]),
        'unit-missing', False);
    end;
  finally
    Seen.Free;
  end;
end;

procedure TProjectAnalysis.RuleAncestor(U: TDesignerUnitFacts);
var
  D      : TPasClassDecl;
  Anc    : string;
  AU     : TDesignerUnitFacts;
  Cand   : string;
  CFacts : TPasFacts;
begin
  if (FMain = '') or not U.HasDesigner or not U.InMain or
     (U.Header.Keyword <> 'inherited') or not U.RootDeclared then
    Exit;
  if not U.Pas.ClassDecls.TryGetValue(LowerCase(U.Header.ClassName), D) then Exit;
  Anc := D.Parent;
  // 'inherited' direkt von TForm/TFrame braucht keinen Vorfahren im Projekt.
  if KindOfBase(Anc) <> dkUnknown then Exit;
  AU := ClassUnit(Anc);
  if AU = U then Exit;
  if (AU <> nil) and AU.Ignored then Exit;
  if (AU <> nil) and AU.InMain then
  begin
    if AU.MainEntry.HasComment then Exit;
    if not AU.HasDesigner then Exit;   // Vorfahr ohne DFM: keine Formfrage
    Add(prAncestorUnit, FMain, AU.MainEntry.Line, AU.MainEntry.Col, Format(
      '%s inherits from %s, but %s has no designer comment in %s - the IDE ' +
      'cannot open %s ("ancestor for %s not found"); expected "%s"',
      [ExtractFileName(U.FormPath), Anc, AU.UnitName, FMainName,
       U.Header.Name, U.Header.ClassName, UnitEntryText(AU)]),
      'no-designer-entry', False);
    Exit;
  end;
  if AU <> nil then
  begin
    Cand := AU.PasPath;
    CFacts := AU.Pas;
  end
  else
    CFacts := FindOnDisk(U, Anc, Cand);
  if CFacts = nil then Exit;
  Add(prAncestorUnit, FMain, U.MainEntry.Line, U.MainEntry.Col, Format(
    '%s inherits from %s (%s), which is not part of the project - the IDE ' +
    'cannot open %s ("ancestor for %s not found"); add "%s" to %s',
    [ExtractFileName(U.FormPath), Anc, ExtractFileName(Cand), U.Header.Name,
     U.Header.ClassName, DiskEntryText(Cand, Anc, CFacts), FMainName]),
    'unit-missing', False);
end;

procedure TProjectAnalysis.RuleUnitLists;
var
  U    : TDesignerUnitFacts;
  Rel  : string;
begin
  if FMain = '' then Exit;
  for U in FUnits do
  begin
    if U.Ignored then Continue;
    if U.InDproj and not FMainNames.ContainsKey(UnitKey(U.UnitName)) then
      Add(prUnitListMismatch, FDproj, U.DprojRef.Line, 1, Format(
        '%s is listed in %s but not in the %s clause of %s - the IDE drops ' +
        'it from the project on the next save; add "%s" to %s',
        [U.DprojRef.Include, FDprojName, FClause, FMainName,
         UnitEntryText(U), FMainName]), 'only-in-dproj', False)
    else if U.InMain and not U.InDproj then
    begin
      Rel := ExtractRelativePath(IncludeTrailingPathDelimiter(FDprojDir), U.PasPath);
      Rel := StringReplace(Rel, '/', '\', [rfReplaceAll]);
      Add(prUnitListMismatch, FMain, U.MainEntry.Line, U.MainEntry.Col, Format(
        '%s is in the %s clause of %s but has no <DCCReference Include="%s"/> ' +
        'in %s - the IDE adds it on the next save',
        [U.UnitName, FClause, FMainName, Rel, FDprojName]), 'only-in-dpr', True);
    end;
  end;
end;

procedure TProjectAnalysis.RuleCreateForms;
var
  CF   : TDprCreateForm;
  CU   : TDesignerUnitFacts;
  K    : TDesignerKind;
  Tail : string;
begin
  if FMain = '' then Exit;
  for CF in FCreateForms do
  begin
    // Nur Klassen aus Projekt-Units: eine fremde Klasse ist nicht pruefbar.
    CU := ClassUnit(CF.ClassName);
    if (CU = nil) or CU.Ignored then Continue;
    K := ResolveKind(CU, CF.ClassName);
    if K = dkFrame then
      Add(prCreateForm, FMain, CF.Line, CF.Col, Format(
        'Application.CreateForm(%s, %s) creates a frame - the IDE never ' +
        'auto-creates frames; a frame is placed on a form or created with ' +
        '%s.Create(Owner)', [CF.ClassName, CF.VarName, CF.ClassName]),
        'frame', False)
    else if not (CU.InMain and CU.MainEntry.HasComment) then
    begin
      if CU.HasDesigner then
        Tail := '; expected "' + UnitEntryText(CU) + '"'
      else
        Tail := ', and ' + ExtractFileName(CU.PasPath) +
                ' has no form file (EResNotFound at runtime)';
      Add(prCreateForm, FMain, CF.Line, CF.Col, Format(
        'Application.CreateForm(%s, %s): %s has no designer comment in the ' +
        '%s clause - the IDE does not list %s under "Auto-create forms"%s',
        [CF.ClassName, CF.VarName, CU.UnitName, FClause, CF.VarName, Tail]),
        'no-designer-entry', False);
    end;
  end;
end;

function IssueLess(const A, B: TProjRefIssue): Boolean;
var
  C : Integer;
begin
  C := CompareText(A.FileName, B.FileName);
  if C <> 0 then Exit(C < 0);
  if A.Line <> B.Line then Exit(A.Line < B.Line);
  if A.Col <> B.Col then Exit(A.Col < B.Col);
  Result := Ord(A.Rule) < Ord(B.Rule);
end;

procedure TProjectAnalysis.SortIssues;
var
  i, j : Integer;
  T    : TProjRefIssue;
begin
  // Wenige Funde je Projekt: Einfuegesortierung, stabil und ohne
  // anonyme Vergleicher (FPC 3.2.2 kennt keine).
  for i := 1 to FIssues.Count - 1 do
  begin
    T := FIssues[i];
    j := i - 1;
    while (j >= 0) and IssueLess(T, FIssues[j]) do
    begin
      FIssues[j + 1] := FIssues[j];
      Dec(j);
    end;
    FIssues[j + 1] := T;
  end;
end;

procedure TProjectAnalysis.Run;
var
  U     : TDesignerUnitFacts;
  i     : Integer;
  Mine  : TList<TProjRefIssue>;
  Outer : TList<TProjRefIssue>;
begin
  if not Load then Exit;
  // Eigene Liste, damit die Sortierung fremde Eintraege des Aufrufers
  // nicht umstellt.
  Outer := FIssues;
  Mine := TList<TProjRefIssue>.Create;
  try
    FIssues := Mine;
    for U in FUnits do
    begin
      if U.Ignored then Continue;
      RuleDpr(U);
      RuleDproj(U);
      RuleInlineFrames(U);
      RuleAncestor(U);
    end;
    RuleUnitLists;
    RuleCreateForms;
    SortIssues;
    for i := 0 to Mine.Count - 1 do
      Outer.Add(Mine[i]);
  finally
    FIssues := Outer;
    Mine.Free;
  end;
end;

class procedure TProjectDesignerFacts.AnalyzeProject(const AProjectFile: string;
  AIssues: TList<TProjRefIssue>; AIsIgnored: TPathPredicate);
var
  A : TProjectAnalysis;
begin
  if (AIssues = nil) or (AProjectFile = '') or not FileExists(AProjectFile) then
    Exit;
  A := TProjectAnalysis.Create(AProjectFile, AIssues, AIsIgnored);
  try
    A.Run;
  finally
    A.Free;
  end;
end;

end.
