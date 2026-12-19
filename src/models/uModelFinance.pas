unit uModelFinance;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  Classes, SysUtils, fgl,
  uAppConstants, uGameTypes, uMathRNG, uConfigManager;

type
  { Financial Fair Play (FFP) compliance status based on wage-to-revenue ratio }
  TFFPStatus = (ffpHealthy, ffpWarning, ffpBreach);

  { Single Ledger Entry aligned with SQLite `finance_transactions` table }
  TFinanceTransaction = class
  public
    Id: Integer;
    ClubId: Integer;
    TransDate: string;           // ISO-8601: YYYY-MM-DD
    Category: TFinanceCategory;
    Description: string;
    Amount: Int64;               // Positive = Income, Negative = Expense

    constructor Create;
    constructor CreateEntry(AClubId: Integer; const ADate: string;
      ACategory: TFinanceCategory; const ADesc: string; AAmount: Int64);

    function IsIncome: Boolean; inline;
    function IsExpense: Boolean; inline;
    function GetCategoryDisplayName: string;
  end;

  { Owning container for financial ledger entries }
  TFinanceTransactionList = specialize TFPGObjectList<TFinanceTransaction>;

  { Stack-allocated Cash Flow & KPI Snapshot for Finance & Board Dashboard (Win32 optimized) }
  TFinanceSummary = record
    // Three Separate Club Pockets
    CashBalance: Int64;
    TransferBudget: Int64;
    WageBudgetWeekly: Integer;
    WageUsedWeekly: Integer;

    // Season-to-Date Totals by Category (Always stored as non-negative magnitudes)
    IncomeTickets: Int64;
    IncomeTV: Int64;
    IncomeSponsor: Int64;
    IncomePrize: Int64;
    IncomeTransfers: Int64;

    ExpenseWages: Int64;
    ExpenseUpkeep: Int64;
    ExpenseTax: Int64;
    ExpenseTransfers: Int64;

    // Derived Aggregates & Projections
    TotalIncome: Int64;
    TotalExpense: Int64;
    NetCashFlow: Int64;
    ProjectedEndBalance: Int64;
    AnnualWageBill: Int64;
    WageToRevenueRatio: Double;
    FFPStatus: TFFPStatus;

    procedure Clear;
    procedure AccumulateTransaction(ATrans: TFinanceTransaction);
    procedure RecalculateMetrics(ARemainingWeeksInSeason: Integer;
      AWeeklyEstimatedIncome, AWeeklyEstimatedUpkeep: Int64);

    function GetWageBudgetRemaining: Integer; inline;
    function GetOperationalReserve: Int64; inline;
    function GetSpendableCash: Int64; inline;
    function CanAffordTransferFee(AFee: Int64): Boolean; inline;
    function CanAffordWeeklyWage(AAdditionalWage: Integer): Boolean; inline;
  end;

  // ===========================================================================
  // Standalone Economy Calculation Helpers
  // ===========================================================================
  { Computes weekly facility maintenance cost based on facility levels (1..5) }
  function CalcWeeklyFacilityUpkeep(ATrainingLvl, AAcademyLvl, AMedicalLvl: Byte): Integer;

  { Computes wage cap for a given squad role relative to the club's star wage ceiling }
  function CalcRoleWageCap(AClubWageBudgetWeekly: Integer; ARole: TSquadRole): Integer;

implementation

{ TFinanceTransaction }

constructor TFinanceTransaction.Create;
begin
  inherited Create;
  Id := 0;
  ClubId := 0;
  TransDate := '';
  Category := fcTickets;
  Description := '';
  Amount := 0;
end;

constructor TFinanceTransaction.CreateEntry(AClubId: Integer; const ADate: string;
  ACategory: TFinanceCategory; const ADesc: string; AAmount: Int64);
begin
  inherited Create;
  Id := 0;
  ClubId := AClubId;
  TransDate := ADate;
  Category := ACategory;
  Description := ADesc;
  Amount := AAmount;
end;

function TFinanceTransaction.IsIncome: Boolean;
begin
  Result := Amount > 0;
end;

function TFinanceTransaction.IsExpense: Boolean;
begin
  Result := Amount < 0;
end;

function TFinanceTransaction.GetCategoryDisplayName: string;
begin
  case Category of
    fcTickets:     Result := 'Matchday Tickets';
    fcTV:          Result := 'TV & Broadcast';
    fcSponsor:     Result := 'Sponsorship';
    fcPrize:       Result := 'Prize Money';
    fcTransferIn:  Result := 'Transfer Fees Paid';
    fcTransferOut: Result := 'Transfer Fees Received';
    fcWages:       Result := 'Player & Staff Wages';
    fcUpkeep:      Result := 'Facility Upkeep';
    fcTax:         Result := 'Tax & Dividends';
  else
    Result := 'Other';
  end;
end;

{ TFinanceSummary }

procedure TFinanceSummary.Clear;
begin
  FillChar(Self, SizeOf(Self), 0);
  FFPStatus := ffpHealthy;
end;

procedure TFinanceSummary.AccumulateTransaction(ATrans: TFinanceTransaction);
var
  AbsAmt: Int64;
begin
  if ATrans = nil then
    Exit;

  AbsAmt := Abs(ATrans.Amount);
  if ATrans.Amount >= 0 then
  begin
    Inc(TotalIncome, AbsAmt);
    case ATrans.Category of
      fcTickets:     Inc(IncomeTickets, AbsAmt);
      fcTV:          Inc(IncomeTV, AbsAmt);
      fcSponsor:     Inc(IncomeSponsor, AbsAmt);
      fcPrize:       Inc(IncomePrize, AbsAmt);
      fcTransferOut: Inc(IncomeTransfers, AbsAmt);
    end;
  end
  else
  begin
    Inc(TotalExpense, AbsAmt);
    case ATrans.Category of
      fcWages:      Inc(ExpenseWages, AbsAmt);
      fcUpkeep:     Inc(ExpenseUpkeep, AbsAmt);
      fcTax:        Inc(ExpenseTax, AbsAmt);
      fcTransferIn: Inc(ExpenseTransfers, AbsAmt);
    end;
  end;
end;

procedure TFinanceSummary.RecalculateMetrics(ARemainingWeeksInSeason: Integer;
  AWeeklyEstimatedIncome, AWeeklyEstimatedUpkeep: Int64);
var
  RemainingWeeks: Integer;
  ProjectedAnnualRevenue: Int64;
  WeeklyNet: Int64;
begin
  NetCashFlow := TotalIncome - TotalExpense;
  AnnualWageBill := Int64(WageUsedWeekly) * 52;

  RemainingWeeks := ClampInt(ARemainingWeeksInSeason, 0, 52);
  WeeklyNet := AWeeklyEstimatedIncome - Int64(WageUsedWeekly) - AWeeklyEstimatedUpkeep;
  ProjectedEndBalance := CashBalance + (WeeklyNet * RemainingWeeks);

  // Estimate full-season revenue for accurate early-season FFP ratio
  ProjectedAnnualRevenue := TotalIncome + (AWeeklyEstimatedIncome * RemainingWeeks);
  if ProjectedAnnualRevenue > 0 then
    WageToRevenueRatio := AnnualWageBill / ProjectedAnnualRevenue
  else if AnnualWageBill > 0 then
    WageToRevenueRatio := 1.0
  else
    WageToRevenueRatio := 0.0;

  if WageToRevenueRatio > ConfigManager.LeagueRules.FFPMaxWageRatio then
    FFPStatus := ffpBreach
  else if WageToRevenueRatio >= ConfigManager.LeagueRules.FFPWarningWageRatio then
    FFPStatus := ffpWarning
  else
    FFPStatus := ffpHealthy;
end;

function TFinanceSummary.GetWageBudgetRemaining: Integer;
begin
  Result := WageBudgetWeekly - WageUsedWeekly;
end;

function TFinanceSummary.GetOperationalReserve: Int64;
begin
  if CashBalance <= 0 then
    Exit(0);
  Result := Round(CashBalance * ConfigManager.LeagueRules.BoardReserveRatio);
end;

function TFinanceSummary.GetSpendableCash: Int64;
begin
  Result := CashBalance - GetOperationalReserve;
  if Result < 0 then
    Result := 0;
end;

function TFinanceSummary.CanAffordTransferFee(AFee: Int64): Boolean;
begin
  Result := (AFee <= TransferBudget) and (AFee <= GetSpendableCash);
end;

function TFinanceSummary.CanAffordWeeklyWage(AAdditionalWage: Integer): Boolean;
begin
  Result := (WageUsedWeekly + AAdditionalWage) <= WageBudgetWeekly;
end;

// =============================================================================
// Standalone Economy Calculation Helpers
// =============================================================================
function CalcWeeklyFacilityUpkeep(ATrainingLvl, AAcademyLvl, AMedicalLvl: Byte): Integer;
const
  // Progressive tiered upkeep per level (1..5) to prevent infinite cash hoarding
  LEVEL_COST: array[1..5] of Integer = (600, 1400, 2800, 5200, 9000);
var
  T, A, M: Integer;
begin
  T := ClampInt(ATrainingLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL);
  A := ClampInt(AAcademyLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL);
  M := ClampInt(AMedicalLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL);
  Result := LEVEL_COST[T] + LEVEL_COST[A] + LEVEL_COST[M];
end;

function CalcRoleWageCap(AClubWageBudgetWeekly: Integer; ARole: TSquadRole): Integer;
var
  StarCap: Double;
begin
  // Star player ceiling is ~10% of total club weekly wage budget
  StarCap := AClubWageBudgetWeekly * 0.10;
  case ARole of
    srStar:      Result := Round(StarCap * 1.00);
    srFirstTeam: Result := Round(StarCap * 0.75);
    srRotation:  Result := Round(StarCap * 0.45);
    srBackup:    Result := Round(StarCap * 0.25);
  else
    Result := Round(StarCap * 0.45);
  end;
  if Result < 250 then
    Result := 250;
end;

end.
