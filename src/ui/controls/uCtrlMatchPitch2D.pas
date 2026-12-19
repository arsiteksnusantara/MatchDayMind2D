unit uCtrlMatchPitch2D;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Math,
  uAppConstants, uGameTypes,uMathRNG,
  uModelPlayer, uModelMatch,
  uUITheme, uStatusColors;

type
  { Pitch rendering orientation }
  TPitchOrientation = (
    poHorizontal, // Home attacks Left -> Right (best for widescreen desktop)
    poVertical    // Home attacks Bottom -> Top (native 18-zone coordinates)
  );

  TPitchPlayerClickEvent = procedure(Sender: TObject; ASide: TTeamSide;
    ASlotIndex: Byte; APlayer: TPlayer) of object;

  { High-efficiency, dual-buffered 2D Match Pitch control for 60 FPS LCL/Win32.
    Caches static turf, markings, and 18-zone grid in an offscreen bitmap so
    every animation frame only blits the pitch and renders 22 players + ball
    with zero per-frame heap allocations. }
  TCtrlMatchPitch2D = class(TCustomControl)
  private
    FMatch: TMatchState;
    FPitchCache: TBitmap;
    FFrameBuffer: TBitmap;
    FPitchDirty: Boolean;
    FPitchRect: TRect;

    FOrientation: TPitchOrientation;
    FShowZoneGrid: Boolean;
    FShowPlayerNames: Boolean;
    FShowStaminaBar: Boolean;
    FShowPassVector: Boolean;
    FPlayerRadius: Byte;
    FBallRadius: Byte;
    FPitchPadding: Byte;

    FHomeKitColor: TColor;
    FHomeGKColor: TColor;
    FAwayKitColor: TColor;
    FAwayGKColor: TColor;

    FOnPlayerClick: TPitchPlayerClickEvent;

    procedure SetOrientation(AValue: TPitchOrientation);
    procedure SetShowZoneGrid(AValue: Boolean);
    procedure SetShowPlayerNames(AValue: Boolean);
    procedure SetShowStaminaBar(AValue: Boolean);
    procedure SetShowPassVector(AValue: Boolean);
    procedure SetPlayerRadius(AValue: Byte);
    procedure SetBallRadius(AValue: Byte);
    procedure SetPitchPadding(AValue: Byte);
    procedure SetHomeKitColor(AValue: TColor);
    procedure SetHomeGKColor(AValue: TColor);
    procedure SetAwayKitColor(AValue: TColor);
    procedure SetAwayGKColor(AValue: TColor);

    procedure ComputePitchRect;
    procedure EnsureBuffers;
    procedure RebuildPitchCache;
    procedure DrawPitchMarkingsHorizontal(ACanvas: TCanvas; const R: TRect);
    procedure DrawPitchMarkingsVertical(ACanvas: TCanvas; const R: TRect);
    procedure DrawZoneGridOverlay(ACanvas: TCanvas; const R: TRect);

    procedure PitchToScreen(AX, AY: Single; out SX, SY: Integer); inline;
    procedure DrawTeamPlayers(ACanvas: TCanvas; ATeam: PMatchTeamState;
      AKitColor, AGKColor: TColor; ACarrierSlot: Byte; AIsPossessing: Boolean);
    procedure DrawBall(ACanvas: TCanvas);
    function HitTestPlayer(AX, AY: Integer; out ASide: TTeamSide;
      out ASlot: Byte): TPlayer;
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // Binding & Rendering
    procedure BindMatchState(AMatch: TMatchState);
    procedure SetKitColors(AHomeKit, AHomeGK, AAwayKit, AAwayGK: TColor);
    procedure RenderFrame; inline;

    property MatchState: TMatchState read FMatch write BindMatchState;
  published
    property Align;
    property Anchors;
    property Constraints;
    property Enabled;
    property Font;
    property Hint;
    property PopupMenu;
    property ShowHint;
    property Visible;
    property OnClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;

    property Orientation: TPitchOrientation read FOrientation write SetOrientation default poHorizontal;
    property ShowZoneGrid: Boolean read FShowZoneGrid write SetShowZoneGrid default False;
    property ShowPlayerNames: Boolean read FShowPlayerNames write SetShowPlayerNames default True;
    property ShowStaminaBar: Boolean read FShowStaminaBar write SetShowStaminaBar default True;
    property ShowPassVector: Boolean read FShowPassVector write SetShowPassVector default True;
    property PlayerRadius: Byte read FPlayerRadius write SetPlayerRadius default 10;
    property BallRadius: Byte read FBallRadius write SetBallRadius default 5;
    property PitchPadding: Byte read FPitchPadding write SetPitchPadding default 18;

    property HomeKitColor: TColor read FHomeKitColor write SetHomeKitColor default CLR_ACCENT_INFO;
    property HomeGKColor: TColor read FHomeGKColor write SetHomeGKColor default CLR_ACCENT_GOLD;
    property AwayKitColor: TColor read FAwayKitColor write SetAwayKitColor default CLR_STATUS_DANGER;
    property AwayGKColor: TColor read FAwayGKColor write SetAwayGKColor default CLR_CAT_ACADEMY;

    property OnPlayerClick: TPitchPlayerClickEvent read FOnPlayerClick write FOnPlayerClick;
  end;

implementation

const
  STRIPE_COUNT = 10;

{ TCtrlMatchPitch2D }

constructor TCtrlMatchPitch2D.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  DoubleBuffered := True;
  Width  := 640;
  Height := 400;
  Color  := CLR_BG_DARKEST;

  FMatch           := nil;
  FPitchCache      := TBitmap.Create;
  FFrameBuffer     := TBitmap.Create;
  FPitchCache.PixelFormat  := pf24bit;
  FFrameBuffer.PixelFormat := pf24bit;
  FPitchDirty      := True;

  FOrientation     := poHorizontal;
  FShowZoneGrid    := False;
  FShowPlayerNames := True;
  FShowStaminaBar  := True;
  FShowPassVector  := True;
  FPlayerRadius    := 10;
  FBallRadius      := 5;
  FPitchPadding    := 18;

  FHomeKitColor    := CLR_ACCENT_INFO;
  FHomeGKColor     := CLR_ACCENT_GOLD;
  FAwayKitColor    := CLR_STATUS_DANGER;
  FAwayGKColor     := CLR_CAT_ACADEMY;

  Font.Name  := UI_FONT_NAME;
  Font.Size  := UI_FONT_XS;
  Font.Color := CLR_TEXT_PRIMARY;
end;

destructor TCtrlMatchPitch2D.Destroy;
begin
  FreeAndNil(FFrameBuffer);
  FreeAndNil(FPitchCache);
  inherited Destroy;
end;

procedure TCtrlMatchPitch2D.SetOrientation(AValue: TPitchOrientation);
begin
  if FOrientation = AValue then
    Exit;
  FOrientation := AValue;
  FPitchDirty  := True;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetShowZoneGrid(AValue: Boolean);
begin
  if FShowZoneGrid = AValue then
    Exit;
  FShowZoneGrid := AValue;
  FPitchDirty   := True;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetShowPlayerNames(AValue: Boolean);
begin
  if FShowPlayerNames = AValue then
    Exit;
  FShowPlayerNames := AValue;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetShowStaminaBar(AValue: Boolean);
begin
  if FShowStaminaBar = AValue then
    Exit;
  FShowStaminaBar := AValue;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetShowPassVector(AValue: Boolean);
begin
  if FShowPassVector = AValue then
    Exit;
  FShowPassVector := AValue;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetPlayerRadius(AValue: Byte);
var
  Clamped: Byte;
begin
  Clamped := Byte(Max(6, Min(18, Integer(AValue))));
  if FPlayerRadius = Clamped then
    Exit;
  FPlayerRadius := Clamped;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetBallRadius(AValue: Byte);
var
  Clamped: Byte;
begin
  Clamped := Byte(Max(3, Min(10, Integer(AValue))));
  if FBallRadius = Clamped then
    Exit;
  FBallRadius := Clamped;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetPitchPadding(AValue: Byte);
begin
  if FPitchPadding = AValue then
    Exit;
  FPitchPadding := AValue;
  FPitchDirty   := True;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetHomeKitColor(AValue: TColor);
begin
  if FHomeKitColor = AValue then
    Exit;
  FHomeKitColor := AValue;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetHomeGKColor(AValue: TColor);
begin
  if FHomeGKColor = AValue then
    Exit;
  FHomeGKColor := AValue;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetAwayKitColor(AValue: TColor);
begin
  if FAwayKitColor = AValue then
    Exit;
  FAwayKitColor := AValue;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetAwayGKColor(AValue: TColor);
begin
  if FAwayGKColor = AValue then
    Exit;
  FAwayGKColor := AValue;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.BindMatchState(AMatch: TMatchState);
begin
  FMatch := AMatch;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.SetKitColors(AHomeKit, AHomeGK, AAwayKit,
  AAwayGK: TColor);
begin
  FHomeKitColor := AHomeKit;
  FHomeGKColor  := AHomeGK;
  FAwayKitColor := AAwayKit;
  FAwayGKColor  := AAwayGK;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.RenderFrame;
begin
  Invalidate;
end;

procedure TCtrlMatchPitch2D.ComputePitchRect;
var
  Pad, AvailW, AvailH, TargetW, TargetH, LeftX, TopY: Integer;
  TargetAspect: Double;
begin
  Pad := Integer(FPitchPadding);
  AvailW := Max(40, Width - (Pad * 2));
  AvailH := Max(40, Height - (Pad * 2));

  // Maintain realistic football pitch proportions (~105m x 68m = 1.544)
  if FOrientation = poHorizontal then
    TargetAspect := 1.54
  else
    TargetAspect := 1.0 / 1.54;

  if (AvailW / AvailH) > TargetAspect then
  begin
    TargetH := AvailH;
    TargetW := Round(TargetH * TargetAspect);
  end
  else
  begin
    TargetW := AvailW;
    TargetH := Round(TargetW / TargetAspect);
  end;

  LeftX := (Width - TargetW) div 2;
  TopY  := (Height - TargetH) div 2;
  FPitchRect := Rect(LeftX, TopY, LeftX + TargetW, TopY + TargetH);
end;

procedure TCtrlMatchPitch2D.EnsureBuffers;
begin
  if (Width <= 0) or (Height <= 0) then
    Exit;

  if (FPitchCache.Width <> Width) or (FPitchCache.Height <> Height) then
  begin
    FPitchCache.SetSize(Width, Height);
    FFrameBuffer.SetSize(Width, Height);
    FPitchDirty := True;
  end;

  if FPitchDirty then
  begin
    ComputePitchRect;
    RebuildPitchCache;
    FPitchDirty := False;
  end;
end;

procedure TCtrlMatchPitch2D.DrawPitchMarkingsHorizontal(ACanvas: TCanvas;
  const R: TRect);
var
  W, H, MidX, MidY, CircR: Integer;
  PenW, PenH, SixW, SixH, GoalW, GoalH, SpotOff: Integer;
  I, StripeX1, StripeX2: Integer;
begin
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  MidX := R.Left + (W div 2);
  MidY := R.Top + (H div 2);

  // Alternating mowed grass stripes (vertical bands)
  ACanvas.Pen.Style := psClear;
  ACanvas.Brush.Style := bsSolid;
  for I := 0 to STRIPE_COUNT - 1 do
  begin
    StripeX1 := R.Left + ((I * W) div STRIPE_COUNT);
    StripeX2 := R.Left + (((I + 1) * W) div STRIPE_COUNT);
    if (I and 1) = 0 then
      ACanvas.Brush.Color := CLR_PITCH_GRASS_A
    else
      ACanvas.Brush.Color := CLR_PITCH_GRASS_B;
    ACanvas.FillRect(Rect(StripeX1, R.Top, StripeX2, R.Bottom));
  end;

  // Pitch lines
  ACanvas.Brush.Style := bsClear;
  ACanvas.Pen.Style   := psSolid;
  ACanvas.Pen.Width   := 1;
  ACanvas.Pen.Color   := CLR_PITCH_LINE;

  // Outer touchlines & goal lines
  ACanvas.Rectangle(R);

  // Halfway line & center circle
  ACanvas.Line(MidX, R.Top, MidX, R.Bottom);
  CircR := Max(14, Round(H * 0.145));
  ACanvas.Ellipse(MidX - CircR, MidY - CircR, MidX + CircR, MidY + CircR);

  // Center spot
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := CLR_PITCH_LINE;
  ACanvas.Ellipse(MidX - 2, MidY - 2, MidX + 3, MidY + 3);
  ACanvas.Brush.Style := bsClear;

  // Penalty areas (Left = Home Goal, Right = Away Goal)
  PenW := Round(W * 0.16);
  PenH := Round(H * 0.56);
  SixW := Round(W * 0.055);
  SixH := Round(H * 0.26);
  GoalW := Max(5, Round(W * 0.018));
  GoalH := Round(H * 0.13);
  SpotOff := Round(W * 0.108);

  // Left Penalty Box & 6-Yard Box
  ACanvas.Rectangle(R.Left, MidY - (PenH div 2), R.Left + PenW, MidY + (PenH div 2));
  ACanvas.Rectangle(R.Left, MidY - (SixH div 2), R.Left + SixW, MidY + (SixH div 2));
  ACanvas.Rectangle(R.Left - GoalW, MidY - (GoalH div 2), R.Left + 1, MidY + (GoalH div 2));

  // Right Penalty Box & 6-Yard Box
  ACanvas.Rectangle(R.Right - PenW, MidY - (PenH div 2), R.Right, MidY + (PenH div 2));
  ACanvas.Rectangle(R.Right - SixW, MidY - (SixH div 2), R.Right, MidY + (SixH div 2));
  ACanvas.Rectangle(R.Right - 1, MidY - (GoalH div 2), R.Right + GoalW, MidY + (GoalH div 2));

  // Penalty Spots
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := CLR_PITCH_LINE;
  ACanvas.Ellipse(R.Left + SpotOff - 2, MidY - 2, R.Left + SpotOff + 3, MidY + 3);
  ACanvas.Ellipse(R.Right - SpotOff - 2, MidY - 2, R.Right - SpotOff + 3, MidY + 3);
end;

procedure TCtrlMatchPitch2D.DrawPitchMarkingsVertical(ACanvas: TCanvas;
  const R: TRect);
var
  W, H, MidX, MidY, CircR: Integer;
  PenW, PenH, SixW, SixH, GoalW, GoalH, SpotOff: Integer;
  I, StripeY1, StripeY2: Integer;
begin
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  MidX := R.Left + (W div 2);
  MidY := R.Top + (H div 2);

  // Alternating mowed grass stripes (horizontal bands)
  ACanvas.Pen.Style := psClear;
  ACanvas.Brush.Style := bsSolid;
  for I := 0 to STRIPE_COUNT - 1 do
  begin
    StripeY1 := R.Top + ((I * H) div STRIPE_COUNT);
    StripeY2 := R.Top + (((I + 1) * H) div STRIPE_COUNT);
    if (I and 1) = 0 then
      ACanvas.Brush.Color := CLR_PITCH_GRASS_A
    else
      ACanvas.Brush.Color := CLR_PITCH_GRASS_B;
    ACanvas.FillRect(Rect(R.Left, StripeY1, R.Right, StripeY2));
  end;

  ACanvas.Brush.Style := bsClear;
  ACanvas.Pen.Style   := psSolid;
  ACanvas.Pen.Width   := 1;
  ACanvas.Pen.Color   := CLR_PITCH_LINE;

  // Outer pitch lines
  ACanvas.Rectangle(R);

  // Halfway line & center circle
  ACanvas.Line(R.Left, MidY, R.Right, MidY);
  CircR := Max(14, Round(W * 0.145));
  ACanvas.Ellipse(MidX - CircR, MidY - CircR, MidX + CircR, MidY + CircR);

  // Center spot
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := CLR_PITCH_LINE;
  ACanvas.Ellipse(MidX - 2, MidY - 2, MidX + 3, MidY + 3);
  ACanvas.Brush.Style := bsClear;

  // Penalty areas (Top = Away Goal, Bottom = Home Goal)
  PenW := Round(W * 0.56);
  PenH := Round(H * 0.16);
  SixW := Round(W * 0.26);
  SixH := Round(H * 0.055);
  GoalW := Round(W * 0.13);
  GoalH := Max(5, Round(H * 0.018));
  SpotOff := Round(H * 0.108);

  // Top Penalty Box & 6-Yard Box
  ACanvas.Rectangle(MidX - (PenW div 2), R.Top, MidX + (PenW div 2), R.Top + PenH);
  ACanvas.Rectangle(MidX - (SixW div 2), R.Top, MidX + (SixW div 2), R.Top + SixH);
  ACanvas.Rectangle(MidX - (GoalW div 2), R.Top - GoalH, MidX + (GoalW div 2), R.Top + 1);

  // Bottom Penalty Box & 6-Yard Box
  ACanvas.Rectangle(MidX - (PenW div 2), R.Bottom - PenH, MidX + (PenW div 2), R.Bottom);
  ACanvas.Rectangle(MidX - (SixW div 2), R.Bottom - SixH, MidX + (SixW div 2), R.Bottom);
  ACanvas.Rectangle(MidX - (GoalW div 2), R.Bottom - 1, MidX + (GoalW div 2), R.Bottom + GoalH);

  // Penalty Spots
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := CLR_PITCH_LINE;
  ACanvas.Ellipse(MidX - 2, R.Top + SpotOff - 2, MidX + 3, R.Top + SpotOff + 3);
  ACanvas.Ellipse(MidX - 2, R.Bottom - SpotOff - 2, MidX + 3, R.Bottom - SpotOff + 3);
end;

procedure TCtrlMatchPitch2D.DrawZoneGridOverlay(ACanvas: TCanvas;
  const R: TRect);
var
  I, W, H, PosPx: Integer;
begin
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;

  ACanvas.Pen.Style := psDot;
  ACanvas.Pen.Width := 1;
  ACanvas.Pen.Color := TUITheme.BlendColor(CLR_PITCH_GRASS_B, CLR_PITCH_LINE, 0.35);
  ACanvas.Brush.Style := bsClear;

  if FOrientation = poHorizontal then
  begin
    // 6 columns along length (X), 3 lanes along width (Y)
    for I := 1 to 5 do
    begin
      PosPx := R.Left + ((I * W) div 6);
      ACanvas.Line(PosPx, R.Top, PosPx, R.Bottom);
    end;
    for I := 1 to 2 do
    begin
      PosPx := R.Top + ((I * H) div 3);
      ACanvas.Line(R.Left, PosPx, R.Right, PosPx);
    end;
  end
  else
  begin
    // 3 columns along width (X), 6 rows along length (Y)
    for I := 1 to 2 do
    begin
      PosPx := R.Left + ((I * W) div 3);
      ACanvas.Line(PosPx, R.Top, PosPx, R.Bottom);
    end;
    for I := 1 to 5 do
    begin
      PosPx := R.Top + ((I * H) div 6);
      ACanvas.Line(R.Left, PosPx, R.Right, PosPx);
    end;
  end;
end;

procedure TCtrlMatchPitch2D.RebuildPitchCache;
var
  C: TCanvas;
  ApronR: TRect;
begin
  C := FPitchCache.Canvas;

  // Outer stadium surround
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_DARKEST;
  C.Pen.Style   := psClear;
  C.FillRect(Rect(0, 0, FPitchCache.Width, FPitchCache.Height));

  // Subtle dark turf apron around touchlines
  ApronR := Rect(
    Max(2, FPitchRect.Left - 8),
    Max(2, FPitchRect.Top - 8),
    Min(FPitchCache.Width - 2, FPitchRect.Right + 8),
    Min(FPitchCache.Height - 2, FPitchRect.Bottom + 8)
  );
  C.Brush.Color := CLR_PITCH_OUTLINE;
  C.RoundRect(ApronR.Left, ApronR.Top, ApronR.Right, ApronR.Bottom, 8, 8);

  if FOrientation = poHorizontal then
    DrawPitchMarkingsHorizontal(C, FPitchRect)
  else
    DrawPitchMarkingsVertical(C, FPitchRect);

  if FShowZoneGrid then
    DrawZoneGridOverlay(C, FPitchRect);
end;

procedure TCtrlMatchPitch2D.PitchToScreen(AX, AY: Single; out SX, SY: Integer);
var
  CX, CY: Single;
  W, H: Integer;
begin
  if AX < 0.0 then CX := 0.0 else if AX > 1.0 then CX := 1.0 else CX := AX;
  if AY < 0.0 then CY := 0.0 else if AY > 1.0 then CY := 1.0 else CY := AY;

  W := FPitchRect.Right - FPitchRect.Left;
  H := FPitchRect.Bottom - FPitchRect.Top;

  if FOrientation = poHorizontal then
  begin
    // Native Y=1.0 (Home Goal) -> Left; Y=0.0 (Away Goal) -> Right
    SX := FPitchRect.Left + Round((1.0 - CY) * W);
    SY := FPitchRect.Top  + Round(CX * H);
  end
  else
  begin
    SX := FPitchRect.Left + Round(CX * W);
    SY := FPitchRect.Top  + Round(CY * H);
  end;
end;

procedure TCtrlMatchPitch2D.DrawTeamPlayers(ACanvas: TCanvas;
  ATeam: PMatchTeamState; AKitColor, AGKColor: TColor; ACarrierSlot: Byte;
  AIsPossessing: Boolean);
var
  I, SX, SY, Rad, BarW, FillW: Integer;
  PS: TMatchPlayerState;
  FillClr, TxtClr, StamClr: TColor;
  DotR, LabelR: TRect;
  NumStr, ShortName: string;
  TS: TTextStyle;
begin
  if ATeam = nil then
    Exit;

  Rad := Integer(FPlayerRadius);
  TS := ACanvas.TextStyle;
  TS.Alignment   := taCenter;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    PS := ATeam^.Players[I];
    if (not PS.CanPlay) or (PS.Player = nil) then
      Continue;

    PitchToScreen(PS.Pos.X, PS.Pos.Y, SX, SY);

    if PS.AssignedPos = posGK then
      FillClr := AGKColor
    else
      FillClr := AKitColor;

    // 1. Highlight Halo for Active Ball Carrier
    if AIsPossessing and (I = ACarrierSlot) then
    begin
      ACanvas.Brush.Style := bsClear;
      ACanvas.Pen.Style   := psSolid;
      ACanvas.Pen.Width   := 2;
      ACanvas.Pen.Color   := CLR_ACCENT_GOLD;
      ACanvas.Ellipse(SX - Rad - 3, SY - Rad - 3, SX + Rad + 4, SY + Rad + 4);
      ACanvas.Pen.Width   := 1;
    end;

    // 2. Subtle Drop Shadow
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := CLR_PITCH_OUTLINE;
    ACanvas.Pen.Style   := psClear;
    ACanvas.Ellipse(SX - Rad + 1, SY - Rad + 2, SX + Rad + 2, SY + Rad + 3);

    // 3. Player Token Circle
    ACanvas.Brush.Color := FillClr;
    ACanvas.Pen.Style   := psSolid;
    if PS.YellowCards > 0 then
      ACanvas.Pen.Color := CLR_CARD_YELLOW
    else
      ACanvas.Pen.Color := CLR_TEXT_PRIMARY;
    ACanvas.Ellipse(SX - Rad, SY - Rad, SX + Rad + 1, SY + Rad + 1);

    // 4. Shirt Number inside Token
    TxtClr := TStatusColors.GetContrastText(FillClr);
    ACanvas.Brush.Style := bsClear;
    ACanvas.Font.Name   := UI_FONT_NAME;
    ACanvas.Font.Size   := Max(7, Rad - 3);
    ACanvas.Font.Style  := [fsBold];
    ACanvas.Font.Color  := TxtClr;
    NumStr := IntToStr(PS.Player.ShirtNumber);
    DotR := Rect(SX - Rad, SY - Rad, SX + Rad + 1, SY + Rad + 1);
    ACanvas.TextRect(DotR, DotR.Left, DotR.Top, NumStr, TS);

    // 5. Compact Stamina Micro-Bar below Token
    if FShowStaminaBar then
    begin
      BarW := Rad * 2;
      FillW := Round(BarW * (ClampFloat(PS.Stamina, 0.0, 100.0) * 0.01));
      StamClr := TStatusColors.ForCondition(PS.Stamina);

      ACanvas.Brush.Style := bsSolid;
      ACanvas.Pen.Style   := psClear;
      ACanvas.Brush.Color := CLR_BG_DARKEST;
      ACanvas.FillRect(Rect(SX - Rad, SY + Rad + 2, SX - Rad + BarW, SY + Rad + 5));
      if FillW > 0 then
      begin
        ACanvas.Brush.Color := StamClr;
        ACanvas.FillRect(Rect(SX - Rad, SY + Rad + 2, SX - Rad + FillW, SY + Rad + 5));
      end;
    end;

    // 6. Player Surname Tag
    if FShowPlayerNames then
    begin
      ShortName := PS.Player.LastName;
      if ShortName <> '' then
      begin
        ACanvas.Brush.Style := bsClear;
        ACanvas.Font.Name   := UI_FONT_NAME;
        ACanvas.Font.Size   := 7;
        ACanvas.Font.Style  := [];
        LabelR := Rect(SX - 34, SY + Rad + 5, SX + 34, SY + Rad + 17);

        // Dark shadow pass for contrast over turf
        ACanvas.Font.Color := CLR_BG_DARKEST;
        ACanvas.TextRect(
          Rect(LabelR.Left + 1, LabelR.Top + 1, LabelR.Right + 1, LabelR.Bottom + 1),
          LabelR.Left + 1, LabelR.Top + 1, ShortName, TS
        );
        ACanvas.Font.Color := CLR_TEXT_PRIMARY;
        ACanvas.TextRect(LabelR, LabelR.Left, LabelR.Top, ShortName, TS);
      end;
    end;
  end;
end;

procedure TCtrlMatchPitch2D.DrawBall(ACanvas: TCanvas);
var
  BX, BY, TX, TY, Rad: Integer;
begin
  if FMatch = nil then
    Exit;

  PitchToScreen(FMatch.Ball.Pos.X, FMatch.Ball.Pos.Y, BX, BY);
  Rad := Integer(FBallRadius);

  // Optional flight / pass trajectory line
  if FShowPassVector and FMatch.Ball.InFlight then
  begin
    PitchToScreen(FMatch.Ball.TargetPos.X, FMatch.Ball.TargetPos.Y, TX, TY);
    if (Abs(TX - BX) > 6) or (Abs(TY - BY) > 6) then
    begin
      ACanvas.Pen.Style := psDot;
      ACanvas.Pen.Width := 1;
      ACanvas.Pen.Color := CLR_ACCENT_GOLD;
      ACanvas.Line(BX, BY, TX, TY);
    end;
  end;

  // Ball shadow
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := CLR_PITCH_OUTLINE;
  ACanvas.Pen.Style   := psClear;
  ACanvas.Ellipse(BX - Rad + 1, BY - Rad + 2, BX + Rad + 2, BY + Rad + 3);

  // Ball body
  ACanvas.Brush.Color := CLR_BALL_FILL;
  ACanvas.Pen.Style   := psSolid;
  ACanvas.Pen.Width   := 1;
  ACanvas.Pen.Color   := CLR_BALL_STROKE;
  ACanvas.Ellipse(BX - Rad, BY - Rad, BX + Rad + 1, BY + Rad + 1);
end;

function TCtrlMatchPitch2D.HitTestPlayer(AX, AY: Integer;
  out ASide: TTeamSide; out ASlot: Byte): TPlayer;
  function ScanTeam(ATeam: PMatchTeamState; Side: TTeamSide;
    var BestDistSq: Integer; var OutSide: TTeamSide; var OutSlot: Byte): TPlayer;
  var
    I, SX, SY, DX, DY, DistSq: Integer;
    PS: TMatchPlayerState;
  begin
    Result := nil;
    for I := 1 to TOTAL_MATCHDAY_SLOTS do
    begin
      PS := ATeam^.Players[I];
      if (not PS.CanPlay) or (PS.Player = nil) then
        Continue;
      PitchToScreen(PS.Pos.X, PS.Pos.Y, SX, SY);
      DX := AX - SX;
      DY := AY - SY;
      DistSq := (DX * DX) + (DY * DY);
      if DistSq <= BestDistSq then
      begin
        BestDistSq := DistSq;
        OutSide := Side;
        OutSlot := Byte(I);
        Result := PS.Player;
      end;
    end;
  end;
var
  BestDistSq: Integer;
  P1, P2: TPlayer;
begin
  Result := nil;
  ASide  := tsHome;
  ASlot  := 0;
  if FMatch = nil then
    Exit;

  BestDistSq := Sqr(Integer(FPlayerRadius) + 5);
  P1 := ScanTeam(@FMatch.Home, tsHome, BestDistSq, ASide, ASlot);
  P2 := ScanTeam(@FMatch.Away, tsAway, BestDistSq, ASide, ASlot);

  if P2 <> nil then
    Result := P2
  else
    Result := P1;
end;

procedure TCtrlMatchPitch2D.Paint;
var
  BufCanvas: TCanvas;
begin
  if (Width <= 0) or (Height <= 0) then
    Exit;

  EnsureBuffers;
  BufCanvas := FFrameBuffer.Canvas;

  // 1. Blit pre-rendered static pitch surface in O(1)
  BufCanvas.Draw(0, 0, FPitchCache);

  // 2. Render live players and ball directly onto offscreen frame buffer
  if FMatch <> nil then
  begin
    DrawTeamPlayers(
      BufCanvas, @FMatch.Home, FHomeKitColor, FHomeGKColor,
      FMatch.Ball.CarrierSlot, FMatch.Ball.PossessionSide = tsHome
    );
    DrawTeamPlayers(
      BufCanvas, @FMatch.Away, FAwayKitColor, FAwayGKColor,
      FMatch.Ball.CarrierSlot, FMatch.Ball.PossessionSide = tsAway
    );
    DrawBall(BufCanvas);
  end;

  // 3. Single flicker-free blit to screen canvas
  Canvas.Draw(0, 0, FFrameBuffer);
end;

procedure TCtrlMatchPitch2D.Resize;
begin
  inherited Resize;
  FPitchDirty := True;
  Invalidate;
end;

procedure TCtrlMatchPitch2D.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  Side: TTeamSide;
  Slot: Byte;
  P: TPlayer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button = mbLeft) and Assigned(FOnPlayerClick) and (FMatch <> nil) then
  begin
    P := HitTestPlayer(X, Y, Side, Slot);
    if P <> nil then
      FOnPlayerClick(Self, Side, Slot, P);
  end;
end;

end.

