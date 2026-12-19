unit uIDEDpccKnowledge;

// Adapter auf den Wissensdienst der Code Completion dpcc (Konzept_Dpcc
// Wissensdienst_2026-12-18, Abschnitte 3 und 4): meldet in uUnitKnowledge
// (Engine) eine Quelle an, die dpcc fragt - fuer die E2003-Hilfe von
// reDelphix ("Unit in uses aufnehmen", uRdxDccUnitFix).
//
// TREFFPUNKT (E1, O2-Probe D12+D13): die Komponente
// DPCC_KNOWLEDGE_COMPONENT unter Application, Interface IDpccKnowledge1
// aus der KOPIE des Vertrags (uDpccKnowledgeContract, Gate
// tools/dpcc_contract_gate.py). Keine Paketabhaengigkeit.
//
// REGELN (Vertrag dpcc, Konzept 3.4):
//   * nur im Hauptthread;
//   * das Interface NUR in lokalen Variablen eines Aufrufs (FindService),
//     nie in einem Feld - die Komponente zaehlt keine Referenzen, ihr Code
//     verschwindet beim Entladen von dpcc (das Gate prueft das);
//   * eine Ausnahme faengt uUnitKnowledge und zaehlt sie (drei in fuenf
//     Minuten: aus bis zum Neustart).
//
// WANN AN: mit dem UI-Element CompilerMessages (RegisterCompilerMessages
// ruft RegisterDpccKnowledge), nur in der 32-Bit-IDE (dpcc laeuft nicht in
// der 64-Bit-IDE von Delphi 13) und nur mit [UI] DpccKnowledge=1 (Vorgabe,
// E6). Sonst keine Quelle: keine E2003-Hilfe, keine Lampe - wie vorher.
//
// ZEITVERHALTEN (Konzept 4): Beim Klick fragt reDelphix mit 250 ms
// Wartegrenze (E3). Nach jedem Lesen der Compiler-Meldungen stoesst
// PrefetchDpccKnowledge fuer jeden E2003-Bezeichner die Suche an (Warte-
// zeit 0, hoechstens UK_PREFETCH_MAX Namen) - bis zum Klick liegt die
// Antwort meist im Zwischenspeicher von dpcc. Ein Zeitgeber (2 s) fragt
// Verfuegbarkeit und Stand von dpcc ab: aendert sich etwas (dpcc startet
// spaeter, Index neu, Plugin entladen), springt TFindingActions.Generation
// und die Gluehbirne rechnet ihre Vorab-Antworten neu (E4).

interface

uses
  uCompilerMessageStore;   // TCompilerMessageStore

// Anmelde-/Abbau-Seite. Idempotent.
procedure RegisterDpccKnowledge;
procedure UnregisterDpccKnowledge;

// Nach dem Lesen der Compiler-Meldungen: die E2003-Bezeichner des Speichers
// bei dpcc anstossen (blockiert nie). No-op ohne Quelle.
procedure PrefetchDpccKnowledge(AStore: TCompilerMessageStore);

implementation

// noinspection-file ExceptionTooGeneral
// Im IDE-Prozess darf aus Zeitgeber und Abfragen keine Ausnahme entweichen.

uses
  Winapi.Windows,
  System.SysUtils, System.Classes, System.Generics.Collections,
  Vcl.Forms, Vcl.ExtCtrls,
  uCrashDiag,              // EStackExhausted - nie verschlucken
  uRepoSettings,           // [UI] DpccKnowledge
  uCompilerMessageParse,   // TCompilerMessage
  uUnitKnowledge,
  uDpccKnowledgeContract;  // Kopie des dpcc-Vertrags (V1)

const
  INI_KEY       = 'DpccKnowledge';
  POLL_MS       = 2000;
  NUMBER_E2003  = 'E2003';

type
  TDpccSource = class
  private
    FTimer : TTimer;
    procedure Tick(Sender: TObject);
  public
    constructor Create;
    destructor Destroy; override;
    function State(out AGeneration: Int64): Boolean;
    procedure Query(const AFileName, AName: string; AWaitMs: Cardinal;
      out AAnswer: TUnitAnswer);
  end;

var
  GSource : TDpccSource = nil;
  GToken  : Integer = 0;

procedure DpccLog(const AText: string);
begin
  OutputDebugString(PChar('SCA DPCC ' + AText));
end;

// Der Dienst, wenn dpcc ihn anbietet und er den Vertrag erfuellt. Das
// Interface lebt nur in der lokalen Variable des Aufrufers (s. Kopf).
function FindService(out AService: IDpccKnowledge1): Boolean;
var
  C : TComponent;
begin
  AService := nil;
  Result := False;
  if Application = nil then Exit;
  C := Application.FindComponent(DPCC_KNOWLEDGE_COMPONENT);
  if (C = nil) or not Supports(C, IDpccKnowledge1, AService) then
  begin
    AService := nil;
    Exit;
  end;
  if (AService.ContractVersion <> DPCC_KNOWLEDGE_CONTRACT)
     or ((AService.Capabilities and DPCC_CAP_DECLARING_UNITS) = 0) then
  begin
    AService := nil;
    Exit;
  end;
  Result := True;
end;

{ TDpccSource }

constructor TDpccSource.Create;
begin
  inherited Create;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := POLL_MS;
  FTimer.OnTimer := Tick;
  FTimer.Enabled := True;
end;

destructor TDpccSource.Destroy;
begin
  FreeAndNil(FTimer);
  inherited;
end;

procedure TDpccSource.Tick(Sender: TObject);
begin
  try
    // Available vergleicht mit dem zuletzt gesehenen Stand und laesst bei
    // einem Wechsel die Generation springen (uUnitKnowledge).
    TUnitKnowledge.Available;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      DpccLog('tick ' + E.Message);
  end;
end;

function TDpccSource.State(out AGeneration: Int64): Boolean;
var
  S : IDpccKnowledge1;
begin
  AGeneration := 0;
  Result := FindService(S) and (S.State <> DPCC_STATE_OFF);
  if Result then
    AGeneration := S.Generation;
end;

procedure TDpccSource.Query(const AFileName, AName: string; AWaitMs: Cardinal;
  out AAnswer: TUnitAnswer);
var
  S       : IDpccKnowledge1;
  Text    : string;
  Answer  : Integer;
  Indexing: Boolean;
begin
  AAnswer := Default(TUnitAnswer);
  AAnswer.Status := UK_ANSWER_NONE;
  if not FindService(S) then Exit;
  if AWaitMs > DPCC_MAX_WAIT_MS then
    AWaitMs := DPCC_MAX_WAIT_MS;
  Text := '';
  Answer := S.DeclaringUnits(AFileName, AName, AWaitMs, Text);
  case Answer of
    DPCC_ANSWER_READY:
      begin
        AAnswer.Status := UK_ANSWER_READY;
        AAnswer.Units := TUnitKnowledge.ParseAnswer(Text,
          (S.Capabilities and DPCC_CAP_SHORT_FORM) <> 0, Indexing);
        AAnswer.Indexing := Indexing or (S.State = DPCC_STATE_INDEXING);
      end;
    DPCC_ANSWER_PENDING:
      AAnswer.Status := UK_ANSWER_PENDING;
  else
    AAnswer.Status := UK_ANSWER_NONE;
  end;
end;

{ ---- Anmeldung ---- }

procedure RegisterDpccKnowledge;
begin
  // dpcc laeuft nur in der 32-Bit-IDE (dpcc docs/de/installation.md): in
  // der 64-Bit-IDE keine Quelle.
  if (SizeOf(Pointer) <> 4) or Assigned(GSource) then Exit;
  try
    if not TRepoSettings.QuickReadBool('UI', INI_KEY, True) then
    begin
      DpccLog('[UI] DpccKnowledge=0 - not registered');
      Exit;
    end;
    GSource := TDpccSource.Create;
    GToken := TUnitKnowledge.SetSource(GSource.State, GSource.Query);
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
    begin
      DpccLog('register ' + E.Message);
      FreeAndNil(GSource);
      GToken := 0;
    end;
  end;
end;

procedure UnregisterDpccKnowledge;
begin
  if GToken <> 0 then
  begin
    TUnitKnowledge.ClearSource(GToken);
    GToken := 0;
  end;
  FreeAndNil(GSource);
end;

procedure PrefetchDpccKnowledge(AStore: TCompilerMessageStore);
var
  Seen  : THashSet<string>;
  F     : string;
  M     : TCompilerMessage;
  Ident : string;
begin
  if not Assigned(GSource) or not Assigned(AStore) then Exit;
  try
    if not TUnitKnowledge.Available then Exit;
    Seen := THashSet<string>.Create;
    try
      for F in AStore.FileNames do
        for M in AStore.MessagesForFile(F) do
        begin
          if not SameText(M.Number, NUMBER_E2003) then Continue;
          Ident := TUnitKnowledge.QuotedIdentOf(M.Text);
          if (Ident = '') or Seen.Contains(LowerCase(Ident)) then Continue;
          Seen.Add(LowerCase(Ident));
          TUnitKnowledge.DeclaringUnits(F, Ident, 0);
          if Seen.Count >= UK_PREFETCH_MAX then Exit;
        end;
    finally
      Seen.Free;
    end;
  except
    on EStackExhausted do raise;
    on EAbort do raise;
    on E: Exception do
      DpccLog('prefetch ' + E.Message);
  end;
end;

initialization

finalization
  // Netz, falls der Abbau ueber die Registry nie lief.
  UnregisterDpccKnowledge;

end.
