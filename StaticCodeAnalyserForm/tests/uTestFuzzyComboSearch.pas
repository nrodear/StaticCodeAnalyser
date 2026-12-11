unit uTestFuzzyComboSearch;

// Tests fuer uFuzzyComboSearch (SCA.SharedUI) - und fuer das Datei-Fund-
// Panel, das seinen Zeilen-Filter daraus bezieht: Filter-Treffer,
// Spaltenbreiten-Text und die Toolbar-Zeile mit Schweregrad-Combo und
// Filterfeld (uFindingsPropertiesFrame).
//
// Der Kern-Test ist SelChange_DoesNotNotifyHost. Er haelt fest, was die
// urspruengliche Fassung falsch machte: VCLs OnSelect ist CBN_SELCHANGE,
// und Windows sendet das AUCH beim Blaettern mit den Pfeiltasten. Dort
// den Host zu benachrichtigen kostete je Pfeiltaste einen Filterlauf
// ueber alle Befunde plus einen Neuaufbau der ~200 Eintraege.
// Committed wird jetzt bei CBN_CLOSEUP.

interface

uses
  DUnitX.TestFramework,
  System.SysUtils, System.Classes,
  Vcl.Forms, Vcl.StdCtrls, Vcl.Controls, Vcl.Grids,
  Winapi.Windows, Winapi.Messages,
  uMethodd12,             // TLeakFinding im Sprung-Callback des Panels
  uFuzzyComboSearch,
  uFuzzyMatch,            // FuzzyMatch/FuzzyMatchRow/FuzzyMatchTerms (seit 2026-11-28 VCL-frei)
  uFindingGridRenderer,   // TFindingGridLayout: Breiten <-> INI-Text
  uFindingsPropertiesFrame;   // Toolbar-Zeile und Vorschau-Navigation des Panels

type
  // ---- Zeilen-Filter des Datei-Fund-Panels: reine Funktion ------------
  [TestFixture]
  TTestFuzzyMatchRow = class
  public
    [Test] procedure EmptyQuery_MatchesEverything;
    [Test] procedure Substring_InAnyCell_Matches;
    [Test] procedure Fuzzy_InOneCell_Matches;
    [Test] procedure ScatteredLetters_InLongMessage_DoNotMatch;
    [Test] procedure Terms_AreAnded_AcrossCells;
    [Test] procedure OneTermMissing_NoMatch;
    [Test] procedure CaseInsensitive;
    [Test] procedure LettersSpreadOverTwoCells_DoNotMatch;
  end;

  // ---- Spaltenbreiten-Persistenz: Text hin und zurueck ----------------
  [TestFixture]
  TTestGridWidthsText = class
  public
    [Test] procedure RoundTrip_KeepsValues;
    [Test] procedure WrongCount_Rejected;
    [Test] procedure NonNumeric_Rejected;
    [Test] procedure OutOfRange_Rejected;
    [Test] procedure Whitespace_Tolerated;
    [Test] procedure EmptyText_Rejected;
  end;

  // ---- Toolbar-Zeile des Panels: die Aufteilung als reine Rechnung ----
  [TestFixture]
  TTestSplitToolbarRest = class
  public
    [Test] procedure EvenRest_FillsTheRowExactly;
    [Test] procedure OddRest_BothStillEqual_OnePixelFree;
    [Test] procedure TooNarrow_WidthIsZeroNotNegative;
    [Test] procedure NoButtonsNoGap_SplitsInHalf;
  end;

  // ---- Toolbar-Zeile gegen den ECHTEN Frame ---------------------------
  // Nutzer-Auftrag 2026-11-13: das Filterfeld steht nicht allein in einer
  // Zeile, sondern neben der Schweregrad-Combo, und ist IMMER so gross
  // wie sie. Geprueft werden die Fenster, nicht die gewuenschten Werte -
  // eine csDropDownList-Combo bekommt ihre Hoehe von Windows.
  [TestFixture]
  TTestPanelToolbarLayout = class
  strict private
    FForm   : TForm;
    FFrame  : TFindingsPropertiesFrame;
    FCombo  : TComboBox;
    FFilter : TEdit;
    procedure CreateWindows;
    procedure AssertSameBox(const AContext: string);
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Filter_SitsInToolbarRow_RightOfCombo;
    [Test] procedure SameBox_RightAfterWindowCreation;
    [Test] procedure SameBox_AtEveryPanelWidth;
    [Test] procedure FieldsGrowWithThePanel;
    [Test] procedure FieldsFillTheRowRightOfTheButtons;
    [Test] procedure SameBox_AfterDpiChange;
    [Test] procedure SameBox_AfterWindowRecreate;
    [Test] procedure SameBox_AfterThemeRefresh;
    [Test] procedure TabOrder_ButtonsThenComboThenFilter;
  end;

  // ---- Vorschau-Navigation des Panels: Frist je Ausloeser -------------
  // Nutzer-Auftrag 2026-11-13: beim Scrollen mit dem Mausrad sprang der
  // Editor an jedem Zwischenhalt. Reine Funktionen - welcher Ausloeser
  // welche Frist bekommt und ob er den Sprung erzwingt.
  [TestFixture]
  TTestPanelNavTiming = class
  public
    [Test] procedure Click_ShortDelay_Forced;
    [Test] procedure Key_ItsOwnDelay_NotForced;
    [Test] procedure Wheel_LongDelay_NotForced;
    [Test] procedure Wheel_WaitsClearlyLongerThanClickAndKey;
    [Test] procedure OnlyTheClickIsForced;
  end;

  // ---- Mausrad gegen den ECHTEN Frame ---------------------------------
  // Die VCL feuert beim Rad erst OnMouseWheel, bewegt dann die Auswahl und
  // feuert dabei OnClick. Geprueft wird, was am Ende beim Callback des
  // Panels ankommt - in Echtzeit ueber den Timer des Frames. Die Pruefungen
  // sind so gebaut, dass eine langsame Maschine sie nicht kippen kann: ein
  // Timer feuert nie zu frueh, und gewartet wird auf das Ereignis, nicht auf
  // die Uhr.
  [TestFixture]
  TTestPanelWheelNav = class
  strict private
    FForm       : TForm;
    FFrame      : TFindingsPropertiesFrame;
    FGrid       : TStringGrid;
    FJumps      : Integer;
    FLastLine   : string;
    FLastMode   : TFindingNavMode;
    // Tick des letzten Rad-Ereignisses und der kleinste Abstand, in dem
    // danach ein Sprung kam (High(Cardinal): noch keiner).
    FHasNotch   : Boolean;
    FNotchTick  : Cardinal;
    FMinSinceNotch : Cardinal;
    // Der Sprung laeuft im Timer des Frames: eine Exception dort faengt
    // TApplication.HandleException - ohne OnException als MELDUNGSBOX, an
    // der der Testlauf haengen bliebe. Hier wird sie stattdessen
    // festgehalten und laesst den Test scheitern.
    FSavedOnException : TExceptionEvent;
    FHooked           : Boolean;
    FHandlerError     : string;
    procedure AppException(Sender: TObject; E: Exception);
    procedure AssertNothingRaisedInHandlers;
    procedure FrameJump(Sender: TObject; Finding: TLeakFinding;
      Mode: TFindingNavMode);
    procedure Notch;
    procedure ClickRow;
    procedure PumpFor(AMilliseconds: Cardinal);
    function  PumpUntilJumps(ACount: Integer): Boolean;
    function  PumpUntilLine(const ALine: string): Boolean;
    procedure ForgetJumps;
    procedure AssertNoJumpBeforeTheWheelRested;
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Wheel_JumpsOnlyAfterTheWheelRests;
    [Test] procedure Wheel_ManyNotches_OneJump_ToTheRestRow;
    [Test] procedure Wheel_NotchesWithPauses_NoJumpInBetween;
    [Test] procedure Wheel_AtListEnd_NoJump_NextClickStillForced;
    [Test] procedure Click_StillJumps_AlsoOnTheSameRow;
    [Test] procedure PreviewJump_WhileTheFormIsHidden_RaisesNothing;
  end;

  // ---- Fuzzy-Bewertung: reine Funktion, kein Fenster noetig -----------
  [TestFixture]
  TTestFuzzyMatch = class
  public
    [Test] procedure Subsequence_Matches;
    [Test] procedure MissingChar_NoMatch;
    [Test] procedure WrongOrder_NoMatch;
    [Test] procedure EmptyPattern_MatchesEverything;
    [Test] procedure WordStart_ScoresHigherThanMiddle;
    [Test] procedure Consecutive_ScoresHigherThanScattered;
  end;

  // ---- Ereignis-Vertrag gegen eine echte TComboBox --------------------
  [TestFixture]
  TTestFuzzyComboEvents = class
  strict private
    FForm   : TForm;
    FCombo  : TComboBox;
    FSearch : TFuzzyComboSearch;
    FChangeCount : Integer;
    FSelectCount : Integer;
    procedure HostChange(Sender: TObject);
    procedure HostSelect(Sender: TObject);
    procedure SendNotify(ANotifyCode: Word);
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure SelChange_DoesNotNotifyHost;
    [Test] procedure SelChange_DoesNotRebuildList;
    [Test] procedure CloseUp_NotifiesHostOnce;
    [Test] procedure CloseUp_WithoutChange_DoesNotNotify;
    [Test] procedure CloseUp_KeepsTagOfSelectedEntry;
    [Test] procedure NoHits_ListNeverEmpty;
    [Test] procedure NoHits_CommitDoesNotRaise;
    [Test] procedure Resync_ReselectingPreviousEntry_NotifiesAgain;
    [Test] procedure Resync_TakesCurrentSelectionAsCommitted;
    [Test] procedure NoteHostSelection_AlignsCommitGateWithDisplay;
    // Bugfix 06.09.2026 (Nico-Meldung, beide Oberflaechen): bei
    // MAUS-Auswahl sendet Windows CLOSEUP VOR SELCHANGE; das danach
    // eintreffende EN_CHANGE-Echo des Text-Updates armierte den
    // Entprell-Timer neu und die Fuzzy-Reduktion fror die Liste auf
    // den gewaehlten Eintrag ein - jede weitere Auswahl war tot.
    [Test] procedure MouseOrder_EditEcho_DoesNotShrinkList;
    [Test] procedure MouseOrder_SecondSelection_NotifiesAgain;
    [Test] procedure TypedFullTextOfOtherEntry_StillFilters;
    // Event-Review 06.09.2026: Trenner-Klick springt jetzt in BEIDEN
    // Wirten zum ersten Eintrag der Sektion (vorher Host-Sonderweg im
    // Plugin, den das Separator-Gate unerreichbar machte), und die
    // Maus-Reihenfolge hinterlaesst kein stales -1-Pending mehr.
    [Test] procedure SeparatorCommit_Keyboard_JumpsToFirstEntryOfSection;
    [Test] procedure SeparatorClick_MouseOrder_DoesNotSwallowNextSelection;
    [Test] procedure ArrowBrowse_EditEcho_DoesNotShrinkList;
    [Test] procedure ComboFreedBeforeHelper_DestroyDoesNotTouchIt;
    // Event-Review 06.09.2026, Enter-Pfad (Nicos Kernfrage): Enter nach
    // Fuzzy-Tippen lief in den Leer-Zweig (Tippen erzeugt kein
    // CBN_SELCHANGE, der Listen-Neuaufbau laesst ItemIndex = -1) und
    // verwarf Eingabe UND Reduktion. Jetzt committet ein EINDEUTIGES
    // Tipp-Ziel; mehrdeutige Eingaben verwerfen weiterhin bewusst.
    [Test] procedure Enter_TypedUnambiguous_CommitsSingleHit;
    [Test] procedure Enter_TypedAmbiguous_DoesNotCommit;
    [Test] procedure Enter_OnSelectedEntry_NotifiesOnceDespiteCloseUp;
    // Chargen-Review 06.09. (Runde 2): der Einzeltreffer-Commit gilt
    // nur fuer EXPLIZITE Gesten (Enter/Fokusverlust) - ein Zuklappen
    // kommt auch von Escape; die Live-Auswahl schlaegt ein aelteres
    // Blaetter-Pending; Hinweiszeilen-Klicks und Trenner am Listenende
    // committen nichts.
    [Test] procedure EscapeCloseUp_AfterTyping_DoesNotCommit;
    [Test] procedure FocusLoss_UnambiguousTyping_Commits;
    [Test] procedure ArrowBrowseOpen_ThenMouseClick_CommitsClickedEntry;
    [Test] procedure NoMatchesRow_ClickInStaleWindow_DoesNotCommit;
    [Test] procedure SeparatorAtEnd_RestoresPreviousSelection;
    // E4-Aufloesung (D6, 2026-09-19): Escape ist NIE eine Geste.
    [Test] procedure EscapeBrowse_CloseUpCommitsNothing;
    [Test] procedure EscapeClosedList_DoesNotPoisonNextClick;
  end;

  // ---- Haupt-Grid: dieselbe Fuzzy-Suche wie das Panel -----------------
  // Nico-Entscheid 2026-11-14: das Haupt-Grid des Plugins filtert mit der
  // Treffer-Regel des Datei-Fund-Panels. Geprueft werden die vorab
  // zerlegte Anfrage (FuzzySearchTerms), die Faltung jenseits von ASCII
  // und der Fuzzy-Zweig von TFindingFilter.Matches - samt der
  // Teilstring-Suche, die der EXE bleibt (ohne SearchTerms).
  [TestFixture]
  TTestMainGridFuzzySearch = class
  strict private
    FFinding : TLeakFinding;
    function Hits(const AQuery: string): Boolean;
    function SubstringHits(const AQuery: string): Boolean;
  public
    [Setup]    procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure SearchTerms_TrimmedSplitLowered;
    [Test] procedure SearchTerms_OnlyBlanks_MatchesEverything;
    [Test] procedure Umlauts_FoldBothWays;
    // $HIGHCHARUNICODE-Falle (2026-11-15): "AChar < #128" verglich mit U+20AC.
    [Test] procedure Fold_BelowEuroSign_Lowered;
    [Test] procedure SubstringSearch_FoldsUmlauts;
    [Test] procedure Fuzzy_AcrossFields_Matches;
    [Test] procedure Fuzzy_TermNowhere_NoMatch;
    [Test] procedure FullPath_StillFiltersByFolder;
    [Test] procedure KindKeywords_StillSearched;
    [Test] procedure WithoutTerms_SubstringSearchUnchanged;
    [Test] procedure Terms_WinOverSearchLow;
    // Obermengen-Zusage des CHANGELOG: was die alte Teilstring-Suche fand,
    // findet die neue Suche auch - mit den Phrasen von damals.
    [Test] procedure OldSubstringQueries_StillMatch;
    // Review m9: unscharf zaehlt im Pfad nur der Dateiname - 'fm' traefe
    // sonst jeden Fund unter einem Ordner 'FooModule'.
    [Test] procedure Fuzzy_InPath_OnlyTheFileName;
  end;

  // ---- Gemeinsame Spalten und gezogene Breiten beider Plugin-Grids ----
  // Haupt-Grid und Datei-Fund-Panel teilen seit 2026-11-14 Spalten, Titel,
  // das Zieh-Ereignis (TColumnSizingGrid) und den Breiten-Text je Grid.
  [TestFixture]
  TTestFindingGridColumns = class
  strict private
    FUserSized : Integer;
    procedure CountUserSized(Sender: TObject);
  public
    [Test] procedure Titles_ForAllColumns_DistinctAndEmptyOutside;
    // Die Zuordnung Spalte -> msgid ist der Vertrag "die msgids bleiben".
    [Test] procedure Titles_KeepTheirMsgids;
    [Test] procedure SetColumnTitles_FillsHeaderRow;
    [Test] procedure ProgrammaticWidth_IsNoUserSizing;
    [Test] procedure FinishedDrag_FiresOnce;
    [Test] procedure GridWidthsText_RoundTrip;
    // Die 96-DPI-Normierung wirklich gerechnet: Grids mit 144 und 120 DPI.
    [Test] procedure GridWidthsText_NormalisesTo96Dpi;
    // Review m2: eine fast zugeschobene Spalte darf beim naechsten Start
    // nicht den ganzen Satz verwerfen.
    [Test] procedure GridWidthsText_ClampsToTheReadableRange;
    [Test] procedure ApplyGridWidthsText_Invalid_GridUnchanged;
  end;

  // ---- Statuszeile nach einem Sprung aus dem Haupt-Grid ----------------
  // Projekt-Punkt 7 (2026-11-13): nach einem gescheiterten Sprung meldete
  // die Statuszeile "Opened: ...".
  [TestFixture]
  TTestFindingJumpStatus = class
  public
    [Test] procedure Outcome_FromKindAndSuccess;
    [Test] procedure NotOpened_DiffersFromOpened_NamesFileAndLine;
    [Test] procedure Texts_ShowFileNameNotPath;
    // Ein Fund ohne Zeile meldet keine "Line: 0".
    [Test] procedure NotOpened_WithoutLine_HasNoLineNumber;
    // Projektdatei-Fund im externen Texteditor (Konzept_ProjektForm-
    // Eintraege, E5).
    [Test] procedure TextEditor_OwnText_NamesFileAndLine;
  end;

implementation

// noinspection-file ClassPerFile, EmptyVisibilitySection, DuplicateString, GodClass, HardcodedString
// Mehrere Fixtures in einer Unit: die reine Bewertungsfunktion und der
// Ereignis-Vertrag gehoeren fachlich zusammen und sollen zusammen
// gefunden werden; die Fixtures des Datei-Fund-Panels (Zeilen-Filter,
// Spaltenbreiten, Toolbar-Zeile) stehen beim Matcher, den es benutzt.
// 'public' direkt nach dem Klassenkopf ist die
// DUnitX-Form (Testmethoden muessen sichtbar sein). Der Beispielstring
// 'SCA003  SQLInjection' wiederholt sich absichtlich - er ist der
// Pruefgegenstand mehrerer Faelle. GodClass: eine DUnitX-Fixture
// waechst mit jedem Ereignis-Regressionsfall - die Testmethoden SIND
// der Katalog, eine Aufspaltung wuerde nur das Setup duplizieren.
// HardcodedString: 'Rule20'/'Rule1' sind FIXTURE-EINGABEN in das
// Tipp-Feld, keine nutzersichtbaren Texte.

uses
  System.Types,                  // Point
  System.Generics.Collections,   // TObjectList - Funde fuer das Panel
  uSCAConsts,                    // fkConcatToFormat - Fundart der Testfunde
  uFindingFilter,                // TFindingFilter.Matches - Suche des Haupt-Grids
  uLocalization;                 // _() - die msgids der Spaltentitel

const
  SEPARATOR_TAG = -1;
  // Zeichenfolge, die garantiert keinen Eintrag trifft - genau die
  // Eingabe, mit der die Listenindex-Ausnahme gemeldet wurde.
  NO_MATCH_QUERY = 'tesgvfljkmnlkm';

{ TTestFuzzyMatchRow }

const
  // Eine Zeile, wie das Panel sie zeigt: File/Method/Line/Type/Rule/Severity.
  ROW_FILE   = 'uOrderForm.pas';
  ROW_METHOD = 'TOrderForm.SaveClick';
  ROW_LINE   = '142';
  ROW_TYPE   = 'Vulnerability';
  ROW_RULE   = 'SQL injection: query text is concatenated from user input';
  ROW_SEV    = 'Error';

function RowHits(const AQuery: string): Boolean;
begin
  Result := FuzzyMatchRow(AQuery,
    [ROW_FILE, ROW_METHOD, ROW_LINE, ROW_TYPE, ROW_RULE, ROW_SEV]);
end;

procedure TTestFuzzyMatchRow.EmptyQuery_MatchesEverything;
begin
  Assert.IsTrue(RowHits(''), 'leere Anfrage filtert nichts');
  Assert.IsTrue(RowHits('   '), 'nur Leerraum filtert nichts');
end;

procedure TTestFuzzyMatchRow.Substring_InAnyCell_Matches;
begin
  Assert.IsTrue(RowHits('orderform'), 'Datei-Spalte');
  Assert.IsTrue(RowHits('142'), 'Zeilen-Spalte');
  Assert.IsTrue(RowHits('concatenated'), 'Rule-Spalte');
  Assert.IsTrue(RowHits('err'), 'Severity-Spalte');
end;

procedure TTestFuzzyMatchRow.Fuzzy_InOneCell_Matches;
begin
  Assert.IsTrue(RowHits('sqlinj'),
    'Luecke ueber die Wortgrenze: SQL injection');
  Assert.IsTrue(RowHits('savclk'),
    'CamelCase-Kuerzel im Methodennamen: SaveClick');
end;

procedure TTestFuzzyMatchRow.ScatteredLetters_InLongMessage_DoNotMatch;
begin
  // q..x..t kommen in der Meldung in dieser Reihenfolge vor, aber weit
  // verstreut - ohne Guete-Schwelle traefe das jede lange Zeile.
  Assert.IsFalse(RowHits('qxt'),
    'verstreute Einzelbuchstaben sind kein Treffer');
end;

procedure TTestFuzzyMatchRow.Terms_AreAnded_AcrossCells;
begin
  Assert.IsTrue(RowHits('order sql error'),
    'jeder Begriff trifft eine andere Spalte');
end;

procedure TTestFuzzyMatchRow.OneTermMissing_NoMatch;
begin
  Assert.IsFalse(RowHits('order warning'),
    'der zweite Begriff steht in keiner Spalte');
end;

procedure TTestFuzzyMatchRow.CaseInsensitive;
begin
  Assert.IsTrue(RowHits('VULNERAB'));
  Assert.IsTrue(RowHits('SaveCLICK'));
end;

procedure TTestFuzzyMatchRow.LettersSpreadOverTwoCells_DoNotMatch;
begin
  // 'pas142' stuende nur ueber die Spaltengrenze Datei|Zeile hinweg -
  // gesucht wird je Zelle, nicht ueber die verkettete Zeile.
  Assert.IsFalse(FuzzyMatchRow('pas142', ['uOrderForm.pas', '142']));
end;

{ TTestGridWidthsText }

procedure TTestGridWidthsText.RoundTrip_KeepsValues;
var
  Text : string;
  W    : TArray<Integer>;
begin
  Text := TFindingGridLayout.WidthsToText([90, 85, 40, 72, 240, 64]);
  Assert.AreEqual('90,85,40,72,240,64', Text);
  Assert.IsTrue(TFindingGridLayout.TryTextToWidths(Text, 6, W));
  Assert.AreEqual<Integer>(6, Length(W));
  Assert.AreEqual<Integer>(90, W[0]);
  Assert.AreEqual<Integer>(240, W[4]);
  Assert.AreEqual<Integer>(64, W[5]);
end;

procedure TTestGridWidthsText.WrongCount_Rejected;
var
  W : TArray<Integer>;
begin
  // Eintrag aus einer Fassung mit fuenf Spalten darf sechs nicht stellen.
  Assert.IsFalse(TFindingGridLayout.TryTextToWidths('95,40,72,200,56', 6, W));
  Assert.AreEqual<Integer>(0, Length(W));
end;

procedure TTestGridWidthsText.NonNumeric_Rejected;
var
  W : TArray<Integer>;
begin
  Assert.IsFalse(TFindingGridLayout.TryTextToWidths('90,abc,40', 3, W));
end;

procedure TTestGridWidthsText.OutOfRange_Rejected;
var
  W : TArray<Integer>;
begin
  Assert.IsFalse(TFindingGridLayout.TryTextToWidths('90,0,40', 3, W),
    'Breite 0 wuerde die Spalte unsichtbar machen');
  Assert.IsFalse(TFindingGridLayout.TryTextToWidths('90,-5,40', 3, W));
  Assert.IsFalse(TFindingGridLayout.TryTextToWidths('90,99999,40', 3, W));
end;

procedure TTestGridWidthsText.Whitespace_Tolerated;
var
  W : TArray<Integer>;
begin
  Assert.IsTrue(TFindingGridLayout.TryTextToWidths(' 90 , 85 ,40', 3, W));
  Assert.AreEqual<Integer>(85, W[1]);
end;

procedure TTestGridWidthsText.EmptyText_Rejected;
var
  W : TArray<Integer>;
begin
  Assert.IsFalse(TFindingGridLayout.TryTextToWidths('', 6, W));
end;

{ TTestSplitToolbarRest }

procedure TTestSplitToolbarRest.EvenRest_FillsTheRowExactly;
var
  S : TToolbarSplit;
begin
  // 348 px Toolbar, drei Buttons a 26, Abstand 4: Rest 262 -> 2 x 131.
  S := SplitToolbarRest(348, 78, 4);
  Assert.AreEqual<Integer>(131, S.FieldWidth);
  Assert.AreEqual<Integer>(82, S.FirstLeft,
    'das erste Feld beginnt hinter Buttons + Abstand');
  Assert.AreEqual<Integer>(217, S.SecondLeft,
    'das zweite hinter dem ersten + Abstand');
  Assert.AreEqual<Integer>(348, S.SecondLeft + S.FieldWidth,
    'und endet am rechten Rand');
end;

procedure TTestSplitToolbarRest.OddRest_BothStillEqual_OnePixelFree;
var
  S : TToolbarSplit;
begin
  S := SplitToolbarRest(349, 78, 4);
  Assert.AreEqual<Integer>(131, S.FieldWidth,
    'das ungerade Pixel bekommt KEINES der beiden Felder');
  Assert.AreEqual<Integer>(348, S.SecondLeft + S.FieldWidth,
    'es bleibt rechts frei');
end;

procedure TTestSplitToolbarRest.TooNarrow_WidthIsZeroNotNegative;
var
  S : TToolbarSplit;
begin
  S := SplitToolbarRest(50, 78, 4);
  Assert.AreEqual<Integer>(0, S.FieldWidth);
  Assert.AreEqual<Integer>(82, S.FirstLeft);
  Assert.AreEqual<Integer>(86, S.SecondLeft);
  // Grenze: der Rest reicht genau fuer die beiden Abstaende.
  Assert.AreEqual<Integer>(0, SplitToolbarRest(86, 78, 4).FieldWidth);
  Assert.AreEqual<Integer>(0, SplitToolbarRest(87, 78, 4).FieldWidth,
    'ein einzelnes Restpixel laesst sich nicht teilen');
  Assert.AreEqual<Integer>(1, SplitToolbarRest(88, 78, 4).FieldWidth);
end;

procedure TTestSplitToolbarRest.NoButtonsNoGap_SplitsInHalf;
var
  S : TToolbarSplit;
begin
  S := SplitToolbarRest(100, 0, 0);
  Assert.AreEqual<Integer>(50, S.FieldWidth);
  Assert.AreEqual<Integer>(0, S.FirstLeft);
  Assert.AreEqual<Integer>(50, S.SecondLeft);
end;

{ TTestPanelToolbarLayout }

function FindChild(AParent: TWinControl; AClass: TControlClass): TControl;
// Erstes Kind-Control der Klasse, in die Tiefe. Die Felder des Frames sind
// strict private - das Panel hat aber genau EINE Combo und EIN Edit.
var
  i : Integer;
begin
  for i := 0 to AParent.ControlCount - 1 do
  begin
    Result := AParent.Controls[i];
    if Result is AClass then Exit;
    if Result is TWinControl then
    begin
      Result := FindChild(TWinControl(Result), AClass);
      if Assigned(Result) then Exit;
    end;
  end;
  Result := nil;
end;

function WindowBox(AControl: TWinControl): TRect;
// Das wirkliche Fenster, nicht die VCL-Eigenschaften.
begin
  Winapi.Windows.GetWindowRect(AControl.Handle, Result);
end;

function ButtonsEnd(ABar: TWinControl): Integer;
// Rechte Kante des rechtesten Toolbar-Buttons; 0 ohne Button.
var
  i : Integer;
begin
  Result := 0;
  for i := 0 to ABar.ControlCount - 1 do
  begin
    if (ABar.Controls[i] is TButton)
       and (ABar.Controls[i].BoundsRect.Right > Result) then
    begin
      Result := ABar.Controls[i].BoundsRect.Right;
    end;
  end;
end;

function NewHiddenForm: TForm;
// Das Formular der Panel-Tests - nie sichtbar, kein Fenster stiehlt Fokus.
begin
  Result := TForm.CreateNew(nil);
  Result.ClientWidth  := 480;
  Result.ClientHeight := 320;
end;

function NewPanelIn(AForm: TForm): TFindingsPropertiesFrame;
// Das Datei-Fund-Panel in AForm (das Formular besitzt es).
//
// Der Frame erzeugt schon im KONSTRUKTOR Fenster: die Eintraege der
// Schweregrad-Combo leben im Windows-Control (EnsureComboItems). Ein Frame
// ohne Parent haengt sein Fenster dafuer an das Application-Fenster
// (TCustomFrame.CreateParams). Das hat jede GUI-Anwendung, auch die IDE -
// diese Konsolen-Exe nicht (TApplication.CreateHandle prueft IsConsole),
// dort endete der Konstruktor in "Element 'FindingsPropertiesFrame' hat kein
// uebergeordnetes Fenster". Fuer genau diese Strecke steht deshalb das
// Formular als Application-Fenster ein. Beim Einhaengen verwirft der Frame
// seine Fenster wieder (TCustomFrame.SetParent), der Aufrufer legt sie mit
// HandleNeeded unter dem Formular neu an - dieselbe Folge wie beim Andocken
// in der IDE.
var
  SavedAppWindow : HWND;
begin
  SavedAppWindow := Application.Handle;
  Application.Handle := AForm.Handle;
  try
    Result := TFindingsPropertiesFrame.Create(AForm);
    Result.Parent := AForm;
  finally
    Application.Handle := SavedAppWindow;
  end;
  Result.Align := alClient;
end;

procedure TTestPanelToolbarLayout.Setup;
begin
  FForm   := NewHiddenForm;
  FFrame  := NewPanelIn(FForm);
  FCombo  := FindChild(FFrame, TComboBox) as TComboBox;
  FFilter := FindChild(FFrame, TEdit) as TEdit;
  Assert.IsNotNull(FCombo, 'das Panel hat eine Schweregrad-Combo');
  Assert.IsNotNull(FFilter, 'das Panel hat ein Filterfeld');
  CreateWindows;
end;

procedure TTestPanelToolbarLayout.TearDown;
begin
  FreeAndNil(FForm);   // besitzt den Frame
end;

procedure TTestPanelToolbarLayout.CreateWindows;
// Wie beim ersten Anzeigen: erst mit dem Fenster bekommt die Combo ihre
// echte Hoehe. HandleNeeded erzeugt auch alle Eltern-Fenster.
begin
  FCombo.HandleNeeded;
  FFilter.HandleNeeded;
  Assert.IsTrue(FCombo.HandleAllocated and FFilter.HandleAllocated,
    'Combo und Filterfeld brauchen ein Fensterhandle');
end;

procedure TTestPanelToolbarLayout.AssertSameBox(const AContext: string);
var
  ComboBox, FilterBox : TRect;
begin
  ComboBox  := WindowBox(FCombo);
  FilterBox := WindowBox(FFilter);
  Assert.IsTrue(ComboBox.Width > 0, AContext + ': die Combo hat eine Breite');
  Assert.IsTrue(ComboBox.Height > 0, AContext + ': die Combo hat eine Hoehe');
  Assert.AreEqual<Integer>(ComboBox.Width, FilterBox.Width,
    AContext + ': Breite');
  Assert.AreEqual<Integer>(ComboBox.Height, FilterBox.Height,
    AContext + ': Hoehe');
  Assert.AreEqual<Integer>(ComboBox.Top, FilterBox.Top,
    AContext + ': Oberkante');
end;

procedure TTestPanelToolbarLayout.Filter_SitsInToolbarRow_RightOfCombo;
begin
  Assert.AreSame(FCombo.Parent, FFilter.Parent,
    'Filterfeld und Combo stehen in DERSELBEN Zeile (gleiches Eltern-Panel)');
  Assert.IsTrue(FFilter.Left >= FCombo.Left + FCombo.Width,
    'das Filterfeld steht rechts neben der Combo, ohne Ueberlappung');
end;

procedure TTestPanelToolbarLayout.SameBox_RightAfterWindowCreation;
begin
  // Kein Resize dazwischen: schon das Erzeugen des Combo-Fensters (Windows
  // setzt dabei ihre echte Hoehe) muss das Filterfeld nachziehen.
  AssertSameBox('direkt nach der Fenster-Erzeugung');
end;

procedure TTestPanelToolbarLayout.SameBox_AtEveryPanelWidth;
const
  // Mindestbreite des Frames (360), gerade und ungerade Reste, breit.
  WIDTHS : array[0..5] of Integer = (360, 421, 480, 555, 777, 1200);
var
  W : Integer;
begin
  for W in WIDTHS do
  begin
    FForm.ClientWidth := W;
    AssertSameBox(Format('Panelbreite %d', [W]));
  end;
end;

procedure TTestPanelToolbarLayout.FieldsGrowWithThePanel;
const
  GROW = 200;   // gerade: die Haelfte davon ist exakt, ohne Restpixel
var
  Narrow      : Integer;
  NarrowField : Integer;
begin
  // Sicher ueber der Mindestbreite des Frames (die ist DPI-skaliert) -
  // darunter klemmt der Frame und waechst nicht mit dem Formular.
  Narrow := FFrame.Constraints.MinWidth + 40;
  FForm.ClientWidth := Narrow;
  Assert.AreEqual<Integer>(Narrow, FFrame.Width,
    'Vorbedingung: der Frame folgt der Formularbreite');
  NarrowField := FCombo.Width;
  FForm.ClientWidth := Narrow + GROW;
  Assert.AreEqual<Integer>(NarrowField + GROW div 2, FCombo.Width,
    'jedes der beiden Felder bekommt die Haelfte der zusaetzlichen Breite');
  AssertSameBox('nach dem Verbreitern');
  FForm.ClientWidth := Narrow;
  Assert.AreEqual<Integer>(NarrowField, FCombo.Width,
    'und gibt sie beim Verkleinern wieder ab');
  AssertSameBox('nach dem Verkleinern');
end;

procedure TTestPanelToolbarLayout.FieldsFillTheRowRightOfTheButtons;
var
  Bar    : TWinControl;
  RowEnd : Integer;
begin
  FForm.ClientWidth := 600;
  Bar := FCombo.Parent;
  Assert.IsTrue(ButtonsEnd(Bar) > 0, 'die Toolbar hat Buttons');
  Assert.IsTrue(FCombo.Left >= ButtonsEnd(Bar),
    Format('die Combo beginnt hinter den Buttons (%d >= %d)',
      [FCombo.Left, ButtonsEnd(Bar)]));
  // Hoechstens das eine ungerade Restpixel bleibt rechts frei.
  RowEnd := FFilter.Left + FFilter.Width;
  Assert.IsTrue((RowEnd = Bar.ClientWidth) or (RowEnd = Bar.ClientWidth - 1),
    Format('das Filterfeld endet am rechten Rand der Toolbar (%d von %d)',
      [RowEnd, Bar.ClientWidth]));
end;

procedure TTestPanelToolbarLayout.SameBox_AfterDpiChange;
var
  HeightBefore : Integer;
begin
  FForm.ClientWidth := 600;
  HeightBefore := FCombo.Height;
  // Monitorwechsel auf 150 %: VCL skaliert Bounds und Schriften aller
  // Controls, die Combo bekommt dabei von Windows eine neue Hoehe.
  FForm.ScaleForPPI(MulDiv(FForm.CurrentPPI, 3, 2));
  CreateWindows;
  AssertSameBox('nach dem DPI-Wechsel auf 150 %');
  Assert.IsTrue(FCombo.Height > HeightBefore,
    Format('die Combo ist mit der Schrift gewachsen (%d -> %d)',
      [HeightBefore, FCombo.Height]));
end;

procedure TTestPanelToolbarLayout.SameBox_AfterWindowRecreate;
begin
  FForm.ClientWidth := 600;
  // Andocken/Abdocken in der IDE erzeugt die Fenster des Frames neu.
  FFrame.Perform(CM_RECREATEWND, 0, 0);
  CreateWindows;
  AssertSameBox('nach der Fenster-Neuerzeugung');
end;

procedure TTestPanelToolbarLayout.SameBox_AfterThemeRefresh;
begin
  FForm.ClientWidth := 600;
  FFrame.RefreshFromTheme;
  AssertSameBox('nach dem Theme-Wechsel');
end;

procedure TTestPanelToolbarLayout.TabOrder_ButtonsThenComboThenFilter;
var
  Bar : TWinControl;
  i   : Integer;
begin
  Bar := FCombo.Parent;
  for i := 0 to Bar.ControlCount - 1 do
  begin
    if Bar.Controls[i] is TButton then
    begin
      Assert.IsTrue(TButton(Bar.Controls[i]).TabOrder < FCombo.TabOrder,
        'die Buttons kommen vor der Combo');
    end;
  end;
  Assert.IsTrue(FCombo.TabOrder < FFilter.TabOrder,
    'Tab geht von der Combo ins Filterfeld');
end;

{ TTestPanelNavTiming }

procedure TTestPanelNavTiming.Click_ShortDelay_Forced;
var
  T : TNavTiming;
begin
  T := NavTimingFor(ntClick);
  Assert.AreEqual<Integer>(NAV_DELAY_CLICK_MS, T.DelayMs);
  Assert.AreEqual<Integer>(50, T.DelayMs, 'der Einfachklick bleibt bei 50 ms');
  Assert.IsTrue(T.Force, 'ein Klick springt auch auf die schon angesprungene Zeile');
end;

procedure TTestPanelNavTiming.Key_ItsOwnDelay_NotForced;
var
  T : TNavTiming;
begin
  T := NavTimingFor(ntKey);
  Assert.AreEqual<Integer>(NAV_DELAY_KEY_MS, T.DelayMs);
  Assert.AreEqual<Integer>(80, T.DelayMs, 'die Pfeiltasten bleiben bei 80 ms');
  Assert.IsFalse(T.Force, 'eine Taste, die nichts bewegt, loest keinen Sprung aus');
end;

procedure TTestPanelNavTiming.Wheel_LongDelay_NotForced;
var
  T : TNavTiming;
begin
  T := NavTimingFor(ntWheel);
  Assert.AreEqual<Integer>(NAV_DELAY_WHEEL_MS, T.DelayMs);
  Assert.AreEqual<Integer>(350, T.DelayMs, 'das Rad wartet 350 ms');
  Assert.IsFalse(T.Force, 'das Rad am Listenende loest keinen Sprung aus');
end;

procedure TTestPanelNavTiming.Wheel_WaitsClearlyLongerThanClickAndKey;
begin
  // "Deutlich laenger": mehr als das Dreifache der laengsten anderen Frist -
  // zwischen zwei Rasten oder Fingerzuegen liegen leicht 100-200 ms.
  Assert.IsTrue(NavTimingFor(ntWheel).DelayMs > 3 * NavTimingFor(ntKey).DelayMs);
  Assert.IsTrue(NavTimingFor(ntWheel).DelayMs > 3 * NavTimingFor(ntClick).DelayMs);
end;

procedure TTestPanelNavTiming.OnlyTheClickIsForced;
var
  Trigger : TNavTrigger;
begin
  // Force heisst: springen, auch wenn die Zeile dieselbe ist. Das darf nur
  // der Mausklick - sonst spraenge das Rad am Listenende und jede Taste, die
  // nichts bewegt.
  for Trigger := Low(TNavTrigger) to High(TNavTrigger) do
  begin
    Assert.AreEqual<Boolean>(Trigger = ntClick, NavTimingFor(Trigger).Force,
      'Ausloeser ' + IntToStr(Ord(Trigger)));
  end;
end;

{ TTestPanelWheelNav }

type
  // DoMouseWheel und Click sind protected.
  TGridCrack = class(TStringGrid);

const
  WHEEL_ROWS = 6;
  // noinspection HardcodedPath
  WHEEL_FILE = 'C:\t\uWheel.pas';   // Testdaten, nie geoeffnet
  // Ein Timer feuert nie zu frueh - GetTickCount und WM_TIMER laufen aber
  // auf einem Raster von 10-16 ms: so viel darf der gemessene Abstand unter
  // der Frist liegen. Die alte Klick-Frist (50 ms) bleibt weit darunter.
  TICK_TOLERANCE_MS = 50;
  // Obergrenze fuer das Warten auf einen Sprung - reichlich, damit eine
  // langsame Maschine den Test nicht kippt; gewartet wird nur bis zum Sprung.
  JUMP_TIMEOUT_MS   = 5000;

function NewWheelFindings: TObjectList<TLeakFinding>;
// WHEEL_ROWS Funde in den Zeilen 10, 20, ... - der Aufrufer reicht die Liste
// an SetFindings weiter, das Funde UND Liste uebernimmt.
var
  i : Integer;
begin
  Result := TObjectList<TLeakFinding>.Create(True);
  try
    for i := 1 to WHEEL_ROWS do
    begin
      Result.Add(TLeakFinding.New(WHEEL_FILE, 'Run', i * 10,
        'Fund ' + IntToStr(i), fkConcatToFormat));
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure TTestPanelWheelNav.Setup;
begin
  FHandlerError := '';
  FHooked       := False;
  FForm  := NewHiddenForm;
  FFrame := NewPanelIn(FForm);
  FFrame.SetFindings(WHEEL_FILE, NewWheelFindings);
  FGrid := FindChild(FFrame, TStringGrid) as TStringGrid;
  Assert.IsNotNull(FGrid, 'das Panel hat ein Grid');
  FGrid.HandleNeeded;
  Assert.AreEqual<Integer>(WHEEL_ROWS + 1, FGrid.RowCount, 'Kopfzeile und Funde');
  FGrid.Row := 1;
  FFrame.OnFindingClick := FrameJump;
  // Ab hier laufen Nachrichten: Exceptions aus Handlern festhalten statt
  // sie als Meldungsbox zu zeigen (erst jetzt - nach den Asserts oben, damit
  // der Haken nie ohne TearDown stehen bleibt).
  FSavedOnException := Application.OnException;
  Application.OnException := AppException;
  FHooked := True;
  // Was der Aufbau an Navigation angestossen hat: ablaufen lassen, vergessen.
  PumpFor(NAV_DELAY_CLICK_MS + 150);
  ForgetJumps;
end;

procedure TTestPanelWheelNav.TearDown;
begin
  FreeAndNil(FForm);   // besitzt den Frame samt Timer
  if FHooked then
  begin
    Application.OnException := FSavedOnException;
  end;
  FHooked := False;
end;

procedure TTestPanelWheelNav.AppException(Sender: TObject; E: Exception);
begin
  if FHandlerError = '' then
  begin
    FHandlerError := E.ClassName + ': ' + E.Message;
  end;
end;

procedure TTestPanelWheelNav.AssertNothingRaisedInHandlers;
begin
  Assert.AreEqual('', FHandlerError,
    'keine Exception in einem Nachrichten-Handler des Panels');
end;

procedure TTestPanelWheelNav.FrameJump(Sender: TObject; Finding: TLeakFinding;
  Mode: TFindingNavMode);
var
  Since : Cardinal;
begin
  Inc(FJumps);
  FLastLine := Finding.LineNumber;
  FLastMode := Mode;
  if not FHasNotch then Exit;
  Since := GetTickCount - FNotchTick;
  if Since < FMinSinceNotch then
  begin
    FMinSinceNotch := Since;
  end;
end;

procedure TTestPanelWheelNav.Notch;
// Eine Rad-Raste nach unten, wie die VCL sie nach WM_MOUSEWHEEL verarbeitet:
// OnMouseWheel, dann die Auswahlbewegung samt dem Click daraus. Der Tick
// wird VOR dem Aufruf genommen - der gemessene Abstand ist nie zu klein.
begin
  FHasNotch  := True;
  FNotchTick := GetTickCount;
  TGridCrack(FGrid).DoMouseWheel([], -WHEEL_DELTA, Point(0, 0));
end;

procedure TTestPanelWheelNav.ClickRow;
// Ein Mausklick auf die aktuelle Zeile, soweit er das Panel betrifft: ein
// OnClick ausserhalb jeder Rad-Bewegung.
begin
  TGridCrack(FGrid).Click;
end;

procedure TTestPanelWheelNav.PumpFor(AMilliseconds: Cardinal);
var
  Start : Cardinal;
begin
  Start := GetTickCount;
  repeat
    Application.ProcessMessages;
    Sleep(5);
  until GetTickCount - Start >= AMilliseconds;
  Application.ProcessMessages;
end;

function TTestPanelWheelNav.PumpUntilJumps(ACount: Integer): Boolean;
var
  Start : Cardinal;
begin
  Start := GetTickCount;
  while (FJumps < ACount) and (GetTickCount - Start < JUMP_TIMEOUT_MS) do
  begin
    Application.ProcessMessages;
    Sleep(5);
  end;
  Result := FJumps >= ACount;
end;

function TTestPanelWheelNav.PumpUntilLine(const ALine: string): Boolean;
var
  Start : Cardinal;
begin
  Start := GetTickCount;
  while (FLastLine <> ALine) and (GetTickCount - Start < JUMP_TIMEOUT_MS) do
  begin
    Application.ProcessMessages;
    Sleep(5);
  end;
  Result := FLastLine = ALine;
end;

procedure TTestPanelWheelNav.ForgetJumps;
begin
  FJumps         := 0;
  FLastLine      := '';
  FLastMode      := fnmActivate;
  FHasNotch      := False;
  FMinSinceNotch := High(Cardinal);
end;

procedure TTestPanelWheelNav.AssertNoJumpBeforeTheWheelRested;
// Jeder Sprung kam erst, nachdem das Rad NAV_DELAY_WHEEL_MS geruht hatte -
// gemessen am Rad-Ereignis davor. Unabhaengig von der Last: ein Stocken der
// Maschine verlaengert die Abstaende nur.
begin
  Assert.IsTrue(FMinSinceNotch <> High(Cardinal), 'es gab einen Sprung');
  Assert.IsTrue(FMinSinceNotch + TICK_TOLERANCE_MS >= NAV_DELAY_WHEEL_MS,
    Format('Sprung schon %d ms nach dem Rad - erlaubt erst nach %d ms',
      [FMinSinceNotch, NAV_DELAY_WHEEL_MS]));
end;

procedure TTestPanelWheelNav.Wheel_JumpsOnlyAfterTheWheelRests;
begin
  Notch;   // Zeile 1 -> 2
  Assert.AreEqual<Integer>(2, FGrid.Row, 'das Rad bewegt die Auswahl sofort');
  Assert.AreEqual<Integer>(0, FJumps, 'der Editor springt nicht sofort');
  Assert.IsTrue(PumpUntilJumps(1), 'nach der Ruhefrist folgt der Editor');
  AssertNoJumpBeforeTheWheelRested;
  Assert.AreEqual('20', FLastLine, 'zur Zeile, auf der das Rad stehen blieb');
  Assert.IsTrue(FLastMode = fnmPreview, 'als Vorschau');
  PumpFor(NAV_DELAY_CLICK_MS + 100);
  Assert.AreEqual<Integer>(1, FJumps, 'genau ein Sprung');
  AssertNothingRaisedInHandlers;
end;

procedure TTestPanelWheelNav.Wheel_ManyNotches_OneJump_ToTheRestRow;
var
  i : Integer;
begin
  // Drei Rasten, ohne dass dazwischen eine Nachricht laeuft: 1 -> 4.
  for i := 1 to 3 do
  begin
    Notch;
  end;
  Assert.AreEqual<Integer>(4, FGrid.Row);
  Assert.AreEqual<Integer>(0, FJumps, 'waehrend des Scrollens springt nichts');
  Assert.IsTrue(PumpUntilJumps(1), 'nach der Ruhefrist folgt der Editor');
  AssertNoJumpBeforeTheWheelRested;
  Assert.AreEqual('40', FLastLine, 'zur Ruhe-Zeile, nicht zu einer dazwischen');
  PumpFor(NAV_DELAY_CLICK_MS + 100);
  Assert.AreEqual<Integer>(1, FJumps, 'drei Rasten, ein Sprung');
  AssertNothingRaisedInHandlers;
end;

procedure TTestPanelWheelNav.Wheel_NotchesWithPauses_NoJumpInBetween;
// Pausen laenger als die Klick-Frist, kuerzer als die Rad-Frist - der
// Zwischenhalt beim Scrollen. Bis 2026-11-13 sprang der Editor in jeder.
const
  PAUSE_MS = 120;
var
  i : Integer;
begin
  for i := 1 to 3 do
  begin
    Notch;
    PumpFor(PAUSE_MS);
  end;
  Assert.IsTrue(PumpUntilLine('40'), 'am Ende steht der Editor auf der Ruhe-Zeile');
  AssertNoJumpBeforeTheWheelRested;
  AssertNothingRaisedInHandlers;
end;

procedure TTestPanelWheelNav.Wheel_AtListEnd_NoJump_NextClickStillForced;
begin
  FGrid.Row := WHEEL_ROWS;   // letzte Zeile; die Auswahlbewegung feuert Click
  Assert.IsTrue(PumpUntilJumps(1), 'Aufbau: der Editor steht auf der letzten Zeile');
  ForgetJumps;

  Notch;   // am Listenende bewegt das Rad nichts - und die VCL feuert kein Click
  Assert.AreEqual<Integer>(WHEEL_ROWS, FGrid.Row);
  PumpFor(NAV_DELAY_WHEEL_MS + 250);
  Assert.AreEqual<Integer>(0, FJumps, 'keine Bewegung, kein Sprung');

  // Nichts bleibt haengen: der naechste echte Klick auf dieselbe Zeile ist
  // wieder ein erzwungener Klick.
  ClickRow;
  Assert.IsTrue(PumpUntilJumps(1), 'ein Klick nach dem Rad springt');
  Assert.AreEqual('60', FLastLine);
  AssertNothingRaisedInHandlers;
end;

procedure TTestPanelWheelNav.Click_StillJumps_AlsoOnTheSameRow;
begin
  ClickRow;
  Assert.IsTrue(PumpUntilJumps(1), 'ein Klick springt');
  Assert.AreEqual('10', FLastLine);
  Assert.IsTrue(FLastMode = fnmPreview, 'als Vorschau');
  ClickRow;
  Assert.IsTrue(PumpUntilJumps(2), 'der Klick auf dieselbe Zeile springt erneut');
  AssertNothingRaisedInHandlers;
end;

procedure TTestPanelWheelNav.PreviewJump_WhileTheFormIsHidden_RaisesNothing;
// Nach einem Vorschau-Sprung holt der Frame den Fokus ins Grid zurueck. Das
// Formular dieses Tests ist nie sichtbar - wie ein Panel, das in der Frist
// nach dem letzten Rad-Ereignis verschwindet. TWinControl.CanFocus sagt
// dann trotzdem Ja, und SetFocus warf "Deaktiviertes oder unsichtbares
// Fenster kann den Fokus nicht erhalten" - aus dem Timer heraus, also als
// Meldungsbox der Anwendung (so gefunden: der Testlauf blieb an ihr haengen).
begin
  Assert.IsFalse(FForm.Visible, 'Vorbedingung: das Formular ist unsichtbar');
  Notch;
  Assert.IsTrue(PumpUntilJumps(1), 'der Sprung selbst findet statt');
  PumpFor(NAV_DELAY_CLICK_MS);
  AssertNothingRaisedInHandlers;
end;

{ TTestFuzzyMatch }

procedure TTestFuzzyMatch.Subsequence_Matches;
var
  Sc : Integer;
begin
  Sc := 0;
  Assert.IsTrue(FuzzyMatch('sqlinj', 'SCA003  SQLInjection', Sc),
    'Zeichen in Reihenfolge, nicht zusammenhaengend - muss treffen');
end;

procedure TTestFuzzyMatch.MissingChar_NoMatch;
var
  Sc : Integer;
begin
  Sc := 0;
  Assert.IsFalse(FuzzyMatch('sqlxyz', 'SCA003  SQLInjection', Sc));
end;

procedure TTestFuzzyMatch.WrongOrder_NoMatch;
var
  Sc : Integer;
begin
  Sc := 0;
  // 'jni' kommt in 'SQLInjection' nur in anderer Reihenfolge vor.
  Assert.IsFalse(FuzzyMatch('jnq', 'SCA003  SQLInjection', Sc));
end;

procedure TTestFuzzyMatch.EmptyPattern_MatchesEverything;
var
  Sc : Integer;
begin
  Sc := -1;
  Assert.IsTrue(FuzzyMatch('', 'irgendwas', Sc));
  Assert.AreEqual<Integer>(0, Sc, 'leeres Muster hat keinen Score');
end;

procedure TTestFuzzyMatch.WordStart_ScoresHigherThanMiddle;
var
  AtStart, InMiddle : Integer;
begin
  AtStart  := 0;
  InMiddle := 0;
  Assert.IsTrue(FuzzyMatch('sql', 'SQLInjection', AtStart));
  Assert.IsTrue(FuzzyMatch('sql', 'MssqlHelper', InMiddle));
  Assert.IsTrue(AtStart > InMiddle,
    Format('Wortanfang muss besser bewertet sein (%d) als Wortmitte (%d)',
           [AtStart, InMiddle]));
end;

procedure TTestFuzzyMatch.Consecutive_ScoresHigherThanScattered;
var
  Tight, Loose : Integer;
begin
  Tight := 0;
  Loose := 0;
  Assert.IsTrue(FuzzyMatch('abc', 'abcdef', Tight));
  Assert.IsTrue(FuzzyMatch('abc', 'axxbxxc', Loose));
  Assert.IsTrue(Tight > Loose,
    Format('zusammenhaengend (%d) muss besser sein als verstreut (%d)',
           [Tight, Loose]));
end;

{ TTestFuzzyComboEvents }

procedure TTestFuzzyComboEvents.Setup;
var
  i : Integer;
begin
  FChangeCount := 0;
  FSelectCount := 0;

  FForm := TForm.CreateNew(nil);
  FCombo := TComboBox.Create(FForm);
  FCombo.Parent := FForm;
  FCombo.Style  := csDropDownList;         // Ausgangszustand beider Hosts

  // Liste wie in den Hosts: 'All' + Trenner + Regel-Eintraege mit Tag.
  FCombo.Items.AddObject('All', TObject(0));
  FCombo.Items.AddObject('--- Errors (A-Z) ---', TObject(SEPARATOR_TAG));
  for i := 1 to 20 do
    FCombo.Items.AddObject(Format('SCA%.3d  Rule%d', [i, i]), TObject(100 + i));
  FCombo.ItemIndex := 0;

  FCombo.OnChange := HostChange;
  FCombo.OnSelect := HostSelect;

  FCombo.HandleNeeded;
  Assert.IsTrue(FCombo.HandleAllocated, 'Combo braucht ein Fensterhandle');

  FSearch := TFuzzyComboSearch.Create(FForm);
  FSearch.Attach(FCombo);
end;

procedure TTestFuzzyComboEvents.TearDown;
begin
  FreeAndNil(FForm);   // besitzt Combo und Helfer
end;

procedure TTestFuzzyComboEvents.HostChange(Sender: TObject);
begin
  Inc(FChangeCount);
end;

procedure TTestFuzzyComboEvents.HostSelect(Sender: TObject);
begin
  Inc(FSelectCount);
end;

procedure TTestFuzzyComboEvents.SendNotify(ANotifyCode: Word);
// Schickt dieselbe Benachrichtigung, die Windows dem Elternfenster
// schickt: CN_COMMAND mit dem Code im High-Word von WParam
// (siehe Vcl.StdCtrls TCustomCombo.CNCommand).
begin
  FCombo.Perform(CN_COMMAND, MakeWParam(0, ANotifyCode), FCombo.Handle);
end;

procedure TTestFuzzyComboEvents.SelChange_DoesNotNotifyHost;
// DER KERN-TEST. CBN_SELCHANGE feuert auch beim Blaettern mit den
// Pfeiltasten. Wuerde dort der Host benachrichtigt, kostete jede
// Pfeiltaste einen Filterlauf ueber alle Befunde.
var
  i : Integer;
begin
  for i := 1 to 5 do
  begin
    FCombo.ItemIndex := 2 + i;
    SendNotify(CBN_SELCHANGE);
  end;
  Assert.AreEqual<Integer>(0, FChangeCount,
    'Blaettern darf den Host NICHT benachrichtigen');
  Assert.AreEqual<Integer>(0, FSelectCount,
    'Blaettern darf den Host NICHT benachrichtigen');
end;

procedure TTestFuzzyComboEvents.SelChange_DoesNotRebuildList;
// Beim Blaettern darf die Liste nicht neu aufgebaut werden - das waren
// rund 200 Fenster-Nachrichten je Tastendruck.
var
  Before, i : Integer;
begin
  Before := FCombo.Items.Count;
  for i := 1 to 5 do
  begin
    FCombo.ItemIndex := 2 + i;
    SendNotify(CBN_SELCHANGE);
  end;
  Assert.AreEqual<Integer>(Before, FCombo.Items.Count,
    'Die Liste darf beim Blaettern unveraendert bleiben');
end;

procedure TTestFuzzyComboEvents.CloseUp_NotifiesHostOnce;
begin
  FCombo.ItemIndex := 5;
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(1, FChangeCount,
    'Zuklappen mit geaenderter Auswahl meldet GENAU einmal');
  Assert.AreEqual<Integer>(1, FSelectCount);
end;

procedure TTestFuzzyComboEvents.CloseUp_WithoutChange_DoesNotNotify;
// Zuklappen ohne Auswahl-Aenderung (Escape, Klick daneben) darf keinen
// Filterlauf ausloesen - dafuer sorgt das Tag-Gate.
begin
  FCombo.ItemIndex := 5;
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(1, FChangeCount);

  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(1, FChangeCount,
    'Zweites Zuklappen ohne Aenderung darf NICHT erneut melden');
end;

procedure TTestFuzzyComboEvents.CloseUp_KeepsTagOfSelectedEntry;
// C1: die Hosts lesen ihre Auswahl ueber Items.Objects[ItemIndex]. Nach
// dem Zuruecklegen der vollen Liste muss dort derselbe Tag stehen.
var
  Expected : NativeInt;
begin
  FCombo.ItemIndex := 7;
  Expected := NativeInt(FCombo.Items.Objects[7]);
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.IsTrue(FCombo.ItemIndex >= 0, 'Auswahl muss erhalten bleiben');
  Assert.AreEqual<NativeInt>(Expected,
    NativeInt(FCombo.Items.Objects[FCombo.ItemIndex]),
    'Tag der Auswahl muss den Neuaufbau der Liste ueberleben');
end;

procedure TTestFuzzyComboEvents.NoHits_ListNeverEmpty;
// REGRESSION: eine Eingabe ohne jeden Treffer hinterliess eine LEERE
// Liste. Fachlich ist das nicht von "kaputt" zu unterscheiden, technisch
// wirft TCustomComboBoxStrings.GetObject bei Count = 0
// "Listenindex ausserhalb des gueltigen Bereichs (0)" - und alle
// Zugriffe, hier wie in beiden Hosts, pruefen nur ItemIndex >= 0.
begin
  FCombo.Text := NO_MATCH_QUERY;
  FCombo.Perform(CN_COMMAND, MakeWParam(0, CBN_EDITCHANGE), FCombo.Handle);
  // Entprellung ueberspringen: direkt filtern lassen.
  FSearch.FilterNow;
  Assert.IsTrue(FCombo.Items.Count > 0,
    'Ohne Treffer muss trotzdem eine Zeile stehen - eine leere ComboBox '
    + 'ist ein Minenfeld fuer Items.Objects[]');
end;

procedure TTestFuzzyComboEvents.NoHits_CommitDoesNotRaise;
// Nach einer trefferlosen Eingabe darf ein Commit (Zuklappen, Enter,
// Fokusverlust) keine Ausnahme werfen.
begin
  FCombo.Text := NO_MATCH_QUERY;
  FCombo.Perform(CN_COMMAND, MakeWParam(0, CBN_EDITCHANGE), FCombo.Handle);
  FSearch.FilterNow;
  SendNotify(CBN_CLOSEUP);
  Assert.Pass('Commit ohne Treffer laeuft ohne Ausnahme durch');
end;

procedure TTestFuzzyComboEvents.Resync_ReselectingPreviousEntry_NotifiesAgain;
// REGRESSION (2026-08-12): RebuildFilterCombos setzt die Combo nach dem
// Scan auf 'All' zurueck und ruft Resync. Waehlt der Nutzer danach seinen
// vorigen Filter ERNEUT, verglich das Tag-Gate in CommitSelection noch
// gegen die Auswahl von VOR dem Umbau und schwieg - die Combo zeigte den
// Filter an, der Host erfuhr nichts, das Grid blieb ungefiltert.
begin
  // Nutzer waehlt Eintrag 5 - Host wird gemeldet.
  FCombo.ItemIndex := 5;
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(1, FChangeCount, 'Vorbedingung: erste Auswahl meldet');

  // Host baut um wie RebuildFilterCombos: Reset auf 'All' + Resync.
  FCombo.ItemIndex := 0;
  FSearch.Resync;

  // Dieselbe Auswahl wie vor dem Umbau - muss ERNEUT gemeldet werden.
  FCombo.ItemIndex := 5;
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(2, FChangeCount,
    'Nach Resync ist die alte Auswahl ein NEUER Wechsel und muss melden');
end;

procedure TTestFuzzyComboEvents.NoteHostSelection_AlignsCommitGateWithDisplay;
// REGRESSION (Kachel-Pfad, Review 2026-08-12): Kachel-Klicks setzen
// ItemIndex programmatisch und rufen die Host-Handler direkt - der
// Helfer sieht davon nichts. Ohne NoteHostSelection mass das Tag-Gate
// weiter gegen den alten Commit-Stand: Zuklappen auf der vom Host
// gesetzten Auswahl meldete faelschlich (oder die Wieder-Auswahl des
// alten Eintrags schwieg). NoteHostSelection zieht das Gate auf die
// Anzeige nach.
begin
  // Host setzt die Auswahl programmatisch um (wie ein Kachel-Klick).
  FCombo.ItemIndex := 5;
  FSearch.NoteHostSelection;

  // Zuklappen auf genau dieser Auswahl ist KEINE Aenderung.
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(0, FChangeCount,
    'Zuklappen auf der vom Host gesetzten Auswahl meldet nicht');

  // Ein ANDERER Eintrag ist eine echte Aenderung und muss melden.
  FCombo.ItemIndex := 7;
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(1, FChangeCount,
    'Wechsel auf einen anderen Eintrag meldet genau einmal');
end;

procedure TTestFuzzyComboEvents.Resync_TakesCurrentSelectionAsCommitted;
// Gegenprobe zum Regressionstest: Resync uebernimmt die AKTUELLE Anzeige
// als Commit-Stand. Ein Zuklappen auf dem Eintrag, den die Combo nach dem
// Umbau ohnehin zeigt, ist keine Aenderung und darf nicht melden.
begin
  FCombo.ItemIndex := 5;
  FSearch.Resync;

  SendNotify(CBN_SELCHANGE);   // Blaettern landet wieder auf Eintrag 5
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(0, FChangeCount,
    'Zuklappen auf der nach dem Umbau angezeigten Auswahl meldet nicht');
end;

procedure TTestFuzzyComboEvents.MouseOrder_EditEcho_DoesNotShrinkList;
// Exakte Maus-Reihenfolge: CLOSEUP -> SELCHANGE -> EN_CHANGE-Echo.
// FilterNow ersetzt den Timerablauf. Ohne den Echo-Waechter in
// ComboChange reduziert die Fuzzy-Suche die Liste auf den
// Anzeigetext der Auswahl - dieser Test ist am Bestand ROT.
var
  Voll : Integer;
begin
  Voll := FCombo.Items.Count;
  FCombo.ItemIndex := 5;
  SendNotify(CBN_CLOSEUP);
  SendNotify(CBN_SELCHANGE);
  FCombo.Text := FCombo.Items[5];   // Text-Update der Auswahl
  SendNotify(CBN_EDITCHANGE);       // dessen EN_CHANGE-Echo
  FSearch.FilterNow;                // Timerablauf
  Assert.AreEqual<Integer>(Voll, FCombo.Items.Count,
    'das Auswahl-Echo darf die Liste nicht reduzieren');
end;

procedure TTestFuzzyComboEvents.MouseOrder_SecondSelection_NotifiesAgain;
begin
  FCombo.ItemIndex := 5;
  SendNotify(CBN_CLOSEUP);
  SendNotify(CBN_SELCHANGE);
  FCombo.Text := FCombo.Items[5];
  SendNotify(CBN_EDITCHANGE);
  FSearch.FilterNow;
  Assert.AreEqual<Integer>(1, FChangeCount, 'erste Auswahl meldet');
  // Zweite Auswahl (wieder Maus-Reihenfolge) MUSS erneut melden -
  // im Bestand war die Liste hier bereits eingefroren.
  FCombo.ItemIndex := 7;
  SendNotify(CBN_CLOSEUP);
  SendNotify(CBN_SELCHANGE);
  Assert.AreEqual<Integer>(2, FChangeCount,
    'zweite Auswahl muss das Grid wieder erreichen');
end;

procedure TTestFuzzyComboEvents.TypedFullTextOfOtherEntry_StillFilters;
// Der Echo-Waechter ist ENG: getippter Volltext eines ANDEREN als
// des selektierten Eintrags filtert weiterhin (TP-Gegenprobe).
var
  Voll : Integer;
begin
  Voll := FCombo.Items.Count;
  FCombo.ItemIndex := 0;             // 'All' selektiert
  FCombo.Text := FCombo.Items[5];    // Volltext eines anderen
  SendNotify(CBN_EDITCHANGE);
  FSearch.FilterNow;
  Assert.IsTrue(FCombo.Items.Count < Voll,
    'echtes Tippen reduziert weiterhin (Liste voll = Waechter zu breit)');
end;

procedure TTestFuzzyComboEvents.Enter_TypedUnambiguous_CommitsSingleHit;
// 'Rule20' trifft in der Fixture GENAU einen Eintrag (von Hand geprueft:
// 'Rule2' hat keine 0, 'Rule12' keine 2-0-Folge). Enter muss dieses
// eine Ziel committen - am Bestand blieb ItemIndex auf 'All' stehen
// (Tippen selektiert nicht) und das Tag-Gate schwieg: dieser Test ist
// am Bestand ROT.
var
  Key : Word;
begin
  FCombo.Text := 'Rule20';
  SendNotify(CBN_EDITCHANGE);
  Key := VK_RETURN;
  FCombo.OnKeyUp(FCombo, Key, []);   // Attach hat ComboKeyUp verdrahtet
  Assert.AreEqual<Integer>(1, FChangeCount,
    'Enter auf eindeutigem Tipp-Treffer muss genau einmal melden');
  Assert.IsTrue(FCombo.ItemIndex >= 0, 'das Ziel muss selektiert sein');
  Assert.AreEqual<NativeInt>(120,
    NativeInt(FCombo.Items.Objects[FCombo.ItemIndex]),
    'committet wird der eine Fuzzy-Treffer (SCA020  Rule20)');
end;

procedure TTestFuzzyComboEvents.Enter_TypedAmbiguous_DoesNotCommit;
// 'Rule1' trifft Rule1 und Rule10..Rule19 - keine Auto-Auswahl aus
// mehreren Treffern (waere geraten). Enter verwirft wie bisher.
var
  Key  : Word;
  Voll : Integer;
begin
  Voll := FCombo.Items.Count;
  FCombo.Text := 'Rule1';
  SendNotify(CBN_EDITCHANGE);
  Key := VK_RETURN;
  FCombo.OnKeyUp(FCombo, Key, []);
  Assert.AreEqual<Integer>(0, FChangeCount,
    'mehrdeutiges Enter darf nicht raten und nicht melden');
  Assert.AreEqual<Integer>(Voll, FCombo.Items.Count,
    'nach dem verworfenen Enter steht die volle Liste');
end;

procedure TTestFuzzyComboEvents.Enter_OnSelectedEntry_NotifiesOnceDespiteCloseUp;
// Der Kommentar am VK_RETURN-Zweig behauptet seit dem 06.09., das
// Tag-Gate mache den Doppel-Commit (Enter-KeyUp + nachfolgendes
// CBN_CLOSEUP) harmlos - hier ist der Beweis fuer die reale
// Enter-Sequenz (Testluecke aus dem Event-Review).
var
  Key : Word;
begin
  FCombo.ItemIndex := 5;
  SendNotify(CBN_SELCHANGE);
  Key := VK_RETURN;
  FCombo.OnKeyUp(FCombo, Key, []);   // Commit ueber den KeyUp-Zweig
  SendNotify(CBN_CLOSEUP);           // Windows schliesst die Liste danach
  Assert.AreEqual<Integer>(1, FChangeCount,
    'Enter + CloseUp auf derselben Auswahl melden zusammen genau einmal');
end;

procedure TTestFuzzyComboEvents.EscapeCloseUp_AfterTyping_DoesNotCommit;
// Escape schliesst eine offene Liste (CBN_CLOSEUP) BEVOR der
// Escape-KeyUp laeuft. Der CLOSEUP-Commit darf das eindeutige
// Tipp-Ziel deshalb NICHT uebernehmen - sonst wuerde ein Abbruch zur
// Auswahl (Regression der ersten Einzeltreffer-Fassung, vom
// Chargen-Review gefangen: dieser Test ist an ihr ROT).
var
  Voll : Integer;
begin
  Voll := FCombo.Items.Count;
  FCombo.Text := 'Rule20';
  SendNotify(CBN_EDITCHANGE);
  FSearch.FilterNow;                 // Liste = 1 Treffer
  SendNotify(CBN_CLOSEUP);           // Zuklappen durch Escape
  Assert.AreEqual<Integer>(0, FChangeCount,
    'ein Zuklappen ist keine explizite Uebernahme-Geste');
  Assert.AreEqual<Integer>(Voll, FCombo.Items.Count,
    'die volle Liste ist zurueckgelegt');
end;

procedure TTestFuzzyComboEvents.FocusLoss_UnambiguousTyping_Commits;
// Fokusverlust ist wie Enter eine Uebernahme-Geste: ein eindeutiges
// Tipp-Ziel wird committet (Testluecke aus dem Chargen-Review).
begin
  FCombo.Text := 'Rule20';
  SendNotify(CBN_EDITCHANGE);
  FSearch.FilterNow;
  FCombo.OnExit(FCombo);             // Attach hat ComboExit verdrahtet
  Assert.AreEqual<Integer>(1, FChangeCount,
    'Fokusverlust uebernimmt das eindeutige Tipp-Ziel');
  Assert.AreEqual<NativeInt>(120,
    NativeInt(FCombo.Items.Objects[FCombo.ItemIndex]),
    'uebernommen wird der eine Fuzzy-Treffer');
end;

procedure TTestFuzzyComboEvents.ArrowBrowseOpen_ThenMouseClick_CommitsClickedEntry;
// BESTANDSFIX (Chargen-Review 06.09.): Blaettern auf B (Pending),
// dann Maus-Klick auf C - der Maus-Commit laeuft mit cursel=C, das
// Pending traegt noch B. Ohne den Live-Vorrang gewann B und der Klick
// auf C verschwand spurlos; dieser Test ist am Vor-Fix-Stand ROT.
begin
  FCombo.ItemIndex := 5;             // Blaettern -> Pending Tag 104
  SendNotify(CBN_SELCHANGE);
  FCombo.ItemIndex := 7;             // Maus-Klick: cursel steht auf C
  SendNotify(CBN_CLOSEUP);
  SendNotify(CBN_SELCHANGE);         // Nachzuegler der Maus-Reihenfolge
  Assert.AreEqual<Integer>(1, FChangeCount,
    'der Klick committet genau einmal');
  Assert.AreEqual<NativeInt>(106,
    NativeInt(FCombo.Items.Objects[FCombo.ItemIndex]),
    'committet wird der GEKLICKTE Eintrag, nicht das Blaetter-Pending');
end;

procedure TTestFuzzyComboEvents.NoMatchesRow_ClickInStaleWindow_DoesNotCommit;
// Das 160-ms-Fenster nach dem Textloeschen: FIsFiltering ist schon
// False, die Anzeige zeigt noch die reduzierte Liste. Ein Klick auf
// die '(no matches)'-Hinweiszeile (Tag -1) darf dann keinen
// willkuerlichen Schnappschuss-Eintrag committen - das fruehere
// not-FIsFiltering-Gate tat genau das (dieser Test ist daran ROT);
// das Count-Gate (Anzeige == Schnappschuss) haelt dicht.
begin
  FCombo.Text := NO_MATCH_QUERY;
  SendNotify(CBN_EDITCHANGE);
  FSearch.FilterNow;                 // Liste = ['(no matches)']
  FCombo.Text := '';
  SendNotify(CBN_EDITCHANGE);        // FIsFiltering=False, Liste noch reduziert
  FCombo.ItemIndex := 0;             // Klick auf die Hinweiszeile
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(0, FChangeCount,
    'die Hinweiszeile ist kein Sprungbrett in den Schnappschuss');
  // Commit-Gedaechtnis unvergiftet: eine normale Auswahl meldet danach.
  FCombo.ItemIndex := 5;
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(1, FChangeCount,
    'danach meldet eine normale Auswahl genau einmal');
end;

procedure TTestFuzzyComboEvents.SeparatorAtEnd_RestoresPreviousSelection;
// Trenner ohne Folge-Eintrag: kein Sprungziel - die vorige Auswahl
// wird zurueckgelegt, nichts gemeldet (Testluecke aus dem Review).
begin
  FCombo.ItemIndex := 5;
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(1, FChangeCount, 'Vorbedingung: Auswahl steht');

  FCombo.Items.AddObject('--- tail ---', TObject(SEPARATOR_TAG));
  FSearch.Resync;                    // Schnappschuss inkl. End-Trenner

  FCombo.ItemIndex := FCombo.Items.Count - 1;   // Klick auf den End-Trenner
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(1, FChangeCount,
    'ohne Sprungziel wird nichts gemeldet');
  Assert.AreEqual<NativeInt>(104,
    NativeInt(FCombo.Items.Objects[FCombo.ItemIndex]),
    'die vorige Auswahl liegt wieder an');
end;

procedure TTestFuzzyComboEvents.ComboFreedBeforeHelper_DestroyDoesNotTouchIt;
// Teardown-Reihenfolge des VCL: Kind-CONTROLS sterben in
// TWinControl.Destroy VOR den besessenen Komponenten (DestroyComponents).
// Die Combo ist also beim Helfer-Destroy schon weg - ohne
// FreeNotification schrieb die Handler-Restauration in freigegebenen
// Speicher. GRENZE DES BEWEISES: ohne FullDebugMode ist ein stilles
// Use-after-free meist symptomlos; der Test dokumentiert den Vertrag
// und schlaegt unter einem pruefenden Speichermanager an.
var
  LCombo  : TComboBox;
  LSearch : TFuzzyComboSearch;
begin
  LCombo := TComboBox.Create(nil);
  try
    LCombo.Parent := FForm;
    LCombo.Items.AddObject('All', TObject(0));
    LCombo.ItemIndex := 0;
    LSearch := TFuzzyComboSearch.Create(nil);
    try
      LSearch.Attach(LCombo);
      FreeAndNil(LCombo);          // Combo stirbt ZUERST (Teardown-Ordnung)
    finally
      LSearch.Free;                // darf die tote Combo nicht anfassen
    end;
  finally
    LCombo.Free;                   // nil-sicher (FreeAndNil oben)
  end;
  Assert.Pass('Helfer-Destroy nach Combo-Free laeuft ohne Zugriff auf die tote Combo');
end;

procedure TTestFuzzyComboEvents.SeparatorCommit_Keyboard_JumpsToFirstEntryOfSection;
// Tastatur-Reihenfolge (SELCHANGE vor CLOSEUP) auf der Trennzeile:
// der Commit springt zum ERSTEN Eintrag der Sektion darunter und
// meldet GENAU diesen - kein -1 im Commit-Gedaechtnis.
// Fixture: Index 1 = '--- Errors (A-Z) ---', Index 2 = SCA001 (Tag 101).
begin
  FCombo.ItemIndex := 1;
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(1, FChangeCount,
    'Trenner-Klick springt und meldet den Sektions-Anfang genau einmal');
  Assert.IsTrue(FCombo.ItemIndex >= 0, 'Sprungziel muss selektiert sein');
  Assert.AreEqual<NativeInt>(101,
    NativeInt(FCombo.Items.Objects[FCombo.ItemIndex]),
    'Sprungziel ist der erste Eintrag NACH dem Trenner');
  // Dieselbe Sektion erneut anspringen ist keine Aenderung mehr.
  FCombo.ItemIndex := 1;
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);
  Assert.AreEqual<Integer>(1, FChangeCount,
    'zweiter Sprung auf denselben Eintrag meldet nicht erneut');
end;

procedure TTestFuzzyComboEvents.SeparatorClick_MouseOrder_DoesNotSwallowNextSelection;
// MAUS-Reihenfolge (CLOSEUP vor SELCHANGE) auf der Trennzeile. Am
// Bestand hinterliess der Nachzuegler-SELCHANGE ein Pending mit Tag -1
// (der Gleichheits-Verwurf fasst nur FPendingTag = FCommitted): der
// NAECHSTE Klick auf einen echten Eintrag wurde verworfen und die
// Combo sprang auf den ersten Trenner zurueck - dieser Test ist am
// Bestand ROT.
begin
  FCombo.ItemIndex := 1;             // Klick auf die Trennzeile
  SendNotify(CBN_CLOSEUP);           // Maus: Commit laeuft ZUERST
  SendNotify(CBN_SELCHANGE);         // Nachzuegler liest den Ist-Stand
  FCombo.Text := FCombo.Items[FCombo.ItemIndex];
  SendNotify(CBN_EDITCHANGE);        // EN_CHANGE-Echo des Text-Updates
  Assert.AreEqual<Integer>(1, FChangeCount,
    'Trenner-Klick per Maus springt und meldet genau einmal');

  FCombo.ItemIndex := 7;             // naechster Klick: echter Eintrag
  SendNotify(CBN_CLOSEUP);
  SendNotify(CBN_SELCHANGE);
  Assert.AreEqual<Integer>(2, FChangeCount,
    'der Klick nach dem Trenner darf nicht verschluckt werden');
  Assert.AreEqual<NativeInt>(106,
    NativeInt(FCombo.Items.Objects[FCombo.ItemIndex]),
    'die Combo muss die geklickte Auswahl zeigen, nicht die Trennzeile');
end;

procedure TTestFuzzyComboEvents.ArrowBrowse_EditEcho_DoesNotShrinkList;
// Pfeiltasten-Blaettern bei GESCHLOSSENER Liste aktualisiert den
// Edit-Text je Taste und erzeugt dasselbe EN_CHANGE-Echo wie die
// Maus-Auswahl - nur dass hier NIE ein CLOSEUP den Timer stoppt. Der
// Echo-Waechter muss also auch diese Echos schlucken, sonst reduziert
// der Entprell-Timer die Liste still auf den Auswahltext
// (Testluecke aus dem Event-Review 06.09.).
var
  Voll : Integer;
begin
  Voll := FCombo.Items.Count;
  FCombo.ItemIndex := 5;
  SendNotify(CBN_SELCHANGE);
  FCombo.Text := FCombo.Items[5];
  SendNotify(CBN_EDITCHANGE);
  FCombo.ItemIndex := 6;
  SendNotify(CBN_SELCHANGE);
  FCombo.Text := FCombo.Items[6];
  SendNotify(CBN_EDITCHANGE);
  FSearch.FilterNow;                 // ein faelschlich armierter Timer laeuft ab
  Assert.AreEqual<Integer>(Voll, FCombo.Items.Count,
    'Blaettern-Echos duerfen die Liste nicht reduzieren');
  Assert.AreEqual<Integer>(0, FChangeCount,
    'Blaettern allein meldet weiterhin nicht');
end;

{ ---- E4-Aufloesung: Escape ist NIE eine Geste (D6, 2026-09-19) ---- }

procedure TTestFuzzyComboEvents.EscapeBrowse_CloseUpCommitsNothing;
// DER E4-Fall des Combo-Reviews vom 06.09. ("nur am gebauten Stand
// messbar"): Liste offen, per Pfeil auf einen anderen Eintrag
// geblaettert (cursel geaendert, SELCHANGE gefeuert), dann Escape.
// Ob Windows die cursel beim Escape-Zuklappen zurueckstellt, haengt
// an der Fassung - der Harness stellt sie NICHT zurueck und prueft
// damit genau die boese Haelfte: ohne das Escape-Flag machte der
// CLOSEUP-Commit aus dem Abbruch eine Auswahl. VOR D6 war dieser
// Test ROT.
var
  Key : Word;
begin
  FCombo.ItemIndex := 5;
  SendNotify(CBN_SELCHANGE);           // Blaettern in der offenen Liste
  Key := VK_ESCAPE;
  FCombo.OnKeyDown(FCombo, Key, []);   // Escape-KeyDown VOR dem CloseUp
  SendNotify(CBN_CLOSEUP);             // das Escape-induzierte Zuklappen
  Assert.AreEqual<Integer>(0, FChangeCount,
    'Escape ist ein Abbruch - das CloseUp darf nicht committen');
  Key := VK_ESCAPE;
  FCombo.OnKeyUp(FCombo, Key, []);
end;

procedure TTestFuzzyComboEvents.EscapeClosedList_DoesNotPoisonNextClick;
// Netz-Gegenprobe: Escape bei GESCHLOSSENER Liste erzeugt kein
// CloseUp - das KeyUp desselben Escape muss das Flag abraeumen,
// sonst wuerde der NAECHSTE Maus-Klick-Commit faelschlich als
// Abbruch verworfen.
var
  Key : Word;
begin
  Key := VK_ESCAPE;
  FCombo.OnKeyDown(FCombo, Key, []);   // Liste zu: kein CloseUp folgt
  Key := VK_ESCAPE;
  FCombo.OnKeyUp(FCombo, Key, []);     // Netz raeumt ab
  FCombo.ItemIndex := 5;
  SendNotify(CBN_SELCHANGE);
  SendNotify(CBN_CLOSEUP);             // echter Maus-Weg
  Assert.AreEqual<Integer>(1, FChangeCount,
    'der naechste Klick-Commit darf vom frueheren Escape nichts spueren');
end;

{ TTestMainGridFuzzySearch }

const
  // u-Umlaut klein und gross - als Zeichencode, damit die Unit ASCII bleibt.
  UE_LOWER = #$00FC;
  UE_UPPER = #$00DC;

procedure TTestMainGridFuzzySearch.Setup;
begin
  // Ein Fund, wie das Haupt-Grid ihn zeigt: voller Pfad (die Datei-Spalte
  // zeigt nur den Namen, gesucht wird im Pfad), Methode, Zeile, Meldung,
  // Fundart mit Schluesselworten ('sql injection einschleusung').
  FFinding := TLeakFinding.Create;
  FFinding.FileName   := 'proj\Core\uOrderForm.pas';
  FFinding.MethodName := 'TOrderForm.SaveClick';
  FFinding.LineNumber := '142';
  FFinding.MissingVar := 'query text is concatenated from user input';
  FFinding.SetKind(fkSQLInjection);
end;

procedure TTestMainGridFuzzySearch.TearDown;
begin
  FreeAndNil(FFinding);
end;

function TTestMainGridFuzzySearch.Hits(const AQuery: string): Boolean;
// So ruft das Haupt-Grid (TAnalyserFrame.ApplyFilter).
var
  C : TFindingFilterCriteria;
begin
  C := Default(TFindingFilterCriteria);
  C.Mode        := fmAll;
  C.TypeFilter  := tfAll;
  C.SearchLow   := Trim(AQuery).ToLower;
  C.SearchTerms := FuzzySearchTerms(AQuery);
  Result := TFindingFilter.Matches(FFinding, C);
end;

function TTestMainGridFuzzySearch.SubstringHits(const AQuery: string): Boolean;
// So ruft die EXE: nur SearchLow, keine Begriffe.
var
  C : TFindingFilterCriteria;
begin
  C := Default(TFindingFilterCriteria);
  C.Mode       := fmAll;
  C.TypeFilter := tfAll;
  C.SearchLow  := Trim(AQuery).ToLower;
  Result := TFindingFilter.Matches(FFinding, C);
end;

procedure TTestMainGridFuzzySearch.SearchTerms_TrimmedSplitLowered;
var
  T : TArray<string>;
begin
  T := FuzzySearchTerms('  SQL   Inj'#9'Order ');
  Assert.AreEqual<Integer>(3, Length(T));
  Assert.AreEqual<string>('sql', T[0]);
  Assert.AreEqual<string>('inj', T[1]);
  Assert.AreEqual<string>('order', T[2]);
end;

procedure TTestMainGridFuzzySearch.SearchTerms_OnlyBlanks_MatchesEverything;
begin
  Assert.AreEqual<Integer>(0, Length(FuzzySearchTerms('   '#9' ')));
  Assert.IsTrue(FuzzyMatchTerms(nil, ['x']), 'ohne Begriffe filtert nichts');
  Assert.IsTrue(Hits('   '), 'leeres Suchfeld zeigt den Fund');
end;

procedure TTestMainGridFuzzySearch.Umlauts_FoldBothWays;
begin
  // Bis 2026-11-14 faltete der Fuzzy-Matcher mit LowerCase nur A..Z: die
  // kleine Eingabe traf die grosse Meldung nicht. Jetzt je Zeichen wie die
  // Teilstring-Suche des Haupt-Grids - fuer Teilstring UND Fuzzy.
  Assert.IsTrue(FuzzyMatchRow(UE_LOWER + 'bergabe',
    [UE_UPPER + 'bergabe an den Aufrufer']), 'klein findet gross');
  Assert.IsTrue(FuzzyMatchRow(UE_UPPER + 'BERGABE',
    [UE_LOWER + 'bergabe']), 'gross findet klein');
  Assert.IsTrue(FuzzyMatchRow(UE_LOWER + 'brg', [UE_UPPER + 'bergabe']),
    'auch der unscharfe Zweig');
end;

procedure TTestMainGridFuzzySearch.Fold_BelowEuroSign_Lowered;
// Faengt die $HIGHCHARUNICODE-Falle: unter $HIGHCHARUNICODE OFF ist #128 ein
// AnsiChar, cp1252 macht daraus U+20AC - "AChar < #128" liess deshalb jedes
// Zeichen unter dem Euro-Zeichen ungefaltet (rot im ersten Bau 2026-11-14).
// Alle Zeichen hier liegen ueber ASCII und UNTER U+20AC: u-Umlaut, A mit
// Makron, Omega, kyrillisches A. Das Euro-Zeichen hat keine Kleinform.
var
  T : TArray<string>;
begin
  T := FuzzySearchTerms(#$00DC#$0100#$03A9#$0410#$20AC);
  Assert.AreEqual<Integer>(1, Length(T));
  Assert.AreEqual<string>(#$00FC#$0101#$03C9#$0430#$20AC, T[0]);
end;

procedure TTestMainGridFuzzySearch.SubstringSearch_FoldsUmlauts;
// Dieselbe Falle in uFindingFilter.LowerCharBmp (seit 2026-07-05): die
// Teilstring-Suche von Haupt-Grid UND EXE fand ein kleines u-Umlaut nicht
// in einer Meldung mit grossem.
begin
  FFinding.MissingVar := UE_UPPER + 'bergabe an den Aufrufer';
  Assert.IsTrue(SubstringHits(UE_LOWER + 'bergabe'), 'EXE: klein findet gross');
  Assert.IsTrue(SubstringHits(UE_UPPER + 'BERGABE'), 'EXE: gross findet gross');
  Assert.IsTrue(Hits(UE_LOWER + 'bergabe'), 'Haupt-Grid: klein findet gross');
end;

procedure TTestMainGridFuzzySearch.Fuzzy_AcrossFields_Matches;
begin
  // 'sqlinj' steht nirgends als Teilstring - es trifft unscharf die
  // Schluesselworte der Fundart; 'savclk' den Methodennamen. Jeder Begriff
  // darf ein anderes Feld treffen.
  Assert.IsTrue(Hits('sqlinj'));
  Assert.IsTrue(Hits('savclk'));
  Assert.IsTrue(Hits('order 142'), 'zwei Begriffe, zwei Felder');
  Assert.IsTrue(Hits('sqlinj savclk 142'));
end;

procedure TTestMainGridFuzzySearch.Fuzzy_TermNowhere_NoMatch;
begin
  Assert.IsFalse(Hits('zzqx'));
  Assert.IsFalse(Hits('order zzqx'), 'jeder Begriff muss treffen');
end;

procedure TTestMainGridFuzzySearch.FullPath_StillFiltersByFolder;
begin
  // Die Datei-Spalte zeigt nur 'uOrderForm.pas' - der Ordnername filtert
  // trotzdem, wie vor der Umstellung.
  Assert.IsTrue(Hits('core'));
  Assert.IsTrue(SubstringHits('core'));
end;

procedure TTestMainGridFuzzySearch.KindKeywords_StillSearched;
begin
  Assert.IsTrue(Hits('einschleusung'), 'deutsches Schluesselwort der Fundart');
end;

procedure TTestMainGridFuzzySearch.WithoutTerms_SubstringSearchUnchanged;
begin
  Assert.IsTrue(SubstringHits('orderform'));
  Assert.IsFalse(SubstringHits('sqlinj'), 'ohne Begriffe kein Fuzzy');
  Assert.IsFalse(SubstringHits('order 142'),
    'ohne Begriffe ist die Anfrage EIN Teilstring');
end;

procedure TTestMainGridFuzzySearch.Terms_WinOverSearchLow;
var
  C : TFindingFilterCriteria;
begin
  C := Default(TFindingFilterCriteria);
  C.Mode        := fmAll;
  C.TypeFilter  := tfAll;
  C.SearchLow   := 'zzqx';                      // traefe nichts
  C.SearchTerms := FuzzySearchTerms('order');   // trifft
  Assert.IsTrue(TFindingFilter.Matches(FFinding, C), 'die Begriffe entscheiden');
end;

procedure TTestMainGridFuzzySearch.OldSubstringQueries_StillMatch;
const
  // Phrasen, die die alte Suche als EINEN Teilstring fand - mit
  // Leerzeichen, ueber Wortgrenzen, mit Pfadtrenner.
  OLD_QUERIES : array[0..4] of string = ('query text', 'sql injection',
    'is concatenated from user', 'orderform.pas', 'core\uorder');
var
  Q : string;
begin
  for Q in OLD_QUERIES do
  begin
    Assert.IsTrue(SubstringHits(Q), 'Vorbedingung, alte Suche: ' + Q);
    Assert.IsTrue(Hits(Q), 'neue Suche: ' + Q);
  end;
end;

procedure TTestMainGridFuzzySearch.Fuzzy_InPath_OnlyTheFileName;
begin
  FFinding.FileName := 'proj\FooModule\uOrderForm.pas';
  // 'fm' steht nirgends als Teilstring. Unscharf traefe es im vollen Pfad
  // den Ordner (F am Wortanfang, M an der CamelCase-Grenze) - im
  // Dateinamen nicht.
  Assert.IsFalse(Hits('fm'), 'kein Rauschen ueber Ordnernamen');
  Assert.IsTrue(Hits('foomodule'), 'der Ordnername filtert als Teilstring');
  Assert.IsTrue(Hits('uordfrm'), 'unscharf im Dateinamen');
  // Dieselbe Regel direkt am Matcher, ohne und mit Pfad-Zelle:
  Assert.IsTrue(FuzzyMatchTerms(FuzzySearchTerms('fm'), ['proj\FooModule\uX.pas']),
    'ohne Pfad-Zelle zaehlt der ganze Text');
  Assert.IsFalse(FuzzyMatchTerms(FuzzySearchTerms('fm'),
    ['proj\FooModule\uX.pas'], {APathCell=}0), 'mit Pfad-Zelle nur der Dateiname');
end;

{ TTestFindingGridColumns }

type
  // Bildet nach, was TCustomGrid.MouseUp am Ende eines Spalten-Ziehens tut:
  // die Breite setzen, WAEHREND gsColSizing gilt (Vcl.Grids, Delphi 13).
  TSizingProbeGrid = class(TColumnSizingGrid)
  public
    procedure FinishDrag(ACol, AWidth: Integer);
  end;

procedure TSizingProbeGrid.FinishDrag(ACol, AWidth: Integer);
begin
  FGridState := gsColSizing;
  try
    ColWidths[ACol] := AWidth;
  finally
    FGridState := gsNormal;
  end;
end;

procedure TTestFindingGridColumns.CountUserSized(Sender: TObject);
begin
  Inc(FUserSized);
end;

procedure TTestFindingGridColumns.Titles_ForAllColumns_DistinctAndEmptyOutside;
var
  i, j : Integer;
begin
  Assert.AreEqual<Integer>(6, FINDING_COL_COUNT,
    'Haupt-Grid und Panel zeigen sechs Spalten');
  for i := 0 to FINDING_COL_COUNT - 1 do
  begin
    Assert.IsTrue(TFindingGridLayout.ColumnTitle(i) <> '', 'Spalte ' + IntToStr(i));
    for j := i + 1 to FINDING_COL_COUNT - 1 do
    begin
      Assert.IsFalse(TFindingGridLayout.ColumnTitle(i) = TFindingGridLayout.ColumnTitle(j),
        Format('Spalten %d und %d', [i, j]));
    end;
  end;
  Assert.AreEqual<string>('', TFindingGridLayout.ColumnTitle(-1));
  Assert.AreEqual<string>('', TFindingGridLayout.ColumnTitle(FINDING_COL_COUNT));
end;

procedure TTestFindingGridColumns.Titles_KeepTheirMsgids;
begin
  // Spalte -> msgid wie vor der Zusammenfuehrung (die Uebersetzungen in
  // de.po/fr.po haengen daran); ein Tausch zweier Spalten faellt hier auf.
  Assert.AreEqual<string>(_('File'), TFindingGridLayout.ColumnTitle(FINDING_COL_FILE));
  Assert.AreEqual<string>(_('Method'), TFindingGridLayout.ColumnTitle(FINDING_COL_METHOD));
  Assert.AreEqual<string>(_('Line'), TFindingGridLayout.ColumnTitle(FINDING_COL_LINE));
  Assert.AreEqual<string>(_('Type'), TFindingGridLayout.ColumnTitle(FINDING_COL_TYPE));
  Assert.AreEqual<string>(_('Rule'), TFindingGridLayout.ColumnTitle(FINDING_COL_RULE));
  Assert.AreEqual<string>(_('Severity'), TFindingGridLayout.ColumnTitle(FINDING_COL_SEVERITY));
end;

procedure TTestFindingGridColumns.SetColumnTitles_FillsHeaderRow;
var
  G : TStringGrid;
  i : Integer;
begin
  G := TStringGrid.Create(nil);
  try
    G.ColCount := FINDING_COL_COUNT;
    G.RowCount := 2;
    TFindingGridLayout.SetColumnTitles(G);
    for i := 0 to FINDING_COL_COUNT - 1 do
    begin
      Assert.AreEqual<string>(TFindingGridLayout.ColumnTitle(i), G.Cells[i, 0]);
    end;
  finally
    G.Free;
  end;
end;

procedure TTestFindingGridColumns.ProgrammaticWidth_IsNoUserSizing;
var
  G : TColumnSizingGrid;
begin
  FUserSized := 0;
  G := TColumnSizingGrid.Create(nil);
  try
    G.ColCount := FINDING_COL_COUNT;
    G.OnUserColSized := CountUserSized;
    G.ColWidths[FINDING_COL_RULE] := 200;   // wie Aufbau und Strecken
    G.ColWidths[FINDING_COL_FILE] := 90;
    Assert.AreEqual<Integer>(0, FUserSized, 'programmatische Breiten sind kein Ziehen');
  finally
    G.Free;
  end;
end;

procedure TTestFindingGridColumns.FinishedDrag_FiresOnce;
var
  G : TSizingProbeGrid;
begin
  FUserSized := 0;
  G := TSizingProbeGrid.Create(nil);
  try
    G.ColCount := FINDING_COL_COUNT;
    G.OnUserColSized := CountUserSized;
    G.FinishDrag(FINDING_COL_TYPE, 140);
    Assert.AreEqual<Integer>(1, FUserSized, 'ein Ziehen, ein Ereignis');
    Assert.AreEqual<Integer>(140, G.ColWidths[FINDING_COL_TYPE]);
    G.ColWidths[FINDING_COL_TYPE] := 150;   // danach wieder programmatisch
    Assert.AreEqual<Integer>(1, FUserSized);
  finally
    G.Free;
  end;
end;

procedure TTestFindingGridColumns.GridWidthsText_RoundTrip;
var
  A, B : TStringGrid;
  i    : Integer;
  Text : string;
begin
  A := TStringGrid.Create(nil);
  B := TStringGrid.Create(nil);
  try
    A.ColCount := FINDING_COL_COUNT;
    B.ColCount := FINDING_COL_COUNT;
    for i := 0 to FINDING_COL_COUNT - 1 do
    begin
      A.ColWidths[i] := 40 + 17 * i;
    end;
    Text := TFindingGridLayout.GridWidthsText(A);
    Assert.AreEqual<Integer>(FINDING_COL_COUNT, Length(Text.Split([','])),
      'ein Wert je Spalte');
    Assert.IsTrue(TFindingGridLayout.ApplyGridWidthsText(B, Text));
    // Beide Grids ohne Fenster messen in 96 DPI - hin und zurueck gleich.
    // Die Normierung selbst rechnet GridWidthsText_NormalisesTo96Dpi.
    for i := 0 to FINDING_COL_COUNT - 1 do
    begin
      Assert.AreEqual<Integer>(A.ColWidths[i], B.ColWidths[i], Format('Spalte %d', [i]));
    end;
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TTestFindingGridColumns.GridWidthsText_NormalisesTo96Dpi;
var
  A, B : TStringGrid;
  i    : Integer;
begin
  A := TStringGrid.Create(nil);
  B := TStringGrid.Create(nil);
  try
    A.ColCount := FINDING_COL_COUNT;
    B.ColCount := FINDING_COL_COUNT;
    // ScaleForPPI setzt die DPI auch ohne Fenster (Vcl.Controls). Erst
    // skalieren, dann die Breiten setzen - ScaleForPPI skaliert vorhandene
    // Breiten mit.
    A.ScaleForPPI(144);
    B.ScaleForPPI(120);
    Assert.AreEqual<Integer>(144, A.CurrentPPI, 'Vorbedingung: Grid A misst in 144 DPI');
    for i := 0 to FINDING_COL_COUNT - 1 do
    begin
      A.ColWidths[i] := 150;   // 150 px bei 144 DPI sind 100 px bei 96 DPI
    end;
    Assert.AreEqual<string>('100,100,100,100,100,100',
      TFindingGridLayout.GridWidthsText(A), 'auf 96 DPI normiert');
    Assert.IsTrue(TFindingGridLayout.ApplyGridWidthsText(B, '100,100,100,100,100,100'));
    for i := 0 to FINDING_COL_COUNT - 1 do
    begin
      Assert.AreEqual<Integer>(125, B.ColWidths[i],
        Format('Spalte %d: 100 px bei 96 DPI sind 125 px bei 120 DPI', [i]));
    end;
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TTestFindingGridColumns.GridWidthsText_ClampsToTheReadableRange;
var
  A, B : TStringGrid;
  W    : TArray<Integer>;
  Text : string;
begin
  A := TStringGrid.Create(nil);
  B := TStringGrid.Create(nil);
  try
    A.ColCount := FINDING_COL_COUNT;
    B.ColCount := FINDING_COL_COUNT;
    // TCustomGrid.MouseUp nimmt jede Breite ab 2 px an - fast zugeschoben,
    // und eine Spalte breiter als die Obergrenze:
    A.ColWidths[FINDING_COL_METHOD] := 5;
    A.ColWidths[FINDING_COL_RULE]   := TFindingGridLayout.MAX_COL_WIDTH + 500;
    Text := TFindingGridLayout.GridWidthsText(A);
    Assert.IsTrue(TFindingGridLayout.TryTextToWidths(Text, FINDING_COL_COUNT, W),
      'was das Grid schreibt, liest es beim naechsten Start wieder');
    Assert.AreEqual<Integer>(TFindingGridLayout.MIN_COL_WIDTH, W[FINDING_COL_METHOD]);
    Assert.AreEqual<Integer>(TFindingGridLayout.MAX_COL_WIDTH, W[FINDING_COL_RULE]);
    Assert.IsTrue(TFindingGridLayout.ApplyGridWidthsText(B, Text),
      'der ganze Satz gilt, nicht nur die Vorgabe');
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TTestFindingGridColumns.ApplyGridWidthsText_Invalid_GridUnchanged;
var
  G : TStringGrid;
begin
  G := TStringGrid.Create(nil);
  try
    G.ColCount := FINDING_COL_COUNT;
    G.ColWidths[FINDING_COL_FILE] := 77;
    Assert.IsFalse(TFindingGridLayout.ApplyGridWidthsText(G, '90,85,40'),
      'drei Werte fuer sechs Spalten');
    Assert.IsFalse(TFindingGridLayout.ApplyGridWidthsText(G, ''));
    Assert.IsFalse(TFindingGridLayout.ApplyGridWidthsText(G, '90,85,40,72,abc,64'));
    Assert.AreEqual<Integer>(77, G.ColWidths[FINDING_COL_FILE],
      'das Grid bleibt, wie es war');
  finally
    G.Free;
  end;
end;

{ TTestFindingJumpStatus }

procedure TTestFindingJumpStatus.Outcome_FromKindAndSuccess;
begin
  Assert.AreEqual<Integer>(Ord(fjoOpened), Ord(PAS_JUMP_OUTCOME[True]));
  Assert.AreEqual<Integer>(Ord(fjoDfmAsText), Ord(DFM_JUMP_OUTCOME[True]));
  Assert.AreEqual<Integer>(Ord(fjoNotOpened), Ord(PAS_JUMP_OUTCOME[False]),
    '.pas ohne Erfolg');
  Assert.AreEqual<Integer>(Ord(fjoNotOpened), Ord(DFM_JUMP_OUTCOME[False]),
    '.dfm ohne Erfolg (Rueckfrage der IDE abgebrochen)');
end;

procedure TTestFindingJumpStatus.NotOpened_DiffersFromOpened_NamesFileAndLine;
var
  Opened, DfmText, NotOpened : string;
begin
  Opened    := FindingJumpStatusText(fjoOpened, 'proj\uOrder.pas', 42);
  DfmText   := FindingJumpStatusText(fjoDfmAsText, 'proj\uOrder.pas', 42);
  NotOpened := FindingJumpStatusText(fjoNotOpened, 'proj\uOrder.pas', 42);
  Assert.IsFalse(Opened = NotOpened, 'ein gescheiterter Sprung meldet nicht "Opened"');
  Assert.IsFalse(DfmText = NotOpened);
  Assert.IsTrue(Pos('uOrder.pas', NotOpened) > 0, 'Dateiname');
  Assert.IsTrue(Pos('42', NotOpened) > 0, 'Zeile');
end;

procedure TTestFindingJumpStatus.Texts_ShowFileNameNotPath;
var
  O : TFindingJumpOutcome;
  S : string;
begin
  for O := Low(TFindingJumpOutcome) to High(TFindingJumpOutcome) do
  begin
    S := FindingJumpStatusText(O, 'proj\sub\uOrder.dfm', 7);
    Assert.IsTrue(Pos('uOrder.dfm', S) > 0, 'Dateiname');
    Assert.IsTrue(Pos('sub\', S) = 0, 'kein Pfad');
  end;
end;

procedure TTestFindingJumpStatus.TextEditor_OwnText_NamesFileAndLine;
// Projektdatei-Fund im externen Texteditor (E5): eigener Text - weder
// "Opened" (das hiesse: im IDE-Editor) noch "Not opened".
var
  S : string;
begin
  S := FindingJumpStatusText(fjoTextEditor, 'proj\Project1.dproj', 12);
  Assert.IsFalse(S = FindingJumpStatusText(fjoOpened, 'proj\Project1.dproj', 12),
    'nicht wie ein Sprung im IDE-Editor');
  Assert.IsFalse(S = FindingJumpStatusText(fjoNotOpened, 'proj\Project1.dproj', 12),
    'nicht wie ein gescheiterter Sprung');
  Assert.IsTrue(Pos('Project1.dproj', S) > 0, 'Dateiname');
  Assert.IsTrue(Pos('12', S) > 0, 'Zeile');
end;

procedure TTestFindingJumpStatus.NotOpened_WithoutLine_HasNoLineNumber;
var
  S : string;
begin
  S := FindingJumpStatusText(fjoNotOpened, 'proj\uOrder.pas', 0);
  Assert.IsTrue(Pos('uOrder.pas', S) > 0, 'Dateiname');
  Assert.IsTrue(Pos('0', S) = 0, 'keine "Line: 0"');
  Assert.IsFalse(S = FindingJumpStatusText(fjoNotOpened, 'proj\uOrder.pas', 1),
    'eigener Text ohne Zeile');
end;

end.
