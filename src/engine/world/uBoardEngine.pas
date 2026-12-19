unit uBoardEngine;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG,
  uModelClub, uModelLeague, uModelFixture, uModelInbox,
  uGameState, uLeagueTableEngine, uEconomyEngine;

type
  { Interactive manager requests submitted to the Club Board }
  TBoardRequestType = (
    brExtraTransferBudget,
    brExtraWageBudget,
    brMoreTime
  );

  { Stack-allocated outcome of a manager's board request }
  TBoardRequestResult = record
    Approved: Boolean;
    GrantedAmount: Int64;
    ConfidenceDelta: ShortInt;
    ResponseMessage: string;

    procedure Clear; inline;
  end;

  { Stack-allocated snapshot of a post-match, monthly, or seasonal board review }
  TBoardEvaluationReport = record
    CurrentRank: Byte;
    TargetRank: Byte;
    MatchesPlayed: Byte;
    ConfidenceBefore: Byte;
    ConfidenceAfter: Byte;
    Status: TBoardStatus;
    IsSacked: Boolean;
    UltimatumIssued: Boolean;
    UltimatumPassed: Boolean;
    Summary: string;

    procedure Clear; inline;
  end;

  { High-efficiency Board Confidence, Expectations, Ultimatum & Job Security Engine.
    Evaluates match results against reputation expectations, tracks ultimatums,
    runs monthly/seasonal reviews, and handles board budget requests. }
  TBoardEngine = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class procedure NotifyBoardInbox(AState: TGameState; AClub: TClub;
      const ASubject, ABody: string; ARequiresAction: Boolean = False;
      AActionType: TInboxActionType = iaNone);
    class function CalcExpectedRankForClub(AClub: TClub; ALeague: TLeague): Byte;
    class procedure RefreshBoardStatus(AState: TGameState; AClub: TClub;
      out AUltimatumIssued: Boolean);
  public
    // Display & Expectation Helpers
    class function GetBoardStatusText(AStatus: TBoardStatus): string; inline;
    class function GetTargetDescription(ALeague: TLeague; ATargetRank: Byte): string;
    class procedure RecalculateAllClubTargets(AState: TGameState = nil);

    // Core Evaluation Triggers
    class function EvaluatePostMatch(AFixture: TFixture;
      AState: TGameState = nil): TBoardEvaluationReport;
    class function ProcessMonthlyBoardReview(
      AState: TGameState = nil): TBoardEvaluationReport;
    class function ProcessSeasonEndReview(
      AState: TGameState = nil): TBoardEvaluationReport;

    // Manager -> Board Interactive Requests
    class function SubmitBoardRequest(ARequestType: TBoardRequestType;
      AState: TGameState = nil): TBoardRequestResult;
  end;

implementation

const
  CONFIDENCE_SECURE_MIN     = 50;
  CONFIDENCE_ULTIMATUM_TRIG = 28;
  CONFIDENCE_INSTANT_SACK   = 10;

  ULTIMATUM_MATCH_WINDOW    = 5;
  ULTIMATUM_REQUIRED_POINTS = 7;

{ TBoardRequestResult }

procedure TBoardRequestResult.Clear;
begin
  Approved        := False;
  GrantedAmount   := 0;
  ConfidenceDelta := 0;
  ResponseMessage := '';
end;

{ TBoardEvaluationReport }

procedure TBoardEvaluationReport.Clear;
begin
  CurrentRank      := 0;
  TargetRank       := 0;
  MatchesPlayed    := 0;
  ConfidenceBefore := 0;
  ConfidenceAfter  := 0;
  Status           := bsSecure;
  IsSacked         := False;
  UltimatumIssued  := False;
  UltimatumPassed  := False;
  Summary          := '';
end;

{ TBoardEngine }

class function TBoardEngine.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

class procedure TBoardEngine.NotifyBoardInbox(AState: TGameState; AClub: TClub;
  const ASubject, ABody: string; ARequiresAction: Boolean;
  AActionType: TInboxActionType);
var
  Msg: TInboxMessage;
begin
  if (AState = nil) or (AClub = nil) or (not AClub.IsUserClub) then
    Exit;

  Msg := TInboxMessage.CreateMessage(
    AClub.Id,
    AState.GetCurrentDateISO,
    icBoard,
    'Board of Directors',
    ASubject,
    ABody,
    ARequiresAction,
    AActionType,
    0
  );
  AState.AddInboxMessage(Msg);
end;

class function TBoardEngine.CalcExpectedRankForClub(AClub: TClub;
  ALeague: TLeague): Byte;
var
  I, BetterCount, TotalClubs: Integer;
  Other: TClub;
begin
  if (AClub = nil) or (ALeague = nil) or (ALeague.Clubs.Count = 0) then
    Exit(8);

  TotalClubs := ALeague.Clubs.Count;
  BetterCount := 0;

  for I := 0 to TotalClubs - 1 do
  begin
    Other := ALeague.Clubs[I];
    if (Other <> nil) and (Other <> AClub) and (Other.Reputation > AClub.Reputation) then
      Inc(BetterCount);
  end;

  // Allow a slight 1-place realistic buffer below pure reputation rank
  Result := Byte(ClampInt(BetterCount + 2, 1, Max(1, TotalClubs - ALeague.RelegationSpots)));
end;

class procedure TBoardEngine.RefreshBoardStatus(AState: TGameState;
  AClub: TClub; out AUltimatumIssued: Boolean);
var
  PrevStatus: TBoardStatus;
begin
  AUltimatumIssued := False;
  if AState = nil then
    Exit;

  PrevStatus := AState.BoardStatus;

  if AState.BoardStatus = bsUltimatum then
    Exit;

  if AState.BoardConfidence <= CONFIDENCE_ULTIMATUM_TRIG then
  begin
    AState.BoardStatus      := bsUltimatum;
    AState.UltimatumMatches := ULTIMATUM_MATCH_WINDOW;
    AState.UltimatumPoints  := 0;
    AUltimatumIssued        := True;

    NotifyBoardInbox(
      AState, AClub,
      'Board Ultimatum: Immediate Improvement Required',
      'The Board is deeply concerned by recent results. You must collect at least ' +
      IntToStr(ULTIMATUM_REQUIRED_POINTS) + ' points from the next ' +
      IntToStr(ULTIMATUM_MATCH_WINDOW) + ' league matches to keep your position.',
      True, iaBoardMeeting
    );
  end
  else if AState.BoardConfidence < CONFIDENCE_SECURE_MIN then
  begin
    AState.BoardStatus := bsWarning;
    if PrevStatus = bsSecure then
      NotifyBoardInbox(
        AState, AClub,
        'Board Concern Over Recent Form',
        'Confidence in your management has dipped (' + IntToStr(AState.BoardConfidence) +
        '%). The Board expects a swift turnaround on the pitch.'
      );
  end
  else
  begin
    AState.BoardStatus := bsSecure;
  end;
end;

class function TBoardEngine.GetBoardStatusText(AStatus: TBoardStatus): string;
begin
  case AStatus of
    bsSecure:    Result := 'Secure';
    bsWarning:   Result := 'Under Pressure';
    bsUltimatum: Result := 'Ultimatum';
  else
    Result := 'Secure';
  end;
end;

class function TBoardEngine.GetTargetDescription(ALeague: TLeague;
  ATargetRank: Byte): string;
var
  Total: Integer;
begin
  if ALeague = nil then
    Exit('Finish Top ' + IntToStr(ATargetRank));

  Total := Max(Length(ALeague.Standings), ALeague.Clubs.Count);
  if Total = 0 then
    Total := 16;

  if ATargetRank <= 1 then
    Result := 'Win the ' + ALeague.Name
  else if (ALeague.PromotionSpots > 0) and (ATargetRank <= ALeague.PromotionSpots) then
    Result := 'Achieve Promotion (Top ' + IntToStr(ALeague.PromotionSpots) + ')'
  else if ATargetRank <= (Total div 4) then
    Result := 'Title Challenge (Top ' + IntToStr(ATargetRank) + ')'
  else if ATargetRank <= (Total div 2) then
    Result := 'Top-Half Finish (Top ' + IntToStr(ATargetRank) + ')'
  else if (ALeague.RelegationSpots > 0) and (ATargetRank >= Total - ALeague.RelegationSpots) then
    Result := 'Avoid Relegation'
  else
    Result := 'Finish Top ' + IntToStr(ATargetRank);
end;

class procedure TBoardEngine.RecalculateAllClubTargets(AState: TGameState);
var
  State: TGameState;
  LIdx, CIdx: Integer;
  L: TLeague;
  C: TClub;
begin
  State := ResolveState(AState);
  if State = nil then
    Exit;

  for LIdx := 0 to State.Leagues.Count - 1 do
  begin
    L := State.Leagues[LIdx];
    if L = nil then
      Continue;

    for CIdx := 0 to L.Clubs.Count - 1 do
    begin
      C := L.Clubs[CIdx];
      if C <> nil then
        C.BoardTargetRank := CalcExpectedRankForClub(C, L);
    end;
  end;

  State.MarkDirty;
end;

class function TBoardEngine.EvaluatePostMatch(AFixture: TFixture;
  AState: TGameState): TBoardEvaluationReport;
var
  State: TGameState;
  UserClub, OppClub: TClub;
  L: TLeague;
  IsHome: Boolean;
  GF, GA, GoalDiff, MatchPts, RepDiff, Delta: Integer;
  MaxRemainingPts: Integer;
begin
  Result.Clear;
  State := ResolveState(AState);
  if (State = nil) or (AFixture = nil) or (not AFixture.IsPlayed) then
    Exit;

  UserClub := State.GetUserClub;
  if (UserClub = nil) or (not AFixture.InvolvesClub(UserClub.Id)) then
    Exit;

  Result.ConfidenceBefore := State.BoardConfidence;
  Result.TargetRank       := UserClub.BoardTargetRank;

  IsHome := AFixture.HomeClubId = UserClub.Id;
  if IsHome then
  begin
    GF := AFixture.HomeGoals;
    GA := AFixture.AwayGoals;
    OppClub := State.FindClubById(AFixture.AwayClubId);
  end
  else
  begin
    GF := AFixture.AwayGoals;
    GA := AFixture.HomeGoals;
    OppClub := State.FindClubById(AFixture.HomeClubId);
  end;

  GoalDiff := GF - GA;
  if GoalDiff > 0 then
    MatchPts := 3
  else if GoalDiff = 0 then
    MatchPts := 1
  else
    MatchPts := 0;

  if OppClub <> nil then
    RepDiff := Integer(UserClub.Reputation) - Integer(OppClub.Reputation)
  else
    RepDiff := 0;

  // Base confidence shift modulated by opponent strength, venue, and margin
  if MatchPts = 3 then
  begin
    Delta := 3;
    if RepDiff <= -10 then
      Inc(Delta, 3)      // Upset victory over stronger side
    else if not IsHome then
      Inc(Delta, 1);
    if GoalDiff >= 3 then
      Inc(Delta, 1);
  end
  else if MatchPts = 1 then
  begin
    if RepDiff <= -10 then
      Delta := 2
    else if (RepDiff >= 10) and IsHome then
      Delta := -2
    else
      Delta := 0;
  end
  else
  begin
    Delta := -4;
    if (RepDiff >= 10) then
      Dec(Delta, 2);     // Heavy upset loss to weaker side
    if IsHome then
      Dec(Delta, 1);
    if GoalDiff <= -3 then
      Dec(Delta, 2);
  end;

  State.AdjustBoardConfidence(Delta);

  // Evaluate active Ultimatum progression
  if State.BoardStatus = bsUltimatum then
  begin
    Inc(State.UltimatumPoints, MatchPts);
    if State.UltimatumMatches > 0 then
      Dec(State.UltimatumMatches);

    MaxRemainingPts := Integer(State.UltimatumMatches) * 3;

    if State.UltimatumPoints >= ULTIMATUM_REQUIRED_POINTS then
    begin
      // Ultimatum survived
      Result.UltimatumPassed  := True;
      State.BoardStatus       := bsWarning;
      State.UltimatumMatches  := 0;
      State.UltimatumPoints   := 0;
      State.AdjustBoardConfidence(12);

      NotifyBoardInbox(
        State, UserClub,
        'Board Ultimatum Met',
        'The Board is pleased with the team''s response under pressure. ' +
        'Your immediate job threat has been lifted, though progress will still be monitored.'
      );
    end
    else if (State.UltimatumMatches = 0) or
            ((State.UltimatumPoints + MaxRemainingPts) < ULTIMATUM_REQUIRED_POINTS) then
    begin
      // Mathematically or completely failed the ultimatum
      Result.IsSacked := True;
      NotifyBoardInbox(
        State, UserClub,
        'Contract Terminated by Board of Directors',
        'Following the failure to meet the Board''s ultimatum target (' +
        IntToStr(State.UltimatumPoints) + '/' + IntToStr(ULTIMATUM_REQUIRED_POINTS) +
        ' points), the club has decided to part ways with ' + State.ManagerName + '.',
        True, iaBoardMeeting
      );
    end;
  end
  else
  begin
    if State.BoardConfidence <= CONFIDENCE_INSTANT_SACK then
    begin
      Result.IsSacked := True;
      NotifyBoardInbox(
        State, UserClub,
        'Contract Terminated by Board of Directors',
        'Board confidence has collapsed to a critical level (' +
        IntToStr(State.BoardConfidence) + '%). The Board has relieved you of your duties.',
        True, iaBoardMeeting
      );
    end
    else
      RefreshBoardStatus(State, UserClub, Result.UltimatumIssued);
  end;

  L := State.FindLeagueById(UserClub.LeagueId);
  if L <> nil then
  begin
    Result.CurrentRank   := TLeagueTableEngine.GetClubRank(L, UserClub.Id);
    Result.MatchesPlayed := TLeagueTableEngine.GetClubMatchesPlayed(L, UserClub.Id);
  end;

  Result.ConfidenceAfter := State.BoardConfidence;
  Result.Status          := State.BoardStatus;
  Result.Summary         := 'Board Confidence: ' + IntToStr(Result.ConfidenceAfter) +
                            '% (' + GetBoardStatusText(Result.Status) + ')';
end;

class function TBoardEngine.ProcessMonthlyBoardReview(
  AState: TGameState): TBoardEvaluationReport;
var
  State: TGameState;
  UserClub: TClub;
  L: TLeague;
  RankDiff, Delta: Integer;
  FinanceNote, PositionNote: string;
begin
  Result.Clear;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  UserClub := State.GetUserClub;
  if UserClub = nil then
    Exit;

  L := State.FindLeagueById(UserClub.LeagueId);
  Result.ConfidenceBefore := State.BoardConfidence;
  Result.TargetRank       := UserClub.BoardTargetRank;

  Delta := 0;
  PositionNote := 'Season is still in its early stages.';

  if L <> nil then
  begin
    Result.CurrentRank   := TLeagueTableEngine.GetClubRank(L, UserClub.Id);
    Result.MatchesPlayed := TLeagueTableEngine.GetClubMatchesPlayed(L, UserClub.Id);

    if (Result.MatchesPlayed >= 5) and (Result.CurrentRank > 0) then
    begin
      RankDiff := Integer(Result.TargetRank) - Integer(Result.CurrentRank);
      if RankDiff >= 3 then
      begin
        Inc(Delta, 5);
        PositionNote := 'Exceeding expectations in #' + IntToStr(Result.CurrentRank) +
                        ' (Target: Top ' + IntToStr(Result.TargetRank) + ').';
      end
      else if RankDiff >= 0 then
      begin
        Inc(Delta, 2);
        PositionNote := 'On track in #' + IntToStr(Result.CurrentRank) +
                        ' (Target: Top ' + IntToStr(Result.TargetRank) + ').';
      end
      else if RankDiff >= -3 then
      begin
        Dec(Delta, 3);
        PositionNote := 'Slightly behind target in #' + IntToStr(Result.CurrentRank) +
                        ' (Target: Top ' + IntToStr(Result.TargetRank) + ').';
      end
      else
      begin
        Dec(Delta, 7);
        PositionNote := 'Significantly below expectations in #' + IntToStr(Result.CurrentRank) +
                        ' (Target: Top ' + IntToStr(Result.TargetRank) + ').';
      end;
    end;
  end;

  if TEconomyEngine.IsClubInFinancialTrouble(UserClub) then
  begin
    Dec(Delta, 3);
    FinanceNote := 'Financial Health: Concern (cash deficit or wage overspend).';
  end
  else
  begin
    Inc(Delta, 1);
    FinanceNote := 'Financial Health: Stable and within budget.';
  end;

  State.AdjustBoardConfidence(Delta);
  RefreshBoardStatus(State, UserClub, Result.UltimatumIssued);

  Result.ConfidenceAfter := State.BoardConfidence;
  Result.Status          := State.BoardStatus;
  Result.IsSacked        := State.BoardConfidence <= CONFIDENCE_INSTANT_SACK;
  Result.Summary         := PositionNote + LineEnding + FinanceNote + LineEnding +
                            'Board Confidence: ' + IntToStr(Result.ConfidenceAfter) +
                            '% (' + GetBoardStatusText(Result.Status) + ')';

  NotifyBoardInbox(
    State, UserClub,
    'Monthly Board Review (' + GetBoardStatusText(Result.Status) + ')',
    Result.Summary
  );
end;

class function TBoardEngine.ProcessSeasonEndReview(
  AState: TGameState): TBoardEvaluationReport;
var
  State: TGameState;
  UserClub: TClub;
  L: TLeague;
  ZoneStat: TTableZoneStatus;
  RankDiff, ConfDelta, RepDelta: Integer;
  Verdict: string;
begin
  Result.Clear;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  UserClub := State.GetUserClub;
  if UserClub = nil then
    Exit;

  L := State.FindLeagueById(UserClub.LeagueId);
  Result.ConfidenceBefore := State.BoardConfidence;
  Result.TargetRank       := UserClub.BoardTargetRank;

  ConfDelta := 0;
  RepDelta  := 0;
  ZoneStat  := tzNormal;

  if L <> nil then
  begin
    Result.CurrentRank   := TLeagueTableEngine.GetClubRank(L, UserClub.Id);
    Result.MatchesPlayed := TLeagueTableEngine.GetClubMatchesPlayed(L, UserClub.Id);
    ZoneStat             := TLeagueTableEngine.GetTableZoneStatus(L, Result.CurrentRank);
  end;

  if Result.CurrentRank > 0 then
  begin
    RankDiff := Integer(Result.TargetRank) - Integer(Result.CurrentRank);

    if ZoneStat = tzChampion then
    begin
      ConfDelta := 25;
      RepDelta  := 8;
      Verdict   := 'Outstanding campaign! Winning the league title has thrilled the Board and supporters.';
    end
    else if ZoneStat = tzPromotion then
    begin
      ConfDelta := 18;
      RepDelta  := 6;
      Verdict   := 'Superb season! Securing promotion marks a major milestone for the club.';
    end
    else if ZoneStat = tzRelegation then
    begin
      ConfDelta := -28;
      RepDelta  := -6;
      Verdict   := 'Disastrous campaign ending in relegation. The Board is reviewing your position.';
    end
    else if RankDiff >= 2 then
    begin
      ConfDelta := 12;
      RepDelta  := 4;
      Verdict   := 'A strong season finishing #' + IntToStr(Result.CurrentRank) +
                   ', comfortably ahead of our Top ' + IntToStr(Result.TargetRank) + ' objective.';
    end
    else if RankDiff >= 0 then
    begin
      ConfDelta := 6;
      RepDelta  := 2;
      Verdict   := 'Objective achieved with a #' + IntToStr(Result.CurrentRank) + ' finish.';
    end
    else if RankDiff >= -3 then
    begin
      ConfDelta := -8;
      RepDelta  := -1;
      Verdict   := 'A slightly underwhelming #' + IntToStr(Result.CurrentRank) +
                   ' finish, just short of the Top ' + IntToStr(Result.TargetRank) + ' target.';
    end
    else
    begin
      ConfDelta := -18;
      RepDelta  := -4;
      Verdict   := 'Well below expectations in #' + IntToStr(Result.CurrentRank) +
                   ' (Target: Top ' + IntToStr(Result.TargetRank) + ').';
    end;
  end
  else
    Verdict := 'End-of-season review completed.';

  State.AdjustBoardConfidence(ConfDelta);
  State.ManagerReputation := Byte(ClampInt(Integer(State.ManagerReputation) + RepDelta, 1, 99));

  // Clear seasonal ultimatum if confidence recovered sufficiently; otherwise terminate
  if (State.BoardConfidence <= 22) or
     ((ZoneStat = tzRelegation) and (Result.TargetRank <= 10)) then
  begin
    Result.IsSacked := True;
    Verdict := Verdict + LineEnding +
               'Unfortunately, the Board has decided to terminate your contract.';
  end
  else
  begin
    State.UltimatumMatches := 0;
    State.UltimatumPoints  := 0;
    if State.BoardConfidence >= CONFIDENCE_SECURE_MIN then
      State.BoardStatus := bsSecure
    else
      State.BoardStatus := bsWarning;
  end;

  Result.ConfidenceAfter := State.BoardConfidence;
  Result.Status          := State.BoardStatus;
  Result.Summary         := Verdict;

  NotifyBoardInbox(
    State, UserClub,
    'End-of-Season Board Verdict',
    Verdict + LineEnding +
    'Manager Reputation: ' + IntToStr(State.ManagerReputation) +
    ' | Board Confidence: ' + IntToStr(State.BoardConfidence) + '%',
    Result.IsSacked,
    iaBoardMeeting
  );

  State.MarkDirty;
end;

class function TBoardEngine.SubmitBoardRequest(
  ARequestType: TBoardRequestType; AState: TGameState): TBoardRequestResult;
var
  State: TGameState;
  UserClub: TClub;
  BonusAmt: Int64;
begin
  Result.Clear;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  UserClub := State.GetUserClub;
  if UserClub = nil then
    Exit;

  case ARequestType of
    brExtraTransferBudget:
      begin
        if (State.BoardConfidence >= 65) and (UserClub.CashBalance > UserClub.TransferBudget + 250000) then
        begin
          BonusAmt := Round((UserClub.CashBalance - UserClub.TransferBudget) * 0.25);
          BonusAmt := (BonusAmt div 10000) * 10000;
          if BonusAmt < 50000 then
            BonusAmt := 50000;

          Inc(UserClub.TransferBudget, BonusAmt);
          Result.Approved        := True;
          Result.GrantedAmount   := BonusAmt;
          Result.ConfidenceDelta := -2;
          Result.ResponseMessage := 'The Board has approved an extra ' + IntToStr(BonusAmt) +
                                    ' for your transfer budget.';
        end
        else
        begin
          Result.Approved        := False;
          Result.ConfidenceDelta := -3;
          Result.ResponseMessage := 'Request declined. Current finances or Board confidence do not justify extra transfer funds.';
        end;
      end;

    brExtraWageBudget:
      begin
        if (State.BoardConfidence >= 60) and (UserClub.CashBalance > 150000) then
        begin
          BonusAmt := Max(Int64(1000), Round(UserClub.WageBudgetWeekly * 0.10));
          BonusAmt := (BonusAmt div 100) * 100;

          Inc(UserClub.WageBudgetWeekly, Integer(BonusAmt));
          Result.Approved        := True;
          Result.GrantedAmount   := BonusAmt;
          Result.ConfidenceDelta := -2;
          Result.ResponseMessage := 'The Board has increased the weekly wage budget by ' +
                                    IntToStr(BonusAmt) + '/wk.';
        end
        else
        begin
          Result.Approved        := False;
          Result.ConfidenceDelta := -3;
          Result.ResponseMessage := 'Request declined. The club must keep payroll sustainable.';
        end;
      end;

    brMoreTime:
      begin
        if (State.BoardStatus = bsUltimatum) and (State.UltimatumMatches > 0) and
           (State.ManagerReputation >= 55) then
        begin
          Inc(State.UltimatumMatches, 2);
          Result.Approved        := True;
          Result.GrantedAmount   := 2;
          Result.ConfidenceDelta := 0;
          Result.ResponseMessage := 'Out of respect for your reputation, the Board has granted 2 extra matches on your ultimatum.';
        end
        else
        begin
          Result.Approved        := False;
          Result.ConfidenceDelta := -2;
          Result.ResponseMessage := 'The Board is not willing to alter its current expectations.';
        end;
      end;
  end;

  if Result.ConfidenceDelta <> 0 then
    State.AdjustBoardConfidence(Result.ConfidenceDelta);

  State.MarkDirty;
end;

end.

