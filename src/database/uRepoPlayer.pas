unit uRepoPlayer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLDB,
  uAppConstants, uGameTypes,
  uModelPlayer,
  uDBConnection;

type
  { High-efficiency SQLite3 repository for the `players` table.
    Uses cached TField/TParam pointers, UniDirectional scans, and
    ON CONFLICT UPSERTs to avoid foreign-key cascade side effects. }
  TRepoPlayer = class
  private
    type
      TPlayerFieldCache = record
        Id, ClubId, FirstName, LastName, Nationality, Age: TField;
        Position, SecondaryPos, ShirtNum, SquadRole: TField;
        WageWeekly, ContractEndYear, MarketValue, Potential: TField;
        AttrFinishing, AttrPassing, AttrDribbling, AttrTackling, AttrReflexes: TField;
        AttrVision, AttrPositioning, AttrComposure, AttrTeamwork, AttrDetermination: TField;
        AttrPace, AttrStamina, AttrStrength: TField;
        Condition, Morale, MatchSharpness, FormLast5, AvgRating: TField;
        Apps, Goals, Assists, Yellows, Reds, SuspMatches: TField;
        InjuryDays, InjuryType: TField;
        IsTransferListed, IsAcademy, IsRetired, ScoutedLevel: TField;
      end;

      TPlayerParamCache = record
        Id, ClubId, FirstName, LastName, Nationality, Age: TParam;
        Position, SecondaryPos, ShirtNum, SquadRole: TParam;
        WageWeekly, ContractEndYear, MarketValue, Potential: TParam;
        AttrFinishing, AttrPassing, AttrDribbling, AttrTackling, AttrReflexes: TParam;
        AttrVision, AttrPositioning, AttrComposure, AttrTeamwork, AttrDetermination: TParam;
        AttrPace, AttrStamina, AttrStrength: TParam;
        Condition, Morale, MatchSharpness, FormLast5, AvgRating: TParam;
        Apps, Goals, Assists, Yellows, Reds, SuspMatches: TParam;
        InjuryDays, InjuryType: TParam;
        IsTransferListed, IsAcademy, IsRetired, ScoutedLevel: TParam;
      end;
  private
    class function ResolveConn(AConn: TDBConnection): TDBConnection; inline;
    class procedure CacheFields(Q: TSQLQuery; out F: TPlayerFieldCache);
    class procedure ReadRowIntoPlayer(const F: TPlayerFieldCache; APlayer: TPlayer);
    class procedure ReadQueryIntoList(Q: TSQLQuery; APlayers: TPlayerList);
    class procedure CacheParams(Q: TSQLQuery; AHasIdParam: Boolean; out P: TPlayerParamCache);
    class procedure BindPlayerParams(const P: TPlayerParamCache; APlayer: TPlayer; ABindId: Boolean);
  public
    // Read Operations
    class procedure LoadAllPlayers(APlayers: TPlayerList; AIncludeRetired: Boolean = False;
      AConn: TDBConnection = nil);
    class procedure LoadPlayersByClub(AClubId: Integer; APlayers: TPlayerList;
      AConn: TDBConnection = nil);
    class function LoadPlayerById(APlayerId: Integer; APlayer: TPlayer;
      AConn: TDBConnection = nil): Boolean;

    // Write Operations
    class procedure SavePlayer(APlayer: TPlayer; AConn: TDBConnection = nil);
    class procedure SaveAllPlayers(APlayers: TPlayerList; AConn: TDBConnection = nil);
    class procedure SavePlayerTransfer(APlayerId, ANewClubId, AWageWeekly,
      AContractEndYear: Integer; AIsTransferListed: Boolean = False;
      AConn: TDBConnection = nil);
    class procedure SavePlayerScoutedLevel(APlayerId: Integer; AScoutedLevel: Byte;
      AConn: TDBConnection = nil);
    class procedure SavePlayerDynamicStatus(APlayer: TPlayer; AConn: TDBConnection = nil);
    class procedure DeletePlayer(APlayerId: Integer; AConn: TDBConnection = nil);
  end;

implementation

const
  SQL_PLAYER_COLS =
    'id, club_id, first_name, last_name, nationality, age, position, ' +
    'secondary_position, shirt_number, squad_role, wage_weekly, contract_end_year, ' +
    'market_value, potential, ' +
    'attr_finishing, attr_passing, attr_dribbling, attr_tackling, attr_reflexes, ' +
    'attr_vision, attr_positioning, attr_composure, attr_teamwork, attr_determination, ' +
    'attr_pace, attr_stamina, attr_strength, ' +
    'condition, morale, match_sharpness, form_last5, avg_rating_season, ' +
    'appearances_season, goals_season, assists_season, yellow_cards_season, ' +
    'red_cards_season, suspension_matches, injury_days, injury_type, ' +
    'is_transfer_listed, is_academy, is_retired, scouted_level';

  SQL_PLAYER_VALUE_PARAMS_NO_ID =
    ':cid, :fn, :ln, :nat, :age, :pos, :spos, :snum, :srole, :wage, :cey, :mval, :pot, ' +
    ':afin, :apas, :adrb, :atck, :aref, :avis, :apos, :acmp, :atmw, :adet, ' +
    ':apac, :asta, :astr, ' +
    ':cond, :mor, :shrp, :frm, :avgr, :apps, :gls, :ast, :yc, :rc, :susp, ' +
    ':inj, :injt, :tlist, :acad, :ret, :scout';

  SQL_INSERT_PLAYER_AUTOID =
    'INSERT INTO players (' +
    'club_id, first_name, last_name, nationality, age, position, ' +
    'secondary_position, shirt_number, squad_role, wage_weekly, contract_end_year, ' +
    'market_value, potential, ' +
    'attr_finishing, attr_passing, attr_dribbling, attr_tackling, attr_reflexes, ' +
    'attr_vision, attr_positioning, attr_composure, attr_teamwork, attr_determination, ' +
    'attr_pace, attr_stamina, attr_strength, ' +
    'condition, morale, match_sharpness, form_last5, avg_rating_season, ' +
    'appearances_season, goals_season, assists_season, yellow_cards_season, ' +
    'red_cards_season, suspension_matches, injury_days, injury_type, ' +
    'is_transfer_listed, is_academy, is_retired, scouted_level) ' +
    'VALUES (' + SQL_PLAYER_VALUE_PARAMS_NO_ID + ');';

  { Uses ON CONFLICT(id) DO UPDATE instead of INSERT OR REPLACE so SQLite
    never triggers ON DELETE CASCADE/SET NULL on referencing tables. }
  SQL_UPSERT_PLAYER =
    'INSERT INTO players (' + SQL_PLAYER_COLS + ') ' +
    'VALUES (:id, ' + SQL_PLAYER_VALUE_PARAMS_NO_ID + ') ' +
    'ON CONFLICT(id) DO UPDATE SET ' +
    'club_id = excluded.club_id, first_name = excluded.first_name, ' +
    'last_name = excluded.last_name, nationality = excluded.nationality, ' +
    'age = excluded.age, position = excluded.position, ' +
    'secondary_position = excluded.secondary_position, shirt_number = excluded.shirt_number, ' +
    'squad_role = excluded.squad_role, wage_weekly = excluded.wage_weekly, ' +
    'contract_end_year = excluded.contract_end_year, market_value = excluded.market_value, ' +
    'potential = excluded.potential, attr_finishing = excluded.attr_finishing, ' +
    'attr_passing = excluded.attr_passing, attr_dribbling = excluded.attr_dribbling, ' +
    'attr_tackling = excluded.attr_tackling, attr_reflexes = excluded.attr_reflexes, ' +
    'attr_vision = excluded.attr_vision, attr_positioning = excluded.attr_positioning, ' +
    'attr_composure = excluded.attr_composure, attr_teamwork = excluded.attr_teamwork, ' +
    'attr_determination = excluded.attr_determination, attr_pace = excluded.attr_pace, ' +
    'attr_stamina = excluded.attr_stamina, attr_strength = excluded.attr_strength, ' +
    'condition = excluded.condition, morale = excluded.morale, ' +
    'match_sharpness = excluded.match_sharpness, form_last5 = excluded.form_last5, ' +
    'avg_rating_season = excluded.avg_rating_season, appearances_season = excluded.appearances_season, ' +
    'goals_season = excluded.goals_season, assists_season = excluded.assists_season, ' +
    'yellow_cards_season = excluded.yellow_cards_season, red_cards_season = excluded.red_cards_season, ' +
    'suspension_matches = excluded.suspension_matches, injury_days = excluded.injury_days, ' +
    'injury_type = excluded.injury_type, is_transfer_listed = excluded.is_transfer_listed, ' +
    'is_academy = excluded.is_academy, is_retired = excluded.is_retired, ' +
    'scouted_level = excluded.scouted_level;';

{ TRepoPlayer }

class function TRepoPlayer.ResolveConn(AConn: TDBConnection): TDBConnection;
begin
  if AConn <> nil then
    Result := AConn
  else
    Result := DBConn;
end;

class procedure TRepoPlayer.CacheFields(Q: TSQLQuery; out F: TPlayerFieldCache);
begin
  F.Id                := Q.FieldByName('id');
  F.ClubId            := Q.FieldByName('club_id');
  F.FirstName         := Q.FieldByName('first_name');
  F.LastName          := Q.FieldByName('last_name');
  F.Nationality       := Q.FieldByName('nationality');
  F.Age               := Q.FieldByName('age');
  F.Position          := Q.FieldByName('position');
  F.SecondaryPos      := Q.FieldByName('secondary_position');
  F.ShirtNum          := Q.FieldByName('shirt_number');
  F.SquadRole         := Q.FieldByName('squad_role');
  F.WageWeekly        := Q.FieldByName('wage_weekly');
  F.ContractEndYear   := Q.FieldByName('contract_end_year');
  F.MarketValue       := Q.FieldByName('market_value');
  F.Potential         := Q.FieldByName('potential');
  F.AttrFinishing     := Q.FieldByName('attr_finishing');
  F.AttrPassing       := Q.FieldByName('attr_passing');
  F.AttrDribbling     := Q.FieldByName('attr_dribbling');
  F.AttrTackling      := Q.FieldByName('attr_tackling');
  F.AttrReflexes      := Q.FieldByName('attr_reflexes');
  F.AttrVision        := Q.FieldByName('attr_vision');
  F.AttrPositioning   := Q.FieldByName('attr_positioning');
  F.AttrComposure     := Q.FieldByName('attr_composure');
  F.AttrTeamwork      := Q.FieldByName('attr_teamwork');
  F.AttrDetermination := Q.FieldByName('attr_determination');
  F.AttrPace          := Q.FieldByName('attr_pace');
  F.AttrStamina       := Q.FieldByName('attr_stamina');
  F.AttrStrength      := Q.FieldByName('attr_strength');
  F.Condition         := Q.FieldByName('condition');
  F.Morale            := Q.FieldByName('morale');
  F.MatchSharpness    := Q.FieldByName('match_sharpness');
  F.FormLast5         := Q.FieldByName('form_last5');
  F.AvgRating         := Q.FieldByName('avg_rating_season');
  F.Apps              := Q.FieldByName('appearances_season');
  F.Goals             := Q.FieldByName('goals_season');
  F.Assists           := Q.FieldByName('assists_season');
  F.Yellows           := Q.FieldByName('yellow_cards_season');
  F.Reds              := Q.FieldByName('red_cards_season');
  F.SuspMatches       := Q.FieldByName('suspension_matches');
  F.InjuryDays        := Q.FieldByName('injury_days');
  F.InjuryType        := Q.FieldByName('injury_type');
  F.IsTransferListed  := Q.FieldByName('is_transfer_listed');
  F.IsAcademy         := Q.FieldByName('is_academy');
  F.IsRetired         := Q.FieldByName('is_retired');
  F.ScoutedLevel      := Q.FieldByName('scouted_level');
end;

class procedure TRepoPlayer.ReadRowIntoPlayer(const F: TPlayerFieldCache; APlayer: TPlayer);
begin
  APlayer.Id                := F.Id.AsInteger;
  if F.ClubId.IsNull then
    APlayer.ClubId          := 0
  else
    APlayer.ClubId          := F.ClubId.AsInteger;
  APlayer.FirstName         := F.FirstName.AsString;
  APlayer.LastName          := F.LastName.AsString;
  APlayer.Nationality       := F.Nationality.AsString;
  APlayer.Age               := Byte(F.Age.AsInteger);
  APlayer.Position          := StrToPos(F.Position.AsString);
  APlayer.SetSecondaryPosFromStr(F.SecondaryPos.AsString);
  APlayer.ShirtNumber       := Byte(F.ShirtNum.AsInteger);
  APlayer.SquadRole         := StrToSquadRole(F.SquadRole.AsString);
  APlayer.WageWeekly        := F.WageWeekly.AsInteger;
  APlayer.ContractEndYear   := SmallInt(F.ContractEndYear.AsInteger);
  APlayer.MarketValue       := F.MarketValue.AsInteger;
  APlayer.Potential         := Byte(F.Potential.AsInteger);

  APlayer.Attr.Finishing     := Byte(F.AttrFinishing.AsInteger);
  APlayer.Attr.Passing       := Byte(F.AttrPassing.AsInteger);
  APlayer.Attr.Dribbling     := Byte(F.AttrDribbling.AsInteger);
  APlayer.Attr.Tackling      := Byte(F.AttrTackling.AsInteger);
  APlayer.Attr.Reflexes      := Byte(F.AttrReflexes.AsInteger);
  APlayer.Attr.Vision        := Byte(F.AttrVision.AsInteger);
  APlayer.Attr.Positioning   := Byte(F.AttrPositioning.AsInteger);
  APlayer.Attr.Composure     := Byte(F.AttrComposure.AsInteger);
  APlayer.Attr.Teamwork      := Byte(F.AttrTeamwork.AsInteger);
  APlayer.Attr.Determination := Byte(F.AttrDetermination.AsInteger);
  APlayer.Attr.Pace          := Byte(F.AttrPace.AsInteger);
  APlayer.Attr.Stamina       := Byte(F.AttrStamina.AsInteger);
  APlayer.Attr.Strength      := Byte(F.AttrStrength.AsInteger);

  APlayer.Condition         := Single(F.Condition.AsFloat);
  APlayer.Morale            := Byte(F.Morale.AsInteger);
  APlayer.MatchSharpness    := Byte(F.MatchSharpness.AsInteger);
  APlayer.FormLast5         := F.FormLast5.AsString;
  APlayer.AvgRatingSeason   := Single(F.AvgRating.AsFloat);
  APlayer.AppearancesSeason := SmallInt(F.Apps.AsInteger);
  APlayer.GoalsSeason       := SmallInt(F.Goals.AsInteger);
  APlayer.AssistsSeason     := SmallInt(F.Assists.AsInteger);
  APlayer.YellowCardsSeason := Byte(F.Yellows.AsInteger);
  APlayer.RedCardsSeason    := Byte(F.Reds.AsInteger);
  APlayer.SuspensionMatches := Byte(F.SuspMatches.AsInteger);
  APlayer.InjuryDays        := SmallInt(F.InjuryDays.AsInteger);
  APlayer.InjuryType        := F.InjuryType.AsString;
  APlayer.IsTransferListed  := F.IsTransferListed.AsInteger <> 0;
  APlayer.IsAcademy         := F.IsAcademy.AsInteger <> 0;
  APlayer.IsRetired         := F.IsRetired.AsInteger <> 0;
  APlayer.ScoutedLevel      := Byte(F.ScoutedLevel.AsInteger);
end;

class procedure TRepoPlayer.ReadQueryIntoList(Q: TSQLQuery; APlayers: TPlayerList);
var
  F: TPlayerFieldCache;
  P: TPlayer;
begin
  Q.UniDirectional := True;
  Q.Open;
  if not Q.EOF then
  begin
    CacheFields(Q, F);
    while not Q.EOF do
    begin
      P := TPlayer.Create;
      ReadRowIntoPlayer(F, P);
      APlayers.Add(P);
      Q.Next;
    end;
  end;
  Q.Close;
end;

class procedure TRepoPlayer.CacheParams(Q: TSQLQuery; AHasIdParam: Boolean;
  out P: TPlayerParamCache);
begin
  if AHasIdParam then
    P.Id := Q.ParamByName('id')
  else
    P.Id := nil;

  P.ClubId            := Q.ParamByName('cid');
  P.FirstName         := Q.ParamByName('fn');
  P.LastName          := Q.ParamByName('ln');
  P.Nationality       := Q.ParamByName('nat');
  P.Age               := Q.ParamByName('age');
  P.Position          := Q.ParamByName('pos');
  P.SecondaryPos      := Q.ParamByName('spos');
  P.ShirtNum          := Q.ParamByName('snum');
  P.SquadRole         := Q.ParamByName('srole');
  P.WageWeekly        := Q.ParamByName('wage');
  P.ContractEndYear   := Q.ParamByName('cey');
  P.MarketValue       := Q.ParamByName('mval');
  P.Potential         := Q.ParamByName('pot');
  P.AttrFinishing     := Q.ParamByName('afin');
  P.AttrPassing       := Q.ParamByName('apas');
  P.AttrDribbling     := Q.ParamByName('adrb');
  P.AttrTackling      := Q.ParamByName('atck');
  P.AttrReflexes      := Q.ParamByName('aref');
  P.AttrVision        := Q.ParamByName('avis');
  P.AttrPositioning   := Q.ParamByName('apos');
  P.AttrComposure     := Q.ParamByName('acmp');
  P.AttrTeamwork      := Q.ParamByName('atmw');
  P.AttrDetermination := Q.ParamByName('adet');
  P.AttrPace          := Q.ParamByName('apac');
  P.AttrStamina       := Q.ParamByName('asta');
  P.AttrStrength      := Q.ParamByName('astr');
  P.Condition         := Q.ParamByName('cond');
  P.Morale            := Q.ParamByName('mor');
  P.MatchSharpness    := Q.ParamByName('shrp');
  P.FormLast5         := Q.ParamByName('frm');
  P.AvgRating         := Q.ParamByName('avgr');
  P.Apps              := Q.ParamByName('apps');
  P.Goals             := Q.ParamByName('gls');
  P.Assists           := Q.ParamByName('ast');
  P.Yellows           := Q.ParamByName('yc');
  P.Reds              := Q.ParamByName('rc');
  P.SuspMatches       := Q.ParamByName('susp');
  P.InjuryDays        := Q.ParamByName('inj');
  P.InjuryType        := Q.ParamByName('injt');
  P.IsTransferListed  := Q.ParamByName('tlist');
  P.IsAcademy         := Q.ParamByName('acad');
  P.IsRetired         := Q.ParamByName('ret');
  P.ScoutedLevel      := Q.ParamByName('scout');
end;

class procedure TRepoPlayer.BindPlayerParams(const P: TPlayerParamCache;
  APlayer: TPlayer; ABindId: Boolean);
begin
  if ABindId and (P.Id <> nil) then
    P.Id.AsInteger := APlayer.Id;

  if APlayer.ClubId > 0 then
    P.ClubId.AsInteger := APlayer.ClubId
  else
    P.ClubId.Clear;

  P.FirstName.AsString          := APlayer.FirstName;
  P.LastName.AsString           := APlayer.LastName;
  P.Nationality.AsString        := APlayer.Nationality;
  P.Age.AsInteger               := APlayer.Age;
  P.Position.AsString           := PosToStr(APlayer.Position);
  P.SecondaryPos.AsString       := APlayer.GetSecondaryPosStr;
  P.ShirtNum.AsInteger          := APlayer.ShirtNumber;
  P.SquadRole.AsString          := SquadRoleToStr(APlayer.SquadRole);
  P.WageWeekly.AsInteger        := APlayer.WageWeekly;
  P.ContractEndYear.AsInteger   := APlayer.ContractEndYear;
  P.MarketValue.AsInteger       := APlayer.MarketValue;
  P.Potential.AsInteger         := APlayer.Potential;

  P.AttrFinishing.AsInteger     := APlayer.Attr.Finishing;
  P.AttrPassing.AsInteger       := APlayer.Attr.Passing;
  P.AttrDribbling.AsInteger     := APlayer.Attr.Dribbling;
  P.AttrTackling.AsInteger      := APlayer.Attr.Tackling;
  P.AttrReflexes.AsInteger      := APlayer.Attr.Reflexes;
  P.AttrVision.AsInteger        := APlayer.Attr.Vision;
  P.AttrPositioning.AsInteger   := APlayer.Attr.Positioning;
  P.AttrComposure.AsInteger     := APlayer.Attr.Composure;
  P.AttrTeamwork.AsInteger      := APlayer.Attr.Teamwork;
  P.AttrDetermination.AsInteger := APlayer.Attr.Determination;
  P.AttrPace.AsInteger          := APlayer.Attr.Pace;
  P.AttrStamina.AsInteger       := APlayer.Attr.Stamina;
  P.AttrStrength.AsInteger      := APlayer.Attr.Strength;

  P.Condition.AsFloat           := APlayer.Condition;
  P.Morale.AsInteger            := APlayer.Morale;
  P.MatchSharpness.AsInteger    := APlayer.MatchSharpness;
  P.FormLast5.AsString          := APlayer.FormLast5;
  P.AvgRating.AsFloat           := APlayer.AvgRatingSeason;
  P.Apps.AsInteger              := APlayer.AppearancesSeason;
  P.Goals.AsInteger             := APlayer.GoalsSeason;
  P.Assists.AsInteger           := APlayer.AssistsSeason;
  P.Yellows.AsInteger           := APlayer.YellowCardsSeason;
  P.Reds.AsInteger              := APlayer.RedCardsSeason;
  P.SuspMatches.AsInteger       := APlayer.SuspensionMatches;
  P.InjuryDays.AsInteger        := APlayer.InjuryDays;
  P.InjuryType.AsString         := APlayer.InjuryType;
  P.IsTransferListed.AsInteger  := Ord(APlayer.IsTransferListed);
  P.IsAcademy.AsInteger         := Ord(APlayer.IsAcademy);
  P.IsRetired.AsInteger         := Ord(APlayer.IsRetired);
  P.ScoutedLevel.AsInteger      := APlayer.ScoutedLevel;
end;

class procedure TRepoPlayer.LoadAllPlayers(APlayers: TPlayerList;
  AIncludeRetired: Boolean; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  SQL: string;
begin
  if APlayers = nil then
    Exit;
  APlayers.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  SQL := 'SELECT ' + SQL_PLAYER_COLS + ' FROM players';
  if not AIncludeRetired then
    SQL := SQL + ' WHERE is_retired = 0';
  SQL := SQL + ' ORDER BY id ASC;';

  Q := Conn.CreateQuery(SQL);
  try
    ReadQueryIntoList(Q, APlayers);
  finally
    Q.Free;
  end;
end;

class procedure TRepoPlayer.LoadPlayersByClub(AClubId: Integer; APlayers: TPlayerList;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if APlayers = nil then
    Exit;
  APlayers.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  if AClubId > 0 then
  begin
    Q := Conn.CreateQuery(
      'SELECT ' + SQL_PLAYER_COLS + ' FROM players ' +
      'WHERE club_id = :cid AND is_retired = 0 ORDER BY shirt_number ASC, id ASC;'
    );
    Q.ParamByName('cid').AsInteger := AClubId;
  end
  else
  begin
    Q := Conn.CreateQuery(
      'SELECT ' + SQL_PLAYER_COLS + ' FROM players ' +
      'WHERE club_id IS NULL AND is_retired = 0 ORDER BY id ASC;'
    );
  end;

  try
    ReadQueryIntoList(Q, APlayers);
  finally
    Q.Free;
  end;
end;

class function TRepoPlayer.LoadPlayerById(APlayerId: Integer; APlayer: TPlayer;
  AConn: TDBConnection): Boolean;
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  F: TPlayerFieldCache;
begin
  Result := False;
  if (APlayer = nil) or (APlayerId <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT ' + SQL_PLAYER_COLS + ' FROM players WHERE id = :id LIMIT 1;'
  );
  try
    Q.ParamByName('id').AsInteger := APlayerId;
    Q.Open;
    if not Q.EOF then
    begin
      CacheFields(Q, F);
      ReadRowIntoPlayer(F, APlayer);
      Result := True;
    end;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class procedure TRepoPlayer.SavePlayer(APlayer: TPlayer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  P: TPlayerParamCache;
begin
  if APlayer = nil then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    if APlayer.Id <= 0 then
    begin
      Q := Conn.CreateQuery(SQL_INSERT_PLAYER_AUTOID);
      try
        CacheParams(Q, False, P);
        BindPlayerParams(P, APlayer, False);
        Q.ExecSQL;
      finally
        Q.Free;
      end;
      APlayer.Id := Integer(Conn.GetLastInsertRowId);
    end
    else
    begin
      Q := Conn.CreateQuery(SQL_UPSERT_PLAYER);
      try
        CacheParams(Q, True, P);
        BindPlayerParams(P, APlayer, True);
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

class procedure TRepoPlayer.SaveAllPlayers(APlayers: TPlayerList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  QUpsert, QIns: TSQLQuery;
  PUpsert, PIns: TPlayerParamCache;
  I: Integer;
  Pl: TPlayer;
begin
  if (APlayers = nil) or (APlayers.Count = 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  QUpsert := nil;
  QIns := nil;

  Conn.BeginTransaction;
  try
    try
      for I := 0 to APlayers.Count - 1 do
      begin
        Pl := APlayers[I];
        if Pl = nil then
          Continue;

        if Pl.Id <= 0 then
        begin
          if QIns = nil then
          begin
            QIns := Conn.CreateQuery(SQL_INSERT_PLAYER_AUTOID);
            QIns.Prepare;
            CacheParams(QIns, False, PIns);
          end;
          BindPlayerParams(PIns, Pl, False);
          QIns.ExecSQL;
          Pl.Id := Integer(Conn.GetLastInsertRowId);
        end
        else
        begin
          if QUpsert = nil then
          begin
            QUpsert := Conn.CreateQuery(SQL_UPSERT_PLAYER);
            QUpsert.Prepare;
            CacheParams(QUpsert, True, PUpsert);
          end;
          BindPlayerParams(PUpsert, Pl, True);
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

class procedure TRepoPlayer.SavePlayerTransfer(APlayerId, ANewClubId, AWageWeekly,
  AContractEndYear: Integer; AIsTransferListed: Boolean; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if APlayerId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(
      'UPDATE players SET club_id = :cid, wage_weekly = :wage, ' +
      'contract_end_year = :cey, is_transfer_listed = :tlist WHERE id = :id;'
    );
    try
      if ANewClubId > 0 then
        Q.ParamByName('cid').AsInteger := ANewClubId
      else
        Q.ParamByName('cid').Clear;
      Q.ParamByName('wage').AsInteger  := AWageWeekly;
      Q.ParamByName('cey').AsInteger   := AContractEndYear;
      Q.ParamByName('tlist').AsInteger := Ord(AIsTransferListed);
      Q.ParamByName('id').AsInteger    := APlayerId;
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

class procedure TRepoPlayer.SavePlayerScoutedLevel(APlayerId: Integer;
  AScoutedLevel: Byte; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if APlayerId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(
      'UPDATE players SET scouted_level = :sl WHERE id = :id;'
    );
    try
      Q.ParamByName('sl').AsInteger := AScoutedLevel;
      Q.ParamByName('id').AsInteger := APlayerId;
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

class procedure TRepoPlayer.SavePlayerDynamicStatus(APlayer: TPlayer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if (APlayer = nil) or (APlayer.Id <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(
      'UPDATE players SET condition = :cond, morale = :mor, match_sharpness = :shrp, ' +
      'form_last5 = :frm, avg_rating_season = :avgr, appearances_season = :apps, ' +
      'goals_season = :gls, assists_season = :ast, yellow_cards_season = :yc, ' +
      'red_cards_season = :rc, suspension_matches = :susp, injury_days = :inj, ' +
      'injury_type = :injt WHERE id = :id;'
    );
    try
      Q.ParamByName('cond').AsFloat   := APlayer.Condition;
      Q.ParamByName('mor').AsInteger  := APlayer.Morale;
      Q.ParamByName('shrp').AsInteger := APlayer.MatchSharpness;
      Q.ParamByName('frm').AsString   := APlayer.FormLast5;
      Q.ParamByName('avgr').AsFloat   := APlayer.AvgRatingSeason;
      Q.ParamByName('apps').AsInteger := APlayer.AppearancesSeason;
      Q.ParamByName('gls').AsInteger  := APlayer.GoalsSeason;
      Q.ParamByName('ast').AsInteger  := APlayer.AssistsSeason;
      Q.ParamByName('yc').AsInteger   := APlayer.YellowCardsSeason;
      Q.ParamByName('rc').AsInteger   := APlayer.RedCardsSeason;
      Q.ParamByName('susp').AsInteger := APlayer.SuspensionMatches;
      Q.ParamByName('inj').AsInteger  := APlayer.InjuryDays;
      Q.ParamByName('injt').AsString  := APlayer.InjuryType;
      Q.ParamByName('id').AsInteger   := APlayer.Id;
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

class procedure TRepoPlayer.DeletePlayer(APlayerId: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if APlayerId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery('DELETE FROM players WHERE id = :id;');
    try
      Q.ParamByName('id').AsInteger := APlayerId;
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

