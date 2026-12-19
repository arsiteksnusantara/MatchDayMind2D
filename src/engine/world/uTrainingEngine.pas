unit uTrainingEngine;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface

uses
  SysUtils, Math,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelStaff, uModelClub, uModelTactics,
  uModelTraining, uModelInbox,
  uGameState;

type
  { Stack-allocated daily recovery summary across the active career world }
  TDailyRecoveryStats = record
    PlayersRecoveredFitness: Word;
    InjuriesHealedCount: Byte;

    procedure Clear; inline;
  end;

  { High-efficiency Player Development, Fitness, and Medical Recovery Engine.
    Uses stack-allocated weight tables and O(N) single-pass scans with zero
    unnecessary heap allocations during AI club background ticks. }
  TTrainingEngine = class
  private
    class function ResolveState(AState: TGameState): TGameState; inline;
    class function RandUnit: Double; inline;
    class function GetAttrValue(APlayer: TPlayer; AAttrIdx: Byte): Byte; inline;
    class function AdjustAttrValue(APlayer: TPlayer; AAttrIdx: Byte;
      ADelta: ShortInt; out AAttrName: string): Boolean;
    class function TryDevelopPlayerAttribute(APlayer: TPlayer;
      const AFocus: TTrainingFocusProfile; out AAttrName: string): Boolean;
    class procedure TryApplyVeteranDecline(APlayer: TPlayer);
    class procedure InflictTrainingInjury(APlayer: TPlayer;
      out ADays: SmallInt; out AType: string);
    class procedure NotifyUserInbox(AState: TGameState; AClub: TClub;
      ACategory: TInboxCategory; const ASender, ASubject, ABody: string);
  public
    // Schedule Management
    class procedure SetClubTrainingSchedule(AClub: TClub;
      AFocus: TTrainingFocus; AIntensity: TTrainingIntensity;
      AState: TGameState = nil);
    class procedure OptimizeAIClubTraining(AClub: TClub);

    // Daily Fitness & Medical Recovery Tick
    class function ProcessClubDailyRecovery(AClub: TClub;
      AState: TGameState = nil): TDailyRecoveryStats;
    class function ProcessAllClubsDailyRecovery(
      AState: TGameState = nil): TDailyRecoveryStats;

    // Weekly Training Session Processing
    class function ProcessClubWeeklyTraining(AClub: TClub;
      ABuildDetailedReports: Boolean = True;
      AState: TGameState = nil): TClubTrainingSummary;
    class procedure ProcessAllClubsWeeklyTraining(AState: TGameState = nil);
  end;

implementation

const
  ATTR_COUNT = 13;
  ATTR_MIN   = 1;
  ATTR_MAX   = 20;

  ATTR_NAMES: array[0..ATTR_COUNT - 1] of string = (
    'Pace', 'Stamina', 'Strength',
    'Finishing', 'Dribbling', 'Passing', 'Vision',
    'Tackling', 'Positioning', 'Reflexes',
    'Composure', 'Teamwork', 'Determination'
  );

  TRAINING_INJURIES: array[0..5] of record
    Name: string;
    MinDays: SmallInt;
    MaxDays: SmallInt;
  end = (
    (Name: 'Tight Hamstring';    MinDays: 4;  MaxDays: 9),
    (Name: 'Calf Strain';        MinDays: 7;  MaxDays: 16),
    (Name: 'Groin Pull';         MinDays: 10; MaxDays: 21),
    (Name: 'Ankle Sprain';       MinDays: 12; MaxDays: 28),
    (Name: 'Quadriceps Strain';  MinDays: 8;  MaxDays: 18),
    (Name: 'Knee Twist';         MinDays: 18; MaxDays: 42)
  );

{ TDailyRecoveryStats }

procedure TDailyRecoveryStats.Clear;
begin
  PlayersRecoveredFitness := 0;
  InjuriesHealedCount := 0;
end;

{ TTrainingEngine }

class function TTrainingEngine.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else
    Result := GameState;
end;

class function TTrainingEngine.RandUnit: Double;
begin
  Result := GameRNG.RandRangeInt(0, 10000) * 0.0001;
end;

class function TTrainingEngine.GetAttrValue(APlayer: TPlayer;
  AAttrIdx: Byte): Byte;
begin
  case AAttrIdx of
    0:  Result := APlayer.Attr.Pace;
    1:  Result := APlayer.Attr.Stamina;
    2:  Result := APlayer.Attr.Strength;
    3:  Result := APlayer.Attr.Finishing;
    4:  Result := APlayer.Attr.Dribbling;
    5:  Result := APlayer.Attr.Passing;
    6:  Result := APlayer.Attr.Vision;
    7:  Result := APlayer.Attr.Tackling;
    8:  Result := APlayer.Attr.Positioning;
    9:  Result := APlayer.Attr.Reflexes;
    10: Result := APlayer.Attr.Composure;
    11: Result := APlayer.Attr.Teamwork;
    12: Result := APlayer.Attr.Determination;
  else
    Result := 10;
  end;
end;

class function TTrainingEngine.AdjustAttrValue(APlayer: TPlayer;
  AAttrIdx: Byte; ADelta: ShortInt; out AAttrName: string): Boolean;
var
  CurVal, NewVal: Integer;
begin
  Result := False;
  AAttrName := '';
  if (APlayer = nil) or (AAttrIdx >= ATTR_COUNT) or (ADelta = 0) then
    Exit;

  CurVal := GetAttrValue(APlayer, AAttrIdx);
  NewVal := ClampInt(CurVal + ADelta, ATTR_MIN, ATTR_MAX);
  if NewVal = CurVal then
    Exit;

  case AAttrIdx of
    0:  APlayer.Attr.Pace          := Byte(NewVal);
    1:  APlayer.Attr.Stamina       := Byte(NewVal);
    2:  APlayer.Attr.Strength      := Byte(NewVal);
    3:  APlayer.Attr.Finishing     := Byte(NewVal);
    4:  APlayer.Attr.Dribbling     := Byte(NewVal);
    5:  APlayer.Attr.Passing       := Byte(NewVal);
    6:  APlayer.Attr.Vision        := Byte(NewVal);
    7:  APlayer.Attr.Tackling      := Byte(NewVal);
    8:  APlayer.Attr.Positioning   := Byte(NewVal);
    9:  APlayer.Attr.Reflexes      := Byte(NewVal);
    10: APlayer.Attr.Composure     := Byte(NewVal);
    11: APlayer.Attr.Teamwork      := Byte(NewVal);
    12: APlayer.Attr.Determination := Byte(NewVal);
  end;

  AAttrName := ATTR_NAMES[AAttrIdx];
  Result := True;
end;

class function TTrainingEngine.TryDevelopPlayerAttribute(APlayer: TPlayer;
  const AFocus: TTrainingFocusProfile; out AAttrName: string): Boolean;
var
  W: array[0..ATTR_COUNT - 1] of Double;
  I: Integer;
  TotalW, Roll, Acc: Double;
  IsGK: Boolean;
begin
  Result := False;
  AAttrName := '';
  if APlayer = nil then
    Exit;

  IsGK := APlayer.Position = posGK;

  // Base weights driven by weekly training focus profile
  W[0]  := AFocus.PhysicalWeight;
  W[1]  := AFocus.PhysicalWeight;
  W[2]  := AFocus.PhysicalWeight;
  W[3]  := AFocus.AttackWeight;
  W[4]  := AFocus.AttackWeight;
  W[5]  := AFocus.AttackWeight;
  W[6]  := AFocus.AttackWeight;
  W[7]  := AFocus.DefenseWeight;
  W[8]  := AFocus.DefenseWeight;
  W[9]  := AFocus.DefenseWeight;
  W[10] := AFocus.MentalWeight;
  W[11] := AFocus.MentalWeight;
  W[12] := AFocus.MentalWeight * 0.65;

  // Position relevance filter (outfielders never train GK reflexes; GKs specialize)
  if IsGK then
  begin
    W[0]  := W[0] * 0.25;
    W[1]  := W[1] * 0.50;
    W[3]  := 0.0;
    W[4]  := 0.0;
    W[7]  := 0.0;
    W[8]  := W[8] * 2.20;
    W[9]  := W[9] * 3.80;
    W[10] := W[10] * 1.60;
  end
  else
  begin
    W[9] := 0.0;
    if Ord(APlayer.Position) <= 4 then
    begin
      // Defenders prioritize defensive & physical attributes
      W[7] := W[7] * 1.45;
      W[8] := W[8] * 1.35;
      W[2] := W[2] * 1.25;
      W[3] := W[3] * 0.35;
    end
    else if Ord(APlayer.Position) >= 10 then
    begin
      // Forwards prioritize finishing, dribbling, pace, composure
      W[3] := W[3] * 1.65;
      W[4] := W[4] * 1.35;
      W[0] := W[0] * 1.25;
      W[7] := W[7] * 0.30;
    end
    else
    begin
      // Midfielders prioritize passing, vision, stamina, teamwork
      W[5]  := W[5] * 1.45;
      W[6]  := W[6] * 1.35;
      W[1]  := W[1] * 1.25;
      W[11] := W[11] * 1.25;
    end;
  end;

  // Zero out already-maxed attributes and compute cumulative sum
  TotalW := 0.0;
  for I := 0 to ATTR_COUNT - 1 do
  begin
    if GetAttrValue(APlayer, Byte(I)) >= ATTR_MAX then
      W[I] := 0.0;
    TotalW := TotalW + W[I];
  end;

  if TotalW <= 0.0 then
    Exit;

  Roll := RandUnit * TotalW;
  Acc := 0.0;
  for I := 0 to ATTR_COUNT - 1 do
  begin
    if W[I] <= 0.0 then
      Continue;
    Acc := Acc + W[I];
    if Roll <= Acc then
      Exit(AdjustAttrValue(APlayer, Byte(I), 1, AAttrName));
  end;
end;

class procedure TTrainingEngine.TryApplyVeteranDecline(APlayer: TPlayer);
var
  DeclineChance: Double;
  AttrIdx: Byte;
  DummyName: string;
begin
  if (APlayer = nil) or (APlayer.Age < 32) or APlayer.IsRetired then
    Exit;

  // Gradual physical decline for aging players (32+: 3%..12% weekly)
  DeclineChance := ClampFloat(0.025 + ((APlayer.Age - 32) * 0.022), 0.025, 0.14);
  if APlayer.Position = posGK then
    DeclineChance := DeclineChance * 0.45;

  if RandUnit >= DeclineChance then
    Exit;

  // Physical attributes decline first: Pace (0), Stamina (1), Strength (2)
  AttrIdx := Byte(GameRNG.RandRangeInt(0, 2));
  if GetAttrValue(APlayer, AttrIdx) > 4 then
    AdjustAttrValue(APlayer, AttrIdx, -1, DummyName);
end;

class procedure TTrainingEngine.InflictTrainingInjury(APlayer: TPlayer;
  out ADays: SmallInt; out AType: string);
var
  Idx: Integer;
begin
  Idx := GameRNG.RandRangeInt(0, High(TRAINING_INJURIES));
  AType := TRAINING_INJURIES[Idx].Name;
  ADays := SmallInt(
    GameRNG.RandRangeInt(TRAINING_INJURIES[Idx].MinDays, TRAINING_INJURIES[Idx].MaxDays)
  );

  APlayer.InjuryDays := ADays;
  APlayer.InjuryType := AType;
  APlayer.Morale := Byte(ClampInt(Integer(APlayer.Morale) - 5, 0, 100));
end;

class procedure TTrainingEngine.NotifyUserInbox(AState: TGameState;
  AClub: TClub; ACategory: TInboxCategory;
  const ASender, ASubject, ABody: string);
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
    False,
    iaNone,
    0
  );
  AState.AddInboxMessage(Msg);
end;

class procedure TTrainingEngine.SetClubTrainingSchedule(AClub: TClub;
  AFocus: TTrainingFocus; AIntensity: TTrainingIntensity; AState: TGameState);
var
  State: TGameState;
begin
  if (AClub = nil) or (AClub.Tactics = nil) then
    Exit;

  AClub.Tactics.TrainingFocus     := AFocus;
  AClub.Tactics.TrainingIntensity := AIntensity;

  State := ResolveState(AState);
  if State <> nil then
    State.MarkDirty;
end;

class procedure TTrainingEngine.OptimizeAIClubTraining(AClub: TClub);
var
  I, ActiveCnt: Integer;
  SumCond, AvgCond: Double;
  P: TPlayer;
  Roll: Integer;
begin
  if (AClub = nil) or (AClub.Tactics = nil) or AClub.IsUserClub then
    Exit;

  ActiveCnt := 0;
  SumCond := 0.0;
  for I := 0 to AClub.Squad.Count - 1 do
  begin
    P := AClub.Squad[I];
    if (P <> nil) and (not P.IsInjured) and (not P.IsRetired) then
    begin
      SumCond := SumCond + P.Condition;
      Inc(ActiveCnt);
    end;
  end;

  if ActiveCnt = 0 then
    Exit;

  AvgCond := SumCond / ActiveCnt;

  if AvgCond < 74.0 then
  begin
    AClub.Tactics.TrainingFocus     := tfRecovery;
    AClub.Tactics.TrainingIntensity := tiLight;
  end
  else if AClub.Tactics.Familiarity < 70 then
  begin
    AClub.Tactics.TrainingFocus     := tfTactics;
    AClub.Tactics.TrainingIntensity := tiMedium;
  end
  else
  begin
    Roll := GameRNG.RandRangeInt(0, 3);
    case Roll of
      0: AClub.Tactics.TrainingFocus := tfPhysical;
      1: AClub.Tactics.TrainingFocus := tfAttacking;
      2: AClub.Tactics.TrainingFocus := tfDefending;
    else
      AClub.Tactics.TrainingFocus := tfTactics;
    end;

    if AvgCond >= 91.0 then
      AClub.Tactics.TrainingIntensity := tiHigh
    else
      AClub.Tactics.TrainingIntensity := tiMedium;
  end;
end;

class function TTrainingEngine.ProcessClubDailyRecovery(AClub: TClub;
  AState: TGameState): TDailyRecoveryStats;
var
  State: TGameState;
  Med: TStaff;
  MedFacBonus, ExtraHealChance, DailyCondGain: Double;
  I: Integer;
  P: TPlayer;
begin
  Result.Clear;
  if AClub = nil then
    Exit;

  State := ResolveState(AState);
  MedFacBonus := 1.0 + ((ClampInt(AClub.MedicalFacilityLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL) - 1) * 0.08);
  ExtraHealChance := (ClampInt(AClub.MedicalFacilityLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL) - 1) * 0.04;

  Med := AClub.GetStaffByRole(stMedical);
  if Med <> nil then
  begin
    MedFacBonus := MedFacBonus * (1.0 + ((Med.Rating - 50) * 0.004));
    ExtraHealChance := ExtraHealChance + Max(0.0, (Med.Rating - 50) * 0.003);
  end;

  ExtraHealChance := ClampFloat(ExtraHealChance, 0.0, 0.30);

  for I := 0 to AClub.Squad.Count - 1 do
  begin
    P := AClub.Squad[I];
    if (P = nil) or P.IsRetired then
      Continue;

    if P.IsInjured then
    begin
      Dec(P.InjuryDays);
      if (P.InjuryDays > 0) and (RandUnit < ExtraHealChance) then
        Dec(P.InjuryDays);

      // Slow sharpness decay while sidelined
      if (P.MatchSharpness > 25) and (RandUnit < 0.35) then
        Dec(P.MatchSharpness);

      if P.InjuryDays <= 0 then
      begin
        P.InjuryDays := 0;
        P.InjuryType := '';
        P.Condition := Single(Max(Double(P.Condition), 78.0));
        Inc(Result.InjuriesHealedCount);

        if AClub.IsUserClub and (State <> nil) then
          NotifyUserInbox(
            State, AClub, icMedical,
            'Head of Medical',
            'Injury Cleared: ' + P.GetFullName,
            P.GetFullName + ' has completed rehabilitation and returned to full training.'
          );
      end;
    end
    else
    begin
      if P.Condition < 100.0 then
      begin
        // Natural stamina attribute + medical department speed up daily recovery
        DailyCondGain := (4.2 + (P.Attr.Stamina * 0.14)) * MedFacBonus;
        P.Condition := Single(ClampFloat(P.Condition + DailyCondGain, 0.0, 100.0));
        Inc(Result.PlayersRecoveredFitness);
      end;
    end;
  end;
end;

class function TTrainingEngine.ProcessAllClubsDailyRecovery(
  AState: TGameState): TDailyRecoveryStats;
var
  State: TGameState;
  I: Integer;
  Sub: TDailyRecoveryStats;
begin
  Result.Clear;
  State := ResolveState(AState);
  if State = nil then
    Exit;

  for I := 0 to State.Clubs.Count - 1 do
  begin
    Sub := ProcessClubDailyRecovery(State.Clubs[I], State);
    Inc(Result.PlayersRecoveredFitness, Sub.PlayersRecoveredFitness);
    Inc(Result.InjuriesHealedCount, Sub.InjuriesHealedCount);
  end;

  if (Result.PlayersRecoveredFitness > 0) or (Result.InjuriesHealedCount > 0) then
    State.MarkDirty;
end;

class function TTrainingEngine.ProcessClubWeeklyTraining(AClub: TClub;
  ABuildDetailedReports: Boolean; AState: TGameState): TClubTrainingSummary;
var
  State: TGameState;
  FocusProf: TTrainingFocusProfile;
  IntProf: TTrainingIntensityProfile;
  Asst: TStaff;
  MedFacReduction, StaffMult, GrowthScore, GrowthProb, InjProb: Double;
  NetCondDelta, OldCond: Single;
  OldSharp, SharpGain: Integer;
  FamGain, OldFam: Integer;
  I: Integer;
  P: TPlayer;
  Rep: TPlayerTrainingReport;
  ImprovedAttr, InjType, ReportLines: string;
  InjDays: SmallInt;
begin
  Result.Clear;
  if (AClub = nil) or (AClub.Tactics = nil) then
    Exit;

  State := ResolveState(AState);

  if not AClub.IsUserClub then
    OptimizeAIClubTraining(AClub);

  FocusProf := GetTrainingFocusProfile(AClub.Tactics.TrainingFocus);
  IntProf   := GetTrainingIntensityProfile(AClub.Tactics.TrainingIntensity);

  StaffMult := 1.0;
  Asst := AClub.GetStaffByRole(stAssistant);
  if Asst <> nil then
    StaffMult := Asst.GetTacticsTrainingBonus;

  MedFacReduction := 1.0 - ((ClampInt(AClub.MedicalFacilityLvl, FACILITY_MIN_LEVEL, FACILITY_MAX_LEVEL) - 1) * 0.05);

  Result.ClubId             := AClub.Id;
  Result.Focus              := AClub.Tactics.TrainingFocus;
  Result.Intensity          := AClub.Tactics.TrainingIntensity;
  Result.FacilityMultiplier := GetTrainingFacilityMultiplier(AClub.TrainingFacilityLvl);
  Result.StaffMultiplier    := StaffMult;

  // 1. Tactical Familiarity Progression
  OldFam := AClub.Tactics.Familiarity;
  FamGain := Round(FocusProf.FamiliarityGain * StaffMult);
  AClub.Tactics.Familiarity := Byte(ClampInt(OldFam + FamGain, 0, 100));
  Result.FamiliarityDelta := ShortInt(Integer(AClub.Tactics.Familiarity) - OldFam);

  ReportLines := '';

  // 2. Per-Player Weekly Training Resolution
  for I := 0 to AClub.Squad.Count - 1 do
  begin
    P := AClub.Squad[I];
    if (P = nil) or P.IsInjured or P.IsRetired then
      Continue;

    Inc(Result.PlayersTrained);
    if ABuildDetailedReports then
    begin
      Rep.Clear;
      Rep.PlayerId := P.Id;
      Rep.PlayerName := P.GetFullName;
    end;

    // Condition impact (Recovery bonus vs Intensity drain, mitigated by Stamina & Medical)
    OldCond := P.Condition;
    NetCondDelta := FocusProf.RecoveryBonus -
                    Single(IntProf.ConditionDrain * MedFacReduction * (1.15 - (P.Attr.Stamina * 0.015)));
    P.Condition := Single(ClampFloat(P.Condition + NetCondDelta, 15.0, 100.0));

    // Match Sharpness gain (halved during pure recovery weeks)
    OldSharp := P.MatchSharpness;
    if AClub.Tactics.TrainingFocus = tfRecovery then
      SharpGain := IntProf.SharpnessGain div 2
    else
      SharpGain := IntProf.SharpnessGain;
    P.MatchSharpness := Byte(ClampInt(OldSharp + SharpGain, 0, 100));

    if ABuildDetailedReports then
    begin
      Rep.ConditionDelta := P.Condition - OldCond;
      Rep.SharpnessDelta := ShortInt(Integer(P.MatchSharpness) - OldSharp);
    end;

    // Training Injury Check (skipped on Rest & Recovery focus)
    if AClub.Tactics.TrainingFocus <> tfRecovery then
    begin
      InjProb := CalcPlayerTrainingInjuryChance(P, AClub, AClub.Tactics.TrainingIntensity);
      if RandUnit < InjProb then
      begin
        InflictTrainingInjury(P, InjDays, InjType);
        Inc(Result.TrainingInjuries);

        if ABuildDetailedReports then
        begin
          Rep.WasInjured := True;
          Rep.InjuryDays := InjDays;
          Rep.InjuryType := InjType;
          Result.AddReport(Rep);
        end;

        if AClub.IsUserClub and (State <> nil) then
          NotifyUserInbox(
            State, AClub, icMedical,
            'Head of Medical',
            'Training Injury: ' + P.GetFullName,
            P.GetFullName + ' suffered a ' + InjType + ' in training and is expected out for ' +
            IntToStr(InjDays) + ' days.'
          );

        Continue;
      end;
    end;

    // Attribute Development Roll (calibrated so a promising youth gains ~3-6 pts/season)
    GrowthScore := CalcPlayerWeeklyGrowthScore(P, AClub, AClub.Tactics.TrainingIntensity);
    if GrowthScore > 0.0 then
    begin
      GrowthProb := ClampFloat(GrowthScore * 0.095, 0.0, 0.32);
      if RandUnit < GrowthProb then
      begin
        if TryDevelopPlayerAttribute(P, FocusProf, ImprovedAttr) then
        begin
          Inc(Result.TotalAttrGains);
          P.Morale := Byte(ClampInt(Integer(P.Morale) + 2, 0, 100));

          if ABuildDetailedReports then
          begin
            Rep.AttrImprovedCount := 1;
            Rep.ImprovedAttrName := ImprovedAttr;
          end;

          if AClub.IsUserClub then
          begin
            if ReportLines <> '' then
              ReportLines := ReportLines + LineEnding;
            ReportLines := ReportLines + '- ' + P.GetFullName + ': +1 ' + ImprovedAttr;
          end;
        end;
      end;
    end;

    // Natural veteran physical decline check
    TryApplyVeteranDecline(P);

    if ABuildDetailedReports then
      Result.AddReport(Rep);
  end;

  // Send concise weekly summary to User Inbox when breakthroughs occurred
  if AClub.IsUserClub and (State <> nil) and (Result.TotalAttrGains > 0) then
    NotifyUserInbox(
      State, AClub, icGeneral,
      'Assistant Manager',
      'Weekly Training Report (' + FocusProf.DisplayName + ')',
      'Tactical familiarity is now ' + IntToStr(AClub.Tactics.Familiarity) +
      '%. Notable player improvements this week:' + LineEnding + ReportLines
    );

  if State <> nil then
    State.MarkDirty;
end;

class procedure TTrainingEngine.ProcessAllClubsWeeklyTraining(AState: TGameState);
var
  State: TGameState;
  I: Integer;
  C: TClub;
begin
  State := ResolveState(AState);
  if State = nil then
    Exit;

  for I := 0 to State.Clubs.Count - 1 do
  begin
    C := State.Clubs[I];
    if C = nil then
      Continue;
    // Skip detailed per-player report arrays for AI clubs to keep weekly ticks allocation-free
    ProcessClubWeeklyTraining(C, C.IsUserClub, State);
  end;
end;

end.

