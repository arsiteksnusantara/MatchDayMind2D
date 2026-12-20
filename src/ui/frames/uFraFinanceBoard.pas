unit uFraFinanceBoard;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, ExtCtrls, StdCtrls,
  LCLType, Math,
  uAppConstants, uGameTypes,   uCtrlCyberButton,
  uModelClub, uModelLeague, uGameState,
  uEconomyEngine, uBoardEngine, uLeagueTableEngine,
  uUITheme, uStatusColors, uFormatHelpers,
  uCtrlProgressBar, uFrmConfirmDialog;

type
  { High-efficiency Club Finances, Budget Allocation & Boardroom Frame.
    Features zero-allocation owner-drawn budget bar charts, atomic Transfer/Wage
    budget reallocation, facility upgrades, and interactive board requests. }
  TFraFinanceBoard = class(TFrame)
    pnlTopBar: TPanel;
    lblTitle: TLabel;
    lblSummary: TLabel;
    lblConfCap: TLabel;
    pnlConfHost: TPanel;
    pnlBoardBadge: TPanel;
    lblBoardBadge: TLabel;
    pnlBody: TPanel;
    pnlLeftFinance: TPanel;
    pnlOverviewCard: TPanel;
    lblOverviewHeader: TLabel;
    lblCashCap: TLabel;
    lblCashVal: TLabel;
    lblTransferCap: TLabel;
    lblTransferVal: TLabel;
    lblWageBillCap: TLabel;
    lblWageBillVal: TLabel;
    lblWageHeadroomVal: TLabel;
    pnlWageBarHost: TPanel;
    lblHealthVal: TLabel;
    pbFinanceChart: TPaintBox;
    pnlBudgetAdjustCard: TPanel;
    lblAdjustHeader: TLabel;
    lblAdjustDesc: TLabel;
    btnShiftToWageSmall: TButton;
    btnShiftToWageLarge: TButton;
    btnShiftToTransSmall: TButton;
    btnShiftToTransLarge: TButton;
    pnlRightBoard: TPanel;
    pnlBoardCard: TPanel;
    lblBoardHeader: TLabel;
    lblTargetVal: TLabel;
    lblPositionVal: TLabel;
    lblManagerRepVal: TLabel;
    lblClubRepVal: TLabel;
    pnlUltimatum: TPanel;
    lblUltimatumTitle: TLabel;
    lblUltimatumDetail: TLabel;
    lblRequestsHeader: TLabel;
    btnReqTransfer: TButton;
    btnReqWage: TButton;
    btnReqTime: TButton;
    pnlFacilitiesCard: TPanel;
    lblFacHeader: TLabel;
    lblStadiumVal: TLabel;
    lblTrainFacVal: TLabel;
    btnUpTrain: TButton;
    lblMedFacVal: TLabel;
    btnUpMed: TButton;
    lblYouthFacVal: TLabel;
    btnUpYouth: TButton;
    procedure pbFinanceChartPaint(Sender: TObject);
    procedure btnShiftToWageSmallClick(Sender: TObject);
    procedure btnShiftToWageLargeClick(Sender: TObject);
    procedure btnShiftToTransSmallClick(Sender: TObject);
    procedure btnShiftToTransLargeClick(Sender: TObject);
    procedure btnReqTransferClick(Sender: TObject);
    procedure btnReqWageClick(Sender: TObject);
    procedure btnReqTimeClick(Sender: TObject);
    procedure btnUpTrainClick(Sender: TObject);
    procedure btnUpMedClick(Sender: TObject);
    procedure btnUpYouthClick(Sender: TObject);
  private
    FState: TGameState;
    FClub: TClub;

    FBarConfidence: TCtrlProgressBar;
    FBarWageUsage: TCtrlProgressBar;
    FOnFinanceBoardChanged: TNotifyEvent;

    function ResolveState(AState: TGameState): TGameState; inline;
    procedure CreateRuntimeControls;
    procedure ApplyThemeLayout;

    procedure UpdateHeaderStrip;
    procedure UpdateFinanceCard;
    procedure UpdateBoardCard;
    procedure UpdateFacilitiesCard;
    procedure UpdateShiftButtons;

    procedure ShiftBudget(ATransferDelta: Int64);
    procedure HandleBoardRequest(AReqType: TBoardRequestType);
    procedure TryUpgradeFacility(AFacility: TFacilityType; const AName: string);
    procedure NotifyChanged; inline;
  public
    constructor Create(AOwner: TComponent); override;

    procedure RefreshFinanceBoard(AClub: TClub = nil; AState: TGameState = nil);

    property OnFinanceBoardChanged: TNotifyEvent read FOnFinanceBoardChanged write FOnFinanceBoardChanged;
  end;

implementation

{$R *.lfm}

const
  WEEKS_PER_YEAR         = 52;
  SHIFT_SMALL_TRANSFER   = 52000;  // <-> $1,000/wk
  SHIFT_LARGE_TRANSFER   = 260000; // <-> $5,000/wk
  MIN_WAGE_BUDGET_WEEKLY = 1000;

{ TFraFinanceBoard }

constructor TFraFinanceBoard.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FState := nil;
  FClub  := nil;

  CreateRuntimeControls;
  ApplyThemeLayout;
end;

function TFraFinanceBoard.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else if FState <> nil then
    Result := FState
  else
    Result := GameState;
end;

procedure TFraFinanceBoard.CreateRuntimeControls;
begin
  FBarConfidence := TCtrlProgressBar.Create(Self);
  FBarConfidence.Parent       := pnlConfHost;
  FBarConfidence.Align        := alClient;
  FBarConfidence.ColorMode    := pbcConfidence;
  FBarConfidence.ShowText     := True;
  FBarConfidence.CornerRadius := 4;

  FBarWageUsage := TCtrlProgressBar.Create(Self);
  FBarWageUsage.Parent       := pnlWageBarHost;
  FBarWageUsage.Align        := alClient;
  FBarWageUsage.ColorMode    := pbcCustom;
  FBarWageUsage.BarColor     := CLR_ACCENT_INFO;
  FBarWageUsage.ShowText     := True;
  FBarWageUsage.CornerRadius := 4;
end;

procedure TFraFinanceBoard.ApplyThemeLayout;
begin
  Color := CLR_BG_MAIN;
  DoubleBuffered := True;

  TUITheme.ApplyPanelTheme(pnlTopBar, False);
  pnlTopBar.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlConfHost, False);
  pnlConfHost.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlBoardBadge, False);
  pnlBoardBadge.Color := CLR_FORM_WIN_BG;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlLeftFinance, False);
  pnlLeftFinance.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlOverviewCard, True);
  TUITheme.ApplyPanelTheme(pnlWageBarHost, True);
  TUITheme.ApplyPanelTheme(pnlBudgetAdjustCard, True);

  TUITheme.ApplyPanelTheme(pnlRightBoard, False);
  pnlRightBoard.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlBoardCard, True);
  TUITheme.ApplyPanelTheme(pnlUltimatum, False);
  pnlUltimatum.Color := CLR_FORM_LOSS_BG;

  TUITheme.ApplyPanelTheme(pnlFacilitiesCard, True);

  TUITheme.ApplyLabelTheme(lblTitle, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSummary, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblConfCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblBoardBadge, UI_FONT_SM, CLR_STATUS_SUCCESS, True);

  TUITheme.ApplyLabelTheme(lblOverviewHeader, UI_FONT_MD, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblCashCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblCashVal, UI_FONT_XL, CLR_STATUS_SUCCESS, True);
  TUITheme.ApplyLabelTheme(lblTransferCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblTransferVal, UI_FONT_XL, CLR_ACCENT_INFO, True);
  TUITheme.ApplyLabelTheme(lblWageBillCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblWageBillVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblWageHeadroomVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblHealthVal, UI_FONT_SM, CLR_STATUS_SUCCESS, True);

  TUITheme.ApplyLabelTheme(lblAdjustHeader, UI_FONT_MD, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblAdjustDesc, UI_FONT_XS, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyLabelTheme(lblBoardHeader, UI_FONT_MD, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblTargetVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblPositionVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblManagerRepVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblClubRepVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyLabelTheme(lblUltimatumTitle, UI_FONT_SM, CLR_STATUS_DANGER, True);
  TUITheme.ApplyLabelTheme(lblUltimatumDetail, UI_FONT_XS, CLR_TEXT_PRIMARY, False);

  TUITheme.ApplyLabelTheme(lblRequestsHeader, UI_FONT_XS, CLR_ACCENT_PRIMARY, True);

  TUITheme.ApplyLabelTheme(lblFacHeader, UI_FONT_MD, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblStadiumVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblTrainFacVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblMedFacVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblYouthFacVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TCyberButtonStyler.ApplyTo(Self);
end;

procedure TFraFinanceBoard.UpdateHeaderStrip;
var
  Pair: TStatusColorPair;
begin
  if (FClub = nil) or (FState = nil) then
  begin
    lblSummary.Caption := 'No club loaded';
    FBarConfidence.SetRangeValue(0, 0, 100);
    lblBoardBadge.Caption := '-';
    Exit;
  end;

  lblSummary.Caption :=
    FClub.Name + '  |  Season ' + TFormatHelpers.FormatSeasonSpan(FState.SeasonYear) +
    '  |  ' + TFormatHelpers.FormatDateShort(FState.CurrentDate);

  FBarConfidence.SetRangeValue(FState.BoardConfidence, 0, 100);

  Pair := TStatusColors.ForBoardStatus(FState.BoardStatus);
  pnlBoardBadge.Color      := Pair.Bg;
  lblBoardBadge.Caption    := UpperCase(TBoardEngine.GetBoardStatusText(FState.BoardStatus));
  lblBoardBadge.Font.Color := Pair.Fg;
end;

procedure TFraFinanceBoard.UpdateFinanceCard;
var
  WeeklyWages, AnnualWages, Headroom: Int64;
  UsagePct: Single;
  InTrouble: Boolean;
begin
  if FClub = nil then
    Exit;

  WeeklyWages := Int64(FClub.GetTotalWeeklyWages);
  AnnualWages := WeeklyWages * WEEKS_PER_YEAR;
  Headroom    := Int64(FClub.WageBudgetWeekly) - WeeklyWages;

  lblCashVal.Caption    := TFormatHelpers.FormatMoneyCompact(FClub.CashBalance);
  lblCashVal.Font.Color := TStatusColors.ForCashFlow(FClub.CashBalance);

  lblTransferVal.Caption := TFormatHelpers.FormatMoneyCompact(FClub.TransferBudget);

  lblWageBillVal.Caption :=
    TFormatHelpers.FormatWageWeekly(Integer(Min(WeeklyWages, Int64(High(Integer))))) + ' / ' +
    TFormatHelpers.FormatWageWeekly(FClub.WageBudgetWeekly) +
    '  (' + TFormatHelpers.FormatMoneyCompact(AnnualWages) + '/yr)';

  if Headroom >= 0 then
  begin
    lblWageHeadroomVal.Caption    := 'Available Wage Headroom: ' +
      TFormatHelpers.FormatWageWeekly(Integer(Min(Headroom, Int64(High(Integer)))));
    lblWageHeadroomVal.Font.Color := CLR_STATUS_SUCCESS;
  end
  else
  begin
    lblWageHeadroomVal.Caption    := 'Wage Budget Overspend: ' +
      TFormatHelpers.FormatWageWeekly(Integer(Min(-Headroom, Int64(High(Integer)))));
    lblWageHeadroomVal.Font.Color := CLR_STATUS_DANGER;
  end;

  if FClub.WageBudgetWeekly > 0 then
    UsagePct := (WeeklyWages * 100.0) / FClub.WageBudgetWeekly
  else
    UsagePct := 100.0;

  if UsagePct > 100.0 then
    FBarWageUsage.BarColor := CLR_STATUS_DANGER
  else if UsagePct >= 88.0 then
    FBarWageUsage.BarColor := CLR_STATUS_WARNING
  else
    FBarWageUsage.BarColor := CLR_ACCENT_INFO;

  FBarWageUsage.CustomText := 'Payroll Utilization: ' + TFormatHelpers.FormatPercent(UsagePct, 0);
  FBarWageUsage.SetRangeValue(Min(100.0, UsagePct), 0.0, 100.0);

  InTrouble := TEconomyEngine.IsClubInFinancialTrouble(FClub);
  if InTrouble then
  begin
    lblHealthVal.Caption    := 'Financial Status: WARNING (Cash Deficit or Payroll Overspend)';
    lblHealthVal.Font.Color := CLR_STATUS_DANGER;
  end
  else
  begin
    lblHealthVal.Caption    := 'Financial Status: HEALTHY (Sustainable Operations)';
    lblHealthVal.Font.Color := CLR_STATUS_SUCCESS;
  end;

  UpdateShiftButtons;
  pbFinanceChart.Invalidate;
end;

procedure TFraFinanceBoard.UpdateShiftButtons;
var
  WeeklyWages, MinAllowedWageBudget, SafeTransferCap: Int64;
begin
  if FClub = nil then
  begin
    btnShiftToWageSmall.Enabled  := False;
    btnShiftToWageLarge.Enabled  := False;
    btnShiftToTransSmall.Enabled := False;
    btnShiftToTransLarge.Enabled := False;
    Exit;
  end;

  WeeklyWages          := Int64(FClub.GetTotalWeeklyWages);
  MinAllowedWageBudget := Max(Int64(MIN_WAGE_BUDGET_WEEKLY), WeeklyWages);
  SafeTransferCap      := FClub.GetSpendableCash;

  btnShiftToWageSmall.Enabled  := FClub.TransferBudget >= SHIFT_SMALL_TRANSFER;
  btnShiftToWageLarge.Enabled  := FClub.TransferBudget >= SHIFT_LARGE_TRANSFER;
  btnShiftToTransSmall.Enabled :=
    ((Int64(FClub.WageBudgetWeekly) - (SHIFT_SMALL_TRANSFER div WEEKS_PER_YEAR)) >= MinAllowedWageBudget) and
    ((FClub.TransferBudget + SHIFT_SMALL_TRANSFER) <= SafeTransferCap);
  btnShiftToTransLarge.Enabled :=
    ((Int64(FClub.WageBudgetWeekly) - (SHIFT_LARGE_TRANSFER div WEEKS_PER_YEAR)) >= MinAllowedWageBudget) and
    ((FClub.TransferBudget + SHIFT_LARGE_TRANSFER) <= SafeTransferCap);
end;

procedure TFraFinanceBoard.UpdateBoardCard;
var
  L: TLeague;
  Rank, Played: Byte;
begin
  if (FClub = nil) or (FState = nil) then
    Exit;

  L := FState.FindLeagueById(FClub.LeagueId);
  lblTargetVal.Caption := 'Season Objective: ' +
    TBoardEngine.GetTargetDescription(L, FClub.BoardTargetRank);

  if L <> nil then
  begin
    Rank   := TLeagueTableEngine.GetClubRank(L, FClub.Id);
    Played := TLeagueTableEngine.GetClubMatchesPlayed(L, FClub.Id);
    lblPositionVal.Caption :=
      'Current Standing: ' + TFormatHelpers.FormatOrdinal(Rank) +
      ' in ' + L.Name + ' (' + IntToStr(Played) + ' played)';
  end
  else
    lblPositionVal.Caption := 'Current Standing: -';

  lblManagerRepVal.Caption := 'Manager Reputation: ' + IntToStr(FState.ManagerReputation) + ' / 99';
  lblClubRepVal.Caption    := 'Club Reputation: ' + IntToStr(FClub.Reputation) + ' / 99';

  pnlUltimatum.Visible := FState.BoardStatus = bsUltimatum;
  if pnlUltimatum.Visible then
    lblUltimatumDetail.Caption :=
      'Active Ultimatum: ' + IntToStr(FState.UltimatumPoints) + ' pts collected | ' +
      IntToStr(FState.UltimatumMatches) + ' matches remaining to save your job.';

  btnReqTransfer.Enabled := FState.BoardStatus <> bsUltimatum;
  btnReqWage.Enabled     := FState.BoardStatus <> bsUltimatum;
  btnReqTime.Enabled     := FState.BoardStatus = bsUltimatum;
end;

procedure TFraFinanceBoard.UpdateFacilitiesCard;
  procedure RefreshFac(AFac: TFacilityType; const ATitle: string;
    ALabel: TLabel; AButton: TButton);
  var
    Lvl: Byte;
    Cost: Int64;
    CanUp: Boolean;
  begin
    Lvl   := TEconomyEngine.GetFacilityLevel(FClub, AFac);
    CanUp := TEconomyEngine.CanUpgradeFacility(FClub, AFac, Cost);

    ALabel.Caption := ATitle + ': Level ' + IntToStr(Lvl) + ' / ' + IntToStr(FACILITY_MAX_LEVEL);
    if Lvl >= FACILITY_MAX_LEVEL then
    begin
      AButton.Caption := 'Max Level';
      AButton.Enabled := False;
    end
    else
    begin
      AButton.Caption := 'Upgrade (' + TFormatHelpers.FormatMoneyCompact(Cost) + ')';
      AButton.Enabled := CanUp;
    end;
  end;
begin
  if FClub = nil then
    Exit;

  lblStadiumVal.Caption :=
    'Stadium: ' + FClub.StadiumName + ' (' +
    TFormatHelpers.FormatIntGrouped(FClub.StadiumCapacity) + ' seats)';

  RefreshFac(ftTraining, 'Training Ground', lblTrainFacVal, btnUpTrain);
  RefreshFac(ftMedical,  'Medical Center',  lblMedFacVal,   btnUpMed);
  RefreshFac(ftAcademy,  'Youth Academy',   lblYouthFacVal, btnUpYouth);
end;

procedure TFraFinanceBoard.ShiftBudget(ATransferDelta: Int64);
var
  ProjectedWage: Int64;
begin
  if (FClub = nil) or (ATransferDelta = 0) then
    Exit;

  ProjectedWage := Int64(FClub.WageBudgetWeekly) - (ATransferDelta div WEEKS_PER_YEAR);
  if ProjectedWage < MIN_WAGE_BUDGET_WEEKLY then
  begin
    UpdateShiftButtons;
    Exit;
  end;

  // Delegate strictly to TEconomyEngine to enforce operational reserve & rounding safety
  if not TEconomyEngine.ReallocateBudget(FClub, ATransferDelta, FState) then
  begin
    UpdateShiftButtons;
    Exit;
  end;

  UpdateFinanceCard;
  NotifyChanged;
end;

procedure TFraFinanceBoard.HandleBoardRequest(AReqType: TBoardRequestType);
var
  Res: TBoardRequestResult;
  TitleStr: string;
begin
  if (FClub = nil) or (FState = nil) then
    Exit;

  case AReqType of
    brExtraTransferBudget: TitleStr := 'Transfer Budget Request';
    brExtraWageBudget:     TitleStr := 'Wage Budget Request';
    brMoreTime:            TitleStr := 'Ultimatum Extension Request';
  else
    TitleStr := 'Board Request';
  end;

  Res := TBoardEngine.SubmitBoardRequest(AReqType, FState);
  TFrmConfirmDialog.ShowInfo(TitleStr, Res.ResponseMessage, 'OK', Self);

  RefreshFinanceBoard(FClub, FState);
  NotifyChanged;
end;

procedure TFraFinanceBoard.TryUpgradeFacility(AFacility: TFacilityType;
  const AName: string);
var
  Cost: Int64;
  ErrMsg: string;
  NextLvl: Byte;
begin
  if FClub = nil then
    Exit;

  if not TEconomyEngine.CanUpgradeFacility(FClub, AFacility, Cost) then
    Exit;

  NextLvl := TEconomyEngine.GetFacilityLevel(FClub, AFacility) + 1;
  if TFrmConfirmDialog.Confirm(
    'Upgrade ' + AName,
    'Invest ' + TFormatHelpers.FormatMoney(Cost) + ' to upgrade ' + AName +
    ' to Level ' + IntToStr(NextLvl) + '?',
    'Upgrade', Self
  ) then
  begin
    if TEconomyEngine.UpgradeFacility(FClub, AFacility, ErrMsg, FState) then
    begin
      RefreshFinanceBoard(FClub, FState);
      NotifyChanged;
    end
    else
      TFrmConfirmDialog.ShowInfo('Upgrade Failed', ErrMsg, 'OK', Self);
  end;
end;

procedure TFraFinanceBoard.NotifyChanged;
begin
  if Assigned(FOnFinanceBoardChanged) then
    FOnFinanceBoardChanged(Self);
end;

procedure TFraFinanceBoard.RefreshFinanceBoard(AClub: TClub; AState: TGameState);
begin
  FState := ResolveState(AState);
  if AClub <> nil then
    FClub := AClub
  else if FState <> nil then
    FClub := FState.GetUserClub
  else
    FClub := nil;

  UpdateHeaderStrip;
  UpdateFinanceCard;
  UpdateBoardCard;
  UpdateFacilitiesCard;
end;

procedure TFraFinanceBoard.pbFinanceChartPaint(Sender: TObject);
var
  C: TCanvas;
  W, H: Integer;
  CashVal, TransVal, AnnualWageVal, AnnualCapVal, MaxRef: Int64;
  TS: TTextStyle;

  procedure DrawMetricRow(AY: Integer; const ALabel: string; AVal: Int64;
    ABarColor: TColor);
  var
    LabelW, ValW, BarLeft, BarRight, BarW: Integer;
    Pct: Single;
    ValStr: string;
  begin
    LabelW   := 118;
    ValW     := 78;
    BarLeft  := LabelW + 6;
    BarRight := W - ValW - 8;
    BarW     := BarRight - BarLeft;

    C.Brush.Style := bsClear;
    C.Font.Name   := UI_FONT_NAME;
    C.Font.Size   := UI_FONT_XS;
    C.Font.Style  := [fsBold];
    C.Font.Color  := CLR_TEXT_SECONDARY;
    TS.Alignment  := taLeftJustify;
    C.TextRect(Rect(4, AY, LabelW, AY + 20), 4, AY, ALabel, TS);

    if (BarW > 12) and (MaxRef > 0) then
    begin
      Pct := (Max(Int64(0), AVal) * 100.0) / MaxRef;
      TUITheme.DrawProgressBar(
        C, Rect(BarLeft, AY + 4, BarRight, AY + 16),
        Pct, ABarColor, CLR_BG_DARKEST
      );
    end;

    ValStr := TFormatHelpers.FormatMoneyCompact(AVal);
    C.Brush.Style := bsClear;
    C.Font.Color  := CLR_TEXT_PRIMARY;
    TS.Alignment  := taRightJustify;
    C.TextRect(Rect(BarRight + 4, AY, W - 4, AY + 20), BarRight + 4, AY, ValStr, TS);
  end;

begin
  W := pbFinanceChart.Width;
  H := pbFinanceChart.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbFinanceChart.Canvas;
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_CARD;
  C.FillRect(Rect(0, 0, W, H));

  if FClub = nil then
    Exit;

  CashVal       := FClub.CashBalance;
  TransVal      := FClub.TransferBudget;
  AnnualWageVal := Int64(FClub.GetTotalWeeklyWages) * WEEKS_PER_YEAR;
  AnnualCapVal  := Int64(FClub.WageBudgetWeekly) * WEEKS_PER_YEAR;

  MaxRef := Max(Int64(100000), Max(Max(Abs(CashVal), TransVal), Max(AnnualWageVal, AnnualCapVal)));

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  DrawMetricRow(6,  'Cash Reserves',   CashVal,       TStatusColors.ForCashFlow(CashVal));
  DrawMetricRow(32, 'Transfer Budget', TransVal,      CLR_ACCENT_INFO);
  DrawMetricRow(58, 'Annual Payroll',  AnnualWageVal, CLR_STATUS_WARNING);
  DrawMetricRow(84, 'Annual Wage Cap', AnnualCapVal,  CLR_ACCENT_PRIMARY);
end;

procedure TFraFinanceBoard.btnShiftToWageSmallClick(Sender: TObject);
begin
  ShiftBudget(-SHIFT_SMALL_TRANSFER);
end;

procedure TFraFinanceBoard.btnShiftToWageLargeClick(Sender: TObject);
begin
  ShiftBudget(-SHIFT_LARGE_TRANSFER);
end;

procedure TFraFinanceBoard.btnShiftToTransSmallClick(Sender: TObject);
begin
  ShiftBudget(SHIFT_SMALL_TRANSFER);
end;

procedure TFraFinanceBoard.btnShiftToTransLargeClick(Sender: TObject);
begin
  ShiftBudget(SHIFT_LARGE_TRANSFER);
end;

procedure TFraFinanceBoard.btnReqTransferClick(Sender: TObject);
begin
  HandleBoardRequest(brExtraTransferBudget);
end;

procedure TFraFinanceBoard.btnReqWageClick(Sender: TObject);
begin
  HandleBoardRequest(brExtraWageBudget);
end;

procedure TFraFinanceBoard.btnReqTimeClick(Sender: TObject);
begin
  HandleBoardRequest(brMoreTime);
end;

procedure TFraFinanceBoard.btnUpTrainClick(Sender: TObject);
begin
  TryUpgradeFacility(ftTraining, 'Training Ground');
end;

procedure TFraFinanceBoard.btnUpMedClick(Sender: TObject);
begin
  TryUpgradeFacility(ftMedical, 'Medical Center');
end;

procedure TFraFinanceBoard.btnUpYouthClick(Sender: TObject);
begin
  TryUpgradeFacility(ftAcademy, 'Youth Academy');
end;

end.
