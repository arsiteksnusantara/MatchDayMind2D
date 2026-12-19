unit uModelTraining;

{$mode objfpc}{$H+}
 {$modeswitch advancedrecords}
interface

uses
  Classes, SysUtils,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelStaff, uModelClub;

type
  { Static profile defining the gameplay effects of each weekly training focus }
  TTrainingFocusProfile = record
    Focus: TTrainingFocus;
    DisplayName: string;
    ShortDesc: string;
    FamiliarityGain: Byte;       // Weekly tactical familiarity points added
    RecoveryBonus: Single;       // Extra condition restored (mainly for tfRecovery)
    PhysicalWeight: Double;      // Multiplier for Pace, Stamina, Strength
    AttackWeight: Double;        // Multiplier for Finishing, Dribbling, Passing, Vision
    DefenseWeight: Double;       // Multiplier for Tackling, Positioning, Reflexes
    MentalWeight: Double;        // Multiplier for Composure, Teamwork, Determination
  end;

  { Static profile defining the risk/reward curve of training intensity }
  TTrainingIntensityProfile = record
    Intensity: TTrainingIntensity;
    DisplayName: string;
    GrowthMultiplier: Double;    // Attribute development speed scale
    ConditionDrain: Single;      // Weekly condition cost (before Recovery/Medical)
    SharpnessGain: Byte;         // Weekly match sharpness gain
    BaseInjuryRisk: Double;      // Weekly base injury probability (0.0 .. 1.0)
  end;

  { Lightweight per-player result record from a weekly training tick }
  TPlayerTrainingReport = record
    PlayerId: Integer;
    PlayerName: string;
    ConditionDelta: Single;
    SharpnessDelta: ShortInt;
    AttrImprovedCount: Byte;
    ImprovedAttrName: string;
    WasInjured: Boolean;
    InjuryDays: SmallInt;
    InjuryType: string;

    procedure Clear;
  end;

  TPlayerTrainingReportArray = array of TPlayerTrainingReport;

  { Club-level weekly training session summary for UI & Inbox reporting }
  TClubTrainingSummary = record
    ClubId: Integer;
    Focus: TTrainingFocus;
    Intensity: TTrainingIntensity;
    FacilityMultiplier: Double;
    StaffMultiplier: Double;
    FamiliarityDelta: ShortInt;
    PlayersTrained: Word;
    TotalAttrGains: Word;
    TrainingInjuries: Byte;
    Reports: TPlayerTrainingReportArray;

    procedure Clear;
    procedure AddReport(const AReport: TPlayerTrainingReport);
  end;

// =============================================================================
// O(1) Profile Lookups & Development Formula Helpers
// =============================================================================
function GetTrainingFocusProfile(AFocus: TTrainingFocus): TTrainingFocusProfile; inline;
function GetTrainingIntensityProfile(AIntensity: TTrainingIntensity): TTrainingIntensityProfile; inline;
function GetTrainingFacilityMultiplier(AFacilityLvl: Byte): Double; inline;
function GetAgeDevelopmentFactor(AAge: Byte): Double;

{ Computes normalized weekly growth score (0.0 .. ~2.0) for a player based on
  age curve, potential headroom, determination, club facilities, staff, and intensity. }
function CalcPlayerWeeklyGrowthScore(APlayer: TPlayer; AClub: TClub;
  AIntensity: TTrainingIntensity): Double;

{ Computes weekly training injury probability (0.0 .. 0.35) factoring in
  intensity, current condition fatigue, age, and medical department quality. }
function CalcPlayerTrainingInjuryChance(APlayer: TPlayer; AClub: TClub;
  AIntensity: TTrainingIntensity): Double;

implementation

const
  FOCUS_PROFILES: array[TTrainingFocus] of TTrainingFocusProfile = (
    (Focus: tfPhysical;  DisplayName: 'Physical & Conditioning';
     ShortDesc: 'Boosts Pace, Stamina, and Strength.';
     FamiliarityGain: 1; RecoveryBonus: 0.0;
     PhysicalWeight: 1.50; AttackWeight: 0.60; DefenseWeight: 0.60; MentalWeight: 0.80),

    (Focus: tfAttacking; DisplayName: 'Attacking Movement';
     ShortDesc: 'Sharpens Finishing, Dribbling, Passing, and Vision.';
     FamiliarityGain: 2; RecoveryBonus: 0.0;
     PhysicalWeight: 0.65; AttackWeight: 1.55; DefenseWeight: 0.50; MentalWeight: 0.90),

    (Focus: tfDefending; DisplayName: 'Defensive Shape';
     ShortDesc: 'Improves Tackling, Positioning, and GK Reflexes.';
     FamiliarityGain: 2; RecoveryBonus: 0.0;
     PhysicalWeight: 0.70; AttackWeight: 0.50; DefenseWeight: 1.55; MentalWeight: 0.95),

    (Focus: tfTactics;   DisplayName: 'Tactical Cohesion';
     ShortDesc: 'Maximizes Tactical Familiarity, Teamwork, and Composure.';
     FamiliarityGain: 5; RecoveryBonus: 2.0;
     PhysicalWeight: 0.55; AttackWeight: 0.85; DefenseWeight: 0.85; MentalWeight: 1.45),

    (Focus: tfRecovery;  DisplayName: 'Rest & Recovery';
     ShortDesc: 'Restores squad fitness and minimizes injury risk.';
     FamiliarityGain: 1; RecoveryBonus: 12.0;
     PhysicalWeight: 0.25; AttackWeight: 0.25; DefenseWeight: 0.25; MentalWeight: 0.45)
  );

  INTENSITY_PROFILES: array[TTrainingIntensity] of TTrainingIntensityProfile = (
    (Intensity: tiLight;  DisplayName: 'Light';
     GrowthMultiplier: 0.65; ConditionDrain: 2.5;  SharpnessGain: 2; BaseInjuryRisk: 0.004),

    (Intensity: tiMedium; DisplayName: 'Medium';
     GrowthMultiplier: 1.00; ConditionDrain: 6.0;  SharpnessGain: 5; BaseInjuryRisk: 0.012),

    (Intensity: tiHigh;   DisplayName: 'High';
     GrowthMultiplier: 1.38; ConditionDrain: 12.5; SharpnessGain: 8; BaseInjuryRisk: 0.032)
  );

  FACILITY_MULT: array[1..5] of Double = (0.80, 0.95, 1.10, 1.25, 1.42);

{ TPlayerTrainingReport }

procedure TPlayerTrainingReport.Clear;
begin
  PlayerId := 0;
  PlayerName := '';
  ConditionDelta := 0.0;
  SharpnessDelta := 0;
  AttrImprovedCount := 0;
  ImprovedAttrName := '';
  WasInjured := False;
  InjuryDays := 0;
  InjuryType := '';
end;

{ TClubTrainingSummary }

procedure TClubTrainingSummary.Clear;
begin
  ClubId := 0;
  Focus := tfTactics;
  Intensity := tiMedium;
  FacilityMultiplier := 1.0;
  StaffMultiplier := 1.0;
  FamiliarityDelta := 0;
  PlayersTrained := 0;
  TotalAttrGains := 0;
  TrainingInjuries := 0;
  SetLength(Reports, 0);
end;

procedure TClubTrainingSummary.AddReport(const AReport: TPlayerTrainingReport);
var
  Idx: Integer;
begin
  Idx := Length(Reports);
  SetLength(Reports, Idx + 1);
  Reports[Idx] := AReport;
end;

// =============================================================================
// O(1) Profile Lookups & Development Formula Helpers
// =============================================================================
function GetTrainingFocusProfile(AFocus: TTrainingFocus): TTrainingFocusProfile;
begin
  Result := FOCUS_PROFILES[AFocus];
end;

function GetTrainingIntensityProfile(AIntensity: TTrainingIntensity): TTrainingIntensityProfile;
begin
  Result := INTENSITY_PROFILES[AIntensity];
end;

function GetTrainingFacilityMultiplier(AFacilityLvl: Byte): Double;
begin
  Result := FACILITY_MULT[ClampInt(AFacilityLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL)];
end;

function GetAgeDevelopmentFactor(AAge: Byte): Double;
begin
  if AAge <= 19 then
    Result := 1.45
  else if AAge <= 22 then
    Result := 1.20
  else if AAge <= AGE_PRIME_END then
    Result := 0.75
  else if AAge <= 31 then
    Result := 0.30
  else
    Result := 0.10;
end;

function CalcPlayerWeeklyGrowthScore(APlayer: TPlayer; AClub: TClub;
  AIntensity: TTrainingIntensity): Double;
var
  Ovr, Headroom: Integer;
  AgeFactor, DetFactor, FacMult, StaffMult, IntMult: Double;
  Asst: TStaff;
begin
  if (APlayer = nil) or APlayer.IsInjured or APlayer.IsRetired then
    Exit(0.0);

  Ovr := APlayer.GetOverallRating;
  Headroom := Integer(APlayer.Potential) - Ovr;
  if Headroom <= 0 then
    Exit(0.0);

  AgeFactor := GetAgeDevelopmentFactor(APlayer.Age);
  // Determination (1..20) scales work rate from 0.75x to 1.25x
  DetFactor := 0.75 + ((APlayer.Attr.Determination / 20.0) * 0.50);
  IntMult := INTENSITY_PROFILES[AIntensity].GrowthMultiplier;

  FacMult := 1.0;
  StaffMult := 1.0;
  if AClub <> nil then
  begin
    FacMult := GetTrainingFacilityMultiplier(AClub.TrainingFacilityLvl);
    Asst := AClub.GetStaffByRole(stAssistant);
    if Asst <> nil then
      StaffMult := Asst.GetTacticsTrainingBonus;
  end;

  // Headroom scaling prevents rapid jumps when player is nearly maxed out
  Result := AgeFactor * DetFactor * FacMult * StaffMult * IntMult *
            ClampFloat(Headroom / 15.0, 0.25, 1.35);
end;

function CalcPlayerTrainingInjuryChance(APlayer: TPlayer; AClub: TClub;
  AIntensity: TTrainingIntensity): Double;
var
  Risk, FatigueMult, AgeMult, MedFactor: Double;
  Med: TStaff;
begin
  if (APlayer = nil) or APlayer.IsInjured or APlayer.IsRetired then
    Exit(0.0);

  Risk := INTENSITY_PROFILES[AIntensity].BaseInjuryRisk;

  // Fatigued players face steep muscle injury spikes
  if APlayer.Condition < STAMINA_CRITICAL_MIN then
    FatigueMult := 3.00
  else if APlayer.Condition < STAMINA_INJURY_RISK then
    FatigueMult := 2.10
  else if APlayer.Condition < STAMINA_DROP_THRESHOLD then
    FatigueMult := 1.45
  else
    FatigueMult := 1.00;

  // Older players have slightly higher soft-tissue risk
  if APlayer.Age >= 32 then
    AgeMult := 1.35
  else if APlayer.Age >= 29 then
    AgeMult := 1.15
  else
    AgeMult := 1.00;

  MedFactor := 1.0;
  if AClub <> nil then
  begin
    MedFactor := 1.0 - ((ClampInt(AClub.MedicalFacilityLvl, 1, 5) - 1) * 0.06);
    Med := AClub.GetStaffByRole(stMedical);
    if Med <> nil then
      MedFactor := MedFactor * Med.GetInjuryReductionFactor;
  end;

  Result := ClampFloat(Risk * FatigueMult * AgeMult * MedFactor, 0.0, 0.35);
end;

end.

