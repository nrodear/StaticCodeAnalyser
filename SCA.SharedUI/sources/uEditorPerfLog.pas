unit uEditorPerfLog;

// Laufzeit-Log fuer Editor und Scrollen (2026-12-18).
//
// WOZU: das Ruckeln der Gluehbirne beim Scrollen zeigt sich auf
// schwaecherer Hardware (Onboard-Grafik), nicht auf dem Entwicklerrechner.
// Ein Nutzer schaltet das Log in der analyser.ini ein, scrollt, schickt
// die Datei - und man sieht, welcher Teil des Plugins wie oft wie lange
// brauchte und in welchem Abstand der Editor neu malte.
//
// EINSCHALTEN (ohne IDE-Neustart - die ini wird hoechstens alle
// PERF_INI_POLL_MS am Zeitstempel geprueft):
//   [Diagnostics]
//   EditorPerfLog=1
//   EditorPerfLogThresholdMs=4     ; optional, Einzelzeilen ab dieser Dauer
//
// DATEI: editor-perf.log neben der analyser.ini (%APPDATA%\
// StaticCodeAnalyser\). Ab PERF_MAX_LOG_BYTES wird sie zu
// editor-perf.log.prev (eine alte Generation bleibt).
//
// INHALT (eine Zeile je Satz, Felder key=value, Werte ohne Leerzeichen):
//   HDR  Kopf je Sitzung: Rechner, Grafik, Monitore, IDE, Elemente
//   EVT  ein Ereignis UEBER der Schwelle (Art, us, Datei, Zeile, ...)
//   SUM  alle PERF_SUMMARY_MS je Ereignisart: n, mean, p95, max, sum -
//        so sieht man auch viele kleine Kosten
// Kein Quelltext, keine Pfade - nur Dateinamen (das Log wird verschickt).
//
// KOSTEN AUS: EditorPerfOn ist ein Vergleich mit GetTickCount64; nur alle
// PERF_INI_POLL_MS ein FileAge auf die ini. Jeder Messpunkt fragt
// EditorPerfOn VOR der Uhr.
//
// Die Logik (ini lesen, Zusammenfassung, Zeilenformat, Rotation) liegt
// hier und ist ohne IDE pruefbar (uTestEditorPerfLog); die Messpunkte im
// Plugin rufen nur EditorPerfOn / EditorPerfEvent.

interface

uses
  System.SysUtils, System.Classes, System.IniFiles, System.Diagnostics,
  System.Generics.Collections;

const
  PERF_INI_SECTION          = 'Diagnostics';
  PERF_INI_KEY              = 'EditorPerfLog';
  PERF_INI_KEY_THRESHOLD    = 'EditorPerfLogThresholdMs';
  PERF_DEFAULT_THRESHOLD_MS = 4;
  PERF_SUMMARY_MS           = 5000;
  PERF_INI_POLL_MS          = 3000;
  PERF_MAX_LOG_BYTES        = 10 * 1024 * 1024;
  PERF_FLUSH_LINES          = 500;
  PERF_MAX_SAMPLES          = 20000;  // je Art und Fenster, fuer p95
  PERF_LOG_FILE             = 'editor-perf.log';
  PERF_LOG_PREV_SUFFIX      = '.prev';
  // Zwei Malrunden mit groesserem Abstand gehoeren nicht zu einer Bewegung
  // - ihr Abstand ist kein "Frame-Abstand" (s. Messpunkt 'frame').
  PERF_FRAME_GAP_MAX_MS     = 500;
  // Ereignisart der Frame-Abstaende. Ein Abstand liegt fast immer ueber
  // der Schwelle (bei 60 Hz sind es 16 ms) - als Einzelzeile erscheint er
  // erst ab PERF_FRAME_HITCH_MS, einem sichtbaren Haenger; die SUM-Zeilen
  // zaehlen alle.
  PERF_KIND_FRAME           = 'frame';
  PERF_FRAME_HITCH_MS       = 50;

type
  TEditorPerfSettings = record
    Enabled     : Boolean;
    ThresholdUs : Int64;   // Einzelzeile ab dieser Dauer (0 = jede)
  end;

  // Ein Ereignis. Unbekannte Felder: Zahl -1, Text '' - im Log als '-'.
  TPerfEvent = record
    Kind     : string;    // z. B. 'paint', 'bulb.update'
    Us       : Int64;
    FileName : string;    // nur der Dateiname; ein Pfad wird gekappt
    Line     : Integer;
    Lines    : Integer;   // Zeilen im Puffer
    Helps    : Integer;   // Funde/Hilfen an der Zeile
    Cache    : string;    // 'hit', 'miss' oder ''
  end;

  TPerfSummary = record
    Kind   : string;
    Count  : Integer;
    MeanUs : Int64;
    P95Us  : Int64;
    MaxUs  : Int64;
    SumUs  : Int64;
  end;

  TPerfKindData = class
  public
    Count   : Integer;
    SumUs   : Int64;
    MaxUs   : Int64;
    Samples : TList<Int64>;
    constructor Create;
    destructor Destroy; override;
  end;

  // Sammelt je Ereignisart Anzahl, Summe, Maximum und (bis AMaxSamples)
  // die Einzelwerte fuer p95. Drain liefert die Zusammenfassung, nach Art
  // sortiert, und beginnt ein neues Fenster.
  TPerfAggregator = class
  private
    FKinds      : TObjectDictionary<string, TPerfKindData>;
    FMaxSamples : Integer;
  public
    constructor Create(AMaxSamples: Integer = PERF_MAX_SAMPLES);
    destructor Destroy; override;
    procedure Add(const AKind: string; AUs: Int64);
    function Drain: TArray<TPerfSummary>;
    function IsEmpty: Boolean;
  end;

  TPerfHeaderFunc = reference to function: TArray<string>;

  TEditorPerfLog = class
  private
    FIniPath     : string;
    FLogPath     : string;
    FSummaryMs   : Int64;
    FPollMs      : Int64;
    FMaxBytes    : Int64;
    FSettings    : TEditorPerfSettings;
    FChecked     : Boolean;
    FCheckedAt   : UInt64;
    FIniAge      : TDateTime;
    FIniSeen     : Boolean;
    FAgg         : TPerfAggregator;
    FBuf         : TStringList;
    FWindowStart : UInt64;
    FHeaderDone  : Boolean;
    FClock       : TStopwatch;
    FHeader      : TPerfHeaderFunc;
    procedure Recheck(ANowMs: UInt64);
    procedure Switch(AOn: Boolean; ANowMs: UInt64);
    procedure EmitSummary(ANowMs: UInt64);
    procedure AddHeaderLines;
    procedure AppendToFile(const AText: string);
    function UptimeMs: Int64;
  public
    constructor Create(const AIniPath, ALogPath: string;
      ASummaryMs: Int64 = PERF_SUMMARY_MS; APollMs: Int64 = PERF_INI_POLL_MS;
      AMaxBytes: Int64 = PERF_MAX_LOG_BYTES);
    destructor Destroy; override;
    // True, solange die ini EditorPerfLog=1 traegt (geprueft hoechstens
    // alle APollMs).
    function IsOn: Boolean;
    procedure Event(const AEvent: TPerfEvent);
    // Zusammenfassung, wenn das Fenster um ist; dann auch schreiben.
    procedure Tick;
    procedure Flush;
    function ThresholdUs: Int64;
    property HeaderProvider: TPerfHeaderFunc read FHeader write FHeader;
    property LogPath: string read FLogPath;
  end;

function ReadEditorPerfSettings(AIni: TCustomIniFile): TEditorPerfSettings;
function PerfEvent(const AKind: string; AUs: Int64): TPerfEvent;
// Naechster-Rang-Perzentil (APercent 1..100) einer unsortierten Liste;
// leer = 0.
function PercentileUs(const ASamples: TArray<Int64>; APercent: Integer): Int64;
// Wert fuer key=value: Zeilenumbrueche und Leerzeichen werden zu '_',
// leer wird '-'.
function PerfValue(const S: string): string;
function FormatPerfEventLine(ATime: TDateTime; AUptimeMs: Int64;
  const AEvent: TPerfEvent): string;
function FormatPerfSummaryLine(ATime: TDateTime; AUptimeMs, AWindowMs: Int64;
  const ASummary: TPerfSummary): string;
function FormatPerfHeaderLine(ATime: TDateTime; AUptimeMs: Int64;
  const AText: string): string;
// Rechner: Windows, CPU, Kerne, Grafik je Anzeige (EnumDisplayDevices,
// Aufloesung, Hz), Monitore mit DPI, Prozess-Bitbreite.
function PerfSystemInfoLines: TArray<string>;

// ---- Prozessweite Instanz fuer das Plugin ---------------------------------
function EditorPerfOn: Boolean;
procedure EditorPerfEvent(const AEvent: TPerfEvent);
procedure EditorPerfEventUs(const AKind: string; AUs: Int64);
procedure EditorPerfTick;
function EditorPerfThresholdUs: Int64;
procedure SetEditorPerfHeaderProvider(const AProvider: TPerfHeaderFunc);
function EditorPerfStamp: Int64;
function EditorPerfUs(AFrom, ATo: Int64): Int64;

implementation

uses
  System.Math,
  System.IOUtils,
  Winapi.Windows,
  System.Win.Registry,
  Vcl.Forms,
  uRepoSettings,   // ResolvedConfigPath - die ini und der Ort des Logs
  uSCAConsts;      // SCA_VERSION im Kopf

{ ---- Werte und Zeilen ---- }

function ReadEditorPerfSettings(AIni: TCustomIniFile): TEditorPerfSettings;
var
  Ms : Integer;
begin
  Result.Enabled := AIni.ReadBool(PERF_INI_SECTION, PERF_INI_KEY, False);
  Ms := AIni.ReadInteger(PERF_INI_SECTION, PERF_INI_KEY_THRESHOLD,
                         PERF_DEFAULT_THRESHOLD_MS);
  if Ms < 0 then
    Ms := PERF_DEFAULT_THRESHOLD_MS;
  Result.ThresholdUs := Int64(Ms) * 1000;
end;

function PerfEvent(const AKind: string; AUs: Int64): TPerfEvent;
begin
  Result.Kind     := AKind;
  Result.Us       := AUs;
  Result.FileName := '';
  Result.Line     := -1;
  Result.Lines    := -1;
  Result.Helps    := -1;
  Result.Cache    := '';
end;

function PercentileUs(const ASamples: TArray<Int64>; APercent: Integer): Int64;
var
  Sorted : TArray<Int64>;
  Rank   : Integer;
begin
  if Length(ASamples) = 0 then Exit(0);
  Sorted := Copy(ASamples);
  TArray.Sort<Int64>(Sorted);
  APercent := EnsureRange(APercent, 1, 100);
  // Naechster Rang: ceil(P/100 * N), 1-basiert.
  Rank := (APercent * Length(Sorted) + 99) div 100;
  Rank := EnsureRange(Rank, 1, Length(Sorted));
  Result := Sorted[Rank - 1];
end;

function PerfValue(const S: string): string;
var
  i : Integer;
begin
  Result := Trim(S);
  if Result = '' then Exit('-');
  for i := 1 to Length(Result) do
    if (Result[i] = ' ') or (Result[i] = #9) or (Result[i] = #13)
       or (Result[i] = #10) then
      Result[i] := '_';
end;

function IntField(AValue: Integer): string;
begin
  if AValue < 0 then
    Result := '-'
  else
    Result := IntToStr(AValue);
end;

function StampOf(ATime: TDateTime; AUptimeMs: Int64): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', ATime)
    + ' t=' + IntToStr(AUptimeMs);
end;

function FormatPerfEventLine(ATime: TDateTime; AUptimeMs: Int64;
  const AEvent: TPerfEvent): string;
begin
  Result := StampOf(ATime, AUptimeMs)
    + ' EVT kind=' + PerfValue(AEvent.Kind)
    + ' us=' + IntToStr(AEvent.Us)
    + ' file=' + PerfValue(ExtractFileName(AEvent.FileName))
    + ' line=' + IntField(AEvent.Line)
    + ' lines=' + IntField(AEvent.Lines)
    + ' helps=' + IntField(AEvent.Helps)
    + ' cache=' + PerfValue(AEvent.Cache);
end;

function FormatPerfSummaryLine(ATime: TDateTime; AUptimeMs, AWindowMs: Int64;
  const ASummary: TPerfSummary): string;
begin
  Result := StampOf(ATime, AUptimeMs)
    + ' SUM win=' + IntToStr(AWindowMs)
    + ' kind=' + PerfValue(ASummary.Kind)
    + ' n=' + IntToStr(ASummary.Count)
    + ' mean=' + IntToStr(ASummary.MeanUs)
    + ' p95=' + IntToStr(ASummary.P95Us)
    + ' max=' + IntToStr(ASummary.MaxUs)
    + ' sum=' + IntToStr(ASummary.SumUs);
end;

function FormatPerfHeaderLine(ATime: TDateTime; AUptimeMs: Int64;
  const AText: string): string;
begin
  Result := StampOf(ATime, AUptimeMs) + ' HDR '
    + StringReplace(StringReplace(AText, #13, ' ', [rfReplaceAll]),
                    #10, ' ', [rfReplaceAll]);
end;

{ ---- TPerfKindData / TPerfAggregator ---- }

constructor TPerfKindData.Create;
begin
  inherited Create;
  Samples := TList<Int64>.Create;
end;

destructor TPerfKindData.Destroy;
begin
  Samples.Free;
  inherited Destroy;
end;

constructor TPerfAggregator.Create(AMaxSamples: Integer);
begin
  inherited Create;
  FMaxSamples := Max(1, AMaxSamples);
  FKinds := TObjectDictionary<string, TPerfKindData>.Create([doOwnsValues]);
end;

destructor TPerfAggregator.Destroy;
begin
  FKinds.Free;
  inherited Destroy;
end;

procedure TPerfAggregator.Add(const AKind: string; AUs: Int64);
var
  D : TPerfKindData;
begin
  if not FKinds.TryGetValue(AKind, D) then
  begin
    D := TPerfKindData.Create;
    FKinds.Add(AKind, D);
  end;
  Inc(D.Count);
  Inc(D.SumUs, AUs);
  if AUs > D.MaxUs then
    D.MaxUs := AUs;
  // Ueber der Grenze zaehlen Anzahl, Summe und Maximum weiter; p95 kommt
  // dann aus den ersten AMaxSamples Werten des Fensters.
  if D.Samples.Count < FMaxSamples then
    D.Samples.Add(AUs);
end;

function TPerfAggregator.Drain: TArray<TPerfSummary>;
var
  Keys : TArray<string>;
  i    : Integer;
  D    : TPerfKindData;
begin
  Keys := FKinds.Keys.ToArray;
  TArray.Sort<string>(Keys);
  SetLength(Result, Length(Keys));
  for i := 0 to High(Keys) do
  begin
    D := FKinds[Keys[i]];
    Result[i].Kind   := Keys[i];
    Result[i].Count  := D.Count;
    Result[i].SumUs  := D.SumUs;
    Result[i].MaxUs  := D.MaxUs;
    Result[i].MeanUs := 0;
    if D.Count > 0 then
      Result[i].MeanUs := D.SumUs div D.Count;
    Result[i].P95Us := PercentileUs(D.Samples.ToArray, 95);
  end;
  FKinds.Clear;
end;

function TPerfAggregator.IsEmpty: Boolean;
begin
  Result := FKinds.Count = 0;
end;

{ ---- Rechner ---- }

function CpuName: string;
var
  R : TRegistry;
begin
  Result := '';
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := HKEY_LOCAL_MACHINE;
    if R.OpenKeyReadOnly('HARDWARE\DESCRIPTION\System\CentralProcessor\0') then
      Result := Trim(R.ReadString('ProcessorNameString'));
  finally
    R.Free;
  end;
end;

procedure AddDisplayLines(AList: TList<string>);
const
  CURRENT_SETTINGS = Cardinal($FFFFFFFF);   // ENUM_CURRENT_SETTINGS (fehlt in Winapi.Windows)
var
  DD   : TDisplayDevice;
  DM   : TDevMode;
  i    : Cardinal;
  Line : string;
begin
  i := 0;
  FillChar(DD, SizeOf(DD), 0);
  DD.cb := SizeOf(DD);
  while EnumDisplayDevices(nil, i, DD, 0) do
  begin
    if (DD.StateFlags and DISPLAY_DEVICE_ATTACHED_TO_DESKTOP) <> 0 then
    begin
      Line := Format('display%d gpu=%s', [i, PerfValue(DD.DeviceString)]);
      FillChar(DM, SizeOf(DM), 0);
      DM.dmSize := SizeOf(DM);
      if EnumDisplaySettings(DD.DeviceName, CURRENT_SETTINGS, DM) then
        Line := Line + Format(' mode=%dx%d hz=%d bpp=%d',
          [DM.dmPelsWidth, DM.dmPelsHeight, DM.dmDisplayFrequency,
           DM.dmBitsPerPel]);
      if (DD.StateFlags and DISPLAY_DEVICE_PRIMARY_DEVICE) <> 0 then
        Line := Line + ' primary=1';
      AList.Add(Line);
    end;
    Inc(i);
    FillChar(DD, SizeOf(DD), 0);
    DD.cb := SizeOf(DD);
  end;
end;

function PerfSystemInfoLines: TArray<string>;
var
  L : TList<string>;
  i : Integer;
  M : Vcl.Forms.TMonitor;
begin
  L := TList<string>.Create;
  try
    L.Add('windows=' + PerfValue(TOSVersion.ToString));
    try
      L.Add('cpu=' + PerfValue(CpuName) + ' logical_cores='
        + IntToStr(TThread.ProcessorCount));
    except
      L.Add('cpu=- logical_cores=' + IntToStr(TThread.ProcessorCount));
    end;
    {$IFDEF WIN64}
    L.Add('process=64bit');
    {$ELSE}
    L.Add('process=32bit');
    {$ENDIF}
    try
      AddDisplayLines(L);
    except
      L.Add('display=-');
    end;
    try
      if Assigned(Screen) then
        for i := 0 to Screen.MonitorCount - 1 do
        begin
          M := Screen.Monitors[i];
          L.Add(Format('monitor%d size=%dx%d dpi=%d scale=%d%% primary=%d',
            [i, M.Width, M.Height, M.PixelsPerInch,
             MulDiv(M.PixelsPerInch, 100, 96), Ord(M.Primary)]));
        end;
    except
      L.Add('monitor=-');
    end;
    Result := L.ToArray;
  finally
    L.Free;
  end;
end;

{ ---- TEditorPerfLog ---- }

constructor TEditorPerfLog.Create(const AIniPath, ALogPath: string;
  ASummaryMs, APollMs, AMaxBytes: Int64);
begin
  inherited Create;
  FIniPath   := AIniPath;
  FLogPath   := ALogPath;
  FSummaryMs := Max(Int64(0), ASummaryMs);
  FPollMs    := Max(Int64(0), APollMs);
  FMaxBytes  := Max(Int64(1024), AMaxBytes);
  FAgg := TPerfAggregator.Create;
  FBuf := TStringList.Create;
  FSettings.Enabled := False;
  FSettings.ThresholdUs := Int64(PERF_DEFAULT_THRESHOLD_MS) * 1000;
  FClock := TStopwatch.StartNew;
end;

destructor TEditorPerfLog.Destroy;
begin
  try
    if FSettings.Enabled then
      Switch(False, GetTickCount64);
  except
    // Abbau: ein Schreibfehler kostet nur die letzten Zeilen.
  end;
  FBuf.Free;
  FAgg.Free;
  inherited Destroy;
end;

function TEditorPerfLog.UptimeMs: Int64;
begin
  Result := FClock.ElapsedMilliseconds;
end;

function TEditorPerfLog.IsOn: Boolean;
var
  NowMs : UInt64;
begin
  NowMs := GetTickCount64;
  if FChecked and (NowMs >= FCheckedAt) and (NowMs - FCheckedAt < UInt64(FPollMs))
     and (FPollMs > 0) then
    Exit(FSettings.Enabled);
  FChecked   := True;
  FCheckedAt := NowMs;
  Recheck(NowMs);
  Result := FSettings.Enabled;
end;

procedure TEditorPerfLog.Recheck(ANowMs: UInt64);
var
  Age  : TDateTime;
  Ini  : TMemIniFile;
  Want : TEditorPerfSettings;
begin
  try
    if (FIniPath = '') or not FileAge(FIniPath, Age) then
    begin
      FIniSeen := False;
      if FSettings.Enabled then
        Switch(False, ANowMs);
      Exit;
    end;
    if FIniSeen and (Age = FIniAge) then Exit;
    FIniSeen := True;
    FIniAge  := Age;
    Ini := TMemIniFile.Create(FIniPath);
    try
      Want := ReadEditorPerfSettings(Ini);
    finally
      Ini.Free;
    end;
    FSettings.ThresholdUs := Want.ThresholdUs;
    if Want.Enabled <> FSettings.Enabled then
      Switch(Want.Enabled, ANowMs);
  except
    on EAbort do raise;
    on Exception do
      FIniSeen := False; // unlesbare ini: Zustand bleibt, neuer Versuch nach APollMs
  end;
end;

procedure TEditorPerfLog.Switch(AOn: Boolean; ANowMs: UInt64);
begin
  if AOn then
  begin
    FSettings.Enabled := True;
    FHeaderDone  := False;
    FWindowStart := ANowMs;
    FAgg.Drain;   // Reste einer frueheren Sitzung verwerfen
    Exit;
  end;
  EmitSummary(ANowMs);
  FBuf.Add(FormatPerfHeaderLine(Now, UptimeMs, 'session=stop'));
  Flush;
  FSettings.Enabled := False;
end;

procedure TEditorPerfLog.EmitSummary(ANowMs: UInt64);
var
  S   : TPerfSummary;
  Win : Int64;
begin
  if FAgg.IsEmpty then
  begin
    FWindowStart := ANowMs;
    Exit;
  end;
  Win := Int64(ANowMs - FWindowStart);
  for S in FAgg.Drain do
    FBuf.Add(FormatPerfSummaryLine(Now, UptimeMs, Win, S));
  FWindowStart := ANowMs;
end;

procedure TEditorPerfLog.Event(const AEvent: TPerfEvent);
var
  Limit : Int64;
begin
  if not FSettings.Enabled then Exit;
  FAgg.Add(AEvent.Kind, AEvent.Us);
  Limit := FSettings.ThresholdUs;
  if (AEvent.Kind = PERF_KIND_FRAME)
     and (Limit < Int64(PERF_FRAME_HITCH_MS) * 1000) then
    Limit := Int64(PERF_FRAME_HITCH_MS) * 1000;
  if AEvent.Us >= Limit then
    FBuf.Add(FormatPerfEventLine(Now, UptimeMs, AEvent));
  if FBuf.Count >= PERF_FLUSH_LINES then
    Flush;
end;

procedure TEditorPerfLog.Tick;
var
  NowMs : UInt64;
begin
  if not IsOn then Exit;
  NowMs := GetTickCount64;
  if (NowMs >= FWindowStart) and (NowMs - FWindowStart >= UInt64(FSummaryMs)) then
  begin
    EmitSummary(NowMs);
    Flush;
  end;
end;

function TEditorPerfLog.ThresholdUs: Int64;
begin
  Result := FSettings.ThresholdUs;
end;

procedure TEditorPerfLog.AddHeaderLines;
var
  Lines : TList<string>;
  S     : string;
  i     : Integer;
begin
  Lines := TList<string>.Create;
  try
    Lines.Add('session=start plugin=' + SCA_VERSION
      + ' compiler=' + FloatToStr(CompilerVersion, TFormatSettings.Invariant)
      + ' threshold_us=' + IntToStr(FSettings.ThresholdUs)
      + ' summary_ms=' + IntToStr(FSummaryMs));
    for S in PerfSystemInfoLines do
      Lines.Add(S);
    if Assigned(FHeader) then
      try
        for S in FHeader() do
          Lines.Add(S);
      except
        Lines.Add('ide=-');
      end;
    for i := 0 to Lines.Count - 1 do
      FBuf.Insert(i, FormatPerfHeaderLine(Now, UptimeMs, Lines[i]));
  finally
    Lines.Free;
  end;
  FHeaderDone := True;
end;

procedure TEditorPerfLog.AppendToFile(const AText: string);
var
  Bytes : TBytes;
  FS    : TFileStream;
  Prev  : string;
begin
  ForceDirectories(ExtractFilePath(FLogPath));
  if FileExists(FLogPath) and (TFile.GetSize(FLogPath) >= FMaxBytes) then
  begin
    Prev := FLogPath + PERF_LOG_PREV_SUFFIX;
    if FileExists(Prev) then
      System.SysUtils.DeleteFile(Prev);
    RenameFile(FLogPath, Prev);
  end;
  Bytes := TEncoding.UTF8.GetBytes(AText);
  if FileExists(FLogPath) then
    FS := TFileStream.Create(FLogPath, fmOpenReadWrite or fmShareDenyWrite)
  else
    FS := TFileStream.Create(FLogPath, fmCreate or fmShareDenyWrite);
  try
    FS.Seek(0, soEnd);
    if Length(Bytes) > 0 then
      FS.WriteBuffer(Bytes[0], Length(Bytes));
  finally
    FS.Free;
  end;
end;

procedure TEditorPerfLog.Flush;
var
  Text : string;
begin
  if FBuf.Count = 0 then Exit;
  if not FHeaderDone then
    AddHeaderLines;
  FBuf.LineBreak := sLineBreak;
  Text := FBuf.Text;
  FBuf.Clear;
  try
    AppendToFile(Text);
  except
    on EAbort do raise;
    on Exception do
      FBuf.Clear; // Datei gesperrt/voll: die Zeilen sind verloren, die IDE laeuft weiter
  end;
end;

{ ---- Prozessweite Instanz ---- }

var
  GPerfLog    : TEditorPerfLog = nil;
  GPerfFailed : Boolean = False;
  GPerfHeader : TPerfHeaderFunc = nil;

function PerfLog: TEditorPerfLog;
var
  Ini : string;
begin
  if not Assigned(GPerfLog) and not GPerfFailed then
    try
      Ini := TRepoSettings.ResolvedConfigPath;
      GPerfLog := TEditorPerfLog.Create(Ini,
        IncludeTrailingPathDelimiter(ExtractFilePath(Ini)) + PERF_LOG_FILE);
      GPerfLog.HeaderProvider := GPerfHeader;
    except
      on EAbort do raise;
      on Exception do
        GPerfFailed := True;   // ohne ini-Pfad kein Log, nie wieder fragen
    end;
  Result := GPerfLog;
end;

function EditorPerfOn: Boolean;
var
  L : TEditorPerfLog;
begin
  L := PerfLog;
  Result := Assigned(L) and L.IsOn;
end;

procedure EditorPerfEvent(const AEvent: TPerfEvent);
begin
  if Assigned(GPerfLog) then
    GPerfLog.Event(AEvent);
end;

procedure EditorPerfEventUs(const AKind: string; AUs: Int64);
begin
  if Assigned(GPerfLog) then
    GPerfLog.Event(PerfEvent(AKind, AUs));
end;

procedure EditorPerfTick;
begin
  if Assigned(GPerfLog) then
    GPerfLog.Tick;
end;

function EditorPerfThresholdUs: Int64;
begin
  if Assigned(GPerfLog) then
    Result := GPerfLog.ThresholdUs
  else
    Result := Int64(PERF_DEFAULT_THRESHOLD_MS) * 1000;
end;

procedure SetEditorPerfHeaderProvider(const AProvider: TPerfHeaderFunc);
begin
  GPerfHeader := AProvider;
  if Assigned(GPerfLog) then
    GPerfLog.HeaderProvider := AProvider;
end;

function EditorPerfStamp: Int64;
begin
  Result := TStopwatch.GetTimeStamp;
end;

function EditorPerfUs(AFrom, ATo: Int64): Int64;
const
  USEC_PER_SEC = 1000000;
begin
  Result := (ATo - AFrom) * USEC_PER_SEC div TStopwatch.Frequency;
end;

initialization

finalization
  GPerfHeader := nil;
  FreeAndNil(GPerfLog);

end.
