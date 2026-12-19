unit uMatchRatingEngine;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG, uConfigManager,
  uModelPlayer, uModelMatch;

type
  { UI color-coding & performance classification for 1.0..10.0 match ratings }
  TRatingTier = (rtUnrated, rtPoor, rtBelowAvg, rtAverage, rtGood, rtGreat, rtElite);

  { Stack-allocated Man of the Match snapshot (zero heap allocation) }
  TMOTMResult = record
    Side: TTeamSide;
    SlotIndex: Byte;
    PlayerId: Integer;
    PlayerName: string;
    Rating: Single;
    Goals: Byte;
    Assists: Byte;
    Saves: Byte;

    procedure Clear; inline;
  end;

  { Stack-allocated post-match rating & discipline summary }
  TMatchRatingSummary = record
    HomeAvgRating: Single;
    AwayAvgRating: Single;
    MOTM: TMOTMResult;

    procedure Clear; inline;
  end;

  { High-efficiency Match Rating & Post-Match Progression Engine.
    Calculates normalized 1.0..10.0 player ratings from match events/stats,
    determines Man of the Match, and commits post-match stats, form, fitness,
    morale, and suspensions back to master TPlayer entities. }
  TMatchRatingEngine = class
  private
    class function IsDefensiveSlot(ATeam: PMatchTeamState; ASlotIndex: Byte): Boolean; inline;
    class function ComputePlayerRating(AMatch: TMatchState; ATeam, AOpp: PMatchTeamState;
      ASlotIndex: Byte): Single;
    class procedure UpdateTeamRatings(AMatch: TMatchState; ASide: TTeamSide;
      AIsFinal: Boolean);
    class procedure AppendFormChar(APlayer: TPlayer; AResultChar: Char); inline;
    class procedure ApplyTeamPostMatch(AMatch: TMatchState; ASide: TTeamSide;
      AMOTMPlayerId: Integer);
  public
    // Rating Classification
    class function GetRatingTier(ARating: Single; AIsRated: Boolean = True): TRatingTier; inline;

    // Live & Full-Time Rating Evaluation
    class procedure RecalculateLiveRatings(AMatch: TMatchState);
    class function FinalizeMatchRatings(AMatch: TMatchState): TMatchRatingSummary;

    // Team & Award Queries
    class function GetTeamAverageRating(ATeam: PMatchTeamState): Single;
    class function SelectManOfTheMatch(AMatch: TMatchState): TMOTMResult;

    { Commits final match stats, season averages, form string, fatigue,
      sharpness, morale shifts, and card suspensions to master TPlayer objects. }
    class procedure CommitPostMatchToPlayers(AMatch: TMatchState;
      const ASummary: TMatchRatingSummary);
  end;

implementation

const
  RATING_MIN = 3.0;
  RATING_MAX = 10.0;
  YELLOW_SUSPENSION_THRESHOLD = 5;

{ TMOTMResult }

procedure TMOTMResult.Clear;
begin
  Side := tsHome;
  SlotIndex := 0;
  PlayerId := 0;
  PlayerName := '';
  Rating := 0.0;
  Goals := 0;
  Assists := 0;
  Saves := 0;
end;

{ TMatchRatingSummary }

procedure TMatchRatingSummary.Clear;
begin
  HomeAvgRating := RATING_BASE;
  AwayAvgRating := RATING_BASE;
  MOTM.Clear;
end;

{ TMatchRatingEngine }

class function TMatchRatingEngine.IsDefensiveSlot(ATeam: PMatchTeamState;
  ASlotIndex: Byte): Boolean;
begin
  if (ASlotIndex >= 1) and (ASlotIndex <= STARTING_XI_COUNT) then
    Result := ATeam^.Formation.Slots[ASlotIndex].BaseZone <= 6
  else
    Result := (ATeam^.Players[ASlotIndex].AssignedPos = posGK) or
              ((ATeam^.Players[ASlotIndex].TacklesWon + ATeam^.Players[ASlotIndex].Interceptions) >= 2);
end;

class function TMatchRatingEngine.GetRatingTier(ARating: Single;
  AIsRated: Boolean): TRatingTier;
begin
  if not AIsRated then
    Exit(rtUnrated);

  if ARating >= 8.5 then
    Result := rtElite
  else if ARating >= 7.6 then
    Result := rtGreat
  else if ARating >= 6.8 then
    Result := rtGood
  else if ARating >= 6.0 then
    Result := rtAverage
  else if ARating >= 5.2 then
    Result := rtBelowAvg
  else
    Result := rtPoor;
end;

class function TMatchRatingEngine.ComputePlayerRating(AMatch: TMatchState;
  ATeam, AOpp: PMatchTeamState; ASlotIndex: Byte): Single;
var
  PS: TMatchPlayerState;
  Mins: Byte;
  Score, ResultBonus: Double;
  GoalsConceded, GoalDiff: Integer;
  IsGK, IsDef: Boolean;
begin
  PS := ATeam^.Players[ASlotIndex];
  if PS.Player = nil then
    Exit(RATING_BASE);

  Mins := PS.GetMinutesPlayed(AMatch.CurrentMinute);
  if Mins = 0 then
    Exit(RATING_BASE);

  GoalsConceded := AOpp^.Stats.Goals;
  GoalDiff := Integer(ATeam^.Stats.Goals) - GoalsConceded;
  IsGK := PS.AssignedPos = posGK;
  IsDef := (not IsGK) and IsDefensiveSlot(ATeam, ASlotIndex);

  // Start from neutral base and accumulate objective match contributions
  Score := RATING_BASE;

  if IsGK then
  begin
    Score := Score
      + (PS.Saves * 0.34)
      + (PS.Assists * 0.90)
      - (GoalsConceded * 0.32)
      - (PS.ErrorsLeadingToGoal * 1.15);

    if (GoalsConceded = 0) and (Mins >= 60) then
      Score := Score + 0.55;
  end
  else
  begin
    Score := Score
      + (PS.Goals * 1.05)
      + (PS.Assists * 0.65)
      + (PS.KeyPasses * 0.24)
      + (PS.ShotsOnTarget * 0.14)
      + (PS.DribblesWon * 0.15)
      + (PS.TacklesWon * 0.18)
      + (PS.Interceptions * 0.16)
      - (PS.ErrorsLeadingToGoal * 1.05);

    // Slight penalty for wasteful off-target shooting volume
    if PS.Shots > (PS.ShotsOnTarget + 2) then
      Score := Score - ((PS.Shots - PS.ShotsOnTarget - 2) * 0.08);

    // Defensive clean sheet credit & heavy defeat penalty
    if IsDef then
    begin
      if (GoalsConceded = 0) and (Mins >= 60) then
        Score := Score + 0.45
      else if GoalsConceded >= 3 then
        Score := Score - ((GoalsConceded - 2) * 0.22);
    end;
  end;

  // Discipline penalties
  Score := Score - (PS.FoulsCommitted * 0.08);
  if PS.YellowCards > 0 then
    Score := Score - (PS.YellowCards * 0.25);
  if PS.RedCard then
    Score := Score - 1.50;

  // Team result context (scaled down for late substitutes)
  if GoalDiff > 0 then
    ResultBonus := 0.25
  else if GoalDiff < 0 then
    ResultBonus := -0.20
  else
    ResultBonus := 0.05;

  if Mins < 45 then
    ResultBonus := ResultBonus * 0.5;
  Score := Score + ResultBonus;

  // Blend 70% objective stat score with 30% live event-accumulated rating for smooth variance
  Score := (Score * 0.70) + (PS.Rating * 0.30);

  // Quantize to 1 decimal place inside [RATING_MIN, RATING_MAX]
  Score := ClampFloat(Score, RATING_MIN, RATING_MAX);
  Result := Single(Round(Score * 10.0) * 0.1);
end;

class procedure TMatchRatingEngine.UpdateTeamRatings(AMatch: TMatchState;
  ASide: TTeamSide; AIsFinal: Boolean);
var
  Team, Opp: PMatchTeamState;
  I: Integer;
  Mins, UnratedCut: Byte;
begin
  Team := AMatch.GetTeam(ASide);
  Opp := AMatch.GetOpponent(ASide);
  UnratedCut := ConfigManager.MatchBalance.UnratedSubMinute;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if Team^.Players[I].Player = nil then
      Continue;

    Mins := Team^.Players[I].GetMinutesPlayed(AMatch.CurrentMinute);
    if Mins = 0 then
    begin
      Team^.Players[I].IsRated := False;
      Continue;
    end;

    // Late substitutes with minimal pitch time remain unrated unless they register a major stat
    if AIsFinal and (Team^.Players[I].MinuteIn >= UnratedCut) and
       (Team^.Players[I].Goals = 0) and (Team^.Players[I].Assists = 0) and
       (not Team^.Players[I].RedCard) then
    begin
      Team^.Players[I].IsRated := False;
      Team^.Players[I].Rating := RATING_BASE;
      Continue;
    end;

    Team^.Players[I].IsRated := True;
    Team^.Players[I].Rating := ComputePlayerRating(AMatch, Team, Opp, Byte(I));
  end;
end;

class procedure TMatchRatingEngine.RecalculateLiveRatings(AMatch: TMatchState);
begin
  if AMatch = nil then
    Exit;

  UpdateTeamRatings(AMatch, tsHome, False);
  UpdateTeamRatings(AMatch, tsAway, False);
end;

class function TMatchRatingEngine.GetTeamAverageRating(
  ATeam: PMatchTeamState): Single;
var
  I, Count: Integer;
  Total: Double;
begin
  if ATeam = nil then
    Exit(RATING_BASE);

  Count := 0;
  Total := 0.0;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    if (ATeam^.Players[I].Player <> nil) and ATeam^.Players[I].IsRated then
    begin
      Total := Total + ATeam^.Players[I].Rating;
      Inc(Count);
    end;
  end;

  if Count = 0 then
    Result := RATING_BASE
  else
    Result := Single(Round((Total / Count) * 10.0) * 0.1);
end;

class function TMatchRatingEngine.SelectManOfTheMatch(
  AMatch: TMatchState): TMOTMResult;
  procedure EvaluateTeam(ATeam, AOpp: PMatchTeamState; var ABest: TMOTMResult;
    var ABestScore: Double);
  var
    I: Integer;
    PS: TMatchPlayerState;
    TieScore: Double;
  begin
    for I := 1 to TOTAL_MATCHDAY_SLOTS do
    begin
      PS := ATeam^.Players[I];
      if (PS.Player = nil) or (not PS.IsRated) or PS.RedCard then
        Continue;

      // Primary: Rating; Tie-breakers: Goals, Assists, Winning side
      TieScore := (PS.Rating * 100.0) +
                  (PS.Goals * 6.0) +
                  (PS.Assists * 3.5) +
                  (PS.Saves * 1.2);
      if ATeam^.Stats.Goals > AOpp^.Stats.Goals then
        TieScore := TieScore + 2.0;

      if TieScore > ABestScore then
      begin
        ABestScore := TieScore;
        ABest.Side := ATeam^.Side;
        ABest.SlotIndex := Byte(I);
        ABest.PlayerId := PS.Player.Id;
        ABest.PlayerName := PS.Player.GetFullName;
        ABest.Rating := PS.Rating;
        ABest.Goals := PS.Goals;
        ABest.Assists := PS.Assists;
        ABest.Saves := PS.Saves;
      end;
    end;
  end;
var
  BestScore: Double;
begin
  Result.Clear;
  if AMatch = nil then
    Exit;

  BestScore := -1.0;
  EvaluateTeam(@AMatch.Home, @AMatch.Away, Result, BestScore);
  EvaluateTeam(@AMatch.Away, @AMatch.Home, Result, BestScore);
end;

class function TMatchRatingEngine.FinalizeMatchRatings(
  AMatch: TMatchState): TMatchRatingSummary;
begin
  Result.Clear;
  if AMatch = nil then
    Exit;

  UpdateTeamRatings(AMatch, tsHome, True);
  UpdateTeamRatings(AMatch, tsAway, True);

  Result.HomeAvgRating := GetTeamAverageRating(@AMatch.Home);
  Result.AwayAvgRating := GetTeamAverageRating(@AMatch.Away);
  Result.MOTM := SelectManOfTheMatch(AMatch);
end;

class procedure TMatchRatingEngine.AppendFormChar(APlayer: TPlayer;
  AResultChar: Char);
var
  S: string;
begin
  S := APlayer.FormLast5 + AResultChar;
  if Length(S) > 5 then
    S := Copy(S, Length(S) - 4, 5);
  APlayer.FormLast5 := S;
end;

class procedure TMatchRatingEngine.ApplyTeamPostMatch(AMatch: TMatchState;
  ASide: TTeamSide; AMOTMPlayerId: Integer);
var
  Team, Opp: PMatchTeamState;
  I, MoraleDelta, PrevApps: Integer;
  Mins: Byte;
  PS: TMatchPlayerState;
  P: TPlayer;
  ResChar: Char;
begin
  Team := AMatch.GetTeam(ASide);
  Opp := AMatch.GetOpponent(ASide);

  if Team^.Stats.Goals > Opp^.Stats.Goals then
    ResChar := 'W'
  else if Team^.Stats.Goals < Opp^.Stats.Goals then
    ResChar := 'L'
  else
    ResChar := 'D';

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    PS := Team^.Players[I];
    P := PS.Player;
    if P = nil then
      Continue;

    Mins := PS.GetMinutesPlayed(AMatch.CurrentMinute);
    if Mins = 0 then
      Continue;

    // 1. Season Counting Stats & Running Average Rating
    PrevApps := P.AppearancesSeason;
    Inc(P.AppearancesSeason);
    Inc(P.GoalsSeason, PS.Goals);
    Inc(P.AssistsSeason, PS.Assists);
    Inc(P.YellowCardsSeason, PS.YellowCards);
    if PS.RedCard then
      Inc(P.RedCardsSeason);

    if PS.IsRated then
    begin
      if PrevApps <= 0 then
        P.AvgRatingSeason := PS.Rating
      else
        P.AvgRatingSeason := Single(
          ((P.AvgRatingSeason * PrevApps) + PS.Rating) / P.AppearancesSeason
        );
    end;

    // 2. Fitness, Match Sharpness & Recent Form
    P.Condition := Single(ClampFloat(PS.Stamina, 10.0, 100.0));
    P.MatchSharpness := Byte(ClampInt(Integer(P.MatchSharpness) + (Mins div 12), 0, 100));
    AppendFormChar(P, ResChar);

    // 3. Morale Shift (Team Result + Individual Performance + MOTM)
    if ResChar = 'W' then
      MoraleDelta := 4
    else if ResChar = 'L' then
      MoraleDelta := -4
    else
      MoraleDelta := 0;

    if PS.IsRated then
    begin
      if PS.Rating >= 7.8 then
        Inc(MoraleDelta, 4)
      else if PS.Rating >= 7.0 then
        Inc(MoraleDelta, 2)
      else if PS.Rating <= 5.4 then
        Dec(MoraleDelta, 4);
    end;

    if P.Id = AMOTMPlayerId then
      Inc(MoraleDelta, 4);

    P.Morale := Byte(ClampInt(Integer(P.Morale) + MoraleDelta, 0, 100));

    // 4. Suspensions (Red Card or 5-Yellow Accumulation)
    if PS.RedCard then
    begin
      if PS.YellowCards >= 2 then
        Inc(P.SuspensionMatches, 1)
      else
        Inc(P.SuspensionMatches, 2);
    end
    else if (PS.YellowCards > 0) and
            ((P.YellowCardsSeason mod YELLOW_SUSPENSION_THRESHOLD) = 0) then
    begin
      Inc(P.SuspensionMatches, 1);
    end;

    // 5. Post-Match Injury Persistence
    if PS.Injury <> isNone then
    begin
      if PS.Injury = isSevere then
      begin
        P.InjuryDays := SmallInt(GameRNG.RandRangeInt(18, 45));
        P.InjuryType := 'Hamstring Tear';
      end
      else
      begin
        P.InjuryDays := SmallInt(GameRNG.RandRangeInt(4, 12));
        P.InjuryType := 'Minor Muscle Strain';
      end;
    end;
  end;
end;

class procedure TMatchRatingEngine.CommitPostMatchToPlayers(AMatch: TMatchState;
  const ASummary: TMatchRatingSummary);
begin
  if AMatch = nil then
    Exit;

  ApplyTeamPostMatch(AMatch, tsHome, ASummary.MOTM.PlayerId);
  ApplyTeamPostMatch(AMatch, tsAway, ASummary.MOTM.PlayerId);
end;

end.

