unit uTransferEngine;

{$mode objfpc}{$H+}
 {$modeswitch advancedrecords}
interface

uses
  SysUtils, DateUtils, Math,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelClub, uModelTransfer, uModelInbox,
  uGameState, uEconomyEngine, uPlayerLifecycleEngine;

type
  { Outcome classification for a transfer offer or free-agent negotiation }
  TTransferOutcome = (
    toInvalid,
    toPendingUserResponse,
    toRejectedByClub,
    toRejectedByPlayer,
    toInsufficientFunds,
    toWindowClosed,
    toCompleted
  );

  { Stack-allocated result of a single transfer negotiation attempt }
  TTransferNegotiationResult = record
    Outcome: TTransferOutcome;
    OfferId: Integer;
    AskingPrice: Int64;
    DemandedWage: Integer;
    Message: string;

    procedure Clear; inline;
  end;

  { Stack-allocated summary of a daily AI transfer market tick }
  TDailyTransferSummary = record
    WindowOpen: Boolean;
    OffersCreated: Word;
    TransfersCompleted: Word;
    OffersRejected: Word;
    OffersExpired: Word;

    procedure Clear; inline;
  end;

  { High-efficiency Transfer Market, Negotiation & AI Recruitment Engine.
    Uses bounded random sampling for O(1)-amortized daily AI scouting/bidding,
    stack-allocated result records, and atomic club/squad/economy settlement. }
  TTransferEngine = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class function RandUnit: Double; inline;
    class function FindOfferById(AState: TGameState; AOfferId: Integer): TTransferOffer;
    class function HasPendingOfferForPlayer(AState: TGameState;
      AFromClubId, APlayerId: Integer): Boolean;
    class function PickUnusedShirtNumber(AClub: TClub): Byte;
    class procedure ClearPlayerFromTactics(AClub: TClub; APlayerId: Integer);
    class function EvaluatePlayerAcceptance(APlayer: TPlayer; ABuyer: TClub;
      AOfferedWage: Integer): Boolean;
    class function EvaluateAIClubAcceptance(ASeller: TClub; APlayer: TPlayer;
      AOfferedFee: Int64; ASeasonYear: Integer): Boolean;
    class function PickWeakestPosGroup(AClub: TClub): Byte;
    class function PlayerMatchesPosGroup(APos: TPlayerPosition; AGroup: Byte): Boolean; inline;
    class function FindAITransferTarget(ABuyer: TClub; APosGroup: Byte;
      AState: TGameState): TPlayer;
    class procedure NotifyUserInbox(AState: TGameState; AClub: TClub;
      const ASubject, ABody: string; ARequiresAction: Boolean = False;
      AActionRefId: Integer = 0);
  public
    // Window & Market Valuation Queries
    class function IsTransferWindowOpen(ADate: TDateTime): Boolean; inline;
    class function GetTransferWindowName(ADate: TDateTime): string; inline;
    class function CalcAskingPrice(APlayer: TPlayer; ASeller: TClub;
      ASeasonYear: Integer): Int64;
    class function CalcDemandedWage(APlayer: TPlayer; ABuyer: TClub): Integer;

    // Squad Transfer Status
    class procedure SetPlayerTransferListed(APlayer: TPlayer; AListed: Boolean;
      AState: TGameState = nil);

    // Core Negotiation & Execution API
    class function SubmitTransferOffer(ABuyer: TClub; APlayer: TPlayer;
      AOfferFee: Int64; AOfferWageWeekly: Integer;
      AState: TGameState = nil): TTransferNegotiationResult;
    class function SignFreeAgent(ABuyer: TClub; APlayer: TPlayer;
      AOfferWageWeekly: Integer; AContractYears: Byte = 2;
      AState: TGameState = nil): TTransferNegotiationResult;

    class function AcceptIncomingOffer(AOfferId: Integer;
      AState: TGameState = nil): TTransferNegotiationResult;
    class function RejectIncomingOffer(AOfferId: Integer;
      AState: TGameState = nil): Boolean;
    class function CancelOutgoingOffer(AOfferId: Integer;
      AState: TGameState = nil): Boolean;

    class function CompleteTransfer(AOffer: TTransferOffer;
      out AErrorMsg: string; AState: TGameState = nil): Boolean;

    // Daily Simulation Tick (Pending Offers + AI Market Activity)
    class function ProcessDailyTransferMarket(
      AState: TGameState = nil): TDailyTransferSummary;
  end;

implementation

const
  MIN_SQUAD_TO_SELL       = 17;
  MAX_AI_SQUAD_CAP        = 28;
  AI_CLUBS_PER_DAY_SAMPLE = 5;
  AI_PLAYERS_PER_SCAN     = 48;
  OFFER_EXPIRY_DAYS       = 10;

{ TTransferNegotiationResult }

procedure TTransferNegotiationResult.Clear;
begin
  Outcome      := toInvalid;
  OfferId      := 0;
  AskingPrice  := 0;
  DemandedWage := 0;
  Message      := '';
end;

{ TDailyTransferSummary }

procedure TDailyTransferSummary.Clear;
begin
  WindowOpen         := False;
  OffersCreated      := 0;
  TransfersCompleted := 0;
  OffersRejected     := 0;
  OffersExpired      := 0;
end;

{ TTransferEngine }

class function TTransferEngine.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

class function TTransferEngine.RandUnit: Double;
begin
  Result := GameRNG.RandRangeInt(0, 10000) * 0.0001;
end;

class function TTransferEngine.FindOfferById(AState: TGameState;
  AOfferId: Integer): TTransferOffer;
var
  I: Integer;
begin
  if (AState = nil) or (AOfferId <= 0) then
    Exit(nil);

  for I := 0 to AState.TransferOffers.Count - 1 do
    if AState.TransferOffers[I].Id = AOfferId then
      Exit(AState.TransferOffers[I]);

  Result := nil;
end;

class function TTransferEngine.HasPendingOfferForPlayer(AState: TGameState;
  AFromClubId, APlayerId: Integer): Boolean;
var
  I: Integer;
  O: TTransferOffer;
begin
  if AState = nil then
    Exit(False);

  for I := 0 to AState.TransferOffers.Count - 1 do
  begin
    O := AState.TransferOffers[I];
    if (O.Status = tosPending) and (O.FromClubId = AFromClubId) and
       (O.PlayerId = APlayerId) then
      Exit(True);
  end;
  Result := False;
end;

class function TTransferEngine.PickUnusedShirtNumber(AClub: TClub): Byte;
var
  Used: array[1..99] of Boolean;
  I: Integer;
  Num: Byte;
begin
  if AClub = nil then
    Exit(Byte(GameRNG.RandRangeInt(1, 99)));

  FillChar(Used, SizeOf(Used), 0);
  for I := 0 to AClub.Squad.Count - 1 do
  begin
    Num := AClub.Squad[I].ShirtNumber;
    if (Num >= 1) and (Num <= 99) then
      Used[Num] := True;
  end;

  for I := 1 to 99 do
    if not Used[I] then
      Exit(Byte(I));

  Result := 99;
end;

class procedure TTransferEngine.ClearPlayerFromTactics(AClub: TClub;
  APlayerId: Integer);
var
  I: Integer;
begin
  if (AClub = nil) or (AClub.Tactics = nil) or (APlayerId <= 0) then
    Exit;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
    if AClub.Tactics.Slots[I].PlayerId = APlayerId then
      AClub.Tactics.Slots[I].PlayerId := 0;
end;

class function TTransferEngine.IsTransferWindowOpen(ADate: TDateTime): Boolean;
var
  M: Word;
begin
  M := MonthOf(ADate);
  // Summer Window (Jul-Aug) & Winter Window (Jan)
  Result := (M = 1) or (M = 7) or (M = 8);
end;

class function TTransferEngine.GetTransferWindowName(ADate: TDateTime): string;
var
  M: Word;
begin
  M := MonthOf(ADate);
  if M = 1 then
    Result := 'Winter Window'
  else if (M = 7) or (M = 8) then
    Result := 'Summer Window'
  else
    Result := 'Closed';
end;

class function TTransferEngine.CalcAskingPrice(APlayer: TPlayer;
  ASeller: TClub; ASeasonYear: Integer): Int64;
var
  BaseVal: Double;
  YearsLeft: Integer;
begin
  if (APlayer = nil) or (APlayer.ClubId <= 0) then
    Exit(0);

  BaseVal := Max(5000.0, Double(APlayer.MarketValue));

  if APlayer.IsTransferListed then
    BaseVal := BaseVal * 0.82
  else
    BaseVal := BaseVal * 1.18;

  // Contract leverage
  YearsLeft := APlayer.ContractEndYear - ASeasonYear;
  if YearsLeft <= 0 then
    BaseVal := BaseVal * 0.55
  else if YearsLeft = 1 then
    BaseVal := BaseVal * 0.80
  else if YearsLeft >= 3 then
    BaseVal := BaseVal * 1.15;

  // High-potential youth command a premium
  if (APlayer.Age <= 21) and (APlayer.Potential >= 80) then
    BaseVal := BaseVal * 1.25;

  // Thin squad reluctance
  if (ASeller <> nil) and (ASeller.Squad.Count <= MIN_SQUAD_TO_SELL + 2) and
     (not APlayer.IsTransferListed) then
    BaseVal := BaseVal * 1.35;

  Result := Round(BaseVal / 1000.0) * 1000;
  if Result < 5000 then
    Result := 5000;
end;

class function TTransferEngine.CalcDemandedWage(APlayer: TPlayer;
  ABuyer: TClub): Integer;
var
  FairWage, CurrentWage: Double;
  RepDiff: Integer;
  Mult: Double;
begin
  if APlayer = nil then
    Exit(500);

  FairWage := TPlayerLifecycleEngine.CalcFairWeeklyWage(APlayer);
  CurrentWage := APlayer.WageWeekly;

  if APlayer.ClubId <= 0 then
    // Free agents accept close to fair market wage
    Mult := 0.92
  else
  begin
    if CurrentWage > FairWage then
      FairWage := CurrentWage;
    Mult := 1.10;
  end;

  // Players demand more to step down in club reputation, less to join a bigger club
  if ABuyer <> nil then
  begin
    RepDiff := Integer(ABuyer.Reputation) - Integer(APlayer.GetOverallRating);
    if RepDiff < -10 then
      Mult := Mult + 0.18
    else if RepDiff > 12 then
      Mult := Mult - 0.08;
  end;

  Result := Round((FairWage * Mult) / 50.0) * 50;
  if Result < 250 then
    Result := 250;
end;

class function TTransferEngine.EvaluatePlayerAcceptance(APlayer: TPlayer;
  ABuyer: TClub; AOfferedWage: Integer): Boolean;
var
  Demanded: Integer;
  Ratio: Double;
begin
  if (APlayer = nil) or (ABuyer = nil) then
    Exit(False);

  // Elite players refuse much smaller clubs unless unemployed or overpaid
  if (APlayer.ClubId > 0) and (APlayer.GetOverallRating > ABuyer.Reputation + 18) and
     (not APlayer.IsTransferListed) then
    Exit(False);

  Demanded := CalcDemandedWage(APlayer, ABuyer);
  if Demanded <= 0 then
    Exit(True);

  Ratio := AOfferedWage / Demanded;
  if Ratio >= 1.0 then
    Result := True
  else if Ratio >= 0.88 then
    Result := RandUnit < ((Ratio - 0.85) * 4.5)
  else
    Result := False;
end;

class function TTransferEngine.EvaluateAIClubAcceptance(ASeller: TClub;
  APlayer: TPlayer; AOfferedFee: Int64; ASeasonYear: Integer): Boolean;
var
  Asking: Int64;
  Ratio: Double;
begin
  if (ASeller = nil) or (APlayer = nil) then
    Exit(False);

  // Protect minimum matchday squad depth unless player is transfer-listed
  if (ASeller.Squad.Count <= MIN_SQUAD_TO_SELL) and (not APlayer.IsTransferListed) then
    Exit(False);

  Asking := CalcAskingPrice(APlayer, ASeller, ASeasonYear);
  if Asking <= 0 then
    Exit(True);

  Ratio := AOfferedFee / Asking;
  if Ratio >= 1.05 then
    Result := True
  else if Ratio >= 0.90 then
    Result := RandUnit < ((Ratio - 0.85) * 4.0)
  else
    Result := False;
end;

class procedure TTransferEngine.NotifyUserInbox(AState: TGameState;
  AClub: TClub; const ASubject, ABody: string; ARequiresAction: Boolean;
  AActionRefId: Integer);
var
  Msg: TInboxMessage;
  ActType: TInboxActionType;
begin
  if (AState = nil) or (AClub = nil) or (not AClub.IsUserClub) then
    Exit;

  if ARequiresAction then
    ActType := iaTransferOffer
  else
    ActType := iaNone;

  Msg := TInboxMessage.CreateMessage(
    AClub.Id,
    AState.GetCurrentDateISO,
    icTransfer,
    'Director of Football',
    ASubject,
    ABody,
    ARequiresAction,
    ActType,
    AActionRefId
  );
  AState.AddInboxMessage(Msg);
end;

class procedure TTransferEngine.SetPlayerTransferListed(APlayer: TPlayer;
  AListed: Boolean; AState: TGameState);
var
  State: TGameState;
begin
  if APlayer = nil then
    Exit;

  if APlayer.IsTransferListed <> AListed then
  begin
    APlayer.IsTransferListed := AListed;
    if AListed then
      APlayer.Morale := Byte(ClampInt(Integer(APlayer.Morale) - 8, 0, 100));

    State := ResolveState(AState);
    if State <> nil then
      State.MarkDirty;
  end;
end;

class function TTransferEngine.CompleteTransfer(AOffer: TTransferOffer;
  out AErrorMsg: string; AState: TGameState): Boolean;
var
  State: TGameState;
  Buyer, Seller: TClub;
  P: TPlayer;
  OldIdx, ContractYrs: Integer;
begin
  Result := False;
  AErrorMsg := '';

  State := ResolveState(AState);
  if (State = nil) or (AOffer = nil) then
  begin
    AErrorMsg := 'Invalid transfer offer or game state.';
    Exit;
  end;

  Buyer := State.FindClubById(AOffer.FromClubId);
  P     := State.FindPlayerById(AOffer.PlayerId);
  if (Buyer = nil) or (P = nil) or P.IsRetired then
  begin
    AOffer.Status := tosRejected;
    AErrorMsg := 'Buyer club or player no longer valid.';
    Exit;
  end;

  Seller := nil;
  if P.ClubId > 0 then
    Seller := State.FindClubById(P.ClubId);

  if (Seller <> nil) and (Seller.Id = Buyer.Id) then
  begin
    AOffer.Status := tosRejected;
    AErrorMsg := 'Player already belongs to the buying club.';
    Exit;
  end;

  // Verify final financial solvency before mutating club/player state
  if not TEconomyEngine.CanAffordTransfer(Buyer, AOffer.OfferFee, AOffer.OfferWageWeekly) then
  begin
    AOffer.Status := tosRejected;
    AErrorMsg := 'Buying club cannot afford the transfer fee or weekly wage.';
    Exit;
  end;

  // 1. Settle Transfer Fee
  if AOffer.OfferFee > 0 then
  begin
    if not TEconomyEngine.SettleTransferFee(Buyer, Seller, AOffer.OfferFee, P.GetFullName, State) then
    begin
      AOffer.Status := tosRejected;
      AErrorMsg := 'Transfer fee settlement failed.';
      Exit;
    end;
  end;

  // 2. Detach from Selling Club
  if Seller <> nil then
  begin
    ClearPlayerFromTactics(Seller, P.Id);
    OldIdx := Seller.Squad.IndexOf(P);
    if OldIdx >= 0 then
      Seller.Squad.Delete(OldIdx);
  end;

  // 3. Attach to Buying Club
  if P.Age <= 25 then
    ContractYrs := 4
  else if P.Age <= 30 then
    ContractYrs := 3
  else
    ContractYrs := 2;

  P.ClubId           := Buyer.Id;
  P.WageWeekly       := AOffer.OfferWageWeekly;
  P.ContractEndYear  := SmallInt(State.SeasonYear + ContractYrs);
  P.IsTransferListed := False;
  P.IsAcademy        := False;
  P.ShirtNumber      := PickUnusedShirtNumber(Buyer);
  P.Morale           := Byte(ClampInt(Integer(P.Morale) + 8, 0, 100));
  P.MarketValue      := TPlayerLifecycleEngine.CalcMarketValue(P, State.SeasonYear);
  if Buyer.IsUserClub then
    P.ScoutedLevel := 1;

  Buyer.Squad.Add(P);

  // 4. Finalize Offer & Cancel any rival pending offers for the same player
  AOffer.Status := tosCompleted;
  for OldIdx := 0 to State.TransferOffers.Count - 1 do
    if (State.TransferOffers[OldIdx] <> AOffer) and
       (State.TransferOffers[OldIdx].PlayerId = P.Id) and
       (State.TransferOffers[OldIdx].Status = tosPending) then
      State.TransferOffers[OldIdx].Status := tosRejected;

  // 5. Notify User if involved as Buyer or Seller
  if Buyer.IsUserClub then
    NotifyUserInbox(
      State, Buyer,
      'Transfer Completed: ' + P.GetFullName,
      P.GetFullName + ' (' + PosToStr(P.Position) + ') has officially joined ' +
      Buyer.Name + ' for a fee of ' + IntToStr(AOffer.OfferFee) +
      ' on ' + IntToStr(AOffer.OfferWageWeekly) + '/wk.'
    )
  else if (Seller <> nil) and Seller.IsUserClub then
    NotifyUserInbox(
      State, Seller,
      'Player Sold: ' + P.GetFullName,
      P.GetFullName + ' has completed a transfer to ' + Buyer.Name +
      ' for a fee of ' + IntToStr(AOffer.OfferFee) + '.'
    );

  State.MarkDirty;
  Result := True;
end;

class function TTransferEngine.SubmitTransferOffer(ABuyer: TClub;
  APlayer: TPlayer; AOfferFee: Int64; AOfferWageWeekly: Integer;
  AState: TGameState): TTransferNegotiationResult;
var
  State: TGameState;
  Seller: TClub;
  Offer: TTransferOffer;
  ErrMsg: string;
begin
  Result.Clear;
  State := ResolveState(AState);
  if (State = nil) or (ABuyer = nil) or (APlayer = nil) or APlayer.IsRetired then
  begin
    Result.Message := 'Invalid transfer parameters.';
    Exit;
  end;

  if APlayer.ClubId = ABuyer.Id then
  begin
    Result.Message := 'Player is already at this club.';
    Exit;
  end;

  // Free agents bypass transfer window restrictions
  if APlayer.ClubId <= 0 then
    Exit(SignFreeAgent(ABuyer, APlayer, AOfferWageWeekly, 2, State));

  if not IsTransferWindowOpen(State.CurrentDate) then
  begin
    Result.Outcome := toWindowClosed;
    Result.Message := 'The transfer window is currently closed.';
    Exit;
  end;

  Seller := State.FindClubById(APlayer.ClubId);
  Result.AskingPrice  := CalcAskingPrice(APlayer, Seller, State.SeasonYear);
  Result.DemandedWage := CalcDemandedWage(APlayer, ABuyer);

  if not TEconomyEngine.CanAffordTransfer(ABuyer, AOfferFee, AOfferWageWeekly) then
  begin
    Result.Outcome := toInsufficientFunds;
    Result.Message := 'Insufficient transfer or weekly wage budget.';
    Exit;
  end;

  // Create persistent offer record
  Offer := TTransferOffer.Create;
  Offer.Id              := -(State.TransferOffers.Count + 1); // Temp unique ID until DB insert
  Offer.PlayerId        := APlayer.Id;
  Offer.FromClubId      := ABuyer.Id;
  Offer.ToClubId        := APlayer.ClubId;
  Offer.OfferFee        := AOfferFee;
  Offer.OfferWageWeekly := AOfferWageWeekly;
  Offer.Status          := tosPending;
  Offer.CreatedDate     := State.GetCurrentDateISO;
  State.TransferOffers.Add(Offer);
  Result.OfferId := Offer.Id;

  // If selling club is the Human User, queue offer in Inbox for manual Accept/Reject
  if (Seller <> nil) and Seller.IsUserClub then
  begin
    Result.Outcome := toPendingUserResponse;
    Result.Message := 'Transfer offer submitted and awaiting board decision.';
    NotifyUserInbox(
      State, Seller,
      'Transfer Offer: ' + APlayer.GetFullName + ' (' + ABuyer.Name + ')',
      ABuyer.Name + ' have submitted an offer of ' + IntToStr(AOfferFee) +
      ' for ' + APlayer.GetFullName + ' (Market Value: ' +
      IntToStr(APlayer.MarketValue) + '). Respond via the Transfer Hub.',
      True,
      Offer.Id
    );
    State.MarkDirty;
    Exit;
  end;

  // AI Selling Club evaluation
  if not EvaluateAIClubAcceptance(Seller, APlayer, AOfferFee, State.SeasonYear) then
  begin
    Offer.Status   := tosRejected;
    Result.Outcome := toRejectedByClub;
    Result.Message := 'The selling club rejected your offer (Valuation ~' +
                      IntToStr(Result.AskingPrice) + ').';
    State.MarkDirty;
    Exit;
  end;

  // Player personal terms evaluation
  if not EvaluatePlayerAcceptance(APlayer, ABuyer, AOfferWageWeekly) then
  begin
    Offer.Status   := tosRejected;
    Result.Outcome := toRejectedByPlayer;
    Result.Message := APlayer.GetFullName + ' rejected personal terms (Demanded ~' +
                      IntToStr(Result.DemandedWage) + '/wk).';
    State.MarkDirty;
    Exit;
  end;

  Offer.Status := tosAccepted;
  if CompleteTransfer(Offer, ErrMsg, State) then
  begin
    Result.Outcome := toCompleted;
    Result.Message := 'Transfer completed for ' + APlayer.GetFullName + '.';
  end
  else
  begin
    Result.Outcome := toInvalid;
    Result.Message := ErrMsg;
  end;
end;

class function TTransferEngine.SignFreeAgent(ABuyer: TClub; APlayer: TPlayer;
  AOfferWageWeekly: Integer; AContractYears: Byte;
  AState: TGameState): TTransferNegotiationResult;
var
  State: TGameState;
  Offer: TTransferOffer;
  ErrMsg: string;
begin
  Result.Clear;
  State := ResolveState(AState);
  if (State = nil) or (ABuyer = nil) or (APlayer = nil) or
     APlayer.IsRetired or (APlayer.ClubId > 0) then
  begin
    Result.Message := 'Player is not an available free agent.';
    Exit;
  end;

  Result.AskingPrice  := 0;
  Result.DemandedWage := CalcDemandedWage(APlayer, ABuyer);

  if not TEconomyEngine.CanAffordTransfer(ABuyer, 0, AOfferWageWeekly) then
  begin
    Result.Outcome := toInsufficientFunds;
    Result.Message := 'Insufficient weekly wage budget.';
    Exit;
  end;

  if not EvaluatePlayerAcceptance(APlayer, ABuyer, AOfferWageWeekly) then
  begin
    Result.Outcome := toRejectedByPlayer;
    Result.Message := APlayer.GetFullName + ' declined the contract offer (Demanded ~' +
                      IntToStr(Result.DemandedWage) + '/wk).';
    Exit;
  end;

  Offer := TTransferOffer.Create;
  Offer.Id              := -(State.TransferOffers.Count + 1);
  Offer.PlayerId        := APlayer.Id;
  Offer.FromClubId      := ABuyer.Id;
  Offer.ToClubId        := 0;
  Offer.OfferFee        := 0;
  Offer.OfferWageWeekly := AOfferWageWeekly;
  Offer.Status          := tosAccepted;
  Offer.CreatedDate     := State.GetCurrentDateISO;
  State.TransferOffers.Add(Offer);
  Result.OfferId := Offer.Id;

  if CompleteTransfer(Offer, ErrMsg, State) then
  begin
    if AContractYears >= 1 then
      APlayer.ContractEndYear := SmallInt(State.SeasonYear + ClampInt(AContractYears, 1, 5));
    Result.Outcome := toCompleted;
    Result.Message := APlayer.GetFullName + ' signed as a free agent.';
  end
  else
  begin
    Result.Outcome := toInvalid;
    Result.Message := ErrMsg;
  end;
end;

class function TTransferEngine.AcceptIncomingOffer(AOfferId: Integer;
  AState: TGameState): TTransferNegotiationResult;
var
  State: TGameState;
  Offer: TTransferOffer;
  Buyer: TClub;
  P: TPlayer;
  ErrMsg: string;
begin
  Result.Clear;
  State := ResolveState(AState);
  Offer := FindOfferById(State, AOfferId);

  if (Offer = nil) or (Offer.Status <> tosPending) then
  begin
    Result.Message := 'Offer not found or no longer pending.';
    Exit;
  end;

  Result.OfferId := Offer.Id;
  Buyer := State.FindClubById(Offer.FromClubId);
  P     := State.FindPlayerById(Offer.PlayerId);

  if (Buyer = nil) or (P = nil) then
  begin
    Offer.Status := tosRejected;
    Result.Message := 'Offer references an invalid club or player.';
    Exit;
  end;

  if not EvaluatePlayerAcceptance(P, Buyer, Offer.OfferWageWeekly) then
  begin
    Offer.Status   := tosRejected;
    Result.Outcome := toRejectedByPlayer;
    Result.Message := P.GetFullName + ' failed to agree personal terms with ' + Buyer.Name + '.';
    State.MarkDirty;
    Exit;
  end;

  Offer.Status := tosAccepted;
  if CompleteTransfer(Offer, ErrMsg, State) then
  begin
    Result.Outcome := toCompleted;
    Result.Message := 'Offer accepted and transfer completed.';
  end
  else
  begin
    Result.Outcome := toInvalid;
    Result.Message := ErrMsg;
  end;
end;

class function TTransferEngine.RejectIncomingOffer(AOfferId: Integer;
  AState: TGameState): Boolean;
var
  State: TGameState;
  Offer: TTransferOffer;
begin
  Result := False;
  State := ResolveState(AState);
  Offer := FindOfferById(State, AOfferId);

  if (Offer <> nil) and (Offer.Status = tosPending) then
  begin
    Offer.Status := tosRejected;
    State.MarkDirty;
    Result := True;
  end;
end;

class function TTransferEngine.CancelOutgoingOffer(AOfferId: Integer;
  AState: TGameState): Boolean;
begin
  Result := RejectIncomingOffer(AOfferId, AState);
end;

class function TTransferEngine.PickWeakestPosGroup(AClub: TClub): Byte;
var
  I, GK, Def, Mid, Fwd, OrdPos: Integer;
  P: TPlayer;
begin
  // 0 = GK, 1 = DEF, 2 = MID, 3 = FWD
  GK := 0; Def := 0; Mid := 0; Fwd := 0;
  for I := 0 to AClub.Squad.Count - 1 do
  begin
    P := AClub.Squad[I];
    if (P = nil) or P.IsRetired then
      Continue;
    if P.Position = posGK then
      Inc(GK)
    else
    begin
      OrdPos := Ord(P.Position);
      if OrdPos <= 4 then
        Inc(Def)
      else if OrdPos >= 10 then
        Inc(Fwd)
      else
        Inc(Mid);
    end;
  end;

  if GK < 2 then
    Exit(0);
  if Def < 6 then
    Exit(1);
  if Mid < 6 then
    Exit(2);
  if Fwd < 4 then
    Exit(3);

  Result := Byte(GameRNG.RandRangeInt(1, 3));
end;

class function TTransferEngine.PlayerMatchesPosGroup(APos: TPlayerPosition;
  AGroup: Byte): Boolean;
var
  OrdPos: Integer;
begin
  if AGroup = 0 then
    Exit(APos = posGK);
  if APos = posGK then
    Exit(False);

  OrdPos := Ord(APos);
  case AGroup of
    1: Result := OrdPos <= 4;
    2: Result := (OrdPos >= 5) and (OrdPos <= 9);
    3: Result := OrdPos >= 10;
  else
    Result := True;
  end;
end;

class function TTransferEngine.FindAITransferTarget(ABuyer: TClub;
  APosGroup: Byte; AState: TGameState): TPlayer;
var
  TotalP, I, Idx, MinOvr, MaxOvr, Ovr: Integer;
  AvailWage: Int64;
  Cand, BestCand: TPlayer;
  Score, BestScore: Double;
begin
  Result := nil;
  if (ABuyer = nil) or (AState = nil) or (AState.Players.Count = 0) then
    Exit;

  AvailWage := Int64(ABuyer.WageBudgetWeekly) - ABuyer.GetTotalWeeklyWages;
  if AvailWage < 350 then
    Exit;

  TotalP := AState.Players.Count;
  MinOvr := Max(40, 44 + (ABuyer.Reputation div 3));
  MaxOvr := Min(95, MinOvr + 18);

  BestCand := nil;
  BestScore := -1e9;

  // Bounded O(K) random sampling keeps daily AI market ticks fast on Win32
  for I := 1 to AI_PLAYERS_PER_SCAN do
  begin
    Idx := GameRNG.RandRangeInt(0, TotalP - 1);
    Cand := AState.Players[Idx];
    if (Cand = nil) or Cand.IsRetired or (Cand.ClubId = ABuyer.Id) then
      Continue;

    if not PlayerMatchesPosGroup(Cand.Position, APosGroup) then
      Continue;

    if HasPendingOfferForPlayer(AState, ABuyer.Id, Cand.Id) then
      Continue;

    Ovr := Cand.GetOverallRating;
    if (Ovr < MinOvr) or (Ovr > MaxOvr) then
      Continue;

    if (Cand.ClubId > 0) and (Cand.MarketValue > ABuyer.TransferBudget) then
      Continue;

    if Cand.WageWeekly > AvailWage then
      Continue;

    Score := Ovr + (Max(0, Integer(Cand.Potential) - Ovr) * 0.45) - (Cand.Age * 0.6);
    if Cand.ClubId <= 0 then
      Score := Score + 10.0
    else if Cand.IsTransferListed then
      Score := Score + 8.0;

    if Score > BestScore then
    begin
      BestScore := Score;
      BestCand := Cand;
    end;
  end;

  Result := BestCand;
end;

class function TTransferEngine.ProcessDailyTransferMarket(
  AState: TGameState): TDailyTransferSummary;
var
  State: TGameState;
  I, SampleIdx, ClubCnt: Integer;
  O: TTransferOffer;
  OfferDate: TDateTime;
  Buyer, Seller: TClub;
  Target: TPlayer;
  PosGroup: Byte;
  BidFee: Int64;
  BidWage: Integer;
  NegRes: TTransferNegotiationResult;
begin
  Result.Clear;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  Result.WindowOpen := IsTransferWindowOpen(State.CurrentDate);

  // 1. Expire stale pending offers older than OFFER_EXPIRY_DAYS (or if window closed)
  for I := 0 to State.TransferOffers.Count - 1 do
  begin
    O := State.TransferOffers[I];
    if (O = nil) or (O.Status <> tosPending) then
      Continue;

    if (not Result.WindowOpen) and (O.ToClubId > 0) then
    begin
      O.Status := tosRejected;
      Inc(Result.OffersExpired);
      Continue;
    end;

    if TryStrToDate(O.CreatedDate, OfferDate, DefaultFormatSettings) or
       (Length(O.CreatedDate) = 10) then
    begin
      if (Length(O.CreatedDate) = 10) and
         TryEncodeDate(
           StrToIntDef(Copy(O.CreatedDate, 1, 4), 2026),
           StrToIntDef(Copy(O.CreatedDate, 6, 2), 1),
           StrToIntDef(Copy(O.CreatedDate, 9, 2), 1),
           OfferDate
         ) then
      begin
        if DaysBetween(State.CurrentDate, OfferDate) >= OFFER_EXPIRY_DAYS then
        begin
          O.Status := tosRejected;
          Inc(Result.OffersExpired);
        end;
      end;
    end;
  end;

  if not Result.WindowOpen then
    Exit;

  // 2. Sample a slice of AI clubs to perform transfer activity today
  ClubCnt := State.Clubs.Count;
  if ClubCnt = 0 then
    Exit;

  for I := 1 to AI_CLUBS_PER_DAY_SAMPLE do
  begin
    SampleIdx := GameRNG.RandRangeInt(0, ClubCnt - 1);
    Buyer := State.Clubs[SampleIdx];
    if (Buyer = nil) or Buyer.IsUserClub then
      Continue;

    if Buyer.Squad.Count >= MAX_AI_SQUAD_CAP then
      Continue;

    // 40% daily activity probability per sampled AI club
    if RandUnit >= 0.40 then
      Continue;

    PosGroup := PickWeakestPosGroup(Buyer);
    Target := FindAITransferTarget(Buyer, PosGroup, State);
    if Target = nil then
      Continue;

    BidWage := CalcDemandedWage(Target, Buyer);
    if Target.ClubId <= 0 then
      BidFee := 0
    else
    begin
      Seller := State.FindClubById(Target.ClubId);
      BidFee := Round((CalcAskingPrice(Target, Seller, State.SeasonYear) *
                      (0.92 + (RandUnit * 0.22))) / 1000.0) * 1000;
      if BidFee > Buyer.TransferBudget then
        BidFee := Buyer.TransferBudget;
    end;

    NegRes := SubmitTransferOffer(Buyer, Target, BidFee, BidWage, State);
    case NegRes.Outcome of
      toCompleted:
        begin
          Inc(Result.OffersCreated);
          Inc(Result.TransfersCompleted);
        end;
      toPendingUserResponse:
        Inc(Result.OffersCreated);
      toRejectedByClub, toRejectedByPlayer:
        begin
          Inc(Result.OffersCreated);
          Inc(Result.OffersRejected);
        end;
    end;
  end;
end;

end.

