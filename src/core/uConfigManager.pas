unit uConfigManager;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, IniFiles, fpjson, jsonparser,
  uAppConstants, uGameTypes;

type
  // ===========================================================================
  // 1. Application Settings (app_settings.ini)
  // ===========================================================================
  TAppSettings = record
    // Display
    WindowWidth: Integer;
    WindowHeight: Integer;
    Maximized: Boolean;
    ThemeFile: string;
    CurrencySymbol: string;
    DateFormat: string;
    // Audio
    AudioEnabled: Boolean;
    MasterVolume: Integer;   // 0..100
    SFXVolume: Integer;      // 0..100
    AmbientVolume: Integer;  // 0..100
    SampleRate: Integer;
    // Gameplay
    DefaultMatchSpeed: Integer;
    HighlightMode: string;
    ShowZoneDensityDefault: Boolean;
    ShowMotionArrowsDefault: Boolean;
    ShowPlayerRolesDefault: Boolean;
    AutoSaveEnabled: Boolean;
    AutoSaveIntervalDays: Integer;
    ConfirmFatalActions: Boolean;
    // Database
    MasterDB: string;
    SavesFolder: string;
    LastSaveFile: string;
  end;

  // ===========================================================================
  // 2. Match Balance Parameters (match_balance.json)
  // ===========================================================================
  TMentalityMod = record
    AttackBias: Double;
    DefenseBias: Double;
    CounterVulnerability: Double;
  end;

  TTempoMod = record
    PassAccuracy: Double;
    StaminaDrain: Double;
    DefenseSetChance: Double;
  end;

  TPressingMod = record
    TurnoverChance: Double;
    StaminaDrain: Double;
    LongBallVulnerability: Double;
  end;

  TPassingMod = record
    ShortPassBonus: Double;
    LongPassBonus: Double;
    PossessionBias: Double;
  end;

  TWidthMod = record
    CentralControl: Double;
    FlankExposure: Double;
    CrossFrequency: Double;
  end;

  TMatchBalanceConfig = record
    MatchDurationMinutes: Integer;
    TicksPerMinute: Integer;
    BellCurveSamples: Integer;
    // Stamina
    StaminaNormalThreshold: Double;
    StaminaPhysicalDropThreshold: Double;
    StaminaCriticalThreshold: Double;
    StaminaBaseDrainPerMin: Double;
    StaminaSprintDrain: Double;
    PhysicalPenaltyBelow65: Double;
    TechMentalPenaltyBelow45: Double;
    ErrorMultBelow45: Double;
    // Morale & Momentum
    HighMoraleVarScale: Double;
    LowMoraleVarScale: Double;
    GoalMoraleBoost: Integer;
    GoalMoraleDrop: Integer;
    MomentumMinMinutes: Integer;
    MomentumMaxMinutes: Integer;
    GoalWaveBonus: Double;
    RedCardWavePenalty: Double;
    CrucialSaveWaveBonus: Double;
    SubDampenFactor: Double;
    // O(1) Tactical Modifier Lookup Tables
    MentalityMods: array[TTacticMentality] of TMentalityMod;
    TempoMods: array[TTacticTempo] of TTempoMod;
    PressingMods: array[TTacticPressing] of TPressingMod;
    PassingMods: array[TTacticPassing] of TPassingMod;
    WidthMods: array[TTacticWidth] of TWidthMod;
    FamiliarityMaxBonus: Double;
    OutOfPositionPenalty: Double;
    // Zones & Set Pieces
    OverloadPassBonus: Double;
    ShotConvPenaltyBox: Double;
    ShotConvEdgeOfBox: Double;
    ShotConvFlank: Double;
    ShotConvLongRange: Double;
    PenaltyBaseSuccess: Double;
    DirectFKBaseSuccess: Double;
    CornerHeaderBaseSuccess: Double;
    // Fouls, Cards & Injuries
    BaseFoulChance: Double;
    LightFoulsForYellowMin: Integer;
    LightFoulsForYellowMax: Integer;
    YellowCautionPenalty: Double;
    DOGSORedChance: Double;
    BrutalTackleRedChance: Double;
    BaseCollisionInjuryChance: Double;
    MuscleInjuryStaminaThreshold: Double;
    MuscleInjurySpikeMult: Double;
    LightInjuryPhysicalPenalty: Double;
    LightInjuryWorsenPerMin: Double;
    // Ratings
    RatingBase: Double;
    UnratedSubMinute: Integer;
    GoalDiminishing: array[0..3] of Double;
    WeightGKSave: Double;
    WeightGKCleanSheet: Double;
    WeightGKConceded: Double;
    WeightDefTackle: Double;
    WeightDefInterception: Double;
    WeightDefCleanSheet: Double;
    WeightMidKeyPass: Double;
    WeightMidRecovery: Double;
    WeightFwdGoal: Double;
    WeightFwdAssist: Double;
    WeightFwdDribble: Double;
    WeightYellowCard: Double;
    WeightRedCard: Double;
    WeightMissedPenalty: Double;
    WeightErrorToGoal: Double;
  end;

  // ===========================================================================
  // 3. League & World Rules (league_rules.json)
  // ===========================================================================
  TTransferWindowRule = record
    Name: string;
    StartMonth: Byte;
    StartDay: Byte;
    EndMonth: Byte;
    EndDay: Byte;
  end;

  TLeagueRulesConfig = record
    SeasonStartMonth: Byte;
    SeasonStartDay: Byte;
    MatchStartMonth: Byte;
    MatchEndMonth: Byte;
    SeasonEndMonth: Byte;
    SeasonEndDay: Byte;
    AcademyIntakeMonth: Byte;
    AcademyIntakeDay: Byte;
    TransferWindows: array of TTransferWindowRule;
    // Finance
    FFPMaxWageRatio: Double;
    FFPWarningWageRatio: Double;
    BoardReserveRatio: Double;
    PromotionWageRise: Double;
    RelegationWageCut: Double;
    // Academy & Lifecycle
    IntakeMinPlayers: Integer;
    IntakeMaxPlayers: Integer;
    SquadFillerRatio: Double;
    RotationProspectRatio: Double;
    ClubStarProspectRatio: Double;
    WonderkidRatio: Double;
    RetireOutfieldAge: Integer;
    RetireGKAge: Integer;
    // Board Confidence
    WeightCompetition: Double;
    WeightFinance: Double;
    WeightPhilosophy: Double;
    BoardWarningThreshold: Integer;
    BoardUltimatumThreshold: Integer;
    BoardSackThreshold: Integer;
    BoardRequestUnlock: Integer;
  end;

  // ===========================================================================
  // 4. Regen Name Pools (regen_names.json)
  // ===========================================================================
  TRegenNatPool = record
    Code: string;
    Name: string;
    Weight: Integer;
    FirstNames: array of string;
    LastNames: array of string;
  end;

  TRegenNatPoolArray = array of TRegenNatPool;

  // ===========================================================================
  // TConfigManager - Centralized Configuration Loader & Cache
  // ===========================================================================
  TConfigManager = class
  private
    FBasePath: string;
    FSettings: TAppSettings;
    FFormations: TFormationDefArray;
    FMatchBalance: TMatchBalanceConfig;
    FLeagueRules: TLeagueRulesConfig;
    FRegenPools: TRegenNatPoolArray;
    FIsLoaded: Boolean;

    procedure InitDefaults;
    function LoadJSONFile(const ARelPath: string): TJSONData;
    procedure LoadSettingsINI;
    procedure LoadFormationsJSON;
    procedure LoadMatchBalanceJSON;
    procedure LoadLeagueRulesJSON;
    procedure LoadRegenNamesJSON;
  public
    constructor Create;
    destructor Destroy; override;

    procedure LoadAll;
    procedure SaveSettings;
    function ResolvePath(const ARelPath: string): string;
    function FindFormation(const AId: string; out ADef: TFormationDef): Boolean;

    property BasePath: string read FBasePath;
    property Settings: TAppSettings read FSettings write FSettings;
    property Formations: TFormationDefArray read FFormations;
    property MatchBalance: TMatchBalanceConfig read FMatchBalance;
    property LeagueRules: TLeagueRulesConfig read FLeagueRules;
    property RegenPools: TRegenNatPoolArray read FRegenPools;
    property IsLoaded: Boolean read FIsLoaded;
  end;

var
  ConfigManager: TConfigManager;

implementation

{ TConfigManager }

constructor TConfigManager.Create;
begin
  inherited Create;
  FBasePath := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  FIsLoaded := False;
  InitDefaults;
end;

destructor TConfigManager.Destroy;
begin
  SetLength(FFormations, 0);
  SetLength(FLeagueRules.TransferWindows, 0);
  SetLength(FRegenPools, 0);
  inherited Destroy;
end;

function TConfigManager.ResolvePath(const ARelPath: string): string;
begin
  if (Length(ARelPath) > 2) and (ARelPath[2] = ':') then
    Result := ARelPath
  else
    Result := FBasePath + ARelPath;
end;

procedure TConfigManager.InitDefaults;
begin
  // Default Application Settings
  FSettings.WindowWidth := 1366;
  FSettings.WindowHeight := 768;
  FSettings.Maximized := True;
  FSettings.ThemeFile := 'ui_theme.json';
  FSettings.CurrencySymbol := DEFAULT_CURRENCY_SYMBOL;
  FSettings.DateFormat := DEFAULT_DATE_FORMAT;
  FSettings.AudioEnabled := True;
  FSettings.MasterVolume := 80;
  FSettings.SFXVolume := 85;
  FSettings.AmbientVolume := 60;
  FSettings.SampleRate := 44100;
  FSettings.DefaultMatchSpeed := 2;
  FSettings.HighlightMode := 'Key';
  FSettings.ShowZoneDensityDefault := True;
  FSettings.ShowMotionArrowsDefault := True;
  FSettings.ShowPlayerRolesDefault := True;
  FSettings.AutoSaveEnabled := True;
  FSettings.AutoSaveIntervalDays := 14;
  FSettings.ConfirmFatalActions := True;
  FSettings.MasterDB := FILE_MASTER_DB;
  FSettings.SavesFolder := DIR_SAVES;
  FSettings.LastSaveFile := '';

  // Default Match Balance
  FMatchBalance.MatchDurationMinutes := MATCH_DURATION_MINUTES;
  FMatchBalance.TicksPerMinute := MATCH_TICKS_PER_MINUTE;
  FMatchBalance.BellCurveSamples := 3;
  FMatchBalance.StaminaNormalThreshold := STAMINA_NORMAL_MIN;
  FMatchBalance.StaminaPhysicalDropThreshold := STAMINA_DROP_THRESHOLD;
  FMatchBalance.StaminaCriticalThreshold := STAMINA_CRITICAL_MIN;
  FMatchBalance.StaminaBaseDrainPerMin := 0.42;
  FMatchBalance.StaminaSprintDrain := 0.65;
  FMatchBalance.PhysicalPenaltyBelow65 := 0.15;
  FMatchBalance.TechMentalPenaltyBelow45 := 0.25;
  FMatchBalance.ErrorMultBelow45 := 1.65;
  FMatchBalance.HighMoraleVarScale := 0.75;
  FMatchBalance.LowMoraleVarScale := 1.45;
  FMatchBalance.GoalMoraleBoost := 8;
  FMatchBalance.GoalMoraleDrop := -6;
  FMatchBalance.MomentumMinMinutes := 5;
  FMatchBalance.MomentumMaxMinutes := 10;
  FMatchBalance.GoalWaveBonus := 0.12;
  FMatchBalance.RedCardWavePenalty := -0.15;
  FMatchBalance.CrucialSaveWaveBonus := 0.08;
  FMatchBalance.SubDampenFactor := 0.50;
  FMatchBalance.FamiliarityMaxBonus := 0.12;
  FMatchBalance.OutOfPositionPenalty := 0.20;
  FMatchBalance.OverloadPassBonus := 0.08;
  FMatchBalance.ShotConvPenaltyBox := 0.24;
  FMatchBalance.ShotConvEdgeOfBox := 0.09;
  FMatchBalance.ShotConvFlank := 0.06;
  FMatchBalance.ShotConvLongRange := 0.02;
  FMatchBalance.PenaltyBaseSuccess := 0.78;
  FMatchBalance.DirectFKBaseSuccess := 0.11;
  FMatchBalance.CornerHeaderBaseSuccess := 0.14;
  FMatchBalance.BaseFoulChance := 0.18;
  FMatchBalance.LightFoulsForYellowMin := 3;
  FMatchBalance.LightFoulsForYellowMax := 4;
  FMatchBalance.YellowCautionPenalty := 0.15;
  FMatchBalance.DOGSORedChance := 0.85;
  FMatchBalance.BrutalTackleRedChance := 0.65;
  FMatchBalance.BaseCollisionInjuryChance := 0.004;
  FMatchBalance.MuscleInjuryStaminaThreshold := STAMINA_INJURY_RISK;
  FMatchBalance.MuscleInjurySpikeMult := 2.50;
  FMatchBalance.LightInjuryPhysicalPenalty := 0.35;
  FMatchBalance.LightInjuryWorsenPerMin := 0.03;
  FMatchBalance.RatingBase := RATING_BASE;
  FMatchBalance.UnratedSubMinute := RATING_UNRATED_SUB_MIN;
  FMatchBalance.GoalDiminishing[0] := 1.00;
  FMatchBalance.GoalDiminishing[1] := 0.70;
  FMatchBalance.GoalDiminishing[2] := 0.45;
  FMatchBalance.GoalDiminishing[3] := 0.25;
  FMatchBalance.WeightGKSave := 0.28;
  FMatchBalance.WeightGKCleanSheet := 0.65;
  FMatchBalance.WeightGKConceded := -0.30;
  FMatchBalance.WeightDefTackle := 0.14;
  FMatchBalance.WeightDefInterception := 0.12;
  FMatchBalance.WeightDefCleanSheet := 0.50;
  FMatchBalance.WeightMidKeyPass := 0.22;
  FMatchBalance.WeightMidRecovery := 0.10;
  FMatchBalance.WeightFwdGoal := 0.85;
  FMatchBalance.WeightFwdAssist := 0.55;
  FMatchBalance.WeightFwdDribble := 0.12;
  FMatchBalance.WeightYellowCard := -0.25;
  FMatchBalance.WeightRedCard := -1.50;
  FMatchBalance.WeightMissedPenalty := -0.80;
  FMatchBalance.WeightErrorToGoal := -0.90;

  // Default League Rules
  FLeagueRules.SeasonStartMonth := 7;
  FLeagueRules.SeasonStartDay := 1;
  FLeagueRules.MatchStartMonth := 8;
  FLeagueRules.MatchEndMonth := 5;
  FLeagueRules.SeasonEndMonth := 6;
  FLeagueRules.SeasonEndDay := 30;
  FLeagueRules.AcademyIntakeMonth := 3;
  FLeagueRules.AcademyIntakeDay := 15;
  FLeagueRules.FFPMaxWageRatio := FFP_WAGE_LIMIT_RATIO;
  FLeagueRules.FFPWarningWageRatio := FFP_WAGE_WARNING_RATIO;
  FLeagueRules.BoardReserveRatio := BOARD_RESERVE_RATIO;
  FLeagueRules.PromotionWageRise := 0.20;
  FLeagueRules.RelegationWageCut := 0.30;
  FLeagueRules.IntakeMinPlayers := 6;
  FLeagueRules.IntakeMaxPlayers := 10;
  FLeagueRules.SquadFillerRatio := 0.55;
  FLeagueRules.RotationProspectRatio := 0.30;
  FLeagueRules.ClubStarProspectRatio := 0.12;
  FLeagueRules.WonderkidRatio := 0.03;
  FLeagueRules.RetireOutfieldAge := AGE_RETIRE_OUTFIELD;
  FLeagueRules.RetireGKAge := AGE_RETIRE_GK;
  FLeagueRules.WeightCompetition := 0.55;
  FLeagueRules.WeightFinance := 0.25;
  FLeagueRules.WeightPhilosophy := 0.20;
  FLeagueRules.BoardWarningThreshold := BOARD_WARNING_LIMIT;
  FLeagueRules.BoardUltimatumThreshold := BOARD_ULTIMATUM_LIMIT;
  FLeagueRules.BoardSackThreshold := BOARD_SACK_LIMIT;
  FLeagueRules.BoardRequestUnlock := BOARD_REQUEST_UNLOCK;
end;

function TConfigManager.LoadJSONFile(const ARelPath: string): TJSONData;
var
  FullPath: string;
  FS: TFileStream;
begin
  Result := nil;
  FullPath := ResolvePath(ARelPath);
  if not FileExists(FullPath) then
    Exit;

  FS := TFileStream.Create(FullPath, fmOpenRead or fmShareDenyWrite);
  try
    Result := GetJSON(FS);
  finally
    FS.Free;
  end;
end;

procedure TConfigManager.LoadSettingsINI;
var
  Ini: TIniFile;
  FullPath: string;
begin
  FullPath := ResolvePath(FILE_SETTINGS_INI);
  if not FileExists(FullPath) then
    Exit;

  Ini := TIniFile.Create(FullPath);
  try
    FSettings.WindowWidth := Ini.ReadInteger('Display', 'WindowWidth', FSettings.WindowWidth);
    FSettings.WindowHeight := Ini.ReadInteger('Display', 'WindowHeight', FSettings.WindowHeight);
    FSettings.Maximized := Ini.ReadBool('Display', 'Maximized', FSettings.Maximized);
    FSettings.ThemeFile := Ini.ReadString('Display', 'ThemeFile', FSettings.ThemeFile);
    FSettings.CurrencySymbol := Ini.ReadString('Display', 'CurrencySymbol', FSettings.CurrencySymbol);
    FSettings.DateFormat := Ini.ReadString('Display', 'DateFormat', FSettings.DateFormat);

    FSettings.AudioEnabled := Ini.ReadBool('Audio', 'Enabled', FSettings.AudioEnabled);
    FSettings.MasterVolume := Ini.ReadInteger('Audio', 'MasterVolume', FSettings.MasterVolume);
    FSettings.SFXVolume := Ini.ReadInteger('Audio', 'SFXVolume', FSettings.SFXVolume);
    FSettings.AmbientVolume := Ini.ReadInteger('Audio', 'AmbientVolume', FSettings.AmbientVolume);
    FSettings.SampleRate := Ini.ReadInteger('Audio', 'SampleRate', FSettings.SampleRate);

    FSettings.DefaultMatchSpeed := Ini.ReadInteger('Gameplay', 'DefaultMatchSpeed', FSettings.DefaultMatchSpeed);
    FSettings.HighlightMode := Ini.ReadString('Gameplay', 'HighlightMode', FSettings.HighlightMode);
    FSettings.ShowZoneDensityDefault := Ini.ReadBool('Gameplay', 'ShowZoneDensityDefault', FSettings.ShowZoneDensityDefault);
    FSettings.ShowMotionArrowsDefault := Ini.ReadBool('Gameplay', 'ShowMotionArrowsDefault', FSettings.ShowMotionArrowsDefault);
    FSettings.ShowPlayerRolesDefault := Ini.ReadBool('Gameplay', 'ShowPlayerRolesDefault', FSettings.ShowPlayerRolesDefault);
    FSettings.AutoSaveEnabled := Ini.ReadBool('Gameplay', 'AutoSaveEnabled', FSettings.AutoSaveEnabled);
    FSettings.AutoSaveIntervalDays := Ini.ReadInteger('Gameplay', 'AutoSaveIntervalDays', FSettings.AutoSaveIntervalDays);
    FSettings.ConfirmFatalActions := Ini.ReadBool('Gameplay', 'ConfirmFatalActions', FSettings.ConfirmFatalActions);

    FSettings.MasterDB := Ini.ReadString('Database', 'MasterDB', FSettings.MasterDB);
    FSettings.SavesFolder := Ini.ReadString('Database', 'SavesFolder', FSettings.SavesFolder);
    FSettings.LastSaveFile := Ini.ReadString('Database', 'LastSaveFile', FSettings.LastSaveFile);
  finally
    Ini.Free;
  end;
end;

procedure TConfigManager.SaveSettings;
var
  Ini: TIniFile;
  FullPath: string;
begin
  FullPath := ResolvePath(FILE_SETTINGS_INI);
  ForceDirectories(ExtractFilePath(FullPath));

  Ini := TIniFile.Create(FullPath);
  try
    Ini.WriteInteger('Display', 'WindowWidth', FSettings.WindowWidth);
    Ini.WriteInteger('Display', 'WindowHeight', FSettings.WindowHeight);
    Ini.WriteBool('Display', 'Maximized', FSettings.Maximized);
    Ini.WriteString('Display', 'ThemeFile', FSettings.ThemeFile);
    Ini.WriteString('Display', 'CurrencySymbol', FSettings.CurrencySymbol);
    Ini.WriteString('Display', 'DateFormat', FSettings.DateFormat);

    Ini.WriteBool('Audio', 'Enabled', FSettings.AudioEnabled);
    Ini.WriteInteger('Audio', 'MasterVolume', FSettings.MasterVolume);
    Ini.WriteInteger('Audio', 'SFXVolume', FSettings.SFXVolume);
    Ini.WriteInteger('Audio', 'AmbientVolume', FSettings.AmbientVolume);
    Ini.WriteInteger('Audio', 'SampleRate', FSettings.SampleRate);

    Ini.WriteInteger('Gameplay', 'DefaultMatchSpeed', FSettings.DefaultMatchSpeed);
    Ini.WriteString('Gameplay', 'HighlightMode', FSettings.HighlightMode);
    Ini.WriteBool('Gameplay', 'ShowZoneDensityDefault', FSettings.ShowZoneDensityDefault);
    Ini.WriteBool('Gameplay', 'ShowMotionArrowsDefault', FSettings.ShowMotionArrowsDefault);
    Ini.WriteBool('Gameplay', 'ShowPlayerRolesDefault', FSettings.ShowPlayerRolesDefault);
    Ini.WriteBool('Gameplay', 'AutoSaveEnabled', FSettings.AutoSaveEnabled);
    Ini.WriteInteger('Gameplay', 'AutoSaveIntervalDays', FSettings.AutoSaveIntervalDays);
    Ini.WriteBool('Gameplay', 'ConfirmFatalActions', FSettings.ConfirmFatalActions);

    Ini.WriteString('Database', 'MasterDB', FSettings.MasterDB);
    Ini.WriteString('Database', 'SavesFolder', FSettings.SavesFolder);
    Ini.WriteString('Database', 'LastSaveFile', FSettings.LastSaveFile);
  finally
    Ini.Free;
  end;
end;

procedure TConfigManager.LoadFormationsJSON;
var
  RootData: TJSONData;
  RootObj, FmtObj, SlotObj: TJSONObject;
  FmtArr, SlotArr: TJSONArray;
  I, J, SlotIdx: Integer;
begin
  RootData := LoadJSONFile(FILE_FORMATIONS_JSON);
  if (RootData = nil) or not (RootData is TJSONObject) then
  begin
    RootData.Free;
    Exit;
  end;

  try
    RootObj := TJSONObject(RootData);
    FmtArr := RootObj.Get('formations', TJSONArray(nil));
    if FmtArr = nil then
      Exit;

    SetLength(FFormations, FmtArr.Count);
    for I := 0 to FmtArr.Count - 1 do
    begin
      FmtObj := FmtArr.Objects[I];
      FFormations[I].Id := FmtObj.Get('id', '');
      FFormations[I].Name := FmtObj.Get('name', '');
      FFormations[I].Style := FmtObj.Get('style', 'Balanced');

      SlotArr := FmtObj.Get('slots', TJSONArray(nil));
      if SlotArr <> nil then
      begin
        for J := 0 to SlotArr.Count - 1 do
        begin
          SlotObj := SlotArr.Objects[J];
          SlotIdx := SlotObj.Get('slot', J + 1);
          if (SlotIdx >= 1) and (SlotIdx <= STARTING_XI_COUNT) then
          begin
            FFormations[I].Slots[SlotIdx].SlotIndex := Byte(SlotIdx);
            FFormations[I].Slots[SlotIdx].Position := StrToPos(SlotObj.Get('pos', 'CM'));
            FFormations[I].Slots[SlotIdx].DefaultRole := SlotObj.Get('default_role', '');
            FFormations[I].Slots[SlotIdx].BaseZone := Byte(SlotObj.Get('base_zone', 8));
            FFormations[I].Slots[SlotIdx].AttackZone := Byte(SlotObj.Get('attack_zone', 5));
            FFormations[I].Slots[SlotIdx].DefenseZone := Byte(SlotObj.Get('defense_zone', 11));
            FFormations[I].Slots[SlotIdx].NormX := Single(SlotObj.Get('x', 0.5));
            FFormations[I].Slots[SlotIdx].NormY := Single(SlotObj.Get('y', 0.5));
          end;
        end;
      end;
    end;
  finally
    RootData.Free;
  end;
end;

procedure TConfigManager.LoadMatchBalanceJSON;
  procedure ParseMentality(AParent: TJSONObject; const AKey: string; AIdx: TTacticMentality);
  var
    O: TJSONObject;
  begin
    O := AParent.Get(AKey, TJSONObject(nil));
    if O <> nil then
    begin
      FMatchBalance.MentalityMods[AIdx].AttackBias := O.Get('attack_bias', 1.0);
      FMatchBalance.MentalityMods[AIdx].DefenseBias := O.Get('defense_bias', 1.0);
      FMatchBalance.MentalityMods[AIdx].CounterVulnerability := O.Get('counter_vulnerability', 1.0);
    end;
  end;

  procedure ParseTempo(AParent: TJSONObject; const AKey: string; AIdx: TTacticTempo);
  var
    O: TJSONObject;
  begin
    O := AParent.Get(AKey, TJSONObject(nil));
    if O <> nil then
    begin
      FMatchBalance.TempoMods[AIdx].PassAccuracy := O.Get('pass_accuracy', 1.0);
      FMatchBalance.TempoMods[AIdx].StaminaDrain := O.Get('stamina_drain', 1.0);
      FMatchBalance.TempoMods[AIdx].DefenseSetChance := O.Get('defense_set_chance', 1.0);
    end;
  end;

  procedure ParsePressing(AParent: TJSONObject; const AKey: string; AIdx: TTacticPressing);
  var
    O: TJSONObject;
  begin
    O := AParent.Get(AKey, TJSONObject(nil));
    if O <> nil then
    begin
      FMatchBalance.PressingMods[AIdx].TurnoverChance := O.Get('turnover_chance', 1.0);
      FMatchBalance.PressingMods[AIdx].StaminaDrain := O.Get('stamina_drain', 1.0);
      FMatchBalance.PressingMods[AIdx].LongBallVulnerability := O.Get('long_ball_vulnerability', 1.0);
    end;
  end;

  procedure ParsePassing(AParent: TJSONObject; const AKey: string; AIdx: TTacticPassing);
  var
    O: TJSONObject;
  begin
    O := AParent.Get(AKey, TJSONObject(nil));
    if O <> nil then
    begin
      FMatchBalance.PassingMods[AIdx].ShortPassBonus := O.Get('short_pass_bonus', 1.0);
      FMatchBalance.PassingMods[AIdx].LongPassBonus := O.Get('long_pass_bonus', 1.0);
      FMatchBalance.PassingMods[AIdx].PossessionBias := O.Get('possession_bias', 1.0);
    end;
  end;

  procedure ParseWidth(AParent: TJSONObject; const AKey: string; AIdx: TTacticWidth);
  var
    O: TJSONObject;
  begin
    O := AParent.Get(AKey, TJSONObject(nil));
    if O <> nil then
    begin
      FMatchBalance.WidthMods[AIdx].CentralControl := O.Get('central_control', 1.0);
      FMatchBalance.WidthMods[AIdx].FlankExposure := O.Get('flank_exposure', 1.0);
      FMatchBalance.WidthMods[AIdx].CrossFrequency := O.Get('cross_frequency', 1.0);
    end;
  end;

var
  RootData: TJSONData;
  RootObj, Sec, Sub: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
begin
  RootData := LoadJSONFile(FILE_MATCH_BALANCE_JSON);
  if (RootData = nil) or not (RootData is TJSONObject) then
  begin
    RootData.Free;
    Exit;
  end;

  try
    RootObj := TJSONObject(RootData);

    Sec := RootObj.Get('meta', TJSONObject(nil));
    if Sec <> nil then
    begin
      FMatchBalance.MatchDurationMinutes := Sec.Get('match_duration_minutes', FMatchBalance.MatchDurationMinutes);
      FMatchBalance.TicksPerMinute := Sec.Get('ticks_per_minute', FMatchBalance.TicksPerMinute);
      FMatchBalance.BellCurveSamples := Sec.Get('bell_curve_samples', FMatchBalance.BellCurveSamples);
    end;

    Sec := RootObj.Get('stamina', TJSONObject(nil));
    if Sec <> nil then
    begin
      FMatchBalance.StaminaNormalThreshold := Sec.Get('normal_threshold', FMatchBalance.StaminaNormalThreshold);
      FMatchBalance.StaminaPhysicalDropThreshold := Sec.Get('physical_drop_threshold', FMatchBalance.StaminaPhysicalDropThreshold);
      FMatchBalance.StaminaCriticalThreshold := Sec.Get('critical_threshold', FMatchBalance.StaminaCriticalThreshold);
      FMatchBalance.StaminaBaseDrainPerMin := Sec.Get('base_drain_per_minute', FMatchBalance.StaminaBaseDrainPerMin);
      FMatchBalance.StaminaSprintDrain := Sec.Get('sprint_action_drain', FMatchBalance.StaminaSprintDrain);
      FMatchBalance.PhysicalPenaltyBelow65 := Sec.Get('physical_penalty_below_65', FMatchBalance.PhysicalPenaltyBelow65);
      FMatchBalance.TechMentalPenaltyBelow45 := Sec.Get('technical_mental_penalty_below_45', FMatchBalance.TechMentalPenaltyBelow45);
      FMatchBalance.ErrorMultBelow45 := Sec.Get('error_rate_multiplier_below_45', FMatchBalance.ErrorMultBelow45);
    end;

    Sec := RootObj.Get('morale', TJSONObject(nil));
    if Sec <> nil then
    begin
      FMatchBalance.HighMoraleVarScale := Sec.Get('high_morale_variance_scale', FMatchBalance.HighMoraleVarScale);
      FMatchBalance.LowMoraleVarScale := Sec.Get('low_morale_variance_scale', FMatchBalance.LowMoraleVarScale);
      FMatchBalance.GoalMoraleBoost := Sec.Get('goal_scored_boost', FMatchBalance.GoalMoraleBoost);
      FMatchBalance.GoalMoraleDrop := Sec.Get('goal_conceded_drop', FMatchBalance.GoalMoraleDrop);
    end;

    Sec := RootObj.Get('momentum', TJSONObject(nil));
    if Sec <> nil then
    begin
      FMatchBalance.MomentumMinMinutes := Sec.Get('duration_minutes_min', FMatchBalance.MomentumMinMinutes);
      FMatchBalance.MomentumMaxMinutes := Sec.Get('duration_minutes_max', FMatchBalance.MomentumMaxMinutes);
      FMatchBalance.GoalWaveBonus := Sec.Get('goal_wave_bonus', FMatchBalance.GoalWaveBonus);
      FMatchBalance.RedCardWavePenalty := Sec.Get('red_card_wave_penalty', FMatchBalance.RedCardWavePenalty);
      FMatchBalance.CrucialSaveWaveBonus := Sec.Get('crucial_save_wave_bonus', FMatchBalance.CrucialSaveWaveBonus);
      FMatchBalance.SubDampenFactor := Sec.Get('substitution_dampen_factor', FMatchBalance.SubDampenFactor);
    end;

    Sec := RootObj.Get('tactics_modifiers', TJSONObject(nil));
    if Sec <> nil then
    begin
      FMatchBalance.FamiliarityMaxBonus := Sec.Get('familiarity_max_bonus', FMatchBalance.FamiliarityMaxBonus);
      FMatchBalance.OutOfPositionPenalty := Sec.Get('out_of_position_penalty', FMatchBalance.OutOfPositionPenalty);

      Sub := Sec.Get('mentality', TJSONObject(nil));
      if Sub <> nil then
      begin
        ParseMentality(Sub, 'defensive', tmDefensive);
        ParseMentality(Sub, 'balanced', tmBalanced);
        ParseMentality(Sub, 'attacking', tmAttacking);
        ParseMentality(Sub, 'very_attacking', tmVeryAttacking);
      end;

      Sub := Sec.Get('tempo', TJSONObject(nil));
      if Sub <> nil then
      begin
        ParseTempo(Sub, 'slow', ttSlow);
        ParseTempo(Sub, 'normal', ttNormal);
        ParseTempo(Sub, 'fast', ttFast);
        ParseTempo(Sub, 'very_fast', ttVeryFast);
      end;

      Sub := Sec.Get('pressing', TJSONObject(nil));
      if Sub <> nil then
      begin
        ParsePressing(Sub, 'low', tpLow);
        ParsePressing(Sub, 'mid_block', tpMidBlock);
        ParsePressing(Sub, 'high_press', tpHighPress);
        ParsePressing(Sub, 'overload', tpOverload);
      end;

      Sub := Sec.Get('passing_style', TJSONObject(nil));
      if Sub <> nil then
      begin
        ParsePassing(Sub, 'short', tpsShort);
        ParsePassing(Sub, 'mixed', tpsMixed);
        ParsePassing(Sub, 'long', tpsLong);
      end;

      Sub := Sec.Get('width', TJSONObject(nil));
      if Sub <> nil then
      begin
        ParseWidth(Sub, 'narrow', twNarrow);
        ParseWidth(Sub, 'standard', twStandard);
        ParseWidth(Sub, 'wide', twWide);
      end;
    end;

    Sec := RootObj.Get('zones_18', TJSONObject(nil));
    if Sec <> nil then
    begin
      FMatchBalance.OverloadPassBonus := Sec.Get('overload_pass_bonus_per_player', FMatchBalance.OverloadPassBonus);
      Sub := Sec.Get('shot_base_conversion', TJSONObject(nil));
      if Sub <> nil then
      begin
        FMatchBalance.ShotConvPenaltyBox := Sub.Get('penalty_box', FMatchBalance.ShotConvPenaltyBox);
        FMatchBalance.ShotConvEdgeOfBox := Sub.Get('edge_of_box', FMatchBalance.ShotConvEdgeOfBox);
        FMatchBalance.ShotConvFlank := Sub.Get('flank_attack', FMatchBalance.ShotConvFlank);
        FMatchBalance.ShotConvLongRange := Sub.Get('long_range', FMatchBalance.ShotConvLongRange);
      end;
    end;

    Sec := RootObj.Get('set_pieces', TJSONObject(nil));
    if Sec <> nil then
    begin
      FMatchBalance.PenaltyBaseSuccess := Sec.Get('penalty_base_success', FMatchBalance.PenaltyBaseSuccess);
      FMatchBalance.DirectFKBaseSuccess := Sec.Get('direct_free_kick_base_success', FMatchBalance.DirectFKBaseSuccess);
      FMatchBalance.CornerHeaderBaseSuccess := Sec.Get('corner_header_base_success', FMatchBalance.CornerHeaderBaseSuccess);
    end;

    Sec := RootObj.Get('fouls_and_cards', TJSONObject(nil));
    if Sec <> nil then
    begin
      FMatchBalance.BaseFoulChance := Sec.Get('base_foul_chance_on_tackle', FMatchBalance.BaseFoulChance);
      FMatchBalance.LightFoulsForYellowMin := Sec.Get('light_fouls_for_yellow_min', FMatchBalance.LightFoulsForYellowMin);
      FMatchBalance.LightFoulsForYellowMax := Sec.Get('light_fouls_for_yellow_max', FMatchBalance.LightFoulsForYellowMax);
      FMatchBalance.YellowCautionPenalty := Sec.Get('yellow_card_caution_tackle_penalty', FMatchBalance.YellowCautionPenalty);
      FMatchBalance.DOGSORedChance := Sec.Get('dogso_direct_red_chance', FMatchBalance.DOGSORedChance);
      FMatchBalance.BrutalTackleRedChance := Sec.Get('brutal_tackle_direct_red_chance', FMatchBalance.BrutalTackleRedChance);
    end;

    Sec := RootObj.Get('injuries', TJSONObject(nil));
    if Sec <> nil then
    begin
      FMatchBalance.BaseCollisionInjuryChance := Sec.Get('base_collision_chance_per_duel', FMatchBalance.BaseCollisionInjuryChance);
      FMatchBalance.MuscleInjuryStaminaThreshold := Sec.Get('muscle_injury_threshold_stamina', FMatchBalance.MuscleInjuryStaminaThreshold);
      FMatchBalance.MuscleInjurySpikeMult := Sec.Get('muscle_injury_spike_multiplier', FMatchBalance.MuscleInjurySpikeMult);
      FMatchBalance.LightInjuryPhysicalPenalty := Sec.Get('light_injury_physical_penalty', FMatchBalance.LightInjuryPhysicalPenalty);
      FMatchBalance.LightInjuryWorsenPerMin := Sec.Get('light_injury_worsen_chance_per_minute', FMatchBalance.LightInjuryWorsenPerMin);
    end;

    Sec := RootObj.Get('ratings', TJSONObject(nil));
    if Sec <> nil then
    begin
      FMatchBalance.RatingBase := Sec.Get('base_rating', FMatchBalance.RatingBase);
      FMatchBalance.UnratedSubMinute := Sec.Get('unrated_sub_minute_threshold', FMatchBalance.UnratedSubMinute);

      Arr := Sec.Get('goal_diminishing_returns', TJSONArray(nil));
      if Arr <> nil then
        for I := 0 to 3 do
          if I < Arr.Count then
            FMatchBalance.GoalDiminishing[I] := Arr.Floats[I];

      Sub := Sec.Get('weights', TJSONObject(nil));
      if Sub <> nil then
      begin
        FMatchBalance.WeightGKSave := Sub.Get('gk_save', FMatchBalance.WeightGKSave);
        FMatchBalance.WeightGKCleanSheet := Sub.Get('gk_clean_sheet', FMatchBalance.WeightGKCleanSheet);
        FMatchBalance.WeightGKConceded := Sub.Get('gk_conceded', FMatchBalance.WeightGKConceded);
        FMatchBalance.WeightDefTackle := Sub.Get('def_tackle_won', FMatchBalance.WeightDefTackle);
        FMatchBalance.WeightDefInterception := Sub.Get('def_interception', FMatchBalance.WeightDefInterception);
        FMatchBalance.WeightDefCleanSheet := Sub.Get('def_clean_sheet', FMatchBalance.WeightDefCleanSheet);
        FMatchBalance.WeightMidKeyPass := Sub.Get('mid_key_pass', FMatchBalance.WeightMidKeyPass);
        FMatchBalance.WeightMidRecovery := Sub.Get('mid_ball_recovery', FMatchBalance.WeightMidRecovery);
        FMatchBalance.WeightFwdGoal := Sub.Get('fwd_goal', FMatchBalance.WeightFwdGoal);
        FMatchBalance.WeightFwdAssist := Sub.Get('fwd_assist', FMatchBalance.WeightFwdAssist);
        FMatchBalance.WeightFwdDribble := Sub.Get('fwd_dribble_won', FMatchBalance.WeightFwdDribble);
        FMatchBalance.WeightYellowCard := Sub.Get('yellow_card', FMatchBalance.WeightYellowCard);
        FMatchBalance.WeightRedCard := Sub.Get('red_card', FMatchBalance.WeightRedCard);
        FMatchBalance.WeightMissedPenalty := Sub.Get('missed_penalty', FMatchBalance.WeightMissedPenalty);
        FMatchBalance.WeightErrorToGoal := Sub.Get('error_leading_to_goal', FMatchBalance.WeightErrorToGoal);
      end;
    end;
  finally
    RootData.Free;
  end;
end;

procedure TConfigManager.LoadLeagueRulesJSON;
var
  RootData: TJSONData;
  RootObj, Sec, Sub, WinObj: TJSONObject;
  WinArr: TJSONArray;
  I: Integer;
begin
  RootData := LoadJSONFile(FILE_LEAGUE_RULES_JSON);
  if (RootData = nil) or not (RootData is TJSONObject) then
  begin
    RootData.Free;
    Exit;
  end;

  try
    RootObj := TJSONObject(RootData);

    Sec := RootObj.Get('season_calendar', TJSONObject(nil));
    if Sec <> nil then
    begin
      FLeagueRules.SeasonStartMonth := Byte(Sec.Get('start_month', FLeagueRules.SeasonStartMonth));
      FLeagueRules.SeasonStartDay := Byte(Sec.Get('start_day', FLeagueRules.SeasonStartDay));
      FLeagueRules.MatchStartMonth := Byte(Sec.Get('match_season_start_month', FLeagueRules.MatchStartMonth));
      FLeagueRules.MatchEndMonth := Byte(Sec.Get('match_season_end_month', FLeagueRules.MatchEndMonth));
      FLeagueRules.SeasonEndMonth := Byte(Sec.Get('end_month', FLeagueRules.SeasonEndMonth));
      FLeagueRules.SeasonEndDay := Byte(Sec.Get('end_day', FLeagueRules.SeasonEndDay));
      FLeagueRules.AcademyIntakeMonth := Byte(Sec.Get('academy_intake_month', FLeagueRules.AcademyIntakeMonth));
      FLeagueRules.AcademyIntakeDay := Byte(Sec.Get('academy_intake_day', FLeagueRules.AcademyIntakeDay));

      WinArr := Sec.Get('transfer_windows', TJSONArray(nil));
      if WinArr <> nil then
      begin
        SetLength(FLeagueRules.TransferWindows, WinArr.Count);
        for I := 0 to WinArr.Count - 1 do
        begin
          WinObj := WinArr.Objects[I];
          FLeagueRules.TransferWindows[I].Name := WinObj.Get('name', '');
          FLeagueRules.TransferWindows[I].StartMonth := Byte(WinObj.Get('start_month', 7));
          FLeagueRules.TransferWindows[I].StartDay := Byte(WinObj.Get('start_day', 1));
          FLeagueRules.TransferWindows[I].EndMonth := Byte(WinObj.Get('end_month', 8));
          FLeagueRules.TransferWindows[I].EndDay := Byte(WinObj.Get('end_day', 31));
        end;
      end;
    end;

    Sec := RootObj.Get('financial_rules', TJSONObject(nil));
    if Sec <> nil then
    begin
      FLeagueRules.FFPMaxWageRatio := Sec.Get('ffp_max_wage_to_revenue_ratio', FLeagueRules.FFPMaxWageRatio);
      FLeagueRules.FFPWarningWageRatio := Sec.Get('ffp_warning_wage_to_revenue_ratio', FLeagueRules.FFPWarningWageRatio);
      FLeagueRules.BoardReserveRatio := Sec.Get('board_operational_reserve_ratio', FLeagueRules.BoardReserveRatio);
      FLeagueRules.PromotionWageRise := Sec.Get('promotion_wage_rise_ratio', FLeagueRules.PromotionWageRise);
      FLeagueRules.RelegationWageCut := Sec.Get('relegation_wage_cut_ratio', FLeagueRules.RelegationWageCut);
    end;

    Sec := RootObj.Get('academy_and_lifecycle', TJSONObject(nil));
    if Sec <> nil then
    begin
      FLeagueRules.IntakeMinPlayers := Sec.Get('intake_min_players', FLeagueRules.IntakeMinPlayers);
      FLeagueRules.IntakeMaxPlayers := Sec.Get('intake_max_players', FLeagueRules.IntakeMaxPlayers);
      FLeagueRules.RetireOutfieldAge := Sec.Get('retirement_age_outfield_start', FLeagueRules.RetireOutfieldAge);
      FLeagueRules.RetireGKAge := Sec.Get('retirement_age_gk_start', FLeagueRules.RetireGKAge);

      Sub := Sec.Get('quality_pyramid', TJSONObject(nil));
      if Sub <> nil then
      begin
        FLeagueRules.SquadFillerRatio := Sub.Get('squad_filler_ratio', FLeagueRules.SquadFillerRatio);
        FLeagueRules.RotationProspectRatio := Sub.Get('rotation_prospect_ratio', FLeagueRules.RotationProspectRatio);
        FLeagueRules.ClubStarProspectRatio := Sub.Get('club_star_prospect_ratio', FLeagueRules.ClubStarProspectRatio);
        FLeagueRules.WonderkidRatio := Sub.Get('wonderkid_ratio', FLeagueRules.WonderkidRatio);
      end;
    end;

    Sec := RootObj.Get('board_confidence', TJSONObject(nil));
    if Sec <> nil then
    begin
      FLeagueRules.BoardWarningThreshold := Sec.Get('warning_threshold', FLeagueRules.BoardWarningThreshold);
      FLeagueRules.BoardUltimatumThreshold := Sec.Get('ultimatum_threshold', FLeagueRules.BoardUltimatumThreshold);
      FLeagueRules.BoardSackThreshold := Sec.Get('sack_threshold', FLeagueRules.BoardSackThreshold);
      FLeagueRules.BoardRequestUnlock := Sec.Get('request_unlock_threshold', FLeagueRules.BoardRequestUnlock);

      Sub := Sec.Get('weights', TJSONObject(nil));
      if Sub <> nil then
      begin
        FLeagueRules.WeightCompetition := Sub.Get('competition_performance', FLeagueRules.WeightCompetition);
        FLeagueRules.WeightFinance := Sub.Get('financial_health', FLeagueRules.WeightFinance);
        FLeagueRules.WeightPhilosophy := Sub.Get('club_philosophy', FLeagueRules.WeightPhilosophy);
      end;
    end;
  finally
    RootData.Free;
  end;
end;

procedure TConfigManager.LoadRegenNamesJSON;
var
  RootData: TJSONData;
  RootObj, PoolsObj, NatObj, PoolObj: TJSONObject;
  NatArr, FirstArr, LastArr: TJSONArray;
  I, J: Integer;
begin
  RootData := LoadJSONFile(FILE_REGEN_NAMES_JSON);
  if (RootData = nil) or not (RootData is TJSONObject) then
  begin
    RootData.Free;
    Exit;
  end;

  try
    RootObj := TJSONObject(RootData);
    NatArr := RootObj.Get('nationalities', TJSONArray(nil));
    PoolsObj := RootObj.Get('pools', TJSONObject(nil));
    if (NatArr = nil) or (PoolsObj = nil) then
      Exit;

    SetLength(FRegenPools, NatArr.Count);
    for I := 0 to NatArr.Count - 1 do
    begin
      NatObj := NatArr.Objects[I];
      FRegenPools[I].Code := NatObj.Get('code', 'ENG');
      FRegenPools[I].Name := NatObj.Get('name', 'England');
      FRegenPools[I].Weight := NatObj.Get('weight', 10);

      PoolObj := PoolsObj.Get(FRegenPools[I].Code, TJSONObject(nil));
      if PoolObj <> nil then
      begin
        FirstArr := PoolObj.Get('first_names', TJSONArray(nil));
        if FirstArr <> nil then
        begin
          SetLength(FRegenPools[I].FirstNames, FirstArr.Count);
          for J := 0 to FirstArr.Count - 1 do
            FRegenPools[I].FirstNames[J] := FirstArr.Strings[J];
        end;

        LastArr := PoolObj.Get('last_names', TJSONArray(nil));
        if LastArr <> nil then
        begin
          SetLength(FRegenPools[I].LastNames, LastArr.Count);
          for J := 0 to LastArr.Count - 1 do
            FRegenPools[I].LastNames[J] := LastArr.Strings[J];
        end;
      end;
    end;
  finally
    RootData.Free;
  end;
end;

procedure TConfigManager.LoadAll;
begin
  LoadSettingsINI;
  LoadFormationsJSON;
  LoadMatchBalanceJSON;
  LoadLeagueRulesJSON;
  LoadRegenNamesJSON;
  FIsLoaded := True;
end;

function TConfigManager.FindFormation(const AId: string; out ADef: TFormationDef): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(FFormations) do
  begin
    if SameText(FFormations[I].Id, AId) then
    begin
      ADef := FFormations[I];
      Exit(True);
    end;
  end;

  if Length(FFormations) > 0 then
  begin
    ADef := FFormations[0];
    Result := True;
  end
  else
    Result := False;
end;

initialization
  ConfigManager := TConfigManager.Create;

finalization
  FreeAndNil(ConfigManager);

end.

