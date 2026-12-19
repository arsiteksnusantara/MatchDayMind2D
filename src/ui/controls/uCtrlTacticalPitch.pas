unit uCtrlTacticalPitch;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Math,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelClub, uModelTactics,
  uUITheme, uStatusColors;

type
  { Stack-allocated tactical formation slot descriptor }
  TTacticalSlotDef = record
    LabelCode: string[4];
    PosGroup: Byte; // 0=GK, 1=DEF, 2=MID, 3=FWD
    X: Single;      // 0.0 (Left) .. 1.0 (Right)
    Y: Single;      // 0.0 (Attack/Top) .. 1.0 (GK/Bottom)
  end;

  TTacticalPreset = record
    Name: string[10];
    Slots: array[1..11] of TTacticalSlotDef;
  end;

  TTacticalSlotEvent = procedure(Sender: TObject; ASlotIndex: Byte;
    APlayer: TPlayer) of object;
  TTacticalSwapEvent = procedure(Sender: TObject; AFromSlot, AToSlot: Byte) of object;

  { High-efficiency, dual-buffered 2D Tactical Formation Pitch for LCL/Win32.
    Caches static turf and pitch markings in an offscreen bitmap and supports
    click-select, drag-and-drop slot swapping, and zero-allocation repaints. }
  TCtrlTacticalPitch = class(TCustomControl)
  private
    FClub: TClub;
    FPresetIndex: Integer;
    FSelectedSlot: Byte;
    FHoverSlot: Byte;
    FDragSlot: Byte;
    FDragging: Boolean;
    FDragStartPt: TPoint;
    FDragCurPt: TPoint;

    FPitchCache: TBitmap;
    FFrameBuffer: TBitmap;
    FPitchDirty: Boolean;
    FPitchRect: TRect;

    FNodeRadius: Byte;
    FPitchPadding: Byte;
    FShowStamina: Boolean;
    FShowRatings: Boolean;
    FAllowDragSwap: Boolean;
    FKitColor: TColor;
    FGKColor: TColor;

    FOnSlotClick: TTacticalSlotEvent;
    FOnSlotDoubleClick: TTacticalSlotEvent;
    FOnSlotRightClick: TTacticalSlotEvent;
    FOnSlotSwap: TTacticalSwapEvent;

    procedure SetSelectedSlot(AValue: Byte);
    procedure SetNodeRadius(AValue: Byte);
    procedure SetPitchPadding(AValue: Byte);
    procedure SetShowStamina(AValue: Boolean);
    procedure SetShowRatings(AValue: Boolean);
    procedure SetKitColor(AValue: TColor);
    procedure SetGKColor(AValue: TColor);

    function FindFormationIndex(const AName: string): Integer;
    function GetPlayerPosGroup(APos: TPlayerPosition): Byte; inline;
    function ResolveSlotPlayer(ASlot: Byte): TPlayer; inline;

    procedure EnsureBuffers;
    procedure ComputePitchRect;
    procedure RebuildPitchCache;
    procedure NodeToScreen(AX, AY: Single; out SX, SY: Integer); inline;
    function HitTestSlot(AX, AY: Integer): Byte;
    procedure DrawSlotNode(ACanvas: TCanvas; ASlot: Byte; SX, SY: Integer;
      AIsSelected, AIsHovered, AIsGhost: Boolean);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure DblClick; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    procedure BindClub(AClub: TClub);
    procedure SetFormationByName(const AFormationName: string);
    function GetSlotDef(ASlot: Byte): TTacticalSlotDef; inline;
    function GetFormationName: string; inline;
    procedure ClearSelection; inline;

    property Club: TClub read FClub write BindClub;
    property SelectedSlot: Byte read FSelectedSlot write SetSelectedSlot;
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

    property NodeRadius: Byte read FNodeRadius write SetNodeRadius default 18;
    property PitchPadding: Byte read FPitchPadding write SetPitchPadding default 14;
    property ShowStamina: Boolean read FShowStamina write SetShowStamina default True;
    property ShowRatings: Boolean read FShowRatings write SetShowRatings default True;
    property AllowDragSwap: Boolean read FAllowDragSwap write FAllowDragSwap default True;
    property KitColor: TColor read FKitColor write SetKitColor default CLR_ACCENT_INFO;
    property GKColor: TColor read FGKColor write SetGKColor default CLR_ACCENT_GOLD;

    property OnSlotClick: TTacticalSlotEvent read FOnSlotClick write FOnSlotClick;
    property OnSlotDoubleClick: TTacticalSlotEvent read FOnSlotDoubleClick write FOnSlotDoubleClick;
    property OnSlotRightClick: TTacticalSlotEvent read FOnSlotRightClick write FOnSlotRightClick;
    property OnSlotSwap: TTacticalSwapEvent read FOnSlotSwap write FOnSlotSwap;
  end;

implementation

const
  DRAG_THRESHOLD_SQ = 36; // 6px movement before drag starts
  STRIPE_COUNT      = 10;
  PRESET_COUNT      = 6;

  PRESETS: array[0..PRESET_COUNT - 1] of TTacticalPreset = (
    (
      Name: '4-4-2';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.16; Y: 0.72),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.38; Y: 0.74),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.62; Y: 0.74),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.84; Y: 0.72),
        (LabelCode: 'LM'; PosGroup: 2; X: 0.16; Y: 0.46),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.39; Y: 0.49),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.61; Y: 0.49),
        (LabelCode: 'RM'; PosGroup: 2; X: 0.84; Y: 0.46),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.38; Y: 0.18),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.62; Y: 0.18)
      )
    ),
    (
      Name: '4-3-3';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.16; Y: 0.72),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.38; Y: 0.74),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.62; Y: 0.74),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.84; Y: 0.72),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.28; Y: 0.48),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.50; Y: 0.55),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.72; Y: 0.48),
        (LabelCode: 'LW'; PosGroup: 3; X: 0.18; Y: 0.22),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.50; Y: 0.16),
        (LabelCode: 'RW'; PosGroup: 3; X: 0.82; Y: 0.22)
      )
    ),
    (
      Name: '4-2-3-1';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.16; Y: 0.73),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.38; Y: 0.75),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.62; Y: 0.75),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.84; Y: 0.73),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.37; Y: 0.56),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.63; Y: 0.56),
        (LabelCode: 'LW'; PosGroup: 2; X: 0.18; Y: 0.34),
        (LabelCode: 'AM'; PosGroup: 2; X: 0.50; Y: 0.35),
        (LabelCode: 'RW'; PosGroup: 2; X: 0.82; Y: 0.34),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.50; Y: 0.15)
      )
    ),
    (
      Name: '3-5-2';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.26; Y: 0.73),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.50; Y: 0.75),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.74; Y: 0.73),
        (LabelCode: 'LM'; PosGroup: 2; X: 0.14; Y: 0.48),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.34; Y: 0.52),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.50; Y: 0.58),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.66; Y: 0.52),
        (LabelCode: 'RM'; PosGroup: 2; X: 0.86; Y: 0.48),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.38; Y: 0.18),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.62; Y: 0.18)
      )
    ),
    (
      Name: '5-3-2';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.14; Y: 0.66),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.32; Y: 0.74),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.50; Y: 0.76),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.68; Y: 0.74),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.86; Y: 0.66),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.28; Y: 0.47),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.50; Y: 0.50),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.72; Y: 0.47),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.38; Y: 0.19),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.62; Y: 0.19)
      )
    ),
    (
      Name: '4-1-4-1';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.16; Y: 0.73),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.38; Y: 0.75),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.62; Y: 0.75),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.84; Y: 0.73),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.50; Y: 0.58),
        (LabelCode: 'LM'; PosGroup: 2; X: 0.16; Y: 0.40),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.39; Y: 0.42),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.61; Y: 0.42),
        (LabelCode: 'RM'; PosGroup: 2; X: 0.84; Y: 0.40),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.50; Y: 0.16)
      )
    )
  );

{ TCtrlTacticalPitch }

constructor TCtrlTacticalPitch.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle   := ControlStyle + [csOpaque];
  DoubleBuffered := True;
  Width          := 420;
  Height         := 480;
  Color          := CLR_BG_DARKEST;

  FClub          := nil;
  FPresetIndex   := 0;
  FSelectedSlot  := 0;
  FHoverSlot     := 0;
  FDragSlot      := 0;
  FDragging      := False;

  FPitchCache              := TBitmap.Create;
  FFrameBuffer             := TBitmap.Create;
  FPitchCache.PixelFormat  := pf24bit;
  FFrameBuffer.PixelFormat := pf24bit;
  FPitchDirty              := True;

  FNodeRadius    := 18;
  FPitchPadding  := 14;
  FShowStamina   := True;
  FShowRatings   := True;
  FAllowDragSwap := True;
  FKitColor      := CLR_ACCENT_INFO;
  FGKColor       := CLR_ACCENT_GOLD;

  Font.Name  := UI_FONT_NAME;
  Font.Size  := UI_FONT_SM;
  Font.Color := CLR_TEXT_PRIMARY;
end;

destructor TCtrlTacticalPitch.Destroy;
begin
  FreeAndNil(FFrameBuffer);
  FreeAndNil(FPitchCache);
  inherited Destroy;
end;

procedure TCtrlTacticalPitch.SetSelectedSlot(AValue: Byte);
begin
  if AValue > 11 then
    AValue := 0;
  if FSelectedSlot = AValue then
    Exit;
  FSelectedSlot := AValue;
  Invalidate;
end;

procedure TCtrlTacticalPitch.SetNodeRadius(AValue: Byte);
var
  Clamped: Byte;
begin
  Clamped := Byte(Max(12, Min(26, Integer(AValue))));
  if FNodeRadius = Clamped then
    Exit;
  FNodeRadius := Clamped;
  Invalidate;
end;

procedure TCtrlTacticalPitch.SetPitchPadding(AValue: Byte);
begin
  if FPitchPadding = AValue then
    Exit;
  FPitchPadding := AValue;
  FPitchDirty   := True;
  Invalidate;
end;

procedure TCtrlTacticalPitch.SetShowStamina(AValue: Boolean);
begin
  if FShowStamina = AValue then
    Exit;
  FShowStamina := AValue;
  Invalidate;
end;

procedure TCtrlTacticalPitch.SetShowRatings(AValue: Boolean);
begin
  if FShowRatings = AValue then
    Exit;
  FShowRatings := AValue;
  Invalidate;
end;

procedure TCtrlTacticalPitch.SetKitColor(AValue: TColor);
begin
  if FKitColor = AValue then
    Exit;
  FKitColor := AValue;
  Invalidate;
end;

procedure TCtrlTacticalPitch.SetGKColor(AValue: TColor);
begin
  if FGKColor = AValue then
    Exit;
  FGKColor := AValue;
  Invalidate;
end;

function TCtrlTacticalPitch.FindFormationIndex(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to PRESET_COUNT - 1 do
    if SameText(PRESETS[I].Name, Trim(AName)) then
      Exit(I);
  Result := 0;
end;

function TCtrlTacticalPitch.GetPlayerPosGroup(APos: TPlayerPosition): Byte;
var
  OrdPos: Integer;
begin
  if APos = posGK then
    Exit(0);
  OrdPos := Ord(APos);
  if OrdPos <= 4 then
    Result := 1
  else if OrdPos >= 10 then
    Result := 3
  else
    Result := 2;
end;

function TCtrlTacticalPitch.ResolveSlotPlayer(ASlot: Byte): TPlayer;
var
  PID, I: Integer;
begin
  Result := nil;
  if (FClub = nil) or (FClub.Tactics = nil) or (ASlot < 1) or (ASlot > 11) then
    Exit;

  PID := FClub.Tactics.Slots[ASlot].PlayerId;
  if PID <= 0 then
    Exit;

  for I := 0 to FClub.Squad.Count - 1 do
    if FClub.Squad[I].Id = PID then
      Exit(FClub.Squad[I]);
end;

procedure TCtrlTacticalPitch.BindClub(AClub: TClub);
begin
  FClub         := AClub;
  FSelectedSlot := 0;
  FHoverSlot    := 0;
  FDragging     := False;
  FDragSlot     := 0;

  if (FClub <> nil) and (FClub.Tactics <> nil) then
    FPresetIndex := FindFormationIndex(FClub.Tactics.FormationId)
  else
    FPresetIndex := 0;

  Invalidate;
end;

procedure TCtrlTacticalPitch.SetFormationByName(const AFormationName: string);
var
  Idx: Integer;
begin
  Idx := FindFormationIndex(AFormationName);
  if FPresetIndex = Idx then
    Exit;
  FPresetIndex := Idx;
  Invalidate;
end;

function TCtrlTacticalPitch.GetSlotDef(ASlot: Byte): TTacticalSlotDef;
begin
  if (ASlot >= 1) and (ASlot <= 11) then
    Result := PRESETS[FPresetIndex].Slots[ASlot]
  else
    Result := PRESETS[FPresetIndex].Slots[1];
end;

function TCtrlTacticalPitch.GetFormationName: string;
begin
  Result := PRESETS[FPresetIndex].Name;
end;

procedure TCtrlTacticalPitch.ClearSelection;
begin
  SetSelectedSlot(0);
end;

procedure TCtrlTacticalPitch.ComputePitchRect;
var
  Pad, AvailW, AvailH, TargetW, TargetH, LX, TY: Integer;
begin
  Pad    := Integer(FPitchPadding);
  AvailW := Max(60, Width - (Pad * 2));
  AvailH := Max(80, Height - (Pad * 2));

  TargetH := AvailH;
  TargetW := Min(AvailW, Round(TargetH * 0.72));
  if TargetW < 140 then
    TargetW := AvailW;

  LX := (Width - TargetW) div 2;
  TY := (Height - TargetH) div 2;
  FPitchRect := Rect(LX, TY, LX + TargetW, TY + TargetH);
end;

procedure TCtrlTacticalPitch.EnsureBuffers;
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

procedure TCtrlTacticalPitch.RebuildPitchCache;
var
  C: TCanvas;
  R, ApronR: TRect;
  I, W, H, MidX, MidY, CircR, PenW, PenH, SixW, SixH, Y1, Y2: Integer;
begin
  C := FPitchCache.Canvas;
  R := FPitchRect;
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  MidX := R.Left + (W div 2);
  MidY := R.Top + (H div 2);

  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_DARKEST;
  C.Pen.Style   := psClear;
  C.FillRect(Rect(0, 0, FPitchCache.Width, FPitchCache.Height));

  ApronR := Rect(
    Max(2, R.Left - 6),
    Max(2, R.Top - 6),
    Min(FPitchCache.Width - 2, R.Right + 6),
    Min(FPitchCache.Height - 2, R.Bottom + 6)
  );
  C.Brush.Color := CLR_PITCH_OUTLINE;
  C.RoundRect(ApronR.Left, ApronR.Top, ApronR.Right, ApronR.Bottom, 8, 8);

  // Horizontal mowed turf bands
  for I := 0 to STRIPE_COUNT - 1 do
  begin
    Y1 := R.Top + ((I * H) div STRIPE_COUNT);
    Y2 := R.Top + (((I + 1) * H) div STRIPE_COUNT);
    if (I and 1) = 0 then
      C.Brush.Color := CLR_PITCH_GRASS_A
    else
      C.Brush.Color := CLR_PITCH_GRASS_B;
    C.FillRect(Rect(R.Left, Y1, R.Right, Y2));
  end;

  // Pitch markings
  C.Brush.Style := bsClear;
  C.Pen.Style   := psSolid;
  C.Pen.Width   := 1;
  C.Pen.Color   := CLR_PITCH_LINE;
  C.Rectangle(R);
  C.Line(R.Left, MidY, R.Right, MidY);

  CircR := Max(16, Round(W * 0.16));
  C.Ellipse(MidX - CircR, MidY - CircR, MidX + CircR, MidY + CircR);

  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_PITCH_LINE;
  C.Ellipse(MidX - 2, MidY - 2, MidX + 3, MidY + 3);
  C.Brush.Style := bsClear;

  PenW := Round(W * 0.56);
  PenH := Round(H * 0.15);
  SixW := Round(W * 0.26);
  SixH := Round(H * 0.055);

  C.Rectangle(MidX - (PenW div 2), R.Top, MidX + (PenW div 2), R.Top + PenH);
  C.Rectangle(MidX - (SixW div 2), R.Top, MidX + (SixW div 2), R.Top + SixH);
  C.Rectangle(MidX - (PenW div 2), R.Bottom - PenH, MidX + (PenW div 2), R.Bottom);
  C.Rectangle(MidX - (SixW div 2), R.Bottom - SixH, MidX + (SixW div 2), R.Bottom);
end;

procedure TCtrlTacticalPitch.NodeToScreen(AX, AY: Single; out SX, SY: Integer);
begin
  SX := FPitchRect.Left + Round(AX * (FPitchRect.Right - FPitchRect.Left));
  SY := FPitchRect.Top  + Round(AY * (FPitchRect.Bottom - FPitchRect.Top));
end;

function TCtrlTacticalPitch.HitTestSlot(AX, AY: Integer): Byte;
var
  I: Byte;
  SX, SY, DX, DY, RadSq: Integer;
begin
  Result := 0;
  RadSq  := Sqr(Integer(FNodeRadius) + 8);
  for I := 1 to 11 do
  begin
    NodeToScreen(PRESETS[FPresetIndex].Slots[I].X,
                 PRESETS[FPresetIndex].Slots[I].Y, SX, SY);
    DX := AX - SX;
    DY := AY - SY;
    if ((DX * DX) + (DY * DY)) <= RadSq then
      Exit(I);
  end;
end;

procedure TCtrlTacticalPitch.DrawSlotNode(ACanvas: TCanvas; ASlot: Byte;
  SX, SY: Integer; AIsSelected, AIsHovered, AIsGhost: Boolean);
var
  Def: TTacticalSlotDef;
  P: TPlayer;
  Rad, BarW, FillW: Integer;
  OutOfPos: Boolean;
  FillClr, BorderClr, TxtClr: TColor;
  NodeR, NameR: TRect;
  MainTxt, SubTxt: string;
  TS: TTextStyle;
begin
  Def := PRESETS[FPresetIndex].Slots[ASlot];
  P   := ResolveSlotPlayer(ASlot);
  Rad := Integer(FNodeRadius);

  TS := ACanvas.TextStyle;
  TS.Alignment   := taCenter;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  if P <> nil then
  begin
    OutOfPos := GetPlayerPosGroup(P.Position) <> Def.PosGroup;
    if Def.PosGroup = 0 then
      FillClr := FGKColor
    else
      FillClr := FKitColor;

    MainTxt := IntToStr(P.ShirtNumber);
    if FShowRatings then
      SubTxt := P.LastName + ' (' + IntToStr(P.GetOverallRating) + ')'
    else
      SubTxt := P.LastName;
  end
  else
  begin
    OutOfPos := False;
    FillClr  := CLR_BG_DARKEST;
    MainTxt  := '+';
    SubTxt   := Def.LabelCode;
  end;

  if AIsGhost then
    FillClr := TUITheme.BlendColor(FillClr, CLR_ACCENT_PRIMARY, 0.35);

  // Selection or Hover Halo
  if AIsSelected or AIsHovered then
  begin
    ACanvas.Brush.Style := bsClear;
    ACanvas.Pen.Style   := psSolid;
    ACanvas.Pen.Width   := 2;
    if AIsSelected then
      ACanvas.Pen.Color := CLR_ACCENT_PRIMARY
    else
      ACanvas.Pen.Color := CLR_ACCENT_GOLD;
    ACanvas.Ellipse(SX - Rad - 4, SY - Rad - 4, SX + Rad + 5, SY + Rad + 5);
    ACanvas.Pen.Width   := 1;
  end;

  // Drop Shadow
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := CLR_PITCH_OUTLINE;
  ACanvas.Pen.Style   := psClear;
  ACanvas.Ellipse(SX - Rad + 1, SY - Rad + 2, SX + Rad + 2, SY + Rad + 3);

  // Node Circle
  if OutOfPos then
    BorderClr := CLR_STATUS_WARNING
  else if P <> nil then
    BorderClr := CLR_TEXT_PRIMARY
  else
    BorderClr := CLR_BORDER_DEFAULT;

  ACanvas.Brush.Color := FillClr;
  ACanvas.Pen.Style   := psSolid;
  ACanvas.Pen.Color   := BorderClr;
  ACanvas.Ellipse(SX - Rad, SY - Rad, SX + Rad + 1, SY + Rad + 1);

  // Shirt Number or '+'
  TxtClr := TStatusColors.GetContrastText(FillClr);
  ACanvas.Brush.Style := bsClear;
  ACanvas.Font.Name   := UI_FONT_NAME;
  ACanvas.Font.Size   := UI_FONT_SM;
  ACanvas.Font.Style  := [fsBold];
  ACanvas.Font.Color  := TxtClr;
  NodeR := Rect(SX - Rad, SY - Rad, SX + Rad + 1, SY + Rad + 1);
  ACanvas.TextRect(NodeR, NodeR.Left, NodeR.Top, MainTxt, TS);

  if AIsGhost then
    Exit;

  // Position Code Above Node
  ACanvas.Font.Size  := 7;
  ACanvas.Font.Style := [fsBold];
  ACanvas.Font.Color := CLR_TEXT_PRIMARY;
  ACanvas.TextRect(
    Rect(SX - 24, SY - Rad - 14, SX + 24, SY - Rad - 1),
    SX - 24, SY - Rad - 14, Def.LabelCode, TS
  );

  // Stamina Micro-Bar
  if FShowStamina and (P <> nil) then
  begin
    BarW  := Rad * 2;
    FillW := Round(BarW * (ClampFloat(P.Condition, 0.0, 100.0) * 0.01));
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Pen.Style   := psClear;
    ACanvas.Brush.Color := CLR_BG_DARKEST;
    ACanvas.FillRect(Rect(SX - Rad, SY + Rad + 3, SX - Rad + BarW, SY + Rad + 7));
    if FillW > 0 then
    begin
      ACanvas.Brush.Color := TStatusColors.ForCondition(P.Condition);
      ACanvas.FillRect(Rect(SX - Rad, SY + Rad + 3, SX - Rad + FillW, SY + Rad + 7));
    end;
  end;

  // Name Pill Below Node
  NameR := Rect(SX - 50, SY + Rad + 9, SX + 50, SY + Rad + 25);
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := CLR_BG_DARKEST;
  ACanvas.Pen.Style   := psClear;
  ACanvas.RoundRect(NameR.Left, NameR.Top, NameR.Right, NameR.Bottom, 4, 4);

  ACanvas.Brush.Style := bsClear;
  ACanvas.Font.Size   := 7;
  ACanvas.Font.Style  := [fsBold];
  if P <> nil then
    ACanvas.Font.Color := CLR_TEXT_PRIMARY
  else
    ACanvas.Font.Color := CLR_TEXT_MUTED;
  ACanvas.TextRect(NameR, NameR.Left, NameR.Top, SubTxt, TS);
end;

procedure TCtrlTacticalPitch.Paint;
var
  C: TCanvas;
  I: Byte;
  SX, SY: Integer;
begin
  if (Width <= 0) or (Height <= 0) then
    Exit;

  EnsureBuffers;
  C := FFrameBuffer.Canvas;
  C.Draw(0, 0, FPitchCache);

  for I := 1 to 11 do
  begin
    NodeToScreen(PRESETS[FPresetIndex].Slots[I].X,
                 PRESETS[FPresetIndex].Slots[I].Y, SX, SY);
    DrawSlotNode(C, I, SX, SY, I = FSelectedSlot, I = FHoverSlot, False);
  end;

  // Render drag ghost node on top when dragging
  if FDragging and (FDragSlot > 0) then
    DrawSlotNode(C, FDragSlot, FDragCurPt.X, FDragCurPt.Y, True, False, True);

  Canvas.Draw(0, 0, FFrameBuffer);
end;

procedure TCtrlTacticalPitch.Resize;
begin
  inherited Resize;
  FPitchDirty := True;
  Invalidate;
end;

procedure TCtrlTacticalPitch.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  Hit: Byte;
begin
  inherited MouseDown(Button, Shift, X, Y);
  Hit := HitTestSlot(X, Y);

  if Button = mbRight then
  begin
    if (Hit > 0) and Assigned(FOnSlotRightClick) then
      FOnSlotRightClick(Self, Hit, ResolveSlotPlayer(Hit));
    Exit;
  end;

  if Button <> mbLeft then
    Exit;

  FDragSlot    := Hit;
  FDragging    := False;
  FDragStartPt := Point(X, Y);
  FDragCurPt   := FDragStartPt;
end;

procedure TCtrlTacticalPitch.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  Hit: Byte;
  DX, DY: Integer;
begin
  inherited MouseMove(Shift, X, Y);

  if FAllowDragSwap and (FDragSlot > 0) and (ssLeft in Shift) then
  begin
    FDragCurPt := Point(X, Y);
    if not FDragging then
    begin
      DX := X - FDragStartPt.X;
      DY := Y - FDragStartPt.Y;
      if ((DX * DX) + (DY * DY)) >= DRAG_THRESHOLD_SQ then
        FDragging := True;
    end;

    if FDragging then
    begin
      FHoverSlot := HitTestSlot(X, Y);
      Invalidate;
      Exit;
    end;
  end;

  Hit := HitTestSlot(X, Y);
  if Hit <> FHoverSlot then
  begin
    FHoverSlot := Hit;
    if FHoverSlot > 0 then
      Cursor := crHandPoint
    else
      Cursor := crDefault;
    Invalidate;
  end;
end;

procedure TCtrlTacticalPitch.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  Hit, SrcSlot: Byte;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then
    Exit;

  Hit     := HitTestSlot(X, Y);
  SrcSlot := FDragSlot;

  if FDragging then
  begin
    FDragging := False;
    FDragSlot := 0;
    if (SrcSlot > 0) and (Hit > 0) and (SrcSlot <> Hit) then
    begin
      FSelectedSlot := 0;
      if Assigned(FOnSlotSwap) then
        FOnSlotSwap(Self, SrcSlot, Hit);
    end;
    Invalidate;
    Exit;
  end;

  FDragSlot := 0;

  if Hit = 0 then
  begin
    SetSelectedSlot(0);
    Exit;
  end;

  if (FSelectedSlot > 0) and (FSelectedSlot <> Hit) then
  begin
    SrcSlot       := FSelectedSlot;
    FSelectedSlot := 0;
    if Assigned(FOnSlotSwap) then
      FOnSlotSwap(Self, SrcSlot, Hit);
    Invalidate;
  end
  else
  begin
    if FSelectedSlot = Hit then
      FSelectedSlot := 0
    else
      FSelectedSlot := Hit;
    Invalidate;

    if Assigned(FOnSlotClick) then
      FOnSlotClick(Self, Hit, ResolveSlotPlayer(Hit));
  end;
end;

procedure TCtrlTacticalPitch.MouseLeave;
begin
  inherited MouseLeave;
  if FHoverSlot > 0 then
  begin
    FHoverSlot := 0;
    Cursor     := crDefault;
    Invalidate;
  end;
end;

procedure TCtrlTacticalPitch.DblClick;
var
  Pt: TPoint;
  Hit: Byte;
begin
  inherited DblClick;
  Pt  := ScreenToClient(Mouse.CursorPos);
  Hit := HitTestSlot(Pt.X, Pt.Y);
  if (Hit > 0) and Assigned(FOnSlotDoubleClick) then
    FOnSlotDoubleClick(Self, Hit, ResolveSlotPlayer(Hit));
end;

end.

