unit uFrmPlayerProfile;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, Dialogs, ExtCtrls,
  StdCtrls, LCLType, Math,
  uAppConstants, uGameTypes, uCtrlCyberButton,
  uModelPlayer, uModelClub, uGameState,
  uScoutingEngine, uTransferEngine, uPlayerLifecycleEngine,
  uUITheme, uStatusColors, uFormatHelpers, uAssetManager,
  uCtrlProgressBar, uCtrlFormBadges, uFrmConfirmDialog;

type
  { Lightweight, Fog-of-War aware Player Profile & Quick-Action modal dialog }
  TFrmPlayerProfile = class(TForm)
    pnlFrame: TPanel;
    pnlHeader: TPanel;
    pbPlayerPhoto: TPaintBox;
    pnlPosBadge: TPanel;
    lblPosBadge: TLabel;
    lblPlayerName: TLabel;
    lblSubHeader: TLabel;
    pnlRatingsBox: TPanel;
    lblOvrCaption: TLabel;
    lblOvrValue: TLabel;
    lblPotCaption: TLabel;
    lblPotValue: TLabel;
    pnlStatusStrip: TPanel;
    lblCondCaption: TLabel;
    pnlCondHost: TPanel;
    lblSharpCaption: TLabel;
    pnlSharpHost: TPanel;
    lblMoraleCaption: TLabel;
    pnlMoraleHost: TPanel;
    lblFormCaption: TLabel;
    pnlFormHost: TPanel;
    pnlBody: TPanel;
    pnlLeftAttrs: TPanel;
    lblAttrsHeader: TLabel;
    pbAttributes: TPaintBox;
    pnlRightInfo: TPanel;
    pnlContractCard: TPanel;
    pbClubLogo: TPaintBox;
    lblContractHeader: TLabel;
    lblClubVal: TLabel;
    lblValueVal: TLabel;
    lblWageVal: TLabel;
    lblContractVal: TLabel;
    lblAvailabilityVal: TLabel;
    pnlStatsCard: TPanel;
    lblStatsHeader: TLabel;
    lblAppsVal: TLabel;
    lblGoalsAssistsVal: TLabel;
    lblAvgRatingVal: TLabel;
    lblDisciplineVal: TLabel;
    lblScoutVerdictVal: TLabel;
    pnlFooter: TPanel;
    btnPrimaryAction: TButton;
    btnSecondaryAction: TButton;
    btnTertiaryAction: TButton;
    btnClose: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure pbPlayerPhotoPaint(Sender: TObject);
    procedure pbClubLogoPaint(Sender: TObject);
    procedure pbAttributesPaint(Sender: TObject);
    procedure btnPrimaryActionClick(Sender: TObject);
    procedure btnSecondaryActionClick(Sender: TObject);
    procedure btnTertiaryActionClick(Sender: TObject);
    procedure btnCloseClick(Sender: TObject);
  private
    FState: TGameState;
    FUserClub: TClub;
    FPlayer: TPlayer;
    FStateChanged: Boolean;

    // Cached club metadata for zero-lookup logo painting
    FClubId: Integer;
    FClubShortName: string;

    // Runtime custom graphic controls (owned by Self, zero LFM registration required)
    FBarCondition: TCtrlProgressBar;
    FBarSharpness: TCtrlProgressBar;
    FBarMorale: TCtrlProgressBar;
    FFormBadges: TCtrlFormBadges;

    procedure CreateRuntimeControls;
    procedure ApplyThemeLayout;
    function IsOwnPlayer: Boolean; inline;
    procedure RefreshUI;
    procedure RefreshActionButtons;
    procedure DrawAttributeGroup(ACanvas: TCanvas; const ATitle: string;
      AX, AY, AWidth: Integer; const AIndices: array of Byte;
      const ANames: array of string; const AValues: array of Byte);
  public
    procedure LoadPlayer(APlayer: TPlayer; AUserClub: TClub = nil;
      AState: TGameState = nil);

    { Returns True if any player/club mutation occurred (listing, renewal, scouting, transfer) }
    class function Execute(APlayer: TPlayer; AUserClub: TClub = nil;
      AState: TGameState = nil; AOwner: TComponent = nil): Boolean;

    property StateChanged: Boolean read FStateChanged;
  end;

implementation

{$R *.lfm}

{ TFrmPlayerProfile }

procedure TFrmPlayerProfile.FormCreate(Sender: TObject);
begin
  FState         := nil;
  FUserClub      := nil;
  FPlayer        := nil;
  FStateChanged  := False;
  FClubId        := 0;
  FClubShortName := '';

  CreateRuntimeControls;
  ApplyThemeLayout;
end;

procedure TFrmPlayerProfile.CreateRuntimeControls;
begin
  FBarCondition := TCtrlProgressBar.Create(Self);
  FBarCondition.Parent       := pnlCondHost;
  FBarCondition.Align        := alClient;
  FBarCondition.ColorMode    := pbcCondition;
  FBarCondition.ShowText     := True;
  FBarCondition.CornerRadius := 4;

  FBarSharpness := TCtrlProgressBar.Create(Self);
  FBarSharpness.Parent       := pnlSharpHost;
  FBarSharpness.Align        := alClient;
  FBarSharpness.ColorMode    := pbcSharpness;
  FBarSharpness.ShowText     := True;
  FBarSharpness.CornerRadius := 4;

  FBarMorale := TCtrlProgressBar.Create(Self);
  FBarMorale.Parent       := pnlMoraleHost;
  FBarMorale.Align        := alClient;
  FBarMorale.ColorMode    := pbcMorale;
  FBarMorale.ShowText     := True;
  FBarMorale.CornerRadius := 4;

  FFormBadges := TCtrlFormBadges.Create(Self);
  FFormBadges.Parent         := pnlFormHost;
  FFormBadges.Align          := alClient;
  FFormBadges.MaxBadges      := 5;
  FFormBadges.BadgeSize      := 20;
  FFormBadges.BadgeSpacing   := 4;
  FFormBadges.ShowEmptySlots := True;
  FFormBadges.Alignment      := taLeftJustify;
end;

procedure TFrmPlayerProfile.ApplyThemeLayout;
begin
  TUITheme.ApplyFormTheme(Self);
  Color := CLR_BORDER_DEFAULT;

  TUITheme.ApplyPanelTheme(pnlFrame, False);
  pnlFrame.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlHeader, False);
  pnlHeader.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlPosBadge, False);
  TUITheme.ApplyPanelTheme(pnlRatingsBox, False);
  pnlRatingsBox.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlStatusStrip, False);
  pnlStatusStrip.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlCondHost, False);
  pnlCondHost.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlSharpHost, False);
  pnlSharpHost.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlMoraleHost, False);
  pnlMoraleHost.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlFormHost, False);
  pnlFormHost.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlLeftAttrs, True);
  TUITheme.ApplyPanelTheme(pnlRightInfo, False);
  pnlRightInfo.Color := CLR_BG_MAIN;
  TUITheme.ApplyPanelTheme(pnlContractCard, True);
  TUITheme.ApplyPanelTheme(pnlStatsCard, True);

  TUITheme.ApplyPanelTheme(pnlFooter, False);
  pnlFooter.Color := CLR_BG_DARKEST;

  TUITheme.ApplyLabelTheme(lblPosBadge, UI_FONT_MD, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblPlayerName, UI_FONT_XL, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSubHeader, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyLabelTheme(lblOvrCaption, UI_FONT_XS, CLR_TEXT_MUTED, True);
  TUITheme.ApplyLabelTheme(lblOvrValue, UI_FONT_XL, CLR_ACCENT_GOLD, True);
  TUITheme.ApplyLabelTheme(lblPotCaption, UI_FONT_XS, CLR_TEXT_MUTED, True);
  TUITheme.ApplyLabelTheme(lblPotValue, UI_FONT_XL, CLR_ACCENT_INFO, True);

  TUITheme.ApplyLabelTheme(lblCondCaption, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblSharpCaption, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblMoraleCaption, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblFormCaption, UI_FONT_XS, CLR_TEXT_SECONDARY, True);

  TUITheme.ApplyLabelTheme(lblAttrsHeader, UI_FONT_MD, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblContractHeader, UI_FONT_MD, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblStatsHeader, UI_FONT_MD, CLR_ACCENT_PRIMARY, True);

  TUITheme.ApplyLabelTheme(lblClubVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblValueVal, UI_FONT_SM, CLR_TEXT_PRIMARY, False);
  TUITheme.ApplyLabelTheme(lblWageVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblContractVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblAvailabilityVal, UI_FONT_SM, CLR_STATUS_SUCCESS, True);

  TUITheme.ApplyLabelTheme(lblAppsVal, UI_FONT_SM, CLR_TEXT_PRIMARY, False);
  TUITheme.ApplyLabelTheme(lblGoalsAssistsVal, UI_FONT_SM, CLR_TEXT_PRIMARY, False);
  TUITheme.ApplyLabelTheme(lblAvgRatingVal, UI_FONT_SM, CLR_ACCENT_GOLD, True);
  TUITheme.ApplyLabelTheme(lblDisciplineVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblScoutVerdictVal, UI_FONT_SM, CLR_ACCENT_INFO, True);
  TCyberButtonStyler.ApplyTo(Self);
end;

function TFrmPlayerProfile.IsOwnPlayer: Boolean;
begin
  Result := (FPlayer <> nil) and (FUserClub <> nil) and
            (FPlayer.ClubId = FUserClub.Id);
end;

procedure TFrmPlayerProfile.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (Shift = []) and (Key = VK_ESCAPE) then
  begin
    Key := 0;
    ModalResult := mrClose;
  end;
end;

procedure TFrmPlayerProfile.pbPlayerPhotoPaint(Sender: TObject);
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

procedure TFrmPlayerProfile.pbClubLogoPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
begin
  C := pbClubLogo.Canvas;
  R := Rect(0, 0, pbClubLogo.Width, pbClubLogo.Height);
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_CARD;
  C.FillRect(R);

  if FClubId > 0 then
    AssetManager.DrawClubLogo(C, R, FClubId, FClubShortName, CLR_ACCENT_INFO);
end;

procedure TFrmPlayerProfile.LoadPlayer(APlayer: TPlayer; AUserClub: TClub;
  AState: TGameState);
begin
  FPlayer := APlayer;
  if AState <> nil then
    FState := AState
  else
    FState := GameState;

  if AUserClub <> nil then
    FUserClub := AUserClub
  else if FState <> nil then
    FUserClub := FState.GetUserClub
  else
    FUserClub := nil;

  RefreshUI;
end;

procedure TFrmPlayerProfile.RefreshUI;
var
  PosPair, AvailPair: TStatusColorPair;
  OvrRange, PotRange: TScoutAttrRange;
  ClubObj: TClub;
  ScoutRep: TScoutReport;
  SeasonYr: Integer;
  ClubNameStr, StatusTag: string;
begin
  if FPlayer = nil then
    Exit;

  if FState <> nil then
    SeasonYr := FState.SeasonYear
  else
    SeasonYr := 2026;

  Caption := FPlayer.GetFullName + ' - Player Profile';

  // 1. Header & Position Badge
  PosPair := TStatusColors.ForPosition(FPlayer.Position);
  pnlPosBadge.Color      := PosPair.Bg;
  lblPosBadge.Caption    := PosToStr(FPlayer.Position);
  lblPosBadge.Font.Color := PosPair.Fg;

  lblPlayerName.Caption := FPlayer.GetFullName + '  #' + IntToStr(FPlayer.ShirtNumber);

  ClubObj := nil;
  if (FState <> nil) and (FPlayer.ClubId > 0) then
    ClubObj := FState.FindClubById(FPlayer.ClubId);

  if ClubObj <> nil then
  begin
    ClubNameStr    := ClubObj.Name;
    FClubId        := ClubObj.Id;
    FClubShortName := ClubObj.ShortName;
  end
  else
  begin
    ClubNameStr    := 'Free Agent';
    FClubId        := 0;
    FClubShortName := '';
  end;

  StatusTag := '';
  if FPlayer.IsAcademy then
    StatusTag := '  |  Youth Academy'
  else if FPlayer.IsTransferListed then
    StatusTag := '  |  Transfer Listed';

  lblSubHeader.Caption :=
    FPlayer.Nationality + '  |  Age ' + IntToStr(FPlayer.Age) +
    '  |  ' + ClubNameStr + StatusTag;

  // 2. Fog-of-War Aware OVR & POT Badges
  OvrRange := TScoutingEngine.GetVisibleOverall(FPlayer, FUserClub);
  PotRange := TScoutingEngine.GetVisiblePotential(FPlayer, FUserClub);

  lblOvrValue.Caption := OvrRange.ToDisplayStr;
  lblPotValue.Caption := PotRange.ToDisplayStr;

  if OvrRange.IsExact then
    lblOvrValue.Font.Color := TStatusColors.ForOverall(OvrRange.MinVal)
  else
    lblOvrValue.Font.Color := CLR_TEXT_SECONDARY;

  if PotRange.IsExact then
    lblPotValue.Font.Color := TStatusColors.ForOverall(PotRange.MinVal)
  else
    lblPotValue.Font.Color := CLR_TEXT_SECONDARY;

  // 3. Status Strip Bars & Form Badges
  FBarCondition.SetRangeValue(FPlayer.Condition, 0.0, 100.0);
  FBarSharpness.SetRangeValue(FPlayer.MatchSharpness, 0.0, 100.0);
  FBarMorale.SetRangeValue(FPlayer.Morale, 0.0, 100.0);
  FFormBadges.SetFormData(FPlayer.FormLast5, 5);

  // 4. Contract & Availability Card
  lblClubVal.Caption     := 'Club: ' + ClubNameStr;
  lblValueVal.Caption    := 'Market Value: ' + TFormatHelpers.FormatMoneyCompact(FPlayer.MarketValue);
  lblWageVal.Caption     := 'Weekly Wage: ' + TFormatHelpers.FormatWageWeekly(FPlayer.WageWeekly);
  lblContractVal.Caption := 'Contract: ' + TFormatHelpers.FormatContractExpiry(FPlayer.ContractEndYear, SeasonYr);

  AvailPair := TStatusColors.ForAvailability(
    FPlayer.InjuryDays, FPlayer.SuspensionMatches, FPlayer.Condition
  );
  lblAvailabilityVal.Caption := 'Status: ' + TFormatHelpers.FormatPlayerAvailability(
    FPlayer.InjuryDays, FPlayer.SuspensionMatches, FPlayer.Condition
  );
  if FPlayer.InjuryDays > 0 then
    lblAvailabilityVal.Caption := lblAvailabilityVal.Caption + ' - ' + FPlayer.InjuryType;
  lblAvailabilityVal.Font.Color := AvailPair.Bg;

  // 5. Season Statistics & Scout Verdict Card
  lblAppsVal.Caption := 'Appearances: ' + IntToStr(FPlayer.AppearancesSeason);
  lblGoalsAssistsVal.Caption :=
    'Goals: ' + IntToStr(FPlayer.GoalsSeason) +
    '   |   Assists: ' + IntToStr(FPlayer.AssistsSeason);

  lblAvgRatingVal.Caption := 'Avg Rating: ' + TFormatHelpers.FormatRating(
    FPlayer.AvgRatingSeason, FPlayer.AppearancesSeason > 0
  );
  lblAvgRatingVal.Font.Color := TStatusColors.ForMatchRating(
    FPlayer.AvgRatingSeason, FPlayer.AppearancesSeason > 0
  );

  lblDisciplineVal.Caption :=
    'Cards: ' + IntToStr(FPlayer.YellowCardsSeason) + 'Y / ' +
    IntToStr(FPlayer.RedCardsSeason) + 'R';

  ScoutRep := TScoutingEngine.BuildScoutReport(FPlayer, FUserClub, SeasonYr);
  lblScoutVerdictVal.Caption := 'Scout: ' + ScoutRep.SummaryNote;
  if ScoutRep.IsFullyScouted then
    lblScoutVerdictVal.Font.Color := TStatusColors.ForScoutFitScore(ScoutRep.FitScore)
  else
    lblScoutVerdictVal.Font.Color := CLR_TEXT_MUTED;

  RefreshActionButtons;
  pbPlayerPhoto.Invalidate;
  pbClubLogo.Invalidate;
  pbAttributes.Invalidate;
end;

procedure TFrmPlayerProfile.RefreshActionButtons;
var
  Known, Shortlisted: Boolean;
begin
  btnPrimaryAction.Visible   := False;
  btnSecondaryAction.Visible := False;
  btnTertiaryAction.Visible  := False;

  if (FPlayer = nil) or (FUserClub = nil) or FPlayer.IsRetired then
    Exit;

  if IsOwnPlayer then
  begin
    // Own Squad Management Actions
    btnPrimaryAction.Visible := True;
    if FPlayer.IsTransferListed then
      btnPrimaryAction.Caption := 'Remove from List'
    else
      btnPrimaryAction.Caption := 'Transfer List';

    btnSecondaryAction.Visible := True;
    if FPlayer.IsAcademy then
      btnSecondaryAction.Caption := 'Promote to Senior'
    else
      btnSecondaryAction.Caption := 'Renew Contract';

    btnTertiaryAction.Visible := True;
    btnTertiaryAction.Caption := 'Release Free';
  end
  else
  begin
    // External Market Actions
    Known := TScoutingEngine.IsPlayerKnownToClub(FPlayer, FUserClub);
    Shortlisted := TScoutingEngine.IsPlayerShortlisted(FUserClub.Id, FPlayer.Id, FState);

    btnPrimaryAction.Visible := True;
    if FPlayer.ClubId <= 0 then
      btnPrimaryAction.Caption := 'Sign Free Agent'
    else
      btnPrimaryAction.Caption := 'Make Offer';

    btnSecondaryAction.Visible := True;
    if Shortlisted then
      btnSecondaryAction.Caption := 'Unshortlist'
    else
      btnSecondaryAction.Caption := 'Add Shortlist';

    btnTertiaryAction.Visible := not Known;
    btnTertiaryAction.Caption := 'Scout Player';
  end;
end;

procedure TFrmPlayerProfile.DrawAttributeGroup(ACanvas: TCanvas;
  const ATitle: string; AX, AY, AWidth: Integer; const AIndices: array of Byte;
  const ANames: array of string; const AValues: array of Byte);
var
  I, RowY, ValW: Integer;
  Range: TScoutAttrRange;
  ValStr: string;
  ValClr: TColor;
  RowR, ValR: TRect;
  TS: TTextStyle;
begin
  // Group Header
  ACanvas.Font.Name   := UI_FONT_NAME;
  ACanvas.Font.Size   := UI_FONT_SM;
  ACanvas.Font.Style  := [fsBold];
  ACanvas.Font.Color  := CLR_TEXT_SECONDARY;
  ACanvas.Brush.Style := bsClear;
  ACanvas.TextOut(AX, AY, ATitle);

  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Color := CLR_BORDER_SUBTLE;
  ACanvas.Line(AX, AY + 20, AX + AWidth, AY + 20);

  TS := ACanvas.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  ValW := 44;
  RowY := AY + 26;

  for I := 0 to High(AIndices) do
  begin
    RowR := Rect(AX, RowY, AX + AWidth, RowY + 24);

    if (I and 1) = 1 then
    begin
      ACanvas.Brush.Style := bsSolid;
      ACanvas.Brush.Color := CLR_BG_ROW_ALT;
      ACanvas.FillRect(RowR);
    end;

    Range  := TScoutingEngine.GetVisibleAttribute(FPlayer, FUserClub, AValues[I], AIndices[I]);
    ValStr := Range.ToDisplayStr;
    if Range.IsExact then
      ValClr := TStatusColors.ForAttribute(Range.MinVal)
    else
      ValClr := CLR_TEXT_SECONDARY;

    // Attribute Name
    ACanvas.Brush.Style := bsClear;
    ACanvas.Font.Size   := UI_FONT_SM;
    ACanvas.Font.Style  := [];
    ACanvas.Font.Color  := CLR_TEXT_PRIMARY;
    TS.Alignment        := taLeftJustify;
    ACanvas.TextRect(
      Rect(RowR.Left + 4, RowR.Top, RowR.Right - ValW - 4, RowR.Bottom),
      RowR.Left + 4, RowR.Top, ANames[I], TS
    );

    // Value Pill / Numeric Text
    ValR := Rect(RowR.Right - ValW, RowR.Top + 2, RowR.Right - 2, RowR.Bottom - 2);
    ACanvas.Font.Style := [fsBold];
    ACanvas.Font.Color := ValClr;
    TS.Alignment       := taRightJustify;
    ACanvas.TextRect(ValR, ValR.Left, ValR.Top, ValStr, TS);

    Inc(RowY, 26);
  end;
end;

procedure TFrmPlayerProfile.pbAttributesPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, ColW, Gap: Integer;
begin
  C := pbAttributes.Canvas;
  W := pbAttributes.Width;
  H := pbAttributes.Height;

  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_CARD;
  C.FillRect(Rect(0, 0, W, H));

  if FPlayer = nil then
    Exit;

  Gap  := 18;
  ColW := Max(110, (W - (Gap * 2) - 8) div 2);

  // Left Column: Technical & Goalkeeping (7 attrs)
  DrawAttributeGroup(
    C, 'TECHNICAL', 4, 4, ColW,
    [3, 4, 5, 6, 7, 8, 9],
    ['Finishing', 'Dribbling', 'Passing', 'Vision', 'Tackling', 'Positioning', 'Reflexes'],
    [
      FPlayer.Attr.Finishing, FPlayer.Attr.Dribbling, FPlayer.Attr.Passing,
      FPlayer.Attr.Vision, FPlayer.Attr.Tackling, FPlayer.Attr.Positioning,
      FPlayer.Attr.Reflexes
    ]
  );

  // Right Column Top: Physical (3 attrs)
  DrawAttributeGroup(
    C, 'PHYSICAL', 4 + ColW + Gap, 4, ColW,
    [0, 1, 2],
    ['Pace', 'Stamina', 'Strength'],
    [FPlayer.Attr.Pace, FPlayer.Attr.Stamina, FPlayer.Attr.Strength]
  );

  // Right Column Bottom: Mental (3 attrs)
  DrawAttributeGroup(
    C, 'MENTAL', 4 + ColW + Gap, 120, ColW,
    [10, 11, 12],
    ['Composure', 'Teamwork', 'Determination'],
    [FPlayer.Attr.Composure, FPlayer.Attr.Teamwork, FPlayer.Attr.Determination]
  );
end;

procedure TFrmPlayerProfile.btnPrimaryActionClick(Sender: TObject);
var
  Seller: TClub;
  AskPrice: Int64;
  DemandWage: Integer;
  NegRes: TTransferNegotiationResult;
  SeasonYr: Integer;
begin
  if (FPlayer = nil) or (FUserClub = nil) then
    Exit;

  if FState <> nil then
    SeasonYr := FState.SeasonYear
  else
    SeasonYr := 2026;

  if IsOwnPlayer then
  begin
    TTransferEngine.SetPlayerTransferListed(FPlayer, not FPlayer.IsTransferListed, FState);
    FStateChanged := True;
    RefreshUI;
  end
  else if FPlayer.ClubId <= 0 then
  begin
    DemandWage := TTransferEngine.CalcDemandedWage(FPlayer, FUserClub);
    if TFrmConfirmDialog.Confirm(
      'Sign Free Agent',
      'Offer ' + FPlayer.GetFullName + ' a 2-year contract at ' +
      TFormatHelpers.FormatWageWeekly(DemandWage) + '?',
      'Sign Player', Self
    ) then
    begin
      NegRes := TTransferEngine.SignFreeAgent(FUserClub, FPlayer, DemandWage, 2, FState);
      TFrmConfirmDialog.ShowInfo('Transfer Result', NegRes.Message, 'OK', Self);
      if NegRes.Outcome = toCompleted then
      begin
        FStateChanged := True;
        RefreshUI;
      end;
    end;
  end
  else
  begin
    Seller := nil;
    if FState <> nil then
      Seller := FState.FindClubById(FPlayer.ClubId);
    AskPrice   := TTransferEngine.CalcAskingPrice(FPlayer, Seller, SeasonYr);
    DemandWage := TTransferEngine.CalcDemandedWage(FPlayer, FUserClub);

    if TFrmConfirmDialog.Confirm(
      'Submit Transfer Offer',
      'Submit an offer of ' + TFormatHelpers.FormatMoneyCompact(AskPrice) +
      ' (Wage: ' + TFormatHelpers.FormatWageWeekly(DemandWage) + ') for ' +
      FPlayer.GetFullName + '?',
      'Submit Bid', Self
    ) then
    begin
      NegRes := TTransferEngine.SubmitTransferOffer(
        FUserClub, FPlayer, AskPrice, DemandWage, FState
      );
      TFrmConfirmDialog.ShowInfo('Transfer Result', NegRes.Message, 'OK', Self);
      if NegRes.Outcome in [toCompleted, toPendingUserResponse] then
      begin
        FStateChanged := True;
        RefreshUI;
      end;
    end;
  end;
end;

procedure TFrmPlayerProfile.btnSecondaryActionClick(Sender: TObject);
var
  FairWage, NewEndYear: Integer;
  SeasonYr: Integer;
begin
  if (FPlayer = nil) or (FUserClub = nil) then
    Exit;

  if FState <> nil then
    SeasonYr := FState.SeasonYear
  else
    SeasonYr := 2026;

  if IsOwnPlayer then
  begin
    if FPlayer.IsAcademy then
    begin
      if TFrmConfirmDialog.Confirm(
        'Promote Academy Prospect',
        'Promote ' + FPlayer.GetFullName + ' to the senior first-team squad?',
        'Promote', Self
      ) then
      begin
        if TPlayerLifecycleEngine.PromoteAcademyPlayer(FPlayer, FUserClub, FState) then
        begin
          FStateChanged := True;
          RefreshUI;
        end;
      end;
    end
    else
    begin
      FairWage   := Max(FPlayer.WageWeekly, TPlayerLifecycleEngine.CalcFairWeeklyWage(FPlayer));
      NewEndYear := Max(SeasonYr + 2, Integer(FPlayer.ContractEndYear) + 2);
      if TFrmConfirmDialog.Confirm(
        'Renew Contract',
        'Extend ' + FPlayer.GetFullName + '''s contract until ' + IntToStr(NewEndYear) +
        ' at ' + TFormatHelpers.FormatWageWeekly(FairWage) + '?',
        'Renew', Self
      ) then
      begin
        if TPlayerLifecycleEngine.RenewPlayerContract(
          FPlayer, FUserClub, FairWage, SmallInt(NewEndYear), FState
        ) then
        begin
          FStateChanged := True;
          RefreshUI;
        end;
      end;
    end;
  end
  else
  begin
    if TScoutingEngine.IsPlayerShortlisted(FUserClub.Id, FPlayer.Id, FState) then
      TScoutingEngine.RemoveFromShortlist(FUserClub.Id, FPlayer.Id, FState)
    else
      TScoutingEngine.AddToShortlist(FUserClub.Id, FPlayer.Id, FState);
    FStateChanged := True;
    RefreshActionButtons;
  end;
end;

procedure TFrmPlayerProfile.btnTertiaryActionClick(Sender: TObject);
begin
  if (FPlayer = nil) or (FUserClub = nil) then
    Exit;

  if IsOwnPlayer then
  begin
    if TFrmConfirmDialog.ConfirmDanger(
      'Release Player',
      'Release ' + FPlayer.GetFullName + ' to Free Agency? The player will leave immediately without a transfer fee.',
      'Release', Self
    ) then
    begin
      TPlayerLifecycleEngine.ReleasePlayerToFreeAgents(FPlayer, FUserClub, FState);
      FStateChanged := True;
      RefreshUI;
    end;
  end
  else
  begin
    TScoutingEngine.ScoutPlayer(FPlayer, FUserClub, True, FState);
    FStateChanged := True;
    RefreshUI;
  end;
end;

procedure TFrmPlayerProfile.btnCloseClick(Sender: TObject);
begin
  ModalResult := mrClose;
end;

class function TFrmPlayerProfile.Execute(APlayer: TPlayer; AUserClub: TClub;
  AState: TGameState; AOwner: TComponent): Boolean;
var
  Frm: TFrmPlayerProfile;
begin
  Result := False;
  if APlayer = nil then
    Exit;

  Frm := TFrmPlayerProfile.Create(AOwner);
  try
    Frm.LoadPlayer(APlayer, AUserClub, AState);
    Frm.ShowModal;
    Result := Frm.StateChanged;
  finally
    Frm.Free;
  end;
end;

end.
