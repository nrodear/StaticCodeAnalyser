unit uTestCrashDiag;

// Tests fuer uCrashDiag. Der Punkt der Unit ist, dass eine abgefangene
// Zugriffsverletzung SPAETER noch auswertbar ist - also wird genau das
// geprueft: Exception-Klasse, NT-Statuscode und die modulRELATIVE Adresse.
//
// Der Hardware-Fall braucht keinen echten Absturz: EAccessViolation ist ein
// EExternal, und dessen ExceptionRecord laesst sich fuer den Test mit einem
// kuenstlichen Satz Werte belegen. Damit ist die Adressarithmetik pruefbar,
// ohne den Prozess zu beschaedigen.
//
// Ausnahme seit 2026-10-25: der Diagnose-Stapel (SCA_CRASH_STACK) wird mit
// EINER echten AV geprueft (Schreiben nach nil) - ob der Haken bei einer
// Hardware-Ausnahme greift, laesst sich mit einem kuenstlichen Satz nicht
// zeigen, die RTL erzeugt das Objekt dann selbst.
//
// NUR OHNE DEBUGGER (2026-10-25, Nico): eine Hardware-AV ist fuer den
// IDE-Debugger eine 'Native OS Exception' ($C0000005) und haelt den Lauf
// bei der ersten Gelegenheit an - unabhaengig von der Einstellung fuer
// Sprach-Ausnahmen und unabhaengig davon, dass der Test sie faengt. Fuer
// den, der TestProject unter dem Debugger laufen laesst, 'bricht' die Suite
// damit bei jedem Lauf. Unter einem Debugger (IsDebuggerPresent oder
// System.DebugHook) ueberspringt der Test den Schreibzugriff deshalb und
// endet mit Assert.Pass; den Hakenweg mit OS-Satz prueft stattdessen
// CrashStack_OsRecord_CapturesFaultAndCode IMMER - er reicht dem Haken den
// Satz einer AV so, wie die RTL es taete (RaisingException), nur ohne den
// Prozessor zu bemuehen. Ausser dem Debugger-Halt entgeht so nichts.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestCrashDiag = class
  public
    [Test] procedure Describe_Plain_NamesClassAndMessage;
    [Test] procedure Describe_Plain_HasNoAddressAtAll;
    [Test] procedure Describe_External_ReportsNtStatus;
    [Test] procedure Describe_External_ReportsModuleRelativeAddress;
    [Test] procedure Describe_AddressBelowBase_SaysSo;
    [Test] procedure Describe_AddressAboveImage_SaysSo;
    [Test] procedure Describe_Nil_DoesNotCrash;
    // Diagnose-Stapel (SCA_CRASH_STACK, 2026-10-25)
    [Test] procedure CrashStack_LogPath_OffValues_GiveEmpty;
    [Test] procedure CrashStack_LogPath_OnValues_GiveFileNextToExe;
    [Test] procedure CrashStack_LogPath_OtherValue_IsThePath;
    [Test] procedure CrashStack_FormatFrame_ModuleRelative;
    [Test] procedure CrashStack_FormatFrame_UnknownModule;
    [Test] procedure CrashStack_Raise_CapturesRaisingFrame;
    [Test] procedure CrashStack_AccessViolation_CapturesFaultAddress;
    [Test] procedure CrashStack_OsRecord_CapturesFaultAndCode;
    [Test] procedure CrashStack_ReraisedObject_KeepsOriginFrames;
    [Test] procedure CrashStack_Inactive_ReportIsNoOp;
    // Plattform-Kleinhelfer der Linux-CLI (2026-11-29): Windows-Seite.
    [Test] procedure DebugTrace_DoesNotRaise;
    [Test] procedure SourceAnsiEncoding_Windows_IsSystemDefault;
    [Test] procedure FilePathKey_Windows_IsLowerCase;
    [Test] procedure CurrentProcessId_IsOwnProcess;
    [Test] procedure Cp1252_AllBytes_MatchSystemTable;
    [Test] procedure Cp1252_AllBytes_RoundTrip;
    [Test] procedure Cp1252_UnmappableChar_GivesQuestionMark;
    [Test] procedure Cp1252_Clone_IsSameEncoding;
  end;

implementation

// noinspection-file StrictUtf8FileRead
// Testdaten werden absichtlich streng als UTF-8 gelesen (SCA220 akzeptiert).

uses
  Winapi.Windows,   // GetCurrentProcessId; vor SysUtils, damit SysUtils-Namen gewinnen
  System.SysUtils,
  System.IOUtils,
  uCrashDiag;

// uCrashDiag rechnet gegen das Modul, in dem es selbst liegt (sein
// HInstance). Mit Laufzeitpaketen (Debug, TestInsight) ist das die
// SCA.Engine-BPL, nicht die Test-Exe - die kuenstlichen Adressen muessen
// deshalb auf dieselbe Basis zeigen, sonst liegt Exe+Offset "darunter"
// (oder, je nach ASLR-Lage, Exe+$40000000 nicht "darueber").
function CrashDiagBase: UIntPtr;
begin
  Result := CrashDiagModuleBase;
end;

// Baut eine EAccessViolation mit kuenstlichem ExceptionRecord. Der Aufrufer
// besitzt die Instanz; ARec muss ihn ueberleben (daher Parameter, nicht
// lokale Variable dieser Funktion).
function MakeExternal(var ARec: TExceptionRecord; ACode: Cardinal;
  AAddr: Pointer): EAccessViolation;
begin
  FillChar(ARec, SizeOf(ARec), 0);
  ARec.ExceptionCode    := ACode;
  ARec.ExceptionAddress := AAddr;
  Result := EAccessViolation.Create('kuenstlich');
  {$WARN SYMBOL_PLATFORM OFF}
  Result.ExceptionRecord := @ARec;
  {$WARN SYMBOL_PLATFORM ON}
end;

procedure TTestCrashDiag.Describe_Plain_NamesClassAndMessage;
var S: string;
begin
  try
    raise EListError.Create('Testmeldung');
  except
    // Bewusst die konkrete Klasse statt Exception: ein pauschaler Fang
    // waere hier eine echte Ungenauigkeit (und SCA132 hat recht damit).
    on E: EListError do
      S := DescribeException(E);
  end;
  Assert.IsTrue(Pos('EListError', S) > 0,
                'Exception-Klasse fehlt im Text: ' + S);
  Assert.IsTrue(Pos('Testmeldung', S) > 0,
                'Originalmeldung fehlt im Text: ' + S);
end;

procedure TTestCrashDiag.Describe_Plain_HasNoAddressAtAll;
var S: string;
begin
  // Innerhalb eines except-Blocks liefert ExceptAddr eine Adresse, also
  // muss die modulRELATIVE Adresse mitkommen - sie ist der Wert, der
  // gegen eine Detailed-Map aufloesbar ist.
  //
  // Die zweite Zusicherung ist der eigentliche Vertrag seit I3: die
  // absolute Modulbasis darf NICHT mehr im Text stehen. Sie ist die
  // einzige laufabhaengige Zahl (ASLR), und dieser Text wird zum
  // SCA006-MELDETEXT - mit ihr darin war derselbe Fehler in zwei
  // Laeufen zwei verschiedene Funde (G-Abnahme 20.09.: drei
  // SCA006-Funde erschienen als Drop+Add-Paar, allein weil die Basis
  // von $370000 auf $960000 gewandert war).
  // Die Vorfassung dieses Tests forderte das GEGENTEIL - sie stammt
  // aus der Zeit, als der Text nur ins Log ging.
  try
    raise EListError.Create('egal');
  except
    on E: EListError do
      S := DescribeException(E);
  end;
  // O1 (2026-09-21): GEDREHT. I3 forderte hier die modulrelative
  // Adresse; die ist zwar je Build konstant, wandert aber mit JEDEM
  // Neubau - und dieser Text bildet die Identitaet eines SCA006-
  // Fundes. Bei einer GEWORFENEN Exception traegt sie ohnehin nichts
  // bei: sie zeigt auf die raise-Zeile, und die Meldung nennt die
  // Ursache schon. Die Gegenprobe steht in
  // Describe_External_ReportsModuleRelativeAddress - dort, bei einem
  // echten Absturz, MUSS die Adresse weiterhin erscheinen.
  Assert.IsTrue(Pos('modulrelativ', S) = 0,
                'eine geworfene Exception darf keine Adresse tragen - '
                + 'sie wandert bei jedem Bau und macht den Fund '
                + 'instabil: ' + S);
  Assert.IsTrue(Pos('Modulbasis', S) = 0,
                'die ASLR-abhaengige Modulbasis macht den Meldetext '
                + 'laufabhaengig und darf nicht mehr vorkommen: ' + S);
  Assert.IsTrue(Pos('EListError', S) > 0,
                'Klasse und Meldung muessen bleiben - nur die Adresse '
                + 'faellt weg: ' + S);
end;

procedure TTestCrashDiag.Describe_External_ReportsNtStatus;
var
  Rec : TExceptionRecord;
  E   : EAccessViolation;
  S   : string;
begin
  // $C00000FD = STATUS_STACK_OVERFLOW. Genau die Unterscheidung, wegen der
  // der Statuscode im Text steht: eine erschoepfte Stapelgroesse sieht in
  // der RTL-Meldung aus wie eine gewoehnliche Zugriffsverletzung.
  E := MakeExternal(Rec, $C00000FD, Pointer(CrashDiagBase + $10));
  try
    S := LowerCase(DescribeException(E));
  finally
    E.Free;
  end;
  Assert.IsTrue(Pos('$c00000fd', S) > 0, 'NT-Statuscode fehlt: ' + S);
end;

procedure TTestCrashDiag.Describe_External_ReportsModuleRelativeAddress;
var
  Rec : TExceptionRecord;
  E   : EAccessViolation;
  S   : string;
begin
  E := MakeExternal(Rec, $C0000005, Pointer(CrashDiagBase + $ABCDE));
  try
    S := LowerCase(DescribeException(E));
  finally
    E.Free;
  end;
  Assert.IsTrue(Pos('modulrelativ $abcde', S) > 0,
                'Modulrelative Adresse falsch oder fehlt: ' + S);
end;

procedure TTestCrashDiag.Describe_AddressBelowBase_SaysSo;
var
  Rec : TExceptionRecord;
  E   : EAccessViolation;
  S   : string;
begin
  // Unter der Modulbasis kann die Adresse nicht zu diesem Modul gehoeren -
  // der Text muss das sagen, statt eine sinnlose Differenz zu rechnen.
  E := MakeExternal(Rec, $C0000005, Pointer(UIntPtr($1000)));
  try
    S := DescribeException(E);
  finally
    E.Free;
  end;
  Assert.IsTrue(Pos('DARUNTER', S) > 0,
                'Adresse unter der Modulbasis nicht als solche erkannt: ' + S);
  Assert.IsTrue(Pos('modulrelativ', S) = 0,
                'Sinnlose Differenz statt Hinweis: ' + S);
end;

procedure TTestCrashDiag.Describe_AddressAboveImage_SaysSo;
var
  Rec : TExceptionRecord;
  E   : EAccessViolation;
  S   : string;
begin
  // OBERHALB von Basis+Bildgroesse (ntdll, BPLs, Heap) gehoert die
  // Adresse ebenso wenig zu diesem Modul. Die erste Fassung pruefte nur
  // die Untergrenze und gab hier eine 'modulrelative' Differenz aus -
  // exakt die Fehlattribution, die die Unit der RTL vorwirft.
  // $40000000 liegt weit ueber jeder realen Bildgroesse dieses Moduls.
  E := MakeExternal(Rec, $C0000005,
         Pointer(CrashDiagBase + $40000000));
  try
    S := DescribeException(E);
  finally
    E.Free;
  end;
  Assert.IsTrue(Pos('DARUEBER', S) > 0,
                'Adresse oberhalb des Bildes nicht als solche erkannt: ' + S);
  Assert.IsTrue(Pos('modulrelativ', S) = 0,
                'Sinnlose Differenz statt Hinweis: ' + S);
end;

procedure TTestCrashDiag.Describe_Nil_DoesNotCrash;
begin
  // Fehlerpfad-Code darf nie selbst der Fehler sein.
  Assert.IsTrue(DescribeException(nil) <> '',
                'nil-Exception liefert leeren Text');
end;

// ---------------------------------------------------------------------------
// Diagnose-Stapel. Die reinen Funktionen (Pfad, Rahmenzeile) direkt; der
// Erfassungsweg einmal mit raise, einmal mit dem OS-Satz einer AV ueber
// RaisingException und - ohne Debugger - einmal mit einer ECHTEN
// Zugriffsverletzung, genau dem Fall der AV-Jagd. Jedes Mal wird der
// Haken nur fuer die Dauer des Tests eingehaengt (finally), die Tests
// setzen SCA_CRASH_STACK nie - die Umgebung bleibt unberuehrt.
// ---------------------------------------------------------------------------

type
  // Exception.RaisingException ist protected. Ein Nachfahre in DIESER Unit
  // oeffnet den Zugriff per Cast; die Methode ist virtuell und laeuft auf
  // dem echten Objekt (EAccessViolation ueberschreibt sie nicht).
  TRaisingCracker = class(EAccessViolation);

var
  // Ziel der echten AV. Global statt Literal-nil, damit der Compiler den
  // Schreibzugriff nicht als sinnlos erkennt oder vorab bemaengelt.
  GNilTarget: PInteger = nil;

// Debugger am Prozess? IsDebuggerPresent sieht jeden (IDE, WinDbg),
// DebugHook setzt der IDE-Debugger zusaetzlich in der RTL - beides, damit
// kein Weg den Hardware-Halt ausloest.
function DebuggerPresent: Boolean;
begin
  // Zwei Zuweisungen: IsDebuggerPresent ist BOOL (LongBool), kein Boolean.
  Result := IsDebuggerPresent;
  if not Result then
    {$WARN SYMBOL_PLATFORM OFF}
    Result := DebugHook <> 0;
    {$WARN SYMBOL_PLATFORM DEFAULT}
end;

// Bewusst eigene, kleine Routinen: der Test prueft, dass eine erfasste
// Adresse in GENAU dieser Routine liegt. Ihre Groesse liegt weit unter
// RAISER_SPAN Byte.
const
  RAISER_SPAN = 512;

procedure RaiseListErrorHere;
begin
  raise EListError.Create('Diagnose-Stapel-Test');
end;

procedure WriteThroughNilHere;
begin
  GNilTarget^ := 42;
end;

function InRaiser(AAddr, ARaiser: Pointer): Boolean;
begin
  Result := (UIntPtr(AAddr) >= UIntPtr(ARaiser)) and
            (UIntPtr(AAddr) < UIntPtr(ARaiser) + RAISER_SPAN);
end;

function TempLog: string;
begin
  Result := TPath.Combine(TPath.GetTempPath,
              Format('sca_crashstack_test_%d.log', [GetCurrentProcessId]));
  if TFile.Exists(Result) then
    TFile.Delete(Result);
end;

procedure TTestCrashDiag.CrashStack_LogPath_OffValues_GiveEmpty;
const
  AUS: array[0..5] of string = ('', '   ', '0', 'off', 'FALSE', 'nein');
var
  V: string;
begin
  for V in AUS do
    Assert.AreEqual('', CrashStackLogPathFor(V, 'C:\x\sca.exe'),
                    'Wert "' + V + '" muss AUS bedeuten');
end;

procedure TTestCrashDiag.CrashStack_LogPath_OnValues_GiveFileNextToExe;
const
  AN: array[0..4] of string = ('1', 'on', 'TRUE', 'ja', ' 1 ');
var
  V: string;
begin
  for V in AN do
    Assert.AreEqual('C:\x\StaticCodeAnalyser.d12.crashstack.log',
                    CrashStackLogPathFor(V, 'C:\x\StaticCodeAnalyser.d12.exe'),
                    'Wert "' + V + '" muss die Datei neben der Exe nennen');
end;

procedure TTestCrashDiag.CrashStack_LogPath_OtherValue_IsThePath;
begin
  Assert.AreEqual('D:\stress\run7.crashstack.log',
                  CrashStackLogPathFor('D:\stress\run7.crashstack.log',
                                       'C:\x\sca.exe'));
end;

procedure TTestCrashDiag.CrashStack_FormatFrame_ModuleRelative;
var
  S: string;
begin
  // Genau die Form, die tools/map_resolve.py liest: 'Modul+$RVA'.
  S := FormatStackFrame('#03', $10ABCDE, 'StaticCodeAnalyser.d12.exe', $1000000);
  Assert.IsTrue(Pos('#03 $', S) > 0, 'Bezeichnung fehlt: ' + S);
  Assert.IsTrue(Pos('StaticCodeAnalyser.d12.exe+$ABCDE', S) > 0,
                'Modul+RVA fehlt oder falsch: ' + S);
  // Absolute Adresse in voller Zeigerbreite (ASLR-Basis steht im Kopf
  // der Datei - beides zusammen erlaubt die Gegenrechnung).
  Assert.IsTrue(Pos('$' + IntToHex(UInt64($10ABCDE), SizeOf(Pointer) * 2), S) > 0,
                'absolute Adresse fehlt oder nicht zeigerbreit: ' + S);
end;

procedure TTestCrashDiag.CrashStack_FormatFrame_UnknownModule;
var
  S: string;
begin
  S := FormatStackFrame('#00', $10, '', 0);
  Assert.IsTrue(Pos(' ?', S) > 0, 'ohne Modul muss "?" stehen: ' + S);
  Assert.IsTrue(Pos('+$', S) = 0, 'ohne Modul keine RVA: ' + S);
  // Adresse UNTER der Basis: sinnlose Differenz waere eine Fehlzuordnung.
  S := FormatStackFrame('#01', $10, 'x.dll', $1000);
  Assert.IsTrue(Pos('+$', S) = 0, 'Adresse unter der Basis ohne RVA: ' + S);
end;

procedure TTestCrashDiag.CrashStack_Raise_CapturesRaisingFrame;
var
  LogFile : string;
  Frames  : TArray<Pointer>;
  Hits    : Integer;
  P       : Pointer;
  Fault   : Pointer;
  Text    : string;
begin
  LogFile := TempLog;
  CrashStackInstall(LogFile);
  try
    Assert.IsTrue(CrashStackActive, 'Install hat nicht gewirkt');
    Hits := 0;
    Fault := nil;
    try
      RaiseListErrorHere;
    except
      on E: EListError do
      begin
        Frames := CrashStackFrames(E);
        Fault := CrashStackFault(E);
        for P in Frames do
          if InRaiser(P, @RaiseListErrorHere) then
            Inc(Hits);
        CrashStackReport('Detektor Test', 'unit1.pas', E);
      end;
    end;
    Assert.IsTrue(Length(Frames) > 0,
                  Format('kein Rahmen erfasst (Treffer in der raise-Routine: %d)',
                         [Hits]));
    // Beide Plattformen: die Ausloeseadresse eines raise ist die
    // Ruecksprungadresse hinter dem Aufruf von System._RaiseExcept - also
    // IN der raise-Routine.
    Assert.IsTrue(InRaiser(Fault, @RaiseListErrorHere),
                  'Ausloeseadresse liegt nicht in der raise-Routine');
    {$IFDEF CPUX64}
    // Nur Win64: der tabellengestuetzte Stapelgang sieht jeden Rahmen.
    // Win32 laeuft ueber die EBP-Kette; System._RaiseExcept (asm) legt
    // keinen Rahmen an, die Adresse IN der raise-Routine fehlt dort
    // daher bauartbedingt (der Aufrufer der Routine steht aber da).
    Assert.IsTrue(Hits > 0, 'die raise-Routine fehlt unter den Rahmen - der '
                  + 'Haken laeuft nicht auf dem Stapel des Ausloesers');
    {$ENDIF}
  finally
    CrashStackUninstall;
  end;
  Assert.IsFalse(CrashStackActive, 'Uninstall hat nicht gewirkt');
  Assert.IsTrue(TFile.Exists(LogFile), 'Diagnosedatei fehlt: ' + LogFile);
  Text := TFile.ReadAllText(LogFile, TEncoding.UTF8);
  TFile.Delete(LogFile);
  Assert.IsTrue(Pos('SCA_CRASH_STACK aktiv', Text) > 0, 'Kopf fehlt');
  Assert.IsTrue(Pos('Ort    : Detektor Test', Text) > 0, 'Ort fehlt');
  Assert.IsTrue(Pos('unit1.pas', Text) > 0, 'Datei fehlt');
  Assert.IsTrue(Pos('EListError', Text) > 0, 'Fehlertext fehlt');
  Assert.IsTrue(Pos('beim Ausloesen erfasst', Text) > 0,
                'Rahmen nicht aus dem Ausnahmeobjekt: ' + Text);
  Assert.IsTrue(Pos('+$', Text) > 0, 'keine Modul+RVA-Zeile: ' + Text);
end;

procedure TTestCrashDiag.CrashStack_AccessViolation_CapturesFaultAddress;
var
  LogFile : string;
  Fault   : Pointer;
  Count   : Integer;
begin
  // Der eigentliche Jagdfall: eine Hardware-Ausnahme. Hier erzeugt die
  // RTL das Objekt selbst (SysUtils.GetExceptionObject) - der Haken muss
  // auch dort greifen, und die Ausloeseadresse muss der fehlerhafte
  // Befehl IN der schreibenden Routine sein. Schreiben nach nil
  // beschaedigt nichts (Seite 0 ist nie gemappt).
  //
  // Unter einem Debugger NICHT: fuer ihn ist $C0000005 eine Native OS
  // Exception und haelt bei der ersten Gelegenheit an - der Test fing sie
  // zwar und bestand nach 'Weiter', aber jeder Lauf unter dem IDE-Debugger
  // stand an dieser Stelle (Nico, 2026-10-25). Der Hakenweg mit einem
  // OS-Satz ist in CrashStack_OsRecord_CapturesFaultAndCode ohne Debugger-
  // Halt geprueft; hier bleibt ohne Debugger (Umschalt+Strg+F9, CI) der
  // echte Prozessor-Fall.
  if DebuggerPresent then
    Assert.Pass('Hardware-AV unter Debugger uebersprungen (Native-OS-Halt); '
                + 'Hakenweg siehe CrashStack_OsRecord_CapturesFaultAndCode');
  LogFile := TempLog;
  Fault := nil;
  Count := 0;
  CrashStackInstall(LogFile);
  try
    try
      WriteThroughNilHere;
    except
      on E: EAccessViolation do
      begin
        Fault := CrashStackFault(E);
        Count := Length(CrashStackFrames(E));
      end;
    end;
  finally
    CrashStackUninstall;
    if TFile.Exists(LogFile) then
      TFile.Delete(LogFile);
  end;
  Assert.IsTrue(Count > 0, 'kein Rahmen bei einer echten AV erfasst');
  Assert.IsTrue(InRaiser(Fault, @WriteThroughNilHere),
                'Ausloeseadresse liegt nicht in der schreibenden Routine');
end;

procedure TTestCrashDiag.CrashStack_OsRecord_CapturesFaultAndCode;
var
  LogFile : string;
  Rec     : TExceptionRecord;
  E       : EAccessViolation;
  Addr    : Pointer;
  Fault   : Pointer;
  Count   : Integer;
  Text    : string;
begin
  // Der Hakenweg einer Hardware-Ausnahme OHNE Prozessor und Debugger-Halt:
  // SysUtils.GetExceptionObject setzt bei einer AV den OS-Satz als
  // ExceptionRecord und ruft RaisingException(Satz) - genau das tut dieser
  // Test von Hand. Der Haken muss Code und Fehleradresse AUS DEM SATZ
  // nehmen (nicht aus ExceptAddr) und den laufenden Stapel erfassen.
  LogFile := TempLog;
  Addr := Pointer(UIntPtr(@WriteThroughNilHere) + 4);
  CrashStackInstall(LogFile);
  try
    E := MakeExternal(Rec, $C0000005, Addr);
    try
      TRaisingCracker(E).RaisingException(@Rec);
      Fault := CrashStackFault(E);
      Count := Length(CrashStackFrames(E));
      CrashStackReport('Detektor Test', 'unit2.pas', E);
    finally
      E.Free;   // gibt den Block ueber den Aufraeum-Haken frei
    end;
  finally
    CrashStackUninstall;
  end;
  Assert.IsTrue(Count > 0, 'kein Rahmen aus dem OS-Satz erfasst');
  Assert.IsTrue(Fault = Addr,
                'Ausloeseadresse muss die ExceptionAddress des Satzes sein');
  Assert.IsTrue(TFile.Exists(LogFile), 'Diagnosedatei fehlt: ' + LogFile);
  Text := TFile.ReadAllText(LogFile, TEncoding.UTF8);
  TFile.Delete(LogFile);
  Assert.IsTrue(Pos('Code $C0000005', Text) > 0,
                'NT-Code des Satzes fehlt in der Ausloeser-Zeile: ' + Text);
  Assert.IsTrue(Pos('EAccessViolation', Text) > 0, 'Fehlertext fehlt: ' + Text);
  Assert.IsTrue(Pos('beim Ausloesen erfasst', Text) > 0,
                'Rahmen nicht aus dem Ausnahmeobjekt: ' + Text);
end;

procedure TTestCrashDiag.CrashStack_ReraisedObject_KeepsOriginFrames;
var
  LogFile : string;
  Saved   : Exception;
  First   : TArray<Pointer>;
  Second  : TArray<Pointer>;
  Fault1  : Pointer;
  Fault2  : Pointer;
  i       : Integer;
begin
  // Ein schon geworfenes Objekt erneut werfen (so reicht ein Thread seine
  // Ausnahme weiter): die RTL ruft RaisingException ZWEIMAL, und
  // SetStackInfo ueberschreibt ohne Freigabe. Der Haken muss den ersten
  // Block behalten - sonst leckt er, und der Stapel zeigte die Weitergabe
  // statt des Ursprungs. Pruefbar ohne Blick in den Heap: dieselben Rahmen
  // und dieselbe Ausloeseadresse vor und nach dem zweiten raise.
  LogFile := TempLog;
  Saved := nil;
  Fault1 := nil;
  CrashStackInstall(LogFile);
  try
    try
      RaiseListErrorHere;
    except
      on E: EListError do
      begin
        First := CrashStackFrames(E);
        Fault1 := CrashStackFault(E);
        Saved := Exception(AcquireExceptionObject);
      end;
    end;
    if Saved = nil then
      Assert.Fail('Vorbedingung: erstes raise nicht gefangen');
    try
      raise Saved;
    except
      on E: EListError do
      begin
        Second := CrashStackFrames(E);
        Fault2 := CrashStackFault(E);
      end;
    end;
  finally
    CrashStackUninstall;
    if TFile.Exists(LogFile) then
      TFile.Delete(LogFile);
  end;
  Assert.IsTrue(Length(First) > 0, 'kein Rahmen beim ersten raise');
  Assert.IsTrue(Fault2 = Fault1,
                'zweites raise hat die Ausloeseadresse des Ursprungs ersetzt');
  Assert.AreEqual<Integer>(Length(First), Length(Second),
                           'zweites raise hat den Stapel neu erfasst statt '
                           + 'den des Ursprungs zu behalten');
  for i := 0 to High(First) do
    Assert.IsTrue(First[i] = Second[i],
                  Format('Rahmen #%d weicht nach dem zweiten raise ab', [i]));
end;

procedure TTestCrashDiag.CrashStack_Inactive_ReportIsNoOp;
begin
  // Ausgeschaltet darf der Fangpunkt-Aufruf nichts tun und nie werfen -
  // er steht in JEDEM Detektor-Fehlerpfad jedes normalen Scans.
  Assert.IsFalse(CrashStackActive, 'Vorbedingung: Diagnose-Stapel aus');
  try
    raise EListError.Create('aus');
  except
    on E: EListError do
    begin
      Assert.IsTrue(Length(CrashStackFrames(E)) = 0,
                    'ohne Haken darf kein Block am Objekt haengen');
      CrashStackReport('Detektor Test', '', E);
    end;
  end;
end;

procedure TTestCrashDiag.DebugTrace_DoesNotRaise;
begin
  // Diagnosekanal statt OutputDebugString in jeder Unit - er steht in
  // Fehlerpfaden und darf dort nie selbst werfen.
  Assert.WillNotRaise(
    procedure
    begin
      DebugTrace('uTestCrashDiag: DebugTrace-Probe');
      DebugTrace('');
    end);
end;

procedure TTestCrashDiag.SourceAnsiEncoding_Windows_IsSystemDefault;
begin
  // Nico-Entscheid E5: Windows liest BOM-lose Nicht-UTF-8-Quellen
  // unveraendert mit der System-Codepage.
  Assert.AreEqual<TEncoding>(TEncoding.Default, SourceAnsiEncoding,
    'Windows: SourceAnsiEncoding muss TEncoding.Default sein');
end;

procedure TTestCrashDiag.FilePathKey_Windows_IsLowerCase;
begin
  // Nico-Entscheid E6: Windows-Schluessel bleiben LowerCase.
  Assert.AreEqual<string>('c:\a\b.pas', FilePathKey('C:\A\B.PAS'));
  Assert.AreEqual<string>(LowerCase('C:\Src\Unit1.pas'),
    FilePathKey('C:\Src\Unit1.pas'));
end;

procedure TTestCrashDiag.CurrentProcessId_IsOwnProcess;
begin
  Assert.AreEqual<Cardinal>(GetCurrentProcessId, CurrentProcessId);
end;

function AllBytes: TBytes;
var
  i : Integer;
begin
  SetLength(Result, 256);
  for i := 0 to 255 do
    Result[i] := Byte(i);
end;

procedure TTestCrashDiag.Cp1252_AllBytes_MatchSystemTable;
var
  Own, Sys : TEncoding;
  OwnStr   : string;
  SysStr   : string;
  i        : Integer;
begin
  // Die feste Tabelle (POSIX-Lesart) muss JEDES Byte so lesen wie die
  // Windows-Systemtabelle 1252 - sonst wichen die Funde unter Linux ab.
  Own := TScaCp1252Encoding.Create;
  Sys := TEncoding.GetEncoding(1252);
  try
    OwnStr := Own.GetString(AllBytes);
    SysStr := Sys.GetString(AllBytes);
    Assert.AreEqual<Integer>(256, Length(SysStr), 'Systemtabelle: ein Zeichen je Byte');
    Assert.AreEqual<Integer>(256, Length(OwnStr), 'eigene Tabelle: ein Zeichen je Byte');
    for i := 0 to 255 do
      Assert.AreEqual<Integer>(Ord(SysStr.Chars[i]), Ord(OwnStr.Chars[i]),
        Format('Byte $%.2x', [i]));
  finally
    Sys.Free;
    Own.Free;
  end;
end;

procedure TTestCrashDiag.Cp1252_AllBytes_RoundTrip;
var
  Own  : TEncoding;
  Back : TBytes;
  i    : Integer;
begin
  Own := TScaCp1252Encoding.Create;
  try
    Back := Own.GetBytes(Own.GetString(AllBytes));
    Assert.AreEqual<Integer>(256, Length(Back));
    for i := 0 to 255 do
      Assert.AreEqual<Integer>(i, Back[i], Format('Byte $%.2x', [i]));
  finally
    Own.Free;
  end;
end;

procedure TTestCrashDiag.Cp1252_UnmappableChar_GivesQuestionMark;
var
  Own  : TEncoding;
  Back : TBytes;
begin
  Own := TScaCp1252Encoding.Create;
  try
    // U+0100 (A mit Makron) hat in CP-1252 keinen Platz.
    Back := Own.GetBytes(Char($0100) + 'A');
    Assert.AreEqual<Integer>(2, Length(Back));
    Assert.AreEqual<Integer>(Ord('?'), Back[0]);
    Assert.AreEqual<Integer>(Ord('A'), Back[1]);
  finally
    Own.Free;
  end;
end;

procedure TTestCrashDiag.Cp1252_Clone_IsSameEncoding;
var
  Own, Dup  : TEncoding;
begin
  // TStrings.SetEncoding klont Nicht-Standard-Kodierungen - der Klon muss
  // dieselbe Tabelle sein, nicht nil und nicht die Basisklasse.
  Own := TScaCp1252Encoding.Create;
  try
    Dup := Own.Clone;
    try
      Assert.IsTrue(Dup is TScaCp1252Encoding, 'Klon hat die eigene Klasse');
      Assert.AreEqual<Cardinal>(1252, Dup.CodePage);
      Assert.IsTrue(Dup.IsSingleByte, 'Einzelbyte-Kodierung');
      Assert.AreEqual<Integer>(0, Length(Dup.GetPreamble), 'ohne BOM');
    finally
      Dup.Free;
    end;
  finally
    Own.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestCrashDiag);

end.
