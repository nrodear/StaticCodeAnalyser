unit uTestRdxDccFixes;

// Editorhilfen zu Compiler-Meldungen (uRdxDccFixes, Stufe 4): die Planer
// auf Text, ohne IDE. H2443 (Unit am Anfang der uses-Klausel des
// Abschnitts, Entscheid E9), H2164 (Adapter auf den SCA053-Planer), die
// $WARN-Tabelle (E7), Sprache ohne Argumente (E5) und der Abgleich gleicher
// Ersetzungen (E4, EditsKey). Kein TLeakFinding - der Kanal kennt keinen
// (E3).

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestRdxDccFixes = class
  public
    [Test] procedure H2443_Implementation_UnitFirstInClause;
    [Test] procedure H2443_Interface_UnitFirstInInterfaceClause;
    [Test] procedure H2443_ImplementationWithoutClause_NewClause;
    [Test] procedure H2443_UnitAlreadyThere_NoFix;
    [Test] procedure H2443_UnitAlreadyThereInOtherSection_NoFix;
    [Test] procedure H2443_ForeignLanguage_NoFix;
    [Test] procedure H2443_LineWithoutFunction_Disabled;
    [Test] procedure H2443_ArgNotAUnitName_NoFix;
    [Test] procedure H2164_RemovesDeclaration;
    [Test] procedure H2164_ForeignLanguage_NoFix;
    [Test] procedure Stale_NoFix;
    [Test] procedure UnknownNumber_NoFix;
    [Test] procedure WarnTable_Consistent;
    [Test] procedure WarnTable_HintsAndRowsNotInside;
    [Test] procedure Suppress_WrapsLine_MenuOnly;
    [Test] procedure Suppress_ForeignLanguage_StillOffered;
    [Test] procedure Suppress_EmptyLine_Disabled;
    [Test] procedure Captions_NameOrigin;
    [Test] procedure Rows_Consistent;
  end;

{$IFNDEF FPC}
  [TestFixture]
  TTestRdxDccFixesDelphi = class
  public
    // E4: dieselbe Ersetzung aus SCA053 und dcc H2164 hat denselben
    // Schluessel - das Menue zeigt sie einmal.
    [Test] procedure Dedup_SameEditAsSca053_SameKey;
    [Test] procedure Dedup_OtherEdit_OtherKey;
    [Test] procedure FindingActionOf_SetsEditKeyOnlyForReplace;
    // Der Kern: Art fakFix fuer die Hilfe, fakRefactor fuer das
    // Unterdruecken, Aktion akReplace auf die Datei der Meldung.
    [Test] procedure Core_DescribeCompilerMessage_Kinds;
    [Test] procedure Core_DescribeCompilerMessage_StaleEmpty;
    // E5 am echten Zerleger: deutscher und englischer Meldungstext geben
    // dieselbe Hilfe, ein franzoesischer keine.
    [Test] procedure H2443_GermanEnglishFrenchText;
  end;
{$ENDIF}

implementation

uses
  System.SysUtils, System.Classes,
  uFindingActions,       // TCompilerMessageRef
  uSourcePlaces,         // TSourcePlaces
  uRdxBufferMath,        // TRdxEdit
  uRdxDccFixes,
  {$IFNDEF FPC}
  uRdxActionCore,        // DescribeCompilerMessage, EditsKey
  uRdxCodeMap,           // TRdxCodeMap, TRdxFindingText
  uRdxCleanupFixes,      // UnusedLocalVar (SCA053)
  uCompilerMessageParse, // TryParseCompilerMessage (E5)
  uFixArgs,              // FA_NAME (SCA053 wie uRdxFixTable)
  {$ENDIF}
  uTestRdxTextKit;       // Join, Apply, LineOf

const
  FILE_NAME = 'C:\dcc\u.pas';

function Msg(const ANumber: string; ALine: Integer;
  const AArgs: array of string; AArgsKnown: Boolean = True): TCompilerMessageRef;
var
  i : Integer;
begin
  Result := Default(TCompilerMessageRef);
  Result.FileName  := FILE_NAME;
  Result.Line      := ALine;
  Result.Number    := ANumber;
  Result.ArgsKnown := AArgsKnown;
  SetLength(Result.Args, Length(AArgs));
  for i := 0 to High(AArgs) do
    Result.Args[i] := AArgs[i];
end;

// Die Hilfen zu AMsg auf ASource (Baum und Zeilen auf demselben Text).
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

// Endet S auf ASuffix? (FPC 3.2 kennt string.EndsWith nicht.)
function HasSuffix(const S, ASuffix: string): Boolean;
begin
  Result := (Length(S) >= Length(ASuffix))
    and (Copy(S, Length(S) - Length(ASuffix) + 1, MaxInt) = ASuffix);
end;

// Ohne Zeilenwechsel-Unterschiede: CRLF und LF gleich.
function Flat(const S: string): string;
begin
  Result := StringReplace(S, #13#10, #10, [rfReplaceAll]);
end;

const
  // Wie die Fixture uDccMain.pas: implementation-uses mit zwei Eintraegen,
  // MessageDlg ohne System.UITypes (H2443).
  SRC_IMPL: array[0..13] of string = (
    'unit u;',                                       // 1
    '',                                              // 2
    'interface',                                     // 3
    '',                                              // 4
    'uses',                                          // 5
    '  System.Classes;',                             // 6
    '',                                              // 7
    'implementation',                                // 8
    '',                                              // 9
    'uses',                                          // 10
    '  System.SysUtils,',                            // 11
    '  Vcl.Dialogs;',                                // 12
    '',                                              // 13
    'procedure P; begin MessageDlg(''x'', mtInformation, [mbOK], 0); end; end.'); // 14

function SrcImpl: string;
begin
  Result := Join(SRC_IMPL);
end;

{ TTestRdxDccFixes }

procedure TTestRdxDccFixes.H2443_Implementation_UnitFirstInClause;
var
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  F := FixesOn(SrcImpl, Msg('H2443', 14, ['MessageDlg', 'System.UITypes']));
  Assert.AreEqual<Integer>(1, Length(F), 'eine Hilfe');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsFalse(F[0].MenuOnly, 'Hilfe auch in der Birne');
  Assert.AreEqual<Integer>(1, Length(F[0].Edits));
  Out_ := Flat(Apply(SrcImpl, F[0].Edits[0]));
  Assert.IsTrue(Pos(#10'uses'#10'  System.UITypes, System.SysUtils,'#10
    + '  Vcl.Dialogs;', Out_) > 0, Out_);
  // Die interface-uses bleibt unberuehrt.
  Assert.IsTrue(Pos('interface'#10#10'uses'#10'  System.Classes;', Out_) > 0,
    Out_);
end;

procedure TTestRdxDccFixes.H2443_Interface_UnitFirstInInterfaceClause;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  // Die Meldung im interface-Teil (ein Inline-Aufruf in einer Konstanten
  // reicht dem Test - der Planer fragt nur den Abschnitt der Zeile).
  Src := Join(['unit u;', 'interface', 'uses', '  System.Classes;',
    'const C = ''MessageDlg'';', 'implementation', 'uses', '  Vcl.Dialogs;',
    'end.']);
  F := FixesOn(Src, Msg('H2443', 5, ['MessageDlg', 'System.UITypes']));
  Assert.AreEqual<Integer>(1, Length(F), 'eine Hilfe');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Out_ := Flat(Apply(Src, F[0].Edits[0]));
  Assert.IsTrue(Pos('uses'#10'  System.UITypes, System.Classes;', Out_) > 0,
    Out_);
  Assert.IsTrue(Pos('uses'#10'  Vcl.Dialogs;', Out_) > 0,
    'implementation-uses bleibt: ' + Out_);
end;

procedure TTestRdxDccFixes.H2443_ImplementationWithoutClause_NewClause;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Src := Join(['unit u;', 'interface', 'uses', '  System.Classes;',
    'implementation', '',
    'procedure P; begin MessageDlg(''x'', mtInformation, [mbOK], 0); end;',
    'end.']);
  F := FixesOn(Src, Msg('H2443', 7, ['MessageDlg', 'System.UITypes']));
  Assert.AreEqual<Integer>(1, Length(F), 'eine Hilfe');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Out_ := Flat(Apply(Src, F[0].Edits[0]));
  Assert.IsTrue(Pos('implementation'#10#10'uses'#10'  System.UITypes;', Out_)
    > 0, Out_);
  Assert.IsTrue(Pos('uses'#10'  System.Classes;', Out_) > 0,
    'interface-uses bleibt: ' + Out_);
end;

procedure TTestRdxDccFixes.H2443_UnitAlreadyThere_NoFix;
var
  Src : string;
begin
  Src := StringReplace(SrcImpl, '  Vcl.Dialogs;',
    '  Vcl.Dialogs, System.UITypes;', []);
  Assert.AreEqual<Integer>(0, Length(FixesOn(Src,
    Msg('H2443', 14, ['MessageDlg', 'System.UITypes']))),
    'schon da: keine Hilfe (E9)');
end;

procedure TTestRdxDccFixes.H2443_UnitAlreadyThereInOtherSection_NoFix;
var
  Src : string;
begin
  // In der interface-uses gilt die Unit auch im implementation-Teil.
  Src := StringReplace(SrcImpl, '  System.Classes;',
    '  System.Classes, UITypes;', []);
  Assert.AreEqual<Integer>(0, Length(FixesOn(Src,
    Msg('H2443', 14, ['MessageDlg', 'System.UITypes']))),
    'Kurzname in der interface-uses: keine Hilfe');
end;

procedure TTestRdxDccFixes.H2443_ForeignLanguage_NoFix;
begin
  // E5: ohne Argumente (Text weder DE noch EN) keine Tabellen-Hilfe; H2443
  // hat kein Unterdruecken.
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl,
    Msg('H2443', 14, [], False))), 'ohne Argumente');
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl,
    Msg('H2443', 14, ['MessageDlg', 'System.UITypes'], False))),
    'Argumente, aber Sprache unbekannt');
end;

procedure TTestRdxDccFixes.H2443_LineWithoutFunction_Disabled;
var
  F : TArray<TRdxDccFix>;
begin
  F := FixesOn(SrcImpl, Msg('H2443', 12, ['MessageDlg', 'System.UITypes']));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'gesperrt');
  Assert.AreEqual<Integer>(0, Length(F[0].Edits));
  Assert.IsTrue(Pos('MessageDlg', F[0].Hint) > 0, F[0].Hint);
end;

procedure TTestRdxDccFixes.H2443_ArgNotAUnitName_NoFix;
begin
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl,
    Msg('H2443', 14, ['MessageDlg', 'System UITypes']))), 'Leerzeichen');
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl,
    Msg('H2443', 14, ['MessageDlg', 'System.']))), 'Punkt am Ende');
  Assert.IsTrue(TRdxDccFixes.IsUnitName('System.UITypes'));
  Assert.IsTrue(TRdxDccFixes.IsUnitName('UITypes'));
  Assert.IsFalse(TRdxDccFixes.IsUnitName('.UITypes'));
  Assert.IsFalse(TRdxDccFixes.IsUnitName('1Unit'));
end;

const
  SRC_UNUSED: array[0..9] of string = (
    'unit u;',
    'interface',
    'implementation',
    'procedure UnusedVar;',
    'var',
    '  Unused: Integer;',          // 6
    '  Used: Integer;',
    'begin',
    '  Used := 1; if Used > 0 then Exit; end;',
    'end.');

procedure TTestRdxDccFixes.H2164_RemovesDeclaration;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Out_: string;
begin
  Src := Join(SRC_UNUSED);
  F := FixesOn(Src, Msg('H2164', 6, ['Unused', 'UnusedVar']));
  Assert.AreEqual<Integer>(1, Length(F), 'eine Hilfe');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Assert.IsFalse(F[0].MenuOnly);
  Out_ := Flat(Apply(Src, F[0].Edits[0]));
  Assert.IsFalse(Pos('Unused:', Out_) > 0, Out_);
  Assert.IsTrue(Pos('  Used: Integer;', Out_) > 0, Out_);
end;

procedure TTestRdxDccFixes.H2164_ForeignLanguage_NoFix;
begin
  Assert.AreEqual<Integer>(0, Length(FixesOn(Join(SRC_UNUSED),
    Msg('H2164', 6, [], False))));
end;

procedure TTestRdxDccFixes.Stale_NoFix;
var
  M : TCompilerMessageRef;
begin
  M := Msg('H2443', 14, ['MessageDlg', 'System.UITypes']);
  M.Stale := True;
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl, M)), 'H2443');
  M := Msg(DCC_WARN_NUMBERS[0], 14, []);
  M.Stale := True;
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl, M)), 'Unterdruecken');
end;

procedure TTestRdxDccFixes.UnknownNumber_NoFix;
begin
  Assert.IsFalse(TRdxDccFixes.Handles('H9999'));
  Assert.AreEqual<Integer>(0, Length(FixesOn(SrcImpl,
    Msg('H9999', 14, ['a', 'b']))));
end;

procedure TTestRdxDccFixes.WarnTable_Consistent;
var
  i, k : Integer;
  Id   : string;
  C    : Char;
begin
  for i := 0 to DCC_WARN_HIGH do
  begin
    Assert.IsTrue((Length(DCC_WARN_NUMBERS[i]) = 5)
      and (DCC_WARN_NUMBERS[i][1] = 'W'), DCC_WARN_NUMBERS[i]);
    Id := DCC_WARN_IDENTS[i];
    Assert.IsTrue(Id <> '', DCC_WARN_NUMBERS[i]);
    for C in Id do
      Assert.IsTrue(CharInSet(C, ['A'..'Z', '0'..'9', '_']), Id);
    Assert.AreEqual(Id, TRdxDccFixes.WarnIdentOf(DCC_WARN_NUMBERS[i]));
    Assert.IsTrue(TRdxDccFixes.Handles(DCC_WARN_NUMBERS[i]));
    for k := i + 1 to DCC_WARN_HIGH do
    begin
      Assert.AreNotEqual(DCC_WARN_NUMBERS[i], DCC_WARN_NUMBERS[k], 'Nummer doppelt');
      Assert.AreNotEqual(DCC_WARN_IDENTS[i], DCC_WARN_IDENTS[k], 'Bezeichner doppelt');
    end;
  end;
end;

procedure TTestRdxDccFixes.WarnTable_HintsAndRowsNotInside;
var
  i : Integer;
begin
  // Gemessen ohne Wirkung an der Zeile (Kopf uRdxDccFixes): kein Eintrag.
  Assert.AreEqual('', TRdxDccFixes.WarnIdentOf('W1010'), 'W1010');
  Assert.AreEqual('', TRdxDccFixes.WarnIdentOf('W1036'), 'W1036');
  // Hinweise (H) lassen sich mit $WARN nicht abschalten; die Tabelle traegt
  // nur W-Nummern, und keine Hilfe-Zeile ist zugleich $WARN-Zeile.
  for i := 0 to DCC_ROW_HIGH do
    Assert.AreEqual('', TRdxDccFixes.WarnIdentOf(DCC_NUMBERS[i]),
      DCC_NUMBERS[i]);
end;

procedure TTestRdxDccFixes.Suppress_WrapsLine_MenuOnly;
var
  Src : string;
  F   : TArray<TRdxDccFix>;
  Id  : string;
  Out_: string;
begin
  Src := Join(SRC_UNUSED);
  Id := DCC_WARN_IDENTS[0];
  F := FixesOn(Src, Msg(DCC_WARN_NUMBERS[0], 9, ['x']));
  Assert.AreEqual<Integer>(1, Length(F), 'nur das Unterdruecken');
  Assert.IsTrue(F[0].MenuOnly, 'E7: nur Kontextmenue');
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
  Out_ := Flat(Apply(Src, F[0].Edits[0]));
  Assert.IsTrue(Pos('begin'#10'  {$WARN ' + Id + ' OFF}'#10
    + '  Used := 1; if Used > 0 then Exit; end;'#10
    + '  {$WARN ' + Id + ' DEFAULT}'#10'end.', Out_) > 0, Out_);
end;

procedure TTestRdxDccFixes.Suppress_ForeignLanguage_StillOffered;
var
  F : TArray<TRdxDccFix>;
begin
  // E5: das Unterdruecken braucht kein Argument.
  F := FixesOn(Join(SRC_UNUSED), Msg(DCC_WARN_NUMBERS[0], 9, [], False));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsTrue(F[0].Enabled, F[0].Hint);
end;

procedure TTestRdxDccFixes.Suppress_EmptyLine_Disabled;
var
  F : TArray<TRdxDccFix>;
begin
  F := FixesOn(SrcImpl, Msg(DCC_WARN_NUMBERS[0], 13, []));
  Assert.AreEqual<Integer>(1, Length(F));
  Assert.IsFalse(F[0].Enabled, 'leere Zeile');
  Assert.AreEqual<Integer>(0, Length(F[0].Edits));
end;

procedure TTestRdxDccFixes.Captions_NameOrigin;
var
  F : TArray<TRdxDccFix>;
begin
  // E4: jede Hilfe nennt ihre Herkunft.
  F := FixesOn(SrcImpl, Msg('H2443', 14, ['MessageDlg', 'System.UITypes']));
  Assert.IsTrue(HasSuffix(F[0].Caption, ' (dcc H2443)'), F[0].Caption);
  F := FixesOn(Join(SRC_UNUSED), Msg('H2164', 6, ['Unused', 'UnusedVar']));
  Assert.IsTrue(HasSuffix(F[0].Caption, ' (dcc H2164)'), F[0].Caption);
  Assert.IsTrue(Pos('Unused', F[0].Caption) > 0, F[0].Caption);
  F := FixesOn(SrcImpl, Msg(LowerCase(DCC_WARN_NUMBERS[0]), 14, []));
  Assert.IsTrue(HasSuffix(F[0].Caption, ' (dcc ' + DCC_WARN_NUMBERS[0] + ')'),
    F[0].Caption);
end;

procedure TTestRdxDccFixes.Rows_Consistent;
var
  i : Integer;
begin
  for i := 0 to DCC_ROW_HIGH do
  begin
    Assert.IsTrue(TRdxDccFixes.Handles(DCC_NUMBERS[i]), DCC_NUMBERS[i]);
    Assert.IsTrue(Pos('%s', DCC_CAPTIONS[i]) > 0, DCC_CAPTIONS[i]);
    Assert.IsTrue(DCC_HINTS[i] <> '', DCC_NUMBERS[i]);
  end;
  Assert.IsTrue(TRdxDccFixes.NeedsPlaces('H2443'));
  Assert.IsFalse(TRdxDccFixes.NeedsPlaces('H2164'));
end;

{$IFNDEF FPC}

{ TTestRdxDccFixesDelphi }

procedure TTestRdxDccFixesDelphi.Dedup_SameEditAsSca053_SameKey;
var
  Src    : string;
  SL     : TStringList;
  Map    : TRdxCodeMap;
  Edit   : TRdxEdit;
  Reason : string;
  F      : TArray<TRdxDccFix>;
  Ok     : Boolean;
  Sca053 : TRdxFindingText;
begin
  Src := Join(SRC_UNUSED);
  F := FixesOn(Src, Msg('H2164', 6, ['Unused', 'UnusedVar']));
  Assert.AreEqual<Integer>(1, Length(F));
  // Die Fund-Hilfe SCA053, wie uRdxFixTable sie ruft: der Name im
  // Fix-Datenfeld FA_NAME des Funds (FindingTextOf).
  Sca053 := Default(TRdxFindingText);
  Sca053.Text := 'Unused local variable';
  Sca053.Args.Put(FA_NAME, 'Unused');
  SL := TStringList.Create;
  try
    SL.Text := Src;
    Map := TRdxCodeMap.Acquire(SL);
    try
      Ok := TRdxCleanupFixes.UnusedLocalVar(Map, 6, Sca053, Edit, Reason);
    finally
      TRdxCodeMap.Release(Map);
    end;
  finally
    SL.Free;
  end;
  Assert.IsTrue(Ok, Reason);
  Assert.AreEqual(TRdxActionCore.EditsKey(FILE_NAME, [Edit]),
    TRdxActionCore.EditsKey(FILE_NAME, F[0].Edits), 'gleiche Ersetzung');
  Assert.AreNotEqual('', TRdxActionCore.EditsKey(FILE_NAME, F[0].Edits));
end;

procedure TTestRdxDccFixesDelphi.Dedup_OtherEdit_OtherKey;
var
  A, B : TRdxEdit;
begin
  A := Default(TRdxEdit);
  A.Span.StartLine := 3; A.Span.StartCol := 1;
  A.Span.EndLine := 3;   A.Span.EndCol := 5;
  A.NewText := 'x';
  B := A;
  B.NewText := 'y';
  Assert.AreNotEqual(TRdxActionCore.EditsKey(FILE_NAME, [A]),
    TRdxActionCore.EditsKey(FILE_NAME, [B]), 'anderer Text');
  B := A;
  B.Span.EndCol := 6;
  Assert.AreNotEqual(TRdxActionCore.EditsKey(FILE_NAME, [A]),
    TRdxActionCore.EditsKey(FILE_NAME, [B]), 'anderer Bereich');
  Assert.AreNotEqual(TRdxActionCore.EditsKey(FILE_NAME, [A]),
    TRdxActionCore.EditsKey('C:\dcc\v.pas', [A]), 'andere Datei');
  Assert.AreEqual(TRdxActionCore.EditsKey(FILE_NAME, [A]),
    TRdxActionCore.EditsKey(LowerCase(FILE_NAME), [A]), 'Gross/klein egal');
  Assert.AreEqual('', TRdxActionCore.EditsKey(FILE_NAME, nil), 'ohne Edits');
end;

procedure TTestRdxDccFixesDelphi.FindingActionOf_SetsEditKeyOnlyForReplace;
var
  E : TRdxActionEntry;
  Ed: TRdxEdit;
begin
  Ed := Default(TRdxEdit);
  Ed.Span.StartLine := 1; Ed.Span.StartCol := 1;
  Ed.Span.EndLine := 1;   Ed.Span.EndCol := 2;
  Ed.NewText := 'z';
  E := Default(TRdxActionEntry);
  E.Enabled := True;
  E.HasAction := True;
  E.Action.Kind := akReplace;
  E.Action.FileName := FILE_NAME;
  E.Action.Edits := [Ed];
  Assert.AreEqual(TRdxActionCore.EditsKey(FILE_NAME, [Ed]),
    TRdxActionCore.FindingActionOf(E).EditKey);
  E.Action.Kind := akShowSpan;
  Assert.AreEqual('', TRdxActionCore.FindingActionOf(E).EditKey, 'Anzeigen');
  E.Action.Kind := akReplace;
  E.HasAction := False;
  Assert.AreEqual('', TRdxActionCore.FindingActionOf(E).EditKey, 'ohne Daten');
end;

procedure TTestRdxDccFixesDelphi.Core_DescribeCompilerMessage_Kinds;
var
  Core : TRdxActionCore;
  SL   : TStringList;
  Src  : string;
  Es   : TArray<TRdxActionEntry>;
begin
  Src := SrcImpl;
  Core := TRdxActionCore.Create(nil);
  SL := TStringList.Create;
  try
    Core.Logging := False;
    SL.Text := Src;
    Es := Core.DescribeCompilerMessage(
      Msg('H2443', 14, ['MessageDlg', 'System.UITypes']), SL, txBuffer, Src);
    Assert.AreEqual<Integer>(1, Length(Es), 'H2443');
    Assert.IsTrue(Es[0].Kind = fakFix, 'Hilfe: fakFix');
    Assert.IsTrue(Es[0].Enabled and Es[0].HasAction, Es[0].Hint);
    Assert.IsTrue(Es[0].Action.Kind = akReplace);
    Assert.AreEqual(FILE_NAME, Es[0].Action.FileName);
    Assert.AreEqual(RECIPE_DCC, Es[0].Recipe);
    Assert.AreNotEqual('', TRdxActionCore.FindingActionOf(Es[0]).EditKey);
    Es := Core.DescribeCompilerMessage(Msg(DCC_WARN_NUMBERS[0], 14, []), SL,
      txBuffer, Src);
    Assert.AreEqual<Integer>(1, Length(Es), 'Unterdruecken');
    Assert.IsTrue(Es[0].Kind = fakRefactor, 'E7: fakRefactor, nie Birne');
    Assert.IsTrue(Es[0].Enabled, Es[0].Hint);
  finally
    SL.Free;
    Core.Free;
  end;
end;

procedure TTestRdxDccFixesDelphi.Core_DescribeCompilerMessage_StaleEmpty;
var
  Core : TRdxActionCore;
  SL   : TStringList;
  M    : TCompilerMessageRef;
begin
  Core := TRdxActionCore.Create(nil);
  SL := TStringList.Create;
  try
    Core.Logging := False;
    SL.Text := SrcImpl;
    M := Msg('H2443', 14, ['MessageDlg', 'System.UITypes']);
    M.Stale := True;
    Assert.AreEqual<Integer>(0, Length(Core.DescribeCompilerMessage(M, SL,
      txBuffer, SrcImpl)));
    Assert.AreEqual<Integer>(0, Length(Core.DescribeCompilerMessage(
      Msg('H9999', 14, []), SL, txBuffer, SrcImpl)), 'unbekannte Nummer');
  finally
    SL.Free;
    Core.Free;
  end;
end;

// Die Referenz, wie der Leser sie aus einer Zeile des Meldungsfensters baut
// (uIDECompilerMessages.CompilerMessagesAtEditorLine).
function RefOfLine(const ALine: string): TCompilerMessageRef;
var
  M : TCompilerMessage;
begin
  Assert.IsTrue(TryParseCompilerMessage(ALine, M), ALine);
  Result := Default(TCompilerMessageRef);
  Result.FileName  := FILE_NAME;
  Result.Line      := 14;
  Result.Number    := M.Number;
  Result.Text      := M.Text;
  Result.Args      := M.Args;
  Result.ArgsKnown := M.Lang in [cmlGerman, cmlEnglish];
end;

procedure TTestRdxDccFixesDelphi.H2443_GermanEnglishFrenchText;
var
  De, En, Fr : TArray<TRdxDccFix>;
begin
  De := FixesOn(SrcImpl, RefOfLine('[dcc32 Hinweis] u.pas(14): H2443 '
    + 'Inline-Funktion ''MessageDlg'' wurde nicht expandiert, weil Unit '
    + '''System.UITypes'' in der USES-Liste nicht angegeben ist'));
  En := FixesOn(SrcImpl, RefOfLine('[dcc32 Hint] u.pas(14): H2443 Inline '
    + 'function ''MessageDlg'' has not been expanded because unit '
    + '''System.UITypes'' is not specified in USES list'));
  Fr := FixesOn(SrcImpl, RefOfLine('[dcc32 Conseil] u.pas(14): H2443 La '
    + 'fonction en ligne ''MessageDlg'' n''a pas ete etendue car l''unite '
    + '''System.UITypes'' n''est pas specifiee dans la liste USES'));
  Assert.AreEqual<Integer>(1, Length(De), 'DE');
  Assert.AreEqual<Integer>(1, Length(En), 'EN');
  Assert.IsTrue(De[0].Enabled and En[0].Enabled, De[0].Hint + ' / ' + En[0].Hint);
  Assert.AreEqual(De[0].Edits[0].NewText, En[0].Edits[0].NewText);
  Assert.AreEqual('System.UITypes, System.SysUtils', De[0].Edits[0].NewText);
  Assert.AreEqual<Integer>(0, Length(Fr), 'E5: fremde Sprache, keine Hilfe');
end;

{$ENDIF}

initialization
  TDUnitX.RegisterTestFixture(TTestRdxDccFixes);
  {$IFNDEF FPC}
  TDUnitX.RegisterTestFixture(TTestRdxDccFixesDelphi);
  {$ENDIF}

end.
