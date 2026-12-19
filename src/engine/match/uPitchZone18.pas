unit uPitchZone18;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG;

const
  PITCH_ZONE_COLS = 3;
  PITCH_ZONE_ROWS = 6;

  // Semantic 18-Zone Landmarks (Attacking Perspective: 1..3 = Own Box, 16..18 = Opp Box)
  ZONE_OWN_BOX_LEFT    = 1;
  ZONE_OWN_BOX_CENTER  = 2;
  ZONE_OWN_BOX_RIGHT   = 3;
  ZONE_KICKOFF         = 8;
  ZONE_14              = 14;   // Central edge of opponent penalty area ("The Hole")
  ZONE_OPP_BOX_LEFT    = 16;
  ZONE_OPP_BOX_CENTER  = 17;
  ZONE_OPP_BOX_RIGHT   = 18;

type
  { Horizontal channel of the 18-zone pitch }
  TPitchLane = (plLeft, plCenter, plRight);

  { Longitudinal band from own goal (pbOwnBox) to opponent goal (pbOppBox) }
  TPitchBand = (pbOwnBox, pbDefense, pbDefMid, pbAttMid, pbFinalThird, pbOppBox);

  { Precomputed static metadata for a single pitch zone (cache-friendly value type) }
  TZoneMeta = record
    Zone: Byte;
    Row: Byte;                 // 0 (Own Box) .. 5 (Opp Box)
    Col: Byte;                 // 0 (Left) .. 2 (Right)
    Lane: TPitchLane;
    Band: TPitchBand;
    CenterX: Single;           // Normalized global pitch X (Home perspective)
    CenterY: Single;           // Normalized global pitch Y (Home attacks 1.0 -> 0.0)
    MinX, MaxX: Single;
    MinY, MaxY: Single;
    DangerWeight: Double;      // Tactical threat multiplier (0.10 .. 1.00)
    ShotModifier: Double;      // Shot conversion modifier (0.00 .. 1.25)
    PassRiskBase: Double;      // Base interception difficulty / risk (0.05 .. 0.35)
    IsWing: Boolean;
    IsPenaltyBox: Boolean;
    IsShootingZone: Boolean;
  end;

  { Fixed-size stack container for O(1) adjacent/target zone queries (zero heap alloc) }
  TZoneNeighborList = record
    Count: Byte;
    Zones: array[0..7] of Byte;
  end;

// =============================================================================
// Core O(1) Coordinate & Perspective Conversions
// =============================================================================
function ClampZone(AZone: Integer): Byte; inline;
function ZoneRow(AZone: Byte): Byte; inline;
function ZoneCol(AZone: Byte): Byte; inline;
function RowColToZone(ARow, ACol: Integer): Byte; inline;

{ 180-degree rotational mirror: converts Home-perspective <-> Away-perspective zone }
function MirrorZone(AZone: Byte): Byte; inline;
function ZoneForSide(AGlobalZone: Byte; ASide: TTeamSide): Byte; inline;

{ Maps normalized 2D pitch coordinates (0..1, 0..1) into Zone 1..18 }
function CoordsToZone(AX, AY: Single; ASide: TTeamSide = tsHome): Byte; inline;

{ Returns normalized global 2D coordinates for a zone's center or jittered interior }
function ZoneToCenterCoords(AAttackZone: Byte; ASide: TTeamSide = tsHome): TPitchPoint; inline;
function ZoneToRandomPoint(AAttackZone: Byte; ASide: TTeamSide = tsHome;
  AMargin: Single = 0.04): TPitchPoint;

// =============================================================================
// Metadata, Geometry & Adjacency Lookups (LUT-backed)
// =============================================================================
function GetZoneMeta(AAttackZone: Byte): TZoneMeta; inline;
function GetZoneDistance(AZoneA, AZoneB: Byte): Single; inline;
function GetZoneGridSteps(AZoneA, AZoneB: Byte): Byte; inline;
function AreZonesAdjacent(AZoneA, AZoneB: Byte): Boolean; inline;
function IsForwardZone(AFromZone, AToZone: Byte): Boolean; inline;
function IsWingZone(AAttackZone: Byte): Boolean; inline;
function IsShootingZone(AAttackZone: Byte): Boolean; inline;
function IsDangerZone(AAttackZone: Byte): Boolean; inline;
function GetZoneDangerWeight(AAttackZone: Byte): Double; inline;
function GetZoneShotModifier(AAttackZone: Byte): Double; inline;
function GetZoneDisplayName(AAttackZone: Byte): string;

// =============================================================================
// Tactical Progression & Zone Control Evaluation
// =============================================================================
function ShiftZone(AAttackZone: Byte; ARowDelta, AColDelta: ShortInt): Byte; inline;
function GetAdjacentZones(AAttackZone: Byte): TZoneNeighborList; inline;
function GetForwardZones(AAttackZone: Byte; AMaxRowStep: Byte = 1): TZoneNeighborList;

{ Evaluates local numerical superiority in AAttackZone by comparing attacking
  density against opposing defensive density in MirrorZone(AAttackZone) plus
  weighted adjacent support. Returns normalized control factor (0.40 .. 1.60). }
function CalcZoneControlFactor(const AAttDensity, ADefDensity: TZoneDensityMap;
  AAttackZone: Byte): Double;

{ Selects the highest-value forward progression zone weighted by danger and control }
function PickBestProgressionZone(AAttackZone: Byte;
  const AAttDensity, ADefDensity: TZoneDensityMap;
  APreferWings, ADirectStyle: Boolean): Byte;

implementation

const
  THIRD_X = 1.0 / 3.0;
  SIXTH_Y = 1.0 / 6.0;

  ZONE_META: array[1..PITCH_ZONE_COUNT] of TZoneMeta = (
    // Row 0: Own Penalty Box (Y: 5/6 .. 1.0)
    (Zone: 1;  Row: 0; Col: 0; Lane: plLeft;   Band: pbOwnBox;
     CenterX: 0.1667; CenterY: 0.9167; MinX: 0.0000; MaxX: 0.3333; MinY: 0.8333; MaxY: 1.0000;
     DangerWeight: 0.10; ShotModifier: 0.00; PassRiskBase: 0.10; IsWing: True;  IsPenaltyBox: True;  IsShootingZone: False),
    (Zone: 2;  Row: 0; Col: 1; Lane: plCenter; Band: pbOwnBox;
     CenterX: 0.5000; CenterY: 0.9167; MinX: 0.3333; MaxX: 0.6667; MinY: 0.8333; MaxY: 1.0000;
     DangerWeight: 0.10; ShotModifier: 0.00; PassRiskBase: 0.08; IsWing: False; IsPenaltyBox: True;  IsShootingZone: False),
    (Zone: 3;  Row: 0; Col: 2; Lane: plRight;  Band: pbOwnBox;
     CenterX: 0.8333; CenterY: 0.9167; MinX: 0.6667; MaxX: 1.0000; MinY: 0.8333; MaxY: 1.0000;
     DangerWeight: 0.10; ShotModifier: 0.00; PassRiskBase: 0.10; IsWing: True;  IsPenaltyBox: True;  IsShootingZone: False),

    // Row 1: Defensive Third (Y: 4/6 .. 5/6)
    (Zone: 4;  Row: 1; Col: 0; Lane: plLeft;   Band: pbDefense;
     CenterX: 0.1667; CenterY: 0.7500; MinX: 0.0000; MaxX: 0.3333; MinY: 0.6667; MaxY: 0.8333;
     DangerWeight: 0.18; ShotModifier: 0.00; PassRiskBase: 0.11; IsWing: True;  IsPenaltyBox: False; IsShootingZone: False),
    (Zone: 5;  Row: 1; Col: 1; Lane: plCenter; Band: pbDefense;
     CenterX: 0.5000; CenterY: 0.7500; MinX: 0.3333; MaxX: 0.6667; MinY: 0.6667; MaxY: 0.8333;
     DangerWeight: 0.20; ShotModifier: 0.00; PassRiskBase: 0.12; IsWing: False; IsPenaltyBox: False; IsShootingZone: False),
    (Zone: 6;  Row: 1; Col: 2; Lane: plRight;  Band: pbDefense;
     CenterX: 0.8333; CenterY: 0.7500; MinX: 0.6667; MaxX: 1.0000; MinY: 0.6667; MaxY: 0.8333;
     DangerWeight: 0.18; ShotModifier: 0.00; PassRiskBase: 0.11; IsWing: True;  IsPenaltyBox: False; IsShootingZone: False),

    // Row 2: Defensive Midfield (Y: 3/6 .. 4/6)
    (Zone: 7;  Row: 2; Col: 0; Lane: plLeft;   Band: pbDefMid;
     CenterX: 0.1667; CenterY: 0.5833; MinX: 0.0000; MaxX: 0.3333; MinY: 0.5000; MaxY: 0.6667;
     DangerWeight: 0.30; ShotModifier: 0.00; PassRiskBase: 0.14; IsWing: True;  IsPenaltyBox: False; IsShootingZone: False),
    (Zone: 8;  Row: 2; Col: 1; Lane: plCenter; Band: pbDefMid;
     CenterX: 0.5000; CenterY: 0.5833; MinX: 0.3333; MaxX: 0.6667; MinY: 0.5000; MaxY: 0.6667;
     DangerWeight: 0.36; ShotModifier: 0.05; PassRiskBase: 0.15; IsWing: False; IsPenaltyBox: False; IsShootingZone: False),
    (Zone: 9;  Row: 2; Col: 2; Lane: plRight;  Band: pbDefMid;
     CenterX: 0.8333; CenterY: 0.5833; MinX: 0.6667; MaxX: 1.0000; MinY: 0.5000; MaxY: 0.6667;
     DangerWeight: 0.30; ShotModifier: 0.00; PassRiskBase: 0.14; IsWing: True;  IsPenaltyBox: False; IsShootingZone: False),

    // Row 3: Attacking Midfield (Y: 2/6 .. 3/6)
    (Zone: 10; Row: 3; Col: 0; Lane: plLeft;   Band: pbAttMid;
     CenterX: 0.1667; CenterY: 0.4167; MinX: 0.0000; MaxX: 0.3333; MinY: 0.3333; MaxY: 0.5000;
     DangerWeight: 0.48; ShotModifier: 0.15; PassRiskBase: 0.18; IsWing: True;  IsPenaltyBox: False; IsShootingZone: False),
    (Zone: 11; Row: 3; Col: 1; Lane: plCenter; Band: pbAttMid;
     CenterX: 0.5000; CenterY: 0.4167; MinX: 0.3333; MaxX: 0.6667; MinY: 0.3333; MaxY: 0.5000;
     DangerWeight: 0.58; ShotModifier: 0.30; PassRiskBase: 0.20; IsWing: False; IsPenaltyBox: False; IsShootingZone: False),
    (Zone: 12; Row: 3; Col: 2; Lane: plRight;  Band: pbAttMid;
     CenterX: 0.8333; CenterY: 0.4167; MinX: 0.6667; MaxX: 1.0000; MinY: 0.3333; MaxY: 0.5000;
     DangerWeight: 0.48; ShotModifier: 0.15; PassRiskBase: 0.18; IsWing: True;  IsPenaltyBox: False; IsShootingZone: False),

    // Row 4: Final Third & Zone 14 (Y: 1/6 .. 2/6)
    (Zone: 13; Row: 4; Col: 0; Lane: plLeft;   Band: pbFinalThird;
     CenterX: 0.1667; CenterY: 0.2500; MinX: 0.0000; MaxX: 0.3333; MinY: 0.1667; MaxY: 0.3333;
     DangerWeight: 0.72; ShotModifier: 0.55; PassRiskBase: 0.24; IsWing: True;  IsPenaltyBox: False; IsShootingZone: True),
    (Zone: 14; Row: 4; Col: 1; Lane: plCenter; Band: pbFinalThird;
     CenterX: 0.5000; CenterY: 0.2500; MinX: 0.3333; MaxX: 0.6667; MinY: 0.1667; MaxY: 0.3333;
     DangerWeight: 0.88; ShotModifier: 0.85; PassRiskBase: 0.28; IsWing: False; IsPenaltyBox: False; IsShootingZone: True),
    (Zone: 15; Row: 4; Col: 2; Lane: plRight;  Band: pbFinalThird;
     CenterX: 0.8333; CenterY: 0.2500; MinX: 0.6667; MaxX: 1.0000; MinY: 0.1667; MaxY: 0.3333;
     DangerWeight: 0.72; ShotModifier: 0.55; PassRiskBase: 0.24; IsWing: True;  IsPenaltyBox: False; IsShootingZone: True),

    // Row 5: Opponent Penalty Box (Y: 0.0 .. 1/6)
    (Zone: 16; Row: 5; Col: 0; Lane: plLeft;   Band: pbOppBox;
     CenterX: 0.1667; CenterY: 0.0833; MinX: 0.0000; MaxX: 0.3333; MinY: 0.0000; MaxY: 0.1667;
     DangerWeight: 0.86; ShotModifier: 0.90; PassRiskBase: 0.30; IsWing: True;  IsPenaltyBox: True;  IsShootingZone: True),
    (Zone: 17; Row: 5; Col: 1; Lane: plCenter; Band: pbOppBox;
     CenterX: 0.5000; CenterY: 0.0833; MinX: 0.3333; MaxX: 0.6667; MinY: 0.0000; MaxY: 0.1667;
     DangerWeight: 1.00; ShotModifier: 1.25; PassRiskBase: 0.34; IsWing: False; IsPenaltyBox: True;  IsShootingZone: True),
    (Zone: 18; Row: 5; Col: 2; Lane: plRight;  Band: pbOppBox;
     CenterX: 0.8333; CenterY: 0.0833; MinX: 0.6667; MaxX: 1.0000; MinY: 0.0000; MaxY: 0.1667;
     DangerWeight: 0.86; ShotModifier: 0.90; PassRiskBase: 0.30; IsWing: True;  IsPenaltyBox: True;  IsShootingZone: True)
  );

  ZONE_NAMES: array[1..PITCH_ZONE_COUNT] of string = (
    'Left Penalty Box',    'Own Penalty Box',     'Right Penalty Box',
    'Left Back',           'Central Defense',     'Right Back',
    'Left Midfield Deep',  'Defensive Midfield',  'Right Midfield Deep',
    'Left Midfield',       'Central Midfield',    'Right Midfield',
    'Left Final Third',    'Zone 14 (Edge of Box)', 'Right Final Third',
    'Left Inside Box',     'Opponent Penalty Area', 'Right Inside Box'
  );

var
  GZoneNeighbors: array[1..PITCH_ZONE_COUNT] of TZoneNeighborList;
  GZoneDistLUT: array[1..PITCH_ZONE_COUNT, 1..PITCH_ZONE_COUNT] of Single;

procedure InitZoneLookupTables;
var
  Z1, Z2, R1, C1, R2, C2, DR, DC: Integer;
  DX, DY: Single;
  Cnt: Byte;
begin
  for Z1 := 1 to PITCH_ZONE_COUNT do
  begin
    R1 := (Z1 - 1) div PITCH_ZONE_COLS;
    C1 := (Z1 - 1) mod PITCH_ZONE_COLS;
    Cnt := 0;

    for Z2 := 1 to PITCH_ZONE_COUNT do
    begin
      DX := ZONE_META[Z1].CenterX - ZONE_META[Z2].CenterX;
      DY := ZONE_META[Z1].CenterY - ZONE_META[Z2].CenterY;
      GZoneDistLUT[Z1, Z2] := Sqrt((DX * DX) + (DY * DY));

      if Z1 <> Z2 then
      begin
        R2 := (Z2 - 1) div PITCH_ZONE_COLS;
        C2 := (Z2 - 1) mod PITCH_ZONE_COLS;
        DR := Abs(R1 - R2);
        DC := Abs(C1 - C2);
        if (DR <= 1) and (DC <= 1) then
        begin
          GZoneNeighbors[Z1].Zones[Cnt] := Byte(Z2);
          Inc(Cnt);
        end;
      end;
    end;
    GZoneNeighbors[Z1].Count := Cnt;
  end;
end;

// =============================================================================
// Core O(1) Coordinate & Perspective Conversions
// =============================================================================
function ClampZone(AZone: Integer): Byte;
begin
  if AZone < 1 then
    Result := 1
  else if AZone > PITCH_ZONE_COUNT then
    Result := PITCH_ZONE_COUNT
  else
    Result := Byte(AZone);
end;

function ZoneRow(AZone: Byte): Byte;
begin
  Result := (ClampZone(AZone) - 1) div PITCH_ZONE_COLS;
end;

function ZoneCol(AZone: Byte): Byte;
begin
  Result := (ClampZone(AZone) - 1) mod PITCH_ZONE_COLS;
end;

function RowColToZone(ARow, ACol: Integer): Byte;
var
  R, C: Integer;
begin
  if ARow < 0 then
    R := 0
  else if ARow >= PITCH_ZONE_ROWS then
    R := PITCH_ZONE_ROWS - 1
  else
    R := ARow;

  if ACol < 0 then
    C := 0
  else if ACol >= PITCH_ZONE_COLS then
    C := PITCH_ZONE_COLS - 1
  else
    C := ACol;

  Result := Byte((R * PITCH_ZONE_COLS) + C + 1);
end;

function MirrorZone(AZone: Byte): Byte;
begin
  Result := Byte((PITCH_ZONE_COUNT + 1) - ClampZone(AZone));
end;

function ZoneForSide(AGlobalZone: Byte; ASide: TTeamSide): Byte;
begin
  if ASide = tsAway then
    Result := MirrorZone(AGlobalZone)
  else
    Result := ClampZone(AGlobalZone);
end;

function CoordsToZone(AX, AY: Single; ASide: TTeamSide): Byte;
var
  X, Y: Single;
  Col, Row: Integer;
  HomeZone: Byte;
begin
  X := Single(ClampFloat(AX, 0.0, 0.9999));
  Y := Single(ClampFloat(AY, 0.0, 0.9999));

  Col := Trunc(X * PITCH_ZONE_COLS);
  Row := (PITCH_ZONE_ROWS - 1) - Trunc(Y * PITCH_ZONE_ROWS);
  HomeZone := Byte((Row * PITCH_ZONE_COLS) + Col + 1);

  if ASide = tsAway then
    Result := MirrorZone(HomeZone)
  else
    Result := HomeZone;
end;

function ZoneToCenterCoords(AAttackZone: Byte; ASide: TTeamSide): TPitchPoint;
var
  GlobalZ: Byte;
begin
  GlobalZ := ZoneForSide(AAttackZone, ASide);
  Result.X := ZONE_META[GlobalZ].CenterX;
  Result.Y := ZONE_META[GlobalZ].CenterY;
  Result.Zone := GlobalZ;
end;

function ZoneToRandomPoint(AAttackZone: Byte; ASide: TTeamSide;
  AMargin: Single): TPitchPoint;
var
  GlobalZ: Byte;
  M: TZoneMeta;
  MinX, MaxX, MinY, MaxY, Rx, Ry: Single;
begin
  GlobalZ := ZoneForSide(AAttackZone, ASide);
  M := ZONE_META[GlobalZ];

  MinX := M.MinX + AMargin;
  MaxX := M.MaxX - AMargin;
  if MinX > MaxX then
  begin
    MinX := M.CenterX;
    MaxX := M.CenterX;
  end;

  MinY := M.MinY + AMargin;
  MaxY := M.MaxY - AMargin;
  if MinY > MaxY then
  begin
    MinY := M.CenterY;
    MaxY := M.CenterY;
  end;

  Rx := Single(GameRNG.RandRangeInt(0, 1000)) * 0.001;
  Ry := Single(GameRNG.RandRangeInt(0, 1000)) * 0.001;

  Result.X := MinX + (Rx * (MaxX - MinX));
  Result.Y := MinY + (Ry * (MaxY - MinY));
  Result.Zone := GlobalZ;
end;

// =============================================================================
// Metadata, Geometry & Adjacency Lookups
// =============================================================================
function GetZoneMeta(AAttackZone: Byte): TZoneMeta;
begin
  Result := ZONE_META[ClampZone(AAttackZone)];
end;

function GetZoneDistance(AZoneA, AZoneB: Byte): Single;
begin
  Result := GZoneDistLUT[ClampZone(AZoneA), ClampZone(AZoneB)];
end;

function GetZoneGridSteps(AZoneA, AZoneB: Byte): Byte;
var
  ZA, ZB: Byte;
  DR, DC: Integer;
begin
  ZA := ClampZone(AZoneA);
  ZB := ClampZone(AZoneB);
  DR := Abs(Integer(ZONE_META[ZA].Row) - Integer(ZONE_META[ZB].Row));
  DC := Abs(Integer(ZONE_META[ZA].Col) - Integer(ZONE_META[ZB].Col));
  if DR > DC then
    Result := Byte(DR)
  else
    Result := Byte(DC);
end;

function AreZonesAdjacent(AZoneA, AZoneB: Byte): Boolean;
begin
  Result := (AZoneA <> AZoneB) and (GetZoneGridSteps(AZoneA, AZoneB) = 1);
end;

function IsForwardZone(AFromZone, AToZone: Byte): Boolean;
begin
  Result := ZONE_META[ClampZone(AToZone)].Row > ZONE_META[ClampZone(AFromZone)].Row;
end;

function IsWingZone(AAttackZone: Byte): Boolean;
begin
  Result := ZONE_META[ClampZone(AAttackZone)].IsWing;
end;

function IsShootingZone(AAttackZone: Byte): Boolean;
begin
  Result := ZONE_META[ClampZone(AAttackZone)].IsShootingZone;
end;

function IsDangerZone(AAttackZone: Byte): Boolean;
var
  Z: Byte;
begin
  Z := ClampZone(AAttackZone);
  Result := (Z = ZONE_14) or (Z >= ZONE_OPP_BOX_LEFT);
end;

function GetZoneDangerWeight(AAttackZone: Byte): Double;
begin
  Result := ZONE_META[ClampZone(AAttackZone)].DangerWeight;
end;

function GetZoneShotModifier(AAttackZone: Byte): Double;
begin
  Result := ZONE_META[ClampZone(AAttackZone)].ShotModifier;
end;

function GetZoneDisplayName(AAttackZone: Byte): string;
begin
  Result := ZONE_NAMES[ClampZone(AAttackZone)];
end;

// =============================================================================
// Tactical Progression & Zone Control Evaluation
// =============================================================================
function ShiftZone(AAttackZone: Byte; ARowDelta, AColDelta: ShortInt): Byte;
var
  Z: Byte;
begin
  Z := ClampZone(AAttackZone);
  Result := RowColToZone(
    Integer(ZONE_META[Z].Row) + ARowDelta,
    Integer(ZONE_META[Z].Col) + AColDelta
  );
end;

function GetAdjacentZones(AAttackZone: Byte): TZoneNeighborList;
begin
  Result := GZoneNeighbors[ClampZone(AAttackZone)];
end;

function GetForwardZones(AAttackZone: Byte; AMaxRowStep: Byte): TZoneNeighborList;
var
  Z: Byte;
  BaseRow, TargetRow, C, Step: Integer;
begin
  Result.Count := 0;
  Z := ClampZone(AAttackZone);
  BaseRow := ZONE_META[Z].Row;

  if AMaxRowStep < 1 then
    AMaxRowStep := 1
  else if AMaxRowStep > 2 then
    AMaxRowStep := 2;

  for Step := 1 to AMaxRowStep do
  begin
    TargetRow := BaseRow + Step;
    if TargetRow >= PITCH_ZONE_ROWS then
      Break;

    for C := 0 to PITCH_ZONE_COLS - 1 do
    begin
      if Result.Count <= 7 then
      begin
        Result.Zones[Result.Count] := Byte((TargetRow * PITCH_ZONE_COLS) + C + 1);
        Inc(Result.Count);
      end;
    end;
  end;
end;

function CalcZoneControlFactor(const AAttDensity, ADefDensity: TZoneDensityMap;
  AAttackZone: Byte): Double;
var
  AttZ, DefZ: Byte;
  AttScore, DefScore: Double;
  Neighbors: TZoneNeighborList;
  I: Integer;
begin
  AttZ := ClampZone(AAttackZone);
  DefZ := MirrorZone(AttZ);

  // Local presence carries full weight; adjacent support adds 25% pressure/cover
  AttScore := 1.0 + AAttDensity[AttZ];
  DefScore := 1.0 + ADefDensity[DefZ];

  Neighbors := GZoneNeighbors[AttZ];
  for I := 0 to Neighbors.Count - 1 do
    AttScore := AttScore + (AAttDensity[Neighbors.Zones[I]] * 0.25);

  Neighbors := GZoneNeighbors[DefZ];
  for I := 0 to Neighbors.Count - 1 do
    DefScore := DefScore + (ADefDensity[Neighbors.Zones[I]] * 0.25);

  Result := ClampFloat(AttScore / DefScore, 0.40, 1.60);
end;

function PickBestProgressionZone(AAttackZone: Byte;
  const AAttDensity, ADefDensity: TZoneDensityMap;
  APreferWings, ADirectStyle: Boolean): Byte;
var
  Candidates: TZoneNeighborList;
  MaxStep: Byte;
  I: Integer;
  Z, BestZ: Byte;
  Score, BestScore, Noise: Double;
begin
  if ADirectStyle then
    MaxStep := 2
  else
    MaxStep := 1;

  Candidates := GetForwardZones(AAttackZone, MaxStep);
  if Candidates.Count = 0 then
    Exit(ZONE_OPP_BOX_CENTER);

  BestZ := Candidates.Zones[0];
  BestScore := -1.0;

  for I := 0 to Candidates.Count - 1 do
  begin
    Z := Candidates.Zones[I];
    Score := ZONE_META[Z].DangerWeight *
             CalcZoneControlFactor(AAttDensity, ADefDensity, Z);

    if APreferWings and ZONE_META[Z].IsWing then
      Score := Score * 1.22
    else if (not APreferWings) and (not ZONE_META[Z].IsWing) then
      Score := Score * 1.12;

    if ADirectStyle and (ZONE_META[Z].Row - ZONE_META[ClampZone(AAttackZone)].Row >= 2) then
      Score := Score * 1.15;

    // Small stochastic jitter prevents robotic identical buildup patterns
    Noise := 0.90 + (GameRNG.RandRangeInt(0, 200) * 0.001);
    Score := Score * Noise;

    if Score > BestScore then
    begin
      BestScore := Score;
      BestZ := Z;
    end;
  end;

  Result := BestZ;
end;

initialization
  InitZoneLookupTables;

end.

