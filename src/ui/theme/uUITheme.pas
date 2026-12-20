unit uUITheme;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, StdCtrls, ExtCtrls, Grids, Forms;

const
  // ===========================================================================
  // Core Dark Slate Sports-Management Palette (LCL TColor = $00BBGGRR)
  // ===========================================================================
  CLR_BG_DARKEST      = TColor($0020110B); // #0B1120 - Top bars / deep wells
  CLR_BG_MAIN         = TColor($002A170F); // #0F172A - Main form canvas
  CLR_BG_PANEL        = TColor($003B261B); // #1B263B - Sidebar / containers
  CLR_BG_CARD         = TColor($004A3022); // #22304A - Elevated KPI cards
  CLR_BG_HEADER       = TColor($00301E15); // #151E30 - Grid/table headers
  CLR_BG_ROW_ALT      = TColor($00352116); // #162135 - Alternating grid rows
  CLR_BG_HOVER        = TColor($00593B2A); // #2A3B59 - Interactive hover
  CLR_BG_SELECTED     = TColor($0066401E); // #1E4066 - Selected row / active tab

  // Borders & Dividers
  CLR_BORDER_SUBTLE   = TColor($004D3526); // #26354D
  CLR_BORDER_DEFAULT  = TColor($006B4836); // #36486B
  CLR_BORDER_ACCENT   = TColor($0081B910); // #10B981

  // Typography
  CLR_TEXT_PRIMARY    = TColor($00CD8DE2); // #F1F5F9
  CLR_TEXT_SECONDARY  = TColor($00EAEA00); // #94A3B8
  CLR_TEXT_MUTED      = TColor($008B7464); // #64748B
  CLR_TEXT_INVERSE    = TColor($0020110B); // #0B1120

  // Brand & Semantic Accents
  CLR_ACCENT_PRIMARY  = TColor($0081B910); // #10B981 - Emerald CTA
  CLR_ACCENT_HOVER    = TColor($00699605); // #059669
  CLR_ACCENT_INFO     = TColor($00F6823B); // #3B82F6 - Electric Blue
  CLR_ACCENT_GOLD     = TColor($000B9EF5); // #F59E0B - Elite / Champion
  CLR_STATUS_SUCCESS  = TColor($005EC522); // #22C55E - Win / High Fitness
  CLR_STATUS_WARNING  = TColor($0008B3EA); // #EAB308 - Draw / Caution
  CLR_STATUS_DANGER   = TColor($004444EF); // #EF4444 - Loss / Injury / Debt

  // League Table Zone Highlights (Subtle dark tints)
  CLR_ZONE_CHAMPION   = TColor($001D3B4A);
  CLR_ZONE_PROMOTION  = TColor($002B421A);
  CLR_ZONE_RELEGATION = TColor($00261F47);

  // 2D Match Pitch Palette
  CLR_PITCH_GRASS_A   = TColor($00386B1E); // #1E6B38
  CLR_PITCH_GRASS_B   = TColor($00407823); // #237840
  CLR_PITCH_LINE      = TColor($00DCF3D8); // #D8F3DC
  CLR_PITCH_OUTLINE   = TColor($00224212);
  CLR_BALL_FILL       = TColor($00FFFFFF);
  CLR_BALL_STROKE     = TColor($00111111);

  // ===========================================================================
  // Typography & Layout Metrics (Win32 Native)
  // ===========================================================================
  UI_FONT_NAME        = 'Verdana';
  UI_FONT_MONO        = 'Roboto';

  UI_FONT_XS          = 8;
  UI_FONT_SM          = 9;
  UI_FONT_MD          = 10;
  UI_FONT_LG          = 12;
  UI_FONT_XL          = 15;
  UI_FONT_TITLE       = 18;

  UI_PAD_XS           = 4;
  UI_PAD_SM           = 8;
  UI_PAD_MD           = 12;
  UI_PAD_LG           = 16;

  UI_ROW_HEIGHT       = 26;
  UI_HEADER_HEIGHT    = 30;
  UI_SIDEBAR_WIDTH    = 210;
  UI_TOPBAR_HEIGHT    = 52;

type
  { Zero-state UI Theme & Owner-Draw Rendering Utility for LCL/Win32 }
  TUITheme = class
  public
    // Semantic Color Resolvers (inline O(1))
    class function GetAttributeColor(AVal: Byte): TColor; inline;
    class function GetOverallColor(AOvr: Byte): TColor; inline;
    class function GetRatingColor(ARating: Single; AIsRated: Boolean = True): TColor; inline;
    class function GetStaminaColor(AStamina: Single): TColor; inline;
    class function GetMoraleColor(AMorale: Byte): TColor; inline;
    class function GetFormCharColor(AChar: Char): TColor; inline;
    class function GetMoneyColor(AAmount: Int64): TColor; inline;
    class function GetBoardConfidenceColor(AConfidence: Byte): TColor; inline;
    class function BlendColor(AColorA, AColorB: TColor; AAlpha: Single): TColor; inline;

    // LCL Control Styling Helpers
    class procedure ApplyFormTheme(AForm: TCustomForm);
    class procedure ApplyPanelTheme(APanel: TCustomPanel; ACardStyle: Boolean = False);
    class procedure ApplyLabelTheme(ALabel: TCustomLabel; ASize: Integer = UI_FONT_MD;
      AColor: TColor = CLR_TEXT_PRIMARY; ABold: Boolean = False);
    class procedure ApplyGridTheme(AGrid: TCustomStringGrid);
    class procedure ApplyEditTheme(AEdit: TCustomEdit);

    // High-Efficiency Owner-Draw Primitives (zero object allocations)
    class procedure DrawBadge(ACanvas: TCanvas; const ARect: TRect;
      const AText: string; ABgColor: TColor; ATextColor: TColor = CLR_TEXT_PRIMARY);
    class procedure DrawProgressBar(ACanvas: TCanvas; const ARect: TRect;
      APct: Single; AFillColor: TColor; ABgColor: TColor = CLR_BG_DARKEST);
  end;

implementation
uses
  uCtrlCyberButton ;

type
  { Local accessors to reach protected LCL properties on base control classes }
  TLabelAccess = class(TCustomLabel);
  TStringGridAccess = class(TCustomStringGrid);

{ TUITheme }


class function TUITheme.GetAttributeColor(AVal: Byte): TColor;
begin
  if AVal >= 17 then
    Result := CLR_ACCENT_GOLD
  else if AVal >= 14 then
    Result := CLR_STATUS_SUCCESS
  else if AVal >= 10 then
    Result := CLR_TEXT_PRIMARY
  else if AVal >= 7 then
    Result := CLR_TEXT_SECONDARY
  else
    Result := CLR_TEXT_MUTED;
end;

class function TUITheme.GetOverallColor(AOvr: Byte): TColor;
begin
  if AOvr >= 82 then
    Result := CLR_ACCENT_GOLD
  else if AOvr >= 72 then
    Result := CLR_STATUS_SUCCESS
  else if AOvr >= 62 then
    Result := CLR_ACCENT_INFO
  else if AOvr >= 52 then
    Result := CLR_TEXT_PRIMARY
  else
    Result := CLR_TEXT_SECONDARY;
end;

class function TUITheme.GetRatingColor(ARating: Single; AIsRated: Boolean): TColor;
begin
  if not AIsRated then
    Exit(CLR_TEXT_MUTED);

  if ARating >= 8.2 then
    Result := CLR_ACCENT_GOLD
  else if ARating >= 7.2 then
    Result := CLR_STATUS_SUCCESS
  else if ARating >= 6.4 then
    Result := CLR_TEXT_PRIMARY
  else if ARating >= 5.6 then
    Result := CLR_STATUS_WARNING
  else
    Result := CLR_STATUS_DANGER;
end;

class function TUITheme.GetStaminaColor(AStamina: Single): TColor;
begin
  if AStamina >= 75.0 then
    Result := CLR_STATUS_SUCCESS
  else if AStamina >= 50.0 then
    Result := CLR_STATUS_WARNING
  else
    Result := CLR_STATUS_DANGER;
end;

class function TUITheme.GetMoraleColor(AMorale: Byte): TColor;
begin
  if AMorale >= 75 then
    Result := CLR_STATUS_SUCCESS
  else if AMorale >= 45 then
    Result := CLR_TEXT_PRIMARY
  else if AMorale >= 25 then
    Result := CLR_STATUS_WARNING
  else
    Result := CLR_STATUS_DANGER;
end;

class function TUITheme.GetFormCharColor(AChar: Char): TColor;
begin
  case UpCase(AChar) of
    'W': Result := CLR_STATUS_SUCCESS;
    'D': Result := CLR_STATUS_WARNING;
    'L': Result := CLR_STATUS_DANGER;
  else
    Result := CLR_TEXT_MUTED;
  end;
end;

class function TUITheme.GetMoneyColor(AAmount: Int64): TColor;
begin
  if AAmount > 0 then
    Result := CLR_STATUS_SUCCESS
  else if AAmount < 0 then
    Result := CLR_STATUS_DANGER
  else
    Result := CLR_TEXT_SECONDARY;
end;

class function TUITheme.GetBoardConfidenceColor(AConfidence: Byte): TColor;
begin
  if AConfidence >= 65 then
    Result := CLR_STATUS_SUCCESS
  else if AConfidence >= 40 then
    Result := CLR_STATUS_WARNING
  else
    Result := CLR_STATUS_DANGER;
end;

class function TUITheme.BlendColor(AColorA, AColorB: TColor; AAlpha: Single): TColor;
var
  CA, CB: LongInt;
  R, G, B: Byte;
  A, InvA: Single;
begin
  if AAlpha <= 0.0 then
    Exit(AColorA);
  if AAlpha >= 1.0 then
    Exit(AColorB);

  CA := ColorToRGB(AColorA);
  CB := ColorToRGB(AColorB);
  A := AAlpha;
  InvA := 1.0 - A;

  R := Byte(Round((CA and $FF) * InvA + (CB and $FF) * A));
  G := Byte(Round(((CA shr 8) and $FF) * InvA + ((CB shr 8) and $FF) * A));
  B := Byte(Round(((CA shr 16) and $FF) * InvA + ((CB shr 16) and $FF) * A));
  Result := TColor(R or (G shl 8) or (B shl 16));
end;

class procedure TUITheme.ApplyFormTheme(AForm: TCustomForm);
begin
  if AForm = nil then
    Exit;

  AForm.Color := CLR_BG_MAIN;
  AForm.Font.Name := UI_FONT_NAME;
  AForm.Font.Size := UI_FONT_MD;
  AForm.Font.Color := CLR_TEXT_PRIMARY;
  AForm.DoubleBuffered := True;

end;

class procedure TUITheme.ApplyPanelTheme(APanel: TCustomPanel; ACardStyle: Boolean);
begin
  if APanel = nil then
    Exit;

  APanel.ParentBackground := False;
  APanel.ParentColor := False;
  if ACardStyle then
    APanel.Color := CLR_BG_CARD
  else
    APanel.Color := CLR_BG_PANEL;
  APanel.BevelOuter := bvNone;
  APanel.BevelInner := bvNone;
  APanel.Font.Name := UI_FONT_NAME;
  APanel.Font.Color := CLR_TEXT_PRIMARY;
  APanel.DoubleBuffered := True;
end;

class procedure TUITheme.ApplyLabelTheme(ALabel: TCustomLabel; ASize: Integer;
  AColor: TColor; ABold: Boolean);
var
  L: TLabelAccess;
begin
  if ALabel = nil then
    Exit;

  L := TLabelAccess(Pointer(ALabel));
  L.ParentFont := False;
  L.Transparent := True;
  L.Font.Name := UI_FONT_NAME;
  L.Font.Size := ASize;
  L.Font.Color := AColor;
  if ABold then
    L.Font.Style := [fsBold]
  else
    L.Font.Style := [];
end;

class procedure TUITheme.ApplyGridTheme(AGrid: TCustomStringGrid);
var
  G: TStringGridAccess;
begin
  if AGrid = nil then
    Exit;

  G := TStringGridAccess(Pointer(AGrid));
  G.DoubleBuffered := True;
  G.BorderStyle := bsNone;
  G.Color := CLR_BG_PANEL;
  G.FixedColor := CLR_BG_HEADER;
  G.AlternateColor := CLR_BG_ROW_ALT;
  G.GridLineColor := CLR_BORDER_SUBTLE;
  G.SelectedColor := CLR_BG_SELECTED;
  G.Flat := True;
  G.DefaultRowHeight := UI_ROW_HEIGHT;
  G.Font.Name := UI_FONT_NAME;
  G.Font.Size := UI_FONT_SM;
  G.Font.Color := CLR_TEXT_PRIMARY;
  G.TitleFont.Name := UI_FONT_NAME;
  G.TitleFont.Size := UI_FONT_SM;
  G.TitleFont.Color := CLR_TEXT_SECONDARY;
  G.TitleFont.Style := [fsBold];
end;

class procedure TUITheme.ApplyEditTheme(AEdit: TCustomEdit);
begin
  if AEdit = nil then
    Exit;

  AEdit.Color := CLR_BG_DARKEST;
  AEdit.Font.Name := UI_FONT_NAME;
  AEdit.Font.Size := UI_FONT_MD;
  AEdit.Font.Color := CLR_TEXT_PRIMARY;
  AEdit.BorderStyle := bsSingle;
end;

class procedure TUITheme.DrawBadge(ACanvas: TCanvas; const ARect: TRect;
  const AText: string; ABgColor: TColor; ATextColor: TColor);
var
  TS: TTextStyle;
begin
  if ACanvas = nil then
    Exit;

  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := ABgColor;
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Color := ABgColor;
  ACanvas.RoundRect(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom, 6, 6);

  ACanvas.Brush.Style := bsClear;
  ACanvas.Font.Color := ATextColor;
  TS := ACanvas.TextStyle;
  TS.Alignment := taCenter;
  TS.Layout := tlCenter;
  TS.SingleLine := True;
  TS.Opaque := False;
  ACanvas.TextRect(ARect, ARect.Left, ARect.Top, AText, TS);
end;

class procedure TUITheme.DrawProgressBar(ACanvas: TCanvas; const ARect: TRect;
  APct: Single; AFillColor: TColor; ABgColor: TColor);
var
  Clamped: Single;
  FillW: Integer;
begin
  if ACanvas = nil then
    Exit;

  if APct < 0.0 then
    Clamped := 0.0
  else if APct > 100.0 then
    Clamped := 100.0
  else
    Clamped := APct;

  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := ABgColor;
  ACanvas.Pen.Style := psClear;
  ACanvas.FillRect(ARect);

  FillW := Round((ARect.Right - ARect.Left) * (Clamped * 0.01));
  if FillW > 0 then
  begin
    ACanvas.Brush.Color := AFillColor;
    ACanvas.FillRect(Rect(ARect.Left, ARect.Top, ARect.Left + FillW, ARect.Bottom));
  end;
end;

end.
