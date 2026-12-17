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
//   3. Text aus der Zwischenablage.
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
// UI-Element 'CompilerMessages' (uIDEExpert, SortKey 100), Standard AUS:
// an nur mit [UI] Element.CompilerMessages=1 in der analyser.ini oder - fuer
// Testinstanzen, ohne die ini anzufassen - mit der Umgebungsvariablen
// SCA_COMPILER_MESSAGES=1 im Prozess der IDE. Abbau ueber dieselbe Registry
// (UnregisterCompilerMessages): Notifier ab, Hilfsfenster weg (damit
// verfallen gepostete Nachrichten), Speicher frei; die finalization ist nur
// das Netz.
//
// DIAGNOSE-SPUR, standardmaessig AUS: nur solange %TEMP%\sca-dccmsg-
// trace.on liegt (Muster sca-bulbtrace). Dann haengt jeder Lauf einen Block
// an %TEMP%\sca-dccmsg-trace.log: Rohtext-Zeilen, Laufart (Rahmen, IDE,
// Ergebnis), Meldungen, aufgeloeste/unaufgeloeste Dateien, Ablage-Weg und
// danach den Speicher je Datei (voller Pfad, Zahl, Zeilen, Hash). Kein Egress.

interface

uses
  uCompilerMessageStore;

// Anmelde-/Abbau-Seite des UI-Elements 'CompilerMessages'. Idempotent.
procedure RegisterCompilerMessages;
procedure UnregisterCompilerMessages;

// Der prozessweite Speicher; nil, solange das Element nicht angemeldet ist.
// Nur im IDE-Hauptthread benutzen.
function CompilerMessageStore: TCompilerMessageStore;

// True, wenn im Prozess SCA_COMPILER_MESSAGES=1 gesetzt ist: schaltet das
// Element ohne analyser.ini ein (Handtest in einer eigenen IDE-Instanz).
function CompilerMessagesForcedByEnvironment: Boolean;

// Text-Hash einer Datei, wie der Leser ihn je Lauf merkt: Editor-Puffer,
// wenn die Datei offen ist, sonst die Datei. '' ohne Pfad oder bei
// Lesefehler. Nur im IDE-Hauptthread.
function CompilerFileTextHash(const AFileName: string): string;

implementation

// noinspection-file ExceptionTooGeneral
// Im IDE-Prozess darf keine Ausnahme aus Notifier, Hilfsfenster oder
// Ablage in die IDE entweichen - AUSSER einem erschoepften Stapel und
// EAbort (wie uIDEFindingBulb).

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes,
  System.IOUtils, System.TypInfo, System.Diagnostics,
  System.Generics.Collections, System.Generics.Defaults,
  Vcl.Forms, Vcl.Controls, Vcl.Menus, Vcl.Clipbrd,
  ToolsAPI,
  uCrashDiag,             // EStackExhausted - nie verschlucken
  uLocalization,
  uCompilerMessageParse,
  uCompilerMessageResolve;

const
  ENV_FORCE          = 'SCA_COMPILER_MESSAGES';
  TRACE_SWITCH       = 'sca-dccmsg-trace.on';
  TRACE_FILE         = 'sca-dccmsg-trace.log';
  WM_READ_MESSAGES   = WM_USER + 1;  // eigenes Hilfsfenster - Wert frei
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
    procedure WndProc(var AMsg: TMessage);
    procedure ReadNow;
    function Capture(out AText: string; out AInfo: TCaptureInfo;
      out AFailure: string): Boolean;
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

function CompilerFileTextHash(const AFileName: string): string;
var
  Services : IOTAModuleServices;
  Module   : IOTAModule;
  Editor   : IOTASourceEditor;
  I        : Integer;
  Bytes    : TBytes;
  Stream   : TFileStream;
begin
  Result := '';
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
            if ReadSourceEditorBytes(Editor, Bytes) then
              Exit(CompilerTextHashOfBuffer(Bytes));
            Exit('');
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
    Result := CompilerTextHashOfFile(Bytes);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
    begin
      DccLog('hash ' + AFileName + ': ' + E.Message);
      Result := '';
    end;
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
  else
    AMsg.Result := DefWindowProc(FWnd, AMsg.Msg, AMsg.WParam, AMsg.LParam);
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
// Schritte 1-3 aus dem Kopf. False mit AFailure = Ausfall (sichtbar zu
// melden); False mit AFailure = '' = voruebergehend (Ablage belegt).
var
  Form      : TCustomForm;
  Menu      : TPopupMenu;
  SelectAll : TMenuItem;
  CopyItem  : TMenuItem;
  Tree      : TWinControl;
  PrevFocus : TWinControl;
  Saved     : TArray<TSavedClipFormat>;
  Mode      : TClipMode;
  Skipped   : Integer;
begin
  Result := False;
  AText := '';
  AFailure := '';
  AInfo := Default(TCaptureInfo);
  if not ShowBuildGroup(AInfo.Group) then
  begin
    AFailure := _('Build tab not found');
    Exit;
  end;
  Form := FindFormByClass(MESSAGE_VIEW_FORM);
  if not Assigned(Form) then
  begin
    AFailure := _('message view not found');
    Exit;
  end;
  Menu := PopupMenuOf(Form);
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

  Tree := FindShowingTree(Form, 0);
  PrevFocus := Screen.ActiveControl;
  try
    // Beide Eintraege wirken auf den fokussierten Baum.
    SafeFocus(Tree);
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
  finally
    SafeFocus(PrevFocus);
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
  FStore.ApplyScoped(Output, CompilerFileTextHash, Scope);
  TraceRun(Text, ParsedKind, Output, Stats, Info, Watch.ElapsedMilliseconds);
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
end;

procedure UnregisterCompilerMessages;
// Reihenfolge: erst den Notifier abmelden (die IDE gibt ihre Referenz
// frei), dann unsere loesen, dann Leser samt Fenster und Speicher.
var
  Services : IOTACompileServices;
begin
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
