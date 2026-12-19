unit uModelPlayer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fgl,
  uAppConstants, uGameTypes, uMathRNG;

type
  { Compact value-type attribute container (13 core attributes, 1..20 scale) }
  TPlayerAttributes = record
    // Technical
    Finishing: Byte;
    Passing: Byte;
    Dribbling: Byte;
    Tackling: Byte;
    Reflexes: Byte;
    // Mental
    Vision: Byte;
    Positioning: Byte;
    Composure: Byte;
    Teamwork: Byte;
    Determination: Byte;
    // Physical
    Pace: Byte;
    Stamina: Byte;
    Strength: Byte;
  end;

  { Core Player Entity aligned with SQLite `players` table }
  TPlayer = class
  public
    // Identity & Contract
    Id: Integer;
    ClubId: Integer;                    // 0 = Free Agent
    FirstName: string;
    LastName: string;
    Nationality: string;
    Age: Byte;
    Position: TPlayerPosition;
    HasSecondaryPos: Boolean;
    SecondaryPosition: TPlayerPosition;
    ShirtNumber: Byte;
    SquadRole: TSquadRole;
    WageWeekly: Integer;
    ContractEndYear: SmallInt;
    MarketValue: Integer;
    Potential: Byte;                    // 1..99

    // 13 Core Attributes (1..20)
    Attr: TPlayerAttributes;

    // Dynamic Status
    Condition: Single;                  // 0.0 .. 100.0
    Morale: Byte;                       // 0 .. 100
    MatchSharpness: Byte;               // 0 .. 100
    FormLast5: string;                  // 5-char ring e.g. 'WWDLW'
    AvgRatingSeason: Single;
    AppearancesSeason: SmallInt;
    GoalsSeason: SmallInt;
    AssistsSeason: SmallInt;
    YellowCardsSeason: Byte;
    RedCardsSeason: Byte;
    SuspensionMatches: Byte;
    InjuryDays: SmallInt;
    InjuryType: string;

    // Flags & Scouting
    IsTransferListed: Boolean;
    IsAcademy: Boolean;
    IsRetired: Boolean;
    ScoutedLevel: Byte;                 // 0 = Fog of War, 1 = Fully Scouted

    constructor Create;

    // Display Helpers
    function GetFullName: string; inline;
    function GetShortName: string;
    function GetSecondaryPosStr: string;
    function GetPositionGroup: TPositionGroup; inline;

    // Evaluation & Match Readiness Helpers
    function GetOverallRating: Byte;
    function GetPositionSuitability(ATargetPos: TPlayerPosition): Double;
    function IsInjured: Boolean; inline;
    function IsSuspended: Boolean; inline;
    function IsAvailableForMatch: Boolean; inline;
    function IsFreeAgent: Boolean; inline;
    function GetContractYearsLeft(ACurrentSeasonYear: Integer): Integer; inline;

    // Scouting Fog-of-War Display Helper (e.g. '11-15' if unscouted, '14' if scouted)
    function FormatAttributeForUI(AValue: Byte; AIsUserClubPlayer: Boolean): string;

    // Dynamic State Mutators
    procedure SetSecondaryPosFromStr(const S: string);
    procedure ApplyConditionDelta(ADelta: Single); inline;
    procedure ApplyMoraleDelta(ADelta: Integer); inline;
    procedure PushFormResult(AResultChar: Char);
    procedure RecordMatchPerformance(ARating: Single; AGoals, AAssists, AYellows, AReds: Byte; AIsRated: Boolean);
    procedure ResetSeasonStats;
  end;

  { Owning container for player instances }
  TPlayerList = specialize TFPGObjectList<TPlayer>;

  { Lightweight non-owning slice for sorting/filtering without extra allocations }
  TPlayerArray = array of TPlayer;

implementation

{ TPlayer }

constructor TPlayer.Create;
begin
  inherited Create;
  Id := 0;
  ClubId := 0;
  Nationality := 'ENG';
  Age := 20;
  Position := posCM;
  HasSecondaryPos := False;
  SecondaryPosition := posCM;
  ShirtNumber := 0;
  SquadRole := srRotation;
  WageWeekly := 1000;
  ContractEndYear := 2028;
  MarketValue := 200000;
  Potential := 65;

  FillChar(Attr, SizeOf(Attr), 10);
  Attr.Reflexes := 4;

  Condition := 95.0;
  Morale := 70;
  MatchSharpness := 75;
  FormLast5 := '-----';
  AvgRatingSeason := 0.0;
  AppearancesSeason := 0;
  GoalsSeason := 0;
  AssistsSeason := 0;
  YellowCardsSeason := 0;
  RedCardsSeason := 0;
  SuspensionMatches := 0;
  InjuryDays := 0;
  InjuryType := '';
  IsTransferListed := False;
  IsAcademy := False;
  IsRetired := False;
  ScoutedLevel := 0;
end;

function TPlayer.GetFullName: string;
begin
  Result := FirstName + ' ' + LastName;
end;

function TPlayer.GetShortName: string;
begin
  if Length(FirstName) > 0 then
    Result := FirstName[1] + '. ' + LastName
  else
    Result := LastName;
end;

function TPlayer.GetSecondaryPosStr: string;
begin
  if HasSecondaryPos then
    Result := PosToStr(SecondaryPosition)
  else
    Result := '';
end;

function TPlayer.GetPositionGroup: TPositionGroup;
begin
  Result := uGameTypes.GetPositionGroup(Position);
end;

function TPlayer.GetOverallRating: Byte;
var
  Score: Double;
begin
  // Position-weighted average of 1..20 attributes scaled to 1..99
  case Position of
    posGK:
      Score := (Attr.Reflexes * 0.34) + (Attr.Positioning * 0.22) +
               (Attr.Composure * 0.14) + (Attr.Passing * 0.10) +
               (Attr.Strength * 0.10) + (Attr.Vision * 0.10);
    posCB:
      Score := (Attr.Tackling * 0.26) + (Attr.Positioning * 0.22) +
               (Attr.Strength * 0.18) + (Attr.Composure * 0.10) +
               (Attr.Pace * 0.10) + (Attr.Passing * 0.07) + (Attr.Teamwork * 0.07);
    posLB, posRB:
      Score := (Attr.Tackling * 0.20) + (Attr.Pace * 0.18) +
               (Attr.Stamina * 0.16) + (Attr.Positioning * 0.14) +
               (Attr.Passing * 0.12) + (Attr.Dribbling * 0.10) + (Attr.Teamwork * 0.10);
    posDM:
      Score := (Attr.Tackling * 0.22) + (Attr.Positioning * 0.18) +
               (Attr.Stamina * 0.14) + (Attr.Passing * 0.14) +
               (Attr.Teamwork * 0.12) + (Attr.Strength * 0.10) + (Attr.Vision * 0.10);
    posCM:
      Score := (Attr.Passing * 0.20) + (Attr.Vision * 0.16) +
               (Attr.Stamina * 0.15) + (Attr.Teamwork * 0.13) +
               (Attr.Dribbling * 0.12) + (Attr.Tackling * 0.12) + (Attr.Positioning * 0.12);
    posLM, posRM, posLW, posRW:
      Score := (Attr.Pace * 0.22) + (Attr.Dribbling * 0.22) +
               (Attr.Passing * 0.14) + (Attr.Finishing * 0.14) +
               (Attr.Stamina * 0.10) + (Attr.Vision * 0.10) + (Attr.Composure * 0.08);
    posAM:
      Score := (Attr.Vision * 0.22) + (Attr.Passing * 0.22) +
               (Attr.Dribbling * 0.18) + (Attr.Finishing * 0.14) +
               (Attr.Composure * 0.12) + (Attr.Teamwork * 0.12);
    posST:
      Score := (Attr.Finishing * 0.28) + (Attr.Positioning * 0.18) +
               (Attr.Composure * 0.16) + (Attr.Pace * 0.14) +
               (Attr.Dribbling * 0.12) + (Attr.Strength * 0.12);
  else
    Score := 10.0;
  end;

  Result := Byte(ClampInt(Round(Score * 5.0), 1, 99));
end;

function TPlayer.GetPositionSuitability(ATargetPos: TPlayerPosition): Double;
var
  MyGroup, TargetGroup: TPositionGroup;
begin
  if Position = ATargetPos then
    Exit(1.00);

  if HasSecondaryPos and (SecondaryPosition = ATargetPos) then
    Exit(0.90);

  MyGroup := uGameTypes.GetPositionGroup(Position);
  TargetGroup := uGameTypes.GetPositionGroup(ATargetPos);

  // Goalkeeper mismatch incurs heavy penalty
  if (MyGroup = pgGK) or (TargetGroup = pgGK) then
    Exit(0.25);

  if MyGroup = TargetGroup then
    Exit(0.78);

  // Adjacent outfield lines (DEF <-> MID or MID <-> FWD)
  if Abs(Ord(MyGroup) - Ord(TargetGroup)) = 1 then
    Exit(0.62);

  // Distant outfield lines (DEF <-> FWD)
  Result := 0.45;
end;

function TPlayer.IsInjured: Boolean;
begin
  Result := InjuryDays > 0;
end;

function TPlayer.IsSuspended: Boolean;
begin
  Result := SuspensionMatches > 0;
end;

function TPlayer.IsAvailableForMatch: Boolean;
begin
  Result := (not IsRetired) and (InjuryDays <= 0) and (SuspensionMatches = 0);
end;

function TPlayer.IsFreeAgent: Boolean;
begin
  Result := ClubId <= 0;
end;

function TPlayer.GetContractYearsLeft(ACurrentSeasonYear: Integer): Integer;
begin
  Result := ContractEndYear - ACurrentSeasonYear;
  if Result < 0 then
    Result := 0;
end;

function TPlayer.FormatAttributeForUI(AValue: Byte; AIsUserClubPlayer: Boolean): string;
var
  LowBound, HighBound, Shift: Integer;
begin
  if AIsUserClubPlayer or (ScoutedLevel > 0) then
    Exit(IntToStr(AValue));

  // Deterministic Fog-of-War range (±2..3) seeded by Player Id so UI does not flicker
  Shift := (Id + AValue) mod 3;
  LowBound := ClampInt(Integer(AValue) - 2 - Shift, ATTR_MIN, ATTR_MAX);
  HighBound := ClampInt(Integer(AValue) + 3 - Shift, ATTR_MIN, ATTR_MAX);
  if LowBound >= HighBound then
    Result := IntToStr(AValue)
  else
    Result := IntToStr(LowBound) + '-' + IntToStr(HighBound);
end;

procedure TPlayer.SetSecondaryPosFromStr(const S: string);
var
  Trimmed: string;
begin
  Trimmed := Trim(S);
  if Trimmed = '' then
  begin
    HasSecondaryPos := False;
    SecondaryPosition := Position;
  end
  else
  begin
    HasSecondaryPos := True;
    SecondaryPosition := StrToPos(Trimmed);
  end;
end;

procedure TPlayer.ApplyConditionDelta(ADelta: Single);
begin
  Condition := ClampSingle(Condition + ADelta, 0.0, 100.0);
end;

procedure TPlayer.ApplyMoraleDelta(ADelta: Integer);
begin
  Morale := Byte(ClampInt(Integer(Morale) + ADelta, MORALE_MIN, MORALE_MAX));
end;

procedure TPlayer.PushFormResult(AResultChar: Char);
var
  Len: Integer;
begin
  Len := Length(FormLast5);
  if Len < 5 then
    FormLast5 := StringOfChar('-', 5 - Len) + FormLast5;
  // Shift left and append latest match result ('W', 'D', 'L')
  FormLast5 := Copy(FormLast5, 2, 4) + UpCase(AResultChar);
end;

procedure TPlayer.RecordMatchPerformance(ARating: Single; AGoals, AAssists,
  AYellows, AReds: Byte; AIsRated: Boolean);
var
  PrevTotal: Double;
begin
  Inc(GoalsSeason, AGoals);
  Inc(AssistsSeason, AAssists);
  Inc(YellowCardsSeason, AYellows);
  Inc(RedCardsSeason, AReds);

  if AIsRated then
  begin
    PrevTotal := AvgRatingSeason * AppearancesSeason;
    Inc(AppearancesSeason);
    AvgRatingSeason := Single((PrevTotal + ARating) / AppearancesSeason);
  end
  else
    Inc(AppearancesSeason);

  // Automatic yellow-card accumulation suspension check
  if (AYellows > 0) and (YellowCardsSeason > 0) and
     ((YellowCardsSeason mod YELLOW_CARDS_FOR_BAN) = 0) then
    Inc(SuspensionMatches, 1);

  // Red card suspension
  if AReds > 0 then
    Inc(SuspensionMatches, RED_CARD_BAN_MATCHES);
end;

procedure TPlayer.ResetSeasonStats;
begin
  AvgRatingSeason := 0.0;
  AppearancesSeason := 0;
  GoalsSeason := 0;
  AssistsSeason := 0;
  YellowCardsSeason := 0;
  RedCardsSeason := 0;
  FormLast5 := '-----';
end;

end.

