unit uTestCompilerMessageActions;

// Compiler-Meldungen Stufe 3 (eigener Kanal, Entscheid E3): Zeilenabgleich
// (CompilerMessagesAtLine, NoteText), Registry der Compiler-Meldungs-
// Anbieter, Menue-Modell (AppendCompilerMessageActions: Dedup E4, veraltet,
// Gluehbirne ohne Umbauten E7) - und der Vertrag "eine Compiler-Meldung
// ist nie ein Fund": weder Fundliste noch SARIF noch Zaehlung.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestCompilerMessageActions = class
  public
    [Test] procedure AtLine_SameHash_Fresh;
    [Test] procedure AtLine_TextChanged_UniqueLine_Moved;
    [Test] procedure AtLine_TextChanged_LineTwice_Stale;
    [Test] procedure AtLine_TextChanged_LineGone_Stale;
    [Test] procedure AtLine_NoStoredHash_UsesLineText;
    [Test] procedure Store_NoteText_SetsLineText;
    [Test] procedure Parse_H2443_GermanAndEnglish_SameArgs;
    [Test] procedure Registry_CountAndUnregister;
    [Test] procedure Registry_StaleOrWithoutLine_NoProviderCall;
    [Test] procedure Menu_SameEditKeyAsFinding_OfferedOnce;
    [Test] procedure Menu_OtherEditKey_BothOffered;
    [Test] procedure Menu_TwoMessagesSameEdit_OfferedOnce;
    [Test] procedure Menu_Stale_DisabledHint_NeverInBulb;
    [Test] procedure Menu_Bulb_OnlyAvailableFixes;
    [Test] procedure Menu_Header_NamesDccNumber;
    [Test] procedure Menu_ProviderError_CollectedNotRaised;
    [Test] procedure NeverAFinding_ScanSarifCountUnchanged;
  end;

implementation

uses
  System.SysUtils, System.Generics.Collections, System.JSON,
  uMethodd12, uFindingActions, uFindingActionMenu,
  uCompilerMessageParse, uCompilerMessageStore, uCompilerMessageResolve,
  uEngineApi, uExportSARIF;

const
  FILE_A = 'C:\dcc\uDccMain.pas';
  TEXT_V1 =
    'unit uDccMain;'#13#10 +                                  // 1
    'interface'#13#10 +                                       // 2
    'implementation'#13#10 +                                  // 3
    'procedure P;'#13#10 +                                    // 4
    'var'#13#10 +                                             // 5
    '  Unused: Integer;'#13#10 +                              // 6
    'begin'#13#10 +                                           // 7
    '  MessageDlg(''x'', mtInformation, [mbOK], 0);'#13#10 +  // 8
    'end;'#13#10 +                                            // 9
    'end.';                                                   // 10

type
  TStub = class
  public
    Calls   : Integer;
    Acts    : TArray<TFindingAction>;
    Throws  : Boolean;
    function Provide(const AMsg: TCompilerMessageRef): TArray<TFindingAction>;
    procedure Run(Sender: TObject);
  end;

function TStub.Provide(const AMsg: TCompilerMessageRef): TArray<TFindingAction>;
begin
  Inc(Calls);
  if Throws then
    raise Exception.Create('Anbieter kaputt');
  Result := Copy(Acts);
end;

procedure TStub.Run(Sender: TObject);
begin
end;

function Act(AStub: TStub; const ACaption, AKey: string;
  AKind: TFindingActionKind = fakFix): TFindingAction;
begin
  Result := Default(TFindingAction);
  Result.Caption := ACaption;
  Result.Enabled := True;
  Result.Kind    := AKind;
  Result.EditKey := AKey;
  Result.Execute := AStub.Run;
end;

function Ref(const ANumber: string; ALine: Integer;
  AStale: Boolean = False): TCompilerMessageRef;
begin
  Result := Default(TCompilerMessageRef);
  Result.FileName  := FILE_A;
  Result.Line      := ALine;
  Result.Number    := ANumber;
  Result.Text      := 'Text von ' + ANumber;
  Result.ArgsKnown := True;
  Result.Stale     := AStale;
end;

function Msg(ALine: Integer; const ANumber, ALineText: string): TCompilerMessage;
begin
  Result := Default(TCompilerMessage);
  // Wie nach ResolveCompilerOutputPaths: der volle Pfad ist der Schluessel.
  Result.FileName := FILE_A;
  Result.Line     := ALine;
  Result.Number   := ANumber;
  Result.LineText := ALineText;
end;

function Captions(const AModel: TFindingMenuModel): string;
var
  E : TFindingMenuEntry;
begin
  Result := '';
  for E in AModel.Entries do
    if E.Kind = mkAction then
      Result := Result + E.Caption + '|';
end;

// Die Ergebnisse eines SARIF-Dokuments als 'ruleId@Zeile|..'; eine
// Regel-ID mit dcc-Nummer (H/W/E/F + vier Ziffern) bricht den Test.
function ResultsOf(const ASarif: string): string;
var
  Root    : TJSONValue;
  Results : TJSONArray;
  i       : Integer;
  Id      : string;
  Line    : Integer;
begin
  Result := '';
  Root := TJSONObject.ParseJSONValue(ASarif);
  try
    Assert.IsNotNull(Root, 'SARIF lesbar');
    Results := (Root as TJSONObject).GetValue<TJSONArray>('runs[0].results');
    for i := 0 to Results.Count - 1 do
    begin
      Id := Results.Items[i].GetValue<string>('ruleId');
      Assert.IsFalse((Length(Id) = 5) and CharInSet(Id[1], ['H', 'W', 'E', 'F'])
        and CharInSet(Id[2], ['0'..'9']), 'dcc-Nummer als Regel: ' + Id);
      Assert.IsFalse(Id.StartsWith('DCC', True), 'dcc-Regel: ' + Id);
      Line := Results.Items[i].GetValue<Integer>(
        'locations[0].physicalLocation.region.startLine', 0);
      Result := Result + Format('%s@%d|', [Id, Line]);
    end;
  finally
    Root.Free;
  end;
end;

{ TTestCompilerMessageActions }

procedure TTestCompilerMessageActions.AtLine_SameHash_Fresh;
var
  At : TArray<TCompilerMessageAt>;
begin
  At := CompilerMessagesAtLine([Msg(8, 'H2443', ''), Msg(6, 'H2164', '')],
    CompilerTextHash(TEXT_V1), TEXT_V1, 8);
  Assert.AreEqual<Integer>(1, Length(At));
  Assert.AreEqual('H2443', At[0].Msg.Number);
  Assert.IsTrue(At[0].Place = cmpFresh);
  Assert.AreEqual<Integer>(8, At[0].Msg.Line);
end;

procedure TTestCompilerMessageActions.AtLine_TextChanged_UniqueLine_Moved;
var
  V2 : string;
  At : TArray<TCompilerMessageAt>;
begin
  // Zwei Zeilen darueber eingefuegt: die Meldung folgt ihrem Zeilentext.
  V2 := StringReplace(TEXT_V1, 'begin'#13#10, 'begin'#13#10'  // a'#13#10
    + '  // b'#13#10, []);
  At := CompilerMessagesAtLine(
    [Msg(8, 'H2443', '  MessageDlg(''x'', mtInformation, [mbOK], 0);')],
    CompilerTextHash(TEXT_V1), V2, 10);
  Assert.AreEqual<Integer>(1, Length(At), 'an der neuen Zeile');
  Assert.IsTrue(At[0].Place = cmpMoved);
  Assert.AreEqual<Integer>(10, At[0].Msg.Line);
  Assert.AreEqual<Integer>(0, Length(CompilerMessagesAtLine(
    [Msg(8, 'H2443', '  MessageDlg(''x'', mtInformation, [mbOK], 0);')],
    CompilerTextHash(TEXT_V1), V2, 8)), 'nicht mehr an der alten');
end;

procedure TTestCompilerMessageActions.AtLine_TextChanged_LineTwice_Stale;
var
  V2 : string;
  At : TArray<TCompilerMessageAt>;
begin
  // Die Zeile 'end;' steht zweimal: der Ort ist unsicher.
  V2 := StringReplace(TEXT_V1, 'var'#13#10, 'var'#13#10'  X: Byte;'#13#10, []);
  V2 := V2 + #13#10'end;';
  At := CompilerMessagesAtLine([Msg(9, 'W1035', 'end;')],
    CompilerTextHash(TEXT_V1), V2, 9);
  Assert.AreEqual<Integer>(1, Length(At));
  Assert.IsTrue(At[0].Place = cmpStale, 'veraltet');
  Assert.AreEqual<Integer>(9, At[0].Msg.Line, 'an der gemeldeten Zeile');
end;

procedure TTestCompilerMessageActions.AtLine_TextChanged_LineGone_Stale;
var
  V2 : string;
  At : TArray<TCompilerMessageAt>;
begin
  V2 := StringReplace(TEXT_V1, '  Unused: Integer;', '  Unused2: Integer;', []);
  At := CompilerMessagesAtLine([Msg(6, 'H2164', '  Unused: Integer;')],
    CompilerTextHash(TEXT_V1), V2, 6);
  Assert.AreEqual<Integer>(1, Length(At));
  Assert.IsTrue(At[0].Place = cmpStale);
end;

procedure TTestCompilerMessageActions.AtLine_NoStoredHash_UsesLineText;
var
  At : TArray<TCompilerMessageAt>;
begin
  // Ohne gemerkten Hash gilt der Text als geaendert - der Zeilentext
  // entscheidet (hier eindeutig: dieselbe Zeile, cmpMoved).
  At := CompilerMessagesAtLine([Msg(6, 'H2164', '  Unused: Integer;')], '',
    TEXT_V1, 6);
  Assert.AreEqual<Integer>(1, Length(At));
  Assert.IsTrue(At[0].Place = cmpMoved);
  // Ohne Zeilentext (nicht gelesen): unsicher.
  At := CompilerMessagesAtLine([Msg(6, 'H2164', '')], '', TEXT_V1, 6);
  Assert.IsTrue(At[0].Place = cmpStale);
end;

procedure TTestCompilerMessageActions.Store_NoteText_SetsLineText;
var
  Store : TCompilerMessageStore;
  Out_  : TCompilerOutput;
  Got   : TArray<TCompilerMessage>;
begin
  Out_ := Default(TCompilerOutput);
  Out_.RunKind := crkBuild;
  Out_.Messages := [Msg(6, 'H2164', ''), Msg(8, 'H2443', '')];
  Store := TCompilerMessageStore.Create;
  try
    Store.Apply(Out_, nil);
    Store.NoteText(FILE_A, TEXT_V1);
    Got := Store.MessagesForFile(FILE_A);
    Assert.AreEqual<Integer>(2, Length(Got));
    Assert.AreEqual('  Unused: Integer;', Got[0].LineText);
    Assert.AreEqual('  MessageDlg(''x'', mtInformation, [mbOK], 0);',
      Got[1].LineText);
    // Eine unbekannte Datei: ohne Wirkung, keine Ausnahme.
    Store.NoteText('C:\dcc\fremd.pas', TEXT_V1);
    Assert.AreEqual<Integer>(1, Store.FileCount);
  finally
    Store.Free;
  end;
end;

procedure TTestCompilerMessageActions.Parse_H2443_GermanAndEnglish_SameArgs;
var
  De, En : TCompilerMessage;
begin
  Assert.IsTrue(TryParseCompilerMessage('[dcc32 Hinweis] uDccMain.pas(79): '
    + 'H2443 Inline-Funktion ''MessageDlg'' wurde nicht expandiert, weil Unit '
    + '''System.UITypes'' in der USES-Liste nicht angegeben ist', De));
  Assert.IsTrue(TryParseCompilerMessage('[dcc32 Hint] uDccMain.pas(79): '
    + 'H2443 Inline function ''MessageDlg'' has not been expanded because '
    + 'unit ''System.UITypes'' is not specified in USES list', En));
  Assert.IsTrue(De.Lang = cmlGerman);
  Assert.IsTrue(En.Lang = cmlEnglish);
  Assert.AreEqual<Integer>(2, Length(De.Args));
  Assert.AreEqual<Integer>(2, Length(En.Args));
  Assert.AreEqual('MessageDlg', De.Args[0]);
  Assert.AreEqual('System.UITypes', De.Args[1]);
  Assert.AreEqual(De.Args[0], En.Args[0]);
  Assert.AreEqual(De.Args[1], En.Args[1]);
end;

procedure TTestCompilerMessageActions.Registry_CountAndUnregister;
var
  S     : TStub;
  T     : Integer;
  Base  : Integer;
  Acts  : TArray<TFindingAction>;
begin
  S := TStub.Create;
  try
    S.Acts := [Act(S, 'A', 'k1')];
    Base := TFindingActions.CompilerMessageProviderCount;
    T := TFindingActions.RegisterCompilerMessage(S.Provide);
    try
      Assert.IsTrue(T > 0);
      Assert.AreEqual<Integer>(Base + 1,
        TFindingActions.CompilerMessageProviderCount);
      Acts := TFindingActions.CompilerMessageActionsFor(Ref('H2443', 8));
      Assert.AreEqual<Integer>(1, Length(Acts));
      Assert.AreEqual('k1', Acts[0].EditKey);
    finally
      TFindingActions.Unregister(T);
    end;
    Assert.AreEqual<Integer>(Base, TFindingActions.CompilerMessageProviderCount);
    Assert.AreEqual<Integer>(0, Length(
      TFindingActions.CompilerMessageActionsFor(Ref('H2443', 8))),
      'abgemeldet');
  finally
    S.Free;
  end;
end;

procedure TTestCompilerMessageActions.Registry_StaleOrWithoutLine_NoProviderCall;
var
  S : TStub;
  T : Integer;
  R : TCompilerMessageRef;
begin
  S := TStub.Create;
  T := TFindingActions.RegisterCompilerMessage(S.Provide);
  try
    S.Acts := [Act(S, 'A', 'k1')];
    TFindingActions.CompilerMessageActionsFor(Ref('H2443', 8, True));
    TFindingActions.CompilerMessageActionsFor(Ref('H2443', 0));
    R := Ref('', 8);
    TFindingActions.CompilerMessageActionsFor(R);
    R := Ref('H2443', 8);
    R.FileName := '';
    TFindingActions.CompilerMessageActionsFor(R);
    Assert.AreEqual<Integer>(0, S.Calls);
  finally
    TFindingActions.Unregister(T);
    S.Free;
  end;
end;

procedure TTestCompilerMessageActions.Menu_SameEditKeyAsFinding_OfferedOnce;
var
  S     : TStub;
  T     : Integer;
  Model : TFindingMenuModel;
begin
  S := TStub.Create;
  T := TFindingActions.RegisterCompilerMessage(S.Provide);
  try
    // Das Modell traegt schon die Hilfe eines SCA-Funds mit Schluessel K.
    Model := Default(TFindingMenuModel);
    Model.Actions := [Act(S, 'SCA-Hilfe', 'K')];
    S.Acts := [Act(S, 'dcc-Hilfe (dcc H2164)', 'K')];
    AppendCompilerMessageActions(Model, [Ref('H2164', 6)], [moHeaders]);
    Assert.AreEqual<Integer>(1, Length(Model.Actions), 'E4: nur einmal');
    Assert.AreEqual('SCA-Hilfe', Model.Actions[0].Caption, 'die SCA-Hilfe bleibt');
    Assert.AreEqual<Integer>(0, Length(Model.Entries), 'keine leere Gruppe');
  finally
    TFindingActions.Unregister(T);
    S.Free;
  end;
end;

procedure TTestCompilerMessageActions.Menu_OtherEditKey_BothOffered;
var
  S     : TStub;
  T     : Integer;
  Model : TFindingMenuModel;
begin
  S := TStub.Create;
  T := TFindingActions.RegisterCompilerMessage(S.Provide);
  try
    Model := Default(TFindingMenuModel);
    Model.Actions := [Act(S, 'SCA-Hilfe', 'K')];
    S.Acts := [Act(S, 'dcc-Hilfe (dcc H2164)', 'L'),
      Act(S, 'ohne Schluessel', '')];
    AppendCompilerMessageActions(Model, [Ref('H2164', 6)], [moHeaders]);
    Assert.AreEqual<Integer>(3, Length(Model.Actions));
    Assert.AreEqual('dcc-Hilfe (dcc H2164)|ohne Schluessel|', Captions(Model));
  finally
    TFindingActions.Unregister(T);
    S.Free;
  end;
end;

procedure TTestCompilerMessageActions.Menu_TwoMessagesSameEdit_OfferedOnce;
var
  S     : TStub;
  T     : Integer;
  Model : TFindingMenuModel;
begin
  S := TStub.Create;
  T := TFindingActions.RegisterCompilerMessage(S.Provide);
  try
    // Zwei Meldungen derselben Zeile mit derselben Ersetzung (Win32 und
    // Win64 melden dasselbe): einmal.
    Model := Default(TFindingMenuModel);
    S.Acts := [Act(S, 'dcc-Hilfe', 'K')];
    AppendCompilerMessageActions(Model, [Ref('H2443', 8), Ref('H2443', 8)],
      [moHeaders]);
    Assert.AreEqual<Integer>(1, Length(Model.Actions));
  finally
    TFindingActions.Unregister(T);
    S.Free;
  end;
end;

procedure TTestCompilerMessageActions.Menu_Stale_DisabledHint_NeverInBulb;
var
  S     : TStub;
  T     : Integer;
  Model : TFindingMenuModel;
begin
  S := TStub.Create;
  T := TFindingActions.RegisterCompilerMessage(S.Provide);
  try
    S.Acts := [Act(S, 'dcc-Hilfe', 'K')];
    Model := Default(TFindingMenuModel);
    AppendCompilerMessageActions(Model, [Ref('H2443', 8, True)], [moHeaders]);
    Assert.AreEqual<Integer>(0, S.Calls, 'veraltet: kein Anbieter');
    Assert.AreEqual<Integer>(1, Length(Model.Actions));
    Assert.IsFalse(Model.Actions[0].Enabled, 'gesperrt');
    Assert.IsTrue(Model.Actions[0].Kind = fakRefactor, 'nie Taste/Birne');
    Assert.IsTrue(Pos('H2443', Model.Actions[0].Hint) > 0,
      Model.Actions[0].Hint);
    Model := Default(TFindingMenuModel);
    AppendCompilerMessageActions(Model, [Ref('H2443', 8, True)],
      [moHeaders, moAvailableFixesOnly]);
    Assert.IsTrue(Model.IsEmpty, 'Gluehbirne: nichts');
  finally
    TFindingActions.Unregister(T);
    S.Free;
  end;
end;

procedure TTestCompilerMessageActions.Menu_Bulb_OnlyAvailableFixes;
var
  S     : TStub;
  T     : Integer;
  Model : TFindingMenuModel;
  Off   : TFindingAction;
begin
  S := TStub.Create;
  T := TFindingActions.RegisterCompilerMessage(S.Provide);
  try
    Off := Act(S, 'gesperrt', 'G');
    Off.Enabled := False;
    S.Acts := [Act(S, 'Hilfe', 'K'), Act(S, 'Unterdruecken', 'W', fakRefactor),
      Act(S, 'Unterdruecken alt', 'V', fakSuppress), Off];
    Model := Default(TFindingMenuModel);
    AppendCompilerMessageActions(Model, [Ref('W1000', 8)],
      [moAvailableFixesOnly]);
    Assert.AreEqual('Hilfe|', Captions(Model), 'E7: Birne ohne Unterdruecken');
    Model := Default(TFindingMenuModel);
    AppendCompilerMessageActions(Model, [Ref('W1000', 8)], []);
    Assert.AreEqual<Integer>(4, Length(Model.Actions), 'Menue: alle');
    Assert.IsTrue(Model.Actions[2].Kind = fakRefactor,
      'fakSuppress eines Anbieters zaehlt wie fakRefactor');
  finally
    TFindingActions.Unregister(T);
    S.Free;
  end;
end;

procedure TTestCompilerMessageActions.Menu_Header_NamesDccNumber;
var
  S     : TStub;
  T     : Integer;
  Model : TFindingMenuModel;
begin
  S := TStub.Create;
  T := TFindingActions.RegisterCompilerMessage(S.Provide);
  try
    S.Acts := [Act(S, 'Hilfe', 'K')];
    Model := Default(TFindingMenuModel);
    Model.Actions := [Act(S, 'SCA', 'X')];
    Model.Entries := [Default(TFindingMenuEntry)];
    AppendCompilerMessageActions(Model, [Ref('H2443', 8)], [moHeaders]);
    Assert.AreEqual<Integer>(4, Length(Model.Entries));
    Assert.IsTrue(Model.Entries[1].Kind = mkSeparator, 'Trenner');
    Assert.IsTrue(Model.Entries[2].Kind = mkHeader, 'Kopf');
    Assert.IsTrue(Model.Entries[2].Caption.StartsWith('dcc H2443'),
      Model.Entries[2].Caption);
    Assert.AreEqual<Integer>(1, Model.Entries[3].ActionIndex);
  finally
    TFindingActions.Unregister(T);
    S.Free;
  end;
end;

procedure TTestCompilerMessageActions.Menu_ProviderError_CollectedNotRaised;
var
  S     : TStub;
  T     : Integer;
  Model : TFindingMenuModel;
begin
  S := TStub.Create;
  T := TFindingActions.RegisterCompilerMessage(S.Provide);
  try
    S.Throws := True;
    Model := Default(TFindingMenuModel);
    AppendCompilerMessageActions(Model, [Ref('H2443', 8)], [moHeaders]);
    Assert.IsTrue(Model.IsEmpty);
    Assert.AreEqual<Integer>(1, Length(Model.Errors));
  finally
    TFindingActions.Unregister(T);
    S.Free;
  end;
end;

procedure TTestCompilerMessageActions.NeverAFinding_ScanSarifCountUnchanged;
var
  Before, After : TScanResult;
  N0            : Integer;
  Sarif0        : string;
  Sarif1        : string;
  Store         : TCompilerMessageStore;
  Out_          : TCompilerOutput;
  S             : TStub;
  T             : Integer;
  F             : TLeakFinding;
  Sig0, Sig1    : string;
begin
  // E3: der Kanal laeuft neben dem Scan. Ein Speicher voller Meldungen zur
  // Datei und ein angemeldeter Anbieter aendern weder die Fundliste noch
  // das SARIF noch die Zahl - und der Scan fragt den Anbieter nie.
  Before := AnalyzeSource(TEXT_V1);
  try
    N0 := Before.FindingCount;
    Sig0 := '';
    for F in Before.Findings do
      Sig0 := Sig0 + Format('%d:%d:%s|', [Ord(F.Kind), F.LineInt, F.Message]);
    Sarif0 := TSARIFWriter.ToJsonString(Before.Findings, '', 'test', 'SCA');
  finally
    Before.Free;
  end;
  S := TStub.Create;
  Store := TCompilerMessageStore.Create;
  T := TFindingActions.RegisterCompilerMessage(S.Provide);
  try
    S.Acts := [Act(S, 'dcc-Hilfe', 'K')];
    Out_ := Default(TCompilerOutput);
    Out_.RunKind := crkBuild;
    Out_.Messages := [Msg(6, 'H2164', ''), Msg(8, 'H2443', ''),
      Msg(8, 'W1000', '')];
    Store.Apply(Out_, nil);
    Store.NoteText(FILE_A, TEXT_V1);
    After := AnalyzeSource(TEXT_V1);
    try
      Assert.AreEqual<Integer>(N0, After.FindingCount, 'Zaehlung');
      Sig1 := '';
      for F in After.Findings do
      begin
        Sig1 := Sig1 + Format('%d:%d:%s|', [Ord(F.Kind), F.LineInt, F.Message]);
        Assert.IsFalse(Pos('H2443', F.Message) > 0, F.Message);
        Assert.IsFalse(Pos('H2164', F.Message) > 0, F.Message);
        Assert.IsFalse(Pos('W1000', F.Message) > 0, F.Message);
      end;
      Sarif1 := TSARIFWriter.ToJsonString(After.Findings, '', 'test', 'SCA');
    finally
      After.Free;
    end;
    // Die Ergebnisse des SARIF: so viele wie vorher, keines mit einer
    // dcc-Nummer als Regel (der Regelblock darf dcc-Nummern in
    // Beschreibungen nennen - darum kein Textsuchen im ganzen Dokument).
    Assert.AreEqual(ResultsOf(Sarif0), ResultsOf(Sarif1), 'SARIF-Ergebnisse');
    Assert.AreEqual(Sig0, Sig1, 'Fundliste unveraendert');
    Assert.AreEqual<Integer>(0, S.Calls, 'der Scan fragt den Kanal nie');
  finally
    TFindingActions.Unregister(T);
    Store.Free;
    S.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestCompilerMessageActions);

end.
