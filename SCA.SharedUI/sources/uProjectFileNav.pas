unit uProjectFileNav;

{$IFDEF FPC}{$mode delphiunicode}{$ENDIF}

// Wohin ein Fund in einer PROJEKTDATEI fuehrt - reine Regeln ohne VCL,
// ToolsAPI und Winapi, geteilt von IDE-Plugin und Standalone-EXE
// (Konzept_ProjektFormEintraege 4.6, Entscheid E3/E5). Getestet in
// TestProject (uTestProjectFileNav) und im FPC-Pruefstand
// (SCA.SharedUI/tools/run_fpc_pure.sh).
//
// Die Projektdatei-Familie SCA209-217 meldet Funde in .dpr/.dpk und in
// .dproj/.groupproj. Beide Arten lassen sich NICHT wie eine Unit oeffnen:
//   * .dpr/.dpk ist der Quelltext eines Projekts. Die IDE zeigt ihn nur
//     ueber das geladene Projekt ("Projekt > Quelltext anzeigen"); ein
//     File-Open auf die Datei laedt sie dagegen als PROJEKT.
//   * .dproj/.groupproj ist MSBuild-XML. Die IDE oeffnet sie immer als
//     Projekt bzw. Gruppe, nie als Text - und der Windows-Standardhandler
//     der Endung ist ebenfalls die IDE. Gezeigt wird sie deshalb in einem
//     Texteditor (Plugin: externes Programm; EXE: eingebauter Betrachter).

interface

type
  // Wie ein Fund geoeffnet wird, nach der Endung seiner Datei.
  TFindingFileOpener = (
    ffoUnit,           // .pas/.inc/... - gewoehnlicher Quelltext
    ffoFormText,       // .dfm/.lfm - Formular als Text
    ffoProjectSource,  // .dpr/.dpk - Projektquelltext (Pascal)
    ffoProjectXml      // .dproj/.groupproj - MSBuild-XML, nur im Texteditor
  );

// Der Oeffner zu einem Dateinamen (Gross-/Kleinschreibung egal).
function FindingFileOpenerOf(const AFileName: string): TFindingFileOpener;

// True fuer .dpr/.dpk/.dproj/.groupproj - Dateien, die die IDE beim
// Oeffnen als Projekt laedt und die der Windows-Standardhandler (die IDE)
// deshalb nicht als Text zeigt.
function IsProjectFileFinding(const AFileName: string): Boolean;

// True, wenn ein Scan-Ziel die Projektdatei-Pruefungen ausloest: .dproj
// und .groupproj (ssProject/ssProjectGroup). Ein Ordner-Scan kennt keine
// Projektliste, dort laufen SCA209-212/214-217 ohnehin nicht.
function IsProjectScanTarget(const APath: string): Boolean;

// Argumente fuer einen Texteditor, der AFile an ALine oeffnen soll. Fuer
// bekannte Editoren mit ihrer Zeilensyntax (Notepad++ '-n<Zeile>', VS Code
// '-g <Datei>:<Zeile>', Sublime '<Datei>:<Zeile>'); sonst nur die Datei -
// der Windows-Editor kennt keinen Zeilenschalter. Die Datei steht immer in
// Anfuehrungszeichen (Pfade mit Leerzeichen). ALine <= 0: nur die Datei.
// AEditorExe ist der Pfad oder Name des Programms; entscheidend ist nur
// sein Dateiname.
function TextEditorArgs(const AEditorExe, AFile: string; ALine: Integer): string;

implementation

uses
  System.SysUtils;

function FindingFileOpenerOf(const AFileName: string): TFindingFileOpener;
var
  Ext : string;
begin
  Ext := LowerCase(ExtractFileExt(AFileName));
  if (Ext = '.dfm') or (Ext = '.lfm') then
    Result := ffoFormText
  else if (Ext = '.dpr') or (Ext = '.dpk') then
    Result := ffoProjectSource
  else if (Ext = '.dproj') or (Ext = '.groupproj') then
    Result := ffoProjectXml
  else
    Result := ffoUnit;
end;

function IsProjectFileFinding(const AFileName: string): Boolean;
begin
  Result := FindingFileOpenerOf(AFileName) in [ffoProjectSource, ffoProjectXml];
end;

function IsProjectScanTarget(const APath: string): Boolean;
var
  Ext : string;
begin
  Ext := LowerCase(ExtractFileExt(Trim(APath)));
  Result := (Ext = '.dproj') or (Ext = '.groupproj');
end;

function TextEditorArgs(const AEditorExe, AFile: string; ALine: Integer): string;
var
  Exe    : string;
  Quoted : string;
begin
  Quoted := '"' + AFile + '"';
  if ALine <= 0 then
    Exit(Quoted);
  Exe := LowerCase(ExtractFileName(AEditorExe));
  if Exe = 'notepad++.exe' then
    Result := '-n' + IntToStr(ALine) + ' ' + Quoted
  else if (Exe = 'code.exe') or (Exe = 'code-insiders.exe') then
    Result := '-g "' + AFile + ':' + IntToStr(ALine) + '"'
  else if (Exe = 'sublime_text.exe') or (Exe = 'subl.exe') then
    Result := '"' + AFile + ':' + IntToStr(ALine) + '"'
  else
    Result := Quoted;
end;

end.
