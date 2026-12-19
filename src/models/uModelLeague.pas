unit uModelLeague;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  Classes, SysUtils, fgl,
  uAppConstants, uGameTypes, uMathRNG, uModelClub;

type
  { Table row highlight category for League Standings UI }
  TLeagueZoneType = (lzNone, lzChampion, lzPromotion, lzRelegation);

  { Stack/array-friendly standings row aligned with SQLite `league_standings` table.
    Avoids per-row heap overhead for fast sorting & rendering on Win32. }
  TLeagueStandingRow = record
    SeasonYear: SmallInt;
    LeagueId: Integer;
    ClubId: Integer;
    ClubName: string;       // Cached for tiebreaker sorting and UI display
    Rank: Byte;             // 1-based position after sorting
    Played: Byte;
    Won: Byte;
    Drawn: Byte;
    Lost: Byte;
    GoalsFor: SmallInt;
    GoalsAgainst: SmallInt;
    Points: SmallInt;

    function GoalDifference: SmallInt; inline;
    procedure Reset(ASeasonYear, ALeagueId, AClubId: Integer; const AClubName: string);
    procedure RecordMatchResult(AGoalsFor, AGoalsAgainst: Byte);
  end;

  TLeagueStandingArray = array of TLeagueStandingRow;

  { Historical season summary aligned with SQLite `season_history` table }
  TSeasonHistory = class
  public
    Id: Integer;
    SeasonYear: SmallInt;
    LeagueId: Integer;
    ChampionClubId: Integer;
    RunnerUpClubId: Integer;
    TopScorerPlayerId: Integer;
    TopScorerGoals: SmallInt;

    // Optional cached display names populated on load for fast History UI
    ChampionName: string;
    RunnerUpName: string;
    TopScorerName: string;

    constructor Create;
  end;

  TSeasonHistoryList = specialize TFPGObjectList<TSeasonHistory>;

  { Core League / Division Entity aligned with SQLite `leagues` table.
    Holds a non-owning reference list of its member clubs and the active season table. }
  TLeague = class
  public
    Id: Integer;
    Tier: Byte;                     // 1 = Top Division, 2 = Second Division
    Name: string;
    ShortName: string;
    Reputation: Byte;               // 1..100
    PromotionSpots: Byte;
    RelegationSpots: Byte;
    TVRevenueAnnual: Int64;
    BaseTicketPrice: Integer;

    // End-of-season prize distribution parameters
    PrizeChampion: Int64;
    PrizePerRankDrop: Int64;
    PrizeMinimum: Int64;

    // Non-owning cached list of clubs in this division (owned by TGameState)
    Clubs: TClubList;

    // Active season standings table
    Standings: TLeagueStandingArray;

    constructor Create;
    destructor Destroy; override;

    // Structure & Rules Helpers
    function GetTeamCount: Integer; inline;
    function GetMatchesPerTeam: Integer; inline;
    function GetZoneForRank(ARank: Integer): TLeagueZoneType;
    function CalcPrizeMoneyForRank(ARank: Integer): Int64;
    procedure ApplyDefaultPrizePoolByTier;

    // Standings Management
    procedure InitStandings(ASeasonYear: Integer);
    function FindStandingIndex(AClubId: Integer): Integer;
    function GetClubRank(AClubId: Integer): Integer;
    function GetClubPoints(AClubId: Integer): Integer;
    procedure RecordMatchIntoStandings(AHomeClubId, AAwayClubId: Integer;
      AHomeGoals, AAwayGoals: Byte);

    { Sorts Standings by Points DESC, Goal Difference DESC, Goals For DESC, ClubName ASC
      and refreshes 1-based Rank values. }
    procedure SortStandings;
  end;

  { Owning container for league divisions }
  TLeagueList = specialize TFPGObjectList<TLeague>;

implementation

{ TLeagueStandingRow }

function TLeagueStandingRow.GoalDifference: SmallInt;
begin
  Result := GoalsFor - GoalsAgainst;
end;

procedure TLeagueStandingRow.Reset(ASeasonYear, ALeagueId, AClubId: Integer;
  const AClubName: string);
begin
  SeasonYear := SmallInt(ASeasonYear);
  LeagueId := ALeagueId;
  ClubId := AClubId;
  ClubName := AClubName;
  Rank := 0;
  Played := 0;
  Won := 0;
  Drawn := 0;
  Lost := 0;
  GoalsFor := 0;
  GoalsAgainst := 0;
  Points := 0;
end;

procedure TLeagueStandingRow.RecordMatchResult(AGoalsFor, AGoalsAgainst: Byte);
begin
  Inc(Played);
  Inc(GoalsFor, AGoalsFor);
  Inc(GoalsAgainst, AGoalsAgainst);

  if AGoalsFor > AGoalsAgainst then
  begin
    Inc(Won);
    Inc(Points, POINTS_WIN);
  end
  else if AGoalsFor = AGoalsAgainst then
  begin
    Inc(Drawn);
    Inc(Points, POINTS_DRAW);
  end
  else
  begin
    Inc(Lost);
    Inc(Points, POINTS_LOSS);
  end;
end;

{ TSeasonHistory }

constructor TSeasonHistory.Create;
begin
  inherited Create;
  Id := 0;
  SeasonYear := 2026;
  LeagueId := 0;
  ChampionClubId := 0;
  RunnerUpClubId := 0;
  TopScorerPlayerId := 0;
  TopScorerGoals := 0;
  ChampionName := '';
  RunnerUpName := '';
  TopScorerName := '';
end;

{ TLeague }

constructor TLeague.Create;
begin
  inherited Create;
  Id := 0;
  Tier := 1;
  Name := '';
  ShortName := '';
  Reputation := 50;
  PromotionSpots := 0;
  RelegationSpots := 0;
  TVRevenueAnnual := 1000000;
  BaseTicketPrice := 18;

  PrizeChampion := 1800000;
  PrizePerRankDrop := 85000;
  PrizeMinimum := 400000;

  // Non-owning club references (FreeObjects = False)
  Clubs := TClubList.Create(False);
  SetLength(Standings, 0);
end;

destructor TLeague.Destroy;
begin
  SetLength(Standings, 0);
  FreeAndNil(Clubs);
  inherited Destroy;
end;

function TLeague.GetTeamCount: Integer;
begin
  Result := Clubs.Count;
end;

function TLeague.GetMatchesPerTeam: Integer;
begin
  if Clubs.Count < 2 then
    Result := 0
  else
    Result := (Clubs.Count - 1) * 2;
end;

function TLeague.GetZoneForRank(ARank: Integer): TLeagueZoneType;
var
  TotalTeams: Integer;
begin
  if ARank <= 0 then
    Exit(lzNone);

  TotalTeams := Length(Standings);
  if TotalTeams = 0 then
    TotalTeams := Clubs.Count;

  if ARank = 1 then
    Exit(lzChampion);

  if (PromotionSpots > 0) and (ARank <= PromotionSpots) then
    Exit(lzPromotion);

  if (RelegationSpots > 0) and (TotalTeams > 0) and
     (ARank > (TotalTeams - RelegationSpots)) then
    Exit(lzRelegation);

  Result := lzNone;
end;

function TLeague.CalcPrizeMoneyForRank(ARank: Integer): Int64;
var
  R: Integer;
begin
  R := ClampInt(ARank, 1, 32);
  Result := PrizeChampion - (Int64(R - 1) * PrizePerRankDrop);
  if Result < PrizeMinimum then
    Result := PrizeMinimum;
end;

procedure TLeague.ApplyDefaultPrizePoolByTier;
begin
  if Tier = 1 then
  begin
    PrizeChampion := 4500000;
    PrizePerRankDrop := 220000;
    PrizeMinimum := 1000000;
  end
  else
  begin
    PrizeChampion := 1800000;
    PrizePerRankDrop := 85000;
    PrizeMinimum := 400000;
  end;
end;

procedure TLeague.InitStandings(ASeasonYear: Integer);
var
  I: Integer;
begin
  SetLength(Standings, Clubs.Count);
  for I := 0 to Clubs.Count - 1 do
    Standings[I].Reset(ASeasonYear, Id, Clubs[I].Id, Clubs[I].Name);
  SortStandings;
end;

function TLeague.FindStandingIndex(AClubId: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Standings) do
    if Standings[I].ClubId = AClubId then
      Exit(I);
  Result := -1;
end;

function TLeague.GetClubRank(AClubId: Integer): Integer;
var
  Idx: Integer;
begin
  Idx := FindStandingIndex(AClubId);
  if Idx >= 0 then
    Result := Standings[Idx].Rank
  else
    Result := 0;
end;

function TLeague.GetClubPoints(AClubId: Integer): Integer;
var
  Idx: Integer;
begin
  Idx := FindStandingIndex(AClubId);
  if Idx >= 0 then
    Result := Standings[Idx].Points
  else
    Result := 0;
end;

procedure TLeague.RecordMatchIntoStandings(AHomeClubId, AAwayClubId: Integer;
  AHomeGoals, AAwayGoals: Byte);
var
  HomeIdx, AwayIdx: Integer;
begin
  HomeIdx := FindStandingIndex(AHomeClubId);
  AwayIdx := FindStandingIndex(AAwayClubId);

  if HomeIdx >= 0 then
    Standings[HomeIdx].RecordMatchResult(AHomeGoals, AAwayGoals);
  if AwayIdx >= 0 then
    Standings[AwayIdx].RecordMatchResult(AAwayGoals, AHomeGoals);

  SortStandings;
end;

procedure TLeague.SortStandings;
  function IsBetterRow(const A, B: TLeagueStandingRow): Boolean; inline;
  var
    GDA, GDB: SmallInt;
  begin
    // 1. Higher Points
    if A.Points <> B.Points then
      Exit(A.Points > B.Points);

    // 2. Higher Goal Difference
    GDA := A.GoalDifference;
    GDB := B.GoalDifference;
    if GDA <> GDB then
      Exit(GDA > GDB);

    // 3. Higher Goals Scored
    if A.GoalsFor <> B.GoalsFor then
      Exit(A.GoalsFor > B.GoalsFor);

    // 4. Alphabetical Club Name fallback
    Result := CompareText(A.ClubName, B.ClubName) < 0;
  end;
var
  I, J, Count: Integer;
  Key: TLeagueStandingRow;
begin
  Count := Length(Standings);
  if Count = 0 then
    Exit;

  // Insertion sort is optimal and branch-friendly for 16-24 team tables
  for I := 1 to Count - 1 do
  begin
    Key := Standings[I];
    J := I - 1;
    while (J >= 0) and IsBetterRow(Key, Standings[J]) do
    begin
      Standings[J + 1] := Standings[J];
      Dec(J);
    end;
    Standings[J + 1] := Key;
  end;

  for I := 0 to Count - 1 do
    Standings[I].Rank := Byte(I + 1);
end;

end.

