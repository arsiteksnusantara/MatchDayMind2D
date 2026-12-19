unit uGameState;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DateUtils,
  uAppConstants, uGameTypes, uMathRNG, uConfigManager, uEventBus,
  uModelPlayer, uModelStaff, uModelTactics, uModelFinance,
  uModelClub, uModelLeague, uModelFixture, uModelTransfer, uModelInbox;

type
  { Master Runtime Career State Container (Single Source of Truth).
    Owns all domain object lists and maintains O(1) ID lookup tables for Win32 speed. }
  TGameState = class
  private
    // Direct O(1) ID lookup caches (rebuilt on load, updated on insert/delete)
    FClubById: array of TClub;
    FPlayerById: array of TPlayer;

    FMaxClubId: Integer;
    FMaxPlayerId: Integer;
    FMaxOfferId: Integer;
    FMaxInboxId: Integer;
    FMaxTransId: Integer;

    procedure EnsureClubIndexCapacity(AId: Integer);
    procedure EnsurePlayerIndexCapacity(AId: Integer);
  public
    // Career Metadata (Aligned with SQLite `game_state` table)
    SaveName: string;
    CurrentSaveFile: string;
    CurrentDate: TDateTime;
    SeasonYear: SmallInt;
    UserClubId: Integer;
    ManagerName: string;
    ManagerReputation: Byte;
    BoardConfidence: Byte;           // 0 .. 100
    BoardStatus: TBoardStatus;
    UltimatumMatches: Byte;
    UltimatumPoints: Byte;
    DaysSinceAutoSave: Word;
    IsCareerLoaded: Boolean;
    IsDirty: Boolean;

    // Master Owning Containers
    Leagues: TLeagueList;
    Clubs: TClubList;
    Players: TPlayerList;
    Staff: TStaffList;
    Fixtures: TFixtureList;
    FinanceTransactions: TFinanceTransactionList;
    TransferOffers: TTransferOfferList;
    InboxMessages: TInboxMessageList;
    SeasonHistory: TSeasonHistoryList;

    // Lightweight Value-Type Arrays
    Shortlist: TShortlistArray;
    ScoutTasks: TScoutTaskArray;

    constructor Create;
    destructor Destroy; override;

    // Lifecycle & Cache Synchronization
    procedure Clear;
    procedure RebuildIndexes;
    procedure MarkDirty; inline;

    // Fast Entity Lookups
    function FindLeagueById(AId: Integer): TLeague;
    function FindLeagueByTier(ATier: Byte): TLeague;
    function FindClubById(AId: Integer): TClub; inline;
    function FindPlayerById(AId: Integer): TPlayer; inline;
    function FindFixtureById(AId: Integer): TFixture;
    function FindOfferById(AId: Integer): TTransferOffer;
    function FindInboxById(AId: Integer): TInboxMessage;
    function GetUserClub: TClub; inline;
    function GetUserLeague: TLeague;
    function ClubHasFixtures(AClubId: Integer): Boolean;

    // ID Generators for Newly Created Runtime Entities
    function AllocClubId: Integer; inline;
    function AllocPlayerId: Integer; inline;
    function AllocOfferId: Integer; inline;
    function AllocInboxId: Integer; inline;
    function AllocTransactionId: Integer; inline;

    // Safe Entity Registration, CRUD & State Mutators
    procedure AddClub(AClub: TClub);
    procedure MoveClubToLeague(AClubId, ANewLeagueId: Integer);
    function DeleteClub(AClubId: Integer): Boolean;
    procedure AddPlayer(APlayer: TPlayer);
    function DeletePlayer(APlayerId: Integer): Boolean;
    procedure TransferPlayerToClub(APlayerId, ANewClubId: Integer);
    procedure AddFinanceTransaction(ATrans: TFinanceTransaction);
    procedure AddInboxMessage(AMsg: TInboxMessage);
    procedure AdjustBoardConfidence(ADelta: Integer);

    // Shortlist & Scouting Helpers
    function IsShortlisted(AClubId, APlayerId: Integer): Boolean;
    function ToggleShortlist(AClubId, APlayerId: Integer): Boolean;
    function HasActiveScoutTask(AClubId, APlayerId: Integer): Boolean;
    procedure AddScoutTask(AClubId, APlayerId: Integer; ADays: Byte);

    // Calendar, Transfer Window & Fixture Queries
    function GetCurrentDateISO: string; inline;
    procedure SetCurrentDateFromISO(const AISO: string);
    function GetFormattedCurrentDate: string;
    procedure AdvanceDay(ADays: Integer = 1);
    function IsTransferWindowOpen: Boolean;
    function GetRemainingWeeksInSeason: Integer;

    function GetFixturesOnDate(const ADateISO: string): TFixtureArray;
    function GetNextClubFixture(AClubId: Integer): TFixture;
    function GetNextUserFixture: TFixture; inline;
    function GetUserMatchToday: TFixture;

    // Dashboard & Inbox Summary Helpers
    function GetUserInboxStats: TInboxStats;
    function GetUnreadInboxCount: Integer;
    function HasPendingUserActionInInbox: Boolean;
    function BuildClubFinanceSummary(AClubId: Integer): TFinanceSummary;
  end;

var
  // Global singleton GameState instance
  GameState: TGameState;

implementation

const
  MAX_DIRECT_INDEX_ID = 65535;

{ TGameState }

constructor TGameState.Create;
begin
  inherited Create;
  Leagues := TLeagueList.Create(True);
  Clubs := TClubList.Create(True);
  Players := TPlayerList.Create(True);
  Staff := TStaffList.Create(True);
  Fixtures := TFixtureList.Create(True);
  FinanceTransactions := TFinanceTransactionList.Create(True);
  TransferOffers := TTransferOfferList.Create(True);
  InboxMessages := TInboxMessageList.Create(True);
  SeasonHistory := TSeasonHistoryList.Create(True);

  Clear;
end;

destructor TGameState.Destroy;
begin
  Clear;
  FreeAndNil(SeasonHistory);
  FreeAndNil(InboxMessages);
  FreeAndNil(TransferOffers);
  FreeAndNil(FinanceTransactions);
  FreeAndNil(Fixtures);
  FreeAndNil(Staff);
  FreeAndNil(Players);
  FreeAndNil(Clubs);
  FreeAndNil(Leagues);
  inherited Destroy;
end;

procedure TGameState.EnsureClubIndexCapacity(AId: Integer);
var
  OldLen, NewLen, I: Integer;
begin
  if (AId <= 0) or (AId > MAX_DIRECT_INDEX_ID) then
    Exit;
  OldLen := Length(FClubById);
  if AId < OldLen then
    Exit;

  NewLen := AId + 32;
  SetLength(FClubById, NewLen);
  for I := OldLen to NewLen - 1 do
    FClubById[I] := nil;
end;

procedure TGameState.EnsurePlayerIndexCapacity(AId: Integer);
var
  OldLen, NewLen, I: Integer;
begin
  if (AId <= 0) or (AId > MAX_DIRECT_INDEX_ID) then
    Exit;
  OldLen := Length(FPlayerById);
  if AId < OldLen then
    Exit;

  NewLen := AId + 256;
  SetLength(FPlayerById, NewLen);
  for I := OldLen to NewLen - 1 do
    FPlayerById[I] := nil;
end;

procedure TGameState.Clear;
begin
  SaveName := 'New Career';
  CurrentSaveFile := '';
  CurrentDate := EncodeDate(2026, 7, 1);
  SeasonYear := 2026;
  UserClubId := 0;
  ManagerName := 'K. Harlan';
  ManagerReputation := 40;
  BoardConfidence := 75;
  BoardStatus := bsSecure;
  UltimatumMatches := 0;
  UltimatumPoints := 0;
  DaysSinceAutoSave := 0;
  IsCareerLoaded := False;
  IsDirty := False;

  FMaxClubId := 0;
  FMaxPlayerId := 0;
  FMaxOfferId := 0;
  FMaxInboxId := 0;
  FMaxTransId := 0;

  SetLength(FClubById, 0);
  SetLength(FPlayerById, 0);
  SetLength(Shortlist, 0);
  SetLength(ScoutTasks, 0);

  SeasonHistory.Clear;
  InboxMessages.Clear;
  TransferOffers.Clear;
  FinanceTransactions.Clear;
  Fixtures.Clear;
  Staff.Clear;
  Players.Clear;
  Clubs.Clear;
  Leagues.Clear;
end;

procedure TGameState.RebuildIndexes;
var
  I, J: Integer;
  L: TLeague;
  C: TClub;
  P: TPlayer;
  S: TStaff;
  F: TFixture;
  O: TTransferOffer;
  H: TSeasonHistory;
begin
  SetLength(FClubById, 0);
  SetLength(FPlayerById, 0);

  FMaxClubId := 0;
  FMaxPlayerId := 0;
  FMaxOfferId := 0;
  FMaxInboxId := 0;
  FMaxTransId := 0;

  // 1. Clear non-owning views on Leagues & Clubs
  for I := 0 to Leagues.Count - 1 do
    Leagues[I].Clubs.Clear;

  for I := 0 to Clubs.Count - 1 do
  begin
    C := Clubs[I];
    if C.Id > FMaxClubId then
      FMaxClubId := C.Id;

    C.Squad.Clear;
    C.Staff.Clear;
    EnsureClubIndexCapacity(C.Id);
    if (C.Id > 0) and (C.Id < Length(FClubById)) then
      FClubById[C.Id] := C;

    L := FindLeagueById(C.LeagueId);
    if L <> nil then
      L.Clubs.Add(C);
  end;

  // 2. Index Players and attach to Club.Squad
  for I := 0 to Players.Count - 1 do
  begin
    P := Players[I];
    if P.Id > FMaxPlayerId then
      FMaxPlayerId := P.Id;

    EnsurePlayerIndexCapacity(P.Id);
    if (P.Id > 0) and (P.Id < Length(FPlayerById)) then
      FPlayerById[P.Id] := P;

    if (P.ClubId > 0) and (not P.IsRetired) then
    begin
      C := FindClubById(P.ClubId);
      if C <> nil then
        C.Squad.Add(P);
    end;
  end;

  // 3. Attach Staff to Club.Staff
  for I := 0 to Staff.Count - 1 do
  begin
    S := Staff[I];
    C := FindClubById(S.ClubId);
    if C <> nil then
      C.Staff.Add(S);
  end;

  // 4. Resolve cached display names for Fixtures
  for I := 0 to Fixtures.Count - 1 do
  begin
    F := Fixtures[I];
    C := FindClubById(F.HomeClubId);
    if C <> nil then
      F.HomeClubName := C.Name;
    C := FindClubById(F.AwayClubId);
    if C <> nil then
      F.AwayClubName := C.Name;
  end;

  // 5. Resolve cached display names & max IDs for Transfers, Inbox, Finance, History
  for I := 0 to TransferOffers.Count - 1 do
  begin
    O := TransferOffers[I];
    if O.Id > FMaxOfferId then
      FMaxOfferId := O.Id;
    P := FindPlayerById(O.PlayerId);
    if P <> nil then
      O.PlayerName := P.GetFullName;
    C := FindClubById(O.FromClubId);
    if C <> nil then
      O.FromClubName := C.Name;
    C := FindClubById(O.ToClubId);
    if C <> nil then
      O.ToClubName := C.Name;
  end;

  for I := 0 to InboxMessages.Count - 1 do
    if InboxMessages[I].Id > FMaxInboxId then
      FMaxInboxId := InboxMessages[I].Id;

  for I := 0 to FinanceTransactions.Count - 1 do
    if FinanceTransactions[I].Id > FMaxTransId then
      FMaxTransId := FinanceTransactions[I].Id;

  for I := 0 to SeasonHistory.Count - 1 do
  begin
    H := SeasonHistory[I];
    C := FindClubById(H.ChampionClubId);
    if C <> nil then
      H.ChampionName := C.Name;
    C := FindClubById(H.RunnerUpClubId);
    if C <> nil then
      H.RunnerUpName := C.Name;
    P := FindPlayerById(H.TopScorerPlayerId);
    if P <> nil then
      H.TopScorerName := P.GetFullName;
  end;

  // 6. Ensure Standings club names are synced and sorted
  for I := 0 to Leagues.Count - 1 do
  begin
    L := Leagues[I];
    if Length(L.Standings) > 0 then
    begin
      for J := 0 to High(L.Standings) do
      begin
        C := FindClubById(L.Standings[J].ClubId);
        if C <> nil then
          L.Standings[J].ClubName := C.Name;
      end;
      L.SortStandings;
    end;
  end;
end;

procedure TGameState.MarkDirty;
begin
  IsDirty := True;
end;

function TGameState.FindLeagueById(AId: Integer): TLeague;
var
  I: Integer;
begin
  for I := 0 to Leagues.Count - 1 do
    if Leagues[I].Id = AId then
      Exit(Leagues[I]);
  Result := nil;
end;

function TGameState.FindLeagueByTier(ATier: Byte): TLeague;
var
  I: Integer;
begin
  for I := 0 to Leagues.Count - 1 do
    if Leagues[I].Tier = ATier then
      Exit(Leagues[I]);
  Result := nil;
end;

function TGameState.FindClubById(AId: Integer): TClub;
var
  I: Integer;
begin
  if (AId > 0) and (AId < Length(FClubById)) then
    Exit(FClubById[AId]);

  for I := 0 to Clubs.Count - 1 do
    if Clubs[I].Id = AId then
      Exit(Clubs[I]);

  Result := nil;
end;

function TGameState.FindPlayerById(AId: Integer): TPlayer;
var
  I: Integer;
begin
  if (AId > 0) and (AId < Length(FPlayerById)) then
    Exit(FPlayerById[AId]);

  for I := 0 to Players.Count - 1 do
    if Players[I].Id = AId then
      Exit(Players[I]);

  Result := nil;
end;

function TGameState.FindFixtureById(AId: Integer): TFixture;
var
  I: Integer;
begin
  for I := 0 to Fixtures.Count - 1 do
    if Fixtures[I].Id = AId then
      Exit(Fixtures[I]);
  Result := nil;
end;

function TGameState.FindOfferById(AId: Integer): TTransferOffer;
var
  I: Integer;
begin
  for I := 0 to TransferOffers.Count - 1 do
    if TransferOffers[I].Id = AId then
      Exit(TransferOffers[I]);
  Result := nil;
end;

function TGameState.FindInboxById(AId: Integer): TInboxMessage;
var
  I: Integer;
begin
  for I := 0 to InboxMessages.Count - 1 do
    if InboxMessages[I].Id = AId then
      Exit(InboxMessages[I]);
  Result := nil;
end;

function TGameState.GetUserClub: TClub;
begin
  Result := FindClubById(UserClubId);
end;

function TGameState.GetUserLeague: TLeague;
var
  UC: TClub;
begin
  UC := GetUserClub;
  if UC <> nil then
    Result := FindLeagueById(UC.LeagueId)
  else
    Result := nil;
end;

function TGameState.ClubHasFixtures(AClubId: Integer): Boolean;
var
  I: Integer;
  F: TFixture;
begin
  Result := False;
  if AClubId <= 0 then
    Exit;

  for I := 0 to Fixtures.Count - 1 do
  begin
    F := Fixtures[I];
    if (F <> nil) and F.InvolvesClub(AClubId) then
      Exit(True);
  end;
end;

function TGameState.AllocClubId: Integer;
begin
  Inc(FMaxClubId);
  Result := FMaxClubId;
end;

function TGameState.AllocPlayerId: Integer;
begin
  Inc(FMaxPlayerId);
  Result := FMaxPlayerId;
end;

function TGameState.AllocOfferId: Integer;
begin
  Inc(FMaxOfferId);
  Result := FMaxOfferId;
end;

function TGameState.AllocInboxId: Integer;
begin
  Inc(FMaxInboxId);
  Result := FMaxInboxId;
end;

function TGameState.AllocTransactionId: Integer;
begin
  Inc(FMaxTransId);
  Result := FMaxTransId;
end;

procedure TGameState.AddClub(AClub: TClub);
var
  L: TLeague;
begin
  if AClub = nil then
    Exit;

  if AClub.Id <= 0 then
    AClub.Id := AllocClubId
  else if AClub.Id > FMaxClubId then
    FMaxClubId := AClub.Id;

  Clubs.Add(AClub);
  EnsureClubIndexCapacity(AClub.Id);
  if (AClub.Id > 0) and (AClub.Id < Length(FClubById)) then
    FClubById[AClub.Id] := AClub;

  if AClub.LeagueId > 0 then
  begin
    L := FindLeagueById(AClub.LeagueId);
    if (L <> nil) and (L.Clubs.IndexOf(AClub) < 0) then
      L.Clubs.Add(AClub);
  end;

  IsDirty := True;
end;

procedure TGameState.MoveClubToLeague(AClubId, ANewLeagueId: Integer);
var
  C: TClub;
  OldL, NewL: TLeague;
begin
  C := FindClubById(AClubId);
  if (C = nil) or (C.LeagueId = ANewLeagueId) or ClubHasFixtures(AClubId) then
    Exit;

  if C.LeagueId > 0 then
  begin
    OldL := FindLeagueById(C.LeagueId);
    if OldL <> nil then
      OldL.Clubs.Remove(C);
  end;

  C.LeagueId := ANewLeagueId;
  if ANewLeagueId > 0 then
  begin
    NewL := FindLeagueById(ANewLeagueId);
    if (NewL <> nil) and (NewL.Clubs.IndexOf(C) < 0) then
      NewL.Clubs.Add(C);
  end;

  IsDirty := True;
end;

function TGameState.DeleteClub(AClubId: Integer): Boolean;
var
  C: TClub;
  L: TLeague;
  I: Integer;
begin
  Result := False;
  if (AClubId <= 0) or (AClubId = UserClubId) or ClubHasFixtures(AClubId) then
    Exit;

  C := FindClubById(AClubId);
  if C = nil then
    Exit;

  // Release club players & staff to free agency before freeing the club
  for I := 0 to Players.Count - 1 do
    if Players[I].ClubId = AClubId then
      Players[I].ClubId := 0;
  C.Squad.Clear;

  for I := 0 to Staff.Count - 1 do
    if Staff[I].ClubId = AClubId then
      Staff[I].ClubId := 0;
  C.Staff.Clear;

  if C.LeagueId > 0 then
  begin
    L := FindLeagueById(C.LeagueId);
    if L <> nil then
      L.Clubs.Remove(C);
  end;

  if (AClubId > 0) and (AClubId < Length(FClubById)) then
    FClubById[AClubId] := nil;

  Clubs.Remove(C);
  IsDirty := True;
  Result := True;
end;

procedure TGameState.AddPlayer(APlayer: TPlayer);
var
  C: TClub;
begin
  if APlayer = nil then
    Exit;

  if APlayer.Id <= 0 then
    APlayer.Id := AllocPlayerId
  else if APlayer.Id > FMaxPlayerId then
    FMaxPlayerId := APlayer.Id;

  Players.Add(APlayer);
  EnsurePlayerIndexCapacity(APlayer.Id);
  if (APlayer.Id > 0) and (APlayer.Id < Length(FPlayerById)) then
    FPlayerById[APlayer.Id] := APlayer;

  if (APlayer.ClubId > 0) and (not APlayer.IsRetired) then
  begin
    C := FindClubById(APlayer.ClubId);
    if (C <> nil) and (C.Squad.IndexOf(APlayer) < 0) then
      C.Squad.Add(APlayer);
  end;

  IsDirty := True;
end;

function TGameState.DeletePlayer(APlayerId: Integer): Boolean;
var
  P: TPlayer;
  I, LastIdx: Integer;
begin
  Result := False;
  P := FindPlayerById(APlayerId);
  if P = nil then
    Exit;

  // Detach from club squad and tactical lineup slots
  TransferPlayerToClub(APlayerId, 0);

  // Purge shortlist & scout task references
  I := 0;
  while I < Length(Shortlist) do
  begin
    if Shortlist[I].PlayerId = APlayerId then
    begin
      LastIdx := High(Shortlist);
      if I <> LastIdx then
        Shortlist[I] := Shortlist[LastIdx];
      SetLength(Shortlist, LastIdx);
    end
    else
      Inc(I);
  end;

  I := 0;
  while I < Length(ScoutTasks) do
  begin
    if ScoutTasks[I].PlayerId = APlayerId then
    begin
      LastIdx := High(ScoutTasks);
      if I <> LastIdx then
        ScoutTasks[I] := ScoutTasks[LastIdx];
      SetLength(ScoutTasks, LastIdx);
    end
    else
      Inc(I);
  end;

  // Soft-retire players with recorded appearances to preserve historical integrity
  if P.AppearancesSeason > 0 then
    P.IsRetired := True
  else
  begin
    if (APlayerId > 0) and (APlayerId < Length(FPlayerById)) then
      FPlayerById[APlayerId] := nil;
    Players.Remove(P);
  end;

  IsDirty := True;
  Result := True;
end;

procedure TGameState.TransferPlayerToClub(APlayerId, ANewClubId: Integer);
var
  P: TPlayer;
  OldClub, NewClub: TClub;
  SlotIdx: Integer;
begin
  P := FindPlayerById(APlayerId);
  if P = nil then
    Exit;

  // Remove from previous club squad & tactic slots
  if P.ClubId > 0 then
  begin
    OldClub := FindClubById(P.ClubId);
    if OldClub <> nil then
    begin
      OldClub.Squad.Remove(P);
      SlotIdx := OldClub.Tactics.FindPlayerSlot(P.Id);
      if SlotIdx > 0 then
        OldClub.Tactics.Slots[SlotIdx].PlayerId := 0;
    end;
  end;

  P.ClubId := ANewClubId;
  P.IsTransferListed := False;

  // Attach to destination club
  if ANewClubId > 0 then
  begin
    NewClub := FindClubById(ANewClubId);
    if (NewClub <> nil) and (NewClub.Squad.IndexOf(P) < 0) then
      NewClub.Squad.Add(P);
    if ANewClubId = UserClubId then
      P.ScoutedLevel := 1;
  end;

  IsDirty := True;
end;

procedure TGameState.AddFinanceTransaction(ATrans: TFinanceTransaction);
begin
  if ATrans = nil then
    Exit;
  if ATrans.Id <= 0 then
    ATrans.Id := AllocTransactionId
  else if ATrans.Id > FMaxTransId then
    FMaxTransId := ATrans.Id;

  FinanceTransactions.Add(ATrans);
  IsDirty := True;
end;

procedure TGameState.AddInboxMessage(AMsg: TInboxMessage);
begin
  if AMsg = nil then
    Exit;
  if AMsg.Id <= 0 then
    AMsg.Id := AllocInboxId
  else if AMsg.Id > FMaxInboxId then
    FMaxInboxId := AMsg.Id;

  InboxMessages.Add(AMsg);
  IsDirty := True;

  if (AMsg.ClubId = UserClubId) and (EventBus <> nil) then
    EventBus.Publish(geInboxUpdated, AMsg.Id);
end;

procedure TGameState.AdjustBoardConfidence(ADelta: Integer);
begin
  BoardConfidence := Byte(ClampInt(Integer(BoardConfidence) + ADelta,
    BOARD_CONFIDENCE_MIN, BOARD_CONFIDENCE_MAX));

  if BoardConfidence <= ConfigManager.LeagueRules.BoardUltimatumThreshold then
    BoardStatus := bsUltimatum
  else if BoardConfidence <= ConfigManager.LeagueRules.BoardWarningThreshold then
    BoardStatus := bsWarning
  else
  begin
    BoardStatus := bsSecure;
    UltimatumMatches := 0;
    UltimatumPoints := 0;
  end;

  IsDirty := True;
  if EventBus <> nil then
    EventBus.Publish(geBoardUpdated, BoardConfidence);
end;

function TGameState.IsShortlisted(AClubId, APlayerId: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Shortlist) do
    if (Shortlist[I].ClubId = AClubId) and (Shortlist[I].PlayerId = APlayerId) then
      Exit(True);
  Result := False;
end;

function TGameState.ToggleShortlist(AClubId, APlayerId: Integer): Boolean;
var
  I, LastIdx: Integer;
begin
  for I := 0 to High(Shortlist) do
  begin
    if (Shortlist[I].ClubId = AClubId) and (Shortlist[I].PlayerId = APlayerId) then
    begin
      LastIdx := High(Shortlist);
      if I <> LastIdx then
        Shortlist[I] := Shortlist[LastIdx];
      SetLength(Shortlist, LastIdx);
      IsDirty := True;
      Exit(False); // Removed
    end;
  end;

  LastIdx := Length(Shortlist);
  SetLength(Shortlist, LastIdx + 1);
  Shortlist[LastIdx].ClubId := AClubId;
  Shortlist[LastIdx].PlayerId := APlayerId;
  Shortlist[LastIdx].AddedDate := GetCurrentDateISO;
  IsDirty := True;
  Result := True; // Added
end;

function TGameState.HasActiveScoutTask(AClubId, APlayerId: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(ScoutTasks) do
    if (ScoutTasks[I].ClubId = AClubId) and (ScoutTasks[I].PlayerId = APlayerId) then
      Exit(True);
  Result := False;
end;

procedure TGameState.AddScoutTask(AClubId, APlayerId: Integer; ADays: Byte);
var
  Idx: Integer;
begin
  if HasActiveScoutTask(AClubId, APlayerId) then
    Exit;

  Idx := Length(ScoutTasks);
  SetLength(ScoutTasks, Idx + 1);
  ScoutTasks[Idx].ClubId := AClubId;
  ScoutTasks[Idx].PlayerId := APlayerId;
  ScoutTasks[Idx].DaysRemaining := ADays;
  ScoutTasks[Idx].StartedDate := GetCurrentDateISO;
  IsDirty := True;
end;

function TGameState.GetCurrentDateISO: string;
begin
  Result := FormatDateTime('yyyy-mm-dd', CurrentDate);
end;

procedure TGameState.SetCurrentDateFromISO(const AISO: string);
var
  Y, M, D: Word;
begin
  if Length(AISO) >= 10 then
  begin
    Y := StrToIntDef(Copy(AISO, 1, 4), 2026);
    M := StrToIntDef(Copy(AISO, 6, 2), 7);
    D := StrToIntDef(Copy(AISO, 9, 2), 1);
    if not TryEncodeDate(Y, M, D, CurrentDate) then
      CurrentDate := EncodeDate(2026, 7, 1);
  end;
end;

function TGameState.GetFormattedCurrentDate: string;
var
  Fmt: string;
begin
  Fmt := ConfigManager.Settings.DateFormat;
  if Fmt = '' then
    Fmt := DEFAULT_DATE_FORMAT;
  Result := FormatDateTime(Fmt, CurrentDate);
end;

procedure TGameState.AdvanceDay(ADays: Integer);
begin
  CurrentDate := IncDay(CurrentDate, ADays);
  Inc(DaysSinceAutoSave, ADays);
  IsDirty := True;
end;

function TGameState.IsTransferWindowOpen: Boolean;
var
  Y, M, D: Word;
  I, CurKey, StartKey, EndKey: Integer;
  W: TTransferWindowRule;
begin
  DecodeDate(CurrentDate, Y, M, D);
  CurKey := (M * 100) + D;

  for I := 0 to High(ConfigManager.LeagueRules.TransferWindows) do
  begin
    W := ConfigManager.LeagueRules.TransferWindows[I];
    StartKey := (W.StartMonth * 100) + W.StartDay;
    EndKey := (W.EndMonth * 100) + W.EndDay;

    if StartKey <= EndKey then
    begin
      if (CurKey >= StartKey) and (CurKey <= EndKey) then
        Exit(True);
    end
    else
    begin
      // Cross-year window wrap
      if (CurKey >= StartKey) or (CurKey <= EndKey) then
        Exit(True);
    end;
  end;

  Result := False;
end;

function TGameState.GetRemainingWeeksInSeason: Integer;
var
  SeasonEndDate: TDateTime;
  DaysLeft: Integer;
begin
  SeasonEndDate := EncodeDate(
    SeasonYear + 1,
    ConfigManager.LeagueRules.SeasonEndMonth,
    ConfigManager.LeagueRules.SeasonEndDay
  );
  DaysLeft := DaysBetween(CurrentDate, SeasonEndDate);
  if CurrentDate > SeasonEndDate then
    Result := 0
  else
    Result := ClampInt((DaysLeft + 6) div 7, 0, 52);
end;

function TGameState.GetFixturesOnDate(const ADateISO: string): TFixtureArray;
var
  I, Count: Integer;
begin
  Count := 0;
  SetLength(Result, 0);
  for I := 0 to Fixtures.Count - 1 do
  begin
    if Fixtures[I].MatchDate = ADateISO then
    begin
      SetLength(Result, Count + 1);
      Result[Count] := Fixtures[I];
      Inc(Count);
    end;
  end;
end;

function TGameState.GetNextClubFixture(AClubId: Integer): TFixture;
var
  I: Integer;
  F, Best: TFixture;
begin
  Best := nil;
  for I := 0 to Fixtures.Count - 1 do
  begin
    F := Fixtures[I];
    if (not F.IsPlayed) and F.InvolvesClub(AClubId) then
    begin
      if (Best = nil) or (F.MatchDate < Best.MatchDate) then
        Best := F;
    end;
  end;
  Result := Best;
end;

function TGameState.GetNextUserFixture: TFixture;
begin
  Result := GetNextClubFixture(UserClubId);
end;

function TGameState.GetUserMatchToday: TFixture;
var
  TodayISO: string;
  I: Integer;
  F: TFixture;
begin
  TodayISO := GetCurrentDateISO;
  for I := 0 to Fixtures.Count - 1 do
  begin
    F := Fixtures[I];
    if (not F.IsPlayed) and (F.MatchDate = TodayISO) and F.InvolvesClub(UserClubId) then
      Exit(F);
  end;
  Result := nil;
end;

function TGameState.GetUserInboxStats: TInboxStats;
begin
  Result.ComputeFromList(InboxMessages, UserClubId);
end;

function TGameState.GetUnreadInboxCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to InboxMessages.Count - 1 do
    if (InboxMessages[I].ClubId = UserClubId) and (not InboxMessages[I].IsRead) then
      Inc(Result);
end;

function TGameState.HasPendingUserActionInInbox: Boolean;
var
  I: Integer;
begin
  for I := 0 to InboxMessages.Count - 1 do
    if (InboxMessages[I].ClubId = UserClubId) and InboxMessages[I].HasPendingAction then
      Exit(True);
  Result := False;
end;

function TGameState.BuildClubFinanceSummary(AClubId: Integer): TFinanceSummary;
var
  C: TClub;
  L: TLeague;
  I: Integer;
  WeeklyEstIncome, WeeklyUpkeep: Int64;
begin
  Result.Clear;
  C := FindClubById(AClubId);
  if C = nil then
    Exit;

  Result.CashBalance := C.CashBalance;
  Result.TransferBudget := C.TransferBudget;
  Result.WageBudgetWeekly := C.WageBudgetWeekly;
  Result.WageUsedWeekly := C.GetTotalWeeklyWages;

  for I := 0 to FinanceTransactions.Count - 1 do
    if FinanceTransactions[I].ClubId = AClubId then
      Result.AccumulateTransaction(FinanceTransactions[I]);

  L := FindLeagueById(C.LeagueId);
  if L <> nil then
    WeeklyEstIncome := (L.TVRevenueAnnual div 52) +
                       Round((C.StadiumCapacity * 0.65 * L.BaseTicketPrice) / 2.2)
  else
    WeeklyEstIncome := 25000;

  WeeklyUpkeep := C.GetWeeklyFacilityUpkeep;
  Result.RecalculateMetrics(GetRemainingWeeksInSeason, WeeklyEstIncome, WeeklyUpkeep);
end;

initialization
  GameState := TGameState.Create;

finalization
  FreeAndNil(GameState);

end.
