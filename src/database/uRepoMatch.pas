unit uRepoMatch;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLDB,
  uAppConstants,
  uModelFixture, uModelMatch,
  uDBConnection;

type
  { Lightweight value-type row aligned with SQLite `match_player_stats` table
    for fast Match Report & History UI display without instantiating TMatchState. }
  TMatchPlayerStatRow = record
    Id: Integer;
    FixtureId: Integer;
    PlayerId: Integer;
    ClubId: Integer;
    PlayerName: string;
    MinutesPlayed: Byte;
    Goals: Byte;
    Assists: Byte;
    Shots: Byte;
    ShotsOnTarget: Byte;
    KeyPasses: Byte;
    TacklesWon: Byte;
    Saves: Byte;
    YellowCards: Byte;
    RedCards: Byte;
    Rating: Single;
  end;

  TMatchPlayerStatRowArray = array of TMatchPlayerStatRow;

  { High-efficiency SQLite3 repository for `fixtures` and `match_player_stats` tables. }
  TRepoMatch = class
  private
    class function ResolveConn(AConn: TDBConnection): TDBConnection; inline;
    class procedure ReadFixtureQueryIntoList(Q: TSQLQuery; AFixtures: TFixtureList);
  public
    // Read Operations
    class procedure LoadFixturesBySeason(ASeasonYear: Integer; AFixtures: TFixtureList;
      AConn: TDBConnection = nil);
    class procedure LoadAllFixtures(AFixtures: TFixtureList; AConn: TDBConnection = nil);
    class function LoadFixtureById(AFixtureId: Integer; AFixture: TFixture;
      AConn: TDBConnection = nil): Boolean;
    class function LoadMatchPlayerStats(AFixtureId: Integer;
      AConn: TDBConnection = nil): TMatchPlayerStatRowArray;

    // Write Operations
    class procedure SaveFixture(AFixture: TFixture; AConn: TDBConnection = nil);
    class procedure SaveAllFixtures(AFixtures: TFixtureList; AConn: TDBConnection = nil);
    class procedure SaveMatchResult(AFixture: TFixture; AConn: TDBConnection = nil);
    class procedure SaveMatchPlayerStats(AMatch: TMatchState; AConn: TDBConnection = nil);
    class procedure SaveCompleteMatch(AMatch: TMatchState; AConn: TDBConnection = nil);
    class procedure DeleteFixturesBySeason(ASeasonYear: Integer; AConn: TDBConnection = nil);
  end;

implementation

const
  SQL_SELECT_FIXTURES_JOIN =
    'SELECT f.id, f.season_year, f.league_id, f.matchday, f.match_date, ' +
    'f.home_club_id, f.away_club_id, f.home_goals, f.away_goals, ' +
    'f.is_played, f.attendance, ' +
    'COALESCE(ch.name, '''') AS home_club_name, ' +
    'COALESCE(ca.name, '''') AS away_club_name ' +
    'FROM fixtures f ' +
    'LEFT JOIN clubs ch ON ch.id = f.home_club_id ' +
    'LEFT JOIN clubs ca ON ca.id = f.away_club_id ';

  SQL_INSERT_FIXTURE =
    'INSERT INTO fixtures (' +
    'season_year, league_id, matchday, match_date, home_club_id, away_club_id, ' +
    'home_goals, away_goals, is_played, attendance) ' +
    'VALUES (:sy, :lid, :md, :dt, :hid, :aid, :hg, :ag, :pl, :att);';

  SQL_UPDATE_FIXTURE =
    'UPDATE fixtures SET ' +
    'season_year = :sy, league_id = :lid, matchday = :md, match_date = :dt, ' +
    'home_club_id = :hid, away_club_id = :aid, home_goals = :hg, away_goals = :ag, ' +
    'is_played = :pl, attendance = :att WHERE id = :id;';

  SQL_UPDATE_FIXTURE_RESULT =
    'UPDATE fixtures SET home_goals = :hg, away_goals = :ag, ' +
    'is_played = :pl, attendance = :att WHERE id = :id;';

  SQL_INSERT_MATCH_STAT =
    'INSERT INTO match_player_stats (' +
    'fixture_id, player_id, club_id, minutes_played, goals, assists, shots, ' +
    'shots_on_target, key_passes, tackles_won, saves, yellow_cards, red_cards, rating) ' +
    'VALUES (:fid, :pid, :cid, :min, :gls, :ast, :sht, :sot, :kp, :tck, :sav, :yc, :rc, :rat);';

{ TRepoMatch }

class function TRepoMatch.ResolveConn(AConn: TDBConnection): TDBConnection;
begin
  if AConn <> nil then
    Result := AConn
  else
    Result := DBConn;
end;

class procedure TRepoMatch.ReadFixtureQueryIntoList(Q: TSQLQuery; AFixtures: TFixtureList);
var
  FId, FSy, FLid, FMd, FDate, FHid, FAid, FHG, FAG, FPl, FAtt: TField;
  FHName, FAName: TField;
  F: TFixture;
begin
  Q.UniDirectional := True;
  Q.Open;
  if not Q.EOF then
  begin
    FId    := Q.FieldByName('id');
    FSy    := Q.FieldByName('season_year');
    FLid   := Q.FieldByName('league_id');
    FMd    := Q.FieldByName('matchday');
    FDate  := Q.FieldByName('match_date');
    FHid   := Q.FieldByName('home_club_id');
    FAid   := Q.FieldByName('away_club_id');
    FHG    := Q.FieldByName('home_goals');
    FAG    := Q.FieldByName('away_goals');
    FPl    := Q.FieldByName('is_played');
    FAtt   := Q.FieldByName('attendance');
    FHName := Q.FieldByName('home_club_name');
    FAName := Q.FieldByName('away_club_name');

    while not Q.EOF do
    begin
      F := TFixture.Create;
      F.Id           := FId.AsInteger;
      F.SeasonYear   := SmallInt(FSy.AsInteger);
      F.LeagueId     := FLid.AsInteger;
      F.Matchday     := Byte(FMd.AsInteger);
      F.MatchDate    := FDate.AsString;
      F.HomeClubId   := FHid.AsInteger;
      F.AwayClubId   := FAid.AsInteger;
      F.HomeGoals    := Byte(FHG.AsInteger);
      F.AwayGoals    := Byte(FAG.AsInteger);
      F.IsPlayed     := FPl.AsInteger <> 0;
      F.Attendance   := FAtt.AsInteger;
      F.HomeClubName := FHName.AsString;
      F.AwayClubName := FAName.AsString;
      AFixtures.Add(F);
      Q.Next;
    end;
  end;
  Q.Close;
end;

class procedure TRepoMatch.LoadFixturesBySeason(ASeasonYear: Integer;
  AFixtures: TFixtureList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AFixtures = nil then
    Exit;
  AFixtures.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    SQL_SELECT_FIXTURES_JOIN +
    'WHERE f.season_year = :sy ' +
    'ORDER BY f.match_date ASC, f.league_id ASC, f.id ASC;'
  );
  try
    Q.ParamByName('sy').AsInteger := ASeasonYear;
    ReadFixtureQueryIntoList(Q, AFixtures);
  finally
    Q.Free;
  end;
end;

class procedure TRepoMatch.LoadAllFixtures(AFixtures: TFixtureList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AFixtures = nil then
    Exit;
  AFixtures.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    SQL_SELECT_FIXTURES_JOIN +
    'ORDER BY f.season_year ASC, f.match_date ASC, f.league_id ASC, f.id ASC;'
  );
  try
    ReadFixtureQueryIntoList(Q, AFixtures);
  finally
    Q.Free;
  end;
end;

class function TRepoMatch.LoadFixtureById(AFixtureId: Integer; AFixture: TFixture;
  AConn: TDBConnection): Boolean;
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  Result := False;
  if (AFixture = nil) or (AFixtureId <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    SQL_SELECT_FIXTURES_JOIN + 'WHERE f.id = :id LIMIT 1;'
  );
  try
    Q.ParamByName('id').AsInteger := AFixtureId;
    Q.Open;
    if not Q.EOF then
    begin
      AFixture.Id           := Q.FieldByName('id').AsInteger;
      AFixture.SeasonYear   := SmallInt(Q.FieldByName('season_year').AsInteger);
      AFixture.LeagueId     := Q.FieldByName('league_id').AsInteger;
      AFixture.Matchday     := Byte(Q.FieldByName('matchday').AsInteger);
      AFixture.MatchDate    := Q.FieldByName('match_date').AsString;
      AFixture.HomeClubId   := Q.FieldByName('home_club_id').AsInteger;
      AFixture.AwayClubId   := Q.FieldByName('away_club_id').AsInteger;
      AFixture.HomeGoals    := Byte(Q.FieldByName('home_goals').AsInteger);
      AFixture.AwayGoals    := Byte(Q.FieldByName('away_goals').AsInteger);
      AFixture.IsPlayed     := Q.FieldByName('is_played').AsInteger <> 0;
      AFixture.Attendance   := Q.FieldByName('attendance').AsInteger;
      AFixture.HomeClubName := Q.FieldByName('home_club_name').AsString;
      AFixture.AwayClubName := Q.FieldByName('away_club_name').AsString;
      Result := True;
    end;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class function TRepoMatch.LoadMatchPlayerStats(AFixtureId: Integer;
  AConn: TDBConnection): TMatchPlayerStatRowArray;
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  FId, FPid, FCid, FName, FMin, FGls, FAst, FSht, FSot: TField;
  FKp, FTck, FSav, FYc, FRc, FRat: TField;
  Idx: Integer;
begin
  SetLength(Result, 0);
  if AFixtureId <= 0 then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT s.id, s.player_id, s.club_id, ' +
    'COALESCE(p.first_name || '' '' || p.last_name, '''') AS player_name, ' +
    's.minutes_played, s.goals, s.assists, s.shots, s.shots_on_target, ' +
    's.key_passes, s.tackles_won, s.saves, s.yellow_cards, s.red_cards, s.rating ' +
    'FROM match_player_stats s ' +
    'LEFT JOIN players p ON p.id = s.player_id ' +
    'WHERE s.fixture_id = :fid ' +
    'ORDER BY s.club_id ASC, s.rating DESC;'
  );
  try
    Q.UniDirectional := True;
    Q.ParamByName('fid').AsInteger := AFixtureId;
    Q.Open;
    if not Q.EOF then
    begin
      FId   := Q.FieldByName('id');
      FPid  := Q.FieldByName('player_id');
      FCid  := Q.FieldByName('club_id');
      FName := Q.FieldByName('player_name');
      FMin  := Q.FieldByName('minutes_played');
      FGls  := Q.FieldByName('goals');
      FAst  := Q.FieldByName('assists');
      FSht  := Q.FieldByName('shots');
      FSot  := Q.FieldByName('shots_on_target');
      FKp   := Q.FieldByName('key_passes');
      FTck  := Q.FieldByName('tackles_won');
      FSav  := Q.FieldByName('saves');
      FYc   := Q.FieldByName('yellow_cards');
      FRc   := Q.FieldByName('red_cards');
      FRat  := Q.FieldByName('rating');

      while not Q.EOF do
      begin
        Idx := Length(Result);
        SetLength(Result, Idx + 1);
        Result[Idx].Id            := FId.AsInteger;
        Result[Idx].FixtureId     := AFixtureId;
        Result[Idx].PlayerId      := FPid.AsInteger;
        Result[Idx].ClubId        := FCid.AsInteger;
        Result[Idx].PlayerName    := Trim(FName.AsString);
        Result[Idx].MinutesPlayed := Byte(FMin.AsInteger);
        Result[Idx].Goals         := Byte(FGls.AsInteger);
        Result[Idx].Assists       := Byte(FAst.AsInteger);
        Result[Idx].Shots         := Byte(FSht.AsInteger);
        Result[Idx].ShotsOnTarget := Byte(FSot.AsInteger);
        Result[Idx].KeyPasses     := Byte(FKp.AsInteger);
        Result[Idx].TacklesWon    := Byte(FTck.AsInteger);
        Result[Idx].Saves         := Byte(FSav.AsInteger);
        Result[Idx].YellowCards   := Byte(FYc.AsInteger);
        Result[Idx].RedCards      := Byte(FRc.AsInteger);
        Result[Idx].Rating        := Single(FRat.AsFloat);
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class procedure TRepoMatch.SaveFixture(AFixture: TFixture; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AFixture = nil then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    if AFixture.Id <= 0 then
    begin
      Q := Conn.CreateQuery(SQL_INSERT_FIXTURE);
      try
        Q.ParamByName('sy').AsInteger  := AFixture.SeasonYear;
        Q.ParamByName('lid').AsInteger := AFixture.LeagueId;
        Q.ParamByName('md').AsInteger  := AFixture.Matchday;
        Q.ParamByName('dt').AsString   := AFixture.MatchDate;
        Q.ParamByName('hid').AsInteger := AFixture.HomeClubId;
        Q.ParamByName('aid').AsInteger := AFixture.AwayClubId;
        Q.ParamByName('hg').AsInteger  := AFixture.HomeGoals;
        Q.ParamByName('ag').AsInteger  := AFixture.AwayGoals;
        Q.ParamByName('pl').AsInteger  := Ord(AFixture.IsPlayed);
        Q.ParamByName('att').AsInteger := AFixture.Attendance;
        Q.ExecSQL;
      finally
        Q.Free;
      end;
      AFixture.Id := Integer(Conn.GetLastInsertRowId);
    end
    else
    begin
      Q := Conn.CreateQuery(SQL_UPDATE_FIXTURE);
      try
        Q.ParamByName('sy').AsInteger  := AFixture.SeasonYear;
        Q.ParamByName('lid').AsInteger := AFixture.LeagueId;
        Q.ParamByName('md').AsInteger  := AFixture.Matchday;
        Q.ParamByName('dt').AsString   := AFixture.MatchDate;
        Q.ParamByName('hid').AsInteger := AFixture.HomeClubId;
        Q.ParamByName('aid').AsInteger := AFixture.AwayClubId;
        Q.ParamByName('hg').AsInteger  := AFixture.HomeGoals;
        Q.ParamByName('ag').AsInteger  := AFixture.AwayGoals;
        Q.ParamByName('pl').AsInteger  := Ord(AFixture.IsPlayed);
        Q.ParamByName('att').AsInteger := AFixture.Attendance;
        Q.ParamByName('id').AsInteger  := AFixture.Id;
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

class procedure TRepoMatch.SaveAllFixtures(AFixtures: TFixtureList; AConn: TDBConnection);
var
  Conn: TDBConnection;
  QIns, QUpd: TSQLQuery;
  ISy, ILid, IMd, IDt, IHid, IAid, IHG, IAG, IPl, IAtt: TParam;
  USy, ULid, UMd, UDt, UHid, UAid, UHG, UAG, UPl, UAtt, UId: TParam;
  I: Integer;
  F: TFixture;
begin
  if (AFixtures = nil) or (AFixtures.Count = 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  QIns := nil;
  QUpd := nil;
  ISy := nil; ILid := nil; IMd := nil; IDt := nil; IHid := nil;
  IAid := nil; IHG := nil; IAG := nil; IPl := nil; IAtt := nil;
  USy := nil; ULid := nil; UMd := nil; UDt := nil; UHid := nil;
  UAid := nil; UHG := nil; UAG := nil; UPl := nil; UAtt := nil; UId := nil;

  Conn.BeginTransaction;
  try
    try
      for I := 0 to AFixtures.Count - 1 do
      begin
        F := AFixtures[I];
        if F = nil then
          Continue;

        if F.Id <= 0 then
        begin
          if QIns = nil then
          begin
            QIns := Conn.CreateQuery(SQL_INSERT_FIXTURE);
            QIns.Prepare;
            ISy  := QIns.ParamByName('sy');
            ILid := QIns.ParamByName('lid');
            IMd  := QIns.ParamByName('md');
            IDt  := QIns.ParamByName('dt');
            IHid := QIns.ParamByName('hid');
            IAid := QIns.ParamByName('aid');
            IHG  := QIns.ParamByName('hg');
            IAG  := QIns.ParamByName('ag');
            IPl  := QIns.ParamByName('pl');
            IAtt := QIns.ParamByName('att');
          end;

          ISy.AsInteger  := F.SeasonYear;
          ILid.AsInteger := F.LeagueId;
          IMd.AsInteger  := F.Matchday;
          IDt.AsString   := F.MatchDate;
          IHid.AsInteger := F.HomeClubId;
          IAid.AsInteger := F.AwayClubId;
          IHG.AsInteger  := F.HomeGoals;
          IAG.AsInteger  := F.AwayGoals;
          IPl.AsInteger  := Ord(F.IsPlayed);
          IAtt.AsInteger := F.Attendance;
          QIns.ExecSQL;
          F.Id := Integer(Conn.GetLastInsertRowId);
        end
        else
        begin
          if QUpd = nil then
          begin
            QUpd := Conn.CreateQuery(SQL_UPDATE_FIXTURE);
            QUpd.Prepare;
            USy  := QUpd.ParamByName('sy');
            ULid := QUpd.ParamByName('lid');
            UMd  := QUpd.ParamByName('md');
            UDt  := QUpd.ParamByName('dt');
            UHid := QUpd.ParamByName('hid');
            UAid := QUpd.ParamByName('aid');
            UHG  := QUpd.ParamByName('hg');
            UAG  := QUpd.ParamByName('ag');
            UPl  := QUpd.ParamByName('pl');
            UAtt := QUpd.ParamByName('att');
            UId  := QUpd.ParamByName('id');
          end;

          USy.AsInteger  := F.SeasonYear;
          ULid.AsInteger := F.LeagueId;
          UMd.AsInteger  := F.Matchday;
          UDt.AsString   := F.MatchDate;
          UHid.AsInteger := F.HomeClubId;
          UAid.AsInteger := F.AwayClubId;
          UHG.AsInteger  := F.HomeGoals;
          UAG.AsInteger  := F.AwayGoals;
          UPl.AsInteger  := Ord(F.IsPlayed);
          UAtt.AsInteger := F.Attendance;
          UId.AsInteger  := F.Id;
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

class procedure TRepoMatch.SaveMatchResult(AFixture: TFixture; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if (AFixture = nil) or (AFixture.Id <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(SQL_UPDATE_FIXTURE_RESULT);
    try
      Q.ParamByName('hg').AsInteger  := AFixture.HomeGoals;
      Q.ParamByName('ag').AsInteger  := AFixture.AwayGoals;
      Q.ParamByName('pl').AsInteger  := Ord(AFixture.IsPlayed);
      Q.ParamByName('att').AsInteger := AFixture.Attendance;
      Q.ParamByName('id').AsInteger  := AFixture.Id;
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

class procedure TRepoMatch.SaveMatchPlayerStats(AMatch: TMatchState; AConn: TDBConnection);
var
  Conn: TDBConnection;
  QDel, QIns: TSQLQuery;
  PFid, PPid, PCid, PMin, PGls, PAst, PSht, PSot: TParam;
  PKp, PTck, PSav, PYc, PRc, PRat: TParam;

  procedure PersistTeam(const ATeam: TMatchTeamState; AFallbackClubId: Integer);
  var
    I, ClubId: Integer;
    Mins: Byte;
    PS: TMatchPlayerState;
  begin
    if ATeam.Club <> nil then
      ClubId := ATeam.Club.Id
    else
      ClubId := AFallbackClubId;

    PCid.AsInteger := ClubId;
    for I := 1 to TOTAL_MATCHDAY_SLOTS do
    begin
      PS := ATeam.Players[I];
      if PS.Player = nil then
        Continue;

      Mins := PS.GetMinutesPlayed(AMatch.CurrentMinute);
      if (Mins = 0) and (not PS.OnPitch) and (not PS.IsSubbedOff) and (not PS.IsSentOff) then
        Continue;

      PPid.AsInteger := PS.Player.Id;
      PMin.AsInteger := Mins;
      PGls.AsInteger := PS.Goals;
      PAst.AsInteger := PS.Assists;
      PSht.AsInteger := PS.Shots;
      PSot.AsInteger := PS.ShotsOnTarget;
      PKp.AsInteger  := PS.KeyPasses;
      PTck.AsInteger := PS.TacklesWon;
      PSav.AsInteger := PS.Saves;
      PYc.AsInteger  := PS.YellowCards;
      PRc.AsInteger  := Ord(PS.RedCard);
      PRat.AsFloat   := PS.Rating;
      QIns.ExecSQL;
    end;
  end;
begin
  if (AMatch = nil) or (AMatch.Fixture = nil) or (AMatch.Fixture.Id <= 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    QDel := Conn.CreateQuery('DELETE FROM match_player_stats WHERE fixture_id = :fid;');
    try
      QDel.ParamByName('fid').AsInteger := AMatch.Fixture.Id;
      QDel.ExecSQL;
    finally
      QDel.Free;
    end;

    QIns := Conn.CreateQuery(SQL_INSERT_MATCH_STAT);
    try
      QIns.Prepare;
      PFid := QIns.ParamByName('fid');
      PPid := QIns.ParamByName('pid');
      PCid := QIns.ParamByName('cid');
      PMin := QIns.ParamByName('min');
      PGls := QIns.ParamByName('gls');
      PAst := QIns.ParamByName('ast');
      PSht := QIns.ParamByName('sht');
      PSot := QIns.ParamByName('sot');
      PKp  := QIns.ParamByName('kp');
      PTck := QIns.ParamByName('tck');
      PSav := QIns.ParamByName('sav');
      PYc  := QIns.ParamByName('yc');
      PRc  := QIns.ParamByName('rc');
      PRat := QIns.ParamByName('rat');

      PFid.AsInteger := AMatch.Fixture.Id;
      PersistTeam(AMatch.Home, AMatch.Fixture.HomeClubId);
      PersistTeam(AMatch.Away, AMatch.Fixture.AwayClubId);
    finally
      QIns.Free;
    end;

    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoMatch.SaveCompleteMatch(AMatch: TMatchState; AConn: TDBConnection);
var
  Conn: TDBConnection;
begin
  if (AMatch = nil) or (AMatch.Fixture = nil) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    SaveMatchResult(AMatch.Fixture, Conn);
    SaveMatchPlayerStats(AMatch, Conn);
    Conn.Commit;
  except
    Conn.Rollback;
    raise;
  end;
end;

class procedure TRepoMatch.DeleteFixturesBySeason(ASeasonYear: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery('DELETE FROM fixtures WHERE season_year = :sy;');
    try
      Q.ParamByName('sy').AsInteger := ASeasonYear;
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

