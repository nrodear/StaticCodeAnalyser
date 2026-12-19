unit uIDECompilerMessages;

// Editorhilfen fuer Compiler-Meldungen, Stufe 2 (Konzept_CompilerMeldungen_
// Editorhilfen_2026-12-16.md, lokal): der LESER im IDE-Plugin. Nach jedem
// Compilieren liest er den Reiter "Erzeugen"/"Build" des Meldungsfensters,
// zerlegt den Text (uCompilerMessageParse), loest die Dateinamen ueber die
// Projektmodule zu vollen Pfaden auf (uCompilerMessageResolve) und spielt
// das Ergebnis in den prozessweiten Speicher (uCompilerMessageStore).
//
// EIGENER KANAL (E3): kein TLeakFinding, nichts hiervon erreicht Scan,
// SARIF, Baseline oder Fundzahlen. Abnehmer ist erst Stufe 3 (Birne/Menue).
//
// Weg A (E1), D12 und D13 (E2), gemessen im Spike (Stufe 0): die ToolsAPI
// kann Meldungen nur schreiben, nicht lesen; IOTAModuleErrors liefert keine
// W/H-Meldungen (Stufe 0b). Also wie die ClaudeCompile-Bruecke:
//   1. IOTAMessageServices.GetGroup('Build'/'Erzeugen'/...) +
//      ShowMessageView - den Build-Reiter nach vorn holen (sonst liest man
//      den AKTIVEN Reiter, Nebenbefund 1 im Messprotokoll);
//   2. im Lokalmenue des TMessageViewForm die Eintraege EditSelectAll und
//      EditCopyItem klicken (nur ueber den Komponentennamen - sprach-
//      unabhaengig; Beschriftungen raten wir nicht);
//   3. Text aus der Zwischenablage;
//   4. (seit Stufe 3) die Ansicht zuruecksetzen: Markierung des Baums
//      aufheben (ClearSelection ueber RTTI - die IDE nutzt einen
//      VirtualTree, der Unit-Name ist intern), vorher aktiven Reiter wieder
//      zeigen (Beschriftung des Reiters = Gruppenname, GetGroup +
//      ShowMessageView; sonst TabIndex), die aktive Seite eines Andock-
//      Reiters darueber zuruecksetzen, eine vorher unsichtbare Ansicht
//      wieder verbergen und den Fokus zurueckgeben - sofort und noch einmal
//      ueber eine gepostete Nachricht (die IDE verschiebt den Fokus nach
//      ShowMessageView auch spaeter noch). Was davon greift, sagt die Spur
//      ('view: ...').
// Fehlt eines davon (IDE-Update benennt etwas um), meldet der Leser das
// SICHTBAR: einmal je IDE-Sitzung eine Titelzeile in der eigenen Gruppe
// 'Static Code Analyser' des Meldungsfensters, dazu jedes Mal Debug-Ausgabe
// (Praefix 'SCA DCC') und - mit Schalter - die Diagnose-Spur. Nie still.
//
// ZWISCHENABLAGE: vor dem Kopieren werden ALLE Formate gesichert und danach
// zurueckgespielt (HGLOBAL-Formate als Bytes, CF_ENHMETAFILE als Kopie;
// reine GDI-/Privat-Handles lassen sich nicht kopieren - Windows bildet
// CF_BITMAP aus CF_DIB und CF_METAFILEPICT aus CF_ENHMETAFILE selbst nach,
// was dann fehlt, zaehlt die Spur als 'skipped'). Damit die Kopie nicht im
// Zwischenablage-Verlauf (Win+V) landet, haelt der Leser die Ablage
// SELBST offen (Vcl.Clipbrd.Clipboard.Open), waehrend die IDE kopiert: die
// IDE schreibt ueber dasselbe TClipboard-Objekt (vcl-Laufzeitpaket), ihr
// Open/Close schachtelt nur, und erst unser Close macht die Aenderung
// sichtbar - dann aber schon mit dem zurueckgespielten Inhalt und den
// Markierungen 'ExcludeClipboardContentFromMonitorProcessing',
// 'CanIncludeInClipboardHistory'=0 und 'CanUploadToCloudClipboard'=0
// (sonst stuende der alte Inhalt ein zweites Mal im Verlauf). Kopiert die
// IDE an TClipboard vorbei (eigenes OpenClipboard/OLE), scheitert das bei
// offener Ablage; dann folgt ein zweiter Versuch ohne Klammer ('plain'),
// bei dem die Kopie im Verlauf landen KANN - die Spur nennt den Weg.
//
// ZEITPUNKT: IOTACompileNotifier. Im Notifier selbst wird nichts gelesen -
// ProjectGroupCompileFinished (bzw. ProjectCompileFinished ohne Gruppe)
// postet nur eine Nachricht an ein eigenes Hilfsfenster; gelesen wird,
// wenn die IDE ihre Nachrichtenschleife wieder erreicht. Clean liest
// nichts; ein Hintergrund-Compile (crOTABackground) auch nicht.
//
// LAUFART: Rahmen im Text (Zerleger) und Modus aus ProjectGroupCompile-
// Started werden zusammengefuehrt (CombineCompilerRunKind, im Zweifel
// Make). Ein vollstaendiger Build vergisst nur die Dateien der uebersetzten
// Projekte (TCompilerMessageStore.ApplyScoped).
//
// TEXT-HASH je ersetzter Datei: aus dem Editor-Puffer, wenn die Datei offen
// ist, sonst von der Platte (CompilerFileTextHash, gleiche Bildung wie in
// uCompilerMessageResolve).
//
// UI-Element 'CompilerMessages' (uIDEExpert, SortKey 100), seit 2026-12-19
// Standard AN: aus mit [UI] Element.CompilerMessages=0 in der analyser.ini;
// die Umgebungsvariable SCA_COMPILER_MESSAGES=1 im Prozess der IDE schaltet
// es fuer Testinstanzen auch gegen ein =0 ein. Abbau ueber dieselbe Registry
// (UnregisterCompilerMessages): Notifier ab, Hilfsfenster weg (damit
// verfallen gepostete Nachrichten), Speicher frei; die finalization ist nur
// das Netz.
//
// DIAGNOSE-SPUR, standardmaessig AUS: nur solange %TEMP%\sca-dccmsg-
// trace.on liegt (Muster sca-bulbtrace). Dann haengt jeder Lauf einen Block
// an %TEMP%\sca-dccmsg-trace.log: Rohtext-Zeilen, Laufart (Rahmen, IDE,
// Ergebnis), Meldungen, aufgeloeste/unaufgeloeste Dateien, Ablage-Weg und
// danach den Speicher je Datei (voller Pfad, Zahl, Zeilen, Hash). Kein Egress.
// Seit Stufe 3 dazu je Meldung, was Birne und Kontextmenue an ihrer Zeile
// anbieten ('offer ...': Herkunft, Gluehbirne ja/nein, Eintraege) - ueber
// dieselbe Abfrage (CompilerMessagesAtEditorLine) und dasselbe Menuemodell.
//
// STUFE 3 - ABNEHMER (eigener Kanal E3): CompilerMessagesAtEditorLine
// liefert Birne (uIDEFindingBulb) und Editor-Kontextmenue (uIDEAnalyser-
// Form) die Meldungen einer Editorzeile als TCompilerMessageRef. Ist der
// Text der Datei seit dem Lesen geaendert (Hash), gilt eine Meldung nur,
// wenn ihr Zeilentext genau einmal wiedergefunden wird
// (uCompilerMessageResolve.CompilerMessagesAtLine), sonst kommt sie als
// veraltet. Kein IOTAEditLineTracker wie im Highlighter: der Zeilentext
// prueft zugleich, dass die Zeile noch dieselbe ist, und es gibt keine
// Tracker-Lebensdauer an Editor-Puffern.
//
// HANDTEST-SCHALTER (nur eigene Testinstanzen, Umgebungsvariable des
// IDE-Prozesses wie SCA_COMPILER_MESSAGES): SCA_COMPILER_MESSAGES_APPLY=
// H2443 fuehrt nach jedem Lesen die erste verfuegbare Hilfe jeder frischen
// Meldung dieser Nummer aus (Editor-Puffer, ein Undo-Schritt) und schreibt
// das Ergebnis in die Spur - damit laesst sich "Hilfe anwenden, neu
// compilieren, Meldung weg" ohne Mausklick belegen. Seit Stufe 5 auch eine
// Liste 'W1010,W1035,...': je Lesen nur die ERSTE Nummer der Liste, zu der
// eine frische Meldung eine verfuegbare Hilfe hat - der naechste Lauf
// zeigt, ob ihre Meldung weg ist, und nimmt die naechste (eine Instanz,
// eine Nummer je Compilieren). Ohne die Variable passiert nichts.

interface

uses
  uFindingActions,    // TCompilerMessageRef
  uCompilerMessageStore;

// Anmelde-/Abbau-Seite des UI-Elements 'CompilerMessages'. Idempotent.
procedure RegisterCompilerMessages;
procedure UnregisterCompilerMessages;

// Der prozessweite Speicher; nil, solange das Element nicht angemeldet ist.
// Nur im IDE-Hauptthread benutzen.
function CompilerMessageStore: TCompilerMessageStore;

// True, wenn im Prozess SCA_COMPILER_MESSAGES=1 gesetzt ist: schaltet das
// Element auch gegen [UI] Element.CompilerMessages=0 ein (Handtest in einer
// eigenen IDE-Instanz).
function CompilerMessagesForcedByEnvironment: Boolean;

// Text-Hash einer Datei, wie der Leser ihn je Lauf merkt: Editor-Puffer,
// wenn die Datei offen ist, sonst die Datei. '' ohne Pfad oder bei
// Lesefehler. Nur im IDE-Hauptthread.
function CompilerFileTextHash(const AFileName: string): string;

// Text einer Datei wie fuer den Hash: Editor-Puffer, wenn offen, sonst die
// Datei. False ohne Pfad oder bei Lesefehler. Nur im IDE-Hauptthread.
function ReadCompilerFileText(const AFileName: string; out AText: string): Boolean;

// Stufe 3: die Compiler-Meldungen an Editorzeile ALine von AFile (voller
// Pfad), fuer Birne und Kontextmenue. Leer, solange das Element aus ist
// oder die Datei keine Meldung hat. Liest dafuer den aktuellen Text (Puffer
// oder Platte) - nur, wenn die Datei Meldungen hat. Nur im IDE-Hauptthread.
function CompilerMessagesAtEditorLine(const AFile: string;
  ALine: Integer): TArray<TCompilerMessageRef>;

implementation

// noinspection-file ExceptionTooGeneral
// Im IDE-Prozess darf keine Ausnahme aus Notifier, Hilfsfenster oder
// Ablage in die IDE entweichen - AUSSER einem erschoepften Stapel und
// EAbort (wie uIDEFindingBulb).

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes,
  System.IOUtils, System.TypInfo, System.Diagnostics, System.Rtti,
  System.Generics.Collections, System.Generics.Defaults, System.StrUtils,
  Vcl.Forms, Vcl.Controls, Vcl.Menus, Vcl.Clipbrd,
  ToolsAPI,
  uCrashDiag,             // EStackExhausted - nie verschlucken
  uLocalization,
  uCompilerMessageParse,
  uCompilerMessageResolve,
  uIDEDpccKnowledge,      // E2003: Wissen aus dpcc (Quelle, Vorab-Laden)
  uFindingActionMenu;     // Spur 'offer': dasselbe Modell wie Birne/Menue

const
  ENV_FORCE          = 'SCA_COMPILER_MESSAGES';
  ENV_APPLY          = 'SCA_COMPILER_MESSAGES_APPLY';
  TRACE_SWITCH       = 'sca-dccmsg-trace.on';
  TRACE_FILE         = 'sca-dccmsg-trace.log';
  WM_READ_MESSAGES   = WM_USER + 1;  // eigenes Hilfsfenster - Wert frei
  WM_RESTORE_FOCUS   = WM_USER + 2;
  MESSAGE_VIEW_FORM  = 'TMessageViewForm';
  MESSAGE_TREE_PART  = 'MessageTreeView';
  OWN_GROUP          = 'Static Code Analyser';
  MAX_BUFFER_BYTES   = 16 * 1024 * 1024;
  // Gemessen D12+D13 (Stufe 0); weitere Namen nur nach Messung.
  SELECT_ALL_NAMES : array[0..1] of string = ('EditSelectAll', 'MVSelectAll');
  COPY_NAMES       : array[0..1] of string = ('EditCopyItem', 'MVCopyItem');
  // Gruppenname des Build-Reiters: API-Name, dazu Beschriftungen je
  // IDE-Sprache (wie ClaudeCompile.MsgView.ShowBuildTab).
  BUILD_GROUP_NAMES : array[0..3] of string = ('Build', 'Erzeugen',
    'Construire', 'Compilar');

type
  TClipMode = (cmNested, cmPlain);

  TSavedClipFormat = record
    Format : UINT;
    Data   : TBytes;        // HGLOBAL-Formate
    Emf    : HENHMETAFILE;  // CF_ENHMETAFILE (eigene Kopie), sonst 0
  end;

  TCaptureInfo = record
    Mode      : TClipMode;
    Saved     : Integer;   // gesicherte Formate
    Skipped   : Integer;   // nicht sicherbare Formate
    SeqBefore : DWORD;
    SeqAfter  : DWORD;
    Group     : string;    // Name des gezeigten Build-Reiters
    View      : string;    // was beim Zuruecksetzen der Ansicht griff (Spur)
  end;

  // Eine Andock-Seite ueber dem Meldungsfenster (Eigenschaft ActivePage).
  TPageSnap = record
    Host : TControl;
    Page : TObject;
  end;

  // Die Ansicht vor dem Lesen (Schritt 4 im Kopf). Gilt nur innerhalb von
  // Capture - Objektverweise ueberleben keinen Nachrichtenumlauf; nach
  // aussen geht nur FocusWnd (ein Fenster-Handle, IsWindow prueft es).
  TViewSnapshot = record
    FormExisted : Boolean;
    WasVisible  : Boolean;
    TabHolder   : TWinControl;  // Reiterleiste ('Tabs' + 'TabIndex'), nil = keine
    TabIndex    : Integer;
    TabCaption  : string;       // Beschriftung des aktiven Reiters
    Pages       : TArray<TPageSnap>;
    FocusWnd    : HWND;
  end;

  TCompilerMessageReader = class
  strict private
    FWnd           : HWND;
    FStore         : TCompilerMessageStore;
    FNotifiedKind  : TCompilerRunKind;
    FSkipRead      : Boolean;           // Clean
    FGroupActive   : Boolean;
    FCompiled      : TStringList;       // .dproj der uebersetzten Projekte
    FResult        : TOTACompileResult;
    FReported      : Boolean;           // sichtbare Meldung schon gezeigt
    FPreferPlain   : Boolean;           // 'nested' hat nie Text geliefert
    FRuns          : Integer;
    FFocusWnd      : HWND;              // Fokus vor dem Lesen (WM_RESTORE_FOCUS)
    procedure WndProc(var AMsg: TMessage);
    procedure ReadNow;
    function Capture(out AText: string; out AInfo: TCaptureInfo;
      out AFailure: string): Boolean;
    function CopyShownTab(AForm: TCustomForm; out AText: string;
      var AInfo: TCaptureInfo; out AFailure: string;
      out ATree: TWinControl): Boolean;
    procedure RestoreFocusLate;
    procedure ProbeOffers;
    procedure ReportFailure(const AReason: string);
    procedure CollectFiles(out ACandidates, AScope: TArray<string>);
    procedure TraceRun(const AText: string; const AParsedKind: TCompilerRunKind;
      const AOutput: TCompilerOutput; const AStats: TCompilerResolveStats;
      const AInfo: TCaptureInfo; AMs: Int64);
  public
    constructor Create;
    destructor Destroy; override;
    procedure GroupStarted(AMode: TOTACompileMode);
    procedure ProjectStarted(const AProjectFile: string; AMode: TOTACompileMode);
    procedure Finished(AResult: TOTACompileResult; AGroup: Boolean);
    property Store: TCompilerMessageStore read FStore;
  end;

  // Der Notifier haelt nur die Weiterleitung; Zustand liegt im Leser.
  TCompileWatch = class(TInterfacedObject, IOTACompileNotifier)
  public
    procedure ProjectCompileStarted(const Project: IOTAProject; Mode: TOTACompileMode);
    procedure ProjectCompileFinished(const Project: IOTAProject; Result: TOTACompileResult);
    procedure ProjectGroupCompileStarted(Mode: TOTACompileMode);
    procedure ProjectGroupCompileFinished(Result: TOTACompileResult);
  end;

var
  GReader     : TCompilerMessageReader = nil;
  GWatch      : IOTACompileNotifier = nil;  // haelt den Notifier am Leben
  GWatchIndex : Integer = -1;

{ ---- Debug-Ausgabe und Diagnose-Spur ---- }

procedure DccLog(const AText: string);
begin
  // noinspection DebugOutput
  OutputDebugString(PChar('SCA DCC ' + AText));
end;

function TracePath(const AName: string): string;
var
  Dir : string;
begin
  Dir := TPath.GetTempPath;
  if Dir = '' then
    Exit('');
  Result := IncludeTrailingPathDelimiter(Dir) + AName;
end;

function TraceOn: Boolean;
// Einmal je Lauf gefragt (nach jedem Compilieren) - kein Takt, kein Puffer.
var
  P : string;
begin
  P := TracePath(TRACE_SWITCH);
  Result := (P <> '') and FileExists(P);
end;

procedure TraceAppend(const AText: string);
// Wie FlushBulbTrace: reine Win32-Aufrufe, ein Schreibfehler ist ein
// Rueckgabewert. Ohne Schalter ein No-op.
var
  Data    : UTF8String;
  Handle  : THandle;
  Written : DWORD;
  P       : string;
begin
  if not TraceOn then Exit;
  try
    P := TracePath(TRACE_FILE);
    Data := UTF8Encode(FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now,
      TFormatSettings.Invariant) + ' ' + AText + sLineBreak);
    Handle := CreateFile(PChar(P), FILE_APPEND_DATA,
      FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_ALWAYS,
      FILE_ATTRIBUTE_NORMAL, 0);
    if Handle = INVALID_HANDLE_VALUE then Exit;
    WriteFile(Handle, PAnsiChar(Data)^, Length(Data), Written, nil);
    CloseHandle(Handle);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      DccLog('trace ' + E.Message);
  end;
end;

{ ---- Hilfen ---- }

function RunKindName(AKind: TCompilerRunKind): string;
begin
  case AKind of
    crkBuild : Result := 'Build';
    crkMake  : Result := 'Make';
  else
    Result := 'Unknown';
  end;
end;

function ModeToRunKind(AMode: TOTACompileMode): TCompilerRunKind;
begin
  case AMode of
    cmOTABuild : Result := crkBuild;
    cmOTAMake, cmOTAMakeUnit, cmOTACheck, cmOTALink : Result := crkMake;
  else
    Result := crkUnknown;
  end;
end;

function CompilerMessagesForcedByEnvironment: Boolean;
begin
  Result := GetEnvironmentVariable(ENV_FORCE) = '1';
end;

function CompilerMessageStore: TCompilerMessageStore;
begin
  if Assigned(GReader) then
    Result := GReader.Store
  else
    Result := nil;
end;

function ReadSourceEditorBytes(const AEditor: IOTASourceEditor;
  out ABytes: TBytes): Boolean;
// Wie uIDEEditorIntegration.ReadEditorBytes: Puffer als UTF-8-Bytes.
const
  BLOCK = 16384;
var
  Reader : IOTAEditReader;
  Chunk  : TBytes;
  Got    : Integer;
  Total  : Integer;
begin
  Result := False;
  ABytes := nil;
  Reader := AEditor.CreateReader;
  if not Assigned(Reader) then Exit;
  SetLength(Chunk, BLOCK);
  Total := 0;
  repeat
    Got := Reader.GetText(Total, PAnsiChar(@Chunk[0]), BLOCK);
    if Got > 0 then
    begin
      if Total + Got > MAX_BUFFER_BYTES then
        Exit;
      SetLength(ABytes, Total + Got);
      Move(Chunk[0], ABytes[Total], Got);
      Inc(Total, Got);
    end;
  until Got < BLOCK;
  Result := True;
end;

function ReadCompilerFileText(const AFileName: string; out AText: string): Boolean;
var
  Services : IOTAModuleServices;
  Module   : IOTAModule;
  Editor   : IOTASourceEditor;
  I        : Integer;
  Bytes    : TBytes;
  Stream   : TFileStream;
begin
  Result := False;
  AText := '';
  if ExtractFilePath(AFileName) = '' then Exit;
  try
    if Supports(BorlandIDEServices, IOTAModuleServices, Services) then
    begin
      Module := Services.FindModule(AFileName);
      if Assigned(Module) then
        for I := 0 to Module.ModuleFileCount - 1 do
          if Supports(Module.ModuleFileEditors[I], IOTASourceEditor, Editor)
             and SameText(Editor.FileName, AFileName) then
          begin
            if not ReadSourceEditorBytes(Editor, Bytes) then Exit;
            AText := CompilerBufferText(Bytes);
            Exit(True);
          end;
    end;
    if not FileExists(AFileName) then Exit;
    Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    try
      if Stream.Size > MAX_BUFFER_BYTES then Exit;
      SetLength(Bytes, Stream.Size);
      if Length(Bytes) > 0 then
        Stream.ReadBuffer(Bytes[0], Length(Bytes));
    finally
      Stream.Free;
    end;
    AText := CompilerFileText(Bytes);
    Result := True;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
    begin
      DccLog('read ' + AFileName + ': ' + E.Message);
      AText := '';
      Result := False;
    end;
  end;
end;

function CompilerFileTextHash(const AFileName: string): string;
var
  Text : string;
begin
  if ReadCompilerFileText(AFileName, Text) then
    Result := CompilerTextHash(Text)
  else
    Result := '';
end;

function CompilerMessagesAtEditorLine(const AFile: string;
  ALine: Integer): TArray<TCompilerMessageRef>;
var
  Store : TCompilerMessageStore;
  Msgs  : TArray<TCompilerMessage>;
  Hash  : string;
  Text  : string;
  At    : TCompilerMessageAt;
  Ref   : TCompilerMessageRef;
begin
  Result := nil;
  Store := CompilerMessageStore;
  if not Assigned(Store) or (Store.FileCount = 0) or (AFile = '')
     or (ALine < 1) then Exit;
  Msgs := Store.MessagesForFile(AFile);
  if Length(Msgs) = 0 then Exit;
  Store.TryGetTextHash(AFile, Hash);
  // Nicht lesbar: Text '' - der Hash weicht ab, kein Zeilentext findet
  // sich, alles an seiner Zeile kommt als veraltet.
  ReadCompilerFileText(AFile, Text);
  for At in CompilerMessagesAtLine(Msgs, Hash, Text, ALine) do
  begin
    Ref := Default(TCompilerMessageRef);
    Ref.FileName  := AFile;
    Ref.Line      := At.Msg.Line;
    Ref.Number    := At.Msg.Number;
    Ref.Text      := At.Msg.Text;
    Ref.ArgsKnown := At.Msg.Lang in [cmlGerman, cmlEnglish];
    if Ref.ArgsKnown then
      Ref.Args := Copy(At.Msg.Args);
    Ref.Stale     := At.Place = cmpStale;
    Result := Result + [Ref];
  end;
end;

{ ---- Zwischenablage (nur bei offener Ablage aufrufen) ---- }

function IsHandleFormat(AFormat: UINT): Boolean;
// Formate, deren Daten kein HGLOBAL mit Bytes sind.
begin
  Result := (AFormat = CF_BITMAP) or (AFormat = CF_PALETTE)
    or (AFormat = CF_METAFILEPICT) or (AFormat = CF_OWNERDISPLAY)
    or (AFormat = CF_DSPBITMAP) or (AFormat = CF_DSPMETAFILEPICT)
    or (AFormat = CF_DSPENHMETAFILE)
    or ((AFormat >= CF_GDIOBJFIRST) and (AFormat <= CF_GDIOBJLAST))
    or ((AFormat >= CF_PRIVATEFIRST) and (AFormat <= CF_PRIVATELAST));
end;

function SaveClipboardFormats(out ASkipped: Integer): TArray<TSavedClipFormat>;
var
  Format : UINT;
  H      : THandle;
  P      : Pointer;
  Size   : NativeInt;
  Item   : TSavedClipFormat;
begin
  Result := nil;
  ASkipped := 0;
  Format := EnumClipboardFormats(0);
  while Format <> 0 do
  begin
    Item := Default(TSavedClipFormat);
    Item.Format := Format;
    if Format = CF_ENHMETAFILE then
    begin
      H := GetClipboardData(Format);
      if H <> 0 then
        Item.Emf := CopyEnhMetaFile(H, nil);
      if Item.Emf <> 0 then
        Result := Result + [Item]
      else
        Inc(ASkipped);
    end
    else if IsHandleFormat(Format) then
      Inc(ASkipped)
    else
    begin
      H := GetClipboardData(Format);
      P := nil;
      if H <> 0 then
        P := GlobalLock(H);
      if Assigned(P) then
      begin
        try
          Size := NativeInt(GlobalSize(H));
          SetLength(Item.Data, Size);
          if Size > 0 then
            Move(P^, Item.Data[0], Size);
        finally
          GlobalUnlock(H);
        end;
        Result := Result + [Item];
      end
      else
        Inc(ASkipped);
    end;
    Format := EnumClipboardFormats(Format);
  end;
end;

procedure FreeSavedFormats(var ASaved: TArray<TSavedClipFormat>);
var
  I : Integer;
begin
  for I := 0 to High(ASaved) do
    if ASaved[I].Emf <> 0 then
    begin
      DeleteEnhMetaFile(ASaved[I].Emf);
      ASaved[I].Emf := 0;
    end;
  ASaved := nil;
end;

procedure PutGlobal(AFormat: UINT; const AData: TBytes);
var
  H    : HGLOBAL;
  P    : Pointer;
  Size : NativeInt;
begin
  Size := Length(AData);
  if Size = 0 then
    Size := 1;
  H := GlobalAlloc(GMEM_MOVEABLE or GMEM_ZEROINIT, NativeUInt(Size));
  if H = 0 then Exit;
  P := GlobalLock(H);
  if Assigned(P) and (Length(AData) > 0) then
    Move(AData[0], P^, Length(AData));
  GlobalUnlock(H);
  // Bei Erfolg gehoert der Block der Ablage, sonst uns.
  if SetClipboardData(AFormat, H) = 0 then
    GlobalFree(H);
end;

procedure PutHistoryMarkers;
// Verlauf (Win+V), Cloud-Ablage und Ablage-Beobachter sollen den
// zurueckgespielten Inhalt nicht noch einmal aufnehmen.
const
  ZERO_DWORD : array[0..3] of Byte = (0, 0, 0, 0);
var
  Zero : TBytes;
begin
  Zero := TBytes.Create(ZERO_DWORD[0], ZERO_DWORD[1], ZERO_DWORD[2], ZERO_DWORD[3]);
  PutGlobal(RegisterClipboardFormat('ExcludeClipboardContentFromMonitorProcessing'), Zero);
  PutGlobal(RegisterClipboardFormat('CanIncludeInClipboardHistory'), Zero);
  PutGlobal(RegisterClipboardFormat('CanUploadToCloudClipboard'), Zero);
end;

procedure RestoreClipboardFormats(var ASaved: TArray<TSavedClipFormat>);
var
  I : Integer;
begin
  EmptyClipboard;
  for I := 0 to High(ASaved) do
    if ASaved[I].Emf <> 0 then
    begin
      // Bei Erfolg gehoert die Kopie der Ablage.
      if SetClipboardData(CF_ENHMETAFILE, ASaved[I].Emf) <> 0 then
        ASaved[I].Emf := 0;
    end
    else
      PutGlobal(ASaved[I].Format, ASaved[I].Data);
  if Length(ASaved) > 0 then
    PutHistoryMarkers;
  FreeSavedFormats(ASaved);
end;

function ReadClipboardUnicode: string;
var
  H   : THandle;
  P   : PChar;
  Max : NativeInt;
  Len : NativeInt;
begin
  Result := '';
  H := GetClipboardData(CF_UNICODETEXT);
  if H = 0 then Exit;
  P := GlobalLock(H);
  if not Assigned(P) then Exit;
  try
    Max := NativeInt(GlobalSize(H)) div SizeOf(Char);
    Len := 0;
    while (Len < Max) and (P[Len] <> #0) do
      Inc(Len);
    SetString(Result, P, Len);
  finally
    GlobalUnlock(H);
  end;
end;

{ ---- Meldungsfenster ---- }

function ShowBuildGroup(out AName: string): Boolean;
var
  Services : IOTAMessageServices;
  Group    : IOTAMessageGroup;
  Name     : string;
  All      : string;
  I        : Integer;
begin
  Result := False;
  AName := '';
  if not Supports(BorlandIDEServices, IOTAMessageServices, Services) then
    Exit;
  Group := nil;
  for Name in BUILD_GROUP_NAMES do
  begin
    Group := Services.GetGroup(Name);
    if Assigned(Group) then
      Break;
  end;
  if not Assigned(Group) then
  begin
    All := '';
    for I := 0 to Services.MessageGroupCount - 1 do
      if Assigned(Services.MessageGroup[I]) then
        All := All + ' "' + Services.MessageGroup[I].Name + '"';
    DccLog('build tab not found; groups:' + All);
    Exit;
  end;
  Services.ShowMessageView(Group);
  AName := Group.Name;
  Result := True;
end;

function FindFormByClass(const AClassName: string): TCustomForm;
var
  I : Integer;
begin
  Result := nil;
  for I := 0 to Screen.CustomFormCount - 1 do
    if SameText(Screen.CustomForms[I].ClassName, AClassName) then
      Exit(Screen.CustomForms[I]);
end;

function FindItemByName(AItem: TMenuItem; const ANames: array of string;
  ADepth: Integer): TMenuItem;
var
  I    : Integer;
  Name : string;
begin
  Result := nil;
  if (AItem = nil) or (ADepth > 4) then Exit;
  for I := 0 to AItem.Count - 1 do
  begin
    for Name in ANames do
      if SameText(AItem[I].Name, Name) then
        Exit(AItem[I]);
    Result := FindItemByName(AItem[I], ANames, ADepth + 1);
    if Assigned(Result) then Exit;
  end;
end;

function FindShowingTree(AParent: TWinControl; ADepth: Integer): TWinControl;
// Ein Baum je Reiter; der sichtbare ist der des gezeigten Reiters.
var
  I     : Integer;
  Child : TControl;
begin
  Result := nil;
  if (AParent = nil) or (ADepth > 12) then Exit;
  for I := 0 to AParent.ControlCount - 1 do
  begin
    Child := AParent.Controls[I];
    if not (Child is TWinControl) then Continue;
    if (Pos(LowerCase(MESSAGE_TREE_PART), LowerCase(Child.Name)) > 0)
       and TWinControl(Child).Showing then
      Exit(TWinControl(Child));
    Result := FindShowingTree(TWinControl(Child), ADepth + 1);
    if Assigned(Result) then Exit;
  end;
end;

function PopupMenuOf(AControl: TControl): TPopupMenu;
var
  Obj : TObject;
begin
  Result := nil;
  if GetPropInfo(AControl, 'PopupMenu') = nil then Exit;
  Obj := GetObjectProp(AControl, 'PopupMenu');
  if Obj is TPopupMenu then
    Result := TPopupMenu(Obj);
end;

procedure SafeFocus(AControl: TWinControl);
begin
  if Assigned(AControl) and AControl.CanFocus then
    try
      AControl.SetFocus;
    except
      on EStackExhausted do raise;
      on EAbort do raise;
      on E: Exception do
        DccLog('focus ' + E.Message);
    end;
end;

{ ---- Ansicht zuruecksetzen (Schritt 4 im Kopf) ---- }

function HasProp(AObj: TObject; const AName: string; AKind: TTypeKind): Boolean;
var
  Info : PPropInfo;
begin
  Info := GetPropInfo(AObj, AName);
  Result := Assigned(Info) and (Info^.PropType^.Kind = AKind);
end;

function FindTabHolder(AParent: TWinControl; ADepth: Integer): TWinControl;
// Die Reiterleiste des Meldungsfensters: ein Steuerelement mit den
// veroeffentlichten Eigenschaften Tabs (TStrings) und TabIndex - TTabSet
// und TTabControl haben beide; welches die IDE nimmt, ist intern.
var
  I     : Integer;
  Child : TControl;
begin
  Result := nil;
  if (AParent = nil) or (ADepth > 8) then Exit;
  for I := 0 to AParent.ControlCount - 1 do
  begin
    Child := AParent.Controls[I];
    if not (Child is TWinControl) then Continue;
    if HasProp(Child, 'Tabs', tkClass) and HasProp(Child, 'TabIndex', tkInteger)
       and (GetObjectProp(Child, 'Tabs') is TStrings) then
      Exit(TWinControl(Child));
    Result := FindTabHolder(TWinControl(Child), ADepth + 1);
    if Assigned(Result) then Exit;
  end;
end;

function TakeViewSnapshot(AForm: TCustomForm): TViewSnapshot;
var
  Tabs : TStrings;
  P    : TWinControl;
  Page : TPageSnap;
begin
  Result := Default(TViewSnapshot);
  Result.TabIndex := -1;
  Result.FocusWnd := GetFocus;
  if not Assigned(AForm) then Exit;
  try
    Result.FormExisted := True;
    Result.WasVisible := AForm.Visible;
    Result.TabHolder := FindTabHolder(AForm, 0);
    if Assigned(Result.TabHolder) then
    begin
      Result.TabIndex := GetOrdProp(Result.TabHolder, 'TabIndex');
      Tabs := TStrings(GetObjectProp(Result.TabHolder, 'Tabs'));
      if (Result.TabIndex >= 0) and (Result.TabIndex < Tabs.Count) then
        Result.TabCaption := Tabs[Result.TabIndex];
    end;
    // Angedockt: die Seite eines Andock-Reiters darueber (ActivePage).
    P := AForm.Parent;
    while Assigned(P) do
    begin
      if HasProp(P, 'ActivePage', tkClass) then
      begin
        Page.Host := P;
        Page.Page := GetObjectProp(P, 'ActivePage');
        Result.Pages := Result.Pages + [Page];
      end;
      P := P.Parent;
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      DccLog('view snapshot ' + E.Message);
  end;
end;

function ClearTreeSelection(ATree: TWinControl): string;
// '' = Markierung aufgehoben, sonst der Grund. Der Baum der IDE ist ein
// VirtualTree (Stufe 0: TBetterHintWindowVirtualDrawTree); seine Unit ist
// intern, darum ueber RTTI und nur die Form ohne Parameter.
var
  Ctx : TRttiContext;
  T   : TRttiType;
  M   : TRttiMethod;
begin
  if not Assigned(ATree) then Exit('no tree');
  T := Ctx.GetType(ATree.ClassType);
  if Assigned(T) then
    for M in T.GetMethods('ClearSelection') do
      if Length(M.GetParameters) = 0 then
      begin
        M.Invoke(ATree, []);
        Exit('');
      end;
  Result := 'no ClearSelection in RTTI of ' + ATree.ClassName;
end;

function RestoreView(const ASnap: TViewSnapshot; AForm: TCustomForm;
  ATree: TWinControl; const ABuildGroup: string): string;
// Schritt 4 im Kopf ohne den Fokus (den gibt Capture zurueck). Liefert,
// was griff - fuer die Spur.
var
  Parts    : TArray<string>;
  Services : IOTAMessageServices;
  Group    : IOTAMessageGroup;
  Page     : TPageSnap;
  Why      : string;

  procedure Note(const AText: string);
  begin
    Parts := Parts + [AText];
  end;

begin
  Parts := nil;
  try
    Why := ClearTreeSelection(ATree);
    if Why = '' then
      Note('deselected')
    else
      Note(Why);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      Note('deselect ' + E.ClassName + ': ' + E.Message);
  end;
  try
    if ASnap.TabCaption = '' then
      Note('tab unknown')
    else if SameText(ASnap.TabCaption, ABuildGroup) then
      Note('tab was build')
    else
    begin
      Group := nil;
      if Supports(BorlandIDEServices, IOTAMessageServices, Services) then
        Group := Services.GetGroup(ASnap.TabCaption);
      if Assigned(Group) then
      begin
        Services.ShowMessageView(Group);
        Note('tab "' + ASnap.TabCaption + '" by group');
      end
      else if Assigned(ASnap.TabHolder) then
      begin
        SetOrdProp(ASnap.TabHolder, 'TabIndex', ASnap.TabIndex);
        Note('tab "' + ASnap.TabCaption + '" by index');
      end;
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      Note('tab ' + E.ClassName + ': ' + E.Message);
  end;
  for Page in ASnap.Pages do
    try
      if Assigned(Page.Page)
         and (GetObjectProp(Page.Host, 'ActivePage') <> Page.Page) then
      begin
        SetObjectProp(Page.Host, 'ActivePage', Page.Page);
        Note('dock page restored');
      end;
    except
      on EStackExhausted do raise;
      on EAbort do raise;
      on E: Exception do
        Note('dock page ' + E.ClassName + ': ' + E.Message);
    end;
  try
    if Assigned(AForm) and AForm.Visible
       and (not ASnap.FormExisted or not ASnap.WasVisible) then
    begin
      AForm.Hide;
      Note('hidden again');
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      Note('hide ' + E.ClassName + ': ' + E.Message);
  end;
  Result := string.Join(' ', Parts);
end;

{ ---- TCompileWatch ---- }

procedure TCompileWatch.ProjectCompileStarted(const Project: IOTAProject;
  Mode: TOTACompileMode);
begin
  try
    if Assigned(GReader) and Assigned(Project) then
      GReader.ProjectStarted(Project.FileName, Mode);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      DccLog('ProjectCompileStarted ' + E.Message);
  end;
end;

procedure TCompileWatch.ProjectCompileFinished(const Project: IOTAProject;
  Result: TOTACompileResult);
begin
  try
    if Assigned(GReader) then
      GReader.Finished(Result, False);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      DccLog('ProjectCompileFinished ' + E.Message);
  end;
end;

procedure TCompileWatch.ProjectGroupCompileStarted(Mode: TOTACompileMode);
begin
  try
    if Assigned(GReader) then
      GReader.GroupStarted(Mode);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      DccLog('ProjectGroupCompileStarted ' + E.Message);
  end;
end;

procedure TCompileWatch.ProjectGroupCompileFinished(Result: TOTACompileResult);
begin
  try
    if Assigned(GReader) then
      GReader.Finished(Result, True);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      DccLog('ProjectGroupCompileFinished ' + E.Message);
  end;
end;

{ ---- TCompilerMessageReader ---- }

constructor TCompilerMessageReader.Create;
begin
  inherited Create;
  FStore := TCompilerMessageStore.Create;
  FCompiled := TStringList.Create;
  FCompiled.CaseSensitive := False;
  FCompiled.Duplicates := dupIgnore;
  FCompiled.Sorted := True;
  FWnd := AllocateHWnd(WndProc);
end;

destructor TCompilerMessageReader.Destroy;
begin
  // Fenster zuerst: gepostete, noch nicht gelesene Nachrichten verfallen.
  if FWnd <> 0 then
    DeallocateHWnd(FWnd);
  FWnd := 0;
  FCompiled.Free;
  FStore.Free;
  inherited;
end;

procedure TCompilerMessageReader.GroupStarted(AMode: TOTACompileMode);
begin
  FGroupActive := True;
  FCompiled.Clear;
  FNotifiedKind := ModeToRunKind(AMode);
  FSkipRead := AMode = cmOTAClean;
end;

procedure TCompilerMessageReader.ProjectStarted(const AProjectFile: string;
  AMode: TOTACompileMode);
begin
  if not FGroupActive then
  begin
    FCompiled.Clear;
    FNotifiedKind := ModeToRunKind(AMode);
    FSkipRead := AMode = cmOTAClean;
  end;
  if AProjectFile <> '' then
    FCompiled.Add(AProjectFile);
end;

procedure TCompilerMessageReader.Finished(AResult: TOTACompileResult;
  AGroup: Boolean);
// Ohne Gruppe liest das Projekt-Ende, mit Gruppe erst ihr Ende - sonst
// wuerde nach jedem Projekt einer Gruppe einmal gelesen.
begin
  if AGroup then
    FGroupActive := False
  else if FGroupActive then
    Exit;
  FResult := AResult;
  if FSkipRead then
  begin
    TraceAppend('skip clean');
    Exit;
  end;
  if AResult = crOTABackground then
  begin
    TraceAppend('skip background compile');
    Exit;
  end;
  if FWnd <> 0 then
    PostMessage(FWnd, WM_READ_MESSAGES, 0, 0);
end;

procedure TCompilerMessageReader.WndProc(var AMsg: TMessage);
begin
  if AMsg.Msg = WM_READ_MESSAGES then
  begin
    try
      ReadNow;
    except
      on EStackExhausted do raise;
      on EAbort do raise;
      on E: Exception do
        ReportFailure(_('unexpected error (%s)', [E.ClassName + ': ' + E.Message]));
    end;
    AMsg.Result := 0;
  end
  else if AMsg.Msg = WM_RESTORE_FOCUS then
  begin
    try
      RestoreFocusLate;
    except
      on EStackExhausted do raise;
      on EAbort do raise;
      on E: Exception do
        DccLog('late focus ' + E.Message);
    end;
    AMsg.Result := 0;
  end
  else
    AMsg.Result := DefWindowProc(FWnd, AMsg.Msg, AMsg.WParam, AMsg.LParam);
end;

procedure TCompilerMessageReader.RestoreFocusLate;
// Zweiter Versuch (Schritt 4 im Kopf): hatte vor dem Lesen ein Fenster
// dieses Threads den Fokus und hat ihn jetzt ein anderes, bekommt er ihn
// zurueck. Ein inzwischen zerstoertes oder verborgenes Fenster nicht.
var
  Wnd  : HWND;
  Ctrl : TWinControl;
begin
  Wnd := FFocusWnd;
  FFocusWnd := 0;
  if (Wnd = 0) or not IsWindow(Wnd) or not IsWindowVisible(Wnd) then Exit;
  if GetFocus = Wnd then Exit;
  Ctrl := FindControl(Wnd);
  if Assigned(Ctrl) then
    SafeFocus(Ctrl)
  else
    Winapi.Windows.SetFocus(Wnd);
  TraceAppend('focus restored late');
end;

procedure TCompilerMessageReader.ReportFailure(const AReason: string);
var
  Services : IOTAMessageServices;
  Group    : IOTAMessageGroup;
begin
  DccLog('read failed: ' + AReason);
  TraceAppend('FAILED ' + AReason);
  if FReported then Exit;
  FReported := True;
  try
    if not Supports(BorlandIDEServices, IOTAMessageServices, Services) then
      Exit;
    Group := Services.GetGroup(OWN_GROUP);
    if not Assigned(Group) then
      Group := Services.AddMessageGroup(OWN_GROUP);
    Services.AddTitleMessage(_('Static Code Analyser could not read the ' +
      'compiler messages: %s. The editor help for compiler messages stays ' +
      'without data; this notice appears once per IDE session.', [AReason]),
      Group);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      DccLog('notice ' + E.Message);
  end;
end;

function TCompilerMessageReader.Capture(out AText: string;
  out AInfo: TCaptureInfo; out AFailure: string): Boolean;
// Schritte 1-4 aus dem Kopf. False mit AFailure = Ausfall (sichtbar zu
// melden); False mit AFailure = '' = voruebergehend (Ablage belegt).
var
  Snap      : TViewSnapshot;
  Form      : TCustomForm;
  Tree      : TWinControl;
  PrevFocus : TWinControl;
begin
  Result := False;
  AText := '';
  AFailure := '';
  AInfo := Default(TCaptureInfo);
  // Der Zustand VOR dem Umschalten (Schritt 4); die Ansicht kann noch nie
  // erzeugt worden sein (Form nil).
  Snap := TakeViewSnapshot(FindFormByClass(MESSAGE_VIEW_FORM));
  PrevFocus := Screen.ActiveControl;
  if not ShowBuildGroup(AInfo.Group) then
  begin
    AFailure := _('Build tab not found');
    Exit;
  end;
  Form := nil;
  Tree := nil;
  try
    Form := FindFormByClass(MESSAGE_VIEW_FORM);
    if not Assigned(Form) then
    begin
      AFailure := _('message view not found');
      Exit;
    end;
    Result := CopyShownTab(Form, AText, AInfo, AFailure, Tree);
  finally
    AInfo.View := RestoreView(Snap, Form, Tree, AInfo.Group);
    SafeFocus(PrevFocus);
    // Die IDE kann den Fokus nach ShowMessageView noch spaeter verschieben:
    // ein zweites Mal, wenn sie ihre Nachrichtenschleife erreicht.
    FFocusWnd := Snap.FocusWnd;
    if (FFocusWnd <> 0) and (FWnd <> 0) then
      PostMessage(FWnd, WM_RESTORE_FOCUS, 0, 0);
  end;
end;

function TCompilerMessageReader.CopyShownTab(AForm: TCustomForm;
  out AText: string; var AInfo: TCaptureInfo; out AFailure: string;
  out ATree: TWinControl): Boolean;
// Schritte 2-3 auf dem schon gezeigten Build-Reiter. ATree: der Baum, den
// Schritt 4 entmarkiert (nil, wenn keiner gefunden wurde).
var
  Menu      : TPopupMenu;
  SelectAll : TMenuItem;
  CopyItem  : TMenuItem;
  Saved     : TArray<TSavedClipFormat>;
  Mode      : TClipMode;
  Skipped   : Integer;
begin
  Result := False;
  AText := '';
  AFailure := '';
  ATree := nil;
  Menu := PopupMenuOf(AForm);
  if Assigned(Menu) and Assigned(Menu.OnPopup) then
    Menu.OnPopup(Menu);  // die IDE schaltet die Eintraege in OnPopup
  SelectAll := nil;
  CopyItem := nil;
  if Assigned(Menu) then
  begin
    SelectAll := FindItemByName(Menu.Items, SELECT_ALL_NAMES, 0);
    CopyItem := FindItemByName(Menu.Items, COPY_NAMES, 0);
  end;
  if not Assigned(SelectAll) or not Assigned(CopyItem) then
  begin
    AFailure := _('Select All or Copy is missing in the message view menu');
    Exit;
  end;

  ATree := FindShowingTree(AForm, 0);
  // Beide Eintraege wirken auf den fokussierten Baum; den Fokus gibt
  // Capture zurueck.
  SafeFocus(ATree);
  for Mode := Low(TClipMode) to High(TClipMode) do
  begin
    if (Mode = cmNested) and FPreferPlain then
      Continue;
    AInfo.Mode := Mode;
    AInfo.SeqBefore := GetClipboardSequenceNumber;
    try
      Clipboard.Open;
    except
      on EStackExhausted do raise;
      on EAbort do raise;
      on E: Exception do
      begin
        DccLog('clipboard busy: ' + E.Message);
        TraceAppend('clipboard busy: ' + E.Message);
        Exit;  // voruebergehend, keine sichtbare Meldung
      end;
    end;
    try
      Saved := SaveClipboardFormats(Skipped);
      AInfo.Saved := Length(Saved);
      AInfo.Skipped := Skipped;
      if Mode = cmPlain then
      begin
        // Ohne Klammer: die IDE oeffnet die Ablage selbst.
        Clipboard.Close;
        try
          SelectAll.Click;
          CopyItem.Click;
        finally
          Clipboard.Open;
        end;
      end
      else
        try
          SelectAll.Click;
          CopyItem.Click;
        except
          // Kopiert die IDE an TClipboard vorbei, kann ihr Oeffnen der
          // offenen Ablage scheitern - dann der Weg ohne Klammer.
          on EStackExhausted do raise;
          on EAbort do raise;
          on E: Exception do
            TraceAppend('nested copy raised ' + E.ClassName + ': ' + E.Message);
        end;
      AText := ReadClipboardUnicode;
      RestoreClipboardFormats(Saved);
    finally
      FreeSavedFormats(Saved);
      Clipboard.Close;
    end;
    AInfo.SeqAfter := GetClipboardSequenceNumber;
    if AText <> '' then
    begin
      if Mode = cmPlain then
        FPreferPlain := True;
      Exit(True);
    end;
  end;
  AFailure := _('nothing was copied');
end;

procedure TCompilerMessageReader.CollectFiles(out ACandidates,
  AScope: TArray<string>);
// Kandidaten: Module aller Projekte der Gruppe, deren Quelldatei (.dpr/
// .dpk) und die offenen Dateien. Scope: dasselbe nur fuer die
// uebersetzten Projekte (ohne Angabe der IDE: alle der Gruppe).
var
  Services : IOTAModuleServices;
  Group    : IOTAProjectGroup;
  Project  : IOTAProject;
  I, J     : Integer;
  InScope  : Boolean;
  Dir, FN  : string;
  Ext      : string;

  procedure Add(const AFile: string);
  begin
    if AFile = '' then Exit;
    ACandidates := ACandidates + [AFile];
    if InScope then
      AScope := AScope + [AFile];
  end;

begin
  ACandidates := nil;
  AScope := nil;
  if not Supports(BorlandIDEServices, IOTAModuleServices, Services) then
    Exit;
  Group := Services.MainProjectGroup;
  if Assigned(Group) then
    for I := 0 to Group.ProjectCount - 1 do
    begin
      Project := Group.Projects[I];
      if not Assigned(Project) then Continue;
      InScope := (FCompiled.Count = 0) or (FCompiled.IndexOf(Project.FileName) >= 0);
      Dir := ExtractFilePath(Project.FileName);
      for Ext in TArray<string>.Create('.dpr', '.dpk') do
      begin
        FN := ChangeFileExt(Project.FileName, Ext);
        if FileExists(FN) then
          Add(FN);
      end;
      for J := 0 to Project.GetModuleCount - 1 do
      begin
        FN := Project.GetModule(J).FileName;
        if (FN <> '') and (ExtractFilePath(FN) = '') then
          FN := Dir + FN;
        if FN <> '' then
          Add(ExpandFileName(FN));
      end;
    end;
  InScope := False;
  for I := 0 to Services.ModuleCount - 1 do
    if Assigned(Services.Modules[I]) then
      Add(Services.Modules[I].FileName);
end;

procedure AddIncludeCandidates(const AOutput: TCompilerOutput;
  var ACandidates: TArray<string>);
// Gemeldete Namen ohne Kandidaten (z. B. .inc neben einer Unit): in den
// Ordnern der Kandidaten nachsehen. Gefundenes zaehlt wie ein Kandidat -
// mehrere Treffer bleiben mehrdeutig.
var
  Known : TDictionary<string, Boolean>;
  Dirs  : TDictionary<string, Boolean>;
  C, D  : string;
  Msg   : TCompilerMessage;
  Name  : string;
  Extra : TArray<string>;
begin
  Known := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
  Dirs := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
  try
    for C in ACandidates do
    begin
      Known.AddOrSetValue(ExtractFileName(C), True);
      Dirs.AddOrSetValue(ExtractFilePath(C), True);
    end;
    Extra := nil;
    for Msg in AOutput.Messages do
    begin
      Name := ExtractFileName(Msg.FileName);
      if (Name = '') or Known.ContainsKey(Name) then Continue;
      Known.AddOrSetValue(Name, True);
      for D in Dirs.Keys do
        if (D <> '') and FileExists(D + Name) then
          Extra := Extra + [D + Name];
    end;
    ACandidates := ACandidates + Extra;
  finally
    Dirs.Free;
    Known.Free;
  end;
end;

procedure TCompilerMessageReader.ReadNow;
var
  Watch      : TStopwatch;
  Text       : string;
  Info       : TCaptureInfo;
  Failure    : string;
  Output     : TCompilerOutput;
  ParsedKind : TCompilerRunKind;
  Candidates : TArray<string>;
  Scope      : TArray<string>;
  Stats      : TCompilerResolveStats;
  Texts      : TDictionary<string, string>;
  Pair       : TPair<string, string>;
begin
  Watch := TStopwatch.StartNew;
  Inc(FRuns);
  if not Capture(Text, Info, Failure) then
  begin
    if Failure <> '' then
      ReportFailure(Failure);
    Exit;
  end;
  Output := ParseCompilerOutput(Text);
  ParsedKind := Output.RunKind;
  if not Output.HasFrame then
  begin
    // Kein Rahmen: nicht der Text eines Compilerlaufs - verwerfen.
    TraceAppend(Format('run %d: no frame in %d chars from tab "%s" - ignored',
      [FRuns, Length(Text), Info.Group]));
    Exit;
  end;
  Output.RunKind := CombineCompilerRunKind(ParsedKind, FNotifiedKind);
  CollectFiles(Candidates, Scope);
  AddIncludeCandidates(Output, Candidates);
  ResolveCompilerOutputPaths(Output, Candidates, Stats);
  // Je ersetzter Datei EIN Lesen: der Text gibt den Hash und (NoteText) die
  // Zeilentexte fuer den Zeilenabgleich der Stufe 3.
  Texts := TDictionary<string, string>.Create(TIStringComparer.Ordinal);
  try
    FStore.ApplyScoped(Output,
      function(const AFileName: string): string
      var
        FileText : string;
      begin
        if ReadCompilerFileText(AFileName, FileText) then
        begin
          Texts.AddOrSetValue(AFileName, FileText);
          Result := CompilerTextHash(FileText);
        end
        else
          Result := '';
      end, Scope);
    for Pair in Texts do
      FStore.NoteText(Pair.Key, Pair.Value);
  finally
    Texts.Free;
  end;
  TraceRun(Text, ParsedKind, Output, Stats, Info, Watch.ElapsedMilliseconds);
  // E2003: dpcc die Bezeichner vorab suchen lassen (blockiert nie) - bis
  // zum Klick liegt die Antwort meist im Zwischenspeicher von dpcc.
  PrefetchDpccKnowledge(FStore);
  ProbeOffers;
end;

procedure TCompilerMessageReader.ProbeOffers;
// Spur 'offer' und Handtest-Schalter ENV_APPLY (Kopf): je Meldung des
// Speichers mit Zeile, was Birne und Kontextmenue an ihrer Zeile zeigen -
// ueber CompilerMessagesAtEditorLine und dasselbe Menuemodell.

  // Die erste Nummer der Liste AList (Komma, Semikolon oder Leerzeichen
  // trennen), zu der eine frische Meldung eine verfuegbare Hilfe hat; ''
  // ohne. Eine Nummer je Lesen (Kopf).
  function ApplyTarget(const AList: string): string;
  var
    Nr  : string;
    F   : string;
    Msg : TCompilerMessage;
    R   : TCompilerMessageRef;
    X   : TFindingAction;
  begin
    for Nr in AList.Split([',', ';', ' '], TStringSplitOptions.ExcludeEmpty) do
      for F in FStore.FileNames do
        for Msg in FStore.MessagesForFile(F) do
          if SameText(Msg.Number, Nr) and (Msg.Line >= 1) then
            for R in CompilerMessagesAtEditorLine(F, Msg.Line) do
              if not R.Stale and SameText(R.Number, Nr) then
                for X in TFindingActions.CompilerMessageActionsFor(R) do
                  if (X.Kind = fakFix) and X.Enabled and Assigned(X.Execute) then
                    Exit(Nr);
    Result := '';
  end;

var
  Apply  : string;
  FN     : string;
  Lines  : TList<Integer>;
  M      : TCompilerMessage;
  Line   : Integer;
  Refs   : TArray<TCompilerMessageRef>;
  Ref    : TCompilerMessageRef;
  Bulb   : TFindingMenuModel;
  Menu   : TFindingMenuModel;
  E      : TFindingMenuEntry;
  SB     : TStringBuilder;
  Acts   : TArray<TFindingAction>;
  A      : TFindingAction;
begin
  Apply := Trim(GetEnvironmentVariable(ENV_APPLY));
  if not TraceOn and (Apply = '') then Exit;
  if Apply <> '' then
    Apply := ApplyTarget(Apply);
  SB := TStringBuilder.Create;
  Lines := TList<Integer>.Create;
  try
    for FN in FStore.FileNames do
    begin
      Lines.Clear;
      for M in FStore.MessagesForFile(FN) do
        if (M.Line >= 1) and not Lines.Contains(M.Line) then
          Lines.Add(M.Line);
      for Line in Lines do
      begin
        Refs := CompilerMessagesAtEditorLine(FN, Line);
        Bulb := Default(TFindingMenuModel);
        AppendCompilerMessageActions(Bulb, Refs, [moAvailableFixesOnly]);
        Menu := Default(TFindingMenuModel);
        AppendCompilerMessageActions(Menu, Refs, [moHeaders]);
        SB.AppendFormat('offer %s:%d bulb=%s', [ExtractFileName(FN), Line,
          BoolToStr(not Bulb.IsEmpty, True)]);
        for E in Menu.Entries do
          if E.Kind in [mkHeader, mkAction] then
            SB.Append(' | ').Append(E.Caption)
              .Append(IfThen(E.Kind = mkAction, IfThen(E.Enabled, ' [on]',
                ' [off]'), ''));
        SB.AppendLine;
        if Apply = '' then Continue;
        for Ref in Refs do
        begin
          if Ref.Stale or not SameText(Ref.Number, Apply) then Continue;
          Acts := TFindingActions.CompilerMessageActionsFor(Ref);
          for A in Acts do
            if (A.Kind = fakFix) and A.Enabled and Assigned(A.Execute) then
            begin
              try
                A.Execute(nil);
                SB.AppendFormat('applied %s at %s:%d: %s',
                  [Ref.Number, ExtractFileName(FN), Ref.Line, A.Caption]).AppendLine;
              except
                on EStackExhausted do raise;
                on EAbort do raise;
                on Ex: Exception do
                  SB.AppendFormat('apply failed %s at %s:%d: %s',
                    [Ref.Number, ExtractFileName(FN), Ref.Line, Ex.Message]).AppendLine;
              end;
              Break;
            end;
        end;
      end;
    end;
    TraceAppend(TrimRight(SB.ToString));
  finally
    Lines.Free;
    SB.Free;
  end;
end;

procedure TCompilerMessageReader.TraceRun(const AText: string;
  const AParsedKind: TCompilerRunKind; const AOutput: TCompilerOutput;
  const AStats: TCompilerResolveStats; const AInfo: TCaptureInfo; AMs: Int64);
const
  MODE_NAMES : array[TClipMode] of string = ('nested', 'plain');
  RESULT_NAMES : array[TOTACompileResult] of string = ('failed', 'succeeded',
    'background');
var
  SB     : TStringBuilder;
  Lines  : TArray<string>;
  FN     : string;
  Msgs   : TArray<TCompilerMessage>;
  M      : TCompilerMessage;
  Hash   : string;
  LineNs : string;
begin
  if not TraceOn then Exit;
  SB := TStringBuilder.Create;
  try
    Lines := AText.Split([#13#10, #10, #13]);
    SB.AppendFormat('run %d: tab="%s" rawLines=%d parsed=%s ide=%s kind=%s ' +
      'complete=%s result=%s msgs=%d errors=%s clip=%s saved=%d skipped=%d ' +
      'seq=%d->%d ms=%d', [FRuns, AInfo.Group, Length(Lines),
      RunKindName(AParsedKind), RunKindName(FNotifiedKind),
      RunKindName(AOutput.RunKind), BoolToStr(AOutput.IsCompleteBuild, True),
      RESULT_NAMES[FResult], Length(AOutput.Messages),
      BoolToStr(AOutput.HasErrors, True), MODE_NAMES[AInfo.Mode], AInfo.Saved,
      AInfo.Skipped, AInfo.SeqBefore, AInfo.SeqAfter, AMs]).AppendLine;
    SB.Append('  view: ').Append(AInfo.View).AppendLine;
    SB.AppendFormat('  resolved=%d unknown=%d ambiguous=%d compiled=%s',
      [Length(AStats.Resolved), Length(AStats.Unknown),
      Length(AStats.Ambiguous), FCompiled.CommaText]).AppendLine;
    for FN in AStats.Resolved do
      SB.Append('    resolved ').Append(FN).AppendLine;
    for FN in AStats.Unknown do
      SB.Append('    unknown ').Append(FN).AppendLine;
    for FN in AStats.Ambiguous do
      SB.Append('    ambiguous ').Append(FN).AppendLine;
    SB.AppendFormat('  store files=%d last=%s', [FStore.FileCount,
      RunKindName(FStore.LastRunKind)]).AppendLine;
    for FN in FStore.FileNames do
    begin
      Msgs := FStore.MessagesForFile(FN);
      LineNs := '';
      for M in Msgs do
      begin
        if LineNs <> '' then LineNs := LineNs + ',';
        LineNs := LineNs + M.Number + '@' + IntToStr(M.Line);
      end;
      FStore.TryGetTextHash(FN, Hash);
      SB.AppendFormat('    %s n=%d hash=%s %s', [FN, Length(Msgs),
        Copy(Hash, 1, 8), LineNs]).AppendLine;
    end;
    TraceAppend(TrimRight(SB.ToString));
  finally
    SB.Free;
  end;
end;

{ ---- Anmeldung ---- }

procedure RegisterCompilerMessages;
var
  Services : IOTACompileServices;
  Watch    : IOTACompileNotifier;
begin
  if Assigned(GReader) then Exit;
  if not Supports(BorlandIDEServices, IOTACompileServices, Services) then
  begin
    DccLog('no IOTACompileServices - reader not registered');
    Exit;
  end;
  GReader := TCompilerMessageReader.Create;
  Watch := TCompileWatch.Create;
  GWatchIndex := Services.AddNotifier(Watch);
  GWatch := Watch;
  TraceAppend('registered, notifier index ' + IntToStr(GWatchIndex));
  // E2003-Hilfe: das Wissen von dpcc gehoert zu diesem Element (ohne
  // Compiler-Meldungen keine E2003-Zeile); [UI] DpccKnowledge, 32 Bit.
  RegisterDpccKnowledge;
end;

procedure UnregisterCompilerMessages;
// Reihenfolge: erst den Notifier abmelden (die IDE gibt ihre Referenz
// frei), dann unsere loesen, dann Leser samt Fenster und Speicher.
var
  Services : IOTACompileServices;
begin
  UnregisterDpccKnowledge;
  if GWatchIndex >= 0 then
  begin
    try
      if Supports(BorlandIDEServices, IOTACompileServices, Services) then
        Services.RemoveNotifier(GWatchIndex);
    except
      on EStackExhausted do raise;
      on EAbort do raise;
      on E: Exception do
        DccLog('RemoveNotifier ' + E.Message);
    end;
    GWatchIndex := -1;
  end;
  GWatch := nil;
  if Assigned(GReader) then
  begin
    TraceAppend('unregistered');
    FreeAndNil(GReader);
  end;
end;

initialization

finalization
  // Netz fuer den Fall, dass der Abbau ueber die Registry nie lief.
  UnregisterCompilerMessages;

end.
