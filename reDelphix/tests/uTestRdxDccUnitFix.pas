unit uTestRdxDccUnitFix;

// dcc E2003 mit dem Wissen von dpcc (uRdxDccUnitFix, uUnitKnowledge;
// Konzept_DpccWissensdienst_2026-12-18): eine FAKE-Quelle statt dpcc. Je
// Test: Quelle an (Install), am Ende ab (Uninstall) - die Registry ist
// prozessweit, die uebrigen dcc-Tests laufen ohne Quelle.
// Geprueft: Erkennung sprachfrei DE/EN/FR (E10), Bezeichner-Extraktion,
// Antwort-Zeilen (Vertrag V1), Kandidaten -> Menue (hoechstens 5 + Rest,
// E8), Kurzform (E7), interface/implementation je nach Zeile, Verschieben
// impl -> interface (E9), schon eingebunden -> nichts, PENDING/'#indexing'/
// leer, NONE/keine Quelle -> nichts (E4), Generation (Lampe neu rechnen),
// Fehler der Quelle -> keine Ausnahme, drei -> aus.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestRdxDccUnitFix = class
  public
    [Test] procedure QuotedIdent_GermanEnglishFrench;
    [Test] procedure QuotedIdent_Rejects;
    [Test] procedure ParseAnswer_Columns;
    [Test] procedure ParseAnswer_IndexingDupsAndJunk;
    [Test] procedure ParseAnswer_WithoutShortFormCapability;
    [Test] procedure NoSource_NoHelp;
    [Test] procedure SourceNotReady_NoHelp;
    [Test] procedure Source_ProbeAndHandles;
    [Test] procedure ImplLine_AddsToImplementationUses;
    [Test] procedure IntfLine_AddsToInterfaceUses;
    [Test] procedure IntfLine_UnitInImplementation_Move;
    [Test] procedure IntfLine_OnlyImplEntry_MoveRemovesClause;
    [Test] procedure AlreadyInInterface_NoEntry;
    [Test] procedure ImplLine_AlreadyInImplementation_NoEntry;
    [Test] procedure ShortForm_AllowedAndShortStyle;
    [Test] procedure ShortForm_NotAllowed_FullName;
    [Test] procedure ShortForm_ScopedFile_FullName;
    [Test] procedure ShortNameOfOtherScope_StillOffered;
    [Test] procedure ShortAndLongSameUnit_Once;
    [Test] procedure MoreThanFive_RestEntry;
    [Test] procedure Pending_DisabledEntry;
    [Test] procedure ReadyEmpty_DisabledEntry;
    [Test] procedure IndexingEmpty_DisabledEntry;
    [Test] procedure Indexing_HintSaysIncomplete;
    [Test] procedure AnswerNone_Nothing;
    [Test] procedure MemberAccess_NoQuery;
    [Test] procedure IdentNotOnLine_NoQuery;
    [Test] procedure ClickWaits250;
    [Test] procedure Generation_ChangesWithAvailability;
    [Test] procedure SourceRaises_NoExceptionThreeTimesOff;
    [Test] procedure ForeignLanguageText_SameFix;
  end;

{$IFNDEF FPC}
  [TestFixture]
  TTestRdxDccUnitFixDelphi = class
  public
    // Echte Zeilen des Meldungsfensters durch den Zerleger: DE und EN mit
    // Argument, FR ohne (E5) - die E2003-Hilfe ist bei allen dieselbe.
    [Test] procedure Parsed_GermanEnglishFrench_SameFix;
    // Der Kern: E2003 als fakFix mit akReplace; ohne Quelle nichts.
    [Test] procedure Core_DescribeCompilerMessage_E2003;
  end;
{$ENDIF}

implementation

uses
  System.SysUtils, System.Classes,
  uFindingActions,       // TCompilerMessageRef, Generation
  uSourcePlaces,         // TSourcePlaces
  uRdxBufferMath,        // TRdxEdit
  uUnitKnowledge,
  uRdxDccFixes,          // TRdxDccFix, Handles, HasHelp
  uRdxDccUnitFix,
  {$IFNDEF FPC}
  uRdxActionCore,        // DescribeCompilerMessage
  uCompilerMessageParse, // TryParseCompilerMessage
  {$ENDIF}
  uTestRdxTextKit;       // Join, Apply

const
  FILE_NAME = 'C:\dcc\u.pas';
  T = #9;
  NL = #13#10;
  CLASSES_ROW = 'System.Classes' + T + 'L' + T + 'class' + T + '12' + T + '1'
    + T + 'Classes';

type
  // Statt dpcc: Zustand und Antwort von aussen gesetzt.
  TFakeKnowledge = class
  public
    Ready     : Boolean;
    Gen       : Int64;
    Status    : Integer;
    Text      : string;
    ShortForm : Boolean;
    Fail      : Boolean;
    Calls     : Integer;
    LastName  : string;
    LastWait  : Cardinal;
    constructor Create;
    function State(out AGeneration: Int64): Boolean;
    procedure Query(const AFileName, AName: string; AWaitMs: Cardinal;
      out AAnswer: TUnitAnswer);
  end;

constructor TFakeKnowledge.Create;
begin
  inherited Create;
  Ready := True;
  Gen := 1;
  Status := UK_ANSWER_READY;
  ShortForm := True;
end;

function TFakeKnowledge.State(out AGeneration: Int64): Boolean;
begin
  if Fail then
    raise Exception.Create('fake state');
  AGeneration := Gen;
  Result := Ready;
end;

procedure TFakeKnowledge.Query(const AFileName, AName: string;
  AWaitMs: Cardinal; out AAnswer: TUnitAnswer);
var
  Indexing : Boolean;
begin
  Inc(Calls);
  LastName := AName;
  LastWait := AWaitMs;
  AAnswer := Default(TUnitAnswer);
  AAnswer.Status := Status;
  if Status = UK_ANSWER_READY then
  begin
    AAnswer.Units := TUnitKnowledge.ParseAnswer(Text, ShortForm, Indexing);
    AAnswer.Indexing := Indexing;
  end;
end;

var
  GFake  : TFakeKnowledge = nil;
  GToken : Integer = 0;

function Install(const AText: string): TFakeKnowledge;
begin
  GFake := TFakeKnowledge.Create;
  GFake.Text := AText;
  GToken := TUnitKnowledge.SetSource(GFake.State, GFake.Query);
  Assert.IsTrue(GToken > 0, 'SetSource');
  Result := GFake;
end;

procedure Uninstall;
begin
  TUnitKnowledge.ClearSource(GToken);
  GToken := 0;
  FreeAndNil(GFake);
end;

function E2003(ALine: Integer; const AIdent: string): TCompilerMessageRef;
begin
  Result := Default(TCompilerMessageRef);
  Result.FileName := FILE_NAME;
  Result.Line     := ALine;
  Result.Number   := 'E2003';
  Result.Text     := 'Undeclared identifier: ''' + AIdent + '''';
  // Wie der Zerleger fuer EN: Argument bekannt.
  SetLength(Result.Args, 1);
  Result.Args[0]  := AIdent;
  Result.ArgsKnown := True;
end;

function FixesOn(const ASource: string;
  const AMsg: TCompilerMessageRef): TArray<TRdxDccFix>;
var
  SL     : TStringList;
  Places : TSourcePlaces;
begin
  SL := TStringList.Create;
  Places := TSourcePlaces.Create;
  try
    SL.Text := ASource;
    Assert.IsTrue(Places.OpenSource('u.pas', ASource), 'OpenSource');
    Result := TRdxDccFixes.FixesFor(Places, SL, AMsg);
  finally
    Places.Free;
    SL.Free;
  end;
end;

function Flat(const S: string): string;
begin
  Result := StringReplace(S, #13#10, #10, [rfReplaceAll]);
end;

function HasSuffix(const S, ASuffix: string): Boolean;
begin
  Result := (Length(S) >= Length(ASuffix))
    and (Copy(S, Length(S) - Length(ASuffix) + 1, MaxInt) = ASuffix);
end;

// Eine Unit, TStringList in der Zeile 14 (implementation) bzw. 8
// (interface); AIntfUses/AImplUses die Eintraege der Klauseln.
function Src(const AIntfUses, AImplUses: string): string;
begin
  Result := Join([
    'unit u;',                                             // 1
    '',                                                    // 2
    'interface',                                           // 3
    '',                                                    // 4
    'uses',                                                // 5
    '  ' + AIntfUses + ';',                                // 6
    '',                                                    // 7
    'type TFoo = class FList: TStringList; end;',          // 8
    '',                                                    // 9
    'implementation',                                      // 10
    '',                                                    // 11
    'uses',                                                // 12
    '  ' + AImplUses + ';',                                // 13
    'procedure P; var L: TStringList; begin L := nil; end;', // 14
    '',                                                    // 15
    'end.']);                                              // 16
end;

{ TTestRdxDccUnitFix }

procedure TTestRdxDccUnitFix.QuotedIdent_GermanEnglishFrench;
begin
  Assert.AreEqual('TStringList', TUnitKnowledge.QuotedIdentOf(
    'Undeklarierter Bezeichner: ''TStringList'''), 'DE');
  Assert.AreEqual('TStringList', TUnitKnowledge.QuotedIdentOf(
    'Undeclared identifier: ''TStringList'''), 'EN');
  Assert.AreEqual('TStringList', TUnitKnowledge.QuotedIdentOf(
    'Identificateur non declare : ''TStringList'''), 'FR');
  // Apostroph im Satz: der Bezeichner am Ende zaehlt.
  Assert.AreEqual('Foo', TUnitKnowledge.QuotedIdentOf(
    'L''identificateur n''est pas declare : ''Foo'''), 'FR mit Apostroph');
  Assert.AreEqual('Type', TUnitKnowledge.QuotedIdentOf(
    'Undeclared identifier: ''&Type'''), '& faellt weg');
  Assert.AreEqual('Gr'#$00F6'sse', TUnitKnowledge.QuotedIdentOf(
    'Undeclared identifier: ''Gr'#$00F6'sse'''), 'Umlaut-Bezeichner');
end;

procedure TTestRdxDccUnitFix.QuotedIdent_Rejects;
begin
  Assert.AreEqual('', TUnitKnowledge.QuotedIdentOf('Undeclared identifier'),
    'ohne Hochkomma');
  Assert.AreEqual('', TUnitKnowledge.QuotedIdentOf(
    'Undeclared identifier: ''System.Foo'''), 'mit Punkt');
  Assert.AreEqual('', TUnitKnowledge.QuotedIdentOf(
    'Undeclared identifier: ''1abc'''), 'Ziffer vorn');
  Assert.AreEqual('', TUnitKnowledge.QuotedIdentOf(
    'Type ''A'' and ''B'' mismatch here'), 'zwei Texte, keiner am Ende');
  Assert.AreEqual('', TUnitKnowledge.QuotedIdentOf('x '''''), 'leer');
end;

procedure TTestRdxDccUnitFix.ParseAnswer_Columns;
var
  U   : TArray<TUnitCandidate>;
  Idx : Boolean;
begin
  U := TUnitKnowledge.ParseAnswer(CLASSES_ROW + NL
    + 'MyProj.Utils' + T + 'P' + T + 'routine' + T + '0' + T + '0' + T + ''
    + T + 'zukuenftige Spalte', True, Idx);
  Assert.IsFalse(Idx);
  Assert.AreEqual<Integer>(2, Length(U));
  Assert.AreEqual('System.Classes', U[0].UnitName);
  Assert.IsTrue(U[0].Origin = uoLibrary, 'L');
  Assert.AreEqual('class', U[0].Kind);
  Assert.AreEqual<Integer>(12, U[0].Usage);
  Assert.IsTrue(U[0].ShortKnown and U[0].ShortAllowed);
  Assert.AreEqual('Classes', U[0].ShortName);
  Assert.AreEqual('MyProj.Utils', U[1].UnitName);
  Assert.IsTrue(U[1].Origin = uoProject, 'P');
  Assert.IsTrue(U[1].ShortKnown and not U[1].ShortAllowed);
  Assert.AreEqual('', U[1].ShortName);
end;

procedure TTestRdxDccUnitFix.ParseAnswer_IndexingDupsAndJunk;
var
  U   : TArray<TUnitCandidate>;
  Idx : Boolean;
begin
  U := TUnitKnowledge.ParseAnswer('#indexing' + NL + '#spaeter' + NL
    + CLASSES_ROW + NL + 'system.classes' + T + 'S' + NL + 'kein Name' + T
    + 'P' + NL + '' + NL + 'Vcl.Graphics', True, Idx);
  Assert.IsTrue(Idx, '#indexing');
  Assert.AreEqual<Integer>(2, Length(U), 'Dublette und Unsinn fallen weg');
  Assert.AreEqual('System.Classes', U[0].UnitName);
  Assert.AreEqual('Vcl.Graphics', U[1].UnitName);
  Assert.IsTrue(U[1].Origin = uoUnknown);
  Assert.IsFalse(U[1].ShortKnown, 'Spalte 5 fehlt');
end;

procedure TTestRdxDccUnitFix.ParseAnswer_WithoutShortFormCapability;
var
  U   : TArray<TUnitCandidate>;
  Idx : Boolean;
begin
  U := TUnitKnowledge.ParseAnswer(CLASSES_ROW, False, Idx);
  Assert.AreEqual<Integer>(1, Length(U));
  Assert.IsFalse(U[0].ShortKnown, 'ohne Faehigkeit keine Kurzform-Spalten');
  Assert.IsFalse(U[0].ShortAllowed);
end;

procedure TTestRdxDccUnitFix.NoSource_NoHelp;
begin
  Assert.IsFalse(TUnitKnowledge.Available);
  Assert.IsFalse(TRdxDccFixes.HasHelp('E2003'), 'keine Lampe');
  Assert.IsFalse(TRdxDccFixes.Handles('E2003'));
  Assert.AreEqual<Integer>(0, Length(FixesOn(Src('System.SysUtils',
    'Vcl.Dialogs'), E2003(14, 'TStringList'))), 'kein Eintrag');
  Assert.AreEqual<Integer>(UK_ANSWER_NONE,
    TUnitKnowledge.DeclaringUnits(FILE_NAME, 'X', 0).Status);
end;

procedure TTestRdxDccUnitFix.SourceNotReady_NoHelp;
var
  F : TFakeKnowledge;
begin
  F := Install(CLASSES_ROW);
  try
    F.Ready := False;
    Assert.IsFalse(TRdxDccFixes.HasHelp('E2003'));
    Assert.AreEqual<Integer>(0, Length(FixesOn(Src('System.SysUtils',
      'Vcl.Dialogs'), E2003(14, 'TStringList'))));
    Assert.AreEqual<Integer>(0, F.Calls, 'nicht gefragt');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.Source_ProbeAndHandles;
begin
  Install(CLASSES_ROW);
  try
    Assert.IsTrue(TRdxDccFixes.HasHelp('E2003'), 'E4: Lampe ab Verfuegbarkeit');
    Assert.IsTrue(TRdxDccFixes.HasHelp('e2003'), 'Gross/Klein');
    Assert.IsTrue(TRdxDccFixes.Handles('E2003'));
    Assert.IsTrue(TRdxDccFixes.NeedsPlaces('E2003'));
    Assert.IsFalse(TRdxDccFixes.NeedsArgs('E2003'), 'E10: sprachfrei');
    Assert.IsFalse(TRdxDccFixes.HasHelp('E2004'), 'nur E2003');
  finally
    Uninstall;
  end;
  Assert.IsFalse(TRdxDccFixes.HasHelp('E2003'), 'nach dem Abmelden');
end;

procedure TTestRdxDccUnitFix.ImplLine_AddsToImplementationUses;
var
  S   : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Install(CLASSES_ROW);
  try
    S := Src('System.SysUtils', 'Vcl.Dialogs');
    F := FixesOn(S, E2003(14, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F));
    Assert.IsTrue(F[0].Enabled, F[0].Hint);
    Assert.IsFalse(F[0].MenuOnly, 'auch in der Birne');
    Assert.IsTrue(HasSuffix(F[0].Caption, ' (dcc E2003)'), F[0].Caption);
    Assert.IsTrue(Pos('System.Classes', F[0].Caption) > 0, F[0].Caption);
    Assert.IsTrue(Pos('TStringList', F[0].Hint) > 0, F[0].Hint);
    Out_ := Flat(Apply(S, F[0].Edits));
    Assert.IsTrue(Pos('uses'#10'  System.Classes, Vcl.Dialogs;', Out_) > 0, Out_);
    Assert.IsTrue(Pos('uses'#10'  System.SysUtils;', Out_) > 0,
      'interface bleibt: ' + Out_);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.IntfLine_AddsToInterfaceUses;
var
  S   : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Install(CLASSES_ROW);
  try
    S := Src('System.SysUtils', 'Vcl.Dialogs');
    F := FixesOn(S, E2003(8, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F));
    Assert.IsTrue(F[0].Enabled, F[0].Hint);
    Out_ := Flat(Apply(S, F[0].Edits));
    Assert.IsTrue(Pos('uses'#10'  System.Classes, System.SysUtils;', Out_) > 0,
      Out_);
    Assert.IsTrue(Pos('uses'#10'  Vcl.Dialogs;', Out_) > 0, Out_);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.IntfLine_UnitInImplementation_Move;
var
  S   : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Install(CLASSES_ROW);
  try
    S := Src('System.SysUtils', 'System.Classes, Vcl.Dialogs');
    F := FixesOn(S, E2003(8, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F), 'nur Verschieben (E9)');
    Assert.IsTrue(F[0].Enabled, F[0].Hint);
    Assert.IsTrue(Pos('System.Classes', F[0].Caption) > 0, F[0].Caption);
    Assert.AreEqual<Integer>(2, Length(F[0].Edits), 'oben einfuegen, unten weg');
    Out_ := Flat(Apply(S, F[0].Edits));
    Assert.IsTrue(Pos('uses'#10'  System.Classes, System.SysUtils;', Out_) > 0,
      Out_);
    Assert.IsTrue(Pos('uses'#10'  Vcl.Dialogs;', Out_) > 0, Out_);
    Assert.IsTrue(Pos('System.Classes', Copy(Out_, Pos('implementation',
      Out_), MaxInt)) = 0, 'unten weg: ' + Out_);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.IntfLine_OnlyImplEntry_MoveRemovesClause;
var
  S   : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Install(CLASSES_ROW);
  try
    S := Src('System.SysUtils', 'System.Classes');
    F := FixesOn(S, E2003(8, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F));
    Assert.IsTrue(F[0].Enabled, F[0].Hint);
    Out_ := Flat(Apply(S, F[0].Edits));
    Assert.IsTrue(Pos('uses'#10'  System.Classes, System.SysUtils;', Out_) > 0,
      Out_);
    Assert.IsTrue(Pos('System.Classes', Copy(Out_, Pos('implementation',
      Out_), MaxInt)) = 0, 'Klausel unten weg: ' + Out_);
    Assert.IsTrue(Pos('procedure P;', Out_) > 0, Out_);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.AlreadyInInterface_NoEntry;
begin
  Install(CLASSES_ROW);
  try
    // Steht die Unit schon oben, ist die Meldung veraltet (oder dpcc irrt):
    // keine Hilfe - an keiner Zeile.
    Assert.AreEqual<Integer>(0, Length(FixesOn(Src('System.Classes',
      'Vcl.Dialogs'), E2003(8, 'TStringList'))), 'interface-Zeile');
    Assert.AreEqual<Integer>(0, Length(FixesOn(Src('System.Classes',
      'Vcl.Dialogs'), E2003(14, 'TStringList'))), 'implementation-Zeile');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.ImplLine_AlreadyInImplementation_NoEntry;
begin
  Install(CLASSES_ROW);
  try
    Assert.AreEqual<Integer>(0, Length(FixesOn(Src('System.SysUtils',
      'System.Classes'), E2003(14, 'TStringList'))));
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.ShortForm_AllowedAndShortStyle;
var
  S : string;
  F : TArray<TRdxDccFix>;
begin
  Install(CLASSES_ROW);
  try
    // Die Datei schreibt kurz ('SysUtils, Dialogs') und dpcc erlaubt die
    // Kurzform: 'Classes'.
    S := Src('SysUtils', 'Dialogs');
    F := FixesOn(S, E2003(14, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F));
    Assert.IsTrue(F[0].Enabled, F[0].Hint);
    Assert.AreEqual('Classes, Dialogs', F[0].Edits[0].NewText);
    // Kurz schon da: keine Hilfe.
    Assert.AreEqual<Integer>(0, Length(FixesOn(Src('SysUtils, Classes',
      'Dialogs'), E2003(14, 'TStringList'))), 'Classes steht schon da');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.ShortForm_NotAllowed_FullName;
var
  F : TArray<TRdxDccFix>;
begin
  // Spalte 5 = 0: der Compiler uebersetzt 'Classes' im Projekt nicht.
  Install('System.Classes' + T + 'L' + T + 'class' + T + '0' + T + '0' + T);
  try
    F := FixesOn(Src('SysUtils', 'Dialogs'), E2003(14, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F));
    Assert.AreEqual('System.Classes, Dialogs', F[0].Edits[0].NewText);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.ShortForm_ScopedFile_FullName;
var
  F : TArray<TRdxDccFix>;
begin
  Install(CLASSES_ROW);
  try
    F := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'),
      E2003(14, 'TStringList'));
    Assert.AreEqual('System.Classes, Vcl.Dialogs', F[0].Edits[0].NewText,
      'die Datei schreibt Scopes');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.ShortNameOfOtherScope_StillOffered;
var
  S : string;
  F : TArray<TRdxDccFix>;
begin
  // 'Graphics' in uses ist Vcl.Graphics (Kurzform erlaubt); FMX.Graphics
  // ist damit NICHT eingebunden (5.6) - der Kandidat bleibt.
  Install('Vcl.Graphics' + T + 'L' + T + 'class' + T + '0' + T + '1' + T
    + 'Graphics' + NL + 'FMX.Graphics' + T + 'L' + T + 'class' + T + '0' + T
    + '0' + T);
  try
    S := Join(['unit u;', 'interface', 'implementation', 'uses',
      '  Graphics;', 'procedure P; var B: TBitmapX; begin end;', 'end.']);
    F := FixesOn(S, E2003(6, 'TBitmapX'));
    Assert.AreEqual<Integer>(1, Length(F), 'nur FMX.Graphics');
    Assert.IsTrue(Pos('FMX.Graphics', F[0].Caption) > 0, F[0].Caption);
    Assert.AreEqual('FMX.Graphics, Graphics', F[0].Edits[0].NewText);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.ShortAndLongSameUnit_Once;
var
  F : TArray<TRdxDccFix>;
begin
  Install(CLASSES_ROW + NL + 'Classes' + T + 'S' + T + 'class' + T + '0' + T
    + '0' + T);
  try
    F := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'),
      E2003(14, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F), 'Classes = System.Classes');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.MoreThanFive_RestEntry;
var
  Text : string;
  i    : Integer;
  F    : TArray<TRdxDccFix>;
begin
  Text := '';
  for i := 1 to 7 do
    Text := Text + 'Proj.U' + IntToStr(i) + T + 'P' + T + 'class' + T + '0'
      + T + '0' + T + NL;
  Install(Text);
  try
    F := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'),
      E2003(14, 'TStringList'));
    Assert.AreEqual<Integer>(E2003_MAX_ENTRIES + 1, Length(F), 'E8: 5 + Rest');
    for i := 0 to E2003_MAX_ENTRIES - 1 do
    begin
      Assert.IsTrue(F[i].Enabled, F[i].Hint);
      Assert.IsTrue(Pos('Proj.U' + IntToStr(i + 1), F[i].Caption) > 0,
        'Reihenfolge von dpcc: ' + F[i].Caption);
    end;
    Assert.IsFalse(F[E2003_MAX_ENTRIES].Enabled, 'Rest gesperrt');
    Assert.AreEqual<Integer>(0, Length(F[E2003_MAX_ENTRIES].Edits));
    Assert.IsTrue(Pos('2', F[E2003_MAX_ENTRIES].Caption) > 0,
      F[E2003_MAX_ENTRIES].Caption);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.Pending_DisabledEntry;
var
  Fk : TFakeKnowledge;
  F  : TArray<TRdxDccFix>;
begin
  Fk := Install('');
  try
    Fk.Status := UK_ANSWER_PENDING;
    F := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'),
      E2003(14, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F));
    Assert.IsFalse(F[0].Enabled, 'dpcc sucht noch');
    Assert.IsTrue(Pos('TStringList', F[0].Caption) > 0, F[0].Caption);
    Assert.IsTrue(HasSuffix(F[0].Caption, ' (dcc E2003)'), F[0].Caption);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.ReadyEmpty_DisabledEntry;
var
  F : TArray<TRdxDccFix>;
begin
  Install('');
  try
    F := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'),
      E2003(14, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F));
    Assert.IsFalse(F[0].Enabled, 'dpcc kennt keine Unit');
    Assert.AreNotEqual('', F[0].Hint);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.IndexingEmpty_DisabledEntry;
var
  F, G : TArray<TRdxDccFix>;
begin
  Install('#indexing');
  try
    F := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'),
      E2003(14, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F));
    Assert.IsFalse(F[0].Enabled);
    GFake.Text := '';
    G := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'),
      E2003(14, 'TStringList'));
    Assert.AreNotEqual(F[0].Caption, G[0].Caption,
      'waehrend des Aufbaus ein anderer Satz als "keine Unit"');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.Indexing_HintSaysIncomplete;
var
  F, G : TArray<TRdxDccFix>;
begin
  Install('#indexing' + NL + CLASSES_ROW);
  try
    F := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'),
      E2003(14, 'TStringList'));
    Assert.AreEqual<Integer>(1, Length(F));
    Assert.IsTrue(F[0].Enabled, 'Kandidaten trotzdem anbieten');
    GFake.Text := CLASSES_ROW;
    G := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'),
      E2003(14, 'TStringList'));
    Assert.IsTrue(Length(F[0].Hint) > Length(G[0].Hint),
      'Zusatz "Liste evtl. unvollstaendig": ' + F[0].Hint);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.AnswerNone_Nothing;
var
  Fk : TFakeKnowledge;
begin
  Fk := Install(CLASSES_ROW);
  try
    Fk.Status := UK_ANSWER_NONE;
    Assert.AreEqual<Integer>(0, Length(FixesOn(Src('System.SysUtils',
      'Vcl.Dialogs'), E2003(14, 'TStringList'))));
    Assert.AreEqual<Integer>(1, Fk.Calls, 'gefragt');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.MemberAccess_NoQuery;
var
  Fk : TFakeKnowledge;
  S  : string;
begin
  Fk := Install(CLASSES_ROW);
  try
    // 'L.Items' - ein fehlendes Mitglied, kein fehlender Import (5.2).
    S := Join(['unit u;', 'interface', 'implementation',
      'procedure P(L: TObject); begin L.Items := nil; end;', 'end.']);
    Assert.AreEqual<Integer>(0, Length(FixesOn(S, E2003(4, 'Items'))));
    Assert.AreEqual<Integer>(0, Fk.Calls, 'dpcc nicht gefragt');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.IdentNotOnLine_NoQuery;
var
  Fk : TFakeKnowledge;
begin
  Fk := Install(CLASSES_ROW);
  try
    // Zeile verrutscht bzw. nur im Kommentar: keine Hilfe.
    Assert.AreEqual<Integer>(0, Length(FixesOn(Src('System.SysUtils',
      'Vcl.Dialogs'), E2003(13, 'TStringList'))), 'nicht auf der Zeile');
    Assert.AreEqual<Integer>(0, Length(FixesOn(Join(['unit u;', 'interface',
      'implementation', 'procedure P; begin { TStringList } end;', 'end.']),
      E2003(4, 'TStringList'))), 'nur im Kommentar');
    Assert.AreEqual<Integer>(0, Fk.Calls, 'dpcc nicht gefragt');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.ClickWaits250;
var
  Fk : TFakeKnowledge;
begin
  Fk := Install(CLASSES_ROW);
  try
    FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'), E2003(14, 'TStringList'));
    Assert.AreEqual<Integer>(1, Fk.Calls);
    Assert.AreEqual<Integer>(UK_WAIT_CLICK_MS, Integer(Fk.LastWait), 'E3');
    Assert.AreEqual<Integer>(250, UK_WAIT_CLICK_MS);
    Assert.AreEqual('TStringList', Fk.LastName);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.Generation_ChangesWithAvailability;
var
  Fk     : TFakeKnowledge;
  G0, G1 : Integer;
begin
  G0 := TFindingActions.Generation;
  Fk := Install(CLASSES_ROW);
  try
    Assert.IsTrue(G0 <> TFindingActions.Generation, 'Anmelden');
    TUnitKnowledge.Available;
    G1 := TFindingActions.Generation;
    TUnitKnowledge.Available;
    Assert.AreEqual<Integer>(G1, TFindingActions.Generation, 'nichts geaendert');
    Fk.Ready := False;
    TUnitKnowledge.Available;
    Assert.IsTrue(G1 <> TFindingActions.Generation, 'dpcc weg');
    G1 := TFindingActions.Generation;
    Fk.Ready := True;
    TUnitKnowledge.Available;
    Assert.IsTrue(G1 <> TFindingActions.Generation, 'dpcc wieder da');
    G1 := TFindingActions.Generation;
    Fk.Gen := 7;
    TUnitKnowledge.Available;
    Assert.IsTrue(G1 <> TFindingActions.Generation, 'Index neu');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.SourceRaises_NoExceptionThreeTimesOff;
var
  Fk : TFakeKnowledge;
  i  : Integer;
begin
  Fk := Install(CLASSES_ROW);
  try
    Fk.Fail := True;
    for i := 1 to UK_FAIL_LIMIT - 1 do
      Assert.IsFalse(TUnitKnowledge.Available, 'Fehler zaehlt als nein');
    Assert.IsFalse(TUnitKnowledge.DisabledByFailures, 'noch nicht aus');
    Fk.Fail := False;
    Assert.IsTrue(TUnitKnowledge.Available, 'wieder da');
    Fk.Fail := True;
    Assert.IsFalse(TUnitKnowledge.Available);
    Assert.IsTrue(TUnitKnowledge.DisabledByFailures, 'drei in fuenf Minuten');
    Fk.Fail := False;
    Assert.IsFalse(TUnitKnowledge.Available, 'aus bis zur neuen Anmeldung');
    Assert.AreEqual<Integer>(0, Length(FixesOn(Src('System.SysUtils',
      'Vcl.Dialogs'), E2003(14, 'TStringList'))), 'keine Hilfe, keine Ausnahme');
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFix.ForeignLanguageText_SameFix;
var
  M    : TCompilerMessageRef;
  F, G : TArray<TRdxDccFix>;
begin
  Install(CLASSES_ROW);
  try
    F := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'),
      E2003(14, 'TStringList'));
    // Franzoesisch: der Zerleger liefert keine Argumente (E5) - E2003
    // liest den Bezeichner sprachfrei aus dem Text (E10).
    M := E2003(14, 'TStringList');
    M.Text := 'Identificateur non declare : ''TStringList''';
    M.Args := nil;
    M.ArgsKnown := False;
    G := FixesOn(Src('System.SysUtils', 'Vcl.Dialogs'), M);
    Assert.AreEqual<Integer>(1, Length(G));
    Assert.AreEqual(F[0].Edits[0].NewText, G[0].Edits[0].NewText);
  finally
    Uninstall;
  end;
end;

{$IFNDEF FPC}

{ TTestRdxDccUnitFixDelphi }

function RefOfLine(const ALine: string; ALineNo: Integer): TCompilerMessageRef;
var
  M : TCompilerMessage;
begin
  Assert.IsTrue(TryParseCompilerMessage(ALine, M), ALine);
  Result := Default(TCompilerMessageRef);
  Result.FileName  := FILE_NAME;
  Result.Line      := ALineNo;
  Result.Number    := M.Number;
  Result.Text      := M.Text;
  Result.Args      := M.Args;
  Result.ArgsKnown := M.Lang in [cmlGerman, cmlEnglish];
end;

procedure TTestRdxDccUnitFixDelphi.Parsed_GermanEnglishFrench_SameFix;
var
  S          : string;
  De, En, Fr : TArray<TRdxDccFix>;
begin
  Install(CLASSES_ROW);
  try
    S := Src('System.SysUtils', 'Vcl.Dialogs');
    De := FixesOn(S, RefOfLine('[dcc32 Fehler] u.pas(14): E2003 '
      + 'Undeklarierter Bezeichner: ''TStringList''', 14));
    En := FixesOn(S, RefOfLine('[dcc32 Error] u.pas(14): E2003 '
      + 'Undeclared identifier: ''TStringList''', 14));
    Fr := FixesOn(S, RefOfLine('[dcc32 Erreur] u.pas(14): E2003 '
      + 'Identificateur non d'#$00E9'clar'#$00E9' : ''TStringList''', 14));
    Assert.AreEqual<Integer>(1, Length(De), 'DE');
    Assert.AreEqual<Integer>(1, Length(En), 'EN');
    Assert.AreEqual<Integer>(1, Length(Fr), 'FR (E10)');
    Assert.AreEqual(De[0].Edits[0].NewText, En[0].Edits[0].NewText);
    Assert.AreEqual(De[0].Edits[0].NewText, Fr[0].Edits[0].NewText);
    Assert.AreEqual('System.Classes, Vcl.Dialogs', De[0].Edits[0].NewText);
  finally
    Uninstall;
  end;
end;

procedure TTestRdxDccUnitFixDelphi.Core_DescribeCompilerMessage_E2003;
var
  Core : TRdxActionCore;
  SL   : TStringList;
  S    : string;
  Es   : TArray<TRdxActionEntry>;
begin
  S := Src('System.SysUtils', 'System.Classes, Vcl.Dialogs');
  Core := TRdxActionCore.Create(nil);
  SL := TStringList.Create;
  try
    Core.Logging := False;
    SL.Text := S;
    Es := Core.DescribeCompilerMessage(E2003(8, 'TStringList'), SL, txBuffer, S);
    Assert.AreEqual<Integer>(0, Length(Es), 'ohne Quelle nichts');
    Install(CLASSES_ROW);
    try
      Es := Core.DescribeCompilerMessage(E2003(8, 'TStringList'), SL,
        txBuffer, S);
      Assert.AreEqual<Integer>(1, Length(Es), 'Verschieben');
      Assert.IsTrue(Es[0].Kind = fakFix, 'Birne');
      Assert.IsTrue(Es[0].Enabled and Es[0].HasAction, Es[0].Hint);
      Assert.IsTrue(Es[0].Action.Kind = akReplace);
      Assert.AreEqual<Integer>(2, Length(Es[0].Action.Edits));
      Assert.AreEqual(FILE_NAME, Es[0].Action.FileName);
    finally
      Uninstall;
    end;
  finally
    SL.Free;
    Core.Free;
  end;
end;

{$ENDIF}

initialization
  TDUnitX.RegisterTestFixture(TTestRdxDccUnitFix);
  {$IFNDEF FPC}
  TDUnitX.RegisterTestFixture(TTestRdxDccUnitFixDelphi);
  {$ENDIF}

end.
