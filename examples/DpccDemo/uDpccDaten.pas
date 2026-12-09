unit uDpccDaten;

// dpcc-Vorführung, Teil „Datenmodul“: Feld- und Parameternamen in Zeichenketten. Anleitung: DPCC.md, Abschnitt D.
// Abfragen, persistente Felder, Params, MasterSource und das Lookup-Feld stehen in uDpccDaten.dfm. Eine
// Datenbankverbindung braucht es nicht: dpcc liest Formulardatei, Quelltext und Schema-Dateien.
// In Delphi 12 öffnet „'“ die Liste nicht von selbst: Schreibmarke zwischen die Hochkommas, Strg+Leertaste.

interface

uses
  System.SysUtils, System.Classes, System.Variants, Data.DB, FireDAC.Stan.Intf, FireDAC.Stan.Option,
  FireDAC.Stan.Param, FireDAC.Stan.Error, FireDAC.DatS, FireDAC.Phys.Intf, FireDAC.DApt.Intf,
  FireDAC.Stan.Async, FireDAC.DApt, FireDAC.UI.Intf, FireDAC.Stan.Def, FireDAC.Stan.Pool, FireDAC.Phys,
  FireDAC.Comp.DataSet, FireDAC.Comp.Client;

const
  /// <summary>Artikel einer Gruppe.</summary>
  cSqlArtikel = 'select ART_NR, BEZEICHNUNG, PREIS from ARTIKEL where GRUPPE = :GRUPPE';

type
  TdmDpccDaten = class(TDataModule)
    conDemo: TFDConnection;
    qryKunden: TFDQuery;
    qryKundenNR: TIntegerField;
    qryKundenNAME: TStringField;
    qryKundenORT: TStringField;
    qryKundenPLZ: TStringField;
    qryKundenUMSATZ: TCurrencyField;
    qryKundenSEIT: TDateField;
    qryKundenAKTIV: TBooleanField;
    dsKunden: TDataSource;
    qryAuftraege: TFDQuery;
    qryAuftraegeNR: TIntegerField;
    qryAuftraegeKUNDE_NR: TIntegerField;
    qryAuftraegeDATUM: TDateTimeField;
    qryAuftraegeSUMME: TBCDField;
    qryAuftraegeSTATUS: TSmallintField;
    qryAuftraegeKUNDENNAME: TStringField;
    dsAuftraege: TDataSource;
    qryUmsatz: TFDQuery;
    qryAlle: TFDQuery;
    qryKundeAuftrag: TFDQuery;
    spSperren: TFDStoredProc;
  public
    /// <summary>FieldByName, FindField und die As…-Vorwahl.</summary>
    procedure Feldnamen;
    /// <summary>ParamByName, FindParam und gespeicherte Prozeduren.</summary>
    procedure Parameternamen;
    /// <summary>FieldValues, DS['…'], ParamValues, Locate und Lookup.</summary>
    procedure WerteUndListen;
    /// <summary>IndexFieldNames, MasterFields und die Eigenschaften des Lookup-Felds.</summary>
    procedure Eigenschaften;
    /// <summary>SQL im Quelltext der Routine.</summary>
    procedure SqlImQuelltext;
    /// <summary>CommandText einer zur Laufzeit erzeugten Datenmenge.</summary>
    procedure SqlMitCommandText;
    /// <summary>with Q do.</summary>
    procedure SqlMitWith;
    /// <summary>select * mit completion.schemaFiles.</summary>
    procedure SchemaDateien;
    /// <summary>Eigene Hilfsroutinen aus completion.fieldNameRoutines.</summary>
    procedure EigeneRoutinen;
  end;

var
  dmDpccDaten: TdmDpccDaten;

implementation

{%CLASSGROUP 'Vcl.Controls.TControl'}

uses
  Datasnap.DBClient, uDpccRoutinen;

{$R *.dfm}

procedure TdmDpccDaten.Feldnamen;
var
  Zeile: string;
  Umsatz: Currency;
  Nummer: Integer;
begin
  // dpcc D01 FieldByName: „NAME“ zwischen den Hochkommas löschen, Strg+Leertaste (Delphi 13 auch nach „'“) →
  //   NR, NAME, ORT, PLZ, UMSATZ, SEIT, AKTIV: die persistenten Felder von qryKunden.
  Zeile := qryKunden.FieldByName('NAME').AsString;
  // dpcc D02 As…-Vorwahl: „AsCurrency“ löschen, „.“ tippen → AsCurrency vorgewählt, Detail „Feld UMSATZ:
  //   TCurrencyField“. Ebenso SEIT → AsDateTime, AKTIV → AsBoolean, NR → AsInteger.
  Umsatz := qryKunden.FieldByName('UMSATZ').AsCurrency;
  // dpcc D03 Erwarteter Typ vor Feldart: „AsInteger“ löschen, „.“ → die zu Integer passenden Einträge vorn,
  //   AsInteger am Anfang der passenden.
  Nummer := qryKunden.FieldByName('NR').AsInteger;
  if qryKunden.FieldByName('AKTIV').AsBoolean then
    Zeile := Zeile + DateToStr(qryKunden.FieldByName('SEIT').AsDateTime);
  // dpcc D04 FindField und Fields.FieldByName: wie D01. Maus auf „ORT“ im String → „Persistentes Feld
  //   qryKundenORT: TStringField von qryKunden“.
  if qryKunden.FindField('ORT') <> nil then
    Zeile := Zeile + qryKunden.Fields.FieldByName('ORT').AsString;
  // dpcc D05 Spalten aus SQL.Strings samt Aliasnamen (qryUmsatz hat keine persistenten Felder) → ORT, GESAMT,
  //   ANZAHL. Maus auf „GESAMT“ → „Spalte der SQL-Anweisung von qryUmsatz“ mit der Anweisung.
  Umsatz := Umsatz + qryUmsatz.FieldByName('GESAMT').AsCurrency;
  Nummer := Nummer + qryUmsatz.FieldByName('ANZAHL').AsInteger;
  // dpcc D06 Master-Detail mit Lookup-Feld: → NR, KUNDE_NR, DATUM, SUMME, STATUS, KUNDENNAME;
  //   hinter „('SUMME').“ → AsCurrency (TBCDField), hinter „('DATUM').“ → AsDateTime.
  Zeile := Zeile + qryAuftraege.FieldByName('KUNDENNAME').AsString;
  Umsatz := Umsatz + qryAuftraege.FieldByName('SUMME').AsCurrency;
  qryKunden.Tag := Length(Zeile) + Nummer + Trunc(Umsatz);
end;

procedure TdmDpccDaten.Parameternamen;
begin
  // dpcc D10 ParamByName: → ORT, AB. Maus auf „AB“ → „Eintrag der Params-Sammlung von qryKunden (ftInteger)“.
  qryKunden.ParamByName('ORT').AsString := 'Berlin';
  // dpcc D11 As… bei Parametern: „AsInteger“ löschen, „.“ → AsInteger vorgewählt (DataType ftInteger).
  qryKunden.ParamByName('AB').AsInteger := 100;
  // dpcc D12 FindParam und Params.ParamByName: wie D10.
  if qryKunden.FindParam('ORT') <> nil then
    qryKunden.Params.ParamByName('AB').Value := Null;
  // dpcc D13 Platzhalter ohne Params-Sammlung: → MINDEST. Maus darauf → „Platzhalter :MINDEST der Anweisung
  //   von qryUmsatz“.
  qryUmsatz.ParamByName('MINDEST').AsCurrency := 1000;
  // dpcc D14 Gespeicherte Prozedur: → KUNDE_NR, GRUND aus der Params-Sammlung von spSperren.
  spSperren.ParamByName('KUNDE_NR').AsInteger := 1;
  spSperren.ParamByName('GRUND').AsString := 'Zahlungsverzug';
end;

procedure TdmDpccDaten.WerteUndListen;
var
  Wert: Variant;
begin
  // dpcc D20 FieldValues: zwischen den Hochkommas Strg+Leertaste → Feldnamen von qryKunden.
  Wert := qryKunden.FieldValues['NAME'];
  // dpcc D21 Kurzform DS['…']: nur mit Strg+Leertaste, das „'“ öffnet hier nie von selbst.
  Wert := Wert + qryKunden['ORT'];
  // dpcc D22 ParamValues (bei FireDAC an Params): → ORT, AB.
  qryKunden.Params.ParamValues['ORT'] := Wert;
  // dpcc D23 Locate mit „;“-Liste: „PLZ“ löschen, Strg+Leertaste hinter „ORT;“ → Felder ohne ORT; ein Eintrag
  //   ersetzt nur das Stück zwischen den „;“.
  if qryKunden.Locate('ORT;PLZ', VarArrayOf(['Berlin', '10115']), []) then
    // dpcc D24 Lookup: im ersten und im dritten Argument Feldnamen, auch als Liste.
    Wert := qryKunden.Lookup('NR', 1, 'NAME;ORT');
  qryKunden.Tag := Length(VarToStr(Wert));
end;

procedure TdmDpccDaten.Eigenschaften;
begin
  // dpcc D30 IndexFieldNames: zwischen den Hochkommas, auch hinter „;“ → Felder von qryKunden selbst.
  qryKunden.IndexFieldNames := 'ORT;NAME';
  // dpcc D31 MasterFields: → Felder der Master-Datenmenge (MasterSource dsKunden → qryKunden).
  qryAuftraege.MasterFields := 'NR';
  // dpcc D32 KeyFields: → Felder der Datenmenge, zu der das persistente Feld gehört (qryAuftraege).
  qryAuftraegeKUNDENNAME.KeyFields := 'KUNDE_NR';
  // dpcc D33 LookupKeyFields und LookupResultField: → Felder von LookupDataSet qryKunden.
  qryAuftraegeKUNDENNAME.LookupKeyFields := 'NR';
  qryAuftraegeKUNDENNAME.LookupResultField := 'NAME';
end;

procedure TdmDpccDaten.SqlImQuelltext;
var
  Q: TFDQuery;
  Zeile: string;
begin
  Zeile := 'A';
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := conDemo;
    // dpcc D40 SQL.Text über zwei Zeilen mit „+“: FieldByName → ART_NR, BEZEICHNUNG, PREIS; ParamByName →
    //   GRUPPE. Maus auf „BEZEICHNUNG“ → Block „Quelltext“ mit Verweis auf die Zeile der Zuweisung.
    Q.SQL.Text := 'select ART_NR, BEZEICHNUNG, PREIS from ARTIKEL ' +
      'where GRUPPE = :GRUPPE';
    Q.ParamByName('GRUPPE').AsString := Zeile;
    Q.Open;
    Zeile := Q.FieldByName('BEZEICHNUNG').AsString;
    // dpcc D41 SQL.Clear und SQL.Add in Reihenfolge: ab hier gilt die neue Anweisung → NR, NAME, MAIL; NR.
    Q.SQL.Clear;
    Q.SQL.Add('select NR, NAME, MAIL');
    Q.SQL.Add('from KUNDE where NR = :NR');
    Q.ParamByName('NR').AsInteger := 1;
    Q.Open;
    Zeile := Zeile + Q.FieldByName('MAIL').AsString;
    // dpcc D42 Konstante der Unit und sLineBreak: cSqlArtikel wird eingesetzt → ART_NR, BEZEICHNUNG, PREIS.
    Q.SQL.Text := cSqlArtikel + sLineBreak + 'order by BEZEICHNUNG';
    Zeile := Zeile + Q.FieldByName('PREIS').AsString;
    // dpcc D43 Open('…') von FireDAC: → NR, DATUM, BETRAG.
    Q.Open('select NR, DATUM, BETRAG from AUFTRAG where KUNDE_NR = :KUNDE', [1]);
    Zeile := Zeile + Q.FieldByName('BETRAG').AsString;
    // dpcc D44 ExecSQL('…'): ParamByName → STATUS, NR.
    Q.ExecSQL('update AUFTRAG set STATUS = :STATUS where NR = :NR', [2, 1]);
    Q.ParamByName('STATUS').AsInteger := 3;
    // dpcc D45 Unbekanntes Stück: die Bedingung kommt aus Format(…); die Spaltenliste besteht aus Literalen,
    //   also gelten NR und NAME. Die Herkunft zeigt „…“ für das unbekannte Stück.
    Q.SQL.Text := 'select NR, NAME from KUNDE where ' + Format('ORT = %s', [QuotedStr(Zeile)]);
    Zeile := Q.FieldByName('NAME').AsString;
  finally
    Q.Free;
  end;
  qryKunden.Tag := Length(Zeile);
end;

procedure TdmDpccDaten.SqlMitCommandText;
var
  Daten: TClientDataSet;
begin
  Daten := TClientDataSet.Create(nil);
  try
    // dpcc D46 CommandText: FieldByName → NR, NAME, ORT; Params.ParamByName → ORT.
    Daten.CommandText := 'select NR, NAME, ORT from KUNDE where ORT = :ORT';
    Daten.Params.ParamByName('ORT').AsString := 'Berlin';
    Daten.Tag := Daten.FieldByName('NAME').Size;
  finally
    Daten.Free;
  end;
end;

procedure TdmDpccDaten.SqlMitWith;
begin
  // dpcc D50 with Q do: FieldByName ohne Datenmenge davor gilt für qryUmsatz, „SQL.Text :=“ ohne „qryUmsatz.“
  //   zählt als Zuweisung an sie → ORT, KUNDEN.
  with qryUmsatz do
  begin
    SQL.Text := 'select ORT, count(*) as KUNDEN from KUNDE group by ORT';
    Open;
    Tag := FieldByName('KUNDEN').AsInteger;
  end;
end;

procedure TdmDpccDaten.SchemaDateien;
var
  Zeile: string;
begin
  // dpcc D60 select * mit completion.schemaFiles: → die Spalten von KUNDE aus dpcc\schema\kunde.sql, Detail
  //   etwa „Spalte von KUNDE: VARCHAR(40)“. Ohne die Einstellung bleibt die Liste leer.
  Zeile := qryAlle.FieldByName('NAME').AsString;
  // dpcc D61 Feldart aus dem Typtext: hinter „('UMSATZ').“ → AsCurrency vorgewählt (NUMERIC(15,2)).
  Zeile := Zeile + CurrToStr(qryAlle.FieldByName('UMSATZ').AsCurrency);
  // dpcc D62 Spalte aus ALTER TABLE: MAIL steht ebenfalls in der Liste.
  Zeile := Zeile + qryAlle.FieldByName('MAIL').AsString;
  // dpcc D63 Zwei Sterne mit JOIN: k.* und a.* → erst KUNDE, dann AUFTRAG aus dpcc\schema\auftrag\auftrag.sql
  //   (nur über das Muster „**“ gefunden).
  Zeile := Zeile + qryKundeAuftrag.FieldByName('BETRAG').AsString;
  qryAlle.Tag := Length(Zeile);
end;

procedure TdmDpccDaten.EigeneRoutinen;
var
  Zeile: string;
begin
  // dpcc D70 fieldNameRoutines: im zweiten Argument von GetStr Strg+Leertaste → Felder von qryKunden.
  Zeile := GetStr(qryKunden, 'NAME');
  // dpcc D71 Methode eines Helpers (TDpccDataSetHelper.Str): → Felder von qryKunden, dem Objekt vor dem Punkt.
  Zeile := Zeile + qryKunden.Str('ORT');
  // dpcc D72 Art „param“: im zweiten Argument von SetParam → ORT, AB.
  SetParam(qryKunden, 'ORT', Zeile);
end;

end.
