unit uFormatHelpers;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, DateUtils, Math,
  uGameTypes;

const
  DEFAULT_CURRENCY_SYMBOL = '$';

type
  { Zero-state, allocation-lean UI formatting helpers for grids, cards, and HUDs.
    Uses stack buffers and static LUTs to avoid locale/SysUtils overhead on Win32. }
  TFormatHelpers = class
  private
    class function FormatFixed1(AVal: Double): string; inline;
    class function FormatFixed2(AVal: Double): string; inline;
  public
    // Fast Integer & Currency Formatting
    class function FormatIntGrouped(AValue: Int64; AThousandSep: Char = ','): string;
    class function FormatMoney(AAmount: Int64;
      const ACurrency: string = DEFAULT_CURRENCY_SYMBOL): string;
    class function FormatMoneyCompact(AAmount: Int64;
      const ACurrency: string = DEFAULT_CURRENCY_SYMBOL): string;
    class function FormatMoneyDelta(AAmount: Int64;
      const ACurrency: string = DEFAULT_CURRENCY_SYMBOL): string;
    class function FormatWageWeekly(AWage: Integer;
      const ACurrency: string = DEFAULT_CURRENCY_SYMBOL): string; inline;

    // Percentages, Ratings, Numbers & Ranks
    class function FormatPercent(APct: Single; ADecimals: Byte = 0): string; inline;
    class function FormatRating(ARating: Single; AIsRated: Boolean = True): string; inline;
    class function FormatSignedInt(AVal: Integer): string; inline;
    class function FormatGoalDiff(AGD: Integer): string; inline;
    class function FormatOrdinal(ARank: Integer): string;
    class function FormatAttendance(AAttendance: Integer): string; inline;

    // Date, Season & Match Clock Formatting
    class function TryParseISODate(const AISO: string; out ADate: TDateTime): Boolean;
    class function FormatDateShort(ADate: TDateTime): string;
    class function FormatDateWithDay(ADate: TDateTime): string;
    class function FormatISODateShort(const AISO: string): string;
    class function FormatSeasonSpan(ASeasonYear: Integer): string; inline;
    class function FormatDaysUntil(ADays: Integer): string;
    class function FormatMatchMinute(AMinute: Byte; AIsHalfTime: Boolean = False;
      AIsFullTime: Boolean = False): string;
    class function FormatScoreline(AHomeGoals, AAwayGoals: Byte;
      AIsPlayed: Boolean = True): string; inline;

    // Player & Squad Status Formatting
    class function FormatPlayerAvailability(AInjuryDays: SmallInt;
      ASuspensionMatches: Byte; ACondition: Single): string;
    class function FormatContractExpiry(AEndYear, ACurrentSeason: Integer): string;
    class function FormatFormString(const AForm: string): string; inline;

    // Domain Enum Display Labels
    class function FormatBoardStatus(AStatus: TBoardStatus): string; inline;
    class function FormatOfferStatus(AStatus: TTransferOfferStatus): string; inline;
    class function FormatInboxCategory(ACat: TInboxCategory): string; inline;
    class function FormatTrainingFocus(AFocus: TTrainingFocus): string; inline;
    class function FormatTrainingIntensity(AIntensity: TTrainingIntensity): string; inline;

    // Text Layout Utility
    class function TruncateText(const AText: string; AMaxLen: Integer): string;
  end;

implementation

const
  MONTH_SHORT: array[1..12] of string[3] = (
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  );

  DOW_SHORT: array[1..7] of string[3] = (
    'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'
  );

{ TFormatHelpers }

class function TFormatHelpers.FormatFixed1(AVal: Double): string;
var
  Scaled, IntPart, FracPart: Int64;
begin
  Scaled := Round(Abs(AVal) * 10.0);
  IntPart := Scaled div 10;
  FracPart := Scaled mod 10;
  if AVal < 0.0 then
    Result := '-' + IntToStr(IntPart) + '.' + Chr(Ord('0') + FracPart)
  else
    Result := IntToStr(IntPart) + '.' + Chr(Ord('0') + FracPart);
end;

class function TFormatHelpers.FormatFixed2(AVal: Double): string;
var
  Scaled, IntPart, FracPart: Int64;
begin
  Scaled := Round(Abs(AVal) * 100.0);
  IntPart := Scaled div 100;
  FracPart := Scaled mod 100;
  if AVal < 0.0 then
    Result := '-' + IntToStr(IntPart) + '.' +
              Chr(Ord('0') + (FracPart div 10)) +
              Chr(Ord('0') + (FracPart mod 10))
  else
    Result := IntToStr(IntPart) + '.' +
              Chr(Ord('0') + (FracPart div 10)) +
              Chr(Ord('0') + (FracPart mod 10));
end;

class function TFormatHelpers.FormatIntGrouped(AValue: Int64;
  AThousandSep: Char): string;
var
  Buf: array[0..31] of Char;
  Pos, DigitCnt, Len: Integer;
  Neg: Boolean;
  UVal: QWord;
begin
  if AValue = 0 then
    Exit('0');

  Neg := AValue < 0;
  if Neg then
    UVal := QWord(-AValue)
  else
    UVal := QWord(AValue);

  Pos := High(Buf);
  DigitCnt := 0;

  while UVal > 0 do
  begin
    if (DigitCnt > 0) and ((DigitCnt mod 3) = 0) then
    begin
      Buf[Pos] := AThousandSep;
      Dec(Pos);
    end;
    Buf[Pos] := Chr(Ord('0') + (UVal mod 10));
    Dec(Pos);
    UVal := UVal div 10;
    Inc(DigitCnt);
  end;

  if Neg then
  begin
    Buf[Pos] := '-';
    Dec(Pos);
  end;

  Len := High(Buf) - Pos;
  SetLength(Result, Len);
  Move(Buf[Pos + 1], Result[1], Len);
end;

class function TFormatHelpers.FormatMoney(AAmount: Int64;
  const ACurrency: string): string;
begin
  if AAmount < 0 then
    Result := '-' + ACurrency + FormatIntGrouped(-AAmount)
  else
    Result := ACurrency + FormatIntGrouped(AAmount);
end;

class function TFormatHelpers.FormatMoneyCompact(AAmount: Int64;
  const ACurrency: string): string;
var
  AbsVal: Int64;
  Prefix: string;
begin
  if AAmount < 0 then
  begin
    Prefix := '-' + ACurrency;
    AbsVal := -AAmount;
  end
  else
  begin
    Prefix := ACurrency;
    AbsVal := AAmount;
  end;

  if AbsVal >= 1000000000 then
    Result := Prefix + FormatFixed2(AbsVal / 1000000000.0) + 'B'
  else if AbsVal >= 10000000 then
    Result := Prefix + FormatFixed1(AbsVal / 1000000.0) + 'M'
  else if AbsVal >= 1000000 then
    Result := Prefix + FormatFixed2(AbsVal / 1000000.0) + 'M'
  else if AbsVal >= 10000 then
    Result := Prefix + IntToStr(Round(AbsVal / 1000.0)) + 'K'
  else if AbsVal >= 1000 then
    Result := Prefix + FormatFixed1(AbsVal / 1000.0) + 'K'
  else
    Result := Prefix + IntToStr(AbsVal);
end;

class function TFormatHelpers.FormatMoneyDelta(AAmount: Int64;
  const ACurrency: string): string;
begin
  if AAmount > 0 then
    Result := '+' + FormatMoneyCompact(AAmount, ACurrency)
  else if AAmount < 0 then
    Result := FormatMoneyCompact(AAmount, ACurrency)
  else
    Result := ACurrency + '0';
end;

class function TFormatHelpers.FormatWageWeekly(AWage: Integer;
  const ACurrency: string): string;
begin
  Result := FormatMoneyCompact(AWage, ACurrency) + '/wk';
end;

class function TFormatHelpers.FormatPercent(APct: Single;
  ADecimals: Byte): string;
begin
  if ADecimals = 0 then
    Result := IntToStr(Round(APct)) + '%'
  else if ADecimals = 1 then
    Result := FormatFixed1(APct) + '%'
  else
    Result := FormatFixed2(APct) + '%';
end;

class function TFormatHelpers.FormatRating(ARating: Single;
  AIsRated: Boolean): string;
begin
  if (not AIsRated) or (ARating <= 0.0) then
    Result := '-'
  else
    Result := FormatFixed1(ARating);
end;

class function TFormatHelpers.FormatSignedInt(AVal: Integer): string;
begin
  if AVal > 0 then
    Result := '+' + IntToStr(AVal)
  else
    Result := IntToStr(AVal);
end;

class function TFormatHelpers.FormatGoalDiff(AGD: Integer): string;
begin
  Result := FormatSignedInt(AGD);
end;

class function TFormatHelpers.FormatOrdinal(ARank: Integer): string;
var
  Mod100, Mod10: Integer;
begin
  if ARank <= 0 then
    Exit('-');

  Mod100 := ARank mod 100;
  if (Mod100 >= 11) and (Mod100 <= 13) then
    Exit(IntToStr(ARank) + 'th');

  Mod10 := ARank mod 10;
  case Mod10 of
    1: Result := IntToStr(ARank) + 'st';
    2: Result := IntToStr(ARank) + 'nd';
    3: Result := IntToStr(ARank) + 'rd';
  else
    Result := IntToStr(ARank) + 'th';
  end;
end;

class function TFormatHelpers.FormatAttendance(AAttendance: Integer): string;
begin
  if AAttendance <= 0 then
    Result := '-'
  else
    Result := FormatIntGrouped(AAttendance);
end;

class function TFormatHelpers.TryParseISODate(const AISO: string;
  out ADate: TDateTime): Boolean;
var
  Y, M, D: Integer;
begin
  Result := False;
  ADate := 0;
  if (Length(AISO) < 10) or (AISO[5] <> '-') or (AISO[8] <> '-') then
    Exit;

  Y := StrToIntDef(Copy(AISO, 1, 4), 0);
  M := StrToIntDef(Copy(AISO, 6, 2), 0);
  D := StrToIntDef(Copy(AISO, 9, 2), 0);
  if (Y >= 1900) and (M >= 1) and (M <= 12) and (D >= 1) and (D <= 31) then
    Result := TryEncodeDate(Word(Y), Word(M), Word(D), ADate);
end;

class function TFormatHelpers.FormatDateShort(ADate: TDateTime): string;
var
  Y, M, D: Word;
begin
  if ADate <= 0 then
    Exit('-');

  DecodeDate(ADate, Y, M, D);
  Result := IntToStr(D) + ' ' + MONTH_SHORT[M] + ' ' + IntToStr(Y);
end;

class function TFormatHelpers.FormatDateWithDay(ADate: TDateTime): string;
var
  Y, M, D: Word;
  DOW: Integer;
begin
  if ADate <= 0 then
    Exit('-');

  DecodeDate(ADate, Y, M, D);
  DOW := DayOfTheWeek(ADate);
  Result := DOW_SHORT[DOW] + ', ' + IntToStr(D) + ' ' + MONTH_SHORT[M] + ' ' + IntToStr(Y);
end;

class function TFormatHelpers.FormatISODateShort(const AISO: string): string;
var
  Dt: TDateTime;
begin
  if TryParseISODate(AISO, Dt) then
    Result := FormatDateShort(Dt)
  else
    Result := AISO;
end;

class function TFormatHelpers.FormatSeasonSpan(ASeasonYear: Integer): string;
var
  NextShort: Integer;
begin
  NextShort := (ASeasonYear + 1) mod 100;
  if NextShort < 10 then
    Result := IntToStr(ASeasonYear) + '/0' + IntToStr(NextShort)
  else
    Result := IntToStr(ASeasonYear) + '/' + IntToStr(NextShort);
end;

class function TFormatHelpers.FormatDaysUntil(ADays: Integer): string;
begin
  if ADays < 0 then
    Result := '-'
  else if ADays = 0 then
    Result := 'Matchday'
  else if ADays = 1 then
    Result := 'Tomorrow'
  else
    Result := 'In ' + IntToStr(ADays) + ' days';
end;

class function TFormatHelpers.FormatMatchMinute(AMinute: Byte;
  AIsHalfTime, AIsFullTime: Boolean): string;
begin
  if AIsFullTime then
    Result := 'FT'
  else if AIsHalfTime then
    Result := 'HT'
  else if AMinute > 90 then
    Result := '90+' + IntToStr(AMinute - 90) + ''''
  else
    Result := IntToStr(AMinute) + '''';
end;

class function TFormatHelpers.FormatScoreline(AHomeGoals, AAwayGoals: Byte;
  AIsPlayed: Boolean): string;
begin
  if not AIsPlayed then
    Result := 'vs'
  else
    Result := IntToStr(AHomeGoals) + ' - ' + IntToStr(AAwayGoals);
end;

class function TFormatHelpers.FormatPlayerAvailability(AInjuryDays: SmallInt;
  ASuspensionMatches: Byte; ACondition: Single): string;
begin
  if AInjuryDays > 0 then
    Result := 'INJ (' + IntToStr(AInjuryDays) + 'd)'
  else if ASuspensionMatches > 0 then
    Result := 'SUSP (' + IntToStr(ASuspensionMatches) + ')'
  else if ACondition < 65.0 then
    Result := 'TIRED'
  else
    Result := 'FIT';
end;

class function TFormatHelpers.FormatContractExpiry(AEndYear,
  ACurrentSeason: Integer): string;
var
  YearsLeft: Integer;
begin
  if AEndYear <= 0 then
    Exit('Free');

  YearsLeft := AEndYear - ACurrentSeason;
  if YearsLeft <= 0 then
    Result := IntToStr(AEndYear) + ' (Exp)'
  else
    Result := IntToStr(AEndYear) + ' (' + IntToStr(YearsLeft) + 'y)';
end;

class function TFormatHelpers.FormatFormString(const AForm: string): string;
begin
  if AForm = '' then
    Result := '-'
  else
    Result := UpperCase(AForm);
end;

class function TFormatHelpers.FormatBoardStatus(AStatus: TBoardStatus): string;
begin
  case AStatus of
    bsSecure:    Result := 'Secure';
    bsWarning:   Result := 'Under Pressure';
    bsUltimatum: Result := 'Ultimatum';
  else
    Result := 'Secure';
  end;
end;

class function TFormatHelpers.FormatOfferStatus(
  AStatus: TTransferOfferStatus): string;
begin
  case AStatus of
    tosPending:   Result := 'Pending';
    tosAccepted:  Result := 'Accepted';
    tosRejected:  Result := 'Rejected';
    tosCompleted: Result := 'Completed';
  else
    Result := 'Unknown';
  end;
end;

class function TFormatHelpers.FormatInboxCategory(ACat: TInboxCategory): string;
begin
  case ACat of
    icGeneral:  Result := 'General';
    icMatch:    Result := 'Match';
    icTransfer: Result := 'Transfer';
    icMedical:  Result := 'Medical';
    icBoard:    Result := 'Board';
    icAcademy:  Result := 'Academy';
  else
    Result := 'General';
  end;
end;

class function TFormatHelpers.FormatTrainingFocus(
  AFocus: TTrainingFocus): string;
begin
  case AFocus of
    tfPhysical:  Result := 'Physical';
    tfAttacking: Result := 'Attacking';
    tfDefending: Result := 'Defending';
    tfTactics:   Result := 'Tactics';
    tfRecovery:  Result := 'Recovery';
  else
    Result := 'Balanced';
  end;
end;

class function TFormatHelpers.FormatTrainingIntensity(
  AIntensity: TTrainingIntensity): string;
begin
  case AIntensity of
    tiLight:  Result := 'Light';
    tiMedium: Result := 'Medium';
    tiHigh:   Result := 'High';
  else
    Result := 'Medium';
  end;
end;

class function TFormatHelpers.TruncateText(const AText: string;
  AMaxLen: Integer): string;
begin
  if (AMaxLen <= 0) or (Length(AText) <= AMaxLen) then
    Result := AText
  else if AMaxLen <= 3 then
    Result := Copy(AText, 1, AMaxLen)
  else
    Result := Copy(AText, 1, AMaxLen - 3) + '...';
end;

end.

