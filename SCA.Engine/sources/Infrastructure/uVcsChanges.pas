unit uVcsChanges;

// Ermittelt geaenderte .pas-Dateien aus einem VCS-Repository (Git oder SVN).
//
// Workflow:
//   1. Repo-Root nach oben suchen (.git fuer Git, .svn fuer SVN)
//   2. Je nach VCS unterschiedliche Befehle:
//      Git:
//        - 'git diff --name-only --diff-filter=ACMR <base>...HEAD'
//          (committed Branch-Diff vs main/master)
//        - 'git status --porcelain' (uncommitted Working Tree)
//      SVN:
//        - 'svn status' (uncommitted Working Copy + unversioned)
//   3. Filter auf .pas, deleted skippen, absolute Pfade
//
// Verwendet CreateProcess mit Pipe um stdout abzugreifen - kein Console-Fenster,
// keine Tempdateien.

interface

uses
  System.Classes, System.SysUtils,
  uSCAConsts,      // TSourceDialect - Dialekt-Endungen (Lazarus A3)
  uRepoSettings;

type
  TVcsKind = (vkNone, vkGit, vkSvn);

  TVcsChanges = class
  public
    // Sucht .git oder .svn Verzeichnis ausgehend von APath nach oben.
    // Returnt Root-Pfad und VCS-Typ. AKind=vkNone wenn nichts gefunden.
    class function DetectRepo(const APath: string;
      out AKind: TVcsKind): string; static;

    // Liefert alle geaenderten .pas-Dateien. AInfo enthaelt einen kurzen
    // Status-Text fuer die UI ("Git Branch vs main", "SVN Working Copy", ...).
    // ASettings (optional) ueberschreibt das Auto-Verhalten:
    //   BaseBranch, IncludeWorkingTree, GitExePath, SvnExePath.
    //
    // NIL = FEHLER (git/svn nicht auffindbar oder Aufruf gescheitert;
    // AInfo traegt den Grund), LEERE LISTE = ehrlich nichts geaendert.
    // Der Unterschied ist der ganze Zweck (G7-1, 2026-08-25): ein
    // CI-Gate, das einen gescheiterten git-Aufruf als "nichts geaendert"
    // liest, ist gruen, ohne eine Datei gesehen zu haben - exakt der
    // Zustand, den die Exit-4-Mechanik fuer Lesefehler ausschliesst.
    // Kein Base-Branch ist KEIN Fehler (dokumentierter Rueckfall auf
    // den Working-Tree).
    // ADialect (Lazarus A3): dlFpc nimmt .pp/.lpr wie .pas. Als
    // PARAMETER statt ueber TStaticFiles.ScanDialect, weil die
    // VCS-Filter in den Wirten VOR TAnalysisSession.Run laufen -
    // der View-State traegt dort noch den Vorlauf. Default dlDelphi
    // = alle Bestandsaufrufer unveraendert (Form/IDE bekommen den
    // Dialekt erst mit der A6-UI).
    class function GetChangedPasFiles(const ARepoRoot: string;
      AKind: TVcsKind; out AInfo: string;
      ASettings: TRepoSettings = nil;
      ADialect: TSourceDialect = dlDelphi): TStringList; static;

    // Kombi-Aufruf: Detect + GetChanged in einem Schritt.
    class function GetChangedPasFilesAuto(const APath: string;
      out AInfo: string;
      ASettings: TRepoSettings = nil;
      ADialect: TSourceDialect = dlDelphi): TStringList; static;

    // Diff-Mode A<->B: liefert alle .pas/.dfm-Dateien die zwischen den
    // beiden Commits geaendert wurden. ARange ist eine git-Ref-Range im
    // Format 'shaA..shaB' oder 'branch1..branch2' (auch '...' fuer
    // "common ancestor"-Diff wird durchgereicht).
    // Liefert nil wenn (und AInfo sagt warum):
    //   - Pfad kein git-Repo ist
    //   - die Range nicht aufloesbar ist (unbekannter Sha, Shallow-Clone
    //     ohne gefetchte Base - der GitHub-Actions-Default!)
    //   - git nicht gefunden wurde
    // Dieser Kontrakt stand hier seit jeher - gehalten hat ihn die
    // Implementierung erst seit G7-1 (2026-08-25): vorher kam in allen
    // drei Faellen eine LEERE Liste zurueck, und die CLI hat daraus
    // "nichts geaendert", Exit 0 gemacht.
    // Working-Tree wird NICHT einbezogen - diese Methode ist explizit
    // fuer committed-vs-committed Vergleiche (PR-Review-Use-Case).
    class function GetChangedPasFilesDiff(const APath, ARange: string;
      out AInfo: string;
      ASettings: TRepoSettings = nil;
      ADialect: TSourceDialect = dlDelphi): TStringList; static;
  private
    // Ruft '<exe> <args>' im RepoRoot auf und gibt stdout zurueck.
    // Result True wenn Exit-Code 0 war.
    class function RunCmd(const AExe, AArgs, ACwd: string;
      out AStdOut: string; out AExitCode: Cardinal): Boolean; static;

    // Sucht das Executable: erst PATH, dann in typischen Installations-
    // pfaden inkl. TortoiseGit/TortoiseSVN. Liefert vollen Pfad oder
    // den Namen unveraendert (wird dann von CreateProcess via PATH
    // aufgeloest oder schlaegt fehl).
    class function ResolveExe(const AName: string): string; static;

    class function GetGitChanges(const ARepoRoot: string;
      ASettings: TRepoSettings; out AInfo: string;
      ADialect: TSourceDialect): TStringList; static;
    class function GetSvnChanges(const ARepoRoot: string;
      ASettings: TRepoSettings; out AInfo: string;
      ADialect: TSourceDialect): TStringList; static;
  end;

// git/svn liefern Pfade mit '/'; Windows: auf '\' umstellen, POSIX:
// unveraendert. Im Interface (bis 2026-11-29 unit-privat) NUR fuer die
// Testbarkeit: uTestVcsChanges prueft die Windows-Umstellung direkt, ohne
// ein echtes git-Repo anzulegen (Review Linux-CLI).
function GitPathToNative(const APath: string): string;

implementation

// noinspection-file BeginEndRequired, ConcatToFormat, ConsecutiveSection, CyclomaticComplexity, DeepNesting, GroupedDeclaration, IfElseBegin, LengthUnderflow, LongMethod, NestedTry, NilComparison, PublicField, TooLongLine, UnsortedUses, UnusedLocalVar, UnusedParameter, UnusedPublicMember
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ELSE}
  // Linux-CLI (RunCmd ohne Shell): fork/execvp/pipe/dup2/__read/__close/
  // __chdir/_exit, waitpid/WIFEXITED/WEXITSTATUS, kill.
  Posix.Unistd, Posix.SysWait, Posix.Signal,
  System.Generics.Collections,   // TList<string> in SplitCmdArgs
  {$ENDIF}
  System.IOUtils,
  uLocalization;

// git/svn liefern Pfade mit '/'. Windows: wie bisher auf '\' umstellen;
// POSIX (Linux-CLI): '/' ist schon der Trenner.
function GitPathToNative(const APath: string): string;
begin
  {$IFDEF MSWINDOWS}
  Result := APath.Replace('/', '\');
  {$ELSE}
  Result := APath;
  {$ENDIF}
end;

{ ----------------------------------------------------------------- }

class function TVcsChanges.DetectRepo(const APath: string;
  out AKind: TVcsKind): string;
var
  Dir, Parent: string;
begin
  Result := '';
  AKind  := vkNone;
  Dir := ExcludeTrailingPathDelimiter(APath);
  while (Dir <> '') and DirectoryExists(Dir) do
  begin
    if DirectoryExists(IncludeTrailingPathDelimiter(Dir) + '.git') then
    begin
      AKind := vkGit;
      Exit(Dir);
    end;
    if DirectoryExists(IncludeTrailingPathDelimiter(Dir) + '.svn') then
    begin
      AKind := vkSvn;
      Exit(Dir);
    end;
    Parent := ExtractFilePath(Dir);
    if (Parent = '') or (Parent = Dir) then Break;
    Dir := ExcludeTrailingPathDelimiter(Parent);
  end;
end;

class function TVcsChanges.ResolveExe(const AName: string): string;
// Sucht in dieser Reihenfolge:
//   1. PATH (via SearchPath WinAPI)
//   2. Bekannte Tortoise-Pfade je nach Tool-Name
//   3. Bekannte git-scm/svn-Standardpfade
// Liefert den vollen Pfad. Falls nichts gefunden wird, wird AName
// unveraendert zurueckgegeben - CreateProcess schlaegt dann mit Fehler 2 fehl.
{$IFDEF MSWINDOWS}
const
  GIT_HINTS: array[0..4] of string = (
    'C:\Program Files\Git\bin\git.exe',
    'C:\Program Files (x86)\Git\bin\git.exe',
    'C:\Program Files\TortoiseGit\bin\git.exe',
    'C:\Program Files (x86)\TortoiseGit\bin\git.exe',
    'C:\Program Files\TortoiseGit\mingw64\bin\git.exe'
  );
  SVN_HINTS: array[0..3] of string = (
    'C:\Program Files\TortoiseSVN\bin\svn.exe',
    'C:\Program Files (x86)\TortoiseSVN\bin\svn.exe',
    'C:\Program Files\Subversion\bin\svn.exe',
    'C:\Program Files (x86)\Subversion\bin\svn.exe'
  );
var
  Buf       : array[0..MAX_PATH - 1] of Char;
  FilePart  : PChar;
  ExeName   : string;
  Hint      : string;
begin
  // Mit .exe-Endung suchen, sonst findet SearchPath unter Win nichts
  ExeName := AName;
  if not ExeName.ToLower.EndsWith('.exe') then
    ExeName := ExeName + '.exe';

  // ---- 1) PATH ----
  if SearchPath(nil, PChar(ExeName), nil, MAX_PATH, Buf, FilePart) > 0 then
    Exit(string(Buf));

  // ---- 2/3) Bekannte Pfade ----
  if SameText(AName, 'git') or SameText(AName, 'git.exe') then
  begin
    for Hint in GIT_HINTS do
      if FileExists(Hint) then Exit(Hint);
  end
  else if SameText(AName, 'svn') or SameText(AName, 'svn.exe') then
  begin
    for Hint in SVN_HINTS do
      if FileExists(Hint) then Exit(Hint);
  end;

  // Fallback: unveraendert zurueckgeben - CreateProcess wird mit "not found"
  // fehlschlagen und der Aufrufer kriegt ExitCode = -1.
  Result := AName;
end;
{$ELSE}
// POSIX (Linux-CLI, 2026-11-29): RunCmd startet per execvp, das git/svn im
// PATH sucht - keine festen Installationspfade, kein '.exe'.
begin
  Result := AName;
end;
{$ENDIF}

{$IFNDEF MSWINDOWS}
// POSIX-Helfer fuer RunCmd (Linux-CLI, Review M2/M4, 2026-11-29).
// poll ist in der Delphi-RTL nicht deklariert - Linux-Layout von pollfd
// (int, short, short), POLLIN = 1. VORBEHALT: auf Linux ungeprueft.
type
  TScaPollFd = record
    fd      : Integer;
    events  : SmallInt;
    revents : SmallInt;
  end;

function sca_poll(var AFd: TScaPollFd; ANfds: NativeUInt;
  ATimeoutMs: Integer): Integer; cdecl; external 'libc.so.6' name 'poll';

// Zerlegt die Argumentzeile wie die Windows-Kommandozeile: Leerraum trennt,
// "..." fasst zusammen (die Anfuehrungszeichen fallen weg). Ohne Shell -
// kein Zeichen der Argumente wird je als Befehl gedeutet.
function SplitCmdArgs(const AArgs: string): TArray<string>;
var
  Parts   : TList<string>;
  Cur     : string;
  InQuote : Boolean;
  HasTok  : Boolean;
  C       : Char;
begin
  Parts := TList<string>.Create;
  try
    Cur := '';
    InQuote := False;
    HasTok := False;
    for C in AArgs do
    begin
      if C = '"' then
      begin
        InQuote := not InQuote;
        HasTok := True;
      end
      else if (not InQuote) and ((C = ' ') or (C = #9)) then
      begin
        if HasTok then
        begin
          Parts.Add(Cur);
          Cur := '';
          HasTok := False;
        end;
      end
      else
      begin
        Cur := Cur + C;
        HasTok := True;
      end;
    end;
    if HasTok then
      Parts.Add(Cur);
    Result := Parts.ToArray;
  finally
    Parts.Free;
  end;
end;
{$ENDIF}

class function TVcsChanges.RunCmd(const AExe, AArgs, ACwd: string;
  out AStdOut: string; out AExitCode: Cardinal): Boolean;
{$IFDEF MSWINDOWS}
var
  SecAttr   : TSecurityAttributes;
  ReadPipe  : THandle;
  WritePipe : THandle;
  StartInfo : TStartupInfo;
  ProcInfo  : TProcessInformation;
  Buf       : array[0..4095] of Byte;
  BytesRead : Cardinal;
  Cmd       : string;
begin
  Result    := False;
  AStdOut   := '';
  AExitCode := Cardinal(-1);

  SecAttr := Default(TSecurityAttributes);
  SecAttr.nLength        := SizeOf(SecAttr);
  SecAttr.bInheritHandle := True;

  if not CreatePipe(ReadPipe, WritePipe, @SecAttr, 0) then Exit;
  try
    SetHandleInformation(ReadPipe, HANDLE_FLAG_INHERIT, 0);

    StartInfo := Default(TStartupInfo);
    StartInfo.cb          := SizeOf(StartInfo);
    StartInfo.dwFlags     := STARTF_USESTDHANDLES or STARTF_USESHOWWINDOW;
    StartInfo.wShowWindow := SW_HIDE;
    StartInfo.hStdOutput  := WritePipe;
    StartInfo.hStdError   := WritePipe;
    StartInfo.hStdInput   := GetStdHandle(STD_INPUT_HANDLE);

    // Executable aufloesen (PATH oder Tortoise-Pfade) und mit Quotes
    // umgeben, weil typische Tortoise-Installationspfade Leerzeichen haben.
    var ResolvedExe := ResolveExe(AExe);
    if Pos(' ', ResolvedExe) > 0 then
      Cmd := '"' + ResolvedExe + '" ' + AArgs
    else
      Cmd := ResolvedExe + ' ' + AArgs;

    ProcInfo := Default(TProcessInformation);

    if not CreateProcess(nil, PChar(Cmd), nil, nil, True,
       CREATE_NO_WINDOW, nil, PChar(ACwd), StartInfo, ProcInfo) then
      Exit;
    try
      // Write-End im Parent schliessen, sonst blockt ReadFile auf EOF
      CloseHandle(WritePipe);
      WritePipe := 0;

      // Polling-Loop mit Gesamt-Timeout. Vorher: blockierendes ReadFile ohne
      // Timeout - haengender Prozess (z.B. git wartet auf Credentials) liess
      // den Caller ewig warten. Jetzt: PeekNamedPipe-Polling mit
      // GetTickCount-Watchdog; bei Timeout wird der Prozess geKILLT.
      // Cardinal-Typ explizit, sonst W1023 beim Vergleich mit
      // GetTickCount-StartTick (beide Cardinal).
      const TOTAL_TIMEOUT_MS : Cardinal = 60 * 1000; // 60s harter Cap
      var StartTick : Cardinal := GetTickCount;
      var Available : Cardinal := 0;
      var Done      : Boolean  := False;
      var ProcStat  : Cardinal;
      var ToRead    : Cardinal;

      // Rohe Bytes sammeln und am Ende EINMAL als UTF-8 dekodieren.
      // Vorher: pro ReadFile-Chunk via StrPas in ANSI dekodiert -> Umlaute
      // in Pfaden (git status --porcelain) zerstoert; zusaetzlich Korruption
      // wenn ein UTF-8 Multi-Byte-Sequence ueber zwei ReadFile-Aufrufe
      // gesplittet wird (Chunk-Boundary). git/svn liefern UTF-8-Output unter
      // Windows -> einmaliges Decode am EOF ist die saubere Loesung.
      var RawBytes := TBytesStream.Create;
      try
        while not Done do
        begin
          // Wieviel Bytes liegen abrufbar im Pipe-Buffer?
          if not PeekNamedPipe(ReadPipe, nil, 0, nil, @Available, nil) then
            Available := 0;

          if Available > 0 then
          begin
            ToRead := Available;
            // SizeOf(Buf) ist Compile-Time-Constant fuer static array of Byte -
            // kein echter Read; SCA166-Heuristik kann das nicht unterscheiden.
            if ToRead > SizeOf(Buf) then ToRead := SizeOf(Buf);
            if not ReadFile(ReadPipe, Buf[0], ToRead, BytesRead, nil) then
              Break;
            if BytesRead = 0 then Break;
            RawBytes.WriteBuffer(Buf[0], BytesRead);
            // Tick zuruecksetzen: solange Daten fliessen, ist Prozess "lebendig"
            StartTick := GetTickCount;
          end
          else
          begin
            // Keine Daten verfuegbar: ist der Prozess noch am Leben?
            ProcStat := WaitForSingleObject(ProcInfo.hProcess, 0);
            if ProcStat = WAIT_OBJECT_0 then
            begin
              // Prozess fertig - finalen Pipe-Rest noch leeren
              if PeekNamedPipe(ReadPipe, nil, 0, nil, @Available, nil)
                 and (Available > 0) then
              begin
                ToRead := Available;
                if ToRead > SizeOf(Buf) then ToRead := SizeOf(Buf);
                if ReadFile(ReadPipe, Buf[0], ToRead, BytesRead, nil)
                   and (BytesRead > 0) then
                  RawBytes.WriteBuffer(Buf[0], BytesRead);
              end;
              Done := True;
            end
            else if GetTickCount - StartTick > TOTAL_TIMEOUT_MS then
            begin
              // Prozess haengt - hart killen, Sentinel ExitCode
              TerminateProcess(ProcInfo.hProcess, 1);
              WaitForSingleObject(ProcInfo.hProcess, 1000);
              AExitCode := Cardinal(-2); // Sentinel: Timeout
              Done      := True;
            end
            else
              Sleep(50);
          end;
        end;
        AStdOut := TEncoding.UTF8.GetString(RawBytes.Bytes, 0, RawBytes.Size);
      finally
        RawBytes.Free;
      end;

      // ExitCode nur dann frisch lesen wenn nicht durch Timeout vorgemerkt
      if AExitCode <> Cardinal(-2) then
        GetExitCodeProcess(ProcInfo.hProcess, AExitCode);
      Result := AExitCode = 0;
    finally
      CloseHandle(ProcInfo.hProcess);
      CloseHandle(ProcInfo.hThread);
    end;
  finally
    if WritePipe <> 0 then CloseHandle(WritePipe);
    CloseHandle(ReadPipe);
  end;
end;
{$ELSE}
// POSIX (Linux-CLI, 2026-11-29, Review M2/M4/m2): OHNE Shell. argv aus
// SplitCmdArgs, fork + execvp (PATH-Suche), stdout und stderr ueber EINE
// Pipe wie unter Windows. Timeout wie dort als INAKTIVITAET: 60 s ohne
// neue Daten -> SIGKILL, Sentinel -2. Exit-Code nur bei normalem Ende
// (WIFEXITED); per Signal beendet = Fehler. execvp scheitert -> Exit 127
// im Kind -> Result False. argv und Pfade entstehen VOR dem fork: im Kind
// laufen nur noch async-signal-sichere Aufrufe (chdir/dup2/close/exec).
const
  SCA_POLLIN       = 1;
  SCA_SIGKILL      = 9;
  TOTAL_TIMEOUT_MS = 60 * 1000;
var
  Args     : TArray<string>;
  ArgU     : TArray<UTF8String>;
  ArgV     : TArray<MarshaledAString>;
  ExeU     : UTF8String;
  CwdU     : UTF8String;
  Fds      : array[0..1] of Integer;
  Pid      : Integer;
  Status   : Integer;
  Buf      : array[0..4095] of Byte;
  N        : NativeInt;
  Pfd      : TScaPollFd;
  LastData : UInt64;
  Done     : Boolean;
  TimedOut : Boolean;
  RawBytes : TBytesStream;
  i        : Integer;
begin
  Result    := False;
  AStdOut   := '';
  AExitCode := Cardinal(-1);

  Args := SplitCmdArgs(AArgs);
  ExeU := UTF8String(ResolveExe(AExe));
  CwdU := UTF8String(ACwd);
  SetLength(ArgU, Length(Args) + 1);
  ArgU[0] := ExeU;
  for i := 0 to High(Args) do
    ArgU[i + 1] := UTF8String(Args[i]);
  SetLength(ArgV, Length(ArgU) + 1);
  for i := 0 to High(ArgU) do
    ArgV[i] := MarshaledAString(ArgU[i]);
  ArgV[High(ArgV)] := nil;

  if pipe(@Fds[0]) <> 0 then Exit;
  Pid := fork;
  if Pid < 0 then
  begin
    __close(Fds[0]);
    __close(Fds[1]);
    Exit;
  end;
  if Pid = 0 then
  begin
    // Kind
    if (CwdU <> '') and (__chdir(MarshaledAString(CwdU)) <> 0) then
      _exit(126);
    dup2(Fds[1], 1);
    dup2(Fds[1], 2);
    __close(Fds[0]);
    __close(Fds[1]);
    execvp(MarshaledAString(ExeU), @ArgV[0]);
    _exit(127);   // execvp kehrt nur bei Fehler zurueck
  end;

  // Elternprozess: Schreibende schliessen, sonst kommt nie EOF.
  __close(Fds[1]);
  TimedOut := False;
  RawBytes := TBytesStream.Create;
  try
    Done := False;
    LastData := TThread.GetTickCount64;
    while not Done do
    begin
      Pfd.fd := Fds[0];
      Pfd.events := SCA_POLLIN;
      Pfd.revents := 0;
      if sca_poll(Pfd, 1, 50) > 0 then
      begin
        // Daten ODER Ende (POLLHUP) - read liefert dann 0.
        N := __read(Fds[0], @Buf[0], SizeOf(Buf));
        if N > 0 then
        begin
          RawBytes.WriteBuffer(Buf[0], N);
          LastData := TThread.GetTickCount64;
        end
        else
          Done := True;
      end
      else if TThread.GetTickCount64 - LastData > TOTAL_TIMEOUT_MS then
      begin
        kill(Pid, SCA_SIGKILL);
        TimedOut := True;
        Done := True;
      end;
    end;
    AStdOut := TEncoding.UTF8.GetString(RawBytes.Bytes, 0, RawBytes.Size);
  finally
    RawBytes.Free;
    __close(Fds[0]);
  end;

  Status := 0;
  if waitpid(Pid, @Status, 0) <> Pid then Exit;
  if TimedOut then
    AExitCode := Cardinal(-2)    // Sentinel: Timeout
  else if WIFEXITED(Status) then
    AExitCode := Cardinal(WEXITSTATUS(Status))
  else
    AExitCode := Cardinal(-1);   // per Signal beendet: kein Erfolg
  Result := AExitCode = 0;
end;
{$ENDIF}

{ ---- Git ---- }

// Endungsfrage der VCS-Filter (Lazarus A3): '.pas' immer, '.pp' und
// '.lpr' nur bei dlFpc. Bewusst NICHT TStaticFiles.IsUnitLikeFile -
// die liest den View-State, der zur VCS-Filter-Zeit noch nicht
// gesetzt ist (s. Kommentar an GetChangedPasFiles). Der Dialekt
// kommt hier als Parameter durch die ganze Kette.
function EndetAufFormEndung(const APath: string;
  ADialect: TSourceDialect): Boolean;
// Lazarus A4: .lfm nur bei dlFpc - der Delphi-Korpus traegt 237 .lfm,
// eine ungegatete Aufnahme aenderte --branch/--diff-Laeufe.
begin
  Result := APath.ToLower.EndsWith('.dfm')
    or ((ADialect = dlFpc) and APath.ToLower.EndsWith('.lfm'));
end;

function EndetAufUnitEndung(const APath: string;
  ADialect: TSourceDialect): Boolean;
var
  Low : string;
begin
  Low := APath.ToLower;
  Result := Low.EndsWith('.pas');
  if (not Result) and (ADialect = dlFpc) then
    Result := Low.EndsWith('.pp') or Low.EndsWith('.lpr');
end;

class function TVcsChanges.GetGitChanges(const ARepoRoot: string;
  ASettings: TRepoSettings; out AInfo: string;
  ADialect: TSourceDialect): TStringList;
var
  Output, Base : string;
  ExitCode     : Cardinal;
  SL           : TStringList;
  Line, Path   : string;
  Status       : string;
  pArrow       : Integer;

  procedure AddIfPas(const ARelPath: string);
  // Akzeptiert .pas direkt und .dfm via Umleitung auf die zugehoerige .pas.
  // Hintergrund: eine reine DFM-Aenderung (z.B. Komponente entfernt) muss
  // ebenfalls die DFM-Detektoren triggern - die laufen aber ueber den
  // .pas-Pfad als Eingang (TDfmAnalysisRunner.AnalyzePasFile).
  var P, T, AsPas: string;
  begin
    T := Trim(ARelPath);
    if EndetAufUnitEndung(T, ADialect) then
      P := IncludeTrailingPathDelimiter(ARepoRoot) + GitPathToNative(T)
    else if EndetAufFormEndung(T, ADialect) then
    begin
      AsPas := TPath.ChangeExtension(T, '.pas');
      P := IncludeTrailingPathDelimiter(ARepoRoot) + GitPathToNative(AsPas);
      // Lazarus A4: .lfm neben .pp - existiert die .pas nicht, den
      // .pp-Kandidaten probieren (das FileExists unten entscheidet).
      if (ADialect = dlFpc) and (not FileExists(P)) then
      begin
        AsPas := TPath.ChangeExtension(T, '.pp');
        P := IncludeTrailingPathDelimiter(ARepoRoot) + GitPathToNative(AsPas);
      end;
    end
    else
      Exit;
    if FileExists(P) then
      Result.Add(P);
  end;

begin
  AInfo  := '';
  Result := TStringList.Create;
  Result.Duplicates    := dupIgnore;
  Result.Sorted        := True;
  Result.CaseSensitive := False;

  // ---- Settings-Override fuer git-Pfad ----
  var GitExe := 'git';
  if Assigned(ASettings) and (ASettings.GitExePath <> '') and
     FileExists(ASettings.GitExePath) then
    GitExe := ASettings.GitExePath;

  // ---- Sanity-Check: ist git ueberhaupt aufrufbar? ----
  if not RunCmd(GitExe, '--version', ARepoRoot, Output, ExitCode) then
  begin
    {$IFDEF MSWINDOWS}
    AInfo := _('git not found. Install Git for Windows (git-scm.com) ' +
               'or set the path to git.exe in analyser.ini.');
    {$ELSE}
    AInfo := _('git not found in PATH. Install git (e.g. "apt install git") ' +
               'or set the path to git in analyser.ini.');
    {$ENDIF}
    FreeAndNil(Result);   // nil = Fehler, s. Interface-Vertrag
    Exit;
  end;

  // ---- Base-Branch: Settings-Override oder Auto-Detect ----
  Base := '';
  if Assigned(ASettings) and (ASettings.BaseBranch <> '') then
    Base := ASettings.BaseBranch
  else if RunCmd(GitExe, 'symbolic-ref --short refs/remotes/origin/HEAD',
                 ARepoRoot, Output, ExitCode) then
    Base := Trim(Output)
  else if RunCmd(GitExe, 'rev-parse --verify --quiet main',
                 ARepoRoot, Output, ExitCode) then
    Base := 'main'
  else if RunCmd(GitExe, 'rev-parse --verify --quiet master',
                 ARepoRoot, Output, ExitCode) then
    Base := 'master';

  // ---- 1) Branch-Diff (committed) ----
  if Base <> '' then
  begin
    if RunCmd(GitExe,
       'diff --name-only --diff-filter=ACMR ' + Base + '...HEAD',
       ARepoRoot, Output, ExitCode) then
    begin
      SL := TStringList.Create;
      try
        SL.Text := Output;
        for Line in SL do
          AddIfPas(Line);
      finally
        SL.Free;
      end;
    end
    else
    begin
      // Base gefunden, aber der Diff scheitert (Shallow-Clone ohne
      // gefetchte Base - der GitHub-Actions-Default!): das ist ein
      // FEHLER, keine leere Aenderungsmenge. Die Vorfassung lief hier
      // kommentarlos weiter, AInfo trug sogar den Erfolgstext - und im
      // CI (Working Tree sauber) hiess das: leere Liste, Exit 0, gruen
      // ohne Scan. Exakt das Loch, das G7-1 fuer --diff geschlossen
      // hat; fuer --branch blieb es offen (finales Review, R3).
      AInfo := Format('git diff %s...HEAD failed (exit %d)',
                      [Base, ExitCode]);
      FreeAndNil(Result);   // nil = Fehler, s. Interface-Vertrag
      Exit;
    end;
    AInfo := _('Git: branch vs ') + Base;
  end
  else
    AInfo := _('Git: no base branch - working tree only');

  // ---- 2) Working Tree - nur wenn Settings es zulassen ----
  var IncludeWT := True;
  if Assigned(ASettings) then
    IncludeWT := ASettings.IncludeWorkingTree;
  if not IncludeWT then Exit;

  if not RunCmd(GitExe, 'status --porcelain', ARepoRoot, Output, ExitCode) then
  begin
    // Gleiche Regel wie beim Branch-Diff: ein gescheiterter git-Aufruf
    // ist ein Fehler, kein leeres Ergebnis (R3).
    AInfo := Format('git status --porcelain failed (exit %d)', [ExitCode]);
    FreeAndNil(Result);
    Exit;
  end;
  begin
    SL := TStringList.Create;
    try
      SL.Text := Output;
      for Line in SL do
      begin
        if Length(Line) < 4 then Continue;
        Status := Copy(Line, 1, 2);
        Path   := Copy(Line, 4, MaxInt);

        // 'D' (deleted) skippen - File existiert nicht mehr
        if (Status[1] = 'D') or (Status[2] = 'D') then Continue;

        // Rename: 'R  old -> new' - nur Ziel-Pfad nehmen
        pArrow := Pos(' -> ', Path);
        if pArrow > 0 then
          Path := Copy(Path, pArrow + 4, MaxInt);

        // Quotes entfernen (Pfade mit Sonderzeichen)
        if (Length(Path) >= 2) and (Path[1] = '"') and
           (Path[Length(Path)] = '"') then
          Path := Copy(Path, 2, Length(Path) - 2);

        AddIfPas(Path);
      end;
    finally
      SL.Free;
    end;
  end;
end;

{ ---- SVN ---- }

class function TVcsChanges.GetSvnChanges(const ARepoRoot: string;
  ASettings: TRepoSettings; out AInfo: string;
  ADialect: TSourceDialect): TStringList;
// SVN hat kein Branch-Diff-Konzept wie Git (Branches sind Repository-Kopien).
// Wir liefern nur Working-Copy-Aenderungen via 'svn status'.
//
// Status-Output Format:
//   M       path/to/file.pas
//   A       path/to/added.pas
//   ?       unversioned/file.pas
//   D       deleted/file.pas      <- skippen
//   !       missing/file.pas      <- skippen
//
// Spalte 1 = file modification status; danach 6 weitere Spalten fuer
// Properties/Lock/usw. Pfad ab Spalte 8.
var
  Output     : string;
  ExitCode   : Cardinal;
  SL         : TStringList;
  Line, Path : string;
  StatChar   : Char;

  procedure AddIfPas(const ARelPath: string);
  // Wie in der Git-Variante: .pas direkt, .dfm via Umleitung auf die
  // gleichnamige .pas damit DFM-Detektoren bei reinen DFM-Aenderungen
  // angetriggert werden.
  var P, T, AsPas: string;
  begin
    T := Trim(ARelPath);
    if EndetAufUnitEndung(T, ADialect) then
    begin
      // svn liefert i.d.R. relative Pfade mit Backslash unter Windows
      if TPath.IsPathRooted(T) then
        P := T
      else
        P := IncludeTrailingPathDelimiter(ARepoRoot) + GitPathToNative(T);
    end
    else if EndetAufFormEndung(T, ADialect) then
    begin
      AsPas := TPath.ChangeExtension(T, '.pas');
      if TPath.IsPathRooted(AsPas) then
        P := AsPas
      else
        P := IncludeTrailingPathDelimiter(ARepoRoot) + GitPathToNative(AsPas);
      // Lazarus A4: .lfm neben .pp - s. git-Zweig.
      if (ADialect = dlFpc) and (not FileExists(P)) then
      begin
        AsPas := TPath.ChangeExtension(T, '.pp');
        if TPath.IsPathRooted(AsPas) then
          P := AsPas
        else
          P := IncludeTrailingPathDelimiter(ARepoRoot) + GitPathToNative(AsPas);
      end;
    end
    else
      Exit;
    if FileExists(P) then
      Result.Add(P);
  end;

begin
  AInfo  := 'SVN: Working Copy';
  Result := TStringList.Create;
  Result.Duplicates    := dupIgnore;
  Result.Sorted        := True;
  Result.CaseSensitive := False;

  // ---- Settings-Override fuer svn-Pfad ----
  var SvnExe := 'svn';
  if Assigned(ASettings) and (ASettings.SvnExePath <> '') and
     FileExists(ASettings.SvnExePath) then
    SvnExe := ASettings.SvnExePath;

  // ---- Sanity-Check: ist svn aufrufbar? ----
  // TortoiseSVN braucht die Option "command line client tools" beim Install.
  if not RunCmd(SvnExe, '--version --quiet', ARepoRoot, Output, ExitCode) then
  begin
    {$IFDEF MSWINDOWS}
    AInfo := _('svn not found. Install TortoiseSVN WITH the option ' +
               '"command line client tools" or set the path to svn.exe in analyser.ini.');
    {$ELSE}
    AInfo := _('svn not found in PATH. Install Subversion (e.g. "apt install subversion") ' +
               'or set the path to svn in analyser.ini.');
    {$ENDIF}
    FreeAndNil(Result);   // nil = Fehler, s. Interface-Vertrag
    Exit;
  end;

  if not RunCmd(SvnExe, 'status', ARepoRoot, Output, ExitCode) then
  begin
    AInfo := Format(_('SVN call failed (exit code = %d)'), [ExitCode]);
    FreeAndNil(Result);   // nil = Fehler, s. Interface-Vertrag
    Exit;
  end;

  SL := TStringList.Create;
  try
    SL.Text := Output;
    for Line in SL do
    begin
      if Length(Line) < 8 then Continue;
      StatChar := Line[1];

      // 'D' (deleted), '!' (missing), 'I' (ignored), 'C' (conflict) skippen
      if CharInSet(StatChar, ['D', '!', 'I', 'C', ' ']) then
      begin
        // 'C' (Conflict) auch raus weil Datei evtl. nicht parsbar.
        // ' ' = unmodified - fuer Property-Aenderungen aber nicht inhaltlich.
        Continue;
      end;

      // Akzeptieren: M (modified), A (added), R (replaced), ? (unversioned),
      // X (external), ~ (versioned/obstructed)
      if not CharInSet(StatChar, ['M', 'A', 'R', '?']) then Continue;

      Path := Copy(Line, 8, MaxInt);
      AddIfPas(Path);
    end;
  finally
    SL.Free;
  end;
end;

{ ---- Public API ---- }

class function TVcsChanges.GetChangedPasFiles(const ARepoRoot: string;
  AKind: TVcsKind; out AInfo: string;
  ASettings: TRepoSettings; ADialect: TSourceDialect): TStringList;
begin
  case AKind of
    vkGit : Result := GetGitChanges(ARepoRoot, ASettings, AInfo, ADialect);
    vkSvn : Result := GetSvnChanges(ARepoRoot, ASettings, AInfo, ADialect);
  else
    // vkNone explizit uebergeben: kein Repo ist hier ein FEHLER des
    // Aufrufs, keine leere Aenderungsmenge.
    Result := nil;
    AInfo  := 'Kein VCS erkannt';
  end;
end;

class function TVcsChanges.GetChangedPasFilesAuto(const APath: string;
  out AInfo: string;
  ASettings: TRepoSettings; ADialect: TSourceDialect): TStringList;
var
  Root : string;
  Kind : TVcsKind;
begin
  Root := DetectRepo(APath, Kind);
  if Kind = vkNone then
  begin
    // nil = Fehler: wer --branch auf einem Nicht-Repo faehrt, soll das
    // erfahren - nicht ein leeres "nichts geaendert" mit Exit 0.
    Result := nil;
    AInfo  := 'Kein Git-/SVN-Repository in oder oberhalb von "' + APath + '"';
    Exit;
  end;
  Result := GetChangedPasFiles(Root, Kind, AInfo, ASettings, ADialect);
end;

class function TVcsChanges.GetChangedPasFilesDiff(const APath, ARange: string;
  out AInfo: string;
  ASettings: TRepoSettings; ADialect: TSourceDialect): TStringList;
// Strategie:
//   1. APath -> git-Repo-Root finden (DetectRepo, vkGit erwartet)
//   2. git diff --name-only --diff-filter=ACMR <ARange>
//   3. Resultate analog GetGitChanges in .pas-Pfade umsetzen
//      (.dfm -> zugehoerige .pas, wie der Branch-Mode auch).
//
// Akzeptiert Range-Formate die git diff selber versteht:
//   - sha1..sha2
//   - branch1..branch2
//   - sha1...sha2 (common-ancestor-Diff, fuer PR-Vergleiche)
//   - HEAD~5..HEAD
//
// AInfo: Status-Text fuer UI/CLI ("Git diff <range>", "git not found", ...).
var
  Output    : string;
  ExitCode  : Cardinal;
  SL        : TStringList;
  Line, Path, AsPas : string;
  GitExe    : string;
  Root      : string;
  Kind      : TVcsKind;
begin
  Result := TStringList.Create;
  Result.Duplicates := dupIgnore;
  Result.Sorted := True;
  Result.CaseSensitive := False;

  Root := DetectRepo(APath, Kind);
  if (Root = '') or (Kind <> vkGit) then
  begin
    // Der haeufigste --diff-Fehlerfall ist KEIN fehlendes git, sondern
    // ein Pfad ausserhalb eines Git-Repos - die alte Meldung schickte
    // den Anwender git installieren (finales Review, R9; beim
    // CLI-Nachtest 2026-08-25 aufgefallen, weil der Fix im ersten
    // Anlauf einem Skript-Abbruch zum Opfer fiel und trotzdem als
    // erledigt verbucht war). Gleicher unlokalisierter Stil wie die
    // Schwester-Meldung in GetChangedPasFilesAuto.
    AInfo := 'Kein Git-Repository in oder oberhalb von "' + APath + '"';
    FreeAndNil(Result);   // nil = Fehler, s. Interface-Vertrag
    Exit;
  end;

  GitExe := 'git';
  if Assigned(ASettings) and (ASettings.GitExePath <> '') and
     FileExists(ASettings.GitExePath) then
    GitExe := ASettings.GitExePath;

  // Sanity: git aufrufbar?
  if not RunCmd(GitExe, '--version', Root, Output, ExitCode) then
  begin
    {$IFDEF MSWINDOWS}
    AInfo := _('git not found. Install Git for Windows (git-scm.com) ' +
               'or set the path to git.exe in analyser.ini.');
    {$ELSE}
    AInfo := _('git not found in PATH. Install git (e.g. "apt install git") ' +
               'or set the path to git in analyser.ini.');
    {$ENDIF}
    FreeAndNil(Result);   // nil = Fehler, s. Interface-Vertrag
    Exit;
  end;

  // Diff fuer die Range. ACMR = Added/Copied/Modified/Renamed (Deletes
  // sind irrelevant - die Files existieren nicht mehr, kann der Analyser
  // sowieso nicht scannen).
  if not RunCmd(GitExe,
       'diff --name-only --diff-filter=ACMR ' + ARange,
       Root, Output, ExitCode) then
  begin
    AInfo := Format('git diff --name-only %s failed (exit %d)',
                    [ARange, ExitCode]);
    FreeAndNil(Result);   // nil = Fehler - Range nicht aufloesbar
    Exit;
  end;

  SL := TStringList.Create;
  try
    SL.Text := Output;
    for Line in SL do
    begin
      var T := Trim(Line);
      if T = '' then Continue;
      if EndetAufUnitEndung(T, ADialect) then
      begin
        Path := IncludeTrailingPathDelimiter(Root) + GitPathToNative(T);
        if FileExists(Path) then Result.Add(Path);
      end
      else if EndetAufFormEndung(T, ADialect) then
      begin
        AsPas := TPath.ChangeExtension(T, '.pas');
        Path := IncludeTrailingPathDelimiter(Root) + GitPathToNative(AsPas);
        // Lazarus A4: .lfm neben .pp - s. git-Zweig.
        if (ADialect = dlFpc) and (not FileExists(Path)) then
        begin
          AsPas := TPath.ChangeExtension(T, '.pp');
          Path := IncludeTrailingPathDelimiter(Root) + GitPathToNative(AsPas);
        end;
        if FileExists(Path) then Result.Add(Path);
      end;
    end;
  finally
    SL.Free;
  end;

  AInfo := Format(_('Git diff %s: %d file(s) to analyse'),
                  [ARange, Result.Count]);
end;

end.
