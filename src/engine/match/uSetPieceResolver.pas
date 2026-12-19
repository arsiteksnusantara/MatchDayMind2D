unit uSetPieceResolver;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelMatch,
  uPitchZone18, uCommentaryBuilder, uActionResolver;

type
  { Selected tactical delivery routine for corners and free kicks }
  TSetPieceRoutine = (
    sprNone,
    sprPenaltySpot,
    sprCornerInswinger,
    sprCornerShort,
    sprFreeKickDirect,
    sprFreeKickCross,
    sprFreeKickShort
  );

  { Lightweight snapshot describing the staged set-piece context (stack-allocated) }
  TSetPieceContext = record
    SetPieceType: TSetPieceType;
    Side: TTeamSide;
    Routine: TSetPieceRoutine;
    AttackZone: Byte;
    TakerSlot: Byte;
    TargetSlot: Byte;
    SetupCommentary: string;

    procedure Clear; inline;
  end;

  { High-efficiency Set-Piece Staging & Resolution Engine.
    Manages pre-execution 2D player positioning, pause-tick countdowns,
    routine selection, and delegates atomic shot/pass outcomes to TActionResolver. }
  TSetPieceResolver = class
  private
    class function RandUnit: Double; inline;
    class function GetPenaltySpotCoords(ASide: TTeamSide): TPitchPoint; inline;
    class function GetCornerFlagCoords(ASide: TTeamSide; ALeftFlag: Boolean): TPitchPoint; inline;
    class function PickBestAerialTarget(ATeam: PMatchTeamState;
      AExcludeSlot: Byte): Byte;
    class function PickBestAerialDefender(ADefTeam: PMatchTeamState): Byte;
    class function ChooseCornerRoutine(ATeam: PMatchTeamState): TSetPieceRoutine; inline;
    class function ChooseFreeKickRoutine(ATeam: PMatchTeamState;
      AAttZone: Byte): TSetPieceRoutine; inline;

    class procedure StagePenaltyPositions(AMatch: TMatchState;
      AAttSide: TTeamSide; ATakerSlot: Byte);
    class procedure StageCornerPositions(AMatch: TMatchState;
      AAttSide: TTeamSide; ATakerSlot: Byte; ALeftFlag: Boolean);
    class procedure StageFreeKickPositions(AMatch: TMatchState;
      AAttSide: TTeamSide; ATakerSlot, AAttZone: Byte);

    class function ExecuteCorner(AMatch: TMatchState; AAttSide: TTeamSide;
      ATakerSlot: Byte; const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;
    class function ExecuteFreeKick(AMatch: TMatchState; AAttSide: TTeamSide;
      ATakerSlot, AAttZone: Byte;
      const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;
  public
    class function HasActiveSetPiece(AMatch: TMatchState): Boolean; inline;

    { Schedules a set piece on TMatchState, moves ball & players into staging
      positions, and returns setup context (including optional setup commentary). }
    class function ScheduleSetPiece(AMatch: TMatchState;
      AType: TSetPieceType; ASide: TTeamSide; AAttZone: Byte;
      APauseTicks: Byte = 2): TSetPieceContext;

    { Advances the set-piece pause countdown by 1 tick.
      Returns True and populates AOutResult once the set piece is executed. }
    class function TickAndResolve(AMatch: TMatchState;
      const AAttDensity, ADefDensity: TZoneDensityMap;
      out AOutResult: TActionResult): Boolean;

    { Forces immediate execution of the active set piece (used by quick-sim) }
    class function ExecuteNow(AMatch: TMatchState;
      const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;
  end;

implementation

{ TSetPieceContext }

procedure TSetPieceContext.Clear;
begin
  SetPieceType := spNone;
  Side := tsHome;
  Routine := sprNone;
  AttackZone := ZONE_OPP_BOX_CENTER;
  TakerSlot := 0;
  TargetSlot := 0;
  SetupCommentary := '';
end;

{ TSetPieceResolver }

class function TSetPieceResolver.RandUnit: Double;
begin
  Result := GameRNG.RandRangeInt(0, 10000) * 0.0001;
end;

class function TSetPieceResolver.GetPenaltySpotCoords(ASide: TTeamSide): TPitchPoint;
begin
  Result.X := 0.50;
  if ASide = tsHome then
  begin
    Result.Y := 0.11;
    Result.Zone := ZONE_OPP_BOX_CENTER;
  end
  else
  begin
    Result.Y := 0.89;
    Result.Zone := ZONE_OWN_BOX_CENTER;
  end;
end;

class function TSetPieceResolver.GetCornerFlagCoords(ASide: TTeamSide;
  ALeftFlag: Boolean): TPitchPoint;
begin
  if ASide = tsHome then
  begin
    Result.Y := 0.02;
    if ALeftFlag then
    begin
      Result.X := 0.03;
      Result.Zone := ZONE_OPP_BOX_LEFT;
    end
    else
    begin
      Result.X := 0.97;
      Result.Zone := ZONE_OPP_BOX_RIGHT;
    end;
  end
  else
  begin
    Result.Y := 0.98;
    if ALeftFlag then
    begin
      Result.X := 0.97;
      Result.Zone := ZONE_OWN_BOX_RIGHT;
    end
    else
    begin
      Result.X := 0.03;
      Result.Zone := ZONE_OWN_BOX_LEFT;
    end;
  end;
end;

class function TSetPieceResolver.PickBestAerialTarget(ATeam: PMatchTeamState;
  AExcludeSlot: Byte): Byte;
var
  I: Integer;
  Score, BestScore: Double;
  P: TPlayer;
begin
  Result := 0;
  BestScore := -1.0;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if (I = AExcludeSlot) or (not ATeam^.Players[I].CanPlay) or
       (ATeam^.Players[I].AssignedPos = posGK) then
      Continue;

    P := ATeam^.Players[I].Player;
    Score := (P.Attr.Strength * 0.40) +
             (P.Attr.Positioning * 0.32) +
             (P.Attr.Finishing * 0.28) +
             (RandUnit * 2.5);

    if Score > BestScore then
    begin
      BestScore := Score;
      Result := Byte(I);
    end;
  end;
end;

class function TSetPieceResolver.PickBestAerialDefender(
  ADefTeam: PMatchTeamState): Byte;
var
  I: Integer;
  Score, BestScore: Double;
  P: TPlayer;
begin
  Result := 0;
  BestScore := -1.0;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if (not ADefTeam^.Players[I].CanPlay) or
       (ADefTeam^.Players[I].AssignedPos = posGK) then
      Continue;

    P := ADefTeam^.Players[I].Player;
    Score := (P.Attr.Strength * 0.42) +
             (P.Attr.Positioning * 0.38) +
             (P.Attr.Tackling * 0.20) +
             (RandUnit * 2.0);

    if Score > BestScore then
    begin
      BestScore := Score;
      Result := Byte(I);
    end;
  end;

  if Result = 0 then
    Result := Byte(ADefTeam^.GetGoalkeeperSlot);
end;

class function TSetPieceResolver.ChooseCornerRoutine(
  ATeam: PMatchTeamState): TSetPieceRoutine;
begin
  if (ATeam <> nil) and (ATeam^.Tactics <> nil) and
     (ATeam^.Tactics.PassingStyle = tpsShort) and (RandUnit < 0.35) then
    Result := sprCornerShort
  else if RandUnit < 0.16 then
    Result := sprCornerShort
  else
    Result := sprCornerInswinger;
end;

class function TSetPieceResolver.ChooseFreeKickRoutine(ATeam: PMatchTeamState;
  AAttZone: Byte): TSetPieceRoutine;
var
  Row: Byte;
begin
  Row := ZoneRow(AAttZone);

  if AAttZone = ZONE_14 then
  begin
    if RandUnit < 0.72 then
      Exit(sprFreeKickDirect)
    else
      Exit(sprFreeKickCross);
  end;

  if Row >= 4 then
  begin
    if (not IsWingZone(AAttZone)) and (RandUnit < 0.55) then
      Result := sprFreeKickDirect
    else
      Result := sprFreeKickCross;
  end
  else if Row = 3 then
  begin
    if (ATeam <> nil) and (ATeam^.Tactics <> nil) and
       (Ord(ATeam^.Tactics.PassingStyle) = 2) then
      Result := sprFreeKickCross
    else if RandUnit < 0.40 then
      Result := sprFreeKickCross
    else
      Result := sprFreeKickShort;
  end
  else
    Result := sprFreeKickShort;
end;

class procedure TSetPieceResolver.StagePenaltyPositions(AMatch: TMatchState;
  AAttSide: TTeamSide; ATakerSlot: Byte);
var
  AttTeam, DefTeam: PMatchTeamState;
  Spot: TPitchPoint;
  I, GKSlot: Integer;
  EdgeY, SpreadX: Single;
begin
  AttTeam := AMatch.GetTeam(AAttSide);
  DefTeam := AMatch.GetOpponent(AAttSide);
  Spot := GetPenaltySpotCoords(AAttSide);

  AMatch.Ball.Pos := Spot;
  AMatch.Ball.TargetPos := Spot;
  AMatch.Ball.PossessionSide := AAttSide;
  AMatch.Ball.CarrierSlot := ATakerSlot;
  AMatch.Ball.InFlight := False;

  if AAttSide = tsHome then
    EdgeY := 0.21
  else
    EdgeY := 0.79;

  GKSlot := DefTeam^.GetGoalkeeperSlot;

  // Position attacking side: taker at spot, others outside the box arc
  SpreadX := 0.28;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if not AttTeam^.Players[I].CanPlay then
      Continue;

    if I = ATakerSlot then
    begin
      AttTeam^.Players[I].TargetPos := Spot;
    end
    else if AttTeam^.Players[I].AssignedPos = posGK then
    begin
      AttTeam^.Players[I].TargetPos := ZoneToCenterCoords(ZONE_OWN_BOX_CENTER, AAttSide);
    end
    else
    begin
      AttTeam^.Players[I].TargetPos.X := Single(ClampFloat(SpreadX, 0.20, 0.80));
      AttTeam^.Players[I].TargetPos.Y := EdgeY;
      AttTeam^.Players[I].TargetPos.Zone := ZoneForSide(ZONE_14, AAttSide);
      SpreadX := SpreadX + 0.06;
    end;
  end;

  // Position defending side: GK on goal line, outfielders outside box arc
  SpreadX := 0.25;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if not DefTeam^.Players[I].CanPlay then
      Continue;

    if I = GKSlot then
    begin
      DefTeam^.Players[I].TargetPos.X := 0.50;
      if AAttSide = tsHome then
        DefTeam^.Players[I].TargetPos.Y := 0.03
      else
        DefTeam^.Players[I].TargetPos.Y := 0.97;
      DefTeam^.Players[I].TargetPos.Zone := Spot.Zone;
    end
    else
    begin
      DefTeam^.Players[I].TargetPos.X := Single(ClampFloat(SpreadX, 0.18, 0.82));
      if AAttSide = tsHome then
        DefTeam^.Players[I].TargetPos.Y := 0.19
      else
        DefTeam^.Players[I].TargetPos.Y := 0.81;
      DefTeam^.Players[I].TargetPos.Zone := ZoneForSide(ZONE_14, AAttSide);
      SpreadX := SpreadX + 0.06;
    end;
  end;
end;

class procedure TSetPieceResolver.StageCornerPositions(AMatch: TMatchState;
  AAttSide: TTeamSide; ATakerSlot: Byte; ALeftFlag: Boolean);
var
  AttTeam, DefTeam: PMatchTeamState;
  FlagPt: TPitchPoint;
  I, BoxCount: Integer;
begin
  AttTeam := AMatch.GetTeam(AAttSide);
  DefTeam := AMatch.GetOpponent(AAttSide);
  FlagPt := GetCornerFlagCoords(AAttSide, ALeftFlag);

  AMatch.Ball.Pos := FlagPt;
  AMatch.Ball.TargetPos := FlagPt;
  AMatch.Ball.PossessionSide := AAttSide;
  AMatch.Ball.CarrierSlot := ATakerSlot;
  AMatch.Ball.InFlight := False;

  // Attacking players: taker at flag, 5 in box, remaining on edge/cover
  BoxCount := 0;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if not AttTeam^.Players[I].CanPlay then
      Continue;

    if I = ATakerSlot then
      AttTeam^.Players[I].TargetPos := FlagPt
    else if AttTeam^.Players[I].AssignedPos = posGK then
      AttTeam^.Players[I].TargetPos := ZoneToCenterCoords(ZONE_OWN_BOX_CENTER, AAttSide)
    else if BoxCount < 5 then
    begin
      AttTeam^.Players[I].TargetPos := ZoneToRandomPoint(ZONE_OPP_BOX_CENTER, AAttSide, 0.03);
      Inc(BoxCount);
    end
    else if BoxCount < 7 then
    begin
      AttTeam^.Players[I].TargetPos := ZoneToRandomPoint(ZONE_14, AAttSide, 0.04);
      Inc(BoxCount);
    end
    else
      AttTeam^.Players[I].TargetPos := ZoneToRandomPoint(ZONE_KICKOFF, AAttSide, 0.05);
  end;

  // Defending players: pack own penalty area, leave 1 outlet forward
  BoxCount := 0;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if not DefTeam^.Players[I].CanPlay then
      Continue;

    if DefTeam^.Players[I].AssignedPos = posGK then
      DefTeam^.Players[I].TargetPos := ZoneToCenterCoords(ZONE_OWN_BOX_CENTER, DefTeam^.Side)
    else if BoxCount < 7 then
    begin
      DefTeam^.Players[I].TargetPos := ZoneToRandomPoint(ZONE_OWN_BOX_CENTER, DefTeam^.Side, 0.02);
      Inc(BoxCount);
    end
    else
      DefTeam^.Players[I].TargetPos := ZoneToRandomPoint(ZONE_KICKOFF, DefTeam^.Side, 0.05);
  end;
end;

class procedure TSetPieceResolver.StageFreeKickPositions(AMatch: TMatchState;
  AAttSide: TTeamSide; ATakerSlot, AAttZone: Byte);
var
  AttTeam, DefTeam: PMatchTeamState;
  Spot: TPitchPoint;
  I, WallCount: Integer;
  IsDangerous: Boolean;
begin
  AttTeam := AMatch.GetTeam(AAttSide);
  DefTeam := AMatch.GetOpponent(AAttSide);
  Spot := ZoneToCenterCoords(AAttZone, AAttSide);

  AMatch.Ball.Pos := Spot;
  AMatch.Ball.TargetPos := Spot;
  AMatch.Ball.PossessionSide := AAttSide;
  AMatch.Ball.CarrierSlot := ATakerSlot;
  AMatch.Ball.InFlight := False;

  if (ATakerSlot >= 1) and (ATakerSlot <= TOTAL_MATCHDAY_SLOTS) then
    AttTeam^.Players[ATakerSlot].TargetPos := Spot;

  IsDangerous := ZoneRow(AAttZone) >= 4;
  if not IsDangerous then
    Exit;

  // Push attackers into box and form a defensive wall near the ball
  WallCount := 0;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if AttTeam^.Players[I].CanPlay and (I <> ATakerSlot) and
       (AttTeam^.Players[I].AssignedPos <> posGK) and (WallCount < 4) then
    begin
      AttTeam^.Players[I].TargetPos := ZoneToRandomPoint(ZONE_OPP_BOX_CENTER, AAttSide, 0.03);
      Inc(WallCount);
    end;
  end;

  WallCount := 0;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if DefTeam^.Players[I].CanPlay and (DefTeam^.Players[I].AssignedPos <> posGK) then
    begin
      if WallCount < 3 then
      begin
        DefTeam^.Players[I].TargetPos.X := Single(ClampFloat(Spot.X - 0.03 + (WallCount * 0.03), 0.10, 0.90));
        if AAttSide = tsHome then
          DefTeam^.Players[I].TargetPos.Y := Single(ClampFloat(Spot.Y - 0.06, 0.06, 0.94))
        else
          DefTeam^.Players[I].TargetPos.Y := Single(ClampFloat(Spot.Y + 0.06, 0.06, 0.94));
        DefTeam^.Players[I].TargetPos.Zone := Spot.Zone;
        Inc(WallCount);
      end
      else
        DefTeam^.Players[I].TargetPos := ZoneToRandomPoint(ZONE_OWN_BOX_CENTER, DefTeam^.Side, 0.03);
    end;
  end;
end;

class function TSetPieceResolver.ExecuteCorner(AMatch: TMatchState;
  AAttSide: TTeamSide; ATakerSlot: Byte;
  const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;
var
  AttTeam, DefTeam: PMatchTeamState;
  Routine: TSetPieceRoutine;
  ShortTarget, AerialTarget, AerialDef: Byte;
  TakerP, TargetP, DefP: TPlayer;
  DeliverySkill, DefSkill, WinHeaderProb, ZoneCtrl: Double;
begin
  AttTeam := AMatch.GetTeam(AAttSide);
  DefTeam := AMatch.GetOpponent(AAttSide);
  Inc(AttTeam^.Stats.Corners);

  if ATakerSlot = 0 then
    ATakerSlot := TActionResolver.PickBestSetPieceTaker(AttTeam, False);

  Routine := ChooseCornerRoutine(AttTeam);

  // Short corner routine: low-risk pass to edge of box to reshape defense
  if Routine = sprCornerShort then
  begin
    ShortTarget := TActionResolver.PickBestReceiverSlot(AttTeam, ATakerSlot, ZONE_14);
    Result := TActionResolver.ResolvePass(
      AMatch, AAttSide, ATakerSlot, ShortTarget,
      ZONE_OPP_BOX_RIGHT, ZONE_14, AAttDensity, ADefDensity, False, False
    );
    Exit;
  end;

  // Standard in-swinging delivery into the penalty box
  Result.Clear(AAttSide, ZONE_OPP_BOX_RIGHT, ZONE_OPP_BOX_CENTER);
  AerialTarget := PickBestAerialTarget(AttTeam, ATakerSlot);
  AerialDef := PickBestAerialDefender(DefTeam);

  Result.ActorSlot := ATakerSlot;
  Result.TargetSlot := AerialTarget;
  Result.DefenderSlot := AerialDef;

  if (ATakerSlot = 0) or (AerialTarget = 0) then
  begin
    Result.Outcome := aoClearance;
    Result.PossessionChanged := True;
    Result.Commentary := TCommentaryBuilder.BuildClearance(nil, ZONE_OPP_BOX_CENTER);
    Exit;
  end;

  TakerP := AttTeam^.Players[ATakerSlot].Player;
  TargetP := AttTeam^.Players[AerialTarget].Player;
  DefP := DefTeam^.Players[AerialDef].Player;

  DeliverySkill := (TakerP.Attr.Passing * 0.50) +
                   (TargetP.Attr.Strength * 0.28) +
                   (TargetP.Attr.Positioning * 0.22);

  if DefP <> nil then
    DefSkill := (DefP.Attr.Strength * 0.45) +
                (DefP.Attr.Positioning * 0.35) +
                (DefP.Attr.Tackling * 0.20)
  else
    DefSkill := 10.0;

  ZoneCtrl := CalcZoneControlFactor(AAttDensity, ADefDensity, ZONE_OPP_BOX_CENTER);
  WinHeaderProb := ClampFloat(
    0.34 + ((DeliverySkill - DefSkill) * 0.024) + ((ZoneCtrl - 1.0) * 0.10),
    0.14, 0.62
  );

  if RandUnit < WinHeaderProb then
  begin
    Inc(AttTeam^.Players[ATakerSlot].KeyPasses);
    Result := TActionResolver.ResolveShot(
      AMatch, AAttSide, AerialTarget, ATakerSlot,
      ZONE_OPP_BOX_CENTER, ADefDensity, True, False
    );
  end
  else
  begin
    Result.Outcome := aoClearance;
    // 22% chance attacking side recycles the cleared second ball at Zone 14
    if RandUnit < 0.22 then
    begin
      Result.PossessionChanged := False;
      Result.ToZone := ZONE_14;
      Result.TargetSlot := TActionResolver.PickBestReceiverSlot(AttTeam, ATakerSlot, ZONE_14);
    end
    else
      Result.PossessionChanged := True;

    Result.Commentary := TCommentaryBuilder.BuildClearance(DefP, ZONE_OPP_BOX_CENTER);
  end;
end;

class function TSetPieceResolver.ExecuteFreeKick(AMatch: TMatchState;
  AAttSide: TTeamSide; ATakerSlot, AAttZone: Byte;
  const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;
var
  AttTeam: PMatchTeamState;
  Routine: TSetPieceRoutine;
  TargetZone, TargetSlot: Byte;
begin
  AttTeam := AMatch.GetTeam(AAttSide);
  Inc(AttTeam^.Stats.FreeKicks);

  if ATakerSlot = 0 then
    ATakerSlot := TActionResolver.PickBestSetPieceTaker(AttTeam, False);

  Routine := ChooseFreeKickRoutine(AttTeam, AAttZone);

  case Routine of
    sprFreeKickDirect:
      Result := TActionResolver.ResolveShot(
        AMatch, AAttSide, ATakerSlot, 0, AAttZone, ADefDensity, False, True
      );

    sprFreeKickCross:
      begin
        TargetSlot := PickBestAerialTarget(AttTeam, ATakerSlot);
        Result := TActionResolver.ResolvePass(
          AMatch, AAttSide, ATakerSlot, TargetSlot,
          AAttZone, ZONE_OPP_BOX_CENTER, AAttDensity, ADefDensity, True, True
        );
        // If lofted free-kick finds the target in the box, immediately follow with a header
        if (Result.Outcome = aoCrossComplete) and (TargetSlot > 0) then
          Result := TActionResolver.ResolveShot(
            AMatch, AAttSide, TargetSlot, ATakerSlot,
            ZONE_OPP_BOX_CENTER, ADefDensity, True, False
          );
      end;
  else
    // Short tactical restart to keep possession moving
    TargetZone := ShiftZone(AAttZone, 1, 0);
    TargetSlot := TActionResolver.PickBestReceiverSlot(AttTeam, ATakerSlot, TargetZone);
    Result := TActionResolver.ResolvePass(
      AMatch, AAttSide, ATakerSlot, TargetSlot,
      AAttZone, TargetZone, AAttDensity, ADefDensity, False, False
    );
  end;
end;

class function TSetPieceResolver.HasActiveSetPiece(AMatch: TMatchState): Boolean;
begin
  Result := (AMatch <> nil) and (AMatch.ActiveSetPiece <> spNone);
end;

class function TSetPieceResolver.ScheduleSetPiece(AMatch: TMatchState;
  AType: TSetPieceType; ASide: TTeamSide; AAttZone: Byte;
  APauseTicks: Byte): TSetPieceContext;
var
  AttTeam: PMatchTeamState;
  TakerSlot: Byte;
  TakerP: TPlayer;
  LeftFlag: Boolean;
begin
  Result.Clear;
  if (AMatch = nil) or (AType = spNone) then
    Exit;

  AttTeam := AMatch.GetTeam(ASide);
  TakerSlot := TActionResolver.PickBestSetPieceTaker(AttTeam, AType = spPenalty);
  if (TakerSlot >= 1) and (TakerSlot <= TOTAL_MATCHDAY_SLOTS) then
    TakerP := AttTeam^.Players[TakerSlot].Player
  else
    TakerP := nil;

  AMatch.ActiveSetPiece := AType;
  AMatch.SetPieceSide := ASide;
  AMatch.SetPiecePauseTicks := APauseTicks;

  Result.SetPieceType := AType;
  Result.Side := ASide;
  Result.AttackZone := AAttZone;
  Result.TakerSlot := TakerSlot;

  case AType of
    spPenalty:
      begin
        Result.Routine := sprPenaltySpot;
        Result.AttackZone := ZONE_OPP_BOX_CENTER;
        StagePenaltyPositions(AMatch, ASide, TakerSlot);
      end;

    spCorner:
      begin
        LeftFlag := (ZoneCol(AAttZone) = 0) or ((ZoneCol(AAttZone) = 1) and (RandUnit < 0.5));
        Result.Routine := ChooseCornerRoutine(AttTeam);
        StageCornerPositions(AMatch, ASide, TakerSlot, LeftFlag);
        Result.SetupCommentary := TCommentaryBuilder.BuildCorner(AttTeam^.Club, TakerP);
      end;
  else
    // Handles all free-kick variants (direct / indirect)
    Result.Routine := ChooseFreeKickRoutine(AttTeam, AAttZone);
    StageFreeKickPositions(AMatch, ASide, TakerSlot, AAttZone);
    Result.SetupCommentary := TCommentaryBuilder.BuildFreeKick(
      AttTeam^.Club, TakerP, AAttZone, IsShootingZone(AAttZone)
    );
  end;
end;

class function TSetPieceResolver.TickAndResolve(AMatch: TMatchState;
  const AAttDensity, ADefDensity: TZoneDensityMap;
  out AOutResult: TActionResult): Boolean;
begin
  Result := False;
  if not HasActiveSetPiece(AMatch) then
    Exit;

  if AMatch.SetPiecePauseTicks > 0 then
  begin
    Dec(AMatch.SetPiecePauseTicks);
    if AMatch.SetPiecePauseTicks > 0 then
      Exit(False);
  end;

  AOutResult := ExecuteNow(AMatch, AAttDensity, ADefDensity);
  Result := True;
end;

class function TSetPieceResolver.ExecuteNow(AMatch: TMatchState;
  const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;
var
  SPType: TSetPieceType;
  Side: TTeamSide;
  AttZone, TakerSlot: Byte;
begin
  Result.Clear(tsHome, ZONE_KICKOFF, ZONE_KICKOFF);
  if not HasActiveSetPiece(AMatch) then
    Exit;

  SPType := AMatch.ActiveSetPiece;
  Side := AMatch.SetPieceSide;
  TakerSlot := AMatch.Ball.CarrierSlot;
  AttZone := ZoneForSide(AMatch.Ball.Pos.Zone, Side);

  // Clear active set-piece flag before resolution so chained corners/penalties can re-arm
  AMatch.ActiveSetPiece := spNone;
  AMatch.SetPiecePauseTicks := 0;

  case SPType of
    spPenalty:
      Result := TActionResolver.ResolvePenalty(AMatch, Side, TakerSlot);

    spCorner:
      Result := ExecuteCorner(AMatch, Side, TakerSlot, AAttDensity, ADefDensity);
  else
    // Handles all free-kick variants (direct / indirect)
    Result := ExecuteFreeKick(AMatch, Side, TakerSlot, AttZone, AAttDensity, ADefDensity);
  end;
end;

end.
