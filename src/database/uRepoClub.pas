unit uRepoClub;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLDB,
  uAppConstants, uGameTypes,
  uModelClub, uModelStaff, uModelTactics,
  uDBConnection;

type
  { High-efficiency SQLite3 repository for `clubs`, `club_tactics`,
    `tactic_slots`, and `staff` tables. }
  TRepoClub = class
  private
    class function ResolveConn(AConn: TDBConnection): TDBConnection; inline;
    class function FindClubLinear(AClubs: TClubList; AClubId: Integer): TClub;
    class procedure LoadTacticsBulk(AConn: TDBConnection; AClubs: TClubList;
      const AClubMap: array of TClub);
  public
    // Read Operations
    class procedure LoadAllClubs(AClubs: TClubList; AConn: TDBConnection = nil);
    class function LoadClubById(AClubId: Integer; AClub: TClub;
      AConn: TDBConnection = nil): Boolean;
    class function LoadTacticsForClub(AClubId: Integer; ATactics: TClubTactics;
      AConn: TDBConnection = nil): Boolean;

    class procedure LoadAllStaff(AStaffList: TStaffList; AConn: TDBConnection = nil);
    class procedure LoadStaffByClub(AClubId: Integer; AStaffList: TStaffList;
      AConn: TDBConnection = nil);

    // Write Operations
    class procedure SaveClub(AClub: TClub; AConn: TDBConnection = nil);
    class procedure SaveClubFinances(AClub: TClub; AConn: TDBConnection = nil);
    class procedure SaveClubFacilities(AClub: TClub; AConn: TDBConnection = nil);
    class procedure SaveAllClubs(AClubs: TClubList; AConn: TDBConnection = nil);

    class procedure SaveTactics(ATactics: TClubTactics; AConn: TDBConnection = nil);
    class procedure SaveAllTactics(AClubs: TClubList; AConn: TDBConnection = nil);

    class procedure SaveStaff(AStaff: TStaff; AConn: TDBConnection = nil);
    class procedure SaveAllStaff(AStaffList: TStaffList; AConn: TDBConnection = nil);
    class procedure DeleteStaff(AStaffId: Integer; AConn: TDBConnection = nil);
  end;

implementation

const
  MAX_DIRECT_CLUB_ID = 65535;

  SQL_SELECT_CLUBS_COLS =
    'id, league_id, name, short_name, primary_color, secondary_color, ' +
    'reputation, stadium_name, stadium_capacity, cash_balance, transfer_budget, ' +
    'wage_budget_weekly, training_facility_lvl, academy_facility_lvl, ' +
    'medical_facility_lvl, ai_archetype, board_target_rank, is_user_club';

  SQL_UPDATE_CLUB =
    'UPDATE clubs SET ' +
    'league_id = :lid, reputation = :rep, stadium_name = :sname, ' +
    'stadium_capacity = :scap, cash_balance = :cash, transfer_budget = :tbud, ' +
    'wage_budget_weekly = :wbud, training_facility_lvl = :tr, ' +
    'academy_facility_lvl = :ac, medical_facility_lvl = :med, ' +
    'ai_archetype = :arch, board_target_rank = :btr, is_user_club = :uclub ' +
    'WHERE id = :id;';

  SQL_UPSERT_TACTICS =
    'INSERT OR REPLACE INTO club_tactics (' +
    'club_id, formation_id, familiarity, mentality, tempo, pressing, ' +
    'passing_style, width, offside_trap, counter_press, defense_line, ' +
    'training_focus, training_intensity) ' +
    'VALUES (:cid, :fid, :fam, :ment, :tmp, :prs, :pass, :wid, :off, :cp, :dl, :tf, :ti);';

  SQL_UPSERT_TACTIC_SLOT =
    'INSERT OR REPLACE INTO tactic_slots (club_id, slot_index, player_id, role_name) ' +
    'VALUES (:cid, :sidx, :pid, :role);';

  SQL_INSERT_STAFF =
    'INSERT INTO staff (club_id, first_name, last_name, role, rating, wage_weekly, contract_end_year) ' +
    'VALUES (:cid, :fn, :ln, :role, :rat, :wage, :cey);';

  SQL_UPDATE_STAFF =
    'UPDATE staff SET club_id = :cid, first_name = :fn, last_name = :ln, ' +
    'role = :role, rating = :rat, wage_weekly = :wage, contract_end_year = :cey ' +
    'WHERE id = :id;';

{ TRepoClub }

class function TRepoClub.ResolveConn(AConn: TDBConnection): TDBConnection;
begin
  if AConn <> nil then
    Result := AConn
  else
    Result := DBConn;
end;

class function TRepoClub.FindClubLinear(AClubs: TClubList; AClubId: Integer): TClub;
var
  I: Integer;
begin
  for I := 0 to AClubs.Count - 1 do
    if AClubs[I].Id = AClubId then
      Exit(AClubs[I]);
  Result := nil;
end;

class procedure TRepoClub.LoadTacticsBulk(AConn: TDBConnection; AClubs: TClubList;
  const AClubMap: array of TClub);
var
  Q: TSQLQuery;
  FClubId, FFmt, FFam, FMent, FTempo, FPress, FPass, FWidth: TField;
  FOff, FCounter, FDefLine, FFocus, FIntensity: TField;
  FSlotIdx, FPlayerId, FRole: TField;
  CId, SIdx: Integer;
  C: TClub;
  T: TClubTactics;
begin
  // 1. Load all club_tactics in a single sequential scan
  Q := AConn.CreateQuery(
    'SELECT club_id, formation_id, familiarity, mentality, tempo, pressing, ' +
    'passing_style, width, offside_trap, counter_press, defense_line, ' +
    'training_focus, training_intensity FROM club_tactics;'
  );
  try
    Q.UniDirectional := True;
    Q.Open;
    if not Q.EOF then
    begin
      FClubId    := Q.FieldByName('club_id');
      FFmt       := Q.FieldByName('formation_id');
      FFam       := Q.FieldByName('familiarity');
      FMent      := Q.FieldByName('mentality');
      FTempo     := Q.FieldByName('tempo');
      FPress     := Q.FieldByName('pressing');
      FPass      := Q.FieldByName('passing_style');
      FWidth     := Q.FieldByName('width');
      FOff       := Q.FieldByName('offside_trap');
      FCounter   := Q.FieldByName('counter_press');
      FDefLine   := Q.FieldByName('defense_line');
      FFocus     := Q.FieldByName('training_focus');
      FIntensity := Q.FieldByName('training_intensity');

      while not Q.EOF do
      begin
        CId := FClubId.AsInteger;
        if (CId > 0) and (CId <= High(AClubMap)) then
          C := AClubMap[CId]
        else
          C := FindClubLinear(AClubs, CId);

        if (C <> nil) and (C.Tactics <> nil) then
        begin
          T := C.Tactics;
          T.ClubId            := CId;
          T.FormationId       := FFmt.AsString;
          T.Familiarity       := Byte(FFam.AsInteger);
          T.Mentality         := StrToMentality(FMent.AsString);
          T.Tempo             := StrToTempo(FTempo.AsString);
          T.Pressing          := StrToPressing(FPress.AsString);
          T.PassingStyle      := StrToPassing(FPass.AsString);
          T.Width             := StrToWidth(FWidth.AsString);
          T.OffsideTrap       := FOff.AsInteger <> 0;
          T.CounterPress      := FCounter.AsInteger <> 0;
          T.DefenseLine       := StrToDefenseLine(FDefLine.AsString);
          T.TrainingFocus     := StrToTrainingFocus(FFocus.AsString);
          T.TrainingIntensity := StrToTrainingIntensity(FIntensity.AsString);
        end;
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;

  // 2. Load all tactic_slots in a single sequential scan
  Q := AConn.CreateQuery(
    'SELECT club_id, slot_index, player_id, role_name FROM tactic_slots;'
  );
  try
    Q.UniDirectional := True;
    Q.Open;
    if not Q.EOF then
    begin
      FClubId   := Q.FieldByName('club_id');
      FSlotIdx  := Q.FieldByName('slot_index');
      FPlayerId := Q.FieldByName('player_id');
      FRole     := Q.FieldByName('role_name');

      while not Q.EOF do
      begin
        CId := FClubId.AsInteger;
        SIdx := FSlotIdx.AsInteger;
        if (SIdx >= 1) and (SIdx <= TOTAL_MATCHDAY_SLOTS) then
        begin
          if (CId > 0) and (CId <= High(AClubMap)) then
            C := AClubMap[CId]
          else
            C := FindClubLinear(AClubs, CId);

          if (C <> nil) and (C.Tactics <> nil) then
          begin
            C.Tactics.Slots[SIdx].SlotIndex := Byte(SIdx);
            if FPlayerId.IsNull then
              C.Tactics.Slots[SIdx].PlayerId := 0
            else
              C.Tactics.Slots[SIdx].PlayerId := FPlayerId.AsInteger;
            C.Tactics.Slots[SIdx].RoleName := FRole.AsString;
          end;
        end;
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class procedure TRepoClub.LoadAllClubs(AClubs: TClubList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  FId, FLid, FName, FShort, FCol1, FCol2, FRep, FSName, FSCap: TField;
  FCash, FTBud, FWBud, FTr, FAc, FMed, FArch, FBTR, FUser: TField;
  C: TClub;
  ClubMap: array of TClub;
  MaxId, I: Integer;
begin
  if AClubs = nil then
    Exit;
  AClubs.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  MaxId := 0;
  Q := Conn.CreateQuery('SELECT ' + SQL_SELECT_CLUBS_COLS + ' FROM clubs ORDER BY id ASC;');
  try
    Q.UniDirectional := True;
    Q.Open;
    if not Q.EOF then
    begin
      FId    := Q.FieldByName('id');
      FLid   := Q.FieldByName('league_id');
      FName  := Q.FieldByName('name');
      FShort := Q.FieldByName('short_name');
      FCol1  := Q.FieldByName('primary_color');
      FCol2  := Q.FieldByName('secondary_color');
      FRep   := Q.FieldByName('reputation');
      FSName := Q.FieldByName('stadium_name');
      FSCap  := Q.FieldByName('stadium_capacity');
      FCash  := Q.FieldByName('cash_balance');
      FTBud  := Q.FieldByName('transfer_budget');
      FWBud  := Q.FieldByName('wage_budget_weekly');
      FTr    := Q.FieldByName('training_facility_lvl');
      FAc    := Q.FieldByName('academy_facility_lvl');
      FMed   := Q.FieldByName('medical_facility_lvl');
      FArch  := Q.FieldByName('ai_archetype');
      FBTR   := Q.FieldByName('board_target_rank');
      FUser  := Q.FieldByName('is_user_club');

      while not Q.EOF do
      begin
        C := TClub.Create;
        C.Id                  := FId.AsInteger;
        C.LeagueId            := FLid.AsInteger;
        C.Name                := FName.AsString;
        C.ShortName           := FShort.AsString;
        C.PrimaryColorHex     := FCol1.AsString;
        C.SecondaryColorHex   := FCol2.AsString;
        C.Reputation          := Byte(FRep.AsInteger);
        C.StadiumName         := FSName.AsString;
        C.StadiumCapacity     := FSCap.AsInteger;
        C.CashBalance         := FCash.AsLargeInt;
        C.TransferBudget      := FTBud.AsLargeInt;
        C.WageBudgetWeekly    := FWBud.AsInteger;
        C.TrainingFacilityLvl := Byte(FTr.AsInteger);
        C.AcademyFacilityLvl  := Byte(FAc.AsInteger);
        C.MedicalFacilityLvl  := Byte(FMed.AsInteger);
        C.AIArchetype         := StrToAIArchetype(FArch.AsString);
        C.BoardTargetRank     := Byte(FBTR.AsInteger);
        C.IsUserClub          := FUser.AsInteger <> 0;
        C.Tactics.ClubId      := C.Id;
        C.Tactics.ClearSlots;

        if (C.Id > MaxId) and (C.Id <= MAX_DIRECT_CLUB_ID) then
          MaxId := C.Id;

        AClubs.Add(C);
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;

  if AClubs.Count = 0 then
    Exit;

  // Build temporary O(1) lookup table for bulk tactics & slots binding
  SetLength(ClubMap, MaxId + 1);
  for I := 0 to MaxId do
    ClubMap[I] := nil;
  for I := 0 to AClubs.Count - 1 do
    if (AClubs[I].Id > 0) and (AClubs[I].Id <= MaxId) then
      ClubMap[AClubs[I].Id] := AClubs[I];

  LoadTacticsBulk(Conn, AClubs, ClubMap);
  SetLength(ClubMap, 0);
end;

class function TRepoClub.LoadClubById(AClubId: Integer; AClub: TClub;
  AConn: TDBConnection): Boolean;
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  Result := False;
  if (AClub = nil) or (AClubId <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT ' + SQL_SELECT_CLUBS_COLS + ' FROM clubs WHERE id = :id LIMIT 1;'
  );
  try
    Q.ParamByName('id').AsInteger := AClubId;
    Q.Open;
    if not Q.EOF then
    begin
      AClub.Id                  := Q.FieldByName('id').AsInteger;
      AClub.LeagueId            := Q.FieldByName('league_id').AsInteger;
      AClub.Name                := Q.FieldByName('name').AsString;
      AClub.ShortName           := Q.FieldByName('short_name').AsString;
      AClub.PrimaryColorHex     := Q.FieldByName('primary_color').AsString;
      AClub.SecondaryColorHex   := Q.FieldByName('secondary_color').AsString;
      AClub.Reputation          := Byte(Q.FieldByName('reputation').AsInteger);
      AClub.StadiumName         := Q.FieldByName('stadium_name').AsString;
      AClub.StadiumCapacity     := Q.FieldByName('stadium_capacity').AsInteger;
      AClub.CashBalance         := Q.FieldByName('cash_balance').AsLargeInt;
      AClub.TransferBudget      := Q.FieldByName('transfer_budget').AsLargeInt;
      AClub.WageBudgetWeekly    := Q.FieldByName('wage_budget_weekly').AsInteger;
      AClub.TrainingFacilityLvl := Byte(Q.FieldByName('training_facility_lvl').AsInteger);
      AClub.AcademyFacilityLvl  := Byte(Q.FieldByName('academy_facility_lvl').AsInteger);
      AClub.MedicalFacilityLvl  := Byte(Q.FieldByName('medical_facility_lvl').AsInteger);
      AClub.AIArchetype         := StrToAIArchetype(Q.FieldByName('ai_archetype').AsString);
      AClub.BoardTargetRank     := Byte(Q.FieldByName('board_target_rank').AsInteger);
      AClub.IsUserClub          := Q.FieldByName('is_user_club').AsInteger <> 0;
      Result := True;
    end;
    Q.Close;
  finally
    Q.Free;
  end;

  if Result and (AClub.Tactics <> nil) then
    LoadTacticsForClub(AClubId, AClub.Tactics, Conn);
end;

class function TRepoClub.LoadTacticsForClub(AClubId: Integer; ATactics: TClubTactics;
  AConn: TDBConnection): Boolean;
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  FSlotIdx, FPlayerId, FRole: TField;
  SIdx: Integer;
begin
  Result := False;
  if (ATactics = nil) or (AClubId <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  ATactics.ClubId := AClubId;
  ATactics.ClearSlots;

  Q := Conn.CreateQuery(
    'SELECT formation_id, familiarity, mentality, tempo, pressing, passing_style, ' +
    'width, offside_trap, counter_press, defense_line, training_focus, training_intensity ' +
    'FROM club_tactics WHERE club_id = :cid LIMIT 1;'
  );
  try
    Q.ParamByName('cid').AsInteger := AClubId;
    Q.Open;
    if not Q.EOF then
    begin
      ATactics.FormationId       := Q.FieldByName('formation_id').AsString;
      ATactics.Familiarity       := Byte(Q.FieldByName('familiarity').AsInteger);
      ATactics.Mentality         := StrToMentality(Q.FieldByName('mentality').AsString);
      ATactics.Tempo             := StrToTempo(Q.FieldByName('tempo').AsString);
      ATactics.Pressing          := StrToPressing(Q.FieldByName('pressing').AsString);
      ATactics.PassingStyle      := StrToPassing(Q.FieldByName('passing_style').AsString);
      ATactics.Width             := StrToWidth(Q.FieldByName('width').AsString);
      ATactics.OffsideTrap       := Q.FieldByName('offside_trap').AsInteger <> 0;
      ATactics.CounterPress      := Q.FieldByName('counter_press').AsInteger <> 0;
      ATactics.DefenseLine       := StrToDefenseLine(Q.FieldByName('defense_line').AsString);
      ATactics.TrainingFocus     := StrToTrainingFocus(Q.FieldByName('training_focus').AsString);
      ATactics.TrainingIntensity := StrToTrainingIntensity(Q.FieldByName('training_intensity').AsString);
      Result := True;
    end;
    Q.Close;
  finally
    Q.Free;
  end;

  Q := Conn.CreateQuery(
    'SELECT slot_index, player_id, role_name FROM tactic_slots ' +
    'WHERE club_id = :cid ORDER BY slot_index ASC;'
  );
  try
    Q.UniDirectional := True;
    Q.ParamByName('cid').AsInteger := AClubId;
    Q.Open;
    if not Q.EOF then
    begin
      FSlotIdx  := Q.FieldByName('slot_index');
      FPlayerId := Q.FieldByName('player_id');
      FRole     := Q.FieldByName('role_name');

      while not Q.EOF do
      begin
        SIdx := FSlotIdx.AsInteger;
        if (SIdx >= 1) and (SIdx <= TOTAL_MATCHDAY_SLOTS) then
        begin
          ATactics.Slots[SIdx].SlotIndex := Byte(SIdx);
          if FPlayerId.IsNull then
            ATactics.Slots[SIdx].PlayerId := 0
          else
            ATactics.Slots[SIdx].PlayerId := FPlayerId.AsInteger;
          ATactics.Slots[SIdx].RoleName := FRole.AsString;
        end;
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class procedure TRepoClub.LoadAllStaff(AStaffList: TStaffList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  FId, FCid, FFirst, FLast, FRole, FRat, FWage, FCEY: TField;
  S: TStaff;
begin
  if AStaffList = nil then
    Exit;
  AStaffList.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT id, club_id, first_name, last_name, role, rating, wage_weekly, contract_end_year ' +
    'FROM staff ORDER BY club_id ASC, id ASC;'
  );
  try
    Q.UniDirectional := True;
    Q.Open;
    if not Q.EOF then
    begin
      FId    := Q.FieldByName('id');
      FCid   := Q.FieldByName('club_id');
      FFirst := Q.FieldByName('first_name');
      FLast  := Q.FieldByName('last_name');
      FRole  := Q.FieldByName('role');
      FRat   := Q.FieldByName('rating');
      FWage  := Q.FieldByName('wage_weekly');
      FCEY   := Q.FieldByName('contract_end_year');

      while not Q.EOF do
      begin
        S := TStaff.Create;
        S.Id              := FId.AsInteger;
        S.ClubId          := FCid.AsInteger;
        S.FirstName       := FFirst.AsString;
        S.LastName        := FLast.AsString;
        S.Role            := StrToStaffRole(FRole.AsString);
        S.Rating          := Byte(FRat.AsInteger);
        S.WageWeekly      := FWage.AsInteger;
        S.ContractEndYear := SmallInt(FCEY.AsInteger);
        AStaffList.Add(S);
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class procedure TRepoClub.LoadStaffByClub(AClubId: Integer; AStaffList: TStaffList;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  FId, FFirst, FLast, FRole, FRat, FWage, FCEY: TField;
  S: TStaff;
begin
  if AStaffList = nil then
    Exit;
  AStaffList.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) or (AClubId <= 0) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT id, first_name, last_name, role, rating, wage_weekly, contract_end_year ' +
    'FROM staff WHERE club_id = :cid ORDER BY id ASC;'
  );
  try
    Q.UniDirectional := True;
    Q.ParamByName('cid').AsInteger := AClubId;
    Q.Open;
    if not Q.EOF then
    begin
      FId    := Q.FieldByName('id');
      FFirst := Q.FieldByName('first_name');
      FLast  := Q.FieldByName('last_name');
      FRole  := Q.FieldByName('role');
      FRat   := Q.FieldByName('rating');
      FWage  := Q.FieldByName('wage_weekly');
      FCEY   := Q.FieldByName('contract_end_year');

      while not Q.EOF do
      begin
        S := TStaff.Create;
        S.Id              := FId.AsInteger;
        S.ClubId          := AClubId;
        S.FirstName       := FFirst.AsString;
        S.LastName        := FLast.AsString;
        S.Role            := StrToStaffRole(FRole.AsString);
        S.Rating          := Byte(FRat.AsInteger);
        S.WageWeekly      := FWage.AsInteger;
        S.ContractEndYear := SmallInt(FCEY.AsInteger);
        AStaffList.Add(S);
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class procedure TRepoClub.SaveClub(AClub: TClub; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if (AClub = nil) or (AClub.Id <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(SQL_UPDATE_CLUB);
    try
      Q.ParamByName('lid').AsInteger   := AClub.LeagueId;
      Q.ParamByName('rep').AsInteger   := AClub.Reputation;
      Q.ParamByName('sname').AsString  := AClub.StadiumName;
      Q.ParamByName('scap').AsInteger  := AClub.StadiumCapacity;
      Q.ParamByName('cash').AsLargeInt := AClub.CashBalance;
      Q.ParamByName('tbud').AsLargeInt := AClub.TransferBudget;
      Q.ParamByName('wbud').AsInteger  := AClub.WageBudgetWeekly;
      Q.ParamByName('tr').AsInteger    := AClub.TrainingFacilityLvl;
      Q.ParamByName('ac').AsInteger    := AClub.AcademyFacilityLvl;
      Q.ParamByName('med').AsInteger   := AClub.MedicalFacilityLvl;
      Q.ParamByName('arch').AsString   := AIArchetypeToStr(AClub.AIArchetype);
      Q.ParamByName('btr').AsInteger   := AClub.BoardTargetRank;
      Q.ParamByName('uclub').AsInteger := Ord(AClub.IsUserClub);
      Q.ParamByName('id').AsInteger    := AClub.Id;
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

class procedure TRepoClub.SaveClubFinances(AClub: TClub; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if (AClub = nil) or (AClub.Id <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(
      'UPDATE clubs SET cash_balance = :cash, transfer_budget = :tbud, ' +
      'wage_budget_weekly = :wbud WHERE id = :id;'
    );
    try
      Q.ParamByName('cash').AsLargeInt := AClub.CashBalance;
      Q.ParamByName('tbud').AsLargeInt := AClub.TransferBudget;
      Q.ParamByName('wbud').AsInteger  := AClub.WageBudgetWeekly;
      Q.ParamByName('id').AsInteger    := AClub.Id;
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

class procedure TRepoClub.SaveClubFacilities(AClub: TClub; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if (AClub = nil) or (AClub.Id <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(
      'UPDATE clubs SET cash_balance = :cash, training_facility_lvl = :tr, ' +
      'academy_facility_lvl = :ac, medical_facility_lvl = :med WHERE id = :id;'
    );
    try
      Q.ParamByName('cash').AsLargeInt := AClub.CashBalance;
      Q.ParamByName('tr').AsInteger    := AClub.TrainingFacilityLvl;
      Q.ParamByName('ac').AsInteger    := AClub.AcademyFacilityLvl;
      Q.ParamByName('med').AsInteger   := AClub.MedicalFacilityLvl;
      Q.ParamByName('id').AsInteger    := AClub.Id;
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

class procedure TRepoClub.SaveAllClubs(AClubs: TClubList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  PLid, PRep, PSName, PSCap, PCash, PTBud, PWBud: TParam;
  PTr, PAc, PMed, PArch, PBTR, PUser, PId: TParam;
  I: Integer;
  C: TClub;
begin
  if (AClubs = nil) or (AClubs.Count = 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(SQL_UPDATE_CLUB);
    try
      Q.Prepare;
      PLid   := Q.ParamByName('lid');
      PRep   := Q.ParamByName('rep');
      PSName := Q.ParamByName('sname');
      PSCap  := Q.ParamByName('scap');
      PCash  := Q.ParamByName('cash');
      PTBud  := Q.ParamByName('tbud');
      PWBud  := Q.ParamByName('wbud');
      PTr    := Q.ParamByName('tr');
      PAc    := Q.ParamByName('ac');
      PMed   := Q.ParamByName('med');
      PArch  := Q.ParamByName('arch');
      PBTR   := Q.ParamByName('btr');
      PUser  := Q.ParamByName('uclub');
      PId    := Q.ParamByName('id');

      for I := 0 to AClubs.Count - 1 do
      begin
        C := AClubs[I];
        if (C = nil) or (C.Id <= 0) then
          Continue;

        PLid.AsInteger   := C.LeagueId;
        PRep.AsInteger   := C.Reputation;
        PSName.AsString  := C.StadiumName;
        PSCap.AsInteger  := C.StadiumCapacity;
        PCash.AsLargeInt := C.CashBalance;
        PTBud.AsLargeInt := C.TransferBudget;
        PWBud.AsInteger  := C.WageBudgetWeekly;
        PTr.AsInteger    := C.TrainingFacilityLvl;
        PAc.AsInteger    := C.AcademyFacilityLvl;
        PMed.AsInteger   := C.MedicalFacilityLvl;
        PArch.AsString   := AIArchetypeToStr(C.AIArchetype);
        PBTR.AsInteger   := C.BoardTargetRank;
        PUser.AsInteger  := Ord(C.IsUserClub);
        PId.AsInteger    := C.Id;
        Q.ExecSQL;
      end;
    finally
      Q.Free;
    end;
    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoClub.SaveTactics(ATactics: TClubTactics; AConn: TDBConnection);
var
  Conn: TDBConnection;
  QTac, QSlot: TSQLQuery;
  PCid, PSIdx, PPid, PRole: TParam;
  I: Integer;
begin
  if (ATactics = nil) or (ATactics.ClubId <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    QTac := Conn.CreateQuery(SQL_UPSERT_TACTICS);
    try
      QTac.ParamByName('cid').AsInteger  := ATactics.ClubId;
      QTac.ParamByName('fid').AsString   := ATactics.FormationId;
      QTac.ParamByName('fam').AsInteger  := ATactics.Familiarity;
      QTac.ParamByName('ment').AsString  := MentalityToStr(ATactics.Mentality);
      QTac.ParamByName('tmp').AsString   := TempoToStr(ATactics.Tempo);
      QTac.ParamByName('prs').AsString   := PressingToStr(ATactics.Pressing);
      QTac.ParamByName('pass').AsString  := PassingToStr(ATactics.PassingStyle);
      QTac.ParamByName('wid').AsString   := WidthToStr(ATactics.Width);
      QTac.ParamByName('off').AsInteger  := Ord(ATactics.OffsideTrap);
      QTac.ParamByName('cp').AsInteger   := Ord(ATactics.CounterPress);
      QTac.ParamByName('dl').AsString    := DefenseLineToStr(ATactics.DefenseLine);
      QTac.ParamByName('tf').AsString    := TrainingFocusToStr(ATactics.TrainingFocus);
      QTac.ParamByName('ti').AsString    := TrainingIntensityToStr(ATactics.TrainingIntensity);
      QTac.ExecSQL;
    finally
      QTac.Free;
    end;

    QSlot := Conn.CreateQuery(SQL_UPSERT_TACTIC_SLOT);
    try
      QSlot.Prepare;
      PCid  := QSlot.ParamByName('cid');
      PSIdx := QSlot.ParamByName('sidx');
      PPid  := QSlot.ParamByName('pid');
      PRole := QSlot.ParamByName('role');

      PCid.AsInteger := ATactics.ClubId;
      for I := 1 to TOTAL_MATCHDAY_SLOTS do
      begin
        PSIdx.AsInteger := I;
        if ATactics.Slots[I].PlayerId > 0 then
          PPid.AsInteger := ATactics.Slots[I].PlayerId
        else
          PPid.Clear;
        PRole.AsString := ATactics.Slots[I].RoleName;
        QSlot.ExecSQL;
      end;
    finally
      QSlot.Free;
    end;

    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoClub.SaveAllTactics(AClubs: TClubList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  QTac, QSlot: TSQLQuery;
  TCid, TFid, TFam, TMent, TTmp, TPrs, TPass, TWid: TParam;
  TOff, TCp, TDl, TTf, TTi: TParam;
  SCid, SSIdx, SPid, SRole: TParam;
  I, S: Integer;
  T: TClubTactics;
begin
  if (AClubs = nil) or (AClubs.Count = 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    QTac := Conn.CreateQuery(SQL_UPSERT_TACTICS);
    QSlot := Conn.CreateQuery(SQL_UPSERT_TACTIC_SLOT);
    try
      QTac.Prepare;
      TCid  := QTac.ParamByName('cid');
      TFid  := QTac.ParamByName('fid');
      TFam  := QTac.ParamByName('fam');
      TMent := QTac.ParamByName('ment');
      TTmp  := QTac.ParamByName('tmp');
      TPrs  := QTac.ParamByName('prs');
      TPass := QTac.ParamByName('pass');
      TWid  := QTac.ParamByName('wid');
      TOff  := QTac.ParamByName('off');
      TCp   := QTac.ParamByName('cp');
      TDl   := QTac.ParamByName('dl');
      TTf   := QTac.ParamByName('tf');
      TTi   := QTac.ParamByName('ti');

      QSlot.Prepare;
      SCid  := QSlot.ParamByName('cid');
      SSIdx := QSlot.ParamByName('sidx');
      SPid  := QSlot.ParamByName('pid');
      SRole := QSlot.ParamByName('role');

      for I := 0 to AClubs.Count - 1 do
      begin
        if (AClubs[I] = nil) or (AClubs[I].Tactics = nil) then
          Continue;

        T := AClubs[I].Tactics;
        if T.ClubId <= 0 then
          T.ClubId := AClubs[I].Id;
        if T.ClubId <= 0 then
          Continue;

        TCid.AsInteger  := T.ClubId;
        TFid.AsString   := T.FormationId;
        TFam.AsInteger  := T.Familiarity;
        TMent.AsString  := MentalityToStr(T.Mentality);
        TTmp.AsString   := TempoToStr(T.Tempo);
        TPrs.AsString   := PressingToStr(T.Pressing);
        TPass.AsString  := PassingToStr(T.PassingStyle);
        TWid.AsString   := WidthToStr(T.Width);
        TOff.AsInteger  := Ord(T.OffsideTrap);
        TCp.AsInteger   := Ord(T.CounterPress);
        TDl.AsString    := DefenseLineToStr(T.DefenseLine);
        TTf.AsString    := TrainingFocusToStr(T.TrainingFocus);
        TTi.AsString    := TrainingIntensityToStr(T.TrainingIntensity);
        QTac.ExecSQL;

        SCid.AsInteger := T.ClubId;
        for S := 1 to TOTAL_MATCHDAY_SLOTS do
        begin
          SSIdx.AsInteger := S;
          if T.Slots[S].PlayerId > 0 then
            SPid.AsInteger := T.Slots[S].PlayerId
          else
            SPid.Clear;
          SRole.AsString := T.Slots[S].RoleName;
          QSlot.ExecSQL;
        end;
      end;
    finally
      QSlot.Free;
      QTac.Free;
    end;

    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoClub.SaveStaff(AStaff: TStaff; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AStaff = nil then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    if AStaff.Id <= 0 then
    begin
      Q := Conn.CreateQuery(SQL_INSERT_STAFF);
      try
        Q.ParamByName('cid').AsInteger  := AStaff.ClubId;
        Q.ParamByName('fn').AsString    := AStaff.FirstName;
        Q.ParamByName('ln').AsString    := AStaff.LastName;
        Q.ParamByName('role').AsString  := StaffRoleToStr(AStaff.Role);
        Q.ParamByName('rat').AsInteger  := AStaff.Rating;
        Q.ParamByName('wage').AsInteger := AStaff.WageWeekly;
        Q.ParamByName('cey').AsInteger  := AStaff.ContractEndYear;
        Q.ExecSQL;
      finally
        Q.Free;
      end;
      AStaff.Id := Integer(Conn.GetLastInsertRowId);
    end
    else
    begin
      Q := Conn.CreateQuery(SQL_UPDATE_STAFF);
      try
        Q.ParamByName('cid').AsInteger  := AStaff.ClubId;
        Q.ParamByName('fn').AsString    := AStaff.FirstName;
        Q.ParamByName('ln').AsString    := AStaff.LastName;
        Q.ParamByName('role').AsString  := StaffRoleToStr(AStaff.Role);
        Q.ParamByName('rat').AsInteger  := AStaff.Rating;
        Q.ParamByName('wage').AsInteger := AStaff.WageWeekly;
        Q.ParamByName('cey').AsInteger  := AStaff.ContractEndYear;
        Q.ParamByName('id').AsInteger   := AStaff.Id;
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

class procedure TRepoClub.SaveAllStaff(AStaffList: TStaffList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  QIns, QUpd: TSQLQuery;
  ICid, IFn, ILn, IRole, IRat, IWage, ICEY: TParam;
  UCid, UFn, ULn, URole, URat, UWage, UCEY, UId: TParam;
  I: Integer;
  S: TStaff;
begin
  if (AStaffList = nil) or (AStaffList.Count = 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  QIns := nil;
  QUpd := nil;
  ICid := nil; IFn := nil; ILn := nil; IRole := nil; IRat := nil; IWage := nil; ICEY := nil;
  UCid := nil; UFn := nil; ULn := nil; URole := nil; URat := nil; UWage := nil; UCEY := nil; UId := nil;

  Conn.BeginTransaction;
  try
    try
      for I := 0 to AStaffList.Count - 1 do
      begin
        S := AStaffList[I];
        if S = nil then
          Continue;

        if S.Id <= 0 then
        begin
          if QIns = nil then
          begin
            QIns := Conn.CreateQuery(SQL_INSERT_STAFF);
            QIns.Prepare;
            ICid  := QIns.ParamByName('cid');
            IFn   := QIns.ParamByName('fn');
            ILn   := QIns.ParamByName('ln');
            IRole := QIns.ParamByName('role');
            IRat  := QIns.ParamByName('rat');
            IWage := QIns.ParamByName('wage');
            ICEY  := QIns.ParamByName('cey');
          end;

          ICid.AsInteger  := S.ClubId;
          IFn.AsString    := S.FirstName;
          ILn.AsString    := S.LastName;
          IRole.AsString  := StaffRoleToStr(S.Role);
          IRat.AsInteger  := S.Rating;
          IWage.AsInteger := S.WageWeekly;
          ICEY.AsInteger  := S.ContractEndYear;
          QIns.ExecSQL;
          S.Id := Integer(Conn.GetLastInsertRowId);
        end
        else
        begin
          if QUpd = nil then
          begin
            QUpd := Conn.CreateQuery(SQL_UPDATE_STAFF);
            QUpd.Prepare;
            UCid  := QUpd.ParamByName('cid');
            UFn   := QUpd.ParamByName('fn');
            ULn   := QUpd.ParamByName('ln');
            URole := QUpd.ParamByName('role');
            URat  := QUpd.ParamByName('rat');
            UWage := QUpd.ParamByName('wage');
            UCEY  := QUpd.ParamByName('cey');
            UId   := QUpd.ParamByName('id');
          end;

          UCid.AsInteger  := S.ClubId;
          UFn.AsString    := S.FirstName;
          ULn.AsString    := S.LastName;
          URole.AsString  := StaffRoleToStr(S.Role);
          URat.AsInteger  := S.Rating;
          UWage.AsInteger := S.WageWeekly;
          UCEY.AsInteger  := S.ContractEndYear;
          UId.AsInteger   := S.Id;
          QUpd.ExecSQL;
        end;
      end;
    finally
      QUpd.Free;
      QIns.Free;
    end;

    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoClub.DeleteStaff(AStaffId: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AStaffId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery('DELETE FROM staff WHERE id = :id;');
    try
      Q.ParamByName('id').AsInteger := AStaffId;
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

