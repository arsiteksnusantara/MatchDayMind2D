unit uCtrlProgressBar;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Math,
  uUITheme, uStatusColors, uFormatHelpers;

type
  { Automatic semantic color mode for sports-management metrics }
  TProgressBarColorMode = (
    pbcCustom,
    pbcAccent,
    pbcCondition,
    pbcSharpness,
    pbcMorale,
    pbcFamiliarity,
    pbcConfidence
  );

  { Lightweight, zero-HWND, allocation-free progress bar control for LCL/Win32.
    Supports rounded tracks, semantic threshold coloring, and centered labels. }
  TCtrlProgressBar = class(TGraphicControl)
  private
    FValue: Single;
    FMinValue: Single;
    FMaxValue: Single;
    FBarColor: TColor;
    FBackColor: TColor;
    FBorderColor: TColor;
    FTextColor: TColor;
    FColorMode: TProgressBarColorMode;
    FShowText: Boolean;
    FShowBorder: Boolean;
    FCornerRadius: Byte;
    FDecimals: Byte;
    FTextPrefix: string;
    FTextSuffix: string;
    FCustomText: string;

    procedure SetValue(AValue: Single);
    procedure SetMinValue(AValue: Single);
    procedure SetMaxValue(AValue: Single);
    procedure SetBarColor(AValue: TColor);
    procedure SetBackColor(AValue: TColor);
    procedure SetBorderColor(AValue: TColor);
    procedure SetTextColor(AValue: TColor);
    procedure SetColorMode(AValue: TProgressBarColorMode);
    procedure SetShowText(AValue: Boolean);
    procedure SetShowBorder(AValue: Boolean);
    procedure SetCornerRadius(AValue: Byte);
    procedure SetDecimals(AValue: Byte);
    procedure SetTextPrefix(const AValue: string);
    procedure SetTextSuffix(const AValue: string);
    procedure SetCustomText(const AValue: string);

    function ResolveFillColor(APct: Single): TColor; inline;
    function BuildDisplayText(APct: Single): string;
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;

    { Atomic update to avoid redundant repaints when setting value and bounds together }
    procedure SetRangeValue(AValue, AMin, AMax: Single);
    function GetPercentage: Single; inline;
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

    property Value: Single read FValue write SetValue;
    property MinValue: Single read FMinValue write SetMinValue;
    property MaxValue: Single read FMaxValue write SetMaxValue;
    property BarColor: TColor read FBarColor write SetBarColor default CLR_ACCENT_PRIMARY;
    property BackColor: TColor read FBackColor write SetBackColor default CLR_BG_DARKEST;
    property BorderColor: TColor read FBorderColor write SetBorderColor default CLR_BORDER_SUBTLE;
    property TextColor: TColor read FTextColor write SetTextColor default CLR_TEXT_PRIMARY;
    property ColorMode: TProgressBarColorMode read FColorMode write SetColorMode default pbcCustom;
    property ShowText: Boolean read FShowText write SetShowText default True;
    property ShowBorder: Boolean read FShowBorder write SetShowBorder default True;
    property CornerRadius: Byte read FCornerRadius write SetCornerRadius default 4;
    property Decimals: Byte read FDecimals write SetDecimals default 0;
    property TextPrefix: string read FTextPrefix write SetTextPrefix;
    property TextSuffix: string read FTextSuffix write SetTextSuffix;
    property CustomText: string read FCustomText write SetCustomText;
  end;

implementation

{ TCtrlProgressBar }

constructor TCtrlProgressBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  Width         := 160;
  Height        := 18;
  FValue        := 0.0;
  FMinValue     := 0.0;
  FMaxValue     := 100.0;
  FBarColor     := CLR_ACCENT_PRIMARY;
  FBackColor    := CLR_BG_DARKEST;
  FBorderColor  := CLR_BORDER_SUBTLE;
  FTextColor    := CLR_TEXT_PRIMARY;
  FColorMode    := pbcCustom;
  FShowText     := True;
  FShowBorder   := True;
  FCornerRadius := 4;
  FDecimals     := 0;
  FTextPrefix   := '';
  FTextSuffix   := '%';
  FCustomText   := '';

  Font.Name  := UI_FONT_NAME;
  Font.Size  := UI_FONT_XS;
  Font.Style := [fsBold];
  Font.Color := CLR_TEXT_PRIMARY;
end;

procedure TCtrlProgressBar.SetValue(AValue: Single);
begin
  if SameValue(FValue, AValue) then
    Exit;
  FValue := AValue;
  Invalidate;
end;

procedure TCtrlProgressBar.SetMinValue(AValue: Single);
begin
  if SameValue(FMinValue, AValue) then
    Exit;
  FMinValue := AValue;
  Invalidate;
end;

procedure TCtrlProgressBar.SetMaxValue(AValue: Single);
begin
  if SameValue(FMaxValue, AValue) then
    Exit;
  FMaxValue := AValue;
  Invalidate;
end;

procedure TCtrlProgressBar.SetBarColor(AValue: TColor);
begin
  if FBarColor = AValue then
    Exit;
  FBarColor := AValue;
  if FColorMode = pbcCustom then
    Invalidate;
end;

procedure TCtrlProgressBar.SetBackColor(AValue: TColor);
begin
  if FBackColor = AValue then
    Exit;
  FBackColor := AValue;
  Invalidate;
end;

procedure TCtrlProgressBar.SetBorderColor(AValue: TColor);
begin
  if FBorderColor = AValue then
    Exit;
  FBorderColor := AValue;
  if FShowBorder then
    Invalidate;
end;

procedure TCtrlProgressBar.SetTextColor(AValue: TColor);
begin
  if FTextColor = AValue then
    Exit;
  FTextColor := AValue;
  if FShowText then
    Invalidate;
end;

procedure TCtrlProgressBar.SetColorMode(AValue: TProgressBarColorMode);
begin
  if FColorMode = AValue then
    Exit;
  FColorMode := AValue;
  Invalidate;
end;

procedure TCtrlProgressBar.SetShowText(AValue: Boolean);
begin
  if FShowText = AValue then
    Exit;
  FShowText := AValue;
  Invalidate;
end;

procedure TCtrlProgressBar.SetShowBorder(AValue: Boolean);
begin
  if FShowBorder = AValue then
    Exit;
  FShowBorder := AValue;
  Invalidate;
end;

procedure TCtrlProgressBar.SetCornerRadius(AValue: Byte);
begin
  if FCornerRadius = AValue then
    Exit;
  FCornerRadius := AValue;
  Invalidate;
end;

procedure TCtrlProgressBar.SetDecimals(AValue: Byte);
begin
  if FDecimals = AValue then
    Exit;
  FDecimals := AValue;
  if FShowText then
    Invalidate;
end;

procedure TCtrlProgressBar.SetTextPrefix(const AValue: string);
begin
  if FTextPrefix = AValue then
    Exit;
  FTextPrefix := AValue;
  if FShowText then
    Invalidate;
end;

procedure TCtrlProgressBar.SetTextSuffix(const AValue: string);
begin
  if FTextSuffix = AValue then
    Exit;
  FTextSuffix := AValue;
  if FShowText then
    Invalidate;
end;

procedure TCtrlProgressBar.SetCustomText(const AValue: string);
begin
  if FCustomText = AValue then
    Exit;
  FCustomText := AValue;
  if FShowText then
    Invalidate;
end;

procedure TCtrlProgressBar.SetRangeValue(AValue, AMin, AMax: Single);
begin
  if SameValue(FValue, AValue) and SameValue(FMinValue, AMin) and
     SameValue(FMaxValue, AMax) then
    Exit;
  FMinValue := AMin;
  FMaxValue := AMax;
  FValue    := AValue;
  Invalidate;
end;

function TCtrlProgressBar.GetPercentage: Single;
var
  Span: Single;
begin
  Span := FMaxValue - FMinValue;
  if Span <= 0.0001 then
    Exit(0.0);

  Result := ((FValue - FMinValue) / Span) * 100.0;
  if Result < 0.0 then
    Result := 0.0
  else if Result > 100.0 then
    Result := 100.0;
end;

function TCtrlProgressBar.ResolveFillColor(APct: Single): TColor;
var
  PctByte: Byte;
begin
  case FColorMode of
    pbcAccent:
      Result := CLR_ACCENT_PRIMARY;
    pbcCondition:
      Result := TStatusColors.ForCondition(APct);
    pbcSharpness:
      begin
        PctByte := Byte(Round(APct));
        Result := TStatusColors.ForSharpness(PctByte);
      end;
    pbcMorale:
      begin
        PctByte := Byte(Round(APct));
        Result := TStatusColors.ForMorale(PctByte);
      end;
    pbcFamiliarity:
      begin
        PctByte := Byte(Round(APct));
        Result := TStatusColors.ForFamiliarity(PctByte);
      end;
    pbcConfidence:
      begin
        PctByte := Byte(Round(APct));
        Result := TStatusColors.ForBoardConfidence(PctByte);
      end;
  else
    Result := FBarColor;
  end;
end;

function TCtrlProgressBar.BuildDisplayText(APct: Single): string;
begin
  if FCustomText <> '' then
    Exit(FCustomText);

  if (FTextSuffix = '%') and SameValue(FMinValue, 0.0) and SameValue(FMaxValue, 100.0) then
    Result := FTextPrefix + TFormatHelpers.FormatPercent(APct, FDecimals)
  else if FDecimals = 0 then
    Result := FTextPrefix + IntToStr(Round(FValue)) + FTextSuffix
  else
    Result := FTextPrefix + FloatToStrF(FValue, ffFixed, 10, FDecimals) + FTextSuffix;
end;

procedure TCtrlProgressBar.Paint;
var
  R, FillR: TRect;
  Pct: Single;
  FillW, InnerW, Rad, Inset: Integer;
  FillClr: TColor;
  LabelTxt: string;
  TS: TTextStyle;
begin
  if (Width <= 0) or (Height <= 0) then
    Exit;

  R := ClientRect;
  Pct := GetPercentage;
  FillClr := ResolveFillColor(Pct);

  Rad := FCornerRadius;
  if Rad * 2 > Height then
    Rad := Height div 2;

  // 1. Track Background
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := FBackColor;
  if FShowBorder then
  begin
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Color := FBorderColor;
    Inset := 1;
  end
  else
  begin
    Canvas.Pen.Style := psClear;
    Inset := 0;
  end;

  if Rad > 0 then
    Canvas.RoundRect(R.Left, R.Top, R.Right, R.Bottom, Rad * 2, Rad * 2)
  else
    Canvas.Rectangle(R);

  // 2. Active Fill Bar
  InnerW := (R.Right - R.Left) - (Inset * 2);
  if (InnerW > 0) and (Pct > 0.0) then
  begin
    FillW := Round(InnerW * (Pct * 0.01));
    if FillW < 1 then
      FillW := 1
    else if FillW > InnerW then
      FillW := InnerW;

    FillR := Rect(
      R.Left + Inset,
      R.Top + Inset,
      R.Left + Inset + FillW,
      R.Bottom - Inset
    );

    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := FillClr;
    Canvas.Pen.Style   := psClear;

    if (Rad > 1) and (FillW >= Rad * 2) then
      Canvas.RoundRect(FillR.Left, FillR.Top, FillR.Right, FillR.Bottom,
        (Rad - 1) * 2, (Rad - 1) * 2)
    else
      Canvas.FillRect(FillR);
  end;

  // 3. Re-stroke crisp outer border over fill edges
  if FShowBorder then
  begin
    Canvas.Brush.Style := bsClear;
    Canvas.Pen.Style   := psSolid;
    Canvas.Pen.Color   := FBorderColor;
    if Rad > 0 then
      Canvas.RoundRect(R.Left, R.Top, R.Right, R.Bottom, Rad * 2, Rad * 2)
    else
      Canvas.Rectangle(R);
  end;

  // 4. Centered Text Label
  if FShowText and (Height >= 12) then
  begin
    LabelTxt := BuildDisplayText(Pct);
    if LabelTxt <> '' then
    begin
      Canvas.Font.Assign(Font);
      Canvas.Font.Color := FTextColor;
      Canvas.Brush.Style := bsClear;

      TS := Canvas.TextStyle;
      TS.Alignment  := taCenter;
      TS.Layout     := tlCenter;
      TS.SingleLine := True;
      TS.Opaque     := False;
      Canvas.TextRect(R, R.Left, R.Top, LabelTxt, TS);
    end;
  end;
end;

end.

