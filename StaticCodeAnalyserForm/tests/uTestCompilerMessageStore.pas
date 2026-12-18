unit uTestCompilerMessageStore;

// Speicher fuer Compiler-Meldungen (uCompilerMessageStore), Editorhilfen
// Stufe 1. Regeln aus dem Spike: ein fehlerfreier Build ersetzt alle Dateien,
// alles andere (Make, unbekannter Lauf, Build mit Fehler) nur die genannten.
// Die Texte stammen aus uTestCompilerMessageParse (gemessene D12-Zeilen);
// Abwandlungen davon sind als KONSTRUIERT markiert.

interface

uses
  DUnitX.TestFramework,
  uCompilerMessageStore;

type
  [TestFixture]
  TTestCompilerMessageStore = class
  strict private
    FStore : TCompilerMessageStore;
    FCalls : Integer;
    procedure ApplyText(const AText: string);
    function HashOf(const AFileName: string): string;
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;

    [Test] procedure Build_ReplacesAllFiles;
    [Test] procedure Make_ReplacesOnlyNamedFiles;
    [Test] procedure MakeWithoutMessages_KeepsEverything;
    [Test] procedure BuildWithError_ActsLikeMake;
    [Test] procedure UnknownRun_ActsLikeMake;
    [Test] procedure Hash_RememberedForNamedFilesOnly;
    [Test] procedure Hash_WithoutFunction_IsEmpty;
    [Test] procedure FileName_CaseInsensitive;
    [Test] procedure MessagesFor_FiltersByLine;
    [Test] procedure MessagesForFile_UnknownFile_Empty;
    [Test] procedure MessageWithoutFile_NotStored;
    [Test] procedure Clear_EmptiesStoreAndRunKind;
    [Test] procedure MessagesForFile_ReturnsCopy;
    // Gluehbirne "immer an" (2026-12-18): jede Aenderung zaehlt weiter,
    // Abfragen nicht.
    [Test] procedure Generation_CountsChangesOnly;
  end;

implementation

uses
  System.SysUtils,
  uCompilerMessageParse,
  uTestCompilerMessageParse;

const
  // KONSTRUIERT: Make, der in uDccSub nur noch W1036 meldet.
  MAKE_SUB_ONE = 'Compilieren von DccMsgFixture.dproj (Debug, Win32)' + CRLF +
    '[dcc32 Warnung] uDccSub.pas(24): W1036 ' + W1036_DE + CRLF + L_TAIL;
  // Gemessen: Make ohne Aenderung, nur Rahmen (D12 Win64, Zeilen woertlich).
  MAKE_NOTHING = L_DEPS + CRLF + 'Compilieren von DccMsgFixture.dproj (Debug, Win64)' +
    CRLF + L_TAIL;

procedure TTestCompilerMessageStore.Setup;
begin
  FStore := TCompilerMessageStore.Create;
  FCalls := 0;
end;

procedure TTestCompilerMessageStore.TearDown;
begin
  FreeAndNil(FStore);
end;

function TTestCompilerMessageStore.HashOf(const AFileName: string): string;
begin
  Inc(FCalls);
  Result := 'h' + IntToStr(FCalls) + ':' + AFileName;
end;

procedure TTestCompilerMessageStore.ApplyText(const AText: string);
begin
  FStore.Apply(ParseCompilerOutput(AText), HashOf);
end;

procedure TTestCompilerMessageStore.Build_ReplacesAllFiles;
begin
  ApplyText(DccSpikeBuildText('dcc32', W1050_D12));
  Assert.AreEqual<Integer>(12, Length(FStore.MessagesForFile('uDccMain.pas')));
  Assert.AreEqual<Integer>(3, Length(FStore.MessagesForFile('uDccSub.pas')));
  // KONSTRUIERT: zweiter Build meldet nur noch uDccSub.
  ApplyText(L_DEPS + CRLF + 'Erzeugen von DccMsgFixture.dproj (Debug, Win32)' + CRLF +
    DccSubLines('dcc32') + L_TAIL);
  Assert.AreEqual<Integer>(0, Length(FStore.MessagesForFile('uDccMain.pas')),
    'nicht genannt nach Build = jetzt ohne Meldung');
  Assert.AreEqual<Integer>(3, Length(FStore.MessagesForFile('uDccSub.pas')));
  Assert.AreEqual<Integer>(1, FStore.FileCount);
  Assert.AreEqual<TCompilerRunKind>(crkBuild, FStore.LastRunKind);
end;

procedure TTestCompilerMessageStore.Make_ReplacesOnlyNamedFiles;
begin
  ApplyText(DccSpikeBuildText('dcc32', W1050_D12));
  ApplyText(MAKE_SUB_ONE);
  Assert.AreEqual<Integer>(12, Length(FStore.MessagesForFile('uDccMain.pas')),
    'nicht genannt nach Make = behalten');
  Assert.AreEqual<Integer>(1, Length(FStore.MessagesForFile('uDccSub.pas')),
    'genannt = ersetzt');
  Assert.AreEqual<TCompilerRunKind>(crkMake, FStore.LastRunKind);
end;

procedure TTestCompilerMessageStore.MakeWithoutMessages_KeepsEverything;
begin
  ApplyText(DccSpikeBuildText('dcc32', W1050_D12));
  ApplyText(MAKE_NOTHING);
  Assert.AreEqual<Integer>(12, Length(FStore.MessagesForFile('uDccMain.pas')),
    'Make ohne Meldung heisst nicht sauber');
  Assert.AreEqual<Integer>(3, Length(FStore.MessagesForFile('uDccSub.pas')));
end;

// KONSTRUIERT: Build bricht in uDccSub mit E2003 ab.
procedure TTestCompilerMessageStore.BuildWithError_ActsLikeMake;
begin
  ApplyText(DccSpikeBuildText('dcc32', W1050_D12));
  ApplyText('Erzeugen von DccMsgFixture.dproj (Debug, Win32)' + CRLF +
    '[dcc32 Fehler] uDccSub.pas(20): E2003 Undeklarierter Bezeichner: ''Foo''' + CRLF +
    'Fehlgeschlagen');
  Assert.AreEqual<Integer>(12, Length(FStore.MessagesForFile('uDccMain.pas')),
    'abgebrochener Build erreicht nicht alle Units');
  Assert.AreEqual<Integer>(1, Length(FStore.MessagesForFile('uDccSub.pas')));
end;

procedure TTestCompilerMessageStore.UnknownRun_ActsLikeMake;
begin
  ApplyText(DccSpikeBuildText('dcc32', W1050_D12));
  ApplyText('[dcc32 Warnung] uDccSub.pas(24): W1036 ' + W1036_DE);
  Assert.AreEqual<Integer>(12, Length(FStore.MessagesForFile('uDccMain.pas')));
  Assert.AreEqual<Integer>(1, Length(FStore.MessagesForFile('uDccSub.pas')));
  Assert.AreEqual<TCompilerRunKind>(crkUnknown, FStore.LastRunKind);
end;

procedure TTestCompilerMessageStore.Hash_RememberedForNamedFilesOnly;
var
  MainHash, SubHash, NewSubHash: string;
begin
  ApplyText(DccSpikeBuildText('dcc32', W1050_D12));
  Assert.IsTrue(FStore.TryGetTextHash('uDccMain.pas', MainHash));
  Assert.IsTrue(FStore.TryGetTextHash('uDccSub.pas', SubHash));
  Assert.AreEqual<Integer>(2, FCalls, 'je Datei einmal gefragt');
  ApplyText(MAKE_SUB_ONE);
  Assert.AreEqual<Integer>(3, FCalls, 'Make fragt nur die genannte Datei');
  Assert.IsTrue(FStore.TryGetTextHash('uDccSub.pas', NewSubHash));
  Assert.AreEqual('h3:uDccSub.pas', NewSubHash);
  Assert.AreNotEqual(SubHash, NewSubHash);
  Assert.IsTrue(FStore.TryGetTextHash('uDccMain.pas', NewSubHash));
  Assert.AreEqual(MainHash, NewSubHash, 'behaltene Datei behaelt ihren Hash');
end;

procedure TTestCompilerMessageStore.Hash_WithoutFunction_IsEmpty;
var
  Hash: string;
begin
  FStore.Apply(ParseCompilerOutput(DccSpikeMakeSubText('dcc32')), nil);
  Assert.IsTrue(FStore.TryGetTextHash('uDccSub.pas', Hash));
  Assert.AreEqual('', Hash);
  Assert.IsFalse(FStore.TryGetTextHash('uDccMain.pas', Hash), 'nie gemeldet');
end;

procedure TTestCompilerMessageStore.FileName_CaseInsensitive;
begin
  ApplyText(DccSpikeBuildText('dcc32', W1050_D12));
  Assert.AreEqual<Integer>(12, Length(FStore.MessagesForFile('UDCCMAIN.PAS')));
  // KONSTRUIERT: dieselbe Datei in anderer Schreibweise ersetzt den Eintrag.
  ApplyText('Compilieren von P.dproj (Debug, Win32)' + CRLF +
    '[dcc32 Warnung] udccmain.pas(16): W1036 ' + W1036_DE);
  Assert.AreEqual<Integer>(2, FStore.FileCount);
  Assert.AreEqual<Integer>(1, Length(FStore.MessagesForFile('uDccMain.pas')));
end;

procedure TTestCompilerMessageStore.MessagesFor_FiltersByLine;
var
  Hits: TArray<TCompilerMessage>;
begin
  ApplyText(DccSpikeBuildText('dcc32', W1050_D12));
  Hits := FStore.MessagesFor('uDccMain.pas', 149);
  Assert.AreEqual<Integer>(1, Length(Hits));
  Assert.AreEqual('W1020', Hits[0].Number);
  Assert.AreEqual<Integer>(1, Length(FStore.MessagesFor('uDccSub.pas', 24)));
  Assert.AreEqual<Integer>(0, Length(FStore.MessagesFor('uDccMain.pas', 17)));
end;

procedure TTestCompilerMessageStore.MessagesForFile_UnknownFile_Empty;
begin
  ApplyText(DccSpikeBuildText('dcc32', W1050_D12));
  Assert.AreEqual<Integer>(0, Length(FStore.MessagesForFile('uNirgends.pas')));
  Assert.AreEqual<Integer>(0, Length(FStore.MessagesFor('uNirgends.pas', 1)));
end;

// KONSTRUIERT: Meldung ohne Position.
procedure TTestCompilerMessageStore.MessageWithoutFile_NotStored;
begin
  ApplyText('[dcc32 Schwerwiegender Fehler] F1026 Datei nicht gefunden: ''Foo.pas''');
  Assert.AreEqual<Integer>(0, FStore.FileCount);
  Assert.AreEqual<Integer>(0, FCalls, 'ohne Datei kein Hash');
end;

procedure TTestCompilerMessageStore.Clear_EmptiesStoreAndRunKind;
begin
  ApplyText(DccSpikeBuildText('dcc32', W1050_D12));
  FStore.Clear;
  Assert.AreEqual<Integer>(0, FStore.FileCount);
  Assert.AreEqual<TCompilerRunKind>(crkUnknown, FStore.LastRunKind);
end;

procedure TTestCompilerMessageStore.MessagesForFile_ReturnsCopy;
var
  Got: TArray<TCompilerMessage>;
begin
  ApplyText(DccSpikeMakeSubText('dcc32'));
  Got := FStore.MessagesForFile('uDccSub.pas');
  Got[0].Number := 'X0000';
  Assert.AreEqual('W1035', FStore.MessagesForFile('uDccSub.pas')[0].Number);
end;

procedure TTestCompilerMessageStore.Generation_CountsChangesOnly;
var
  G : Cardinal;
begin
  Assert.AreEqual<Cardinal>(0, FStore.Generation, 'neu: 0');
  ApplyText(DccSpikeMakeSubText('dcc32'));
  G := FStore.Generation;
  Assert.AreNotEqual<Cardinal>(0, G, 'Apply zaehlt');
  FStore.MessagesForFile('uDccSub.pas');
  FStore.MessagesFor('uDccSub.pas', 1);
  FStore.FileNames;
  Assert.AreEqual<Cardinal>(G, FStore.Generation, 'Abfragen zaehlen nicht');
  FStore.NoteText('uDccSub.pas', 'unit uDccSub;');
  Assert.AreNotEqual<Cardinal>(G, FStore.Generation, 'NoteText zaehlt');
  G := FStore.Generation;
  FStore.NoteText('unbekannt.pas', 'x');
  Assert.AreEqual<Cardinal>(G, FStore.Generation,
    'NoteText ohne Eintrag aendert nichts');
  FStore.ApplyScoped(ParseCompilerOutput(DccSpikeMakeSubText('dcc32')), nil, nil);
  Assert.AreNotEqual<Cardinal>(G, FStore.Generation, 'ApplyScoped zaehlt');
  G := FStore.Generation;
  FStore.Clear;
  Assert.AreNotEqual<Cardinal>(G, FStore.Generation, 'Clear zaehlt');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestCompilerMessageStore);

end.
