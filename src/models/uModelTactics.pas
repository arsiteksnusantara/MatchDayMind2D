unit uModelTactics;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils,
  uAppConstants, uGameTypes, uMathRNG, uConfigManager;

type
  { Single matchday lineup slot (1..11 = Starting XI, 12..18 = Substitutes Bench) }
  TTacticSlot = record
    SlotIndex: Byte;
    PlayerId: Integer;   // 0 = Unassigned
    RoleName: string;
  end;

  { Club Tactical Setup & Weekly Training Plan aligned with SQLite `club_tactics` & `tactic_slots` }
  TClubTactics = class
  public
    ClubId: Integer;
    FormationId: string;
    Familiarity: Byte;   // 0 .. 100

    // 5 Core Team Instruction Levers (Soft Rock-Paper-Scissors)
    Mentality: TTacticMentality;
    Tempo: TTacticTempo;
    Pressing: TTacticPressing;
    PassingStyle: TTacticPassing;
    Width: TTacticWidth;

    // Defensive Toggles
    OffsideTrap: Boolean;
    CounterPress: Boolean;
    DefenseLine: TDefenseLine;

    // Weekly Training Plan
    TrainingFocus: TTrainingFocus;
    TrainingIntensity: TTrainingIntensity;

    // Fixed-size array for cache-friendly O(1) lineup access (Win32 optimized)
    Slots: array[1..TOTAL_MATCHDAY_SLOTS] of TTacticSlot;

    constructor Create;

    // Deep-copy helper (useful for Match Engine snapshots and preset switching)
    procedure AssignFrom(ASource: TClubTactics);
    procedure ClearSlots;

    // Formation & Lineup Management
    procedure ApplyFormationDefaults(const AFormation: TFormationDef);
    function FindPlayerSlot(APlayerId: Integer): Integer;
    procedure SetSlotPlayer(ASlotIndex, APlayerId: Integer; const ARoleName: string = '');
    procedure SwapSlots(ASlotA, ASlotB: Integer);
    function GetStartingXICount: Integer;
    function GetBenchCount: Integer;
    function IsLineupValid: Boolean;

    // Tactical Familiarity & Simulation Helpers
    procedure AdjustFamiliarity(ADelta: Integer); inline;
    function GetFamiliarityBonus: Double; inline;
    function GetStaminaDrainMultiplier: Double;

    { Computes player count per 18-zone pitch grid for UI Zone Density overlay & Match Engine.
      APhase: 0 = Base Shape, 1 = Attacking Phase, -1 = Defensive Phase. }
    function BuildZoneDensityMap(const AFormation: TFormationDef; APhase: ShortInt = 0): TZoneDensityMap;
  end;

implementation

{ TClubTactics }

constructor TClubTactics.Create;
begin
  inherited Create;
  ClubId := 0;
  FormationId := '4-3-3';
  Familiarity := 75;

  Mentality := tmBalanced;
  Tempo := ttNormal;
  Pressing := tpMidBlock;
  PassingStyle := tpsMixed;
  Width := twStandard;

  OffsideTrap := False;
  CounterPress := True;
  DefenseLine := dlStandard;

  TrainingFocus := tfTactics;
  TrainingIntensity := tiMedium;

  ClearSlots;
end;

procedure TClubTactics.AssignFrom(ASource: TClubTactics);
var
  I: Integer;
begin
  if ASource = nil then
    Exit;

  ClubId := ASource.ClubId;
  FormationId := ASource.FormationId;
  Familiarity := ASource.Familiarity;

  Mentality := ASource.Mentality;
  Tempo := ASource.Tempo;
  Pressing := ASource.Pressing;
  PassingStyle := ASource.PassingStyle;
  Width := ASource.Width;

  OffsideTrap := ASource.OffsideTrap;
  CounterPress := ASource.CounterPress;
  DefenseLine := ASource.DefenseLine;

  TrainingFocus := ASource.TrainingFocus;
  TrainingIntensity := ASource.TrainingIntensity;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
    Slots[I] := ASource.Slots[I];
end;

procedure TClubTactics.ClearSlots;
var
  I: Integer;
begin
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    Slots[I].SlotIndex := Byte(I);
    Slots[I].PlayerId := 0;
    Slots[I].RoleName := '';
  end;
end;

procedure TClubTactics.ApplyFormationDefaults(const AFormation: TFormationDef);
var
  I: Integer;
begin
  // Switching to a different shape slightly reduces tactical familiarity
  if (FormationId <> '') and (not SameText(FormationId, AFormation.Id)) then
    AdjustFamiliarity(-8);

  FormationId := AFormation.Id;
  for I := 1 to STARTING_XI_COUNT do
  begin
    Slots[I].SlotIndex := Byte(I);
    Slots[I].RoleName := AFormation.Slots[I].DefaultRole;
  end;
end;

function TClubTactics.FindPlayerSlot(APlayerId: Integer): Integer;
var
  I: Integer;
begin
  if APlayerId <= 0 then
    Exit(0);

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
    if Slots[I].PlayerId = APlayerId then
      Exit(I);

  Result := 0;
end;

procedure TClubTactics.SetSlotPlayer(ASlotIndex, APlayerId: Integer; const ARoleName: string);
var
  ExistingSlot: Integer;
begin
  if (ASlotIndex < 1) or (ASlotIndex > TOTAL_MATCHDAY_SLOTS) then
    Exit;

  // Prevent duplicate player placement across matchday slots
  if APlayerId > 0 then
  begin
    ExistingSlot := FindPlayerSlot(APlayerId);
    if (ExistingSlot > 0) and (ExistingSlot <> ASlotIndex) then
      Slots[ExistingSlot].PlayerId := 0;
  end;

  Slots[ASlotIndex].PlayerId := APlayerId;
  if ARoleName <> '' then
    Slots[ASlotIndex].RoleName := ARoleName;
end;

procedure TClubTactics.SwapSlots(ASlotA, ASlotB: Integer);
var
  TempPlayerId: Integer;
begin
  if (ASlotA < 1) or (ASlotA > TOTAL_MATCHDAY_SLOTS) or
     (ASlotB < 1) or (ASlotB > TOTAL_MATCHDAY_SLOTS) or
     (ASlotA = ASlotB) then
    Exit;

  // Swap only player assignments so tactical slot roles remain anchored to the formation
  TempPlayerId := Slots[ASlotA].PlayerId;
  Slots[ASlotA].PlayerId := Slots[ASlotB].PlayerId;
  Slots[ASlotB].PlayerId := TempPlayerId;
end;

function TClubTactics.GetStartingXICount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to STARTING_XI_COUNT do
    if Slots[I].PlayerId > 0 then
      Inc(Result);
end;

function TClubTactics.GetBenchCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := STARTING_XI_COUNT + 1 to TOTAL_MATCHDAY_SLOTS do
    if Slots[I].PlayerId > 0 then
      Inc(Result);
end;

function TClubTactics.IsLineupValid: Boolean;
var
  I, J: Integer;
begin
  for I := 1 to STARTING_XI_COUNT do
  begin
    if Slots[I].PlayerId <= 0 then
      Exit(False);
    for J := I + 1 to STARTING_XI_COUNT do
      if Slots[I].PlayerId = Slots[J].PlayerId then
        Exit(False);
  end;
  Result := True;
end;

procedure TClubTactics.AdjustFamiliarity(ADelta: Integer);
begin
  Familiarity := Byte(ClampInt(Integer(Familiarity) + ADelta, 0, FAMILIARITY_MAX));
end;

function TClubTactics.GetFamiliarityBonus: Double;
begin
  Result := (Familiarity / 100.0) * ConfigManager.MatchBalance.FamiliarityMaxBonus;
end;

function TClubTactics.GetStaminaDrainMultiplier: Double;
begin
  Result := ConfigManager.MatchBalance.TempoMods[Tempo].StaminaDrain *
            ConfigManager.MatchBalance.PressingMods[Pressing].StaminaDrain;
  if CounterPress then
    Result := Result * 1.08;
end;

function TClubTactics.BuildZoneDensityMap(const AFormation: TFormationDef;
  APhase: ShortInt): TZoneDensityMap;
var
  I: Integer;
  Z: Byte;
begin
  FillChar(Result, SizeOf(Result), 0);

  for I := 1 to STARTING_XI_COUNT do
  begin
    if Slots[I].PlayerId <= 0 then
      Continue;

    if APhase > 0 then
      Z := AFormation.Slots[I].AttackZone
    else if APhase < 0 then
      Z := AFormation.Slots[I].DefenseZone
    else
      Z := AFormation.Slots[I].BaseZone;

    if (Z >= 1) and (Z <= PITCH_ZONE_COUNT) then
      Inc(Result[Z]);
  end;
end;

end.

