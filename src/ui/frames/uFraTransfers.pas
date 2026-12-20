unit uFraTransfers;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, ExtCtrls, StdCtrls,
  LCLType, Math, uCtrlCyberButton,
  uAppConstants, uGameTypes,
  uModelPlayer, uModelClub, uModelTransfer, uGameState,
  uTransferEngine, uScoutingEngine, uEconomyEngine,
  uUITheme, uStatusColors, uFormatHelpers,
  uFrmPlayerProfile, uFrmTransferOffer, uFrmConfirmDialog;

type
  { Active sub-view inside the Transfer Hub }
  TTransferHubTab = (
    thtMarket,
    thtShortlist,
    thtOffers
  );

  { High-efficiency Transfer Market, Scouting Shortlist & Offers Management Frame.
    Uses compact pointer arrays with in-place QuickSort and owner-drawn list rows
    to handle thousands of database players smoothly on LCL/Win32. }
  TFraTransfers = class(TFrame)
    pnlTopBar: TPanel;
    lblTitle: TLabel;
    lblSummary: TLabel;
    lblWindowBadge: TLabel;
    btnTabMarket: TButton;
    btnTabShortlist: TButton;
    btnTabOffers: TButton;
    pnlBody: TPanel;
    pnlMarketView: TPanel;
    pnlFilterBar: TPanel;
    cbPosFilter: TComboBox;
    cbMarketFilter: TComboBox;
    cbAgeFilter: TComboBox;
    cbSortMode: TComboBox;
    edtSearch: TEdit;
    btnResetFilters: TButton;
    pnlColHeader: TPanel;
    pbColHeader: TPaintBox;
    lstMarket: TListBox;
    pnlMarketActions: TPanel;
    lblSelectionInfo: TLabel;
    btnViewProfile: TButton;
    btnScoutPlayer: TButton;
    btnToggleShortlist: TButton;
    btnMakeOffer: TButton;
    pnlOffersView: TPanel;
    pnlOffersToolbar: TPanel;
    lblOffersHeader: TLabel;
    cbOfferFilter: TComboBox;
    pnlOffersColHeader: TPanel;
    pbOffersColHeader: TPaintBox;
    lstOffers: TListBox;
    pnlOfferActions: TPanel;
    lblOfferSelInfo: TLabel;
    btnOfferProfile: TButton;
    btnAcceptOffer: TButton;
    btnRejectOffer: TButton;
    btnCancelOffer: TButton;
    procedure btnTabMarketClick(Sender: TObject);
    procedure btnTabShortlistClick(Sender: TObject);
    procedure btnTabOffersClick(Sender: TObject);
    procedure FilterControlChange(Sender: TObject);
    procedure btnResetFiltersClick(Sender: TObject);
    procedure pbColHeaderPaint(Sender: TObject);
    procedure lstMarketDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure lstMarketSelectionChange(Sender: TObject; User: Boolean);
    procedure lstMarketDblClick(Sender: TObject);
    procedure btnViewProfileClick(Sender: TObject);
    procedure btnScoutPlayerClick(Sender: TObject);
    procedure btnToggleShortlistClick(Sender: TObject);
    procedure btnMakeOfferClick(Sender: TObject);
    procedure cbOfferFilterChange(Sender: TObject);
    procedure pbOffersColHeaderPaint(Sender: TObject);
    procedure lstOffersDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure lstOffersSelectionChange(Sender: TObject; User: Boolean);
    procedure lstOffersDblClick(Sender: TObject);
    procedure btnOfferProfileClick(Sender: TObject);
    procedure btnAcceptOfferClick(Sender: TObject);
    procedure btnRejectOfferClick(Sender: TObject);
    procedure btnCancelOfferClick(Sender: TObject);
  private
    FState: TGameState;
    FClub: TClub;
    FActiveTab: TTransferHubTab;
    FUpdatingUI: Boolean;

    FVisiblePlayers: array of TPlayer;
    FVisibleCount: Integer;

    FVisibleOffers: array of TTransferOffer;
    FOfferCount: Integer;

    FOnTransfersChanged: TNotifyEvent;

    function ResolveState(AState: TGameState): TGameState; inline;
    procedure PopulateDropdowns;
    procedure ApplyThemeLayout;
    procedure SwitchTab(ATab: TTransferHubTab);

    function GetSelectedMarketPlayer: TPlayer; inline;
    function GetSelectedOffer: TTransferOffer; inline;
    function MatchesMarketFilter(APlayer: TPlayer; const ALowerQuery: string;
      ASeasonYear: Integer): Boolean;
    function CompareMarketPlayers(A, B: TPlayer): Integer;
    procedure QuickSortMarket(ALo, AHi: Integer);

    procedure RebuildMarketList(APreservePlayerId: Integer = 0);
    procedure RebuildOffersList(APreserveOfferId: Integer = 0);
    procedure UpdateTopSummary;
    procedure UpdateMarketActionButtons;
    procedure UpdateOfferActionButtons;
    procedure NotifyChanged; inline;
  public
    constructor Create(AOwner: TComponent); override;

    procedure RefreshTransfers(AClub: TClub = nil; AState: TGameState = nil);
    procedure OpenOffersTab;

    property ActiveTab: TTransferHubTab read FActiveTab;
    property OnTransfersChanged: TNotifyEvent read FOnTransfersChanged write FOnTransfersChanged;
  end;

implementation

{$R *.lfm}

const
  MAX_MARKET_DISPLAY_ROWS = 400;

{ TFraTransfers }

constructor TFraTransfers.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FState        := nil;
  FClub         := nil;
  FActiveTab    := thtMarket;
  FUpdatingUI   := False;
  FVisibleCount := 0;
  FOfferCount   := 0;

  PopulateDropdowns;
  ApplyThemeLayout;
  SwitchTab(thtMarket);
end;

function TFraTransfers.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else if FState <> nil then
    Result := FState
  else
    Result := GameState;
end;

procedure TFraTransfers.PopulateDropdowns;
begin
  FUpdatingUI := True;
  try
    cbPosFilter.Items.Clear;
    cbPosFilter.Items.Add('All Positions');
    cbPosFilter.Items.Add('GK');
    cbPosFilter.Items.Add('DEF');
    cbPosFilter.Items.Add('MID');
    cbPosFilter.Items.Add('FWD');
    cbPosFilter.ItemIndex := 0;

    cbMarketFilter.Items.Clear;
    cbMarketFilter.Items.Add('All External Players');
    cbMarketFilter.Items.Add('Transfer Listed');
    cbMarketFilter.Items.Add('Free Agents');
    cbMarketFilter.Items.Add('Expiring Contracts');
    cbMarketFilter.Items.Add('Affordable Now');
    cbMarketFilter.ItemIndex := 0;

    cbAgeFilter.Items.Clear;
    cbAgeFilter.Items.Add('Any Age');
    cbAgeFilter.Items.Add('U21 (<= 21)');
    cbAgeFilter.Items.Add('Prime (<= 26)');
    cbAgeFilter.Items.Add('Experienced (<= 30)');
    cbAgeFilter.ItemIndex := 0;

    cbSortMode.Items.Clear;
    cbSortMode.Items.Add('Sort: Market Value');
    cbSortMode.Items.Add('Sort: Overall');
    cbSortMode.Items.Add('Sort: Age (Youngest)');
    cbSortMode.Items.Add('Sort: Weekly Wage');
    cbSortMode.Items.Add('Sort: Contract Expiry');
    cbSortMode.ItemIndex := 0;

    cbOfferFilter.Items.Clear;
    cbOfferFilter.Items.Add('All Offers');
    cbOfferFilter.Items.Add('Pending Only');
    cbOfferFilter.Items.Add('Incoming Bids');
    cbOfferFilter.Items.Add('Outgoing Bids');
    cbOfferFilter.Items.Add('Completed');
    cbOfferFilter.ItemIndex := 0;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFraTransfers.ApplyThemeLayout;
  procedure StyleCombo(ACB: TComboBox);
  begin
    ACB.Color      := CLR_BG_DARKEST;
    ACB.Font.Name  := UI_FONT_NAME;
    ACB.Font.Size  := UI_FONT_SM;
    ACB.Font.Color := CLR_TEXT_PRIMARY;
  end;
begin
  Color := CLR_BG_MAIN;
  DoubleBuffered := True;

  TUITheme.ApplyPanelTheme(pnlTopBar, False);
  pnlTopBar.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlMarketView, False);
  pnlMarketView.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlFilterBar, False);
  pnlFilterBar.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlColHeader, False);
  pnlColHeader.Color := CLR_BG_DARKEST;
  TUITheme.ApplyPanelTheme(pnlMarketActions, False);
  pnlMarketActions.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlOffersView, False);
  pnlOffersView.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlOffersToolbar, False);
  pnlOffersToolbar.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlOffersColHeader, False);
  pnlOffersColHeader.Color := CLR_BG_DARKEST;
  TUITheme.ApplyPanelTheme(pnlOfferActions, False);
  pnlOfferActions.Color := CLR_BG_DARKEST;

  TUITheme.ApplyLabelTheme(lblTitle, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSummary, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblWindowBadge, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSelectionInfo, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblOffersHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblOfferSelInfo, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  StyleCombo(cbPosFilter);
  StyleCombo(cbMarketFilter);
  StyleCombo(cbAgeFilter);
  StyleCombo(cbSortMode);
  StyleCombo(cbOfferFilter);
  TUITheme.ApplyEditTheme(edtSearch);

  lstMarket.DoubleBuffered := True;
  lstMarket.Color          := CLR_BG_PANEL;
  lstMarket.BorderStyle    := bsNone;
  lstMarket.Style          := lbOwnerDrawFixed;
  lstMarket.ItemHeight     := 36;
  lstMarket.Font.Name      := UI_FONT_NAME;
  lstMarket.Font.Size      := UI_FONT_SM;
  lstMarket.Font.Color     := CLR_TEXT_PRIMARY;

  lstOffers.DoubleBuffered := True;
  lstOffers.Color          := CLR_BG_PANEL;
  lstOffers.BorderStyle    := bsNone;
  lstOffers.Style          := lbOwnerDrawFixed;
  lstOffers.ItemHeight     := 38;
  lstOffers.Font.Name      := UI_FONT_NAME;
  lstOffers.Font.Size      := UI_FONT_SM;
  lstOffers.Font.Color     := CLR_TEXT_PRIMARY;
  TCyberButtonStyler.ApplyTo(Self);
end;

procedure TFraTransfers.SwitchTab(ATab: TTransferHubTab);
  procedure StyleTabBtn(ABtn: TButton; AActive: Boolean);
  begin
    if AActive then
      ABtn.Font.Style := [fsBold]
    else
      ABtn.Font.Style := [];
  end;
begin
  FActiveTab := ATab;

  StyleTabBtn(btnTabMarket,    ATab = thtMarket);
  StyleTabBtn(btnTabShortlist, ATab = thtShortlist);
  StyleTabBtn(btnTabOffers,    ATab = thtOffers);

  pnlMarketView.Visible := (ATab = thtMarket) or (ATab = thtShortlist);
  pnlOffersView.Visible := (ATab = thtOffers);

  if ATab = thtOffers then
  begin
    RebuildOffersList;
    pbOffersColHeader.Invalidate;
  end
  else
  begin
    RebuildMarketList;
    pbColHeader.Invalidate;
  end;
end;

function TFraTransfers.GetSelectedMarketPlayer: TPlayer;
var
  Idx: Integer;
begin
  Idx := lstMarket.ItemIndex;
  if (Idx >= 0) and (Idx < FVisibleCount) then
    Result := FVisiblePlayers[Idx]
  else
    Result := nil;
end;

function TFraTransfers.GetSelectedOffer: TTransferOffer;
var
  Idx: Integer;
begin
  Idx := lstOffers.ItemIndex;
  if (Idx >= 0) and (Idx < FOfferCount) then
    Result := FVisibleOffers[Idx]
  else
    Result := nil;
end;

function TFraTransfers.MatchesMarketFilter(APlayer: TPlayer;
  const ALowerQuery: string; ASeasonYear: Integer): Boolean;
var
  OrdPos: Integer;
  AvailWage: Int64;
  ClubObj: TClub;
begin
  if (APlayer = nil) or APlayer.IsRetired then
    Exit(False);

  // Exclude own club players from external transfer market
  if (FClub <> nil) and (APlayer.ClubId = FClub.Id) then
    Exit(False);

  // Shortlist tab filter
  if FActiveTab = thtShortlist then
  begin
    if (FClub = nil) or (not TScoutingEngine.IsPlayerShortlisted(FClub.Id, APlayer.Id, FState)) then
      Exit(False);
  end;

  // Position filter
  if cbPosFilter.ItemIndex > 0 then
  begin
    OrdPos := Ord(APlayer.Position);
    case cbPosFilter.ItemIndex of
      1: if APlayer.Position <> posGK then Exit(False);
      2: if (APlayer.Position = posGK) or (OrdPos > 4) then Exit(False);
      3: if (OrdPos < 5) or (OrdPos > 9) then Exit(False);
      4: if OrdPos < 10 then Exit(False);
    end;
  end;

  // Market availability filter
  case cbMarketFilter.ItemIndex of
    1: if not APlayer.IsTransferListed then Exit(False);
    2: if APlayer.ClubId > 0 then Exit(False);
    3: if (APlayer.ClubId <= 0) or (APlayer.ContractEndYear > ASeasonYear + 1) then Exit(False);
    4:
      if FClub <> nil then
      begin
        AvailWage := Int64(FClub.WageBudgetWeekly) - FClub.GetTotalWeeklyWages;
        if ((APlayer.ClubId > 0) and (APlayer.MarketValue > FClub.TransferBudget)) or
           (APlayer.WageWeekly > AvailWage) then
          Exit(False);
      end;
  end;

  // Age bracket filter
  case cbAgeFilter.ItemIndex of
    1: if APlayer.Age > 21 then Exit(False);
    2: if APlayer.Age > 26 then Exit(False);
    3: if APlayer.Age > 30 then Exit(False);
  end;

  // Name / Position / Club search filter
  if ALowerQuery <> '' then
  begin
    if (Pos(ALowerQuery, LowerCase(APlayer.GetFullName)) = 0) and
       (Pos(ALowerQuery, LowerCase(PosToStr(APlayer.Position))) = 0) then
    begin
      ClubObj := nil;
      if (FState <> nil) and (APlayer.ClubId > 0) then
        ClubObj := FState.FindClubById(APlayer.ClubId);
      if (ClubObj = nil) or (Pos(ALowerQuery, LowerCase(ClubObj.Name)) = 0) then
        Exit(False);
    end;
  end;

  Result := True;
end;

function TFraTransfers.CompareMarketPlayers(A, B: TPlayer): Integer;
var
  OvrA, OvrB: Integer;
begin
  if A = B then
    Exit(0);

  Result := 0;
  case cbSortMode.ItemIndex of
    0: // Market Value DESC
      if B.MarketValue > A.MarketValue then Result := 1
      else if B.MarketValue < A.MarketValue then Result := -1;
    1: // Overall DESC (using visible midpoint for fog-of-war fairness)
      begin
        OvrA := TScoutingEngine.GetVisibleOverall(A, FClub).MaxVal;
        OvrB := TScoutingEngine.GetVisibleOverall(B, FClub).MaxVal;
        Result := OvrB - OvrA;
      end;
    2: // Age ASC
      Result := Integer(A.Age) - Integer(B.Age);
    3: // Weekly Wage ASC
      Result := A.WageWeekly - B.WageWeekly;
    4: // Contract Expiry ASC
      Result := Integer(A.ContractEndYear) - Integer(B.ContractEndYear);
  end;

  if Result = 0 then
    if B.MarketValue > A.MarketValue then Result := 1
    else if B.MarketValue < A.MarketValue then Result := -1;
  if Result = 0 then
    Result := A.Id - B.Id;
end;

procedure TFraTransfers.QuickSortMarket(ALo, AHi: Integer);
var
  I, J: Integer;
  Pivot, Tmp: TPlayer;
begin
  I := ALo;
  J := AHi;
  Pivot := FVisiblePlayers[(ALo + AHi) shr 1];

  repeat
    while CompareMarketPlayers(FVisiblePlayers[I], Pivot) < 0 do Inc(I);
    while CompareMarketPlayers(FVisiblePlayers[J], Pivot) > 0 do Dec(J);
    if I <= J then
    begin
      if I <> J then
      begin
        Tmp := FVisiblePlayers[I];
        FVisiblePlayers[I] := FVisiblePlayers[J];
        FVisiblePlayers[J] := Tmp;
      end;
      Inc(I);
      Dec(J);
    end;
  until I > J;

  if ALo < J then QuickSortMarket(ALo, J);
  if I < AHi then QuickSortMarket(I, AHi);
end;

procedure TFraTransfers.RebuildMarketList(APreservePlayerId: Integer);
var
  I, TotalP, SelIdx, SeasonYr, ShowCnt: Integer;
  Query: string;
  P: TPlayer;
begin
  FVisibleCount := 0;
  SelIdx := -1;

  if FState <> nil then
  begin
    SeasonYr := FState.SeasonYear;
    TotalP   := FState.Players.Count;
    if Length(FVisiblePlayers) < TotalP then
      SetLength(FVisiblePlayers, TotalP);

    Query := LowerCase(Trim(edtSearch.Text));
    for I := 0 to TotalP - 1 do
    begin
      P := FState.Players[I];
      if MatchesMarketFilter(P, Query, SeasonYr) then
      begin
        FVisiblePlayers[FVisibleCount] := P;
        Inc(FVisibleCount);
      end;
    end;

    if FVisibleCount > 1 then
      QuickSortMarket(0, FVisibleCount - 1);

    // Cap list box population to keep Win32 scroll thumb crisp
    ShowCnt := Min(FVisibleCount, MAX_MARKET_DISPLAY_ROWS);
    FVisibleCount := ShowCnt;

    if APreservePlayerId > 0 then
      for I := 0 to FVisibleCount - 1 do
        if FVisiblePlayers[I].Id = APreservePlayerId then
        begin
          SelIdx := I;
          Break;
        end;
  end;

  lstMarket.Items.BeginUpdate;
  try
    lstMarket.Items.Clear;
    for I := 0 to FVisibleCount - 1 do
      lstMarket.Items.Add('');
  finally
    lstMarket.Items.EndUpdate;
  end;

  if FVisibleCount > 0 then
  begin
    if SelIdx < 0 then
      SelIdx := 0;
    lstMarket.ItemIndex := SelIdx;
  end
  else
    lstMarket.ItemIndex := -1;

  UpdateMarketActionButtons;
end;

procedure TFraTransfers.RebuildOffersList(APreserveOfferId: Integer);
var
  I, TotalO, SelIdx, FilterIdx: Integer;
  O: TTransferOffer;
  IncludeOffer: Boolean;
begin
  FOfferCount := 0;
  SelIdx := -1;

  if (FState <> nil) and (FClub <> nil) then
  begin
    TotalO := FState.TransferOffers.Count;
    if Length(FVisibleOffers) < TotalO then
      SetLength(FVisibleOffers, TotalO);

    FilterIdx := cbOfferFilter.ItemIndex;

    // Newest offers first
    for I := TotalO - 1 downto 0 do
    begin
      O := FState.TransferOffers[I];
      if (O = nil) or ((O.FromClubId <> FClub.Id) and (O.ToClubId <> FClub.Id)) then
        Continue;

      IncludeOffer := True;
      case FilterIdx of
        1: IncludeOffer := O.Status = tosPending;
        2: IncludeOffer := O.ToClubId = FClub.Id;
        3: IncludeOffer := O.FromClubId = FClub.Id;
        4: IncludeOffer := O.Status = tosCompleted;
      end;

      if IncludeOffer then
      begin
        if (APreserveOfferId <> 0) and (O.Id = APreserveOfferId) then
          SelIdx := FOfferCount;
        FVisibleOffers[FOfferCount] := O;
        Inc(FOfferCount);
      end;
    end;
  end;

  lstOffers.Items.BeginUpdate;
  try
    lstOffers.Items.Clear;
    for I := 0 to FOfferCount - 1 do
      lstOffers.Items.Add('');
  finally
    lstOffers.Items.EndUpdate;
  end;

  if FOfferCount > 0 then
  begin
    if SelIdx < 0 then
      SelIdx := 0;
    lstOffers.ItemIndex := SelIdx;
  end
  else
    lstOffers.ItemIndex := -1;

  lblOffersHeader.Caption := 'CLUB TRANSFER OFFERS (' + IntToStr(FOfferCount) + ')';
  UpdateOfferActionButtons;
end;

procedure TFraTransfers.UpdateTopSummary;
var
  AvailWage: Int64;
  PendingIn, I: Integer;
  O: TTransferOffer;
  WinOpen: Boolean;
begin
  if (FClub = nil) or (FState = nil) then
  begin
    lblSummary.Caption     := 'No club loaded';
    lblWindowBadge.Caption := '';
    Exit;
  end;

  AvailWage := Max(Int64(0), Int64(FClub.WageBudgetWeekly) - FClub.GetTotalWeeklyWages);
  lblSummary.Caption :=
    FClub.Name + '  |  Transfer Budget: ' + TFormatHelpers.FormatMoneyCompact(FClub.TransferBudget) +
    '  |  Avail. Wage: ' + TFormatHelpers.FormatWageWeekly(Integer(AvailWage)) +
    '  |  Cash: ' + TFormatHelpers.FormatMoneyCompact(FClub.CashBalance);

  WinOpen := TTransferEngine.IsTransferWindowOpen(FState.CurrentDate);
  if WinOpen then
  begin
    lblWindowBadge.Caption    := TTransferEngine.GetTransferWindowName(FState.CurrentDate) + ' OPEN';
    lblWindowBadge.Font.Color := CLR_STATUS_SUCCESS;
  end
  else
  begin
    lblWindowBadge.Caption    := 'WINDOW CLOSED (Free Agents Only)';
    lblWindowBadge.Font.Color := CLR_STATUS_WARNING;
  end;

  PendingIn := 0;
  for I := 0 to FState.TransferOffers.Count - 1 do
  begin
    O := FState.TransferOffers[I];
    if (O <> nil) and (O.Status = tosPending) and
       ((O.ToClubId = FClub.Id) or (O.FromClubId = FClub.Id)) then
      Inc(PendingIn);
  end;

  if PendingIn > 0 then
    btnTabOffers.Caption := 'Offers (' + IntToStr(PendingIn) + ')'
  else
    btnTabOffers.Caption := 'Offers';
end;

procedure TFraTransfers.UpdateMarketActionButtons;
var
  P: TPlayer;
  Known, Shortlisted: Boolean;
begin
  P := GetSelectedMarketPlayer;
  if (P = nil) or (FClub = nil) then
  begin
    lblSelectionInfo.Caption   := IntToStr(FVisibleCount) + ' players shown';
    btnViewProfile.Enabled     := False;
    btnScoutPlayer.Enabled     := False;
    btnToggleShortlist.Enabled := False;
    btnMakeOffer.Enabled       := False;
    Exit;
  end;

  Known       := TScoutingEngine.IsPlayerKnownToClub(P, FClub);
  Shortlisted := TScoutingEngine.IsPlayerShortlisted(FClub.Id, P.Id, FState);

  lblSelectionInfo.Caption :=
    P.GetFullName + ' (' + PosToStr(P.Position) + ', Age ' + IntToStr(P.Age) +
    ')  |  Showing ' + IntToStr(FVisibleCount) + ' players';

  btnViewProfile.Enabled     := True;
  btnScoutPlayer.Enabled     := not Known;
  btnToggleShortlist.Enabled := True;
  btnMakeOffer.Enabled       := True;

  if Shortlisted then
    btnToggleShortlist.Caption := 'Remove Shortlist'
  else
    btnToggleShortlist.Caption := 'Add Shortlist';

  if P.ClubId <= 0 then
    btnMakeOffer.Caption := 'Sign Free Agent'
  else
    btnMakeOffer.Caption := 'Make Offer';
end;

procedure TFraTransfers.UpdateOfferActionButtons;
var
  O: TTransferOffer;
  P: TPlayer;
  IsIncoming, IsPending: Boolean;
begin
  O := GetSelectedOffer;
  if (O = nil) or (FClub = nil) or (FState = nil) then
  begin
    lblOfferSelInfo.Caption := 'Select an offer to manage';
    btnOfferProfile.Enabled := False;
    btnAcceptOffer.Enabled  := False;
    btnRejectOffer.Enabled  := False;
    btnCancelOffer.Enabled  := False;
    Exit;
  end;

  P          := FState.FindPlayerById(O.PlayerId);
  IsIncoming := O.ToClubId = FClub.Id;
  IsPending  := O.Status = tosPending;

  if P <> nil then
    lblOfferSelInfo.Caption :=
      P.GetFullName + '  |  Fee: ' + TFormatHelpers.FormatMoneyCompact(O.OfferFee) +
      '  |  Status: ' + TFormatHelpers.FormatOfferStatus(O.Status)
  else
    lblOfferSelInfo.Caption := 'Status: ' + TFormatHelpers.FormatOfferStatus(O.Status);

  btnOfferProfile.Enabled := P <> nil;
  btnAcceptOffer.Enabled  := IsPending and IsIncoming;
  btnRejectOffer.Enabled  := IsPending and IsIncoming;
  btnCancelOffer.Enabled  := IsPending and (not IsIncoming);
end;

procedure TFraTransfers.NotifyChanged;
begin
  if Assigned(FOnTransfersChanged) then
    FOnTransfersChanged(Self);
end;

procedure TFraTransfers.RefreshTransfers(AClub: TClub; AState: TGameState);
begin
  FState := ResolveState(AState);
  if AClub <> nil then
    FClub := AClub
  else if FState <> nil then
    FClub := FState.GetUserClub
  else
    FClub := nil;

  UpdateTopSummary;
  if FActiveTab = thtOffers then
    RebuildOffersList
  else
    RebuildMarketList;
end;

procedure TFraTransfers.OpenOffersTab;
begin
  SwitchTab(thtOffers);
end;

procedure TFraTransfers.btnTabMarketClick(Sender: TObject);
begin
  SwitchTab(thtMarket);
end;

procedure TFraTransfers.btnTabShortlistClick(Sender: TObject);
begin
  SwitchTab(thtShortlist);
end;

procedure TFraTransfers.btnTabOffersClick(Sender: TObject);
begin
  SwitchTab(thtOffers);
end;

procedure TFraTransfers.FilterControlChange(Sender: TObject);
begin
  if not FUpdatingUI then
    RebuildMarketList;
end;

procedure TFraTransfers.btnResetFiltersClick(Sender: TObject);
begin
  FUpdatingUI := True;
  try
    cbPosFilter.ItemIndex    := 0;
    cbMarketFilter.ItemIndex := 0;
    cbAgeFilter.ItemIndex    := 0;
    cbSortMode.ItemIndex     := 0;
    edtSearch.Text           := '';
  finally
    FUpdatingUI := False;
  end;
  RebuildMarketList;
end;

procedure TFraTransfers.pbColHeaderPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XStat, XExp, XWage, XVal, XOvr, XAge, XClub: Integer;
  TS: TTextStyle;
  procedure DrawCol(ALeft, ARight: Integer; const ACap: string; AAlign: TAlignment);
  begin
    TS.Alignment := AAlign;
    C.TextRect(Rect(ALeft, 0, ARight, H), ALeft, 0, ACap, TS);
  end;
begin
  W := pbColHeader.Width;
  H := pbColHeader.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbColHeader.Canvas;
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_DARKEST;
  C.FillRect(Rect(0, 0, W, H));

  C.Pen.Style := psSolid;
  C.Pen.Color := CLR_BORDER_DEFAULT;
  C.Line(0, H - 1, W, H - 1);

  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_XS;
  C.Font.Style  := [fsBold];
  C.Font.Color  := CLR_TEXT_SECONDARY;

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  XStat := W - 82;
  XExp  := XStat - 68;
  XWage := XExp - 78;
  XVal  := XWage - 78;
  XOvr  := XVal - 62;
  XAge  := XOvr - 40;
  XClub := XAge - 168;

  DrawCol(8, 52, 'POS', taCenter);
  DrawCol(58, XClub - 4, 'PLAYER', taLeftJustify);
  DrawCol(XClub, XAge - 4, 'CLUB', taLeftJustify);
  DrawCol(XAge, XOvr, 'AGE', taCenter);
  DrawCol(XOvr, XVal, 'OVR', taCenter);
  DrawCol(XVal, XWage - 4, 'VALUE', taRightJustify);
  DrawCol(XWage, XExp - 4, 'WAGE', taRightJustify);
  DrawCol(XExp, XStat, 'EXP', taCenter);
  DrawCol(XStat, W - 8, 'STATUS', taCenter);
end;

procedure TFraTransfers.lstMarketDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  P: TPlayer;
  ClubObj: TClub;
  W, XStat, XExp, XWage, XVal, XOvr, XAge, XClub, SeasonYr: Integer;
  BgClr: TColor;
  PosPair: TStatusColorPair;
  OvrRange: TScoutAttrRange;
  ClubName, TagTxt: string;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FVisibleCount) then
    Exit;

  P := FVisiblePlayers[Index];
  if P = nil then
    Exit;

  if FState <> nil then
    SeasonYr := FState.SeasonYear
  else
    SeasonYr := 2026;

  C := lstMarket.Canvas;
  W := ARect.Right - ARect.Left;

  if odSelected in State then
    BgClr := CLR_BG_SELECTED
  else if (Index and 1) = 1 then
    BgClr := CLR_BG_ROW_ALT
  else
    BgClr := CLR_BG_PANEL;

  C.Brush.Style := bsSolid;
  C.Brush.Color := BgClr;
  C.FillRect(ARect);

  C.Pen.Style := psSolid;
  C.Pen.Color := CLR_BORDER_SUBTLE;
  C.Line(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1);

  XStat := ARect.Left + W - 82;
  XExp  := XStat - 68;
  XWage := XExp - 78;
  XVal  := XWage - 78;
  XOvr  := XVal - 62;
  XAge  := XOvr - 40;
  XClub := XAge - 168;

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  // 1. Position Badge
  PosPair := TStatusColors.ForPosition(P.Position);
  C.Font.Name  := UI_FONT_NAME;
  C.Font.Size  := UI_FONT_XS;
  C.Font.Style := [fsBold];
  TUITheme.DrawBadge(
    C, Rect(ARect.Left + 8, ARect.Top + 6, ARect.Left + 50, ARect.Bottom - 7),
    PosToStr(P.Position), PosPair.Bg, PosPair.Fg
  );

  // 2. Player Name
  C.Brush.Style := bsClear;
  C.Font.Size   := UI_FONT_SM;
  C.Font.Style  := [fsBold];
  C.Font.Color  := CLR_TEXT_PRIMARY;
  TS.Alignment  := taLeftJustify;
  C.TextRect(
    Rect(ARect.Left + 58, ARect.Top, XClub - 4, ARect.Bottom),
    ARect.Left + 58, ARect.Top, P.GetFullName, TS
  );

  // 3. Club Name
  ClubObj := nil;
  if (FState <> nil) and (P.ClubId > 0) then
    ClubObj := FState.FindClubById(P.ClubId);
  if ClubObj <> nil then
  begin
    ClubName     := ClubObj.Name;
    C.Font.Color := CLR_TEXT_SECONDARY;
  end
  else
  begin
    ClubName     := 'Free Agent';
    C.Font.Color := CLR_ACCENT_PRIMARY;
  end;
  C.Font.Style := [];
  C.TextRect(Rect(XClub, ARect.Top, XAge - 4, ARect.Bottom), XClub, ARect.Top, ClubName, TS);

  // 4. Age
  C.Font.Color := CLR_TEXT_SECONDARY;
  TS.Alignment := taCenter;
  C.TextRect(Rect(XAge, ARect.Top, XOvr, ARect.Bottom), XAge, ARect.Top, IntToStr(P.Age), TS);

  // 5. Fog-of-War Aware OVR
  OvrRange := TScoutingEngine.GetVisibleOverall(P, FClub);
  C.Font.Style := [fsBold];
  if OvrRange.IsExact then
    C.Font.Color := TStatusColors.ForOverall(OvrRange.MinVal)
  else
    C.Font.Color := CLR_TEXT_SECONDARY;
  C.TextRect(Rect(XOvr, ARect.Top, XVal, ARect.Bottom), XOvr, ARect.Top, OvrRange.ToDisplayStr, TS);

  // 6. Market Value
  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_PRIMARY;
  TS.Alignment := taRightJustify;
  if P.ClubId <= 0 then
    C.TextRect(Rect(XVal, ARect.Top, XWage - 4, ARect.Bottom), XVal, ARect.Top, 'Free', TS)
  else
    C.TextRect(Rect(XVal, ARect.Top, XWage - 4, ARect.Bottom), XVal, ARect.Top,
      TFormatHelpers.FormatMoneyCompact(P.MarketValue), TS);

  // 7. Weekly Wage
  C.Font.Color := CLR_TEXT_SECONDARY;
  C.TextRect(Rect(XWage, ARect.Top, XExp - 4, ARect.Bottom), XWage, ARect.Top,
    TFormatHelpers.FormatWageWeekly(P.WageWeekly), TS);

  // 8. Contract Expiry
  TS.Alignment := taCenter;
  if (P.ClubId > 0) and (P.ContractEndYear <= SeasonYr + 1) then
    C.Font.Color := CLR_STATUS_WARNING
  else
    C.Font.Color := CLR_TEXT_SECONDARY;
  C.TextRect(Rect(XExp, ARect.Top, XStat, ARect.Bottom), XExp, ARect.Top,
    TFormatHelpers.FormatContractExpiry(P.ContractEndYear, SeasonYr), TS);

  // 9. Market Status Tag
  C.Font.Size  := 7;
  C.Font.Style := [fsBold];
  if P.ClubId <= 0 then
  begin
    TagTxt := 'FREE';
    TUITheme.DrawBadge(C, Rect(XStat + 6, ARect.Top + 7, ARect.Right - 8, ARect.Bottom - 8),
      TagTxt, CLR_ACCENT_PRIMARY, CLR_TEXT_INVERSE);
  end
  else if P.IsTransferListed then
  begin
    TagTxt := 'LISTED';
    TUITheme.DrawBadge(C, Rect(XStat + 6, ARect.Top + 7, ARect.Right - 8, ARect.Bottom - 8),
      TagTxt, CLR_STATUS_WARNING, CLR_TEXT_INVERSE);
  end
  else if (FClub <> nil) and TScoutingEngine.IsPlayerShortlisted(FClub.Id, P.Id, FState) then
  begin
    TagTxt := 'SHORTLIST';
    TUITheme.DrawBadge(C, Rect(XStat + 6, ARect.Top + 7, ARect.Right - 8, ARect.Bottom - 8),
      TagTxt, CLR_ACCENT_INFO, CLR_TEXT_PRIMARY);
  end;
end;

procedure TFraTransfers.lstMarketSelectionChange(Sender: TObject; User: Boolean);
begin
  UpdateMarketActionButtons;
end;

procedure TFraTransfers.lstMarketDblClick(Sender: TObject);
begin
  btnViewProfileClick(Sender);
end;

procedure TFraTransfers.btnViewProfileClick(Sender: TObject);
var
  P: TPlayer;
  Pid: Integer;
begin
  P := GetSelectedMarketPlayer;
  if P = nil then
    Exit;

  Pid := P.Id;
  if TFrmPlayerProfile.Execute(P, FClub, FState, Self) then
  begin
    UpdateTopSummary;
    RebuildMarketList(Pid);
    NotifyChanged;
  end;
end;

procedure TFraTransfers.btnScoutPlayerClick(Sender: TObject);
var
  P: TPlayer;
begin
  P := GetSelectedMarketPlayer;
  if (P = nil) or (FClub = nil) then
    Exit;

  TScoutingEngine.ScoutPlayer(P, FClub, True, FState);
  lstMarket.Invalidate;
  UpdateMarketActionButtons;
  NotifyChanged;
end;

procedure TFraTransfers.btnToggleShortlistClick(Sender: TObject);
var
  P: TPlayer;
  Pid: Integer;
begin
  P := GetSelectedMarketPlayer;
  if (P = nil) or (FClub = nil) then
    Exit;

  Pid := P.Id;
  if TScoutingEngine.IsPlayerShortlisted(FClub.Id, Pid, FState) then
    TScoutingEngine.RemoveFromShortlist(FClub.Id, Pid, FState)
  else
    TScoutingEngine.AddToShortlist(FClub.Id, Pid, FState);

  if FActiveTab = thtShortlist then
    RebuildMarketList(Pid)
  else
  begin
    lstMarket.Invalidate;
    UpdateMarketActionButtons;
  end;
  NotifyChanged;
end;

procedure TFraTransfers.btnMakeOfferClick(Sender: TObject);
var
  P: TPlayer;
  Pid: Integer;
begin
  P := GetSelectedMarketPlayer;
  if (P = nil) or (FClub = nil) then
    Exit;

  Pid := P.Id;
  if TFrmTransferOffer.Execute(FClub, P, FState, Self) then
  begin
    UpdateTopSummary;
    RebuildMarketList(Pid);
    NotifyChanged;
  end;
end;

procedure TFraTransfers.cbOfferFilterChange(Sender: TObject);
begin
  if not FUpdatingUI then
    RebuildOffersList;
end;

procedure TFraTransfers.pbOffersColHeaderPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XStat, XDate, XWage, XFee, XClub: Integer;
  TS: TTextStyle;
  procedure DrawCol(ALeft, ARight: Integer; const ACap: string; AAlign: TAlignment);
  begin
    TS.Alignment := AAlign;
    C.TextRect(Rect(ALeft, 0, ARight, H), ALeft, 0, ACap, TS);
  end;
begin
  W := pbOffersColHeader.Width;
  H := pbOffersColHeader.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbOffersColHeader.Canvas;
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_DARKEST;
  C.FillRect(Rect(0, 0, W, H));

  C.Pen.Style := psSolid;
  C.Pen.Color := CLR_BORDER_DEFAULT;
  C.Line(0, H - 1, W, H - 1);

  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_XS;
  C.Font.Style  := [fsBold];
  C.Font.Color  := CLR_TEXT_SECONDARY;

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  XStat := W - 98;
  XDate := XStat - 94;
  XWage := XDate - 90;
  XFee  := XWage - 96;
  XClub := XFee - 196;

  DrawCol(8, 76, 'TYPE', taCenter);
  DrawCol(84, XClub - 4, 'PLAYER', taLeftJustify);
  DrawCol(XClub, XFee - 4, 'COUNTERPARTY', taLeftJustify);
  DrawCol(XFee, XWage - 4, 'FEE', taRightJustify);
  DrawCol(XWage, XDate - 4, 'WAGE', taRightJustify);
  DrawCol(XDate, XStat, 'DATE', taCenter);
  DrawCol(XStat, W - 8, 'STATUS', taCenter);
end;

procedure TFraTransfers.lstOffersDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  O: TTransferOffer;
  P: TPlayer;
  OtherClub: TClub;
  W, XStat, XDate, XWage, XFee, XClub: Integer;
  BgClr: TColor;
  IsIncoming: Boolean;
  StatPair: TStatusColorPair;
  PlayerTxt, ClubTxt, FeeTxt: string;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FOfferCount) or (FState = nil) or (FClub = nil) then
    Exit;

  O := FVisibleOffers[Index];
  if O = nil then
    Exit;

  C := lstOffers.Canvas;
  W := ARect.Right - ARect.Left;

  if odSelected in State then
    BgClr := CLR_BG_SELECTED
  else if (Index and 1) = 1 then
    BgClr := CLR_BG_ROW_ALT
  else
    BgClr := CLR_BG_PANEL;

  C.Brush.Style := bsSolid;
  C.Brush.Color := BgClr;
  C.FillRect(ARect);

  C.Pen.Style := psSolid;
  C.Pen.Color := CLR_BORDER_SUBTLE;
  C.Line(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1);

  XStat := ARect.Left + W - 98;
  XDate := XStat - 94;
  XWage := XDate - 90;
  XFee  := XWage - 96;
  XClub := XFee - 196;

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  IsIncoming := O.ToClubId = FClub.Id;

  // 1. Direction Badge
  C.Font.Name  := UI_FONT_NAME;
  C.Font.Size  := 7;
  C.Font.Style := [fsBold];
  if IsIncoming then
    TUITheme.DrawBadge(C, Rect(ARect.Left + 8, ARect.Top + 7, ARect.Left + 74, ARect.Bottom - 8),
      'INCOMING', CLR_ACCENT_GOLD, CLR_TEXT_INVERSE)
  else
    TUITheme.DrawBadge(C, Rect(ARect.Left + 8, ARect.Top + 7, ARect.Left + 74, ARect.Bottom - 8),
      'OUTGOING', CLR_ACCENT_INFO, CLR_TEXT_PRIMARY);

  // 2. Player
  P := FState.FindPlayerById(O.PlayerId);
  if P <> nil then
    PlayerTxt := P.GetFullName + ' (' + PosToStr(P.Position) + ')'
  else
    PlayerTxt := 'Player #' + IntToStr(O.PlayerId);

  C.Brush.Style := bsClear;
  C.Font.Size   := UI_FONT_SM;
  C.Font.Style  := [fsBold];
  C.Font.Color  := CLR_TEXT_PRIMARY;
  TS.Alignment  := taLeftJustify;
  C.TextRect(Rect(ARect.Left + 84, ARect.Top, XClub - 4, ARect.Bottom),
    ARect.Left + 84, ARect.Top, PlayerTxt, TS);

  // 3. Counterparty Club
  if IsIncoming then
    OtherClub := FState.FindClubById(O.FromClubId)
  else if O.ToClubId > 0 then
    OtherClub := FState.FindClubById(O.ToClubId)
  else
    OtherClub := nil;

  if OtherClub <> nil then
    ClubTxt := OtherClub.Name
  else
    ClubTxt := 'Free Agency';

  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_SECONDARY;
  C.TextRect(Rect(XClub, ARect.Top, XFee - 4, ARect.Bottom), XClub, ARect.Top, ClubTxt, TS);

  // 4. Transfer Fee
  if O.OfferFee <= 0 then
    FeeTxt := 'Free'
  else
    FeeTxt := TFormatHelpers.FormatMoneyCompact(O.OfferFee);

  C.Font.Style := [fsBold];
  C.Font.Color := CLR_TEXT_PRIMARY;
  TS.Alignment := taRightJustify;
  C.TextRect(Rect(XFee, ARect.Top, XWage - 4, ARect.Bottom), XFee, ARect.Top, FeeTxt, TS);

  // 5. Weekly Wage
  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_SECONDARY;
  C.TextRect(Rect(XWage, ARect.Top, XDate - 4, ARect.Bottom), XWage, ARect.Top,
    TFormatHelpers.FormatWageWeekly(O.OfferWageWeekly), TS);

  // 6. Created Date
  TS.Alignment := taCenter;
  C.TextRect(Rect(XDate, ARect.Top, XStat, ARect.Bottom), XDate, ARect.Top,
    TFormatHelpers.FormatISODateShort(O.CreatedDate), TS);

  // 7. Offer Status Badge
  StatPair := TStatusColors.ForTransferOfferStatus(O.Status);
  C.Font.Size  := 7;
  C.Font.Style := [fsBold];
  TUITheme.DrawBadge(
    C, Rect(XStat + 6, ARect.Top + 7, ARect.Right - 8, ARect.Bottom - 8),
    UpperCase(TFormatHelpers.FormatOfferStatus(O.Status)),
    StatPair.Bg, StatPair.Fg
  );
end;

procedure TFraTransfers.lstOffersSelectionChange(Sender: TObject; User: Boolean);
begin
  UpdateOfferActionButtons;
end;

procedure TFraTransfers.lstOffersDblClick(Sender: TObject);
begin
  btnOfferProfileClick(Sender);
end;

procedure TFraTransfers.btnOfferProfileClick(Sender: TObject);
var
  O: TTransferOffer;
  P: TPlayer;
begin
  O := GetSelectedOffer;
  if (O = nil) or (FState = nil) then
    Exit;

  P := FState.FindPlayerById(O.PlayerId);
  if (P <> nil) and TFrmPlayerProfile.Execute(P, FClub, FState, Self) then
  begin
    UpdateTopSummary;
    RebuildOffersList(O.Id);
    NotifyChanged;
  end;
end;

procedure TFraTransfers.btnAcceptOfferClick(Sender: TObject);
var
  O: TTransferOffer;
  NegRes: TTransferNegotiationResult;
begin
  O := GetSelectedOffer;
  if (O = nil) or (FState = nil) then
    Exit;

  if TFrmConfirmDialog.Confirm(
    'Accept Transfer Offer',
    'Accept the transfer bid of ' + TFormatHelpers.FormatMoney(O.OfferFee) + '?',
    'Accept Bid', Self
  ) then
  begin
    NegRes := TTransferEngine.AcceptIncomingOffer(O.Id, FState);
    TFrmConfirmDialog.ShowInfo('Transfer Offer', NegRes.Message, 'OK', Self);
    UpdateTopSummary;
    RebuildOffersList(O.Id);
    NotifyChanged;
  end;
end;

procedure TFraTransfers.btnRejectOfferClick(Sender: TObject);
var
  O: TTransferOffer;
begin
  O := GetSelectedOffer;
  if (O = nil) or (FState = nil) then
    Exit;

  if TTransferEngine.RejectIncomingOffer(O.Id, FState) then
  begin
    UpdateTopSummary;
    RebuildOffersList(O.Id);
    NotifyChanged;
  end;
end;

procedure TFraTransfers.btnCancelOfferClick(Sender: TObject);
var
  O: TTransferOffer;
begin
  O := GetSelectedOffer;
  if (O = nil) or (FState = nil) then
    Exit;

  if TTransferEngine.CancelOutgoingOffer(O.Id, FState) then
  begin
    UpdateTopSummary;
    RebuildOffersList(O.Id);
    NotifyChanged;
  end;
end;

end.

