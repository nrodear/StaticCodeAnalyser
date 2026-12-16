program SCA.CLI;

// Reine Konsolen-Exe der Kommandozeile (Konzept_DockerCLI_2026-11-28,
// Paket 1.1). Dieselbe Engine und derselbe Runner wie der CLI-Modus von
// StaticCodeAnalyser.d12.exe, aber OHNE VCL: kein Application-/Screen-
// Objekt, kein verstecktes Fenster, kein AttachConsole-Umweg. Windows legt
// die Konsole selbst an bzw. erbt sie vom Aufrufer, umgeleitete Streams
// (Pipe, '> log.txt') sind die geerbten Std-Handles.
//
// Vertrag wie StaticCodeAnalyser.d12.dpr im CLI-Modus:
//   * Exit-Code = TConsoleRunner.RunFromCmdLine (0/1/2/3/4/99),
//   * jede Ausnahme, die bis hierher durchkommt -> 99 + 'Fatal: ...'
//     auf stderr, der Exit-Code hat Vorrang vor der Meldung,
//   * SCA_CRASH_STACK wie dort (CrashStackInstallFromEnv),
//   * FailFast bei Heap-Korruption wie dort (FailFastInstallFromEnv, S1;
//     SCA_NO_FAILFAST=1 schaltet ihn ab).
// Unterschied: KEIN GUI-Modus. Ohne Argumente gilt, was der Runner fuer
// eine leere Argumentliste tut.
//
// Stack: Delphi ignoriert $MAXSTACKSIZE und <DCC_MaxStackSize> (am
// PE-Header gemessen, s. tools\patch-stack-size.ps1). Auch diese Exe
// braucht nach JEDEM Bau den Patch auf 32 MB; tools\package-release.ps1
// patcht und prueft sie zusammen mit StaticCodeAnalyser.d12.exe. Der
// Waechter im Runner (WarnBeiKleinemStack) liest ParamStr(0) und warnt
// also auch hier, wenn der Patch fehlt.
//
// Die uses-Liste ist bewusst klein: die transitive Huelle von
// uConsoleRunner + uCrashDiag ist VCL-frei (Recherche 2026-11-28: 255
// Units, nur RTL + xmlrtl). Wer hier eine Vcl.*- oder SharedUI-Unit
// einbindet, macht den Linux-Weg (Paket 1.2ff) wieder zu.
//
// DIAGNOSE-BAU MIT FASTMM4: wie in StaticCodeAnalyser.d12.dpr beschrieben
// (Define SCA_FULLDEBUG, nicht einchecken). FastMM4 MUSS die erste Unit sein.
{$APPTYPE CONSOLE}

uses
  {$IFDEF SCA_FULLDEBUG}
  FastMM4,
  {$ENDIF}
  System.SysUtils,
  uConsoleRunner in '..\StaticCodeAnalyserForm\sources\Console\uConsoleRunner.pas',
  uCrashDiag;

{$R *.res}

var
  // Puffer fuer Output: ohne ihn schreibt die RTL bei umgeleitetem stdout
  // je 128 Byte einen WriteFile-Aufruf (P13 in StaticCodeAnalyser.d12.dpr).
  // Auf einer echten Konsole flusht die RTL weiterhin je Write-Anweisung,
  // dort aendert der Puffer nichts. Programm-global, weil er bis zum
  // Schliessen von Output in der RTL-Finalisierung leben muss.
  GStdOutTextBuf : array[0..65535] of Byte;
  CliExitCode    : Integer;

begin
  CrashStackInstallFromEnv;
  // S1 (2026-12-16): Hardware-Ausnahme in der Speicherverwaltung oder eine
  // Ausnahme-Lawine beendet den Prozess sofort per RaiseFailFastException -
  // WER schreibt den Dump des ERSTEN Fehlers. Begruendung: uCrashDiag.
  FailFastInstallFromEnv;
  // Vor der ersten Ausgabe - danach waere gepufferter Text verloren.
  SetTextBuf(Output, GStdOutTextBuf, SizeOf(GStdOutTextBuf));
  try
    CliExitCode := TConsoleRunner.RunFromCmdLine;
  except
    on E: Exception do
    begin
      // Wie in StaticCodeAnalyser.d12.dpr: die Meldung ist nachrangig,
      // ein weggebrochener Ausgabekanal darf den 99er nicht mitreissen.
      CliExitCode := 99;
      CrashStackReport('CLI (Fatal)', '', E);
      try
        WriteLn(ErrOutput, 'Fatal: ', E.ClassName, ': ', E.Message);
      except
        // kein Kanal - der Exit-Code traegt die Information allein
      end;
    end;
  end;
  Halt(CliExitCode);
end.
