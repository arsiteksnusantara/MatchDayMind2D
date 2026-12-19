unit uModelStaff;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fgl,
  uGameTypes, uMathRNG;

type
  { Core Club Staff Entity aligned with SQLite `staff` table.
    Covers the 4 GDD core roles: Assistant Manager, Medical/Fitness, Chief Scout, Head of Academy. }
  TStaff = class
  public
    Id: Integer;
    ClubId: Integer;
    FirstName: string;
    LastName: string;
    Role: TStaffRole;
    Rating: Byte;              // 1..100 overall competence
    WageWeekly: Integer;
    ContractEndYear: SmallInt;

    constructor Create;

    // Display Helpers
    function GetFullName: string; inline;
    function GetShortName: string;
    function GetRoleDisplayName: string;
    function GetContractYearsLeft(ACurrentSeasonYear: Integer): Integer; inline;

    // Normalized Efficiency & Role-Specific Gameplay Modifiers
    function GetEffectivenessRatio: Double; inline;   // 0.01 .. 1.00
    function GetTacticsTrainingBonus: Double;         // Assistant: +0%..+20% familiarity/training
    function GetInjuryReductionFactor: Double;        // Medical: 0.70..1.00 injury duration multiplier
    function GetStaminaRecoveryBonus: Single;         // Medical: +0.0..+6.0 daily stamina recovery
    function GetScoutingDaysRequired: Integer;        // Scout: 2..7 days to reveal Fog-of-War
    function GetAcademyQualityBonus: Integer;         // Academy: -3..+7 potential boost on intake
  end;

  { Owning container for club staff instances }
  TStaffList = specialize TFPGObjectList<TStaff>;

implementation

{ TStaff }

constructor TStaff.Create;
begin
  inherited Create;
  Id := 0;
  ClubId := 0;
  FirstName := '';
  LastName := '';
  Role := stAssistant;
  Rating := 50;
  WageWeekly := 800;
  ContractEndYear := 2028;
end;

function TStaff.GetFullName: string;
begin
  Result := FirstName + ' ' + LastName;
end;

function TStaff.GetShortName: string;
begin
  if Length(FirstName) > 0 then
    Result := FirstName[1] + '. ' + LastName
  else
    Result := LastName;
end;

function TStaff.GetRoleDisplayName: string;
begin
  case Role of
    stAssistant: Result := 'Assistant Manager';
    stMedical:   Result := 'Head of Medical & Fitness';
    stScout:     Result := 'Chief Scout';
    stAcademy:   Result := 'Head of Youth Academy';
  else
    Result := 'Club Staff';
  end;
end;

function TStaff.GetContractYearsLeft(ACurrentSeasonYear: Integer): Integer;
begin
  Result := ContractEndYear - ACurrentSeasonYear;
  if Result < 0 then
    Result := 0;
end;

function TStaff.GetEffectivenessRatio: Double;
begin
  Result := ClampInt(Rating, 1, 100) / 100.0;
end;

function TStaff.GetTacticsTrainingBonus: Double;
begin
  if Role <> stAssistant then
    Exit(1.0);
  // Rating 1 -> 1.00x, Rating 100 -> 1.20x tactical/training efficiency
  Result := 1.0 + (GetEffectivenessRatio * 0.20);
end;

function TStaff.GetInjuryReductionFactor: Double;
begin
  if Role <> stMedical then
    Exit(1.0);
  // Rating 100 reduces injury recovery duration by up to 30%
  Result := ClampFloat(1.0 - (GetEffectivenessRatio * 0.30), 0.70, 1.0);
end;

function TStaff.GetStaminaRecoveryBonus: Single;
begin
  if Role <> stMedical then
    Exit(0.0);
  // Adds up to +6.0 extra condition points recovered per rest day
  Result := Single(GetEffectivenessRatio * 6.0);
end;

function TStaff.GetScoutingDaysRequired: Integer;
begin
  if Role <> stScout then
    Exit(7);
  // Higher scout rating reveals Fog-of-War faster (Rating 90+ -> 2 days, Rating 20 -> 6 days)
  Result := ClampInt(7 - Round(GetEffectivenessRatio * 5.0), 2, 7);
end;

function TStaff.GetAcademyQualityBonus: Integer;
begin
  if Role <> stAcademy then
    Exit(0);
  // Centered around Rating 50: scales from -3 (poor) to +7 (elite) potential modifier
  Result := ClampInt(Round((Integer(Rating) - 40) / 8.5), -3, 7);
end;

end.

