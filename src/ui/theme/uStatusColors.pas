unit uStatusColors;

{$mode objfpc}{$H+}

interface

uses
  Graphics,
  uGameTypes,
  uUITheme;

const
  // ===========================================================================
  // Extended Semantic Badge & Role Palette (LCL TColor = $00BBGGRR)
  // ===========================================================================
  CLR_POS_GK          = TColor($000B9EF5); // Amber/Gold - Goalkeeper
  CLR_POS_DEF         = TColor($00F6823B); // Electric Blue - Defenders
  CLR_POS_MID         = TColor($0081B910); // Emerald - Midfielders
  CLR_POS_FWD         = TColor($004444EF); // Crimson Red - Forwards

  CLR_CAT_GENERAL     = TColor($008B7464); // Slate
  CLR_CAT_MATCH       = TColor($0081B910); // Emerald
  CLR_CAT_TRANSFER    = TColor($00F6823B); // Blue
  CLR_CAT_MEDICAL     = TColor($005E3FF4); // Rose
  CLR_CAT_BOARD       = TColor($000B9EF5); // Gold
  CLR_CAT_ACADEMY     = TColor($00F755A8); // Purple

  CLR_CARD_YELLOW     = TColor($0008D4FA); // Bright Yellow Card
  CLR_CARD_RED        = TColor($003838E6); // Bright Red Card
  CLR_INJURY_MINOR    = TColor($001673F9); // Orange Knock
  CLR_INJURY_SEVERE   = TColor($004444EF); // Red Tear/Fracture

  CLR_FORM_WIN_BG     = TColor($002E6B15);
  CLR_FORM_DRAW_BG    = TColor($0012597A);
  CLR_FORM_LOSS_BG    = TColor($0026247A);

  CLR_EVENT_GOAL_BG   = TColor($00274D14);
  CLR_EVENT_CARD_BG   = TColor($001B3B59);
  CLR_EVENT_RED_BG    = TColor($00241D52);

type
  { Compact foreground/background pair for owner-drawn badges and table cells }
  TStatusColorPair = record
    Bg: TColor;
    Fg: TColor;
  end;

  { Zero-state, O(1) inline semantic color mapper for all domain entities }
  TStatusColors = class
  public
    // Contrast Utility
    class function GetContrastText(ABgColor: TColor): TColor; inline;
    class function MakePair(ABg, AFg: TColor): TStatusColorPair; inline;

    // Player & Squad Status
    class function ForPosition(APos: TPlayerPosition): TStatusColorPair; inline;
    class function ForCondition(ACondition: Single): TColor; inline;
    class function ForSharpness(ASharpness: Byte): TColor; inline;
    class function ForMorale(AMorale: Byte): TColor; inline;
    class function ForAttribute(AVal: Byte): TColor; inline;
    class function ForOverall(AOvr: Byte): TColor; inline;
    class function ForMatchRating(ARating: Single; AIsRated: Boolean = True): TColor; inline;
    class function ForInjury(ASeverity: TInjurySeverity): TColor; inline;
    class function ForInjuryDays(ADays: SmallInt): TColor; inline;
    class function ForAvailability(AInjuryDays: SmallInt;
      ASuspensionMatches: Byte; ACondition: Single): TStatusColorPair; inline;

    // Tactics & Training
    class function ForFamiliarity(AFamiliarity: Byte): TColor; inline;
    class function ForTrainingIntensity(AIntensity: TTrainingIntensity): TColor; inline;

    // Match, Form & Commentary
    class function ForFormChar(AResultChar: Char): TStatusColorPair; inline;
    class function ForMatchEvent(AEventType: TMatchEventType): TColor; inline;
    class function ForMatchEventRowBg(AEventType: TMatchEventType;
      AIsHighlight: Boolean): TColor; inline;

    // League Table Zones (0=Normal, 1=Champion, 2=Promotion, 3=Relegation)
    class function ForTableZoneBg(AZoneOrd: Byte; AIsAlternateRow: Boolean): TColor; inline;
    class function ForTableZoneAccent(AZoneOrd: Byte): TColor; inline;

    // Transfers, Scouting, Board, Economy & Inbox
    class function ForTransferOfferStatus(AStatus: TTransferOfferStatus): TStatusColorPair; inline;
    class function ForScoutFitScore(AFitScore: Byte): TColor; inline;
    class function ForBoardStatus(AStatus: TBoardStatus): TStatusColorPair; inline;
    class function ForBoardConfidence(AConfidence: Byte): TColor; inline;
    class function ForCashFlow(AAmount: Int64): TColor; inline;
    class function ForInboxCategory(ACat: TInboxCategory): TStatusColorPair; inline;
  end;

implementation

{ TStatusColors }

class function TStatusColors.GetContrastText(ABgColor: TColor): TColor;
var
  RGBVal: LongInt;
  R, G, B, Luma: Integer;
begin
  RGBVal := ColorToRGB(ABgColor);
  R := RGBVal and $FF;
  G := (RGBVal shr 8) and $FF;
  B := (RGBVal shr 16) and $FF;
  // Fast integer Rec.601 luminance approximation (0..255)
  Luma := ((R * 77) + (G * 150) + (B * 29)) shr 8;
  if Luma >= 150 then
    Result := CLR_TEXT_INVERSE
  else
    Result := CLR_TEXT_PRIMARY;
end;

class function TStatusColors.MakePair(ABg, AFg: TColor): TStatusColorPair;
begin
  Result.Bg := ABg;
  Result.Fg := AFg;
end;

class function TStatusColors.ForPosition(APos: TPlayerPosition): TStatusColorPair;
var
  OrdPos: Integer;
begin
  if APos = posGK then
    Exit(MakePair(CLR_POS_GK, CLR_TEXT_INVERSE));

  OrdPos := Ord(APos);
  if OrdPos <= 4 then
    Result := MakePair(CLR_POS_DEF, CLR_TEXT_PRIMARY)
  else if OrdPos >= 10 then
    Result := MakePair(CLR_POS_FWD, CLR_TEXT_PRIMARY)
  else
    Result := MakePair(CLR_POS_MID, CLR_TEXT_INVERSE);
end;

class function TStatusColors.ForCondition(ACondition: Single): TColor;
begin
  Result := TUITheme.GetStaminaColor(ACondition);
end;

class function TStatusColors.ForSharpness(ASharpness: Byte): TColor;
begin
  if ASharpness >= 80 then
    Result := CLR_STATUS_SUCCESS
  else if ASharpness >= 55 then
    Result := CLR_ACCENT_INFO
  else if ASharpness >= 35 then
    Result := CLR_STATUS_WARNING
  else
    Result := CLR_STATUS_DANGER;
end;

class function TStatusColors.ForMorale(AMorale: Byte): TColor;
begin
  Result := TUITheme.GetMoraleColor(AMorale);
end;

class function TStatusColors.ForAttribute(AVal: Byte): TColor;
begin
  Result := TUITheme.GetAttributeColor(AVal);
end;

class function TStatusColors.ForOverall(AOvr: Byte): TColor;
begin
  Result := TUITheme.GetOverallColor(AOvr);
end;

class function TStatusColors.ForMatchRating(ARating: Single;
  AIsRated: Boolean): TColor;
begin
  Result := TUITheme.GetRatingColor(ARating, AIsRated);
end;

class function TStatusColors.ForInjury(ASeverity: TInjurySeverity): TColor;
begin
  if ASeverity = isNone then
    Result := CLR_STATUS_SUCCESS
  else if ASeverity = isSevere then
    Result := CLR_INJURY_SEVERE
  else
    Result := CLR_INJURY_MINOR;
end;

class function TStatusColors.ForInjuryDays(ADays: SmallInt): TColor;
begin
  if ADays <= 0 then
    Result := CLR_STATUS_SUCCESS
  else if ADays <= 10 then
    Result := CLR_INJURY_MINOR
  else
    Result := CLR_INJURY_SEVERE;
end;

class function TStatusColors.ForAvailability(AInjuryDays: SmallInt;
  ASuspensionMatches: Byte; ACondition: Single): TStatusColorPair;
begin
  if AInjuryDays > 0 then
    Result := MakePair(ForInjuryDays(AInjuryDays), CLR_TEXT_PRIMARY)
  else if ASuspensionMatches > 0 then
    Result := MakePair(CLR_CARD_RED, CLR_TEXT_PRIMARY)
  else if ACondition < 65.0 then
    Result := MakePair(CLR_STATUS_WARNING, CLR_TEXT_INVERSE)
  else
    Result := MakePair(CLR_STATUS_SUCCESS, CLR_TEXT_INVERSE);
end;

class function TStatusColors.ForFamiliarity(AFamiliarity: Byte): TColor;
begin
  if AFamiliarity >= 80 then
    Result := CLR_STATUS_SUCCESS
  else if AFamiliarity >= 55 then
    Result := CLR_ACCENT_INFO
  else if AFamiliarity >= 35 then
    Result := CLR_STATUS_WARNING
  else
    Result := CLR_STATUS_DANGER;
end;

class function TStatusColors.ForTrainingIntensity(
  AIntensity: TTrainingIntensity): TColor;
begin
  case AIntensity of
    tiLight:  Result := CLR_ACCENT_INFO;
    tiMedium: Result := CLR_STATUS_SUCCESS;
    tiHigh:   Result := CLR_INJURY_MINOR;
  else
    Result := CLR_TEXT_PRIMARY;
  end;
end;

class function TStatusColors.ForFormChar(AResultChar: Char): TStatusColorPair;
begin
  case UpCase(AResultChar) of
    'W': Result := MakePair(CLR_FORM_WIN_BG, CLR_STATUS_SUCCESS);
    'D': Result := MakePair(CLR_FORM_DRAW_BG, CLR_STATUS_WARNING);
    'L': Result := MakePair(CLR_FORM_LOSS_BG, CLR_STATUS_DANGER);
  else
    Result := MakePair(CLR_BG_DARKEST, CLR_TEXT_MUTED);
  end;
end;

class function TStatusColors.ForMatchEvent(AEventType: TMatchEventType): TColor;
begin
  case AEventType of
    meGoal:         Result := CLR_STATUS_SUCCESS;
    meSave:         Result := CLR_ACCENT_GOLD;
    meYellowCard:   Result := CLR_CARD_YELLOW;
    meRedCard:      Result := CLR_CARD_RED;
    meFoul:         Result := CLR_INJURY_MINOR;
    meSubstitution: Result := CLR_CAT_ACADEMY;
    meKickOff,
    meHalfTime,
    meFullTime:     Result := CLR_TEXT_PRIMARY;
  else
    Result := CLR_TEXT_SECONDARY;
  end;
end;

class function TStatusColors.ForMatchEventRowBg(AEventType: TMatchEventType;
  AIsHighlight: Boolean): TColor;
begin
  case AEventType of
    meGoal:       Result := CLR_EVENT_GOAL_BG;
    meYellowCard: Result := CLR_EVENT_CARD_BG;
    meRedCard:    Result := CLR_EVENT_RED_BG;
  else
    if AIsHighlight then
      Result := CLR_BG_CARD
    else
      Result := CLR_BG_PANEL;
  end;
end;

class function TStatusColors.ForTableZoneBg(AZoneOrd: Byte;
  AIsAlternateRow: Boolean): TColor;
begin
  case AZoneOrd of
    1: Result := CLR_ZONE_CHAMPION;
    2: Result := CLR_ZONE_PROMOTION;
    3: Result := CLR_ZONE_RELEGATION;
  else
    if AIsAlternateRow then
      Result := CLR_BG_ROW_ALT
    else
      Result := CLR_BG_PANEL;
  end;
end;

class function TStatusColors.ForTableZoneAccent(AZoneOrd: Byte): TColor;
begin
  case AZoneOrd of
    1: Result := CLR_ACCENT_GOLD;
    2: Result := CLR_STATUS_SUCCESS;
    3: Result := CLR_STATUS_DANGER;
  else
    Result := CLR_BORDER_SUBTLE;
  end;
end;

class function TStatusColors.ForTransferOfferStatus(
  AStatus: TTransferOfferStatus): TStatusColorPair;
begin
  case AStatus of
    tosPending:   Result := MakePair(CLR_STATUS_WARNING, CLR_TEXT_INVERSE);
    tosAccepted:  Result := MakePair(CLR_ACCENT_INFO, CLR_TEXT_PRIMARY);
    tosCompleted: Result := MakePair(CLR_STATUS_SUCCESS, CLR_TEXT_INVERSE);
    tosRejected:  Result := MakePair(CLR_STATUS_DANGER, CLR_TEXT_PRIMARY);
  else
    Result := MakePair(CLR_BG_CARD, CLR_TEXT_SECONDARY);
  end;
end;

class function TStatusColors.ForScoutFitScore(AFitScore: Byte): TColor;
begin
  if AFitScore >= 85 then
    Result := CLR_ACCENT_GOLD
  else if AFitScore >= 72 then
    Result := CLR_STATUS_SUCCESS
  else if AFitScore >= 58 then
    Result := CLR_ACCENT_INFO
  else if AFitScore >= 42 then
    Result := CLR_STATUS_WARNING
  else
    Result := CLR_STATUS_DANGER;
end;

class function TStatusColors.ForBoardStatus(
  AStatus: TBoardStatus): TStatusColorPair;
begin
  case AStatus of
    bsSecure:    Result := MakePair(CLR_FORM_WIN_BG, CLR_STATUS_SUCCESS);
    bsWarning:   Result := MakePair(CLR_FORM_DRAW_BG, CLR_STATUS_WARNING);
    bsUltimatum: Result := MakePair(CLR_FORM_LOSS_BG, CLR_STATUS_DANGER);
  else
    Result := MakePair(CLR_BG_CARD, CLR_TEXT_PRIMARY);
  end;
end;

class function TStatusColors.ForBoardConfidence(AConfidence: Byte): TColor;
begin
  Result := TUITheme.GetBoardConfidenceColor(AConfidence);
end;

class function TStatusColors.ForCashFlow(AAmount: Int64): TColor;
begin
  Result := TUITheme.GetMoneyColor(AAmount);
end;

class function TStatusColors.ForInboxCategory(
  ACat: TInboxCategory): TStatusColorPair;
begin
  case ACat of
    icMatch:    Result := MakePair(CLR_CAT_MATCH, CLR_TEXT_INVERSE);
    icTransfer: Result := MakePair(CLR_CAT_TRANSFER, CLR_TEXT_PRIMARY);
    icMedical:  Result := MakePair(CLR_CAT_MEDICAL, CLR_TEXT_PRIMARY);
    icBoard:    Result := MakePair(CLR_CAT_BOARD, CLR_TEXT_INVERSE);
    icAcademy:  Result := MakePair(CLR_CAT_ACADEMY, CLR_TEXT_PRIMARY);
  else
    Result := MakePair(CLR_CAT_GENERAL, CLR_TEXT_PRIMARY);
  end;
end;

end.
