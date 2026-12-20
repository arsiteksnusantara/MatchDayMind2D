unit uFraMatchday;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, ExtCtrls, StdCtrls,
  LCLType, Math,
  uAppConstants, uGameTypes, uMathRNG, uAudioManager,
  uModelPlayer, uModelClub, uModelFixture, uModelMatch, uModelTactics,
  uGameState,  uCtrlCyberButton,
  uMatchEngine, uMatchRatingEngine, uCalendarEngine, uBoardEngine,
  uUITheme, uStatusColors, uFormatHelpers, uAssetManager,
  uCtrlMatchPitch2D, uFrmPlayerProfile, uFrmConfirmDialog;

type
  TMatchCompletedEvent = procedure(Sender: TObject; AFixture: TFixture;
    const ABoardReport: TBoardEvaluationReport) of object;

  { High-efficiency Live Matchday Simulation & Touchline Management Frame.
    Drives the 2D pitch at 30-60 FPS while throttling scoreboard, stats, and
    owner-drawn commentary repaints strictly to state transitions. }

  { TFraMatchday }

  TFraMatchday = class(TFrame)
    btnFinishMatch: TButton;
    btnInstantSim: TButton;
    btnMakeSub: TButton;
    btnPlayPause: TButton;
    btnSpeed1x: TButton;
    btnSpeed2x: TButton;
    btnSpeed4x: TButton;
    cbMentality: TComboBox;
    cbPressing: TComboBox;
    cbSubIn: TComboBox;
    cbSubOut: TComboBox;
    cbTempo: TComboBox;
    lblAwayName: TLabel;
    lblClock: TLabel;
    lblEventsHeader: TLabel;
    lblHomeName: TLabel;
    lblMentality: TLabel;
    lblPressing: TLabel;
    lblScore: TLabel;
    lblSubsHeader: TLabel;
    lblTacticsHeader: TLabel;
    lblTempo: TLabel;
    lblVenue: TLabel;
    lstEvents: TListBox;
    pbAwayLogo: TPaintBox;
    pbHomeLogo: TPaintBox;
    pnlControls: TPanel;
    pnlEvents: TPanel;
    pnlLiveTactics: TPanel;
    pnlRight: TPanel;
    pnlBody: TPanel;
    pnlCenter: TPanel;
    pnlPitchHost: TPanel;
    pnlScoreboard: TPanel;
    pnlStatsBar: TPanel;
    lblStatPoss: TLabel;
    lblStatShots: TLabel;
    lblStatOnTarget: TLabel;
    lblStatFouls: TLabel;
    pnlSubs: TPanel;
    tmrMatchLoop: TTimer;
    procedure pbHomeLogoPaint(Sender: TObject);
    procedure pbAwayLogoPaint(Sender: TObject);
    procedure btnPlayPauseClick(Sender: TObject);
    procedure btnSpeed1xClick(Sender: TObject);
    procedure btnSpeed2xClick(Sender: TObject);
    procedure btnSpeed4xClick(Sender: TObject);
    procedure btnInstantSimClick(Sender: TObject);
    procedure btnFinishMatchClick(Sender: TObject);
    procedure cbLiveTacticChange(Sender: TObject);
    procedure btnMakeSubClick(Sender: TObject);
    procedure lstEventsDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure tmrMatchLoopTimer(Sender: TObject);
  private
    FState: TGameState;
    FFixture: TFixture;
    FHomeClub: TClub;
    FAwayClub: TClub;
    FUserSide: TTeamSide;
    FIsUserInvolved: Boolean;
    FMatch: TMatchState;
    FMatchEngine: TMatchEngine;
    FPitch2D: TCtrlMatchPitch2D;

    FIsPlaying: Boolean;
    FIsFinalized: Boolean;
    FSimSpeed: Byte; // 1 = 1x, 2 = 2x, 4 = 4x
    FFrameAccum: Integer;
    FWaitingSecondHalf: Boolean;
    FUpdatingUI: Boolean;

    // Dirty-check cache to prevent redundant LCL label/list repaints
    FLastMinute: SmallInt;
    FLastHomeGoals: SmallInt;
    FLastAwayGoals: SmallInt;
    FLastEventCount: Integer;
    FLastHalfTime: Boolean;
    FLastFullTime: Boolean;

    // Lightweight slot index maps for substitution dropdowns
    FSubOutSlots: array[0..10] of Byte;
    FSubOutCount: Integer;
    FSubInSlots: array[0..6] of Byte;
    FSubInCount: Integer;

    FBoardReport: TBoardEvaluationReport;
    FOnMatchCompleted: TMatchCompletedEvent;

    function ResolveState(AState: TGameState): TGameState; inline;
    procedure CreateRuntimeControls;
    procedure ApplyThemeLayout;
    procedure PopulateTacticsCombos;
    procedure PitchPlayerClick(Sender: TObject; ASide: TTeamSide;
      ASlotIndex: Byte; APlayer: TPlayer);

    function GetUserTeamState: PMatchTeamState; inline;
    procedure SyncScoreboardAndStats(AForce: Boolean = False);
    procedure SyncEventFeed(AForce: Boolean = False);
    procedure SyncLiveTacticsUI;
    procedure RefreshSubCombos;
    procedure UpdateSpeedButtons;
    procedure SetMatchRunning(ARunning: Boolean);
    procedure HandleFullTimeReached;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    procedure StartMatch(AFixture: TFixture; AState: TGameState = nil);
    procedure StopAndReset;

    property Fixture: TFixture read FFixture;
    property IsMatchFinished: Boolean read FIsFinalized;
    property OnMatchCompleted: TMatchCompletedEvent read FOnMatchCompleted write FOnMatchCompleted;
  end;

implementation

{$R *.lfm}

const
  MAX_MATCH_SUBS    = 5;
  FRAME_INTERVAL_MS = 33; // ~30 FPS base loop

{ TFraMatchday }

constructor TFraMatchday.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FState             := nil;
  FFixture           := nil;
  FHomeClub          := nil;
  FAwayClub          := nil;
  FUserSide          := tsHome;
  FIsUserInvolved    := False;
  FMatch             := nil;
  FMatchEngine       := TMatchEngine.Create;

  FIsPlaying         := False;
  FIsFinalized       := False;
  FSimSpeed          := 1;
  FFrameAccum        := 0;
  FWaitingSecondHalf := False;
  FUpdatingUI        := False;

  FLastMinute        := -1;
  FLastHomeGoals     := -1;
  FLastAwayGoals     := -1;
  FLastEventCount    := -1;
  FLastHalfTime      := False;
  FLastFullTime      := False;
  FSubOutCount       := 0;
  FSubInCount        := 0;
  FBoardReport.Clear;

  tmrMatchLoop.Enabled  := False;
  tmrMatchLoop.Interval := FRAME_INTERVAL_MS;

  CreateRuntimeControls;
  PopulateTacticsCombos;
  ApplyThemeLayout;
  UpdateSpeedButtons;
end;

destructor TFraMatchday.Destroy;
begin
  tmrMatchLoop.Enabled := False;
  if AudioManager <> nil then
    AudioManager.StopCrowdAmbient;
  if FPitch2D <> nil then
    FPitch2D.BindMatchState(nil);
  FMatch := nil;
  FreeAndNil(FMatchEngine);
  inherited Destroy;
end;

function TFraMatchday.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else if FState <> nil then
    Result := FState
  else
    Result := GameState;
end;

procedure TFraMatchday.CreateRuntimeControls;
begin
  FPitch2D := TCtrlMatchPitch2D.Create(Self);
  FPitch2D.Parent          := pnlPitchHost;
  FPitch2D.Align           := alClient;
  FPitch2D.Orientation     := poHorizontal;
  FPitch2D.ShowPlayerNames := True;
  FPitch2D.ShowStaminaBar  := True;
  FPitch2D.ShowPassVector  := True;
  FPitch2D.OnPlayerClick   := @PitchPlayerClick;
end;

procedure TFraMatchday.PopulateTacticsCombos;
begin
  FUpdatingUI := True;
  try
    cbMentality.Items.Clear;
    cbMentality.Items.Add('Very Defensive');
    cbMentality.Items.Add('Defensive');
    cbMentality.Items.Add('Balanced');
    cbMentality.Items.Add('Attacking');
    cbMentality.Items.Add('All-Out Attack');
    cbMentality.ItemIndex := 2;

    cbPressing.Items.Clear;
    cbPressing.Items.Add('Low Block');
    cbPressing.Items.Add('Balanced');
    cbPressing.Items.Add('High Press');
    cbPressing.ItemIndex := 1;

    cbTempo.Items.Clear;
    cbTempo.Items.Add('Slow');
    cbTempo.Items.Add('Normal');
    cbTempo.Items.Add('Fast');
    cbTempo.ItemIndex := 1;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFraMatchday.ApplyThemeLayout;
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

  TUITheme.ApplyPanelTheme(pnlScoreboard, False);
  pnlScoreboard.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlControls, False);
  pnlControls.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlCenter, False);
  pnlCenter.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlPitchHost, False);
  pnlPitchHost.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlStatsBar, False);
  pnlStatsBar.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlRight, False);
  pnlRight.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlLiveTactics, True);
  TUITheme.ApplyPanelTheme(pnlSubs, True);
  TUITheme.ApplyPanelTheme(pnlEvents, True);

  TUITheme.ApplyLabelTheme(lblHomeName, UI_FONT_LG, CLR_ACCENT_INFO, True);
  TUITheme.ApplyLabelTheme(lblAwayName, UI_FONT_LG, CLR_STATUS_DANGER, True);
  TUITheme.ApplyLabelTheme(lblScore, UI_FONT_TITLE, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblClock, UI_FONT_MD, CLR_ACCENT_GOLD, True);
  TUITheme.ApplyLabelTheme(lblVenue, UI_FONT_XS, CLR_TEXT_MUTED, False);

  TUITheme.ApplyLabelTheme(lblStatPoss, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblStatShots, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblStatOnTarget, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblStatFouls, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyLabelTheme(lblTacticsHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblMentality, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblPressing, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblTempo, UI_FONT_XS, CLR_TEXT_SECONDARY, True);

  TUITheme.ApplyLabelTheme(lblSubsHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblEventsHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);

  StyleCombo(cbMentality);
  StyleCombo(cbPressing);
  StyleCombo(cbTempo);
  StyleCombo(cbSubOut);
  StyleCombo(cbSubIn);

  lstEvents.DoubleBuffered := True;
  lstEvents.Color          := CLR_BG_PANEL;
  lstEvents.BorderStyle    := bsNone;
  lstEvents.Style          := lbOwnerDrawFixed;
  lstEvents.ItemHeight     := 28;
  lstEvents.Font.Name      := UI_FONT_NAME;
  lstEvents.Font.Size      := UI_FONT_XS;
  lstEvents.Font.Color     := CLR_TEXT_PRIMARY;
  TCyberButtonStyler.ApplyTo(Self);
end;

procedure TFraMatchday.pbHomeLogoPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
begin
  C := pbHomeLogo.Canvas;
  R := Rect(0, 0, pbHomeLogo.Width, pbHomeLogo.Height);
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_HEADER;
  C.FillRect(R);

  if FHomeClub <> nil then
    AssetManager.DrawClubLogo(C, R, FHomeClub.Id, FHomeClub.ShortName, CLR_ACCENT_INFO);
end;

procedure TFraMatchday.pbAwayLogoPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
begin
  C := pbAwayLogo.Canvas;
  R := Rect(0, 0, pbAwayLogo.Width, pbAwayLogo.Height);
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_HEADER;
  C.FillRect(R);

  if FAwayClub <> nil then
    AssetManager.DrawClubLogo(C, R, FAwayClub.Id, FAwayClub.ShortName, CLR_STATUS_DANGER);
end;

function TFraMatchday.GetUserTeamState: PMatchTeamState;
begin
  if FMatch = nil then
    Exit(nil);
  if FUserSide = tsHome then
    Result := @FMatch.Home
  else
    Result := @FMatch.Away;
end;

procedure TFraMatchday.PitchPlayerClick(Sender: TObject; ASide: TTeamSide;
  ASlotIndex: Byte; APlayer: TPlayer);
var
  WasRunning: Boolean;
begin
  if APlayer = nil then
    Exit;

  WasRunning := FIsPlaying;
  if WasRunning then
    SetMatchRunning(False);

  TFrmPlayerProfile.Execute(APlayer, FState.GetUserClub, FState, Self);

  if WasRunning and (not FIsFinalized) then
    SetMatchRunning(True);
end;

procedure TFraMatchday.StartMatch(AFixture: TFixture; AState: TGameState);
begin
  StopAndReset;

  FState   := ResolveState(AState);
  FFixture := AFixture;
  if (FState = nil) or (FFixture = nil) then
    Exit;

  FHomeClub := FState.FindClubById(FFixture.HomeClubId);
  FAwayClub := FState.FindClubById(FFixture.AwayClubId);
  if (FHomeClub = nil) or (FAwayClub = nil) then
    Exit;

  FIsUserInvolved := FFixture.InvolvesClub(FState.UserClubId);
  if FHomeClub.Id = FState.UserClubId then
    FUserSide := tsHome
  else
    FUserSide := tsAway;

  FMatchEngine.StartMatch(FFixture, FHomeClub, FAwayClub, False);
  FMatch := FMatchEngine.Match;
  FMatch.IsPaused := True;
  FPitch2D.BindMatchState(FMatch);

  lblHomeName.Caption := FHomeClub.Name;
  lblAwayName.Caption := FAwayClub.Name;
  lblVenue.Caption    := 'MD ' + IntToStr(FFixture.Matchday) + '  |  ' +
                         FHomeClub.StadiumName + '  |  ' +
                         TFormatHelpers.FormatISODateShort(FFixture.MatchDate);

  if pbHomeLogo <> nil then
    pbHomeLogo.Invalidate;
  if pbAwayLogo <> nil then
    pbAwayLogo.Invalidate;

  FIsFinalized           := False;
  FFrameAccum            := 0;
  FWaitingSecondHalf     := False;
  FBoardReport.Clear;
  btnFinishMatch.Enabled := False;
  btnFinishMatch.Visible := False;
  btnInstantSim.Enabled  := True;
  btnPlayPause.Enabled   := True;

  pnlLiveTactics.Enabled := FIsUserInvolved;
  pnlSubs.Enabled        := FIsUserInvolved;

  SyncLiveTacticsUI;
  RefreshSubCombos;
  SyncScoreboardAndStats(True);
  SyncEventFeed(True);
  UpdateSpeedButtons;
  FPitch2D.RenderFrame;

  SetMatchRunning(False);
end;

procedure TFraMatchday.StopAndReset;
begin
  SetMatchRunning(False);
  if AudioManager <> nil then
    AudioManager.StopCrowdAmbient;
  if FPitch2D <> nil then
    FPitch2D.BindMatchState(nil);
  FMatch := nil;

  FFixture           := nil;
  FHomeClub          := nil;
  FAwayClub          := nil;
  FIsFinalized       := False;
  FFrameAccum        := 0;
  FWaitingSecondHalf := False;
  FLastMinute        := -1;
  FLastHomeGoals     := -1;
  FLastAwayGoals     := -1;
  FLastEventCount    := -1;
  FLastHalfTime      := False;
  FLastFullTime      := False;
  FSubOutCount       := 0;
  FSubInCount        := 0;

  if pbHomeLogo <> nil then
    pbHomeLogo.Invalidate;
  if pbAwayLogo <> nil then
    pbAwayLogo.Invalidate;

  lstEvents.Items.Clear;
  cbSubOut.Items.Clear;
  cbSubIn.Items.Clear;
end;

procedure TFraMatchday.SetMatchRunning(ARunning: Boolean);
begin
  if (FMatch = nil) or FIsFinalized then
    FIsPlaying := False
  else
    FIsPlaying := ARunning;

  if FMatch <> nil then
    FMatch.IsPaused := not FIsPlaying;

  tmrMatchLoop.Enabled := FIsPlaying;

  if AudioManager <> nil then
  begin
    if FIsPlaying then
    begin
      AudioManager.StartCrowdAmbient;
      AudioManager.PauseCrowdAmbient(False);
    end
    else
      AudioManager.PauseCrowdAmbient(True);
  end;

  if FIsFinalized then
    btnPlayPause.Caption := 'Full Time'
  else if FIsPlaying then
    btnPlayPause.Caption := 'Pause'
  else if FWaitingSecondHalf then
    btnPlayPause.Caption := 'Start 2nd Half'
  else if (FMatch <> nil) and (FMatch.CurrentMinute = 0) then
    btnPlayPause.Caption := 'Kick Off'
  else
    btnPlayPause.Caption := 'Resume';
end;

procedure TFraMatchday.UpdateSpeedButtons;
  procedure MarkBtn(ABtn: TButton; AActive: Boolean);
  begin
    if AActive then
      ABtn.Font.Style := [fsBold]
    else
      ABtn.Font.Style := [];
  end;
begin
  MarkBtn(btnSpeed1x, FSimSpeed = 1);
  MarkBtn(btnSpeed2x, FSimSpeed = 2);
  MarkBtn(btnSpeed4x, FSimSpeed = 4);
end;

procedure TFraMatchday.SyncLiveTacticsUI;
var
  UserClub: TClub;
begin
  if (not FIsUserInvolved) or (FState = nil) then
    Exit;

  UserClub := FState.GetUserClub;
  if (UserClub = nil) or (UserClub.Tactics = nil) then
    Exit;

  FUpdatingUI := True;
  try
    cbMentality.ItemIndex := ClampInt(Ord(UserClub.Tactics.Mentality), 0, cbMentality.Items.Count - 1);
    cbPressing.ItemIndex  := ClampInt(Ord(UserClub.Tactics.Pressing), 0, cbPressing.Items.Count - 1);
    cbTempo.ItemIndex     := ClampInt(Ord(UserClub.Tactics.Tempo), 0, cbTempo.Items.Count - 1);
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFraMatchday.RefreshSubCombos;
var
  Team: PMatchTeamState;
  I: Integer;
  PS: TMatchPlayerState;
  SubsLeft: Integer;
begin
  cbSubOut.Items.BeginUpdate;
  cbSubIn.Items.BeginUpdate;
  try
    cbSubOut.Items.Clear;
    cbSubIn.Items.Clear;
    FSubOutCount := 0;
    FSubInCount  := 0;

    Team := GetUserTeamState;
    if (Team = nil) or (not FIsUserInvolved) then
    begin
      lblSubsHeader.Caption := 'SUBSTITUTIONS';
      btnMakeSub.Enabled    := False;
      Exit;
    end;

    SubsLeft := Max(0, MAX_MATCH_SUBS - Integer(Team^.Stats.SubstitutionsUsed));
    lblSubsHeader.Caption := 'SUBSTITUTIONS (' + IntToStr(SubsLeft) + ' LEFT)';

    // Slots 1..11: active on-pitch players eligible to come off
    for I := 1 to 11 do
    begin
      PS := Team^.Players[I];
      if PS.CanPlay and (PS.Player <> nil) and (not PS.IsSentOff) then
      begin
        FSubOutSlots[FSubOutCount] := Byte(I);
        Inc(FSubOutCount);
        cbSubOut.Items.Add(
          PosToStr(PS.AssignedPos) + ' ' + PS.Player.LastName +
          ' (' + IntToStr(Round(PS.Stamina)) + '%)'
        );
      end;
    end;

    // Slots 12..18: unused substitutes on the bench
    for I := 12 to TOTAL_MATCHDAY_SLOTS do
    begin
      PS := Team^.Players[I];
      if (PS.Player <> nil) and (not PS.CanPlay) and (not PS.IsSubbedOff) and (not PS.IsSentOff) then
      begin
        FSubInSlots[FSubInCount] := Byte(I);
        Inc(FSubInCount);
        cbSubIn.Items.Add(
          PosToStr(PS.Player.Position) + ' ' + PS.Player.LastName +
          ' (OVR ' + IntToStr(PS.Player.GetOverallRating) + ')'
        );
      end;
    end;

    if cbSubOut.Items.Count > 0 then
      cbSubOut.ItemIndex := 0;
    if cbSubIn.Items.Count > 0 then
      cbSubIn.ItemIndex := 0;

    btnMakeSub.Enabled := (not FIsFinalized) and (SubsLeft > 0) and
                          (FSubOutCount > 0) and (FSubInCount > 0);
  finally
    cbSubOut.Items.EndUpdate;
    cbSubIn.Items.EndUpdate;
  end;
end;

procedure TFraMatchday.SyncScoreboardAndStats(AForce: Boolean);
var
  TotalPoss, HomePossPct, AwayPossPct: Integer;
begin
  if FMatch = nil then
    Exit;

  if AForce or (FLastHomeGoals <> FMatch.Home.Stats.Goals) or
     (FLastAwayGoals <> FMatch.Away.Stats.Goals) then
  begin
    FLastHomeGoals   := FMatch.Home.Stats.Goals;
    FLastAwayGoals   := FMatch.Away.Stats.Goals;
    lblScore.Caption := IntToStr(FMatch.Home.Stats.Goals) + '  -  ' +
                        IntToStr(FMatch.Away.Stats.Goals);
  end;

  if AForce or (FLastMinute <> FMatch.CurrentMinute) or
     (FLastHalfTime <> FMatch.IsHalfTime) or (FLastFullTime <> FMatch.IsFullTime) then
  begin
    FLastMinute   := FMatch.CurrentMinute;
    FLastHalfTime := FMatch.IsHalfTime;
    FLastFullTime := FMatch.IsFullTime;

    lblClock.Caption := TFormatHelpers.FormatMatchMinute(
      FMatch.CurrentMinute, FMatch.IsHalfTime, FMatch.IsFullTime
    );

    TotalPoss := Integer(FMatch.Home.Stats.PossessionTicks) +
                 Integer(FMatch.Away.Stats.PossessionTicks);
    if TotalPoss > 0 then
      HomePossPct := Round((FMatch.Home.Stats.PossessionTicks * 100.0) / TotalPoss)
    else
      HomePossPct := 50;
    AwayPossPct := 100 - HomePossPct;

    lblStatPoss.Caption :=
      'Possession: ' + IntToStr(HomePossPct) + '% - ' + IntToStr(AwayPossPct) + '%';
    lblStatShots.Caption :=
      'Shots: ' + IntToStr(FMatch.Home.Stats.Shots) + ' - ' + IntToStr(FMatch.Away.Stats.Shots);
    lblStatOnTarget.Caption :=
      'On Target: ' + IntToStr(FMatch.Home.Stats.ShotsOnTarget) + ' - ' +
      IntToStr(FMatch.Away.Stats.ShotsOnTarget);
    lblStatFouls.Caption :=
      'Fouls: ' + IntToStr(FMatch.Home.Stats.Fouls) + ' - ' + IntToStr(FMatch.Away.Stats.Fouls);
  end;
end;

procedure TFraMatchday.SyncEventFeed(AForce: Boolean);
var
  Cnt: Integer;
begin
  if FMatch = nil then
    Exit;

  Cnt := FMatch.EventCount;
  if (not AForce) and (Cnt = FLastEventCount) then
    Exit;

  // Trigger matchday SFX on newly arrived events
  if (AudioManager <> nil) and (Cnt > FLastEventCount) and (FLastEventCount >= 0) and (Cnt > 0) then
  begin
    case FMatch.Events[Cnt - 1].EventType of
      meGoal:
        AudioManager.PlaySFX(sfxCrowdGoal);
      meFoul, meYellowCard, meRedCard:
        AudioManager.PlaySFX(sfxWhistleFoul);
      meHalfTime, meFullTime:
        AudioManager.PlaySFX(sfxWhistleFulltime);
      meSave:
        AudioManager.PlaySFX(sfxBallKick);
    end;
  end;

  FLastEventCount := Cnt;
  lstEvents.Items.BeginUpdate;
  try
    // Only append delta placeholders to avoid rebuilding the entire list
    while lstEvents.Items.Count < Cnt do
      lstEvents.Items.Add('');
    while lstEvents.Items.Count > Cnt do
      lstEvents.Items.Delete(lstEvents.Items.Count - 1);
  finally
    lstEvents.Items.EndUpdate;
  end;

  if Cnt > 0 then
    lstEvents.TopIndex := 0;
  lstEvents.Invalidate;

  // Refresh stamina values in substitution selector when key events occur
  if (Cnt > 0) and (FMatch.Events[Cnt - 1].EventType in [meGoal, meRedCard, meHalfTime, meSubstitution]) then
    RefreshSubCombos;
end;

procedure TFraMatchday.HandleFullTimeReached;
var
  Summary: TMatchRatingSummary;
begin
  if FIsFinalized or (FMatch = nil) or (FFixture = nil) then
    Exit;

  FIsFinalized       := True;
  FWaitingSecondHalf := False;
  SetMatchRunning(False);
  if AudioManager <> nil then
    AudioManager.StopCrowdAmbient;

  btnPlayPause.Enabled   := False;
  btnInstantSim.Enabled  := False;
  btnMakeSub.Enabled     := False;
  btnFinishMatch.Visible := True;
  btnFinishMatch.Enabled := True;

  Summary := TMatchRatingEngine.FinalizeMatchRatings(FMatch);
  FBoardReport := TCalendarEngine.FinalizeUserMatch(FFixture, Summary, FState);

  SyncScoreboardAndStats(True);
  SyncEventFeed(True);
  FPitch2D.RenderFrame;
end;

procedure TFraMatchday.tmrMatchLoopTimer(Sender: TObject);
var
  FramesPerTick: Integer;
  WasHT: Boolean;
begin
  if (not FIsPlaying) or (FMatch = nil) or FIsFinalized then
  begin
    tmrMatchLoop.Enabled := False;
    Exit;
  end;

  Inc(FFrameAccum);
  case FSimSpeed of
    1: FramesPerTick := 12; // ~400 ms per tick (1x)
    2: FramesPerTick := 6;  // ~200 ms per tick (2x)
  else
    FramesPerTick := 2;     // ~66 ms per tick (4x)
  end;

  if FFrameAccum >= FramesPerTick then
  begin
    FFrameAccum := 0;
    WasHT := FMatch.IsHalfTime;
    FMatchEngine.StepTick;

    // Pause automatically once when Half-Time is reached
    if (not WasHT) and FMatch.IsHalfTime then
    begin
      FWaitingSecondHalf := True;
      SetMatchRunning(False);
      RefreshSubCombos;
      SyncScoreboardAndStats(True);
      SyncEventFeed(True);
      FPitch2D.RenderFrame;
      Exit;
    end;

    if FMatch.IsFullTime then
    begin
      HandleFullTimeReached;
      Exit;
    end;

    SyncScoreboardAndStats(False);
    SyncEventFeed(False);
  end;

  // Keep smooth 30 FPS visual interpolation between simulation ticks
  FMatchEngine.InterpolateVisuals(0.22);
  FPitch2D.RenderFrame;
end;

procedure TFraMatchday.btnPlayPauseClick(Sender: TObject);
begin
  if (FMatch = nil) or FIsFinalized then
    Exit;

  if FWaitingSecondHalf then
  begin
    FWaitingSecondHalf := False;
    FFrameAccum        := 0;
    FMatchEngine.ResumeSecondHalf;
    if AudioManager <> nil then
      AudioManager.PlaySFX(sfxWhistleKickoff);
    SetMatchRunning(True);
    SyncScoreboardAndStats(True);
    SyncEventFeed(True);
    Exit;
  end;

  if (not FIsPlaying) and (FMatch.CurrentMinute = 0) and (AudioManager <> nil) then
    AudioManager.PlaySFX(sfxWhistleKickoff);

  SetMatchRunning(not FIsPlaying);
end;

procedure TFraMatchday.btnSpeed1xClick(Sender: TObject);
begin
  FSimSpeed := 1;
  UpdateSpeedButtons;
  if AudioManager <> nil then
    AudioManager.PlayUIClick;
end;

procedure TFraMatchday.btnSpeed2xClick(Sender: TObject);
begin
  FSimSpeed := 2;
  UpdateSpeedButtons;
  if AudioManager <> nil then
    AudioManager.PlayUIClick;
end;

procedure TFraMatchday.btnSpeed4xClick(Sender: TObject);
begin
  FSimSpeed := 4;
  UpdateSpeedButtons;
  if AudioManager <> nil then
    AudioManager.PlayUIClick;
end;

procedure TFraMatchday.btnInstantSimClick(Sender: TObject);
begin
  if (FMatch = nil) or FIsFinalized then
    Exit;

  FWaitingSecondHalf := False;
  SetMatchRunning(False);
  FMatchEngine.SimulateToEnd;
  HandleFullTimeReached;
end;

procedure TFraMatchday.btnFinishMatchClick(Sender: TObject);
var
  DoneFixture: TFixture;
  DoneReport: TBoardEvaluationReport;
begin
  if not FIsFinalized then
    Exit;

  if AudioManager <> nil then
    AudioManager.PlayUIConfirm;

  DoneFixture := FFixture;
  DoneReport  := FBoardReport;

  if Assigned(FOnMatchCompleted) then
    FOnMatchCompleted(Self, DoneFixture, DoneReport);
end;

procedure TFraMatchday.cbLiveTacticChange(Sender: TObject);
var
  UserClub: TClub;
begin
  if FUpdatingUI or (not FIsUserInvolved) or (FState = nil) or (FMatch = nil) then
    Exit;

  UserClub := FState.GetUserClub;
  if (UserClub = nil) or (UserClub.Tactics = nil) then
    Exit;

  UserClub.Tactics.Mentality := TTacticMentality(cbMentality.ItemIndex);
  UserClub.Tactics.Pressing  := TTacticPressing(cbPressing.ItemIndex);
  UserClub.Tactics.Tempo     := TTacticTempo(cbTempo.ItemIndex);
  FMatchEngine.InvalidateTacticsCache;
  FState.MarkDirty;
end;

procedure TFraMatchday.btnMakeSubClick(Sender: TObject);
var
  OutIdx, InIdx: Integer;
  OutSlot, InSlot: Byte;
begin
  if (FMatch = nil) or FIsFinalized or (not FIsUserInvolved) then
    Exit;

  OutIdx := cbSubOut.ItemIndex;
  InIdx  := cbSubIn.ItemIndex;
  if (OutIdx < 0) or (OutIdx >= FSubOutCount) or
     (InIdx < 0) or (InIdx >= FSubInCount) then
    Exit;

  OutSlot := FSubOutSlots[OutIdx];
  InSlot  := FSubInSlots[InIdx];

  if FMatch.PerformSubstitution(FUserSide, OutSlot, InSlot) then
  begin
    if AudioManager <> nil then
      AudioManager.PlayUIConfirm;
    FMatchEngine.InvalidateTacticsCache;
    RefreshSubCombos;
    SyncEventFeed(True);
    FPitch2D.RenderFrame;
  end
  else
    TFrmConfirmDialog.ShowInfo(
      'Substitution Failed',
      'Unable to complete substitution (limit reached or invalid slot).',
      'OK', Self
    );
end;

procedure TFraMatchday.lstEventsDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  EvIdx: Integer;
  Ev: TMatchEvent;
  BgClr, AccentClr: TColor;
  MinR, TxtR: TRect;
  TS: TTextStyle;
begin
  if (FMatch = nil) or (Index < 0) or (Index >= FMatch.EventCount) then
    Exit;

  // Render newest event at top (Index 0 -> EventCount - 1)
  EvIdx := (FMatch.EventCount - 1) - Index;
  Ev    := FMatch.Events[EvIdx];

  C := lstEvents.Canvas;
  BgClr := TStatusColors.ForMatchEventRowBg(Ev.EventType, Ev.IsHighlight);
  if odSelected in State then
    BgClr := CLR_BG_SELECTED;

  C.Brush.Style := bsSolid;
  C.Brush.Color := BgClr;
  C.FillRect(ARect);

  C.Pen.Style := psSolid;
  C.Pen.Color := CLR_BORDER_SUBTLE;
  C.Line(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1);

  AccentClr := TStatusColors.ForMatchEvent(Ev.EventType);
  C.Brush.Color := AccentClr;
  C.Pen.Style   := psClear;
  C.FillRect(Rect(ARect.Left, ARect.Top + 1, ARect.Left + 3, ARect.Bottom - 1));

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  // Minute column
  MinR := Rect(ARect.Left + 6, ARect.Top, ARect.Left + 38, ARect.Bottom);
  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_XS;
  C.Font.Style  := [fsBold];
  C.Font.Color  := AccentClr;
  TS.Alignment  := taCenter;
  C.TextRect(MinR, MinR.Left, MinR.Top, IntToStr(Ev.Minute) + '''', TS);

  // Commentary description
  TxtR := Rect(MinR.Right + 4, ARect.Top, ARect.Right - 6, ARect.Bottom);
  if Ev.EventType in [meGoal, meRedCard, meYellowCard] then
  begin
    C.Font.Style := [fsBold];
    C.Font.Color := CLR_TEXT_PRIMARY;
  end
  else
  begin
    C.Font.Style := [];
    C.Font.Color := CLR_TEXT_SECONDARY;
  end;
  TS.Alignment := taLeftJustify;
  C.TextRect(TxtR, TxtR.Left, TxtR.Top, Ev.Text, TS);
end;

end.
