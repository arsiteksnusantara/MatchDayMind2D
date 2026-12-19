unit uCtrlSidebarButton;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Math,
  uUITheme, uStatusColors;

type
  { Lightweight, zero-HWND, allocation-free sidebar navigation button for LCL/Win32.
    Supports active accent bar, hover/press states, optional glyph prefix,
    right-aligned notification badge pill, and sibling GroupIndex mutual exclusion. }
  TCtrlSidebarButton = class(TGraphicControl)
  private
    FActive: Boolean;
    FHovered: Boolean;
    FPressed: Boolean;
    FBadgeCount: Integer;
    FGroupIndex: Integer;
    FIconGlyph: string;
    FNavKey: string;
    FNormalColor: TColor;
    FHoverColor: TColor;
    FActiveColor: TColor;
    FAccentColor: TColor;
    FBadgeColor: TColor;
    FCornerRadius: Byte;
    FHorizontalPadding: Byte;

    procedure SetActive(AValue: Boolean);
    procedure SetBadgeCount(AValue: Integer);
    procedure SetIconGlyph(const AValue: string);
    procedure SetNormalColor(AValue: TColor);
    procedure SetHoverColor(AValue: TColor);
    procedure SetActiveColor(AValue: TColor);
    procedure SetAccentColor(AValue: TColor);
    procedure SetBadgeColor(AValue: TColor);
    procedure SetCornerRadius(AValue: Byte);
    procedure SetHorizontalPadding(AValue: Byte);

    procedure DeactivateGroupSiblings;
    function FormatBadgeText: string; inline;
  protected
    procedure Paint; override;
    procedure TextChanged; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure Click; override;
  public
    constructor Create(AOwner: TComponent); override;

    { Atomic state update to avoid redundant repaints }
    procedure SetButtonState(const ACaption: string; AActive: Boolean;
      ABadgeCount: Integer = 0);
  published
    property Align;
    property Anchors;
    property Caption;
    property Constraints;
    property Enabled;
    property Font;
    property Hint;
    property ParentFont;
    property ParentShowHint;
    property ShowHint;
    property Tag;
    property Visible;
    property OnClick;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;

    property Active: Boolean read FActive write SetActive default False;
    property BadgeCount: Integer read FBadgeCount write SetBadgeCount default 0;
    property GroupIndex: Integer read FGroupIndex write FGroupIndex default 1;
    property IconGlyph: string read FIconGlyph write SetIconGlyph;
    property NavKey: string read FNavKey write FNavKey;
    property NormalColor: TColor read FNormalColor write SetNormalColor default CLR_BG_PANEL;
    property HoverColor: TColor read FHoverColor write SetHoverColor default CLR_BG_HOVER;
    property ActiveColor: TColor read FActiveColor write SetActiveColor default CLR_BG_SELECTED;
    property AccentColor: TColor read FAccentColor write SetAccentColor default CLR_ACCENT_PRIMARY;
    property BadgeColor: TColor read FBadgeColor write SetBadgeColor default CLR_STATUS_DANGER;
    property CornerRadius: Byte read FCornerRadius write SetCornerRadius default 6;
    property HorizontalPadding: Byte read FHorizontalPadding write SetHorizontalPadding default 12;
  end;

implementation

const
  ACCENT_BAR_WIDTH = 3;
  GLYPH_COL_WIDTH  = 22;
  BADGE_HEIGHT     = 18;
  BADGE_MIN_WIDTH  = 22;

{ TCtrlSidebarButton }

constructor TCtrlSidebarButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle       := ControlStyle + [csOpaque];
  Width              := UI_SIDEBAR_WIDTH - (UI_PAD_SM * 2);
  Height             := 38;
  Cursor             := crHandPoint;

  FActive            := False;
  FHovered           := False;
  FPressed           := False;
  FBadgeCount        := 0;
  FGroupIndex        := 1;
  FIconGlyph         := '';
  FNavKey            := '';
  FNormalColor       := CLR_BG_PANEL;
  FHoverColor        := CLR_BG_HOVER;
  FActiveColor       := CLR_BG_SELECTED;
  FAccentColor       := CLR_ACCENT_PRIMARY;
  FBadgeColor        := CLR_STATUS_DANGER;
  FCornerRadius      := 6;
  FHorizontalPadding := 12;

  Font.Name  := UI_FONT_NAME;
  Font.Size  := UI_FONT_MD;
  Font.Color := CLR_TEXT_SECONDARY;
end;

procedure TCtrlSidebarButton.DeactivateGroupSiblings;
var
  I: Integer;
  Sibling: TControl;
begin
  if (Parent = nil) or (FGroupIndex <= 0) then
    Exit;

  for I := 0 to Parent.ControlCount - 1 do
  begin
    Sibling := Parent.Controls[I];
    if (Sibling <> Self) and (Sibling is TCtrlSidebarButton) then
      if TCtrlSidebarButton(Sibling).GroupIndex = FGroupIndex then
        TCtrlSidebarButton(Sibling).Active := False;
  end;
end;

procedure TCtrlSidebarButton.SetActive(AValue: Boolean);
begin
  if FActive = AValue then
    Exit;
  FActive := AValue;
  if FActive then
    DeactivateGroupSiblings;
  Invalidate;
end;

procedure TCtrlSidebarButton.SetBadgeCount(AValue: Integer);
var
  Clamped: Integer;
begin
  if AValue < 0 then
    Clamped := 0
  else
    Clamped := AValue;

  if FBadgeCount = Clamped then
    Exit;
  FBadgeCount := Clamped;
  Invalidate;
end;

procedure TCtrlSidebarButton.SetIconGlyph(const AValue: string);
begin
  if FIconGlyph = AValue then
    Exit;
  FIconGlyph := AValue;
  Invalidate;
end;

procedure TCtrlSidebarButton.SetNormalColor(AValue: TColor);
begin
  if FNormalColor = AValue then
    Exit;
  FNormalColor := AValue;
  Invalidate;
end;

procedure TCtrlSidebarButton.SetHoverColor(AValue: TColor);
begin
  if FHoverColor = AValue then
    Exit;
  FHoverColor := AValue;
  if FHovered then
    Invalidate;
end;

procedure TCtrlSidebarButton.SetActiveColor(AValue: TColor);
begin
  if FActiveColor = AValue then
    Exit;
  FActiveColor := AValue;
  if FActive then
    Invalidate;
end;

procedure TCtrlSidebarButton.SetAccentColor(AValue: TColor);
begin
  if FAccentColor = AValue then
    Exit;
  FAccentColor := AValue;
  if FActive then
    Invalidate;
end;

procedure TCtrlSidebarButton.SetBadgeColor(AValue: TColor);
begin
  if FBadgeColor = AValue then
    Exit;
  FBadgeColor := AValue;
  if FBadgeCount > 0 then
    Invalidate;
end;

procedure TCtrlSidebarButton.SetCornerRadius(AValue: Byte);
begin
  if FCornerRadius = AValue then
    Exit;
  FCornerRadius := AValue;
  Invalidate;
end;

procedure TCtrlSidebarButton.SetHorizontalPadding(AValue: Byte);
begin
  if FHorizontalPadding = AValue then
    Exit;
  FHorizontalPadding := AValue;
  Invalidate;
end;

procedure TCtrlSidebarButton.SetButtonState(const ACaption: string;
  AActive: Boolean; ABadgeCount: Integer);
var
  ClampedBadge: Integer;
  AChanged: Boolean;
begin
  if ABadgeCount < 0 then
    ClampedBadge := 0
  else
    ClampedBadge := ABadgeCount;

  AChanged := (Caption <> ACaption) or (FActive <> AActive) or (FBadgeCount <> ClampedBadge);
  if not AChanged then
    Exit;

  FActive     := AActive;
  FBadgeCount := ClampedBadge;
  if FActive then
    DeactivateGroupSiblings;

  if Caption <> ACaption then
    Caption := ACaption
  else
    Invalidate;
end;

function TCtrlSidebarButton.FormatBadgeText: string;
begin
  if FBadgeCount > 99 then
    Result := '99+'
  else
    Result := IntToStr(FBadgeCount);
end;

procedure TCtrlSidebarButton.TextChanged;
begin
  inherited TextChanged;
  Invalidate;
end;

procedure TCtrlSidebarButton.MouseEnter;
begin
  inherited MouseEnter;
  if not Enabled then
    Exit;
  if not FHovered then
  begin
    FHovered := True;
    Invalidate;
  end;
end;

procedure TCtrlSidebarButton.MouseLeave;
begin
  inherited MouseLeave;
  if FHovered or FPressed then
  begin
    FHovered := False;
    FPressed := False;
    Invalidate;
  end;
end;

procedure TCtrlSidebarButton.MouseDown(Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Enabled and (Button = mbLeft) and (not FPressed) then
  begin
    FPressed := True;
    Invalidate;
  end;
end;

procedure TCtrlSidebarButton.MouseUp(Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if FPressed then
  begin
    FPressed := False;
    Invalidate;
  end;
end;

procedure TCtrlSidebarButton.Click;
begin
  if Enabled and (FGroupIndex > 0) and (not FActive) then
    SetActive(True);
  inherited Click;
end;

procedure TCtrlSidebarButton.Paint;
var
  R, InnerR, AccentR, GlyphR, TextR, BadgeR: TRect;
  BgClr, TxtClr, BadgeTxtClr: TColor;
  Rad, TextLeft, TextRight, BadgeW, BadgeY: Integer;
  BadgeTxt: string;
  TS: TTextStyle;
begin
  if (Width <= 0) or (Height <= 0) then
    Exit;

  R := ClientRect;

  // 1. Clear outer background to match sidebar surface
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := FNormalColor;
  Canvas.Pen.Style   := psClear;
  Canvas.FillRect(R);

  // 2. Resolve interactive surface fill
  if not Enabled then
    BgClr := FNormalColor
  else if FActive then
    BgClr := FActiveColor
  else if FPressed then
    BgClr := TUITheme.BlendColor(FHoverColor, CLR_BG_DARKEST, 0.25)
  else if FHovered then
    BgClr := FHoverColor
  else
    BgClr := FNormalColor;

  InnerR := Rect(R.Left + 2, R.Top + 2, R.Right - 2, R.Bottom - 2);
  if (BgClr <> FNormalColor) and (InnerR.Right > InnerR.Left) and (InnerR.Bottom > InnerR.Top) then
  begin
    Rad := Min(Integer(FCornerRadius), (InnerR.Bottom - InnerR.Top) div 2);
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := BgClr;
    Canvas.Pen.Style   := psSolid;
    Canvas.Pen.Color   := BgClr;
    if Rad > 0 then
      Canvas.RoundRect(InnerR.Left, InnerR.Top, InnerR.Right, InnerR.Bottom, Rad * 2, Rad * 2)
    else
      Canvas.FillRect(InnerR);
  end;

  // 3. Left Active Accent Indicator Bar
  if FActive and Enabled then
  begin
    AccentR := Rect(
      InnerR.Left + 1,
      InnerR.Top + 6,
      InnerR.Left + 1 + ACCENT_BAR_WIDTH,
      InnerR.Bottom - 6
    );
    if AccentR.Bottom > AccentR.Top then
    begin
      Canvas.Brush.Style := bsSolid;
      Canvas.Brush.Color := FAccentColor;
      Canvas.Pen.Style   := psClear;
      Canvas.RoundRect(AccentR.Left, AccentR.Top, AccentR.Right, AccentR.Bottom, 3, 3);
    end;
  end;

  // 4. Text Color & Font Style
  if not Enabled then
    TxtClr := CLR_TEXT_MUTED
  else if FActive then
    TxtClr := CLR_TEXT_PRIMARY
  else if FHovered then
    TxtClr := CLR_TEXT_PRIMARY
  else
    TxtClr := CLR_TEXT_SECONDARY;

  Canvas.Font.Assign(Font);
  Canvas.Font.Color := TxtClr;
  if FActive then
    Canvas.Font.Style := [fsBold]
  else
    Canvas.Font.Style := [];

  TextLeft  := InnerR.Left + Integer(FHorizontalPadding);
  TextRight := InnerR.Right - Integer(FHorizontalPadding);

  TS := Canvas.TextStyle;
  TS.Layout     := tlCenter;
  TS.SingleLine := True;
  TS.Opaque     := False;
  TS.EndEllipsis := True;

  // 5. Optional Right-Aligned Notification Badge Pill
  if FBadgeCount > 0 then
  begin
    BadgeTxt := FormatBadgeText;
    Canvas.Font.Size  := UI_FONT_XS;
    Canvas.Font.Style := [fsBold];
    BadgeW := Max(BADGE_MIN_WIDTH, Canvas.TextWidth(BadgeTxt) + 12);
    BadgeY := InnerR.Top + ((InnerR.Bottom - InnerR.Top - BADGE_HEIGHT) div 2);

    BadgeR := Rect(
      TextRight - BadgeW,
      BadgeY,
      TextRight,
      BadgeY + BADGE_HEIGHT
    );

    BadgeTxtClr := TStatusColors.GetContrastText(FBadgeColor);
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := FBadgeColor;
    Canvas.Pen.Style   := psSolid;
    Canvas.Pen.Color   := FBadgeColor;
    Canvas.RoundRect(BadgeR.Left, BadgeR.Top, BadgeR.Right, BadgeR.Bottom,
      BADGE_HEIGHT, BADGE_HEIGHT);

    Canvas.Brush.Style := bsClear;
    Canvas.Font.Color  := BadgeTxtClr;
    TS.Alignment       := taCenter;
    Canvas.TextRect(BadgeR, BadgeR.Left, BadgeR.Top, BadgeTxt, TS);

    TextRight := BadgeR.Left - UI_PAD_SM;

    // Restore main button font
    Canvas.Font.Assign(Font);
    Canvas.Font.Color := TxtClr;
    if FActive then
      Canvas.Font.Style := [fsBold]
    else
      Canvas.Font.Style := [];
  end;

  // 6. Optional Left Icon Glyph Column
  Canvas.Brush.Style := bsClear;
  if FIconGlyph <> '' then
  begin
    GlyphR := Rect(TextLeft, InnerR.Top, TextLeft + GLYPH_COL_WIDTH, InnerR.Bottom);
    if FActive and Enabled then
      Canvas.Font.Color := FAccentColor
    else
      Canvas.Font.Color := TxtClr;
    TS.Alignment := taCenter;
    Canvas.TextRect(GlyphR, GlyphR.Left, GlyphR.Top, FIconGlyph, TS);

    Canvas.Font.Color := TxtClr;
    TextLeft := GlyphR.Right + 6;
  end;

  // 7. Caption Label
  if (Caption <> '') and (TextRight > TextLeft) then
  begin
    TextR := Rect(TextLeft, InnerR.Top, TextRight, InnerR.Bottom);
    TS.Alignment := taLeftJustify;
    Canvas.TextRect(TextR, TextR.Left, TextR.Top, Caption, TS);
  end;
end;

end.

