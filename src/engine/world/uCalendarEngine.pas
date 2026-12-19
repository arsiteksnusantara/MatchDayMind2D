unit uCalendarEngine;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface

uses
  SysUtils, DateUtils, Math,
  uAppConstants, uGameTypes, uConfigManager,
  uModelPlayer, uModelClub, uModelLeague, uModelFixture,
  uGameState, uSaveLoadManager,
  uMatchEngine, uMatchRatingEngine,
  uLeagueTableEngine, uEconomyEngine, uTrainingEngine,
  uPlayerLifecycleEngine, uAcademyRegenEngine, uTransferEngine,
  uBoardEngine, uInboxGenerator;

type
  { Reason why continuous calendar advancement paused }
  TCalendarStopReason = (
    csNone,
    csMaxDaysReached,
    csUserMatchDay,
    csActionRequiredInbox,
    csManagerSacked,
    csSeasonRollover
  );

  { Stack-allocated report for a single simulated calendar day }
  TDayTickReport = record
    NewDate: TDateTime;
    StopReason: TCalendarStopReason;
    UserFixture: TFixture;
    AIFixturesSimulated: Word;
    WasWeeklyTick: Boolean;
    WasMonthlyTick: Boolean;
    WasSeasonRollover: Boolean;
    WasAutoSaved: Boolean;
    IsManagerSacked: Boolean;

    procedure Clear; inline;
  end;

  { High-efficiency Master Calendar & World Simulation Orchestrator.
    Coordinates daily recovery, transfers, weekly economy/training, monthly
    board reviews, AI matchday simulations, user match triggers, and full
    end-of-season promotion/relegation rollovers. }
  TCalendarEngine = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class function DateToISO(ADate: TDateTime): string; inline;
    class function HasUrgentUserInboxAction(AState: TGameState): Boolean;
    class function FindUserFixtureOnDate(AState: TGameState;
      const ADateISO: string): TFixture;
    class procedure CheckTransferWindowBoundary(AState: TGameState;
      APrevDate, ANewDate: TDateTime);
    class procedure ProcessPromotionRelegation(AState: TGameState);
    class procedure GenerateSeasonFixturesInMemory(AState: TGameState;
      ASeasonYear: Integer);
    class procedure DecrementSuspensionsForFixture(AState: TGameState;
      AFixture: TFixture);
  public
    // Query Helpers
    class function FindNextUserFixture(AState: TGameState = nil): TFixture;
    class function GetDaysUntilNextUserMatch(AState: TGameState = nil): Integer;
    class function AreAllLeaguesComplete(AState: TGameState = nil): Boolean;

    // Matchday Execution
    class function SimulateBackgroundFixturesForDate(const ADateISO: string;
      AState: TGameState = nil): Word;
    class function FinalizeUserMatch(AFixture: TFixture;
      const ASummary: TMatchRatingSummary;
      AState: TGameState = nil): TBoardEvaluationReport;

    // Season Rollover
    class function ProcessSeasonRollover(AState: TGameState = nil): Boolean;

    // Core Time-Advancement API
    class function AdvanceOneDay(AState: TGameState = nil): TDayTickReport;
    class function AdvanceUntilNextEvent(AMaxDays: Integer = 14;
      AState: TGameState = nil): TDayTickReport;
  end;

implementation

const
  DEFAULT_AUTOSAVE_DAYS = 14;

{ TDayTickReport }

procedure TDayTickReport.Clear;
begin
  NewDate             := 0;
  StopReason          := csNone;
  UserFixture         := nil;
  AIFixturesSimulated := 0;
  WasWeeklyTick       := False;
  WasMonthlyTick      := False;
  WasSeasonRollover   := False;
  WasAutoSaved        := False;
  IsManagerSacked     := False;
end;

{ TCalendarEngine }

class function TCalendarEngine.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

class function TCalendarEngine.DateToISO(ADate: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd', ADate);
end;

class function TCalendarEngine.HasUrgentUserInboxAction(
  AState: TGameState): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (AState = nil) or (AState.UserClubId <= 0) then
    Exit;

  for I := 0 to AState.InboxMessages.Count - 1 do
    if (AState.InboxMessages[I].ClubId = AState.UserClubId) and
       AState.InboxMessages[I].RequiresAction and
       (not AState.InboxMessages[I].IsRead) then
      Exit(True);
end;

class function TCalendarEngine.FindUserFixtureOnDate(AState: TGameState;
  const ADateISO: string): TFixture;
var
  I: Integer;
  F: TFixture;
begin
  Result := nil;
  if (AState = nil) or (AState.UserClubId <= 0) then
    Exit;

  for I := 0 to AState.Fixtures.Count - 1 do
  begin
    F := AState.Fixtures[I];
    if (not F.IsPlayed) and (F.SeasonYear = AState.SeasonYear) and
       (F.MatchDate = ADateISO) and F.InvolvesClub(AState.UserClubId) then
      Exit(F);
  end;
end;

class procedure TCalendarEngine.CheckTransferWindowBoundary(AState: TGameState;
  APrevDate, ANewDate: TDateTime);
var
  WasOpen, IsOpen: Boolean;
begin
  WasOpen := TTransferEngine.IsTransferWindowOpen(APrevDate);
  IsOpen  := TTransferEngine.IsTransferWindowOpen(ANewDate);

  if (not WasOpen) and IsOpen then
    TInboxGenerator.SendTransferWindowNotice(
      True, TTransferEngine.GetTransferWindowName(ANewDate), AState
    )
  else if WasOpen and (not IsOpen) then
    TInboxGenerator.SendTransferWindowNotice(
      False, TTransferEngine.GetTransferWindowName(APrevDate), AState
    );
end;

class procedure TCalendarEngine.DecrementSuspensionsForFixture(
  AState: TGameState; AFixture: TFixture);
  procedure TickClub(AClub: TClub);
  var
    I: Integer;
    P: TPlayer;
  begin
    if AClub = nil then
      Exit;
    for I := 0 to AClub.Squad.Count - 1 do
    begin
      P := AClub.Squad[I];
      if (P <> nil) and (P.SuspensionMatches > 0) then
        Dec(P.SuspensionMatches);
    end;
  end;
begin
  if (AState = nil) or (AFixture = nil) then
    Exit;
  TickClub(AState.FindClubById(AFixture.HomeClubId));
  TickClub(AState.FindClubById(AFixture.AwayClubId));
end;

class procedure TCalendarEngine.ProcessPromotionRelegation(AState: TGameState);
var
  I, J, SwapCount: Integer;
  UpperL, LowerL: TLeague;
  Relegated, Promoted: TClubIdArray;
  C: TClub;
begin
  if (AState = nil) or (AState.Leagues.Count < 2) then
    Exit;

  // Leagues are ordered by Tier ASC (index 0 = Tier 1, index 1 = Tier 2, etc.)
  for I := 0 to AState.Leagues.Count - 2 do
  begin
    UpperL := AState.Leagues[I];
    LowerL := AState.Leagues[I + 1];
    if (UpperL = nil) or (LowerL = nil) then
      Continue;

    Relegated := TLeagueTableEngine.GetRelegatedClubs(UpperL);
    Promoted  := TLeagueTableEngine.GetPromotedClubs(LowerL);
    SwapCount := Min(Length(Relegated), Length(Promoted));

    for J := 0 to SwapCount - 1 do
    begin
      C := AState.FindClubById(Relegated[J]);
      if C <> nil then
      begin
        C.LeagueId := LowerL.Id;
        if C.Reputation > 10 then
          Dec(C.Reputation, 3);
      end;

      C := AState.FindClubById(Promoted[J]);
      if C <> nil then
      begin
        C.LeagueId := UpperL.Id;
        if C.Reputation < 96 then
          Inc(C.Reputation, 4);
      end;
    end;
  end;

  AState.RebuildIndexes;
end;

class procedure TCalendarEngine.GenerateSeasonFixturesInMemory(
  AState: TGameState; ASeasonYear: Integer);
var
  LIdx, N, Half, RoundIdx, MatchIdx, I, TempId: Integer;
  HomeId, AwayId, ActualMD: Integer;
  L: TLeague;
  ClubIds: array of Integer;
  StartDate, MatchDate: TDateTime;
  SwapHomeAway: Boolean;
  F: TFixture;
  HomeC, AwayC: TClub;
begin
  if AState = nil then
    Exit;

  // Anchor matchday 1 on the first Saturday of MatchStartMonth (August)
  StartDate := EncodeDate(ASeasonYear, ConfigManager.LeagueRules.MatchStartMonth, 1);
  while DayOfTheWeek(StartDate) <> DaySaturday do
    StartDate := IncDay(StartDate, 1);

  for LIdx := 0 to AState.Leagues.Count - 1 do
  begin
    L := AState.Leagues[LIdx];
    if (L = nil) or (L.Clubs.Count < 2) then
      Continue;

    N := L.Clubs.Count;
    if (N mod 2) <> 0 then
      Continue;

    SetLength(ClubIds, N);
    for I := 0 to N - 1 do
      ClubIds[I] := L.Clubs[I].Id;

    Half := N div 2;

    // Double Round-Robin via Circle Method
    for RoundIdx := 0 to N - 2 do
    begin
      MatchDate := IncDay(StartDate, RoundIdx * 7);
      SwapHomeAway := (RoundIdx mod 2) = 1;

      for MatchIdx := 0 to Half - 1 do
      begin
        HomeId := ClubIds[MatchIdx];
        AwayId := ClubIds[N - 1 - MatchIdx];

        if (MatchIdx = 0) and SwapHomeAway then
        begin
          TempId := HomeId;
          HomeId := AwayId;
          AwayId := TempId;
        end;

        HomeC := AState.FindClubById(HomeId);
        AwayC := AState.FindClubById(AwayId);

        // Leg 1
        ActualMD := RoundIdx + 1;
        F := TFixture.Create;
        F.Id         := 0;
        F.SeasonYear := SmallInt(ASeasonYear);
        F.LeagueId   := L.Id;
        F.Matchday   := Byte(ActualMD);
        F.MatchDate  := DateToISO(MatchDate);
        F.HomeClubId := HomeId;
        F.AwayClubId := AwayId;
        if HomeC <> nil then F.HomeClubName := HomeC.Name;
        if AwayC <> nil then F.AwayClubName := AwayC.Name;
        AState.Fixtures.Add(F);

        // Leg 2 (Swapped Home/Away)
        ActualMD := (N - 1) + RoundIdx + 1;
        F := TFixture.Create;
        F.Id         := 0;
        F.SeasonYear := SmallInt(ASeasonYear);
        F.LeagueId   := L.Id;
        F.Matchday   := Byte(ActualMD);
        F.MatchDate  := DateToISO(IncDay(StartDate, (ActualMD - 1) * 7));
        F.HomeClubId := AwayId;
        F.AwayClubId := HomeId;
        if AwayC <> nil then F.HomeClubName := AwayC.Name;
        if HomeC <> nil then F.AwayClubName := HomeC.Name;
        AState.Fixtures.Add(F);
      end;

      // Rotate ClubIds[1..N-1] clockwise
      TempId := ClubIds[N - 1];
      for I := N - 1 downto 2 do
        ClubIds[I] := ClubIds[I - 1];
      ClubIds[1] := TempId;
    end;
  end;
end;

class function TCalendarEngine.FindNextUserFixture(
  AState: TGameState): TFixture;
var
  State: TGameState;
  I: Integer;
  F: TFixture;
  BestDate: string;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (State.UserClubId <= 0) then
    Exit;

  BestDate := '';
  for I := 0 to State.Fixtures.Count - 1 do
  begin
    F := State.Fixtures[I];
    if (not F.IsPlayed) and (F.SeasonYear = State.SeasonYear) and
       F.InvolvesClub(State.UserClubId) then
    begin
      if (Result = nil) or (F.MatchDate < BestDate) then
      begin
        Result := F;
        BestDate := F.MatchDate;
      end;
    end;
  end;
end;

class function TCalendarEngine.GetDaysUntilNextUserMatch(
  AState: TGameState): Integer;
var
  State: TGameState;
  NextF: TFixture;
  Y, M, D: Word;
  FDate: TDateTime;
begin
  Result := -1;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  NextF := FindNextUserFixture(State);
  if (NextF = nil) or (Length(NextF.MatchDate) <> 10) then
    Exit;

  Y := StrToIntDef(Copy(NextF.MatchDate, 1, 4), 0);
  M := StrToIntDef(Copy(NextF.MatchDate, 6, 2), 0);
  D := StrToIntDef(Copy(NextF.MatchDate, 9, 2), 0);
  if TryEncodeDate(Y, M, D, FDate) then
    Result := DaysBetween(FDate, State.CurrentDate);
end;

class function TCalendarEngine.AreAllLeaguesComplete(
  AState: TGameState): Boolean;
var
  State: TGameState;
  I: Integer;
begin
  Result := False;
  State := ResolveState(AState);
  if (State = nil) or (State.Leagues.Count = 0) then
    Exit;

  for I := 0 to State.Leagues.Count - 1 do
    if not TLeagueTableEngine.IsLeagueSeasonComplete(State.Leagues[I].Id, State) then
      Exit(False);

  Result := True;
end;

class function TCalendarEngine.SimulateBackgroundFixturesForDate(
  const ADateISO: string; AState: TGameState): Word;
var
  State: TGameState;
  I: Integer;
  F: TFixture;
  HomeC, AwayC: TClub;
  Summary: TMatchRatingSummary;
begin
  Result := 0;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  for I := 0 to State.Fixtures.Count - 1 do
  begin
    F := State.Fixtures[I];
    if F.IsPlayed or (F.SeasonYear <> State.SeasonYear) or
       (F.MatchDate <> ADateISO) then
      Continue;

    // Never auto-simulate the human user's fixture here
    if F.InvolvesClub(State.UserClubId) then
      Continue;

    HomeC := State.FindClubById(F.HomeClubId);
    AwayC := State.FindClubById(F.AwayClubId);
    if (HomeC = nil) or (AwayC = nil) then
      Continue;

    if TMatchEngine.QuickSimulateFixture(F, HomeC, AwayC, Summary) then
    begin
      DecrementSuspensionsForFixture(State, F);
      TLeagueTableEngine.ApplyFixtureResult(F, State);
      TEconomyEngine.ProcessMatchdayRevenue(F, State);
      Inc(Result);
    end;
  end;

  if Result > 0 then
    State.MarkDirty;
end;

class function TCalendarEngine.FinalizeUserMatch(AFixture: TFixture;
  const ASummary: TMatchRatingSummary;
  AState: TGameState): TBoardEvaluationReport;
var
  State: TGameState;
  GateRev: Int64;
begin
  Result.Clear;
  State := ResolveState(AState);
  if (State = nil) or (AFixture = nil) or (not AFixture.IsPlayed) then
    Exit;

  DecrementSuspensionsForFixture(State, AFixture);
  TLeagueTableEngine.ApplyFixtureResult(AFixture, State);
  GateRev := TEconomyEngine.ProcessMatchdayRevenue(AFixture, State);

  // Simulate any remaining AI fixtures scheduled on the same matchday
  SimulateBackgroundFixturesForDate(AFixture.MatchDate, State);

  TInboxGenerator.SendPostMatchReport(
    AFixture, ASummary.MOTM.PlayerName, ASummary.MOTM.Rating, GateRev, State
  );

  Result := TBoardEngine.EvaluatePostMatch(AFixture, State);
  State.MarkDirty;
end;

class function TCalendarEngine.ProcessSeasonRollover(
  AState: TGameState): Boolean;
var
  State: TGameState;
  I: Integer;
  L: TLeague;
  Hist: TSeasonHistory;
  BoardRep: TBoardEvaluationReport;
  UserClub: TClub;
  NewSeasonYear: Integer;
begin
  Result := False;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  // 1. Archive Season History & Send League Awards
  for I := 0 to State.Leagues.Count - 1 do
  begin
    L := State.Leagues[I];
    if L = nil then
      Continue;

    Hist := TLeagueTableEngine.BuildSeasonHistoryEntry(L, State);
    if Hist <> nil then
    begin
      State.SeasonHistory.Add(Hist);
      UserClub := State.GetUserClub;
      if (UserClub <> nil) and (UserClub.LeagueId = L.Id) then
        TInboxGenerator.SendSeasonEndAwards(
          L, Hist.ChampionName, Hist.TopScorerName, Hist.TopScorerGoals, State
        );
    end;
  end;

  // 2. End-of-Season Finances & Board Verdict
  TEconomyEngine.ProcessAllClubsSeasonEndFinances(State);
  BoardRep := TBoardEngine.ProcessSeasonEndReview(State);

  // 3. Promotion & Relegation across League Tiers
  ProcessPromotionRelegation(State);

  // 4. Advance Season Year & Process Player Aging, Retirements, Expiries, Youth Intake
  NewSeasonYear := State.SeasonYear + 1;
  State.SeasonYear := SmallInt(NewSeasonYear);
  TPlayerLifecycleEngine.ProcessSeasonRollover(NewSeasonYear, State);
  TAcademyRegenEngine.ReplenishFreeAgentPool(45, NewSeasonYear, State);

  // 5. Recalculate Board Targets & Seed New Season Fixtures + Standings
  TBoardEngine.RecalculateAllClubTargets(State);
  State.Fixtures.Clear;
  GenerateSeasonFixturesInMemory(State, NewSeasonYear);

  for I := 0 to State.Leagues.Count - 1 do
    State.Leagues[I].InitStandings(NewSeasonYear);

  // 6. Send New Season Briefing to User
  UserClub := State.GetUserClub;
  if UserClub <> nil then
    TInboxGenerator.SendSeasonStartBriefing(
      UserClub, State.FindLeagueById(UserClub.LeagueId), State
    );

  State.MarkDirty;
  Result := not BoardRep.IsSacked;
end;

class function TCalendarEngine.AdvanceOneDay(
  AState: TGameState): TDayTickReport;
var
  State: TGameState;
  PrevDate, TomorrowDate: TDateTime;
  TodayISO, TomorrowISO, ErrMsg: string;
  UserMatchTomorrow: TFixture;
  BoardRep: TBoardEvaluationReport;
begin
  Result.Clear;
  State := ResolveState(AState);
  if (State = nil) or (not State.IsCareerLoaded) then
    Exit;

  PrevDate := State.CurrentDate;
  State.CurrentDate := IncDay(PrevDate, 1);
  Inc(State.DaysSinceAutoSave);
  Result.NewDate := State.CurrentDate;
  TodayISO := State.GetCurrentDateISO;

  // 1. Daily Fitness & Injury Recovery
  TTrainingEngine.ProcessAllClubsDailyRecovery(State);

  // 2. Transfer Window Boundary Notices & Daily AI Transfer Market
  CheckTransferWindowBoundary(State, PrevDate, State.CurrentDate);
  TTransferEngine.ProcessDailyTransferMarket(State);

  // 3. Weekly Cycle (Every Monday): Economy & Training
  if DayOfTheWeek(State.CurrentDate) = DayMonday then
  begin
    Result.WasWeeklyTick := True;
    TEconomyEngine.ProcessAllClubsWeeklyFinances(State);
    TTrainingEngine.ProcessAllClubsWeeklyTraining(State);
  end;

  // 4. Monthly Cycle (1st of each Month): Board Review, Expiring Contracts, Inbox Prune
  if DayOf(State.CurrentDate) = 1 then
  begin
    Result.WasMonthlyTick := True;

    // Season Rollover on July 1st once the previous campaign is complete
    if (MonthOf(State.CurrentDate) = 7) and (YearOf(State.CurrentDate) > State.SeasonYear) then
    begin
      Result.WasSeasonRollover := True;
      if not ProcessSeasonRollover(State) then
      begin
        Result.IsManagerSacked := True;
        Result.StopReason := csManagerSacked;
        Exit;
      end;
      Result.StopReason := csSeasonRollover;
    end
    else
    begin
      BoardRep := TBoardEngine.ProcessMonthlyBoardReview(State);
      if BoardRep.IsSacked then
      begin
        Result.IsManagerSacked := True;
        Result.StopReason := csManagerSacked;
        Exit;
      end;

      // Warn user on May 1st about contracts expiring at season end
      if MonthOf(State.CurrentDate) = 5 then
        TPlayerLifecycleEngine.NotifyExpiringContracts(State);
    end;

    TInboxGenerator.PruneOldMessages(State.UserClubId, 120, State);
  end;

  // 5. Pre-Match Preview (1 day before User Matchday)
  TomorrowDate := IncDay(State.CurrentDate, 1);
  TomorrowISO  := DateToISO(TomorrowDate);
  UserMatchTomorrow := FindUserFixtureOnDate(State, TomorrowISO);
  if UserMatchTomorrow <> nil then
    TInboxGenerator.SendPreMatchPreview(UserMatchTomorrow, State);

  // 6. Matchday Check: User Matchday vs Background AI Fixtures
  Result.UserFixture := FindUserFixtureOnDate(State, TodayISO);
  if Result.UserFixture <> nil then
  begin
    Result.StopReason := csUserMatchDay;
  end
  else
  begin
    Result.AIFixturesSimulated := SimulateBackgroundFixturesForDate(TodayISO, State);
  end;

  // 7. Auto-Save Check
  if (State.DaysSinceAutoSave >= DEFAULT_AUTOSAVE_DAYS) and State.IsDirty then
    Result.WasAutoSaved := TSaveLoadManager.AutoSaveIfDue(DEFAULT_AUTOSAVE_DAYS, ErrMsg, State);

  // 8. Check for urgent unread action-required inbox items (e.g. incoming transfer bid)
  if (Result.StopReason = csNone) and HasUrgentUserInboxAction(State) then
    Result.StopReason := csActionRequiredInbox;

  State.MarkDirty;
end;

class function TCalendarEngine.AdvanceUntilNextEvent(AMaxDays: Integer;
  AState: TGameState): TDayTickReport;
var
  State: TGameState;
  DayIdx: Integer;
  StepRep: TDayTickReport;
  TotalAISims: Word;
begin
  Result.Clear;
  State := ResolveState(AState);
  if (State = nil) or (not State.IsCareerLoaded) then
    Exit;

  if AMaxDays < 1 then
    AMaxDays := 1;

  TotalAISims := 0;
  for DayIdx := 1 to AMaxDays do
  begin
    StepRep := AdvanceOneDay(State);
    Inc(TotalAISims, StepRep.AIFixturesSimulated);
    Result := StepRep;
    Result.AIFixturesSimulated := TotalAISims;

    if StepRep.StopReason <> csNone then
      Exit;
  end;

  Result.StopReason := csMaxDaysReached;
end;

end.

