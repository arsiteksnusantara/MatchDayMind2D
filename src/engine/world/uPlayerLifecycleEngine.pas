unit uPlayerLifecycleEngine;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelClub, uModelInbox,
  uGameState;

type
  { Stack-allocated summary of annual player lifecycle turnover }
  TSeasonLifecycleSummary = record
    PlayersAged: Integer;
    PlayersRetired: Integer;
    ContractsExpired: Integer;
    AIContractsRenewed: Integer;
    YouthGenerated: Integer;

    procedure Clear; inline;
  end;

  { High-efficiency Player Lifecycle, Youth Academy Intake, Contract & Valuation Engine.
    Handles annual aging, retirements, contract expiries/renewals, market value updates,
    and zero-I/O procedural youth academy generation. }
  TPlayerLifecycleEngine = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class function RandUnit: Double; inline;
    class function PickUnusedShirtNumber(AClub: TClub): Byte;
    class function PickNeededPosition(AClub: TClub): TPlayerPosition;
    class function ClampAttr(AVal: Integer): Byte; inline;
    class procedure GenerateYouthAttributes(APlayer: TPlayer;
      APos: TPlayerPosition; AAcademyLvl, AClubRep: Byte);
    class procedure RemovePlayerFromClubTactics(AClub: TClub; APlayerId: Integer);
    class procedure NotifyUserInbox(AState: TGameState; AClub: TClub;
      ACategory: TInboxCategory; const ASender, ASubject, ABody: string;
      ARequiresAction: Boolean = False; AActionType: TInboxActionType = iaNone;
      AActionRefId: Integer = 0);
  public
    // Valuation & Wage Estimation
    class function CalcMarketValue(APlayer: TPlayer; ASeasonYear: Integer): Integer;
    class function CalcFairWeeklyWage(APlayer: TPlayer): Integer;
    class procedure RecalculateAllMarketValues(AState: TGameState = nil);

    // Youth Academy Intake & Promotion
    class function GenerateYouthPlayer(AClub: TClub; ASeasonYear: Integer;
      ATargetPos: TPlayerPosition; AIsForcedPos: Boolean = False): TPlayer;
    class function GenerateClubYouthIntake(AClub: TClub; ASeasonYear: Integer;
      ACount: Byte = 0; AState: TGameState = nil): Integer;
    class function PromoteAcademyPlayer(APlayer: TPlayer; AClub: TClub;
      AState: TGameState = nil): Boolean;

    // Contracts & Releases
    class function RenewPlayerContract(APlayer: TPlayer; AClub: TClub;
      ANewWageWeekly: Integer; ANewEndYear: SmallInt;
      AState: TGameState = nil): Boolean;
    class procedure ReleasePlayerToFreeAgents(APlayer: TPlayer; AClub: TClub;
      AState: TGameState = nil);
    class procedure NotifyExpiringContracts(AState: TGameState = nil);

    // Annual Season Rollover (Aging, Retirements, Expiries, Youth Intake, Stat Reset)
    class procedure ResetSeasonPlayerStats(AState: TGameState = nil);
    class function ProcessSeasonRollover(ANewSeasonYear: Integer;
      AState: TGameState = nil): TSeasonLifecycleSummary;
  end;

implementation

const
  FIRST_NAMES: array[0..39] of string = (
    'Liam', 'Noah', 'Lucas', 'Mateo', 'Leo', 'Hugo', 'Daniel', 'Marco',
    'Julian', 'Gabriel', 'Samuel', 'Adrian', 'Oliver', 'Jack', 'Harry', 'George',
    'Rizky', 'Budi', 'Arif', 'Dimas', 'Fajar', 'Bagas', 'Ilham', 'Reza',
    'Enzo', 'Theo', 'Luka', 'Filip', 'Niklas', 'Felix', 'Diego', 'Carlos',
    'Kaito', 'Haruto', 'Min-Jae', 'Tariq', 'Youssef', 'Kofi', 'Sadio', 'Moussa'
  );

  LAST_NAMES: array[0..39] of string = (
    'Silva', 'Santos', 'Costa', 'Pereira', 'Gomez', 'Ruiz', 'Torres', 'Morales',
    'Rossi', 'Conti', 'Bianchi', 'Moretti', 'Weber', 'Keller', 'Bauer', 'Fischer',
    'Smith', 'Walker', 'Bennett', 'Turner', 'Ward', 'Brooks', 'Hayes', 'Foster',
    'Pratama', 'Saputra', 'Wijaya', 'Hidayat', 'Santoso', 'Kurniawan', 'Nugroho', 'Maulana',
    'Moreau', 'Laurent', 'Dubois', 'Kowalski', 'Novak', 'Petrov', 'Tanaka', 'Diallo'
  );

  NATIONALITIES: array[0..15] of string = (
    'ENG', 'ESP', 'ITA', 'GER', 'FRA', 'BRA', 'ARG', 'POR',
    'NED', 'IDN', 'JPN', 'KOR', 'CRO', 'COL', 'SEN', 'MAR'
  );

  MAX_AI_SQUAD_SIZE = 28;
  MIN_AI_SQUAD_SIZE = 20;

{ TSeasonLifecycleSummary }

procedure TSeasonLifecycleSummary.Clear;
begin
  PlayersAged := 0;
  PlayersRetired := 0;
  ContractsExpired := 0;
  AIContractsRenewed := 0;
  YouthGenerated := 0;
end;

{ TPlayerLifecycleEngine }

class function TPlayerLifecycleEngine.ResolveState(
  AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

class function TPlayerLifecycleEngine.RandUnit: Double;
begin
  Result := GameRNG.RandRangeInt(0, 10000) * 0.0001;
end;

class function TPlayerLifecycleEngine.ClampAttr(AVal: Integer): Byte;
begin
  Result := Byte(ClampInt(AVal, 1, 20));
end;

class function TPlayerLifecycleEngine.PickUnusedShirtNumber(AClub: TClub): Byte;
var
  Used: array[1..99] of Boolean;
  I: Integer;
  Num: Byte;
begin
  if AClub = nil then
    Exit(Byte(GameRNG.RandRangeInt(1, 99)));

  FillChar(Used, SizeOf(Used), 0);
  for I := 0 to AClub.Squad.Count - 1 do
  begin
    Num := AClub.Squad[I].ShirtNumber;
    if (Num >= 1) and (Num <= 99) then
      Used[Num] := True;
  end;

  // Prefer youth/squad numbers 24..49 first, then scan 1..99
  for I := 24 to 49 do
    if not Used[I] then
      Exit(Byte(I));

  for I := 1 to 99 do
    if not Used[I] then
      Exit(Byte(I));

  Result := 99;
end;

class function TPlayerLifecycleEngine.PickNeededPosition(
  AClub: TClub): TPlayerPosition;
var
  GKCount, DefCount, MidCount, FwdCount, I, OrdPos: Integer;
  PosCount: Integer;
begin
  PosCount := Ord(High(TPlayerPosition)) - Ord(Low(TPlayerPosition)) + 1;
  if (AClub = nil) or (AClub.Squad.Count = 0) then
    Exit(TPlayerPosition(GameRNG.RandRangeInt(Ord(Low(TPlayerPosition)), Ord(High(TPlayerPosition)))));

  GKCount := 0;
  DefCount := 0;
  MidCount := 0;
  FwdCount := 0;

  for I := 0 to AClub.Squad.Count - 1 do
  begin
    if AClub.Squad[I].IsRetired then
      Continue;
    if AClub.Squad[I].Position = posGK then
      Inc(GKCount)
    else
    begin
      OrdPos := Ord(AClub.Squad[I].Position);
      if OrdPos <= 4 then
        Inc(DefCount)
      else if OrdPos >= 10 then
        Inc(FwdCount)
      else
        Inc(MidCount);
    end;
  end;

  if (GKCount < 2) and (RandUnit < 0.55) then
    Exit(posGK);

  if (DefCount <= MidCount) and (DefCount <= FwdCount) and (PosCount > 4) then
    Exit(TPlayerPosition(GameRNG.RandRangeInt(1, Min(4, Ord(High(TPlayerPosition))))));

  if (FwdCount <= MidCount) and (Ord(High(TPlayerPosition)) >= 10) then
    Exit(TPlayerPosition(GameRNG.RandRangeInt(10, Ord(High(TPlayerPosition)))));

  if Ord(High(TPlayerPosition)) >= 9 then
    Result := TPlayerPosition(GameRNG.RandRangeInt(5, 9))
  else
    Result := TPlayerPosition(GameRNG.RandRangeInt(Ord(Low(TPlayerPosition)), Ord(High(TPlayerPosition))));
end;

class procedure TPlayerLifecycleEngine.GenerateYouthAttributes(APlayer: TPlayer;
  APos: TPlayerPosition; AAcademyLvl, AClubRep: Byte);
var
  BaseSkill, Variance, OrdPos: Integer;
  function RollAttr(ABonus: Integer): Byte; inline;
  begin
    Result := ClampAttr(BaseSkill + ABonus + GameRNG.RandRangeInt(-Variance, Variance));
  end;
begin
  // Youth starting skill scales gently with Academy Level (1..5) and Club Reputation
  BaseSkill := 6 + (ClampInt(AAcademyLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL) - 1) +
               (AClubRep div 35);
  BaseSkill := ClampInt(BaseSkill, 5, 13);
  Variance := 2;

  // Baseline physical & mental traits
  APlayer.Attr.Pace          := RollAttr(1);
  APlayer.Attr.Stamina       := RollAttr(0);
  APlayer.Attr.Strength      := RollAttr(-1);
  APlayer.Attr.Composure     := RollAttr(-1);
  APlayer.Attr.Teamwork      := RollAttr(0);
  APlayer.Attr.Determination := ClampAttr(BaseSkill + GameRNG.RandRangeInt(-2, 4));

  if APos = posGK then
  begin
    APlayer.Attr.Reflexes    := RollAttr(3);
    APlayer.Attr.Positioning := RollAttr(2);
    APlayer.Attr.Passing     := RollAttr(0);
    APlayer.Attr.Vision      := RollAttr(-1);
    APlayer.Attr.Tackling    := RollAttr(-3);
    APlayer.Attr.Dribbling   := RollAttr(-4);
    APlayer.Attr.Finishing   := RollAttr(-5);
  end
  else
  begin
    APlayer.Attr.Reflexes := ClampAttr(GameRNG.RandRangeInt(1, 3));
    OrdPos := Ord(APos);

    if OrdPos <= 4 then
    begin
      // Defenders
      APlayer.Attr.Tackling    := RollAttr(3);
      APlayer.Attr.Positioning := RollAttr(2);
      APlayer.Attr.Strength    := RollAttr(1);
      APlayer.Attr.Passing     := RollAttr(0);
      APlayer.Attr.Vision      := RollAttr(-1);
      APlayer.Attr.Dribbling   := RollAttr(-1);
      APlayer.Attr.Finishing   := RollAttr(-3);
    end
    else if OrdPos >= 10 then
    begin
      // Forwards
      APlayer.Attr.Finishing   := RollAttr(3);
      APlayer.Attr.Dribbling   := RollAttr(2);
      APlayer.Attr.Pace        := RollAttr(2);
      APlayer.Attr.Positioning := RollAttr(1);
      APlayer.Attr.Passing     := RollAttr(0);
      APlayer.Attr.Vision      := RollAttr(0);
      APlayer.Attr.Tackling    := RollAttr(-3);
    end
    else
    begin
      // Midfielders
      APlayer.Attr.Passing     := RollAttr(3);
      APlayer.Attr.Vision      := RollAttr(2);
      APlayer.Attr.Stamina     := RollAttr(2);
      APlayer.Attr.Dribbling   := RollAttr(1);
      APlayer.Attr.Tackling    := RollAttr(0);
      APlayer.Attr.Positioning := RollAttr(1);
      APlayer.Attr.Finishing   := RollAttr(0);
    end;
  end;
end;

class procedure TPlayerLifecycleEngine.RemovePlayerFromClubTactics(
  AClub: TClub; APlayerId: Integer);
var
  I: Integer;
begin
  if (AClub = nil) or (AClub.Tactics = nil) or (APlayerId <= 0) then
    Exit;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
    if AClub.Tactics.Slots[I].PlayerId = APlayerId then
      AClub.Tactics.Slots[I].PlayerId := 0;
end;

class procedure TPlayerLifecycleEngine.NotifyUserInbox(AState: TGameState;
  AClub: TClub; ACategory: TInboxCategory; const ASender, ASubject,
  ABody: string; ARequiresAction: Boolean; AActionType: TInboxActionType;
  AActionRefId: Integer);
var
  Msg: TInboxMessage;
begin
  if (AState = nil) or (AClub = nil) or (not AClub.IsUserClub) then
    Exit;

  Msg := TInboxMessage.CreateMessage(
    AClub.Id,
    AState.GetCurrentDateISO,
    ACategory,
    ASender,
    ASubject,
    ABody,
    ARequiresAction,
    AActionType,
    AActionRefId
  );
  AState.AddInboxMessage(Msg);
end;

class function TPlayerLifecycleEngine.CalcMarketValue(APlayer: TPlayer;
  ASeasonYear: Integer): Integer;
var
  Ovr, Pot, Age, YearsLeft: Integer;
  BaseVal, AgeMult, PotMult, ContractMult: Double;
begin
  if (APlayer = nil) or APlayer.IsRetired then
    Exit(0);

  Ovr := APlayer.GetOverallRating;
  Pot := Max(Ovr, Integer(APlayer.Potential));
  Age := APlayer.Age;

  // Exponential curve: 50 OVR ~ 120k, 70 OVR ~ 2.2M, 85 OVR ~ 22M
  BaseVal := Power(Max(1.0, (Ovr - 30.0) / 10.0), 3.15) * 42000.0;

  // Age curve: peaks 22..27, depreciates sharply after 30
  if Age <= 20 then
    AgeMult := 1.18
  else if Age <= 26 then
    AgeMult := 1.25
  else if Age <= 29 then
    AgeMult := 1.00
  else if Age <= 32 then
    AgeMult := 0.65 - ((Age - 30) * 0.14)
  else
    AgeMult := Max(0.08, 0.30 - ((Age - 33) * 0.06));

  // Potential upside premium for young players
  if (Age <= 23) and (Pot > Ovr) then
    PotMult := 1.0 + ((Pot - Ovr) * 0.045)
  else
    PotMult := 1.0;

  // Contract leverage factor
  if APlayer.ClubId <= 0 then
    ContractMult := 0.55
  else
  begin
    YearsLeft := APlayer.ContractEndYear - ASeasonYear;
    if YearsLeft <= 0 then
      ContractMult := 0.50
    else if YearsLeft = 1 then
      ContractMult := 0.78
    else if YearsLeft >= 3 then
      ContractMult := 1.12
    else
      ContractMult := 1.00;
  end;

  Result := Round((BaseVal * AgeMult * PotMult * ContractMult) / 1000.0) * 1000;
  if Result < 5000 then
    Result := 5000;
end;

class function TPlayerLifecycleEngine.CalcFairWeeklyWage(
  APlayer: TPlayer): Integer;
var
  Ovr: Integer;
  RawWage: Double;
begin
  if APlayer = nil then
    Exit(500);

  Ovr := APlayer.GetOverallRating;
  RawWage := Power(Max(1.0, (Ovr - 32.0) / 10.0), 2.75) * 420.0;

  if APlayer.IsAcademy then
    RawWage := RawWage * 0.45
  else if APlayer.Age >= 33 then
    RawWage := RawWage * 0.80;

  Result := Round(RawWage / 50.0) * 50;
  if Result < 250 then
    Result := 250;
end;

class procedure TPlayerLifecycleEngine.RecalculateAllMarketValues(
  AState: TGameState);
var
  State: TGameState;
  I: Integer;
  P: TPlayer;
begin
  State := ResolveState(AState);
  if State = nil then
    Exit;

  for I := 0 to State.Players.Count - 1 do
  begin
    P := State.Players[I];
    if (P <> nil) and (not P.IsRetired) then
      P.MarketValue := CalcMarketValue(P, State.SeasonYear);
  end;
end;

class function TPlayerLifecycleEngine.GenerateYouthPlayer(AClub: TClub;
  ASeasonYear: Integer; ATargetPos: TPlayerPosition;
  AIsForcedPos: Boolean): TPlayer;
var
  Pos: TPlayerPosition;
  AcadLvl, ClubRep: Byte;
  Ovr, PotFloor, PotCeil: Integer;
begin
  Result := TPlayer.Create;
  Result.Id := 0; // Auto-assigned by SQLite on save

  if AClub <> nil then
  begin
    Result.ClubId := AClub.Id;
    AcadLvl := Byte(ClampInt(AClub.AcademyFacilityLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL));
    ClubRep := AClub.Reputation;
  end
  else
  begin
    Result.ClubId := 0;
    AcadLvl := 1;
    ClubRep := 40;
  end;

  if AIsForcedPos then
    Pos := ATargetPos
  else
    Pos := PickNeededPosition(AClub);

  Result.FirstName   := FIRST_NAMES[GameRNG.RandRangeInt(0, High(FIRST_NAMES))];
  Result.LastName    := LAST_NAMES[GameRNG.RandRangeInt(0, High(LAST_NAMES))];
  Result.Nationality := NATIONALITIES[GameRNG.RandRangeInt(0, High(NATIONALITIES))];
  Result.Age         := Byte(GameRNG.RandRangeInt(16, 18));
  Result.Position    := Pos;
  Result.SetSecondaryPosFromStr('');
  Result.ShirtNumber := PickUnusedShirtNumber(AClub);
  Result.SquadRole   := StrToSquadRole('YOUTH');

  GenerateYouthAttributes(Result, Pos, AcadLvl, ClubRep);
  Ovr := Result.GetOverallRating;

  // Potential ceiling scales strongly with Youth Academy facility level (rare wonderkid roll)
  PotFloor := Max(Ovr + 6, 52 + (AcadLvl * 5));
  PotCeil  := Min(95, 66 + (AcadLvl * 6) + (ClubRep div 20));
  if RandUnit < (0.03 * AcadLvl) then
    PotCeil := Min(98, PotCeil + 8);
  Result.Potential := Byte(ClampInt(GameRNG.RandRangeInt(PotFloor, Max(PotFloor, PotCeil)), Ovr, 99));

  Result.ContractEndYear   := SmallInt(ASeasonYear + GameRNG.RandRangeInt(2, 4));
  Result.IsAcademy         := True;
  Result.IsTransferListed  := False;
  Result.IsRetired         := False;
  Result.Condition         := 100.0;
  Result.Morale            := Byte(GameRNG.RandRangeInt(68, 85));
  Result.MatchSharpness    := 65;
  Result.FormLast5         := '';
  Result.AvgRatingSeason   := 0.0;
  Result.AppearancesSeason := 0;
  Result.GoalsSeason       := 0;
  Result.AssistsSeason     := 0;
  Result.YellowCardsSeason := 0;
  Result.RedCardsSeason    := 0;
  Result.SuspensionMatches := 0;
  Result.InjuryDays        := 0;
  Result.InjuryType        := '';
  Result.WageWeekly        := CalcFairWeeklyWage(Result);
  Result.MarketValue       := CalcMarketValue(Result, ASeasonYear);

  if (AClub <> nil) and AClub.IsUserClub then
    Result.ScoutedLevel := 1
  else
    Result.ScoutedLevel := 0;
end;

class function TPlayerLifecycleEngine.GenerateClubYouthIntake(AClub: TClub;
  ASeasonYear: Integer; ACount: Byte; AState: TGameState): Integer;
var
  State: TGameState;
  TargetCount, I: Integer;
  P: TPlayer;
  NamesList: string;
begin
  Result := 0;
  if AClub = nil then
    Exit;

  State := ResolveState(AState);
  if ACount > 0 then
    TargetCount := ACount
  else
    TargetCount := 1 + (ClampInt(AClub.AcademyFacilityLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL) div 2);

  // Prevent AI squads from bloating beyond cap
  if (not AClub.IsUserClub) and (AClub.Squad.Count >= MAX_AI_SQUAD_SIZE) then
    Exit(0);

  NamesList := '';
  for I := 1 to TargetCount do
  begin
    P := GenerateYouthPlayer(AClub, ASeasonYear, posGK, False);
    if State <> nil then
      State.Players.Add(P);
    AClub.Squad.Add(P);
    Inc(Result);

    if AClub.IsUserClub then
    begin
      if NamesList <> '' then
        NamesList := NamesList + LineEnding;
      NamesList := NamesList + '- ' + P.GetFullName + ' (' + PosToStr(P.Position) +
                   ', Age ' + IntToStr(P.Age) + ', OVR ' + IntToStr(P.GetOverallRating) +
                   ', POT ' + IntToStr(P.Potential) + ')';
    end;
  end;

  if AClub.IsUserClub and (State <> nil) and (Result > 0) then
    NotifyUserInbox(
      State, AClub, icAcademy,
      'Head of Youth Development',
      'Annual Youth Academy Intake (' + IntToStr(Result) + ' Graduates)',
      'The following academy prospects have joined the club for the new season:' +
      LineEnding + NamesList
    );

  if (State <> nil) and (Result > 0) then
    State.MarkDirty;
end;

class function TPlayerLifecycleEngine.PromoteAcademyPlayer(APlayer: TPlayer;
  AClub: TClub; AState: TGameState): Boolean;
var
  State: TGameState;
begin
  if (APlayer = nil) or (AClub = nil) or (APlayer.ClubId <> AClub.Id) or
     (not APlayer.IsAcademy) then
    Exit(False);

  APlayer.IsAcademy := False;
  APlayer.SquadRole := StrToSquadRole('ROTATION');
  APlayer.Morale := Byte(ClampInt(Integer(APlayer.Morale) + 10, 0, 100));
  APlayer.WageWeekly := Max(APlayer.WageWeekly, CalcFairWeeklyWage(APlayer));

  State := ResolveState(AState);
  if State <> nil then
    State.MarkDirty;

  Result := True;
end;

class function TPlayerLifecycleEngine.RenewPlayerContract(APlayer: TPlayer;
  AClub: TClub; ANewWageWeekly: Integer; ANewEndYear: SmallInt;
  AState: TGameState): Boolean;
var
  State: TGameState;
begin
  if (APlayer = nil) or (AClub = nil) or (APlayer.ClubId <> AClub.Id) or
     (ANewWageWeekly < 250) then
    Exit(False);

  State := ResolveState(AState);
  if (State <> nil) and (ANewEndYear <= State.SeasonYear) then
    Exit(False);

  APlayer.WageWeekly      := ANewWageWeekly;
  APlayer.ContractEndYear := ANewEndYear;
  APlayer.Morale          := Byte(ClampInt(Integer(APlayer.Morale) + 8, 0, 100));
  if State <> nil then
  begin
    APlayer.MarketValue := CalcMarketValue(APlayer, State.SeasonYear);
    State.MarkDirty;
  end;

  Result := True;
end;

class procedure TPlayerLifecycleEngine.ReleasePlayerToFreeAgents(
  APlayer: TPlayer; AClub: TClub; AState: TGameState);
var
  State: TGameState;
  Idx: Integer;
begin
  if APlayer = nil then
    Exit;

  if AClub <> nil then
  begin
    RemovePlayerFromClubTactics(AClub, APlayer.Id);
    Idx := AClub.Squad.IndexOf(APlayer);
    if Idx >= 0 then
      AClub.Squad.Delete(Idx);
  end;

  APlayer.ClubId           := 0;
  APlayer.IsTransferListed := False;
  APlayer.IsAcademy        := False;
  APlayer.Morale           := Byte(ClampInt(Integer(APlayer.Morale) - 8, 0, 100));

  State := ResolveState(AState);
  if State <> nil then
  begin
    APlayer.MarketValue := CalcMarketValue(APlayer, State.SeasonYear);
    State.MarkDirty;
  end;
end;

class procedure TPlayerLifecycleEngine.NotifyExpiringContracts(
  AState: TGameState);
var
  State: TGameState;
  UserClub: TClub;
  I, ExpiringCount: Integer;
  P: TPlayer;
  Lines: string;
begin
  State := ResolveState(AState);
  if State = nil then
    Exit;

  UserClub := State.GetUserClub;
  if UserClub = nil then
    Exit;

  ExpiringCount := 0;
  Lines := '';
  for I := 0 to UserClub.Squad.Count - 1 do
  begin
    P := UserClub.Squad[I];
    if (P <> nil) and (not P.IsRetired) and (P.ContractEndYear <= State.SeasonYear) then
    begin
      Inc(ExpiringCount);
      if Lines <> '' then
        Lines := Lines + LineEnding;
      Lines := Lines + '- ' + P.GetFullName + ' (' + PosToStr(P.Position) +
               ', Wage: ' + IntToStr(P.WageWeekly) + '/wk)';
    end;
  end;

  if ExpiringCount > 0 then
    NotifyUserInbox(
      State, UserClub, icBoard,
      'Club Secretary',
      'Expiring Contracts Warning (' + IntToStr(ExpiringCount) + ' Players)',
      'The following players have contracts expiring at the end of the season:' +
      LineEnding + Lines,
      True, iaContract, 0
    );
end;

class procedure TPlayerLifecycleEngine.ResetSeasonPlayerStats(
  AState: TGameState);
var
  State: TGameState;
  I: Integer;
  P: TPlayer;
begin
  State := ResolveState(AState);
  if State = nil then
    Exit;

  for I := 0 to State.Players.Count - 1 do
  begin
    P := State.Players[I];
    if (P = nil) or P.IsRetired then
      Continue;

    P.AppearancesSeason := 0;
    P.GoalsSeason       := 0;
    P.AssistsSeason     := 0;
    P.YellowCardsSeason := 0;
    P.RedCardsSeason    := 0;
    P.AvgRatingSeason   := 0.0;
    P.FormLast5         := '';
    P.Condition         := 100.0;
    P.MatchSharpness    := 70;
    if P.SuspensionMatches > 1 then
      P.SuspensionMatches := 1;
  end;
end;

class function TPlayerLifecycleEngine.ProcessSeasonRollover(
  ANewSeasonYear: Integer; AState: TGameState): TSeasonLifecycleSummary;
var
  State: TGameState;
  I, PrevSeason: Integer;
  P: TPlayer;
  C: TClub;
  RetireProb: Double;
  RetireAge, MaxAge, FairWage: Integer;
  ShouldRetire, ShouldRenew: Boolean;
begin
  Result.Clear;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  PrevSeason := ANewSeasonYear - 1;

  // 1. Age all active players, process retirements, and resolve expired contracts
  for I := 0 to State.Players.Count - 1 do
  begin
    P := State.Players[I];
    if (P = nil) or P.IsRetired then
      Continue;

    Inc(P.Age);
    Inc(Result.PlayersAged);

    // Auto-graduate older academy players (age 20+)
    if P.IsAcademy and (P.Age >= 20) then
      P.IsAcademy := False;

    C := nil;
    if P.ClubId > 0 then
      C := State.FindClubById(P.ClubId);

    // Retirement evaluation (Goalkeepers enjoy slightly longer careers)
    if P.Position = posGK then
    begin
      RetireAge := 36;
      MaxAge := 42;
    end
    else
    begin
      RetireAge := 34;
      MaxAge := 40;
    end;

    ShouldRetire := False;
    if P.Age >= MaxAge then
      ShouldRetire := True
    else if P.Age >= RetireAge then
    begin
      RetireProb := 0.14 + ((P.Age - RetireAge) * 0.14);
      if P.ClubId <= 0 then
        RetireProb := RetireProb + 0.25;
      if P.AppearancesSeason <= 3 then
        RetireProb := RetireProb + 0.12;
      ShouldRetire := RandUnit < ClampFloat(RetireProb, 0.10, 0.92);
    end;

    if ShouldRetire then
    begin
      if C <> nil then
      begin
        RemovePlayerFromClubTactics(C, P.Id);
        if C.IsUserClub then
          NotifyUserInbox(
            State, C, icGeneral,
            'Club Secretary',
            'Player Retirement: ' + P.GetFullName,
            P.GetFullName + ' (Age ' + IntToStr(P.Age) +
            ') has officially announced retirement from professional football.'
          );
      end;

      P.IsRetired        := True;
      P.ClubId           := 0;
      P.WageWeekly       := 0;
      P.MarketValue      := 0;
      P.IsTransferListed := False;
      P.IsAcademy        := False;
      Inc(Result.PlayersRetired);
      Continue;
    end;

    // Contract expiry evaluation
    if (C <> nil) and (P.ContractEndYear <= PrevSeason) then
    begin
      if C.IsUserClub then
      begin
        // User did not renew before rollover -> player leaves on a free transfer
        NotifyUserInbox(
          State, C, icTransfer,
          'Club Secretary',
          'Contract Expired: ' + P.GetFullName,
          P.GetFullName + '''s contract has expired and the player has left the club as a free agent.'
        );
        RemovePlayerFromClubTactics(C, P.Id);
        P.ClubId := 0;
        P.IsTransferListed := False;
        P.IsAcademy := False;
        Inc(Result.ContractsExpired);
      end
      else
      begin
        // AI club renewal logic: renew if squad needs depth or player is valuable & affordable
        FairWage := CalcFairWeeklyWage(P);
        ShouldRenew := (C.Squad.Count <= MIN_AI_SQUAD_SIZE) or
                       ((P.GetOverallRating >= (48 + (C.Reputation div 4))) and
                        (P.Age <= 33) and
                        ((C.GetTotalWeeklyWages - P.WageWeekly + FairWage) <= C.WageBudgetWeekly));

        if ShouldRenew then
        begin
          P.WageWeekly := FairWage;
          P.ContractEndYear := SmallInt(ANewSeasonYear + GameRNG.RandRangeInt(1, 3));
          Inc(Result.AIContractsRenewed);
        end
        else
        begin
          RemovePlayerFromClubTactics(C, P.Id);
          P.ClubId := 0;
          P.IsTransferListed := False;
          P.IsAcademy := False;
          Inc(Result.ContractsExpired);
        end;
      end;
    end;

    // Update market value for the new season
    P.MarketValue := CalcMarketValue(P, ANewSeasonYear);
  end;

  // Rebuild club squad pointers cleanly before youth intake
  State.RebuildIndexes;

  // 2. Generate annual Youth Academy intake for every club
  for I := 0 to State.Clubs.Count - 1 do
    Inc(Result.YouthGenerated,
      GenerateClubYouthIntake(State.Clubs[I], ANewSeasonYear, 0, State));

  // 3. Reset seasonal player statistics & fitness for the new campaign
  ResetSeasonPlayerStats(State);

  State.RebuildIndexes;
  State.MarkDirty;
end;

end.

