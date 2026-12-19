unit uRepoFinance;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLDB,
  uGameTypes,
  uModelFinance,
  uDBConnection;

type
  { High-efficiency SQLite3 repository for the `finance_transactions` ledger table.
    Uses UniDirectional scans, cached TField/TParam pointers, and batched UPSERTs. }
  TRepoFinance = class
  private
    class function ResolveConn(AConn: TDBConnection): TDBConnection; inline;
    class procedure ReadQueryIntoList(Q: TSQLQuery; AList: TFinanceTransactionList);
  public
    // Read Operations
    class procedure LoadAllTransactions(ATransactions: TFinanceTransactionList;
      AConn: TDBConnection = nil);
    class procedure LoadTransactionsByClub(AClubId: Integer;
      ATransactions: TFinanceTransactionList; ALimit: Integer = 0;
      AConn: TDBConnection = nil);
    class procedure LoadTransactionsByDateRange(AClubId: Integer;
      const AFromDate, AToDate: string; ATransactions: TFinanceTransactionList;
      AConn: TDBConnection = nil);

    // Write Operations
    class procedure SaveTransaction(ATrans: TFinanceTransaction;
      AConn: TDBConnection = nil);
    class procedure SaveAllTransactions(ATransactions: TFinanceTransactionList;
      AConn: TDBConnection = nil);
    class procedure DeleteTransaction(ATransId: Integer;
      AConn: TDBConnection = nil);
    class procedure DeleteTransactionsBeforeDate(const ADateISO: string;
      AConn: TDBConnection = nil);
  end;

implementation

const
  SQL_SELECT_TRANS_COLS =
    'id, club_id, trans_date, category, description, amount';

  SQL_INSERT_TRANS_AUTOID =
    'INSERT INTO finance_transactions (club_id, trans_date, category, description, amount) ' +
    'VALUES (:cid, :dt, :cat, :desc, :amt);';

  SQL_UPSERT_TRANS =
    'INSERT INTO finance_transactions (id, club_id, trans_date, category, description, amount) ' +
    'VALUES (:id, :cid, :dt, :cat, :desc, :amt) ' +
    'ON CONFLICT(id) DO UPDATE SET ' +
    'club_id = excluded.club_id, trans_date = excluded.trans_date, ' +
    'category = excluded.category, description = excluded.description, ' +
    'amount = excluded.amount;';

{ TRepoFinance }

class function TRepoFinance.ResolveConn(AConn: TDBConnection): TDBConnection;
begin
  if AConn <> nil then
    Result := AConn
  else
    Result := DBConn;
end;

class procedure TRepoFinance.ReadQueryIntoList(Q: TSQLQuery;
  AList: TFinanceTransactionList);
var
  FId, FCid, FDate, FCat, FDesc, FAmt: TField;
  T: TFinanceTransaction;
begin
  Q.UniDirectional := True;
  Q.Open;
  if not Q.EOF then
  begin
    FId   := Q.FieldByName('id');
    FCid  := Q.FieldByName('club_id');
    FDate := Q.FieldByName('trans_date');
    FCat  := Q.FieldByName('category');
    FDesc := Q.FieldByName('description');
    FAmt  := Q.FieldByName('amount');

    while not Q.EOF do
    begin
      T := TFinanceTransaction.Create;
      T.Id          := FId.AsInteger;
      T.ClubId      := FCid.AsInteger;
      T.TransDate   := FDate.AsString;
      T.Category    := StrToFinanceCategory(FCat.AsString);
      T.Description := FDesc.AsString;
      T.Amount      := FAmt.AsLargeInt;
      AList.Add(T);
      Q.Next;
    end;
  end;
  Q.Close;
end;

class procedure TRepoFinance.LoadAllTransactions(
  ATransactions: TFinanceTransactionList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if ATransactions = nil then
    Exit;
  ATransactions.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT ' + SQL_SELECT_TRANS_COLS + ' FROM finance_transactions ' +
    'ORDER BY trans_date ASC, id ASC;'
  );
  try
    ReadQueryIntoList(Q, ATransactions);
  finally
    Q.Free;
  end;
end;

class procedure TRepoFinance.LoadTransactionsByClub(AClubId: Integer;
  ATransactions: TFinanceTransactionList; ALimit: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  SQL: string;
begin
  if ATransactions = nil then
    Exit;
  ATransactions.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) or (AClubId <= 0) then
    Exit;

  SQL :=
    'SELECT ' + SQL_SELECT_TRANS_COLS + ' FROM finance_transactions ' +
    'WHERE club_id = :cid ORDER BY trans_date DESC, id DESC';
  if ALimit > 0 then
    SQL := SQL + ' LIMIT ' + IntToStr(ALimit);
  SQL := SQL + ';';

  Q := Conn.CreateQuery(SQL);
  try
    Q.ParamByName('cid').AsInteger := AClubId;
    ReadQueryIntoList(Q, ATransactions);
  finally
    Q.Free;
  end;
end;

class procedure TRepoFinance.LoadTransactionsByDateRange(AClubId: Integer;
  const AFromDate, AToDate: string; ATransactions: TFinanceTransactionList;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if ATransactions = nil then
    Exit;
  ATransactions.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) or (AClubId <= 0) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT ' + SQL_SELECT_TRANS_COLS + ' FROM finance_transactions ' +
    'WHERE club_id = :cid AND trans_date >= :d1 AND trans_date <= :d2 ' +
    'ORDER BY trans_date ASC, id ASC;'
  );
  try
    Q.ParamByName('cid').AsInteger := AClubId;
    Q.ParamByName('d1').AsString   := AFromDate;
    Q.ParamByName('d2').AsString   := AToDate;
    ReadQueryIntoList(Q, ATransactions);
  finally
    Q.Free;
  end;
end;

class procedure TRepoFinance.SaveTransaction(ATrans: TFinanceTransaction;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if ATrans = nil then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    if ATrans.Id <= 0 then
    begin
      Q := Conn.CreateQuery(SQL_INSERT_TRANS_AUTOID);
      try
        Q.ParamByName('cid').AsInteger  := ATrans.ClubId;
        Q.ParamByName('dt').AsString    := ATrans.TransDate;
        Q.ParamByName('cat').AsString   := FinanceCategoryToStr(ATrans.Category);
        Q.ParamByName('desc').AsString  := ATrans.Description;
        Q.ParamByName('amt').AsLargeInt := ATrans.Amount;
        Q.ExecSQL;
      finally
        Q.Free;
      end;
      ATrans.Id := Integer(Conn.GetLastInsertRowId);
    end
    else
    begin
      Q := Conn.CreateQuery(SQL_UPSERT_TRANS);
      try
        Q.ParamByName('id').AsInteger   := ATrans.Id;
        Q.ParamByName('cid').AsInteger  := ATrans.ClubId;
        Q.ParamByName('dt').AsString    := ATrans.TransDate;
        Q.ParamByName('cat').AsString   := FinanceCategoryToStr(ATrans.Category);
        Q.ParamByName('desc').AsString  := ATrans.Description;
        Q.ParamByName('amt').AsLargeInt := ATrans.Amount;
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

class procedure TRepoFinance.SaveAllTransactions(
  ATransactions: TFinanceTransactionList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  QUpsert, QIns: TSQLQuery;
  UId, UCid, UDt, UCat, UDesc, UAmt: TParam;
  ICid, IDt, ICat, IDesc, IAmt: TParam;
  I: Integer;
  T: TFinanceTransaction;
begin
  if (ATransactions = nil) or (ATransactions.Count = 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  QUpsert := nil;
  QIns := nil;
  UId := nil; UCid := nil; UDt := nil; UCat := nil; UDesc := nil; UAmt := nil;
  ICid := nil; IDt := nil; ICat := nil; IDesc := nil; IAmt := nil;

  Conn.BeginTransaction;
  try
    try
      for I := 0 to ATransactions.Count - 1 do
      begin
        T := ATransactions[I];
        if T = nil then
          Continue;

        if T.Id <= 0 then
        begin
          if QIns = nil then
          begin
            QIns := Conn.CreateQuery(SQL_INSERT_TRANS_AUTOID);
            QIns.Prepare;
            ICid  := QIns.ParamByName('cid');
            IDt   := QIns.ParamByName('dt');
            ICat  := QIns.ParamByName('cat');
            IDesc := QIns.ParamByName('desc');
            IAmt  := QIns.ParamByName('amt');
          end;

          ICid.AsInteger  := T.ClubId;
          IDt.AsString    := T.TransDate;
          ICat.AsString   := FinanceCategoryToStr(T.Category);
          IDesc.AsString  := T.Description;
          IAmt.AsLargeInt := T.Amount;
          QIns.ExecSQL;
          T.Id := Integer(Conn.GetLastInsertRowId);
        end
        else
        begin
          if QUpsert = nil then
          begin
            QUpsert := Conn.CreateQuery(SQL_UPSERT_TRANS);
            QUpsert.Prepare;
            UId   := QUpsert.ParamByName('id');
            UCid  := QUpsert.ParamByName('cid');
            UDt   := QUpsert.ParamByName('dt');
            UCat  := QUpsert.ParamByName('cat');
            UDesc := QUpsert.ParamByName('desc');
            UAmt  := QUpsert.ParamByName('amt');
          end;

          UId.AsInteger   := T.Id;
          UCid.AsInteger  := T.ClubId;
          UDt.AsString    := T.TransDate;
          UCat.AsString   := FinanceCategoryToStr(T.Category);
          UDesc.AsString  := T.Description;
          UAmt.AsLargeInt := T.Amount;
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

class procedure TRepoFinance.DeleteTransaction(ATransId: Integer;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if ATransId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery('DELETE FROM finance_transactions WHERE id = :id;');
    try
      Q.ParamByName('id').AsInteger := ATransId;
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

class procedure TRepoFinance.DeleteTransactionsBeforeDate(const ADateISO: string;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if ADateISO = '' then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery('DELETE FROM finance_transactions WHERE trans_date < :dt;');
    try
      Q.ParamByName('dt').AsString := ADateISO;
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

