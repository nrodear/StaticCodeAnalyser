program DpccDemo;

uses
  Vcl.Forms,
  uDpccKlassen in 'uDpccKlassen.pas',
  uDpccSprache in 'uDpccSprache.pas',
  uDpccRoutinen in 'uDpccRoutinen.pas',
  uDpccDaten in 'uDpccDaten.pas' {dmDpccDaten: TDataModule},
  uDpccKunden in 'uDpccKunden.pas' {frmDpccKunden};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TdmDpccDaten, dmDpccDaten);
  Application.CreateForm(TfrmDpccKunden, frmDpccKunden);
  Application.Run;
end.
