unit uDpccKunden;

// dpcc-Vorführung, Teil „Formular“: Komponenten, Ereignisse und Formularwissen. Anleitung: DPCC.md, Abschnitt F.
// Jede Vorführstelle trägt eine Marke „dpcc Fnn“ (mit Strg+F suchen). Das Formular wird nicht automatisch
// erzeugt; es dient nur der Vorführung im Editor und im Designer.

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.Mask, Vcl.DBCtrls, Data.DB,
  FireDAC.Stan.Intf, FireDAC.Stan.Option, FireDAC.Stan.Param, FireDAC.Stan.Error, FireDAC.DatS,
  FireDAC.Phys.Intf, FireDAC.DApt.Intf, FireDAC.Stan.Async, FireDAC.DApt, FireDAC.Comp.DataSet,
  FireDAC.Comp.Client;

type
  // dpcc F15 Hover über Komponenten: Maus auf „qryArtikel“ → Block „Formular“ mit SQL-Text, Zahl der Parameter
  //   und Connection; „dsArtikel“ → DataSet; „edtBezeichnung“ → dsArtikel → qryArtikel, DataField; „cbxKunde“ →
  //   ListSource, KeyField, ListField; „btnSpeichern“ → Caption, Hint. Maus auf „TDBLookupComboBox“ →
  //   published-Mitglieder samt geerbter.
  TfrmDpccKunden = class(TForm)
    pnlKopf: TPanel;
    lblTitel: TLabel;
    edtSuche: TEdit;
    edtName: TDBEdit;
    edtBezeichnung: TDBEdit;
    cbxKunde: TDBLookupComboBox;
    btnSpeichern: TButton;
    btnLaden: TButton;
    qryArtikel: TFDQuery;
    dsArtikel: TDataSource;
    tmrTakt: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure KnopfClick(Sender: TObject);
  private
    FZaehler: Integer;
    procedure ZeigeBild;
  end;

var
  frmDpccKunden: TfrmDpccKunden;

implementation

uses
  uDpccDaten;

{$R *.dfm}

procedure TfrmDpccKunden.FormCreate(Sender: TObject);
begin
  FZaehler := 0;
  // dpcc F01 Ereignis zuweisen: „KnopfClick“ löschen, Strg+Leertaste → passende Methoden (KnopfClick,
  //   FormCreate), dann nil (bei „ni“ vorgewählt) und zuletzt „Neue Methode … btnLadenClick“.
  btnLaden.OnClick := KnopfClick;
  // dpcc F02 Formular selbst: „nil“ löschen → „Neue Methode … FormResize“ (benannt wie in Delphi).
  Self.OnResize := nil;
  // dpcc F03 Komponenten wie Felder: „edtSuche“ löschen, „edt“ und Strg+Leertaste → edtSuche, edtName,
  //   edtBezeichnung mit der Marke „Formular …“; „button“ findet btnSpeichern und btnLaden über ihren Typ.
  edtSuche.Text := '';
  // dpcc F04 Mengenmodus mit VCL-Typ: Schreibmarke hinter „akLeft, “, Strg+Leertaste → Überschrift
  //   „TAnchors · Menge von TAnchorKind“, akLeft, akTop, akRight angehakt.
  pnlKopf.Anchors := [akLeft, akTop, akRight];
  // dpcc F05 FindComponent: zwischen den Hochkommas Strg+Leertaste → alle Komponenten des Formulars.
  if FindComponent('btnSpeichern') <> nil then
    Inc(FZaehler);
  // dpcc F06 FindChildControl: → nur lblTitel und edtSuche, die direkten Steuerelemente von pnlKopf.
  if pnlKopf.FindChildControl('edtSuche') <> nil then
    Inc(FZaehler);
  // dpcc F07 DataField: → Felder von qryArtikel (edtBezeichnung.DataSource = dsArtikel → DataSet).
  edtBezeichnung.DataField := 'BEZEICHNUNG';
  // dpcc F08 DataField über ein anderes Datenmodul: edtName.DataSource = dmDpccDaten.dsKunden → qryKunden.
  edtName.DataField := 'NAME';
  // dpcc F09 KeyField und ListField (Liste mit „;“): → Felder von qryKunden über ListSource.
  cbxKunde.KeyField := 'NR';
  cbxKunde.ListField := 'NAME;ORT';
  // dpcc F10 SQL aus der .dfm: FieldByName → ART_NR, BEZEICHNUNG, PREIS, GRUPPE, KUNDE_NR; ParamByName → GRUPPE.
  qryArtikel.ParamByName('GRUPPE').AsString := 'A';
  lblTitel.Caption := qryArtikel.FieldByName('BEZEICHNUNG').AsString;
  // dpcc F11 Fremdes Datenmodul: → persistente Felder von qryKunden aus uDpccDaten.dfm; Maus auf „qryKunden“ →
  //   Block „Formular“ aus der Formulardatei des Datenmoduls.
  lblTitel.Hint := dmDpccDaten.qryKunden.FieldByName('ORT').AsString;
  // dpcc F12 Formatroutine der VCL: „d“ hinter „%“ löschen, Strg+Leertaste → Platzhalter, %d zuerst.
  ShowMessageFmt('%d Kunden', [FZaehler]);
  tmrTakt.Enabled := FZaehler > 0;
end;

procedure TfrmDpccKunden.KnopfClick(Sender: TObject);
begin
  // dpcc F13 Sender.: „(Sender as TButton).Caption“ löschen, „Sender.“ tippen → Mitglieder von TButton (KnopfClick
  //   hängt an btnSpeichern und btnLaden); übernehmen setzt „(Sender as TButton).“ davor.
  lblTitel.Caption := (Sender as TButton).Caption;
  // dpcc F16 Geerbte Gruppen: „ZeigeBild“ löschen, „Self.“ tippen → eigene Mitglieder, dann „Geerbt von TForm“,
  //   „Geerbt von TCustomForm“ …
  Self.ZeigeBild;
end;

procedure TfrmDpccKunden.ZeigeBild;
var
  // dpcc F14 Gleicher Name in zwei Units: „TBitmap“ löschen, „TBitm“ und Strg+Leertaste → TBitmap aus
  //   Vcl.Graphics mit „aktiv“ zuerst, TBitmap aus Winapi.Windows mit seiner Unit dahinter.
  Bild: TBitmap;
begin
  Bild := TBitmap.Create;
  try
    Bild.SetSize(16, 16);
    Canvas.Draw(0, 0, Bild);
  finally
    Bild.Free;
  end;
end;

end.
