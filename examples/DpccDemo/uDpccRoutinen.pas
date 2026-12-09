unit uDpccRoutinen;

// dpcc-Vorführung: eigene Hilfsroutinen für Feld- und Parameternamen (Einstellung completion.fieldNameRoutines,
// siehe dpcc\settings.beispiel.json) und ein Typ für die Ausschlussliste. Aufgerufen werden die Routinen in
// uDpccDaten (Marken D70 bis D72); TDpccVerborgen dient in uDpccSprache als „+ Unit“-Eintrag (S20, S21).
// Anleitung: DPCC.md.

interface

uses
  System.SysUtils, System.Variants, Data.DB, FireDAC.Comp.Client;

type
  /// <summary>Kurzzugriffe auf Felder einer Datenmenge.</summary>
  TDpccDataSetHelper = class helper for TDataSet
  public
    /// <summary>Text des Feldes AFeld.</summary>
    /// <param name="AFeld">Name des Feldes</param>
    function Str(const AFeld: string): string;
  end;

  /// <summary>Verschwindet aus der Liste, sobald „*.TDpccVerborgen“ in der Ausschlussliste steht.</summary>
  TDpccVerborgen = class
  end;

/// <summary>Text des Feldes AFeld der Datenmenge ADataSet.</summary>
/// <param name="ADataSet">die Datenmenge</param>
/// <param name="AFeld">Name des Feldes</param>
function GetStr(ADataSet: TDataSet; const AFeld: string): string;

/// <summary>Setzt den Parameter AName der Abfrage AQuery.</summary>
/// <param name="AQuery">die Abfrage</param>
/// <param name="AName">Name des Parameters</param>
/// <param name="AWert">neuer Wert</param>
procedure SetParam(AQuery: TFDQuery; const AName: string; const AWert: Variant);

implementation

uses
  FireDAC.Stan.Param;

function TDpccDataSetHelper.Str(const AFeld: string): string;
begin
  Result := FieldByName(AFeld).AsString;
end;

function GetStr(ADataSet: TDataSet; const AFeld: string): string;
begin
  Result := ADataSet.FieldByName(AFeld).AsString;
end;

procedure SetParam(AQuery: TFDQuery; const AName: string; const AWert: Variant);
begin
  AQuery.ParamByName(AName).Value := AWert;
end;

end.
