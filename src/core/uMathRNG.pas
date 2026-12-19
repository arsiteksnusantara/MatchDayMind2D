unit uMathRNG;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  SysUtils;

type
  { Lightweight 128-bit XorShift PRNG optimized for 32-bit x86 (Win32) registers.
    Provides fast, statistically sound randomness and supports deterministic seeding. }
  TGameRNG = record
  private
    FX, FY, FZ, FW: LongWord;
  public
    procedure Seed(ASeed: LongWord);
    procedure RandomizeFromClock;

    function NextUInt32: LongWord; inline;
    function RandFloat: Double; inline;                                        // [0.0, 1.0)
    function RandRangeInt(AMin, AMax: Integer): Integer; inline;               // [AMin, AMax] inclusive
    function RandRangeFloat(AMin, AMax: Double): Double; inline;               // [AMin, AMax)
    function RollChance(AProbability: Double): Boolean; inline;                // True if RandFloat < AProbability

    { Fast Irwin-Hall bell-curve approximation in [-1.0, +1.0] centered at 0.0.
      Avoids costly Ln/Cos calls while matching GDD bell-curve match resolution. }
    function RandBellCurve(ASamples: Integer = 3): Double;
    function RandBellCurveScaled(AMean, ASpread: Double; ASamples: Integer = 3): Double; inline;

    { Weighted selection helpers (returns 0-based index, or -1 if empty/zero total) }
    function WeightedPickInt(const AWeights: array of Integer): Integer;
    function WeightedPickFloat(const AWeights: array of Double): Integer;
  end;

var
  // Global shared RNG instance used across match and world engines
  GameRNG: TGameRNG;

// =============================================================================
// Fast Inlined Math Utilities
// =============================================================================
function ClampInt(AVal, AMin, AMax: Integer): Integer; inline;
function ClampFloat(AVal, AMin, AMax: Double): Double; inline;
function ClampSingle(AVal, AMin, AMax: Single): Single; inline;
function Lerp(A, B, T: Double): Double; inline;
function LerpSingle(A, B, T: Single): Single; inline;
function NormalizeFloat(AVal, AMin, AMax: Double): Double; inline;
function DistSq2D(X1, Y1, X2, Y2: Single): Single; inline;

// =============================================================================
// Controlled Bell-Curve Duel Helper
// =============================================================================
{ Resolves an attacker vs defender duel using effective qualities and variance scales.
  Lower variance scale = more consistent (calm/fit); higher = wider swings (tired/low morale). }
function ResolveBellCurveDuel(
  const AAttackerQuality, ADefenderQuality: Double;
  const AAttackerVarScale, ADefenderVarScale: Double;
  const ABaseSpread: Double;
  out AMargin: Double
): Boolean;

implementation

const
  INV_UINT32_SCALE = 1.0 / 4294967296.0; // 1 / 2^32

// =============================================================================
// TGameRNG Implementation (Overflow/Range checks disabled locally for bit ops)
// =============================================================================
{$PUSH}
{$Q-}
{$R-}

procedure TGameRNG.Seed(ASeed: LongWord);
  function SplitMixStep(var AState: LongWord): LongWord; inline;
  var
    Z: LongWord;
  begin
    AState := AState + $9E3779B9;
    Z := AState;
    Z := (Z xor (Z shr 16)) * $85EBCA6B;
    Z := (Z xor (Z shr 13)) * $C2B2AE35;
    Result := Z xor (Z shr 16);
  end;
var
  S: LongWord;
begin
  if ASeed = 0 then
    S := $6D2B79F5
  else
    S := ASeed;

  FX := SplitMixStep(S);
  FY := SplitMixStep(S);
  FZ := SplitMixStep(S);
  FW := SplitMixStep(S);

  // Guarantee non-zero state
  if (FX or FY or FZ or FW) = 0 then
    FW := $12345678;
end;

procedure TGameRNG.RandomizeFromClock;
var
  Ticks: QWord;
  SeedVal: LongWord;
begin
  Ticks := GetTickCount64;
  SeedVal := LongWord(Ticks and $FFFFFFFF) xor LongWord(Ticks shr 32);
  SeedVal := SeedVal xor LongWord(PtrUInt(@Self));
  Seed(SeedVal);
end;

function TGameRNG.NextUInt32: LongWord;
var
  T: LongWord;
begin
  T := FX xor (FX shl 11);
  FX := FY;
  FY := FZ;
  FZ := FW;
  FW := (FW xor (FW shr 19)) xor (T xor (T shr 8));
  Result := FW;
end;

{$POP}

function TGameRNG.RandFloat: Double;
begin
  Result := NextUInt32 * INV_UINT32_SCALE;
end;

function TGameRNG.RandRangeInt(AMin, AMax: Integer): Integer;
var
  Span: LongWord;
begin
  if AMax <= AMin then
    Exit(AMin);
  Span := LongWord(AMax - AMin) + 1;
  Result := AMin + Integer(NextUInt32 mod Span);
end;

function TGameRNG.RandRangeFloat(AMin, AMax: Double): Double;
begin
  if AMax <= AMin then
    Exit(AMin);
  Result := AMin + (RandFloat * (AMax - AMin));
end;

function TGameRNG.RollChance(AProbability: Double): Boolean;
begin
  if AProbability <= 0.0 then
    Exit(False);
  if AProbability >= 1.0 then
    Exit(True);
  Result := RandFloat < AProbability;
end;

function TGameRNG.RandBellCurve(ASamples: Integer): Double;
var
  I: Integer;
  Sum: Double;
begin
  if ASamples < 1 then
    ASamples := 1;
  Sum := 0.0;
  for I := 1 to ASamples do
    Sum := Sum + RandFloat;
  // Map [0.0, ASamples] -> [-1.0, +1.0]
  Result := ((Sum / ASamples) * 2.0) - 1.0;
end;

function TGameRNG.RandBellCurveScaled(AMean, ASpread: Double; ASamples: Integer): Double;
begin
  Result := AMean + (RandBellCurve(ASamples) * ASpread);
end;

function TGameRNG.WeightedPickInt(const AWeights: array of Integer): Integer;
var
  I, Total, Roll, Acc: Integer;
begin
  Result := -1;
  Total := 0;
  for I := Low(AWeights) to High(AWeights) do
    if AWeights[I] > 0 then
      Inc(Total, AWeights[I]);

  if Total <= 0 then
    Exit;

  Roll := RandRangeInt(1, Total);
  Acc := 0;
  for I := Low(AWeights) to High(AWeights) do
  begin
    if AWeights[I] > 0 then
    begin
      Inc(Acc, AWeights[I]);
      if Roll <= Acc then
        Exit(I);
    end;
  end;
  Result := High(AWeights);
end;

function TGameRNG.WeightedPickFloat(const AWeights: array of Double): Integer;
var
  I: Integer;
  Total, Roll, Acc: Double;
begin
  Result := -1;
  Total := 0.0;
  for I := Low(AWeights) to High(AWeights) do
    if AWeights[I] > 0.0 then
      Total := Total + AWeights[I];

  if Total <= 0.0 then
    Exit;

  Roll := RandFloat * Total;
  Acc := 0.0;
  for I := Low(AWeights) to High(AWeights) do
  begin
    if AWeights[I] > 0.0 then
    begin
      Acc := Acc + AWeights[I];
      if Roll < Acc then
        Exit(I);
    end;
  end;
  Result := High(AWeights);
end;

// =============================================================================
// Fast Inlined Math Utilities
// =============================================================================
function ClampInt(AVal, AMin, AMax: Integer): Integer;
begin
  if AVal < AMin then
    Result := AMin
  else if AVal > AMax then
    Result := AMax
  else
    Result := AVal;
end;

function ClampFloat(AVal, AMin, AMax: Double): Double;
begin
  if AVal < AMin then
    Result := AMin
  else if AVal > AMax then
    Result := AMax
  else
    Result := AVal;
end;

function ClampSingle(AVal, AMin, AMax: Single): Single;
begin
  if AVal < AMin then
    Result := AMin
  else if AVal > AMax then
    Result := AMax
  else
    Result := AVal;
end;

function Lerp(A, B, T: Double): Double;
begin
  Result := A + (B - A) * T;
end;

function LerpSingle(A, B, T: Single): Single;
begin
  Result := A + (B - A) * T;
end;

function NormalizeFloat(AVal, AMin, AMax: Double): Double;
begin
  if AMax <= AMin then
    Exit(0.0);
  Result := ClampFloat((AVal - AMin) / (AMax - AMin), 0.0, 1.0);
end;

function DistSq2D(X1, Y1, X2, Y2: Single): Single;
var
  DX, DY: Single;
begin
  DX := X2 - X1;
  DY := Y2 - Y1;
  Result := (DX * DX) + (DY * DY);
end;

// =============================================================================
// Controlled Bell-Curve Duel Helper
// =============================================================================
function ResolveBellCurveDuel(
  const AAttackerQuality, ADefenderQuality: Double;
  const AAttackerVarScale, ADefenderVarScale: Double;
  const ABaseSpread: Double;
  out AMargin: Double
): Boolean;
var
  AttRoll, DefRoll: Double;
begin
  AttRoll := GameRNG.RandBellCurveScaled(AAttackerQuality, ABaseSpread * AAttackerVarScale, 3);
  DefRoll := GameRNG.RandBellCurveScaled(ADefenderQuality, ABaseSpread * ADefenderVarScale, 3);
  AMargin := AttRoll - DefRoll;
  Result := AMargin >= 0.0;
end;

initialization
  GameRNG.RandomizeFromClock;

end.
