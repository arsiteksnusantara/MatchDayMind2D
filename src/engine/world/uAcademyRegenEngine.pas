unit uAcademyRegenEngine;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelClub, uModelInbox,
  uGameState, uPlayerLifecycleEngine;

type
  { Quality ceiling classification for newly generated academy regens }
  TRegenTier = (
    rtProspect,
    rtRotation,
    rtHotProspect,
    rtWonderkid
  );

  { Stack-allocated per-club annual academy intake summary }
  TAcademyIntakeReport = record
    ClubId: Integer;
    GeneratedCount: Byte;
    WonderkidCount: Byte;
    BestProspectId: Integer;
    BestProspectName: string;
    BestProspectPotential: Byte;
    BestProspectPos: TPlayerPosition;

    procedure Clear; inline;
  end;

  { Stack-allocated global annual regen & academy turnover summary }
  TWorldRegenSummary = record
    ClubAcademyRegens: Integer;
    FreeAgentRegens: Integer;
    AutoPromotedCount: Integer;
    AutoReleasedCount: Integer;
    WonderkidsSpawned: Integer;

    procedure Clear; inline;
  end;

  { High-efficiency Academy Regen & Youth Pipeline Engine.
    Generates regionalized regens, wonderkids, retired-player pool replacements,
    and manages AI academy promotions/releases with minimal heap allocations. }
  TAcademyRegenEngine = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class function RandUnit: Double; inline;
    class function ClampAttr(AVal: Integer): Byte; inline;

    class function PickNationality(AClub: TClub): string;
    class procedure PickRegionalName(const ANat: string; out AFirst, ALast: string);
    class function PickUnusedShirtNumber(AClub: TClub): Byte;
    class function PickGapPosition(AClub: TClub): TPlayerPosition;
    class function RollRegenTier(AAcademyLvl, AClubRep: Byte): TRegenTier;
    class procedure ApplyPositionAttributes(APlayer: TPlayer;
      APos: TPlayerPosition; ABaseSkill, AVariance: Integer);
    class procedure AssignSecondaryPosition(APlayer: TPlayer);
    class procedure NotifyUserIntake(AState: TGameState; AClub: TClub;
      const AReport: TAcademyIntakeReport; const ADetails: string);
  public
    // Probability & Evaluation Helpers
    class function CalcWonderkidChance(AAcademyLvl, AClubRep: Byte): Double; inline;
    class function CalcProspectReadiness(APlayer: TPlayer): Byte; inline;

    // Single Regen Creation
    class function CreateRegenPlayer(AClub: TClub; ASeasonYear: Integer;
      ATargetPos: TPlayerPosition; AForcePos: Boolean = False;
      AForceTier: Boolean = False; AForcedTier: TRegenTier = rtProspect): TPlayer;

    { Spawns a young regen preserving the world's positional & potential balance
      when a veteran retires (new identity, age 16..18, scaled potential). }
    class function SpawnReplacementRegen(ARetiredPlayer: TPlayer;
      ATargetClub: TClub; ASeasonYear: Integer;
      AState: TGameState = nil): TPlayer;

    // Club & World Annual Pipelines
    class function RunClubAnnualIntake(AClub: TClub; ASeasonYear: Integer;
      AState: TGameState = nil): TAcademyIntakeReport;
    class procedure ManageAIAcademySquad(AClub: TClub;
      out APromoted, AReleased: Integer; AState: TGameState = nil);
    class function ReplenishFreeAgentPool(AMinFreeAgents: Integer;
      ASeasonYear: Integer; AState: TGameState = nil): Integer;
    class function ProcessAnnualWorldRegens(ANewSeasonYear: Integer;
      AState: TGameState = nil): TWorldRegenSummary;
  end;

implementation

const
  MAX_AI_ACADEMY_SIZE = 7;
  MAX_AI_TOTAL_SQUAD  = 29;
  DEFAULT_MIN_FREE_AGENTS = 45;

  // Regional Name Pools (0: Western Europe, 1: Iberian/LatAm, 2: SE Asia/IDN, 3: Global/East)
  NAT_CODES: array[0..15] of string = (
    'ENG', 'FRA', 'GER', 'NED',
    'ESP', 'POR', 'BRA', 'ARG',
    'IDN', 'IDN', 'JPN', 'KOR',
    'ITA', 'CRO', 'SEN', 'COL'
  );

  FN_EURO: array[0..15] of string = (
    'Liam', 'Oliver', 'Jack', 'Harry', 'Theo', 'Hugo', 'Lucas', 'Nathan',
    'Niklas', 'Felix', 'Julian', 'Lukas', 'Daan', 'Sem', 'Bram', 'Noah'
  );
  LN_EURO: array[0..15] of string = (
    'Smith', 'Walker', 'Bennett', 'Turner', 'Moreau', 'Laurent', 'Dubois', 'Bernard',
    'Weber', 'Keller', 'Bauer', 'Fischer', 'De Vries', 'Bakker', 'Jansen', 'Visser'
  );

  FN_LATIN: array[0..15] of string = (
    'Mateo', 'Diego', 'Carlos', 'Javier', 'Pablo', 'Alvaro', 'Gabriel', 'Rafael',
    'Thiago', 'Matheus', 'Bruno', 'Enzo', 'Lautaro', 'Tomas', 'Diogo', 'Joao'
  );
  LN_LATIN: array[0..15] of string = (
    'Silva', 'Santos', 'Costa', 'Pereira', 'Gomez', 'Ruiz', 'Torres', 'Morales',
    'Fernandez', 'Navarro', 'Rojas', 'Mendoza', 'Oliveira', 'Ferreira', 'Almeida', 'Cardoso'
  );

  FN_IDN: array[0..15] of string = (
    'Rizky', 'Budi', 'Arif', 'Dimas', 'Fajar', 'Bagas', 'Ilham', 'Reza',
    'Bayu', 'Aditya', 'Galih', 'Raka', 'Farhan', 'Hendra', 'Yoga', 'Iqbal'
  );
  LN_IDN: array[0..15] of string = (
    'Pratama', 'Saputra', 'Wijaya', 'Hidayat', 'Santoso', 'Kurniawan', 'Nugroho', 'Maulana',
    'Setiawan', 'Wibowo', 'Permana', 'Ramadhan', 'Firmansyah', 'Putra', 'Kusuma', 'Hakim'
  );

  FN_GLOBAL: array[0..15] of string = (
    'Marco', 'Matteo', 'Lorenzo', 'Luka', 'Filip', 'Ivan', 'Kaito', 'Haruto',
    'Ren', 'Min-Jae', 'Ji-Hoon', 'Sadio', 'Moussa', 'Ibrahima', 'Youssef', 'Tariq'
  );
  LN_GLOBAL: array[0..15] of string = (
    'Rossi', 'Conti', 'Bianchi', 'Moretti', 'Kovacic', 'Novak', 'Horvat', 'Tanaka',
    'Sato', 'Takahashi', 'Kim', 'Park', 'Diallo', 'Ndiaye', 'Traore', 'Benali'
  );

{ TAcademyIntakeReport }

procedure TAcademyIntakeReport.Clear;
begin
  ClubId := 0;
  GeneratedCount := 0;
  WonderkidCount := 0;
  BestProspectId := 0;
  BestProspectName := '';
  BestProspectPotential := 0;
  BestProspectPos := posGK;
end;

{ TWorldRegenSummary }

procedure TWorldRegenSummary.Clear;
begin
  ClubAcademyRegens := 0;
  FreeAgentRegens := 0;
  AutoPromotedCount := 0;
  AutoReleasedCount := 0;
  WonderkidsSpawned := 0;
end;

{ TAcademyRegenEngine }

class function TAcademyRegenEngine.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

class function TAcademyRegenEngine.RandUnit: Double;
begin
  Result := GameRNG.RandRangeInt(0, 10000) * 0.0001;
end;

class function TAcademyRegenEngine.ClampAttr(AVal: Integer): Byte;
begin
  Result := Byte(ClampInt(AVal, 1, 20));
end;

class function TAcademyRegenEngine.PickNationality(AClub: TClub): string;
var
  I, SampleIdx: Integer;
begin
  // 65% chance to inherit nationality from an existing squad member (local academy feel)
  if (AClub <> nil) and (AClub.Squad.Count > 0) and (RandUnit < 0.65) then
  begin
    SampleIdx := GameRNG.RandRangeInt(0, AClub.Squad.Count - 1);
    for I := 0 to 3 do
    begin
      if (AClub.Squad[SampleIdx] <> nil) and (AClub.Squad[SampleIdx].Nationality <> '') then
        Exit(AClub.Squad[SampleIdx].Nationality);
      SampleIdx := (SampleIdx + 1) mod AClub.Squad.Count;
    end;
  end;

  Result := NAT_CODES[GameRNG.RandRangeInt(0, High(NAT_CODES))];
end;

class procedure TAcademyRegenEngine.PickRegionalName(const ANat: string;
  out AFirst, ALast: string);
var
  N: string;
begin
  N := UpperCase(Trim(ANat));
  if (N = 'IDN') or (N = 'MAS') or (N = 'SGP') then
  begin
    AFirst := FN_IDN[GameRNG.RandRangeInt(0, High(FN_IDN))];
    ALast  := LN_IDN[GameRNG.RandRangeInt(0, High(LN_IDN))];
  end
  else if (N = 'ESP') or (N = 'POR') or (N = 'BRA') or (N = 'ARG') or (N = 'COL') then
  begin
    AFirst := FN_LATIN[GameRNG.RandRangeInt(0, High(FN_LATIN))];
    ALast  := LN_LATIN[GameRNG.RandRangeInt(0, High(LN_LATIN))];
  end
  else if (N = 'ENG') or (N = 'FRA') or (N = 'GER') or (N = 'NED') then
  begin
    AFirst := FN_EURO[GameRNG.RandRangeInt(0, High(FN_EURO))];
    ALast  := LN_EURO[GameRNG.RandRangeInt(0, High(LN_EURO))];
  end
  else
  begin
    AFirst := FN_GLOBAL[GameRNG.RandRangeInt(0, High(FN_GLOBAL))];
    ALast  := LN_GLOBAL[GameRNG.RandRangeInt(0, High(LN_GLOBAL))];
  end;
end;

class function TAcademyRegenEngine.PickUnusedShirtNumber(AClub: TClub): Byte;
var
  Used: array[1..99] of Boolean;
  I: Integer;
  Num: Byte;
begin
  if AClub = nil then
    Exit(Byte(GameRNG.RandRangeInt(20, 99)));

  FillChar(Used, SizeOf(Used), 0);
  for I := 0 to AClub.Squad.Count - 1 do
  begin
    Num := AClub.Squad[I].ShirtNumber;
    if (Num >= 1) and (Num <= 99) then
      Used[Num] := True;
  end;

  for I := 30 to 69 do
    if not Used[I] then
      Exit(Byte(I));

  for I := 1 to 99 do
    if not Used[I] then
      Exit(Byte(I));

  Result := 99;
end;

class function TAcademyRegenEngine.PickGapPosition(AClub: TClub): TPlayerPosition;
var
  GKCount, DefCount, MidCount, FwdCount, I, OrdPos, MaxPos: Integer;
  P: TPlayer;
begin
  MaxPos := Ord(High(TPlayerPosition));
  if (AClub = nil) or (AClub.Squad.Count = 0) then
    Exit(TPlayerPosition(GameRNG.RandRangeInt(Ord(Low(TPlayerPosition)), MaxPos)));

  GKCount := 0;
  DefCount := 0;
  MidCount := 0;
  FwdCount := 0;

  for I := 0 to AClub.Squad.Count - 1 do
  begin
    P := AClub.Squad[I];
    if (P = nil) or P.IsRetired then
      Continue;
    if P.Position = posGK then
      Inc(GKCount)
    else
    begin
      OrdPos := Ord(P.Position);
      if OrdPos <= 4 then
        Inc(DefCount)
      else if OrdPos >= 10 then
        Inc(FwdCount)
      else
        Inc(MidCount);
    end;
  end;

  if (GKCount < 2) and (RandUnit < 0.60) then
    Exit(posGK);

  if (DefCount <= MidCount) and (DefCount <= FwdCount) and (MaxPos >= 4) then
    Exit(TPlayerPosition(GameRNG.RandRangeInt(1, 4)));

  if (FwdCount <= MidCount) and (MaxPos >= 10) then
    Exit(TPlayerPosition(GameRNG.RandRangeInt(10, MaxPos)));

  if MaxPos >= 9 then
    Result := TPlayerPosition(GameRNG.RandRangeInt(5, 9))
  else
    Result := TPlayerPosition(GameRNG.RandRangeInt(Ord(Low(TPlayerPosition)), MaxPos));
end;

class function TAcademyRegenEngine.CalcWonderkidChance(AAcademyLvl,
  AClubRep: Byte): Double;
var
  Lvl: Integer;
begin
  Lvl := ClampInt(AAcademyLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL);
  // Scales from ~1.5% (Lvl 1, low rep) up to ~14% (Lvl 5, elite rep)
  Result := ClampFloat(0.01 + ((Lvl - 1) * 0.022) + (AClubRep * 0.00045), 0.01, 0.16);
end;

class function TAcademyRegenEngine.RollRegenTier(AAcademyLvl,
  AClubRep: Byte): TRegenTier;
var
  Roll, WKProb, HotProb, RotProb: Double;
begin
  WKProb  := CalcWonderkidChance(AAcademyLvl, AClubRep);
  HotProb := ClampFloat(0.10 + (AAcademyLvl * 0.045), 0.12, 0.34);
  RotProb := 0.34;

  Roll := RandUnit;
  if Roll < WKProb then
    Result := rtWonderkid
  else if Roll < (WKProb + HotProb) then
    Result := rtHotProspect
  else if Roll < (WKProb + HotProb + RotProb) then
    Result := rtRotation
  else
    Result := rtProspect;
end;

class procedure TAcademyRegenEngine.ApplyPositionAttributes(APlayer: TPlayer;
  APos: TPlayerPosition; ABaseSkill, AVariance: Integer);
var
  OrdPos: Integer;
  function R(ABonus: Integer): Byte; inline;
  begin
    Result := ClampAttr(ABaseSkill + ABonus + GameRNG.RandRangeInt(-AVariance, AVariance));
  end;
begin
  APlayer.Attr.Pace          := R(1);
  APlayer.Attr.Stamina       := R(0);
  APlayer.Attr.Strength      := R(-1);
  APlayer.Attr.Composure     := R(-1);
  APlayer.Attr.Teamwork      := R(0);
  APlayer.Attr.Determination := ClampAttr(ABaseSkill + GameRNG.RandRangeInt(-1, 5));

  if APos = posGK then
  begin
    APlayer.Attr.Reflexes    := R(3);
    APlayer.Attr.Positioning := R(2);
    APlayer.Attr.Composure   := R(1);
    APlayer.Attr.Passing     := R(0);
    APlayer.Attr.Vision      := R(-1);
    APlayer.Attr.Tackling    := R(-4);
    APlayer.Attr.Dribbling   := R(-4);
    APlayer.Attr.Finishing   := R(-5);
  end
  else
  begin
    APlayer.Attr.Reflexes := ClampAttr(GameRNG.RandRangeInt(1, 3));
    OrdPos := Ord(APos);

    if OrdPos <= 4 then
    begin
      APlayer.Attr.Tackling    := R(3);
      APlayer.Attr.Positioning := R(2);
      APlayer.Attr.Strength    := R(2);
      APlayer.Attr.Passing     := R(0);
      APlayer.Attr.Vision      := R(-1);
      APlayer.Attr.Dribbling   := R(-1);
      APlayer.Attr.Finishing   := R(-3);
    end
    else if OrdPos >= 10 then
    begin
      APlayer.Attr.Finishing   := R(3);
      APlayer.Attr.Dribbling   := R(2);
      APlayer.Attr.Pace        := R(2);
      APlayer.Attr.Positioning := R(1);
      APlayer.Attr.Composure   := R(1);
      APlayer.Attr.Passing     := R(0);
      APlayer.Attr.Vision      := R(0);
      APlayer.Attr.Tackling    := R(-3);
    end
    else
    begin
      APlayer.Attr.Passing     := R(3);
      APlayer.Attr.Vision      := R(2);
      APlayer.Attr.Stamina     := R(2);
      APlayer.Attr.Dribbling   := R(1);
      APlayer.Attr.Teamwork    := R(1);
      APlayer.Attr.Positioning := R(1);
      APlayer.Attr.Tackling    := R(0);
      APlayer.Attr.Finishing   := R(0);
    end;
  end;
end;

class procedure TAcademyRegenEngine.AssignSecondaryPosition(APlayer: TPlayer);
var
  OrdPos, AltOrd: Integer;
begin
  if (APlayer = nil) or (APlayer.Position = posGK) or (RandUnit >= 0.35) then
  begin
    if APlayer <> nil then
      APlayer.SetSecondaryPosFromStr('');
    Exit;
  end;

  OrdPos := Ord(APlayer.Position);
  if RandUnit < 0.50 then
    AltOrd := OrdPos - 1
  else
    AltOrd := OrdPos + 1;

  AltOrd := ClampInt(AltOrd, 1, Ord(High(TPlayerPosition)));
  if (AltOrd <> OrdPos) and (TPlayerPosition(AltOrd) <> posGK) then
    APlayer.SetSecondaryPosFromStr(PosToStr(TPlayerPosition(AltOrd)))
  else
    APlayer.SetSecondaryPosFromStr('');
end;

class procedure TAcademyRegenEngine.NotifyUserIntake(AState: TGameState;
  AClub: TClub; const AReport: TAcademyIntakeReport; const ADetails: string);
var
  Msg: TInboxMessage;
  Subj: string;
begin
  if (AState = nil) or (AClub = nil) or (not AClub.IsUserClub) or
     (AReport.GeneratedCount = 0) then
    Exit;

  if AReport.WonderkidCount > 0 then
    Subj := 'Youth Intake: Wonderkid Spotted! (' + IntToStr(AReport.GeneratedCount) + ' Prospects)'
  else
    Subj := 'Youth Academy Intake (' + IntToStr(AReport.GeneratedCount) + ' Prospects)';

  Msg := TInboxMessage.CreateMessage(
    AClub.Id,
    AState.GetCurrentDateISO,
    icAcademy,
    'Head of Youth Development',
    Subj,
    'Our annual academy graduation has produced ' + IntToStr(AReport.GeneratedCount) +
    ' new prospects:' + LineEnding + ADetails,
    False,
    iaNone,
    0
  );
  AState.AddInboxMessage(Msg);
end;

class function TAcademyRegenEngine.CalcProspectReadiness(APlayer: TPlayer): Byte;
var
  Ovr, PotGap: Integer;
  Score: Double;
begin
  if APlayer = nil then
    Exit(0);

  Ovr := APlayer.GetOverallRating;
  PotGap := Max(0, Integer(APlayer.Potential) - Ovr);
  Score := (Ovr * 0.95) + ((APlayer.Age - 16) * 6.0) +
           (APlayer.Attr.Determination * 0.70) - (PotGap * 0.25);
  Result := Byte(ClampInt(Round(Score), 0, 100));
end;

class function TAcademyRegenEngine.CreateRegenPlayer(AClub: TClub;
  ASeasonYear: Integer; ATargetPos: TPlayerPosition; AForcePos: Boolean;
  AForceTier: Boolean; AForcedTier: TRegenTier): TPlayer;
var
  AcadLvl, ClubRep: Byte;
  Pos: TPlayerPosition;
  Tier: TRegenTier;
  BaseSkill, Ovr, PotMin, PotMax: Integer;
  FName, LName: string;
begin
  Result := TPlayer.Create;
  Result.Id := 0;

  if AClub <> nil then
  begin
    Result.ClubId := AClub.Id;
    AcadLvl := Byte(ClampInt(AClub.AcademyFacilityLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL));
    ClubRep := AClub.Reputation;
  end
  else
  begin
    Result.ClubId := 0;
    AcadLvl := 2;
    ClubRep := 45;
  end;

  if AForcePos then
    Pos := ATargetPos
  else
    Pos := PickGapPosition(AClub);

  if AForceTier then
    Tier := AForcedTier
  else
    Tier := RollRegenTier(AcadLvl, ClubRep);

  Result.Nationality := PickNationality(AClub);
  PickRegionalName(Result.Nationality, FName, LName);
  Result.FirstName   := FName;
  Result.LastName    := LName;
  Result.Age         := Byte(GameRNG.RandRangeInt(16, 18));
  Result.Position    := Pos;
  Result.ShirtNumber := PickUnusedShirtNumber(AClub);
  Result.SquadRole   := StrToSquadRole('YOUTH');

  case Tier of
    rtWonderkid:
      begin
        BaseSkill := ClampInt(9 + (AcadLvl div 2) + (ClubRep div 40), 9, 14);
        PotMin := 84;
        PotMax := 97;
      end;
    rtHotProspect:
      begin
        BaseSkill := ClampInt(8 + (AcadLvl div 2) + (ClubRep div 45), 8, 12);
        PotMin := 75;
        PotMax := 87;
      end;
    rtRotation:
      begin
        BaseSkill := ClampInt(7 + (AcadLvl div 3) + (ClubRep div 50), 6, 11);
        PotMin := 66;
        PotMax := 78;
      end;
  else
    begin
      BaseSkill := ClampInt(6 + (AcadLvl div 3), 5, 10);
      PotMin := 55;
      PotMax := 69;
    end;
  end;

  ApplyPositionAttributes(Result, Pos, BaseSkill, 2);
  AssignSecondaryPosition(Result);

  Ovr := Result.GetOverallRating;
  Result.Potential := Byte(
    ClampInt(GameRNG.RandRangeInt(Max(Ovr + 5, PotMin), Max(Ovr + 8, PotMax)), Ovr, 99)
  );

  Result.ContractEndYear   := SmallInt(ASeasonYear + GameRNG.RandRangeInt(2, 4));
  Result.IsAcademy         := AClub <> nil;
  Result.IsTransferListed  := False;
  Result.IsRetired         := False;
  Result.Condition         := 100.0;
  Result.Morale            := Byte(GameRNG.RandRangeInt(70, 88));
  Result.MatchSharpness    := 68;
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
  Result.WageWeekly        := TPlayerLifecycleEngine.CalcFairWeeklyWage(Result);
  Result.MarketValue       := TPlayerLifecycleEngine.CalcMarketValue(Result, ASeasonYear);

  if (AClub <> nil) and AClub.IsUserClub then
    Result.ScoutedLevel := 1
  else
    Result.ScoutedLevel := 0;
end;

class function TAcademyRegenEngine.SpawnReplacementRegen(
  ARetiredPlayer: TPlayer; ATargetClub: TClub; ASeasonYear: Integer;
  AState: TGameState): TPlayer;
var
  State: TGameState;
  Tier: TRegenTier;
  TargetPos: TPlayerPosition;
  RefPot: Byte;
begin
  if ARetiredPlayer <> nil then
  begin
    TargetPos := ARetiredPlayer.Position;
    RefPot := Max(ARetiredPlayer.Potential, ARetiredPlayer.GetOverallRating);
  end
  else
  begin
    TargetPos := posGK;
    RefPot := 70;
  end;

  if RefPot >= 85 then
    Tier := rtWonderkid
  else if RefPot >= 76 then
    Tier := rtHotProspect
  else if RefPot >= 66 then
    Tier := rtRotation
  else
    Tier := rtProspect;

  Result := CreateRegenPlayer(
    ATargetClub, ASeasonYear, TargetPos,
    ARetiredPlayer <> nil, True, Tier
  );

  // Preserve nationality 70% of the time for natural world demographics
  if (ARetiredPlayer <> nil) and (ARetiredPlayer.Nationality <> '') and (RandUnit < 0.70) then
  begin
    Result.Nationality := ARetiredPlayer.Nationality;
    PickRegionalName(Result.Nationality, Result.FirstName, Result.LastName);
  end;

  State := ResolveState(AState);
  if State <> nil then
  begin
    State.Players.Add(Result);
    if ATargetClub <> nil then
      ATargetClub.Squad.Add(Result);
    State.MarkDirty;
  end;
end;

class function TAcademyRegenEngine.RunClubAnnualIntake(AClub: TClub;
  ASeasonYear: Integer; AState: TGameState): TAcademyIntakeReport;
var
  State: TGameState;
  AcadCount, TargetCount, I: Integer;
  P: TPlayer;
  Details, TierTag: string;
begin
  Result.Clear;
  if AClub = nil then
    Exit;

  State := ResolveState(AState);
  Result.ClubId := AClub.Id;

  // Count existing academy prospects to prevent unbounded squad growth
  AcadCount := 0;
  for I := 0 to AClub.Squad.Count - 1 do
    if (AClub.Squad[I] <> nil) and AClub.Squad[I].IsAcademy and
       (not AClub.Squad[I].IsRetired) then
      Inc(AcadCount);

  if (not AClub.IsUserClub) and
     ((AcadCount >= MAX_AI_ACADEMY_SIZE) or (AClub.Squad.Count >= MAX_AI_TOTAL_SQUAD)) then
    Exit;

  TargetCount := 1 + (ClampInt(AClub.AcademyFacilityLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL) div 2);
  if (not AClub.IsUserClub) and (AcadCount + TargetCount > MAX_AI_ACADEMY_SIZE) then
    TargetCount := Max(1, MAX_AI_ACADEMY_SIZE - AcadCount);

  Details := '';
  for I := 1 to TargetCount do
  begin
    P := CreateRegenPlayer(AClub, ASeasonYear, posGK, False, False, rtProspect);
    if State <> nil then
      State.Players.Add(P);
    AClub.Squad.Add(P);
    Inc(Result.GeneratedCount);

    if P.Potential >= 84 then
      Inc(Result.WonderkidCount);

    if P.Potential > Result.BestProspectPotential then
    begin
      Result.BestProspectId        := P.Id;
      Result.BestProspectName      := P.GetFullName;
      Result.BestProspectPotential := P.Potential;
      Result.BestProspectPos       := P.Position;
    end;

    if AClub.IsUserClub then
    begin
      if P.Potential >= 84 then
        TierTag := ' [WONDERKID]'
      else if P.Potential >= 75 then
        TierTag := ' [Hot Prospect]'
      else
        TierTag := '';

      if Details <> '' then
        Details := Details + LineEnding;
      Details := Details + '- ' + P.GetFullName + ' (' + PosToStr(P.Position) +
                 ', Age ' + IntToStr(P.Age) + ', OVR ' + IntToStr(P.GetOverallRating) +
                 ', POT ' + IntToStr(P.Potential) + ')' + TierTag;
    end;
  end;

  if AClub.IsUserClub and (State <> nil) and (Result.GeneratedCount > 0) then
    NotifyUserIntake(State, AClub, Result, Details);

  if (State <> nil) and (Result.GeneratedCount > 0) then
    State.MarkDirty;
end;

class procedure TAcademyRegenEngine.ManageAIAcademySquad(AClub: TClub;
  out APromoted, AReleased: Integer; AState: TGameState);
var
  State: TGameState;
  I, Ovr: Integer;
  P: TPlayer;
  ClubThreshold: Integer;
begin
  APromoted := 0;
  AReleased := 0;
  if (AClub = nil) or AClub.IsUserClub then
    Exit;

  State := ResolveState(AState);
  ClubThreshold := 48 + (AClub.Reputation div 4);

  // Iterate backwards because releasing deletes from AClub.Squad
  for I := AClub.Squad.Count - 1 downto 0 do
  begin
    P := AClub.Squad[I];
    if (P = nil) or (not P.IsAcademy) or P.IsRetired then
      Continue;

    Ovr := P.GetOverallRating;
    if (Ovr >= ClubThreshold - 2) or (CalcProspectReadiness(P) >= 68) then
    begin
      if TPlayerLifecycleEngine.PromoteAcademyPlayer(P, AClub, State) then
        Inc(APromoted);
    end
    else if (P.Age >= 19) and (P.Potential < ClubThreshold + 4) then
    begin
      TPlayerLifecycleEngine.ReleasePlayerToFreeAgents(P, AClub, State);
      Inc(AReleased);
    end;
  end;
end;

class function TAcademyRegenEngine.ReplenishFreeAgentPool(
  AMinFreeAgents: Integer; ASeasonYear: Integer; AState: TGameState): Integer;
var
  State: TGameState;
  CurrentFA, Needed, I: Integer;
  P: TPlayer;
begin
  Result := 0;
  State := ResolveState(AState);
  if (State = nil) or (AMinFreeAgents <= 0) then
    Exit;

  CurrentFA := 0;
  for I := 0 to State.Players.Count - 1 do
  begin
    P := State.Players[I];
    if (P <> nil) and (not P.IsRetired) and (P.ClubId <= 0) then
      Inc(CurrentFA);
  end;

  Needed := AMinFreeAgents - CurrentFA;
  if Needed <= 0 then
    Exit;

  for I := 1 to Needed do
  begin
    P := CreateRegenPlayer(nil, ASeasonYear, posGK, False, False, rtProspect);
    P.Age := Byte(GameRNG.RandRangeInt(18, 23));
    P.IsAcademy := False;
    P.MarketValue := TPlayerLifecycleEngine.CalcMarketValue(P, ASeasonYear);
    State.Players.Add(P);
    Inc(Result);
  end;

  State.MarkDirty;
end;

class function TAcademyRegenEngine.ProcessAnnualWorldRegens(
  ANewSeasonYear: Integer; AState: TGameState): TWorldRegenSummary;
var
  State: TGameState;
  I, Prom, Rel: Integer;
  C: TClub;
  Rep: TAcademyIntakeReport;
begin
  Result.Clear;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  for I := 0 to State.Clubs.Count - 1 do
  begin
    C := State.Clubs[I];
    if C = nil then
      Continue;

    if not C.IsUserClub then
    begin
      ManageAIAcademySquad(C, Prom, Rel, State);
      Inc(Result.AutoPromotedCount, Prom);
      Inc(Result.AutoReleasedCount, Rel);
    end;

    Rep := RunClubAnnualIntake(C, ANewSeasonYear, State);
    Inc(Result.ClubAcademyRegens, Rep.GeneratedCount);
    Inc(Result.WonderkidsSpawned, Rep.WonderkidCount);
  end;

  Result.FreeAgentRegens := ReplenishFreeAgentPool(
    DEFAULT_MIN_FREE_AGENTS, ANewSeasonYear, State
  );

  State.RebuildIndexes;
  State.MarkDirty;
end;

end.

