unit uCtrlCyberButton;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, StdCtrls, ExtCtrls, Forms,
  LCLType, LMessages, Math, uUITheme ,uMathRNG  ;

type
  { Visual preset for cyber-styled buttons }
  TCyberButtonStyle = (
    cbsNeutral,   // Dark obsidian + cool cyan hover edge
    cbsPrimary,   // Neon emerald accent (Start, Play, Submit, Accept, Upgrade)
    cbsAccent,    // Electric cyan accent (Scout, Offer, Data Editor, Requests)
    cbsWarning,   // Amber/gold accent (Instant Sim, Caution actions)
    cbsDanger,    // Neon crimson accent (Delete, Reject, Release, Clear)
    cbsGhost      // Minimal dark slate (Cancel, Close, Back)
  );

  { Lightweight, flicker-free Cyber-Style Custom Button for Win32 LCL.
    Can be used standalone OR automatically attached over any existing TButton. }
  TCtrlCyberButton = class(TCustomControl)
  private
    FCyberStyle: TCyberButtonStyle;
    FChamferSize: Byte;
    FIsHovered: Boolean;
    FIsPressed: Boolean;
    FIsActiveToggle: Boolean;

    // Optional runtime link to an existing LFM TButton
    FLinkedButton: TButton;
    FOldWndProc: TWndMethod;

    procedure SetCyberStyle(AValue: TCyberButtonStyle);
    procedure SetChamferSize(AValue: Byte);
    procedure SetIsActiveToggle(AValue: Boolean);

    function BlendColor(AClr1, AClr2: TColor; AWeight2: Single): TColor; inline;
    function GetAccentColor: TColor; inline;
    function ResolveParentBgColor: TColor; inline;

    procedure HookedButtonWndProc(var TheMessage: TLMessage);
    procedure SyncFromLinkedButton;
    procedure DetachLinkedButton;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure TextChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    procedure Click; override;
    procedure AttachToButton(AButton: TButton; AStyle: TCyberButtonStyle);

    property CyberStyle: TCyberButtonStyle read FCyberStyle write SetCyberStyle;
    property ChamferSize: Byte read FChamferSize write SetChamferSize;
    property IsActiveToggle: Boolean read FIsActiveToggle write SetIsActiveToggle;
    property LinkedButton: TButton read FLinkedButton;
  end;

  { Zero-LFM-change runtime upgrader for all TButton controls in a Form or Frame }
  TCyberButtonStyler = class
  private
    class function DetectStyleForButton(AButton: TButton): TCyberButtonStyle;
    class function FindExistingCyberButton(AButton: TButton): TCtrlCyberButton;
  public
    { Upgrades a single TButton with an explicit or auto-detected Cyber style }
    class function ApplyToButton(AButton: TButton;
      AStyle: TCyberButtonStyle): TCtrlCyberButton; overload;
    class function ApplyToButton(AButton: TButton): TCtrlCyberButton; overload;

    { Recursively upgrades every TButton inside a Form, Frame, or Panel }
    class procedure ApplyTo(ARoot: TWinControl);
  end;

implementation

const
  CLR_CYBER_BG_BASE   = TColor($00261D17); // Deep dark navy-slate
  CLR_CYBER_BG_GHOST  = TColor($001E1712);
  CLR_CYBER_DISABLED  = TColor($002A2420);
  CLR_CYBER_CYAN      = TColor($00F0C838); // Electric cyan (BGR)
  CLR_CYBER_EMERALD   = TColor($0078D828); // Neon emerald (BGR)
  CLR_CYBER_CRIMSON   = TColor($004A44F0); // Neon crimson (BGR)
  CLR_CYBER_AMBER     = TColor($0028B4F5); // Cyber amber/gold (BGR)

{ TCtrlCyberButton }

constructor TCtrlCyberButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque, csCaptureMouse, csClickEvents] - [csDoubleClicks];
  DoubleBuffered  := True;
  TabStop         := True;
  Cursor          := crHandPoint;
  Width           := 110;
  Height          := 32;

  FCyberStyle     := cbsNeutral;
  FChamferSize    := 7;
  FIsHovered      := False;
  FIsPressed      := False;
  FIsActiveToggle := False;
  FLinkedButton   := nil;
  FOldWndProc     := nil;

  Font.Name       := UI_FONT_NAME;
  Font.Size       := UI_FONT_SM;
  Font.Style      := [fsBold];
  Font.Color      := CLR_TEXT_PRIMARY;
  Cursor          := crHandPoint;
end;

destructor TCtrlCyberButton.Destroy;
begin
  DetachLinkedButton;
  inherited Destroy;
end;

procedure TCtrlCyberButton.DetachLinkedButton;
begin
  if FLinkedButton <> nil then
  begin
    if Assigned(FOldWndProc) then
      FLinkedButton.WindowProc := FOldWndProc;
    FLinkedButton.RemoveFreeNotification(Self);
    FLinkedButton := nil;
    FOldWndProc   := nil;
  end;
end;

procedure TCtrlCyberButton.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FLinkedButton) then
  begin
    FLinkedButton := nil;
    FOldWndProc   := nil;
  end;
end;

procedure TCtrlCyberButton.SetCyberStyle(AValue: TCyberButtonStyle);
begin
  if FCyberStyle <> AValue then
  begin
    FCyberStyle := AValue;
    Invalidate;
  end;
end;

procedure TCtrlCyberButton.SetChamferSize(AValue: Byte);
begin
  if FChamferSize <> AValue then
  begin
    FChamferSize := AValue;
    Invalidate;
  end;
end;

procedure TCtrlCyberButton.SetIsActiveToggle(AValue: Boolean);
begin
  if FIsActiveToggle <> AValue then
  begin
    FIsActiveToggle := AValue;
    Invalidate;
  end;
end;

function TCtrlCyberButton.BlendColor(AClr1, AClr2: TColor;
  AWeight2: Single): TColor;
var
  C1, C2: LongInt;
  W1, W2: Single;
  R, G, B: Byte;
begin
  W2 := ClampFloat(AWeight2, 0.0, 1.0);
  W1 := 1.0 - W2;
  C1 := ColorToRGB(AClr1);
  C2 := ColorToRGB(AClr2);

  R := Byte(Round((Red(C1) * W1) + (Red(C2) * W2)));
  G := Byte(Round((Green(C1) * W1) + (Green(C2) * W2)));
  B := Byte(Round((Blue(C1) * W1) + (Blue(C2) * W2)));
  Result := RGBToColor(R, G, B);
end;

function TCtrlCyberButton.GetAccentColor: TColor;
begin
  case FCyberStyle of
    cbsPrimary: Result := CLR_CYBER_EMERALD;
    cbsAccent:  Result := CLR_CYBER_CYAN;
    cbsWarning: Result := CLR_CYBER_AMBER;
    cbsDanger:  Result := CLR_CYBER_CRIMSON;
    cbsGhost:   Result := CLR_BORDER_DEFAULT;
  else
    Result := CLR_CYBER_CYAN;
  end;
end;

function TCtrlCyberButton.ResolveParentBgColor: TColor;
begin
  if (Parent <> nil) and (Parent.Color <> clDefault) and (Parent.Color <> clNone) then
    Result := Parent.Color
  else
    Result := CLR_BG_MAIN;
end;

procedure TCtrlCyberButton.HookedButtonWndProc(var TheMessage: TLMessage);
begin
  if Assigned(FOldWndProc) then
    FOldWndProc(TheMessage);

  case TheMessage.Msg of
    CM_TEXTCHANGED, CM_ENABLEDCHANGED, CM_VISIBLECHANGED, CM_FONTCHANGED:
      SyncFromLinkedButton;
  end;
end;

procedure TCtrlCyberButton.SyncFromLinkedButton;
begin
  if FLinkedButton = nil then
    Exit;

  Caption         := FLinkedButton.Caption;
  Enabled         := FLinkedButton.Enabled;
  Visible         := FLinkedButton.Visible;
  Hint            := FLinkedButton.Hint;
  ShowHint        := FLinkedButton.ShowHint;
  FIsActiveToggle := fsBold in FLinkedButton.Font.Style;

  if Visible then
    BringToFront;
  Invalidate;
end;

procedure TCtrlCyberButton.AttachToButton(AButton: TButton;
  AStyle: TCyberButtonStyle);
begin
  if AButton = nil then
    Exit;

  DetachLinkedButton;

  FLinkedButton := AButton;
  FLinkedButton.FreeNotification(Self);

  FCyberStyle := AStyle;
  Parent      := AButton.Parent;
  Align       := AButton.Align;
  Anchors     := AButton.Anchors;
  BoundsRect  := AButton.BoundsRect;
  TabOrder    := AButton.TabOrder;
  AButton.TabStop := False;

  FOldWndProc        := AButton.WindowProc;
  AButton.WindowProc := @HookedButtonWndProc;

  SyncFromLinkedButton;
end;

procedure TCtrlCyberButton.Click;
begin
  if not Enabled then
    Exit;

  if FLinkedButton <> nil then
    FLinkedButton.Click
  else
    inherited Click;
end;

procedure TCtrlCyberButton.MouseEnter;
begin
  inherited MouseEnter;
  if Enabled and (not FIsHovered) then
  begin
    FIsHovered := True;
    Invalidate;
  end;
end;

procedure TCtrlCyberButton.MouseLeave;
begin
  inherited MouseLeave;
  if FIsHovered or FIsPressed then
  begin
    FIsHovered := False;
    FIsPressed := False;
    Invalidate;
  end;
end;

procedure TCtrlCyberButton.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Enabled and (Button = mbLeft) then
  begin
    FIsPressed := True;
    if CanFocus then
      SetFocus;
    Invalidate;
  end;
end;

procedure TCtrlCyberButton.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if FIsPressed then
  begin
    FIsPressed := False;
    Invalidate;
  end;
end;

procedure TCtrlCyberButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if Enabled and (Shift = []) and (Key in [VK_RETURN, VK_SPACE]) then
  begin
    Key := 0;
    Click;
  end;
end;

procedure TCtrlCyberButton.DoEnter;
begin
  inherited DoEnter;
  Invalidate;
end;

procedure TCtrlCyberButton.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

procedure TCtrlCyberButton.TextChanged;
begin
  inherited TextChanged;
  Invalidate;
end;

procedure TCtrlCyberButton.Paint;
var
  W, H, Cut, ShiftY: Integer;
  ParentBg, AccentClr, FillClr, BorderClr, TxtClr, GlowClr: TColor;
  Pts: array[0..5] of TPoint;
  TextR: TRect;
  TS: TTextStyle;
begin
  W := Width;
  H := Height;
  if (W <= 2) or (H <= 2) then
    Exit;

  ParentBg  := ResolveParentBgColor;
  AccentClr := GetAccentColor;
  Cut       := Min(Integer(FChamferSize), Min(W div 4, H div 2 - 2));
  if Cut < 4 then
    Cut := 4;

  // 1. Paint parent background behind chamfered corners
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := ParentBg;
  Canvas.FillRect(Rect(0, 0, W, H));

  // 2. Resolve Cyber State Colors
  if not Enabled then
  begin
    FillClr   := CLR_CYBER_DISABLED;
    BorderClr := CLR_BORDER_SUBTLE;
    TxtClr    := CLR_TEXT_MUTED;
  end
  else if FIsPressed then
  begin
    FillClr   := BlendColor(CLR_CYBER_BG_BASE, AccentClr, 0.36);
    BorderClr := AccentClr;
    TxtClr    := CLR_TEXT_PRIMARY;
  end
  else if FIsHovered then
  begin
    FillClr   := BlendColor(CLR_CYBER_BG_BASE, AccentClr, 0.24);
    BorderClr := AccentClr;
    TxtClr    := CLR_TEXT_PRIMARY;
  end
  else if FIsActiveToggle then
  begin
    FillClr   := BlendColor(CLR_CYBER_BG_BASE, AccentClr, 0.28);
    BorderClr := AccentClr;
    TxtClr    := CLR_TEXT_PRIMARY;
  end
  else
  begin
    case FCyberStyle of
      cbsPrimary:
        begin
          FillClr   := BlendColor(CLR_CYBER_BG_BASE, AccentClr, 0.16);
          BorderClr := BlendColor(CLR_BORDER_DEFAULT, AccentClr, 0.72);
          TxtClr    := CLR_TEXT_PRIMARY;
        end;
      cbsAccent, cbsWarning, cbsDanger:
        begin
          FillClr   := BlendColor(CLR_CYBER_BG_BASE, AccentClr, 0.12);
          BorderClr := BlendColor(CLR_BORDER_DEFAULT, AccentClr, 0.58);
          TxtClr    := CLR_TEXT_PRIMARY;
        end;
      cbsGhost:
        begin
          FillClr   := CLR_CYBER_BG_GHOST;
          BorderClr := CLR_BORDER_SUBTLE;
          TxtClr    := CLR_TEXT_SECONDARY;
        end;
    else
      FillClr   := CLR_CYBER_BG_BASE;
      BorderClr := CLR_BORDER_DEFAULT;
      TxtClr    := CLR_TEXT_PRIMARY;
    end;
  end;

  // 3. Asymmetric 6-point Cyber Polygon (Top-Left & Bottom-Right chamfered)
  Pts[0] := Point(Cut, 0);
  Pts[1] := Point(W - 1, 0);
  Pts[2] := Point(W - 1, H - 1 - Cut);
  Pts[3] := Point(W - 1 - Cut, H - 1);
  Pts[4] := Point(0, H - 1);
  Pts[5] := Point(0, Cut);

  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := FillClr;
  Canvas.Pen.Style   := psSolid;
  Canvas.Pen.Color   := BorderClr;
  Canvas.Pen.Width   := 1;
  Canvas.Polygon(Pts);

  // 4. Subtle inner top-edge tech highlight & neon corner accents
  if Enabled then
  begin
    GlowClr := BlendColor(FillClr, AccentClr, 0.45);
    Canvas.Pen.Color := GlowClr;
    Canvas.Line(Cut + 1, 1, W - 2, 1);

    // Left neon energy strip
    Canvas.Brush.Color := AccentClr;
    Canvas.Pen.Style   := psClear;
    if FIsHovered or FIsActiveToggle or (FCyberStyle in [cbsPrimary, cbsDanger]) then
      Canvas.FillRect(Rect(1, Cut + 1, 4, H - 2))
    else
      Canvas.FillRect(Rect(1, Cut + 2, 3, H - 3));

    // Bottom-right diagonal neon accent tick
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Color := AccentClr;
    Canvas.Line(W - 2, H - 1 - Cut, W - 1 - Cut, H - 2);

    // Subtle focus indicator
    if Focused then
    begin
      Canvas.Pen.Style := psDot;
      Canvas.Pen.Color := AccentClr;
      Canvas.Line(Cut + 2, H - 3, W - Cut - 2, H - 3);
      Canvas.Pen.Style := psSolid;
    end;
  end;

  // 5. Crisp Centered Caption (with 1px tactile press offset)
  if FIsPressed then
    ShiftY := 1
  else
    ShiftY := 0;

  TextR := Rect(6, ShiftY, W - 6, H + ShiftY);
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Name   := UI_FONT_NAME;
  Canvas.Font.Size   := UI_FONT_SM;
  if Enabled and (FIsHovered or FIsActiveToggle or (FCyberStyle <> cbsGhost)) then
    Canvas.Font.Style := [fsBold]
  else
    Canvas.Font.Style := [];
  Canvas.Font.Color  := TxtClr;

  TS := Canvas.TextStyle;
  TS.Alignment   := taCenter;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;
  Canvas.TextRect(TextR, TextR.Left, TextR.Top, Caption, TS);
end;

{ TCyberButtonStyler }

class function TCyberButtonStyler.DetectStyleForButton(
  AButton: TButton): TCyberButtonStyle;
var
  Key: string;
begin
  if AButton = nil then
    Exit(cbsNeutral);

  if AButton.Default then
    Exit(cbsPrimary);
  if AButton.Cancel then
    Exit(cbsGhost);

  Key := LowerCase(AButton.Name + ' ' + AButton.Caption);

  if (Pos('delete', Key) > 0) or (Pos('reject', Key) > 0) or
     (Pos('clear', Key) > 0) or (Pos('release', Key) > 0) or
     (Pos('withdraw', Key) > 0) then
    Exit(cbsDanger);

  if (Pos('primary', Key) > 0) or (Pos('start', Key) > 0) or
     (Pos('submit', Key) > 0) or (Pos('accept', Key) > 0) or
     (Pos('play', Key) > 0) or (Pos('finish', Key) > 0) or
     (Pos('upgrade', Key) > 0) or (Pos('autopick', Key) > 0) or
     (Pos('continue', Key) > 0) or (Pos('save', Key) > 0) then
    Exit(cbsPrimary);

  if (Pos('instant', Key) > 0) or (Pos('warning', Key) > 0) or
     (Pos('time', Key) > 0) then
    Exit(cbsWarning);

  if (Pos('scout', Key) > 0) or (Pos('offer', Key) > 0) or
     (Pos('editor', Key) > 0) or (Pos('asset', Key) > 0) or
     (Pos('req', Key) > 0) or (Pos('match', Key) > 0) or
     (Pos('sub', Key) > 0) then
    Exit(cbsAccent);

  if (Pos('cancel', Key) > 0) or (Pos('close', Key) > 0) or
     (Pos('reset', Key) > 0) then
    Exit(cbsGhost);

  Result := cbsNeutral;
end;

class function TCyberButtonStyler.FindExistingCyberButton(
  AButton: TButton): TCtrlCyberButton;
var
  I: Integer;
  C: TComponent;
begin
  Result := nil;
  if AButton = nil then
    Exit;

  for I := 0 to AButton.ComponentCount - 1 do
  begin
    C := AButton.Components[I];
    if (C is TCtrlCyberButton) and (TCtrlCyberButton(C).LinkedButton = AButton) then
      Exit(TCtrlCyberButton(C));
  end;
end;

class function TCyberButtonStyler.ApplyToButton(AButton: TButton;
  AStyle: TCyberButtonStyle): TCtrlCyberButton;
begin
  if AButton = nil then
    Exit(nil);

  Result := FindExistingCyberButton(AButton);
  if Result <> nil then
  begin
    Result.CyberStyle := AStyle;
    Exit;
  end;

  // Owned by AButton so it is automatically freed with zero memory leaks
  Result := TCtrlCyberButton.Create(AButton);
  Result.AttachToButton(AButton, AStyle);
end;

class function TCyberButtonStyler.ApplyToButton(
  AButton: TButton): TCtrlCyberButton;
begin
  Result := ApplyToButton(AButton, DetectStyleForButton(AButton));
end;

class procedure TCyberButtonStyler.ApplyTo(ARoot: TWinControl);
var
  I: Integer;
  Ctrl: TControl;
begin
  if ARoot = nil then
    Exit;

  // Iterate backward because attaching a cyber button adds a sibling to ARoot.Controls
  for I := ARoot.ControlCount - 1 downto 0 do
  begin
    Ctrl := ARoot.Controls[I];
    if Ctrl is TButton then
      ApplyToButton(TButton(Ctrl))
    else if (Ctrl is TWinControl) and (not (Ctrl is TCtrlCyberButton)) then
      ApplyTo(TWinControl(Ctrl));
  end;
end;

end.
