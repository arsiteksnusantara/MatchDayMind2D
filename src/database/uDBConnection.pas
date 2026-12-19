unit uDBConnection;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLDB, SQLite3Conn, SQLite3Dyn,
  uAppConstants, uConfigManager;

type
  { Lightweight SQLite3 Database Connection Manager optimized for Win32.
    Manages connection lifecycle, PRAGMA tuning, explicit transactions, and query helpers. }
  TDBConnection = class
  private
    FConn: TSQLite3Connection;
    FTrans: TSQLTransaction;
    FDatabasePath: string;
    FLastError: string;
    FTransDepth: Integer;

    procedure ConfigureSQLiteLibrary;
    procedure ApplyPragmas;
  public
    constructor Create;
    destructor Destroy; override;

    // Connection Lifecycle
    function Open(const ADBFilePath: string): Boolean;
    procedure Close;
    function IsConnected: Boolean; inline;
    function InitializeFromSchema(const ASchemaFilePath: string): Boolean;

    // Transaction Management (Nesting-safe for batch repository operations)
    procedure BeginTransaction;
    procedure Commit;
    procedure Rollback;
    function InTransaction: Boolean; inline;

    // Execution & Query Helpers
    function CreateQuery(const ASQL: string = ''): TSQLQuery;
    procedure ExecSQL(const ASQL: string);
    function ExecScript(const ASQLScript: string): Boolean;
    function ExecScriptFile(const AFilePath: string): Boolean;

    // Scalar & Metadata Helpers
    function ExecuteScalarInt(const ASQL: string; ADefault: Int64 = 0): Int64;
    function ExecuteScalarStr(const ASQL: string; const ADefault: string = ''): string;
    function GetLastInsertRowId: Int64;
    function TableExists(const ATableName: string): Boolean;

    // Maintenance
    procedure Vacuum;

    property Connection: TSQLite3Connection read FConn;
    property Transaction: TSQLTransaction read FTrans;
    property DatabasePath: string read FDatabasePath;
    property LastError: string read FLastError;
  end;

var
  // Global singleton database connection
  DBConn: TDBConnection;

implementation

{ TDBConnection }

constructor TDBConnection.Create;
begin
  inherited Create;
  FDatabasePath := '';
  FLastError := '';
  FTransDepth := 0;

  FConn := TSQLite3Connection.Create(nil);
  FTrans := TSQLTransaction.Create(nil);

  FConn.Transaction := FTrans;
  FTrans.DataBase := FConn;
  FTrans.Action := caCommit;
end;

destructor TDBConnection.Destroy;
begin
  Close;
  FreeAndNil(FTrans);
  FreeAndNil(FConn);
  inherited Destroy;
end;

procedure TDBConnection.ConfigureSQLiteLibrary;
var
  LocalDLL: string;
begin
  LocalDLL := ConfigManager.ResolvePath(DLL_SQLITE3);
  if FileExists(LocalDLL) then
    SQLiteDefaultLibrary := LocalDLL;
end;

procedure TDBConnection.ApplyPragmas;
begin
  if not IsConnected then
    Exit;

  try
    // Enforce referential integrity & tune SQLite for fast Win32 desktop I/O
    FConn.ExecuteDirect('PRAGMA foreign_keys = ON;');
    FConn.ExecuteDirect('PRAGMA synchronous = NORMAL;');
    FConn.ExecuteDirect('PRAGMA temp_store = MEMORY;');
    FConn.ExecuteDirect('PRAGMA cache_size = -8000;'); // ~8 MB page cache
    if FTrans.Active then
      FTrans.Commit;
  except
    on E: Exception do
      FLastError := E.Message;
  end;
end;

function TDBConnection.Open(const ADBFilePath: string): Boolean;
var
  FullPath, DirPath: string;
begin
  Result := False;
  FLastError := '';

  Close;
  ConfigureSQLiteLibrary;

  FullPath := ConfigManager.ResolvePath(ADBFilePath);
  DirPath := ExtractFilePath(FullPath);
  if (DirPath <> '') and (not DirectoryExists(DirPath)) then
    ForceDirectories(DirPath);

  try
    FConn.DatabaseName := FullPath;
    FConn.Connected := True;
    FDatabasePath := FullPath;
    FTransDepth := 0;
    ApplyPragmas;
    Result := True;
  except
    on E: Exception do
    begin
      FLastError := E.Message;
      FDatabasePath := '';
      if FConn.Connected then
        FConn.Connected := False;
    end;
  end;
end;

procedure TDBConnection.Close;
begin
  FTransDepth := 0;
  try
    if FTrans.Active then
      FTrans.Rollback;
  except
    // Ignore rollback errors during forced teardown
  end;

  if FConn.Connected then
    FConn.Connected := False;

  FDatabasePath := '';
end;

function TDBConnection.IsConnected: Boolean;
begin
  Result := (FConn <> nil) and FConn.Connected;
end;

function TDBConnection.InitializeFromSchema(const ASchemaFilePath: string): Boolean;
begin
  if not IsConnected then
  begin
    FLastError := 'Database is not connected.';
    Exit(False);
  end;
  Result := ExecScriptFile(ASchemaFilePath);
end;

procedure TDBConnection.BeginTransaction;
begin
  if not IsConnected then
    Exit;

  if FTransDepth = 0 then
  begin
    if not FTrans.Active then
      FTrans.StartTransaction;
  end;
  Inc(FTransDepth);
end;

procedure TDBConnection.Commit;
begin
  if not IsConnected then
    Exit;

  if FTransDepth > 0 then
    Dec(FTransDepth);

  if (FTransDepth = 0) and FTrans.Active then
    FTrans.Commit;
end;

procedure TDBConnection.Rollback;
begin
  if not IsConnected then
    Exit;

  FTransDepth := 0;
  if FTrans.Active then
    FTrans.Rollback;
end;

function TDBConnection.InTransaction: Boolean;
begin
  Result := (FTransDepth > 0) and FTrans.Active;
end;

function TDBConnection.CreateQuery(const ASQL: string): TSQLQuery;
begin
  Result := TSQLQuery.Create(nil);
  Result.DataBase := FConn;
  Result.Transaction := FTrans;
  Result.UsePrimaryKeyAsKey := False;
  if ASQL <> '' then
    Result.SQL.Text := ASQL;
end;

procedure TDBConnection.ExecSQL(const ASQL: string);
var
  AutoCommit: Boolean;
begin
  if not IsConnected then
    Exit;

  AutoCommit := FTransDepth = 0;
  if AutoCommit and (not FTrans.Active) then
    FTrans.StartTransaction;

  try
    FConn.ExecuteDirect(ASQL);
    if AutoCommit and FTrans.Active then
      FTrans.Commit;
  except
    on E: Exception do
    begin
      FLastError := E.Message;
      if AutoCommit and FTrans.Active then
        FTrans.Rollback;
      raise;
    end;
  end;
end;

function TDBConnection.ExecScript(const ASQLScript: string): Boolean;
var
  Script: TSQLScript;
  AutoCommit: Boolean;
begin
  Result := False;
  FLastError := '';
  if not IsConnected then
    Exit;

  AutoCommit := FTransDepth = 0;
  Script := TSQLScript.Create(nil);
  try
    Script.DataBase := FConn;
    Script.Transaction := FTrans;
    Script.UseCommit := False;
    Script.UseSetTerm := False;
    Script.CommentsInSQL := False;
    Script.Script.Text := ASQLScript;

    if AutoCommit and (not FTrans.Active) then
      FTrans.StartTransaction;

    try
      Script.ExecuteScript;
      if AutoCommit and FTrans.Active then
        FTrans.Commit;
      Result := True;
    except
      on E: Exception do
      begin
        FLastError := E.Message;
        if AutoCommit and FTrans.Active then
          FTrans.Rollback;
      end;
    end;
  finally
    Script.Free;
  end;
end;

function TDBConnection.ExecScriptFile(const AFilePath: string): Boolean;
var
  FullPath: string;
  SL: TStringList;
begin
  Result := False;
  FullPath := ConfigManager.ResolvePath(AFilePath);
  if not FileExists(FullPath) then
  begin
    FLastError := 'SQL script file not found: ' + FullPath;
    Exit;
  end;

  SL := TStringList.Create;
  try
    SL.LoadFromFile(FullPath);
    Result := ExecScript(SL.Text);
  finally
    SL.Free;
  end;
end;

function TDBConnection.ExecuteScalarInt(const ASQL: string; ADefault: Int64): Int64;
var
  Q: TSQLQuery;
begin
  Result := ADefault;
  if not IsConnected then
    Exit;

  Q := CreateQuery(ASQL);
  try
    Q.Open;
    if (not Q.EOF) and (not Q.Fields[0].IsNull) then
      Result := Q.Fields[0].AsLargeInt;
    Q.Close;
  finally
    Q.Free;
  end;
end;

function TDBConnection.ExecuteScalarStr(const ASQL: string; const ADefault: string): string;
var
  Q: TSQLQuery;
begin
  Result := ADefault;
  if not IsConnected then
    Exit;

  Q := CreateQuery(ASQL);
  try
    Q.Open;
    if (not Q.EOF) and (not Q.Fields[0].IsNull) then
      Result := Q.Fields[0].AsString;
    Q.Close;
  finally
    Q.Free;
  end;
end;

function TDBConnection.GetLastInsertRowId: Int64;
begin
  Result := ExecuteScalarInt('SELECT last_insert_rowid();', 0);
end;

function TDBConnection.TableExists(const ATableName: string): Boolean;
var
  Q: TSQLQuery;
begin
  Result := False;
  if not IsConnected then
    Exit;

  Q := CreateQuery('SELECT 1 FROM sqlite_master WHERE type = ''table'' AND name = :name LIMIT 1;');
  try
    Q.ParamByName('name').AsString := ATableName;
    Q.Open;
    Result := not Q.EOF;
    Q.Close;
  finally
    Q.Free;
  end;
end;

procedure TDBConnection.Vacuum;
begin
  if not IsConnected then
    Exit;
  if FTrans.Active then
    FTrans.Commit;
  try
    FConn.ExecuteDirect('VACUUM;');
  except
    on E: Exception do
      FLastError := E.Message;
  end;
end;

initialization
  DBConn := TDBConnection.Create;

finalization
  FreeAndNil(DBConn);

end.

