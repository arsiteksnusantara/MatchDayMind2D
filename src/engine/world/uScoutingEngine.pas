unit uScoutingEngine;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelStaff, uModelClub, uModelInbox,
  uGameState;

const
  SCOUT_LEVEL_UNSCOUTED = 0;
  SCOUT_LEVEL_SCOUTED   = 1;

type
  { Qualitative recruitment verdict produced by club scouts }
  TScoutRecommendation = (
    srAvoid,
    srBackup,
    srRotation,
    srFirstTeam,
    srKeySigning,
    srMustSign
  );

  { Stack-allocated Fog-of-War attribute or rating display range }
  TScoutAttrRange = record
    MinVal: Byte;
    MaxVal: Byte;
    IsExact: Boolean;

    function ToDisplayStr: string; inline;
  end;

  { Stack-allocated search & assignment filter for transfer market scouting }
  TScoutSearchFilter = record
    FilterByPosition: Boolean;
    Position: TPlayerPosition;
    MinAge: Byte;
    MaxAge: Byte;
    MaxMarketValue: Integer;
    MaxWeeklyWage: Integer;
    MinEstOverall: Byte;
    FreeAgentsOnly: Boolean;
    TransferListedOnly: Boolean;
    ExpiringContractOnly: Boolean;
    ExcludeOwnClub: Boolean;
    UnscoutedOnly: Boolean;

    procedure Clear; inline;
  end;

  { Lightweight value-type Scouting Report for UI grids and AI evaluation }
  TScoutReport = record
    PlayerId: Integer;
    ClubId: Integer;
    PlayerName: string;
    Nationality: string;
    Position: TPlayerPosition;
    Age: Byte;
    OvrRange: TScoutAttrRange;
    PotRange: TScoutAttrRange;
    MarketValue: Integer;
    WageWeekly: Integer;
    ContractEndYear: SmallInt;
    FitScore: Byte;
    Recommendation: TScoutRecommendation;
    IsTransferListed: Boolean;
    IsFullyScouted: Boolean;
    SummaryNote: string;

    procedure Clear; inline;
  end;

  TScoutReportArray = array of TScoutReport;

  { High-efficiency Fog-of-War, Scouting Report, Market Search, and Shortlist Engine.
    Uses deterministic integer hashing for flicker-free masked ranges and bounded
    Top-K insertion scans for O(N * K) zero-sort market searches. }
  TScoutingEngine = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class function FastHashByte(AId, ASalt: Integer): Byte;
    class function MakeFogRange(AExactVal, ASpread, AMinBound, AMaxBound: Byte;
      APlayerId, ASalt: Integer): TScoutAttrRange; inline;
    class function RecommendationToStr(ARec: TScoutRecommendation): string; inline;
    class function CalcScoutFitScore(APlayer: TPlayer; AClub: TClub;
      ASeasonYear: Integer): Byte;
    class function FitScoreToRecommendation(AFitScore: Byte; APlayer: TPlayer;
      AClub: TClub): TScoutRecommendation;
    class function MatchesFilter(APlayer: TPlayer; AClub: TClub;
      const AFilter: TScoutSearchFilter; ASeasonYear: Integer;
      AScoutRating: Byte): Boolean;
    class procedure NotifyUserScoutReport(AState: TGameState; AClub: TClub;
      const ASubject, ABody: string);
  public
    // Staff & Capacity Helpers
    class function GetClubScoutRating(AClub: TClub): Byte; inline;
    class function GetWeeklyScoutCapacity(AClub: TClub): Byte; inline;
    class function IsPlayerKnownToClub(APlayer: TPlayer; AClub: TClub): Boolean; inline;

    // Fog-of-War Visibility Queries (Flicker-free deterministic ranges)
    class function GetVisibleAttribute(APlayer: TPlayer; AClub: TClub;
      AExactAttrVal, AAttrIndex: Byte): TScoutAttrRange; inline;
    class function GetVisibleOverall(APlayer: TPlayer; AClub: TClub): TScoutAttrRange; inline;
    class function GetVisiblePotential(APlayer: TPlayer; AClub: TClub): TScoutAttrRange; inline;

    // Scouting Evaluation & Execution
    class function BuildScoutReport(APlayer: TPlayer; AClub: TClub;
      ASeasonYear: Integer): TScoutReport;
    class function ScoutPlayer(APlayer: TPlayer; AClub: TClub;
      ASendInboxNote: Boolean = False; AState: TGameState = nil): TScoutReport;
    class function ScoutClubSquad(ATargetClub, AScoutingClub: TClub;
      AState: TGameState = nil): Integer;

    // Market Search & Weekly Scout Assignments
    class function SearchMarket(const AFilter: TScoutSearchFilter; AClub: TClub;
      ALimit: Integer = 25; AState: TGameState = nil): TScoutReportArray;
    class function RunWeeklyScoutAssignment(AClub: TClub;
      const AFilter: TScoutSearchFilter; AState: TGameState = nil): TScoutReportArray;

    // Shortlist Management
    class function IsPlayerShortlisted(AClubId, APlayerId: Integer;
      AState: TGameState = nil): Boolean;
    class function AddToShortlist(AClubId, APlayerId: Integer;
      AState: TGameState = nil): Boolean;
    class function RemoveFromShortlist(AClubId, APlayerId: Integer;
      AState: TGameState = nil): Boolean;
    class function GetShortlistReports(AClub: TClub;
      AState: TGameState = nil): TScoutReportArray;
  end;

implementation

const
  DEFAULT_SCOUT_RATING = 45;

{ TScoutAttrRange }

function TScoutAttrRange.ToDisplayStr: string;
begin
  if IsExact or (MinVal = MaxVal) then
    Result := IntToStr(MinVal)
  else
    Result := IntToStr(MinVal) + '-' + IntToStr(MaxVal);
end;

{ TScoutSearchFilter }

procedure TScoutSearchFilter.Clear;
begin
  FilterByPosition     := False;
  Position             := posGK;
  MinAge               := 15;
  MaxAge               := 45;
  MaxMarketValue       := 0;
  MaxWeeklyWage        := 0;
  MinEstOverall        := 0;
  FreeAgentsOnly       := False;
  TransferListedOnly   := False;
  ExpiringContractOnly := False;
  ExcludeOwnClub       := True;
  UnscoutedOnly        := False;
end;

{ TScoutReport }

procedure TScoutReport.Clear;
begin
  PlayerId         := 0;
  ClubId           := 0;
  PlayerName       := '';
  Nationality      := '';
  Position         := posGK;
  Age              := 0;
  OvrRange.MinVal  := 0;
  OvrRange.MaxVal  := 0;
  OvrRange.IsExact := False;
  PotRange.MinVal  := 0;
  PotRange.MaxVal  := 0;
  PotRange.IsExact := False;
  MarketValue      := 0;
  WageWeekly       := 0;
  ContractEndYear  := 0;
  FitScore         := 0;
  Recommendation   := srAvoid;
  IsTransferListed := False;
  IsFullyScouted   := False;
  SummaryNote      := '';
end;

{ TScoutingEngine }

class function TScoutingEngine.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

{$PUSH}
{$Q-}
{$R-}
class function TScoutingEngine.FastHashByte(AId, ASalt: Integer): Byte;
var
  H: LongWord;
begin
  H := (LongWord(AId) * LongWord(73856093)) xor (LongWord(ASalt) * LongWord(19349663));
  H := (H xor (H shr 13)) * LongWord(1274126177);
  Result := Byte((H xor (H shr 16)) and $FF);
end;
{$POP}

class function TScoutingEngine.MakeFogRange(AExactVal, ASpread, AMinBound,
  AMaxBound: Byte; APlayerId, ASalt: Integer): TScoutAttrRange;
var
  Shift, LoVal, HiVal: Integer;
begin
  if ASpread = 0 then
  begin
    Result.MinVal  := AExactVal;
    Result.MaxVal  := AExactVal;
    Result.IsExact := True;
    Exit;
  end;

  // Deterministic asymmetric shift so true value is not trivially centered
  Shift := Integer(FastHashByte(APlayerId, ASalt) mod (ASpread + 1));
  LoVal := ClampInt(Integer(AExactVal) - Shift, AMinBound, AMaxBound);
  HiVal := ClampInt(LoVal + ASpread, AMinBound, AMaxBound);
  if HiVal < AExactVal then
    HiVal := AExactVal;
  if LoVal > AExactVal then
    LoVal := AExactVal;

  Result.MinVal  := Byte(LoVal);
  Result.MaxVal  := Byte(HiVal);
  Result.IsExact := False;
end;

class function TScoutingEngine.RecommendationToStr(
  ARec: TScoutRecommendation): string;
begin
  case ARec of
    srMustSign:   Result := 'Must Sign';
    srKeySigning: Result := 'Key Signing';
    srFirstTeam:  Result := 'First Team';
    srRotation:   Result := 'Rotation';
    srBackup:     Result := 'Backup';
  else
    Result := 'Avoid';
  end;
end;

class function TScoutingEngine.GetClubScoutRating(AClub: TClub): Byte;
var
  S: TStaff;
begin
  if AClub = nil then
    Exit(DEFAULT_SCOUT_RATING);

  S := AClub.GetStaffByRole(stScout);
  if S <> nil then
    Result := S.Rating
  else
    Result := DEFAULT_SCOUT_RATING;
end;

class function TScoutingEngine.GetWeeklyScoutCapacity(AClub: TClub): Byte;
var
  Rat: Byte;
begin
  Rat := GetClubScoutRating(AClub);
  // Scales from 2 players/week (low scout) up to 6 players/week (elite scout)
  Result := Byte(ClampInt(2 + (Rat div 20), 2, 6));
end;

class function TScoutingEngine.IsPlayerKnownToClub(APlayer: TPlayer;
  AClub: TClub): Boolean;
begin
  if APlayer = nil then
    Exit(False);

  if (AClub <> nil) and (APlayer.ClubId = AClub.Id) then
    Exit(True);

  Result := APlayer.ScoutedLevel >= SCOUT_LEVEL_SCOUTED;
end;

class function TScoutingEngine.GetVisibleAttribute(APlayer: TPlayer;
  AClub: TClub; AExactAttrVal, AAttrIndex: Byte): TScoutAttrRange;
var
  ScoutRat: Byte;
  Spread: Byte;
begin
  if (APlayer = nil) or IsPlayerKnownToClub(APlayer, AClub) then
  begin
    Result.MinVal  := AExactAttrVal;
    Result.MaxVal  := AExactAttrVal;
    Result.IsExact := True;
    Exit;
  end;

  ScoutRat := GetClubScoutRating(AClub);
  // Higher scout rating narrows Fog-of-War spread (3..6 points on 1..20 scale)
  Spread := Byte(ClampInt(6 - (ScoutRat div 28), 3, 6));
  Result := MakeFogRange(AExactAttrVal, Spread, 1, 20, APlayer.Id, AAttrIndex + 11);
end;

class function TScoutingEngine.GetVisibleOverall(APlayer: TPlayer;
  AClub: TClub): TScoutAttrRange;
var
  ExactOvr, ScoutRat, Spread: Byte;
begin
  if APlayer = nil then
  begin
    Result.MinVal  := 0;
    Result.MaxVal  := 0;
    Result.IsExact := True;
    Exit;
  end;

  ExactOvr := APlayer.GetOverallRating;
  if IsPlayerKnownToClub(APlayer, AClub) then
  begin
    Result.MinVal  := ExactOvr;
    Result.MaxVal  := ExactOvr;
    Result.IsExact := True;
    Exit;
  end;

  ScoutRat := GetClubScoutRating(AClub);
  Spread := Byte(ClampInt(16 - (ScoutRat div 10), 6, 14));
  Result := MakeFogRange(ExactOvr, Spread, 1, 99, APlayer.Id, 101);
end;

class function TScoutingEngine.GetVisiblePotential(APlayer: TPlayer;
  AClub: TClub): TScoutAttrRange;
var
  ExactPot, ScoutRat, Spread: Byte;
begin
  if APlayer = nil then
  begin
    Result.MinVal  := 0;
    Result.MaxVal  := 0;
    Result.IsExact := True;
    Exit;
  end;

  ExactPot := APlayer.Potential;
  if IsPlayerKnownToClub(APlayer, AClub) then
  begin
    Result.MinVal  := ExactPot;
    Result.MaxVal  := ExactPot;
    Result.IsExact := True;
    Exit;
  end;

  ScoutRat := GetClubScoutRating(AClub);
  Spread := Byte(ClampInt(22 - (ScoutRat div 8), 8, 20));
  Result := MakeFogRange(ExactPot, Spread, 1, 99, APlayer.Id, 203);
end;

class function TScoutingEngine.CalcScoutFitScore(APlayer: TPlayer;
  AClub: TClub; ASeasonYear: Integer): Byte;
var
  ClubBaseline, Ovr, Pot: Integer;
  Score: Double;
begin
  if APlayer = nil then
    Exit(0);

  Ovr := APlayer.GetOverallRating;
  Pot := Max(Ovr, Integer(APlayer.Potential));

  if AClub <> nil then
    ClubBaseline := 46 + (AClub.Reputation div 3)
  else
    ClubBaseline := 60;

  // Base fit anchored on relative quality against club standard
  Score := 55.0 + ((Ovr - ClubBaseline) * 2.2);

  // Youth potential upside
  if (APlayer.Age <= 23) and (Pot > Ovr) then
    Score := Score + ((Pot - Ovr) * 1.15)
  else if APlayer.Age >= 32 then
    Score := Score - ((APlayer.Age - 31) * 4.5);

  // Bargain / market availability bonuses
  if APlayer.ClubId <= 0 then
    Score := Score + 8.0
  else if APlayer.IsTransferListed then
    Score := Score + 6.0
  else if APlayer.ContractEndYear <= ASeasonYear then
    Score := Score + 5.0;

  // Affordability penalty if completely outside club's transfer budget
  if (AClub <> nil) and (APlayer.ClubId <> AClub.Id) and (APlayer.ClubId > 0) and
     (APlayer.MarketValue > AClub.TransferBudget) and (AClub.TransferBudget > 0) then
    Score := Score - 12.0;

  Result := Byte(ClampInt(Round(Score), 0, 100));
end;

class function TScoutingEngine.FitScoreToRecommendation(AFitScore: Byte;
  APlayer: TPlayer; AClub: TClub): TScoutRecommendation;
begin
  if (APlayer = nil) or APlayer.IsRetired then
    Exit(srAvoid);

  if AFitScore >= 86 then
    Result := srMustSign
  else if AFitScore >= 75 then
    Result := srKeySigning
  else if AFitScore >= 64 then
    Result := srFirstTeam
  else if AFitScore >= 52 then
    Result := srRotation
  else if AFitScore >= 40 then
    Result := srBackup
  else
    Result := srAvoid;
end;

class function TScoutingEngine.MatchesFilter(APlayer: TPlayer; AClub: TClub;
  const AFilter: TScoutSearchFilter; ASeasonYear: Integer;
  AScoutRating: Byte): Boolean;
var
  EstOvr: TScoutAttrRange;
begin
  if (APlayer = nil) or APlayer.IsRetired then
    Exit(False);

  if AFilter.ExcludeOwnClub and (AClub <> nil) and (APlayer.ClubId = AClub.Id) then
    Exit(False);

  if AFilter.UnscoutedOnly and IsPlayerKnownToClub(APlayer, AClub) then
    Exit(False);

  if AFilter.FreeAgentsOnly and (APlayer.ClubId > 0) then
    Exit(False);

  if AFilter.TransferListedOnly and (not APlayer.IsTransferListed) then
    Exit(False);

  if AFilter.ExpiringContractOnly and
     ((APlayer.ClubId <= 0) or (APlayer.ContractEndYear > ASeasonYear)) then
    Exit(False);

  if AFilter.FilterByPosition and (APlayer.Position <> AFilter.Position) then
    Exit(False);

  if (APlayer.Age < AFilter.MinAge) or (APlayer.Age > AFilter.MaxAge) then
    Exit(False);

  if (AFilter.MaxMarketValue > 0) and (APlayer.MarketValue > AFilter.MaxMarketValue) then
    Exit(False);

  if (AFilter.MaxWeeklyWage > 0) and (APlayer.WageWeekly > AFilter.MaxWeeklyWage) then
    Exit(False);

  if AFilter.MinEstOverall > 0 then
  begin
    if IsPlayerKnownToClub(APlayer, AClub) then
    begin
      if APlayer.GetOverallRating < AFilter.MinEstOverall then
        Exit(False);
    end
    else
    begin
      EstOvr := MakeFogRange(
        APlayer.GetOverallRating,
        Byte(ClampInt(16 - (AScoutRating div 10), 6, 14)),
        1, 99, APlayer.Id, 101
      );
      if EstOvr.MaxVal < AFilter.MinEstOverall then
        Exit(False);
    end;
  end;

  Result := True;
end;

class procedure TScoutingEngine.NotifyUserScoutReport(AState: TGameState;
  AClub: TClub; const ASubject, ABody: string);
var
  Msg: TInboxMessage;
begin
  if (AState = nil) or (AClub = nil) or (not AClub.IsUserClub) then
    Exit;

  Msg := TInboxMessage.CreateMessage(
    AClub.Id,
    AState.GetCurrentDateISO,
    icTransfer,
    'Chief Scout',
    ASubject,
    ABody,
    False,
    iaNone,
    0
  );
  AState.AddInboxMessage(Msg);
end;

class function TScoutingEngine.BuildScoutReport(APlayer: TPlayer; AClub: TClub;
  ASeasonYear: Integer): TScoutReport;
var
  Known: Boolean;
begin
  Result.Clear;
  if APlayer = nil then
    Exit;

  Known := IsPlayerKnownToClub(APlayer, AClub);

  Result.PlayerId         := APlayer.Id;
  Result.ClubId           := APlayer.ClubId;
  Result.PlayerName       := APlayer.GetFullName;
  Result.Nationality      := APlayer.Nationality;
  Result.Position         := APlayer.Position;
  Result.Age              := APlayer.Age;
  Result.OvrRange         := GetVisibleOverall(APlayer, AClub);
  Result.PotRange         := GetVisiblePotential(APlayer, AClub);
  Result.MarketValue      := APlayer.MarketValue;
  Result.WageWeekly       := APlayer.WageWeekly;
  Result.ContractEndYear  := APlayer.ContractEndYear;
  Result.IsTransferListed := APlayer.IsTransferListed;
  Result.IsFullyScouted   := Known;

  if Known then
  begin
    Result.FitScore       := CalcScoutFitScore(APlayer, AClub, ASeasonYear);
    Result.Recommendation := FitScoreToRecommendation(Result.FitScore, APlayer, AClub);
    Result.SummaryNote    := RecommendationToStr(Result.Recommendation) +
                             ' | OVR ' + Result.OvrRange.ToDisplayStr +
                             ' / POT ' + Result.PotRange.ToDisplayStr;
  end
  else
  begin
    Result.FitScore       := Byte((Integer(Result.OvrRange.MinVal) + Result.OvrRange.MaxVal) div 2);
    Result.Recommendation := srRotation;
    Result.SummaryNote    := 'Unscouted (Est. OVR ' + Result.OvrRange.ToDisplayStr + ')';
  end;
end;

class function TScoutingEngine.ScoutPlayer(APlayer: TPlayer; AClub: TClub;
  ASendInboxNote: Boolean; AState: TGameState): TScoutReport;
var
  State: TGameState;
  SeasonYear: Integer;
begin
  Result.Clear;
  if APlayer = nil then
    Exit;

  State := ResolveState(AState);
  if State <> nil then
    SeasonYear := State.SeasonYear
  else
    SeasonYear := 2026;

  if APlayer.ScoutedLevel < SCOUT_LEVEL_SCOUTED then
  begin
    APlayer.ScoutedLevel := SCOUT_LEVEL_SCOUTED;
    if State <> nil then
      State.MarkDirty;
  end;

  Result := BuildScoutReport(APlayer, AClub, SeasonYear);

  if ASendInboxNote and (State <> nil) and (AClub <> nil) and AClub.IsUserClub then
    NotifyUserScoutReport(
      State, AClub,
      'Scout Report: ' + Result.PlayerName,
      Result.PlayerName + ' (' + PosToStr(Result.Position) + ', Age ' + IntToStr(Result.Age) +
      ') has been fully scouted.' + LineEnding +
      'Verdict: ' + Result.SummaryNote + LineEnding +
      'Market Value: ' + IntToStr(Result.MarketValue) +
      ' | Weekly Wage: ' + IntToStr(Result.WageWeekly)
    );
end;

class function TScoutingEngine.ScoutClubSquad(ATargetClub,
  AScoutingClub: TClub; AState: TGameState): Integer;
var
  State: TGameState;
  I: Integer;
  P: TPlayer;
begin
  Result := 0;
  if ATargetClub = nil then
    Exit;

  State := ResolveState(AState);
  for I := 0 to ATargetClub.Squad.Count - 1 do
  begin
    P := ATargetClub.Squad[I];
    if (P <> nil) and (not P.IsRetired) and (P.ScoutedLevel < SCOUT_LEVEL_SCOUTED) then
    begin
      P.ScoutedLevel := SCOUT_LEVEL_SCOUTED;
      Inc(Result);
    end;
  end;

  if (Result > 0) and (State <> nil) then
    State.MarkDirty;
end;

class function TScoutingEngine.SearchMarket(const AFilter: TScoutSearchFilter;
  AClub: TClub; ALimit: Integer; AState: TGameState): TScoutReportArray;
var
  State: TGameState;
  ScoutRat: Byte;
  I, Count, Pos: Integer;
  P: TPlayer;
  Rep: TScoutReport;
begin
  SetLength(Result, 0);
  if ALimit <= 0 then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  ScoutRat := GetClubScoutRating(AClub);
  SetLength(Result, ALimit);
  Count := 0;

  // Bounded Top-K insertion scan ordered by FitScore DESC
  for I := 0 to State.Players.Count - 1 do
  begin
    P := State.Players[I];
    if not MatchesFilter(P, AClub, AFilter, State.SeasonYear, ScoutRat) then
      Continue;

    Rep := BuildScoutReport(P, AClub, State.SeasonYear);

    if (Count = ALimit) and (Rep.FitScore <= Result[ALimit - 1].FitScore) then
      Continue;

    if Count < ALimit then
    begin
      Pos := Count;
      Inc(Count);
    end
    else
      Pos := ALimit - 1;

    while (Pos > 0) and (Rep.FitScore > Result[Pos - 1].FitScore) do
    begin
      Result[Pos] := Result[Pos - 1];
      Dec(Pos);
    end;
    Result[Pos] := Rep;
  end;

  SetLength(Result, Count);
end;

class function TScoutingEngine.RunWeeklyScoutAssignment(AClub: TClub;
  const AFilter: TScoutSearchFilter; AState: TGameState): TScoutReportArray;
var
  State: TGameState;
  LocalFilter: TScoutSearchFilter;
  Capacity, I: Integer;
  P: TPlayer;
  Lines: string;
begin
  SetLength(Result, 0);
  if AClub = nil then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  Capacity := GetWeeklyScoutCapacity(AClub);
  LocalFilter := AFilter;
  LocalFilter.UnscoutedOnly := True;
  LocalFilter.ExcludeOwnClub := True;

  Result := SearchMarket(LocalFilter, AClub, Capacity, State);
  if Length(Result) = 0 then
    Exit;

  Lines := '';
  for I := 0 to High(Result) do
  begin
    P := State.FindPlayerById(Result[I].PlayerId);
    if P <> nil then
    begin
      Result[I] := ScoutPlayer(P, AClub, False, State);
      if AClub.IsUserClub then
      begin
        if Lines <> '' then
          Lines := Lines + LineEnding;
        Lines := Lines + '- ' + Result[I].PlayerName + ' (' + PosToStr(Result[I].Position) +
                 ', Age ' + IntToStr(Result[I].Age) + ') - ' + Result[I].SummaryNote;
      end;
    end;
  end;

  if AClub.IsUserClub and (Lines <> '') then
    NotifyUserScoutReport(
      State, AClub,
      'Weekly Scouting Assignment (' + IntToStr(Length(Result)) + ' Players Scouted)',
      'Our scouting team completed reports on the following targets:' + LineEnding + Lines
    );
end;

class function TScoutingEngine.IsPlayerShortlisted(AClubId, APlayerId: Integer;
  AState: TGameState): Boolean;
var
  State: TGameState;
  I: Integer;
begin
  Result := False;
  if (AClubId <= 0) or (APlayerId <= 0) then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  for I := 0 to High(State.Shortlist) do
    if (State.Shortlist[I].ClubId = AClubId) and
       (State.Shortlist[I].PlayerId = APlayerId) then
      Exit(True);
end;

class function TScoutingEngine.AddToShortlist(AClubId, APlayerId: Integer;
  AState: TGameState): Boolean;
var
  State: TGameState;
  Idx: Integer;
begin
  Result := False;
  if (AClubId <= 0) or (APlayerId <= 0) then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  if IsPlayerShortlisted(AClubId, APlayerId, State) then
    Exit(False);

  Idx := Length(State.Shortlist);
  SetLength(State.Shortlist, Idx + 1);
  State.Shortlist[Idx].ClubId    := AClubId;
  State.Shortlist[Idx].PlayerId  := APlayerId;
  State.Shortlist[Idx].AddedDate := State.GetCurrentDateISO;

  State.MarkDirty;
  Result := True;
end;

class function TScoutingEngine.RemoveFromShortlist(AClubId, APlayerId: Integer;
  AState: TGameState): Boolean;
var
  State: TGameState;
  I, LastIdx: Integer;
begin
  Result := False;
  if (AClubId <= 0) or (APlayerId <= 0) then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  LastIdx := High(State.Shortlist);
  for I := 0 to LastIdx do
  begin
    if (State.Shortlist[I].ClubId = AClubId) and
       (State.Shortlist[I].PlayerId = APlayerId) then
    begin
      // O(1) swap-with-last removal
      if I < LastIdx then
        State.Shortlist[I] := State.Shortlist[LastIdx];
      SetLength(State.Shortlist, LastIdx);
      State.MarkDirty;
      Exit(True);
    end;
  end;
end;

class function TScoutingEngine.GetShortlistReports(AClub: TClub;
  AState: TGameState): TScoutReportArray;
var
  State: TGameState;
  I, Count: Integer;
  P: TPlayer;
begin
  SetLength(Result, 0);
  if AClub = nil then
    Exit;

  State := ResolveState(AState);
  if State = nil then
    Exit;

  SetLength(Result, Length(State.Shortlist));
  Count := 0;

  for I := 0 to High(State.Shortlist) do
  begin
    if State.Shortlist[I].ClubId <> AClub.Id then
      Continue;

    P := State.FindPlayerById(State.Shortlist[I].PlayerId);
    if (P = nil) or P.IsRetired then
      Continue;

    Result[Count] := BuildScoutReport(P, AClub, State.SeasonYear);
    Inc(Count);
  end;

  SetLength(Result, Count);
end;

end.
