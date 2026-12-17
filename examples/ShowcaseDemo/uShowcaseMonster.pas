unit uShowcaseMonster;

// The monster unit of the showcase: about 3000 lines of a made-up galactic
// warehouse. Nothing in the application calls it. It exists to load the
// editor - a long unit with about 100 compiler hints and warnings that have
// an editor help (dcc H2443, H2164, H2219, H2077, W1010, W1035, W1036,
// W1050, W1057, W1058, W1000) and about 100 findings of the analyser, most
// of them with a code action in the light bulb. It is the test bed for
// scrolling with the light bulb on screen (Nico 2026-12-17).
// noinspection-file BeginEndRequired, ClassPerFile

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  FireDAC.Comp.Client,
  Vcl.Dialogs;

type
  /// <summary>Base of every department: counters, a list and a lock.</summary>
  TMonsterBase = class
  protected
    FCount: Integer;
    FName: string;
    FActive: Boolean;
    FRatio: Double;
    FBig: Int64;
    FList: TStringList;
    FLock: TCriticalSection;
    FItems: TArray<Integer>;
  public
    /// <summary>Creates the list and the lock.</summary>
    constructor Create(const AName: string); virtual;
    /// <summary>Frees the list and the lock.</summary>
    destructor Destroy; override;
    /// <summary>Draws the department on the warehouse map.</summary>
    procedure Render; virtual;
    /// <summary>Weight of the department in tons.</summary>
    function Weight: Integer; virtual;
    /// <summary>Name of the department.</summary>
    property Name: string read FName;
  end;

  /// <summary>Raised when a crate goes missing.</summary>
  TCrateMissing = class(Exception);

  /// <summary>Something that can be counted.</summary>
  ICountable = interface
    function Count: Integer;
  end;

  /// <summary>A label printed on a crate.</summary>
  TCrateLabel = class(TObject)
  protected
  public
    /// <summary>The text on the label.</summary>
    Text: string;
  end;

  /// <summary>The night shift thread that counts the crates.</summary>
  TMonsterNightShift = class(TThread)
  protected
    procedure Execute; override;
  end;

/// <summary>Counts the Teapot stock the old way.</summary>
procedure OldTeapotCount; deprecated 'use NewTeapotCount';
/// <summary>Counts the Teapot stock.</summary>
procedure NewTeapotCount;
/// <summary>Runs the legacy Teapot inventory.</summary>
procedure RunLegacyTeapotInventory;

/// <summary>Counts the Accordion stock the old way.</summary>
procedure OldAccordionCount; deprecated 'use NewAccordionCount';
/// <summary>Counts the Accordion stock.</summary>
procedure NewAccordionCount;
/// <summary>Runs the legacy Accordion inventory.</summary>
procedure RunLegacyAccordionInventory;

/// <summary>Counts the Marmalade stock the old way.</summary>
procedure OldMarmaladeCount; deprecated 'use NewMarmaladeCount';
/// <summary>Counts the Marmalade stock.</summary>
procedure NewMarmaladeCount;
/// <summary>Runs the legacy Marmalade inventory.</summary>
procedure RunLegacyMarmaladeInventory;

/// <summary>Counts the Pretzel stock the old way.</summary>
procedure OldPretzelCount; deprecated 'use NewPretzelCount';
/// <summary>Counts the Pretzel stock.</summary>
procedure NewPretzelCount;
/// <summary>Runs the legacy Pretzel inventory.</summary>
procedure RunLegacyPretzelInventory;

type
  /// <summary>The Warehouse department of the galactic warehouse.</summary>
  TMonsterWarehouse = class(TMonsterBase)
  private
    procedure ForgottenWarehouseHelper;
  public
    /// <summary>Draws the Warehouse department.</summary>
    procedure Render;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterWarehouse);
    /// <summary>Score of the department.</summary>
    function Score(const A: Integer): Integer;
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Counts the crates again.</summary>
    procedure Recount;
    /// <summary>Writes the department into a query.</summary>
    procedure Store(AQuery: TFDQuery);
    /// <summary>Digits in a label.</summary>
    function CountDigits(const S: string): Integer;
    /// <summary>SelfAssign of the Warehouse department.</summary>
    procedure SelfAssign;
    /// <summary>BoolCompare of the Warehouse department.</summary>
    procedure BoolCompare;
    /// <summary>DoubleSemicolon of the Warehouse department.</summary>
    procedure DoubleSemicolon;
  end;

  /// <summary>The Rocket department of the galactic warehouse.</summary>
  TMonsterRocket = class(TMonsterBase)
  private
    procedure ForgottenRocketHelper;
  public
    /// <summary>Draws the Rocket department.</summary>
    procedure Render;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterRocket);
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Checksum of the shelves.</summary>
    function Checksum: Integer;
    /// <summary>Converts the label for the old printer.</summary>
    procedure ConvertLabel;
    /// <summary>Starts the night shift the old way.</summary>
    procedure WakeNightShift;
    /// <summary>FreeAndForget of the Rocket department.</summary>
    procedure FreeAndForget;
    /// <summary>EmptyFinally of the Rocket department.</summary>
    procedure EmptyFinally;
    /// <summary>DoubleNilCheck of the Rocket department.</summary>
    procedure DoubleNilCheck;
  end;

  /// <summary>The Banana department of the galactic warehouse.</summary>
  TMonsterBanana = class(TMonsterBase)
  public
    /// <summary>Draws the Banana department.</summary>
    procedure Render; override;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterBanana);
    /// <summary>Score of the department.</summary>
    function Score(const A: Integer): Integer;
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Counts the crates again.</summary>
    procedure Recount;
    /// <summary>Writes the department into a query.</summary>
    procedure Store(AQuery: TFDQuery);
    /// <summary>Digits in a label.</summary>
    function CountDigits(const S: string): Integer;
    /// <summary>FlagFromIf of the Banana department.</summary>
    procedure FlagFromIf;
    /// <summary>EmptyArgs of the Banana department.</summary>
    procedure EmptyArgs;
    /// <summary>BareAssert of the Banana department.</summary>
    procedure BareAssert;
  end;

  /// <summary>The Teapot department of the galactic warehouse.</summary>
  TMonsterTeapot = class(TMonsterBase)
  private
    procedure ForgottenTeapotHelper;
  public
    /// <summary>Draws the Teapot department.</summary>
    procedure Render;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterTeapot);
    /// <summary>Checksum of the shelves.</summary>
    function Checksum: Integer;
    /// <summary>Converts the label for the old printer.</summary>
    procedure ConvertLabel;
    /// <summary>EmptyBlock of the Teapot department.</summary>
    procedure EmptyBlock;
    /// <summary>Chatty of the Teapot department.</summary>
    procedure Chatty;
    /// <summary>Swallow of the Teapot department.</summary>
    procedure Swallow;
  end;

  /// <summary>The Penguin department of the galactic warehouse.</summary>
  TMonsterPenguin = class(TMonsterBase)
  public
    /// <summary>Draws the Penguin department.</summary>
    procedure Render; override;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterPenguin);
    /// <summary>Score of the department.</summary>
    function Score(const A: Integer): Integer;
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Counts the crates again.</summary>
    procedure Recount;
    /// <summary>Writes the department into a query.</summary>
    procedure Store(AQuery: TFDQuery);
    /// <summary>Digits in a label.</summary>
    function CountDigits(const S: string): Integer;
    /// <summary>LostError of the Penguin department.</summary>
    procedure LostError;
    /// <summary>Rethrow of the Penguin department.</summary>
    procedure Rethrow;
    /// <summary>BaseRaise of the Penguin department.</summary>
    procedure BaseRaise;
  end;

  /// <summary>The Volcano department of the galactic warehouse.</summary>
  TMonsterVolcano = class(TMonsterBase)
  private
    procedure ForgottenVolcanoHelper;
  public
    /// <summary>Draws the Volcano department.</summary>
    procedure Render;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterVolcano);
    /// <summary>Score of the department.</summary>
    function Score(const A: Integer): Integer;
    /// <summary>Checksum of the shelves.</summary>
    function Checksum: Integer;
    /// <summary>Starts the night shift the old way.</summary>
    procedure WakeNightShift;
    /// <summary>LocalFloat of the Volcano department.</summary>
    procedure LocalFloat;
    /// <summary>FreeNoNil of the Volcano department.</summary>
    procedure FreeNoNil;
    /// <summary>FloatEquals of the Volcano department.</summary>
    procedure FloatEquals;
  end;

  /// <summary>The Submarine department of the galactic warehouse.</summary>
  TMonsterSubmarine = class(TMonsterBase)
  public
    /// <summary>Draws the Submarine department.</summary>
    procedure Render; override;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterSubmarine);
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Counts the crates again.</summary>
    procedure Recount;
    /// <summary>Writes the department into a query.</summary>
    procedure Store(AQuery: TFDQuery);
    /// <summary>Digits in a label.</summary>
    function CountDigits(const S: string): Integer;
    /// <summary>Converts the label for the old printer.</summary>
    procedure ConvertLabel;
    /// <summary>Dice of the Submarine department.</summary>
    procedure Dice;
    /// <summary>CaseNoElse of the Submarine department.</summary>
    procedure CaseNoElse;
    /// <summary>PastTheEnd of the Submarine department.</summary>
    procedure PastTheEnd;
  end;

  /// <summary>The Accordion department of the galactic warehouse.</summary>
  TMonsterAccordion = class(TMonsterBase)
  private
    procedure ForgottenAccordionHelper;
  public
    /// <summary>Draws the Accordion department.</summary>
    procedure Render;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterAccordion);
    /// <summary>Score of the department.</summary>
    function Score(const A: Integer): Integer;
    /// <summary>Checksum of the shelves.</summary>
    function Checksum: Integer;
    /// <summary>Twice of the Accordion department.</summary>
    function Twice: Integer;
    /// <summary>Grown of the Accordion department.</summary>
    function Grown: string;
    /// <summary>SqlConcat of the Accordion department.</summary>
    procedure SqlConcat(AQuery: TFDQuery);
  end;

  /// <summary>The Cactus department of the galactic warehouse.</summary>
  TMonsterCactus = class(TMonsterBase)
  public
    /// <summary>Draws the Cactus department.</summary>
    procedure Render; override;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterCactus);
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Counts the crates again.</summary>
    procedure Recount;
    /// <summary>Writes the department into a query.</summary>
    procedure Store(AQuery: TFDQuery);
    /// <summary>Digits in a label.</summary>
    function CountDigits(const S: string): Integer;
    /// <summary>Converts the label for the old printer.</summary>
    procedure ConvertLabel;
    /// <summary>CastFree of the Cactus department.</summary>
    procedure CastFree;
    /// <summary>Ghost of the Cactus department.</summary>
    function Ghost: Integer;
    /// <summary>Raw of the Cactus department.</summary>
    procedure Raw;
  end;

  /// <summary>The Lighthouse department of the galactic warehouse.</summary>
  TMonsterLighthouse = class(TMonsterBase)
  private
    procedure ForgottenLighthouseHelper;
  public
    /// <summary>Draws the Lighthouse department.</summary>
    procedure Render;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterLighthouse);
    /// <summary>Score of the department.</summary>
    function Score(const A: Integer): Integer;
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Checksum of the shelves.</summary>
    function Checksum: Integer;
    /// <summary>Starts the night shift the old way.</summary>
    procedure WakeNightShift;
    /// <summary>QuietConvert of the Lighthouse department.</summary>
    procedure QuietConvert;
    /// <summary>Filtered of the Lighthouse department.</summary>
    procedure Filtered(AQuery: TFDQuery);
    /// <summary>Dead of the Lighthouse department.</summary>
    procedure Dead;
  end;

  /// <summary>The Zeppelin department of the galactic warehouse.</summary>
  TMonsterZeppelin = class(TMonsterBase)
  public
    /// <summary>Draws the Zeppelin department.</summary>
    procedure Render; override;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterZeppelin);
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Counts the crates again.</summary>
    procedure Recount;
    /// <summary>Writes the department into a query.</summary>
    procedure Store(AQuery: TFDQuery);
    /// <summary>Digits in a label.</summary>
    function CountDigits(const S: string): Integer;
    /// <summary>Converts the label for the old printer.</summary>
    procedure ConvertLabel;
    /// <summary>Idle of the Zeppelin department.</summary>
    procedure Idle;
    /// <summary>Jump of the Zeppelin department.</summary>
    procedure Jump;
    /// <summary>magic_number of the Zeppelin department.</summary>
    procedure magic_number;
  end;

  /// <summary>The Marmalade department of the galactic warehouse.</summary>
  TMonsterMarmalade = class(TMonsterBase)
  private
    procedure ForgottenMarmaladeHelper;
  public
    /// <summary>Draws the Marmalade department.</summary>
    procedure Render;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterMarmalade);
    /// <summary>Score of the department.</summary>
    function Score(const A: Integer): Integer;
    /// <summary>Checksum of the shelves.</summary>
    function Checksum: Integer;
    /// <summary>Asymmetric of the Marmalade department.</summary>
    procedure Asymmetric;
    /// <summary>LowerConst of the Marmalade department.</summary>
    procedure LowerConst;
    /// <summary>Grouped of the Marmalade department.</summary>
    procedure Grouped;
  end;

  /// <summary>The Hedgehog department of the galactic warehouse.</summary>
  TMonsterHedgehog = class(TMonsterBase)
  public
    /// <summary>Draws the Hedgehog department.</summary>
    procedure Render; override;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterHedgehog);
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Counts the crates again.</summary>
    procedure Recount;
    /// <summary>Writes the department into a query.</summary>
    procedure Store(AQuery: TFDQuery);
    /// <summary>Digits in a label.</summary>
    function CountDigits(const S: string): Integer;
    /// <summary>Converts the label for the old printer.</summary>
    procedure ConvertLabel;
    /// <summary>Commented of the Hedgehog department.</summary>
    procedure Commented;
    /// <summary>Muted of the Hedgehog department.</summary>
    procedure Muted;
    /// <summary>Twins of the Hedgehog department.</summary>
    procedure Twins;
  end;

  /// <summary>The Glacier department of the galactic warehouse.</summary>
  TMonsterGlacier = class(TMonsterBase)
  private
    procedure ForgottenGlacierHelper;
  public
    /// <summary>Draws the Glacier department.</summary>
    procedure Render;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterGlacier);
    /// <summary>Score of the department.</summary>
    function Score(const A: Integer): Integer;
    /// <summary>Checksum of the shelves.</summary>
    function Checksum: Integer;
    /// <summary>Starts the night shift the old way.</summary>
    procedure WakeNightShift;
    /// <summary>SelfAssign of the Glacier department.</summary>
    procedure SelfAssign;
    /// <summary>BoolCompare of the Glacier department.</summary>
    procedure BoolCompare;
    /// <summary>DoubleSemicolon of the Glacier department.</summary>
    procedure DoubleSemicolon;
  end;

  /// <summary>The Trombone department of the galactic warehouse.</summary>
  TMonsterTrombone = class(TMonsterBase)
  public
    /// <summary>Draws the Trombone department.</summary>
    procedure Render; override;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterTrombone);
    /// <summary>Score of the department.</summary>
    function Score(const A: Integer): Integer;
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Counts the crates again.</summary>
    procedure Recount;
    /// <summary>Writes the department into a query.</summary>
    procedure Store(AQuery: TFDQuery);
    /// <summary>Digits in a label.</summary>
    function CountDigits(const S: string): Integer;
    /// <summary>Converts the label for the old printer.</summary>
    procedure ConvertLabel;
    /// <summary>FreeAndForget of the Trombone department.</summary>
    procedure FreeAndForget;
    /// <summary>EmptyFinally of the Trombone department.</summary>
    procedure EmptyFinally;
    /// <summary>DoubleNilCheck of the Trombone department.</summary>
    procedure DoubleNilCheck;
  end;

  /// <summary>The Pretzel department of the galactic warehouse.</summary>
  TMonsterPretzel = class(TMonsterBase)
  private
    procedure ForgottenPretzelHelper;
  public
    /// <summary>Draws the Pretzel department.</summary>
    procedure Render;
    /// <summary>Describes the department in one line.</summary>
    function Describe: string;
    /// <summary>How many crates fit in.</summary>
    function Capacity: Integer;
    /// <summary>Adds crates.</summary>
    procedure Grow(const AAmount: Integer);
    /// <summary>True while more crates than letters are stored.</summary>
    function IsBusy: Boolean;
    /// <summary>The motto with the given number.</summary>
    function MottoAt(const AIndex: Integer): string;
    /// <summary>Takes over the crates of another department.</summary>
    procedure Absorb(const AOther: TMonsterPretzel);
    /// <summary>Shuffles the shelves.</summary>
    procedure Shuffle;
    /// <summary>Counts the crates again.</summary>
    procedure Recount;
    /// <summary>Checksum of the shelves.</summary>
    function Checksum: Integer;
    /// <summary>FlagFromIf of the Pretzel department.</summary>
    procedure FlagFromIf;
    /// <summary>EmptyArgs of the Pretzel department.</summary>
    procedure EmptyArgs;
    /// <summary>BareAssert of the Pretzel department.</summary>
    procedure BareAssert;
  end;

implementation

uses
  System.IOUtils;

var
  GSink: Integer;

// Nobody calls this one any more since the crates got barcodes.
procedure CountCratesByHand;
begin
  GSink := GSink + 1;
end;

{ TMonsterBase }

constructor TMonsterBase.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
  FList := TStringList.Create;
  FLock := TCriticalSection.Create;
  SetLength(FItems, Length(AName));
end;

destructor TMonsterBase.Destroy;
begin
  FLock.Free;
  FList.Free;
  inherited Destroy;
end;

procedure TMonsterBase.Render;
begin
  GSink := GSink + FCount;
end;

function TMonsterBase.Weight: Integer;
begin
  Result := FCount + Length(FName);
end;

{ TMonsterNightShift }

procedure TMonsterNightShift.Execute;
begin
  while not Terminated do
    TThread.Sleep(GSink);
end;

procedure OldTeapotCount;
begin
  GSink := GSink + Length('Teapot');
end;

procedure NewTeapotCount;
begin
  GSink := GSink + Length('Teapot') + Length('Teapot');
end;

procedure RunLegacyTeapotInventory;
begin
  OldTeapotCount;
end;

procedure OldAccordionCount;
begin
  GSink := GSink + Length('Accordion');
end;

procedure NewAccordionCount;
begin
  GSink := GSink + Length('Accordion') + Length('Accordion');
end;

procedure RunLegacyAccordionInventory;
begin
  OldAccordionCount;
end;

procedure OldMarmaladeCount;
begin
  GSink := GSink + Length('Marmalade');
end;

procedure NewMarmaladeCount;
begin
  GSink := GSink + Length('Marmalade') + Length('Marmalade');
end;

procedure RunLegacyMarmaladeInventory;
begin
  OldMarmaladeCount;
end;

procedure OldPretzelCount;
begin
  GSink := GSink + Length('Pretzel');
end;

procedure NewPretzelCount;
begin
  GSink := GSink + Length('Pretzel') + Length('Pretzel');
end;

procedure RunLegacyPretzelInventory;
begin
  OldPretzelCount;
end;

// ========================================================================
// The Warehouse department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// Spring spoon to a after work except spoke of every.
// Keeps pallet forklifts spoon to for and shipped which place and.
// Ledger twice when good place weights nobody nobody and aloud.
// Of ledger the and all the the night why.
// Of why aloud of pallet to the twice why fluently.
// And for the it and are and after address twice.
// Auditors reads a but was a where fluently languages faster to.
// Are when manual none moon forklifts on to shelf ever.
// Nobody night to great fluently aloud nobody when nobody ever fluently counts.
// Reads the every shift for of and except spoon.
// When spring in the said crate where a seven aloud.
// It that to spoon base work which the the.
// Weights love was the single a auditors single except night weights pallet.
// Nobody nobody the weights late weights every misunderstanding single to.
// Same languages late the counts of was it and.
// In which labels a to good are crate anything remembers and.
// Aloud the single address great to crate had shelf the ever.
// Was base in was of none every counts remembers work the which.
// Nobody ledger ever counts nobody keeps the the started.
// All every ever a which spoon the where moon spoon.
// After when in in none first for why first great auditors the.
// Pallet late the manual a when the which when every which spoon.
// ========================================================================

const
  WarehouseMottos: array[0..11] of string = (
    'Same the weights was',
    'Why catalogue and languages languages',
    'Of place a place forklifts a to',
    'In and to a manual to',
    'And the remembers first spring to faster',
    'A the which same',
    'Story which the where none',
    'A arrived late the every was',
    'Shipped weights every to',
    'For but weights address the',
    'Keeps why the weights and to shift',
    'For and after said nobody inventory');

{ TMonsterWarehouse }

procedure TMonsterWarehouse.Render;
begin
  FList.Add(Describe);
end;

function TMonsterWarehouse.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterWarehouse.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(WarehouseMottos);
end;

procedure TMonsterWarehouse.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterWarehouse.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterWarehouse.MottoAt(const AIndex: Integer): string;
begin
  Result := WarehouseMottos[Abs(AIndex) mod Length(WarehouseMottos)] + FName;
end;

procedure TMonsterWarehouse.Absorb(const AOther: TMonsterWarehouse);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterWarehouse.ForgottenWarehouseHelper;
begin
  FCount := FCount + Length(FName);
end;

function TMonsterWarehouse.Score(const A: Integer): Integer;
begin
  if A > FCount then
    Result := A - FCount;
end;

procedure TMonsterWarehouse.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

procedure TMonsterWarehouse.Recount;
var
  Crates: Integer;
begin
  Crates := 1;
  Crates := FCount + Length(FName);
  FCount := Crates;
end;

procedure TMonsterWarehouse.Store(AQuery: TFDQuery);
begin
  AQuery.ParamByName('COUNT').AsInteger := FCount;
  AQuery.ParamByName('LABEL').AsString := FName;
end;

function TMonsterWarehouse.CountDigits(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if S[I] in ['0'..'9'] then
      Inc(Result);
end;

procedure TMonsterWarehouse.SelfAssign;
begin
  FCount := FCount;
end;

procedure TMonsterWarehouse.BoolCompare;
begin
  if FActive = True then
    Inc(FCount);
end;

procedure TMonsterWarehouse.DoubleSemicolon;
begin
  Inc(FCount);;
end;

// ========================================================================
// The Rocket department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// About fluently pallet ordered why moon story moon a misunderstanding.
// Was first when a it languages department spoon are ledger that.
// Was the but every catalogue had languages the except.
// Twice the the on shelf shift shipped the arrived of.
// Misunderstanding when order shelf nobody forklifts the the remembers to spoon said.
// Single work and languages ordered all shelf good a nobody nobody had.
// Address and twice late at ledger ever about which moon.
// Manual ordered work to shipped the a the after forklifts was spoon.
// Shift first manual the in about the and why.
// At a story ledger the except story the to had the.
// Which spoon the the and a of are crate the spoke.
// In same night except pallet the of the aloud.
// But the catalogue weights to and and at counts all.
// Ever and it and and the of started and nobody every.
// Base aloud love at anything nobody and nobody labels faster.
// Pallet fluently the twice to that all counts every first shift.
// Spoke it the a reads of to address keeps weights seven.
// Remembers after but of work address ever which said great at.
// The ledger ever shipped for the had single for about.
// Love to that weights the address anything the faster manual.
// Of order misunderstanding the spoon the spoke reads had had in.
// Love started none counts at about started same same order.
// ========================================================================

const
  RocketMottos: array[0..11] of string = (
    'And said great when auditors a seven',
    'None where seven the single',
    'That keeps was which address every',
    'Keeps it all spoon about',
    'The ever love all',
    'Of keeps about same to',
    'Spoon weights at place seven seven',
    'Counts love place after the work',
    'Of base great which on auditors',
    'Why crate great and every',
    'First misunderstanding to spoke the the',
    'Ledger single to about');

{ TMonsterRocket }

procedure TMonsterRocket.Render;
begin
  FList.Add(Describe);
end;

function TMonsterRocket.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterRocket.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(RocketMottos);
end;

procedure TMonsterRocket.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterRocket.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterRocket.MottoAt(const AIndex: Integer): string;
begin
  Result := RocketMottos[Abs(AIndex) mod Length(RocketMottos)] + FName;
end;

procedure TMonsterRocket.Absorb(const AOther: TMonsterRocket);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterRocket.ForgottenRocketHelper;
begin
  FCount := FCount + Length(FName);
end;

procedure TMonsterRocket.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

function TMonsterRocket.Checksum: Integer;
var
  Seed: Integer;
begin
  Result := Seed + FCount;
end;

procedure TMonsterRocket.ConvertLabel;
var
  Old: AnsiString;
  Fresh: string;
begin
  Old := 'crate';
  Fresh := Old;
  Old := Fresh;
  FName := FName + Fresh;
  FCount := FCount + Length(Old);
end;

procedure TMonsterRocket.WakeNightShift;
var
  Shift: TMonsterNightShift;
begin
  Shift := TMonsterNightShift.Create(True);
  try
    Shift.Resume;
    Shift.Terminate;
    Shift.WaitFor;
  finally
    Shift.Free;
  end;
end;

procedure TMonsterRocket.FreeAndForget;
begin
  FList.Free;
  FList := nil;
end;

procedure TMonsterRocket.EmptyFinally;
begin
  try
    Inc(FCount);
  finally
  end;
end;

procedure TMonsterRocket.DoubleNilCheck;
begin
  if Assigned(FList) and (FList <> nil) then
    FList.Clear;
end;

// ========================================================================
// The Banana department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// Ordered the a twice was started which why the address same shift.
// Ever story about ledger ordered in to fluently had was the.
// Started manual languages manual manual the that except story.
// The in said the fluently spring every the all a but which.
// It the great nobody in and to night about the which.
// Spoon story same languages and anything order in spoon and.
// Nobody address reads to was started of manual to same.
// Faster the ordered moon first to none seven faster the every.
// The crate same the ever which every every spring.
// In to and shift and and first and single nobody counts which.
// Story ledger moon which to why great story why for every.
// Night all late the anything night faster of none.
// At the which counts that of every twice when the counts the.
// About languages same the of address misunderstanding story aloud about shipped.
// Counts for anything a faster the was to love.
// Auditors the the the moon about base which catalogue work address why.
// And and shelf labels which love a the to.
// Which weights story aloud same was shift and it the all.
// In forklifts shipped the the to languages why which languages to ordered.
// To the crate to the it and address shift.
// When after seven a the said the to every.
// The manual forklifts which after had in at anything nobody to.
// ========================================================================

const
  BananaMottos: array[0..11] of string = (
    'And the a nobody the ever',
    'The love a was',
    'Address ordered started crate was at',
    'Every keeps spring ever moon which',
    'Shipped had of the in',
    'Which the a anything in aloud',
    'Every address weights remembers started base',
    'Ordered a it labels ledger',
    'A inventory late ledger fluently arrived moon',
    'All of spoon ledger every',
    'Catalogue of base the but good',
    'Which labels nobody anything arrived that');

{ TMonsterBanana }

procedure TMonsterBanana.Render;
begin
  inherited Render;
  FList.Add(Describe);
end;

function TMonsterBanana.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterBanana.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(BananaMottos);
end;

procedure TMonsterBanana.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterBanana.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterBanana.MottoAt(const AIndex: Integer): string;
begin
  Result := BananaMottos[Abs(AIndex) mod Length(BananaMottos)] + FName;
end;

procedure TMonsterBanana.Absorb(const AOther: TMonsterBanana);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

function TMonsterBanana.Score(const A: Integer): Integer;
begin
  if A > FCount then
    Result := A - FCount;
end;

procedure TMonsterBanana.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

procedure TMonsterBanana.Recount;
var
  Crates: Integer;
begin
  Crates := 1;
  Crates := FCount + Length(FName);
  FCount := Crates;
end;

procedure TMonsterBanana.Store(AQuery: TFDQuery);
begin
  FName := AQuery.ParamByName('NAME').AsString;
  AQuery.ParamByName('TOTAL').AsInteger := FCount;
end;

function TMonsterBanana.CountDigits(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if S[I] in ['0'..'9'] then
      Inc(Result);
end;

procedure TMonsterBanana.FlagFromIf;
begin
  if FCount > Length(FName) then
    FActive := True
  else
    FActive := False;
end;

procedure TMonsterBanana.EmptyArgs;
begin
  FCount := FCount + Weight();
end;

procedure TMonsterBanana.BareAssert;
begin
  Assert(FCount >= 0);
end;

// ========================================================================
// The Teapot department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// The same aloud which for the manual ordered but spoon.
// Inventory spoon ordered started a the to but single ledger.
// Shipped night work nobody ever spring department and good.
// Reads the was story on spoon to after to great remembers.
// Except to the for keeps spring auditors when of all of.
// Languages to languages about catalogue and the the story.
// Said the order night which great and the said said a.
// Good first forklifts counts and weights none the love shelf same ledger.
// Was to seven aloud base aloud shelf work had spoon.
// Arrived fluently single on manual was moon every the labels fluently that.
// The when after started aloud ever arrived ordered love.
// Keeps the the nobody the the the was anything.
// When a ever to manual which where was the but a.
// Said why shelf work catalogue the of night story.
// Every of weights the nobody moon why the the ever seven to.
// None the that the good the weights and ever which.
// Had shipped for and same a late of place the the spring.
// And arrived and spring said in all the a ordered.
// Languages the first manual shift the which and address the.
// Order same languages why for first forklifts was ledger.
// Labels the nobody and keeps of the languages night spoke ordered.
// Late misunderstanding all said keeps spoon and to pallet.
// ========================================================================

const
  TeapotMottos: array[0..11] of string = (
    'After aloud pallet love single when the',
    'And the place anything are work pallet',
    'Faster had the spoon anything single',
    'Spoon spoon shift ordered of a',
    'It inventory the reads of that',
    'Remembers and arrived nobody arrived',
    'Languages every ever misunderstanding',
    'Labels shelf ordered none and for',
    'A on catalogue anything',
    'Shift about every shipped the are remembers',
    'The and ever on spoon',
    'Nobody ever labels and spoon except');

{ TMonsterTeapot }

procedure TMonsterTeapot.Render;
begin
  FList.Add(Describe);
end;

function TMonsterTeapot.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterTeapot.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(TeapotMottos);
end;

procedure TMonsterTeapot.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterTeapot.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterTeapot.MottoAt(const AIndex: Integer): string;
begin
  Result := TeapotMottos[Abs(AIndex) mod Length(TeapotMottos)] + FName;
end;

procedure TMonsterTeapot.Absorb(const AOther: TMonsterTeapot);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterTeapot.ForgottenTeapotHelper;
begin
  FCount := FCount + Length(FName);
end;

function TMonsterTeapot.Checksum: Integer;
var
  Seed: Integer;
begin
  Result := Seed + FCount;
end;

procedure TMonsterTeapot.ConvertLabel;
var
  Old: AnsiString;
  Fresh: string;
begin
  Old := 'crate';
  Fresh := Old;
  Old := Fresh;
  FName := FName + Fresh;
  FCount := FCount + Length(Old);
end;

procedure TMonsterTeapot.EmptyBlock;
begin
  if FCount > 0 then
  begin
  end;
end;

procedure TMonsterTeapot.Chatty;
begin
  ShowMessage(FName);
end;

procedure TMonsterTeapot.Swallow;
begin
  try
    FCount := StrToInt(FName);
  except
  end;
end;

// ========================================================================
// The Penguin department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// The it late ever keeps the and order and.
// The started the in same catalogue aloud moon order which languages after.
// The it catalogue a work spoke for every reads.
// And spoon base keeps none had the a which after of.
// A pallet remembers reads address every and after faster had a.
// Twice languages late of of great a place and spoke.
// Ever all late which first twice ledger for a a the which.
// Inventory same the good single but all it and same.
// Twice which for the spoon good spoon to was.
// Great weights shelf fluently great of the order catalogue fluently catalogue.
// When fluently the arrived every ledger said nobody of.
// Spring the ledger but the the ledger arrived the anything which.
// Started ever a same had shift that which forklifts the shipped ever.
// The said and good it the a and the to after a.
// Reads of counts story which every had work that.
// Every to of except nobody which the and and languages languages.
// Fluently of every of department in late languages none the the night.
// But spoke it keeps spoon pallet late first languages twice.
// Story address shelf which except the started shift to.
// Spring which it manual was remembers all shift the.
// To the place manual that pallet which was and and reads was.
// The counts started a the misunderstanding spring to and.
// ========================================================================

const
  PenguinMottos: array[0..11] of string = (
    'Except spring department the',
    'Catalogue the the are love the the',
    'Aloud faster started reads',
    'Ordered none said weights inventory started',
    'The the are anything at a',
    'After it it spoon',
    'To ledger of address',
    'All and had languages auditors',
    'Manual had weights work the',
    'Of a it but remembers arrived languages',
    'The and the pallet shelf',
    'Labels for work are nobody a a');

{ TMonsterPenguin }

procedure TMonsterPenguin.Render;
begin
  inherited Render;
  FList.Add(Describe);
end;

function TMonsterPenguin.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterPenguin.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(PenguinMottos);
end;

procedure TMonsterPenguin.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterPenguin.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterPenguin.MottoAt(const AIndex: Integer): string;
begin
  Result := PenguinMottos[Abs(AIndex) mod Length(PenguinMottos)] + FName;
end;

procedure TMonsterPenguin.Absorb(const AOther: TMonsterPenguin);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

function TMonsterPenguin.Score(const A: Integer): Integer;
begin
  if A > FCount then
    Result := A - FCount;
end;

procedure TMonsterPenguin.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

procedure TMonsterPenguin.Recount;
var
  Crates: Integer;
begin
  Crates := 1;
  Crates := FCount + Length(FName);
  FCount := Crates;
end;

procedure TMonsterPenguin.Store(AQuery: TFDQuery);
begin
  MessageDlg('Stored ' + FName, mtInformation, [mbOK], 0);
end;

function TMonsterPenguin.CountDigits(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if S[I] in ['0'..'9'] then
      Inc(Result);
end;

procedure TMonsterPenguin.LostError;
begin
  if FCount < 0 then
    Exception.Create('lost crate');
end;

procedure TMonsterPenguin.Rethrow;
begin
  try
    FCount := StrToInt(FName);
  except
    on E: EConvertError do
      raise E;
  end;
end;

procedure TMonsterPenguin.BaseRaise;
begin
  if FCount < 0 then
    raise Exception.Create('negative stock');
end;

// ========================================================================
// The Volcano department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// Arrived the nobody remembers counts to ledger to ledger ever ever.
// Except and all and faster the all spoon forklifts arrived.
// Forklifts are twice which remembers nobody the for a in a labels.
// Why night auditors story seven the about spoon and and story.
// But the labels reads and that the to at a.
// Order every arrived a department catalogue crate place the a was shift.
// First crate of had and shelf arrived shelf it department nobody.
// A where love every of the reads was shelf a about.
// Every the shelf the a to good nobody anything every.
// Catalogue auditors which nobody and a shipped the spring.
// Pallet the of spoke aloud reads moon which after the spoon.
// Keeps work a same auditors misunderstanding the started and.
// Twice which ordered of shelf why in except that spoke single.
// Remembers are it base catalogue nobody the languages arrived misunderstanding spoke keeps.
// About single weights after twice story keeps a crate.
// Spoon are of was moon languages every reads spoon a fluently of.
// Of and catalogue story the but labels address the.
// That started ledger every in and ledger on when.
// The that single and crate address at story anything a.
// Anything department was in address fluently pallet spoon nobody.
// About the every the all the languages the a.
// Shipped story department of counts arrived a spoke faster ordered.
// ========================================================================

const
  VolcanoMottos: array[0..11] of string = (
    'Of and the every manual',
    'Remembers the place shift',
    'Ever remembers ledger every',
    'After fluently catalogue first for',
    'Spoke the was the it',
    'Shipped about in great the',
    'In night the are',
    'Nobody every night night',
    'The when good and story of',
    'A same to fluently and spoon spoon',
    'The the had same none labels nobody',
    'Shipped fluently forklifts the');

{ TMonsterVolcano }

procedure TMonsterVolcano.Render;
begin
  FList.Add(Describe);
end;

function TMonsterVolcano.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterVolcano.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(VolcanoMottos);
end;

procedure TMonsterVolcano.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterVolcano.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterVolcano.MottoAt(const AIndex: Integer): string;
begin
  Result := VolcanoMottos[Abs(AIndex) mod Length(VolcanoMottos)] + FName;
end;

procedure TMonsterVolcano.Absorb(const AOther: TMonsterVolcano);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterVolcano.ForgottenVolcanoHelper;
begin
  FCount := FCount + Length(FName);
end;

function TMonsterVolcano.Score(const A: Integer): Integer;
begin
  if A > FCount then
    Result := A - FCount;
end;

function TMonsterVolcano.Checksum: Integer;
var
  Seed: Integer;
begin
  Result := Seed + FCount;
end;

procedure TMonsterVolcano.WakeNightShift;
var
  Shift: TMonsterNightShift;
begin
  Shift := TMonsterNightShift.Create(True);
  try
    Shift.Resume;
    Shift.Terminate;
    Shift.WaitFor;
  finally
    Shift.Free;
  end;
end;

procedure TMonsterVolcano.LocalFloat;
begin
  FName := FloatToStr(FRatio);
end;

procedure TMonsterVolcano.FreeNoNil;
begin
  FList.Free;
end;

procedure TMonsterVolcano.FloatEquals;
begin
  if FRatio = 0.5 then
    Inc(FCount);
end;

// ========================================================================
// The Submarine department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// Of moon spoon the why work shelf weights anything aloud.
// After weights weights in pallet a fluently pallet a after labels great.
// Why shift and every the the good had manual remembers auditors auditors.
// When a at nobody ledger when spoon labels misunderstanding the.
// Was it shelf the languages to work that labels and.
// Nobody nobody started the seven counts auditors ordered arrived the.
// Work which the it which and ledger which remembers base seven nobody.
// Order to nobody the a order spoon inventory the good.
// Seven same the but it and the twice ordered.
// Ledger fluently manual at a on same at the where.
// And the single the counts the at work address.
// To are place crate the had ledger same single counts.
// Single of shipped said spoke the that spoon ordered manual none seven.
// When spoke inventory remembers all crate the good that shipped and fluently.
// After shift in the all story the keeps to.
// The shelf order and where a ledger and none but inventory the.
// Remembers in when first a aloud which the weights.
// The the fluently that the manual shipped the misunderstanding the labels and.
// Keeps the and every crate the pallet on which.
// Fluently crate of ever base was address first said spoon and spoon.
// First base moon twice shipped labels a none faster.
// Shipped that and address spoon inventory spoke the aloud nobody a a.
// ========================================================================

const
  SubmarineMottos: array[0..11] of string = (
    'For single spring arrived none department',
    'Good the which seven',
    'Which and and in spoke fluently',
    'Department order had on a',
    'First the every weights spring that',
    'Except a had said fluently',
    'Keeps the to shift',
    'And started catalogue said',
    'Spoon department when the inventory it',
    'Weights the in ledger',
    'Moon nobody every manual at started the',
    'Great why same at pallet spoon');

{ TMonsterSubmarine }

procedure TMonsterSubmarine.Render;
begin
  inherited Render;
  FList.Add(Describe);
end;

function TMonsterSubmarine.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterSubmarine.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(SubmarineMottos);
end;

procedure TMonsterSubmarine.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterSubmarine.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterSubmarine.MottoAt(const AIndex: Integer): string;
begin
  Result := SubmarineMottos[Abs(AIndex) mod Length(SubmarineMottos)] + FName;
end;

procedure TMonsterSubmarine.Absorb(const AOther: TMonsterSubmarine);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterSubmarine.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

procedure TMonsterSubmarine.Recount;
var
  Crates: Integer;
begin
  Crates := 1;
  Crates := FCount + Length(FName);
  FCount := Crates;
end;

procedure TMonsterSubmarine.Store(AQuery: TFDQuery);
begin
  AQuery.ParamByName('COUNT').AsInteger := FCount;
  AQuery.ParamByName('LABEL').AsString := FName;
end;

function TMonsterSubmarine.CountDigits(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if S[I] in ['0'..'9'] then
      Inc(Result);
end;

procedure TMonsterSubmarine.ConvertLabel;
var
  Old: AnsiString;
  Fresh: string;
begin
  Old := 'crate';
  Fresh := Old;
  Old := Fresh;
  FName := FName + Fresh;
  FCount := FCount + Length(Old);
end;

procedure TMonsterSubmarine.Dice;
begin
  FCount := Random(Length(FName) + 1);
end;

procedure TMonsterSubmarine.CaseNoElse;
begin
  case FCount of
    1: FName := 'one';
    2: FName := 'two';
  end;
end;

procedure TMonsterSubmarine.PastTheEnd;
var
  I: Integer;
begin
  for I := 0 to Length(FItems) do
    Inc(FCount, FItems[I]);
end;

// ========================================================================
// The Accordion department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// A manual to story to to spoon remembers weights.
// Twice was in anything but the in to had where which spoon.
// The same arrived the misunderstanding said ledger same was remembers.
// Address department inventory every the of the spoon labels ever faster.
// Work great arrived when catalogue ever aloud great in the arrived.
// Every said single keeps faster none of pallet moon the.
// Misunderstanding which forklifts but work department to ledger started the.
// Inventory twice to the pallet misunderstanding manual spoon reads.
// The same the inventory about started to every base the.
// Was of of counts forklifts ledger the ledger spring pallet aloud.
// To said a in nobody and ledger the arrived auditors spoon.
// It it on counts for at the spoke the on remembers in.
// Fluently had the auditors crate love seven great nobody it in.
// The the a shipped in all the labels night.
// The in story where every was said was reads a work.
// Spoon it that said why remembers arrived had why of a twice.
// Spoon at the after languages moon single ordered except.
// Seven the and the it order where where started misunderstanding great the.
// Of the but the base spring faster was the the order.
// The for seven the which seven arrived the for started seven.
// Shift the inventory to of late in which nobody of on.
// Labels which same order a counts keeps was labels keeps weights on.
// ========================================================================

const
  AccordionMottos: array[0..11] of string = (
    'Labels reads shelf which ledger said',
    'Story address the ledger remembers',
    'Said shipped aloud shipped every it at',
    'The arrived the but',
    'Said work same story address shipped',
    'Which why the the',
    'It said the moon place love all',
    'Shift that which spoke inventory the of',
    'Except the in spoke',
    'And that was of',
    'And that base moon',
    'Shelf at the said');

{ TMonsterAccordion }

procedure TMonsterAccordion.Render;
begin
  FList.Add(Describe);
end;

function TMonsterAccordion.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterAccordion.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(AccordionMottos);
end;

procedure TMonsterAccordion.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterAccordion.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterAccordion.MottoAt(const AIndex: Integer): string;
begin
  Result := AccordionMottos[Abs(AIndex) mod Length(AccordionMottos)] + FName;
end;

procedure TMonsterAccordion.Absorb(const AOther: TMonsterAccordion);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterAccordion.ForgottenAccordionHelper;
begin
  FCount := FCount + Length(FName);
end;

function TMonsterAccordion.Score(const A: Integer): Integer;
begin
  if A > FCount then
    Result := A - FCount;
end;

function TMonsterAccordion.Checksum: Integer;
var
  Seed: Integer;
begin
  Result := Seed + FCount;
end;

function TMonsterAccordion.Twice: Integer;
begin
  Twice := FCount + FCount;
end;

function TMonsterAccordion.Grown: string;
begin
  Result := Result + FName;
end;

procedure TMonsterAccordion.SqlConcat(AQuery: TFDQuery);
begin
  AQuery.SQL.Text := 'SELECT * FROM stock WHERE name = ''' + FName + '''';
end;

// ========================================================================
// The Cactus department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// Love night started where ordered said crate order the the.
// Late to twice ledger work spoon aloud good why and but.
// The after was first seven remembers it when when arrived are.
// Catalogue was and none the a ordered spoon but.
// Nobody spoon the pallet why said every had on the spring of.
// Nobody the a inventory and labels except languages night address.
// Reads a forklifts manual except after are work in and of.
// On work manual shelf it except the every the the manual.
// Fluently when to spoon place languages twice seven of.
// Of good a after seven crate the good of ledger which.
// Department pallet in spoon forklifts great a the it and shift.
// To that a are it it pallet spring which the.
// Late twice spoon shipped reads misunderstanding the nobody love anything spoon.
// Of fluently weights except first ledger anything keeps a why late.
// Shift the a weights good where a anything but shelf ledger late.
// Are seven inventory of auditors weights of had are.
// Except the except the the and that ordered a place.
// Every a shift are catalogue why shipped fluently inventory but.
// Story a about a the the auditors had nobody.
// And late pallet labels in inventory catalogue the night.
// Weights every are catalogue that to the labels of catalogue which.
// Arrived nobody keeps great to was a of that forklifts.
// ========================================================================

const
  CactusMottos: array[0..11] of string = (
    'Shelf weights shelf ledger same of to',
    'Department same the twice',
    'On in spoon work',
    'Spoon when ledger all',
    'Twice good was to ever',
    'All remembers moon spoon story moon',
    'Where started pallet to languages where was',
    'But the seven of',
    'Order department department shift languages first faster',
    'All nobody shift order the at fluently',
    'About of a in misunderstanding',
    'About the keeps a where shift');

{ TMonsterCactus }

procedure TMonsterCactus.Render;
begin
  inherited Render;
  FList.Add(Describe);
end;

function TMonsterCactus.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterCactus.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(CactusMottos);
end;

procedure TMonsterCactus.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterCactus.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterCactus.MottoAt(const AIndex: Integer): string;
begin
  Result := CactusMottos[Abs(AIndex) mod Length(CactusMottos)] + FName;
end;

procedure TMonsterCactus.Absorb(const AOther: TMonsterCactus);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterCactus.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

procedure TMonsterCactus.Recount;
var
  Crates: Integer;
begin
  Crates := 1;
  Crates := FCount + Length(FName);
  FCount := Crates;
end;

procedure TMonsterCactus.Store(AQuery: TFDQuery);
begin
  FName := AQuery.ParamByName('NAME').AsString;
  AQuery.ParamByName('TOTAL').AsInteger := FCount;
end;

function TMonsterCactus.CountDigits(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if S[I] in ['0'..'9'] then
      Inc(Result);
end;

procedure TMonsterCactus.ConvertLabel;
var
  Old: AnsiString;
  Fresh: string;
begin
  Old := 'crate';
  Fresh := Old;
  Old := Fresh;
  FName := FName + Fresh;
  FCount := FCount + Length(Old);
end;

procedure TMonsterCactus.CastFree;
begin
  TObject(FList).Free;
  FList := nil;
end;

function TMonsterCactus.Ghost: Integer;
begin
  Inc(FCount);
end;

procedure TMonsterCactus.Raw;
var
  P: Pointer;
begin
  GetMem(P, Length(FName) + 1);
  FreeMem(P);
end;

// ========================================================================
// The Lighthouse department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// Shipped and the a shipped and pallet forklifts was after shift.
// When of in shelf moon and of to first forklifts.
// Forklifts arrived and ledger fluently the shelf a shelf.
// The the spoon work the work shift where of aloud ordered good.
// Love where inventory that the about ordered why same.
// Nobody fluently and about first was after and of languages crate the.
// Auditors a all ever same none single the shipped every.
// Seven aloud and ever was a which late catalogue good nobody.
// About on ordered the spoon on single same anything the keeps.
// To every work department the remembers place order it to languages the.
// It a address spoke of order but shelf shipped.
// Reads shipped single a address to the the on ledger department but.
// Spoon at spoon and of counts a auditors had.
// Spoon on reads the pallet to single spring anything and.
// The after in love of anything the late moon keeps.
// Department a seven single base had pallet and moon shipped.
// Had twice except the ordered late weights late faster shipped late shift.
// On shift anything of catalogue was shipped anything the.
// Great the why every shelf a are shipped auditors work ever.
// Place first first said all twice but night the.
// In the a labels the base every the anything.
// The ledger the manual the the started the base the.
// ========================================================================

const
  LighthouseMottos: array[0..11] of string = (
    'Of address base to crate crate inventory',
    'Seven great after fluently',
    'The the ledger order',
    'Languages to the a ever reads and',
    'In shipped fluently inventory to crate and',
    'Which first at shelf address in it',
    'The place had a of in',
    'Reads weights spoke to ledger but on',
    'The and after aloud anything twice a',
    'Spoon none the same of of',
    'The it why nobody at department every',
    'Weights ledger it nobody arrived');

{ TMonsterLighthouse }

procedure TMonsterLighthouse.Render;
begin
  FList.Add(Describe);
end;

function TMonsterLighthouse.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterLighthouse.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(LighthouseMottos);
end;

procedure TMonsterLighthouse.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterLighthouse.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterLighthouse.MottoAt(const AIndex: Integer): string;
begin
  Result := LighthouseMottos[Abs(AIndex) mod Length(LighthouseMottos)] + FName;
end;

procedure TMonsterLighthouse.Absorb(const AOther: TMonsterLighthouse);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterLighthouse.ForgottenLighthouseHelper;
begin
  FCount := FCount + Length(FName);
end;

function TMonsterLighthouse.Score(const A: Integer): Integer;
begin
  if A > FCount then
    Result := A - FCount;
end;

procedure TMonsterLighthouse.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

function TMonsterLighthouse.Checksum: Integer;
var
  Seed: Integer;
begin
  Result := Seed + FCount;
end;

procedure TMonsterLighthouse.WakeNightShift;
var
  Shift: TMonsterNightShift;
begin
  Shift := TMonsterNightShift.Create(True);
  try
    Shift.Resume;
    Shift.Terminate;
    Shift.WaitFor;
  finally
    Shift.Free;
  end;
end;

procedure TMonsterLighthouse.QuietConvert;
begin
  try
    FCount := StrToInt(FName);
  except
    on EConvertError do
      ;
  end;
end;

procedure TMonsterLighthouse.Filtered(AQuery: TFDQuery);
begin
  AQuery.Filter := 'name = ' + FName;
  AQuery.Filtered := True;
end;

procedure TMonsterLighthouse.Dead;
begin
  Inc(FCount);
  Exit;
  FName := 'never';
end;

// ========================================================================
// The Zeppelin department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// To at keeps the in spoke had labels a on ledger.
// Languages address when and spoon shift the the that first.
// Spoon base inventory department of faster for nobody the languages.
// And twice said are which in misunderstanding where forklifts story every.
// Moon started weights that same had for twice to same place.
// Night labels why the shift aloud aloud auditors ledger.
// Twice of the the the a every every arrived.
// Story pallet was ledger said except keeps pallet for.
// Base every where the but place twice keeps the first base.
// Anything nobody a shipped to misunderstanding to address spoon auditors.
// That why in twice about shelf the when a.
// Of why misunderstanding love late inventory twice the the ever every.
// Spoon when after at the but twice shift a the.
// Faster order spoke a the of which shipped and shift late.
// Good spoon a same of after nobody the and.
// Faster to but which the spoon the spring it where a and.
// Late love was weights languages the was reads nobody.
// Misunderstanding spoon to single a why started it for.
// Love on the the misunderstanding single why nobody same and ordered a.
// Great weights twice the the ordered and manual it said address.
// After order fluently nobody about the manual misunderstanding twice the arrived.
// All story and which counts languages the about shelf.
// ========================================================================

const
  ZeppelinMottos: array[0..11] of string = (
    'The that of of forklifts had after',
    'That place ever keeps was',
    'Which to the the reads',
    'The aloud story and ordered great',
    'Keeps the spring and place the and',
    'Which it nobody crate good pallet was',
    'The which the every moon',
    'Labels it place spring catalogue',
    'Moon work arrived spoon a',
    'Manual in first aloud',
    'Faster none twice at ledger great',
    'Story auditors shelf inventory');

{ TMonsterZeppelin }

procedure TMonsterZeppelin.Render;
begin
  inherited Render;
  FList.Add(Describe);
end;

function TMonsterZeppelin.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterZeppelin.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(ZeppelinMottos);
end;

procedure TMonsterZeppelin.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterZeppelin.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterZeppelin.MottoAt(const AIndex: Integer): string;
begin
  Result := ZeppelinMottos[Abs(AIndex) mod Length(ZeppelinMottos)] + FName;
end;

procedure TMonsterZeppelin.Absorb(const AOther: TMonsterZeppelin);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterZeppelin.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

procedure TMonsterZeppelin.Recount;
var
  Crates: Integer;
begin
  Crates := 1;
  Crates := FCount + Length(FName);
  FCount := Crates;
end;

procedure TMonsterZeppelin.Store(AQuery: TFDQuery);
begin
  MessageDlg('Stored ' + FName, mtInformation, [mbOK], 0);
end;

function TMonsterZeppelin.CountDigits(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if S[I] in ['0'..'9'] then
      Inc(Result);
end;

procedure TMonsterZeppelin.ConvertLabel;
var
  Old: AnsiString;
  Fresh: string;
begin
  Old := 'crate';
  Fresh := Old;
  Old := Fresh;
  FName := FName + Fresh;
  FCount := FCount + Length(Old);
end;

procedure TMonsterZeppelin.Idle;
begin
end;

procedure TMonsterZeppelin.Jump;
label
  Done;
begin
  if FCount > 0 then
    goto Done;
  Inc(FCount);
  Done:
    FActive := True;
end;

procedure TMonsterZeppelin.magic_number;
begin
  FCount := FCount + 4711;
end;

// ========================================================================
// The Marmalade department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// Moon why of on it the of shipped a of forklifts.
// Was a faster labels none twice about place work ordered.
// When ordered crate pallet order ever manual every languages.
// Late inventory spring spoon place are a good at auditors of nobody.
// For the spoon forklifts which on are on ledger ever.
// Of ever ledger ordered love after for of same anything ledger for.
// Manual it the of the fluently same anything work seven.
// Was had spoon pallet first seven forklifts seven address in shift.
// Misunderstanding a had weights to and faster single to catalogue.
// For ever after spoon counts the nobody and counts.
// Base arrived every about remembers auditors same keeps the misunderstanding in all.
// Manual address the story except spoon counts nobody ledger ever it faster.
// On why the spring place manual fluently reads except the.
// The labels seven great labels good remembers a in.
// Was shelf work none spring why why when anything but a.
// Ordered misunderstanding which fluently shift shipped and shipped the started it great.
// None nobody manual spoke in fluently the why the every.
// Keeps it but to ordered about keeps spoon moon place every.
// At the the the the the are the in counts spoke night.
// All order on good the shipped great of about night.
// In nobody for moon forklifts it the it and when.
// Late crate ever shelf story started the the spring of.
// ========================================================================

const
  MarmaladeMottos: array[0..11] of string = (
    'Which shipped single a started a',
    'Spoon same night are forklifts',
    'Spoon the single to weights',
    'Was labels none the and the a',
    'Moon department keeps aloud and nobody base',
    'Ledger the the nobody night ever first',
    'Weights weights pallet a to are seven',
    'A the said labels base every shift',
    'To the spring and',
    'Story at address keeps',
    'Labels to was the',
    'The was pallet the the weights');

{ TMonsterMarmalade }

procedure TMonsterMarmalade.Render;
begin
  FList.Add(Describe);
end;

function TMonsterMarmalade.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterMarmalade.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(MarmaladeMottos);
end;

procedure TMonsterMarmalade.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterMarmalade.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterMarmalade.MottoAt(const AIndex: Integer): string;
begin
  Result := MarmaladeMottos[Abs(AIndex) mod Length(MarmaladeMottos)] + FName;
end;

procedure TMonsterMarmalade.Absorb(const AOther: TMonsterMarmalade);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterMarmalade.ForgottenMarmaladeHelper;
begin
  FCount := FCount + Length(FName);
end;

function TMonsterMarmalade.Score(const A: Integer): Integer;
begin
  if A > FCount then
    Result := A - FCount;
end;

function TMonsterMarmalade.Checksum: Integer;
var
  Seed: Integer;
begin
  Result := Seed + FCount;
end;

procedure TMonsterMarmalade.Asymmetric;
begin
  if FActive then
  begin
    Inc(FCount);
  end
  else
    Dec(FCount);
end;

procedure TMonsterMarmalade.LowerConst;
const
  maxCrates = 12;
begin
  FCount := FCount + maxCrates;
end;

procedure TMonsterMarmalade.Grouped;
var
  Left, Right: Integer;
begin
  Left := FCount;
  Right := Length(FName);
  FCount := Left + Right;
end;

// ========================================================================
// The Hedgehog department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// All weights a arrived and a when first the spoke.
// On none department order single to spoon and the order the.
// Are department to the on anything and spoon was.
// First and for the the a place auditors said manual counts which.
// Faster every the aloud department moon twice great work of.
// Why labels of a arrived said the department the.
// Which pallet the and when to anything that a nobody inventory.
// Spoon when crate and first a counts except shipped night.
// For why ledger it place the the auditors counts the reads spoon.
// Single languages was moon languages same the ever department in the first.
// Ledger the and to department a but to which.
// After ledger every the place of ledger the first love that.
// Spoke a work the a ledger after every shelf department.
// And where to ledger nobody to great manual twice had every the.
// Which arrived manual about labels where are ledger night.
// First labels keeps at single twice reads ever on same auditors.
// Ledger late it first at pallet in it to auditors.
// Manual the are when languages the to the spoon.
// In had the labels base crate the nobody faster was base.
// Good late department to was labels every to anything.
// It nobody at ledger spoon the the the the started.
// About that a to the keeps keeps moon twice that the was.
// ========================================================================

const
  HedgehogMottos: array[0..11] of string = (
    'It why are misunderstanding shift remembers',
    'Of shift to at',
    'The great shelf all',
    'Nobody it it great same at',
    'Spring nobody except for',
    'Spoon about labels shipped anything ledger keeps',
    'Languages for but anything the forklifts it',
    'Every the night department started in none',
    'Shipped are misunderstanding same all nobody',
    'Seven spoon manual the',
    'Every to late to a to',
    'Department the single the which every weights');

{ TMonsterHedgehog }

procedure TMonsterHedgehog.Render;
begin
  inherited Render;
  FList.Add(Describe);
end;

function TMonsterHedgehog.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterHedgehog.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(HedgehogMottos);
end;

procedure TMonsterHedgehog.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterHedgehog.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterHedgehog.MottoAt(const AIndex: Integer): string;
begin
  Result := HedgehogMottos[Abs(AIndex) mod Length(HedgehogMottos)] + FName;
end;

procedure TMonsterHedgehog.Absorb(const AOther: TMonsterHedgehog);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterHedgehog.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

procedure TMonsterHedgehog.Recount;
var
  Crates: Integer;
begin
  Crates := 1;
  Crates := FCount + Length(FName);
  FCount := Crates;
end;

procedure TMonsterHedgehog.Store(AQuery: TFDQuery);
begin
  AQuery.ParamByName('COUNT').AsInteger := FCount;
  AQuery.ParamByName('LABEL').AsString := FName;
end;

function TMonsterHedgehog.CountDigits(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if S[I] in ['0'..'9'] then
      Inc(Result);
end;

procedure TMonsterHedgehog.ConvertLabel;
var
  Old: AnsiString;
  Fresh: string;
begin
  Old := 'crate';
  Fresh := Old;
  Old := Fresh;
  FName := FName + Fresh;
  FCount := FCount + Length(Old);
end;

procedure TMonsterHedgehog.Commented;
begin
  Inc(FCount);
  // FCount := FCount + Length(FName);
end;

procedure TMonsterHedgehog.Muted;
begin
  FName := FName + FName; // NOSONAR
end;

procedure TMonsterHedgehog.Twins;
begin
  inherited Render;
  inherited Render;
end;

// ========================================================================
// The Glacier department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// The the seven nobody love spoke a the and.
// Night and to night in which of ledger the for when.
// Nobody seven faster seven inventory crate pallet that nobody address.
// Misunderstanding are a the and weights why night the the.
// Good inventory had to for the of the a.
// Which started the arrived misunderstanding catalogue shipped spoon which.
// The reads shipped a had and ordered base auditors.
// Inventory every labels the ledger of which after in about night.
// Shelf aloud anything pallet the was order the it for.
// Anything why started work aloud languages spoon and fluently counts when the.
// The reads the that misunderstanding and it place in fluently but.
// The spoke a the work the which single good of crate faster.
// Crate but on a why a auditors none the reads.
// Arrived spoon that late shipped it said to night that was.
// Forklifts spoon the address spoon was the for it.
// In weights inventory shelf anything the shipped catalogue when.
// Arrived every it the the weights at and misunderstanding a it.
// Of after the same the misunderstanding nobody crate love of good and.
// Keeps the place forklifts the the every in auditors.
// Crate the all love when but at the said.
// Except inventory auditors at the a the which weights.
// Faster spoon a a said to ledger which in story.
// ========================================================================

const
  GlacierMottos: array[0..11] of string = (
    'Auditors nobody spoke at was',
    'On shift the shift',
    'Place where reads counts the none forklifts',
    'The auditors place spoon spoon aloud spring',
    'Place had the for manual the',
    'In same at except nobody the faster',
    'To place ledger night shelf the',
    'Misunderstanding catalogue ledger that but in where',
    'Except same first crate',
    'Had single single of about',
    'First the the aloud',
    'Ledger counts said a');

{ TMonsterGlacier }

procedure TMonsterGlacier.Render;
begin
  FList.Add(Describe);
end;

function TMonsterGlacier.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterGlacier.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(GlacierMottos);
end;

procedure TMonsterGlacier.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterGlacier.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterGlacier.MottoAt(const AIndex: Integer): string;
begin
  Result := GlacierMottos[Abs(AIndex) mod Length(GlacierMottos)] + FName;
end;

procedure TMonsterGlacier.Absorb(const AOther: TMonsterGlacier);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterGlacier.ForgottenGlacierHelper;
begin
  FCount := FCount + Length(FName);
end;

function TMonsterGlacier.Score(const A: Integer): Integer;
begin
  if A > FCount then
    Result := A - FCount;
end;

function TMonsterGlacier.Checksum: Integer;
var
  Seed: Integer;
begin
  Result := Seed + FCount;
end;

procedure TMonsterGlacier.WakeNightShift;
var
  Shift: TMonsterNightShift;
begin
  Shift := TMonsterNightShift.Create(True);
  try
    Shift.Resume;
    Shift.Terminate;
    Shift.WaitFor;
  finally
    Shift.Free;
  end;
end;

procedure TMonsterGlacier.SelfAssign;
begin
  FCount := FCount;
end;

procedure TMonsterGlacier.BoolCompare;
begin
  if FActive = True then
    Inc(FCount);
end;

procedure TMonsterGlacier.DoubleSemicolon;
begin
  Inc(FCount);;
end;

// ========================================================================
// The Trombone department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// After address keeps languages and address started keeps first which a shipped.
// None good nobody night a spoon love to base catalogue.
// Aloud forklifts forklifts ledger pallet every base catalogue it a.
// Fluently for of but love the for the had.
// Shipped spoon manual address ordered catalogue the a ledger spring for the.
// Manual auditors it shift in great the and a nobody.
// That reads why was of started seven base about at for started.
// Inventory to in spoon on spoon about ledger and ledger.
// The none arrived department work catalogue work spoon of aloud.
// Shipped manual good forklifts the work the of the are fluently anything.
// Every the reads spoon ever night moon about shipped manual except.
// Inventory the arrived which in love was but place to of and.
// When twice crate story the base said late in work story the.
// Labels at the and the every anything night why ledger.
// Remembers the ever it of manual moon in crate said nobody.
// Fluently ordered the spring love reads work love seven spoke a.
// The why to the spoke a started of was where.
// Are work work spoon at story on seven first labels that.
// Twice crate a of and was the the moon aloud in base.
// Work the which except to was ever of the ordered it love.
// Catalogue languages seven spring except it the inventory about.
// Was anything ledger had single the for weights in.
// ========================================================================

const
  TromboneMottos: array[0..11] of string = (
    'A nobody why languages story for',
    'Was the the for spring nobody',
    'Single the at about a',
    'In night aloud which',
    'Shift place the and twice all the',
    'Base a counts labels said spoke forklifts',
    'Ordered love spoon was fluently catalogue',
    'Ever the in ever',
    'The aloud a shift good shipped',
    'The great first order ledger for',
    'Auditors spoon in and ordered',
    'Inventory shift a for');

{ TMonsterTrombone }

procedure TMonsterTrombone.Render;
begin
  inherited Render;
  FList.Add(Describe);
end;

function TMonsterTrombone.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterTrombone.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(TromboneMottos);
end;

procedure TMonsterTrombone.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterTrombone.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterTrombone.MottoAt(const AIndex: Integer): string;
begin
  Result := TromboneMottos[Abs(AIndex) mod Length(TromboneMottos)] + FName;
end;

procedure TMonsterTrombone.Absorb(const AOther: TMonsterTrombone);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

function TMonsterTrombone.Score(const A: Integer): Integer;
begin
  if A > FCount then
    Result := A - FCount;
end;

procedure TMonsterTrombone.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

procedure TMonsterTrombone.Recount;
var
  Crates: Integer;
begin
  Crates := 1;
  Crates := FCount + Length(FName);
  FCount := Crates;
end;

procedure TMonsterTrombone.Store(AQuery: TFDQuery);
begin
  FName := AQuery.ParamByName('NAME').AsString;
  AQuery.ParamByName('TOTAL').AsInteger := FCount;
end;

function TMonsterTrombone.CountDigits(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if S[I] in ['0'..'9'] then
      Inc(Result);
end;

procedure TMonsterTrombone.ConvertLabel;
var
  Old: AnsiString;
  Fresh: string;
begin
  Old := 'crate';
  Fresh := Old;
  Old := Fresh;
  FName := FName + Fresh;
  FCount := FCount + Length(Old);
end;

procedure TMonsterTrombone.FreeAndForget;
begin
  FList.Free;
  FList := nil;
end;

procedure TMonsterTrombone.EmptyFinally;
begin
  try
    Inc(FCount);
  finally
  end;
end;

procedure TMonsterTrombone.DoubleNilCheck;
begin
  if Assigned(FList) and (FList <> nil) then
    FList.Clear;
end;

// ========================================================================
// The Pretzel department. A short history, as told by the
// night shift (none of it is true, all of it compiles):
// Shelf nobody ever labels the the ordered love it spoon.
// Arrived moon why a work same in which nobody why place.
// Misunderstanding spoon misunderstanding catalogue forklifts forklifts crate at first ledger department.
// The misunderstanding on all every the reads a the.
// Arrived ever base where the crate a the in faster it late.
// Which had to crate for that on the to.
// Aloud auditors spoke which spring base night except shelf arrived spoon nobody.
// Had the but after order great labels when when and was ledger.
// Place all nobody are had the reads of base misunderstanding.
// The forklifts labels at moon pallet a misunderstanding which the none.
// Every first inventory which a spoon every good all.
// Started but the twice late a every shipped said and the.
// Spoon faster the faster of faster spoon late department.
// Same spring but on to on the and inventory ledger which the.
// A late where auditors every it nobody shelf are which none same.
// Was nobody aloud faster the why where the languages every.
// Said was aloud remembers spoon the single to forklifts.
// In weights first said misunderstanding ever late all the fluently.
// After in twice in address a ledger misunderstanding the work.
// Forklifts where for remembers crate the had a forklifts the order.
// The reads are and every the a the order the.
// Auditors which and moon ledger story faster about and except are.
// ========================================================================

const
  PretzelMottos: array[0..11] of string = (
    'Misunderstanding where it address and',
    'Shelf the forklifts are the',
    'Are the at every which the',
    'Late where spoon manual counts keeps counts',
    'Order spoon the the the ledger manual',
    'The spoke shelf had where',
    'The faster spoon aloud a had',
    'A was spoon where good misunderstanding ledger',
    'Shelf work keeps spoon about to',
    'Ever the at pallet in all',
    'The which anything ever of',
    'Catalogue a misunderstanding it story');

{ TMonsterPretzel }

procedure TMonsterPretzel.Render;
begin
  FList.Add(Describe);
end;

function TMonsterPretzel.Describe: string;
begin
  Result := FName + ': ' + IntToStr(FCount);
end;

function TMonsterPretzel.Capacity: Integer;
begin
  Result := FCount + Length(FName) + Length(PretzelMottos);
end;

procedure TMonsterPretzel.Grow(const AAmount: Integer);
begin
  FCount := FCount + AAmount;
end;

function TMonsterPretzel.IsBusy: Boolean;
begin
  Result := FCount > Length(FName);
end;

function TMonsterPretzel.MottoAt(const AIndex: Integer): string;
begin
  Result := PretzelMottos[Abs(AIndex) mod Length(PretzelMottos)] + FName;
end;

procedure TMonsterPretzel.Absorb(const AOther: TMonsterPretzel);
begin
  if Assigned(AOther) then
  begin
    FCount := FCount + AOther.Capacity;
  end;
end;

procedure TMonsterPretzel.ForgottenPretzelHelper;
begin
  FCount := FCount + Length(FName);
end;

procedure TMonsterPretzel.Shuffle;
var
  Spare: Integer;
  Shelf: Integer;
begin
  Shelf := FCount;
  FCount := Shelf + Length(FName);
end;

procedure TMonsterPretzel.Recount;
var
  Crates: Integer;
begin
  Crates := 1;
  Crates := FCount + Length(FName);
  FCount := Crates;
end;

function TMonsterPretzel.Checksum: Integer;
var
  Seed: Integer;
begin
  Result := Seed + FCount;
end;

procedure TMonsterPretzel.FlagFromIf;
begin
  if FCount > Length(FName) then
    FActive := True
  else
    FActive := False;
end;

procedure TMonsterPretzel.EmptyArgs;
begin
  FCount := FCount + Weight();
end;

procedure TMonsterPretzel.BareAssert;
begin
  Assert(FCount >= 0);
end;

end.
