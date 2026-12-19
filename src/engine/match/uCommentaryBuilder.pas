unit uCommentaryBuilder;

{$mode objfpc}{$H+}

interface

uses
  SysUtils,
  uGameTypes, uMathRNG,
  uModelPlayer, uModelClub, uModelMatch, uPitchZone18;

type
  { Diagnostic tactical cue surfaced in live commentary so the manager can
    read why momentum or chances are swinging and react with tactics/subs. }
  TTacticalCueType = (
    tcHighPressSuccess,
    tcLowBlockCompact,
    tcZone14Exploited,
    tcWingOverload,
    tcFatigueWarning,
    tcCounterAttackThreat,
    tcMomentumSurge
  );

  { Zero-state, allocation-lean Match Commentary Builder.
    Uses static const template pools and O(1) RNG selection for Win32 speed. }
  TCommentaryBuilder = class
  private
    class function PickIdx(ACount: Integer): Integer; inline;
    class function PlayerLabel(APlayer: TPlayer): string; inline;
    class function ClubLabel(AClub: TClub): string; inline;
    class function ZoneLabel(AZone: Byte): string; inline;
  public
    // Match Flow
    class function BuildKickOff(AHome, AAway: TClub; AKickOffSide: TTeamSide): string;
    class function BuildHalfTime(AMatch: TMatchState): string;
    class function BuildSecondHalfStart(AHome, AAway: TClub; AKickOffSide: TTeamSide): string;
    class function BuildFullTime(AMatch: TMatchState): string;

    // Possession & Progression
    class function BuildPass(APasser, AReceiver: TPlayer; ATargetZone: Byte;
      AIsDirect: Boolean = False): string;
    class function BuildKeyPass(APasser, AReceiver: TPlayer; ATargetZone: Byte): string;
    class function BuildCross(ACrosser, ATarget: TPlayer; AFromZone: Byte): string;
    class function BuildDribble(ADribbler, ADefender: TPlayer; AZone: Byte;
      ASuccess: Boolean): string;
    class function BuildOffside(APlayer: TPlayer; AZone: Byte): string;

    // Defensive Actions
    class function BuildTackle(ADefender, AAttacker: TPlayer; AZone: Byte;
      AWonBall: Boolean): string;
    class function BuildInterception(ADefender, APasser: TPlayer; AZone: Byte): string;
    class function BuildClearance(ADefender: TPlayer; AZone: Byte): string;

    // Shooting, Saves & Goals
    class function BuildGoal(AScorer, AAssister: TPlayer; AScoringClub: TClub;
      AZone: Byte; AHomeGoals, AAwayGoals: Byte; AIsPenalty: Boolean = False;
      AIsHeader: Boolean = False): string;
    class function BuildShotSaved(AShooter, AGoalkeeper: TPlayer; AZone: Byte;
      AIsBigChance: Boolean = False): string;
    class function BuildShotMissed(AShooter: TPlayer; AZone: Byte;
      AIsBigChance: Boolean = False): string;
    class function BuildShotBlocked(AShooter, ABlocker: TPlayer; AZone: Byte): string;
    class function BuildShotWoodwork(AShooter: TPlayer; AZone: Byte): string;

    // Set Pieces
    class function BuildCorner(AClub: TClub; ATaker: TPlayer): string;
    class function BuildFreeKick(AClub: TClub; ATaker: TPlayer; AZone: Byte;
      AIsDangerous: Boolean): string;
    class function BuildPenaltyAwarded(AAttackingClub: TClub; AFouledPlayer,
      AOffender: TPlayer): string;

    // Discipline, Medical & Substitutions
    class function BuildFoul(AOffender, AVictim: TPlayer; AZone: Byte): string;
    class function BuildYellowCard(APlayer: TPlayer; AIsSecondYellow: Boolean = False): string;
    class function BuildRedCard(APlayer: TPlayer; AIsSecondYellow: Boolean = False): string;
    class function BuildInjury(APlayer: TPlayer; ASeverity: TInjurySeverity): string;
    class function BuildSubstitution(AClub: TClub; APlayerOut, APlayerIn: TPlayer): string;

    // Diagnostic Tactical Commentary
    class function BuildTacticalCue(AClub: TClub; ACue: TTacticalCueType;
      AKeyPlayer: TPlayer = nil): string;
  end;

implementation

const
  TPL_KEY_PASS: array[0..3] of string = (
    ' threads a disguised through-ball into ',
    ' splits the backline to find ',
    ' spots the run and clips a sharp pass to ',
    ' unlocks the defense with a incisive ball for '
  );

  TPL_CROSS: array[0..2] of string = (
    ' whips a dangerous cross from ',
    ' curls an inviting delivery from ',
    ' drives a low ball across the box from '
  );

  TPL_GOAL_OPEN: array[0..4] of string = (
    ' buries it into the bottom corner!',
    ' fires an unstoppable finish past the keeper!',
    ' keeps cool and slots it home!',
    ' lashes it high into the net!',
    ' sweeps it clinically past the outstretched goalkeeper!'
  );

  TPL_GOAL_HEADER: array[0..2] of string = (
    ' rises highest and powers a header home!',
    ' glances a precision header into the far corner!',
    ' meets the delivery with a bullet header!'
  );

  TPL_GOAL_PENALTY: array[0..2] of string = (
    ' sends the keeper the wrong way from the spot!',
    ' slams the penalty confidently into the corner!',
    ' steps up and converts calmly from 12 yards!'
  );

  TPL_SAVE_ROUTINE: array[0..2] of string = (
    ' gathers the strike cleanly.',
    ' parries the effort away from danger.',
    ' gets down quickly to smother the shot.'
  );

  TPL_SAVE_BIG: array[0..2] of string = (
    ' pulls off a sensational fingertip save!',
    ' produces a reflex stop at full stretch to deny a certain goal!',
    ' stands tall and makes a crucial one-on-one save!'
  );

  TPL_SHOT_MISS: array[0..3] of string = (
    ' drags the effort wide of the far post.',
    ' blazes over the crossbar under pressure.',
    ' skews the finish off target.',
    ' curls it just past the upright.'
  );

  TPL_TACKLE_WON: array[0..2] of string = (
    ' times a crisp challenge to dispossess ',
    ' steps in cleanly and wins the ball off ',
    ' snaps into a firm tackle to stop '
  );

  TPL_INTERCEPT: array[0..2] of string = (
    ' reads the passing lane and cuts out ',
    ' steps ahead of the receiver to intercept ',
    ' anticipates the play and snuffs out '
  );

  TPL_FOUL: array[0..2] of string = (
    ' catches ',
    ' clips the heels of ',
    ' lunges late into '
  );

{ TCommentaryBuilder }

class function TCommentaryBuilder.PickIdx(ACount: Integer): Integer;
begin
  if ACount <= 1 then
    Result := 0
  else
    Result := GameRNG.RandRangeInt(0, ACount - 1);
end;

class function TCommentaryBuilder.PlayerLabel(APlayer: TPlayer): string;
begin
  if APlayer <> nil then
    Result := APlayer.GetShortName
  else
    Result := 'A player';
end;

class function TCommentaryBuilder.ClubLabel(AClub: TClub): string;
begin
  if AClub <> nil then
    Result := AClub.Name
  else
    Result := 'The side';
end;

class function TCommentaryBuilder.ZoneLabel(AZone: Byte): string;
begin
  Result := GetZoneDisplayName(AZone);
end;

class function TCommentaryBuilder.BuildKickOff(AHome, AAway: TClub;
  AKickOffSide: TTeamSide): string;
var
  Starter: TClub;
begin
  if AKickOffSide = tsHome then
    Starter := AHome
  else
    Starter := AAway;

  Result := 'Kick-off! ' + ClubLabel(Starter) + ' get us underway against ' +
            ClubLabel(AAway) + '.';
  if AKickOffSide = tsAway then
    Result := 'Kick-off! ' + ClubLabel(Starter) + ' get us underway at ' +
              ClubLabel(AHome) + '.';
end;

class function TCommentaryBuilder.BuildHalfTime(AMatch: TMatchState): string;
var
  HG, AG, HPoss: Byte;
begin
  if AMatch = nil then
    Exit('Half-time whistle blows.');

  HG := AMatch.Home.Stats.Goals;
  AG := AMatch.Away.Stats.Goals;
  HPoss := AMatch.Home.Stats.GetPossessionPct(AMatch.TotalPossessionTicks);

  Result := 'Half-Time: ' + ClubLabel(AMatch.Home.Club) + ' ' +
            IntToStr(HG) + ' - ' + IntToStr(AG) + ' ' +
            ClubLabel(AMatch.Away.Club) + ' (Possession ' +
            IntToStr(HPoss) + '%-' + IntToStr(100 - HPoss) + '%, Shots ' +
            IntToStr(AMatch.Home.Stats.Shots) + '-' +
            IntToStr(AMatch.Away.Stats.Shots) + ').';
end;

class function TCommentaryBuilder.BuildSecondHalfStart(AHome, AAway: TClub;
  AKickOffSide: TTeamSide): string;
begin
  if AKickOffSide = tsHome then
    Result := 'Second half underway! ' + ClubLabel(AHome) + ' restart play.'
  else
    Result := 'Second half underway! ' + ClubLabel(AAway) + ' restart play.';
end;

class function TCommentaryBuilder.BuildFullTime(AMatch: TMatchState): string;
var
  HG, AG: Byte;
  HName, AName: string;
begin
  if AMatch = nil then
    Exit('Full-time whistle!');

  HG := AMatch.Home.Stats.Goals;
  AG := AMatch.Away.Stats.Goals;
  HName := ClubLabel(AMatch.Home.Club);
  AName := ClubLabel(AMatch.Away.Club);

  if HG > AG then
    Result := 'Full-Time: ' + HName + ' ' + IntToStr(HG) + ' - ' + IntToStr(AG) +
              ' ' + AName + '. Victory for ' + HName + '!'
  else if AG > HG then
    Result := 'Full-Time: ' + HName + ' ' + IntToStr(HG) + ' - ' + IntToStr(AG) +
              ' ' + AName + '. ' + AName + ' claim all three points!'
  else
    Result := 'Full-Time: ' + HName + ' ' + IntToStr(HG) + ' - ' + IntToStr(AG) +
              ' ' + AName + '. The spoils are shared.';
end;

class function TCommentaryBuilder.BuildPass(APasser, AReceiver: TPlayer;
  ATargetZone: Byte; AIsDirect: Boolean): string;
begin
  if AIsDirect then
    Result := PlayerLabel(APasser) + ' launches a direct ball forward toward ' +
              PlayerLabel(AReceiver) + ' in ' + ZoneLabel(ATargetZone) + '.'
  else
    Result := PlayerLabel(APasser) + ' works the ball cleanly to ' +
              PlayerLabel(AReceiver) + ' in ' + ZoneLabel(ATargetZone) + '.';
end;

class function TCommentaryBuilder.BuildKeyPass(APasser, AReceiver: TPlayer;
  ATargetZone: Byte): string;
begin
  Result := PlayerLabel(APasser) +
            TPL_KEY_PASS[PickIdx(Length(TPL_KEY_PASS))] +
            PlayerLabel(AReceiver) + ' in ' + ZoneLabel(ATargetZone) + '!';
end;

class function TCommentaryBuilder.BuildCross(ACrosser, ATarget: TPlayer;
  AFromZone: Byte): string;
begin
  Result := PlayerLabel(ACrosser) +
            TPL_CROSS[PickIdx(Length(TPL_CROSS))] +
            ZoneLabel(AFromZone) + ' aiming for ' + PlayerLabel(ATarget) + '.';
end;

class function TCommentaryBuilder.BuildDribble(ADribbler, ADefender: TPlayer;
  AZone: Byte; ASuccess: Boolean): string;
begin
  if ASuccess then
    Result := PlayerLabel(ADribbler) + ' drops a shoulder and glides past ' +
              PlayerLabel(ADefender) + ' in ' + ZoneLabel(AZone) + '!'
  else
    Result := PlayerLabel(ADribbler) + ' tries to beat ' + PlayerLabel(ADefender) +
              ' in ' + ZoneLabel(AZone) + ', but is shepherded away.';
end;

class function TCommentaryBuilder.BuildOffside(APlayer: TPlayer; AZone: Byte): string;
begin
  Result := 'Flag up! ' + PlayerLabel(APlayer) +
            ' timed the run a fraction too early in ' + ZoneLabel(AZone) + '.';
end;

class function TCommentaryBuilder.BuildTackle(ADefender, AAttacker: TPlayer;
  AZone: Byte; AWonBall: Boolean): string;
begin
  if AWonBall then
    Result := PlayerLabel(ADefender) +
              TPL_TACKLE_WON[PickIdx(Length(TPL_TACKLE_WON))] +
              PlayerLabel(AAttacker) + ' in ' + ZoneLabel(AZone) + '.'
  else
    Result := PlayerLabel(ADefender) + ' lunges in on ' + PlayerLabel(AAttacker) +
              ', but the attacker rides the challenge.';
end;

class function TCommentaryBuilder.BuildInterception(ADefender, APasser: TPlayer;
  AZone: Byte): string;
begin
  Result := PlayerLabel(ADefender) +
            TPL_INTERCEPT[PickIdx(Length(TPL_INTERCEPT))] +
            PlayerLabel(APasser) + '''s pass in ' + ZoneLabel(AZone) + '.';
end;

class function TCommentaryBuilder.BuildClearance(ADefender: TPlayer;
  AZone: Byte): string;
begin
  Result := PlayerLabel(ADefender) + ' clears the danger decisively from ' +
            ZoneLabel(AZone) + '.';
end;

class function TCommentaryBuilder.BuildGoal(AScorer, AAssister: TPlayer;
  AScoringClub: TClub; AZone: Byte; AHomeGoals, AAwayGoals: Byte;
  AIsPenalty: Boolean; AIsHeader: Boolean): string;
var
  FinishTxt, AssistTxt: string;
begin
  if AIsPenalty then
    FinishTxt := TPL_GOAL_PENALTY[PickIdx(Length(TPL_GOAL_PENALTY))]
  else if AIsHeader then
    FinishTxt := TPL_GOAL_HEADER[PickIdx(Length(TPL_GOAL_HEADER))]
  else
    FinishTxt := TPL_GOAL_OPEN[PickIdx(Length(TPL_GOAL_OPEN))];

  if (AAssister <> nil) and (AAssister <> AScorer) and (not AIsPenalty) then
    AssistTxt := ' (Assist: ' + PlayerLabel(AAssister) + ')'
  else
    AssistTxt := '';

  Result := 'GOAL! ' + ClubLabel(AScoringClub) + ' (' +
            IntToStr(AHomeGoals) + '-' + IntToStr(AAwayGoals) + ') - ' +
            PlayerLabel(AScorer) + FinishTxt + AssistTxt;
end;

class function TCommentaryBuilder.BuildShotSaved(AShooter, AGoalkeeper: TPlayer;
  AZone: Byte; AIsBigChance: Boolean): string;
begin
  if AIsBigChance then
    Result := 'Big chance for ' + PlayerLabel(AShooter) + ' in ' +
              ZoneLabel(AZone) + ', but ' + PlayerLabel(AGoalkeeper) +
              TPL_SAVE_BIG[PickIdx(Length(TPL_SAVE_BIG))]
  else
    Result := PlayerLabel(AShooter) + ' tests the keeper from ' +
              ZoneLabel(AZone) + '; ' + PlayerLabel(AGoalkeeper) +
              TPL_SAVE_ROUTINE[PickIdx(Length(TPL_SAVE_ROUTINE))];
end;

class function TCommentaryBuilder.BuildShotMissed(AShooter: TPlayer;
  AZone: Byte; AIsBigChance: Boolean): string;
begin
  if AIsBigChance then
    Result := 'Huge miss! ' + PlayerLabel(AShooter) + ' had space in ' +
              ZoneLabel(AZone) + ' but' +
              TPL_SHOT_MISS[PickIdx(Length(TPL_SHOT_MISS))]
  else
    Result := PlayerLabel(AShooter) + ' shoots from ' + ZoneLabel(AZone) +
              ' and' + TPL_SHOT_MISS[PickIdx(Length(TPL_SHOT_MISS))];
end;

class function TCommentaryBuilder.BuildShotBlocked(AShooter, ABlocker: TPlayer;
  AZone: Byte): string;
begin
  Result := PlayerLabel(AShooter) + ' pulls the trigger in ' + ZoneLabel(AZone) +
            ', but ' + PlayerLabel(ABlocker) + ' throws in a vital block!';
end;

class function TCommentaryBuilder.BuildShotWoodwork(AShooter: TPlayer;
  AZone: Byte): string;
begin
  Result := 'OFF THE WOODWORK! ' + PlayerLabel(AShooter) +
            ' rattles the frame of the goal from ' + ZoneLabel(AZone) + '!';
end;

class function TCommentaryBuilder.BuildCorner(AClub: TClub; ATaker: TPlayer): string;
begin
  Result := 'Corner kick for ' + ClubLabel(AClub) + '. ' +
            PlayerLabel(ATaker) + ' walks over to deliver it.';
end;

class function TCommentaryBuilder.BuildFreeKick(AClub: TClub; ATaker: TPlayer;
  AZone: Byte; AIsDangerous: Boolean): string;
begin
  if AIsDangerous then
    Result := 'Dangerous free-kick to ' + ClubLabel(AClub) + ' in ' +
              ZoneLabel(AZone) + '. ' + PlayerLabel(ATaker) + ' lines up the strike.'
  else
    Result := 'Free-kick awarded to ' + ClubLabel(AClub) + ' in ' +
              ZoneLabel(AZone) + ', taken by ' + PlayerLabel(ATaker) + '.';
end;

class function TCommentaryBuilder.BuildPenaltyAwarded(AAttackingClub: TClub;
  AFouledPlayer, AOffender: TPlayer): string;
begin
  Result := 'PENALTY! ' + PlayerLabel(AOffender) + ' brings down ' +
            PlayerLabel(AFouledPlayer) + ' inside the box. Spot-kick to ' +
            ClubLabel(AAttackingClub) + '!';
end;

class function TCommentaryBuilder.BuildFoul(AOffender, AVictim: TPlayer;
  AZone: Byte): string;
begin
  Result := 'Foul: ' + PlayerLabel(AOffender) +
            TPL_FOUL[PickIdx(Length(TPL_FOUL))] +
            PlayerLabel(AVictim) + ' in ' + ZoneLabel(AZone) + '.';
end;

class function TCommentaryBuilder.BuildYellowCard(APlayer: TPlayer;
  AIsSecondYellow: Boolean): string;
begin
  if AIsSecondYellow then
    Result := 'Second yellow card for ' + PlayerLabel(APlayer) +
              '! That means a red card and an early bath!'
  else
    Result := 'Yellow card shown to ' + PlayerLabel(APlayer) +
              ' for a reckless challenge.';
end;

class function TCommentaryBuilder.BuildRedCard(APlayer: TPlayer;
  AIsSecondYellow: Boolean): string;
begin
  if AIsSecondYellow then
    Result := 'RED CARD! ' + PlayerLabel(APlayer) +
              ' is dismissed after picking up a second booking!'
  else
    Result := 'STRAIGHT RED CARD! ' + PlayerLabel(APlayer) +
              ' is sent off for serious foul play!';
end;

class function TCommentaryBuilder.BuildInjury(APlayer: TPlayer;
  ASeverity: TInjurySeverity): string;
begin
  if ASeverity = isSevere then
    Result := 'Serious injury concern: ' + PlayerLabel(APlayer) +
              ' goes down clutching a leg and cannot continue!'
  else
    Result := 'Medical check: ' + PlayerLabel(APlayer) +
              ' has picked up a knock and looks uncomfortable.';
end;

class function TCommentaryBuilder.BuildSubstitution(AClub: TClub;
  APlayerOut, APlayerIn: TPlayer): string;
begin
  Result := 'Substitution (' + ClubLabel(AClub) + '): ' +
            PlayerLabel(APlayerIn) + ' replaces ' + PlayerLabel(APlayerOut) + '.';
end;

class function TCommentaryBuilder.BuildTacticalCue(AClub: TClub;
  ACue: TTacticalCueType; AKeyPlayer: TPlayer): string;
var
  CName: string;
begin
  CName := ClubLabel(AClub);
  case ACue of
    tcHighPressSuccess:
      Result := '[Tactical] ' + CName +
                '''s high press is suffocating the build-up and forcing turnovers high up.';
    tcLowBlockCompact:
      Result := '[Tactical] ' + CName +
                '''s compact low block is sealing central lanes and forcing long shots.';
    tcZone14Exploited:
      Result := '[Tactical] ' + CName +
                ' are repeatedly finding pockets of space in Zone 14 between the lines.';
    tcWingOverload:
      Result := '[Tactical] ' + CName +
                ' are overloading the flanks and stretching the opposition full-backs.';
    tcFatigueWarning:
      if AKeyPlayer <> nil then
        Result := '[Fitness] ' + PlayerLabel(AKeyPlayer) +
                  ' is visibly tiring — fresh legs may be needed soon.'
      else
        Result := '[Fitness] ' + CName +
                  ' players are showing heavy legs from the high tempo.';
    tcCounterAttackThreat:
      Result := '[Tactical] ' + CName +
                ' look lethal on the transition, exploiting space left behind the high line.';
    tcMomentumSurge:
      Result := '[Momentum] ' + CName +
                ' have their tails up now, pinning the opposition back with wave after wave!';
  else
    Result := '';
  end;
end;

end.

