unit uActionResolver;

{$mode objfpc}{$H+}
 {$modeswitch advancedrecords}
interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG, uConfigManager,
  uModelPlayer, uModelClub, uModelTactics, uModelMatch,
  uPitchZone18, uCommentaryBuilder;

type
  { Outcome classification for every atomic on-pitch action }
  TActionOutcome = (
    aoPassComplete,
    aoKeyPassComplete,
    aoCrossComplete,
    aoPassIntercepted,
    aoOffside,
    aoDribbleSuccess,
    aoTackledClean,
    aoFoul,
    aoPenaltyAwarded,
    aoGoal,
    aoShotSaved,
    aoShotBlocked,
    aoShotMissed,
    aoShotWoodwork,
    aoClearance
  );

  { Stack-allocated resolution payload returned to uMatchEngine (zero heap alloc) }
  TActionResult = record
    Outcome: TActionOutcome;
    AttackSide: TTeamSide;
    ActorSlot: Byte;
    TargetSlot: Byte;
    DefenderSlot: Byte;
    FromZone: Byte;
    ToZone: Byte;
    PossessionChanged: Boolean;
    IsBigChance: Boolean;
    IsHighlight: Boolean;
    IsHeader: Boolean;
    IsPenalty: Boolean;
    AwardedCorner: Boolean;
    AwardedFreeKick: Boolean;
    AwardedPenalty: Boolean;
    YellowCardIssued: Boolean;
    RedCardIssued: Boolean;
    InjuryInflicted: TInjurySeverity;
    InjuredSlot: Byte;
    Commentary: string;

    procedure Clear(AAttSide: TTeamSide; AFromZone, AToZone: Byte); inline;
  end;

  { Stateless, high-efficiency probabilistic Action Resolver for the 18-zone Match Engine.
    Evaluates stamina, morale, familiarity, momentum, zone density, and attribute matchups. }
  TActionResolver = class
  private
    class function RandUnit: Double; inline;
    class function GetMinorInjurySeverity: TInjurySeverity; inline;
    class function GetStaminaFactor(AStamina: Single): Double; inline;
    class function GetMoraleFactor(AMorale: Byte): Double; inline;
    class function GetTeamModifier(ATeam: PMatchTeamState): Double; inline;
    class function CalcEffectiveAttr(const APS: TMatchPlayerState;
      ARawAvg: Double; ATeamMod: Double): Double; inline;
    class procedure AdjustRating(var APS: TMatchPlayerState; ADelta: Single); inline;
    class procedure RecordGoalStats(AMatch: TMatchState; AAttSide: TTeamSide;
      AScorerSlot, AAssisterSlot: Byte; AZone: Byte;
      AIsPenalty, AIsHeader: Boolean; var ARes: TActionResult);
  public
    // O(N) Zero-Allocation Candidate Pickers
    class function PickBestReceiverSlot(ATeam: PMatchTeamState;
      ACarrierSlot, ATargetZone: Byte): Byte;
    class function PickBestDefenderSlot(ADefTeam: PMatchTeamState;
      ADefZone: Byte; AExcludeGK: Boolean = True): Byte;
    class function PickBestSetPieceTaker(ATeam: PMatchTeamState;
      AIsPenalty: Boolean): Byte;

    // Atomic Action Resolution
    class function ResolvePass(AMatch: TMatchState; AAttSide: TTeamSide;
      ACarrierSlot, AReceiverSlot, AFromZone, AToZone: Byte;
      const AAttDensity, ADefDensity: TZoneDensityMap;
      AIsDirect: Boolean = False; AIsCross: Boolean = False): TActionResult;

    class function ResolveDribble(AMatch: TMatchState; AAttSide: TTeamSide;
      ACarrierSlot, ADefenderSlot, AZone: Byte;
      const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;

    class function ResolveShot(AMatch: TMatchState; AAttSide: TTeamSide;
      AShooterSlot, AAssisterSlot, AZone: Byte;
      const ADefDensity: TZoneDensityMap;
      AIsHeader: Boolean = False; AIsFreeKick: Boolean = False): TActionResult;

    class procedure ResolveFoulAndDiscipline(AMatch: TMatchState;
      ADefSide: TTeamSide; AOffenderSlot, AVictimSlot, AAttZone: Byte;
      var ARes: TActionResult);

    // Set-Piece Resolution
    class function ResolvePenalty(AMatch: TMatchState; AAttSide: TTeamSide;
      ATakerSlot: Byte): TActionResult;

    class function ResolveCorner(AMatch: TMatchState; AAttSide: TTeamSide;
      ATakerSlot: Byte; const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;

    class function ResolveFreeKick(AMatch: TMatchState; AAttSide: TTeamSide;
      ATakerSlot, AZone: Byte; const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;
  end;

implementation

{ TActionResult }

procedure TActionResult.Clear(AAttSide: TTeamSide; AFromZone, AToZone: Byte);
begin
  Outcome := aoPassComplete;
  AttackSide := AAttSide;
  ActorSlot := 0;
  TargetSlot := 0;
  DefenderSlot := 0;
  FromZone := AFromZone;
  ToZone := AToZone;
  PossessionChanged := False;
  IsBigChance := False;
  IsHighlight := False;
  IsHeader := False;
  IsPenalty := False;
  AwardedCorner := False;
  AwardedFreeKick := False;
  AwardedPenalty := False;
  YellowCardIssued := False;
  RedCardIssued := False;
  InjuryInflicted := isNone;
  InjuredSlot := 0;
  Commentary := '';
end;

{ TActionResolver }

class function TActionResolver.RandUnit: Double;
begin
  Result := GameRNG.RandRangeInt(0, 10000) * 0.0001;
end;

class function TActionResolver.GetMinorInjurySeverity: TInjurySeverity;
begin
  if Ord(isSevere) > Ord(isNone) + 1 then
    Result := Succ(isNone)
  else
    Result := isSevere;
end;

class function TActionResolver.GetStaminaFactor(AStamina: Single): Double;
begin
  if AStamina >= STAMINA_DROP_THRESHOLD then
    Result := 1.0
  else if AStamina <= 0.0 then
    Result := 0.62
  else
    Result := 0.62 + ((AStamina / STAMINA_DROP_THRESHOLD) * 0.38);
end;

class function TActionResolver.GetMoraleFactor(AMorale: Byte): Double;
begin
  // Scales linearly from 0.92 (Morale 0) to 1.08 (Morale 100)
  Result := 0.92 + (AMorale * 0.0016);
end;

class function TActionResolver.GetTeamModifier(ATeam: PMatchTeamState): Double;
begin
  if (ATeam = nil) or (ATeam^.Tactics = nil) then
    Exit(1.0);
  Result := 1.0 + ATeam^.Tactics.GetFamiliarityBonus + ATeam^.MomentumBonus;
  Result := ClampFloat(Result, 0.78, 1.32);
end;

class function TActionResolver.CalcEffectiveAttr(const APS: TMatchPlayerState;
  ARawAvg: Double; ATeamMod: Double): Double;
begin
  // Normalized around 1..20 skill scale modulated by live stamina, morale, and team wave
  Result := ARawAvg * GetStaminaFactor(APS.Stamina) * GetMoraleFactor(APS.Morale) * ATeamMod;
end;

class procedure TActionResolver.AdjustRating(var APS: TMatchPlayerState; ADelta: Single);
begin
  APS.Rating := Single(ClampFloat(APS.Rating + ADelta, 1.0, 10.0));
end;

class procedure TActionResolver.RecordGoalStats(AMatch: TMatchState;
  AAttSide: TTeamSide; AScorerSlot, AAssisterSlot: Byte; AZone: Byte;
  AIsPenalty, AIsHeader: Boolean; var ARes: TActionResult);
var
  AttTeam, DefTeam: PMatchTeamState;
  GKSlot: Integer;
  ScorerP, AssisterP: TPlayer;
begin
  AttTeam := AMatch.GetTeam(AAttSide);
  DefTeam := AMatch.GetOpponent(AAttSide);

  Inc(AttTeam^.Stats.Goals);
  Inc(AttTeam^.Players[AScorerSlot].Goals);
  AdjustRating(AttTeam^.Players[AScorerSlot], 1.15);

  ScorerP := AttTeam^.Players[AScorerSlot].Player;
  AssisterP := nil;

  if (not AIsPenalty) and (AAssisterSlot >= 1) and (AAssisterSlot <= TOTAL_MATCHDAY_SLOTS) and
     (AAssisterSlot <> AScorerSlot) and (AttTeam^.Players[AAssisterSlot].Player <> nil) then
  begin
    Inc(AttTeam^.Players[AAssisterSlot].Assists);
    AdjustRating(AttTeam^.Players[AAssisterSlot], 0.65);
    AssisterP := AttTeam^.Players[AAssisterSlot].Player;
  end;

  // Mild rating dip for conceding goalkeeper
  GKSlot := DefTeam^.GetGoalkeeperSlot;
  if (GKSlot >= 1) and (GKSlot <= TOTAL_MATCHDAY_SLOTS) then
    AdjustRating(DefTeam^.Players[GKSlot], -0.25);

  // Trigger positive momentum wave for scoring side
  AMatch.TriggerMomentum(AAttSide, 0.08, 10);

  ARes.Outcome := aoGoal;
  ARes.PossessionChanged := True;
  ARes.IsHighlight := True;
  ARes.IsPenalty := AIsPenalty;
  ARes.IsHeader := AIsHeader;
  ARes.Commentary := TCommentaryBuilder.BuildGoal(
    ScorerP, AssisterP, AttTeam^.Club, AZone,
    AMatch.Home.Stats.Goals, AMatch.Away.Stats.Goals,
    AIsPenalty, AIsHeader
  );
end;

class function TActionResolver.PickBestReceiverSlot(ATeam: PMatchTeamState;
  ACarrierSlot, ATargetZone: Byte): Byte;
var
  I: Integer;
  PZone: Byte;
  Dist, Score, BestScore: Double;
begin
  Result := 0;
  BestScore := -1e9;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if (I = ACarrierSlot) or (not ATeam^.Players[I].CanPlay) then
      Continue;

    // Avoid passing into attacking zones to the GK unless no other option exists
    if (ATeam^.Players[I].AssignedPos = posGK) and (ZoneRow(ATargetZone) >= 2) then
      Continue;

    PZone := ZoneForSide(ATeam^.Players[I].Pos.Zone, ATeam^.Side);
    Dist := GetZoneDistance(PZone, ATargetZone);
    Score := (1.5 - Dist) * 12.0 +
             (ATeam^.Players[I].Player.Attr.Positioning * 0.45) +
             (ATeam^.Players[I].Player.Attr.Teamwork * 0.30) +
             (RandUnit * 2.5);

    if Score > BestScore then
    begin
      BestScore := Score;
      Result := Byte(I);
    end;
  end;
end;

class function TActionResolver.PickBestDefenderSlot(ADefTeam: PMatchTeamState;
  ADefZone: Byte; AExcludeGK: Boolean): Byte;
var
  I: Integer;
  PZone: Byte;
  Dist, Score, BestScore: Double;
begin
  Result := 0;
  BestScore := -1e9;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if not ADefTeam^.Players[I].CanPlay then
      Continue;
    if AExcludeGK and (ADefTeam^.Players[I].AssignedPos = posGK) then
      Continue;

    PZone := ZoneForSide(ADefTeam^.Players[I].Pos.Zone, ADefTeam^.Side);
    Dist := GetZoneDistance(PZone, ADefZone);
    Score := (1.5 - Dist) * 14.0 +
             (ADefTeam^.Players[I].Player.Attr.Tackling * 0.40) +
             (ADefTeam^.Players[I].Player.Attr.Positioning * 0.45) +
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

class function TActionResolver.PickBestSetPieceTaker(ATeam: PMatchTeamState;
  AIsPenalty: Boolean): Byte;
var
  I: Integer;
  Score, BestScore: Double;
  P: TPlayer;
begin
  Result := 0;
  BestScore := -1.0;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if (not ATeam^.Players[I].CanPlay) or (ATeam^.Players[I].AssignedPos = posGK) then
      Continue;

    P := ATeam^.Players[I].Player;
    if AIsPenalty then
      Score := (P.Attr.Finishing * 0.50) + (P.Attr.Composure * 0.50)
    else
      Score := (P.Attr.Passing * 0.55) + (P.Attr.Vision * 0.30) + (P.Attr.Composure * 0.15);

    if Score > BestScore then
    begin
      BestScore := Score;
      Result := Byte(I);
    end;
  end;
end;

class function TActionResolver.ResolvePass(AMatch: TMatchState;
  AAttSide: TTeamSide; ACarrierSlot, AReceiverSlot, AFromZone, AToZone: Byte;
  const AAttDensity, ADefDensity: TZoneDensityMap;
  AIsDirect, AIsCross: Boolean): TActionResult;
var
  AttTeam, DefTeam: PMatchTeamState;
  DefZone: Byte;
  DefSlot: Byte;
  Meta: TZoneMeta;
  PassSkill, DefSkill, ZoneCtrl, DistPenalty, SuccessProb, OffsideProb: Double;
  PasserP, ReceiverP, DefP: TPlayer;
begin
  Result.Clear(AAttSide, AFromZone, AToZone);
  Result.ActorSlot := ACarrierSlot;
  Result.TargetSlot := AReceiverSlot;

  AttTeam := AMatch.GetTeam(AAttSide);
  DefTeam := AMatch.GetOpponent(AAttSide);

  if AReceiverSlot = 0 then
    AReceiverSlot := PickBestReceiverSlot(AttTeam, ACarrierSlot, AToZone);
  Result.TargetSlot := AReceiverSlot;

  DefZone := MirrorZone(AToZone);
  DefSlot := PickBestDefenderSlot(DefTeam, DefZone, True);
  Result.DefenderSlot := DefSlot;

  if (ACarrierSlot = 0) or (AReceiverSlot = 0) or
     (AttTeam^.Players[ACarrierSlot].Player = nil) or
     (AttTeam^.Players[AReceiverSlot].Player = nil) then
  begin
    Result.Outcome := aoPassIntercepted;
    Result.PossessionChanged := True;
    Exit;
  end;

  Inc(AttTeam^.Stats.PassesAttempted);
  PasserP := AttTeam^.Players[ACarrierSlot].Player;
  ReceiverP := AttTeam^.Players[AReceiverSlot].Player;
  DefP := DefTeam^.Players[DefSlot].Player;

  // Check Offside Trap on forward balls into the Final Third / Penalty Box
  if (ZoneRow(AToZone) >= 4) and (ZoneRow(AToZone) > ZoneRow(AFromZone)) then
  begin
    OffsideProb := 0.045;
    if DefTeam^.Tactics.OffsideTrap then
      OffsideProb := OffsideProb + 0.065;
    if AIsDirect then
      OffsideProb := OffsideProb + 0.030;
    OffsideProb := ClampFloat(OffsideProb - ((ReceiverP.Attr.Positioning - 10) * 0.003), 0.015, 0.16);

    if RandUnit < OffsideProb then
    begin
      Result.Outcome := aoOffside;
      Result.PossessionChanged := True;
      Result.AwardedFreeKick := True;
      Result.Commentary := TCommentaryBuilder.BuildOffside(ReceiverP, AToZone);
      Exit;
    end;
  end;

  Meta := GetZoneMeta(AToZone);
  ZoneCtrl := CalcZoneControlFactor(AAttDensity, ADefDensity, AToZone);
  DistPenalty := GetZoneDistance(AFromZone, AToZone) * 0.18;

  if AIsCross then
    PassSkill := CalcEffectiveAttr(
      AttTeam^.Players[ACarrierSlot],
      (PasserP.Attr.Passing * 0.55) + (PasserP.Attr.Vision * 0.25) + (ReceiverP.Attr.Positioning * 0.20),
      GetTeamModifier(AttTeam)
    )
  else
    PassSkill := CalcEffectiveAttr(
      AttTeam^.Players[ACarrierSlot],
      (PasserP.Attr.Passing * 0.50) + (PasserP.Attr.Vision * 0.30) + (PasserP.Attr.Teamwork * 0.20),
      GetTeamModifier(AttTeam)
    );

  if DefP <> nil then
    DefSkill := CalcEffectiveAttr(
      DefTeam^.Players[DefSlot],
      (DefP.Attr.Positioning * 0.55) + (DefP.Attr.Tackling * 0.25) + (DefP.Attr.Pace * 0.20),
      GetTeamModifier(DefTeam)
    )
  else
    DefSkill := 10.0;

  SuccessProb := 0.86 - Meta.PassRiskBase - DistPenalty +
                 ((PassSkill - DefSkill) * 0.018) +
                 ((ZoneCtrl - 1.0) * 0.12);

  if AIsDirect then
    SuccessProb := SuccessProb - 0.10;
  if AIsCross then
    SuccessProb := SuccessProb - 0.18;

  SuccessProb := ClampFloat(SuccessProb, 0.22, 0.96);

  if RandUnit < SuccessProb then
  begin
    Inc(AttTeam^.Stats.PassesCompleted);
    AdjustRating(AttTeam^.Players[ACarrierSlot], 0.03);

    if AIsCross then
    begin
      Inc(AttTeam^.Players[ACarrierSlot].KeyPasses);
      AdjustRating(AttTeam^.Players[ACarrierSlot], 0.15);
      Result.Outcome := aoCrossComplete;
      Result.IsHighlight := True;
      Result.Commentary := TCommentaryBuilder.BuildCross(PasserP, ReceiverP, AFromZone);
    end
    else if IsDangerZone(AToZone) and (ZoneRow(AToZone) > ZoneRow(AFromZone)) then
    begin
      Inc(AttTeam^.Players[ACarrierSlot].KeyPasses);
      AdjustRating(AttTeam^.Players[ACarrierSlot], 0.18);
      Result.Outcome := aoKeyPassComplete;
      Result.IsHighlight := True;
      Result.Commentary := TCommentaryBuilder.BuildKeyPass(PasserP, ReceiverP, AToZone);
    end
    else
    begin
      Result.Outcome := aoPassComplete;
      Result.Commentary := TCommentaryBuilder.BuildPass(PasserP, ReceiverP, AToZone, AIsDirect);
    end;
  end
  else
  begin
    Result.Outcome := aoPassIntercepted;
    Result.PossessionChanged := True;
    if DefP <> nil then
    begin
      Inc(DefTeam^.Players[DefSlot].Interceptions);
      AdjustRating(DefTeam^.Players[DefSlot], 0.15);
      Result.Commentary := TCommentaryBuilder.BuildInterception(DefP, PasserP, AToZone);
    end
    else
      Result.Commentary := TCommentaryBuilder.BuildClearance(nil, AToZone);
    AdjustRating(AttTeam^.Players[ACarrierSlot], -0.06);
  end;
end;

class function TActionResolver.ResolveDribble(AMatch: TMatchState;
  AAttSide: TTeamSide; ACarrierSlot, ADefenderSlot, AZone: Byte;
  const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;
var
  AttTeam, DefTeam: PMatchTeamState;
  DefSide: TTeamSide;
  AttSkill, DefSkill, ZoneCtrl, DribbleProb, FoulProb: Double;
  AttP, DefP: TPlayer;
begin
  Result.Clear(AAttSide, AZone, AZone);
  Result.ActorSlot := ACarrierSlot;
  Result.TargetSlot := ACarrierSlot;

  AttTeam := AMatch.GetTeam(AAttSide);
  DefSide := AMatch.OtherSide(AAttSide);
  DefTeam := AMatch.GetTeam(DefSide);

  if ADefenderSlot = 0 then
    ADefenderSlot := PickBestDefenderSlot(DefTeam, MirrorZone(AZone), True);
  Result.DefenderSlot := ADefenderSlot;

  if (ACarrierSlot = 0) or (AttTeam^.Players[ACarrierSlot].Player = nil) then
  begin
    Result.Outcome := aoTackledClean;
    Result.PossessionChanged := True;
    Exit;
  end;

  AttP := AttTeam^.Players[ACarrierSlot].Player;
  DefP := DefTeam^.Players[ADefenderSlot].Player;
  ZoneCtrl := CalcZoneControlFactor(AAttDensity, ADefDensity, AZone);

  AttSkill := CalcEffectiveAttr(
    AttTeam^.Players[ACarrierSlot],
    (AttP.Attr.Dribbling * 0.50) + (AttP.Attr.Pace * 0.30) + (AttP.Attr.Composure * 0.20),
    GetTeamModifier(AttTeam)
  );

  if DefP <> nil then
    DefSkill := CalcEffectiveAttr(
      DefTeam^.Players[ADefenderSlot],
      (DefP.Attr.Tackling * 0.50) + (DefP.Attr.Positioning * 0.30) + (DefP.Attr.Strength * 0.20),
      GetTeamModifier(DefTeam)
    )
  else
    DefSkill := 9.0;

  DribbleProb := ClampFloat(
    0.50 + ((AttSkill - DefSkill) * 0.032) + ((ZoneCtrl - 1.0) * 0.14),
    0.16, 0.85
  );

  if RandUnit < DribbleProb then
  begin
    Inc(AttTeam^.Players[ACarrierSlot].DribblesWon);
    AdjustRating(AttTeam^.Players[ACarrierSlot], 0.18);
    if DefP <> nil then
      AdjustRating(DefTeam^.Players[ADefenderSlot], -0.10);

    Result.Outcome := aoDribbleSuccess;
    Result.IsHighlight := IsDangerZone(AZone);
    Result.Commentary := TCommentaryBuilder.BuildDribble(AttP, DefP, AZone, True);
  end
  else
  begin
    // Failed dribble: check whether the challenge was clean or a foul
    FoulProb := 0.20 + ((100 - AMatch.RefPhysicalTolerance) * 0.0022);
    if DefP <> nil then
      FoulProb := FoulProb + ((12 - DefP.Attr.Tackling) * 0.010);
    if DefTeam^.Players[ADefenderSlot].Stamina < STAMINA_DROP_THRESHOLD then
      FoulProb := FoulProb + 0.06;
    FoulProb := ClampFloat(FoulProb, 0.08, 0.48);

    if (DefP <> nil) and (RandUnit < FoulProb) then
    begin
      ResolveFoulAndDiscipline(AMatch, DefSide, ADefenderSlot, ACarrierSlot, AZone, Result);
    end
    else
    begin
      Result.Outcome := aoTackledClean;
      Result.PossessionChanged := True;
      if DefP <> nil then
      begin
        Inc(DefTeam^.Stats.TacklesWon);
        Inc(DefTeam^.Players[ADefenderSlot].TacklesWon);
        AdjustRating(DefTeam^.Players[ADefenderSlot], 0.20);
      end;
      AdjustRating(AttTeam^.Players[ACarrierSlot], -0.10);
      Result.Commentary := TCommentaryBuilder.BuildTackle(DefP, AttP, AZone, True);
    end;
  end;
end;

class function TActionResolver.ResolveShot(AMatch: TMatchState;
  AAttSide: TTeamSide; AShooterSlot, AAssisterSlot, AZone: Byte;
  const ADefDensity: TZoneDensityMap; AIsHeader, AIsFreeKick: Boolean): TActionResult;
var
  AttTeam, DefTeam: PMatchTeamState;
  GKSlot, BlockerSlot: Byte;
  DefZone: Byte;
  ShotMod, ShootSkill, GKSkill, BlockProb, OnTargetProb, GoalProb, Roll: Double;
  ShooterP, GKP, BlockerP: TPlayer;
begin
  Result.Clear(AAttSide, AZone, ZONE_OPP_BOX_CENTER);
  Result.ActorSlot := AShooterSlot;
  Result.TargetSlot := AAssisterSlot;
  Result.IsHeader := AIsHeader;

  AttTeam := AMatch.GetTeam(AAttSide);
  DefTeam := AMatch.GetOpponent(AAttSide);

  if (AShooterSlot = 0) or (AttTeam^.Players[AShooterSlot].Player = nil) then
  begin
    Result.Outcome := aoShotMissed;
    Result.PossessionChanged := True;
    Exit;
  end;

  ShooterP := AttTeam^.Players[AShooterSlot].Player;
  GKSlot := Byte(DefTeam^.GetGoalkeeperSlot);
  GKP := DefTeam^.Players[GKSlot].Player;
  DefZone := MirrorZone(AZone);

  Inc(AttTeam^.Stats.Shots);
  Inc(AttTeam^.Players[AShooterSlot].Shots);

  ShotMod := GetZoneShotModifier(AZone);
  if ShotMod < 0.25 then
    ShotMod := 0.25;

  Result.IsBigChance := (AZone = ZONE_OPP_BOX_CENTER) or
                        ((AZone >= ZONE_OPP_BOX_LEFT) and (ADefDensity[DefZone] <= 1));
  if Result.IsBigChance then
    Inc(AttTeam^.Stats.BigChances);

  // 1. Check defender shot block (skipped on direct headers inside 6-yard box)
  if (not AIsHeader) and (ADefDensity[DefZone] > 0) then
  begin
    BlockProb := ClampFloat(0.08 + (ADefDensity[DefZone] * 0.055), 0.08, 0.34);
    if AIsFreeKick then
      BlockProb := BlockProb + 0.12; // Defensive wall

    if RandUnit < BlockProb then
    begin
      BlockerSlot := PickBestDefenderSlot(DefTeam, DefZone, True);
      BlockerP := DefTeam^.Players[BlockerSlot].Player;
      Result.DefenderSlot := BlockerSlot;
      Result.Outcome := aoShotBlocked;
      Result.IsHighlight := True;
      if BlockerP <> nil then
        AdjustRating(DefTeam^.Players[BlockerSlot], 0.18);

      // Deflected blocks often go out for a corner
      if RandUnit < 0.45 then
      begin
        Result.AwardedCorner := True;
        Result.PossessionChanged := False;
      end
      else
        Result.PossessionChanged := True;

      Result.Commentary := TCommentaryBuilder.BuildShotBlocked(ShooterP, BlockerP, AZone);
      Exit;
    end;
  end;

  // 2. Evaluate Shooter vs Goalkeeper matchup
  if AIsHeader then
    ShootSkill := CalcEffectiveAttr(
      AttTeam^.Players[AShooterSlot],
      (ShooterP.Attr.Finishing * 0.40) + (ShooterP.Attr.Strength * 0.35) + (ShooterP.Attr.Positioning * 0.25),
      GetTeamModifier(AttTeam)
    )
  else if AIsFreeKick then
    ShootSkill := CalcEffectiveAttr(
      AttTeam^.Players[AShooterSlot],
      (ShooterP.Attr.Passing * 0.45) + (ShooterP.Attr.Finishing * 0.35) + (ShooterP.Attr.Composure * 0.20),
      GetTeamModifier(AttTeam)
    )
  else
    ShootSkill := CalcEffectiveAttr(
      AttTeam^.Players[AShooterSlot],
      (ShooterP.Attr.Finishing * 0.55) + (ShooterP.Attr.Composure * 0.30) + (ShooterP.Attr.Positioning * 0.15),
      GetTeamModifier(AttTeam)
    );

  if GKP <> nil then
    GKSkill := CalcEffectiveAttr(
      DefTeam^.Players[GKSlot],
      (GKP.Attr.Reflexes * 0.60) + (GKP.Attr.Positioning * 0.25) + (GKP.Attr.Composure * 0.15),
      GetTeamModifier(DefTeam)
    )
  else
    GKSkill := 9.0;

  OnTargetProb := ClampFloat(
    (0.32 + (ShotMod * 0.22)) + ((ShootSkill - 10.0) * 0.022),
    0.20, 0.84
  );

  // 3. Off-target / Woodwork resolution
  if RandUnit >= OnTargetProb then
  begin
    Result.PossessionChanged := True;
    if RandUnit < 0.12 then
    begin
      Result.Outcome := aoShotWoodwork;
      Result.IsHighlight := True;
      AdjustRating(AttTeam^.Players[AShooterSlot], 0.05);
      Result.Commentary := TCommentaryBuilder.BuildShotWoodwork(ShooterP, AZone);
    end
    else
    begin
      Result.Outcome := aoShotMissed;
      Result.IsHighlight := Result.IsBigChance;
      if Result.IsBigChance then
        AdjustRating(AttTeam^.Players[AShooterSlot], -0.18)
      else
        AdjustRating(AttTeam^.Players[AShooterSlot], -0.05);
      Result.Commentary := TCommentaryBuilder.BuildShotMissed(ShooterP, AZone, Result.IsBigChance);
    end;
    Exit;
  end;

  // 4. On-Target: Goal vs Goalkeeper Save
  Inc(AttTeam^.Stats.ShotsOnTarget);
  Inc(AttTeam^.Players[AShooterSlot].ShotsOnTarget);
  Result.DefenderSlot := GKSlot;

  GoalProb := ClampFloat(
    (0.16 * ShotMod) + ((ShootSkill - GKSkill) * 0.028),
    0.06, 0.72
  );
  if Result.IsBigChance then
    GoalProb := ClampFloat(GoalProb + 0.10, 0.12, 0.78);
  if AIsFreeKick then
    GoalProb := ClampFloat(GoalProb * 0.72, 0.05, 0.35);

  Roll := RandUnit;
  if Roll < GoalProb then
  begin
    RecordGoalStats(AMatch, AAttSide, AShooterSlot, AAssisterSlot, AZone,
      False, AIsHeader, Result);
  end
  else
  begin
    Result.Outcome := aoShotSaved;
    Result.IsHighlight := True;
    if GKP <> nil then
    begin
      Inc(DefTeam^.Players[GKSlot].Saves);
      if Result.IsBigChance then
        AdjustRating(DefTeam^.Players[GKSlot], 0.45)
      else
        AdjustRating(DefTeam^.Players[GKSlot], 0.22);
    end;

    // 32% of saves parry behind for a corner kick
    if RandUnit < 0.32 then
    begin
      Result.AwardedCorner := True;
      Result.PossessionChanged := False;
    end
    else
      Result.PossessionChanged := True;

    Result.Commentary := TCommentaryBuilder.BuildShotSaved(ShooterP, GKP, AZone, Result.IsBigChance);
  end;
end;

class procedure TActionResolver.ResolveFoulAndDiscipline(AMatch: TMatchState;
  ADefSide: TTeamSide; AOffenderSlot, AVictimSlot, AAttZone: Byte;
  var ARes: TActionResult);
var
  DefTeam, AttTeam: PMatchTeamState;
  AttSide: TTeamSide;
  OffenderP, VictimP: TPlayer;
  CardProb, DirectRedProb, InjProb: Double;
  InBox: Boolean;
begin
  DefTeam := AMatch.GetTeam(ADefSide);
  AttSide := AMatch.OtherSide(ADefSide);
  AttTeam := AMatch.GetTeam(AttSide);

  OffenderP := DefTeam^.Players[AOffenderSlot].Player;
  VictimP := AttTeam^.Players[AVictimSlot].Player;

  Inc(DefTeam^.Stats.Fouls);
  Inc(DefTeam^.Players[AOffenderSlot].FoulsCommitted);
  AdjustRating(DefTeam^.Players[AOffenderSlot], -0.15);

  InBox := (AAttZone >= ZONE_OPP_BOX_LEFT) and (AAttZone <= ZONE_OPP_BOX_RIGHT);
  ARes.PossessionChanged := False;

  if InBox then
  begin
    ARes.Outcome := aoPenaltyAwarded;
    ARes.AwardedPenalty := True;
    ARes.IsHighlight := True;
    AdjustRating(DefTeam^.Players[AOffenderSlot], -0.55);
    ARes.Commentary := TCommentaryBuilder.BuildPenaltyAwarded(AttTeam^.Club, VictimP, OffenderP);
  end
  else
  begin
    ARes.Outcome := aoFoul;
    ARes.AwardedFreeKick := True;
    ARes.Commentary := TCommentaryBuilder.BuildFoul(OffenderP, VictimP, AAttZone);
  end;

  // Referee card evaluation (strictness + repeated fouls + danger zone)
  CardProb := 0.12 + (AMatch.RefCardStrictness * 0.0032) +
              (DefTeam^.Players[AOffenderSlot].FoulsCommitted * 0.07);
  if IsDangerZone(AAttZone) then
    CardProb := CardProb + 0.14;
  CardProb := ClampFloat(CardProb, 0.08, 0.78);

  if RandUnit < CardProb then
  begin
    DirectRedProb := 0.03 + (AMatch.RefCardStrictness * 0.0005);
    if InBox then
      DirectRedProb := DirectRedProb + 0.05;

    if RandUnit < DirectRedProb then
    begin
      DefTeam^.Players[AOffenderSlot].RedCard := True;
      DefTeam^.Players[AOffenderSlot].IsSentOff := True;
      DefTeam^.Players[AOffenderSlot].OnPitch := False;
      DefTeam^.Players[AOffenderSlot].MinuteOut := AMatch.CurrentMinute;
      Inc(DefTeam^.Stats.RedCards);
      AdjustRating(DefTeam^.Players[AOffenderSlot], -1.80);
      ARes.RedCardIssued := True;
      ARes.IsHighlight := True;
      ARes.Commentary := ARes.Commentary + ' ' +
                         TCommentaryBuilder.BuildRedCard(OffenderP, False);
    end
    else
    begin
      Inc(DefTeam^.Players[AOffenderSlot].YellowCards);
      Inc(DefTeam^.Stats.YellowCards);
      ARes.YellowCardIssued := True;
      ARes.IsHighlight := True;

      if DefTeam^.Players[AOffenderSlot].YellowCards >= 2 then
      begin
        DefTeam^.Players[AOffenderSlot].RedCard := True;
        DefTeam^.Players[AOffenderSlot].IsSentOff := True;
        DefTeam^.Players[AOffenderSlot].OnPitch := False;
        DefTeam^.Players[AOffenderSlot].MinuteOut := AMatch.CurrentMinute;
        Inc(DefTeam^.Stats.RedCards);
        AdjustRating(DefTeam^.Players[AOffenderSlot], -1.40);
        ARes.RedCardIssued := True;
        ARes.Commentary := ARes.Commentary + ' ' +
                           TCommentaryBuilder.BuildRedCard(OffenderP, True);
      end
      else
      begin
        AdjustRating(DefTeam^.Players[AOffenderSlot], -0.25);
        ARes.Commentary := ARes.Commentary + ' ' +
                           TCommentaryBuilder.BuildYellowCard(OffenderP, False);
      end;
    end;
  end;

  // Injury check on heavy fouls (amplified when victim is fatigued)
  if VictimP <> nil then
  begin
    InjProb := 0.035;
    if AttTeam^.Players[AVictimSlot].Stamina < STAMINA_INJURY_RISK then
      InjProb := InjProb * 2.2;
    if ARes.RedCardIssued then
      InjProb := InjProb * 2.5;

    if RandUnit < InjProb then
    begin
      ARes.InjuredSlot := AVictimSlot;
      if RandUnit < 0.30 then
        ARes.InjuryInflicted := isSevere
      else
        ARes.InjuryInflicted := GetMinorInjurySeverity;
      AttTeam^.Players[AVictimSlot].Injury := ARes.InjuryInflicted;
      ARes.IsHighlight := True;
      ARes.Commentary := ARes.Commentary + ' ' +
                         TCommentaryBuilder.BuildInjury(VictimP, ARes.InjuryInflicted);
    end;
  end;
end;

class function TActionResolver.ResolvePenalty(AMatch: TMatchState;
  AAttSide: TTeamSide; ATakerSlot: Byte): TActionResult;
var
  AttTeam, DefTeam: PMatchTeamState;
  GKSlot: Byte;
  TakerP, GKP: TPlayer;
  TakerSkill, GKSkill, ConvProb: Double;
begin
  Result.Clear(AAttSide, ZONE_OPP_BOX_CENTER, ZONE_OPP_BOX_CENTER);
  Result.IsPenalty := True;
  Result.IsBigChance := True;
  Result.IsHighlight := True;

  AttTeam := AMatch.GetTeam(AAttSide);
  DefTeam := AMatch.GetOpponent(AAttSide);

  if ATakerSlot = 0 then
    ATakerSlot := PickBestSetPieceTaker(AttTeam, True);
  Result.ActorSlot := ATakerSlot;

  GKSlot := Byte(DefTeam^.GetGoalkeeperSlot);
  Result.DefenderSlot := GKSlot;

  TakerP := AttTeam^.Players[ATakerSlot].Player;
  GKP := DefTeam^.Players[GKSlot].Player;

  Inc(AttTeam^.Stats.Shots);
  Inc(AttTeam^.Stats.BigChances);
  Inc(AttTeam^.Players[ATakerSlot].Shots);

  if TakerP <> nil then
    TakerSkill := CalcEffectiveAttr(
      AttTeam^.Players[ATakerSlot],
      (TakerP.Attr.Finishing * 0.45) + (TakerP.Attr.Composure * 0.55),
      GetTeamModifier(AttTeam)
    )
  else
    TakerSkill := 10.0;

  if GKP <> nil then
    GKSkill := CalcEffectiveAttr(
      DefTeam^.Players[GKSlot],
      (GKP.Attr.Reflexes * 0.65) + (GKP.Attr.Composure * 0.35),
      GetTeamModifier(DefTeam)
    )
  else
    GKSkill := 10.0;

  // Realistic ~77% baseline penalty conversion rate
  ConvProb := ClampFloat(0.77 + ((TakerSkill - GKSkill) * 0.015), 0.55, 0.93);

  if RandUnit < ConvProb then
  begin
    Inc(AttTeam^.Stats.ShotsOnTarget);
    Inc(AttTeam^.Players[ATakerSlot].ShotsOnTarget);
    RecordGoalStats(AMatch, AAttSide, ATakerSlot, 0, ZONE_OPP_BOX_CENTER,
      True, False, Result);
  end
  else if RandUnit < 0.72 then
  begin
    Inc(AttTeam^.Stats.ShotsOnTarget);
    Inc(AttTeam^.Players[ATakerSlot].ShotsOnTarget);
    Result.Outcome := aoShotSaved;
    Result.PossessionChanged := True;
    if GKP <> nil then
    begin
      Inc(DefTeam^.Players[GKSlot].Saves);
      AdjustRating(DefTeam^.Players[GKSlot], 0.85);
    end;
    AdjustRating(AttTeam^.Players[ATakerSlot], -0.45);
    Result.Commentary := TCommentaryBuilder.BuildShotSaved(TakerP, GKP, ZONE_OPP_BOX_CENTER, True);
  end
  else
  begin
    Result.Outcome := aoShotMissed;
    Result.PossessionChanged := True;
    AdjustRating(AttTeam^.Players[ATakerSlot], -0.50);
    Result.Commentary := TCommentaryBuilder.BuildShotMissed(TakerP, ZONE_OPP_BOX_CENTER, True);
  end;
end;

class function TActionResolver.ResolveCorner(AMatch: TMatchState;
  AAttSide: TTeamSide; ATakerSlot: Byte;
  const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;
var
  AttTeam, DefTeam: PMatchTeamState;
  TargetSlot, DefSlot: Byte;
  TakerP, TargetP, DefP: TPlayer;
  DeliverySkill, DefSkill, WinHeaderProb: Double;
begin
  Result.Clear(AAttSide, ZONE_OPP_BOX_RIGHT, ZONE_OPP_BOX_CENTER);
  AttTeam := AMatch.GetTeam(AAttSide);
  DefTeam := AMatch.GetOpponent(AAttSide);

  Inc(AttTeam^.Stats.Corners);

  if ATakerSlot = 0 then
    ATakerSlot := PickBestSetPieceTaker(AttTeam, False);
  TargetSlot := PickBestReceiverSlot(AttTeam, ATakerSlot, ZONE_OPP_BOX_CENTER);
  DefSlot := PickBestDefenderSlot(DefTeam, ZONE_OWN_BOX_CENTER, True);

  Result.ActorSlot := ATakerSlot;
  Result.TargetSlot := TargetSlot;
  Result.DefenderSlot := DefSlot;

  if (ATakerSlot = 0) or (TargetSlot = 0) then
  begin
    Result.Outcome := aoClearance;
    Result.PossessionChanged := True;
    Exit;
  end;

  TakerP := AttTeam^.Players[ATakerSlot].Player;
  TargetP := AttTeam^.Players[TargetSlot].Player;
  DefP := DefTeam^.Players[DefSlot].Player;

  DeliverySkill := CalcEffectiveAttr(
    AttTeam^.Players[ATakerSlot],
    (TakerP.Attr.Passing * 0.55) + (TargetP.Attr.Strength * 0.25) + (TargetP.Attr.Positioning * 0.20),
    GetTeamModifier(AttTeam)
  );

  if DefP <> nil then
    DefSkill := CalcEffectiveAttr(
      DefTeam^.Players[DefSlot],
      (DefP.Attr.Strength * 0.45) + (DefP.Attr.Positioning * 0.40) + (DefP.Attr.Tackling * 0.15),
      GetTeamModifier(DefTeam)
    )
  else
    DefSkill := 10.0;

  WinHeaderProb := ClampFloat(
    0.34 + ((DeliverySkill - DefSkill) * 0.025) +
    ((CalcZoneControlFactor(AAttDensity, ADefDensity, ZONE_OPP_BOX_CENTER) - 1.0) * 0.10),
    0.14, 0.62
  );

  if RandUnit < WinHeaderProb then
  begin
    Inc(AttTeam^.Players[ATakerSlot].KeyPasses);
    Result := ResolveShot(AMatch, AAttSide, TargetSlot, ATakerSlot,
      ZONE_OPP_BOX_CENTER, ADefDensity, True, False);
  end
  else
  begin
    Result.Outcome := aoClearance;
    Result.PossessionChanged := True;
    if DefP <> nil then
      AdjustRating(DefTeam^.Players[DefSlot], 0.12);
    Result.Commentary := TCommentaryBuilder.BuildClearance(DefP, ZONE_OPP_BOX_CENTER);
  end;
end;

class function TActionResolver.ResolveFreeKick(AMatch: TMatchState;
  AAttSide: TTeamSide; ATakerSlot, AZone: Byte;
  const AAttDensity, ADefDensity: TZoneDensityMap): TActionResult;
var
  AttTeam: PMatchTeamState;
  TargetSlot: Byte;
  IsDirectShot: Boolean;
begin
  AttTeam := AMatch.GetTeam(AAttSide);
  Inc(AttTeam^.Stats.FreeKicks);

  if ATakerSlot = 0 then
    ATakerSlot := PickBestSetPieceTaker(AttTeam, False);

  // Direct shot from Zone 14 or edges of Final Third; otherwise swing/pass into play
  IsDirectShot := (AZone = ZONE_14) or (IsShootingZone(AZone) and (RandUnit < 0.45));

  if IsDirectShot then
    Result := ResolveShot(AMatch, AAttSide, ATakerSlot, 0, AZone, ADefDensity, False, True)
  else
  begin
    TargetSlot := PickBestReceiverSlot(AttTeam, ATakerSlot, ShiftZone(AZone, 1, 0));
    Result := ResolvePass(AMatch, AAttSide, ATakerSlot, TargetSlot, AZone,
      ShiftZone(AZone, 1, 0), AAttDensity, ADefDensity, True, IsWingZone(AZone));
  end;
end;

end.

