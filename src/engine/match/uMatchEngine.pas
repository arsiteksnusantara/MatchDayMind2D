unit uMatchEngine;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG, uConfigManager,
  uModelPlayer, uModelClub, uModelTactics, uModelFixture, uModelMatch,
  uPitchZone18, uCommentaryBuilder, uActionResolver,
  uSetPieceResolver, uMatchRatingEngine, uMatchAIEngine;

type
  { High-efficiency 18-Zone Tactical Match Engine for Win32.
    Drives both interactive 2D live matches (tick-by-tick + smooth LERP)
    and headless background AI fixture simulation with zero per-tick heap allocs. }
  TMatchEngine = class
  private
    FMatch: TMatchState;
    FOwnsMatch: Boolean;

    // Cached phase zone density maps (rebuilt on possession flip or tactic change)
    FHomeDensity: TZoneDensityMap;
    FAwayDensity: TZoneDensityMap;
    FDensityPhaseSide: TTeamSide;
    FDensityDirty: Boolean;

    // Simulation clock & flow tracking
    FTicksPerMinute: Byte;
    FTickInMinute: Byte;
    FAddedTimeHalf1: Byte;
    FAddedTimeHalf2: Byte;
    FHalfTimeReached: Boolean;
    FLastAssisterSlot: Byte;
    FTacticalCueCooldown: Byte;
    FIsQuickSim: Boolean;
    FFinalSummary: TMatchRatingSummary;

    function GetPlayerIdFromSlot(ATeam: PMatchTeamState; ASlot: Byte): Integer; inline;
    function PickKickOffCarrier(ATeam: PMatchTeamState): Byte;
    function CalcMatchAttendance(AHome, AAway: TClub): Integer;
    function ResolveFreeKickSetPieceType: TSetPieceType; inline;

    procedure RefreshZoneDensities(APossessionSide: TTeamSide);
    procedure PlaceBallAndCarrier(ASide: TTeamSide; ASlot, AAttackZone: Byte;
      AInFlight: Boolean = False);
    procedure ResetForKickOff(AKickOffSide: TTeamSide);

    procedure UpdateTeamTargetPositions(ATeam: PMatchTeamState; AHasPossession: Boolean);
    procedure SnapPositionsToTargets;
    procedure DrainStaminaMinute(ATeam: PMatchTeamState);

    procedure ApplyActionResult(const ARes: TActionResult);
    procedure ProcessOpenPlayTick;
    procedure ProcessMinuteBoundary;
    procedure EmitTacticalCueIfRelevant;
    procedure FinalizeMatchInternal;
  public
    constructor Create(AMatchState: TMatchState = nil; ATicksPerMinute: Byte = 2);
    destructor Destroy; override;

    // Match Lifecycle
    procedure StartMatch(AFixture: TFixture; AHomeClub, AAwayClub: TClub;
      AQuickSim: Boolean = False);
    procedure ResumeSecondHalf;
    procedure InvalidateTacticsCache; inline;

    // Simulation Stepping
    function StepTick: Boolean;
    function StepMinute: Boolean;
    procedure SimulateToEnd;

    // Smooth 60 FPS Visual Interpolation (call from UI render timer)
    procedure InterpolateVisuals(AAlpha: Single = 0.22);

    // Headless Background Simulation for AI-vs-AI Fixtures
    class function QuickSimulateFixture(AFixture: TFixture;
      AHomeClub, AAwayClub: TClub;
      out ASummary: TMatchRatingSummary): Boolean;

    property Match: TMatchState read FMatch;
    property FinalSummary: TMatchRatingSummary read FFinalSummary;
    property TicksPerMinute: Byte read FTicksPerMinute write FTicksPerMinute;
  end;

implementation

const
  BASE_STAMINA_DRAIN_PER_MIN = 0.36;

{ TMatchEngine }

constructor TMatchEngine.Create(AMatchState: TMatchState; ATicksPerMinute: Byte);
begin
  inherited Create;
  if AMatchState <> nil then
  begin
    FMatch := AMatchState;
    FOwnsMatch := False;
  end
  else
  begin
    FMatch := TMatchState.Create;
    FOwnsMatch := True;
  end;

  if ATicksPerMinute < 1 then
    FTicksPerMinute := 1
  else
    FTicksPerMinute := ATicksPerMinute;

  FTickInMinute := 0;
  FAddedTimeHalf1 := 2;
  FAddedTimeHalf2 := 3;
  FHalfTimeReached := False;
  FLastAssisterSlot := 0;
  FTacticalCueCooldown := 8;
  FIsQuickSim := False;
  FDensityPhaseSide := tsHome;
  FDensityDirty := True;
  FFinalSummary.Clear;
end;

destructor TMatchEngine.Destroy;
begin
  if FOwnsMatch then
    FreeAndNil(FMatch);
  inherited Destroy;
end;

function TMatchEngine.GetPlayerIdFromSlot(ATeam: PMatchTeamState;
  ASlot: Byte): Integer;
begin
  if (ATeam <> nil) and (ASlot >= 1) and (ASlot <= TOTAL_MATCHDAY_SLOTS) and
     (ATeam^.Players[ASlot].Player <> nil) then
    Result := ATeam^.Players[ASlot].Player.Id
  else
    Result := 0;
end;

function TMatchEngine.PickKickOffCarrier(ATeam: PMatchTeamState): Byte;
var
  I: Integer;
begin
  // Prefer a forward or central midfielder for kick-off
  for I := STARTING_XI_COUNT downto 1 do
    if ATeam^.Players[I].CanPlay and (ATeam^.Players[I].AssignedPos <> posGK) then
      Exit(Byte(I));

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
    if ATeam^.Players[I].CanPlay then
      Exit(Byte(I));

  Result := 1;
end;

function TMatchEngine.CalcMatchAttendance(AHome, AAway: TClub): Integer;
var
  FillRatio, RepFactor: Double;
begin
  if (AHome = nil) or (AHome.StadiumCapacity <= 0) then
    Exit(0);

  RepFactor := 0.55 + ((AHome.Reputation + AAway.Reputation) * 0.0022);
  FillRatio := ClampFloat(RepFactor + (GameRNG.RandRangeInt(-6, 8) * 0.01), 0.35, 0.99);
  Result := Round(AHome.StadiumCapacity * FillRatio);
end;

function TMatchEngine.ResolveFreeKickSetPieceType: TSetPieceType;
var
  T: TSetPieceType;
begin
  for T := Low(TSetPieceType) to High(TSetPieceType) do
    if not (T in [spNone, spCorner, spPenalty]) then
      Exit(T);
  Result := spNone;
end;

procedure TMatchEngine.RefreshZoneDensities(APossessionSide: TTeamSide);
begin
  if (not FDensityDirty) and (FDensityPhaseSide = APossessionSide) then
    Exit;

  FDensityPhaseSide := APossessionSide;
  if APossessionSide = tsHome then
  begin
    FHomeDensity := FMatch.Home.Tactics.BuildZoneDensityMap(FMatch.Home.Formation, 1);
    FAwayDensity := FMatch.Away.Tactics.BuildZoneDensityMap(FMatch.Away.Formation, -1);
  end
  else
  begin
    FHomeDensity := FMatch.Home.Tactics.BuildZoneDensityMap(FMatch.Home.Formation, -1);
    FAwayDensity := FMatch.Away.Tactics.BuildZoneDensityMap(FMatch.Away.Formation, 1);
  end;
  FDensityDirty := False;
end;

procedure TMatchEngine.PlaceBallAndCarrier(ASide: TTeamSide;
  ASlot, AAttackZone: Byte; AInFlight: Boolean);
var
  Team: PMatchTeamState;
  Pt: TPitchPoint;
begin
  Team := FMatch.GetTeam(ASide);
  if FIsQuickSim then
    Pt := ZoneToCenterCoords(AAttackZone, ASide)
  else
    Pt := ZoneToRandomPoint(AAttackZone, ASide, 0.05);

  FMatch.Ball.PossessionSide := ASide;
  FMatch.Ball.CarrierSlot := ASlot;
  FMatch.Ball.TargetPos := Pt;
  FMatch.Ball.Pos.Zone := Pt.Zone;
  FMatch.Ball.InFlight := AInFlight;

  if FIsQuickSim then
    FMatch.Ball.Pos := Pt;

  if (ASlot >= 1) and (ASlot <= TOTAL_MATCHDAY_SLOTS) and Team^.Players[ASlot].CanPlay then
  begin
    Team^.Players[ASlot].TargetPos := Pt;
    Team^.Players[ASlot].Pos.Zone := Pt.Zone;
    if FIsQuickSim then
      Team^.Players[ASlot].Pos := Pt;
  end;
end;

procedure TMatchEngine.ResetForKickOff(AKickOffSide: TTeamSide);
var
  Team: PMatchTeamState;
  Carrier: Byte;
begin
  FMatch.Ball.ResetCenter(AKickOffSide);
  Team := FMatch.GetTeam(AKickOffSide);
  Carrier := PickKickOffCarrier(Team);
  FMatch.Ball.CarrierSlot := Carrier;
  FLastAssisterSlot := 0;
  FDensityDirty := True;

  UpdateTeamTargetPositions(@FMatch.Home, AKickOffSide = tsHome);
  UpdateTeamTargetPositions(@FMatch.Away, AKickOffSide = tsAway);
  if (Carrier >= 1) and (Carrier <= TOTAL_MATCHDAY_SLOTS) then
    Team^.Players[Carrier].TargetPos := FMatch.Ball.Pos;
  SnapPositionsToTargets;
end;

procedure TMatchEngine.UpdateTeamTargetPositions(ATeam: PMatchTeamState;
  AHasPossession: Boolean);
var
  I: Integer;
  PhaseZone: Byte;
  BallShiftY, BallShiftX, LineShiftY: Single;
  Pt: TPitchPoint;
begin
  if ATeam = nil then
    Exit;

  // Compute subtle tactical push/drop relative to ball position and defensive line
  BallShiftX := (FMatch.Ball.Pos.X - 0.5) * 0.14;
  BallShiftY := (FMatch.Ball.Pos.Y - 0.5) * 0.18;

  if ATeam^.Tactics.DefenseLine = Low(TDefenseLine) then
    LineShiftY := 0.05
  else if ATeam^.Tactics.DefenseLine = High(TDefenseLine) then
    LineShiftY := -0.05
  else
    LineShiftY := 0.0;

  if ATeam^.Side = tsAway then
    LineShiftY := -LineShiftY;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if not ATeam^.Players[I].CanPlay then
      Continue;

    if (FMatch.Ball.PossessionSide = ATeam^.Side) and (FMatch.Ball.CarrierSlot = I) then
      Continue;

    if I <= STARTING_XI_COUNT then
    begin
      if AHasPossession then
        PhaseZone := ATeam^.Formation.Slots[I].AttackZone
      else
        PhaseZone := ATeam^.Formation.Slots[I].DefenseZone;
    end
    else
      PhaseZone := ZoneForSide(ATeam^.Players[I].Pos.Zone, ATeam^.Side);

    Pt := ZoneToCenterCoords(PhaseZone, ATeam^.Side);
    if ATeam^.Players[I].AssignedPos <> posGK then
    begin
      Pt.X := Single(ClampFloat(Pt.X + BallShiftX, 0.06, 0.94));
      Pt.Y := Single(ClampFloat(Pt.Y + BallShiftY + LineShiftY, 0.06, 0.94));
      Pt.Zone := CoordsToZone(Pt.X, Pt.Y, tsHome);
    end;

    ATeam^.Players[I].TargetPos := Pt;
    if FIsQuickSim then
      ATeam^.Players[I].Pos := Pt;
  end;
end;

procedure TMatchEngine.SnapPositionsToTargets;
var
  I: Integer;
begin
  FMatch.Ball.Pos := FMatch.Ball.TargetPos;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if FMatch.Home.Players[I].CanPlay then
      FMatch.Home.Players[I].Pos := FMatch.Home.Players[I].TargetPos;
    if FMatch.Away.Players[I].CanPlay then
      FMatch.Away.Players[I].Pos := FMatch.Away.Players[I].TargetPos;
  end;
end;

procedure TMatchEngine.DrainStaminaMinute(ATeam: PMatchTeamState);
var
  I: Integer;
  TeamMult, Drain, EnduranceFactor: Double;
  P: TPlayer;
begin
  if (ATeam = nil) or (ATeam^.Tactics = nil) then
    Exit;

  TeamMult := ATeam^.Tactics.GetStaminaDrainMultiplier;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if not ATeam^.Players[I].CanPlay then
      Continue;

    P := ATeam^.Players[I].Player;
    if ATeam^.Players[I].AssignedPos = posGK then
      Drain := BASE_STAMINA_DRAIN_PER_MIN * 0.25
    else
    begin
      // Higher Stamina attribute (1..20) reduces per-minute fatigue drain
      EnduranceFactor := 1.25 - (P.Attr.Stamina * 0.025);
      Drain := BASE_STAMINA_DRAIN_PER_MIN * TeamMult * EnduranceFactor;
    end;

    ATeam^.Players[I].Stamina := Single(
      ClampFloat(ATeam^.Players[I].Stamina - Drain, 5.0, 100.0)
    );
  end;
end;

procedure TMatchEngine.ApplyActionResult(const ARes: TActionResult);
var
  AttTeam, DefTeam: PMatchTeamState;
  DefSide: TTeamSide;
  PrimaryId, SecondaryId: Integer;
  EvType: TMatchEventType;
  SPCtx: TSetPieceContext;
  FKType: TSetPieceType;
  NewCarrier, DefZone: Byte;
  AIDec: TMatchAIDecision;
begin
  AttTeam := FMatch.GetTeam(ARes.AttackSide);
  DefSide := FMatch.OtherSide(ARes.AttackSide);
  DefTeam := FMatch.GetTeam(DefSide);

  PrimaryId := GetPlayerIdFromSlot(AttTeam, ARes.ActorSlot);
  SecondaryId := GetPlayerIdFromSlot(AttTeam, ARes.TargetSlot);

  // Map outcome to event log category
  case ARes.Outcome of
    aoGoal:
      EvType := meGoal;
    aoShotSaved:
      EvType := meSave;
    aoFoul, aoPenaltyAwarded:
      if ARes.RedCardIssued then
        EvType := meRedCard
      else if ARes.YellowCardIssued then
        EvType := meYellowCard
      else
        EvType := meFoul;
  else
    EvType := meCommentary;
  end;

  if (ARes.Commentary <> '') and ((not FIsQuickSim) or ARes.IsHighlight) then
    FMatch.AddEvent(EvType, ARes.AttackSide, PrimaryId, SecondaryId,
      ARes.ToZone, ARes.Commentary, ARes.IsHighlight);

  // 1. Goal Scored -> Reset to center kick-off for conceding side
  if ARes.Outcome = aoGoal then
  begin
    ResetForKickOff(DefSide);
    Exit;
  end;

  // 2. Set Pieces Awarded
  if ARes.AwardedPenalty then
  begin
    FLastAssisterSlot := 0;
    TSetPieceResolver.ScheduleSetPiece(FMatch, spPenalty, ARes.AttackSide,
      ZONE_OPP_BOX_CENTER, 2);
    Exit;
  end;

  if ARes.AwardedCorner then
  begin
    FLastAssisterSlot := 0;
    SPCtx := TSetPieceResolver.ScheduleSetPiece(FMatch, spCorner, ARes.AttackSide,
      ARes.ToZone, 2);
    if (not FIsQuickSim) and (SPCtx.SetupCommentary <> '') then
      FMatch.AddEvent(meCommentary, ARes.AttackSide,
        GetPlayerIdFromSlot(AttTeam, SPCtx.TakerSlot), 0,
        SPCtx.AttackZone, SPCtx.SetupCommentary, False);
    Exit;
  end;

  if ARes.AwardedFreeKick then
  begin
    FLastAssisterSlot := 0;
    FKType := ResolveFreeKickSetPieceType;
    if ARes.Outcome = aoOffside then
    begin
      // Offside awards indirect free kick to defending side
      SPCtx := TSetPieceResolver.ScheduleSetPiece(FMatch, FKType, DefSide,
        MirrorZone(ARes.ToZone), 1);
    end
    else
    begin
      SPCtx := TSetPieceResolver.ScheduleSetPiece(FMatch, FKType, ARes.AttackSide,
        ARes.FromZone, 2);
    end;
    if (not FIsQuickSim) and (SPCtx.SetupCommentary <> '') then
      FMatch.AddEvent(meCommentary, SPCtx.Side,
        GetPlayerIdFromSlot(FMatch.GetTeam(SPCtx.Side), SPCtx.TakerSlot), 0,
        SPCtx.AttackZone, SPCtx.SetupCommentary, False);
    Exit;
  end;

  // 3. Emergency AI check immediately on Red Card or Severe Injury
  if ARes.RedCardIssued or (ARes.InjuryInflicted = isSevere) then
  begin
    if ARes.RedCardIssued then
    begin
      AIDec := TMatchAIEngine.EvaluateInMatch(FMatch, DefSide, True);
      if AIDec.SubMade and (AIDec.Commentary <> '') then
        FMatch.AddEvent(meSubstitution, DefSide,
          GetPlayerIdFromSlot(DefTeam, AIDec.SubInSlot),
          GetPlayerIdFromSlot(DefTeam, AIDec.SubOutSlot),
          ZONE_KICKOFF, AIDec.Commentary, True);
    end;
    if ARes.InjuryInflicted = isSevere then
    begin
      AIDec := TMatchAIEngine.EvaluateInMatch(FMatch, ARes.AttackSide, True);
      if AIDec.SubMade and (AIDec.Commentary <> '') then
        FMatch.AddEvent(meSubstitution, ARes.AttackSide,
          GetPlayerIdFromSlot(AttTeam, AIDec.SubInSlot),
          GetPlayerIdFromSlot(AttTeam, AIDec.SubOutSlot),
          ZONE_KICKOFF, AIDec.Commentary, True);
    end;
    FDensityDirty := True;
  end;

  // 4. Possession Flip vs Continuation
  if ARes.PossessionChanged then
  begin
    FLastAssisterSlot := 0;
    FDensityDirty := True;
    DefZone := MirrorZone(ARes.ToZone);

    if (ARes.Outcome in [aoShotSaved, aoShotMissed, aoShotWoodwork]) then
    begin
      NewCarrier := Byte(DefTeam^.GetGoalkeeperSlot);
      DefZone := ZONE_OWN_BOX_CENTER;
    end
    else if (ARes.DefenderSlot >= 1) and (ARes.DefenderSlot <= TOTAL_MATCHDAY_SLOTS) and
            DefTeam^.Players[ARes.DefenderSlot].CanPlay then
      NewCarrier := ARes.DefenderSlot
    else
      NewCarrier := TActionResolver.PickBestDefenderSlot(DefTeam, DefZone, False);

    PlaceBallAndCarrier(DefSide, NewCarrier, DefZone, False);
  end
  else
  begin
    case ARes.Outcome of
      aoPassComplete, aoKeyPassComplete, aoCrossComplete:
        begin
          FLastAssisterSlot := ARes.ActorSlot;
          PlaceBallAndCarrier(ARes.AttackSide, ARes.TargetSlot, ARes.ToZone, True);
        end;

      aoDribbleSuccess:
        begin
          FLastAssisterSlot := 0;
          PlaceBallAndCarrier(ARes.AttackSide, ARes.ActorSlot,
            ShiftZone(ARes.FromZone, 1, 0), False);
        end;
    else
      // Recycled clearance or rebound
      FLastAssisterSlot := 0;
      if ARes.TargetSlot > 0 then
        PlaceBallAndCarrier(ARes.AttackSide, ARes.TargetSlot, ARes.ToZone, False);
    end;
  end;
end;

procedure TMatchEngine.ProcessOpenPlayTick;
var
  AttSide: TTeamSide;
  AttTeam: PMatchTeamState;
  AttDensity, DefDensity: ^TZoneDensityMap;
  CarrierSlot, AttZone, TargetZone, ReceiverSlot: Byte;
  Action: TMatchAIAction;
  Res: TActionResult;
  PreferWings, IsDirect: Boolean;
begin
  AttSide := FMatch.Ball.PossessionSide;
  AttTeam := FMatch.GetTeam(AttSide);

  Inc(AttTeam^.Stats.PossessionTicks);
  Inc(FMatch.TotalPossessionTicks);

  RefreshZoneDensities(AttSide);
  if AttSide = tsHome then
  begin
    AttDensity := @FHomeDensity;
    DefDensity := @FAwayDensity;
  end
  else
  begin
    AttDensity := @FAwayDensity;
    DefDensity := @FHomeDensity;
  end;

  CarrierSlot := FMatch.Ball.CarrierSlot;
  if (CarrierSlot = 0) or (not AttTeam^.Players[CarrierSlot].CanPlay) then
  begin
    CarrierSlot := PickKickOffCarrier(AttTeam);
    FMatch.Ball.CarrierSlot := CarrierSlot;
  end;

  AttZone := ZoneForSide(FMatch.Ball.Pos.Zone, AttSide);
  Action := TMatchAIEngine.DecideOnBallAction(
    FMatch, AttSide, CarrierSlot, AttZone, AttDensity^, DefDensity^
  );

  PreferWings := Ord(AttTeam^.Tactics.Width) > Ord(twStandard);

  case Action of
    aiActShoot:
      Res := TActionResolver.ResolveShot(
        FMatch, AttSide, CarrierSlot, FLastAssisterSlot, AttZone,
        DefDensity^, False, False
      );

    aiActCross:
      begin
        ReceiverSlot := TActionResolver.PickBestReceiverSlot(
          AttTeam, CarrierSlot, ZONE_OPP_BOX_CENTER
        );
        Res := TActionResolver.ResolvePass(
          FMatch, AttSide, CarrierSlot, ReceiverSlot, AttZone,
          ZONE_OPP_BOX_CENTER, AttDensity^, DefDensity^, False, True
        );
        // Immediate header attempt if cross connects inside the box
        if (Res.Outcome = aoCrossComplete) and (ReceiverSlot > 0) then
        begin
          if not FIsQuickSim then
            FMatch.AddEvent(meCommentary, AttSide,
              GetPlayerIdFromSlot(AttTeam, CarrierSlot),
              GetPlayerIdFromSlot(AttTeam, ReceiverSlot),
              ZONE_OPP_BOX_CENTER, Res.Commentary, True);
          Res := TActionResolver.ResolveShot(
            FMatch, AttSide, ReceiverSlot, CarrierSlot,
            ZONE_OPP_BOX_CENTER, DefDensity^, True, False
          );
        end;
      end;

    aiActDribble:
      Res := TActionResolver.ResolveDribble(
        FMatch, AttSide, CarrierSlot, 0, AttZone, AttDensity^, DefDensity^
      );

    aiActClear:
      begin
        Res.Clear(AttSide, AttZone, ZONE_KICKOFF);
        Res.ActorSlot := CarrierSlot;
        Res.Outcome := aoClearance;
        Res.PossessionChanged := True;
        if not FIsQuickSim then
          Res.Commentary := TCommentaryBuilder.BuildClearance(
            AttTeam^.Players[CarrierSlot].Player, AttZone
          );
      end;
  else
    // aiActPass or aiActDirectPass
    IsDirect := Action = aiActDirectPass;
    TargetZone := PickBestProgressionZone(
      AttZone, AttDensity^, DefDensity^, PreferWings, IsDirect
    );
    ReceiverSlot := TActionResolver.PickBestReceiverSlot(
      AttTeam, CarrierSlot, TargetZone
    );
    Res := TActionResolver.ResolvePass(
      FMatch, AttSide, CarrierSlot, ReceiverSlot, AttZone, TargetZone,
      AttDensity^, DefDensity^, IsDirect, False
    );
  end;

  ApplyActionResult(Res);
end;

procedure TMatchEngine.EmitTacticalCueIfRelevant;
var
  CueSide: TTeamSide;
  Team: PMatchTeamState;
  I: Integer;
  TiredP: TPlayer;
  Txt: string;
begin
  if FIsQuickSim then
    Exit;

  if FTacticalCueCooldown > 0 then
  begin
    Dec(FTacticalCueCooldown);
    Exit;
  end;

  // Check for high momentum wave first
  if FMatch.Home.MomentumBonus >= 0.08 then
  begin
    Txt := TCommentaryBuilder.BuildTacticalCue(FMatch.Home.Club, tcMomentumSurge);
    FMatch.AddEvent(meCommentary, tsHome, 0, 0, ZONE_14, Txt, False);
    FTacticalCueCooldown := 12;
    Exit;
  end
  else if FMatch.Away.MomentumBonus >= 0.08 then
  begin
    Txt := TCommentaryBuilder.BuildTacticalCue(FMatch.Away.Club, tcMomentumSurge);
    FMatch.AddEvent(meCommentary, tsAway, 0, 0, ZONE_14, Txt, False);
    FTacticalCueCooldown := 12;
    Exit;
  end;

  // Fatigue diagnostic warning in second half
  if FMatch.CurrentMinute >= 62 then
  begin
    if (FMatch.Home.Club <> nil) and FMatch.Home.Club.IsUserClub then
      CueSide := tsHome
    else
      CueSide := tsAway;

    Team := FMatch.GetTeam(CueSide);
    TiredP := nil;
    for I := 1 to TOTAL_MATCHDAY_SLOTS do
      if Team^.Players[I].CanPlay and (Team^.Players[I].AssignedPos <> posGK) and
         (Team^.Players[I].Stamina < STAMINA_INJURY_RISK) then
      begin
        TiredP := Team^.Players[I].Player;
        Break;
      end;

    if TiredP <> nil then
    begin
      Txt := TCommentaryBuilder.BuildTacticalCue(Team^.Club, tcFatigueWarning, TiredP);
      FMatch.AddEvent(meCommentary, CueSide, TiredP.Id, 0, ZONE_KICKOFF, Txt, False);
      FTacticalCueCooldown := 14;
    end;
  end;
end;

procedure TMatchEngine.ProcessMinuteBoundary;
var
  AIDec: TMatchAIDecision;
begin
  Inc(FMatch.CurrentMinute);
  FMatch.TickMomentumMinute;
  DrainStaminaMinute(@FMatch.Home);
  DrainStaminaMinute(@FMatch.Away);

  // Periodic AI manager evaluation (tactics + substitutions)
  AIDec := TMatchAIEngine.EvaluateInMatch(FMatch, tsHome, False);
  if AIDec.TacticsChanged then
    FDensityDirty := True;
  if AIDec.SubMade and (AIDec.Commentary <> '') then
    FMatch.AddEvent(meSubstitution, tsHome,
      GetPlayerIdFromSlot(@FMatch.Home, AIDec.SubInSlot),
      GetPlayerIdFromSlot(@FMatch.Home, AIDec.SubOutSlot),
      ZONE_KICKOFF, AIDec.Commentary, True);

  AIDec := TMatchAIEngine.EvaluateInMatch(FMatch, tsAway, False);
  if AIDec.TacticsChanged then
    FDensityDirty := True;
  if AIDec.SubMade and (AIDec.Commentary <> '') then
    FMatch.AddEvent(meSubstitution, tsAway,
      GetPlayerIdFromSlot(@FMatch.Away, AIDec.SubInSlot),
      GetPlayerIdFromSlot(@FMatch.Away, AIDec.SubOutSlot),
      ZONE_KICKOFF, AIDec.Commentary, True);

  // Refresh live player ratings every 5 minutes (skip during quick-sim)
  if (not FIsQuickSim) and ((FMatch.CurrentMinute mod 5) = 0) then
    TMatchRatingEngine.RecalculateLiveRatings(FMatch);

  EmitTacticalCueIfRelevant;

  // Half-Time Whistle (triggered once per match)
  if (not FHalfTimeReached) and (FMatch.CurrentMinute >= 45 + FAddedTimeHalf1) then
  begin
    FHalfTimeReached := True;
    FMatch.IsHalfTime := True;
    FMatch.ActiveSetPiece := spNone;
    FMatch.CurrentMinute := 45;
    if not FIsQuickSim then
    begin
      FMatch.IsPaused := True;
      TMatchRatingEngine.RecalculateLiveRatings(FMatch);
      FMatch.AddEvent(meHalfTime, tsHome, 0, 0, ZONE_KICKOFF,
        TCommentaryBuilder.BuildHalfTime(FMatch), True);
    end;

    // AI half-time team talk & tactical reassessment
    TMatchAIEngine.EvaluateInMatch(FMatch, tsHome, True);
    TMatchAIEngine.EvaluateInMatch(FMatch, tsAway, True);
    FDensityDirty := True;
    Exit;
  end;

  // Full-Time Whistle
  if FMatch.CurrentMinute >= (90 + FAddedTimeHalf2) then
    FinalizeMatchInternal;
end;

procedure TMatchEngine.FinalizeMatchInternal;
var
  Att: Integer;
begin
  if FMatch.IsFullTime then
    Exit;

  FMatch.IsFullTime := True;
  FMatch.IsPaused := True;
  FMatch.ActiveSetPiece := spNone;

  FFinalSummary := TMatchRatingEngine.FinalizeMatchRatings(FMatch);
  TMatchRatingEngine.CommitPostMatchToPlayers(FMatch, FFinalSummary);

  if FMatch.Fixture <> nil then
  begin
    Att := CalcMatchAttendance(FMatch.Home.Club, FMatch.Away.Club);
    FMatch.Fixture.RecordResult(FMatch.Home.Stats.Goals, FMatch.Away.Stats.Goals, Att);
  end;

  if not FIsQuickSim then
    FMatch.AddEvent(meFullTime, tsHome, 0, 0, ZONE_KICKOFF,
      TCommentaryBuilder.BuildFullTime(FMatch), True);
end;

procedure TMatchEngine.StartMatch(AFixture: TFixture; AHomeClub, AAwayClub: TClub;
  AQuickSim: Boolean);
begin
  FIsQuickSim := AQuickSim;
  FFinalSummary.Clear;
  FTickInMinute := 0;
  FHalfTimeReached := False;
  FLastAssisterSlot := 0;
  FTacticalCueCooldown := 8;
  FAddedTimeHalf1 := Byte(GameRNG.RandRangeInt(1, 3));
  FAddedTimeHalf2 := Byte(GameRNG.RandRangeInt(2, 5));

  // Guarantee valid 18-man lineups for AI clubs or incomplete human lineups
  if (AHomeClub <> nil) and ((not AHomeClub.IsUserClub) or (not AHomeClub.Tactics.IsLineupValid)) then
    TMatchAIEngine.AutoSelectMatchdaySquad(AHomeClub);
  if (AAwayClub <> nil) and ((not AAwayClub.IsUserClub) or (not AAwayClub.Tactics.IsLineupValid)) then
    TMatchAIEngine.AutoSelectMatchdaySquad(AAwayClub);

  FMatch.Initialize(AFixture, AHomeClub, AAwayClub);
  FMatch.IsKickOffDone := True;
  ResetForKickOff(tsHome);

  if not FIsQuickSim then
    FMatch.AddEvent(meKickOff, tsHome, 0, 0, ZONE_KICKOFF,
      TCommentaryBuilder.BuildKickOff(AHomeClub, AAwayClub, tsHome), True);
end;

procedure TMatchEngine.ResumeSecondHalf;
begin
  if (not FMatch.IsHalfTime) or FMatch.IsFullTime then
    Exit;

  FMatch.IsHalfTime := False;
  FMatch.IsPaused := False;
  FMatch.CurrentMinute := 46;
  FTickInMinute := 0;
  ResetForKickOff(tsAway);

  if not FIsQuickSim then
    FMatch.AddEvent(meKickOff, tsAway, 0, 0, ZONE_KICKOFF,
      TCommentaryBuilder.BuildSecondHalfStart(FMatch.Home.Club, FMatch.Away.Club, tsAway),
      True);
end;

procedure TMatchEngine.InvalidateTacticsCache;
begin
  FDensityDirty := True;
end;

function TMatchEngine.StepTick: Boolean;
var
  SPRes: TActionResult;
  AttDensity, DefDensity: ^TZoneDensityMap;
begin
  if FMatch.IsFullTime or FMatch.IsPaused then
    Exit(False);

  if FMatch.IsHalfTime then
  begin
    if FIsQuickSim then
      ResumeSecondHalf
    else
      Exit(False);
  end;

  Inc(FMatch.CurrentTick);

  // 1. Active Set-Piece Resolution or Open-Play Tick
  if TSetPieceResolver.HasActiveSetPiece(FMatch) then
  begin
    RefreshZoneDensities(FMatch.SetPieceSide);
    if FMatch.SetPieceSide = tsHome then
    begin
      AttDensity := @FHomeDensity;
      DefDensity := @FAwayDensity;
    end
    else
    begin
      AttDensity := @FAwayDensity;
      DefDensity := @FHomeDensity;
    end;

    if FIsQuickSim then
    begin
      SPRes := TSetPieceResolver.ExecuteNow(FMatch, AttDensity^, DefDensity^);
      ApplyActionResult(SPRes);
    end
    else if TSetPieceResolver.TickAndResolve(FMatch, AttDensity^, DefDensity^, SPRes) then
      ApplyActionResult(SPRes);
  end
  else
  begin
    ProcessOpenPlayTick;
  end;

  // 2. Refresh off-ball 2D tactical target coordinates
  if not TSetPieceResolver.HasActiveSetPiece(FMatch) then
  begin
    UpdateTeamTargetPositions(@FMatch.Home, FMatch.Ball.PossessionSide = tsHome);
    UpdateTeamTargetPositions(@FMatch.Away, FMatch.Ball.PossessionSide = tsAway);
  end;

  // 3. Advance Match Clock on minute boundary
  Inc(FTickInMinute);
  if FTickInMinute >= FTicksPerMinute then
  begin
    FTickInMinute := 0;
    ProcessMinuteBoundary;
  end;

  Result := not FMatch.IsFullTime;
end;

function TMatchEngine.StepMinute: Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to FTicksPerMinute do
  begin
    Result := StepTick;
    if not Result then
      Break;
  end;
end;

procedure TMatchEngine.SimulateToEnd;
var
  GuardTicks: Integer;
begin
  FIsQuickSim := True;
  FMatch.IsPaused := False;
  GuardTicks := 0;

  while (not FMatch.IsFullTime) and (GuardTicks < 1000) do
  begin
    if FMatch.IsHalfTime then
      ResumeSecondHalf;
    StepTick;
    Inc(GuardTicks);
  end;

  if not FMatch.IsFullTime then
    FinalizeMatchInternal;
end;

procedure TMatchEngine.InterpolateVisuals(AAlpha: Single);
var
  A: Single;
  I: Integer;
begin
  A := Single(ClampFloat(AAlpha, 0.05, 1.0));

  FMatch.Ball.Pos.X := FMatch.Ball.Pos.X + ((FMatch.Ball.TargetPos.X - FMatch.Ball.Pos.X) * A);
  FMatch.Ball.Pos.Y := FMatch.Ball.Pos.Y + ((FMatch.Ball.TargetPos.Y - FMatch.Ball.Pos.Y) * A);

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if FMatch.Home.Players[I].CanPlay then
    begin
      FMatch.Home.Players[I].Pos.X := FMatch.Home.Players[I].Pos.X +
        ((FMatch.Home.Players[I].TargetPos.X - FMatch.Home.Players[I].Pos.X) * A);
      FMatch.Home.Players[I].Pos.Y := FMatch.Home.Players[I].Pos.Y +
        ((FMatch.Home.Players[I].TargetPos.Y - FMatch.Home.Players[I].Pos.Y) * A);
    end;

    if FMatch.Away.Players[I].CanPlay then
    begin
      FMatch.Away.Players[I].Pos.X := FMatch.Away.Players[I].Pos.X +
        ((FMatch.Away.Players[I].TargetPos.X - FMatch.Away.Players[I].Pos.X) * A);
      FMatch.Away.Players[I].Pos.Y := FMatch.Away.Players[I].Pos.Y +
        ((FMatch.Away.Players[I].TargetPos.Y - FMatch.Away.Players[I].Pos.Y) * A);
    end;
  end;
end;

class function TMatchEngine.QuickSimulateFixture(AFixture: TFixture;
  AHomeClub, AAwayClub: TClub; out ASummary: TMatchRatingSummary): Boolean;
var
  Engine: TMatchEngine;
begin
  ASummary.Clear;
  if (AFixture = nil) or (AHomeClub = nil) or (AAwayClub = nil) then
    Exit(False);

  Engine := TMatchEngine.Create(nil, 2);
  try
    Engine.StartMatch(AFixture, AHomeClub, AAwayClub, True);
    Engine.SimulateToEnd;
    ASummary := Engine.FinalSummary;
    Result := Engine.Match.IsFullTime;
  finally
    Engine.Free;
  end;
end;

end.
