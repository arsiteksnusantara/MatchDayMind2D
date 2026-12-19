unit uEconomyEngine;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG,
  uModelClub, uModelLeague, uModelFixture, uModelFinance, uModelInbox,
  uGameState, uLeagueTableEngine;

type
  { Upgradeable club infrastructure category }
  TFacilityType = (ftTraining, ftAcademy, ftMedical);

  { Stack-allocated weekly finance tick summary for UI & notifications }
  TClubWeeklyFinanceReport = record
    ClubId: Integer;
    WageExpense: Int64;
    UpkeepExpense: Int64;
    SponsorIncome: Int64;
    NetDelta: Int64;
    NewCashBalance: Int64;
    IsInDebt: Boolean;

    procedure Clear; inline;
  end;

  { Stack-allocated end-of-season financial settlement summary }
  TSeasonFinanceSummary = record
    ClubId: Integer;
    LeagueRank: Byte;
    PrizeMoney: Int64;
    TVPayout: Int64;
    TotalPayout: Int64;
    NewTransferBudget: Int64;
    NewWageBudgetWeekly: Integer;

    procedure Clear; inline;
  end;

  { High-efficiency Club Economy & Financial Simulation Engine.
    Manages weekly cashflow, matchday gate receipts, transfer settlements,
    facility upgrades, budget reallocation, and end-of-season prize payouts. }
  TEconomyEngine = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class function FacilityDisplayName(AFacility: TFacilityType): string; inline;
    class procedure PostTransaction(AState: TGameState; AClub: TClub;
      const ACategoryCode, ADescription: string; AAmount: Int64);
    class procedure NotifyUserFinanceAlert(AState: TGameState; AClub: TClub;
      const ASubject, ABody: string);
  public
    // Direct Ledger Mutation
    class function ApplyTransaction(AClub: TClub;
      const ACategoryCode, ADescription: string; AAmount: Int64;
      AState: TGameState = nil): Boolean;

    // Weekly Cashflow Cycle
    class function CalcWeeklySponsorIncome(AClub: TClub; ALeague: TLeague): Int64; inline;
    class function ProcessClubWeeklyFinances(AClub: TClub;
      AState: TGameState = nil): TClubWeeklyFinanceReport;
    class procedure ProcessAllClubsWeeklyFinances(AState: TGameState = nil);

    // Matchday Revenue
    class function ProcessMatchdayRevenue(AFixture: TFixture;
      AState: TGameState = nil): Int64;

    // Transfer & Wage Solvency
    class function CanAffordTransfer(AClub: TClub; AFee: Int64;
      ANewWeeklyWage: Integer): Boolean; inline;
    class function SettleTransferFee(ABuyingClub, ASellingClub: TClub;
      AFee: Int64; const APlayerName: string; AState: TGameState = nil): Boolean;

    // Facility Infrastructure Upgrades (Levels 1..5)
    class function GetFacilityLevel(AClub: TClub; AFacility: TFacilityType): Byte; inline;
    class function GetFacilityUpgradeCost(ACurrentLevel: Byte): Int64; inline;
    class function GetFacilityWeeklyUpkeep(ALevel: Byte): Int64; inline;
    class function CanUpgradeFacility(AClub: TClub; AFacility: TFacilityType;
      out ACost: Int64): Boolean;
    class function UpgradeFacility(AClub: TClub; AFacility: TFacilityType;
      out AErrorMsg: string; AState: TGameState = nil): Boolean;

    // Budget Slider Reallocation (Transfer <-> Weekly Wage Budget)
    class function ReallocateBudget(AClub: TClub; ATransferDelta: Int64;
      AState: TGameState = nil): Boolean;

    // End-of-Season Payouts & Next-Season Budget Allocation
    class procedure RecalculateSeasonBudgets(AClub: TClub; ALeague: TLeague);
    class function ProcessClubSeasonEndFinances(AClub: TClub; ALeague: TLeague;
      AState: TGameState = nil): TSeasonFinanceSummary;
    class procedure ProcessAllClubsSeasonEndFinances(AState: TGameState = nil);

    // Financial Health Diagnostics
    class function IsClubInFinancialTrouble(AClub: TClub): Boolean; inline;
  end;

implementation

const
  WEEKS_PER_YEAR = 52;

  // Upgrade cost from Level N -> N+1 (Index 5 = 0, already maxed)
  FACILITY_UPGRADE_COST: array[1..5] of Int64 = (
    500000,
    1250000,
    2750000,
    5500000,
    0
  );

  // Weekly maintenance cost per facility level
  FACILITY_WEEKLY_UPKEEP: array[1..5] of Int64 = (
    2500,
    6000,
    12500,
    24000,
    42000
  );

  // Matchday hospitality & merchandise multiplier on top of base ticket receipts
  MATCHDAY_EXTRAS_MULT = 1.15;

  // Selling club retains 70% of incoming transfer fees into TransferBudget
  TRANSFER_FEE_REINVEST_RATIO = 0.70;

{ TClubWeeklyFinanceReport }

procedure TClubWeeklyFinanceReport.Clear;
begin
  ClubId := 0;
  WageExpense := 0;
  UpkeepExpense := 0;
  SponsorIncome := 0;
  NetDelta := 0;
  NewCashBalance := 0;
  IsInDebt := False;
end;

{ TSeasonFinanceSummary }

procedure TSeasonFinanceSummary.Clear;
begin
  ClubId := 0;
  LeagueRank := 0;
  PrizeMoney := 0;
  TVPayout := 0;
  TotalPayout := 0;
  NewTransferBudget := 0;
  NewWageBudgetWeekly := 0;
end;

{ TEconomyEngine }

class function TEconomyEngine.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

class function TEconomyEngine.FacilityDisplayName(AFacility: TFacilityType): string;
begin
  case AFacility of
    ftTraining: Result := 'Training Ground';
    ftAcademy:  Result := 'Youth Academy';
    ftMedical:  Result := 'Medical Center';
  else
    Result := 'Facility';
  end;
end;

class procedure TEconomyEngine.PostTransaction(AState: TGameState; AClub: TClub;
  const ACategoryCode, ADescription: string; AAmount: Int64);
var
  T: TFinanceTransaction;
begin
  if (AClub = nil) or (AAmount = 0) then
    Exit;

  Inc(AClub.CashBalance, AAmount);

  if AState <> nil then
  begin
    T := TFinanceTransaction.Create;
    T.ClubId      := AClub.Id;
    T.TransDate   := AState.GetCurrentDateISO;
    T.Category    := StrToFinanceCategory(ACategoryCode);
    T.Description := ADescription;
    T.Amount      := AAmount;
    AState.AddFinanceTransaction(T);
  end;
end;

class procedure TEconomyEngine.NotifyUserFinanceAlert(AState: TGameState;
  AClub: TClub; const ASubject, ABody: string);
var
  Msg: TInboxMessage;
begin
  if (AState = nil) or (AClub = nil) or (not AClub.IsUserClub) then
    Exit;

  Msg := TInboxMessage.CreateMessage(
    AClub.Id,
    AState.GetCurrentDateISO,
    icBoard,
    'Club Finance Director',
    ASubject,
    ABody,
    False,
    iaNone,
    0
  );
  AState.AddInboxMessage(Msg);
end;

class function TEconomyEngine.ApplyTransaction(AClub: TClub;
  const ACategoryCode, ADescription: string; AAmount: Int64;
  AState: TGameState): Boolean;
var
  State: TGameState;
begin
  if (AClub = nil) or (AAmount = 0) then
    Exit(False);

  State := ResolveState(AState);
  PostTransaction(State, AClub, ACategoryCode, ADescription, AAmount);
  Result := True;
end;

class function TEconomyEngine.CalcWeeklySponsorIncome(AClub: TClub;
  ALeague: TLeague): Int64;
var
  RepFactor, TierBase: Double;
begin
  if AClub = nil then
    Exit(0);

  if ALeague <> nil then
    TierBase := Max(10000.0, (ALeague.TVRevenueAnnual / WEEKS_PER_YEAR) * 0.45)
  else
    TierBase := 15000.0;

  RepFactor := 0.55 + (AClub.Reputation * 0.012);
  Result := Round((TierBase * RepFactor) / 100.0) * 100;
end;

class function TEconomyEngine.ProcessClubWeeklyFinances(AClub: TClub;
  AState: TGameState): TClubWeeklyFinanceReport;
var
  State: TGameState;
  L: TLeague;
  WasInDebt: Boolean;
begin
  Result.Clear;
  if AClub = nil then
    Exit;

  State := ResolveState(AState);
  L := nil;
  if State <> nil then
    L := State.FindLeagueById(AClub.LeagueId);

  WasInDebt := AClub.CashBalance < 0;

  Result.ClubId        := AClub.Id;
  Result.WageExpense   := AClub.GetTotalWeeklyWages;
  Result.UpkeepExpense := AClub.GetWeeklyFacilityUpkeep;
  Result.SponsorIncome := CalcWeeklySponsorIncome(AClub, L);

  if Result.SponsorIncome > 0 then
    PostTransaction(State, AClub, 'SPONSOR', 'Weekly Commercial & Sponsorship Income',
      Result.SponsorIncome);

  if Result.WageExpense > 0 then
    PostTransaction(State, AClub, 'WAGES', 'Weekly Squad & Staff Payroll',
      -Result.WageExpense);

  if Result.UpkeepExpense > 0 then
    PostTransaction(State, AClub, 'UPKEEP', 'Weekly Facility & Stadium Maintenance',
      -Result.UpkeepExpense);

  Result.NetDelta       := Result.SponsorIncome - Result.WageExpense - Result.UpkeepExpense;
  Result.NewCashBalance := AClub.CashBalance;
  Result.IsInDebt       := AClub.CashBalance < 0;

  // Penalize board confidence and alert user when slipping into or worsening debt
  if Result.IsInDebt and AClub.IsUserClub and (State <> nil) then
  begin
    if not WasInDebt then
    begin
      State.AdjustBoardConfidence(-4);
      NotifyUserFinanceAlert(
        State, AClub,
        'Financial Warning: Club in Deficit',
        'Our cash balance has dropped below zero (' + IntToStr(AClub.CashBalance) +
        '). Please reduce weekly wages or generate transfer/matchday revenue.'
      );
    end
    else if (AClub.CashBalance < -500000) then
      State.AdjustBoardConfidence(-1);
  end;
end;

class procedure TEconomyEngine.ProcessAllClubsWeeklyFinances(AState: TGameState);
var
  State: TGameState;
  I: Integer;
begin
  State := ResolveState(AState);
  if State = nil then
    Exit;

  for I := 0 to State.Clubs.Count - 1 do
    ProcessClubWeeklyFinances(State.Clubs[I], State);
end;

class function TEconomyEngine.ProcessMatchdayRevenue(AFixture: TFixture;
  AState: TGameState): Int64;
var
  State: TGameState;
  HomeClub: TClub;
  L: TLeague;
  TicketPrice: Integer;
  GrossRevenue: Int64;
  Desc: string;
begin
  Result := 0;
  if (AFixture = nil) or (not AFixture.IsPlayed) or (AFixture.Attendance <= 0) then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  HomeClub := State.FindClubById(AFixture.HomeClubId);
  if HomeClub = nil then
    Exit;

  L := State.FindLeagueById(AFixture.LeagueId);
  if (L <> nil) and (L.BaseTicketPrice > 0) then
    TicketPrice := L.BaseTicketPrice
  else
    TicketPrice := 20;

  GrossRevenue := Round(AFixture.Attendance * TicketPrice * MATCHDAY_EXTRAS_MULT);
  if GrossRevenue <= 0 then
    Exit;

  if AFixture.AwayClubName <> '' then
    Desc := 'Matchday Gate & Hospitality vs ' + AFixture.AwayClubName
  else
    Desc := 'Matchday Gate & Hospitality Receipts';

  PostTransaction(State, HomeClub, 'TICKETS', Desc, GrossRevenue);
  Result := GrossRevenue;
end;

class function TEconomyEngine.CanAffordTransfer(AClub: TClub; AFee: Int64;
  ANewWeeklyWage: Integer): Boolean;
var
  AvailWage: Int64;
begin
  if (AClub = nil) or (AFee < 0) or (ANewWeeklyWage < 0) then
    Exit(False);

  if (AFee > AClub.TransferBudget) or (AFee > AClub.CashBalance) then
    Exit(False);

  AvailWage := Int64(AClub.WageBudgetWeekly) - AClub.GetTotalWeeklyWages;
  Result := ANewWeeklyWage <= AvailWage;
end;

class function TEconomyEngine.SettleTransferFee(ABuyingClub, ASellingClub: TClub;
  AFee: Int64; const APlayerName: string; AState: TGameState): Boolean;
var
  State: TGameState;
  ReinvestShare: Int64;
begin
  if (ABuyingClub = nil) or (AFee < 0) then
    Exit(False);

  if AFee = 0 then
    Exit(True);

  if (AFee > ABuyingClub.TransferBudget) or (AFee > ABuyingClub.CashBalance) then
    Exit(False);

  State := ResolveState(AState);

  // Debit buying club
  Dec(ABuyingClub.TransferBudget, AFee);
  if ABuyingClub.TransferBudget < 0 then
    ABuyingClub.TransferBudget := 0;
  PostTransaction(State, ABuyingClub, 'TRANSFER', 'Transfer Fee Paid: ' + APlayerName, -AFee);

  // Credit selling club
  if ASellingClub <> nil then
  begin
    ReinvestShare := Round(AFee * TRANSFER_FEE_REINVEST_RATIO);
    Inc(ASellingClub.TransferBudget, ReinvestShare);
    PostTransaction(State, ASellingClub, 'TRANSFER', 'Transfer Fee Received: ' + APlayerName, AFee);
  end;

  Result := True;
end;

class function TEconomyEngine.GetFacilityLevel(AClub: TClub;
  AFacility: TFacilityType): Byte;
begin
  if AClub = nil then
    Exit(FACILITY_MIN_LEVEL);

  case AFacility of
    ftTraining: Result := AClub.TrainingFacilityLvl;
    ftAcademy:  Result := AClub.AcademyFacilityLvl;
    ftMedical:  Result := AClub.MedicalFacilityLvl;
  else
    Result := FACILITY_MIN_LEVEL;
  end;
end;

class function TEconomyEngine.GetFacilityUpgradeCost(ACurrentLevel: Byte): Int64;
begin
  if (ACurrentLevel < FACILITY_MIN_LEVEL) or (ACurrentLevel >= FACILITY_MAX_LEVEL) then
    Result := 0
  else
    Result := FACILITY_UPGRADE_COST[ACurrentLevel];
end;

class function TEconomyEngine.GetFacilityWeeklyUpkeep(ALevel: Byte): Int64;
begin
  Result := FACILITY_WEEKLY_UPKEEP[ClampInt(ALevel, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL)];
end;

class function TEconomyEngine.CanUpgradeFacility(AClub: TClub;
  AFacility: TFacilityType; out ACost: Int64): Boolean;
var
  CurLvl: Byte;
begin
  ACost := 0;
  if AClub = nil then
    Exit(False);

  CurLvl := GetFacilityLevel(AClub, AFacility);
  if CurLvl >= FACILITY_MAX_LEVEL then
    Exit(False);

  ACost := GetFacilityUpgradeCost(CurLvl);
  Result := (ACost > 0) and (AClub.CashBalance >= ACost);
end;

class function TEconomyEngine.UpgradeFacility(AClub: TClub;
  AFacility: TFacilityType; out AErrorMsg: string;
  AState: TGameState): Boolean;
var
  State: TGameState;
  CurLvl, NewLvl: Byte;
  Cost: Int64;
  FName: string;
begin
  Result := False;
  AErrorMsg := '';

  if AClub = nil then
  begin
    AErrorMsg := 'Invalid club reference.';
    Exit;
  end;

  CurLvl := GetFacilityLevel(AClub, AFacility);
  if CurLvl >= FACILITY_MAX_LEVEL then
  begin
    AErrorMsg := FacilityDisplayName(AFacility) + ' is already at maximum level.';
    Exit;
  end;

  Cost := GetFacilityUpgradeCost(CurLvl);
  if AClub.CashBalance < Cost then
  begin
    AErrorMsg := 'Insufficient cash balance to upgrade ' + FacilityDisplayName(AFacility) + '.';
    Exit;
  end;

  NewLvl := CurLvl + 1;
  case AFacility of
    ftTraining: AClub.TrainingFacilityLvl := NewLvl;
    ftAcademy:  AClub.AcademyFacilityLvl  := NewLvl;
    ftMedical:  AClub.MedicalFacilityLvl  := NewLvl;
  end;

  State := ResolveState(AState);
  FName := FacilityDisplayName(AFacility);
  PostTransaction(
    State, AClub, 'FACILITY',
    FName + ' Upgraded to Level ' + IntToStr(NewLvl),
    -Cost
  );

  // Keep transfer budget capped to remaining cash balance
  if AClub.TransferBudget > AClub.CashBalance then
    AClub.TransferBudget := Max(Int64(0), AClub.CashBalance);

  if AClub.IsUserClub and (State <> nil) then
    NotifyUserFinanceAlert(
      State, AClub,
      FName + ' Upgrade Completed',
      'The ' + FName + ' has been upgraded to Level ' + IntToStr(NewLvl) + '.'
    );

  Result := True;
end;

class function TEconomyEngine.ReallocateBudget(AClub: TClub;
  ATransferDelta: Int64; AState: TGameState): Boolean;
var
  State: TGameState;
  WageDelta: Int64;
  NewTransfer, NewWage, MinWage: Int64;
begin
  if (AClub = nil) or (ATransferDelta = 0) then
    Exit(False);

  // 1 unit of weekly wage budget = 52 weeks of transfer budget
  WageDelta := -(ATransferDelta div WEEKS_PER_YEAR);
  if WageDelta = 0 then
    Exit(False);

  NewTransfer := AClub.TransferBudget + ATransferDelta;
  NewWage     := Int64(AClub.WageBudgetWeekly) + WageDelta;
  MinWage     := AClub.GetTotalWeeklyWages;

  // Reject if transfer budget goes negative, exceeds cash, or wage drops below active payroll
  if (NewTransfer < 0) or (NewTransfer > Max(Int64(0), AClub.CashBalance)) then
    Exit(False);
  if NewWage < MinWage then
    Exit(False);

  AClub.TransferBudget   := NewTransfer;
  AClub.WageBudgetWeekly := Integer(Min(NewWage, Int64(High(Integer))));

  State := ResolveState(AState);
  if State <> nil then
    State.MarkDirty;

  Result := True;
end;

class procedure TEconomyEngine.RecalculateSeasonBudgets(AClub: TClub;
  ALeague: TLeague);
var
  CurrentWages: Int64;
  TargetTransfer, TargetWage, EstAnnualRev: Int64;
begin
  if AClub = nil then
    Exit;

  CurrentWages := AClub.GetTotalWeeklyWages;

  if ALeague <> nil then
    EstAnnualRev := ALeague.TVRevenueAnnual +
                    (CalcWeeklySponsorIncome(AClub, ALeague) * WEEKS_PER_YEAR)
  else
    EstAnnualRev := 1200000;

  // Healthy clubs allocate 35% of positive cash reserves + 15% of projected revenue to transfers
  if AClub.CashBalance > 0 then
    TargetTransfer := Round((AClub.CashBalance * 0.35) + (EstAnnualRev * 0.12))
  else
    TargetTransfer := 0;

  if TargetTransfer > AClub.CashBalance then
    TargetTransfer := Max(Int64(0), AClub.CashBalance);
  TargetTransfer := (TargetTransfer div 1000) * 1000;

  // Weekly wage ceiling scales to ~55% of projected weekly revenue, never below active payroll
  TargetWage := Round((EstAnnualRev * 0.55) / WEEKS_PER_YEAR);
  if AClub.CashBalance < 0 then
    TargetWage := Round(TargetWage * 0.85);
  if TargetWage < CurrentWages then
    TargetWage := CurrentWages;
  TargetWage := ((TargetWage + 99) div 100) * 100;

  AClub.TransferBudget   := TargetTransfer;
  AClub.WageBudgetWeekly := Integer(Min(TargetWage, Int64(High(Integer))));
end;

class function TEconomyEngine.ProcessClubSeasonEndFinances(AClub: TClub;
  ALeague: TLeague; AState: TGameState): TSeasonFinanceSummary;
var
  State: TGameState;
begin
  Result.Clear;
  if AClub = nil then
    Exit;

  State := ResolveState(AState);
  if (ALeague = nil) and (State <> nil) then
    ALeague := State.FindLeagueById(AClub.LeagueId);

  Result.ClubId := AClub.Id;

  if ALeague <> nil then
  begin
    Result.LeagueRank := TLeagueTableEngine.GetClubRank(ALeague, AClub.Id);
    if Result.LeagueRank = 0 then
      Result.LeagueRank := Byte(Max(1, Length(ALeague.Standings)));

    Result.PrizeMoney := TLeagueTableEngine.CalcPositionPrizeMoney(ALeague, Result.LeagueRank);
    Result.TVPayout   := Round(ALeague.TVRevenueAnnual * 0.55);
  end;

  if Result.PrizeMoney > 0 then
    PostTransaction(
      State, AClub, 'PRIZE',
      'End-of-Season League Prize Money (Rank #' + IntToStr(Result.LeagueRank) + ')',
      Result.PrizeMoney
    );

  if Result.TVPayout > 0 then
    PostTransaction(
      State, AClub, 'TV',
      'Annual Broadcast & TV Rights Distribution',
      Result.TVPayout
    );

  Result.TotalPayout := Result.PrizeMoney + Result.TVPayout;

  RecalculateSeasonBudgets(AClub, ALeague);
  Result.NewTransferBudget   := AClub.TransferBudget;
  Result.NewWageBudgetWeekly := AClub.WageBudgetWeekly;

  if AClub.IsUserClub and (State <> nil) then
    NotifyUserFinanceAlert(
      State, AClub,
      'Season Financial Settlement & New Budgets',
      'End-of-season payouts totaled ' + IntToStr(Result.TotalPayout) +
      ' (Prize: ' + IntToStr(Result.PrizeMoney) + ', TV: ' + IntToStr(Result.TVPayout) +
      '). New Transfer Budget: ' + IntToStr(Result.NewTransferBudget) +
      ' | Weekly Wage Budget: ' + IntToStr(Result.NewWageBudgetWeekly) + '.'
    );
end;

class procedure TEconomyEngine.ProcessAllClubsSeasonEndFinances(AState: TGameState);
var
  State: TGameState;
  I: Integer;
  C: TClub;
  L: TLeague;
begin
  State := ResolveState(AState);
  if State = nil then
    Exit;

  for I := 0 to State.Clubs.Count - 1 do
  begin
    C := State.Clubs[I];
    if C = nil then
      Continue;
    L := State.FindLeagueById(C.LeagueId);
    ProcessClubSeasonEndFinances(C, L, State);
  end;
end;

class function TEconomyEngine.IsClubInFinancialTrouble(AClub: TClub): Boolean;
begin
  if AClub = nil then
    Exit(False);
  Result := (AClub.CashBalance < 0) or
            (AClub.GetTotalWeeklyWages > AClub.WageBudgetWeekly);
end;

end.

