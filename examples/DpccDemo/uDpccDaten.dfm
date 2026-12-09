object dmDpccDaten: TdmDpccDaten
  Height = 360
  Width = 560
  object conDemo: TFDConnection
    LoginPrompt = False
    Left = 48
    Top = 24
  end
  object qryKunden: TFDQuery
    Connection = conDemo
    SQL.Strings = (
      'select NR, NAME, ORT, PLZ, UMSATZ, SEIT, AKTIV'
      'from KUNDE'
      'where ORT = :ORT and NR > :AB')
    Left = 48
    Top = 96
    ParamData = <
      item
        Name = 'ORT'
        DataType = ftString
        ParamType = ptInput
      end
      item
        Name = 'AB'
        DataType = ftInteger
        ParamType = ptInput
      end>
    object qryKundenNR: TIntegerField
      FieldName = 'NR'
    end
    object qryKundenNAME: TStringField
      FieldName = 'NAME'
      Size = 40
    end
    object qryKundenORT: TStringField
      FieldName = 'ORT'
      Size = 40
    end
    object qryKundenPLZ: TStringField
      FieldName = 'PLZ'
      Size = 10
    end
    object qryKundenUMSATZ: TCurrencyField
      FieldName = 'UMSATZ'
    end
    object qryKundenSEIT: TDateField
      FieldName = 'SEIT'
    end
    object qryKundenAKTIV: TBooleanField
      FieldName = 'AKTIV'
    end
  end
  object dsKunden: TDataSource
    DataSet = qryKunden
    Left = 144
    Top = 96
  end
  object qryAuftraege: TFDQuery
    MasterSource = dsKunden
    MasterFields = 'NR'
    Connection = conDemo
    SQL.Strings = (
      'select A.NR, A.KUNDE_NR, A.DATUM, A.BETRAG as SUMME, A.STATUS'
      'from AUFTRAG A'
      'where A.KUNDE_NR = :NR')
    Left = 48
    Top = 168
    ParamData = <
      item
        Name = 'NR'
        DataType = ftInteger
        ParamType = ptInput
      end>
    object qryAuftraegeNR: TIntegerField
      FieldName = 'NR'
    end
    object qryAuftraegeKUNDE_NR: TIntegerField
      FieldName = 'KUNDE_NR'
    end
    object qryAuftraegeDATUM: TDateTimeField
      FieldName = 'DATUM'
    end
    object qryAuftraegeSUMME: TBCDField
      FieldName = 'SUMME'
      Precision = 15
      Size = 2
    end
    object qryAuftraegeSTATUS: TSmallintField
      FieldName = 'STATUS'
    end
    object qryAuftraegeKUNDENNAME: TStringField
      FieldKind = fkLookup
      FieldName = 'KUNDENNAME'
      LookupDataSet = qryKunden
      LookupKeyFields = 'NR'
      LookupResultField = 'NAME'
      KeyFields = 'KUNDE_NR'
      Size = 40
      Lookup = True
    end
  end
  object dsAuftraege: TDataSource
    DataSet = qryAuftraege
    Left = 144
    Top = 168
  end
  object qryUmsatz: TFDQuery
    Connection = conDemo
    SQL.Strings = (
      'select k.ORT, sum(a.BETRAG) as GESAMT, count(*) as ANZAHL'
      'from KUNDE k join AUFTRAG a on a.KUNDE_NR = k.NR'
      'group by k.ORT'
      'having sum(a.BETRAG) > :MINDEST')
    Left = 256
    Top = 96
  end
  object qryAlle: TFDQuery
    Connection = conDemo
    SQL.Strings = (
      'select * from KUNDE')
    Left = 256
    Top = 168
  end
  object qryKundeAuftrag: TFDQuery
    Connection = conDemo
    SQL.Strings = (
      'select k.*, a.*'
      'from KUNDE k join AUFTRAG a on a.KUNDE_NR = k.NR')
    Left = 256
    Top = 240
  end
  object spSperren: TFDStoredProc
    Connection = conDemo
    StoredProcName = 'KUNDE_SPERREN'
    Left = 376
    Top = 96
    ParamData = <
      item
        Position = 1
        Name = 'KUNDE_NR'
        DataType = ftInteger
        ParamType = ptInput
      end
      item
        Position = 2
        Name = 'GRUND'
        DataType = ftString
        ParamType = ptInput
        Size = 200
      end>
  end
end
