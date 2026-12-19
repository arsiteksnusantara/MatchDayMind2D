unit uDBInitializer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DateUtils, DB, SQLDB,
  uAppConstants, uConfigManager, uDBConnection;

type
  { Metadata summary for the Load Career screen }
  TSaveSlotInfo = record
    FileName: string;
    FullPath: string;
    SaveName: string;
    ManagerName: string;
    ClubName: string;
    CurrentDate: string;
    SeasonYear: Integer;
    LastModified: TDateTime;
  end;

  TSaveSlotArray = array of TSaveSlotInfo;

  { Handles Master DB verification, Career Save cloning, initial fixture
    generation (Circle Method), and Save Slot enumeration on Win32. }
  TDBInitializer = class
  private
    class function CopyFileFast(const ASrcPath, ADstPath: string): Boolean;
    class function SanitizeFileName(const AName: string): string;
    class procedure GenerateInitialFixtures(AConn: TDBConnection; ASeasonYear: Integer);
  public
    { Ensures data and saves directories exist }
    class procedure EnsureDirectories;

    { Verifies that a connected database contains all core MVP tables }
    class function ValidateDatabaseSchema(AConn: TDBConnection): Boolean;

    { Ensures master_database.db exists; if missing, creates empty schema from schema.sql }
    class function EnsureMasterDatabase(out AErrorMsg: string): Boolean;

    { Creates a new career save by cloning master_database.db, applying user
      club/manager choices, and seeding initial season fixtures if absent. }
    class function CreateNewCareer(
      const ASaveName, AManagerName: string;
      AUserClubId: Integer;
      out AOutSavePath: string;
      out AErrorMsg: string
    ): Boolean;

    { Scans the saves directory and reads lightweight metadata from each .db file }
    class function ListSaveSlots: TSaveSlotArray;

    { Safely deletes a career save file }
    class function DeleteSaveFile(const AFullPath: string): Boolean;
  end;

implementation

const
  REQUIRED_TABLES: array[0..14] of string = (
    'game_state', 'leagues', 'clubs', 'staff', 'players',
    'club_tactics', 'tactic_slots', 'fixtures', 'match_player_stats',
    'league_standings', 'finance_transactions', 'transfer_offers',
    'shortlist', 'inbox_messages', 'season_history'
  );

{ TDBInitializer }

class function TDBInitializer.CopyFileFast(const ASrcPath, ADstPath: string): Boolean;
var
  Src, Dst: TFileStream;
begin
  Result := False;
  if not FileExists(ASrcPath) then
    Exit;

  ForceDirectories(ExtractFilePath(ADstPath));
  Src := TFileStream.Create(ASrcPath, fmOpenRead or fmShareDenyWrite);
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

class function TDBInitializer.SanitizeFileName(const AName: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(AName) do
  begin
    C := AName[I];
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-'] then
      Result := Result + C
    else if C = ' ' then
      Result := Result + '_';
  end;

  Result := Trim(Result);
  if Result = '' then
    Result := 'Career_' + FormatDateTime('yyyymmdd_hhnnss', Now);
end;

class procedure TDBInitializer.EnsureDirectories;
begin
  ForceDirectories(ConfigManager.ResolvePath(DIR_DATA));
  ForceDirectories(ConfigManager.ResolvePath(ConfigManager.Settings.SavesFolder));
end;

class function TDBInitializer.ValidateDatabaseSchema(AConn: TDBConnection): Boolean;
var
  I: Integer;
begin
  if (AConn = nil) or (not AConn.IsConnected) then
    Exit(False);

  for I := Low(REQUIRED_TABLES) to High(REQUIRED_TABLES) do
    if not AConn.TableExists(REQUIRED_TABLES[I]) then
      Exit(False);

  Result := True;
end;

class function TDBInitializer.EnsureMasterDatabase(out AErrorMsg: string): Boolean;
var
  MasterPath, SchemaPath: string;
  TempConn: TDBConnection;
begin
  Result := False;
  AErrorMsg := '';
  EnsureDirectories;

  MasterPath := ConfigManager.ResolvePath(ConfigManager.Settings.MasterDB);
  SchemaPath := ConfigManager.ResolvePath(FILE_SCHEMA_SQL);

  TempConn := TDBConnection.Create;
  try
    if not TempConn.Open(MasterPath) then
    begin
      AErrorMsg := 'Cannot open master database: ' + TempConn.LastError;
      Exit;
    end;

    if not ValidateDatabaseSchema(TempConn) then
    begin
      if not FileExists(SchemaPath) then
      begin
        AErrorMsg := 'Master database schema incomplete and schema.sql not found.';
        Exit;
      end;

      if not TempConn.InitializeFromSchema(SchemaPath) then
      begin
        AErrorMsg := 'Failed to initialize schema: ' + TempConn.LastError;
        Exit;
      end;
    end;

    Result := True;
  finally
    TempConn.Close;
    TempConn.Free;
  end;
end;

class procedure TDBInitializer.GenerateInitialFixtures(AConn: TDBConnection; ASeasonYear: Integer);
var
  QLeagues, QClubs, QIns: TSQLQuery;
  LeagueIds: array of Integer;
  ClubIds: array of Integer;
  LIdx, N, Half, RoundIdx, MatchIdx, I, TempId: Integer;
  HomeId, AwayId, ActualMatchday: Integer;
  StartDate, MatchDate: TDateTime;
  SwapHomeAway: Boolean;
begin
  if AConn.ExecuteScalarInt(
    'SELECT COUNT(*) FROM fixtures WHERE season_year = ' + IntToStr(ASeasonYear) + ';', 0
  ) > 0 then
    Exit;

  // Collect all leagues
  SetLength(LeagueIds, 0);
  QLeagues := AConn.CreateQuery('SELECT id FROM leagues ORDER BY tier ASC;');
  try
    QLeagues.Open;
    while not QLeagues.EOF do
    begin
      I := Length(LeagueIds);
      SetLength(LeagueIds, I + 1);
      LeagueIds[I] := QLeagues.Fields[0].AsInteger;
      QLeagues.Next;
    end;
    QLeagues.Close;
  finally
    QLeagues.Free;
  end;

  // Anchor matchday 1 on the first Saturday of match_season_start_month (August)
  StartDate := EncodeDate(ASeasonYear, ConfigManager.LeagueRules.MatchStartMonth, 1);
  while DayOfTheWeek(StartDate) <> DaySaturday do
    StartDate := IncDay(StartDate, 1);

  QIns := AConn.CreateQuery(
    'INSERT INTO fixtures (season_year, league_id, matchday, match_date, ' +
    'home_club_id, away_club_id, home_goals, away_goals, is_played, attendance) ' +
    'VALUES (:sy, :lid, :md, :dt, :hid, :aid, 0, 0, 0, 0);'
  );
  try
    QIns.Prepare;

    for LIdx := 0 to High(LeagueIds) do
    begin
      SetLength(ClubIds, 0);
      QClubs := AConn.CreateQuery(
        'SELECT id FROM clubs WHERE league_id = :lid ORDER BY id ASC;'
      );
      try
        QClubs.ParamByName('lid').AsInteger := LeagueIds[LIdx];
        QClubs.Open;
        while not QClubs.EOF do
        begin
          I := Length(ClubIds);
          SetLength(ClubIds, I + 1);
          ClubIds[I] := QClubs.Fields[0].AsInteger;
          QClubs.Next;
        end;
        QClubs.Close;
      finally
        QClubs.Free;
      end;

      N := Length(ClubIds);
      if (N < 2) or ((N mod 2) <> 0) then
        Continue;

      Half := N div 2;

      // Double Round-Robin using Circle Method: (N - 1) rounds first half + (N - 1) return half
      for RoundIdx := 0 to N - 2 do
      begin
        MatchDate := IncDay(StartDate, RoundIdx * 7);
        SwapHomeAway := (RoundIdx mod 2) = 1;

        // First Half Matchday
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

          // Leg 1
          ActualMatchday := RoundIdx + 1;
          QIns.ParamByName('sy').AsInteger := ASeasonYear;
          QIns.ParamByName('lid').AsInteger := LeagueIds[LIdx];
          QIns.ParamByName('md').AsInteger := ActualMatchday;
          QIns.ParamByName('dt').AsString := FormatDateTime('yyyy-mm-dd', MatchDate);
          QIns.ParamByName('hid').AsInteger := HomeId;
          QIns.ParamByName('aid').AsInteger := AwayId;
          QIns.ExecSQL;

          // Leg 2 (Return fixture, swapped Home/Away)
          ActualMatchday := (N - 1) + RoundIdx + 1;
          QIns.ParamByName('sy').AsInteger := ASeasonYear;
          QIns.ParamByName('lid').AsInteger := LeagueIds[LIdx];
          QIns.ParamByName('md').AsInteger := ActualMatchday;
          QIns.ParamByName('dt').AsString := FormatDateTime('yyyy-mm-dd', IncDay(StartDate, (ActualMatchday - 1) * 7));
          QIns.ParamByName('hid').AsInteger := AwayId;
          QIns.ParamByName('aid').AsInteger := HomeId;
          QIns.ExecSQL;
        end;

        // Rotate ClubIds[1..N-1] clockwise while keeping ClubIds[0] fixed
        TempId := ClubIds[N - 1];
        for I := N - 1 downto 2 do
          ClubIds[I] := ClubIds[I - 1];
        ClubIds[1] := TempId;
      end;
    end;
  finally
    QIns.Free;
  end;
end;

class function TDBInitializer.CreateNewCareer(
  const ASaveName, AManagerName: string;
  AUserClubId: Integer;
  out AOutSavePath: string;
  out AErrorMsg: string
): Boolean;
var
  MasterPath, SavesDir, BaseFile, TargetPath: string;
  Suffix, SeasonYear: Integer;
  Q: TSQLQuery;
  ClubName, CurrentDateISO: string;
begin
  Result := False;
  AOutSavePath := '';
  AErrorMsg := '';

  EnsureDirectories;
  MasterPath := ConfigManager.ResolvePath(ConfigManager.Settings.MasterDB);
  if not FileExists(MasterPath) then
  begin
    AErrorMsg := 'Master database not found at: ' + MasterPath;
    Exit;
  end;

  // Resolve unique save filename
  SavesDir := IncludeTrailingPathDelimiter(ConfigManager.ResolvePath(ConfigManager.Settings.SavesFolder));
  BaseFile := SanitizeFileName(ASaveName);
  TargetPath := SavesDir + BaseFile + '.db';
  Suffix := 1;
  while FileExists(TargetPath) do
  begin
    TargetPath := SavesDir + BaseFile + '_' + IntToStr(Suffix) + '.db';
    Inc(Suffix);
  end;

  if not CopyFileFast(MasterPath, TargetPath) then
  begin
    AErrorMsg := 'Failed to clone master database to: ' + TargetPath;
    Exit;
  end;

  if not DBConn.Open(TargetPath) then
  begin
    AErrorMsg := 'Failed to open new career database: ' + DBConn.LastError;
    Exit;
  end;

  DBConn.BeginTransaction;
  try
    if not ValidateDatabaseSchema(DBConn) then
    begin
      DBConn.Rollback;
      AErrorMsg := 'Cloned database failed schema validation.';
      Exit;
    end;

    SeasonYear := Integer(DBConn.ExecuteScalarInt('SELECT season_year FROM game_state WHERE id = 1;', 2026));
    CurrentDateISO := DBConn.ExecuteScalarStr('SELECT current_date FROM game_state WHERE id = 1;', '2026-07-01');

    // Update active career metadata
    Q := DBConn.CreateQuery(
      'UPDATE game_state SET save_name = :sn, manager_name = :mn, ' +
      'user_club_id = :cid, board_confidence = 75, board_status = ''SECURE'', ' +
      'ultimatum_matches = 0, ultimatum_points = 0 WHERE id = 1;'
    );
    try
      Q.ParamByName('sn').AsString := ASaveName;
      Q.ParamByName('mn').AsString := AManagerName;
      Q.ParamByName('cid').AsInteger := AUserClubId;
      Q.ExecSQL;
    finally
      Q.Free;
    end;

    // Mark selected user club and reset Fog-of-War visibility to user's own squad
    DBConn.ExecSQL('UPDATE clubs SET is_user_club = 0;');
    DBConn.ExecSQL('UPDATE clubs SET is_user_club = 1 WHERE id = ' + IntToStr(AUserClubId) + ';');
    DBConn.ExecSQL('UPDATE players SET scouted_level = 0;');
    DBConn.ExecSQL('UPDATE players SET scouted_level = 1 WHERE club_id = ' + IntToStr(AUserClubId) + ';');

    // Ensure welcome inbox message exists for the selected user club
    if DBConn.ExecuteScalarInt(
      'SELECT COUNT(*) FROM inbox_messages WHERE club_id = ' + IntToStr(AUserClubId) + ';', 0
    ) = 0 then
    begin
      ClubName := DBConn.ExecuteScalarStr(
        'SELECT name FROM clubs WHERE id = ' + IntToStr(AUserClubId) + ';', 'Your Club'
      );
      Q := DBConn.CreateQuery(
        'INSERT INTO inbox_messages (club_id, msg_date, category, sender, subject, body, is_read, requires_action, action_type, action_ref_id) ' +
        'VALUES (:cid, :dt, ''BOARD'', ''Board of Directors'', :subj, :body, 0, 0, ''NONE'', 0);'
      );
      try
        Q.ParamByName('cid').AsInteger := AUserClubId;
        Q.ParamByName('dt').AsString := CurrentDateISO;
        Q.ParamByName('subj').AsString := 'Welcome to ' + ClubName;
        Q.ParamByName('body').AsString :=
          'Welcome aboard, ' + AManagerName + '. Review your squad, tactics, and financial budgets before the new season kicks off.';
        Q.ExecSQL;
      finally
        Q.Free;
      end;
    end;

    // Seed full season fixtures if not already present in master_database.db
    GenerateInitialFixtures(DBConn, SeasonYear);

    DBConn.Commit;
    AOutSavePath := TargetPath;
    Result := True;
  except
    on E: Exception do
    begin
      DBConn.Rollback;
      DBConn.Close;
      DeleteFile(TargetPath);
      AErrorMsg := 'Career initialization error: ' + E.Message;
    end;
  end;
end;

class function TDBInitializer.ListSaveSlots: TSaveSlotArray;
var
  SavesDir: string;
  SR: TSearchRec;
  TempConn: TDBConnection;
  Q: TSQLQuery;
  Idx, I, J: Integer;
  Slot, Key: TSaveSlotInfo;
begin
  SetLength(Result, 0);
  EnsureDirectories;

  SavesDir := IncludeTrailingPathDelimiter(ConfigManager.ResolvePath(ConfigManager.Settings.SavesFolder));
  if FindFirst(SavesDir + '*.db', faAnyFile and not faDirectory, SR) <> 0 then
    Exit;

  TempConn := TDBConnection.Create;
  try
    repeat
      FillChar(Slot, SizeOf(Slot), 0);
      Slot.FileName := SR.Name;
      Slot.FullPath := SavesDir + SR.Name;
      Slot.LastModified := FileDateToDateTime(SR.Time);

      if TempConn.Open(Slot.FullPath) then
      begin
        try
          if TempConn.TableExists('game_state') and TempConn.TableExists('clubs') then
          begin
            Q := TempConn.CreateQuery(
              'SELECT g.save_name, g.manager_name, g.current_date, g.season_year, ' +
              'COALESCE(c.name, ''Unemployed'') AS club_name ' +
              'FROM game_state g LEFT JOIN clubs c ON c.id = g.user_club_id ' +
              'WHERE g.id = 1 LIMIT 1;'
            );
            try
              Q.Open;
              if not Q.EOF then
              begin
                Slot.SaveName := Q.FieldByName('save_name').AsString;
                Slot.ManagerName := Q.FieldByName('manager_name').AsString;
                Slot.CurrentDate := Q.FieldByName('current_date').AsString;
                Slot.SeasonYear := Q.FieldByName('season_year').AsInteger;
                Slot.ClubName := Q.FieldByName('club_name').AsString;

                Idx := Length(Result);
                SetLength(Result, Idx + 1);
                Result[Idx] := Slot;
              end;
              Q.Close;
            finally
              Q.Free;
            end;
          end;
        finally
          TempConn.Close;
        end;
      end;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
    TempConn.Free;
  end;

  // Sort save slots by LastModified DESC (most recent save first)
  for I := 1 to High(Result) do
  begin
    Key := Result[I];
    J := I - 1;
    while (J >= 0) and (Key.LastModified > Result[J].LastModified) do
    begin
      Result[J + 1] := Result[J];
      Dec(J);
    end;
    Result[J + 1] := Key;
  end;
end;

class function TDBInitializer.DeleteSaveFile(const AFullPath: string): Boolean;
begin
  Result := False;
  if not FileExists(AFullPath) then
    Exit;

  // Close active connection if deleting the currently open save
  if SameText(DBConn.DatabasePath, AFullPath) then
    DBConn.Close;

  Result := DeleteFile(AFullPath);
end;

end.

