# -*- coding: utf-8 -*-
"""Erzeugt die Projekt-Fixtures der Regeln SCA209-SCA217.

    python tests/fixtures/projectrefs/gen_fixtures.py

Grundlage ist Nicos Beispielprojekt aus dem Handtest H1 (RAD Studio 13,
2026-12-11, Konzept_ProjektFormEintraege 6a): Formular Unit1 mit
eingebettetem Frame, Frame Unit2, Datenmodul Unit3, reine Unit Unit4,
Formular Unit5 und das davon geerbte Formular Unit6. 'base' ist der
korrekte Stand (keine Regel meldet etwas); jeder weitere Ordner aendert
genau einen Eintrag, wie im Handtest (Generator dort: claude_h1/gen.py).

Die .dproj ist gekuerzt (nur die Teile, die die Leser brauchen), traegt
aber wie das Original ein UTF-8-BOM und CRLF. Ein XML-Kommentar mit einem
DCCReference prueft nebenbei, dass Kommentare nicht zaehlen.

Die Tests (uTestProjectDesignerFacts, uTestProjectDesignerRefs) pruefen
gegen feste Zeilennummern - wer hier etwas verschiebt, zieht die Tests
nach. Das Skript loescht und schreibt nur die Unterordner, die es kennt.
"""
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))


def wr(path, text, bom=False):
    data = text.replace('\r\n', '\n').replace('\n', '\r\n').encode('ascii')
    if bom:
        data = b'\xef\xbb\xbf' + data
    with open(path, 'wb') as f:
        f.write(data)


FORM_USES = ('uses\n'
             '  Winapi.Windows, Winapi.Messages, System.SysUtils, '
             'System.Variants, System.Classes, Vcl.Graphics,\n'
             '  Vcl.Controls, Vcl.Forms, Vcl.Dialogs%s;\n')


def form_pas(unit, cls, parent, extra_uses='', fields='', res='{$R *.dfm}\n'):
    return ('unit %s;\n\ninterface\n\n' % unit
            + FORM_USES % extra_uses
            + '\ntype\n  %s = class(%s)\n%s' % (cls, parent, fields)
            + '  private\n    { Private-Deklarationen }\n'
            + '  public\n    { Public-Deklarationen }\n  end;\n\n'
            + 'var\n  %s: %s;\n\nimplementation\n\n' % (cls[1:], cls)
            + res + '\nend.\n')


BASE = {
    'Unit1.pas': form_pas('Unit1', 'TForm1', 'TForm', ', Unit2',
                          '    Frame21: TFrame2;\n'),
    'Unit1.dfm': ('object Form1: TForm1\n  Left = 0\n  Top = 0\n'
                  "  Caption = 'Form1'\n  ClientHeight = 441\n"
                  '  ClientWidth = 624\n  Color = clBtnFace\n'
                  '  Font.Charset = DEFAULT_CHARSET\n'
                  '  Font.Color = clWindowText\n  Font.Height = -12\n'
                  "  Font.Name = 'Segoe UI'\n  Font.Style = []\n"
                  '  TextHeight = 15\n  inline Frame21: TFrame2\n'
                  '    Left = 132\n    Top = 71\n    Width = 300\n'
                  '    Height = 218\n    TabOrder = 0\n'
                  '    ExplicitLeft = 132\n    ExplicitTop = 71\n  end\nend\n'),
    'Unit2.pas': ('unit Unit2;\n\ninterface\n\nuses\n'
                  '  Winapi.Windows, Winapi.Messages, System.SysUtils, '
                  'System.Variants, System.Classes,\n'
                  '  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs;\n\n'
                  'type\n  TFrame2 = class(TFrame)\n  private\n'
                  '    { Private-Deklarationen }\n  public\n'
                  '    { Public-Deklarationen }\n  end;\n\n'
                  'implementation\n\n{$R *.dfm}\n\nend.\n'),
    'Unit2.dfm': ('object Frame2: TFrame2\n  Left = 0\n  Top = 0\n'
                  '  Width = 300\n  Height = 218\n  TabOrder = 0\nend\n'),
    'Unit3.pas': ('unit Unit3;\n\ninterface\n\nuses\n'
                  '  System.SysUtils, System.Classes;\n\n'
                  'type\n  TDataModule3 = class(TDataModule)\n  private\n'
                  '    { Private-Deklarationen }\n  public\n'
                  '    { Public-Deklarationen }\n  end;\n\n'
                  'var\n  DataModule3: TDataModule3;\n\nimplementation\n\n'
                  "{%CLASSGROUP 'Vcl.Controls.TControl'}\n\n{$R *.dfm}\n\nend.\n"),
    'Unit3.dfm': 'object DataModule3: TDataModule3\n  Height = 480\n  Width = 640\nend\n',
    'Unit4.pas': 'unit Unit4;\n\ninterface\n\nimplementation\n\nend.\n',
    'Unit5.pas': form_pas('Unit5', 'TForm5', 'TForm'),
    'Unit5.dfm': ('object Form5: TForm5\n  Left = 0\n  Top = 0\n'
                  "  Caption = 'Form5'\n  ClientHeight = 300\n"
                  '  ClientWidth = 400\n  Color = clBtnFace\n'
                  '  Font.Charset = DEFAULT_CHARSET\n'
                  '  Font.Color = clWindowText\n  Font.Height = -12\n'
                  "  Font.Name = 'Segoe UI'\n  Font.Style = []\n"
                  '  TextHeight = 15\nend\n'),
    'Unit6.pas': form_pas('Unit6', 'TForm6', 'TForm5', ', Unit5'),
    'Unit6.dfm': "inherited Form6: TForm6\n  Caption = 'Form6'\nend\n",
}

# Zeilen 5-10 = Unit1..Unit6, 17-20 = CreateForm (Tests verlassen sich darauf).
DPR = """program Project1;

uses
  Vcl.Forms,
  Unit1 in 'Unit1.pas' {Form1},
  Unit2 in 'Unit2.pas' {Frame2: TFrame},
  Unit3 in 'Unit3.pas' {DataModule3: TDataModule},
  Unit4 in 'Unit4.pas',
  Unit5 in 'Unit5.pas' {Form5},
  Unit6 in 'Unit6.pas' {Form6};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TForm1, Form1);
  Application.CreateForm(TDataModule3, DataModule3);
  Application.CreateForm(TForm5, Form5);
  Application.CreateForm(TForm6, Form6);
  Application.Run;
end.
"""

U2 = """        <DCCReference Include="Unit2.pas">
            <Form>Frame2</Form>
            <FormType>dfm</FormType>
            <DesignClass>TFrame</DesignClass>
        </DCCReference>
"""
U5 = """        <DCCReference Include="Unit5.pas">
            <Form>Form5</Form>
            <FormType>dfm</FormType>
        </DCCReference>
"""

# DCCReference-Zeilen: Unit1 17, Unit2 21, Unit3 26, Unit4 31, Unit5 32,
# Unit6 36.
DPROJ = """<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
    <PropertyGroup>
        <ProjectGuid>{5D6C1C1E-8A0B-4C4E-9E52-2B6C1A3F7D10}</ProjectGuid>
        <ProjectVersion>20.3</ProjectVersion>
        <FrameworkType>VCL</FrameworkType>
        <MainSource>Project1.dpr</MainSource>
        <Base>True</Base>
        <Config Condition="'$(Config)'==''">Debug</Config>
        <Platform Condition="'$(Platform)'==''">Win32</Platform>
        <AppType>Application</AppType>
    </PropertyGroup>
    <!-- auskommentiert, zaehlt nicht: <DCCReference Include="Ghost.pas"/> -->
    <ItemGroup>
        <DelphiCompile Include="$(MainSource)">
            <MainSource>MainSource</MainSource>
        </DelphiCompile>
        <DCCReference Include="Unit1.pas">
            <Form>Form1</Form>
            <FormType>dfm</FormType>
        </DCCReference>
""" + U2 + """        <DCCReference Include="Unit3.pas">
            <Form>DataModule3</Form>
            <FormType>dfm</FormType>
            <DesignClass>TDataModule</DesignClass>
        </DCCReference>
        <DCCReference Include="Unit4.pas"/>
""" + U5 + """        <DCCReference Include="Unit6.pas">
            <Form>Form6</Form>
            <FormType>dfm</FormType>
        </DCCReference>
        <BuildConfiguration Include="Base">
            <Key>Base</Key>
        </BuildConfiguration>
    </ItemGroup>
</Project>
"""

# Fremde Basis (Art unbekannt) und FMX-Formular fuer eigene Faelle.
UNIT7_PAS = ('unit Unit7;\n\ninterface\n\nuses\n  System.Classes, cxForms;\n\n'
             'type\n  TForm7 = class(TcxForm)\n  end;\n\nvar\n  Form7: TForm7;\n\n'
             'implementation\n\n{$R *.dfm}\n\nend.\n')
UNIT7_DFM = "object Form7: TForm7\n  Caption = 'Form7'\nend\n"
UNIT8_PAS = ('unit Unit8;\n\ninterface\n\nuses\n'
             '  System.SysUtils, System.Classes, FMX.Types, FMX.Forms;\n\n'
             'type\n  TForm8 = class(TForm)\n  end;\n\nvar\n  Form8: TForm8;\n\n'
             'implementation\n\n{$R *.fmx}\n\nend.\n')
UNIT8_FMX = "object Form8: TForm8\n  Caption = 'Form8'\nend\n"

VARIANTS = []


def var(name, dpr=(), dproj=(), files=(), add=None):
    VARIANTS.append((name, dpr, dproj, files, add or {}))


var('base')
var('A1_frame', dpr=[(" {Frame2: TFrame}", "")])
var('A1_form', dpr=[(" {Form5}", "")])
var('A1_dm', dpr=[(" {DataModule3: TDataModule}", "")])
var('A2_extra', dpr=[("Unit4 in 'Unit4.pas'", "Unit4 in 'Unit4.pas' {Form4}")])
var('A3_name', dpr=[("{Frame2: TFrame}", "{FrameX: TFrame}")])
var('A3_kind', dpr=[("{Frame2: TFrame}", "{Frame2}")])
var('A3_wrongkind', dpr=[("{Frame2: TFrame}", "{Frame2: TDataModule}")])
var('B1_frame_dc', dproj=[("            <DesignClass>TFrame</DesignClass>\n", "")])
var('B1_frame_all', dproj=[(U2, '        <DCCReference Include="Unit2.pas"/>\n')])
var('B1_frame_both', dpr=[(" {Frame2: TFrame}", "")],
    dproj=[(U2, '        <DCCReference Include="Unit2.pas"/>\n')])
var('B1_dm_dc', dproj=[("            <DesignClass>TDataModule</DesignClass>\n", "")])
var('B2_extra', dproj=[('<DCCReference Include="Unit4.pas"/>',
                        '<DCCReference Include="Unit4.pas">\n'
                        '            <Form>Form4</Form>\n'
                        '            <FormType>dfm</FormType>\n'
                        '        </DCCReference>')])
var('B3_kind', dproj=[("<DesignClass>TFrame</DesignClass>",
                       "<DesignClass>TDataModule</DesignClass>")])
var('C1_res', files=[('Unit5.pas', ("{$R *.dfm}\n", ""))])
var('C1_res_comment', files=[('Unit5.pas', ("{$R *.dfm}\n", "// {$R *.dfm}\n"))])
var('C2_frame_out', dpr=[("  Unit2 in 'Unit2.pas' {Frame2: TFrame},\n", "")],
    dproj=[(U2, "")])
var('C3_ancestor_out', dpr=[("  Unit5 in 'Unit5.pas' {Form5},\n", "")],
    dproj=[(U5, "")])
var('C4_dpr_only', dproj=[('        <DCCReference Include="Unit4.pas"/>\n', "")])
var('C4_dproj_only', dpr=[("  Unit4 in 'Unit4.pas',\n", "")])
var('C6_frame_create', dpr=[("  Application.Run;\n",
                             "  Application.CreateForm(TFrame2, Frame2);\n"
                             "  Application.Run;\n")])
var('X_foreign_base',
    dpr=[("  Unit6 in 'Unit6.pas' {Form6};\n",
          "  Unit6 in 'Unit6.pas' {Form6},\n  Unit7 in 'Unit7.pas';\n")],
    dproj=[('        <BuildConfiguration Include="Base">\n',
            '        <DCCReference Include="Unit7.pas">\n'
            '            <Form>Form7</Form>\n'
            '            <FormType>dfm</FormType>\n'
            '        </DCCReference>\n'
            '        <BuildConfiguration Include="Base">\n')],
    add={'Unit7.pas': UNIT7_PAS, 'Unit7.dfm': UNIT7_DFM})
var('X_fmx_formtype',
    dpr=[("  Unit6 in 'Unit6.pas' {Form6};\n",
          "  Unit6 in 'Unit6.pas' {Form6},\n  Unit8 in 'Unit8.pas' {Form8};\n")],
    dproj=[('        <BuildConfiguration Include="Base">\n',
            '        <DCCReference Include="Unit8.pas">\n'
            '            <Form>Form8</Form>\n'
            '            <FormType>dfm</FormType>\n'
            '        </DCCReference>\n'
            '        <BuildConfiguration Include="Base">\n')],
    add={'Unit8.pas': UNIT8_PAS, 'Unit8.fmx': UNIT8_FMX})


def main():
    for name, dpr_rep, dproj_rep, file_rep, add in VARIANTS:
        d = os.path.join(HERE, name)
        if os.path.isdir(d):
            shutil.rmtree(d)
        os.makedirs(d)
        files = dict(BASE)
        files.update(add)
        for fn, (a, b) in file_rep:
            assert a in files[fn], (name, fn, a)
            files[fn] = files[fn].replace(a, b, 1)
        p, x = DPR, DPROJ
        for a, b in dpr_rep:
            assert a in p, (name, a)
            p = p.replace(a, b, 1)
        for a, b in dproj_rep:
            assert a in x, (name, a)
            x = x.replace(a, b, 1)
        for fn, text in files.items():
            wr(os.path.join(d, fn), text)
        wr(os.path.join(d, 'Project1.dpr'), p)
        wr(os.path.join(d, 'Project1.dproj'), x, bom=True)
    print('%d Fixtures in %s' % (len(VARIANTS), HERE))


if __name__ == '__main__':
    main()
