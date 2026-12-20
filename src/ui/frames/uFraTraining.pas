unit uFraTraining;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, ExtCtrls, StdCtrls,
  LCLType, Math,
  uAppConstants, uGameTypes, uMathRNG, uCtrlCyberButton,
  uModelPlayer, uModelStaff, uModelClub, uModelTactics, uModelTraining,
  uGameState, uTrainingEngine, uEconomyEngine,
  uUITheme, uStatusColors, uFormatHelpers,
  uCtrlProgressBar, uFrmPlayerProfile, uFrmConfirmDialog;

type
  { High-efficiency Club Training Schedule, Workload & Medical Recovery Frame.
    Uses a compact TPlayer pointer array with owner-drawn list rows for zero
    string-grid overhead, live growth/injury-risk previews, and facility upgrades. }
  TFraTraining = class(TFrame)
    pnlTopBar: TPanel;
    lblTitle: TLabel;
    lblSummary: TLabel;
    lblAvgCondCap: TLabel;
    pnlAvgCondHost: TPanel;
    lblAvgSharpCap: TLabel;
    pnlAvgSharpHost: TPanel;
    pnlBody: TPanel;
    pnlLeftConfig: TPanel;
    pnlScheduleCard: TPanel;
    lblScheduleHeader: TLabel;
    lblFocusCap: TLabel;
    cbFocus: TComboBox;
    lblIntensityCap: TLabel;
    cbIntensity: TComboBox;
    lblFocusDesc: TLabel;
    lblImpactCond: TLabel;
    lblImpactSharp: TLabel;
    lblImpactFam: TLabel;
    lblImpactRisk: TLabel;
    pnlFacilityCard: TPanel;
    lblFacilityHeader: TLabel;
    lblTrainFacVal: TLabel;
    btnUpgradeTrain: TButton;
    lblMedFacVal: TLabel;
    btnUpgradeMed: TButton;
    lblStaffHeader: TLabel;
    lblAsstBonusVal: TLabel;
    lblMedBonusVal: TLabel;
    pnlRightSquad: TPanel;
    pnlSquadToolbar: TPanel;
    lblSquadHeader: TLabel;
    cbStatusFilter: TComboBox;
    cbSortMode: TComboBox;
    edtSearch: TEdit;
    pnlColHeader: TPanel;
    pbColHeader: TPaintBox;
    lstPlayers: TListBox;
    procedure cbFocusChange(Sender: TObject);
    procedure cbIntensityChange(Sender: TObject);
    procedure btnUpgradeTrainClick(Sender: TObject);
    procedure btnUpgradeMedClick(Sender: TObject);
    procedure cbStatusFilterChange(Sender: TObject);
    procedure cbSortModeChange(Sender: TObject);
    procedure edtSearchChange(Sender: TObject);
    procedure pbColHeaderPaint(Sender: TObject);
    procedure lstPlayersDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure lstPlayersDblClick(Sender: TObject);
  private
    FState: TGameState;
    FClub: TClub;
    FVisible: array of TPlayer;
    FVisibleCount: Integer;
    FUpdatingUI: Boolean;

    FBarAvgCond: TCtrlProgressBar;
    FBarAvgSharp: TCtrlProgressBar;
    FOnTrainingChanged: TNotifyEvent;

    function ResolveState(AState: TGameState): TGameState; inline;
    function GetEffectiveFocus: TTrainingFocus; inline;
    function GetEffectiveIntensity: TTrainingIntensity; inline;
    function GetEffectiveGrowthScore(APlayer: TPlayer): Double;
    function GetEffectiveInjuryRisk(APlayer: TPlayer): Double;
    procedure CreateRuntimeControls;
    procedure PopulateDropdowns;
    procedure ApplyThemeLayout;

    function MatchesFilter(APlayer: TPlayer; const ALowerQuery: string): Boolean; inline;
    function ComparePlayers(A, B: TPlayer): Integer;
    procedure QuickSortVisible(ALo, AHi: Integer);
    procedure RebuildSquadList;

    procedure UpdateScheduleImpactPreview;
    procedure UpdateFacilityAndStaffCard;
    procedure UpdateSummaryStrip;
    procedure TryUpgradeFacility(AFacility: TFacilityType);
    procedure NotifyChanged; inline;
  public
    constructor Create(AOwner: TComponent); override;

    procedure RefreshTraining(AClub: TClub = nil; AState: TGameState = nil);

    property OnTrainingChanged: TNotifyEvent read FOnTrainingChanged write FOnTrainingChanged;
  end;

implementation

{$R *.lfm}

{ TFraTraining }

constructor TFraTraining.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FState        := nil;
  FClub         := nil;
  FVisibleCount := 0;
  FUpdatingUI   := False;

  CreateRuntimeControls;
  PopulateDropdowns;
  ApplyThemeLayout;
end;

function TFraTraining.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else if FState <> nil then
    Result := FState
  else
    Result := GameState;
end;

function TFraTraining.GetEffectiveFocus: TTrainingFocus;
begin
  if (FClub <> nil) and (FClub.Tactics <> nil) then
    Result := FClub.Tactics.TrainingFocus
  else
    Result := tfPhysical;
end;

function TFraTraining.GetEffectiveIntensity: TTrainingIntensity;
begin
  if (FClub = nil) or (FClub.Tactics = nil) then
    Exit(tiMedium);

  // Mirror uTrainingEngine rule: Recovery weeks cap effective intensity to Light
  if FClub.Tactics.TrainingFocus = tfRecovery then
    Result := tiLight
  else
    Result := FClub.Tactics.TrainingIntensity;
end;

function TFraTraining.GetEffectiveGrowthScore(APlayer: TPlayer): Double;
begin
  if (APlayer = nil) or APlayer.IsInjured or APlayer.IsRetired then
    Exit(0.0);

  // Mirror uTrainingEngine Potential ceiling for established players
  if (APlayer.GetOverallRating >= APlayer.Potential) and (APlayer.Age >= 23) then
    Exit(0.0);

  Result := CalcPlayerWeeklyGrowthScore(APlayer, FClub, GetEffectiveIntensity);
  if GetEffectiveFocus = tfRecovery then
    Result := Result * 0.25;
end;

function TFraTraining.GetEffectiveInjuryRisk(APlayer: TPlayer): Double;
begin
  if (APlayer = nil) or APlayer.IsInjured or APlayer.IsRetired or
     (GetEffectiveFocus = tfRecovery) then
    Exit(0.0);

  Result := CalcPlayerTrainingInjuryChance(APlayer, FClub, GetEffectiveIntensity);
end;

procedure TFraTraining.CreateRuntimeControls;
begin
  FBarAvgCond := TCtrlProgressBar.Create(Self);
  FBarAvgCond.Parent       := pnlAvgCondHost;
  FBarAvgCond.Align        := alClient;
  FBarAvgCond.ColorMode    := pbcCondition;
  FBarAvgCond.ShowText     := True;
  FBarAvgCond.CornerRadius := 4;

  FBarAvgSharp := TCtrlProgressBar.Create(Self);
  FBarAvgSharp.Parent       := pnlAvgSharpHost;
  FBarAvgSharp.Align        := alClient;
  FBarAvgSharp.ColorMode    := pbcSharpness;
  FBarAvgSharp.ShowText     := True;
  FBarAvgSharp.CornerRadius := 4;
end;

procedure TFraTraining.PopulateDropdowns;
begin
  FUpdatingUI := True;
  try
    cbFocus.Items.Clear;
    cbFocus.Items.Add('Physical & Conditioning');
    cbFocus.Items.Add('Attacking & Finishing');
    cbFocus.Items.Add('Defending & Positioning');
    cbFocus.Items.Add('Tactics & Cohesion');
    cbFocus.Items.Add('Rest & Recovery');
    cbFocus.ItemIndex := 0;

    cbIntensity.Items.Clear;
    cbIntensity.Items.Add('Light');
    cbIntensity.Items.Add('Medium');
    cbIntensity.Items.Add('High');
    cbIntensity.ItemIndex := 1;

    cbStatusFilter.Items.Clear;
    cbStatusFilter.Items.Add('All Players');
    cbStatusFilter.Items.Add('Fit & Active');
    cbStatusFilter.Items.Add('Injured Only');
    cbStatusFilter.Items.Add('Youth (Age <= 21)');
    cbStatusFilter.ItemIndex := 0;

    cbSortMode.Items.Clear;
    cbSortMode.Items.Add('Sort: Growth Rate');
    cbSortMode.Items.Add('Sort: Condition');
    cbSortMode.Items.Add('Sort: Injury Risk');
    cbSortMode.Items.Add('Sort: Overall');
    cbSortMode.Items.Add('Sort: Position');
    cbSortMode.ItemIndex := 0;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFraTraining.ApplyThemeLayout;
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

  TUITheme.ApplyPanelTheme(pnlAvgCondHost, False);
  pnlAvgCondHost.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlAvgSharpHost, False);
  pnlAvgSharpHost.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlLeftConfig, False);
  pnlLeftConfig.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlScheduleCard, True);
  TUITheme.ApplyPanelTheme(pnlFacilityCard, True);

  TUITheme.ApplyPanelTheme(pnlRightSquad, False);
  pnlRightSquad.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlSquadToolbar, False);
  pnlSquadToolbar.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlColHeader, False);
  pnlColHeader.Color := CLR_BG_DARKEST;

  TUITheme.ApplyLabelTheme(lblTitle, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSummary, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblAvgCondCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblAvgSharpCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);

  TUITheme.ApplyLabelTheme(lblScheduleHeader, UI_FONT_MD, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblFocusCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblIntensityCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblFocusDesc, UI_FONT_XS, CLR_TEXT_MUTED, False);
  TUITheme.ApplyLabelTheme(lblImpactCond, UI_FONT_SM, CLR_TEXT_PRIMARY, False);
  TUITheme.ApplyLabelTheme(lblImpactSharp, UI_FONT_SM, CLR_TEXT_PRIMARY, False);
  TUITheme.ApplyLabelTheme(lblImpactFam, UI_FONT_SM, CLR_TEXT_PRIMARY, False);
  TUITheme.ApplyLabelTheme(lblImpactRisk, UI_FONT_SM, CLR_STATUS_WARNING, True);

  TUITheme.ApplyLabelTheme(lblFacilityHeader, UI_FONT_MD, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblTrainFacVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblMedFacVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblStaffHeader, UI_FONT_XS, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblAsstBonusVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblMedBonusVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyLabelTheme(lblSquadHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);

  StyleCombo(cbFocus);
  StyleCombo(cbIntensity);
  StyleCombo(cbStatusFilter);
  StyleCombo(cbSortMode);
  TUITheme.ApplyEditTheme(edtSearch);

  lstPlayers.DoubleBuffered := True;
  lstPlayers.Color          := CLR_BG_PANEL;
  lstPlayers.BorderStyle    := bsNone;
  lstPlayers.Style          := lbOwnerDrawFixed;
  lstPlayers.ItemHeight     := 34;
  lstPlayers.Font.Name      := UI_FONT_NAME;
  lstPlayers.Font.Size      := UI_FONT_SM;
  lstPlayers.Font.Color     := CLR_TEXT_PRIMARY;
  TCyberButtonStyler.ApplyTo(Self);
end;

function TFraTraining.MatchesFilter(APlayer: TPlayer;
  const ALowerQuery: string): Boolean;
begin
  if (APlayer = nil) or APlayer.IsRetired then
    Exit(False);

  case cbStatusFilter.ItemIndex of
    1: if APlayer.IsInjured then Exit(False);
    2: if not APlayer.IsInjured then Exit(False);
    3: if APlayer.Age > 21 then Exit(False);
  end;

  if ALowerQuery <> '' then
    if (Pos(ALowerQuery, LowerCase(APlayer.GetFullName)) = 0) and
       (Pos(ALowerQuery, LowerCase(PosToStr(APlayer.Position))) = 0) then
      Exit(False);

  Result := True;
end;

function TFraTraining.ComparePlayers(A, B: TPlayer): Integer;
var
  ValA, ValB: Double;
begin
  if A = B then
    Exit(0);

  Result := 0;
  case cbSortMode.ItemIndex of
    0: // Growth Rate DESC
      begin
        ValA := GetEffectiveGrowthScore(A);
        ValB := GetEffectiveGrowthScore(B);
        if ValB > ValA + 0.001 then Result := 1
        else if ValB < ValA - 0.001 then Result := -1;
      end;
    1: // Condition ASC (most fatigued first)
      begin
        if A.Condition < B.Condition - 0.05 then Result := -1
        else if A.Condition > B.Condition + 0.05 then Result := 1;
      end;
    2: // Injury Risk DESC
      begin
        ValA := GetEffectiveInjuryRisk(A);
        ValB := GetEffectiveInjuryRisk(B);
        if ValB > ValA + 0.0001 then Result := 1
        else if ValB < ValA - 0.0001 then Result := -1;
      end;
    3: // Overall DESC
      Result := Integer(B.GetOverallRating) - Integer(A.GetOverallRating);
    4: // Position ASC
      Result := Ord(A.Position) - Ord(B.Position);
  end;

  if Result = 0 then
    Result := Integer(B.GetOverallRating) - Integer(A.GetOverallRating);
  if Result = 0 then
    Result := A.Id - B.Id;
end;

procedure TFraTraining.QuickSortVisible(ALo, AHi: Integer);
var
  I, J: Integer;
  Pivot, Tmp: TPlayer;
begin
  I := ALo;
  J := AHi;
  Pivot := FVisible[(ALo + AHi) shr 1];

  repeat
    while ComparePlayers(FVisible[I], Pivot) < 0 do Inc(I);
    while ComparePlayers(FVisible[J], Pivot) > 0 do Dec(J);
    if I <= J then
    begin
      if I <> J then
      begin
        Tmp := FVisible[I];
        FVisible[I] := FVisible[J];
        FVisible[J] := Tmp;
      end;
      Inc(I);
      Dec(J);
    end;
  until I > J;

  if ALo < J then QuickSortVisible(ALo, J);
  if I < AHi then QuickSortVisible(I, AHi);
end;

procedure TFraTraining.RebuildSquadList;
var
  I: Integer;
  Query: string;
  P: TPlayer;
begin
  FVisibleCount := 0;
  if FClub <> nil then
  begin
    if Length(FVisible) < FClub.Squad.Count then
      SetLength(FVisible, FClub.Squad.Count);

    Query := LowerCase(Trim(edtSearch.Text));
    for I := 0 to FClub.Squad.Count - 1 do
    begin
      P := FClub.Squad[I];
      if MatchesFilter(P, Query) then
      begin
        FVisible[FVisibleCount] := P;
        Inc(FVisibleCount);
      end;
    end;

    if FVisibleCount > 1 then
      QuickSortVisible(0, FVisibleCount - 1);
  end;

  lstPlayers.Items.BeginUpdate;
  try
    lstPlayers.Items.Clear;
    for I := 0 to FVisibleCount - 1 do
      lstPlayers.Items.Add('');
  finally
    lstPlayers.Items.EndUpdate;
  end;
end;

procedure TFraTraining.UpdateScheduleImpactPreview;
var
  Focus: TTrainingFocus;
  EffIntensity: TTrainingIntensity;
  FProf: TTrainingFocusProfile;
  IProf: TTrainingIntensityProfile;
  NetCond: Double;
begin
  if (FClub = nil) or (FClub.Tactics = nil) then
  begin
    cbFocus.Enabled     := False;
    cbIntensity.Enabled := False;
    Exit;
  end;

  Focus        := GetEffectiveFocus;
  EffIntensity := GetEffectiveIntensity;
  FProf        := GetTrainingFocusProfile(Focus);
  IProf        := GetTrainingIntensityProfile(EffIntensity);

  cbFocus.Enabled     := True;
  cbIntensity.Enabled := Focus <> tfRecovery;

  if Focus = tfRecovery then
    lblFocusDesc.Caption := 'Focus: ' + FProf.DisplayName + '  |  Intensity: Light (Locked)'
  else
    lblFocusDesc.Caption :=
      'Focus: ' + FProf.DisplayName + '  |  Intensity: ' +
      TFormatHelpers.FormatTrainingIntensity(EffIntensity);

  NetCond := FProf.RecoveryBonus - IProf.ConditionDrain;
  if NetCond >= 0.0 then
  begin
    lblImpactCond.Caption    := 'Condition Effect: +' + FloatToStrF(NetCond, ffFixed, 4, 1) + '% / wk (Recovery)';
    lblImpactCond.Font.Color := CLR_STATUS_SUCCESS;
  end
  else
  begin
    lblImpactCond.Caption    := 'Condition Effect: ' + FloatToStrF(NetCond, ffFixed, 4, 1) + '% / wk';
    lblImpactCond.Font.Color := CLR_TEXT_PRIMARY;
  end;

  if Focus = tfRecovery then
    lblImpactSharp.Caption := 'Sharpness Gain: +' + IntToStr(IProf.SharpnessGain div 2) + ' / wk'
  else
    lblImpactSharp.Caption := 'Sharpness Gain: +' + IntToStr(IProf.SharpnessGain) + ' / wk';

  lblImpactFam.Caption := 'Familiarity Gain: +' + IntToStr(FProf.FamiliarityGain) + '% / wk (Now ' +
                          IntToStr(FClub.Tactics.Familiarity) + '%)';

  if Focus = tfRecovery then
  begin
    lblImpactRisk.Caption    := 'Injury Risk: Minimal (Rest Session)';
    lblImpactRisk.Font.Color := CLR_STATUS_SUCCESS;
  end
  else
  begin
    lblImpactRisk.Caption    := 'Base Injury Risk: ' + TFormatHelpers.FormatPercent(IProf.BaseInjuryRisk * 100.0, 1) + ' / wk';
    lblImpactRisk.Font.Color := TStatusColors.ForTrainingIntensity(EffIntensity);
  end;
end;

procedure TFraTraining.UpdateFacilityAndStaffCard;
var
  TrainCost, MedCost: Int64;
  CanUpTrain, CanUpMed: Boolean;
  Asst, Med: TStaff;
  FacMult: Double;
begin
  if FClub = nil then
  begin
    btnUpgradeTrain.Enabled := False;
    btnUpgradeMed.Enabled   := False;
    Exit;
  end;

  FacMult := GetTrainingFacilityMultiplier(FClub.TrainingFacilityLvl);
  lblTrainFacVal.Caption :=
    'Training Ground: Lvl ' + IntToStr(FClub.TrainingFacilityLvl) + '/' +
    IntToStr(FACILITY_MAX_LEVEL) + ' (x' + FloatToStrF(FacMult, ffFixed, 4, 2) + ' growth)';

  CanUpTrain := TEconomyEngine.CanUpgradeFacility(FClub, ftTraining, TrainCost);
  if FClub.TrainingFacilityLvl >= FACILITY_MAX_LEVEL then
  begin
    btnUpgradeTrain.Caption := 'Max Level';
    btnUpgradeTrain.Enabled := False;
  end
  else
  begin
    btnUpgradeTrain.Caption := 'Upgrade (' + TFormatHelpers.FormatMoneyCompact(TrainCost) + ')';
    btnUpgradeTrain.Enabled := CanUpTrain;
  end;

  lblMedFacVal.Caption :=
    'Medical Center: Lvl ' + IntToStr(FClub.MedicalFacilityLvl) + '/' +
    IntToStr(FACILITY_MAX_LEVEL) + ' (+' +
    IntToStr((FClub.MedicalFacilityLvl - 1) * 8) + '% recovery)';

  CanUpMed := TEconomyEngine.CanUpgradeFacility(FClub, ftMedical, MedCost);
  if FClub.MedicalFacilityLvl >= FACILITY_MAX_LEVEL then
  begin
    btnUpgradeMed.Caption := 'Max Level';
    btnUpgradeMed.Enabled := False;
  end
  else
  begin
    btnUpgradeMed.Caption := 'Upgrade (' + TFormatHelpers.FormatMoneyCompact(MedCost) + ')';
    btnUpgradeMed.Enabled := CanUpMed;
  end;

  Asst := FClub.GetStaffByRole(stAssistant);
  if Asst <> nil then
    lblAsstBonusVal.Caption := 'Assistant: ' + Asst.GetFullName + ' (Rat ' + IntToStr(Asst.Rating) + ')'
  else
    lblAsstBonusVal.Caption := 'Assistant: None assigned';

  Med := FClub.GetStaffByRole(stMedical);
  if Med <> nil then
    lblMedBonusVal.Caption := 'Head of Medical: ' + Med.GetFullName + ' (Rat ' + IntToStr(Med.Rating) + ')'
  else
    lblMedBonusVal.Caption := 'Head of Medical: None assigned';
end;

procedure TFraTraining.UpdateSummaryStrip;
var
  I, ActiveCnt, InjCnt: Integer;
  SumCond, SumSharp, AvgCond, AvgSharp: Double;
  P: TPlayer;
begin
  if FClub = nil then
  begin
    lblSummary.Caption := 'No club loaded';
    FBarAvgCond.SetRangeValue(0, 0, 100);
    FBarAvgSharp.SetRangeValue(0, 0, 100);
    Exit;
  end;

  ActiveCnt := 0;
  InjCnt    := 0;
  SumCond   := 0.0;
  SumSharp  := 0.0;

  for I := 0 to FClub.Squad.Count - 1 do
  begin
    P := FClub.Squad[I];
    if (P = nil) or P.IsRetired then
      Continue;
    if P.IsInjured then
      Inc(InjCnt)
    else
    begin
      SumCond  := SumCond + P.Condition;
      SumSharp := SumSharp + P.MatchSharpness;
      Inc(ActiveCnt);
    end;
  end;

  if ActiveCnt > 0 then
  begin
    AvgCond  := SumCond / ActiveCnt;
    AvgSharp := SumSharp / ActiveCnt;
  end
  else
  begin
    AvgCond  := 0.0;
    AvgSharp := 0.0;
  end;

  lblSummary.Caption :=
    FClub.Name + '  |  Active: ' + IntToStr(ActiveCnt) +
    '  |  Injured: ' + IntToStr(InjCnt) +
    '  |  Cash: ' + TFormatHelpers.FormatMoneyCompact(FClub.CashBalance);

  FBarAvgCond.SetRangeValue(Single(AvgCond), 0.0, 100.0);
  FBarAvgSharp.SetRangeValue(Single(AvgSharp), 0.0, 100.0);
end;

procedure TFraTraining.TryUpgradeFacility(AFacility: TFacilityType);
var
  Cost: Int64;
  ErrMsg, FacName: string;
begin
  if FClub = nil then
    Exit;

  if not TEconomyEngine.CanUpgradeFacility(FClub, AFacility, Cost) then
    Exit;

  if AFacility = ftTraining then
    FacName := 'Training Ground'
  else
    FacName := 'Medical Center';

  if TFrmConfirmDialog.Confirm(
    'Upgrade ' + FacName,
    'Invest ' + TFormatHelpers.FormatMoney(Cost) + ' to upgrade the ' + FacName +
    ' to Level ' + IntToStr(TEconomyEngine.GetFacilityLevel(FClub, AFacility) + 1) + '?',
    'Upgrade', Self
  ) then
  begin
    if TEconomyEngine.UpgradeFacility(FClub, AFacility, ErrMsg, FState) then
    begin
      UpdateFacilityAndStaffCard;
      UpdateSummaryStrip;
      RebuildSquadList;
      NotifyChanged;
    end
    else
      TFrmConfirmDialog.ShowInfo('Upgrade Failed', ErrMsg, 'OK', Self);
  end;
end;

procedure TFraTraining.NotifyChanged;
begin
  if Assigned(FOnTrainingChanged) then
    FOnTrainingChanged(Self);
end;

procedure TFraTraining.RefreshTraining(AClub: TClub; AState: TGameState);
begin
  FState := ResolveState(AState);
  if AClub <> nil then
    FClub := AClub
  else if FState <> nil then
    FClub := FState.GetUserClub
  else
    FClub := nil;

  FUpdatingUI := True;
  try
    if (FClub <> nil) and (FClub.Tactics <> nil) then
    begin
      cbFocus.ItemIndex     := ClampInt(Ord(FClub.Tactics.TrainingFocus), 0, cbFocus.Items.Count - 1);
      cbIntensity.ItemIndex := ClampInt(Ord(GetEffectiveIntensity), 0, cbIntensity.Items.Count - 1);
    end;
  finally
    FUpdatingUI := False;
  end;

  UpdateSummaryStrip;
  UpdateScheduleImpactPreview;
  UpdateFacilityAndStaffCard;
  RebuildSquadList;
  pbColHeader.Invalidate;
end;

procedure TFraTraining.cbFocusChange(Sender: TObject);
var
  NewFocus: TTrainingFocus;
  NewIntensity: TTrainingIntensity;
begin
  if FUpdatingUI or (FClub = nil) or (FClub.Tactics = nil) or (cbFocus.ItemIndex < 0) then
    Exit;

  NewFocus := TTrainingFocus(ClampInt(cbFocus.ItemIndex, Ord(Low(TTrainingFocus)), Ord(High(TTrainingFocus))));
  if NewFocus = tfRecovery then
    NewIntensity := tiLight
  else
    NewIntensity := FClub.Tactics.TrainingIntensity;

  TTrainingEngine.SetClubTrainingSchedule(FClub, NewFocus, NewIntensity, FState);

  FUpdatingUI := True;
  try
    cbIntensity.ItemIndex := ClampInt(Ord(NewIntensity), 0, cbIntensity.Items.Count - 1);
  finally
    FUpdatingUI := False;
  end;

  UpdateScheduleImpactPreview;
  RebuildSquadList;
  NotifyChanged;
end;

procedure TFraTraining.cbIntensityChange(Sender: TObject);
var
  NewIntensity: TTrainingIntensity;
begin
  if FUpdatingUI or (FClub = nil) or (FClub.Tactics = nil) or (cbIntensity.ItemIndex < 0) then
    Exit;

  if FClub.Tactics.TrainingFocus = tfRecovery then
    NewIntensity := tiLight
  else
    NewIntensity := TTrainingIntensity(ClampInt(cbIntensity.ItemIndex, Ord(Low(TTrainingIntensity)), Ord(High(TTrainingIntensity))));

  TTrainingEngine.SetClubTrainingSchedule(
    FClub,
    FClub.Tactics.TrainingFocus,
    NewIntensity,
    FState
  );
  UpdateScheduleImpactPreview;
  RebuildSquadList;
  NotifyChanged;
end;

procedure TFraTraining.btnUpgradeTrainClick(Sender: TObject);
begin
  TryUpgradeFacility(ftTraining);
end;

procedure TFraTraining.btnUpgradeMedClick(Sender: TObject);
begin
  TryUpgradeFacility(ftMedical);
end;

procedure TFraTraining.cbStatusFilterChange(Sender: TObject);
begin
  RebuildSquadList;
end;

procedure TFraTraining.cbSortModeChange(Sender: TObject);
begin
  RebuildSquadList;
end;

procedure TFraTraining.edtSearchChange(Sender: TObject);
begin
  RebuildSquadList;
end;

procedure TFraTraining.pbColHeaderPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XRisk, XGrowth, XSharp, XCond, XOvr, XAge: Integer;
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

  XRisk   := W - 78;
  XGrowth := XRisk - 68;
  XSharp  := XGrowth - 60;
  XCond   := XSharp - 86;
  XOvr    := XCond - 64;
  XAge    := XOvr - 36;

  DrawCol(8, 50, 'POS', taCenter);
  DrawCol(56, XAge - 4, 'PLAYER', taLeftJustify);
  DrawCol(XAge, XOvr, 'AGE', taCenter);
  DrawCol(XOvr, XCond, 'OVR/POT', taCenter);
  DrawCol(XCond, XSharp, 'COND', taCenter);
  DrawCol(XSharp, XGrowth, 'SHARP', taCenter);
  DrawCol(XGrowth, XRisk, 'GROWTH', taCenter);
  DrawCol(XRisk, W - 8, 'STATUS/RISK', taRightJustify);
end;

procedure TFraTraining.lstPlayersDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  P: TPlayer;
  W, XRisk, XGrowth, XSharp, XCond, XOvr, XAge: Integer;
  BgClr, BarClr: TColor;
  PosPair: TStatusColorPair;
  BarR: TRect;
  FocusMode: TTrainingFocus;
  GrowthScore, InjRisk: Double;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FVisibleCount) then
    Exit;

  P := FVisible[Index];
  if P = nil then
    Exit;

  C := lstPlayers.Canvas;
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

  FocusMode := GetEffectiveFocus;

  XRisk   := ARect.Left + W - 78;
  XGrowth := XRisk - 68;
  XSharp  := XGrowth - 60;
  XCond   := XSharp - 86;
  XOvr    := XCond - 64;
  XAge    := XOvr - 36;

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
    C, Rect(ARect.Left + 8, ARect.Top + 6, ARect.Left + 48, ARect.Bottom - 7),
    PosToStr(P.Position), PosPair.Bg, PosPair.Fg
  );

  // 2. Player Name
  C.Brush.Style := bsClear;
  C.Font.Size   := UI_FONT_SM;
  if P.IsInjured then
  begin
    C.Font.Style := [];
    C.Font.Color := CLR_TEXT_MUTED;
  end
  else
  begin
    C.Font.Style := [fsBold];
    C.Font.Color := CLR_TEXT_PRIMARY;
  end;
  TS.Alignment := taLeftJustify;
  C.TextRect(
    Rect(ARect.Left + 56, ARect.Top, XAge - 4, ARect.Bottom),
    ARect.Left + 56, ARect.Top, P.GetFullName, TS
  );

  // 3. Age
  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_SECONDARY;
  TS.Alignment := taCenter;
  C.TextRect(Rect(XAge, ARect.Top, XOvr, ARect.Bottom), XAge, ARect.Top, IntToStr(P.Age), TS);

  // 4. OVR / POT
  C.Font.Style := [fsBold];
  C.Font.Color := TStatusColors.ForOverall(P.GetOverallRating);
  C.TextRect(
    Rect(XOvr, ARect.Top, XCond, ARect.Bottom),
    XOvr, ARect.Top,
    IntToStr(P.GetOverallRating) + '/' + IntToStr(P.Potential), TS
  );

  // 5. Condition Progress Bar
  BarR   := Rect(XCond + 6, ARect.Top + 8, XSharp - 6, ARect.Bottom - 9);
  BarClr := TStatusColors.ForCondition(P.Condition);
  TUITheme.DrawProgressBar(C, BarR, P.Condition, BarClr, CLR_BG_DARKEST);
  C.Brush.Style := bsClear;
  C.Font.Size   := UI_FONT_XS;
  C.Font.Style  := [fsBold];
  C.Font.Color  := CLR_TEXT_PRIMARY;
  C.TextRect(BarR, BarR.Left, BarR.Top, IntToStr(Round(P.Condition)) + '%', TS);

  // 6. Match Sharpness
  C.Font.Size  := UI_FONT_SM;
  C.Font.Color := TStatusColors.ForSharpness(P.MatchSharpness);
  C.TextRect(
    Rect(XSharp, ARect.Top, XGrowth, ARect.Bottom),
    XSharp, ARect.Top, IntToStr(P.MatchSharpness) + '%', TS
  );

  // 7. Weekly Growth Potential Score (synchronized with uTrainingEngine rules)
  if P.IsInjured then
  begin
    C.Font.Style := [];
    C.Font.Color := CLR_TEXT_MUTED;
    C.TextRect(Rect(XGrowth, ARect.Top, XRisk, ARect.Bottom), XGrowth, ARect.Top, '-', TS);
  end
  else
  begin
    GrowthScore := GetEffectiveGrowthScore(P);
    if GrowthScore >= 1.8 then
      C.Font.Color := CLR_ACCENT_GOLD
    else if GrowthScore >= 1.0 then
      C.Font.Color := CLR_STATUS_SUCCESS
    else if GrowthScore > 0.2 then
      C.Font.Color := CLR_TEXT_PRIMARY
    else
      C.Font.Color := CLR_TEXT_MUTED;

    C.TextRect(
      Rect(XGrowth, ARect.Top, XRisk, ARect.Bottom),
      XGrowth, ARect.Top, FloatToStrF(GrowthScore, ffFixed, 4, 2), TS
    );
  end;

  // 8. Status (if injured) or Weekly Training Injury Risk %
  TS.Alignment := taRightJustify;
  C.Font.Size  := UI_FONT_XS;
  C.Font.Style := [fsBold];
  if P.IsInjured then
  begin
    C.Font.Color := TStatusColors.ForInjuryDays(P.InjuryDays);
    C.TextRect(
      Rect(XRisk, ARect.Top, ARect.Right - 8, ARect.Bottom),
      XRisk, ARect.Top, 'INJ (' + IntToStr(P.InjuryDays) + 'd)', TS
    );
  end
  else if FocusMode = tfRecovery then
  begin
    C.Font.Color := CLR_STATUS_SUCCESS;
    C.TextRect(
      Rect(XRisk, ARect.Top, ARect.Right - 8, ARect.Bottom),
      XRisk, ARect.Top, '0.0% Risk', TS
    );
  end
  else
  begin
    InjRisk := GetEffectiveInjuryRisk(P) * 100.0;
    if InjRisk >= 4.0 then
      C.Font.Color := CLR_STATUS_DANGER
    else if InjRisk >= 2.0 then
      C.Font.Color := CLR_STATUS_WARNING
    else
      C.Font.Color := CLR_TEXT_SECONDARY;

    C.TextRect(
      Rect(XRisk, ARect.Top, ARect.Right - 8, ARect.Bottom),
      XRisk, ARect.Top, FloatToStrF(InjRisk, ffFixed, 4, 1) + '% Risk', TS
    );
  end;
end;

procedure TFraTraining.lstPlayersDblClick(Sender: TObject);
var
  Idx: Integer;
begin
  Idx := lstPlayers.ItemIndex;
  if (Idx >= 0) and (Idx < FVisibleCount) then
    if TFrmPlayerProfile.Execute(FVisible[Idx], FClub, FState, Self) then
      RefreshTraining(FClub, FState);
end;

end.
