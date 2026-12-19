unit uModelTransfer;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface

uses
  Classes, SysUtils, fgl,
  uAppConstants, uGameTypes, uModelPlayer;

type
  { Transfer Offer Entity aligned with SQLite `transfer_offers` table.
    Supports Two-Door Negotiation: Door 1 (Club Fee) and Door 2 (Player Wage/Role). }
  TTransferOffer = class
  public
    Id: Integer;
    PlayerId: Integer;
    FromClubId: Integer;              // Buying club
    ToClubId: Integer;                // Selling club (0 = Free Agent)
    OfferFee: Int64;                  // Upfront cash transfer fee
    OfferWageWeekly: Integer;         // Proposed weekly wage for Door 2
    OfferedRole: TSquadRole;          // Proposed squad role (runtime/negotiation)
    ContractYears: Byte;              // Proposed contract length (1..5)
    Status: TTransferOfferStatus;
    CreatedDate: string;              // ISO-8601: YYYY-MM-DD

    // Optional cached display names populated on load for fast UI rendering
    PlayerName: string;
    FromClubName: string;
    ToClubName: string;

    constructor Create;
    constructor CreateOffer(APlayerId, AFromClubId, AToClubId: Integer;
      AFee: Int64; AWageWeekly: Integer; const ADate: string;
      ARole: TSquadRole = srFirstTeam; AContractYears: Byte = 3);

    // Status & Direction Helpers
    function IsPending: Boolean; inline;
    function IsAccepted: Boolean; inline;
    function IsRejected: Boolean; inline;
    function IsCompleted: Boolean; inline;
    function IsFreeAgentBid: Boolean; inline;
    function IsIncomingBidForClub(AClubId: Integer): Boolean; inline;
    function IsOutgoingBidFromClub(AClubId: Integer): Boolean; inline;
    function GetStatusDisplayName: string;
  end;

  { Owning container for transfer offer instances }
  TTransferOfferList = specialize TFPGObjectList<TTransferOffer>;

  { Lightweight value-type entry aligned with SQLite `shortlist` table }
  TShortlistEntry = record
    ClubId: Integer;
    PlayerId: Integer;
    AddedDate: string;                // ISO-8601: YYYY-MM-DD
  end;

  TShortlistArray = array of TShortlistEntry;

  { Lightweight active scouting assignment (MVP 1-level Fog-of-War reveal) }
  TScoutTask = record
    ClubId: Integer;
    PlayerId: Integer;
    DaysRemaining: Byte;
    StartedDate: string;
  end;

  TScoutTaskArray = array of TScoutTask;

  { Filter criteria for the Transfers & Scouting search table }
  TTransferSearchFilter = record
    SearchText: string;
    UsePositionFilter: Boolean;
    Position: TPlayerPosition;
    MinAge: Byte;
    MaxAge: Byte;
    MinOverall: Byte;
    MaxOverall: Byte;
    MaxPrice: Int64;                  // 0 = No upper limit
    OnlyTransferListed: Boolean;
    OnlyFreeAgents: Boolean;
    OnlyScouted: Boolean;
    ExcludeClubId: Integer;           // Typically UserClubId to hide own players

    procedure Reset(AExcludeClubId: Integer = 0);
    function MatchesPlayer(APlayer: TPlayer): Boolean;
  end;

  { Snapshot of a player's 6-pillar market valuation and club asking price }
  TTransferValuation = record
    BaseMarketValue: Int64;
    AskingPrice: Int64;
    SuggestedWageWeekly: Integer;
    IsNotForSale: Boolean;
    IsDiscounted: Boolean;
    IsRivalTaxApplied: Boolean;

    procedure Clear;
  end;

implementation

{ TTransferOffer }

constructor TTransferOffer.Create;
begin
  inherited Create;
  Id := 0;
  PlayerId := 0;
  FromClubId := 0;
  ToClubId := 0;
  OfferFee := 0;
  OfferWageWeekly := 0;
  OfferedRole := srFirstTeam;
  ContractYears := 3;
  Status := tosPending;
  CreatedDate := '';
  PlayerName := '';
  FromClubName := '';
  ToClubName := '';
end;

constructor TTransferOffer.CreateOffer(APlayerId, AFromClubId, AToClubId: Integer;
  AFee: Int64; AWageWeekly: Integer; const ADate: string;
  ARole: TSquadRole; AContractYears: Byte);
begin
  Create;
  PlayerId := APlayerId;
  FromClubId := AFromClubId;
  ToClubId := AToClubId;
  OfferFee := AFee;
  OfferWageWeekly := AWageWeekly;
  OfferedRole := ARole;
  ContractYears := AContractYears;
  CreatedDate := ADate;
  Status := tosPending;
end;

function TTransferOffer.IsPending: Boolean;
begin
  Result := Status = tosPending;
end;

function TTransferOffer.IsAccepted: Boolean;
begin
  Result := Status = tosAccepted;
end;

function TTransferOffer.IsRejected: Boolean;
begin
  Result := Status = tosRejected;
end;

function TTransferOffer.IsCompleted: Boolean;
begin
  Result := Status = tosCompleted;
end;

function TTransferOffer.IsFreeAgentBid: Boolean;
begin
  Result := ToClubId <= 0;
end;

function TTransferOffer.IsIncomingBidForClub(AClubId: Integer): Boolean;
begin
  Result := (ToClubId = AClubId) and (FromClubId <> AClubId);
end;

function TTransferOffer.IsOutgoingBidFromClub(AClubId: Integer): Boolean;
begin
  Result := (FromClubId = AClubId) and (ToClubId <> AClubId);
end;

function TTransferOffer.GetStatusDisplayName: string;
begin
  case Status of
    tosPending:   Result := 'Pending';
    tosAccepted:  Result := 'Accepted';
    tosRejected:  Result := 'Rejected';
    tosCompleted: Result := 'Completed';
  else
    Result := 'Unknown';
  end;
end;

{ TTransferSearchFilter }

procedure TTransferSearchFilter.Reset(AExcludeClubId: Integer);
begin
  SearchText := '';
  UsePositionFilter := False;
  Position := posST;
  MinAge := AGE_ACADEMY_MIN;
  MaxAge := 40;
  MinOverall := 1;
  MaxOverall := 99;
  MaxPrice := 0;
  OnlyTransferListed := False;
  OnlyFreeAgents := False;
  OnlyScouted := False;
  ExcludeClubId := AExcludeClubId;
end;

function TTransferSearchFilter.MatchesPlayer(APlayer: TPlayer): Boolean;
var
  Ovr: Byte;
  QueryUpper: string;
begin
  if (APlayer = nil) or APlayer.IsRetired then
    Exit(False);

  if (ExcludeClubId > 0) and (APlayer.ClubId = ExcludeClubId) then
    Exit(False);

  if OnlyFreeAgents and (not APlayer.IsFreeAgent) then
    Exit(False);

  if OnlyTransferListed and (not APlayer.IsTransferListed) then
    Exit(False);

  if OnlyScouted and (APlayer.ScoutedLevel = 0) then
    Exit(False);

  if UsePositionFilter and (APlayer.Position <> Position) then
    Exit(False);

  if (APlayer.Age < MinAge) or (APlayer.Age > MaxAge) then
    Exit(False);

  if (MaxPrice > 0) and (APlayer.MarketValue > MaxPrice) then
    Exit(False);

  Ovr := APlayer.GetOverallRating;
  if (Ovr < MinOverall) or (Ovr > MaxOverall) then
    Exit(False);

  if SearchText <> '' then
  begin
    QueryUpper := UpperCase(Trim(SearchText));
    if (QueryUpper <> '') and
       (Pos(QueryUpper, UpperCase(APlayer.GetFullName)) = 0) and
       (Pos(QueryUpper, UpperCase(APlayer.Nationality)) = 0) then
      Exit(False);
  end;

  Result := True;
end;

{ TTransferValuation }

procedure TTransferValuation.Clear;
begin
  FillChar(Self, SizeOf(Self), 0);
end;

end.

