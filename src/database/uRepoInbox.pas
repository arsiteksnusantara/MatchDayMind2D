unit uRepoInbox;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLDB,
  uGameTypes,
  uModelInbox,
  uDBConnection;

type
  { High-efficiency SQLite3 repository for the `inbox_messages` table.
    Uses UniDirectional scans, cached TField/TParam pointers, and batched UPSERTs. }
  TRepoInbox = class
  private
    class function ResolveConn(AConn: TDBConnection): TDBConnection; inline;
    class function CategoryToDBStr(ACat: TInboxCategory): string; inline;
    class function DBStrToCategory(const S: string): TInboxCategory;
    class function ActionToDBStr(AAction: TInboxActionType): string; inline;
    class function DBStrToAction(const S: string): TInboxActionType;
    class procedure ReadQueryIntoList(Q: TSQLQuery; AList: TInboxMessageList);
  public
    // Read Operations
    class procedure LoadAllMessages(AMessages: TInboxMessageList;
      AConn: TDBConnection = nil);
    class procedure LoadMessagesByClub(AClubId: Integer; AMessages: TInboxMessageList;
      ALimit: Integer = 0; AConn: TDBConnection = nil);
    class function LoadUnreadCount(AClubId: Integer;
      AConn: TDBConnection = nil): Integer;

    // Write Operations
    class procedure SaveMessage(AMsg: TInboxMessage; AConn: TDBConnection = nil);
    class procedure SaveAllMessages(AMessages: TInboxMessageList;
      AConn: TDBConnection = nil);
    class procedure MarkAsRead(AMsgId: Integer; AConn: TDBConnection = nil);
    class procedure MarkAllAsRead(AClubId: Integer; AConn: TDBConnection = nil);
    class procedure MarkActionResolved(AMsgId: Integer; AConn: TDBConnection = nil);
    class procedure DeleteMessage(AMsgId: Integer; AConn: TDBConnection = nil);
    class procedure DeleteOldReadMessages(AClubId: Integer;
      const ABeforeDateISO: string; AConn: TDBConnection = nil);
  end;

implementation

const
  SQL_SELECT_INBOX_COLS =
    'id, club_id, msg_date, category, sender, subject, body, ' +
    'is_read, requires_action, action_type, action_ref_id';

  SQL_INSERT_INBOX_AUTOID =
    'INSERT INTO inbox_messages (' +
    'club_id, msg_date, category, sender, subject, body, ' +
    'is_read, requires_action, action_type, action_ref_id) ' +
    'VALUES (:cid, :dt, :cat, :snd, :subj, :body, :rd, :req, :act, :aref);';

  SQL_UPSERT_INBOX =
    'INSERT INTO inbox_messages (' + SQL_SELECT_INBOX_COLS + ') ' +
    'VALUES (:id, :cid, :dt, :cat, :snd, :subj, :body, :rd, :req, :act, :aref) ' +
    'ON CONFLICT(id) DO UPDATE SET ' +
    'club_id = excluded.club_id, msg_date = excluded.msg_date, ' +
    'category = excluded.category, sender = excluded.sender, ' +
    'subject = excluded.subject, body = excluded.body, ' +
    'is_read = excluded.is_read, requires_action = excluded.requires_action, ' +
    'action_type = excluded.action_type, action_ref_id = excluded.action_ref_id;';

{ TRepoInbox }

class function TRepoInbox.ResolveConn(AConn: TDBConnection): TDBConnection;
begin
  if AConn <> nil then
    Result := AConn
  else
    Result := DBConn;
end;

class function TRepoInbox.CategoryToDBStr(ACat: TInboxCategory): string;
begin
  case ACat of
    icGeneral:  Result := 'GENERAL';
    icMatch:    Result := 'MATCH';
    icTransfer: Result := 'TRANSFER';
    icMedical:  Result := 'MEDICAL';
    icBoard:    Result := 'BOARD';
    icAcademy:  Result := 'ACADEMY';
  else
    Result := 'GENERAL';
  end;
end;

class function TRepoInbox.DBStrToCategory(const S: string): TInboxCategory;
var
  U: string;
begin
  U := UpperCase(Trim(S));
  if U = 'MATCH' then
    Result := icMatch
  else if U = 'TRANSFER' then
    Result := icTransfer
  else if U = 'MEDICAL' then
    Result := icMedical
  else if U = 'BOARD' then
    Result := icBoard
  else if U = 'ACADEMY' then
    Result := icAcademy
  else
    Result := icGeneral;
end;

class function TRepoInbox.ActionToDBStr(AAction: TInboxActionType): string;
begin
  case AAction of
    iaTransferOffer: Result := 'TRANSFER_OFFER';
    iaContract:      Result := 'CONTRACT';
    iaBoardMeeting:  Result := 'BOARD_MEETING';
  else
    Result := 'NONE';
  end;
end;

class function TRepoInbox.DBStrToAction(const S: string): TInboxActionType;
var
  U: string;
begin
  U := UpperCase(Trim(S));
  if U = 'TRANSFER_OFFER' then
    Result := iaTransferOffer
  else if U = 'CONTRACT' then
    Result := iaContract
  else if U = 'BOARD_MEETING' then
    Result := iaBoardMeeting
  else
    Result := iaNone;
end;

class procedure TRepoInbox.ReadQueryIntoList(Q: TSQLQuery; AList: TInboxMessageList);
var
  FId, FCid, FDate, FCat, FSnd, FSubj, FBody: TField;
  FRead, FReq, FAct, FRef: TField;
  M: TInboxMessage;
begin
  Q.UniDirectional := True;
  Q.Open;
  if not Q.EOF then
  begin
    FId   := Q.FieldByName('id');
    FCid  := Q.FieldByName('club_id');
    FDate := Q.FieldByName('msg_date');
    FCat  := Q.FieldByName('category');
    FSnd  := Q.FieldByName('sender');
    FSubj := Q.FieldByName('subject');
    FBody := Q.FieldByName('body');
    FRead := Q.FieldByName('is_read');
    FReq  := Q.FieldByName('requires_action');
    FAct  := Q.FieldByName('action_type');
    FRef  := Q.FieldByName('action_ref_id');

    while not Q.EOF do
    begin
      M := TInboxMessage.Create;
      M.Id             := FId.AsInteger;
      M.ClubId         := FCid.AsInteger;
      M.MsgDate        := FDate.AsString;
      M.Category       := DBStrToCategory(FCat.AsString);
      M.Sender         := FSnd.AsString;
      M.Subject        := FSubj.AsString;
      M.Body           := FBody.AsString;
      M.IsRead         := FRead.AsInteger <> 0;
      M.RequiresAction := FReq.AsInteger <> 0;
      M.ActionType     := DBStrToAction(FAct.AsString);
      if FRef.IsNull then
        M.ActionRefId  := 0
      else
        M.ActionRefId  := FRef.AsInteger;
      AList.Add(M);
      Q.Next;
    end;
  end;
  Q.Close;
end;

class procedure TRepoInbox.LoadAllMessages(AMessages: TInboxMessageList;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AMessages = nil then
    Exit;
  AMessages.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT ' + SQL_SELECT_INBOX_COLS + ' FROM inbox_messages ' +
    'ORDER BY msg_date DESC, id DESC;'
  );
  try
    ReadQueryIntoList(Q, AMessages);
  finally
    Q.Free;
  end;
end;

class procedure TRepoInbox.LoadMessagesByClub(AClubId: Integer;
  AMessages: TInboxMessageList; ALimit: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  SQL: string;
begin
  if AMessages = nil then
    Exit;
  AMessages.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) or (AClubId <= 0) then
    Exit;

  SQL :=
    'SELECT ' + SQL_SELECT_INBOX_COLS + ' FROM inbox_messages ' +
    'WHERE club_id = :cid ORDER BY msg_date DESC, id DESC';
  if ALimit > 0 then
    SQL := SQL + ' LIMIT ' + IntToStr(ALimit);
  SQL := SQL + ';';

  Q := Conn.CreateQuery(SQL);
  try
    Q.ParamByName('cid').AsInteger := AClubId;
    ReadQueryIntoList(Q, AMessages);
  finally
    Q.Free;
  end;
end;

class function TRepoInbox.LoadUnreadCount(AClubId: Integer;
  AConn: TDBConnection): Integer;
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  Result := 0;
  if AClubId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT COUNT(*) FROM inbox_messages WHERE club_id = :cid AND is_read = 0;'
  );
  try
    Q.ParamByName('cid').AsInteger := AClubId;
    Q.Open;
    if (not Q.EOF) and (not Q.Fields[0].IsNull) then
      Result := Q.Fields[0].AsInteger;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class procedure TRepoInbox.SaveMessage(AMsg: TInboxMessage; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AMsg = nil then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    if AMsg.Id <= 0 then
    begin
      Q := Conn.CreateQuery(SQL_INSERT_INBOX_AUTOID);
      try
        Q.ParamByName('cid').AsInteger  := AMsg.ClubId;
        Q.ParamByName('dt').AsString    := AMsg.MsgDate;
        Q.ParamByName('cat').AsString   := CategoryToDBStr(AMsg.Category);
        Q.ParamByName('snd').AsString   := AMsg.Sender;
        Q.ParamByName('subj').AsString  := AMsg.Subject;
        Q.ParamByName('body').AsString  := AMsg.Body;
        Q.ParamByName('rd').AsInteger   := Ord(AMsg.IsRead);
        Q.ParamByName('req').AsInteger  := Ord(AMsg.RequiresAction);
        Q.ParamByName('act').AsString   := ActionToDBStr(AMsg.ActionType);
        Q.ParamByName('aref').AsInteger := AMsg.ActionRefId;
        Q.ExecSQL;
      finally
        Q.Free;
      end;
      AMsg.Id := Integer(Conn.GetLastInsertRowId);
    end
    else
    begin
      Q := Conn.CreateQuery(SQL_UPSERT_INBOX);
      try
        Q.ParamByName('id').AsInteger   := AMsg.Id;
        Q.ParamByName('cid').AsInteger  := AMsg.ClubId;
        Q.ParamByName('dt').AsString    := AMsg.MsgDate;
        Q.ParamByName('cat').AsString   := CategoryToDBStr(AMsg.Category);
        Q.ParamByName('snd').AsString   := AMsg.Sender;
        Q.ParamByName('subj').AsString  := AMsg.Subject;
        Q.ParamByName('body').AsString  := AMsg.Body;
        Q.ParamByName('rd').AsInteger   := Ord(AMsg.IsRead);
        Q.ParamByName('req').AsInteger  := Ord(AMsg.RequiresAction);
        Q.ParamByName('act').AsString   := ActionToDBStr(AMsg.ActionType);
        Q.ParamByName('aref').AsInteger := AMsg.ActionRefId;
        Q.ExecSQL;
      finally
        Q.Free;
      end;
    end;
    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoInbox.SaveAllMessages(AMessages: TInboxMessageList;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  QUpsert, QIns: TSQLQuery;
  UId, UCid, UDt, UCat, USnd, USubj, UBody, URd, UReq, UAct, URef: TParam;
  ICid, IDt, ICat, ISnd, ISubj, IBody, IRd, IReq, IAct, IRef: TParam;
  I: Integer;
  M: TInboxMessage;
begin
  if (AMessages = nil) or (AMessages.Count = 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  QUpsert := nil;
  QIns := nil;
  UId := nil; UCid := nil; UDt := nil; UCat := nil; USnd := nil;
  USubj := nil; UBody := nil; URd := nil; UReq := nil; UAct := nil; URef := nil;
  ICid := nil; IDt := nil; ICat := nil; ISnd := nil;
  ISubj := nil; IBody := nil; IRd := nil; IReq := nil; IAct := nil; IRef := nil;

  Conn.BeginTransaction;
  try
    try
      for I := 0 to AMessages.Count - 1 do
      begin
        M := AMessages[I];
        if M = nil then
          Continue;

        if M.Id <= 0 then
        begin
          if QIns = nil then
          begin
            QIns := Conn.CreateQuery(SQL_INSERT_INBOX_AUTOID);
            QIns.Prepare;
            ICid  := QIns.ParamByName('cid');
            IDt   := QIns.ParamByName('dt');
            ICat  := QIns.ParamByName('cat');
            ISnd  := QIns.ParamByName('snd');
            ISubj := QIns.ParamByName('subj');
            IBody := QIns.ParamByName('body');
            IRd   := QIns.ParamByName('rd');
            IReq  := QIns.ParamByName('req');
            IAct  := QIns.ParamByName('act');
            IRef  := QIns.ParamByName('aref');
          end;

          ICid.AsInteger  := M.ClubId;
          IDt.AsString    := M.MsgDate;
          ICat.AsString   := CategoryToDBStr(M.Category);
          ISnd.AsString   := M.Sender;
          ISubj.AsString  := M.Subject;
          IBody.AsString  := M.Body;
          IRd.AsInteger   := Ord(M.IsRead);
          IReq.AsInteger  := Ord(M.RequiresAction);
          IAct.AsString   := ActionToDBStr(M.ActionType);
          IRef.AsInteger  := M.ActionRefId;
          QIns.ExecSQL;
          M.Id := Integer(Conn.GetLastInsertRowId);
        end
        else
        begin
          if QUpsert = nil then
          begin
            QUpsert := Conn.CreateQuery(SQL_UPSERT_INBOX);
            QUpsert.Prepare;
            UId   := QUpsert.ParamByName('id');
            UCid  := QUpsert.ParamByName('cid');
            UDt   := QUpsert.ParamByName('dt');
            UCat  := QUpsert.ParamByName('cat');
            USnd  := QUpsert.ParamByName('snd');
            USubj := QUpsert.ParamByName('subj');
            UBody := QUpsert.ParamByName('body');
            URd   := QUpsert.ParamByName('rd');
            UReq  := QUpsert.ParamByName('req');
            UAct  := QUpsert.ParamByName('act');
            URef  := QUpsert.ParamByName('aref');
          end;

          UId.AsInteger   := M.Id;
          UCid.AsInteger  := M.ClubId;
          UDt.AsString    := M.MsgDate;
          UCat.AsString   := CategoryToDBStr(M.Category);
          USnd.AsString   := M.Sender;
          USubj.AsString  := M.Subject;
          UBody.AsString  := M.Body;
          URd.AsInteger   := Ord(M.IsRead);
          UReq.AsInteger  := Ord(M.RequiresAction);
          UAct.AsString   := ActionToDBStr(M.ActionType);
          URef.AsInteger  := M.ActionRefId;
          QUpsert.ExecSQL;
        end;
      end;
    finally
      QIns.Free;
      QUpsert.Free;
    end;
    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoInbox.MarkAsRead(AMsgId: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AMsgId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery('UPDATE inbox_messages SET is_read = 1 WHERE id = :id;');
    try
      Q.ParamByName('id').AsInteger := AMsgId;
      Q.ExecSQL;
    finally
      Q.Free;
    end;
    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoInbox.MarkAllAsRead(AClubId: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AClubId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(
      'UPDATE inbox_messages SET is_read = 1 WHERE club_id = :cid AND is_read = 0;'
    );
    try
      Q.ParamByName('cid').AsInteger := AClubId;
      Q.ExecSQL;
    finally
      Q.Free;
    end;
    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoInbox.MarkActionResolved(AMsgId: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AMsgId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(
      'UPDATE inbox_messages SET requires_action = 0, is_read = 1 WHERE id = :id;'
    );
    try
      Q.ParamByName('id').AsInteger := AMsgId;
      Q.ExecSQL;
    finally
      Q.Free;
    end;
    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoInbox.DeleteMessage(AMsgId: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AMsgId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery('DELETE FROM inbox_messages WHERE id = :id;');
    try
      Q.ParamByName('id').AsInteger := AMsgId;
      Q.ExecSQL;
    finally
      Q.Free;
    end;
    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoInbox.DeleteOldReadMessages(AClubId: Integer;
  const ABeforeDateISO: string; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if (AClubId <= 0) or (ABeforeDateISO = '') then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(
      'DELETE FROM inbox_messages ' +
      'WHERE club_id = :cid AND is_read = 1 AND requires_action = 0 AND msg_date < :dt;'
    );
    try
      Q.ParamByName('cid').AsInteger := AClubId;
      Q.ParamByName('dt').AsString   := ABeforeDateISO;
      Q.ExecSQL;
    finally
      Q.Free;
    end;
    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

end.

