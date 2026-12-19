unit uModelFixture;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fgl;

type
  { Core Season Fixture & Result Entity aligned with SQLite `fixtures` table }
  TFixture = class
  public
    Id: Integer;
    SeasonYear: SmallInt;
    LeagueId: Integer;
    Matchday: Byte;
    MatchDate: string;          // ISO-8601: YYYY-MM-DD
    HomeClubId: Integer;
    AwayClubId: Integer;
    HomeGoals: Byte;
    AwayGoals: Byte;
    IsPlayed: Boolean;
    Attendance: Integer;

    // Optional cached display names populated on load for fast UI rendering
    HomeClubName: string;
    AwayClubName: string;

    constructor Create;

    // Query & Evaluation Helpers
    function InvolvesClub(AClubId: Integer): Boolean; inline;
    function IsHomeClub(AClubId: Integer): Boolean; inline;
    function GetOpponentId(AClubId: Integer): Integer; inline;
    function GetOpponentName(AClubId: Integer): string;
    function GetWinnerClubId: Integer; inline;
    function GetResultCharForClub(AClubId: Integer): Char;
    function GetScoreString: string;

    // State Mutators
    procedure RecordResult(AHomeGoals, AAwayGoals: Byte; AAttendance: Integer);
  end;

  { Owning container for season fixtures }
  TFixtureList = specialize TFPGObjectList<TFixture>;

  { Lightweight non-owning slice for filtering by date, club, or matchday }
  TFixtureArray = array of TFixture;

implementation

{ TFixture }

constructor TFixture.Create;
begin
  inherited Create;
  Id := 0;
  SeasonYear := 2026;
  LeagueId := 0;
  Matchday := 1;
  MatchDate := '';
  HomeClubId := 0;
  AwayClubId := 0;
  HomeGoals := 0;
  AwayGoals := 0;
  IsPlayed := False;
  Attendance := 0;
  HomeClubName := '';
  AwayClubName := '';
end;

function TFixture.InvolvesClub(AClubId: Integer): Boolean;
begin
  Result := (HomeClubId = AClubId) or (AwayClubId = AClubId);
end;

function TFixture.IsHomeClub(AClubId: Integer): Boolean;
begin
  Result := HomeClubId = AClubId;
end;

function TFixture.GetOpponentId(AClubId: Integer): Integer;
begin
  if HomeClubId = AClubId then
    Result := AwayClubId
  else if AwayClubId = AClubId then
    Result := HomeClubId
  else
    Result := 0;
end;

function TFixture.GetOpponentName(AClubId: Integer): string;
begin
  if HomeClubId = AClubId then
    Result := AwayClubName
  else if AwayClubId = AClubId then
    Result := HomeClubName
  else
    Result := '';
end;

function TFixture.GetWinnerClubId: Integer;
begin
  if not IsPlayed then
    Exit(0);

  if HomeGoals > AwayGoals then
    Result := HomeClubId
  else if AwayGoals > HomeGoals then
    Result := AwayClubId
  else
    Result := 0;
end;

function TFixture.GetResultCharForClub(AClubId: Integer): Char;
var
  GoalsFor, GoalsAgainst: Byte;
begin
  if (not IsPlayed) or (not InvolvesClub(AClubId)) then
    Exit('-');

  if HomeClubId = AClubId then
  begin
    GoalsFor := HomeGoals;
    GoalsAgainst := AwayGoals;
  end
  else
  begin
    GoalsFor := AwayGoals;
    GoalsAgainst := HomeGoals;
  end;

  if GoalsFor > GoalsAgainst then
    Result := 'W'
  else if GoalsFor = GoalsAgainst then
    Result := 'D'
  else
    Result := 'L';
end;

function TFixture.GetScoreString: string;
begin
  if IsPlayed then
    Result := IntToStr(HomeGoals) + ' - ' + IntToStr(AwayGoals)
  else
    Result := 'vs';
end;

procedure TFixture.RecordResult(AHomeGoals, AAwayGoals: Byte; AAttendance: Integer);
begin
  HomeGoals := AHomeGoals;
  AwayGoals := AAwayGoals;
  Attendance := AAttendance;
  IsPlayed := True;
end;

end.

