unit uFrmTransferOffer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, Dialogs, ExtCtrls,
  StdCtrls, LCLType, Math,
  uAppConstants, uGameTypes, uMathRNG,   uCtrlCyberButton,
  uModelPlayer, uModelClub, uGameState,
  uTransferEngine, uEconomyEngine,
  uUITheme, uStatusColors, uFormatHelpers, uAssetManager, uFrmConfirmDialog;

type
  { Lightweight modal dialog for negotiating Transfer Offers & Free Agent Contracts.
    Provides live solvency checks, asking-price/wage presets, and atomic execution. }
  TFrmTransferOffer = class(TForm)
    pnlFrame: TPanel;
    pnlAccent: TPanel;
    pnlHeader: TPanel;
    pbPlayerPhoto: TPaintBox;
    pnlPosBadge: TPanel;
    lblPosBadge: TLabel;
    lblPlayerName: TLabel;
    lblPlayerSub: TLabel;
    pbSellerLogo: TPaintBox;
    pnlBudgetStrip: TPanel;
    lblTransferBudgetVal: TLabel;
    lblWageAvailVal: TLabel;
    lblWindowStatusVal: TLabel;
    pnlBody: TPanel;
    pnlFeeCard: TPanel;
    lblFeeHeader: TLabel;
    lblAskingHint: TLabel;
    edtFee: TEdit;
    btnFeeMinus: TButton;
    btnFeeMatch: TButton;
    btnFeePlus: TButton;
    pnlWageCard: TPanel;
    lblWageHeader: TLabel;
    lblDemandedHint: TLabel;
    edtWage: TEdit;
    btnWageMinus: TButton;
    btnWageMatch: TButton;
    btnWagePlus: TButton;
    lblContractYears: TLabel;
    cbContractYears: TComboBox;
    pnlPreviewCard: TPanel;
    lblPreviewHeader: TLabel;
    lblAffordabilityVal: TLabel;
    lblFeeVerdictVal: TLabel;
    lblWageVerdictVal: TLabel;
    pnlFooter: TPanel;
    btnSubmit: TButton;
    btnCancel: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure pbPlayerPhotoPaint(Sender: TObject);
    procedure pbSellerLogoPaint(Sender: TObject);
    procedure edtFeeChange(Sender: TObject);
    procedure edtWageChange(Sender: TObject);
    procedure btnFeeMinusClick(Sender: TObject);
    procedure btnFeeMatchClick(Sender: TObject);
    procedure btnFeePlusClick(Sender: TObject);
    procedure btnWageMinusClick(Sender: TObject);
    procedure btnWageMatchClick(Sender: TObject);
    procedure btnWagePlusClick(Sender: TObject);
    procedure btnSubmitClick(Sender: TObject);
    procedure btnCancelClick(Sender: TObject);
  private
    FState: TGameState;
    FBuyer: TClub;
    FSeller: TClub;
    FPlayer: TPlayer;
    FIsFreeAgent: Boolean;
    FAskingPrice: Int64;
    FDemandedWage: Integer;
    FUpdatingInputs: Boolean;
    FLastResult: TTransferNegotiationResult;

    procedure ApplyThemeLayout;
    function ParseNonNegInt64(const AStr: string; out AVal: Int64): Boolean; inline;
    procedure SetFeeValue(AFee: Int64);
    procedure SetWageValue(AWage: Integer);
    procedure UpdateLivePreview;
  public
    procedure Configure(ABuyer: TClub; APlayer: TPlayer; AState: TGameState = nil);

    class function Execute(ABuyer: TClub; APlayer: TPlayer;
      out ANegResult: TTransferNegotiationResult;
      AState: TGameState = nil; AOwner: TComponent = nil): Boolean; overload;
    class function Execute(ABuyer: TClub; APlayer: TPlayer;
      AState: TGameState = nil; AOwner: TComponent = nil): Boolean; overload; inline;

    property LastResult: TTransferNegotiationResult read FLastResult;
  end;

implementation

{$R *.lfm}

{ TFrmTransferOffer }

procedure TFrmTransferOffer.FormCreate(Sender: TObject);
begin
  FState          := nil;
  FBuyer          := nil;
  FSeller         := nil;
  FPlayer         := nil;
  FIsFreeAgent    := False;
  FAskingPrice    := 0;
  FDemandedWage   := 0;
  FUpdatingInputs := False;
  FLastResult.Clear;

  cbContractYears.Items.Clear;
  cbContractYears.Items.Add('1 Year');
  cbContractYears.Items.Add('2 Years');
  cbContractYears.Items.Add('3 Years');
  cbContractYears.Items.Add('4 Years');
  cbContractYears.Items.Add('5 Years');
  cbContractYears.ItemIndex := 2;

  ApplyThemeLayout;
end;

procedure TFrmTransferOffer.ApplyThemeLayout;
begin
  TUITheme.ApplyFormTheme(Self);
  Color := CLR_BORDER_DEFAULT;

  TUITheme.ApplyPanelTheme(pnlFrame, False);
  pnlFrame.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlAccent, False);
  pnlAccent.Color := CLR_ACCENT_INFO;

  TUITheme.ApplyPanelTheme(pnlHeader, False);
  pnlHeader.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlPosBadge, False);

  TUITheme.ApplyPanelTheme(pnlBudgetStrip, False);
  pnlBudgetStrip.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlFeeCard, True);
  TUITheme.ApplyPanelTheme(pnlWageCard, True);
  TUITheme.ApplyPanelTheme(pnlPreviewCard, True);

  TUITheme.ApplyPanelTheme(pnlFooter, False);
  pnlFooter.Color := CLR_BG_DARKEST;

  TUITheme.ApplyLabelTheme(lblPosBadge, UI_FONT_MD, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblPlayerName, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblPlayerSub, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyLabelTheme(lblTransferBudgetVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblWageAvailVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblWindowStatusVal, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);

  TUITheme.ApplyLabelTheme(lblFeeHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblAskingHint, UI_FONT_XS, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblWageHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblDemandedHint, UI_FONT_XS, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblContractYears, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyLabelTheme(lblPreviewHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblAffordabilityVal, UI_FONT_SM, CLR_STATUS_SUCCESS, True);
  TUITheme.ApplyLabelTheme(lblFeeVerdictVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblWageVerdictVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyEditTheme(edtFee);
  TUITheme.ApplyEditTheme(edtWage);

  cbContractYears.Color      := CLR_BG_DARKEST;
  cbContractYears.Font.Name  := UI_FONT_NAME;
  cbContractYears.Font.Size  := UI_FONT_SM;
  cbContractYears.Font.Color := CLR_TEXT_PRIMARY;
  TCyberButtonStyler.ApplyTo(Self)
end;

procedure TFrmTransferOffer.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Shift <> [] then
    Exit;

  if Key = VK_ESCAPE then
  begin
    Key := 0;
    ModalResult := mrCancel;
  end
  else if (Key = VK_RETURN) and btnSubmit.Enabled then
  begin
    Key := 0;
    btnSubmitClick(Self);
  end;
end;

procedure TFrmTransferOffer.pbPlayerPhotoPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
  BorderClr: TColor;
begin
  C := pbPlayerPhoto.Canvas;
  R := Rect(0, 0, pbPlayerPhoto.Width, pbPlayerPhoto.Height);
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_HEADER;
  C.FillRect(R);

  if FPlayer <> nil then
  begin
    BorderClr := TStatusColors.ForPosition(FPlayer.Position).Bg;
    AssetManager.DrawPlayerPhoto(C, R, FPlayer.Id, BorderClr);
  end
  else
    AssetManager.DrawPlayerPhoto(C, R, 0, CLR_BORDER_DEFAULT);
end;

procedure TFrmTransferOffer.pbSellerLogoPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
begin
  C := pbSellerLogo.Canvas;
  R := Rect(0, 0, pbSellerLogo.Width, pbSellerLogo.Height);
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_HEADER;
  C.FillRect(R);

  if FSeller <> nil then
    AssetManager.DrawClubLogo(C, R, FSeller.Id, FSeller.ShortName, CLR_ACCENT_INFO);
end;

function TFrmTransferOffer.ParseNonNegInt64(const AStr: string;
  out AVal: Int64): Boolean;
var
  Clean: string;
  I, N: Integer;
begin
  Clean := Trim(AStr);
  if Clean = '' then
  begin
    AVal := 0;
    Exit(True);
  end;

  N := 0;
  for I := 1 to Length(Clean) do
    if (Clean[I] >= '0') and (Clean[I] <= '9') then
    begin
      Inc(N);
      Clean[N] := Clean[I];
    end
    else if (Clean[I] <> ',') and (Clean[I] <> '.') and (Clean[I] <> '$') and (Clean[I] <> ' ') then
    begin
      AVal := 0;
      Exit(False);
    end;

  SetLength(Clean, N);
  if N = 0 then
  begin
    AVal := 0;
    Exit(True);
  end;

  Result := TryStrToInt64(Clean, AVal) and (AVal >= 0);
end;

procedure TFrmTransferOffer.SetFeeValue(AFee: Int64);
begin
  if AFee < 0 then
    AFee := 0;
  FUpdatingInputs := True;
  try
    edtFee.Text := IntToStr(AFee);
  finally
    FUpdatingInputs := False;
  end;
  UpdateLivePreview;
end;

procedure TFrmTransferOffer.SetWageValue(AWage: Integer);
begin
  if AWage < 250 then
    AWage := 250;
  FUpdatingInputs := True;
  try
    edtWage.Text := IntToStr(AWage);
  finally
    FUpdatingInputs := False;
  end;
  UpdateLivePreview;
end;

procedure TFrmTransferOffer.Configure(ABuyer: TClub; APlayer: TPlayer;
  AState: TGameState);
var
  PosPair: TStatusColorPair;
  SeasonYr: Integer;
  AvailWage: Int64;
  SellerName: string;
  WinOpen: Boolean;
begin
  FLastResult.Clear;
  FBuyer  := ABuyer;
  FPlayer := APlayer;
  if AState <> nil then
    FState := AState
  else
    FState := GameState;

  if (FBuyer = nil) or (FPlayer = nil) then
    Exit;

  if FState <> nil then
    SeasonYr := FState.SeasonYear
  else
    SeasonYr := 2026;

  FIsFreeAgent := FPlayer.ClubId <= 0;
  FSeller := nil;
  if (not FIsFreeAgent) and (FState <> nil) then
    FSeller := FState.FindClubById(FPlayer.ClubId);

  if FSeller <> nil then
    SellerName := FSeller.Name
  else if FIsFreeAgent then
    SellerName := 'Free Agent'
  else
    SellerName := 'Unknown Club';

  // Header
  PosPair := TStatusColors.ForPosition(FPlayer.Position);
  pnlPosBadge.Color      := PosPair.Bg;
  lblPosBadge.Caption    := PosToStr(FPlayer.Position);
  lblPosBadge.Font.Color := PosPair.Fg;

  lblPlayerName.Caption := FPlayer.GetFullName;
  lblPlayerSub.Caption  :=
    'Age ' + IntToStr(FPlayer.Age) + '  |  ' + SellerName +
    '  |  Val: ' + TFormatHelpers.FormatMoneyCompact(FPlayer.MarketValue);

  pbSellerLogo.Visible := FSeller <> nil;
  pbPlayerPhoto.Invalidate;
  pbSellerLogo.Invalidate;

  if FIsFreeAgent then
  begin
    Caption           := 'Sign Free Agent - ' + FPlayer.GetFullName;
    pnlAccent.Color   := CLR_ACCENT_PRIMARY;
    btnSubmit.Caption := 'Sign Free Agent';
  end
  else
  begin
    Caption           := 'Transfer Offer - ' + FPlayer.GetFullName;
    pnlAccent.Color   := CLR_ACCENT_INFO;
    btnSubmit.Caption := 'Submit Offer';
  end;

  // Budget Strip
  AvailWage := Int64(FBuyer.WageBudgetWeekly) - FBuyer.GetTotalWeeklyWages;
  lblTransferBudgetVal.Caption := 'Transfer Budget: ' + TFormatHelpers.FormatMoneyCompact(FBuyer.TransferBudget);
  lblWageAvailVal.Caption      := 'Avail. Wage: ' + TFormatHelpers.FormatWageWeekly(Integer(Max(Int64(0), AvailWage)));

  if FState <> nil then
  begin
    WinOpen := TTransferEngine.IsTransferWindowOpen(FState.CurrentDate);
    if WinOpen then
    begin
      lblWindowStatusVal.Caption    := TTransferEngine.GetTransferWindowName(FState.CurrentDate) + ' (Open)';
      lblWindowStatusVal.Font.Color := CLR_STATUS_SUCCESS;
    end
    else
    begin
      lblWindowStatusVal.Caption    := 'Transfer Window Closed';
      lblWindowStatusVal.Font.Color := CLR_STATUS_DANGER;
    end;
  end
  else
    lblWindowStatusVal.Caption := '';

  // Compute reference asking price & wage demand
  if FIsFreeAgent then
    FAskingPrice := 0
  else
    FAskingPrice := TTransferEngine.CalcAskingPrice(FPlayer, FSeller, SeasonYr);

  FDemandedWage := TTransferEngine.CalcDemandedWage(FPlayer, FBuyer);

  // Fee Card State
  edtFee.Enabled      := not FIsFreeAgent;
  btnFeeMinus.Enabled := not FIsFreeAgent;
  btnFeeMatch.Enabled := not FIsFreeAgent;
  btnFeePlus.Enabled  := not FIsFreeAgent;

  if FIsFreeAgent then
    lblAskingHint.Caption := 'Free Agent (No transfer fee required)'
  else
    lblAskingHint.Caption := 'Est. Club Valuation: ' + TFormatHelpers.FormatMoney(FAskingPrice);

  lblDemandedHint.Caption := 'Est. Wage Demand: ' + TFormatHelpers.FormatWageWeekly(FDemandedWage);

  // Default contract years based on player age
  if FPlayer.Age <= 25 then
    cbContractYears.ItemIndex := 3
  else if FPlayer.Age <= 30 then
    cbContractYears.ItemIndex := 2
  else
    cbContractYears.ItemIndex := 1;

  FUpdatingInputs := True;
  try
    edtFee.Text  := IntToStr(FAskingPrice);
    edtWage.Text := IntToStr(FDemandedWage);
  finally
    FUpdatingInputs := False;
  end;

  UpdateLivePreview;
end;

procedure TFrmTransferOffer.UpdateLivePreview;
var
  FeeVal, WageVal64, AvailWage: Int64;
  ValidFee, ValidWage, WindowOK, CanAfford: Boolean;
  Ratio: Double;
begin
  if (FBuyer = nil) or (FPlayer = nil) then
  begin
    btnSubmit.Enabled := False;
    Exit;
  end;

  if FIsFreeAgent then
  begin
    FeeVal := 0;
    ValidFee := True;
  end
  else
    ValidFee := ParseNonNegInt64(edtFee.Text, FeeVal);

  ValidWage := ParseNonNegInt64(edtWage.Text, WageVal64) and
               (WageVal64 >= 250) and (WageVal64 <= High(Integer));

  WindowOK := FIsFreeAgent or (FState = nil) or
              TTransferEngine.IsTransferWindowOpen(FState.CurrentDate);

  if (not ValidFee) or (not ValidWage) then
  begin
    lblAffordabilityVal.Caption    := 'Invalid numeric input (minimum wage $250/wk).';
    lblAffordabilityVal.Font.Color := CLR_STATUS_DANGER;
    lblFeeVerdictVal.Caption       := 'Club Reaction: -';
    lblWageVerdictVal.Caption      := 'Player Reaction: -';
    btnSubmit.Enabled              := False;
    Exit;
  end;

  AvailWage := Int64(FBuyer.WageBudgetWeekly) - FBuyer.GetTotalWeeklyWages;
  CanAfford := TEconomyEngine.CanAffordTransfer(FBuyer, FeeVal, Integer(WageVal64));

  if not WindowOK then
  begin
    lblAffordabilityVal.Caption    := 'Cannot submit: Transfer window is currently closed.';
    lblAffordabilityVal.Font.Color := CLR_STATUS_DANGER;
  end
  else if not CanAfford then
  begin
    if FeeVal > FBuyer.TransferBudget then
      lblAffordabilityVal.Caption := 'Fee exceeds available Transfer Budget (' +
                                     TFormatHelpers.FormatMoneyCompact(FBuyer.TransferBudget) + ').'
    else if FeeVal > FBuyer.CashBalance then
      lblAffordabilityVal.Caption := 'Fee exceeds club Cash Balance (' +
                                     TFormatHelpers.FormatMoneyCompact(FBuyer.CashBalance) + ').'
    else
      lblAffordabilityVal.Caption := 'Wage exceeds available Weekly Wage Budget (' +
                                     TFormatHelpers.FormatWageWeekly(Integer(Max(Int64(0), AvailWage))) + ').';
    lblAffordabilityVal.Font.Color := CLR_STATUS_DANGER;
  end
  else
  begin
    lblAffordabilityVal.Caption    := 'Financially Approved: Within transfer & wage budgets.';
    lblAffordabilityVal.Font.Color := CLR_STATUS_SUCCESS;
  end;

  // Fee Reaction Hint
  if FIsFreeAgent then
  begin
    lblFeeVerdictVal.Caption    := 'Club Reaction: Free Transfer (No club negotiation)';
    lblFeeVerdictVal.Font.Color := CLR_TEXT_SECONDARY;
  end
  else if FAskingPrice > 0 then
  begin
    Ratio := FeeVal / FAskingPrice;
    if Ratio >= 1.05 then
    begin
      lblFeeVerdictVal.Caption    := 'Club Reaction: Very likely to accept bid';
      lblFeeVerdictVal.Font.Color := CLR_STATUS_SUCCESS;
    end
    else if Ratio >= 0.90 then
    begin
      lblFeeVerdictVal.Caption    := 'Club Reaction: Competitive offer (negotiable)';
      lblFeeVerdictVal.Font.Color := CLR_STATUS_WARNING;
    end
    else
    begin
      lblFeeVerdictVal.Caption    := 'Club Reaction: Likely to be rejected as too low';
      lblFeeVerdictVal.Font.Color := CLR_STATUS_DANGER;
    end;
  end;

  // Wage Reaction Hint
  if FDemandedWage > 0 then
  begin
    Ratio := WageVal64 / FDemandedWage;
    if Ratio >= 1.0 then
    begin
      lblWageVerdictVal.Caption    := 'Player Reaction: Satisfied with personal terms';
      lblWageVerdictVal.Font.Color := CLR_STATUS_SUCCESS;
    end
    else if Ratio >= 0.88 then
    begin
      lblWageVerdictVal.Caption    := 'Player Reaction: Hesitant (slightly below demand)';
      lblWageVerdictVal.Font.Color := CLR_STATUS_WARNING;
    end
    else
    begin
      lblWageVerdictVal.Caption    := 'Player Reaction: Unlikely to accept wage offer';
      lblWageVerdictVal.Font.Color := CLR_STATUS_DANGER;
    end;
  end;

  btnSubmit.Enabled := WindowOK and CanAfford;
end;

procedure TFrmTransferOffer.edtFeeChange(Sender: TObject);
begin
  if not FUpdatingInputs then
    UpdateLivePreview;
end;

procedure TFrmTransferOffer.edtWageChange(Sender: TObject);
begin
  if not FUpdatingInputs then
    UpdateLivePreview;
end;

procedure TFrmTransferOffer.btnFeeMinusClick(Sender: TObject);
var
  Cur: Int64;
begin
  if ParseNonNegInt64(edtFee.Text, Cur) then
    SetFeeValue((Round(Cur * 0.90) div 1000) * 1000);
end;

procedure TFrmTransferOffer.btnFeeMatchClick(Sender: TObject);
begin
  SetFeeValue(FAskingPrice);
end;

procedure TFrmTransferOffer.btnFeePlusClick(Sender: TObject);
var
  Cur: Int64;
begin
  if ParseNonNegInt64(edtFee.Text, Cur) then
    SetFeeValue(Max(Cur + 5000, (Round(Cur * 1.10) div 1000) * 1000));
end;

procedure TFrmTransferOffer.btnWageMinusClick(Sender: TObject);
var
  Cur: Int64;
begin
  if ParseNonNegInt64(edtWage.Text, Cur) then
    SetWageValue(Integer((Round(Cur * 0.90) div 50) * 50));
end;

procedure TFrmTransferOffer.btnWageMatchClick(Sender: TObject);
begin
  SetWageValue(FDemandedWage);
end;

procedure TFrmTransferOffer.btnWagePlusClick(Sender: TObject);
var
  Cur: Int64;
begin
  if ParseNonNegInt64(edtWage.Text, Cur) then
    SetWageValue(Integer(Max(Cur + 100, (Round(Cur * 1.10) div 50) * 50)));
end;

procedure TFrmTransferOffer.btnSubmitClick(Sender: TObject);
var
  FeeVal, WageVal64: Int64;
  Years: Byte;
begin
  if (FBuyer = nil) or (FPlayer = nil) then
    Exit;

  if not ParseNonNegInt64(edtWage.Text, WageVal64) then
    Exit;

  if FIsFreeAgent then
  begin
    Years := Byte(ClampInt(cbContractYears.ItemIndex + 1, 1, 5));
    FLastResult := TTransferEngine.SignFreeAgent(
      FBuyer, FPlayer, Integer(WageVal64), Years, FState
    );
  end
  else
  begin
    if not ParseNonNegInt64(edtFee.Text, FeeVal) then
      Exit;
    FLastResult := TTransferEngine.SubmitTransferOffer(
      FBuyer, FPlayer, FeeVal, Integer(WageVal64), FState
    );
  end;

  TFrmConfirmDialog.ShowInfo('Transfer Negotiation', FLastResult.Message, 'OK', Self);

  if FLastResult.Outcome in [toCompleted, toPendingUserResponse] then
    ModalResult := mrOk
  else
    UpdateLivePreview;
end;

procedure TFrmTransferOffer.btnCancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

class function TFrmTransferOffer.Execute(ABuyer: TClub; APlayer: TPlayer;
  out ANegResult: TTransferNegotiationResult; AState: TGameState;
  AOwner: TComponent): Boolean;
var
  Frm: TFrmTransferOffer;
begin
  ANegResult.Clear;
  Result := False;
  if (ABuyer = nil) or (APlayer = nil) then
    Exit;

  Frm := TFrmTransferOffer.Create(AOwner);
  try
    Frm.Configure(ABuyer, APlayer, AState);
    Result := Frm.ShowModal = mrOk;
    ANegResult := Frm.LastResult;
  finally
    Frm.Free;
  end;
end;

class function TFrmTransferOffer.Execute(ABuyer: TClub; APlayer: TPlayer;
  AState: TGameState; AOwner: TComponent): Boolean;
var
  DummyRes: TTransferNegotiationResult;
begin
  Result := Execute(ABuyer, APlayer, DummyRes, AState, AOwner);
end;

end.
