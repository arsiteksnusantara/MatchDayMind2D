unit uModelMatch;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  Classes, SysUtils,
  uAppConstants, uGameTypes, uMathRNG, uConfigManager,
  uModelPlayer, uModelClub, uModelTactics, uModelFixture;

type
  { Per-player live match state & statistics (cache-friendly value type for Win32).
    Aligned with SQLite `match_player_stats` table for direct post-match persistence. }
  TMatchPlayerState = record
    Player: TPlayer;             // Non-owning reference to master TPlayer
    SlotIndex: Byte;             // 1..11 = Starting XI, 12..18 = Bench
    AssignedPos: TPlayerPosition;
    RoleName: string;

    // Pitch Participation
    OnPitch: Boolean;
    IsSubbedOff: Boolean;
    IsSentOff: Boolean;
    MinuteIn: Byte;
    MinuteOut: Byte;

    // Live Dynamic State
    Stamina: Single;             // 0.0 .. 100.0
    Morale: Byte;                // 0 .. 100
    Pos: TPitchPoint;            // Current normalized 2D coordinates & 18-zone index
    TargetPos: TPitchPoint;      // Interpolation target for smooth 2D rendering

    // Discipline & Medical
    FoulsCommitted: Byte;
    YellowCards: Byte;
    RedCard: Boolean;
    Injury: TInjurySeverity;

    // Match Performance Counters
    Goals: Byte;
    Assists: Byte;
    Shots: Byte;
    ShotsOnTarget: Byte;
    KeyPasses: Byte;
    TacklesWon: Byte;
    Interceptions: Byte;
    Saves: Byte;
    DribblesWon: Byte;
    ErrorsLeadingToGoal: Byte;

    // Rating (1.0 .. 10.0)
    Rating: Single;
    IsRated: Boolean;

    procedure Clear(ASlotIndex: Byte);
    procedure BindPlayer(APlayer: TPlayer; AAssignedPos: TPlayerPosition;
      const ARoleName: string; AStartOnPitch: Boolean);
    function GetMinutesPlayed(ACurrentMinute: Byte): Byte; inline;
    function CanPlay: Boolean; inline;
  end;

  { Live Team Match Statistics }
  TMatchTeamStats = record
    Goals: Byte;
    Shots: Word;
    ShotsOnTarget: Word;
    BigChances: Byte;
    PossessionTicks: Integer;
    PassesAttempted: Word;
    PassesCompleted: Word;
    TacklesWon: Word;
    Fouls: Byte;
    Corners: Byte;
    FreeKicks: Byte;
    YellowCards: Byte;
    RedCards: Byte;
    SubstitutionsUsed: Byte;

    procedure Clear;
    function GetPossessionPct(ATotalTicks: Integer): Byte; inline;
    function GetPassAccuracyPct: Byte; inline;
  end;

  { Live Team Snapshot (Club + Tactical Copy + 18-Man Matchday Squad + Momentum) }
  TMatchTeamState = record
    Side: TTeamSide;
    Club: TClub;                 // Non-owning reference
    Tactics: TClubTactics;       // Owned by TMatchState for live in-match adjustments
    Formation: TFormationDef;
    Players: array[1..TOTAL_MATCHDAY_SLOTS] of TMatchPlayerState;
    Stats: TMatchTeamStats;
    MomentumBonus: Double;       // Psychological wave modifier (-0.15 .. +0.15)
    MomentumMinutesLeft: Byte;

    function FindSlotByPlayerId(APlayerId: Integer): Integer;
    function GetOnPitchCount: Integer;
    function GetGoalkeeperSlot: Integer;
  end;
  PMatchTeamState = ^TMatchTeamState;

  { Live 2D Ball State }
  TBallState = record
    Pos: TPitchPoint;
    TargetPos: TPitchPoint;
    PossessionSide: TTeamSide;
    CarrierSlot: Byte;           // 1..11, 0 = Loose / In-Flight
    InFlight: Boolean;

    procedure ResetCenter(AKickoffSide: TTeamSide);
  end;

  { Chronological Match Event & Diagnostic Commentary Entry }
  TMatchEvent = record
    Minute: Byte;
    Tick: Word;
    EventType: TMatchEventType;
    Side: TTeamSide;
    PrimaryPlayerId: Integer;
    SecondaryPlayerId: Integer;
    Zone: Byte;
    Text: string;
    IsHighlight: Boolean;
  end;

  TMatchEventArray = array of TMatchEvent;

  { Master Live Match Container used by uMatchEngine & uFraMatchday }
  TMatchState = class
  private
    FEvents: TMatchEventArray;
    FEventCount: Integer;
    procedure PopulateTeamFromClub(var ATeam: TMatchTeamState; ASide: TTeamSide; AClub: TClub);
  public
    Fixture: TFixture;           // Non-owning reference to scheduled fixture
    Home: TMatchTeamState;
    Away: TMatchTeamState;
    Ball: TBallState;

    // Match Clock & Flow State
    CurrentMinute: Byte;         // 0 .. 90+
    CurrentTick: Word;
    TotalPossessionTicks: Integer;
    IsKickOffDone: Boolean;
    IsHalfTime: Boolean;
    IsFullTime: Boolean;
    IsPaused: Boolean;
    Speed: TMatchSpeed;

    // Active Set-Piece Context
    ActiveSetPiece: TSetPieceType;
    SetPieceSide: TTeamSide;
    SetPiecePauseTicks: Byte;

    // Referee Profile (Pre-Match Visible Traits: 1..100)
    RefCardStrictness: Byte;
    RefPhysicalTolerance: Byte;

    constructor Create;
    destructor Destroy; override;

    procedure Initialize(AFixture: TFixture; AHomeClub, AAwayClub: TClub);

    // Fast Side Accessors
    function GetTeam(ASide: TTeamSide): PMatchTeamState; inline;
    function GetOpponent(ASide: TTeamSide): PMatchTeamState; inline;
    function OtherSide(ASide: TTeamSide): TTeamSide; inline;

    // In-Match Mutations
    function PerformSubstitution(ASide: TTeamSide; AOutSlot, AInSlot: Byte): Boolean;
    procedure TriggerMomentum(ASide: TTeamSide; ABonus: Double; ADurationMinutes: Byte);
    procedure TickMomentumMinute;

    // Event & Commentary Log
    procedure AddEvent(AEventType: TMatchEventType; ASide: TTeamSide;
      APrimaryPlayerId, ASecondaryPlayerId: Integer; AZone: Byte;
      const AText: string; AIsHighlight: Boolean = False);
    procedure ClearEvents;

    property Events: TMatchEventArray read FEvents;
    property EventCount: Integer read FEventCount;
  end;

implementation

{ TMatchPlayerState }

procedure TMatchPlayerState.Clear(ASlotIndex: Byte);
begin
  Player := nil;
  SlotIndex := ASlotIndex;
  AssignedPos := posCM;
  RoleName := '';
  OnPitch := False;
  IsSubbedOff := False;
  IsSentOff := False;
  MinuteIn := 0;
  MinuteOut := 0;
  Stamina := 100.0;
  Morale := 70;
  Pos.X := 0.5;
  Pos.Y := 0.5;
  Pos.Zone := 8;
  TargetPos := Pos;
  FoulsCommitted := 0;
  YellowCards := 0;
  RedCard := False;
  Injury := isNone;
  Goals := 0;
  Assists := 0;
  Shots := 0;
  ShotsOnTarget := 0;
  KeyPasses := 0;
  TacklesWon := 0;
  Interceptions := 0;
  Saves := 0;
  DribblesWon := 0;
  ErrorsLeadingToGoal := 0;
  Rating := RATING_BASE;
  IsRated := False;
end;

procedure TMatchPlayerState.BindPlayer(APlayer: TPlayer; AAssignedPos: TPlayerPosition;
  const ARoleName: string; AStartOnPitch: Boolean);
begin
  Player := APlayer;
  AssignedPos := AAssignedPos;
  RoleName := ARoleName;
  OnPitch := AStartOnPitch;
  MinuteIn := 0;
  MinuteOut := 0;
  IsRated := AStartOnPitch;
  if APlayer <> nil then
  begin
    Stamina := APlayer.Condition;
    Morale := APlayer.Morale;
  end;
end;

function TMatchPlayerState.GetMinutesPlayed(ACurrentMinute: Byte): Byte;
var
  EndMin: Byte;
begin
  if (not OnPitch) and (not IsSubbedOff) and (not IsSentOff) then
    Exit(0);

  if IsSubbedOff or IsSentOff then
    EndMin := MinuteOut
  else
    EndMin := ACurrentMinute;

  if EndMin >= MinuteIn then
    Result := EndMin - MinuteIn
  else
    Result := 0;
end;

function TMatchPlayerState.CanPlay: Boolean;
begin
  Result := (Player <> nil) and OnPitch and (not IsSentOff) and (Injury <> isSevere);
end;

{ TMatchTeamStats }

procedure TMatchTeamStats.Clear;
begin
  FillChar(Self, SizeOf(Self), 0);
end;

function TMatchTeamStats.GetPossessionPct(ATotalTicks: Integer): Byte;
begin
  if ATotalTicks <= 0 then
    Exit(50);
  Result := Byte(ClampInt(Round((PossessionTicks * 100.0) / ATotalTicks), 0, 100));
end;

function TMatchTeamStats.GetPassAccuracyPct: Byte;
begin
  if PassesAttempted = 0 then
    Exit(0);
  Result := Byte(ClampInt(Round((PassesCompleted * 100.0) / PassesAttempted), 0, 100));
end;

{ TMatchTeamState }

function TMatchTeamState.FindSlotByPlayerId(APlayerId: Integer): Integer;
var
  I: Integer;
begin
  if APlayerId <= 0 then
    Exit(0);
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
    if (Players[I].Player <> nil) and (Players[I].Player.Id = APlayerId) then
      Exit(I);
  Result := 0;
end;

function TMatchTeamState.GetOnPitchCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
    if Players[I].OnPitch and (not Players[I].IsSentOff) then
      Inc(Result);
end;

function TMatchTeamState.GetGoalkeeperSlot: Integer;
var
  I: Integer;
begin
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
    if Players[I].OnPitch and (not Players[I].IsSentOff) and (Players[I].AssignedPos = posGK) then
      Exit(I);
  Result := 1;
end;

{ TBallState }

procedure TBallState.ResetCenter(AKickoffSide: TTeamSide);
begin
  Pos.X := 0.50;
  Pos.Y := 0.50;
  Pos.Zone := 8;
  TargetPos := Pos;
  PossessionSide := AKickoffSide;
  CarrierSlot := 0;
  InFlight := False;
end;

{ TMatchState }

constructor TMatchState.Create;
begin
  inherited Create;
  Fixture := nil;
  Home.Tactics := TClubTactics.Create;
  Away.Tactics := TClubTactics.Create;
  FEventCount := 0;
  SetLength(FEvents, 0);
  Speed := ms2x;
  IsPaused := True;
end;

destructor TMatchState.Destroy;
begin
  SetLength(FEvents, 0);
  FreeAndNil(Home.Tactics);
  FreeAndNil(Away.Tactics);
  inherited Destroy;
end;

procedure TMatchState.PopulateTeamFromClub(var ATeam: TMatchTeamState;
  ASide: TTeamSide; AClub: TClub);
const
  DEF_POS: array[1..11] of TPlayerPosition = (
    posGK, posLB, posCB, posCB, posRB, posLM, posCM, posCM, posRM, posST, posST
  );
  DEF_X: array[1..11] of Single = (
    0.50, 0.16, 0.38, 0.62, 0.84, 0.16, 0.39, 0.61, 0.84, 0.38, 0.62
  );
  DEF_Y: array[1..11] of Single = (
    0.92, 0.74, 0.76, 0.76, 0.74, 0.50, 0.52, 0.52, 0.50, 0.24, 0.24
  );
var
  I: Integer;
  P: TPlayer;
  SlotPos: TPlayerPosition;
  BaseX, BaseY: Single;
begin
  ATeam.Side := ASide;
  ATeam.Club := AClub;
  ATeam.Stats.Clear;
  ATeam.MomentumBonus := 0.0;
  ATeam.MomentumMinutesLeft := 0;

  if (AClub <> nil) and (AClub.Tactics <> nil) then
    ATeam.Tactics.AssignFrom(AClub.Tactics);

  if not ConfigManager.FindFormation(ATeam.Tactics.FormationId, ATeam.Formation) then
  begin
    ATeam.Formation.Id := '4-4-2';
    for I := 1 to STARTING_XI_COUNT do
    begin
      ATeam.Formation.Slots[I].Position := DEF_POS[I];
      ATeam.Formation.Slots[I].NormX    := DEF_X[I];
      ATeam.Formation.Slots[I].NormY    := DEF_Y[I];
      ATeam.Formation.Slots[I].BaseZone := Byte(ClampInt(Round((1.0 - DEF_Y[I]) * 5) * 3 + Round(DEF_X[I] * 2), 0, 17));
    end;
  end;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    ATeam.Players[I].Clear(Byte(I));
    if AClub = nil then
      Continue;

    P := AClub.FindPlayerById(ATeam.Tactics.Slots[I].PlayerId);
    if I <= STARTING_XI_COUNT then
    begin
      SlotPos := ATeam.Formation.Slots[I].Position;
      ATeam.Players[I].BindPlayer(P, SlotPos, ATeam.Tactics.Slots[I].RoleName, P <> nil);

      // Position Home attacking upward (Y: 1->0) and Away attacking downward (Y: 0->1)
      BaseX := ATeam.Formation.Slots[I].NormX;
      BaseY := ATeam.Formation.Slots[I].NormY;
      if ASide = tsAway then
      begin
        BaseX := 1.0 - BaseX;
        BaseY := 1.0 - BaseY;
      end;

      ATeam.Players[I].Pos.X := BaseX;
      ATeam.Players[I].Pos.Y := BaseY;
      ATeam.Players[I].Pos.Zone := ATeam.Formation.Slots[I].BaseZone;
      ATeam.Players[I].TargetPos := ATeam.Players[I].Pos;
    end
    else if P <> nil then
    begin
      ATeam.Players[I].BindPlayer(P, P.Position, '', False);
    end;
  end;
end;

procedure TMatchState.Initialize(AFixture: TFixture; AHomeClub, AAwayClub: TClub);
begin
  Fixture := AFixture;
  PopulateTeamFromClub(Home, tsHome, AHomeClub);
  PopulateTeamFromClub(Away, tsAway, AAwayClub);

  Ball.ResetCenter(tsHome);
  CurrentMinute := 0;
  CurrentTick := 0;
  TotalPossessionTicks := 0;
  IsKickOffDone := False;
  IsHalfTime := False;
  IsFullTime := False;
  IsPaused := False;
  ActiveSetPiece := spNone;
  SetPieceSide := tsHome;
  SetPiecePauseTicks := 0;

  // Generate referee personality traits for this fixture
  RefCardStrictness := Byte(GameRNG.RandRangeInt(30, 80));
  RefPhysicalTolerance := Byte(GameRNG.RandRangeInt(30, 80));

  ClearEvents;
end;

function TMatchState.GetTeam(ASide: TTeamSide): PMatchTeamState;
begin
  if ASide = tsHome then
    Result := @Home
  else
    Result := @Away;
end;

function TMatchState.GetOpponent(ASide: TTeamSide): PMatchTeamState;
begin
  if ASide = tsHome then
    Result := @Away
  else
    Result := @Home;
end;

function TMatchState.OtherSide(ASide: TTeamSide): TTeamSide;
begin
  if ASide = tsHome then
    Result := tsAway
  else
    Result := tsHome;
end;

function TMatchState.PerformSubstitution(ASide: TTeamSide; AOutSlot, AInSlot: Byte): Boolean;
var
  Team: PMatchTeamState;
  Opp: PMatchTeamState;
begin
  Team := GetTeam(ASide);
  if Team^.Stats.SubstitutionsUsed >= MAX_SUBSTITUTIONS then
    Exit(False);

  if (AOutSlot < 1) or (AOutSlot > TOTAL_MATCHDAY_SLOTS) or
     (AInSlot < STARTING_XI_COUNT + 1) or (AInSlot > TOTAL_MATCHDAY_SLOTS) then
    Exit(False);

  if (not Team^.Players[AOutSlot].OnPitch) or Team^.Players[AOutSlot].IsSentOff then
    Exit(False);

  if (Team^.Players[AInSlot].Player = nil) or Team^.Players[AInSlot].OnPitch or
     Team^.Players[AInSlot].IsSubbedOff then
    Exit(False);

  // Mark outgoing player off the pitch
  Team^.Players[AOutSlot].OnPitch := False;
  Team^.Players[AOutSlot].IsSubbedOff := True;
  Team^.Players[AOutSlot].MinuteOut := CurrentMinute;

  // Bring incoming substitute into the exact tactical position & coordinates
  Team^.Players[AInSlot].OnPitch := True;
  Team^.Players[AInSlot].AssignedPos := Team^.Players[AOutSlot].AssignedPos;
  Team^.Players[AInSlot].RoleName := Team^.Players[AOutSlot].RoleName;
  Team^.Players[AInSlot].MinuteIn := CurrentMinute;
  Team^.Players[AInSlot].Pos := Team^.Players[AOutSlot].Pos;
  Team^.Players[AInSlot].TargetPos := Team^.Players[AOutSlot].TargetPos;
  Team^.Players[AInSlot].IsRated := CurrentMinute < ConfigManager.MatchBalance.UnratedSubMinute;

  Inc(Team^.Stats.SubstitutionsUsed);

  // GDD: Substitution dampens opponent's active momentum wave
  Opp := GetOpponent(ASide);
  if Opp^.MomentumBonus > 0.0 then
    Opp^.MomentumBonus := Opp^.MomentumBonus * ConfigManager.MatchBalance.SubDampenFactor;

  Result := True;
end;

procedure TMatchState.TriggerMomentum(ASide: TTeamSide; ABonus: Double; ADurationMinutes: Byte);
var
  Team: PMatchTeamState;
begin
  Team := GetTeam(ASide);
  Team^.MomentumBonus := ClampFloat(Team^.MomentumBonus + ABonus, -0.20, 0.20);
  Team^.MomentumMinutesLeft := ADurationMinutes;
end;

procedure TMatchState.TickMomentumMinute;
begin
  if Home.MomentumMinutesLeft > 0 then
  begin
    Dec(Home.MomentumMinutesLeft);
    if Home.MomentumMinutesLeft = 0 then
      Home.MomentumBonus := 0.0;
  end;

  if Away.MomentumMinutesLeft > 0 then
  begin
    Dec(Away.MomentumMinutesLeft);
    if Away.MomentumMinutesLeft = 0 then
      Away.MomentumBonus := 0.0;
  end;
end;

procedure TMatchState.AddEvent(AEventType: TMatchEventType; ASide: TTeamSide;
  APrimaryPlayerId, ASecondaryPlayerId: Integer; AZone: Byte;
  const AText: string; AIsHighlight: Boolean);
var
  Cap: Integer;
begin
  Cap := Length(FEvents);
  if FEventCount >= Cap then
  begin
    if Cap = 0 then
      Cap := 64
    else
      Cap := Cap * 2;
    SetLength(FEvents, Cap);
  end;

  FEvents[FEventCount].Minute := CurrentMinute;
  FEvents[FEventCount].Tick := CurrentTick;
  FEvents[FEventCount].EventType := AEventType;
  FEvents[FEventCount].Side := ASide;
  FEvents[FEventCount].PrimaryPlayerId := APrimaryPlayerId;
  FEvents[FEventCount].SecondaryPlayerId := ASecondaryPlayerId;
  FEvents[FEventCount].Zone := AZone;
  FEvents[FEventCount].Text := AText;
  FEvents[FEventCount].IsHighlight := AIsHighlight;
  Inc(FEventCount);
end;

procedure TMatchState.ClearEvents;
begin
  FEventCount := 0;
  SetLength(FEvents, 0);
end;

end.

