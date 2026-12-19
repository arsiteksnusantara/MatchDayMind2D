unit uSaveLoadManager;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLDB,
  uAppConstants, uGameTypes, uConfigManager,
  uModelTransfer, uGameState,
  uDBConnection, uDBInitializer,
  uRepoClub, uRepoPlayer, uRepoLeague, uRepoMatch, uRepoFinance, uRepoInbox;

type
  { Coordinates atomic full-career Save, Load, Save-As, and AutoSave operations
    across all repositories inside a single SQLite3 transaction for Win32 speed. }
  TSaveLoadManager = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class function ResolveConn(AConn: TDBConnection): TDBConnection; inline;

    class function BoardStatusToDBStr(AStatus: TBoardStatus): string; inline;
    class function DBStrToBoardStatus(const S: string): TBoardStatus;
    class function OfferStatusToDBStr(AStatus: TTransferOfferStatus): string; inline;
    class function DBStrToOfferStatus(const S: string): TTransferOfferStatus;

    class function CopyFileStream(const ASrcPath, ADstPath: string): Boolean;

    // Metadata & Auxiliary Table Persistence
    class function LoadGameStateMeta(AConn: TDBConnection; AState: TGameState): Boolean;
    class procedure SaveGameStateMeta(AConn: TDBConnection; AState: TGameState);

    class procedure LoadTransferOffers(AConn: TDBConnection; AOffers: TTransferOfferList);
    class procedure SaveTransferOffers(AConn: TDBConnection; AOffers: TTransferOfferList);

    class procedure LoadShortlist(AConn: TDBConnection; AState: TGameState);
    class procedure SaveShortlist(AConn: TDBConnection; AState: TGameState);
  public
    { Opens a career save database and hydrates TGameState completely }
    class function LoadCareer(const ASaveFilePath: string; out AErrorMsg: string;
      AState: TGameState = nil; AConn: TDBConnection = nil): Boolean;

    { Persists the entire runtime TGameState into the currently open save file
      using a single atomic SQLite3 transaction }
    class function SaveCareer(out AErrorMsg: string;
      AState: TGameState = nil; AConn: TDBConnection = nil): Boolean;

    { Saves the current runtime state to a new .db file without modifying the prior save }
    class function SaveCareerAs(const ANewFilePath: string; out AErrorMsg: string;
      AState: TGameState = nil; AConn: TDBConnection = nil): Boolean;

    { Convenience wrapper: clones master DB, initializes career, and loads it into memory }
    class function CreateAndLoadNewCareer(const ASaveName, AManagerName: string;
      AUserClubId: Integer; out AErrorMsg: string; AState: TGameState = nil): Boolean;

    { Triggers a full save if DaysSinceAutoSave has reached AIntervalDays }
    class function AutoSaveIfDue(AIntervalDays: Integer; out AErrorMsg: string;
      AState: TGameState = nil; AConn: TDBConnection = nil): Boolean;

    { Saves only if state has unsaved modifications }
    class function QuickSave(out AErrorMsg: string;
      AState: TGameState = nil; AConn: TDBConnection = nil): Boolean;

    { Closes the active DB connection and clears runtime career state }
    class procedure CloseCareer(AState: TGameState = nil; AConn: TDBConnection = nil);
  end;

implementation

const
  SQL_UPSERT_GAME_STATE =
    'INSERT INTO game_state (' +
    'id, save_name, current_date, season_year, user_club_id, manager_name, ' +
    'manager_reputation, board_confidence, board_status, ultimatum_matches, ultimatum_points) ' +
    'VALUES (1, :sn, :dt, :sy, :cid, :mn, :mrep, :bconf, :bstat, :umat, :upts) ' +
    'ON CONFLICT(id) DO UPDATE SET ' +
    'save_name = excluded.save_name, current_date = excluded.current_date, ' +
    'season_year = excluded.season_year, user_club_id = excluded.user_club_id, ' +
    'manager_name = excluded.manager_name, manager_reputation = excluded.manager_reputation, ' +
    'board_confidence = excluded.board_confidence, board_status = excluded.board_status, ' +
    'ultimatum_matches = excluded.ultimatum_matches, ultimatum_points = excluded.ultimatum_points;';

  SQL_INSERT_OFFER_AUTOID =
    'INSERT INTO transfer_offers (' +
    'player_id, from_club_id, to_club_id, offer_fee, offer_wage_weekly, status, created_date) ' +
    'VALUES (:pid, :fcid, :tcid, :fee, :wage, :stat, :dt);';

  SQL_UPSERT_OFFER =
    'INSERT INTO transfer_offers (' +
    'id, player_id, from_club_id, to_club_id, offer_fee, offer_wage_weekly, status, created_date) ' +
    'VALUES (:id, :pid, :fcid, :tcid, :fee, :wage, :stat, :dt) ' +
    'ON CONFLICT(id) DO UPDATE SET ' +
    'player_id = excluded.player_id, from_club_id = excluded.from_club_id, ' +
    'to_club_id = excluded.to_club_id, offer_fee = excluded.offer_fee, ' +
    'offer_wage_weekly = excluded.offer_wage_weekly, status = excluded.status, ' +
    'created_date = excluded.created_date;';

  SQL_INSERT_SHORTLIST =
    'INSERT OR REPLACE INTO shortlist (club_id, player_id, added_date) ' +
    'VALUES (:cid, :pid, :dt);';

{ TSaveLoadManager }

class function TSaveLoadManager.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

class function TSaveLoadManager.ResolveConn(AConn: TDBConnection): TDBConnection;
begin
  if AConn <> nil then
    Result := AConn
  else
    Result := DBConn;
end;

class function TSaveLoadManager.BoardStatusToDBStr(AStatus: TBoardStatus): string;
begin
  case AStatus of
    bsWarning:   Result := 'WARNING';
    bsUltimatum: Result := 'ULTIMATUM';
  else
    Result := 'SECURE';
  end;
end;

class function TSaveLoadManager.DBStrToBoardStatus(const S: string): TBoardStatus;
var
  U: string;
begin
  U := UpperCase(Trim(S));
  if U = 'WARNING' then
    Result := bsWarning
  else if U = 'ULTIMATUM' then
    Result := bsUltimatum
  else
    Result := bsSecure;
end;

class function TSaveLoadManager.OfferStatusToDBStr(AStatus: TTransferOfferStatus): string;
begin
  case AStatus of
    tosAccepted:  Result := 'ACCEPTED';
    tosRejected:  Result := 'REJECTED';
    tosCompleted: Result := 'COMPLETED';
  else
    Result := 'PENDING';
  end;
end;

class function TSaveLoadManager.DBStrToOfferStatus(const S: string): TTransferOfferStatus;
var
  U: string;
begin
  U := UpperCase(Trim(S));
  if U = 'ACCEPTED' then
    Result := tosAccepted
  else if U = 'REJECTED' then
    Result := tosRejected
  else if U = 'COMPLETED' then
    Result := tosCompleted
  else
    Result := tosPending;
end;

class function TSaveLoadManager.CopyFileStream(const ASrcPath, ADstPath: string): Boolean;
var
  Src, Dst: TFileStream;
begin
  Result := False;
  if not FileExists(ASrcPath) then
    Exit;

  ForceDirectories(ExtractFilePath(ADstPath));
  Src := TFileStream.Create(ASrcPath, fmOpenRead or fmShareDenyNone);
  try
    Dst := TFileStream.Create(ADstPath, fmCreate);
    try
      Dst.CopyFrom(Src, 0);
      Result := True;
    finally
      Dst.Free;
    end;
  finally
    Src.Free;
  end;
end;

class function TSaveLoadManager.LoadGameStateMeta(AConn: TDBConnection;
  AState: TGameState): Boolean;
var
  Q: TSQLQuery;
begin
  Result := False;
  Q := AConn.CreateQuery(
    'SELECT save_name, current_date, season_year, user_club_id, manager_name, ' +
    'manager_reputation, board_confidence, board_status, ultimatum_matches, ' +
    'ultimatum_points FROM game_state WHERE id = 1 LIMIT 1;'
  );
  try
    Q.Open;
    if not Q.EOF then
    begin
      AState.SaveName          := Q.FieldByName('save_name').AsString;
      AState.SetCurrentDateFromISO(Q.FieldByName('current_date').AsString);
      AState.SeasonYear        := SmallInt(Q.FieldByName('season_year').AsInteger);
      AState.UserClubId        := Q.FieldByName('user_club_id').AsInteger;
      AState.ManagerName       := Q.FieldByName('manager_name').AsString;
      AState.ManagerReputation := Byte(Q.FieldByName('manager_reputation').AsInteger);
      AState.BoardConfidence   := Byte(Q.FieldByName('board_confidence').AsInteger);
      AState.BoardStatus       := DBStrToBoardStatus(Q.FieldByName('board_status').AsString);
      AState.UltimatumMatches  := Byte(Q.FieldByName('ultimatum_matches').AsInteger);
      AState.UltimatumPoints   := Byte(Q.FieldByName('ultimatum_points').AsInteger);
      Result := True;
    end;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class procedure TSaveLoadManager.SaveGameStateMeta(AConn: TDBConnection;
  AState: TGameState);
var
  Q: TSQLQuery;
begin
  Q := AConn.CreateQuery(SQL_UPSERT_GAME_STATE);
  try
    Q.ParamByName('sn').AsString     := AState.SaveName;
    Q.ParamByName('dt').AsString     := AState.GetCurrentDateISO;
    Q.ParamByName('sy').AsInteger    := AState.SeasonYear;
    Q.ParamByName('cid').AsInteger   := AState.UserClubId;
    Q.ParamByName('mn').AsString     := AState.ManagerName;
    Q.ParamByName('mrep').AsInteger  := AState.ManagerReputation;
    Q.ParamByName('bconf').AsInteger := AState.BoardConfidence;
    Q.ParamByName('bstat').AsString  := BoardStatusToDBStr(AState.BoardStatus);
    Q.ParamByName('umat').AsInteger  := AState.UltimatumMatches;
    Q.ParamByName('upts').AsInteger  := AState.UltimatumPoints;
    Q.ExecSQL;
  finally
    Q.Free;
  end;
end;

class procedure TSaveLoadManager.LoadTransferOffers(AConn: TDBConnection;
  AOffers: TTransferOfferList);
var
  Q: TSQLQuery;
  FId, FPid, FFrom, FTo, FFee, FWage, FStat, FDate: TField;
  O: TTransferOffer;
begin
  AOffers.Clear;
  Q := AConn.CreateQuery(
    'SELECT id, player_id, from_club_id, to_club_id, offer_fee, ' +
    'offer_wage_weekly, status, created_date ' +
    'FROM transfer_offers ORDER BY id ASC;'
  );
  try
    Q.UniDirectional := True;
    Q.Open;
    if not Q.EOF then
    begin
      FId   := Q.FieldByName('id');
      FPid  := Q.FieldByName('player_id');
      FFrom := Q.FieldByName('from_club_id');
      FTo   := Q.FieldByName('to_club_id');
      FFee  := Q.FieldByName('offer_fee');
      FWage := Q.FieldByName('offer_wage_weekly');
      FStat := Q.FieldByName('status');
      FDate := Q.FieldByName('created_date');

      while not Q.EOF do
      begin
        O := TTransferOffer.Create;
        O.Id              := FId.AsInteger;
        O.PlayerId        := FPid.AsInteger;
        O.FromClubId      := FFrom.AsInteger;
        if FTo.IsNull then
          O.ToClubId      := 0
        else
          O.ToClubId      := FTo.AsInteger;
        O.OfferFee        := FFee.AsLargeInt;
        O.OfferWageWeekly := FWage.AsInteger;
        O.Status          := DBStrToOfferStatus(FStat.AsString);
        O.CreatedDate     := FDate.AsString;
        AOffers.Add(O);
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class procedure TSaveLoadManager.SaveTransferOffers(AConn: TDBConnection;
  AOffers: TTransferOfferList);
var
  QUpsert, QIns: TSQLQuery;
  UId, UPid, UFrom, UTo, UFee, UWage, UStat, UDt: TParam;
  IPid, IFrom, ITo, IFee, IWage, IStat, IDt: TParam;
  I: Integer;
  O: TTransferOffer;
begin
  if (AOffers = nil) or (AOffers.Count = 0) then
    Exit;

  QUpsert := nil;
  QIns := nil;
  UId := nil; UPid := nil; UFrom := nil; UTo := nil;
  UFee := nil; UWage := nil; UStat := nil; UDt := nil;
  IPid := nil; IFrom := nil; ITo := nil;
  IFee := nil; IWage := nil; IStat := nil; IDt := nil;

  try
    for I := 0 to AOffers.Count - 1 do
    begin
      O := AOffers[I];
      if O = nil then
        Continue;

      if O.Id <= 0 then
      begin
        if QIns = nil then
        begin
          QIns := AConn.CreateQuery(SQL_INSERT_OFFER_AUTOID);
          QIns.Prepare;
          IPid  := QIns.ParamByName('pid');
          IFrom := QIns.ParamByName('fcid');
          ITo   := QIns.ParamByName('tcid');
          IFee  := QIns.ParamByName('fee');
          IWage := QIns.ParamByName('wage');
          IStat := QIns.ParamByName('stat');
          IDt   := QIns.ParamByName('dt');
        end;

        IPid.AsInteger  := O.PlayerId;
        IFrom.AsInteger := O.FromClubId;
        if O.ToClubId > 0 then
          ITo.AsInteger := O.ToClubId
        else
          ITo.Clear;
        IFee.AsLargeInt := O.OfferFee;
        IWage.AsInteger := O.OfferWageWeekly;
        IStat.AsString  := OfferStatusToDBStr(O.Status);
        IDt.AsString    := O.CreatedDate;
        QIns.ExecSQL;
        O.Id := Integer(AConn.GetLastInsertRowId);
      end
      else
      begin
        if QUpsert = nil then
        begin
          QUpsert := AConn.CreateQuery(SQL_UPSERT_OFFER);
          QUpsert.Prepare;
          UId   := QUpsert.ParamByName('id');
          UPid  := QUpsert.ParamByName('pid');
          UFrom := QUpsert.ParamByName('fcid');
          UTo   := QUpsert.ParamByName('tcid');
          UFee  := QUpsert.ParamByName('fee');
          UWage := QUpsert.ParamByName('wage');
          UStat := QUpsert.ParamByName('stat');
          UDt   := QUpsert.ParamByName('dt');
        end;

        UId.AsInteger   := O.Id;
        UPid.AsInteger  := O.PlayerId;
        UFrom.AsInteger := O.FromClubId;
        if O.ToClubId > 0 then
          UTo.AsInteger := O.ToClubId
        else
          UTo.Clear;
        UFee.AsLargeInt := O.OfferFee;
        UWage.AsInteger := O.OfferWageWeekly;
        UStat.AsString  := OfferStatusToDBStr(O.Status);
        UDt.AsString    := O.CreatedDate;
        QUpsert.ExecSQL;
      end;
    end;
  finally
    QIns.Free;
    QUpsert.Free;
  end;
end;

class procedure TSaveLoadManager.LoadShortlist(AConn: TDBConnection;
  AState: TGameState);
var
  Q: TSQLQuery;
  FCid, FPid, FDate: TField;
  Count, Cap: Integer;
begin
  SetLength(AState.Shortlist, 0);
  Count := 0;
  Cap := 0;

  Q := AConn.CreateQuery(
    'SELECT club_id, player_id, added_date FROM shortlist ORDER BY added_date DESC;'
  );
  try
    Q.UniDirectional := True;
    Q.Open;
    if not Q.EOF then
    begin
      FCid  := Q.FieldByName('club_id');
      FPid  := Q.FieldByName('player_id');
      FDate := Q.FieldByName('added_date');

      while not Q.EOF do
      begin
        if Count >= Cap then
        begin
          if Cap = 0 then
            Cap := 32
          else
            Cap := Cap * 2;
          SetLength(AState.Shortlist, Cap);
        end;

        AState.Shortlist[Count].ClubId    := FCid.AsInteger;
        AState.Shortlist[Count].PlayerId  := FPid.AsInteger;
        AState.Shortlist[Count].AddedDate := FDate.AsString;
        Inc(Count);
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;

  SetLength(AState.Shortlist, Count);
end;

class procedure TSaveLoadManager.SaveShortlist(AConn: TDBConnection;
  AState: TGameState);
var
  Q: TSQLQuery;
  PCid, PPid, PDt: TParam;
  I: Integer;
begin
  AConn.ExecSQL('DELETE FROM shortlist;');
  if Length(AState.Shortlist) = 0 then
    Exit;

  Q := AConn.CreateQuery(SQL_INSERT_SHORTLIST);
  try
    Q.Prepare;
    PCid := Q.ParamByName('cid');
    PPid := Q.ParamByName('pid');
    PDt  := Q.ParamByName('dt');

    for I := 0 to High(AState.Shortlist) do
    begin
      PCid.AsInteger := AState.Shortlist[I].ClubId;
      PPid.AsInteger := AState.Shortlist[I].PlayerId;
      PDt.AsString   := AState.Shortlist[I].AddedDate;
      Q.ExecSQL;
    end;
  finally
    Q.Free;
  end;
end;

class function TSaveLoadManager.LoadCareer(const ASaveFilePath: string;
  out AErrorMsg: string; AState: TGameState; AConn: TDBConnection): Boolean;
var
  State: TGameState;
  Conn: TDBConnection;
  I: Integer;
begin
  Result := False;
  AErrorMsg := '';

  State := ResolveState(AState);
  Conn := ResolveConn(AConn);
  if (State = nil) or (Conn = nil) then
  begin
    AErrorMsg := 'Invalid GameState or DBConnection reference.';
    Exit;
  end;

  if not Conn.Open(ASaveFilePath) then
  begin
    AErrorMsg := 'Failed to open save file: ' + Conn.LastError;
    Exit;
  end;

  try
    if not TDBInitializer.ValidateDatabaseSchema(Conn) then
    begin
      Conn.Close;
      AErrorMsg := 'Save file schema is invalid or corrupted.';
      Exit;
    end;

    State.Clear;
    if not LoadGameStateMeta(Conn, State) then
    begin
      Conn.Close;
      AErrorMsg := 'Save file is missing game_state metadata.';
      Exit;
    end;

    TRepoLeague.LoadAllLeagues(State.Leagues, State.SeasonYear, Conn);
    TRepoClub.LoadAllClubs(State.Clubs, Conn);
    TRepoClub.LoadAllStaff(State.Staff, Conn);
    TRepoPlayer.LoadAllPlayers(State.Players, False, Conn);
    TRepoMatch.LoadFixturesBySeason(State.SeasonYear, State.Fixtures, Conn);
    TRepoFinance.LoadAllTransactions(State.FinanceTransactions, Conn);
    TRepoInbox.LoadAllMessages(State.InboxMessages, Conn);
    TRepoLeague.LoadAllSeasonHistory(State.SeasonHistory, Conn);
    LoadTransferOffers(Conn, State.TransferOffers);
    LoadShortlist(Conn, State);

    State.RebuildIndexes;

    // Initialize empty standings tables for freshly created seasons
    for I := 0 to State.Leagues.Count - 1 do
      if Length(State.Leagues[I].Standings) = 0 then
        State.Leagues[I].InitStandings(State.SeasonYear);

    State.CurrentSaveFile := Conn.DatabasePath;
    State.DaysSinceAutoSave := 0;
    State.IsCareerLoaded := True;
    State.IsDirty := False;
    Result := True;
  except
    on E: Exception do
    begin
      State.Clear;
      Conn.Close;
      AErrorMsg := 'Failed to load career: ' + E.Message;
    end;
  end;
end;

class function TSaveLoadManager.SaveCareer(out AErrorMsg: string;
  AState: TGameState; AConn: TDBConnection): Boolean;
var
  State: TGameState;
  Conn: TDBConnection;
begin
  Result := False;
  AErrorMsg := '';

  State := ResolveState(AState);
  Conn := ResolveConn(AConn);
  if (State = nil) or (Conn = nil) or (not State.IsCareerLoaded) then
  begin
    AErrorMsg := 'No active career loaded to save.';
    Exit;
  end;

  if not Conn.IsConnected then
  begin
    if (State.CurrentSaveFile = '') or (not Conn.Open(State.CurrentSaveFile)) then
    begin
      AErrorMsg := 'Database connection is closed and cannot be reopened.';
      Exit;
    end;
  end;

  // Single outer transaction coalesces all repository saves into one atomic disk commit
  Conn.BeginTransaction;
  try
    SaveGameStateMeta(Conn, State);
    TRepoClub.SaveAllClubs(State.Clubs, Conn);
    TRepoClub.SaveAllTactics(State.Clubs, Conn);
    TRepoClub.SaveAllStaff(State.Staff, Conn);
    TRepoPlayer.SaveAllPlayers(State.Players, Conn);
    TRepoLeague.SaveAllStandings(State.Leagues, Conn);
    TRepoMatch.SaveAllFixtures(State.Fixtures, Conn);
    TRepoFinance.SaveAllTransactions(State.FinanceTransactions, Conn);
    TRepoInbox.SaveAllMessages(State.InboxMessages, Conn);
    TRepoLeague.SaveAllSeasonHistory(State.SeasonHistory, Conn);
    SaveTransferOffers(Conn, State.TransferOffers);
    SaveShortlist(Conn, State);

    Conn.Commit;
    State.DaysSinceAutoSave := 0;
    State.IsDirty := False;
    Result := True;
  except
    on E: Exception do
    begin
      Conn.Rollback;
      AErrorMsg := 'Failed to save career: ' + E.Message;
    end;
  end;
end;

class function TSaveLoadManager.SaveCareerAs(const ANewFilePath: string;
  out AErrorMsg: string; AState: TGameState; AConn: TDBConnection): Boolean;
var
  State: TGameState;
  Conn: TDBConnection;
  SrcPath, DstPath: string;
begin
  Result := False;
  AErrorMsg := '';

  State := ResolveState(AState);
  Conn := ResolveConn(AConn);
  if (State = nil) or (Conn = nil) or (not State.IsCareerLoaded) then
  begin
    AErrorMsg := 'No active career loaded.';
    Exit;
  end;

  DstPath := ConfigManager.ResolvePath(ANewFilePath);
  if SameText(DstPath, State.CurrentSaveFile) then
    Exit(SaveCareer(AErrorMsg, State, Conn));

  SrcPath := State.CurrentSaveFile;
  if (SrcPath = '') or (not FileExists(SrcPath)) then
    SrcPath := ConfigManager.ResolvePath(ConfigManager.Settings.MasterDB);

  // Release file handle before cloning on Win32 so the original save stays intact
  Conn.Close;
  if not CopyFileStream(SrcPath, DstPath) then
  begin
    if State.CurrentSaveFile <> '' then
      Conn.Open(State.CurrentSaveFile);
    AErrorMsg := 'Failed to create target save file: ' + DstPath;
    Exit;
  end;

  if not Conn.Open(DstPath) then
  begin
    if State.CurrentSaveFile <> '' then
      Conn.Open(State.CurrentSaveFile);
    AErrorMsg := 'Failed to open new save file: ' + Conn.LastError;
    Exit;
  end;

  State.CurrentSaveFile := Conn.DatabasePath;
  Result := SaveCareer(AErrorMsg, State, Conn);
end;

class function TSaveLoadManager.CreateAndLoadNewCareer(
  const ASaveName, AManagerName: string; AUserClubId: Integer;
  out AErrorMsg: string; AState: TGameState): Boolean;
var
  SavePath: string;
begin
  Result := False;
  AErrorMsg := '';

  if not TDBInitializer.CreateNewCareer(ASaveName, AManagerName, AUserClubId, SavePath, AErrorMsg) then
    Exit;

  Result := LoadCareer(SavePath, AErrorMsg, AState, DBConn);
end;

class function TSaveLoadManager.AutoSaveIfDue(AIntervalDays: Integer;
  out AErrorMsg: string; AState: TGameState; AConn: TDBConnection): Boolean;
var
  State: TGameState;
begin
  AErrorMsg := '';
  State := ResolveState(AState);
  if (State = nil) or (not State.IsCareerLoaded) then
    Exit(False);

  if (AIntervalDays > 0) and (State.DaysSinceAutoSave >= AIntervalDays) and State.IsDirty then
    Result := SaveCareer(AErrorMsg, State, AConn)
  else
    Result := True;
end;

class function TSaveLoadManager.QuickSave(out AErrorMsg: string;
  AState: TGameState; AConn: TDBConnection): Boolean;
var
  State: TGameState;
begin
  AErrorMsg := '';
  State := ResolveState(AState);
  if (State = nil) or (not State.IsCareerLoaded) then
  begin
    AErrorMsg := 'No active career loaded.';
    Exit(False);
  end;

  if not State.IsDirty then
    Exit(True);

  Result := SaveCareer(AErrorMsg, State, AConn);
end;

class procedure TSaveLoadManager.CloseCareer(AState: TGameState;
  AConn: TDBConnection);
var
  State: TGameState;
  Conn: TDBConnection;
begin
  Conn := ResolveConn(AConn);
  if Conn <> nil then
    Conn.Close;

  State := ResolveState(AState);
  if State <> nil then
    State.Clear;
end;

end.

