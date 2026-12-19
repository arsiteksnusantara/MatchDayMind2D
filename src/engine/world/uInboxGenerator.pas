unit uInboxGenerator;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes,
  uModelPlayer, uModelClub, uModelLeague, uModelFixture,
  uModelTransfer, uModelInbox,
  uGameState, uLeagueTableEngine;

type
  { Centralized, stateless Inbox Notification & Briefing Generator.
    Produces concise, actionable messages for the user's club with minimal
    string churn and O(N) bounded inbox pruning. }
  TInboxGenerator = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class function FormatMoney(AAmount: Int64): string;
    class function PushMessage(AState: TGameState; AClubId: Integer;
      ACategory: TInboxCategory; const ASender, ASubject, ABody: string;
      ARequiresAction: Boolean = False; AActionType: TInboxActionType = iaNone;
      AActionRefId: Integer = 0): TInboxMessage;
  public
    // Generic Message Helper
    class function SendCustomMessage(AClubId: Integer; ACategory: TInboxCategory;
      const ASender, ASubject, ABody: string; ARequiresAction: Boolean = False;
      AActionType: TInboxActionType = iaNone; AActionRefId: Integer = 0;
      AState: TGameState = nil): TInboxMessage;

    // Career & Season Lifecycle Briefings
    class function SendWelcomeMessage(AClub: TClub;
      AState: TGameState = nil): TInboxMessage;
    class function SendSeasonStartBriefing(AClub: TClub; ALeague: TLeague;
      AState: TGameState = nil): TInboxMessage;
    class function SendSeasonEndAwards(ALeague: TLeague;
      const AChampionName, ATopScorerName: string; ATopScorerGoals: SmallInt;
      AState: TGameState = nil): TInboxMessage;

    // Matchday Briefings
    class function SendPreMatchPreview(AFixture: TFixture;
      AState: TGameState = nil): TInboxMessage;
    class function SendPostMatchReport(AFixture: TFixture;
      const AMOTMName: string = ''; AMOTMRating: Single = 0.0;
      AGateRevenue: Int64 = 0; AState: TGameState = nil): TInboxMessage;

    // Transfers & Market
    class function SendTransferWindowNotice(AIsOpening: Boolean;
      const AWindowName: string; AState: TGameState = nil): TInboxMessage;
    class function SendTransferOfferReceived(AOffer: TTransferOffer;
      AState: TGameState = nil): TInboxMessage;
    class function SendTransferCompleted(APlayer: TPlayer;
      ABuyer, ASeller: TClub; AFee: Int64; AWageWeekly: Integer;
      AState: TGameState = nil): TInboxMessage;

    // Medical, Discipline & Academy
    class function SendInjuryUpdate(APlayer: TPlayer; AIsRecovered: Boolean;
      AState: TGameState = nil): TInboxMessage;
    class function SendSuspensionNotice(APlayer: TPlayer; AMatchBanCount: Byte;
      AState: TGameState = nil): TInboxMessage;
    class function SendYouthIntakeSummary(AClub: TClub;
      AGeneratedCount, AWonderkidCount: Byte; const AHighlightLines: string;
      AState: TGameState = nil): TInboxMessage;

    // Board & Finance
    class function SendFinancialAlert(AClub: TClub;
      const ASubject, ABody: string; AState: TGameState = nil): TInboxMessage;
    class function SendBoardNotice(AClub: TClub; const ASubject, ABody: string;
      ARequiresAction: Boolean = False; AState: TGameState = nil): TInboxMessage;

    // Maintenance: trims oldest read, non-actionable messages above AMaxKeep
    class function PruneOldMessages(AClubId: Integer; AMaxKeep: Integer = 120;
      AState: TGameState = nil): Integer;
  end;

implementation

{ TInboxGenerator }

class function TInboxGenerator.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

class function TInboxGenerator.FormatMoney(AAmount: Int64): string;
var
  AbsVal: Int64;
  SignStr: string;
begin
  if AAmount < 0 then
  begin
    SignStr := '-';
    AbsVal := -AAmount;
  end
  else
  begin
    SignStr := '';
    AbsVal := AAmount;
  end;

  if AbsVal >= 1000000 then
    Result := SignStr + '$' + FormatFloat('0.00', AbsVal / 1000000.0) + 'M'
  else if AbsVal >= 1000 then
    Result := SignStr + '$' + FormatFloat('0.0', AbsVal / 1000.0) + 'K'
  else
    Result := SignStr + '$' + IntToStr(AbsVal);
end;

class function TInboxGenerator.PushMessage(AState: TGameState; AClubId: Integer;
  ACategory: TInboxCategory; const ASender, ASubject, ABody: string;
  ARequiresAction: Boolean; AActionType: TInboxActionType;
  AActionRefId: Integer): TInboxMessage;
begin
  Result := nil;
  if (AState = nil) or (AClubId <= 0) then
    Exit;

  Result := TInboxMessage.CreateMessage(
    AClubId,
    AState.GetCurrentDateISO,
    ACategory,
    ASender,
    ASubject,
    ABody,
    ARequiresAction,
    AActionType,
    AActionRefId
  );
  AState.AddInboxMessage(Result);
end;

class function TInboxGenerator.SendCustomMessage(AClubId: Integer;
  ACategory: TInboxCategory; const ASender, ASubject, ABody: string;
  ARequiresAction: Boolean; AActionType: TInboxActionType;
  AActionRefId: Integer; AState: TGameState): TInboxMessage;
var
  State: TGameState;
begin
  State := ResolveState(AState);
  Result := PushMessage(State, AClubId, ACategory, ASender, ASubject, ABody,
    ARequiresAction, AActionType, AActionRefId);
end;

class function TInboxGenerator.SendWelcomeMessage(AClub: TClub;
  AState: TGameState): TInboxMessage;
var
  State: TGameState;
  Body: string;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (AClub = nil) or (not AClub.IsUserClub) then
    Exit;

  Body :=
    'Welcome to ' + AClub.Name + ', ' + State.ManagerName + '.' + LineEnding +
    'Season Target: Finish Top ' + IntToStr(AClub.BoardTargetRank) + '.' + LineEnding +
    'Transfer Budget: ' + FormatMoney(AClub.TransferBudget) +
    ' | Weekly Wage Budget: ' + FormatMoney(AClub.WageBudgetWeekly) + '.' + LineEnding +
    'Review your squad, finalize your starting XI, and set your weekly training plan.';

  Result := PushMessage(
    State, AClub.Id, icBoard,
    'Board of Directors',
    'Welcome to ' + AClub.Name,
    Body
  );
end;

class function TInboxGenerator.SendSeasonStartBriefing(AClub: TClub;
  ALeague: TLeague; AState: TGameState): TInboxMessage;
var
  State: TGameState;
  LeagueName, Body: string;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (AClub = nil) or (not AClub.IsUserClub) then
    Exit;

  if ALeague <> nil then
    LeagueName := ALeague.Name
  else
    LeagueName := 'the League';

  Body :=
    'The ' + IntToStr(State.SeasonYear) + '/' + IntToStr(State.SeasonYear + 1) +
    ' campaign in ' + LeagueName + ' is about to begin.' + LineEnding +
    'Board Objective: Top ' + IntToStr(AClub.BoardTargetRank) + LineEnding +
    'Cash Balance: ' + FormatMoney(AClub.CashBalance) +
    ' | Transfer Budget: ' + FormatMoney(AClub.TransferBudget) +
    ' | Wage Budget: ' + FormatMoney(AClub.WageBudgetWeekly) + '/wk.';

  Result := PushMessage(
    State, AClub.Id, icBoard,
    'Board of Directors',
    'Season ' + IntToStr(State.SeasonYear) + ' Expectations & Budgets',
    Body
  );
end;

class function TInboxGenerator.SendSeasonEndAwards(ALeague: TLeague;
  const AChampionName, ATopScorerName: string; ATopScorerGoals: SmallInt;
  AState: TGameState): TInboxMessage;
var
  State: TGameState;
  UserClub: TClub;
  Body, LeagueName: string;
begin
  Result := nil;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  UserClub := State.GetUserClub;
  if UserClub = nil then
    Exit;

  if ALeague <> nil then
    LeagueName := ALeague.Name
  else
    LeagueName := 'League';

  Body :=
    LeagueName + ' Season ' + IntToStr(State.SeasonYear) + ' has concluded.' + LineEnding +
    'Champions: ' + AChampionName + LineEnding +
    'Golden Boot: ' + ATopScorerName + ' (' + IntToStr(ATopScorerGoals) + ' goals)';

  Result := PushMessage(
    State, UserClub.Id, icGeneral,
    'League Association',
    LeagueName + ' Season Review & Awards',
    Body
  );
end;

class function TInboxGenerator.SendPreMatchPreview(AFixture: TFixture;
  AState: TGameState): TInboxMessage;
var
  State: TGameState;
  UserClub, OppClub: TClub;
  L: TLeague;
  IsHome: Boolean;
  VenueStr, OppForm, Body: string;
  OppRank: Byte;
  InjCount, SuspCount, I: Integer;
  P: TPlayer;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (AFixture = nil) then
    Exit;

  UserClub := State.GetUserClub;
  if (UserClub = nil) or (not AFixture.InvolvesClub(UserClub.Id)) then
    Exit;

  IsHome := AFixture.HomeClubId = UserClub.Id;
  if IsHome then
  begin
    OppClub := State.FindClubById(AFixture.AwayClubId);
    VenueStr := 'Home (' + UserClub.StadiumName + ')';
  end
  else
  begin
    OppClub := State.FindClubById(AFixture.HomeClubId);
    if OppClub <> nil then
      VenueStr := 'Away (' + OppClub.StadiumName + ')'
    else
      VenueStr := 'Away';
  end;

  if OppClub = nil then
    Exit;

  L := State.FindLeagueById(AFixture.LeagueId);
  OppRank := TLeagueTableEngine.GetClubRank(L, OppClub.Id);
  OppForm := TLeagueTableEngine.GetClubRecentForm(OppClub.Id, 5, State);
  if OppForm = '' then
    OppForm := 'N/A';

  InjCount := 0;
  SuspCount := 0;
  for I := 0 to UserClub.Squad.Count - 1 do
  begin
    P := UserClub.Squad[I];
    if (P = nil) or P.IsRetired then
      Continue;
    if P.IsInjured then
      Inc(InjCount);
    if P.SuspensionMatches > 0 then
      Inc(SuspCount);
  end;

  Body :=
    'Matchday ' + IntToStr(AFixture.Matchday) + ' vs ' + OppClub.Name + LineEnding +
    'Venue: ' + VenueStr + LineEnding +
    'Opponent Rank: #' + IntToStr(OppRank) + ' | Recent Form: ' + OppForm + LineEnding +
    'Squad Availability: ' + IntToStr(InjCount) + ' injured, ' +
    IntToStr(SuspCount) + ' suspended.';

  Result := PushMessage(
    State, UserClub.Id, icMatch,
    'Assistant Manager',
    'Pre-Match Briefing: vs ' + OppClub.ShortName + ' (MD ' + IntToStr(AFixture.Matchday) + ')',
    Body
  );
end;

class function TInboxGenerator.SendPostMatchReport(AFixture: TFixture;
  const AMOTMName: string; AMOTMRating: Single; AGateRevenue: Int64;
  AState: TGameState): TInboxMessage;
var
  State: TGameState;
  UserClub, HomeC, AwayC: TClub;
  HName, AName, OutcomeTag, Body: string;
  UserGF, UserGA: Byte;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (AFixture = nil) or (not AFixture.IsPlayed) then
    Exit;

  UserClub := State.GetUserClub;
  if (UserClub = nil) or (not AFixture.InvolvesClub(UserClub.Id)) then
    Exit;

  HomeC := State.FindClubById(AFixture.HomeClubId);
  AwayC := State.FindClubById(AFixture.AwayClubId);

  if HomeC <> nil then
    HName := HomeC.Name
  else
    HName := AFixture.HomeClubName;

  if AwayC <> nil then
    AName := AwayC.Name
  else
    AName := AFixture.AwayClubName;

  if AFixture.HomeClubId = UserClub.Id then
  begin
    UserGF := AFixture.HomeGoals;
    UserGA := AFixture.AwayGoals;
  end
  else
  begin
    UserGF := AFixture.AwayGoals;
    UserGA := AFixture.HomeGoals;
  end;

  if UserGF > UserGA then
    OutcomeTag := 'Win'
  else if UserGF < UserGA then
    OutcomeTag := 'Defeat'
  else
    OutcomeTag := 'Draw';

  Body :=
    'Final Score: ' + HName + ' ' + IntToStr(AFixture.HomeGoals) + ' - ' +
    IntToStr(AFixture.AwayGoals) + ' ' + AName + LineEnding +
    'Attendance: ' + IntToStr(AFixture.Attendance);

  if AGateRevenue > 0 then
    Body := Body + ' | Gate Receipts: ' + FormatMoney(AGateRevenue);

  if AMOTMName <> '' then
    Body := Body + LineEnding + 'Man of the Match: ' + AMOTMName +
            ' (' + FormatFloat('0.0', AMOTMRating) + ')';

  Result := PushMessage(
    State, UserClub.Id, icMatch,
    'Match Analyst',
    'Match Report (' + OutcomeTag + '): ' + IntToStr(AFixture.HomeGoals) +
    '-' + IntToStr(AFixture.AwayGoals) + ' (MD ' + IntToStr(AFixture.Matchday) + ')',
    Body
  );
end;

class function TInboxGenerator.SendTransferWindowNotice(AIsOpening: Boolean;
  const AWindowName: string; AState: TGameState): TInboxMessage;
var
  State: TGameState;
  UserClub: TClub;
  Subj, Body: string;
begin
  Result := nil;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  UserClub := State.GetUserClub;
  if UserClub = nil then
    Exit;

  if AIsOpening then
  begin
    Subj := AWindowName + ' Now Open';
    Body := 'The ' + AWindowName + ' is officially open. Available Transfer Budget: ' +
            FormatMoney(UserClub.TransferBudget) + ' | Weekly Wage Budget: ' +
            FormatMoney(UserClub.WageBudgetWeekly) + '.';
  end
  else
  begin
    Subj := AWindowName + ' Closed';
    Body := 'The ' + AWindowName + ' has closed. Only free-agent signings remain permitted until the next window.';
  end;

  Result := PushMessage(
    State, UserClub.Id, icTransfer,
    'Director of Football',
    Subj,
    Body
  );
end;

class function TInboxGenerator.SendTransferOfferReceived(AOffer: TTransferOffer;
  AState: TGameState): TInboxMessage;
var
  State: TGameState;
  UserClub, BuyerClub: TClub;
  P: TPlayer;
  BuyerName, Body: string;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (AOffer = nil) then
    Exit;

  UserClub := State.GetUserClub;
  if (UserClub = nil) or (AOffer.ToClubId <> UserClub.Id) then
    Exit;

  P := State.FindPlayerById(AOffer.PlayerId);
  if P = nil then
    Exit;

  BuyerClub := State.FindClubById(AOffer.FromClubId);
  if BuyerClub <> nil then
    BuyerName := BuyerClub.Name
  else
    BuyerName := 'A rival club';

  Body :=
    BuyerName + ' have tabled a bid of ' + FormatMoney(AOffer.OfferFee) +
    ' for ' + P.GetFullName + ' (' + PosToStr(P.Position) + ', Age ' +
    IntToStr(P.Age) + ').' + LineEnding +
    'Current Market Valuation: ' + FormatMoney(P.MarketValue) + '.' + LineEnding +
    'Respond via the Transfer Hub before the offer expires.';

  Result := PushMessage(
    State, UserClub.Id, icTransfer,
    'Director of Football',
    'Transfer Offer: ' + P.GetFullName + ' (' + FormatMoney(AOffer.OfferFee) + ')',
    Body,
    True,
    iaTransferOffer,
    AOffer.Id
  );
end;

class function TInboxGenerator.SendTransferCompleted(APlayer: TPlayer;
  ABuyer, ASeller: TClub; AFee: Int64; AWageWeekly: Integer;
  AState: TGameState): TInboxMessage;
var
  State: TGameState;
  Body, SellerName, BuyerName: string;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (APlayer = nil) then
    Exit;

  if (ABuyer <> nil) and ABuyer.IsUserClub then
  begin
    if ASeller <> nil then
      SellerName := ASeller.Name
    else
      SellerName := 'Free Agency';

    Body :=
      APlayer.GetFullName + ' (' + PosToStr(APlayer.Position) + ') has completed a move from ' +
      SellerName + ' for ' + FormatMoney(AFee) + ' on ' + FormatMoney(AWageWeekly) + '/wk.';

    Result := PushMessage(
      State, ABuyer.Id, icTransfer,
      'Director of Football',
      'Signing Confirmed: ' + APlayer.GetFullName,
      Body
    );
  end
  else if (ASeller <> nil) and ASeller.IsUserClub then
  begin
    if ABuyer <> nil then
      BuyerName := ABuyer.Name
    else
      BuyerName := 'another club';

    Body :=
      APlayer.GetFullName + ' has finalized a transfer to ' + BuyerName +
      ' for a fee of ' + FormatMoney(AFee) + '.';

    Result := PushMessage(
      State, ASeller.Id, icTransfer,
      'Director of Football',
      'Transfer Out: ' + APlayer.GetFullName,
      Body
    );
  end;
end;

class function TInboxGenerator.SendInjuryUpdate(APlayer: TPlayer;
  AIsRecovered: Boolean; AState: TGameState): TInboxMessage;
var
  State: TGameState;
  UserClub: TClub;
  Subj, Body: string;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (APlayer = nil) then
    Exit;

  UserClub := State.GetUserClub;
  if (UserClub = nil) or (APlayer.ClubId <> UserClub.Id) then
    Exit;

  if AIsRecovered then
  begin
    Subj := 'Injury Cleared: ' + APlayer.GetFullName;
    Body := APlayer.GetFullName + ' has been cleared by the medical team and resumed full training.';
  end
  else
  begin
    Subj := 'Injury Report: ' + APlayer.GetFullName;
    Body := APlayer.GetFullName + ' has sustained a ' + APlayer.InjuryType +
            ' and is expected to be sidelined for approximately ' +
            IntToStr(APlayer.InjuryDays) + ' days.';
  end;

  Result := PushMessage(
    State, UserClub.Id, icMedical,
    'Head of Medical',
    Subj,
    Body
  );
end;

class function TInboxGenerator.SendSuspensionNotice(APlayer: TPlayer;
  AMatchBanCount: Byte; AState: TGameState): TInboxMessage;
var
  State: TGameState;
  UserClub: TClub;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (APlayer = nil) or (AMatchBanCount = 0) then
    Exit;

  UserClub := State.GetUserClub;
  if (UserClub = nil) or (APlayer.ClubId <> UserClub.Id) then
    Exit;

  Result := PushMessage(
    State, UserClub.Id, icGeneral,
    'Disciplinary Committee',
    'Suspension Confirmed: ' + APlayer.GetFullName,
    APlayer.GetFullName + ' has received a ' + IntToStr(AMatchBanCount) +
    '-match domestic suspension and will be unavailable for selection.'
  );
end;

class function TInboxGenerator.SendYouthIntakeSummary(AClub: TClub;
  AGeneratedCount, AWonderkidCount: Byte; const AHighlightLines: string;
  AState: TGameState): TInboxMessage;
var
  State: TGameState;
  Subj, Body: string;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (AClub = nil) or (not AClub.IsUserClub) or
     (AGeneratedCount = 0) then
    Exit;

  if AWonderkidCount > 0 then
    Subj := 'Youth Intake: Wonderkid Emerges! (' + IntToStr(AGeneratedCount) + ' Players)'
  else
    Subj := 'Annual Youth Intake (' + IntToStr(AGeneratedCount) + ' Players)';

  Body := 'Our academy has promoted ' + IntToStr(AGeneratedCount) +
          ' new prospects into the youth ranks:' + LineEnding + AHighlightLines;

  Result := PushMessage(
    State, AClub.Id, icAcademy,
    'Head of Youth Development',
    Subj,
    Body
  );
end;

class function TInboxGenerator.SendFinancialAlert(AClub: TClub;
  const ASubject, ABody: string; AState: TGameState): TInboxMessage;
var
  State: TGameState;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (AClub = nil) or (not AClub.IsUserClub) then
    Exit;

  Result := PushMessage(
    State, AClub.Id, icBoard,
    'Club Finance Director',
    ASubject,
    ABody
  );
end;

class function TInboxGenerator.SendBoardNotice(AClub: TClub;
  const ASubject, ABody: string; ARequiresAction: Boolean;
  AState: TGameState): TInboxMessage;
var
  State: TGameState;
  ActType: TInboxActionType;
begin
  Result := nil;
  State := ResolveState(AState);
  if (State = nil) or (AClub = nil) or (not AClub.IsUserClub) then
    Exit;

  if ARequiresAction then
    ActType := iaBoardMeeting
  else
    ActType := iaNone;

  Result := PushMessage(
    State, AClub.Id, icBoard,
    'Board of Directors',
    ASubject,
    ABody,
    ARequiresAction,
    ActType,
    0
  );
end;

class function TInboxGenerator.PruneOldMessages(AClubId: Integer;
  AMaxKeep: Integer; AState: TGameState): Integer;
var
  State: TGameState;
  ClubMsgCount, Excess, I: Integer;
  M: TInboxMessage;
begin
  Result := 0;
  State := ResolveState(AState);
  if (State = nil) or (AClubId <= 0) or (AMaxKeep <= 0) then
    Exit;

  ClubMsgCount := 0;
  for I := 0 to State.InboxMessages.Count - 1 do
    if State.InboxMessages[I].ClubId = AClubId then
      Inc(ClubMsgCount);

  Excess := ClubMsgCount - AMaxKeep;
  if Excess <= 0 then
    Exit;

  // InboxMessages is newest-first or append-ordered; scan from oldest end
  for I := State.InboxMessages.Count - 1 downto 0 do
  begin
    M := State.InboxMessages[I];
    if (M <> nil) and (M.ClubId = AClubId) and M.IsRead and (not M.RequiresAction) then
    begin
      State.InboxMessages.Delete(I);
      Inc(Result);
      Dec(Excess);
      if Excess <= 0 then
        Break;
    end;
  end;

  if Result > 0 then
    State.MarkDirty;
end;

end.

