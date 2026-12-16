unit uTestCompilerMessageParse;

// Zerleger fuer Compiler-Meldungen (uCompilerMessageParse), Editorhilfen
// Stufe 1. Testdaten in zwei Klassen:
//   GEMESSEN    - woertlich aus den Spike-Rohdateien %TEMP%\sca-dccmsg-d12-*.txt
//                 und -d13-*.txt (D12/D13 deutsch, Win32/Win64, 2026-12-16).
//                 Der eingerueckte dcc-Befehlszeilenblock ist gekuerzt, die
//                 uebrigen Zeilen sind unveraendert. Umlaute stehen als
//                 #$00xx-Konstanten (Datei bleibt ASCII), der Ablagetext war
//                 UTF-8.
//   KONSTRUIERT - EN-IDE, fremde Sprache, dcc-Kommandozeile, msbuild,
//                 Kindzeilen, dccaarm64. Dafuer gibt es (noch) keine echten
//                 Mitschnitte; jeder solche Test sagt es im Namen oder in
//                 der Kommentarzeile darueber.
// Die *make-nochange*-Datei von D13 Win32 ist durch das '[Claude]'-Echo der
// Bruecke verunreinigt - sie dient nur als Muell-Probe, nicht als Make-Beleg.

interface

uses
  DUnitX.TestFramework;

type
  // GEMESSEN (Spike-Rohdateien) plus Hilfsfunktionen.
  [TestFixture]
  TTestCompilerMessageParse = class
  public
    // ---- GEMESSEN: D13 Win32 Build ----
    [Test] procedure D13Win32Build_Finds15Messages_9W_6H;
    [Test] procedure D13Win32Build_FrameSaysBuild;
    [Test] procedure D13Win32Build_CommandBlockGivesNoChildren;
    [Test] procedure W1010_AllFields;
    [Test] procedure W1000_DeprecationTextIsSecondArg;
    [Test] procedure W1050_D13_EnglishTextInGermanIde;
    [Test] procedure W1050_D12_GermanTextWithUmlauts;
    [Test] procedure W1035_UmlautsInTextAndArg;
    [Test] procedure H2219_ReportedOrderKept;
    // ---- GEMESSEN: andere Laeufe ----
    [Test] procedure D12Win64Build_ToolDcc64_HeaderOnly;
    [Test] procedure D13Win64MakeSubChanged_MakeWithThreeMessages;
    [Test] procedure D12Win32MakeSubChanged_MakeFromHeaderOnly;
    [Test] procedure D13Win64MakeNoChange_FrameOnly;
    [Test] procedure D13BridgeEcho_IsNoMessageAndNoFrame;
    // ---- Text und Hilfsfunktionen ----
    [Test] procedure LfOnlyAndBom_SameAsCrlf;
    [Test] procedure QuotedArgs_GermanTypographic;
    [Test] procedure QuotedArgs_ApostropheInsideWordOpensNothing;
    [Test] procedure QuotedArgs_UnclosedGivesNothing;
    [Test] procedure TryParseCompilerMessage_SingleLine;
  end;

  // KONSTRUIERT: keine echten Mitschnitte vorhanden (s. Kopf).
  [TestFixture]
  TTestCompilerMessageParseConstructed = class
  public
    // ---- KONSTRUIERT: Werkzeug, Art, Rahmen ----
    [Test] procedure Constructed_Dccaarm64_ToolFromPrefix;
    [Test] procedure Constructed_KindFromLetterNotFromWord;
    [Test] procedure Constructed_FatalWithoutPosition_IdeForm;
    [Test] procedure Constructed_FlagMinusM_BeatsBuildHeader;
    [Test] procedure Constructed_FlagMinusB_WithoutHeader_IsBuild;
    [Test] procedure Constructed_NoFrame_RunUnknown;
    [Test] procedure JunkLines_Skipped;
    // ---- KONSTRUIERT: Sprachen ----
    [Test] procedure Constructed_EnglishIde_Build;
    [Test] procedure Constructed_EnglishIde_CompilingIsMake;
    [Test] procedure Constructed_UnknownLanguage_NoArgs;
    // ---- KONSTRUIERT: dcc-Kommandozeile und msbuild (E6) ----
    [Test] procedure Constructed_DccCli_Warning;
    [Test] procedure Constructed_DccCli_RelativePathAndColumn;
    [Test] procedure Constructed_DccCli_FatalWithoutPosition;
    [Test] procedure Constructed_MsBuild_StripsProjectSuffix;
    [Test] procedure Constructed_MsBuild_ColumnAndError;
    [Test] procedure Constructed_MsBuild_SummaryRepeatCountsOnce;
    [Test] procedure Constructed_MsBuild_CommandEchoGivesMake;
    // ---- KONSTRUIERT: Kindzeilen (Format ungemessen, Konzept O3) ----
    [Test] procedure Constructed_ChildLines_AttachToPreviousMessage;
    [Test] procedure Constructed_ChildLines_NotAfterFrameLine;
  end;

// Gemessene Texte, auch fuer uTestCompilerMessageStore.
function DccSpikeBuildText(const ATool, AW1050: string): string;
function DccSpikeMakeSubText(const ATool: string): string;
function DccMainLines(const ATool, AW1050: string): string;
function DccSubLines(const ATool: string): string;

const
  AE = #$00E4;
  OE = #$00F6;
  UE = #$00FC;
  CRLF = #13#10;
  W1050_D13 = 'WideChar reduced to byte char in set expressions.  Consider ' +
    'using ''CharInSet'' function in ''SysUtils'' unit.';
  W1050_D12 = 'WideChar in Set-Ausdr' + UE + 'cken auf ByteChar verk' + UE +
    'rzt.  Ziehen Sie die Verwendung der Funktion ''CharInSet'' aus der Unit ' +
    '''SysUtils'' in Betracht.';
  W1035_DE = 'R' + UE + 'ckgabewert der Funktion ''MaybeResult'' k' + OE +
    'nnte undefiniert sein';
  W1036_DE = 'Variable ''I'' ist m' + OE + 'glicherweise nicht initialisiert worden';
  L_DEPS = 'Abh' + AE + 'ngigkeiten des Projekts werden ' + UE + 'berpr' + UE + 'ft...';
  L_TAIL = 'Erfolg' + CRLF + 'Verstrichene Zeit: 00:00:00.7';

implementation

uses
  System.SysUtils,
  uCompilerMessageParse;

const
  L_BRCC = 'brcc32 Befehlszeile f' + UE + 'r "DccMsgFixture.vrc"' + CRLF +
    '  c:\program files (x86)\embarcadero\studio\37.0\bin64\cgrc.exe -c65001 ' +
    '-= resinator.exe DccMsgFixture.vrc -foDccMsgFixture.res ' + CRLF;
  // Erste, zweite und letzte Zeile des Blocks woertlich (D13 Win32 Build).
  L_DCC_BLOCK_B = 'dcc32 Befehlszeile f' + UE + 'r "DccMsgFixture.dpr"' + CRLF +
    '  c:\program files (x86)\embarcadero\studio\37.0\bin\dcc32.exe -$O- -$W+ ' +
    '--no-config -B -Q -TX.exe -AGenerics.Collections=System.Generics.Collections;' + CRLF +
    '  Generics.Defaults=System.Generics.Defaults;WinTypes=Winapi.Windows;' +
    'WinProcs=Winapi.Windows;DbiTypes=BDE;DbiProcs=BDE;DbiErrs=BDE -DDEBUG;;' + CRLF +
    '  -NHC:\Users\Public\Documents\Embarcadero\Studio\37.0\hpp\Win32 ' +
    '-NO.\Win32\Debug  DccMsgFixture.dpr   ' + CRLF;
  // Wie oben, D13 Win64 Make (dcc64, -M).
  L_DCC64_BLOCK_M = 'dcc64 Befehlszeile f' + UE + 'r "DccMsgFixture.dpr"' + CRLF +
    '  c:\program files (x86)\embarcadero\studio\37.0\bin\dcc64.exe -$O- -$W+ ' +
    '--no-config -M -Q -TX.exe -AGenerics.Collections=System.Generics.Collections;' + CRLF +
    '  DccMsgFixture.dpr   ' + CRLF;

function Bracket(const ATool, AWord: string): string;
begin
  Result := '[' + ATool + ' ' + AWord + '] ';
end;

function DccMainLines(const ATool, AW1050: string): string;
var
  W, H: string;
begin
  W := Bracket(ATool, 'Warnung');
  H := Bracket(ATool, 'Hinweis');
  Result :=
    W + 'uDccMain.pas(16): W1010 Methode ''Paint'' verbirgt virtuelle Methode vom Basistyp ''TDccBase''' + CRLF +
    H + 'uDccMain.pas(79): H2443 Inline-Funktion ''MessageDlg'' wurde nicht expandiert, weil Unit ''System.UITypes'' in der USES-Liste nicht angegeben ist' + CRLF +
    H + 'uDccMain.pas(84): H2164 Variable ''Unused'' wurde deklariert, aber in ''UnusedVar'' nicht verwendet' + CRLF +
    H + 'uDccMain.pas(93): H2077 Auf ''X'' zugewiesener Wert wird niemals benutzt' + CRLF +
    W + 'uDccMain.pas(100): W1000 Symbol ''OldRoutine'' ist veraltet: ''use NewRoutine''' + CRLF +
    W + 'uDccMain.pas(108): W1050 ' + AW1050 + CRLF +
    W + 'uDccMain.pas(118): W1057 Implizite String-Umwandlung von ''AnsiString'' zu ''string''' + CRLF +
    W + 'uDccMain.pas(119): W1058 Implizite String-Umwandlung mit potenziellem Datenverlust von ''string'' zu ''AnsiString''' + CRLF +
    W + 'uDccMain.pas(127): W1020 Instanz von ''TDccBase'' mit der abstrakten Methode ''TDccBase.Draw'' wird angelegt' + CRLF +
    W + 'uDccMain.pas(149): W1020 Instanz von ''TDccDerived'' mit der abstrakten Methode ''TDccBase.Draw'' wird angelegt' + CRLF +
    H + 'uDccMain.pas(21): H2219 Das private-Symbol ''NeverCalledIntf'' wurde deklariert, aber nie verwendet' + CRLF +
    H + 'uDccMain.pas(39): H2219 Das private-Symbol ''NeverCalledImpl'' wurde deklariert, aber nie verwendet' + CRLF;
end;

function DccSubLines(const ATool: string): string;
begin
  Result :=
    Bracket(ATool, 'Warnung') + 'uDccSub.pas(16): W1035 ' + W1035_DE + CRLF +
    Bracket(ATool, 'Warnung') + 'uDccSub.pas(24): W1036 ' + W1036_DE + CRLF +
    Bracket(ATool, 'Hinweis') + 'uDccSub.pas(29): H2164 Variable ''Dummy'' wurde deklariert, aber in ''UnusedSub'' nicht verwendet' + CRLF;
end;

// D12 Build: Rahmen ohne Befehlszeilen (D12 zeigt sie nicht).
function DccSpikeBuildText(const ATool, AW1050: string): string;
begin
  Result := L_DEPS + CRLF + 'Erzeugen von DccMsgFixture.dproj (Debug, Win32)' + CRLF +
    DccMainLines(ATool, AW1050) + DccSubLines(ATool) + L_TAIL;
end;

// D12 Make nach Aenderung nur in Sub\uDccSub.pas.
function DccSpikeMakeSubText(const ATool: string): string;
begin
  Result := L_DEPS + CRLF + 'Compilieren von DccMsgFixture.dproj (Debug, Win32)' + CRLF +
    DccSubLines(ATool) + L_TAIL;
end;

function D13Win32BuildText: string;
begin
  Result := L_DEPS + CRLF + 'Erzeugen von DccMsgFixture.dproj (Debug, Win32)' + CRLF +
    L_BRCC + L_DCC_BLOCK_B + DccMainLines('dcc32', W1050_D13) +
    DccSubLines('dcc32') + L_TAIL;
end;

function JoinArgs(const M: TCompilerMessage): string;
begin
  Result := string.Join('|', M.Args);
end;

function CountKind(const O: TCompilerOutput; AKind: TCompilerMessageKind): Integer;
var
  M: TCompilerMessage;
begin
  Result := 0;
  for M in O.Messages do
    if M.Kind = AKind then
      Inc(Result);
end;

function ParseOne(const ALine: string): TCompilerMessage;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(ALine);
  Assert.AreEqual<Integer>(1, Length(O.Messages), 'genau eine Meldung: ' + ALine);
  Result := O.Messages[0];
end;

{ ---- GEMESSEN: D13 Win32 Build ---- }

procedure TTestCompilerMessageParse.D13Win32Build_Finds15Messages_9W_6H;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(D13Win32BuildText);
  Assert.AreEqual<Integer>(15, Length(O.Messages), 'alle 15 Meldungen');
  Assert.AreEqual<Integer>(9, CountKind(O, cmkWarning), 'W');
  Assert.AreEqual<Integer>(6, CountKind(O, cmkHint), 'H');
  Assert.IsFalse(O.HasErrors, 'keine E/F');
end;

procedure TTestCompilerMessageParse.D13Win32Build_FrameSaysBuild;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(D13Win32BuildText);
  Assert.IsTrue(O.HasFrame, 'Rahmen erkannt');
  Assert.AreEqual<TCompilerRunKind>(crkBuild, O.RunKind, 'Erzeugen + -B');
  Assert.IsTrue(O.IsCompleteBuild, 'fehlerfreier Build ist vollstaendig');
end;

procedure TTestCompilerMessageParse.D13Win32Build_CommandBlockGivesNoChildren;
var
  O: TCompilerOutput;
  M: TCompilerMessage;
begin
  O := ParseCompilerOutput(D13Win32BuildText);
  for M in O.Messages do
  begin
    Assert.AreEqual<Integer>(0, Length(M.Children), 'keine Kindzeilen: ' + M.Number);
    Assert.AreEqual('dcc32', M.Tool, 'Werkzeug');
  end;
end;

procedure TTestCompilerMessageParse.W1010_AllFields;
var
  M: TCompilerMessage;
begin
  M := ParseCompilerOutput(D13Win32BuildText).Messages[0];
  Assert.AreEqual('dcc32', M.Tool);
  Assert.AreEqual('uDccMain.pas', M.FileName);
  Assert.AreEqual('', M.Path, 'IDE nennt keinen Pfad');
  Assert.AreEqual<Integer>(16, M.Line);
  Assert.AreEqual<Integer>(0, M.Col, 'IDE nennt keine Spalte');
  Assert.AreEqual('W1010', M.Number);
  Assert.AreEqual<TCompilerMessageKind>(cmkWarning, M.Kind);
  Assert.AreEqual<TCompilerMessageLang>(cmlGerman, M.Lang);
  Assert.AreEqual('Methode ''Paint'' verbirgt virtuelle Methode vom Basistyp ''TDccBase''', M.Text);
  Assert.AreEqual('Paint|TDccBase', JoinArgs(M));
end;

procedure TTestCompilerMessageParse.W1000_DeprecationTextIsSecondArg;
var
  M: TCompilerMessage;
begin
  M := ParseCompilerOutput(D13Win32BuildText).Messages[4];
  Assert.AreEqual('W1000', M.Number);
  Assert.AreEqual<Integer>(100, M.Line);
  Assert.AreEqual('OldRoutine|use NewRoutine', JoinArgs(M));
end;

procedure TTestCompilerMessageParse.W1050_D13_EnglishTextInGermanIde;
var
  M: TCompilerMessage;
begin
  M := ParseCompilerOutput(D13Win32BuildText).Messages[5];
  Assert.AreEqual('W1050', M.Number);
  Assert.AreEqual(W1050_D13, M.Text, 'Text unveraendert, zwei Leerzeichen bleiben');
  Assert.AreEqual<TCompilerMessageLang>(cmlGerman, M.Lang, 'Sprache aus dem Wort, nicht aus dem Text');
  Assert.AreEqual('CharInSet|SysUtils', JoinArgs(M));
end;

procedure TTestCompilerMessageParse.W1050_D12_GermanTextWithUmlauts;
var
  M: TCompilerMessage;
begin
  M := ParseCompilerOutput(DccSpikeBuildText('dcc32', W1050_D12)).Messages[5];
  Assert.AreEqual(W1050_D12, M.Text);
  Assert.AreEqual('CharInSet|SysUtils', JoinArgs(M));
end;

procedure TTestCompilerMessageParse.W1035_UmlautsInTextAndArg;
var
  M: TCompilerMessage;
begin
  M := ParseCompilerOutput(D13Win32BuildText).Messages[12];
  Assert.AreEqual('uDccSub.pas', M.FileName);
  Assert.AreEqual('W1035', M.Number);
  Assert.AreEqual(W1035_DE, M.Text);
  Assert.AreEqual('MaybeResult', JoinArgs(M));
end;

procedure TTestCompilerMessageParse.H2219_ReportedOrderKept;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(D13Win32BuildText);
  Assert.AreEqual<Integer>(149, O.Messages[9].Line, 'W1020 vor den H2219');
  Assert.AreEqual<Integer>(21, O.Messages[10].Line);
  Assert.AreEqual<Integer>(39, O.Messages[11].Line);
  Assert.AreEqual('NeverCalledImpl', JoinArgs(O.Messages[11]));
end;

{ ---- GEMESSEN: andere Laeufe ---- }

procedure TTestCompilerMessageParse.D12Win64Build_ToolDcc64_HeaderOnly;
var
  O: TCompilerOutput;
  M: TCompilerMessage;
begin
  O := ParseCompilerOutput(DccSpikeBuildText('dcc64', W1050_D12));
  Assert.AreEqual<Integer>(15, Length(O.Messages));
  for M in O.Messages do
    Assert.AreEqual('dcc64', M.Tool);
  Assert.AreEqual<TCompilerRunKind>(crkBuild, O.RunKind, 'nur der Rahmen sagt Build');
end;

procedure TTestCompilerMessageParse.D13Win64MakeSubChanged_MakeWithThreeMessages;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(L_DEPS + CRLF +
    'Compilieren von DccMsgFixture.dproj (Debug, Win64)' + CRLF +
    L_DCC64_BLOCK_M + DccSubLines('dcc64') + 'Erfolg' + CRLF +
    'Verstrichene Zeit: 00:00:00.6');
  Assert.AreEqual<Integer>(3, Length(O.Messages));
  Assert.AreEqual<TCompilerRunKind>(crkMake, O.RunKind);
  Assert.IsFalse(O.IsCompleteBuild);
  Assert.AreEqual('W1035', O.Messages[0].Number);
  Assert.AreEqual('H2164', O.Messages[2].Number);
end;

procedure TTestCompilerMessageParse.D12Win32MakeSubChanged_MakeFromHeaderOnly;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(DccSpikeMakeSubText('dcc32'));
  Assert.AreEqual<Integer>(3, Length(O.Messages));
  Assert.AreEqual<TCompilerRunKind>(crkMake, O.RunKind);
  Assert.IsTrue(O.HasFrame);
end;

procedure TTestCompilerMessageParse.D13Win64MakeNoChange_FrameOnly;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(L_DEPS + CRLF +
    'Compilieren von DccMsgFixture.dproj (Debug, Win64)' + CRLF +
    L_BRCC + L_DCC64_BLOCK_M + 'Erfolg' + CRLF + 'Verstrichene Zeit: 00:00:00.6');
  Assert.AreEqual<Integer>(0, Length(O.Messages), 'nur Rahmen');
  Assert.IsTrue(O.HasFrame);
  Assert.AreEqual<TCompilerRunKind>(crkMake, O.RunKind);
end;

// Woertlich aus d13-win32-2make-nochange (2 Zeilen) und -3b (1 Zeile).
procedure TTestCompilerMessageParse.D13BridgeEcho_IsNoMessageAndNoFrame;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(
    'build DccMsgFixture.dproj | 0 error(s), 9 warning(s)' + CRLF +
    '[Claude] uDccMain.pas(16): warning W1010 Methode ''Paint'' verbirgt virtuelle Methode vom Basistyp ''TDccBase''' + CRLF +
    '[Claude] uDccSub.pas(16): warning W1035 ' + W1035_DE + CRLF +
    '[Claude] [Claude] [Claude] uDccSub.pas(29): hint H2164 Variable ''Dummy'' wurde deklariert, aber in ''UnusedSub'' nicht verwendet');
  Assert.AreEqual<Integer>(0, Length(O.Messages), 'Echo der Bruecke ist keine Meldung');
  Assert.IsFalse(O.HasFrame, 'kein Rahmen - Leser muss verwerfen');
  Assert.AreEqual<TCompilerRunKind>(crkUnknown, O.RunKind);
end;

{ ---- KONSTRUIERT: Werkzeug, Art, Rahmen ---- }

procedure TTestCompilerMessageParseConstructed.Constructed_Dccaarm64_ToolFromPrefix;
var
  M: TCompilerMessage;
begin
  M := ParseOne('[dccaarm64 Warnung] uDccSub.pas(24): W1036 ' + W1036_DE);
  Assert.AreEqual('dccaarm64', M.Tool);
  Assert.AreEqual<Integer>(24, M.Line);
  Assert.AreEqual('I', JoinArgs(M));
end;

procedure TTestCompilerMessageParseConstructed.Constructed_KindFromLetterNotFromWord;
begin
  Assert.AreEqual<TCompilerMessageKind>(cmkWarning,
    ParseOne('[dcc32 Hinweis] uX.pas(3): W1036 ' + W1036_DE).Kind, 'W trotz Hinweis');
  Assert.AreEqual<TCompilerMessageKind>(cmkError,
    ParseOne('[dcc32 Fehler] uX.pas(5): E2003 Undeklarierter Bezeichner: ''Foo''').Kind);
  Assert.AreEqual<TCompilerMessageKind>(cmkHint,
    ParseOne('[dcc32 Warnung] uX.pas(7): H2077 Auf ''X'' zugewiesener Wert wird niemals benutzt').Kind);
end;

procedure TTestCompilerMessageParseConstructed.Constructed_FatalWithoutPosition_IdeForm;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(
    '[dcc32 Schwerwiegender Fehler] F1026 Datei nicht gefunden: ''Foo.pas''');
  Assert.AreEqual<Integer>(1, Length(O.Messages));
  Assert.AreEqual<TCompilerMessageKind>(cmkFatal, O.Messages[0].Kind);
  Assert.AreEqual('', O.Messages[0].FileName);
  Assert.AreEqual<Integer>(0, O.Messages[0].Line);
  Assert.AreEqual('Foo.pas', JoinArgs(O.Messages[0]));
  Assert.IsTrue(O.HasErrors);
end;

procedure TTestCompilerMessageParseConstructed.Constructed_FlagMinusM_BeatsBuildHeader;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput('Erzeugen von P.dproj (Debug, Win32)' + CRLF +
    'dcc32 Befehlszeile f' + UE + 'r "P.dpr"' + CRLF +
    '  c:\x\dcc32.exe -$O- --no-config -M -Q P.dpr');
  Assert.AreEqual<TCompilerRunKind>(crkMake, O.RunKind, 'im Zweifel Make');
end;

procedure TTestCompilerMessageParseConstructed.Constructed_FlagMinusB_WithoutHeader_IsBuild;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput('dcc32 Befehlszeile f' + UE + 'r "P.dpr"' + CRLF +
    '  c:\x\dcc32.exe -$O- --no-config -B -Q P.dpr' + CRLF +
    '[dcc32 Warnung] uX.pas(1): W1036 ' + W1036_DE);
  Assert.AreEqual<TCompilerRunKind>(crkBuild, O.RunKind);
  Assert.AreEqual<Integer>(1, Length(O.Messages));
end;

procedure TTestCompilerMessageParseConstructed.Constructed_NoFrame_RunUnknown;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput('[dcc32 Warnung] uX.pas(1): W1036 ' + W1036_DE);
  Assert.AreEqual<TCompilerRunKind>(crkUnknown, O.RunKind);
  Assert.IsFalse(O.HasFrame);
  Assert.IsFalse(O.IsCompleteBuild);
end;

procedure TTestCompilerMessageParseConstructed.JunkLines_Skipped;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput('' + CRLF + '   ' + CRLF + 'Erfolg' + CRLF +
    'Fehlgeschlagen' + CRLF + 'Verstrichene Zeit: 00:00:00.7' + CRLF +
    'irgendwas (12): nichts' + CRLF +
    '[dcc32 Warnung] uX.pas(1): W10350 Nummer zu lang' + CRLF +
    '[dcc32] uX.pas(1): W1036 Klammer ohne Wort' + CRLF +
    '[Claude] uX.pas(1): W1036 Bruecke');
  Assert.AreEqual<Integer>(0, Length(O.Messages));
  Assert.AreEqual<TCompilerRunKind>(crkUnknown, O.RunKind);
end;

{ ---- KONSTRUIERT: Sprachen ---- }

procedure TTestCompilerMessageParseConstructed.Constructed_EnglishIde_Build;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput('Checking project dependencies...' + CRLF +
    'Building DccMsgFixture.dproj (Debug, Win32)' + CRLF +
    '[dcc32 Warning] uDccSub.pas(16): W1035 Return value of function ''MaybeResult'' might be undefined' + CRLF +
    '[dcc32 Hint] uDccSub.pas(29): H2164 Variable ''Dummy'' is declared but never used in ''UnusedSub''' + CRLF +
    'Success' + CRLF + 'Elapsed time: 00:00:00.7');
  Assert.AreEqual<Integer>(2, Length(O.Messages));
  Assert.IsTrue(O.HasFrame);
  Assert.AreEqual<TCompilerRunKind>(crkBuild, O.RunKind);
  Assert.AreEqual<TCompilerMessageLang>(cmlEnglish, O.Messages[0].Lang);
  Assert.AreEqual('MaybeResult', JoinArgs(O.Messages[0]));
  Assert.AreEqual('Dummy|UnusedSub', JoinArgs(O.Messages[1]));
end;

procedure TTestCompilerMessageParseConstructed.Constructed_EnglishIde_CompilingIsMake;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput('Checking project dependencies...' + CRLF +
    'Compiling DccMsgFixture.dproj (Debug, Win64)' + CRLF + 'Success');
  Assert.AreEqual<TCompilerRunKind>(crkMake, O.RunKind);
  Assert.IsTrue(O.HasFrame);
end;

procedure TTestCompilerMessageParseConstructed.Constructed_UnknownLanguage_NoArgs;
var
  M: TCompilerMessage;
begin
  M := ParseOne('[dcc32 Avertissement] uDccSub.pas(24): W1036 La variable ''I'' ' +
    'n''est peut-etre pas initialisee');
  Assert.AreEqual<TCompilerMessageLang>(cmlUnknown, M.Lang);
  Assert.AreEqual<Integer>(0, Length(M.Args), 'E5: keine Argumente');
  Assert.AreEqual('W1036', M.Number);
  Assert.AreEqual('uDccSub.pas', M.FileName);
  Assert.AreEqual<Integer>(24, M.Line);
  Assert.AreEqual('dcc32', M.Tool);
end;

{ ---- KONSTRUIERT: dcc-Kommandozeile und msbuild (E6) ---- }

procedure TTestCompilerMessageParseConstructed.Constructed_DccCli_Warning;
var
  M: TCompilerMessage;
begin
  M := ParseOne('uDccSub.pas(16) Warning: W1035 Return value of function ''MaybeResult'' might be undefined');
  Assert.AreEqual('', M.Tool);
  Assert.AreEqual('uDccSub.pas', M.FileName);
  Assert.AreEqual('', M.Path);
  Assert.AreEqual<Integer>(16, M.Line);
  Assert.AreEqual('W1035', M.Number);
  Assert.AreEqual<TCompilerMessageLang>(cmlEnglish, M.Lang);
  Assert.AreEqual('MaybeResult', JoinArgs(M));
end;

procedure TTestCompilerMessageParseConstructed.Constructed_DccCli_RelativePathAndColumn;
var
  M: TCompilerMessage;
begin
  M := ParseOne('Sub\uDccSub.pas(24,7) Warnung: W1036 ' + W1036_DE);
  Assert.AreEqual('Sub\uDccSub.pas', M.Path);
  Assert.AreEqual('uDccSub.pas', M.FileName);
  Assert.AreEqual<Integer>(24, M.Line);
  Assert.AreEqual<Integer>(7, M.Col);
  Assert.AreEqual<TCompilerMessageLang>(cmlGerman, M.Lang);
  Assert.AreEqual(W1036_DE, M.Text);
end;

procedure TTestCompilerMessageParseConstructed.Constructed_DccCli_FatalWithoutPosition;
var
  M: TCompilerMessage;
begin
  M := ParseOne('Fatal: F2613 Unit ''Foo'' not found.');
  Assert.AreEqual<TCompilerMessageKind>(cmkFatal, M.Kind);
  Assert.AreEqual('', M.FileName);
  Assert.AreEqual<Integer>(0, M.Line);
  Assert.AreEqual('Foo', JoinArgs(M));
end;

procedure TTestCompilerMessageParseConstructed.Constructed_MsBuild_StripsProjectSuffix;
var
  M: TCompilerMessage;
begin
  M := ParseOne('D:\p\Sub\uDccSub.pas(16): warning W1035: Return value of function ' +
    '''MaybeResult'' might be undefined [D:\p\DccMsgFixture.dproj]');
  Assert.AreEqual('D:\p\Sub\uDccSub.pas', M.Path);
  Assert.AreEqual('uDccSub.pas', M.FileName);
  Assert.AreEqual<Integer>(16, M.Line);
  Assert.AreEqual<Integer>(0, M.Col);
  Assert.AreEqual('Return value of function ''MaybeResult'' might be undefined', M.Text);
  Assert.AreEqual<TCompilerMessageLang>(cmlEnglish, M.Lang);
  Assert.AreEqual('MaybeResult', JoinArgs(M));
end;

procedure TTestCompilerMessageParseConstructed.Constructed_MsBuild_ColumnAndError;
var
  M: TCompilerMessage;
begin
  M := ParseOne('D:\p\uDccMain.pas(12,5): error E2003: Undeclared identifier: ''Foo'' ' +
    '[D:\p\DccMsgFixture.dproj]');
  Assert.AreEqual<Integer>(12, M.Line);
  Assert.AreEqual<Integer>(5, M.Col);
  Assert.AreEqual<TCompilerMessageKind>(cmkError, M.Kind);
  Assert.AreEqual('Undeclared identifier: ''Foo''', M.Text);
  Assert.AreEqual('Foo', JoinArgs(M));
end;

procedure TTestCompilerMessageParseConstructed.Constructed_MsBuild_SummaryRepeatCountsOnce;
const
  LINE = 'D:\p\Sub\uDccSub.pas(16): warning W1035: Return value of function ' +
    '''MaybeResult'' might be undefined [D:\p\DccMsgFixture.dproj]';
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput('Build started 16.12.2026 10:00:00.' + CRLF +
    '_PasCoreCompile:' + CRLF + '         ' + LINE + CRLF +
    'Build succeeded.' + CRLF +
    '"D:\p\DccMsgFixture.dproj" (Build target) (1) ->' + CRLF +
    '  ' + LINE + CRLF + '    1 Warning(s)' + CRLF + '    0 Error(s)');
  Assert.AreEqual<Integer>(1, Length(O.Messages), 'Zusammenfassung zaehlt nicht doppelt');
  Assert.AreEqual<Integer>(0, Length(O.Messages[0].Children), 'Zaehlzeilen sind keine Kinder');
end;

procedure TTestCompilerMessageParseConstructed.Constructed_MsBuild_CommandEchoGivesMake;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput('_PasCoreCompile:' + CRLF +
    '  c:\program files (x86)\embarcadero\studio\23.0\bin\dcc32.exe -$O- --no-config -M -Q DccMsgFixture.dpr' + CRLF +
    '  D:\p\uX.pas(3): hint H2077: Value assigned to ''X'' never used [D:\p\x.dproj]');
  Assert.AreEqual<TCompilerRunKind>(crkMake, O.RunKind);
  Assert.AreEqual<Integer>(1, Length(O.Messages));
  Assert.AreEqual<Integer>(0, Length(O.Messages[0].Children), 'Echo ist kein Kind');
end;

{ ---- KONSTRUIERT: Kindzeilen ---- }

procedure TTestCompilerMessageParseConstructed.Constructed_ChildLines_AttachToPreviousMessage;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(
    '[dcc32 Fehler] uDccMain.pas(40): E2037 Deklaration von ''Draw'' unterscheidet sich von vorheriger Deklaration' + CRLF +
    '  uDccMain.pas(12): Verwandte Deklaration von ''Draw''' + CRLF +
    '[dcc32 Fataler Fehler] F2063 Verwendete Unit ''uDccMain.pas'' kann nicht compiliert werden' + CRLF +
    'Fehlgeschlagen');
  Assert.AreEqual<Integer>(2, Length(O.Messages));
  Assert.AreEqual<Integer>(1, Length(O.Messages[0].Children));
  Assert.AreEqual('uDccMain.pas(12): Verwandte Deklaration von ''Draw''', O.Messages[0].Children[0]);
  Assert.AreEqual<Integer>(0, Length(O.Messages[1].Children));
  Assert.AreEqual<TCompilerMessageKind>(cmkFatal, O.Messages[1].Kind);
end;

procedure TTestCompilerMessageParseConstructed.Constructed_ChildLines_NotAfterFrameLine;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput('[dcc32 Warnung] uX.pas(1): W1036 ' + W1036_DE + CRLF +
    'Erfolg' + CRLF + '  eingerueckt nach dem Rahmen');
  Assert.AreEqual<Integer>(1, Length(O.Messages));
  Assert.AreEqual<Integer>(0, Length(O.Messages[0].Children));
end;

{ ---- Text und Hilfsfunktionen ---- }

procedure TTestCompilerMessageParse.LfOnlyAndBom_SameAsCrlf;
var
  O: TCompilerOutput;
begin
  O := ParseCompilerOutput(#$FEFF + StringReplace(DccSpikeMakeSubText('dcc32'),
    CRLF, #10, [rfReplaceAll]));
  Assert.AreEqual<Integer>(3, Length(O.Messages));
  Assert.IsTrue(O.HasFrame, 'Abhaengigkeiten-Zeile trotz BOM erkannt');
  Assert.AreEqual<TCompilerRunKind>(crkMake, O.RunKind);
  Assert.AreEqual(W1035_DE, O.Messages[0].Text, 'kein CR am Textende');
end;

procedure TTestCompilerMessageParse.QuotedArgs_GermanTypographic;
begin
  Assert.AreEqual('Foo|Bar|Baz', string.Join('|', ExtractQuotedArgs(
    'Typ ' + #$201E + 'Foo' + #$201C + ' und ' + #$201A + 'Bar' + #$2018 + ' und ''Baz''')));
end;

procedure TTestCompilerMessageParse.QuotedArgs_ApostropheInsideWordOpensNothing;
begin
  Assert.AreEqual('X', string.Join('|', ExtractQuotedArgs(
    'Value of ''X'' doesn''t matter')));
end;

procedure TTestCompilerMessageParse.QuotedArgs_UnclosedGivesNothing;
begin
  Assert.AreEqual<Integer>(0, Length(ExtractQuotedArgs('Symbol ''offen')));
end;

procedure TTestCompilerMessageParse.TryParseCompilerMessage_SingleLine;
var
  M: TCompilerMessage;
begin
  Assert.IsTrue(TryParseCompilerMessage('  [dcc64 Hinweis] uDccMain.pas(93): H2077 ' +
    'Auf ''X'' zugewiesener Wert wird niemals benutzt', M));
  Assert.AreEqual('dcc64', M.Tool);
  Assert.AreEqual<Integer>(93, M.Line);
  Assert.IsFalse(TryParseCompilerMessage(L_DEPS, M), 'Rahmen ist keine Meldung');
  Assert.AreEqual('', M.Number, 'bei False leer');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestCompilerMessageParse);
  TDUnitX.RegisterTestFixture(TTestCompilerMessageParseConstructed);

end.
