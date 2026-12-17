unit uTestCompilerMessageResolve;

// Editorhilfen fuer Compiler-Meldungen, Stufe 2: die reinen Stuecke des
// Lesers (uCompilerMessageResolve) und die Speicher-Erweiterungen dafuer
// (TCompilerMessageStore.ApplyScoped, FileNames). Texte aus
// uTestCompilerMessageParse (gemessen); Pfade und Projektlisten sind
// KONSTRUIERT - der Spike hat nur Namen gemessen ('uDccSub.pas' fuer
// Sub\uDccSub.pas), die Ordner der Fixture stehen hier nachgebildet.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestCompilerMessageResolve = class
  public
    // ---- Pfadaufloesung ----
    [Test] procedure Resolve_NameOnly_UniqueCandidate;
    [Test] procedure Resolve_CaseInsensitive;
    [Test] procedure Resolve_NoCandidate_Unknown;
    [Test] procedure Resolve_SameNameTwoFolders_Ambiguous;
    [Test] procedure Resolve_SamePathTwoSpellings_CountsOnce;
    [Test] procedure Resolve_RelativePath_FiltersByFolder;
    [Test] procedure Resolve_RelativePath_NeedsSeparator;
    [Test] procedure Resolve_AbsolutePath_ResolvesToItself;
    [Test] procedure ResolveOutput_SpikeBuild_AllFullPaths;
    [Test] procedure ResolveOutput_Unknown_KeepsName;
    [Test] procedure ResolveOutput_ThenStore_LookupByFullPath;
    // ---- Laufart ----
    [Test] procedure CombineRunKind_Table;
    // ---- Text-Hash ----
    [Test] procedure Hash_AnsiFile_EqualsUtf8Buffer;
    [Test] procedure Hash_Utf8BomFile_EqualsBuffer;
    [Test] procedure Hash_Utf16File_EqualsBuffer;
    [Test] procedure Hash_DifferentText_Differs;
    [Test] procedure Hash_Empty_Stable;
    // ---- Speicher: ApplyScoped, FileNames ----
    [Test] procedure Scoped_Build_ForgetsOnlyScope;
    [Test] procedure Scoped_Build_ForgetsUnresolvedNames;
    [Test] procedure Scoped_Make_KeepsEverything;
    [Test] procedure Scoped_BuildWithError_KeepsScope;
    [Test] procedure FileNames_Sorted;
  end;

implementation

uses
  System.SysUtils,
  uCompilerMessageParse,
  uCompilerMessageResolve,
  uCompilerMessageStore,
  uTestCompilerMessageParse;

const
  FX_MAIN = 'D:\fx\uDccMain.pas';
  FX_SUB  = 'D:\fx\Sub\uDccSub.pas';
  FX_DPR  = 'D:\fx\DccMsgFixture.dpr';
  B_UNIT  = 'D:\other\uB.pas';

function FixtureCandidates: TArray<string>;
begin
  Result := [FX_DPR, FX_MAIN, FX_SUB];
end;

function Msg(const AFile: string; ALine: Integer;
  AKind: TCompilerMessageKind = cmkWarning): TCompilerMessage;
begin
  Result := Default(TCompilerMessage);
  Result.FileName := AFile;
  Result.Line := ALine;
  Result.Kind := AKind;
  Result.Number := 'W1036';
end;

function Run(AKind: TCompilerRunKind;
  const AMessages: TArray<TCompilerMessage>): TCompilerOutput;
begin
  Result := Default(TCompilerOutput);
  Result.RunKind := AKind;
  Result.HasFrame := True;
  Result.Messages := AMessages;
end;

{ ---- Pfadaufloesung ---- }

procedure TTestCompilerMessageResolve.Resolve_NameOnly_UniqueCandidate;
var
  Full: string;
begin
  Assert.AreEqual<TCompilerPathResolve>(cprResolved, ResolveCompilerFile('uDccSub.pas',
    FixtureCandidates, Full));
  Assert.AreEqual(FX_SUB, Full);
end;

procedure TTestCompilerMessageResolve.Resolve_CaseInsensitive;
var
  Full: string;
begin
  Assert.AreEqual<TCompilerPathResolve>(cprResolved, ResolveCompilerFile('UDCCMAIN.PAS',
    FixtureCandidates, Full));
  Assert.AreEqual(FX_MAIN, Full, 'Pfad wie im Kandidaten, nicht wie gemeldet');
end;

procedure TTestCompilerMessageResolve.Resolve_NoCandidate_Unknown;
var
  Full: string;
begin
  Assert.AreEqual<TCompilerPathResolve>(cprUnknown, ResolveCompilerFile('uNirgends.pas',
    FixtureCandidates, Full));
  Assert.AreEqual('', Full);
  Assert.AreEqual<TCompilerPathResolve>(cprUnknown, ResolveCompilerFile('', FixtureCandidates, Full));
  Assert.AreEqual<TCompilerPathResolve>(cprUnknown, ResolveCompilerFile('uDccSub.pas', nil, Full));
end;

procedure TTestCompilerMessageResolve.Resolve_SameNameTwoFolders_Ambiguous;
var
  Full: string;
begin
  Assert.AreEqual<TCompilerPathResolve>(cprAmbiguous, ResolveCompilerFile('uDccSub.pas',
    FixtureCandidates + ['D:\fx\Old\uDccSub.pas'], Full));
  Assert.AreEqual('', Full, 'mehrdeutig wird nicht geraten');
end;

procedure TTestCompilerMessageResolve.Resolve_SamePathTwoSpellings_CountsOnce;
var
  Full: string;
begin
  // Modul im Projekt und offene Datei melden denselben Pfad.
  Assert.AreEqual<TCompilerPathResolve>(cprResolved, ResolveCompilerFile('uDccSub.pas',
    FixtureCandidates + ['d:\FX\sub\udccsub.pas', 'D:/fx/Sub/uDccSub.pas'], Full));
end;

procedure TTestCompilerMessageResolve.Resolve_RelativePath_FiltersByFolder;
var
  Full: string;
begin
  // dcc-Kommandozeile meldet 'Sub\uDccSub.pas' (E6).
  Assert.AreEqual<TCompilerPathResolve>(cprResolved, ResolveCompilerFile('Sub\uDccSub.pas',
    FixtureCandidates + ['D:\fx\Old\uDccSub.pas'], Full));
  Assert.AreEqual(FX_SUB, Full);
  Assert.AreEqual<TCompilerPathResolve>(cprResolved, ResolveCompilerFile('.\Sub\uDccSub.pas',
    FixtureCandidates + ['D:\fx\Old\uDccSub.pas'], Full));
end;

procedure TTestCompilerMessageResolve.Resolve_RelativePath_NeedsSeparator;
var
  Full: string;
begin
  // 'ub\uDccSub.pas' ist kein Ende von 'D:\fx\Sub\uDccSub.pas'.
  Assert.AreEqual<TCompilerPathResolve>(cprUnknown, ResolveCompilerFile('ub\uDccSub.pas',
    FixtureCandidates, Full));
end;

procedure TTestCompilerMessageResolve.Resolve_AbsolutePath_ResolvesToItself;
var
  Full: string;
begin
  Assert.AreEqual<TCompilerPathResolve>(cprResolved, ResolveCompilerFile(FX_SUB,
    FixtureCandidates + ['D:\fx\Old\uDccSub.pas'], Full));
  Assert.AreEqual(FX_SUB, Full);
end;

procedure TTestCompilerMessageResolve.ResolveOutput_SpikeBuild_AllFullPaths;
var
  Output : TCompilerOutput;
  Stats  : TCompilerResolveStats;
  M      : TCompilerMessage;
begin
  Output := ParseCompilerOutput(DccSpikeBuildText('dcc32', W1050_D12));
  ResolveCompilerOutputPaths(Output, FixtureCandidates, Stats);
  Assert.AreEqual<Integer>(15, Length(Output.Messages));
  for M in Output.Messages do
  begin
    Assert.IsTrue(SameText(M.FileName, FX_MAIN) or SameText(M.FileName, FX_SUB),
      M.FileName);
    Assert.AreEqual(M.FileName, M.Path);
  end;
  Assert.AreEqual<Integer>(2, Length(Stats.Resolved));
  Assert.AreEqual<Integer>(0, Length(Stats.Unknown));
  Assert.AreEqual<Integer>(0, Length(Stats.Ambiguous));
end;

procedure TTestCompilerMessageResolve.ResolveOutput_Unknown_KeepsName;
var
  Output : TCompilerOutput;
  Stats  : TCompilerResolveStats;
begin
  Output := ParseCompilerOutput(DccSpikeBuildText('dcc32', W1050_D12));
  ResolveCompilerOutputPaths(Output, [FX_MAIN, FX_SUB, 'D:\fx\Old\uDccSub.pas'],
    Stats);
  Assert.AreEqual<Integer>(1, Length(Stats.Resolved));
  Assert.AreEqual<Integer>(1, Length(Stats.Ambiguous));
  Assert.AreEqual('uDccSub.pas', Stats.Ambiguous[0]);
  Assert.AreEqual('uDccSub.pas', Output.Messages[High(Output.Messages)].FileName,
    'unaufgeloest bleibt der gemeldete Name');
  Assert.AreEqual('', Output.Messages[High(Output.Messages)].Path);
  ResolveCompilerOutputPaths(Output, [FX_DPR], Stats);
  Assert.AreEqual<Integer>(2, Length(Stats.Unknown), 'je Datei einmal');
end;

procedure TTestCompilerMessageResolve.ResolveOutput_ThenStore_LookupByFullPath;
var
  Output : TCompilerOutput;
  Stats  : TCompilerResolveStats;
  Store  : TCompilerMessageStore;
begin
  Output := ParseCompilerOutput(DccSpikeBuildText('dcc32', W1050_D12));
  ResolveCompilerOutputPaths(Output, FixtureCandidates, Stats);
  Store := TCompilerMessageStore.Create;
  try
    Store.ApplyScoped(Output, nil, FixtureCandidates);
    Assert.AreEqual<Integer>(2, Store.FileCount);
    Assert.AreEqual<Integer>(1, Length(Store.MessagesFor(FX_SUB, 24)));
    Assert.AreEqual<Integer>(1, Length(Store.MessagesFor('d:\fx\udccmain.pas', 79)));
    Assert.AreEqual<Integer>(0, Length(Store.MessagesForFile('uDccSub.pas')),
      'nach der Aufloesung nur unter dem vollen Pfad');
  finally
    Store.Free;
  end;
end;

{ ---- Laufart ---- }

procedure TTestCompilerMessageResolve.CombineRunKind_Table;
begin
  Assert.AreEqual<TCompilerRunKind>(crkBuild, CombineCompilerRunKind(crkUnknown, crkBuild));
  Assert.AreEqual<TCompilerRunKind>(crkMake, CombineCompilerRunKind(crkUnknown, crkMake));
  Assert.AreEqual<TCompilerRunKind>(crkBuild, CombineCompilerRunKind(crkBuild, crkUnknown));
  Assert.AreEqual<TCompilerRunKind>(crkBuild, CombineCompilerRunKind(crkBuild, crkBuild));
  Assert.AreEqual<TCompilerRunKind>(crkMake, CombineCompilerRunKind(crkMake, crkMake));
  Assert.AreEqual<TCompilerRunKind>(crkMake, CombineCompilerRunKind(crkBuild, crkMake),
    'Widerspruch -> das Schwaechere');
  Assert.AreEqual<TCompilerRunKind>(crkMake, CombineCompilerRunKind(crkMake, crkBuild));
  Assert.AreEqual<TCompilerRunKind>(crkUnknown, CombineCompilerRunKind(crkUnknown, crkUnknown));
end;

{ ---- Text-Hash ---- }

const
  HASH_TEXT = 'unit uDccSub;' + #13#10 + '// Z' + #$00E4 + 'hler ' + #$00DF + #13#10;

procedure TTestCompilerMessageResolve.Hash_AnsiFile_EqualsUtf8Buffer;
begin
  // ANSI der Systemcodepage - die IDE liest eine Datei ohne BOM ebenso.
  Assert.AreEqual(CompilerTextHashOfBuffer(TEncoding.UTF8.GetBytes(HASH_TEXT)),
    CompilerTextHashOfFile(TEncoding.ANSI.GetBytes(HASH_TEXT)));
end;

procedure TTestCompilerMessageResolve.Hash_Utf8BomFile_EqualsBuffer;
var
  Raw : TBytes;
begin
  Raw := TBytes.Create($EF, $BB, $BF) + TEncoding.UTF8.GetBytes(HASH_TEXT);
  Assert.AreEqual(CompilerTextHashOfBuffer(TEncoding.UTF8.GetBytes(HASH_TEXT)),
    CompilerTextHashOfFile(Raw));
  Assert.AreEqual(CompilerTextHashOfFile(TEncoding.UTF8.GetBytes(HASH_TEXT)),
    CompilerTextHashOfFile(Raw), 'UTF-8 ohne BOM gilt als UTF-8');
  Assert.AreEqual(CompilerTextHashOfBuffer(Raw),
    CompilerTextHashOfFile(Raw), 'BOM im Puffer zaehlt nicht');
end;

procedure TTestCompilerMessageResolve.Hash_Utf16File_EqualsBuffer;
var
  Raw : TBytes;
begin
  Raw := TBytes.Create($FF, $FE) + TEncoding.Unicode.GetBytes(HASH_TEXT);
  Assert.AreEqual(CompilerTextHashOfBuffer(TEncoding.UTF8.GetBytes(HASH_TEXT)),
    CompilerTextHashOfFile(Raw));
end;

procedure TTestCompilerMessageResolve.Hash_DifferentText_Differs;
begin
  Assert.AreNotEqual(CompilerTextHashOfBuffer(TEncoding.UTF8.GetBytes(HASH_TEXT)),
    CompilerTextHashOfBuffer(TEncoding.UTF8.GetBytes(HASH_TEXT + ' ')));
end;

procedure TTestCompilerMessageResolve.Hash_Empty_Stable;
begin
  Assert.AreEqual(CompilerTextHashOfBuffer(nil), CompilerTextHashOfFile(nil));
  Assert.AreNotEqual('', CompilerTextHashOfFile(nil));
end;

{ ---- Speicher: ApplyScoped, FileNames ---- }

procedure TTestCompilerMessageResolve.Scoped_Build_ForgetsOnlyScope;
var
  Store : TCompilerMessageStore;
begin
  Store := TCompilerMessageStore.Create;
  try
    Store.ApplyScoped(Run(crkMake, [Msg(B_UNIT, 1)]), nil, [B_UNIT]);
    Store.ApplyScoped(Run(crkBuild, [Msg(FX_MAIN, 16), Msg(FX_SUB, 24)]), nil,
      FixtureCandidates);
    Assert.AreEqual<Integer>(3, Store.FileCount, 'Build von fx laesst uB stehen');
    // Zweiter Build von fx meldet nur noch uDccSub.
    Store.ApplyScoped(Run(crkBuild, [Msg(FX_SUB, 29)]), nil, FixtureCandidates);
    Assert.AreEqual<Integer>(0, Length(Store.MessagesForFile(FX_MAIN)),
      'im Scope, nicht gemeldet -> vergessen');
    Assert.AreEqual<Integer>(1, Length(Store.MessagesFor(FX_SUB, 29)));
    Assert.AreEqual<Integer>(0, Length(Store.MessagesFor(FX_SUB, 24)));
    Assert.AreEqual<Integer>(1, Length(Store.MessagesForFile(B_UNIT)),
      'anderes Projekt bleibt');
  finally
    Store.Free;
  end;
end;

procedure TTestCompilerMessageResolve.Scoped_Build_ForgetsUnresolvedNames;
var
  Store : TCompilerMessageStore;
begin
  Store := TCompilerMessageStore.Create;
  try
    Store.ApplyScoped(Run(crkMake, [Msg('uLib.pas', 5), Msg(B_UNIT, 1)]), nil, nil);
    Store.ApplyScoped(Run(crkBuild, [Msg(FX_MAIN, 16)]), nil, FixtureCandidates);
    Assert.AreEqual<Integer>(0, Length(Store.MessagesForFile('uLib.pas')),
      'ohne Pfad keinem Projekt zuzuordnen -> vergessen');
    Assert.AreEqual<Integer>(1, Length(Store.MessagesForFile(B_UNIT)));
    Assert.AreEqual<Integer>(1, Length(Store.MessagesForFile(FX_MAIN)));
  finally
    Store.Free;
  end;
end;

procedure TTestCompilerMessageResolve.Scoped_Make_KeepsEverything;
var
  Store : TCompilerMessageStore;
begin
  Store := TCompilerMessageStore.Create;
  try
    Store.ApplyScoped(Run(crkBuild, [Msg(FX_MAIN, 16), Msg(FX_SUB, 24)]), nil,
      FixtureCandidates);
    Store.ApplyScoped(Run(crkMake, []), nil, FixtureCandidates);
    Assert.AreEqual<Integer>(2, Store.FileCount, 'Make ohne Meldung loescht nichts');
    Store.ApplyScoped(Run(crkMake, [Msg(FX_SUB, 29)]), nil, FixtureCandidates);
    Assert.AreEqual<Integer>(1, Length(Store.MessagesForFile(FX_MAIN)));
    Assert.AreEqual<Integer>(1, Length(Store.MessagesFor(FX_SUB, 29)),
      'Make ersetzt nur die genannte Datei');
    Assert.AreEqual<Integer>(0, Length(Store.MessagesFor(FX_SUB, 24)));
  finally
    Store.Free;
  end;
end;

procedure TTestCompilerMessageResolve.Scoped_BuildWithError_KeepsScope;
var
  Store : TCompilerMessageStore;
begin
  Store := TCompilerMessageStore.Create;
  try
    Store.ApplyScoped(Run(crkBuild, [Msg(FX_MAIN, 16), Msg(FX_SUB, 24)]), nil,
      FixtureCandidates);
    Store.ApplyScoped(Run(crkBuild, [Msg(FX_SUB, 20, cmkError)]), nil,
      FixtureCandidates);
    Assert.AreEqual<Integer>(1, Length(Store.MessagesForFile(FX_MAIN)),
      'abgebrochener Build vergisst nichts');
  finally
    Store.Free;
  end;
end;

procedure TTestCompilerMessageResolve.FileNames_Sorted;
var
  Store : TCompilerMessageStore;
  Names : TArray<string>;
begin
  Store := TCompilerMessageStore.Create;
  try
    Assert.AreEqual<Integer>(0, Length(Store.FileNames));
    Store.ApplyScoped(Run(crkMake, [Msg(FX_SUB, 24), Msg('b.pas', 1),
      Msg(FX_MAIN, 16)]), nil, nil);
    Names := Store.FileNames;
    Assert.AreEqual<Integer>(3, Length(Names));
    Assert.AreEqual('b.pas', Names[0]);
    Assert.AreEqual(FX_SUB, Names[1]);
    Assert.AreEqual(FX_MAIN, Names[2]);
  finally
    Store.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestCompilerMessageResolve);

end.
