unit uGameTypes;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, uAppConstants;

type
  // ===========================================================================
  // Player & Squad Enumerations
  // ===========================================================================
  TPlayerPosition = (
    posGK, posLB, posCB, posRB,
    posDM, posCM, posLM, posRM, posAM,
    posLW, posRW, posST
  );

  TPositionGroup = (pgGK, pgDEF, pgMID, pgFWD);

  TSquadRole = (srStar, srFirstTeam, srRotation, srBackup);

  TStaffRole = (stAssistant, stMedical, stScout, stAcademy);

  TAIArchetype = (aiBalanced, aiPragmatic, aiPossession, aiHighPress, aiYouth);

  // ===========================================================================
  // Tactics & Training Enumerations
  // ===========================================================================
  TTacticMentality = (tmDefensive, tmBalanced, tmAttacking, tmVeryAttacking);
  TTacticTempo     = (ttSlow, ttNormal, ttFast, ttVeryFast);
  TTacticPressing  = (tpLow, tpMidBlock, tpHighPress, tpOverload);
  TTacticPassing   = (tpsShort, tpsMixed, tpsLong);
  TTacticWidth     = (twNarrow, twStandard, twWide);
  TDefenseLine     = (dlLow, dlStandard, dlHigh);

  TTrainingFocus     = (tfPhysical, tfAttacking, tfDefending, tfTactics, tfRecovery);
  TTrainingIntensity = (tiLight, tiMedium, tiHigh);

  // ===========================================================================
  // Match Engine & 2D Simulation Enumerations
  // ===========================================================================
  TTeamSide       = (tsHome, tsAway);
  TMatchSpeed     = (msPaused, ms1x, ms2x, ms3x, ms4x);
  THighlightMode  = (hmKey, hmExtended, hmFull, hmCommentaryOnly);

  TMatchActionType = (
    maNone, maSafePass, maThroughBall, maDribble, maCross,
    maShot, maTackle, maInterception, maSave, maFoul, maClearance
  );

  TSetPieceType = (
    spNone, spCorner, spFreeKickDirect, spFreeKickCross,
    spFreeKickBuild, spPenalty, spThrowIn, spGoalKick
  );

  TCardType       = (ctNone, ctYellow, ctSecondYellow, ctRed);
  TInjurySeverity = (isNone, isLight, isSevere);

  TMatchEventType = (
    meCommentary, meKickOff, meGoal, meShotOnTarget, meShotOffTarget,
    meSave, meFoul, meYellowCard, meRedCard, meInjury,
    meSubstitution, meSetPiece, meHalfTime, meFullTime
  );

  // ===========================================================================
  // Economy, Transfer, Board & Inbox Enumerations
  // ===========================================================================
  TBoardStatus = (bsSecure, bsWarning, bsUltimatum);

  TFinanceCategory = (
    fcTickets, fcTV, fcSponsor, fcPrize,
    fcTransferIn, fcTransferOut, fcWages, fcUpkeep, fcTax
  );

  TTransferOfferStatus = (tosPending, tosAccepted, tosRejected, tosCompleted);

  TInboxCategory = (
    icGeneral, icMatch, icTransfer, icMedical, icBoard, icAcademy
  );

  TInboxActionType = (
    iaNone, iaTransferOffer, iaContract, iaBoardMeeting
  );

  TNavScreen = (
    nsInbox, nsTactics, nsMatchday, nsTraining,
    nsTransfers, nsFinance, nsHistory
  );

  // ===========================================================================
  // Lightweight Geometry & Tactical Structures (Cache-Friendly for Win32)
  // ===========================================================================
  TPitchPoint = record
    X: Single;   // Normalized 0.0 .. 1.0 (Left -> Right)
    Y: Single;   // Normalized 0.0 .. 1.0 (Top Attack -> Bottom Defense)
    Zone: Byte;  // 1 .. 18
  end;

  TFormationSlotDef = record
    SlotIndex: Byte; // 1 .. 11
    Position: TPlayerPosition;
    DefaultRole: string;
    BaseZone: Byte;
    AttackZone: Byte;
    DefenseZone: Byte;
    NormX: Single;
    NormY: Single;
  end;

  TFormationDef = record
    Id: string;
    Name: string;
    Style: string;
    Slots: array[1..STARTING_XI_COUNT] of TFormationSlotDef;
  end;

  TFormationDefArray = array of TFormationDef;

  TZoneDensityMap = array[1..PITCH_ZONE_COUNT] of Byte;

  // ===========================================================================
  // Fast Enum <-> String Converters (Aligned with SQLite Schema & JSON)
  // ===========================================================================
  function PosToStr(APos: TPlayerPosition): string;
  function StrToPos(const S: string): TPlayerPosition;
  function GetPositionGroup(APos: TPlayerPosition): TPositionGroup;

  function SquadRoleToStr(ARole: TSquadRole): string;
  function StrToSquadRole(const S: string): TSquadRole;

  function StaffRoleToStr(ARole: TStaffRole): string;
  function StrToStaffRole(const S: string): TStaffRole;

  function AIArchetypeToStr(AArch: TAIArchetype): string;
  function StrToAIArchetype(const S: string): TAIArchetype;

  function MentalityToStr(AVal: TTacticMentality): string;
  function StrToMentality(const S: string): TTacticMentality;

  function TempoToStr(AVal: TTacticTempo): string;
  function StrToTempo(const S: string): TTacticTempo;

  function PressingToStr(AVal: TTacticPressing): string;
  function StrToPressing(const S: string): TTacticPressing;

  function PassingToStr(AVal: TTacticPassing): string;
  function StrToPassing(const S: string): TTacticPassing;

  function WidthToStr(AVal: TTacticWidth): string;
  function StrToWidth(const S: string): TTacticWidth;

  function DefenseLineToStr(AVal: TDefenseLine): string;
  function StrToDefenseLine(const S: string): TDefenseLine;

  function TrainingFocusToStr(AVal: TTrainingFocus): string;
  function StrToTrainingFocus(const S: string): TTrainingFocus;

  function TrainingIntensityToStr(AVal: TTrainingIntensity): string;
  function StrToTrainingIntensity(const S: string): TTrainingIntensity;

  function BoardStatusToStr(AVal: TBoardStatus): string;
  function StrToBoardStatus(const S: string): TBoardStatus;

  function FinanceCategoryToStr(AVal: TFinanceCategory): string;
  function StrToFinanceCategory(const S: string): TFinanceCategory;

  function TransferStatusToStr(AVal: TTransferOfferStatus): string;
  function StrToTransferStatus(const S: string): TTransferOfferStatus;

  function InboxCategoryToStr(AVal: TInboxCategory): string;
  function StrToInboxCategory(const S: string): TInboxCategory;

  function InboxActionToStr(AVal: TInboxActionType): string;
  function StrToInboxAction(const S: string): TInboxActionType;

implementation

const
  POS_STR: array[TPlayerPosition] of string = (
    'GK', 'LB', 'CB', 'RB', 'DM', 'CM', 'LM', 'RM', 'AM', 'LW', 'RW', 'ST'
  );
  SQUAD_ROLE_STR: array[TSquadRole] of string = (
    'STAR', 'FIRST_TEAM', 'ROTATION', 'BACKUP'
  );
  STAFF_ROLE_STR: array[TStaffRole] of string = (
    'ASSISTANT', 'MEDICAL', 'SCOUT', 'ACADEMY'
  );
  AI_ARCH_STR: array[TAIArchetype] of string = (
    'BALANCED', 'PRAGMATIC', 'POSSESSION', 'HIGH_PRESS', 'YOUTH'
  );
  MENTALITY_STR: array[TTacticMentality] of string = (
    'DEFENSIVE', 'BALANCED', 'ATTACKING', 'VERY_ATTACKING'
  );
  TEMPO_STR: array[TTacticTempo] of string = (
    'SLOW', 'NORMAL', 'FAST', 'VERY_FAST'
  );
  PRESSING_STR: array[TTacticPressing] of string = (
    'LOW', 'MID_BLOCK', 'HIGH_PRESS', 'OVERLOAD'
  );
  PASSING_STR: array[TTacticPassing] of string = (
    'SHORT', 'MIXED', 'LONG'
  );
  WIDTH_STR: array[TTacticWidth] of string = (
    'NARROW', 'STANDARD', 'WIDE'
  );
  DEFLINE_STR: array[TDefenseLine] of string = (
    'LOW', 'STANDARD', 'HIGH'
  );
  TRAIN_FOCUS_STR: array[TTrainingFocus] of string = (
    'PHYSICAL', 'ATTACKING', 'DEFENDING', 'TACTICS', 'RECOVERY'
  );
  TRAIN_INTENSITY_STR: array[TTrainingIntensity] of string = (
    'LIGHT', 'MEDIUM', 'HIGH'
  );
  BOARD_STATUS_STR: array[TBoardStatus] of string = (
    'SECURE', 'WARNING', 'ULTIMATUM'
  );
  FINANCE_CAT_STR: array[TFinanceCategory] of string = (
    'TICKETS', 'TV', 'SPONSOR', 'PRIZE',
    'TRANSFER_IN', 'TRANSFER_OUT', 'WAGES', 'UPKEEP', 'TAX'
  );
  TRANSFER_STATUS_STR: array[TTransferOfferStatus] of string = (
    'PENDING', 'ACCEPTED', 'REJECTED', 'COMPLETED'
  );
  INBOX_CAT_STR: array[TInboxCategory] of string = (
    'GENERAL', 'MATCH', 'TRANSFER', 'MEDICAL', 'BOARD', 'ACADEMY'
  );
  INBOX_ACTION_STR: array[TInboxActionType] of string = (
    'NONE', 'TRANSFER_OFFER', 'CONTRACT', 'BOARD_MEETING'
  );

function PosToStr(APos: TPlayerPosition): string;
begin
  Result := POS_STR[APos];
end;

function StrToPos(const S: string): TPlayerPosition;
var
  U: string;
  P: TPlayerPosition;
begin
  U := UpperCase(Trim(S));
  for P := Low(TPlayerPosition) to High(TPlayerPosition) do
    if POS_STR[P] = U then
      Exit(P);
  Result := posCM;
end;

function GetPositionGroup(APos: TPlayerPosition): TPositionGroup;
begin
  case APos of
    posGK: Result := pgGK;
    posLB, posCB, posRB: Result := pgDEF;
    posDM, posCM, posLM, posRM, posAM: Result := pgMID;
    posLW, posRW, posST: Result := pgFWD;
  end;
end;

function SquadRoleToStr(ARole: TSquadRole): string;
begin
  Result := SQUAD_ROLE_STR[ARole];
end;

function StrToSquadRole(const S: string): TSquadRole;
var
  U: string;
  R: TSquadRole;
begin
  U := UpperCase(Trim(S));
  for R := Low(TSquadRole) to High(TSquadRole) do
    if SQUAD_ROLE_STR[R] = U then
      Exit(R);
  Result := srRotation;
end;

function StaffRoleToStr(ARole: TStaffRole): string;
begin
  Result := STAFF_ROLE_STR[ARole];
end;

function StrToStaffRole(const S: string): TStaffRole;
var
  U: string;
  R: TStaffRole;
begin
  U := UpperCase(Trim(S));
  for R := Low(TStaffRole) to High(TStaffRole) do
    if STAFF_ROLE_STR[R] = U then
      Exit(R);
  Result := stAssistant;
end;

function AIArchetypeToStr(AArch: TAIArchetype): string;
begin
  Result := AI_ARCH_STR[AArch];
end;

function StrToAIArchetype(const S: string): TAIArchetype;
var
  U: string;
  A: TAIArchetype;
begin
  U := UpperCase(Trim(S));
  for A := Low(TAIArchetype) to High(TAIArchetype) do
    if AI_ARCH_STR[A] = U then
      Exit(A);
  Result := aiBalanced;
end;

function MentalityToStr(AVal: TTacticMentality): string;
begin
  Result := MENTALITY_STR[AVal];
end;

function StrToMentality(const S: string): TTacticMentality;
var
  U: string;
  V: TTacticMentality;
begin
  U := UpperCase(Trim(S));
  for V := Low(TTacticMentality) to High(TTacticMentality) do
    if MENTALITY_STR[V] = U then
      Exit(V);
  Result := tmBalanced;
end;

function TempoToStr(AVal: TTacticTempo): string;
begin
  Result := TEMPO_STR[AVal];
end;

function StrToTempo(const S: string): TTacticTempo;
var
  U: string;
  V: TTacticTempo;
begin
  U := UpperCase(Trim(S));
  for V := Low(TTacticTempo) to High(TTacticTempo) do
    if TEMPO_STR[V] = U then
      Exit(V);
  Result := ttNormal;
end;

function PressingToStr(AVal: TTacticPressing): string;
begin
  Result := PRESSING_STR[AVal];
end;

function StrToPressing(const S: string): TTacticPressing;
var
  U: string;
  V: TTacticPressing;
begin
  U := UpperCase(Trim(S));
  for V := Low(TTacticPressing) to High(TTacticPressing) do
    if PRESSING_STR[V] = U then
      Exit(V);
  Result := tpMidBlock;
end;

function PassingToStr(AVal: TTacticPassing): string;
begin
  Result := PASSING_STR[AVal];
end;

function StrToPassing(const S: string): TTacticPassing;
var
  U: string;
  V: TTacticPassing;
begin
  U := UpperCase(Trim(S));
  for V := Low(TTacticPassing) to High(TTacticPassing) do
    if PASSING_STR[V] = U then
      Exit(V);
  Result := tpsMixed;
end;

function WidthToStr(AVal: TTacticWidth): string;
begin
  Result := WIDTH_STR[AVal];
end;

function StrToWidth(const S: string): TTacticWidth;
var
  U: string;
  V: TTacticWidth;
begin
  U := UpperCase(Trim(S));
  for V := Low(TTacticWidth) to High(TTacticWidth) do
    if WIDTH_STR[V] = U then
      Exit(V);
  Result := twStandard;
end;

function DefenseLineToStr(AVal: TDefenseLine): string;
begin
  Result := DEFLINE_STR[AVal];
end;

function StrToDefenseLine(const S: string): TDefenseLine;
var
  U: string;
  V: TDefenseLine;
begin
  U := UpperCase(Trim(S));
  for V := Low(TDefenseLine) to High(TDefenseLine) do
    if DEFLINE_STR[V] = U then
      Exit(V);
  Result := dlStandard;
end;

function TrainingFocusToStr(AVal: TTrainingFocus): string;
begin
  Result := TRAIN_FOCUS_STR[AVal];
end;

function StrToTrainingFocus(const S: string): TTrainingFocus;
var
  U: string;
  V: TTrainingFocus;
begin
  U := UpperCase(Trim(S));
  for V := Low(TTrainingFocus) to High(TTrainingFocus) do
    if TRAIN_FOCUS_STR[V] = U then
      Exit(V);
  Result := tfTactics;
end;

function TrainingIntensityToStr(AVal: TTrainingIntensity): string;
begin
  Result := TRAIN_INTENSITY_STR[AVal];
end;

function StrToTrainingIntensity(const S: string): TTrainingIntensity;
var
  U: string;
  V: TTrainingIntensity;
begin
  U := UpperCase(Trim(S));
  for V := Low(TTrainingIntensity) to High(TTrainingIntensity) do
    if TRAIN_INTENSITY_STR[V] = U then
      Exit(V);
  Result := tiMedium;
end;

function BoardStatusToStr(AVal: TBoardStatus): string;
begin
  Result := BOARD_STATUS_STR[AVal];
end;

function StrToBoardStatus(const S: string): TBoardStatus;
var
  U: string;
  V: TBoardStatus;
begin
  U := UpperCase(Trim(S));
  for V := Low(TBoardStatus) to High(TBoardStatus) do
    if BOARD_STATUS_STR[V] = U then
      Exit(V);
  Result := bsSecure;
end;

function FinanceCategoryToStr(AVal: TFinanceCategory): string;
begin
  Result := FINANCE_CAT_STR[AVal];
end;

function StrToFinanceCategory(const S: string): TFinanceCategory;
var
  U: string;
  V: TFinanceCategory;
begin
  U := UpperCase(Trim(S));
  for V := Low(TFinanceCategory) to High(TFinanceCategory) do
    if FINANCE_CAT_STR[V] = U then
      Exit(V);
  Result := fcTickets;
end;

function TransferStatusToStr(AVal: TTransferOfferStatus): string;
begin
  Result := TRANSFER_STATUS_STR[AVal];
end;

function StrToTransferStatus(const S: string): TTransferOfferStatus;
var
  U: string;
  V: TTransferOfferStatus;
begin
  U := UpperCase(Trim(S));
  for V := Low(TTransferOfferStatus) to High(TTransferOfferStatus) do
    if TRANSFER_STATUS_STR[V] = U then
      Exit(V);
  Result := tosPending;
end;

function InboxCategoryToStr(AVal: TInboxCategory): string;
begin
  Result := INBOX_CAT_STR[AVal];
end;

function StrToInboxCategory(const S: string): TInboxCategory;
var
  U: string;
  V: TInboxCategory;
begin
  U := UpperCase(Trim(S));
  for V := Low(TInboxCategory) to High(TInboxCategory) do
    if INBOX_CAT_STR[V] = U then
      Exit(V);
  Result := icGeneral;
end;

function InboxActionToStr(AVal: TInboxActionType): string;
begin
  Result := INBOX_ACTION_STR[AVal];
end;

function StrToInboxAction(const S: string): TInboxActionType;
var
  U: string;
  V: TInboxActionType;
begin
  U := UpperCase(Trim(S));
  for V := Low(TInboxActionType) to High(TInboxActionType) do
    if INBOX_ACTION_STR[V] = U then
      Exit(V);
  Result := iaNone;
end;

end.

