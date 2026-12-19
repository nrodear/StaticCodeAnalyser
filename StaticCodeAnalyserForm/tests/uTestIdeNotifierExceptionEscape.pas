unit uTestIdeNotifierExceptionEscape;

// Tests fuer SCA219 IdeNotifierExceptionEscape (uIdeNotifierExceptionEscape,
// Konzept_SCA219_220_2026-12-19). Der Anlass-Fall (ein IDE-Plugin las im
// Compile-Notifier eine Logdatei streng als UTF-8) ist als eigener Nachbau
// hinterlegt - nicht die Fremddatei. Positiv-Faelle pruefen Art, Zeile (aus
// dem SRC abgeleitet) und den Meldetext, nie nur eine Anzahl.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestIdeNotifierExceptionEscape = class
  public
    [Test] procedure BuildLogRemake_FiveCallbacksReported;
    [Test] procedure BuildLogRemake_MessageNamesInterfaceAndCall;
    [Test] procedure IdeNotifier_AfterCompile_Reported;
    [Test] procedure TryFinallyOnly_Reported;
    [Test] procedure RaiseInHandler_Reported;
    [Test] procedure OnSpecificExceptionOnly_Reported;
    [Test] procedure DerivedFromNotifierClassInUnit_Reported;
    [Test] procedure CodeEditorEvents_ToolsApiEditorUses_Reported;
    [Test] procedure QualifiedInterface_Reported;
    [Test] procedure ConstructorInAssignment_Reported;
    [Test] procedure CallInCondition_Reported;
    [Test] procedure CodeAfterGuardedBlock_Reported;
  end;

  [TestFixture]
  TTestIdeNotifierExceptionEscapeNeg = class
  public
    [Test] procedure NoToolsApiUses_NoFinding;
    [Test] procedure OuterTryExcept_NoFinding;
    [Test] procedure TryFinallyInsideTryExcept_NoFinding;
    [Test] procedure OnExceptionWithElse_NoFinding;
    [Test] procedure AssignmentsAndIntrinsicsOnly_NoFinding;
    [Test] procedure InheritedOnly_NoFinding;
    [Test] procedure CallInComment_NoFinding;
    [Test] procedure NonCallbackMethod_NoFinding;
    [Test] procedure ClassWithoutNotifierInterface_NoFinding;
    [Test] procedure CastAndStringLiteral_NoFinding;
    [Test] procedure ReRaiseOfSpecificClass_NoFinding;
    [Test] procedure CalleeInUnitGuarded_NoFinding;
  end;

  [TestFixture]
  TTestIdeNotifierExceptionEscapeFacts = class
  public
    [Test] procedure CallbacksOf_IncludeParentInterfaces;
    [Test] procedure CallbacksOf_UnknownInterface_Empty;
    [Test] procedure ExprCanRaise_Cases;
  end;

implementation

uses
  System.SysUtils, System.Generics.Collections,
  uSCAConsts, uMethodd12, uIdeNotifierExceptionEscape,
  uTestFindingHelper;

const
  NL = #13#10;

// Nachbau des Anlass-Falls: Klasse mit IOTAToolsFilterNotifier +
// IOTACompileNotifier, Lesen der Logdatei ohne try in einer Hilfsmethode.
function BuildLogRemake: string;
begin
  Result :=
    'unit BuildLogRemake;' + NL +
    'interface' + NL +
    'uses System.SysUtils, System.Classes, ToolsAPI;' + NL +
    'type' + NL +
    '  TBuildCapture = class(TInterfacedObject, IOTAToolsFilterNotifier, IOTACompileNotifier)' + NL +
    '  private' + NL +
    '    FLines: TStringList;' + NL +
    '    FFilterIdx: Integer;' + NL +
    '    FCompileIdx: Integer;' + NL +
    '    FInGroupBuild: Boolean;' + NL +
    '    procedure CollectProjectDirs;' + NL +
    '  public' + NL +
    '    procedure ScanForLogFile;' + NL +
    '    procedure AfterSave;' + NL +
    '    procedure BeforeSave;' + NL +
    '    procedure Destroyed;' + NL +
    '    procedure Modified;' + NL +
    '    procedure Filter(FileName: string; ErrorCode: Integer; StdOut, StdError: TStrings);' + NL +
    '    function GetFilterName: string;' + NL +
    '    procedure ProjectCompileStarted(const Project: IOTAProject; Mode: TOTACompileMode);' + NL +
    '    procedure ProjectCompileFinished(const Project: IOTAProject; Result: TOTACompileResult);' + NL +
    '    procedure ProjectGroupCompileStarted(Mode: TOTACompileMode);' + NL +
    '    procedure ProjectGroupCompileFinished(Result: TOTACompileResult);' + NL +
    '  end;' + NL +
    'implementation' + NL +
    'procedure TBuildCapture.CollectProjectDirs;' + NL +
    'begin' + NL +
    'end;' + NL +
    'procedure TBuildCapture.ScanForLogFile;' + NL +
    'begin' + NL +
    '  FLines.LoadFromFile(''x.log'', TEncoding.UTF8);' + NL +
    'end;' + NL +
    'procedure TBuildCapture.AfterSave;  begin end;' + NL +
    'procedure TBuildCapture.BeforeSave; begin end;' + NL +
    'procedure TBuildCapture.Modified;   begin end;' + NL +
    'procedure TBuildCapture.Destroyed;' + NL +
    'begin' + NL +
    '  FFilterIdx  := -1;' + NL +
    '  FCompileIdx := -1;' + NL +
    'end;' + NL +
    'procedure TBuildCapture.Filter(FileName: string; ErrorCode: Integer; StdOut, StdError: TStrings);' + NL +
    'begin' + NL +
    '  if Assigned(StdOut) then FLines.AddStrings(StdOut);' + NL +
    'end;' + NL +
    'function TBuildCapture.GetFilterName: string;' + NL +
    'begin' + NL +
    '  Result := Format(''%s'', [''BuildLog'']);' + NL +
    'end;' + NL +
    'procedure TBuildCapture.ProjectGroupCompileStarted(Mode: TOTACompileMode);' + NL +
    'begin' + NL +
    '  FInGroupBuild := True;' + NL +
    '  FLines.Clear;' + NL +
    '  CollectProjectDirs;' + NL +
    'end;' + NL +
    'procedure TBuildCapture.ProjectGroupCompileFinished(Result: TOTACompileResult);' + NL +
    'begin' + NL +
    '  if FLines.Count = 0 then' + NL +
    '    ScanForLogFile;' + NL +
    '  FInGroupBuild := False;' + NL +
    'end;' + NL +
    'procedure TBuildCapture.ProjectCompileStarted(const Project: IOTAProject; Mode: TOTACompileMode);' + NL +
    'begin' + NL +
    '  if not FInGroupBuild then' + NL +
    '  begin' + NL +
    '    FLines.Clear;' + NL +
    '    CollectProjectDirs;' + NL +
    '  end;' + NL +
    'end;' + NL +
    'procedure TBuildCapture.ProjectCompileFinished(const Project: IOTAProject; Result: TOTACompileResult);' + NL +
    'begin' + NL +
    '  if not FInGroupBuild then' + NL +
    '  begin' + NL +
    '    if FLines.Count = 0 then' + NL +
    '      ScanForLogFile;' + NL +
    '  end;' + NL +
    'end;' + NL +
    'end.';
end;

// IDE-Notifier-Unit mit einer Methode AfterCompile; ABody ist ihr Rumpf.
// Helper ruft eine fremde Routine und kann damit werfen.
function IdeSrc(const AUses, AParents, ABody: string): string;
begin
  Result :=
    'unit t;' + NL +
    'interface' + NL +
    'uses ' + AUses + ';' + NL +
    'type' + NL +
    '  TMyNotifier = class(' + AParents + ')' + NL +
    '    procedure AfterCompile(Succeeded: Boolean);' + NL +
    '    procedure Helper;' + NL +
    '  end;' + NL +
    'implementation' + NL +
    'procedure TMyNotifier.Helper;' + NL +
    'begin' + NL +
    '  DoWork;' + NL +
    'end;' + NL +
    'procedure TMyNotifier.AfterCompile(Succeeded: Boolean);' + NL +
    'begin' + NL +
    ABody +
    'end;' + NL +
    'end.';
end;

function StdSrc(const ABody: string): string;
begin
  Result := IdeSrc('System.SysUtils, ToolsAPI', 'TNotifierObject, IOTAIDENotifier', ABody);
end;

const
  AFTER_COMPILE = 'procedure TMyNotifier.AfterCompile';

function HasAt(F: TObjectList<TLeakFinding>; const ALine: string): Boolean;
var
  X : TLeakFinding;
begin
  for X in F do
    if (X.Kind = fkIdeNotifierExceptionEscape) and (X.LineNumber = ALine) then
      Exit(True);
  Result := False;
end;

procedure AssertOneAt(const ASrc, AMarker, AWhy: string);
var
  F : TObjectList<TLeakFinding>;
begin
  F := TFindingHelper.FindingsOf(ASrc);
  try
    Assert.AreEqual<Integer>(1, TFindingHelper.Count(F, fkIdeNotifierExceptionEscape),
      AWhy + ': genau ein SCA219-Fund');
    Assert.AreEqual(TFindingHelper.LineOf(ASrc, AMarker),
      TFindingHelper.FirstOf(F, fkIdeNotifierExceptionEscape).LineNumber,
      AWhy + ': Fund am Methodenkopf');
  finally
    F.Free;
  end;
end;

procedure AssertNone(const ASrc, AWhy: string);
var
  F : TObjectList<TLeakFinding>;
begin
  F := TFindingHelper.FindingsOf(ASrc);
  try
    Assert.AreEqual<Integer>(0, TFindingHelper.Count(F, fkIdeNotifierExceptionEscape),
      AWhy);
  finally
    F.Free;
  end;
end;

{ TTestIdeNotifierExceptionEscape }

procedure TTestIdeNotifierExceptionEscape.BuildLogRemake_FiveCallbacksReported;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
begin
  Src := BuildLogRemake;
  F := TFindingHelper.FindingsOf(Src);
  try
    Assert.AreEqual<Integer>(5, TFindingHelper.Count(F, fkIdeNotifierExceptionEscape),
      'Filter + vier Compile-Callbacks');
    Assert.IsTrue(HasAt(F, TFindingHelper.LineOf(Src, 'TBuildCapture.Filter(')), 'Filter');
    Assert.IsTrue(HasAt(F, TFindingHelper.LineOf(Src, 'TBuildCapture.ProjectGroupCompileStarted')), 'GroupStarted');
    Assert.IsTrue(HasAt(F, TFindingHelper.LineOf(Src, 'TBuildCapture.ProjectGroupCompileFinished')), 'GroupFinished');
    Assert.IsTrue(HasAt(F, TFindingHelper.LineOf(Src, 'TBuildCapture.ProjectCompileStarted')), 'Started');
    Assert.IsTrue(HasAt(F, TFindingHelper.LineOf(Src, 'TBuildCapture.ProjectCompileFinished')), 'Finished');
    // Leerer Rumpf, nur Zuweisungen, Getter und Nicht-Callbacks: kein Fund.
    Assert.IsFalse(HasAt(F, TFindingHelper.LineOf(Src, 'TBuildCapture.AfterSave')), 'AfterSave leer');
    Assert.IsFalse(HasAt(F, TFindingHelper.LineOf(Src, 'TBuildCapture.Destroyed')), 'Destroyed nur Zuweisungen');
    Assert.IsFalse(HasAt(F, TFindingHelper.LineOf(Src, 'TBuildCapture.GetFilterName')), 'Getter');
    Assert.IsFalse(HasAt(F, TFindingHelper.LineOf(Src, 'TBuildCapture.ScanForLogFile')), 'kein Callback');
  finally
    F.Free;
  end;
end;

procedure TTestIdeNotifierExceptionEscape.BuildLogRemake_MessageNamesInterfaceAndCall;
var
  Src : string;
  F   : TObjectList<TLeakFinding>;
  X   : TLeakFinding;
  Msg : string;
begin
  Src := BuildLogRemake;
  F := TFindingHelper.FindingsOf(Src);
  try
    Msg := '';
    for X in F do
      if (X.Kind = fkIdeNotifierExceptionEscape) and
         (X.LineNumber = TFindingHelper.LineOf(Src, 'TBuildCapture.ProjectCompileFinished')) then
        Msg := X.Message;
    Assert.Contains(Msg, '(IOTACompileNotifier)', 'Interface des Callbacks');
    Assert.Contains(Msg, 'call ScanForLogFile', 'erste ungeschuetzte Stelle');
    Assert.Contains(Msg, 'try..except', 'Abhilfe');
  finally
    F.Free;
  end;
end;

procedure TTestIdeNotifierExceptionEscape.IdeNotifier_AfterCompile_Reported;
begin
  AssertOneAt(StdSrc('  Helper;' + NL), AFTER_COMPILE, 'Prozeduraufruf');
end;

procedure TTestIdeNotifierExceptionEscape.TryFinallyOnly_Reported;
begin
  AssertOneAt(StdSrc(
    '  try' + NL +
    '    Helper;' + NL +
    '  finally' + NL +
    '    Succeeded := False;' + NL +
    '  end;' + NL), AFTER_COMPILE, 'try..finally schuetzt nicht');
end;

procedure TTestIdeNotifierExceptionEscape.RaiseInHandler_Reported;
begin
  AssertOneAt(StdSrc(
    '  try' + NL +
    '    Helper;' + NL +
    '  except' + NL +
    '    on E: Exception do' + NL +
    '      raise;' + NL +
    '  end;' + NL), AFTER_COMPILE, 'raise im Handler laesst heraus');
end;

procedure TTestIdeNotifierExceptionEscape.OnSpecificExceptionOnly_Reported;
begin
  AssertOneAt(StdSrc(
    '  try' + NL +
    '    Helper;' + NL +
    '  except' + NL +
    '    on E: EFOpenError do' + NL +
    '      Succeeded := False;' + NL +
    '  end;' + NL), AFTER_COMPILE, 'on EFOpenError faengt EEncodingError nicht');
end;

procedure TTestIdeNotifierExceptionEscape.DerivedFromNotifierClassInUnit_Reported;
var
  Src : string;
begin
  Src :=
    'unit t;' + NL +
    'interface' + NL +
    'uses ToolsAPI;' + NL +
    'type' + NL +
    '  TBase = class(TNotifierObject, IOTAIDENotifier50)' + NL +
    '  end;' + NL +
    '  TDerived = class(TBase)' + NL +
    '    procedure BeforeCompile(const Project: IOTAProject; var Cancel: Boolean);' + NL +
    '  end;' + NL +
    'implementation' + NL +
    'procedure TDerived.BeforeCompile(const Project: IOTAProject; var Cancel: Boolean);' + NL +
    'begin' + NL +
    '  Project.Save(False, True);' + NL +
    'end;' + NL +
    'end.';
  AssertOneAt(Src, 'procedure TDerived.BeforeCompile', 'Nachfahr einer Notifier-Klasse der Unit');
end;

procedure TTestIdeNotifierExceptionEscape.CodeEditorEvents_ToolsApiEditorUses_Reported;
var
  Src : string;
begin
  Src :=
    'unit t;' + NL +
    'interface' + NL +
    'uses ToolsAPI.Editor;' + NL +
    'type' + NL +
    '  TPainter = class(TInterfacedObject, INTACodeEditorEvents370)' + NL +
    '    procedure PaintGutter(const Rect: TRect; const Stage: TPaintGutterStage);' + NL +
    '  end;' + NL +
    'implementation' + NL +
    'procedure TPainter.PaintGutter(const Rect: TRect; const Stage: TPaintGutterStage);' + NL +
    'begin' + NL +
    '  DrawBulb(Rect);' + NL +
    'end;' + NL +
    'end.';
  AssertOneAt(Src, 'procedure TPainter.PaintGutter', 'PaintGutter ueber Eltern-Interface');
end;

procedure TTestIdeNotifierExceptionEscape.QualifiedInterface_Reported;
begin
  AssertOneAt(IdeSrc('ToolsAPI', 'TNotifierObject, ToolsAPI.IOTAIDENotifier80',
    '  Helper;' + NL), AFTER_COMPILE, 'qualifiziertes Interface');
end;

procedure TTestIdeNotifierExceptionEscape.ConstructorInAssignment_Reported;
begin
  AssertOneAt(StdSrc('  FList := TStringList.Create;' + NL), AFTER_COMPILE,
    'Konstruktor ohne Klammern');
end;

procedure TTestIdeNotifierExceptionEscape.CallInCondition_Reported;
begin
  AssertOneAt(StdSrc(
    '  if FileExists(''a.log'') then' + NL +
    '    Succeeded := False;' + NL), AFTER_COMPILE, 'Funktionsaufruf in der Bedingung');
end;

procedure TTestIdeNotifierExceptionEscape.CodeAfterGuardedBlock_Reported;
begin
  AssertOneAt(StdSrc(
    '  try' + NL +
    '    Helper;' + NL +
    '  except' + NL +
    '  end;' + NL +
    '  Helper;' + NL), AFTER_COMPILE, 'Aufruf hinter dem try..except');
end;

{ TTestIdeNotifierExceptionEscapeNeg }

procedure TTestIdeNotifierExceptionEscapeNeg.NoToolsApiUses_NoFinding;
begin
  AssertNone(IdeSrc('System.SysUtils', 'TNotifierObject, IOTAIDENotifier',
    '  Helper;' + NL), 'ohne ToolsAPI im uses kein IDE-Callback');
end;

procedure TTestIdeNotifierExceptionEscapeNeg.OuterTryExcept_NoFinding;
begin
  AssertNone(StdSrc(
    '  try' + NL +
    '    Helper;' + NL +
    '    raise Exception.Create(''x'');' + NL +
    '  except' + NL +
    '    on E: Exception do' + NL +
    '      LogToMessages(E.Message);' + NL +
    '  end;' + NL), 'aeusseres try..except mit on Exception');
end;

procedure TTestIdeNotifierExceptionEscapeNeg.TryFinallyInsideTryExcept_NoFinding;
begin
  AssertNone(StdSrc(
    '  try' + NL +
    '    FList := TStringList.Create;' + NL +
    '    try' + NL +
    '      FList.LoadFromFile(''a.log'', TEncoding.UTF8);' + NL +
    '    finally' + NL +
    '      FList.Free;' + NL +
    '    end;' + NL +
    '  except' + NL +
    '    Succeeded := False;' + NL +
    '  end;' + NL), 'try..finally verschachtelt im try..except');
end;

procedure TTestIdeNotifierExceptionEscapeNeg.OnExceptionWithElse_NoFinding;
begin
  AssertNone(StdSrc(
    '  try' + NL +
    '    Helper;' + NL +
    '  except' + NL +
    '    on E: EAbort do' + NL +
    '      Succeeded := False;' + NL +
    '  else' + NL +
    '    Succeeded := True;' + NL +
    '  end;' + NL), 'else-Zweig faengt den Rest');
end;

procedure TTestIdeNotifierExceptionEscapeNeg.AssignmentsAndIntrinsicsOnly_NoFinding;
begin
  AssertNone(StdSrc(
    '  FIndex := -1;' + NL +
    '  Inc(FCount);' + NL +
    '  if Assigned(FList) and (Length(FName) > 0) then' + NL +
    '    FreeAndNil(FList);' + NL +
    '  FDone := not (FCount > 0);' + NL), 'Zuweisungen und Intrinsics');
end;

procedure TTestIdeNotifierExceptionEscapeNeg.InheritedOnly_NoFinding;
begin
  AssertNone(StdSrc('  inherited;' + NL), 'nur inherited');
end;

procedure TTestIdeNotifierExceptionEscapeNeg.CallInComment_NoFinding;
begin
  AssertNone(StdSrc(
    '  // Helper; ScanForLogFile;' + NL +
    '  { FLines.LoadFromFile(''a.log'', TEncoding.UTF8); }' + NL +
    '  FIndex := 0;' + NL), 'Kommentare zaehlen nie als Code');
end;

procedure TTestIdeNotifierExceptionEscapeNeg.NonCallbackMethod_NoFinding;
var
  Src : string;
begin
  // Helper ist kein Callback, sein Rumpf (DoWork) wird nicht gemeldet.
  Src := StdSrc('  FIndex := 0;' + NL);
  AssertNone(Src, 'Methode ohne Callback-Namen');
end;

procedure TTestIdeNotifierExceptionEscapeNeg.ClassWithoutNotifierInterface_NoFinding;
begin
  AssertNone(IdeSrc('ToolsAPI', 'TNotifierObject, IOTAWizard', '  Helper;' + NL),
    'IOTAWizard ist kein Notifier der Tabelle');
end;

procedure TTestIdeNotifierExceptionEscapeNeg.CastAndStringLiteral_NoFinding;
begin
  AssertNone(StdSrc(
    '  FObj := TObject(FPtr);' + NL +
    '  FIntf := IOTAProject(FRaw);' + NL +
    '  FName := ''Helper(1) as X'';' + NL), 'Typumwandlung und Literal');
end;

// Muster des eigenen Plugins: EAbort/EStackExhausted bewusst durchreichen,
// alles andere loggen.
procedure TTestIdeNotifierExceptionEscapeNeg.ReRaiseOfSpecificClass_NoFinding;
begin
  AssertNone(StdSrc(
    '  try' + NL +
    '    Helper;' + NL +
    '  except' + NL +
    '    on EStackExhausted do raise;' + NL +
    '    on EAbort do raise;' + NL +
    '    on E: Exception do' + NL +
    '      LogToMessages(E.Message);' + NL +
    '  end;' + NL), 'raise nur fuer bestimmte Klassen');
end;

// Callback ruft XxxCore derselben Unit, das selbst alles faengt.
procedure TTestIdeNotifierExceptionEscapeNeg.CalleeInUnitGuarded_NoFinding;
var
  Src : string;
begin
  Src :=
    'unit t;' + NL +
    'interface' + NL +
    'uses ToolsAPI;' + NL +
    'type' + NL +
    '  TMyNotifier = class(TNotifierObject, IOTAIDENotifier)' + NL +
    '    procedure AfterCompile(Succeeded: Boolean);' + NL +
    '    procedure AfterCompileCore(Succeeded: Boolean);' + NL +
    '  end;' + NL +
    'implementation' + NL +
    'procedure TMyNotifier.AfterCompileCore(Succeeded: Boolean);' + NL +
    'begin' + NL +
    '  try' + NL +
    '    DoWork;' + NL +
    '  except' + NL +
    '    on E: Exception do LogToMessages(E.Message);' + NL +
    '  end;' + NL +
    'end;' + NL +
    'procedure TMyNotifier.AfterCompile(Succeeded: Boolean);' + NL +
    'begin' + NL +
    '  AfterCompileCore(Succeeded);' + NL +
    '  Self.AfterCompileCore(not Succeeded);' + NL +
    'end;' + NL +
    'end.';
  AssertNone(Src, 'Aufruf einer geschuetzten Routine der Unit');
  // Gegenprobe: ohne das try..except im Core ist der Callback ein Fund.
  Src := StringReplace(Src, '  try' + NL + '    DoWork;' + NL + '  except' + NL +
    '    on E: Exception do LogToMessages(E.Message);' + NL + '  end;' + NL,
    '  DoWork;' + NL, []);
  AssertOneAt(Src, 'procedure TMyNotifier.AfterCompile(', 'Core ohne Schutz');
end;

{ TTestIdeNotifierExceptionEscapeFacts }

procedure TTestIdeNotifierExceptionEscapeFacts.CallbacksOf_IncludeParentInterfaces;
var
  Cbs : string;
begin
  Cbs := NotifierCallbacksOf('IOTAIDENotifier80');
  Assert.Contains(Cbs, ';aftercompile;', 'eigener Callback');
  Assert.Contains(Cbs, ';filenotification;', 'von IOTAIDENotifier');
  Assert.Contains(Cbs, ';destroyed;', 'von IOTANotifier');
  Cbs := NotifierCallbacksOf('IOTACompileNotifier');
  Assert.Contains(Cbs, ';projectcompilefinished;', 'Compile-Callback');
  Assert.DoesNotContain(Cbs, ';destroyed;', 'IOTACompileNotifier erbt nicht von IOTANotifier');
end;

procedure TTestIdeNotifierExceptionEscapeFacts.CallbacksOf_UnknownInterface_Empty;
begin
  Assert.AreEqual('', NotifierCallbacksOf('IOTAWizard'), 'kein Notifier der Tabelle');
  Assert.AreEqual('', NotifierCallbacksOf(''), 'leer');
end;

procedure TTestIdeNotifierExceptionEscapeFacts.ExprCanRaise_Cases;
var
  What : string;
begin
  Assert.IsTrue(ExprCanRaise('Format(''%d'',[X])', What), 'Format');
  Assert.AreEqual('call Format', What);
  Assert.IsTrue(ExprCanRaise('Obj . Load ( F )', What), 'Bedingungsform mit Leerzeichen');
  Assert.IsTrue(ExprCanRaise('TStringList.Create', What), 'Konstruktor');
  Assert.IsTrue(ExprCanRaise('Intf as IOTAProject', What), 'as');
  Assert.IsFalse(ExprCanRaise('Assigned ( X ) and not ( Y > 0 )', What), 'Intrinsics/Schluesselwoerter');
  Assert.IsFalse(ExprCanRaise('TObject(P)', What), 'Typumwandlung');
  Assert.IsFalse(ExprCanRaise('''Foo(1) as Bar''', What), 'Literal');
  Assert.IsFalse(ExprCanRaise('FCount + 1', What), 'Arithmetik');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestIdeNotifierExceptionEscape);
  TDUnitX.RegisterTestFixture(TTestIdeNotifierExceptionEscapeNeg);
  TDUnitX.RegisterTestFixture(TTestIdeNotifierExceptionEscapeFacts);

end.
