unit uLeagueTableEngine;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelClub, uModelLeague, uModelFixture,
  uGameState;

type
  { Table position classification for UI row highlighting and board evaluation }
  TTableZoneStatus = (
    tzNormal,
    tzChampion,
    tzPromotion,
    tzRelegation
  );

  { Metric selector for league-wide individual leaderboards }
  TLeaguePlayerStatType = (
    lpsGoals,
    lpsAssists,
    lpsAvgRating
  );

  { Lightweight value-type row for League Top Scorers / Assists / Ratings UI }
  TLeagueLeaderEntry = record
    PlayerId: Integer;
    ClubId: Integer;
    PlayerName: string;
    ClubShortName: string;
    Appearances: SmallInt;
    Goals: SmallInt;
    Assists: SmallInt;
    AvgRating: Single;
    SortValue: Double;
  end;

  TLeagueLeaderArray = array of TLeagueLeaderEntry;
  TClubIdArray = array of Integer;

  { High-efficiency League Standings, Form, and Season Leaderboard Engine.
    Uses O(1) direct club-to-row indexing for bulk rebuilds and bounded Top-K
    insertion passes for player leaderboards with minimal heap allocations. }
  TLeagueTableEngine = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class function FindStandingIndex(ALeague: TLeague; AClubId: Integer): Integer; inline;
    class procedure ApplyResultToRow(ALeague: TLeague; ARowIdx: Integer;
      AGoalsFor, AGoalsAgainst: Byte); inline;
  public
    // Standings Updates & Full Rebuilds
    class procedure ApplyFixtureResult(AFixture: TFixture;
      AState: TGameState = nil);
    class procedure RebuildLeagueStandings(ALeague: TLeague;
      ASeasonYear: Integer; AState: TGameState = nil);
    class procedure RebuildAllStandings(AState: TGameState = nil);

    // Table Position, Zone & Gap Queries
    class function GetClubRank(ALeague: TLeague; AClubId: Integer): Byte;
    class function GetClubPoints(ALeague: TLeague; AClubId: Integer): SmallInt;
    class function GetClubGoalDifference(ALeague: TLeague; AClubId: Integer): SmallInt;
    class function GetClubMatchesPlayed(ALeague: TLeague; AClubId: Integer): Byte;
    class function GetTableZoneStatus(ALeague: TLeague; ARank: Byte): TTableZoneStatus; inline;
    class function GetPointsGapToRank(ALeague: TLeague; AClubId: Integer;
      ATargetRank: Byte): SmallInt;

    // Recent League Form (e.g. 'WWDLW', oldest -> newest)
    class function GetClubRecentForm(AClubId: Integer; AMaxMatches: Byte = 5;
      AState: TGameState = nil): string;

    // Season Completion, Promotion/Relegation & Prize Money
    class function IsLeagueSeasonComplete(ALeagueId: Integer;
      AState: TGameState = nil): Boolean;
    class function GetPromotedClubs(ALeague: TLeague): TClubIdArray;
    class function GetRelegatedClubs(ALeague: TLeague): TClubIdArray;
    class function CalcPositionPrizeMoney(ALeague: TLeague; ARank: Byte): Int64;

    // Leaderboards & Season Archive Builder
    class function GetLeagueLeaders(ALeagueId: Integer;
      AStatType: TLeaguePlayerStatType; ALimit: Integer = 10;
      AMinAppearances: SmallInt = 1; AState: TGameState = nil): TLeagueLeaderArray;
    class function GetLeagueTopScorer(ALeagueId: Integer;
      out APlayerId: Integer; out AGoals: SmallInt;
      AState: TGameState = nil): Boolean;
    class function BuildSeasonHistoryEntry(ALeague: TLeague;
      AState: TGameState = nil): TSeasonHistory;
  end;

implementation

const
  POINTS_FOR_WIN  = 3;
  POINTS_FOR_DRAW = 1;
  MAX_DIRECT_CLUB_ID = 65535;

{ TLeagueTableEngine }

class function TLeagueTableEngine.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

class function TLeagueTableEngine.FindStandingIndex(ALeague: TLeague;
  AClubId: Integer): Integer;
var
  I: Integer;
begin
  if (ALeague = nil) or (AClubId <= 0) then
    Exit(-1);

  for I := 0 to High(ALeague.Standings) do
    if ALeague.Standings[I].ClubId = AClubId then
      Exit(I);

  Result := -1;
end;

class procedure TLeagueTableEngine.ApplyResultToRow(ALeague: TLeague;
  ARowIdx: Integer; AGoalsFor, AGoalsAgainst: Byte);
begin
  Inc(ALeague.Standings[ARowIdx].Played);
  Inc(ALeague.Standings[ARowIdx].GoalsFor, AGoalsFor);
  Inc(ALeague.Standings[ARowIdx].GoalsAgainst, AGoalsAgainst);

  if AGoalsFor > AGoalsAgainst then
  begin
    Inc(ALeague.Standings[ARowIdx].Won);
    Inc(ALeague.Standings[ARowIdx].Points, POINTS_FOR_WIN);
  end
  else if AGoalsFor = AGoalsAgainst then
  begin
    Inc(ALeague.Standings[ARowIdx].Drawn);
    Inc(ALeague.Standings[ARowIdx].Points, POINTS_FOR_DRAW);
  end
  else
  begin
    Inc(ALeague.Standings[ARowIdx].Lost);
  end;
end;

class procedure TLeagueTableEngine.ApplyFixtureResult(AFixture: TFixture;
  AState: TGameState);
var
  State: TGameState;
  L: TLeague;
  HomeIdx, AwayIdx: Integer;
begin
  if (AFixture = nil) or (not AFixture.IsPlayed) then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  L := State.FindLeagueById(AFixture.LeagueId);
  if L = nil then
    Exit;

  if Length(L.Standings) = 0 then
    L.InitStandings(AFixture.SeasonYear);

  HomeIdx := FindStandingIndex(L, AFixture.HomeClubId);
  AwayIdx := FindStandingIndex(L, AFixture.AwayClubId);

  if HomeIdx >= 0 then
    ApplyResultToRow(L, HomeIdx, AFixture.HomeGoals, AFixture.AwayGoals);

  if AwayIdx >= 0 then
    ApplyResultToRow(L, AwayIdx, AFixture.AwayGoals, AFixture.HomeGoals);

  L.SortStandings;
  State.MarkDirty;
end;

class procedure TLeagueTableEngine.RebuildLeagueStandings(ALeague: TLeague;
  ASeasonYear: Integer; AState: TGameState);
var
  State: TGameState;
  ClubToRow: array of SmallInt;
  MaxClubId, I, HIdx, AIdx: Integer;
  CId: Integer;
  F: TFixture;
begin
  if ALeague = nil then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  ALeague.InitStandings(ASeasonYear);
  if Length(ALeague.Standings) = 0 then
    Exit;

  // Build temporary O(1) ClubId -> Standings row lookup table
  MaxClubId := 0;
  for I := 0 to High(ALeague.Standings) do
  begin
    CId := ALeague.Standings[I].ClubId;
    if (CId > MaxClubId) and (CId <= MAX_DIRECT_CLUB_ID) then
      MaxClubId := CId;
  end;

  SetLength(ClubToRow, MaxClubId + 1);
  for I := 0 to MaxClubId do
    ClubToRow[I] := -1;
  for I := 0 to High(ALeague.Standings) do
  begin
    CId := ALeague.Standings[I].ClubId;
    if (CId > 0) and (CId <= MaxClubId) then
      ClubToRow[CId] := SmallInt(I);
  end;

  // Single linear pass over fixtures for this league & season
  for I := 0 to State.Fixtures.Count - 1 do
  begin
    F := State.Fixtures[I];
    if (not F.IsPlayed) or (F.LeagueId <> ALeague.Id) or
       (F.SeasonYear <> ASeasonYear) then
      Continue;

    if (F.HomeClubId > 0) and (F.HomeClubId <= MaxClubId) then
      HIdx := ClubToRow[F.HomeClubId]
    else
      HIdx := FindStandingIndex(ALeague, F.HomeClubId);

    if (F.AwayClubId > 0) and (F.AwayClubId <= MaxClubId) then
      AIdx := ClubToRow[F.AwayClubId]
    else
      AIdx := FindStandingIndex(ALeague, F.AwayClubId);

    if HIdx >= 0 then
      ApplyResultToRow(ALeague, HIdx, F.HomeGoals, F.AwayGoals);
    if AIdx >= 0 then
      ApplyResultToRow(ALeague, AIdx, F.AwayGoals, F.HomeGoals);
  end;

  SetLength(ClubToRow, 0);
  ALeague.SortStandings;
end;

class procedure TLeagueTableEngine.RebuildAllStandings(AState: TGameState);
var
  State: TGameState;
  I: Integer;
begin
  State := ResolveState(AState);
  if State = nil then
    Exit;

  for I := 0 to State.Leagues.Count - 1 do
    RebuildLeagueStandings(State.Leagues[I], State.SeasonYear, State);

  State.MarkDirty;
end;

class function TLeagueTableEngine.GetClubRank(ALeague: TLeague;
  AClubId: Integer): Byte;
var
  Idx: Integer;
begin
  Idx := FindStandingIndex(ALeague, AClubId);
  if Idx >= 0 then
    Result := ALeague.Standings[Idx].Rank
  else
    Result := 0;
end;

class function TLeagueTableEngine.GetClubPoints(ALeague: TLeague;
  AClubId: Integer): SmallInt;
var
  Idx: Integer;
begin
  Idx := FindStandingIndex(ALeague, AClubId);
  if Idx >= 0 then
    Result := ALeague.Standings[Idx].Points
  else
    Result := 0;
end;

class function TLeagueTableEngine.GetClubGoalDifference(ALeague: TLeague;
  AClubId: Integer): SmallInt;
var
  Idx: Integer;
begin
  Idx := FindStandingIndex(ALeague, AClubId);
  if Idx >= 0 then
    Result := ALeague.Standings[Idx].GoalsFor - ALeague.Standings[Idx].GoalsAgainst
  else
    Result := 0;
end;

class function TLeagueTableEngine.GetClubMatchesPlayed(ALeague: TLeague;
  AClubId: Integer): Byte;
var
  Idx: Integer;
begin
  Idx := FindStandingIndex(ALeague, AClubId);
  if Idx >= 0 then
    Result := ALeague.Standings[Idx].Played
  else
    Result := 0;
end;

class function TLeagueTableEngine.GetTableZoneStatus(ALeague: TLeague;
  ARank: Byte): TTableZoneStatus;
var
  TotalClubs: Integer;
begin
  if (ALeague = nil) or (ARank = 0) then
    Exit(tzNormal);

  TotalClubs := Length(ALeague.Standings);
  if TotalClubs = 0 then
    Exit(tzNormal);

  if ARank = 1 then
    Exit(tzChampion);

  if (ALeague.PromotionSpots > 0) and (ARank <= ALeague.PromotionSpots) then
    Exit(tzPromotion);

  if (ALeague.RelegationSpots > 0) and
     (ARank > TotalClubs - ALeague.RelegationSpots) then
    Exit(tzRelegation);

  Result := tzNormal;
end;

class function TLeagueTableEngine.GetPointsGapToRank(ALeague: TLeague;
  AClubId: Integer; ATargetRank: Byte): SmallInt;
var
  ClubIdx, TargetIdx: Integer;
begin
  if (ALeague = nil) or (ATargetRank = 0) or
     (ATargetRank > Length(ALeague.Standings)) then
    Exit(0);

  ClubIdx := FindStandingIndex(ALeague, AClubId);
  if ClubIdx < 0 then
    Exit(0);

  TargetIdx := ATargetRank - 1;
  Result := ALeague.Standings[ClubIdx].Points - ALeague.Standings[TargetIdx].Points;
end;

class function TLeagueTableEngine.GetClubRecentForm(AClubId: Integer;
  AMaxMatches: Byte; AState: TGameState): string;
var
  State: TGameState;
  I, Cnt, J: Integer;
  F: TFixture;
  Chars: array[0..9] of Char;
  GF, GA: Byte;
begin
  Result := '';
  if (AClubId <= 0) or (AMaxMatches = 0) then
    Exit;

  if AMaxMatches > 10 then
    AMaxMatches := 10;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  // Fixtures are ordered chronologically; scan backwards to grab the latest matches
  Cnt := 0;
  for I := State.Fixtures.Count - 1 downto 0 do
  begin
    F := State.Fixtures[I];
    if (not F.IsPlayed) or (F.SeasonYear <> State.SeasonYear) or
       (not F.InvolvesClub(AClubId)) then
      Continue;

    if F.HomeClubId = AClubId then
    begin
      GF := F.HomeGoals;
      GA := F.AwayGoals;
    end
    else
    begin
      GF := F.AwayGoals;
      GA := F.HomeGoals;
    end;

    if GF > GA then
      Chars[Cnt] := 'W'
    else if GF = GA then
      Chars[Cnt] := 'D'
    else
      Chars[Cnt] := 'L';

    Inc(Cnt);
    if Cnt >= AMaxMatches then
      Break;
  end;

  if Cnt = 0 then
    Exit;

  // Reverse so output is chronological (oldest -> most recent on the right)
  SetLength(Result, Cnt);
  for J := 0 to Cnt - 1 do
    Result[J + 1] := Chars[Cnt - 1 - J];
end;

class function TLeagueTableEngine.IsLeagueSeasonComplete(ALeagueId: Integer;
  AState: TGameState): Boolean;
var
  State: TGameState;
  I: Integer;
  F: TFixture;
  FoundAny: Boolean;
begin
  Result := False;
  State := ResolveState(AState);
  if (State = nil) or (ALeagueId <= 0) then
    Exit;

  FoundAny := False;
  for I := 0 to State.Fixtures.Count - 1 do
  begin
    F := State.Fixtures[I];
    if (F.LeagueId = ALeagueId) and (F.SeasonYear = State.SeasonYear) then
    begin
      FoundAny := True;
      if not F.IsPlayed then
        Exit(False);
    end;
  end;

  Result := FoundAny;
end;

class function TLeagueTableEngine.GetPromotedClubs(ALeague: TLeague): TClubIdArray;
var
  Count, I: Integer;
begin
  SetLength(Result, 0);
  if (ALeague = nil) or (ALeague.PromotionSpots = 0) or
     (Length(ALeague.Standings) = 0) then
    Exit;

  ALeague.SortStandings;
  Count := Min(Integer(ALeague.PromotionSpots), Length(ALeague.Standings));
  SetLength(Result, Count);
  for I := 0 to Count - 1 do
    Result[I] := ALeague.Standings[I].ClubId;
end;

class function TLeagueTableEngine.GetRelegatedClubs(ALeague: TLeague): TClubIdArray;
var
  Total, Count, StartIdx, I: Integer;
begin
  SetLength(Result, 0);
  if (ALeague = nil) or (ALeague.RelegationSpots = 0) then
    Exit;

  Total := Length(ALeague.Standings);
  if Total = 0 then
    Exit;

  ALeague.SortStandings;
  Count := Min(Integer(ALeague.RelegationSpots), Total);
  StartIdx := Total - Count;
  SetLength(Result, Count);
  for I := 0 to Count - 1 do
    Result[I] := ALeague.Standings[StartIdx + I].ClubId;
end;

class function TLeagueTableEngine.CalcPositionPrizeMoney(ALeague: TLeague;
  ARank: Byte): Int64;
var
  Total: Integer;
  BasePool, RankFactor: Double;
begin
  if (ALeague = nil) or (ARank = 0) then
    Exit(0);

  Total := Length(ALeague.Standings);
  if Total <= 1 then
    Total := 16;

  // Base prize pool scales from TV revenue (fallback by tier if TVRevenue is 0)
  if ALeague.TVRevenueAnnual > 0 then
    BasePool := ALeague.TVRevenueAnnual * 0.45
  else
    BasePool := 1500000.0 / Max(1, Integer(ALeague.Tier));

  // Champion earns 1.00x base; bottom club earns 0.20x base
  RankFactor := 1.0 - (0.80 * ((ClampInt(ARank, 1, Total) - 1) / (Total - 1)));
  Result := Round((BasePool * RankFactor) / 1000.0) * 1000;
end;

class function TLeagueTableEngine.GetLeagueLeaders(ALeagueId: Integer;
  AStatType: TLeaguePlayerStatType; ALimit: Integer;
  AMinAppearances: SmallInt; AState: TGameState): TLeagueLeaderArray;
var
  State: TGameState;
  L: TLeague;
  CIdx, PIdx, Count, Pos: Integer;
  C: TClub;
  P: TPlayer;
  Val: Double;
  Entry: TLeagueLeaderEntry;
begin
  SetLength(Result, 0);
  if (ALeagueId <= 0) or (ALimit <= 0) then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  L := State.FindLeagueById(ALeagueId);
  if L = nil then
    Exit;

  SetLength(Result, ALimit);
  Count := 0;

  // Bounded Top-K insertion scan across all clubs in the target league
  for CIdx := 0 to L.Clubs.Count - 1 do
  begin
    C := L.Clubs[CIdx];
    if C = nil then
      Continue;

    for PIdx := 0 to C.Squad.Count - 1 do
    begin
      P := C.Squad[PIdx];
      if (P = nil) or P.IsRetired or (P.AppearancesSeason < AMinAppearances) then
        Continue;

      case AStatType of
        lpsGoals:
          begin
            if P.GoalsSeason <= 0 then
              Continue;
            Val := (P.GoalsSeason * 1000.0) + (P.AssistsSeason * 10.0) + P.AvgRatingSeason;
          end;
        lpsAssists:
          begin
            if P.AssistsSeason <= 0 then
              Continue;
            Val := (P.AssistsSeason * 1000.0) + (P.GoalsSeason * 10.0) + P.AvgRatingSeason;
          end;
        lpsAvgRating:
          begin
            if P.AvgRatingSeason <= 0.0 then
              Continue;
            Val := (P.AvgRatingSeason * 1000.0) + (P.AppearancesSeason * 0.5);
          end;
      else
        Val := 0.0;
      end;

      // Skip immediately if worse than current K-th best
      if (Count = ALimit) and (Val <= Result[ALimit - 1].SortValue) then
        Continue;

      Entry.PlayerId      := P.Id;
      Entry.ClubId        := C.Id;
      Entry.PlayerName    := P.GetFullName;
      Entry.ClubShortName := C.ShortName;
      Entry.Appearances   := P.AppearancesSeason;
      Entry.Goals         := P.GoalsSeason;
      Entry.Assists       := P.AssistsSeason;
      Entry.AvgRating     := P.AvgRatingSeason;
      Entry.SortValue     := Val;

      if Count < ALimit then
      begin
        Pos := Count;
        Inc(Count);
      end
      else
        Pos := ALimit - 1;

      while (Pos > 0) and (Entry.SortValue > Result[Pos - 1].SortValue) do
      begin
        Result[Pos] := Result[Pos - 1];
        Dec(Pos);
      end;
      Result[Pos] := Entry;
    end;
  end;

  SetLength(Result, Count);
end;

class function TLeagueTableEngine.GetLeagueTopScorer(ALeagueId: Integer;
  out APlayerId: Integer; out AGoals: SmallInt; AState: TGameState): Boolean;
var
  Leaders: TLeagueLeaderArray;
begin
  APlayerId := 0;
  AGoals := 0;
  Result := False;

  Leaders := GetLeagueLeaders(ALeagueId, lpsGoals, 1, 1, AState);
  if Length(Leaders) > 0 then
  begin
    APlayerId := Leaders[0].PlayerId;
    AGoals := Leaders[0].Goals;
    Result := True;
  end;
end;

class function TLeagueTableEngine.BuildSeasonHistoryEntry(ALeague: TLeague;
  AState: TGameState): TSeasonHistory;
var
  State: TGameState;
  TopId: Integer;
  TopGoals: SmallInt;
  TopP: TPlayer;
begin
  Result := nil;
  if ALeague = nil then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  ALeague.SortStandings;
  if Length(ALeague.Standings) = 0 then
    Exit;

  Result := TSeasonHistory.Create;
  Result.SeasonYear := State.SeasonYear;
  Result.LeagueId := ALeague.Id;
  Result.ChampionClubId := ALeague.Standings[0].ClubId;
  Result.ChampionName := ALeague.Standings[0].ClubName;

  if Length(ALeague.Standings) > 1 then
  begin
    Result.RunnerUpClubId := ALeague.Standings[1].ClubId;
    Result.RunnerUpName := ALeague.Standings[1].ClubName;
  end;

  if GetLeagueTopScorer(ALeague.Id, TopId, TopGoals, State) then
  begin
    Result.TopScorerPlayerId := TopId;
    Result.TopScorerGoals := TopGoals;
    TopP := State.FindPlayerById(TopId);
    if TopP <> nil then
      Result.TopScorerName := TopP.GetFullName;
  end;
end;

end.
