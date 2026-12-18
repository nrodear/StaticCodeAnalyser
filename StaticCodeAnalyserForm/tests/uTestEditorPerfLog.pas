unit uTestEditorPerfLog;

// Tests fuer uEditorPerfLog (SCA.SharedUI): ini lesen, p95 und
// Zusammenfassung, Zeilenformat, Ein/Aus ueber den Zeitstempel der ini,
// Rotation. Die Messpunkte im Plugin (uIDE*) bleiben ungedeckt - sie
// rufen nur EditorPerfOn/EditorPerfEvent.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestEditorPerfLog = class
  private
    FDir : string;
    function IniPath: string;
    function LogPath: string;
    procedure WriteIni(const AText: string; AAgeOffsetSec: Integer = 0);
    function LogText: string;
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Settings_MissingSection_OffWithDefaultThreshold;
    [Test] procedure Settings_On_WithThresholdInMs;
    [Test] procedure Settings_NegativeThreshold_FallsBackToDefault;
    [Test] procedure Percentile_NearestRank;
    [Test] procedure Percentile_EmptyAndSingle;
    [Test] procedure Aggregator_SummarisesPerKindSortedAndResets;
    [Test] procedure Aggregator_SampleCap_KeepsCountingAll;
    [Test] procedure EventLine_FileNameOnly_UnknownAsDash;
    [Test] procedure SummaryLine_CarriesAllFields;
    [Test] procedure Log_IniOff_WritesNothing;
    [Test] procedure Log_On_HeaderThenOnlyEventsOverThreshold;
    [Test] procedure Log_Tick_WritesSummaryForSmallEvents;
    [Test] procedure Log_IniSwitchedOnLater_TakesEffect;
    [Test] procedure Log_OverMaxBytes_RotatesToPrev;
    [Test] procedure Log_FrameGap_SingleLineOnlyFromHitch;
    // 2026-12-18: pid in jeder Zeile, Kopf nach Neuanlage, zwei Schreiber.
    [Test] procedure Lines_CarryPid;
    [Test] procedure Log_FileDeletedWhileOn_HeaderWrittenAgain;
    [Test] procedure Log_AfterRotation_NewFileStartsWithHeader;
    [Test] procedure Log_OtherWriterHoldsFile_AppendStillWorks;
    [Test] procedure Log_FileLocked_LinesKeptForNextFlush;
  end;

implementation

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.IOUtils,
  System.IniFiles, System.DateUtils, uEditorPerfLog;

{ helpers }

procedure TTestEditorPerfLog.Setup;
begin
  FDir := TPath.Combine(TPath.GetTempPath,
    'sca-perflog-' + TGUID.NewGuid.ToString);
  ForceDirectories(FDir);
end;

procedure TTestEditorPerfLog.TearDown;
begin
  if TDirectory.Exists(FDir) then
    TDirectory.Delete(FDir, True);
end;

function TTestEditorPerfLog.IniPath: string;
begin
  Result := TPath.Combine(FDir, 'analyser.ini');
end;

function TTestEditorPerfLog.LogPath: string;
begin
  Result := TPath.Combine(FDir, PERF_LOG_FILE);
end;

procedure TTestEditorPerfLog.WriteIni(const AText: string;
  AAgeOffsetSec: Integer);
begin
  TFile.WriteAllText(IniPath, AText);
  // Der Schalter erkennt eine Aenderung am Zeitstempel; zwei Schreiber in
  // derselben Sekunde unterscheidet er nicht - deshalb verschoben.
  if AAgeOffsetSec <> 0 then
    TFile.SetLastWriteTime(IniPath, IncSecond(Now, AAgeOffsetSec));
end;

function TTestEditorPerfLog.LogText: string;
begin
  if FileExists(LogPath) then
    Result := TFile.ReadAllText(LogPath)
  else
    Result := '';
end;

function IniOf(const AText: string): TMemIniFile;
var
  L : TStringList;
begin
  Result := TMemIniFile.Create('');
  L := TStringList.Create;
  try
    L.Text := AText;
    Result.SetStrings(L);
  finally
    L.Free;
  end;
end;

function CountOf(const ASub, AText: string): Integer;
var
  P : Integer;
begin
  Result := 0;
  P := Pos(ASub, AText);
  while P > 0 do
  begin
    Inc(Result);
    P := Pos(ASub, AText, P + Length(ASub));
  end;
end;

{ settings }

procedure TTestEditorPerfLog.Settings_MissingSection_OffWithDefaultThreshold;
var
  Ini : TMemIniFile;
  S   : TEditorPerfSettings;
begin
  Ini := IniOf('[UI]'#13#10'Language=de');
  try
    S := ReadEditorPerfSettings(Ini);
  finally
    Ini.Free;
  end;
  Assert.IsFalse(S.Enabled);
  Assert.AreEqual(Int64(PERF_DEFAULT_THRESHOLD_MS * 1000), S.ThresholdUs);
end;

procedure TTestEditorPerfLog.Settings_On_WithThresholdInMs;
var
  Ini : TMemIniFile;
  S   : TEditorPerfSettings;
begin
  Ini := IniOf('[Diagnostics]'#13#10'EditorPerfLog=1'#13#10
    + 'EditorPerfLogThresholdMs=10');
  try
    S := ReadEditorPerfSettings(Ini);
  finally
    Ini.Free;
  end;
  Assert.IsTrue(S.Enabled);
  Assert.AreEqual(Int64(10000), S.ThresholdUs);
end;

procedure TTestEditorPerfLog.Settings_NegativeThreshold_FallsBackToDefault;
var
  Ini : TMemIniFile;
  S   : TEditorPerfSettings;
begin
  Ini := IniOf('[Diagnostics]'#13#10'EditorPerfLog=1'#13#10
    + 'EditorPerfLogThresholdMs=-3');
  try
    S := ReadEditorPerfSettings(Ini);
  finally
    Ini.Free;
  end;
  Assert.AreEqual(Int64(PERF_DEFAULT_THRESHOLD_MS * 1000), S.ThresholdUs);
end;

{ statistics }

procedure TTestEditorPerfLog.Percentile_NearestRank;
var
  A : TArray<Int64>;
  i : Integer;
begin
  SetLength(A, 100);
  for i := 0 to 99 do
    A[99 - i] := i + 1;   // 100..1, unsortiert hereingereicht
  Assert.AreEqual(Int64(95), PercentileUs(A, 95));
  Assert.AreEqual(Int64(50), PercentileUs(A, 50));
  Assert.AreEqual(Int64(100), PercentileUs(A, 100));
end;

procedure TTestEditorPerfLog.Percentile_EmptyAndSingle;
begin
  Assert.AreEqual(Int64(0), PercentileUs(nil, 95));
  Assert.AreEqual(Int64(7), PercentileUs([7], 95));
end;

procedure TTestEditorPerfLog.Aggregator_SummarisesPerKindSortedAndResets;
var
  A : TPerfAggregator;
  S : TArray<TPerfSummary>;
begin
  A := TPerfAggregator.Create;
  try
    A.Add('scroll', 10);
    A.Add('paint', 100);
    A.Add('paint', 300);
    S := A.Drain;
    Assert.AreEqual(2, Integer(Length(S)));
    Assert.AreEqual('paint', S[0].Kind, 'nach Art sortiert');
    Assert.AreEqual(2, S[0].Count);
    Assert.AreEqual(Int64(200), S[0].MeanUs);
    Assert.AreEqual(Int64(300), S[0].MaxUs);
    Assert.AreEqual(Int64(400), S[0].SumUs);
    Assert.AreEqual(Int64(300), S[0].P95Us);
    Assert.AreEqual('scroll', S[1].Kind);
    Assert.IsTrue(A.IsEmpty, 'Drain beginnt ein neues Fenster');
    Assert.AreEqual(0, Integer(Length(A.Drain)));
  finally
    A.Free;
  end;
end;

procedure TTestEditorPerfLog.Aggregator_SampleCap_KeepsCountingAll;
var
  A : TPerfAggregator;
  S : TArray<TPerfSummary>;
  i : Integer;
begin
  A := TPerfAggregator.Create(3);
  try
    for i := 1 to 10 do
      A.Add('paint', i);
    S := A.Drain;
    Assert.AreEqual(10, S[0].Count);
    Assert.AreEqual(Int64(55), S[0].SumUs);
    Assert.AreEqual(Int64(10), S[0].MaxUs);
    Assert.AreEqual(Int64(3), S[0].P95Us, 'p95 aus den ersten drei Werten');
  finally
    A.Free;
  end;
end;

{ lines }

procedure TTestEditorPerfLog.EventLine_FileNameOnly_UnknownAsDash;
var
  E : TPerfEvent;
  L : string;
begin
  E := PerfEvent('bulb.update', 5123);
  E.FileName := 'C:\Users\someone\My Project\uMain Form.pas';
  E.Line := 860;
  SetPerfLogPidForTest(4242);
  try
    L := FormatPerfEventLine(EncodeDateTime(2026, 12, 18, 1, 2, 3, 4), 99, E);
  finally
    SetPerfLogPidForTest(0);
  end;
  Assert.StartsWith('2026-12-18 01:02:03.004 t=99 pid=4242 EVT ', L);
  Assert.Contains(L, 'kind=bulb.update us=5123 file=uMain_Form.pas line=860');
  Assert.Contains(L, 'lines=- helps=- cache=-');
  Assert.DoesNotContain(L, 'someone', False, 'kein Pfad im Log');
end;

procedure TTestEditorPerfLog.SummaryLine_CarriesAllFields;
var
  S : TPerfSummary;
begin
  S.Kind := 'frame'; S.Count := 3; S.MeanUs := 16000; S.P95Us := 33000;
  S.MaxUs := 34000; S.SumUs := 48000;
  Assert.Contains(FormatPerfSummaryLine(Now, 5, 5000, S),
    'SUM win=5000 kind=frame n=3 mean=16000 p95=33000 max=34000 sum=48000');
end;

{ log file }

procedure TTestEditorPerfLog.Log_IniOff_WritesNothing;
var
  L : TEditorPerfLog;
begin
  WriteIni('[Diagnostics]'#13#10'EditorPerfLog=0');
  L := TEditorPerfLog.Create(IniPath, LogPath, 0, 0);
  try
    Assert.IsFalse(L.IsOn);
    L.Event(PerfEvent('paint', 99000));
    L.Tick;
    L.Flush;
  finally
    L.Free;
  end;
  Assert.IsFalse(FileExists(LogPath));
end;

procedure TTestEditorPerfLog.Log_On_HeaderThenOnlyEventsOverThreshold;
var
  L : TEditorPerfLog;
  T : string;
begin
  WriteIni('[Diagnostics]'#13#10'EditorPerfLog=1'#13#10
    + 'EditorPerfLogThresholdMs=4');
  L := TEditorPerfLog.Create(IniPath, LogPath, 600000, 0);
  try
    L.HeaderProvider :=
      function: TArray<string>
      begin
        Result := ['ide=TestIDE theme=Dark'];
      end;
    Assert.IsTrue(L.IsOn);
    L.Event(PerfEvent('paint', 3999));
    L.Event(PerfEvent('paint', 4000));
    L.Flush;
  finally
    L.Free;
  end;
  T := LogText;
  Assert.Contains(T, 'HDR session=start');
  Assert.Contains(T, 'HDR windows=');
  Assert.Contains(T, 'HDR ide=TestIDE theme=Dark');
  Assert.Contains(T, 'EVT kind=paint us=4000');
  Assert.DoesNotContain(T, 'us=3999', False,
    'unter der Schwelle keine Einzelzeile');
  // Beim Abbau: Zusammenfassung mit beiden Werten und das Sitzungsende.
  Assert.Contains(T, 'SUM win=');
  Assert.Contains(T, 'kind=paint n=2');
  Assert.Contains(T, 'HDR session=stop');
  Assert.IsTrue(Pos('session=start', T) < Pos('EVT kind=paint', T),
    'Kopf vor dem ersten Ereignis');
end;

procedure TTestEditorPerfLog.Log_Tick_WritesSummaryForSmallEvents;
var
  L : TEditorPerfLog;
begin
  WriteIni('[Diagnostics]'#13#10'EditorPerfLog=1');
  L := TEditorPerfLog.Create(IniPath, LogPath, 0, 0);
  try
    Assert.IsTrue(L.IsOn);
    L.Event(PerfEvent('scroll', 12));
    L.Event(PerfEvent('scroll', 30));
    L.Tick;
    Assert.Contains(LogText, 'kind=scroll n=2 mean=21', False,
      'Tick schreibt die Zusammenfassung sofort');
  finally
    L.Free;
  end;
end;

procedure TTestEditorPerfLog.Log_IniSwitchedOnLater_TakesEffect;
var
  L : TEditorPerfLog;
begin
  WriteIni('[Diagnostics]'#13#10'EditorPerfLog=0', -60);
  L := TEditorPerfLog.Create(IniPath, LogPath, 600000, 0);
  try
    Assert.IsFalse(L.IsOn);
    WriteIni('[Diagnostics]'#13#10'EditorPerfLog=1', -30);
    Assert.IsTrue(L.IsOn, 'neuer Zeitstempel der ini -> neu gelesen');
    WriteIni('[Diagnostics]'#13#10'EditorPerfLog=0', -10);
    Assert.IsFalse(L.IsOn, 'wieder aus');
  finally
    L.Free;
  end;
  Assert.Contains(LogText, 'HDR session=stop');
end;

procedure TTestEditorPerfLog.Log_OverMaxBytes_RotatesToPrev;
var
  L : TEditorPerfLog;
  i : Integer;
begin
  WriteIni('[Diagnostics]'#13#10'EditorPerfLog=1'#13#10
    + 'EditorPerfLogThresholdMs=0');
  L := TEditorPerfLog.Create(IniPath, LogPath, 600000, 0, 1024);
  try
    Assert.IsTrue(L.IsOn);
    for i := 1 to 40 do
    begin
      L.Event(PerfEvent('paint', i));
      L.Flush;   // 40 Runden ueberschreiten 1 KB sicher
    end;
  finally
    L.Free;
  end;
  Assert.IsTrue(FileExists(LogPath + PERF_LOG_PREV_SUFFIX), '.prev da');
  Assert.IsTrue(FileExists(LogPath), 'neue Datei da');
end;

procedure TTestEditorPerfLog.Log_FrameGap_SingleLineOnlyFromHitch;
var
  L : TEditorPerfLog;
  T : string;
begin
  WriteIni('[Diagnostics]'#13#10'EditorPerfLog=1'#13#10
    + 'EditorPerfLogThresholdMs=4');
  L := TEditorPerfLog.Create(IniPath, LogPath, 600000, 0);
  try
    Assert.IsTrue(L.IsOn);
    L.Event(PerfEvent(PERF_KIND_FRAME, 33000));   // 30 Hz: kein Haenger
    L.Event(PerfEvent(PERF_KIND_FRAME, 50000));
  finally
    L.Free;
  end;
  T := LogText;
  Assert.DoesNotContain(T, 'EVT kind=frame us=33000');
  Assert.Contains(T, 'EVT kind=frame us=50000');
  Assert.Contains(T, 'kind=frame n=2', False, 'die Zusammenfassung zaehlt beide');
end;

procedure TTestEditorPerfLog.Lines_CarryPid;
var
  S   : TPerfSummary;
  Pid : string;
begin
  Pid := ' pid=' + UIntToStr(GetCurrentProcessId) + ' ';
  Assert.Contains(FormatPerfEventLine(Now, 1, PerfEvent('paint', 5)), Pid);
  S := Default(TPerfSummary);
  S.Kind := 'paint';
  Assert.Contains(FormatPerfSummaryLine(Now, 1, 5000, S), Pid);
  Assert.Contains(FormatPerfHeaderLine(Now, 1, 'x=1'), Pid + 'HDR x=1');
end;

procedure TTestEditorPerfLog.Log_FileDeletedWhileOn_HeaderWrittenAgain;
var
  L : TEditorPerfLog;
  T : string;
begin
  WriteIni('[Diagnostics]'#13#10'EditorPerfLog=1'#13#10
    + 'EditorPerfLogThresholdMs=0');
  L := TEditorPerfLog.Create(IniPath, LogPath, 600000, 0);
  try
    Assert.IsTrue(L.IsOn);
    L.Event(PerfEvent('paint', 11));
    L.Flush;
    Assert.Contains(LogText, 'HDR session=start');
    // Der Nutzer loescht die Datei, waehrend die IDE laeuft.
    System.SysUtils.DeleteFile(LogPath);
    L.Event(PerfEvent('paint', 22));
    L.Flush;
    T := LogText;
    Assert.Contains(T, 'HDR session=resume', 'Kopf erneut');
    Assert.Contains(T, 'HDR windows=', 'mit Rechnerangaben');
    Assert.IsTrue(Pos('session=resume', T) < Pos('EVT kind=paint us=22', T),
      'Kopf vor der ersten neuen Zeile');
    Assert.DoesNotContain(T, 'us=11', False, 'die alte Datei ist weg');
    // Danach kein dritter Kopf, solange die Datei bleibt.
    L.Event(PerfEvent('paint', 33));
    L.Flush;
    T := LogText;
    Assert.AreEqual(1, CountOf('session=resume', T), 'genau ein resume');
    Assert.Contains(T, 'us=33');
  finally
    L.Free;
  end;
end;

procedure TTestEditorPerfLog.Log_AfterRotation_NewFileStartsWithHeader;
var
  L : TEditorPerfLog;
  i : Integer;
begin
  WriteIni('[Diagnostics]'#13#10'EditorPerfLog=1'#13#10
    + 'EditorPerfLogThresholdMs=0');
  L := TEditorPerfLog.Create(IniPath, LogPath, 600000, 0, 1024);
  try
    Assert.IsTrue(L.IsOn);
    for i := 1 to 40 do
    begin
      L.Event(PerfEvent('paint', i));
      L.Flush;
    end;
    Assert.IsTrue(FileExists(LogPath + PERF_LOG_PREV_SUFFIX), '.prev da');
    Assert.Contains(LogText, 'HDR session=resume',
      'die neue Datei beginnt mit dem Kopf');
    Assert.IsTrue(Pos(' HDR ', LogText) < Pos(' EVT ', LogText),
      'Kopf vor den Ereignissen');
  finally
    L.Free;
  end;
end;

// Eine zweite IDE haelt die Datei zum Anhaengen offen (geteilt). Bis
// 2026-12-18 oeffnete das Log mit fmShareDenyWrite und scheiterte dann.
procedure TTestEditorPerfLog.Log_OtherWriterHoldsFile_AppendStillWorks;
var
  L     : TEditorPerfLog;
  Other : THandle;
  Data  : UTF8String;
  W     : DWORD;
  T     : string;
begin
  WriteIni('[Diagnostics]'#13#10'EditorPerfLog=1'#13#10
    + 'EditorPerfLogThresholdMs=0');
  Other := CreateFile(PChar(LogPath), FILE_APPEND_DATA,
    FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE, nil,
    OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  Assert.IsTrue(Other <> INVALID_HANDLE_VALUE, 'zweiter Schreiber offen');
  try
    L := TEditorPerfLog.Create(IniPath, LogPath, 600000, 0);
    try
      Assert.IsTrue(L.IsOn);
      L.Event(PerfEvent('paint', 101));
      L.Flush;
      Data := 'OTHER pid=1 EVT kind=paint us=202' + sLineBreak;
      W := 0;
      WriteFile(Other, PAnsiChar(Data)^, Length(Data), W, nil);
      L.Event(PerfEvent('paint', 303));
      L.Flush;
    finally
      L.Free;
    end;
  finally
    CloseHandle(Other);
  end;
  T := LogText;
  Assert.Contains(T, 'us=101');
  Assert.Contains(T, 'us=202');
  Assert.Contains(T, 'us=303');
  Assert.IsTrue((Pos('us=101', T) < Pos('us=202', T))
    and (Pos('us=202', T) < Pos('us=303', T)), 'jeder haengt am Ende an');
end;

procedure TTestEditorPerfLog.Log_FileLocked_LinesKeptForNextFlush;
var
  L    : TEditorPerfLog;
  Lock : THandle;
begin
  WriteIni('[Diagnostics]'#13#10'EditorPerfLog=1'#13#10
    + 'EditorPerfLogThresholdMs=0');
  TFile.WriteAllText(LogPath, '');
  L := TEditorPerfLog.Create(IniPath, LogPath, 600000, 0);
  try
    Assert.IsTrue(L.IsOn);
    // Exklusiv gesperrt (wie eine alte Plugin-Fassung beim Schreiben).
    Lock := CreateFile(PChar(LogPath), GENERIC_READ or GENERIC_WRITE, 0, nil,
      OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
    Assert.IsTrue(Lock <> INVALID_HANDLE_VALUE, 'Sperre gesetzt');
    try
      L.Event(PerfEvent('paint', 4711));
      L.Flush;   // scheitert still
    finally
      CloseHandle(Lock);
    end;
    Assert.DoesNotContain(LogText, 'us=4711', False, 'noch nicht geschrieben');
    L.Event(PerfEvent('paint', 4712));
    L.Flush;
    Assert.Contains(LogText, 'us=4711', 'nachgeholt');
    Assert.Contains(LogText, 'us=4712');
    Assert.IsTrue(Pos('HDR session=start', LogText) < Pos('us=4711', LogText),
      'Kopf genau einmal und vorn');
    Assert.DoesNotContain(LogText, 'session=resume', False,
      'der Kopf stand noch im Puffer - kein zweiter');
  finally
    L.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestEditorPerfLog);

end.
