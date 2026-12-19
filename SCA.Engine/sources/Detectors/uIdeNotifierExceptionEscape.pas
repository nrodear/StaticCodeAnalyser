unit uIdeNotifierExceptionEscape;

// SCA219 IdeNotifierExceptionEscape (Warning, Bug): eine Ausnahme kann einen
// IDE-Notifier-Callback verlassen.
//
// Anlass (2026-12-19, Konzept_SCA219_220): ein IDE-Plugin las in
// IOTACompileNotifier.ProjectCompileFinished eine Logdatei streng als UTF-8;
// lag dort eine UTF-16-Datei, verliess EEncodingError den Callback und die
// IDE meldete nach JEDEM Bau "[Fataler Fehler] Keine Zuordnung fuer
// Unicode-Zeichen ...", obwohl der Compiler fertig war. Die IDE ruft
// Notifier aus ihrem eigenen Ablauf (Bau, Speichern, Malen); eine dort
// entkommene Ausnahme bricht diesen Ablauf ab oder erscheint als Fehler,
// der mit dem Projekt nichts zu tun hat.
//
// Erkennung (nur diese Datei, kein Cross-File):
//   1. die Unit nennt ToolsAPI oder ToolsAPI.* im uses,
//   2. eine Klasse nennt ein Notifier-Interface der Tabelle NOTIFIERS in
//      ihrer Vorfahren-/Interface-Liste (auch qualifiziert) oder leitet von
//      einer solchen Klasse DERSELBEN Unit ab,
//   3. eine Implementierung TKlasse.Callback (Callback aus dem Interface
//      oder einem seiner Eltern-Interfaces) enthaelt eine Stelle, die
//      werfen kann, ohne dass ein schuetzendes try..except sie umschliesst.
// Ein Fund je Methode an der Kopfzeile; die Meldung nennt das Interface und
// die erste ungeschuetzte Stelle.
//
// "Kann werfen": Prozeduraufruf (ausser Inc/Dec/Include/Exclude/SetLength/
// Free/FreeAndNil ...), raise, Ausdruck mit Funktionsaufruf 'Name(' (ausser
// Intrinsics wie Assigned/Length/Supports und Typumwandlungen TFoo(x)),
// '.Create' oder ' as '. Parameterlose Funktionsaufrufe ohne Klammern sind
// von Feldern nicht zu unterscheiden und zaehlen nicht (Grenze, FN-Seite).
// 'inherited' zaehlt nicht: meist die Leermethoden von TNotifierObject.
//
// Aufrufe einer Routine DIESER Unit, deren eigener Rumpf nichts ungeschuetzt
// werfen laesst (Fixpunkt ueber die Unit), zaehlen nicht - das haeufige
// Muster "Callback ruft XxxCore, XxxCore hat das try..except".
//
// "Schuetzend": try..except mit einem alles fangenden Teil (kein on-Handler,
// on Exception/TObject oder else-Zweig), der kein raise enthaelt. Ein raise
// in einem on-Handler fuer eine bestimmte Klasse (on EAbort do raise) ist
// bewusstes Durchreichen und hebt den Schutz nicht auf. Code im Handler
// selbst gilt als bewusst (wie SCA041), ein raise dort nicht.
// try..finally allein schuetzt nicht.
//
// Tabelle: abgeleitet aus ToolsAPI.pas / ToolsAPI.Editor.pas (Studio 23.0
// und 37.0), nur Ereignis-Methoden - keine Getter (GetName, GetFilterName,
// AllowedEvents, UIOptions ...), die die IDE nur abfragt.

interface

uses
  System.SysUtils, System.Generics.Collections,
  uAstNode, uSCAConsts, uMethodd12;

type
  TIdeNotifierExceptionEscapeDetector = class
  public
    class procedure AnalyzeUnit(UnitNode: TAstNode; const FileName: string;
      Results: TObjectList<TLeakFinding>);
  end;

// Rein, fuer Tests: Callback-Namen (klein, ';'-getrennt mit Rand-';') des
// Interfaces AIface inkl. Eltern-Interfaces; '' = kein Notifier der Tabelle.
function NotifierCallbacksOf(const AIface: string): string;

// Rein, fuer Tests: kann der flache Ausdruckstext AExpr werfen? AWhat
// bekommt die erste gefundene Stelle ('call Foo', '.Create', 'as').
function ExprCanRaise(const AExpr: string; out AWhat: string): Boolean;

implementation

uses
  uDetectorUtils;

type
  TNotifierRow = record
    Iface     : string;
    Parent    : string;
    Callbacks : string;   // ';'-getrennt, klein
  end;

const
  // Callback-Tabelle. Parent = Eltern-Interface, dessen Callbacks mitgelten
  // ('' = keins der Tabelle). Reihenfolge egal.
  NOTIFIERS: array[0..34] of TNotifierRow = (
    (Iface: 'IOTANotifier';               Parent: '';
     Callbacks: 'aftersave;beforesave;destroyed;modified'),
    (Iface: 'IOTAIDENotifier';            Parent: 'IOTANotifier';
     Callbacks: 'filenotification;beforecompile;aftercompile'),
    (Iface: 'IOTAIDENotifier50';          Parent: 'IOTAIDENotifier';
     Callbacks: 'beforecompile;aftercompile'),
    (Iface: 'IOTAIDENotifier80';          Parent: 'IOTAIDENotifier50';
     Callbacks: 'aftercompile'),
    (Iface: 'IOTACompileNotifier';        Parent: '';
     Callbacks: 'projectcompilestarted;projectcompilefinished;' +
                'projectgroupcompilestarted;projectgroupcompilefinished'),
    (Iface: 'IOTAProjectCompileNotifier'; Parent: '';
     Callbacks: 'aftercompile;beforecompile;destroyed'),
    (Iface: 'IOTAModuleNotifier';         Parent: 'IOTANotifier';
     Callbacks: 'checkoverwrite;modulerenamed'),
    (Iface: 'IOTAModuleNotifier80';       Parent: 'IOTAModuleNotifier';
     Callbacks: 'allowsave;setsavefilename'),
    (Iface: 'IOTAModuleNotifier90';       Parent: 'IOTAModuleNotifier80';
     Callbacks: 'beforerename;afterrename'),
    (Iface: 'IOTAProjectNotifier';        Parent: 'IOTAModuleNotifier';
     Callbacks: 'moduleadded;moduleremoved;modulerenamed'),
    (Iface: 'IOTAEditorNotifier';         Parent: 'IOTANotifier';
     Callbacks: 'viewnotification;viewactivated'),
    (Iface: 'IOTAFormNotifier';           Parent: 'IOTANotifier';
     Callbacks: 'formactivated;formsaving;componentrenamed'),
    (Iface: 'INTAEditServicesNotifier';   Parent: 'IOTANotifier';
     Callbacks: 'windowshow;windownotification;windowactivated;' +
                'windowcommand;editorviewactivated;editorviewmodified;' +
                'dockformvisiblechanged;dockformupdated;dockformrefresh'),
    (Iface: 'INTAEditViewNotifier';       Parent: 'IOTANotifier';
     Callbacks: 'editoridle;beginpaint;paintline;endpaint'),
    (Iface: 'INTACodeEditorEvents';       Parent: 'IOTANotifier';
     Callbacks: 'editorscrolled;editorresized;editorelided;editorunelided;' +
                'editormousedown;editormousemove;editormouseup;' +
                'beginpaint;endpaint;paintline;paintgutter;painttext'),
    (Iface: 'INTACodeEditorEvents370';    Parent: 'INTACodeEditorEvents';
     Callbacks: 'editorkeydown;editorkeyup;editorsetcaretpos'),
    (Iface: 'IOTAToolsFilterNotifier';    Parent: 'IOTANotifier';
     Callbacks: 'filter'),
    (Iface: 'IOTADebuggerNotifier';       Parent: 'IOTANotifier';
     Callbacks: 'processcreated;processdestroyed;breakpointadded;' +
                'breakpointdeleted'),
    (Iface: 'IOTADebuggerNotifier90';     Parent: 'IOTADebuggerNotifier';
     Callbacks: 'breakpointchanged;currentprocesschanged;' +
                'processstatechanged;beforeprogramlaunch;' +
                'processmemorychanged'),
    (Iface: 'IOTADebuggerNotifier100';    Parent: 'IOTADebuggerNotifier90';
     Callbacks: 'debuggeroptionschanged'),
    (Iface: 'IOTADebuggerNotifier110';    Parent: 'IOTADebuggerNotifier100';
     Callbacks: 'processmemorychanged'),
    (Iface: 'IOTAProcessNotifier';        Parent: 'IOTANotifier';
     Callbacks: 'threadcreated;threaddestroyed;processmodulecreated;' +
                'processmoduledestroyed'),
    (Iface: 'IOTAProcessNotifier90';      Parent: 'IOTAProcessNotifier';
     Callbacks: 'currentthreadchanged;threadlistchanged'),
    (Iface: 'IOTAThreadNotifier';         Parent: 'IOTANotifier';
     Callbacks: 'threadnotify;evaluatecomplete;modifycomplete'),
    (Iface: 'IOTAThreadNotifier160';      Parent: 'IOTAThreadNotifier';
     Callbacks: 'evaluatecomplete'),
    (Iface: 'IOTABreakpointNotifier';     Parent: 'IOTANotifier';
     Callbacks: 'trigger;verified'),
    (Iface: 'IOTAMessageNotifier';        Parent: 'IOTANotifier';
     Callbacks: 'messagegroupadded;messagegroupdeleted'),
    (Iface: 'INTAMessageNotifier';        Parent: 'IOTAMessageNotifier';
     Callbacks: 'messageviewmenushown'),
    (Iface: 'IOTAEditLineNotifier';       Parent: 'IOTANotifier';
     Callbacks: 'linechanged'),
    (Iface: 'INTAIDEThemingServicesNotifier'; Parent: 'IOTANotifier';
     Callbacks: 'changingtheme;changedtheme'),
    (Iface: 'IOTAProjectFileStorageNotifier'; Parent: '';
     Callbacks: 'creatingproject;projectloaded;projectsaving;projectclosing'),
    (Iface: 'IOTAEnvironmentOptionsNotifier'; Parent: 'IOTANotifier';
     Callbacks: 'environmentdesktopchanging'),
    (Iface: 'IOTAExtensionsNotifier';     Parent: 'IOTANotifier';
     Callbacks: 'addedotaextension'),
    (Iface: 'IOTAIDEInsightNotifier';     Parent: '';
     Callbacks: 'requestingitems'),
    (Iface: 'IOTAIDEInsightNotifier150';  Parent: 'IOTAIDEInsightNotifier';
     Callbacks: 'releaseitems')
  );

  // Aufrufe, die praktisch nicht werfen: Compiler-Intrinsics, Typpruefung,
  // Freigabe (ein Destruktor, der wirft, ist ein eigener Fehler - SCA041).
  // ';'-gerahmt, klein.
  SAFE_CALLS =
    ';assigned;length;high;low;ord;chr;sizeof;succ;pred;abs;odd;' +
    'inc;dec;include;exclude;setlength;fillchar;initialize;finalize;' +
    'free;freeandnil;disposeof;supports;typeinfo;default;' +
    'integer;cardinal;int64;uint64;nativeint;nativeuint;byte;word;' +
    'longint;longword;smallint;shortint;boolean;bytebool;wordbool;' +
    'longbool;char;ansichar;widechar;string;ansistring;widestring;' +
    'unicodestring;pointer;pchar;pansichar;pwidechar;double;single;' +
    'extended;currency;tobject;iinterface;iunknown;' +
    // reine RTL-Text-/Pfadfunktionen (werfen hoechstens bei Speichermangel)
    'sametext;samestr;comparetext;comparestr;uppercase;lowercase;trim;' +
    'trimleft;trimright;pos;copy;inttostr;min;max;point;rect;' +
    'extractfileext;extractfilename;extractfilepath;extractfiledir;' +
    'changefileext;includetrailingpathdelimiter;' +
    'excludetrailingpathdelimiter;gettickcount;gettickcount64;' +
    // Schluesselwoerter vor '(' ('not (A)', 'x and(y)')
    'not;and;or;xor;div;mod;in;is;shl;shr;to;downto;of;then;do;';

function FindRow(const AIface: string): Integer;
var
  I : Integer;
begin
  for I := Low(NOTIFIERS) to High(NOTIFIERS) do
    if SameText(NOTIFIERS[I].Iface, AIface) then
      Exit(I);
  Result := -1;
end;

function NotifierCallbacksOf(const AIface: string): string;
var
  Row, Guard : Integer;
begin
  Result := '';
  Row := FindRow(AIface);
  Guard := 0;
  while (Row >= 0) and (Guard < 16) do
  begin
    Result := Result + ';' + NOTIFIERS[Row].Callbacks;
    Row := FindRow(NOTIFIERS[Row].Parent);
    Inc(Guard);
  end;
  if Result <> '' then
    Result := Result + ';';
end;

function LastSegment(const AName: string): string;
var
  P : Integer;
begin
  P := LastDelimiter('.', AName);
  Result := Copy(AName, P + 1, MaxInt);
end;

function IsSafeCallName(const ALowerName: string): Boolean;
begin
  Result := Pos(';' + ALowerName + ';', SAFE_CALLS) > 0;
end;

// TFoo(x) / IFoo(x) ohne Punkt davor mit genau einem Argument = Typumwandlung.
function LooksLikeCast(const ADesignator: string; AArgCount: Integer): Boolean;
begin
  Result := (AArgCount = 1) and (Length(ADesignator) >= 2)
    and (Pos('.', ADesignator) = 0)
    and CharInSet(ADesignator[1], ['T', 'I'])
    and CharInSet(ADesignator[2], ['A'..'Z']);
end;

function IdentStartBefore(const S: string; AEnd: Integer): Integer;
begin
  Result := AEnd;
  while (Result > 1) and
        (TDetectorUtils.IsIdentChar(S[Result - 1]) or (S[Result - 1] = '.')) do
    Dec(Result);
end;

function ArgCountAt(const S: string; AOpen: Integer): Integer;
var
  Close, Depth, I : Integer;
begin
  Depth := 0;
  Close := Length(S);
  for I := AOpen to Length(S) do
  begin
    if S[I] = '(' then Inc(Depth)
    else if S[I] = ')' then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        Close := I;
        Break;
      end;
    end;
  end;
  if Trim(Copy(S, AOpen + 1, Close - AOpen - 1)) = '' then
    Exit(0);
  Result := Length(TDetectorUtils.SplitTopLevelArgs(
    Copy(S, AOpen + 1, Close - AOpen - 1)));
end;

// Routinen dieser Unit (klein, ohne Klasse), die nichts ungeschuetzt werfen
// lassen; nil = keine bekannt.
type
  TSafeSet = TDictionary<string, Boolean>;

// Aufruf ohne Empfaenger (oder ueber Self) einer sicheren Routine der Unit?
function IsSafeLocalCall(const ADesig: string; ASafe: TSafeSet): Boolean;
var
  D : string;
begin
  if ASafe = nil then Exit(False);
  D := LowerCase(Trim(ADesig));
  if D.StartsWith('self.') then D := Copy(D, 6, MaxInt);
  Result := (D <> '') and (Pos('.', D) = 0) and ASafe.ContainsKey(D);
end;

// Erster Funktionsaufruf 'Name(' in S (S: Literale schon geleert).
function FirstRaisingCall(const S: string; ASafe: TSafeSet;
  out AWhat: string): Boolean;
var
  I, Start : Integer;
  Desig    : string;
begin
  for I := 2 to Length(S) do
  begin
    if S[I] <> '(' then Continue;
    Start := IdentStartBefore(S, I);
    if Start = I then Continue;                      // '(' ohne Namen davor
    Desig := Copy(S, Start, I - Start);
    if IsSafeCallName(LowerCase(LastSegment(Desig))) then Continue;
    if LooksLikeCast(Desig, ArgCountAt(S, I)) then Continue;
    if IsSafeLocalCall(Desig, ASafe) then Continue;
    AWhat := 'call ' + Desig;
    Exit(True);
  end;
  Result := False;
end;

// Bedingungstexte tragen ein Leerzeichen nach jedem Token ('Foo ( x )',
// 'Obj . Bar'): vor '(' und um '.' zusammenziehen.
function CompactExpr(const AExpr: string): string;
begin
  Result := TDetectorUtils.BlankStringLiterals(AExpr);
  while Pos(' (', Result) > 0 do
    Result := StringReplace(Result, ' (', '(', [rfReplaceAll]);
  while Pos(' .', Result) > 0 do
    Result := StringReplace(Result, ' .', '.', [rfReplaceAll]);
  while Pos('. ', Result) > 0 do
    Result := StringReplace(Result, '. ', '.', [rfReplaceAll]);
end;

function ExprCanRaiseIn(const AExpr: string; ASafe: TSafeSet;
  out AWhat: string): Boolean;
var
  S, L : string;
begin
  AWhat := '';
  S := CompactExpr(AExpr);
  if FirstRaisingCall(S, ASafe, AWhat) then Exit(True);
  L := ' ' + LowerCase(S) + ' ';
  if (Pos('.create ', L) > 0) or (Pos('.create;', L) > 0) then
  begin
    AWhat := 'constructor call';
    Exit(True);
  end;
  if Pos(' as ', L) > 0 then
  begin
    AWhat := 'as cast';
    Exit(True);
  end;
  Result := False;
end;

function ExprCanRaise(const AExpr: string; out AWhat: string): Boolean;
begin
  Result := ExprCanRaiseIn(AExpr, nil, AWhat);
end;

// with-Anweisung: der Parser legt sie als nkCall MIT Kindern ab, Name = die
// Bezeichner vor 'do' durch Leerzeichen getrennt ('TFoo Create').
function WithHeadCanRaise(Node: TAstNode; out AWhat: string): Boolean;
begin
  Result := Pos(' create ', ' ' + LowerCase(Node.Name) + ' ') > 0;
  if Result then
    AWhat := 'constructor call';
end;

// Prozeduraufruf in Anweisungsposition.
function CallStmtCanRaise(Node: TAstNode; ASafe: TSafeSet;
  out AWhat: string): Boolean;
var
  Fn, Args, Desig : string;
begin
  if Node.Children.Count > 0 then
    Exit(WithHeadCanRaise(Node, AWhat));
  Fn := LowerCase(TDetectorUtils.ExtractCallFunctionName(Node.Name));
  Desig := Node.Name;
  if Pos('(', Desig) > 0 then
    Desig := Copy(Desig, 1, Pos('(', Desig) - 1);
  if not (IsSafeCallName(Fn) or IsSafeLocalCall(Desig, ASafe)) then
  begin
    AWhat := 'call ' + Trim(Copy(Node.Name, 1, 60));
    if Pos('(', AWhat) > 0 then
      AWhat := Copy(AWhat, 1, Pos('(', AWhat) - 1);
    Exit(True);
  end;
  Args := TDetectorUtils.ExtractCallArgsRaw(Node.Name);
  Result := (Args <> '') and ExprCanRaiseIn(Args, ASafe, AWhat);
end;

function NodeCanRaise(Node: TAstNode; ASafe: TSafeSet;
  out AWhat: string): Boolean;
begin
  AWhat := '';
  case Node.Kind of
    nkRaise:
      begin
        AWhat := 'raise';
        Result := True;
      end;
    nkCall:
      Result := CallStmtCanRaise(Node, ASafe, AWhat);
    nkAssign, nkIfStmt, nkWhileStmt, nkCaseStmt, nkForStmt, nkExit:
      Result := (Node.TypeRef <> '') and
        ExprCanRaiseIn(Node.TypeRef, ASafe, AWhat);
  else
    Result := False;
  end;
end;

function IsCatchAllType(const ATypeRef: string): Boolean;
var
  T : string;
begin
  T := LowerCase(LastSegment(Trim(ATypeRef)));
  Result := (T = 'exception') or (T = 'tobject');
end;

// Faengt der except-Teil alles und laesst nichts wieder heraus? Ein raise
// in einem on-Handler fuer eine bestimmte Klasse (on EAbort do raise) ist
// bewusst und zaehlt nicht; ein raise im alles fangenden Teil schon.
function ExceptBlockGuards(ExBlock: TAstNode): Boolean;
var
  Child    : TAstNode;
  CatchAll : Boolean;
begin
  CatchAll := False;
  for Child in ExBlock.Children do
  begin
    if (Child.Kind = nkOnHandler) and not IsCatchAllType(Child.TypeRef) then
      Continue;
    // Rumpf ohne on, else-Zweig oder on Exception/TObject
    if (Child.Kind = nkRaise) or Child.HasDescendant(nkRaise) then
      Exit(False);
    CatchAll := True;
  end;
  // leerer except-Teil faengt ebenfalls alles
  Result := CatchAll or (ExBlock.Children.Count = 0);
end;

type
  TEscapeHit = record
    Found : Boolean;
    What  : string;
  end;

procedure FindEscape(Node: TAstNode; ASafe: TSafeSet;
  AGuarded, AInHandler: Boolean; var AHit: TEscapeHit);
var
  Child, ExBlock : TAstNode;
  What           : string;
  Guards         : Boolean;
begin
  if AHit.Found then Exit;
  if (not AGuarded) and NodeCanRaise(Node, ASafe, What)
     and ((not AInHandler) or (Node.Kind = nkRaise)) then
  begin
    AHit.Found := True;
    AHit.What := What;
    Exit;
  end;
  ExBlock := nil;
  if Node.Kind = nkTryExcept then
    ExBlock := Node.FindFirstChild(nkExceptBlock);
  Guards := (ExBlock <> nil) and ExceptBlockGuards(ExBlock);
  for Child in Node.Children do
    if Child = ExBlock then
      // schuetzt der except-Teil, ist auch ein raise fuer eine bestimmte
      // Klasse (on EAbort do raise) gewollt und kein Fund
      FindEscape(Child, ASafe, AGuarded or Guards, True, AHit)
    else
      FindEscape(Child, ASafe, AGuarded or Guards, AInHandler, AHit);
end;

function UnitUsesToolsApi(UnitNode: TAstNode): Boolean;
var
  Items : TList<TAstNode>;
  U     : TAstNode;
  N     : string;
begin
  Result := False;
  Items := UnitNode.FindAll(nkUsesItem);
  try
    for U in Items do
    begin
      N := LowerCase(U.Name);
      if (N = 'toolsapi') or N.StartsWith('toolsapi.') then
        Exit(True);
    end;
  finally
    Items.Free;
  end;
end;

// Tabellen-Interfaces der Vorfahren-/Interface-Liste, ' '-getrennt.
function NotifierIfacesOf(const AParents: string): string;
var
  Part : string;
begin
  Result := '';
  for Part in AParents.Split([' ', ',']) do
    if NotifierCallbacksOf(LastSegment(Part)) <> '' then
      Result := Result + LastSegment(Part) + ' ';
  Result := Trim(Result);
end;

// Erstes Interface der Liste, das ACallback (klein) anbietet; '' = keins.
function IfaceForCallback(const AIfaces, ACallback: string): string;
var
  Iface : string;
begin
  for Iface in AIfaces.Split([' ']) do
    if Pos(';' + ACallback + ';', NotifierCallbacksOf(Iface)) > 0 then
      Exit(Iface);
  Result := '';
end;

// Fixpunkt: Klassen, die von einer Notifier-Klasse DIESER Unit ableiten,
// erben deren Callbacks.
procedure InheritWithinUnit(Classes: TList<TAstNode>;
  Map: TDictionary<string, string>);
var
  Changed : Boolean;
  C       : TAstNode;
  Part    : string;
  Info    : string;
  Pass    : Integer;
begin
  Pass := 0;
  repeat
    Changed := False;
    Inc(Pass);
    for C in Classes do
    begin
      if Map.ContainsKey(LowerCase(C.Name)) then Continue;
      for Part in C.TypeRef.Split([' ', ',']) do
        if (Part <> '') and Map.TryGetValue(LowerCase(LastSegment(Part)), Info) then
        begin
          Map.Add(LowerCase(C.Name), Info);
          Changed := True;
          Break;
        end;
    end;
  until (not Changed) or (Pass > 32);
end;

function BuildNotifierClasses(UnitNode: TAstNode): TDictionary<string, string>;
var
  Classes : TList<TAstNode>;
  C       : TAstNode;
  Ifaces  : string;
begin
  // Klasse (klein) -> ihre Tabellen-Interfaces (auch geerbt, s. unten).
  Result := TDictionary<string, string>.Create;
  Classes := UnitNode.FindAll(nkClass);
  try
    for C in Classes do
    begin
      Ifaces := NotifierIfacesOf(C.TypeRef);
      if Ifaces <> '' then
        Result.AddOrSetValue(LowerCase(C.Name), Ifaces);
    end;
    InheritWithinUnit(Classes, Result);
  finally
    Classes.Free;
  end;
end;

function OwnerClassOf(const AMethodName: string): string;
var
  P : Integer;
begin
  P := LastDelimiter('.', AMethodName);
  if P = 0 then Exit('');
  Result := LastSegment(Copy(AMethodName, 1, P - 1));
end;

function BodyEscapes(M: TAstNode; ASafe: TSafeSet; out AHit: TEscapeHit): Boolean;
var
  Body : TAstNode;
begin
  AHit := Default(TEscapeHit);
  Body := M.FindFirstChild(nkBlock);
  if Body <> nil then
    FindEscape(Body, ASafe, False, False, AHit);
  Result := AHit.Found;
end;

// Fixpunkt: Routinen der Unit, deren Rumpf nichts ungeschuetzt werfen
// laesst, wobei Aufrufe bereits sicherer Routinen nicht zaehlen. Ein Name
// (ohne Klasse) ist nur sicher, wenn ALLE Rumpf-Routinen dieses Namens es
// sind (Ueberladungen, gleichnamige Methoden mehrerer Klassen).
function BuildSafeRoutines(Methods: TList<TAstNode>): TSafeSet;
var
  Unsafe  : TDictionary<string, Boolean>;
  M       : TAstNode;
  N       : string;
  Hit     : TEscapeHit;
  Changed : Boolean;
  Pass    : Integer;
begin
  Result := TSafeSet.Create;
  Unsafe := TDictionary<string, Boolean>.Create;
  try
    Pass := 0;
    repeat
      Inc(Pass);
      Unsafe.Clear;
      for M in Methods do
        if (M.FindFirstChild(nkBlock) <> nil)
           and BodyEscapes(M, Result, Hit) then
          Unsafe.AddOrSetValue(LowerCase(LastSegment(M.Name)), True);
      Changed := False;
      for M in Methods do
      begin
        if M.FindFirstChild(nkBlock) = nil then Continue;
        N := LowerCase(LastSegment(M.Name));
        if (N <> '') and not Unsafe.ContainsKey(N)
           and not Result.ContainsKey(N) then
        begin
          Result.Add(N, True);
          Changed := True;
        end;
      end;
    until (not Changed) or (Pass > 8);
  finally
    Unsafe.Free;
  end;
end;

procedure CheckMethod(M: TAstNode; const FileName: string;
  Map: TDictionary<string, string>; ASafe: TSafeSet;
  Results: TObjectList<TLeakFinding>);
var
  Ifaces, Iface : string;
  Hit           : TEscapeHit;
begin
  if not Map.TryGetValue(LowerCase(OwnerClassOf(M.Name)), Ifaces) then Exit;
  Iface := IfaceForCallback(Ifaces, LowerCase(LastSegment(M.Name)));
  if Iface = '' then Exit;
  if not BodyEscapes(M, ASafe, Hit) then Exit;
  Results.Add(TLeakFinding.New(FileName, M.Name, M.Line,
    Format('%s is an IDE notifier callback (%s) and can raise outside ' +
      'try..except (%s) - an exception that leaves it aborts the IDE ' +
      'operation (e.g. "[Fatal Error]" after a build); wrap the body in ' +
      'try..except', [M.Name, Iface, Hit.What]),
    fkIdeNotifierExceptionEscape));
end;

class procedure TIdeNotifierExceptionEscapeDetector.AnalyzeUnit(
  UnitNode: TAstNode; const FileName: string;
  Results: TObjectList<TLeakFinding>);
var
  Map     : TDictionary<string, string>;
  Methods : TList<TAstNode>;
  Safe    : TSafeSet;
  M       : TAstNode;
begin
  if (UnitNode = nil) or not UnitUsesToolsApi(UnitNode) then Exit;
  Map := BuildNotifierClasses(UnitNode);
  try
    if Map.Count = 0 then Exit;
    Methods := UnitNode.FindAll(nkMethod);
    Safe := nil;
    try
      Safe := BuildSafeRoutines(Methods);
      for M in Methods do
        CheckMethod(M, FileName, Map, Safe, Results);
    finally
      Safe.Free;
      Methods.Free;
    end;
  finally
    Map.Free;
  end;
end;

end.
