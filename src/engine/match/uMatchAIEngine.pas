unit uMatchAIEngine;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG, uConfigManager,
  uModelPlayer, uModelClub, uModelTactics, uModelMatch,
  uPitchZone18, uCommentaryBuilder;

type
  { Atomic on-ball intent chosen for the active ball carrier during a match tick }
  TMatchAIAction = (
    aiActPass,
    aiActDirectPass,
    aiActCross,
    aiActDribble,
    aiActShoot,
    aiActClear
  );

  { Stack-allocated output of an AI manager's periodic in-match evaluation }
  TMatchAIDecision = record
    Side: TTeamSide;
    TacticsChanged: Boolean;
    SubMade: Boolean;
    SubOutSlot: Byte;
    SubInSlot: Byte;
    Commentary: string;

    procedure Clear(ASide: TTeamSide); inline;
  end;

  { High-efficiency Match AI Engine for Win32.
    Handles:
    1. Pre-match auto-selection of valid 18-man matchday squads for AI clubs.
    2. Periodic in-match tactical reactions (scoreline, red cards, fatigue, time).
    3. Emergency and proactive substitutions (injury, GK red card, stamina, yellow risk).
    4. Fast per-tick on-ball action selection aligned with 18-zone tactics. }
  TMatchAIEngine = class
  private
    class function RandUnit: Double; inline;
    class function StepMentality(ACur: TTacticMentality; ADelta: ShortInt): TTacticMentality; inline;
    class function StepTempo(ACur: TTacticTempo; ADelta: ShortInt): TTacticTempo; inline;
    class function StepPressing(ACur: TTacticPressing; ADelta: ShortInt): TTacticPressing; inline;
    class function StepDefenseLine(ACur: TDefenseLine; ADelta: ShortInt): TDefenseLine; inline;

    class function GetOnPitchAvgStamina(ATeam: PMatchTeamState): Single;
    class function ScoreBenchCandidate(const ABench: TMatchPlayerState;
      ATargetPos: TPlayerPosition; AIsEmergency: Boolean): Double;
    class function FindBestBenchReplacement(ATeam: PMatchTeamState;
      ATargetPos: TPlayerPosition; AIsEmergency: Boolean): Byte;
    class function EvaluateSubstitutions(AMatch: TMatchState; ASide: TTeamSide;
      out AOutSlot, AInSlot: Byte): Boolean;
    class function EvaluateTacticalAdjustments(AMatch: TMatchState;
      ASide: TTeamSide): Boolean;
  public
    { Populates AClub.Tactics.Slots[1..18] with the strongest available,
      non-injured, non-suspended players matching the club's active formation. }
    class procedure AutoSelectMatchdaySquad(AClub: TClub);

    { Evaluates in-match AI decisions (substitutions + tactical shifts) for ASide.
      Should be called on injury/red-card triggers, at Half-Time, and every ~5 minutes. }
    class function EvaluateInMatch(AMatch: TMatchState; ASide: TTeamSide;
      AForceCheck: Boolean = False): TMatchAIDecision;

    { Fast per-tick decision for the active ball carrier in AAttackZone }
    class function DecideOnBallAction(AMatch: TMatchState; AAttSide: TTeamSide;
      ACarrierSlot, AAttackZone: Byte;
      const AAttDensity, ADefDensity: TZoneDensityMap): TMatchAIAction;
  end;

implementation

{ TMatchAIDecision }

procedure TMatchAIDecision.Clear(ASide: TTeamSide);
begin
  Side := ASide;
  TacticsChanged := False;
  SubMade := False;
  SubOutSlot := 0;
  SubInSlot := 0;
  Commentary := '';
end;

{ TMatchAIEngine }

class function TMatchAIEngine.RandUnit: Double;
begin
  Result := GameRNG.RandRangeInt(0, 10000) * 0.0001;
end;

class function TMatchAIEngine.StepMentality(ACur: TTacticMentality;
  ADelta: ShortInt): TTacticMentality;
begin
  Result := TTacticMentality(
    ClampInt(Ord(ACur) + ADelta, Ord(Low(TTacticMentality)), Ord(High(TTacticMentality)))
  );
end;

class function TMatchAIEngine.StepTempo(ACur: TTacticTempo;
  ADelta: ShortInt): TTacticTempo;
begin
  Result := TTacticTempo(
    ClampInt(Ord(ACur) + ADelta, Ord(Low(TTacticTempo)), Ord(High(TTacticTempo)))
  );
end;

class function TMatchAIEngine.StepPressing(ACur: TTacticPressing;
  ADelta: ShortInt): TTacticPressing;
begin
  Result := TTacticPressing(
    ClampInt(Ord(ACur) + ADelta, Ord(Low(TTacticPressing)), Ord(High(TTacticPressing)))
  );
end;

class function TMatchAIEngine.StepDefenseLine(ACur: TDefenseLine;
  ADelta: ShortInt): TDefenseLine;
begin
  Result := TDefenseLine(
    ClampInt(Ord(ACur) + ADelta, Ord(Low(TDefenseLine)), Ord(High(TDefenseLine)))
  );
end;

class function TMatchAIEngine.GetOnPitchAvgStamina(ATeam: PMatchTeamState): Single;
var
  I, Cnt: Integer;
  Sum: Double;
begin
  Cnt := 0;
  Sum := 0.0;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if ATeam^.Players[I].CanPlay and (ATeam^.Players[I].AssignedPos <> posGK) then
    begin
      Sum := Sum + ATeam^.Players[I].Stamina;
      Inc(Cnt);
    end;
  end;
  if Cnt = 0 then
    Result := 100.0
  else
    Result := Single(Sum / Cnt);
end;

class function TMatchAIEngine.ScoreBenchCandidate(
  const ABench: TMatchPlayerState; ATargetPos: TPlayerPosition;
  AIsEmergency: Boolean): Double;
var
  P: TPlayer;
begin
  P := ABench.Player;
  if P = nil then
    Exit(-1e9);

  // Strictly separate GK and outfield roles unless it's a forced emergency
  if (ATargetPos = posGK) and (P.Position <> posGK) then
  begin
    if not AIsEmergency then
      Exit(-1e9);
    Exit(10.0 + (ABench.Stamina * 0.1));
  end;

  if (ATargetPos <> posGK) and (P.Position = posGK) then
    Exit(-1e9);

  Result := (P.GetOverallRating * 1.15) +
            (ABench.Stamina * 0.45) +
            (ABench.Morale * 0.12);

  if P.Position = ATargetPos then
    Result := Result + 35.0
  else if Abs(Ord(P.Position) - Ord(ATargetPos)) <= 2 then
    Result := Result + 14.0;
end;

class function TMatchAIEngine.FindBestBenchReplacement(ATeam: PMatchTeamState;
  ATargetPos: TPlayerPosition; AIsEmergency: Boolean): Byte;
var
  I: Integer;
  Score, BestScore: Double;
begin
  Result := 0;
  BestScore := -1e8;

  for I := STARTING_XI_COUNT + 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if (ATeam^.Players[I].Player = nil) or
       ATeam^.Players[I].OnPitch or
       ATeam^.Players[I].IsSubbedOff or
       ATeam^.Players[I].IsSentOff or
       (ATeam^.Players[I].Injury = isSevere) then
      Continue;

    Score := ScoreBenchCandidate(ATeam^.Players[I], ATargetPos, AIsEmergency);
    if Score > BestScore then
    begin
      BestScore := Score;
      Result := Byte(I);
    end;
  end;
end;

class function TMatchAIEngine.EvaluateSubstitutions(AMatch: TMatchState;
  ASide: TTeamSide; out AOutSlot, AInSlot: Byte): Boolean;
var
  Team, Opp: PMatchTeamState;
  I, GoalDiff: Integer;
  PS: TMatchPlayerState;
  Urgency, BestUrgency: Double;
  BestOut, CandidateIn, GKSlot: Byte;
  IsEmergency: Boolean;
begin
  Result := False;
  AOutSlot := 0;
  AInSlot := 0;

  Team := AMatch.GetTeam(ASide);
  Opp := AMatch.GetOpponent(ASide);

  if Team^.Stats.SubstitutionsUsed >= MAX_SUBSTITUTIONS then
    Exit;

  // 1. Priority Emergency: Severe injury on pitch
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    PS := Team^.Players[I];
    if (PS.Player <> nil) and PS.OnPitch and (not PS.IsSentOff) and
       (PS.Injury = isSevere) then
    begin
      CandidateIn := FindBestBenchReplacement(Team, PS.AssignedPos, True);
      if CandidateIn > 0 then
      begin
        AOutSlot := Byte(I);
        AInSlot := CandidateIn;
        Exit(True);
      end;
    end;
  end;

  // 2. Priority Emergency: Goalkeeper sent off — bring on backup GK if available
  GKSlot := Byte(Team^.GetGoalkeeperSlot);
  if (GKSlot = 0) or (not Team^.Players[GKSlot].CanPlay) or
     (Team^.Players[GKSlot].AssignedPos <> posGK) then
  begin
    CandidateIn := FindBestBenchReplacement(Team, posGK, False);
    if CandidateIn > 0 then
    begin
      // Sacrifice the most fatigued outfielder to restore a goalkeeper
      BestOut := 0;
      BestUrgency := 999.0;
      for I := 1 to TOTAL_MATCHDAY_SLOTS do
      begin
        if Team^.Players[I].CanPlay and (Team^.Players[I].AssignedPos <> posGK) then
        begin
          if Team^.Players[I].Stamina < BestUrgency then
          begin
            BestUrgency := Team^.Players[I].Stamina;
            BestOut := Byte(I);
          end;
        end;
      end;

      if BestOut > 0 then
      begin
        AOutSlot := BestOut;
        AInSlot := CandidateIn;
        Exit(True);
      end;
    end;
  end;

  // 3. Proactive Substitutions (typically from 55' onward unless knocked)
  if AMatch.CurrentMinute < 52 then
    Exit;

  // Pace substitutions across the second half to avoid burning all subs at 55'
  if (AMatch.CurrentMinute < 65) and (Team^.Stats.SubstitutionsUsed >= 1) then
    Exit;
  if (AMatch.CurrentMinute < 76) and (Team^.Stats.SubstitutionsUsed >= 2) then
    Exit;

  GoalDiff := Integer(Team^.Stats.Goals) - Integer(Opp^.Stats.Goals);
  BestOut := 0;
  BestUrgency := 28.0; // Minimum threshold to trigger a proactive sub

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    PS := Team^.Players[I];
    if (not PS.CanPlay) or (PS.AssignedPos = posGK) then
      Continue;

    Urgency := 0.0;

    // Knock / minor injury
    if PS.Injury <> isNone then
      Urgency := Urgency + 35.0;

    // Fatigue urgency curve
    if PS.Stamina < STAMINA_CRITICAL_MIN then
      Urgency := Urgency + 48.0
    else if PS.Stamina < STAMINA_INJURY_RISK then
      Urgency := Urgency + 34.0
    else if PS.Stamina < STAMINA_DROP_THRESHOLD then
      Urgency := Urgency + ((STAMINA_DROP_THRESHOLD - PS.Stamina) * 1.15);

    // Booking risk (avoid 2nd yellow)
    if (PS.YellowCards >= 1) and (PS.FoulsCommitted >= 2) then
      Urgency := Urgency + 22.0;

    // Underperforming player in the second half
    if (AMatch.CurrentMinute >= 60) and PS.IsRated and (PS.Rating <= 5.7) then
      Urgency := Urgency + ((6.0 - PS.Rating) * 28.0);

    // Trailing teams look for fresh legs slightly earlier
    if GoalDiff < 0 then
      Urgency := Urgency + 6.0;

    if Urgency > BestUrgency then
    begin
      IsEmergency := PS.Injury <> isNone;
      CandidateIn := FindBestBenchReplacement(Team, PS.AssignedPos, IsEmergency);
      if CandidateIn > 0 then
      begin
        BestUrgency := Urgency;
        BestOut := Byte(I);
        AInSlot := CandidateIn;
      end;
    end;
  end;

  if (BestOut > 0) and (AInSlot > 0) then
  begin
    AOutSlot := BestOut;
    Result := True;
  end;
end;

class function TMatchAIEngine.EvaluateTacticalAdjustments(AMatch: TMatchState;
  ASide: TTeamSide): Boolean;
var
  Team, Opp: PMatchTeamState;
  T: TClubTactics;
  GoalDiff, OnPitch: Integer;
  AvgStam: Single;
  Min: Byte;
  OldMent: TTacticMentality;
  OldTempo: TTacticTempo;
  OldPress: TTacticPressing;
  OldPass: TTacticPassing;
  OldLine: TDefenseLine;
  OldCounter, OldOffside: Boolean;
begin
  Result := False;
  Team := AMatch.GetTeam(ASide);
  Opp := AMatch.GetOpponent(ASide);
  if (Team = nil) or (Team^.Tactics = nil) then
    Exit;

  T := Team^.Tactics;
  Min := AMatch.CurrentMinute;
  GoalDiff := Integer(Team^.Stats.Goals) - Integer(Opp^.Stats.Goals);
  OnPitch := Team^.GetOnPitchCount;
  AvgStam := GetOnPitchAvgStamina(Team);

  OldMent := T.Mentality;
  OldTempo := T.Tempo;
  OldPress := T.Pressing;
  OldPass := T.PassingStyle;
  OldLine := T.DefenseLine;
  OldCounter := T.CounterPress;
  OldOffside := T.OffsideTrap;

  // 1. Red Card Disadvantage: compact block unless chasing late
  if OnPitch < STARTING_XI_COUNT then
  begin
    T.OffsideTrap := False;
    if (GoalDiff >= 0) or (Min < 70) then
    begin
      T.Pressing := Low(TTacticPressing);
      T.DefenseLine := Low(TDefenseLine);
      T.CounterPress := False;
      if GoalDiff >= 0 then
        T.Mentality := StepMentality(T.Mentality, -1);
    end;
  end;

  // 2. Chasing the Match
  if (GoalDiff < 0) and (Min >= 58) then
  begin
    if (Min >= 76) or (GoalDiff <= -2) then
    begin
      T.Mentality := High(TTacticMentality);
      T.Tempo := High(TTacticTempo);
      T.Pressing := High(TTacticPressing);
      T.DefenseLine := High(TDefenseLine);
      T.PassingStyle := High(TTacticPassing);
      T.CounterPress := True;
    end
    else
    begin
      T.Mentality := StepMentality(T.Mentality, 1);
      T.Tempo := StepTempo(T.Tempo, 1);
      T.Pressing := StepPressing(T.Pressing, 1);
    end;
  end
  // 3. Protecting a Lead Late
  else if (GoalDiff >= 1) and (Min >= 70) then
  begin
    if (GoalDiff = 1) and (Min >= 78) then
    begin
      T.Mentality := Low(TTacticMentality);
      T.Tempo := Low(TTacticTempo);
      T.Pressing := Low(TTacticPressing);
      T.DefenseLine := Low(TDefenseLine);
      T.CounterPress := False;
      T.OffsideTrap := False;
    end
    else if GoalDiff >= 2 then
    begin
      T.Mentality := tmBalanced;
      T.Tempo := Low(TTacticTempo);
      T.Pressing := tpMidBlock;
      T.CounterPress := False;
    end;
  end;

  // 4. Squad Fatigue Protection (prevents late-game collapses and muscle tears)
  if (AvgStam < STAMINA_DROP_THRESHOLD) and (GoalDiff >= 0) then
  begin
    T.Tempo := StepTempo(T.Tempo, -1);
    T.Pressing := StepPressing(T.Pressing, -1);
    T.CounterPress := False;
  end;

  Result := (T.Mentality <> OldMent) or
            (T.Tempo <> OldTempo) or
            (T.Pressing <> OldPress) or
            (T.PassingStyle <> OldPass) or
            (T.DefenseLine <> OldLine) or
            (T.CounterPress <> OldCounter) or
            (T.OffsideTrap <> OldOffside);
end;

class procedure TMatchAIEngine.AutoSelectMatchdaySquad(AClub: TClub);
var
  FormDef: TFormationDef;
  Used: array of Boolean;
  I, PIdx, BestIdx, SquadCount: Integer;
  TargetPos: TPlayerPosition;
  P: TPlayer;
  Score, BestScore: Double;
  HasBenchGK: Boolean;
begin
  if (AClub = nil) or (AClub.Tactics = nil) then
    Exit;

  SquadCount := AClub.Squad.Count;
  if SquadCount = 0 then
    Exit;

  if not ConfigManager.FindFormation(AClub.Tactics.FormationId, FormDef) then
    Exit;

  AClub.Tactics.ClearSlots;
  AClub.Tactics.ApplyFormationDefaults(FormDef);

  SetLength(Used, SquadCount);
  for I := 0 to SquadCount - 1 do
    Used[I] := False;

  // 1. Fill Starting XI (Slots 1..11) by best positional & readiness score
  for I := 1 to STARTING_XI_COUNT do
  begin
    TargetPos := FormDef.Slots[I].Position;
    BestIdx := -1;
    BestScore := -1e9;

    for PIdx := 0 to SquadCount - 1 do
    begin
      if Used[PIdx] then
        Continue;

      P := AClub.Squad[PIdx];
      if (P = nil) or (not P.IsAvailableForMatch) then
        Continue;

      Score := (P.GetOverallRating * 1.20) + (P.Condition * 0.55) + (P.Morale * 0.10);

      if P.Position = TargetPos then
        Score := Score + 45.0
      else if (TargetPos = posGK) or (P.Position = posGK) then
        Score := Score - 120.0
      else if Abs(Ord(P.Position) - Ord(TargetPos)) <= 2 then
        Score := Score + 15.0;

      if Score > BestScore then
      begin
        BestScore := Score;
        BestIdx := PIdx;
      end;
    end;

    if BestIdx >= 0 then
    begin
      Used[BestIdx] := True;
      AClub.Tactics.Slots[I].PlayerId := AClub.Squad[BestIdx].Id;
      AClub.Tactics.Slots[I].RoleName := FormDef.Slots[I].DefaultRole;
    end;
  end;

  // 2. Fill Substitutes Bench (Slots 12..18): prioritize 1 backup GK + best outfielders
  HasBenchGK := False;
  for I := STARTING_XI_COUNT + 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    BestIdx := -1;
    BestScore := -1e9;

    for PIdx := 0 to SquadCount - 1 do
    begin
      if Used[PIdx] then
        Continue;

      P := AClub.Squad[PIdx];
      if (P = nil) or (not P.IsAvailableForMatch) then
        Continue;

      Score := (P.GetOverallRating * 1.10) + (P.Condition * 0.45);
      if (not HasBenchGK) and (P.Position = posGK) then
        Score := Score + 60.0
      else if HasBenchGK and (P.Position = posGK) then
        Score := Score - 50.0;

      if Score > BestScore then
      begin
        BestScore := Score;
        BestIdx := PIdx;
      end;
    end;

    if BestIdx >= 0 then
    begin
      Used[BestIdx] := True;
      if AClub.Squad[BestIdx].Position = posGK then
        HasBenchGK := True;
      AClub.Tactics.Slots[I].PlayerId := AClub.Squad[BestIdx].Id;
      AClub.Tactics.Slots[I].RoleName := '';
    end;
  end;
end;

class function TMatchAIEngine.EvaluateInMatch(AMatch: TMatchState;
  ASide: TTeamSide; AForceCheck: Boolean): TMatchAIDecision;
var
  Team: PMatchTeamState;
  OutSlot, InSlot: Byte;
  POut, PIn: TPlayer;
begin
  Result.Clear(ASide);
  if AMatch = nil then
    Exit;

  Team := AMatch.GetTeam(ASide);
  if (Team = nil) or (Team^.Club = nil) then
    Exit;

  // Do not override the human manager's live decisions
  if Team^.Club.IsUserClub then
    Exit;

  // 1. Evaluate Substitutions (always check if forced or every 3 minutes)
  if AForceCheck or ((AMatch.CurrentMinute mod 3) = 0) then
  begin
    if EvaluateSubstitutions(AMatch, ASide, OutSlot, InSlot) then
    begin
      POut := Team^.Players[OutSlot].Player;
      PIn := Team^.Players[InSlot].Player;
      if AMatch.PerformSubstitution(ASide, OutSlot, InSlot) then
      begin
        Result.SubMade := True;
        Result.SubOutSlot := OutSlot;
        Result.SubInSlot := InSlot;
        Result.Commentary := TCommentaryBuilder.BuildSubstitution(Team^.Club, POut, PIn);
      end;
    end;
  end;

  // 2. Evaluate Tactical Shifts (on forced check or every 6 minutes)
  if AForceCheck or ((AMatch.CurrentMinute >= 30) and ((AMatch.CurrentMinute mod 6) = 0)) then
    Result.TacticsChanged := EvaluateTacticalAdjustments(AMatch, ASide);
end;

class function TMatchAIEngine.DecideOnBallAction(AMatch: TMatchState;
  AAttSide: TTeamSide; ACarrierSlot, AAttackZone: Byte;
  const AAttDensity, ADefDensity: TZoneDensityMap): TMatchAIAction;
var
  Team: PMatchTeamState;
  T: TClubTactics;
  P: TPlayer;
  Row: Byte;
  ZoneCtrl, ShootWeight, CrossWeight, DribbleWeight, DirectWeight, PassWeight: Double;
  TotalW, Roll: Double;
begin
  Team := AMatch.GetTeam(AAttSide);
  if (Team = nil) or (Team^.Tactics = nil) or
     (ACarrierSlot = 0) or (Team^.Players[ACarrierSlot].Player = nil) then
    Exit(aiActPass);

  T := Team^.Tactics;
  P := Team^.Players[ACarrierSlot].Player;
  Row := ZoneRow(AAttackZone);
  ZoneCtrl := CalcZoneControlFactor(AAttDensity, ADefDensity, AAttackZone);

  // Own Penalty Box under heavy pressure -> safety clearance
  if (Row = 0) and (ZoneCtrl < 0.78) and (RandUnit < 0.45) then
    Exit(aiActClear);

  // Goalkeeper almost always distributes via pass or direct kick
  if Team^.Players[ACarrierSlot].AssignedPos = posGK then
  begin
    if (T.PassingStyle = High(TTacticPassing)) or (ZoneCtrl < 0.85) then
      Exit(aiActDirectPass)
    else
      Exit(aiActPass);
  end;

  ShootWeight := 0.0;
  CrossWeight := 0.0;
  DribbleWeight := 14.0 + (P.Attr.Dribbling * 0.75);
  DirectWeight := 10.0;
  PassWeight := 48.0 + (P.Attr.Passing * 0.65);

  // Shooting appetite scales strongly with zone proximity and finishing quality
  if IsShootingZone(AAttackZone) then
  begin
    ShootWeight := (GetZoneShotModifier(AAttackZone) * 58.0) +
                   (P.Attr.Finishing * 1.40);
    if AAttackZone = ZONE_OPP_BOX_CENTER then
      ShootWeight := ShootWeight * 1.65
    else if AAttackZone = ZONE_14 then
      ShootWeight := ShootWeight * 0.85;
  end;

  // Crossing appetite from wide final-third / wide box channels
  if (Row >= 4) and IsWingZone(AAttackZone) then
    CrossWeight := 34.0 + (P.Attr.Passing * 0.80);

  // Tactical lever modulation
  if T.PassingStyle = tpsShort then
  begin
    PassWeight := PassWeight * 1.35;
    DirectWeight := DirectWeight * 0.35;
  end
  else if T.PassingStyle = High(TTacticPassing) then
  begin
    DirectWeight := DirectWeight * 2.60;
    PassWeight := PassWeight * 0.75;
  end;

  if Ord(T.Mentality) > Ord(tmBalanced) then
  begin
    ShootWeight := ShootWeight * 1.18;
    DribbleWeight := DribbleWeight * 1.12;
  end
  else if Ord(T.Mentality) < Ord(tmBalanced) then
  begin
    PassWeight := PassWeight * 1.15;
    DribbleWeight := DribbleWeight * 0.80;
  end;

  if Ord(T.Width) > Ord(twStandard) then
    CrossWeight := CrossWeight * 1.28;

  // Inside the opponent box, favor decisive finishing/crossing over lateral recycling
  if Row = 5 then
  begin
    PassWeight := PassWeight * 0.55;
    DirectWeight := 0.0;
  end;

  TotalW := ShootWeight + CrossWeight + DribbleWeight + DirectWeight + PassWeight;
  if TotalW <= 0.0 then
    Exit(aiActPass);

  Roll := RandUnit * TotalW;

  if Roll < ShootWeight then
    Result := aiActShoot
  else if Roll < (ShootWeight + CrossWeight) then
    Result := aiActCross
  else if Roll < (ShootWeight + CrossWeight + DribbleWeight) then
    Result := aiActDribble
  else if Roll < (ShootWeight + CrossWeight + DribbleWeight + DirectWeight) then
    Result := aiActDirectPass
  else
    Result := aiActPass;
end;

end.
