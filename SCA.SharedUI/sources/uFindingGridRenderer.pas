unit uFindingGridRenderer;

// Gemeinsame TStringGrid-OnDrawCell-Logik fuer das Befund-Grid in IDE-Plugin
// und Standalone. Aus uIDEAnalyserForm.GridDrawCell + uMainForm.ResultGridDrawCell
// extrahiert; Aufrufer uebergeben einen Config-Record der die Plugin-Spezifika
// (Severity-Spalte, Theme, Zebra, Accent-Bar, Sort-Indicator) umschaltet.
//
// Ausserdem: TFindingGridLayout.SetColumnWidths fuer das Resize-Verhalten
// (Severity- und Typ-Spalten haben fixe Breite, "Regel"-Spalte fuellt den Rest).
//
// Und seit 2026-11-14 (Nico-Entscheid: das Haupt-Grid des Plugins bekommt
// gespeicherte Breiten wie das Datei-Fund-Panel) die gemeinsame
// Spaltendefinition beider Plugin-Grids (FINDING_COL_*, ColumnTitle), die
// Breiten-Persistenz fuer ein beliebiges Grid (GridWidthsText), das Grid mit
// Zieh-Ereignis (TColumnSizingGrid) und der Statustext eines Sprungs aus dem
// Grid (FindingJumpStatusText).

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes,
  Vcl.Graphics, Vcl.Grids, Vcl.Themes,
  uAnalyserTypes;  // TFindingSeverity (fuer GetCellSeverity-Callback)

const
  // Spalten des Fund-Grids im IDE-Plugin. Haupt-Grid (uIDEAnalyserForm) und
  // Datei-Fund-Panel (uFindingsPropertiesFrame) zeigen dieselben sechs
  // Spalten in dieser Reihenfolge und mit denselben Titeln (ColumnTitle);
  // bis 2026-11-14 stand die Definition doppelt - das Haupt-Grid mit festen
  // Indizes, das Panel mit eigenen Konstanten. IDEConfig (Schweregrad =
  // Spalte 5) zaehlt genauso. Die EXE hat fuenf Spalten und eigene Indizes.
  FINDING_COL_FILE     = 0;
  FINDING_COL_METHOD   = 1;
  FINDING_COL_LINE     = 2;
  FINDING_COL_TYPE     = 3;
  FINDING_COL_RULE     = 4;
  FINDING_COL_SEVERITY = 5;
  FINDING_COL_COUNT    = 6;

type
  // Virtual-Mode-Callback: liefert den Zell-Inhalt fuer (ACol, ARow). Wird
  // im OnDrawCell-Handler aufgerufen statt grid.Cells[] zu lesen. Damit
  // muessen die Forms keine Cells[]-Strings mehr pro Datenzeile
  // vorallokieren - bei 66k+ Befunden spart das deutlich Speicher
  // (32-Bit-Process-Limit). ARow = 0 ist immer der Header.
  TGridCellTextProc = reference to function(ACol, ARow: Integer): string;

  TFindingGridConfig = record
    // Spalte in der die SeverityText-Strings liegen ("Fehler"/"Error",
    // "Warnung"/"Warning", "Hinweis"/"Hint"). Standalone: 4, IDE: 5.
    SeverityColumn   : Integer;

    // True: Hintergrundfarben aus dem aktiven IDE-Theme ableiten (uAnalyserTheme
    // SeverityBg + StyleServices). False: hardcoded Pastell (BGR-Hex) wie der
    // alte Standalone-Pfad.
    UseTheme         : Boolean;

    // Sort-Indikator '^'/'v' an die Header-Caption haengen.
    ShowSortIndicator: Boolean;
    SortColumn       : Integer;     // -1 = nicht sortiert
    SortDescending   : Boolean;

    // Odd-Row-Tint (in Theme-Mode auf clBtnFace gemappt).
    ShowZebra        : Boolean;

    // 4px-Severity-Akzent-Streifen am linken Rand der Spalte 0.
    ShowAccentBar    : Boolean;

    // Datei-Spalte fett zeichnen.
    BoldFileColumn   : Boolean;

    // DT_END_ELLIPSIS am Text - bei zu schmaler Spalte "…" anhaengen
    // statt hart abzuschneiden.
    TruncateEllipsis : Boolean;

    // Optional: wenn gesetzt, wird der Zell-Inhalt aus dieser Callback
    // gezogen statt aus grid.Cells. Aktiviert den Virtual-Mode. Bei nil
    // bleibt das alte Verhalten (Cells[] wird verwendet) - Backwards-
    // Compatibility falls noch jemand Cells[] befuellt.
    GetCellText      : TGridCellTextProc;

    // Optional: liefert die Severity-Enum-Stufe fuer ARow direkt aus dem
    // Daten-Model. Wenn gesetzt, spart der Renderer sich pro gezeichneter
    // Zelle den zusaetzlichen GetCellText(SeverityColumn) + SeverityFromText-
    // String-Roundtrip - bei 150k+ Befunden sichtbar im Scroll-Frame.
    // Bei nil bleibt der Legacy-Pfad ueber CellText + SeverityFromText.
    GetCellSeverity  : TFunc<Integer, TFindingSeverity>;

    // Optional: liefert die TCustomStyleServices, die fuer Color-Auf-
    // loesungen verwendet werden soll. Bei nil wird die VCL-globale
    // Vcl.Themes.StyleServices verwendet (= TStyleManager.ActiveStyle).
    //
    // KRITISCH fuer das IDE-Plugin: das Plugin soll dem IDE-Theme
    // folgen (z.B. Dark), nicht dem aktiven VCL-Style (z.B. Mountain_
    // Mist). Die zwei koennen unterschiedlich sein. Der Provider holt
    // bei jedem Aufruf die aktuelle IDE-StyleServices via
    // IOTAIDEThemingServices.StyleServices.
    GetStyleServices : TFunc<TCustomStyleServices>;
  end;

  TFindingGridRenderer = class
  public
    class procedure DrawCell(Sender: TObject; ACol, ARow: Integer;
      Rect: TRect; State: TGridDrawState;
      const Config: TFindingGridConfig); static;

    // Default-Configs fuer die zwei Aufrufer. Bequeme Ein-Liner statt
    // 8 Felder pro Aufruf zu fuellen.
    class function StandaloneConfig: TFindingGridConfig; static;
    class function IDEConfig(ASortColumn: Integer;
      ASortDescending: Boolean): TFindingGridConfig; static;
  end;

  // Resize-Layout fuer das Befund-Grid: Severity- und Typ-Spalten haben
  // fixe Breite, "Regel"-Spalte fuellt den Rest minus Scrollbar. Wird
  // vom Frame.GridResize-Event-Handler aufgerufen (event-Binding muss
  // method-of-object bleiben, daher Wrapper im Frame).
  TFindingGridLayout = class
  public
    class procedure SetColumnWidths(AGrid: TStringGrid); static;
    // Spaltenbreiten <-> INI-Text ('90,85,40,...'). TryTextToWidths nimmt
    // nur eine Liste mit GENAU ACount Werten im Bereich
    // MIN_COL_WIDTH..MAX_COL_WIDTH an - ein Eintrag aus einer Fassung mit
    // anderer Spaltenzahl oder ein von Hand verdorbener Wert faellt damit
    // auf die Vorgabe zurueck, statt eine Spalte auf 0 oder 30000 px zu
    // stellen.
    const MIN_COL_WIDTH = 12;
    const MAX_COL_WIDTH = 4000;
    class function WidthsToText(const AWidths: array of Integer): string; static;
    class function TryTextToWidths(const AText: string; ACount: Integer;
      out AWidths: TArray<Integer>): Boolean; static;
    // Alle Spaltenbreiten eines Grids als INI-Text, auf 96 DPI normiert -
    // ein Eintrag gilt so auf jedem Monitor. Jeder Wert wird dabei auf
    // MIN_COL_WIDTH..MAX_COL_WIDTH geklemmt: das Grid nimmt beim Ziehen
    // jede Breite ab 2 px an, TryTextToWidths verwarf eine zugeschobene
    // Spalte und damit beim naechsten Start ALLE gespeicherten Breiten.
    // ApplyGridWidthsText setzt sie fuer die DPI des Grids zurueck; False
    // und das Grid bleibt, wie es ist, wenn der Text nicht GENAU ColCount
    // gueltige Werte traegt (TryTextToWidths, streng fuer von Hand
    // verdorbene Werte). Haupt-Grid und Datei-Fund-Panel teilen das.
    class function GridWidthsText(AGrid: TStringGrid): string; static;
    class function ApplyGridWidthsText(AGrid: TStringGrid;
      const AText: string): Boolean; static;
    // Ueberschrift einer Spalte (FINDING_COL_*), uebersetzt; leer fuer
    // einen unbekannten Index. Die EINE Quelle der Titel beider Grids.
    class function ColumnTitle(ACol: Integer): string; static;
    // Kopfzeile eines Fund-Grids: Cells[i, 0] := ColumnTitle(i).
    class procedure SetColumnTitles(AGrid: TStringGrid); static;
  end;

  // TStringGrid, das meldet, wenn der NUTZER eine Spalte mit der Maus
  // gezogen hat (OnUserColSized). ColWidthsChanged feuert auch bei jeder
  // programmatischen Breite (Aufbau, Strecken der Regel-Spalte,
  // DPI-Wechsel) - nur waehrend gsColSizing ist es die Maus:
  // TCustomGrid.MouseUp setzt die Breite, BEVOR es den Zustand
  // zuruecknimmt, und waehrend des Ziehens wandert nur die XOR-Linie
  // (Vcl.Grids, Delphi 13) - also EIN Ereignis je Ziehen. Haupt-Grid und
  // Datei-Fund-Panel behandeln gezogene Breiten damit gleich.
  TColumnSizingGrid = class(TStringGrid)
  strict private
    FOnUserColSized : TNotifyEvent;
  protected
    procedure ColWidthsChanged; override;
  public
    // Je abgeschlossenem Ziehen einer Spalte durch den Nutzer EIN Aufruf;
    // nie fuer programmatisch gesetzte Breiten.
    property OnUserColSized: TNotifyEvent
      read FOnUserColSized write FOnUserColSized;
  end;

  // Ergebnis eines Sprungs aus dem Fund-Grid in den Editor.
  TFindingJumpOutcome = (
    fjoOpened,      // .pas: Datei vorn, Caret auf der Fundzeile
    fjoDfmAsText,   // .dfm: als Text vorn, Caret auf der Fundzeile
    fjoTextEditor,  // .dproj/.groupproj (oder .dpr ohne geladenes Projekt):
                    // an einen externen Texteditor uebergeben - die IDE
                    // zeigte sie nur als Projekt (Konzept_ProjektForm-
                    // Eintraege 4.6, E5)
    fjoNotOpened);  // kein Sprung - der Editor zeigt, was er vorher zeigte

const
  // Ergebnis eines Sprungs je Erfolgsmeldung des Editors (Index True =
  // gesprungen): .pas ueber TIDEEditor.ShowFileCenteredAtLine, .dfm ueber
  // OpenFileAtLine = ofmDfmAsText. Ohne Erfolg ist nichts geoeffnet, egal
  // welche Datei.
  PAS_JUMP_OUTCOME : array[Boolean] of TFindingJumpOutcome =
    (fjoNotOpened, fjoOpened);
  DFM_JUMP_OUTCOME : array[Boolean] of TFindingJumpOutcome =
    (fjoNotOpened, fjoDfmAsText);

// Die Statuszeile zu einem Sprung. Bis 2026-11-14 meldete das Haupt-Grid
// "Opened" auch, wenn der Sprung nicht zustande kam - etwa wenn der Nutzer
// die Rueckfrage der IDE beim Schliessen des Form-Moduls abbrach oder der
// Fund keine Zeile hat.
function FindingJumpStatusText(AOutcome: TFindingJumpOutcome;
  const AFileName: string; ALine: Integer): string;

implementation

// noinspection-file ClassPerFile, EmptyArgumentList, GroupedDeclaration, LongParamList, PublicField, TooLongLine, UnsortedUses, UnusedLocalVar, UnusedParameter, UnusedPublicMember
// Self-scan Stil-Cluster - im jeweiligen File idiomatisch oder Hot-Path-bedingt.

uses
  // uAnalyserTypes ist bereits in der interface-uses (fuer TFindingSeverity
  // im Config-Record); doppelte Listung wuerde Delphi 12 mit E2004
  // "Bezeichner redeklariert" abbrechen.
  System.Math,     // EnsureRange, Min - Breiten klemmen, Titel je Spalte
  uAnalyserPalette, uAnalyserTheme,
  uLocalization;   // _() - Spaltentitel und Statustext eines Sprungs

const
  // Hardcoded Pastell-Hintergrund fuer Standalone (UseTheme=False).
  // BGR-Hex-Format - $RRGGBB im Editor liest sich verwirrend.
  COLOR_ERROR_FALLBACK   = TColor($00C0C0FF); // hellrot
  COLOR_WARNING_FALLBACK = TColor($00C0FFFF); // hellgelb

class function TFindingGridRenderer.StandaloneConfig: TFindingGridConfig;
begin
  Result.SeverityColumn    := 4;
  Result.UseTheme          := False;
  Result.ShowSortIndicator := False;
  Result.SortColumn        := -1;
  Result.SortDescending    := False;
  Result.ShowZebra         := False;
  Result.ShowAccentBar     := False;
  Result.BoldFileColumn    := False;
  Result.TruncateEllipsis  := False;
end;

class function TFindingGridRenderer.IDEConfig(ASortColumn: Integer;
  ASortDescending: Boolean): TFindingGridConfig;
begin
  Result.SeverityColumn    := FINDING_COL_SEVERITY;
  Result.UseTheme          := True;
  Result.ShowSortIndicator := True;
  Result.SortColumn        := ASortColumn;
  Result.SortDescending    := ASortDescending;
  Result.ShowZebra         := True;
  Result.ShowAccentBar     := True;
  Result.BoldFileColumn    := True;
  Result.TruncateEllipsis  := True;
end;

class procedure TFindingGridRenderer.DrawCell(Sender: TObject;
  ACol, ARow: Integer; Rect: TRect; State: TGridDrawState;
  const Config: TFindingGridConfig);
var
  // grid wird im outer-body zu TStringGrid(Sender); CellText (nested)
  // greift erst danach darauf zu - FP des Nested-Closure-Pattern.
  grid     : TStringGrid;
  bgColor  : TColor;
  txtRect  : TRect;
  HeaderBg : TColor;
  HeaderFg : TColor;
  SepLine  : TColor;
  HeaderText: string;
  SevEnum   : TFindingSeverity;
  SevBg     : TColor;
  Accent    : TColor;
  IndR      : TRect;
  DtFlags   : Cardinal;
  Styles    : TCustomStyleServices;
  function CellText(Col, Row: Integer): string;
  begin
    if Assigned(Config.GetCellText) then
      Result := Config.GetCellText(Col, Row)
    else
      Result := grid.Cells[Col, Row];
  end;
begin
  grid := TStringGrid(Sender);
  txtRect := Rect;
  InflateRect(txtRect, -4, 0);

  // Style-Services-Lookup: IDE-Plugin liefert via Config.GetStyleServices
  // die Theming.StyleServices (IDE-Theme-spezifisch). Standalone und alle
  // anderen Caller bekommen den VCL-globalen Fallback.
  Styles := nil;
  if Assigned(Config.GetStyleServices) then
    Styles := Config.GetStyleServices();
  if not Assigned(Styles) then
    Styles := Vcl.Themes.StyleServices;

  // ---- Header-Zeile -------------------------------------------------------
  if ARow = 0 then
  begin
    if Config.UseTheme then
    begin
      HeaderBg := Styles.GetSystemColor(clBtnFace);
      HeaderFg := Styles.GetSystemColor(clBtnText);
      SepLine  := Styles.GetSystemColor(cl3DDkShadow);
    end
    else
    begin
      HeaderBg := clBtnFace;
      HeaderFg := clWindowText;
      SepLine  := cl3DDkShadow;
    end;

    grid.Canvas.Brush.Color := HeaderBg;
    grid.Canvas.FillRect(Rect);

    // Trennlinie unten (nur im Theme-Mode optisch wichtig)
    if Config.UseTheme then
    begin
      grid.Canvas.Pen.Color := SepLine;
      grid.Canvas.MoveTo(Rect.Left,  Rect.Bottom - 1);
      grid.Canvas.LineTo(Rect.Right, Rect.Bottom - 1);
    end;

    grid.Canvas.Brush.Style := bsClear;
    grid.Canvas.Font.Name   := 'Segoe UI';
    grid.Canvas.Font.Size   := 8;
    grid.Canvas.Font.Style  := [fsBold];
    grid.Canvas.Font.Color  := HeaderFg;

    HeaderText := CellText(ACol, ARow);
    if Config.ShowSortIndicator and (ACol = Config.SortColumn) then
    begin
      if Config.SortDescending then
        HeaderText := HeaderText + ' v'
      else
        HeaderText := HeaderText + ' ^';
    end;

    DrawText(grid.Canvas.Handle, PChar(HeaderText), -1, txtRect,
      DT_SINGLELINE or DT_VCENTER or DT_LEFT or DT_NOPREFIX);
    Exit;
  end;

  // ---- Datenzeilen --------------------------------------------------------
  // Severity einmal pro Zelle bestimmen. Wenn GetCellSeverity gesetzt ist,
  // spart der Direkt-Enum-Lookup einen GetCellText(SeverityColumn)-Aufruf +
  // SeverityFromText-String-Parse pro Zelle - bei 150k+ Befunden spuerbar
  // beim Scrollen. Legacy-Pfad bleibt fuer Aufrufer die den Callback (noch)
  // nicht setzen.
  if Assigned(Config.GetCellSeverity) then
    SevEnum := Config.GetCellSeverity(ARow)
  else if (Config.SeverityColumn >= 0) and
          (Config.SeverityColumn < grid.ColCount) then
    SevEnum := SeverityFromText(CellText(Config.SeverityColumn, ARow))
  else
    SevEnum := fsUnknown;

  if Config.UseTheme then
  begin
    // SeverityBg-Overload mit explizitem Styles — sonst wuerde die VCL-
    // globale StyleServices verwendet (= falscher Style im IDE-Plugin
    // wenn VCL-Style != IDE-Theme).
    SevBg := SeverityBg(SevEnum, clWindow, Styles);
    if SevBg <> clNone then
      bgColor := SevBg
    else if Config.ShowZebra and Odd(ARow) then
      bgColor := Styles.GetSystemColor(clBtnFace) // theme-konformes Zebra
    else
      bgColor := Styles.GetSystemColor(clWindow);
  end
  else
  begin
    // Standalone-Fallback ohne Theme: hardcoded Pastell aus dem Enum (kein
    // String-Vergleich mehr, eindeutig + sprachunabhaengig).
    case SevEnum of
      fsError:   bgColor := COLOR_ERROR_FALLBACK;
      fsWarning: bgColor := COLOR_WARNING_FALLBACK;
    else
      bgColor := clWindow;
    end;
  end;

  if gdSelected in State then
  begin
    if Config.UseTheme then
      bgColor := Styles.GetSystemColor(clHighlight)
    else
      bgColor := clHighlight;
  end;

  grid.Canvas.Brush.Color := bgColor;
  grid.Canvas.FillRect(Rect);
  grid.Canvas.Brush.Style := bsClear;

  // 4px Severity-Akzent-Streifen am linken Rand der Spalte 0 (Datei).
  if Config.ShowAccentBar and (ACol = FINDING_COL_FILE) and (SevEnum <> fsUnknown) then
  begin
    Accent := SeverityAccent(SevEnum);
    if Accent <> clNone then
    begin
      IndR.Left   := Rect.Left;
      IndR.Top    := Rect.Top;
      IndR.Right  := Rect.Left + 4;
      IndR.Bottom := Rect.Bottom;
      grid.Canvas.Brush.Color := Accent;
      grid.Canvas.FillRect(IndR);
      grid.Canvas.Brush.Style := bsClear;
    end;
  end;

  grid.Canvas.Font.Name := 'Segoe UI';
  grid.Canvas.Font.Size := 8;
  if gdSelected in State then
  begin
    if Config.UseTheme then
      grid.Canvas.Font.Color := Styles.GetSystemColor(clHighlightText)
    else
      grid.Canvas.Font.Color := clHighlightText;
  end
  else
  begin
    if Config.UseTheme then
      grid.Canvas.Font.Color := Styles.GetSystemColor(clWindowText)
    else
      grid.Canvas.Font.Color := clWindowText;
  end;

  // Datei-Spalte (Spalte 0 - in EXE und Plugin) fett, ausser bei Selektion.
  if Config.BoldFileColumn and (ACol = FINDING_COL_FILE) and (not (gdSelected in State)) then
    grid.Canvas.Font.Style := [fsBold]
  else
    grid.Canvas.Font.Style := [];

  DtFlags := DT_SINGLELINE or DT_VCENTER or DT_LEFT or DT_NOPREFIX;
  if Config.TruncateEllipsis then
    DtFlags := DtFlags or DT_END_ELLIPSIS;

  DrawText(grid.Canvas.Handle, PChar(CellText(ACol, ARow)),
    -1, txtRect, DtFlags);
end;

{ TFindingGridLayout }

class procedure TFindingGridLayout.SetColumnWidths(AGrid: TStringGrid);
const
  COL_SEV_W  = 90;  // Schweregrad-Spalte fix
  COL_TYPE_W = 110; // Typ-Spalte fix
var
  used, regelW: Integer;
begin
  if not Assigned(AGrid) then Exit;
  AGrid.ColWidths[FINDING_COL_TYPE]     := COL_TYPE_W;
  AGrid.ColWidths[FINDING_COL_SEVERITY] := COL_SEV_W;
  used := AGrid.ColWidths[FINDING_COL_FILE] + AGrid.ColWidths[FINDING_COL_METHOD] +
          AGrid.ColWidths[FINDING_COL_LINE] + COL_TYPE_W + COL_SEV_W +
          GetSystemMetrics(SM_CXVSCROLL);
  regelW := AGrid.ClientWidth - used;
  if regelW > 80 then
    AGrid.ColWidths[FINDING_COL_RULE] := regelW;
end;

class function TFindingGridLayout.WidthsToText(
  const AWidths: array of Integer): string;
var
  Parts : TArray<string>;
  i     : Integer;
begin
  SetLength(Parts, Length(AWidths));
  for i := 0 to High(AWidths) do
  begin
    Parts[i] := IntToStr(AWidths[i]);
  end;
  Result := string.Join(',', Parts);
end;

class function TFindingGridLayout.TryTextToWidths(const AText: string;
  ACount: Integer; out AWidths: TArray<Integer>): Boolean;
var
  Parts : TArray<string>;
  i, W  : Integer;
begin
  Result := False;
  AWidths := nil;
  Parts := AText.Split([',']);
  if (ACount <= 0) or (Length(Parts) <> ACount) then Exit;
  SetLength(AWidths, ACount);
  for i := 0 to ACount - 1 do
  begin
    if not TryStrToInt(Trim(Parts[i]), W) or
       (W < MIN_COL_WIDTH) or (W > MAX_COL_WIDTH) then
    begin
      AWidths := nil;
      Exit;
    end;
    AWidths[i] := W;
  end;
  Result := True;
end;

function GridPPI(AGrid: TStringGrid): Integer;
// DPI, in der das Grid gerade misst; 96, solange es keine hat.
begin
  Result := AGrid.CurrentPPI;
  if Result <= 0 then
  begin
    Result := 96;
  end;
end;

class function TFindingGridLayout.GridWidthsText(AGrid: TStringGrid): string;
var
  W   : TArray<Integer>;
  i   : Integer;
  PPI : Integer;
begin
  Result := '';
  if not Assigned(AGrid) then Exit;
  PPI := GridPPI(AGrid);
  SetLength(W, AGrid.ColCount);
  for i := 0 to AGrid.ColCount - 1 do
  begin
    W[i] := EnsureRange(MulDiv(AGrid.ColWidths[i], 96, PPI),
      MIN_COL_WIDTH, MAX_COL_WIDTH);
  end;
  Result := WidthsToText(W);
end;

class function TFindingGridLayout.ApplyGridWidthsText(AGrid: TStringGrid;
  const AText: string): Boolean;
var
  W   : TArray<Integer>;
  i   : Integer;
  PPI : Integer;
begin
  Result := False;
  if not Assigned(AGrid) then Exit;
  if not TryTextToWidths(AText, AGrid.ColCount, W) then Exit;
  PPI := GridPPI(AGrid);
  for i := 0 to AGrid.ColCount - 1 do
  begin
    AGrid.ColWidths[i] := MulDiv(W[i], PPI, 96);
  end;
  Result := True;
end;

class function TFindingGridLayout.ColumnTitle(ACol: Integer): string;
begin
  case ACol of
    FINDING_COL_FILE     : Result := _('File');
    FINDING_COL_METHOD   : Result := _('Method');
    FINDING_COL_LINE     : Result := _('Line');
    FINDING_COL_TYPE     : Result := _('Type');
    FINDING_COL_RULE     : Result := _('Rule');
    FINDING_COL_SEVERITY : Result := _('Severity');
  else
    begin
      Result := '';
    end;
  end;
end;

class procedure TFindingGridLayout.SetColumnTitles(AGrid: TStringGrid);
var
  i : Integer;
begin
  if not Assigned(AGrid) then Exit;
  for i := 0 to Min(FINDING_COL_COUNT, AGrid.ColCount) - 1 do
  begin
    AGrid.Cells[i, 0] := ColumnTitle(i);
  end;
end;

{ TColumnSizingGrid }

procedure TColumnSizingGrid.ColWidthsChanged;
begin
  inherited;
  if (FGridState = gsColSizing) and Assigned(FOnUserColSized) then
  begin
    FOnUserColSized(Self);
  end;
end;

function FindingJumpStatusText(AOutcome: TFindingJumpOutcome;
  const AFileName: string; ALine: Integer): string;
var
  Name : string;
begin
  Name := ExtractFileName(AFileName);
  case AOutcome of
    fjoOpened    : Result := Format(_('Opened: %s  Line: %d'), [Name, ALine]);
    fjoDfmAsText : Result := Format(_('DFM as text: %s  Line: %d'), [Name, ALine]);
    fjoTextEditor: Result := Format(_('Opened in text editor: %s  Line: %d'), [Name, ALine]);
  else
    begin
      // Ein Fund ohne Zeile meldet keine "Line: 0" - die liest sich wie
      // ein Fehler; gesprungen wird ohne Zeile ohnehin nicht.
      if ALine > 0 then
      begin
        Result := Format(_('Not opened: %s  Line: %d'), [Name, ALine]);
      end
      else
      begin
        Result := Format(_('Not opened: %s'), [Name]);
      end;
    end;
  end;
end;

end.
