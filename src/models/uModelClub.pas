unit uModelClub;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fgl,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelStaff, uModelTactics, uModelFinance;

type
  { Facility category identifier for upgrades and maintenance }
  TClubFacilityType = (cfTraining, cfAcademy, cfMedical);

  { Core Club Entity aligned with SQLite `clubs` table.
    Owns its TClubTactics instance; holds non-owning cached references to its
    Squad and Staff (master ownership resides in TGameState). }
  TClub = class
  public
    // Identity & Visuals
    Id: Integer;
    LeagueId: Integer;
    Name: string;
    ShortName: string;
    PrimaryColorHex: string;
    SecondaryColorHex: string;
    Reputation: Byte;                // 1..100

    // Stadium
    StadiumName: string;
    StadiumCapacity: Integer;

    // Three Separate Financial Pockets
    CashBalance: Int64;
    TransferBudget: Int64;
    WageBudgetWeekly: Integer;

    // Facilities (1..5)
    TrainingFacilityLvl: Byte;
    AcademyFacilityLvl: Byte;
    MedicalFacilityLvl: Byte;

    // AI & Board Context
    AIArchetype: TAIArchetype;
    BoardTargetRank: Byte;
    IsUserClub: Boolean;

    // Owned Tactical Configuration
    Tactics: TClubTactics;

    // Non-owning cached views populated by GameState for fast UI & Engine access
    Squad: TPlayerList;
    Staff: TStaffList;

    constructor Create;
    destructor Destroy; override;

    // Cached Roster & Staff Lookups
    function FindPlayerById(APlayerId: Integer): TPlayer;
    function GetStaffByRole(ARole: TStaffRole): TStaff;
    function GetSquadCount: Integer; inline;
    function GetAvailablePlayerCount: Integer;
    function GetInjuredCount: Integer;

    // Squad Aggregate Metrics (Used in Tactics Footer, AI & Scouting)
    function GetAverageSquadAge: Single;
    function GetAverageSquadCondition: Single;
    function GetAverageSquadOverall: Byte;
    function GetStartingXIOverall: Byte;

    // Economy, Wages & Facility Helpers
    function GetSquadWeeklyWages: Integer;
    function GetStaffWeeklyWages: Integer;
    function GetTotalWeeklyWages: Integer; inline;
    function GetWageBudgetRemaining: Integer; inline;
    function GetWeeklyFacilityUpkeep: Integer; inline;
    function GetOperationalReserve: Int64; inline;
    function GetSpendableCash: Int64; inline;
    function CanAffordTransfer(AFee: Int64): Boolean; inline;
    function CanAffordWeeklyWage(AExtraWage: Integer): Boolean; inline;

    // State Mutators
    procedure AdjustCash(ADelta: Int64); inline;
    procedure AdjustTransferBudget(ADelta: Int64); inline;
    procedure AdjustReputation(ADelta: Integer); inline;
    function GetFacilityLevel(AFacility: TClubFacilityType): Byte;
    function GetFacilityUpgradeCost(AFacility: TClubFacilityType): Int64;
    function CanUpgradeFacility(AFacility: TClubFacilityType): Boolean;
    function ApplyFacilityUpgrade(AFacility: TClubFacilityType): Boolean;
  end;

  { Owning container for club instances }
  TClubList = specialize TFPGObjectList<TClub>;

  { Lightweight non-owning array for sorting/filtering }
  TClubArray = array of TClub;

implementation

uses
  uConfigManager;

{ TClub }

constructor TClub.Create;
begin
  inherited Create;
  Id := 0;
  LeagueId := 0;
  Name := '';
  ShortName := '';
  PrimaryColorHex := '#22406E';
  SecondaryColorHex := '#E8A838';
  Reputation := 50;

  StadiumName := 'City Ground';
  StadiumCapacity := 15000;

  CashBalance := 2000000;
  TransferBudget := 500000;
  WageBudgetWeekly := 35000;

  TrainingFacilityLvl := 2;
  AcademyFacilityLvl := 2;
  MedicalFacilityLvl := 2;

  AIArchetype := aiBalanced;
  BoardTargetRank := 8;
  IsUserClub := False;

  Tactics := TClubTactics.Create;
  // Non-owning lists: FreeObjects = False to prevent double-free with GameState
  Squad := TPlayerList.Create(False);
  Staff := TStaffList.Create(False);
end;

destructor TClub.Destroy;
begin
  FreeAndNil(Staff);
  FreeAndNil(Squad);
  FreeAndNil(Tactics);
  inherited Destroy;
end;

function TClub.FindPlayerById(APlayerId: Integer): TPlayer;
var
  I: Integer;
begin
  if APlayerId <= 0 then
    Exit(nil);

  for I := 0 to Squad.Count - 1 do
    if Squad[I].Id = APlayerId then
      Exit(Squad[I]);

  Result := nil;
end;

function TClub.GetStaffByRole(ARole: TStaffRole): TStaff;
var
  I: Integer;
begin
  for I := 0 to Staff.Count - 1 do
    if Staff[I].Role = ARole then
      Exit(Staff[I]);

  Result := nil;
end;

function TClub.GetSquadCount: Integer;
begin
  Result := Squad.Count;
end;

function TClub.GetAvailablePlayerCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Squad.Count - 1 do
    if Squad[I].IsAvailableForMatch then
      Inc(Result);
end;

function TClub.GetInjuredCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Squad.Count - 1 do
    if Squad[I].IsInjured then
      Inc(Result);
end;

function TClub.GetAverageSquadAge: Single;
var
  I, TotalAge: Integer;
begin
  if Squad.Count = 0 then
    Exit(0.0);

  TotalAge := 0;
  for I := 0 to Squad.Count - 1 do
    Inc(TotalAge, Squad[I].Age);

  Result := TotalAge / Squad.Count;
end;

function TClub.GetAverageSquadCondition: Single;
var
  I: Integer;
  TotalCond: Double;
begin
  if Squad.Count = 0 then
    Exit(0.0);

  TotalCond := 0.0;
  for I := 0 to Squad.Count - 1 do
    TotalCond := TotalCond + Squad[I].Condition;

  Result := Single(TotalCond / Squad.Count);
end;

function TClub.GetAverageSquadOverall: Byte;
var
  I, TotalOvr: Integer;
begin
  if Squad.Count = 0 then
    Exit(0);

  TotalOvr := 0;
  for I := 0 to Squad.Count - 1 do
    Inc(TotalOvr, Squad[I].GetOverallRating);

  Result := Byte(Round(TotalOvr / Squad.Count));
end;

function TClub.GetStartingXIOverall: Byte;
var
  I, Count, TotalOvr: Integer;
  P: TPlayer;
begin
  Count := 0;
  TotalOvr := 0;
  for I := 1 to STARTING_XI_COUNT do
  begin
    P := FindPlayerById(Tactics.Slots[I].PlayerId);
    if P <> nil then
    begin
      Inc(TotalOvr, P.GetOverallRating);
      Inc(Count);
    end;
  end;

  if Count = 0 then
    Result := GetAverageSquadOverall
  else
    Result := Byte(Round(TotalOvr / Count));
end;

function TClub.GetSquadWeeklyWages: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Squad.Count - 1 do
    Inc(Result, Squad[I].WageWeekly);
end;

function TClub.GetStaffWeeklyWages: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Staff.Count - 1 do
    Inc(Result, Staff[I].WageWeekly);
end;

function TClub.GetTotalWeeklyWages: Integer;
begin
  Result := GetSquadWeeklyWages + GetStaffWeeklyWages;
end;

function TClub.GetWageBudgetRemaining: Integer;
begin
  Result := WageBudgetWeekly - GetTotalWeeklyWages;
end;

function TClub.GetWeeklyFacilityUpkeep: Integer;
begin
  Result := CalcWeeklyFacilityUpkeep(
    TrainingFacilityLvl,
    AcademyFacilityLvl,
    MedicalFacilityLvl
  );
end;

function TClub.GetOperationalReserve: Int64;
begin
  if CashBalance <= 0 then
    Exit(0);
  Result := Round(CashBalance * ConfigManager.LeagueRules.BoardReserveRatio);
end;

function TClub.GetSpendableCash: Int64;
begin
  Result := CashBalance - GetOperationalReserve;
  if Result < 0 then
    Result := 0;
end;

function TClub.CanAffordTransfer(AFee: Int64): Boolean;
begin
  Result := (AFee <= TransferBudget) and (AFee <= GetSpendableCash);
end;

function TClub.CanAffordWeeklyWage(AExtraWage: Integer): Boolean;
begin
  Result := (GetTotalWeeklyWages + AExtraWage) <= WageBudgetWeekly;
end;

procedure TClub.AdjustCash(ADelta: Int64);
begin
  Inc(CashBalance, ADelta);
end;

procedure TClub.AdjustTransferBudget(ADelta: Int64);
begin
  Inc(TransferBudget, ADelta);
  if TransferBudget < 0 then
    TransferBudget := 0;
end;

procedure TClub.AdjustReputation(ADelta: Integer);
begin
  Reputation := Byte(ClampInt(Integer(Reputation) + ADelta, 1, 100));
end;

function TClub.GetFacilityLevel(AFacility: TClubFacilityType): Byte;
begin
  case AFacility of
    cfTraining: Result := TrainingFacilityLvl;
    cfAcademy:  Result := AcademyFacilityLvl;
    cfMedical:  Result := MedicalFacilityLvl;
  else
    Result := 1;
  end;
end;

function TClub.GetFacilityUpgradeCost(AFacility: TClubFacilityType): Int64;
const
  // Cost to upgrade FROM level 1->2, 2->3, 3->4, 4->5
  UPGRADE_COSTS: array[1..4] of Int64 = (450000, 1100000, 2400000, 4800000);
var
  CurLvl: Byte;
begin
  CurLvl := GetFacilityLevel(AFacility);
  if CurLvl >= FACILITY_MAX_LEVEL then
    Exit(0);
  Result := UPGRADE_COSTS[ClampInt(CurLvl, 1, 4)];
end;

function TClub.CanUpgradeFacility(AFacility: TClubFacilityType): Boolean;
var
  Cost: Int64;
begin
  if GetFacilityLevel(AFacility) >= FACILITY_MAX_LEVEL then
    Exit(False);
  Cost := GetFacilityUpgradeCost(AFacility);
  Result := (Cost > 0) and (GetSpendableCash >= Cost);
end;

function TClub.ApplyFacilityUpgrade(AFacility: TClubFacilityType): Boolean;
var
  Cost: Int64;
begin
  if not CanUpgradeFacility(AFacility) then
    Exit(False);

  Cost := GetFacilityUpgradeCost(AFacility);
  AdjustCash(-Cost);

  case AFacility of
    cfTraining: Inc(TrainingFacilityLvl);
    cfAcademy:  Inc(AcademyFacilityLvl);
    cfMedical:  Inc(MedicalFacilityLvl);
  end;

  Result := True;
end;

end.

