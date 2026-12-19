unit uCtrlFormBadges;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Math,
  uUITheme, uStatusColors;

const
  FORM_BADGES_MAX_CAP = 10;

type
  { Lightweight, zero-HWND, allocation-free match form badge strip for LCL/Win32.
    Renders W/D/L badges (chronological left-to-right) and exposes a static
    canvas renderer for direct reuse inside owner-drawn TStringGrid cells. }
  TCtrlFormBadges = class(TGraphicControl)
  private
    FFormString: string;
    FMaxBadges: Byte;
    FBadgeSize: Byte;
    FBadgeSpacing: Byte;
    FCornerRadius: Byte;
    FShowEmptySlots: Boolean;
    FShowBorder: Boolean;
    FFillBackground: Boolean;
    FBackColor: TColor;
    FAlignment: TAlignment;

    procedure SetFormString(const AValue: string);
    procedure SetMaxBadges(AValue: Byte);
    procedure SetBadgeSize(AValue: Byte);
    procedure SetBadgeSpacing(AValue: Byte);
    procedure SetCornerRadius(AValue: Byte);
    procedure SetShowEmptySlots(AValue: Boolean);
    procedure SetShowBorder(AValue: Boolean);
    procedure SetFillBackground(AValue: Boolean);
    procedure SetBackColor(AValue: TColor);
    procedure SetAlignment(AValue: TAlignment);

    class function CharToConstLabel(ACh: Char): string; inline;
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;

    { Atomic update to avoid redundant invalidations }
    procedure SetFormData(const AForm: string; AMaxBadges: Byte = 5);
    function CalcRequiredWidth: Integer; inline;

    { Zero-allocation static renderer reusable inside TStringGrid.OnDrawCell }
    class procedure DrawFormBadges(ACanvas: TCanvas; const ARect: TRect;
      const AForm: string; AMaxBadges: Byte = 5; ABadgeSize: Byte = 18;
      ASpacing: Byte = 3; ACornerRadius: Byte = 4; AShowEmpty: Boolean = False;
      AShowBorder: Boolean = False; AAlign: TAlignment = taLeftJustify);
  published
    property Align;
    property Anchors;
    property Constraints;
    property Enabled;
    property Font;
    property Hint;
    property ParentFont;
    property ParentShowHint;
    property ShowHint;
    property Visible;
    property OnClick;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;

    property FormString: string read FFormString write SetFormString;
    property MaxBadges: Byte read FMaxBadges write SetMaxBadges default 5;
    property BadgeSize: Byte read FBadgeSize write SetBadgeSize default 20;
    property BadgeSpacing: Byte read FBadgeSpacing write SetBadgeSpacing default 4;
    property CornerRadius: Byte read FCornerRadius write SetCornerRadius default 4;
    property ShowEmptySlots: Boolean read FShowEmptySlots write SetShowEmptySlots default True;
    property ShowBorder: Boolean read FShowBorder write SetShowBorder default True;
    property FillBackground: Boolean read FFillBackground write SetFillBackground default False;
    property BackColor: TColor read FBackColor write SetBackColor default CLR_BG_CARD;
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
  end;

implementation

{ TCtrlFormBadges }

constructor TCtrlFormBadges.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFormString     := '';
  FMaxBadges      := 5;
  FBadgeSize      := 20;
  FBadgeSpacing   := 4;
  FCornerRadius   := 4;
  FShowEmptySlots := True;
  FShowBorder     := True;
  FFillBackground := False;
  FBackColor      := CLR_BG_CARD;
  FAlignment      := taLeftJustify;

  Width  := CalcRequiredWidth;
  Height := 24;

  Font.Name  := UI_FONT_NAME;
  Font.Size  := UI_FONT_XS;
  Font.Style := [fsBold];
  Font.Color := CLR_TEXT_PRIMARY;
end;

procedure TCtrlFormBadges.SetFormString(const AValue: string);
begin
  if FFormString = AValue then
    Exit;
  FFormString := AValue;
  Invalidate;
end;

procedure TCtrlFormBadges.SetMaxBadges(AValue: Byte);
var
  Clamped: Byte;
begin
  if AValue < 1 then
    Clamped := 1
  else if AValue > FORM_BADGES_MAX_CAP then
    Clamped := FORM_BADGES_MAX_CAP
  else
    Clamped := AValue;

  if FMaxBadges = Clamped then
    Exit;
  FMaxBadges := Clamped;
  Invalidate;
end;

procedure TCtrlFormBadges.SetBadgeSize(AValue: Byte);
var
  Clamped: Byte;
begin
  if AValue < 10 then
    Clamped := 10
  else
    Clamped := AValue;

  if FBadgeSize = Clamped then
    Exit;
  FBadgeSize := Clamped;
  Invalidate;
end;

procedure TCtrlFormBadges.SetBadgeSpacing(AValue: Byte);
begin
  if FBadgeSpacing = AValue then
    Exit;
  FBadgeSpacing := AValue;
  Invalidate;
end;

procedure TCtrlFormBadges.SetCornerRadius(AValue: Byte);
begin
  if FCornerRadius = AValue then
    Exit;
  FCornerRadius := AValue;
  Invalidate;
end;

procedure TCtrlFormBadges.SetShowEmptySlots(AValue: Boolean);
begin
  if FShowEmptySlots = AValue then
    Exit;
  FShowEmptySlots := AValue;
  Invalidate;
end;

procedure TCtrlFormBadges.SetShowBorder(AValue: Boolean);
begin
  if FShowBorder = AValue then
    Exit;
  FShowBorder := AValue;
  Invalidate;
end;

procedure TCtrlFormBadges.SetFillBackground(AValue: Boolean);
begin
  if FFillBackground = AValue then
    Exit;
  FFillBackground := AValue;
  if FFillBackground then
    ControlStyle := ControlStyle + [csOpaque]
  else
    ControlStyle := ControlStyle - [csOpaque];
  Invalidate;
end;

procedure TCtrlFormBadges.SetBackColor(AValue: TColor);
begin
  if FBackColor = AValue then
    Exit;
  FBackColor := AValue;
  if FFillBackground then
    Invalidate;
end;

procedure TCtrlFormBadges.SetAlignment(AValue: TAlignment);
begin
  if FAlignment = AValue then
    Exit;
  FAlignment := AValue;
  Invalidate;
end;

procedure TCtrlFormBadges.SetFormData(const AForm: string; AMaxBadges: Byte);
var
  ClampedMax: Byte;
begin
  if AMaxBadges < 1 then
    ClampedMax := 1
  else if AMaxBadges > FORM_BADGES_MAX_CAP then
    ClampedMax := FORM_BADGES_MAX_CAP
  else
    ClampedMax := AMaxBadges;

  if (FFormString = AForm) and (FMaxBadges = ClampedMax) then
    Exit;

  FFormString := AForm;
  FMaxBadges  := ClampedMax;
  Invalidate;
end;

function TCtrlFormBadges.CalcRequiredWidth: Integer;
begin
  Result := (Integer(FMaxBadges) * Integer(FBadgeSize)) +
            (Max(0, Integer(FMaxBadges) - 1) * Integer(FBadgeSpacing));
end;

class function TCtrlFormBadges.CharToConstLabel(ACh: Char): string;
begin
  case ACh of
    'W': Result := 'W';
    'D': Result := 'D';
    'L': Result := 'L';
  else
    Result := '-';
  end;
end;

class procedure TCtrlFormBadges.DrawFormBadges(ACanvas: TCanvas;
  const ARect: TRect; const AForm: string; AMaxBadges: Byte; ABadgeSize: Byte;
  ASpacing: Byte; ACornerRadius: Byte; AShowEmpty: Boolean;
  AShowBorder: Boolean; AAlign: TAlignment);
var
  Buf: array[0..FORM_BADGES_MAX_CAP - 1] of Char;
  MaxB, ValidCnt, DrawCnt, I, SrcLen, StartIdx: Integer;
  SizePx, RadPx, TotalW, StartX, StartY, XPos: Integer;
  Ch: Char;
  Colors: TStatusColorPair;
  BadgeR: TRect;
  TS: TTextStyle;
begin
  if (ACanvas = nil) or (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then
    Exit;

  if AMaxBadges < 1 then
    MaxB := 1
  else if AMaxBadges > FORM_BADGES_MAX_CAP then
    MaxB := FORM_BADGES_MAX_CAP
  else
    MaxB := AMaxBadges;

  // Extract up to MaxB valid W/D/L characters from the tail (most recent matches)
  ValidCnt := 0;
  SrcLen := Length(AForm);
  if SrcLen > 0 then
  begin
    StartIdx := Max(1, SrcLen - MaxB + 1);
    for I := StartIdx to SrcLen do
    begin
      Ch := UpCase(AForm[I]);
      if (Ch = 'W') or (Ch = 'D') or (Ch = 'L') then
      begin
        Buf[ValidCnt] := Ch;
        Inc(ValidCnt);
        if ValidCnt >= MaxB then
          Break;
      end;
    end;
  end;

  if AShowEmpty then
    DrawCnt := MaxB
  else
    DrawCnt := ValidCnt;

  if DrawCnt <= 0 then
    Exit;

  // Clamp badge size to available height so badges never clip vertically
  SizePx := Min(Integer(ABadgeSize), ARect.Bottom - ARect.Top);
  if SizePx < 8 then
    Exit;

  RadPx := Min(Integer(ACornerRadius), SizePx div 2);
  TotalW := (DrawCnt * SizePx) + ((DrawCnt - 1) * Integer(ASpacing));

  case AAlign of
    taCenter:
      StartX := ARect.Left + ((ARect.Right - ARect.Left - TotalW) div 2);
    taRightJustify:
      StartX := ARect.Right - TotalW;
  else
    StartX := ARect.Left;
  end;

  StartY := ARect.Top + ((ARect.Bottom - ARect.Top - SizePx) div 2);

  TS := ACanvas.TextStyle;
  TS.Alignment  := taCenter;
  TS.Layout     := tlCenter;
  TS.SingleLine := True;
  TS.Opaque     := False;

  XPos := StartX;
  for I := 0 to DrawCnt - 1 do
  begin
    if I < ValidCnt then
      Ch := Buf[I]
    else
      Ch := '-';

    Colors := TStatusColors.ForFormChar(Ch);
    BadgeR := Rect(XPos, StartY, XPos + SizePx, StartY + SizePx);

    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := Colors.Bg;

    if AShowBorder then
    begin
      ACanvas.Pen.Style := psSolid;
      if Ch = '-' then
        ACanvas.Pen.Color := CLR_BORDER_SUBTLE
      else
        ACanvas.Pen.Color := Colors.Fg;
    end
    else
    begin
      ACanvas.Pen.Style := psClear;
    end;

    if RadPx > 0 then
      ACanvas.RoundRect(BadgeR.Left, BadgeR.Top, BadgeR.Right, BadgeR.Bottom,
        RadPx * 2, RadPx * 2)
    else
      ACanvas.Rectangle(BadgeR);

    ACanvas.Brush.Style := bsClear;
    ACanvas.Font.Color  := Colors.Fg;
    ACanvas.TextRect(BadgeR, BadgeR.Left, BadgeR.Top, CharToConstLabel(Ch), TS);

    Inc(XPos, SizePx + Integer(ASpacing));
  end;
end;

procedure TCtrlFormBadges.Paint;
var
  R: TRect;
begin
  if (Width <= 0) or (Height <= 0) then
    Exit;

  R := ClientRect;
  if FFillBackground then
  begin
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := FBackColor;
    Canvas.FillRect(R);
  end;

  Canvas.Font.Assign(Font);
  DrawFormBadges(
    Canvas,
    R,
    FFormString,
    FMaxBadges,
    FBadgeSize,
    FBadgeSpacing,
    FCornerRadius,
    FShowEmptySlots,
    FShowBorder,
    FAlignment
  );
end;

end.

