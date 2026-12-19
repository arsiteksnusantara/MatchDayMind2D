unit uRepoLeague;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLDB,
  uModelLeague,
  uDBConnection;

type
  { High-efficiency SQLite3 repository for `leagues`, `league_standings`,
    and `season_history` tables. }
  TRepoLeague = class
  private
    class function ResolveConn(AConn: TDBConnection): TDBConnection; inline;
    class function FindLeagueByIdLinear(ALeagues: TLeagueList; ALeagueId: Integer): TLeague;
    class procedure LoadStandingsBulk(AConn: TDBConnection; ALeagues: TLeagueList;
      ASeasonYear: Integer);
  public
    // Read Operations
    class procedure LoadAllLeagues(ALeagues: TLeagueList; ASeasonYear: Integer;
      AConn: TDBConnection = nil);
    class procedure LoadStandingsForLeague(ALeague: TLeague; ASeasonYear: Integer;
      AConn: TDBConnection = nil);
    class procedure LoadAllSeasonHistory(AHistory: TSeasonHistoryList;
      AConn: TDBConnection = nil);

    // Write Operations
    class procedure SaveStandings(ALeague: TLeague; AConn: TDBConnection = nil);
    class procedure SaveAllStandings(ALeagues: TLeagueList; AConn: TDBConnection = nil);
    class procedure SaveSeasonHistory(AEntry: TSeasonHistory; AConn: TDBConnection = nil);
    class procedure SaveAllSeasonHistory(AHistory: TSeasonHistoryList;
      AConn: TDBConnection = nil);
  end;

implementation

const
  SQL_UPSERT_STANDING =
    'INSERT OR REPLACE INTO league_standings (' +
    'season_year, league_id, club_id, played, won, drawn, lost, ' +
    'goals_for, goals_against, points) ' +
    'VALUES (:sy, :lid, :cid, :pl, :w, :d, :l, :gf, :ga, :pts);';

  SQL_INSERT_HISTORY =
    'INSERT INTO season_history (' +
    'season_year, league_id, champion_club_id, runner_up_club_id, ' +
    'top_scorer_player_id, top_scorer_goals) ' +
    'VALUES (:sy, :lid, :champ, :rup, :tsid, :tsg);';

  SQL_UPDATE_HISTORY =
    'UPDATE season_history SET ' +
    'season_year = :sy, league_id = :lid, champion_club_id = :champ, ' +
    'runner_up_club_id = :rup, top_scorer_player_id = :tsid, ' +
    'top_scorer_goals = :tsg WHERE id = :id;';

{ TRepoLeague }

class function TRepoLeague.ResolveConn(AConn: TDBConnection): TDBConnection;
begin
  if AConn <> nil then
    Result := AConn
  else
    Result := DBConn;
end;

class function TRepoLeague.FindLeagueByIdLinear(ALeagues: TLeagueList;
  ALeagueId: Integer): TLeague;
var
  I: Integer;
begin
  for I := 0 to ALeagues.Count - 1 do
    if ALeagues[I].Id = ALeagueId then
      Exit(ALeagues[I]);
  Result := nil;
end;

class procedure TRepoLeague.LoadStandingsBulk(AConn: TDBConnection;
  ALeagues: TLeagueList; ASeasonYear: Integer);
var
  Q: TSQLQuery;
  FSy, FLid, FCid, FClubName, FPl, FW, FD, FL, FGF, FGA, FPts: TField;
  L: TLeague;
  Idx, I: Integer;
begin
  for I := 0 to ALeagues.Count - 1 do
    SetLength(ALeagues[I].Standings, 0);

  Q := AConn.CreateQuery(
    'SELECT s.season_year, s.league_id, s.club_id, COALESCE(c.name, '''') AS club_name, ' +
    's.played, s.won, s.drawn, s.lost, s.goals_for, s.goals_against, s.points ' +
    'FROM league_standings s ' +
    'LEFT JOIN clubs c ON c.id = s.club_id ' +
    'WHERE s.season_year = :sy ' +
    'ORDER BY s.league_id ASC, s.points DESC, (s.goals_for - s.goals_against) DESC, s.goals_for DESC;'
  );
  try
    Q.UniDirectional := True;
    Q.ParamByName('sy').AsInteger := ASeasonYear;
    Q.Open;
    if not Q.EOF then
    begin
      FSy       := Q.FieldByName('season_year');
      FLid      := Q.FieldByName('league_id');
      FCid      := Q.FieldByName('club_id');
      FClubName := Q.FieldByName('club_name');
      FPl       := Q.FieldByName('played');
      FW        := Q.FieldByName('won');
      FD        := Q.FieldByName('drawn');
      FL        := Q.FieldByName('lost');
      FGF       := Q.FieldByName('goals_for');
      FGA       := Q.FieldByName('goals_against');
      FPts      := Q.FieldByName('points');

      L := nil;
      while not Q.EOF do
      begin
        if (L = nil) or (L.Id <> FLid.AsInteger) then
          L := FindLeagueByIdLinear(ALeagues, FLid.AsInteger);

        if L <> nil then
        begin
          Idx := Length(L.Standings);
          SetLength(L.Standings, Idx + 1);
          L.Standings[Idx].SeasonYear   := SmallInt(FSy.AsInteger);
          L.Standings[Idx].LeagueId     := L.Id;
          L.Standings[Idx].ClubId       := FCid.AsInteger;
          L.Standings[Idx].ClubName     := FClubName.AsString;
          L.Standings[Idx].Played       := Byte(FPl.AsInteger);
          L.Standings[Idx].Won          := Byte(FW.AsInteger);
          L.Standings[Idx].Drawn        := Byte(FD.AsInteger);
          L.Standings[Idx].Lost         := Byte(FL.AsInteger);
          L.Standings[Idx].GoalsFor     := SmallInt(FGF.AsInteger);
          L.Standings[Idx].GoalsAgainst := SmallInt(FGA.AsInteger);
          L.Standings[Idx].Points       := SmallInt(FPts.AsInteger);
          L.Standings[Idx].Rank         := Byte(Idx + 1);
        end;
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;

  for I := 0 to ALeagues.Count - 1 do
    ALeagues[I].SortStandings;
end;

class procedure TRepoLeague.LoadAllLeagues(ALeagues: TLeagueList;
  ASeasonYear: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  FId, FTier, FName, FShort, FRep, FProm, FRel, FTV, FTicket: TField;
  L: TLeague;
begin
  if ALeagues = nil then
    Exit;
  ALeagues.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT id, tier, name, short_name, reputation, promotion_spots, ' +
    'relegation_spots, tv_revenue_annual, base_ticket_price ' +
    'FROM leagues ORDER BY tier ASC;'
  );
  try
    Q.UniDirectional := True;
    Q.Open;
    if not Q.EOF then
    begin
      FId     := Q.FieldByName('id');
      FTier   := Q.FieldByName('tier');
      FName   := Q.FieldByName('name');
      FShort  := Q.FieldByName('short_name');
      FRep    := Q.FieldByName('reputation');
      FProm   := Q.FieldByName('promotion_spots');
      FRel    := Q.FieldByName('relegation_spots');
      FTV     := Q.FieldByName('tv_revenue_annual');
      FTicket := Q.FieldByName('base_ticket_price');

      while not Q.EOF do
      begin
        L := TLeague.Create;
        L.Id              := FId.AsInteger;
        L.Tier            := Byte(FTier.AsInteger);
        L.Name            := FName.AsString;
        L.ShortName       := FShort.AsString;
        L.Reputation      := Byte(FRep.AsInteger);
        L.PromotionSpots  := Byte(FProm.AsInteger);
        L.RelegationSpots := Byte(FRel.AsInteger);
        L.TVRevenueAnnual := FTV.AsLargeInt;
        L.BaseTicketPrice := FTicket.AsInteger;
        L.ApplyDefaultPrizePoolByTier;
        ALeagues.Add(L);
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;

  if ALeagues.Count > 0 then
    LoadStandingsBulk(Conn, ALeagues, ASeasonYear);
end;

class procedure TRepoLeague.LoadStandingsForLeague(ALeague: TLeague;
  ASeasonYear: Integer; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  FCid, FClubName, FPl, FW, FD, FL, FGF, FGA, FPts: TField;
  Idx: Integer;
begin
  if ALeague = nil then
    Exit;
  SetLength(ALeague.Standings, 0);

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT s.club_id, COALESCE(c.name, '''') AS club_name, ' +
    's.played, s.won, s.drawn, s.lost, s.goals_for, s.goals_against, s.points ' +
    'FROM league_standings s ' +
    'LEFT JOIN clubs c ON c.id = s.club_id ' +
    'WHERE s.season_year = :sy AND s.league_id = :lid ' +
    'ORDER BY s.points DESC, (s.goals_for - s.goals_against) DESC, s.goals_for DESC;'
  );
  try
    Q.UniDirectional := True;
    Q.ParamByName('sy').AsInteger := ASeasonYear;
    Q.ParamByName('lid').AsInteger := ALeague.Id;
    Q.Open;
    if not Q.EOF then
    begin
      FCid      := Q.FieldByName('club_id');
      FClubName := Q.FieldByName('club_name');
      FPl       := Q.FieldByName('played');
      FW        := Q.FieldByName('won');
      FD        := Q.FieldByName('drawn');
      FL        := Q.FieldByName('lost');
      FGF       := Q.FieldByName('goals_for');
      FGA       := Q.FieldByName('goals_against');
      FPts      := Q.FieldByName('points');

      while not Q.EOF do
      begin
        Idx := Length(ALeague.Standings);
        SetLength(ALeague.Standings, Idx + 1);
        ALeague.Standings[Idx].SeasonYear   := SmallInt(ASeasonYear);
        ALeague.Standings[Idx].LeagueId     := ALeague.Id;
        ALeague.Standings[Idx].ClubId       := FCid.AsInteger;
        ALeague.Standings[Idx].ClubName     := FClubName.AsString;
        ALeague.Standings[Idx].Played       := Byte(FPl.AsInteger);
        ALeague.Standings[Idx].Won          := Byte(FW.AsInteger);
        ALeague.Standings[Idx].Drawn        := Byte(FD.AsInteger);
        ALeague.Standings[Idx].Lost         := Byte(FL.AsInteger);
        ALeague.Standings[Idx].GoalsFor     := SmallInt(FGF.AsInteger);
        ALeague.Standings[Idx].GoalsAgainst := SmallInt(FGA.AsInteger);
        ALeague.Standings[Idx].Points       := SmallInt(FPts.AsInteger);
        ALeague.Standings[Idx].Rank         := Byte(Idx + 1);
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;

  ALeague.SortStandings;
end;

class procedure TRepoLeague.LoadAllSeasonHistory(AHistory: TSeasonHistoryList;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  FId, FSy, FLid, FChamp, FRup, FTSId, FTSGoals: TField;
  FChampName, FRupName, FTSName: TField;
  H: TSeasonHistory;
begin
  if AHistory = nil then
    Exit;
  AHistory.Clear;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Q := Conn.CreateQuery(
    'SELECT h.id, h.season_year, h.league_id, h.champion_club_id, ' +
    'h.runner_up_club_id, h.top_scorer_player_id, h.top_scorer_goals, ' +
    'COALESCE(c1.name, '''') AS champ_name, ' +
    'COALESCE(c2.name, '''') AS rup_name, ' +
    'COALESCE(p.first_name || '' '' || p.last_name, '''') AS ts_name ' +
    'FROM season_history h ' +
    'LEFT JOIN clubs c1 ON c1.id = h.champion_club_id ' +
    'LEFT JOIN clubs c2 ON c2.id = h.runner_up_club_id ' +
    'LEFT JOIN players p ON p.id = h.top_scorer_player_id ' +
    'ORDER BY h.season_year DESC, h.league_id ASC;'
  );
  try
    Q.UniDirectional := True;
    Q.Open;
    if not Q.EOF then
    begin
      FId        := Q.FieldByName('id');
      FSy        := Q.FieldByName('season_year');
      FLid       := Q.FieldByName('league_id');
      FChamp     := Q.FieldByName('champion_club_id');
      FRup       := Q.FieldByName('runner_up_club_id');
      FTSId      := Q.FieldByName('top_scorer_player_id');
      FTSGoals   := Q.FieldByName('top_scorer_goals');
      FChampName := Q.FieldByName('champ_name');
      FRupName   := Q.FieldByName('rup_name');
      FTSName    := Q.FieldByName('ts_name');

      while not Q.EOF do
      begin
        H := TSeasonHistory.Create;
        H.Id             := FId.AsInteger;
        H.SeasonYear     := SmallInt(FSy.AsInteger);
        H.LeagueId       := FLid.AsInteger;
        H.ChampionClubId := FChamp.AsInteger;
        if FRup.IsNull then
          H.RunnerUpClubId := 0
        else
          H.RunnerUpClubId := FRup.AsInteger;
        if FTSId.IsNull then
          H.TopScorerPlayerId := 0
        else
          H.TopScorerPlayerId := FTSId.AsInteger;
        H.TopScorerGoals := SmallInt(FTSGoals.AsInteger);
        H.ChampionName   := FChampName.AsString;
        H.RunnerUpName   := FRupName.AsString;
        H.TopScorerName  := Trim(FTSName.AsString);
        AHistory.Add(H);
        Q.Next;
      end;
    end;
    Q.Close;
  finally
    Q.Free;
  end;
end;

class procedure TRepoLeague.SaveStandings(ALeague: TLeague; AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  PSy, PLid, PCid, PPl, PW, PD, PL, PGF, PGA, PPts: TParam;
  I: Integer;
begin
  if (ALeague = nil) or (Length(ALeague.Standings) = 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(SQL_UPSERT_STANDING);
    try
      Q.Prepare;
      PSy  := Q.ParamByName('sy');
      PLid := Q.ParamByName('lid');
      PCid := Q.ParamByName('cid');
      PPl  := Q.ParamByName('pl');
      PW   := Q.ParamByName('w');
      PD   := Q.ParamByName('d');
      PL   := Q.ParamByName('l');
      PGF  := Q.ParamByName('gf');
      PGA  := Q.ParamByName('ga');
      PPts := Q.ParamByName('pts');

      for I := 0 to High(ALeague.Standings) do
      begin
        PSy.AsInteger  := ALeague.Standings[I].SeasonYear;
        PLid.AsInteger := ALeague.Standings[I].LeagueId;
        PCid.AsInteger := ALeague.Standings[I].ClubId;
        PPl.AsInteger  := ALeague.Standings[I].Played;
        PW.AsInteger   := ALeague.Standings[I].Won;
        PD.AsInteger   := ALeague.Standings[I].Drawn;
        PL.AsInteger   := ALeague.Standings[I].Lost;
        PGF.AsInteger  := ALeague.Standings[I].GoalsFor;
        PGA.AsInteger  := ALeague.Standings[I].GoalsAgainst;
        PPts.AsInteger := ALeague.Standings[I].Points;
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

class procedure TRepoLeague.SaveAllStandings(ALeagues: TLeagueList;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
  PSy, PLid, PCid, PPl, PW, PD, PL, PGF, PGA, PPts: TParam;
  LIdx, I: Integer;
  L: TLeague;
begin
  if (ALeagues = nil) or (ALeagues.Count = 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    Q := Conn.CreateQuery(SQL_UPSERT_STANDING);
    try
      Q.Prepare;
      PSy  := Q.ParamByName('sy');
      PLid := Q.ParamByName('lid');
      PCid := Q.ParamByName('cid');
      PPl  := Q.ParamByName('pl');
      PW   := Q.ParamByName('w');
      PD   := Q.ParamByName('d');
      PL   := Q.ParamByName('l');
      PGF  := Q.ParamByName('gf');
      PGA  := Q.ParamByName('ga');
      PPts := Q.ParamByName('pts');

      for LIdx := 0 to ALeagues.Count - 1 do
      begin
        L := ALeagues[LIdx];
        if L = nil then
          Continue;
        for I := 0 to High(L.Standings) do
        begin
          PSy.AsInteger  := L.Standings[I].SeasonYear;
          PLid.AsInteger := L.Standings[I].LeagueId;
          PCid.AsInteger := L.Standings[I].ClubId;
          PPl.AsInteger  := L.Standings[I].Played;
          PW.AsInteger   := L.Standings[I].Won;
          PD.AsInteger   := L.Standings[I].Drawn;
          PL.AsInteger   := L.Standings[I].Lost;
          PGF.AsInteger  := L.Standings[I].GoalsFor;
          PGA.AsInteger  := L.Standings[I].GoalsAgainst;
          PPts.AsInteger := L.Standings[I].Points;
          Q.ExecSQL;
        end;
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

class procedure TRepoLeague.SaveSeasonHistory(AEntry: TSeasonHistory;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  Q: TSQLQuery;
begin
  if AEntry = nil then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  Conn.BeginTransaction;
  try
    if AEntry.Id <= 0 then
    begin
      Q := Conn.CreateQuery(SQL_INSERT_HISTORY);
      try
        Q.ParamByName('sy').AsInteger    := AEntry.SeasonYear;
        Q.ParamByName('lid').AsInteger   := AEntry.LeagueId;
        Q.ParamByName('champ').AsInteger := AEntry.ChampionClubId;
        if AEntry.RunnerUpClubId > 0 then
          Q.ParamByName('rup').AsInteger := AEntry.RunnerUpClubId
        else
          Q.ParamByName('rup').Clear;
        if AEntry.TopScorerPlayerId > 0 then
          Q.ParamByName('tsid').AsInteger := AEntry.TopScorerPlayerId
        else
          Q.ParamByName('tsid').Clear;
        Q.ParamByName('tsg').AsInteger   := AEntry.TopScorerGoals;
        Q.ExecSQL;
      finally
        Q.Free;
      end;
      AEntry.Id := Integer(Conn.GetLastInsertRowId);
    end
    else
    begin
      Q := Conn.CreateQuery(SQL_UPDATE_HISTORY);
      try
        Q.ParamByName('sy').AsInteger    := AEntry.SeasonYear;
        Q.ParamByName('lid').AsInteger   := AEntry.LeagueId;
        Q.ParamByName('champ').AsInteger := AEntry.ChampionClubId;
        if AEntry.RunnerUpClubId > 0 then
          Q.ParamByName('rup').AsInteger := AEntry.RunnerUpClubId
        else
          Q.ParamByName('rup').Clear;
        if AEntry.TopScorerPlayerId > 0 then
          Q.ParamByName('tsid').AsInteger := AEntry.TopScorerPlayerId
        else
          Q.ParamByName('tsid').Clear;
        Q.ParamByName('tsg').AsInteger   := AEntry.TopScorerGoals;
        Q.ParamByName('id').AsInteger    := AEntry.Id;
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

class procedure TRepoLeague.SaveAllSeasonHistory(AHistory: TSeasonHistoryList;
  AConn: TDBConnection);
var
  Conn: TDBConnection;
  QIns, QUpd: TSQLQuery;
  ISy, ILid, IChamp, IRup, ITSId, ITSG: TParam;
  USy, ULid, UChamp, URup, UTSId, UTSG, UId: TParam;
  I: Integer;
  H: TSeasonHistory;
begin
  if (AHistory = nil) or (AHistory.Count = 0) then
    Exit;

  Conn := ResolveConn(AConn);
  if (Conn = nil) or (not Conn.IsConnected) then
    Exit;

  QIns := nil;
  QUpd := nil;
  ISy := nil; ILid := nil; IChamp := nil; IRup := nil; ITSId := nil; ITSG := nil;
  USy := nil; ULid := nil; UChamp := nil; URup := nil; UTSId := nil; UTSG := nil; UId := nil;

  Conn.BeginTransaction;
  try
    try
      for I := 0 to AHistory.Count - 1 do
      begin
        H := AHistory[I];
        if H = nil then
          Continue;

        if H.Id <= 0 then
        begin
          if QIns = nil then
          begin
            QIns := Conn.CreateQuery(SQL_INSERT_HISTORY);
            QIns.Prepare;
            ISy    := QIns.ParamByName('sy');
            ILid   := QIns.ParamByName('lid');
            IChamp := QIns.ParamByName('champ');
            IRup   := QIns.ParamByName('rup');
            ITSId  := QIns.ParamByName('tsid');
            ITSG   := QIns.ParamByName('tsg');
          end;

          ISy.AsInteger    := H.SeasonYear;
          ILid.AsInteger   := H.LeagueId;
          IChamp.AsInteger := H.ChampionClubId;
          if H.RunnerUpClubId > 0 then
            IRup.AsInteger := H.RunnerUpClubId
          else
            IRup.Clear;
          if H.TopScorerPlayerId > 0 then
            ITSId.AsInteger := H.TopScorerPlayerId
          else
            ITSId.Clear;
          ITSG.AsInteger   := H.TopScorerGoals;
          QIns.ExecSQL;
          H.Id := Integer(Conn.GetLastInsertRowId);
        end
        else
        begin
          if QUpd = nil then
          begin
            QUpd := Conn.CreateQuery(SQL_UPDATE_HISTORY);
            QUpd.Prepare;
            USy    := QUpd.ParamByName('sy');
            ULid   := QUpd.ParamByName('lid');
            UChamp := QUpd.ParamByName('champ');
            URup   := QUpd.ParamByName('rup');
            UTSId  := QUpd.ParamByName('tsid');
            UTSG   := QUpd.ParamByName('tsg');
            UId    := QUpd.ParamByName('id');
          end;

          USy.AsInteger    := H.SeasonYear;
          ULid.AsInteger   := H.LeagueId;
          UChamp.AsInteger := H.ChampionClubId;
          if H.RunnerUpClubId > 0 then
            URup.AsInteger := H.RunnerUpClubId
          else
            URup.Clear;
          if H.TopScorerPlayerId > 0 then
            UTSId.AsInteger := H.TopScorerPlayerId
          else
            UTSId.Clear;
          UTSG.AsInteger   := H.TopScorerGoals;
          UId.AsInteger    := H.Id;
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

end.

