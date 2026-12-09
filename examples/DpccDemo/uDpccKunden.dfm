object frmDpccKunden: TfrmDpccKunden
  Left = 0
  Top = 0
  Caption = 'dpcc - Vorfuehrung Kunden'
  ClientHeight = 240
  ClientWidth = 480
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OnCreate = FormCreate
  TextHeight = 15
  object pnlKopf: TPanel
    Left = 0
    Top = 0
    Width = 480
    Height = 49
    Align = alTop
    TabOrder = 0
    object lblTitel: TLabel
      Left = 16
      Top = 16
      Width = 43
      Height = 15
      Caption = 'Kunden'
    end
    object edtSuche: TEdit
      Left = 120
      Top = 12
      Width = 200
      Height = 23
      Hint = 'Suchbegriff'
      TabOrder = 0
      TextHint = 'Name oder Ort'
    end
  end
  object edtName: TDBEdit
    Left = 16
    Top = 64
    Width = 200
    Height = 23
    DataField = 'NAME'
    DataSource = dmDpccDaten.dsKunden
    TabOrder = 1
  end
  object edtBezeichnung: TDBEdit
    Left = 16
    Top = 96
    Width = 200
    Height = 23
    DataField = 'BEZEICHNUNG'
    DataSource = dsArtikel
    TabOrder = 2
  end
  object cbxKunde: TDBLookupComboBox
    Left = 16
    Top = 128
    Width = 200
    Height = 23
    DataField = 'KUNDE_NR'
    DataSource = dsArtikel
    KeyField = 'NR'
    ListField = 'NAME;ORT'
    ListSource = dmDpccDaten.dsKunden
    TabOrder = 3
  end
  object btnSpeichern: TButton
    Left = 16
    Top = 176
    Width = 97
    Height = 25
    Hint = 'Kunden speichern'
    Caption = 'Speichern'
    ParentShowHint = False
    ShowHint = True
    TabOrder = 4
    OnClick = KnopfClick
  end
  object btnLaden: TButton
    Left = 128
    Top = 176
    Width = 97
    Height = 25
    Caption = 'Laden'
    TabOrder = 5
    OnClick = KnopfClick
  end
  object qryArtikel: TFDQuery
    Connection = dmDpccDaten.conDemo
    SQL.Strings = (
      'select ART_NR, BEZEICHNUNG, PREIS, GRUPPE, KUNDE_NR'
      'from ARTIKEL'
      'where GRUPPE = :GRUPPE')
    Left = 320
    Top = 72
    ParamData = <
      item
        Name = 'GRUPPE'
        DataType = ftString
        ParamType = ptInput
      end>
  end
  object dsArtikel: TDataSource
    DataSet = qryArtikel
    Left = 400
    Top = 72
  end
  object tmrTakt: TTimer
    Enabled = False
    Left = 320
    Top = 144
  end
end
