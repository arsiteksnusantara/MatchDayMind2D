unit uFraTactics;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, ExtCtrls, StdCtrls,
  LCLType, Math, uCtrlCyberButton,
  uAppConstants, uGameTypes, uMathRNG,
  uModelPlayer, uModelClub, uModelTactics, uGameState,
  uUITheme, uStatusColors, uFormatHelpers,
  uCtrlProgressBar, uFrmPlayerProfile, uFrmConfirmDialog;

type
  { Stack-allocated formation slot coordinate & positional group }
  TFormationSlotDef = record
    LabelCode: string[4];
    PosGroup: Byte; // 0=GK, 1=DEF, 2=MID, 3=FWD
    X: Single;      // 0.0 (Left) .. 1.0 (Right)
    Y: Single;      // 0.0 (Attack/Top) .. 1.0 (GK/Bottom)
  end;

  TFormationPreset = record
    Name: string[16];
    Slots: array[1..11] of TFormationSlotDef;
  end;

  { High-efficiency Interactive Tactics & Starting XI Management Frame.
    Features a cached 2D vertical pitch, 7-slot bench strip, click-to-assign/swap
    workflow, O(11*N) Auto-Pick Best XI, and owner-drawn squad selection list. }
  TFraTactics = class(TFrame)
    pnlTopBar: TPanel;
    lblTitle: TLabel;
    lblSummary: TLabel;
    lblFamCaption: TLabel;
    pnlFamHost: TPanel;
    btnAutoPick: TButton;
    btnClearXI: TButton;
    pnlBody: TPanel;
    pnlLeftSetup: TPanel;
    lblSetupHeader: TLabel;
    lblFormation: TLabel;
    cbFormation: TComboBox;
    lblMentality: TLabel;
    cbMentality: TComboBox;
    lblPassing: TLabel;
    cbPassing: TComboBox;
    lblPressing: TLabel;
    cbPressing: TComboBox;
    lblTempo: TLabel;
    cbTempo: TComboBox;
    pnlTeamRatings: TPanel;
    lblRatingsHeader: TLabel;
    lblAtkRating: TLabel;
    lblMidRating: TLabel;
    lblDefRating: TLabel;
    lblGkRating: TLabel;
    lblHint: TLabel;
    pnlCenterPitch: TPanel;
    pbPitch: TPaintBox;
    pnlBenchBar: TPanel;
    lblBenchHeader: TLabel;
    pbBench: TPaintBox;
    pnlRightSquad: TPanel;
    pnlSquadFilter: TPanel;
    lblSquadHeader: TLabel;
    cbPosFilter: TComboBox;
    edtSearch: TEdit;
    lstSquad: TListBox;
    procedure cbFormationChange(Sender: TObject);
    procedure cbStyleChange(Sender: TObject);
    procedure btnAutoPickClick(Sender: TObject);
    procedure btnClearXIClick(Sender: TObject);
    procedure pbPitchPaint(Sender: TObject);
    procedure pbPitchMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure pbPitchDblClick(Sender: TObject);
    procedure pbBenchPaint(Sender: TObject);
    procedure pbBenchMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure pbBenchDblClick(Sender: TObject);
    procedure cbPosFilterChange(Sender: TObject);
    procedure edtSearchChange(Sender: TObject);
    procedure lstSquadDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure lstSquadClick(Sender: TObject);
    procedure lstSquadDblClick(Sender: TObject);
  private
    FState: TGameState;
    FClub: TClub;
    FPresetIndex: Integer;
    FSelectedSlot: Integer; // 0 = none, 1..11 = XI, 12..18 = Bench
    FUpdatingUI: Boolean;

    FSquadVisible: array of TPlayer;
    FSquadCount: Integer;

    FPitchCache: TBitmap;
    FFrameBuffer: TBitmap;
    FPitchRect: TRect;
    FBarFamiliarity: TCtrlProgressBar;
    FOnTacticsChanged: TNotifyEvent;

    function ResolveState(AState: TGameState): TGameState; inline;
    procedure CreateRuntimeControls;
    procedure ApplyThemeLayout;
    procedure PopulateDropdowns;

    function FindFormationIndex(const AName: string): Integer;
    function GetPlayerPosGroup(APos: TPlayerPosition): Byte; inline;
    function FindPlayerSlot(APlayerId: Integer): Integer; inline;
    function GetSlotPlayer(ASlot: Integer): TPlayer; inline;
    function CalcPlayerSlotFitness(APlayer: TPlayer;
      const ASlotDef: TFormationSlotDef): Double;
    procedure SanitizeLineup;
    procedure SetControlsEnabled(AEnabled: Boolean);

    procedure AssignPlayerToSlot(ASlot: Integer; APlayer: TPlayer);
    procedure SwapSlots(ASlotA, ASlotB: Integer);
    procedure AutoPickBestXI;
    procedure ClearLineup;

    procedure RebuildSquadList;
    procedure QuickSortSquad(ALo, AHi: Integer);
    function CompareSquadPlayers(A, B: TPlayer): Integer;
    procedure UpdateSummaryAndRatings;
    procedure NotifyChanged; inline;

    procedure EnsurePitchBuffers;
    procedure RebuildPitchCache;
    procedure PitchNodeToScreen(AX, AY: Single; out SX, SY: Integer); inline;
    function HitTestPitchSlot(AX, AY: Integer): Integer;
    function HitTestBenchSlot(AX, AY: Integer): Integer;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    procedure RefreshTactics(AClub: TClub = nil; AState: TGameState = nil);

    property SelectedSlot: Integer read FSelectedSlot;
    property OnTacticsChanged: TNotifyEvent read FOnTacticsChanged write FOnTacticsChanged;
  end;

implementation

{$R *.lfm}

const
  STARTER_COUNT = 11;
  BENCH_COUNT   = 7;
  NODE_RADIUS   = 18;

  // Synchronized 1:1 with asset/config/formations.json (slot indices & coordinates)
  FORMATION_COUNT = 7;
  FORMATIONS: array[0..FORMATION_COUNT - 1] of TFormationPreset = (
    (
      Name: '4-3-3';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.14; Y: 0.72),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.36; Y: 0.77),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.64; Y: 0.77),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.86; Y: 0.72),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.50; Y: 0.62),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.35; Y: 0.46),
        (LabelCode: 'AM'; PosGroup: 2; X: 0.65; Y: 0.38),
        (LabelCode: 'LW'; PosGroup: 3; X: 0.16; Y: 0.28),
        (LabelCode: 'RW'; PosGroup: 3; X: 0.84; Y: 0.28),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.50; Y: 0.15)
      )
    ),
    (
      Name: '4-4-2';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.14; Y: 0.74),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.36; Y: 0.78),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.64; Y: 0.78),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.86; Y: 0.74),
        (LabelCode: 'LM'; PosGroup: 2; X: 0.15; Y: 0.48),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.38; Y: 0.52),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.62; Y: 0.52),
        (LabelCode: 'RM'; PosGroup: 2; X: 0.85; Y: 0.48),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.38; Y: 0.18),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.62; Y: 0.18)
      )
    ),
    (
      Name: '4-2-3-1';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.14; Y: 0.74),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.36; Y: 0.78),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.64; Y: 0.78),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.86; Y: 0.74),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.37; Y: 0.58),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.63; Y: 0.58),
        (LabelCode: 'LW'; PosGroup: 3; X: 0.16; Y: 0.34),
        (LabelCode: 'AM'; PosGroup: 2; X: 0.50; Y: 0.34),
        (LabelCode: 'RW'; PosGroup: 3; X: 0.84; Y: 0.34),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.50; Y: 0.15)
      )
    ),
    (
      Name: '3-5-2';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.25; Y: 0.77),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.50; Y: 0.79),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.75; Y: 0.77),
        (LabelCode: 'LM'; PosGroup: 2; X: 0.13; Y: 0.52),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.50; Y: 0.60),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.34; Y: 0.44),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.66; Y: 0.44),
        (LabelCode: 'RM'; PosGroup: 2; X: 0.87; Y: 0.52),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.37; Y: 0.18),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.63; Y: 0.18)
      )
    ),
    (
      Name: '4-4-2-diamond';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.14; Y: 0.72),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.36; Y: 0.78),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.64; Y: 0.78),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.86; Y: 0.72),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.50; Y: 0.62),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.32; Y: 0.48),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.68; Y: 0.48),
        (LabelCode: 'AM'; PosGroup: 2; X: 0.50; Y: 0.34),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.38; Y: 0.17),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.62; Y: 0.17)
      )
    ),
    (
      Name: '5-3-2';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.12; Y: 0.72),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.30; Y: 0.78),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.50; Y: 0.80),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.70; Y: 0.78),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.88; Y: 0.72),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.32; Y: 0.54),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.50; Y: 0.58),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.68; Y: 0.54),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.38; Y: 0.22),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.62; Y: 0.22)
      )
    ),
    (
      Name: '4-1-4-1';
      Slots: (
        (LabelCode: 'GK'; PosGroup: 0; X: 0.50; Y: 0.90),
        (LabelCode: 'LB'; PosGroup: 1; X: 0.14; Y: 0.73),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.38; Y: 0.76),
        (LabelCode: 'CB'; PosGroup: 1; X: 0.62; Y: 0.76),
        (LabelCode: 'RB'; PosGroup: 1; X: 0.86; Y: 0.73),
        (LabelCode: 'DM'; PosGroup: 2; X: 0.50; Y: 0.58),
        (LabelCode: 'LM'; PosGroup: 2; X: 0.16; Y: 0.40),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.39; Y: 0.42),
        (LabelCode: 'CM'; PosGroup: 2; X: 0.61; Y: 0.42),
        (LabelCode: 'RM'; PosGroup: 2; X: 0.84; Y: 0.40),
        (LabelCode: 'ST'; PosGroup: 3; X: 0.50; Y: 0.16)
      )
    )
  );

{ TFraTactics }

constructor TFraTactics.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FState        := nil;
  FClub         := nil;
  FPresetIndex  := 0;
  FSelectedSlot := 0;
  FUpdatingUI   := False;
  FSquadCount   := 0;

  FPitchCache              := TBitmap.Create;
  FFrameBuffer             := TBitmap.Create;
  FPitchCache.PixelFormat  := pf24bit;
  FFrameBuffer.PixelFormat := pf24bit;

  CreateRuntimeControls;
  PopulateDropdowns;
  ApplyThemeLayout;
end;

destructor TFraTactics.Destroy;
begin
  FreeAndNil(FFrameBuffer);
  FreeAndNil(FPitchCache);
  inherited Destroy;
end;

function TFraTactics.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else if FState <> nil then
    Result := FState
  else
    Result := GameState;
end;

procedure TFraTactics.CreateRuntimeControls;
begin
  FBarFamiliarity := TCtrlProgressBar.Create(Self);
  FBarFamiliarity.Parent       := pnlFamHost;
  FBarFamiliarity.Align        := alClient;
  FBarFamiliarity.ColorMode    := pbcFamiliarity;
  FBarFamiliarity.ShowText     := True;
  FBarFamiliarity.CornerRadius := 4;
end;

procedure TFraTactics.PopulateDropdowns;
var
  I: Integer;
begin
  FUpdatingUI := True;
  try
    cbFormation.Items.Clear;
    for I := 0 to FORMATION_COUNT - 1 do
      cbFormation.Items.Add(FORMATIONS[I].Name);
    cbFormation.ItemIndex := 0;

    cbMentality.Items.Clear;
    cbMentality.Items.Add('Very Defensive');
    cbMentality.Items.Add('Defensive');
    cbMentality.Items.Add('Balanced');
    cbMentality.Items.Add('Attacking');
    cbMentality.Items.Add('All-Out Attack');
    cbMentality.ItemIndex := 2;

    cbPassing.Items.Clear;
    cbPassing.Items.Add('Short Passing');
    cbPassing.Items.Add('Mixed');
    cbPassing.Items.Add('Direct');
    cbPassing.ItemIndex := 1;

    cbPressing.Items.Clear;
    cbPressing.Items.Add('Low Block');
    cbPressing.Items.Add('Balanced');
    cbPressing.Items.Add('High Press');
    cbPressing.ItemIndex := 1;

    cbTempo.Items.Clear;
    cbTempo.Items.Add('Slow');
    cbTempo.Items.Add('Normal');
    cbTempo.Items.Add('Fast');
    cbTempo.ItemIndex := 1;

    cbPosFilter.Items.Clear;
    cbPosFilter.Items.Add('All Positions');
    cbPosFilter.Items.Add('GK');
    cbPosFilter.Items.Add('DEF');
    cbPosFilter.Items.Add('MID');
    cbPosFilter.Items.Add('FWD');
    cbPosFilter.ItemIndex := 0;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFraTactics.ApplyThemeLayout;
  procedure StyleCombo(ACB: TComboBox);
  begin
    ACB.Color      := CLR_BG_DARKEST;
    ACB.Font.Name  := UI_FONT_NAME;
    ACB.Font.Size  := UI_FONT_SM;
    ACB.Font.Color := CLR_TEXT_PRIMARY;
  end;
begin
  Color := CLR_BG_MAIN;
  DoubleBuffered := True;

  TUITheme.ApplyPanelTheme(pnlTopBar, False);
  pnlTopBar.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlFamHost, False);
  pnlFamHost.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlLeftSetup, True);
  TUITheme.ApplyPanelTheme(pnlTeamRatings, False);
  pnlTeamRatings.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlCenterPitch, False);
  pnlCenterPitch.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlBenchBar, False);
  pnlBenchBar.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlRightSquad, False);
  pnlRightSquad.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlSquadFilter, False);
  pnlSquadFilter.Color := CLR_BG_HEADER;

  TUITheme.ApplyLabelTheme(lblTitle, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSummary, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblFamCaption, UI_FONT_XS, CLR_TEXT_SECONDARY, True);

  TUITheme.ApplyLabelTheme(lblSetupHeader, UI_FONT_MD, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblFormation, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblMentality, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblPassing, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblPressing, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblTempo, UI_FONT_XS, CLR_TEXT_SECONDARY, True);

  TUITheme.ApplyLabelTheme(lblRatingsHeader, UI_FONT_XS, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblAtkRating, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblMidRating, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblDefRating, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblGkRating, UI_FONT_SM, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblHint, UI_FONT_XS, CLR_TEXT_MUTED, False);

  TUITheme.ApplyLabelTheme(lblBenchHeader, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblSquadHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);

  StyleCombo(cbFormation);
  StyleCombo(cbMentality);
  StyleCombo(cbPassing);
  StyleCombo(cbPressing);
  StyleCombo(cbTempo);
  StyleCombo(cbPosFilter);

  TUITheme.ApplyEditTheme(edtSearch);

  lstSquad.DoubleBuffered := True;
  lstSquad.Color          := CLR_BG_PANEL;
  lstSquad.BorderStyle    := bsNone;
  lstSquad.Style          := lbOwnerDrawFixed;
  lstSquad.ItemHeight     := 36;
  lstSquad.Font.Name      := UI_FONT_NAME;
  lstSquad.Font.Size      := UI_FONT_SM;
  lstSquad.Font.Color     := CLR_TEXT_PRIMARY;
  TCyberButtonStyler.ApplyTo(Self);
end;

function TFraTactics.FindFormationIndex(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to FORMATION_COUNT - 1 do
    if SameText(FORMATIONS[I].Name, Trim(AName)) then
      Exit(I);
  Result := 0;
end;

function TFraTactics.GetPlayerPosGroup(APos: TPlayerPosition): Byte;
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

function TFraTactics.FindPlayerSlot(APlayerId: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  if (FClub = nil) or (FClub.Tactics = nil) or (APlayerId <= 0) then
    Exit;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
    if FClub.Tactics.Slots[I].PlayerId = APlayerId then
      Exit(I);
end;

function TFraTactics.GetSlotPlayer(ASlot: Integer): TPlayer;
var
  PID: Integer;
begin
  Result := nil;
  if (FClub = nil) or (FClub.Tactics = nil) or
     (ASlot < 1) or (ASlot > TOTAL_MATCHDAY_SLOTS) then
    Exit;

  PID := FClub.Tactics.Slots[ASlot].PlayerId;
  if PID <= 0 then
    Exit;

  // Strictly resolve against the active club squad so sold/released players never ghost
  Result := FClub.FindPlayerById(PID);
  if (Result <> nil) and (Result.IsRetired or (Result.ClubId <> FClub.Id)) then
    Result := nil;
end;

function TFraTactics.CalcPlayerSlotFitness(APlayer: TPlayer;
  const ASlotDef: TFormationSlotDef): Double;
var
  TargetPos: TPlayerPosition;
  Suitability: Double;
begin
  if (APlayer = nil) or APlayer.IsRetired or APlayer.IsInjured or
     (APlayer.SuspensionMatches > 0) then
    Exit(-1e6);

  TargetPos   := StrToPos(ASlotDef.LabelCode);
  Suitability := APlayer.GetPositionSuitability(TargetPos);

  Result := (APlayer.GetOverallRating * Suitability * 1.45) +
            (APlayer.Condition * 0.35) +
            (APlayer.Morale * 0.08);

  if Suitability >= 0.90 then
    Result := Result + 25.0
  else if Suitability <= 0.30 then
    Result := Result - 65.0;
end;

procedure TFraTactics.SanitizeLineup;
var
  I, J, PID: Integer;
  P: TPlayer;
  AChanged: Boolean;
begin
  if (FClub = nil) or (FClub.Tactics = nil) then
    Exit;

  AChanged := False;
  for I := 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    PID := FClub.Tactics.Slots[I].PlayerId;
    if PID <= 0 then
      Continue;

    P := FClub.FindPlayerById(PID);
    if (P = nil) or P.IsRetired or (P.ClubId <> FClub.Id) then
    begin
      FClub.Tactics.Slots[I].PlayerId := 0;
      AChanged := True;
      Continue;
    end;

    // Remove duplicate entries across slots
    for J := 1 to I - 1 do
      if FClub.Tactics.Slots[J].PlayerId = PID then
      begin
        FClub.Tactics.Slots[I].PlayerId := 0;
        AChanged := True;
        Break;
      end;
  end;

  if AChanged and (FState <> nil) then
    FState.MarkDirty;
end;

procedure TFraTactics.SetControlsEnabled(AEnabled: Boolean);
begin
  cbFormation.Enabled := AEnabled;
  cbMentality.Enabled := AEnabled;
  cbPassing.Enabled   := AEnabled;
  cbPressing.Enabled  := AEnabled;
  cbTempo.Enabled     := AEnabled;
  btnAutoPick.Enabled := AEnabled;
  btnClearXI.Enabled  := AEnabled;
end;

procedure TFraTactics.AssignPlayerToSlot(ASlot: Integer; APlayer: TPlayer);
var
  ExistingSlot: Integer;
  OldPlayerId: Integer;
begin
  if (FClub = nil) or (FClub.Tactics = nil) or (APlayer = nil) or
     (ASlot < 1) or (ASlot > TOTAL_MATCHDAY_SLOTS) then
    Exit;

  if APlayer.IsRetired or (APlayer.ClubId <> FClub.Id) then
    Exit;

  if APlayer.IsInjured or (APlayer.SuspensionMatches > 0) then
  begin
    TFrmConfirmDialog.ShowInfo(
      'Player Unavailable',
      APlayer.GetFullName + ' is currently unavailable (' +
      TFormatHelpers.FormatPlayerAvailability(
        APlayer.InjuryDays, APlayer.SuspensionMatches, APlayer.Condition
      ) + ').',
      'OK', Self
    );
    Exit;
  end;

  ExistingSlot := FindPlayerSlot(APlayer.Id);
  OldPlayerId  := FClub.Tactics.Slots[ASlot].PlayerId;

  if ExistingSlot = ASlot then
    Exit;

  FClub.Tactics.Slots[ASlot].PlayerId := APlayer.Id;
  if ExistingSlot > 0 then
    FClub.Tactics.Slots[ExistingSlot].PlayerId := OldPlayerId;

  if FState <> nil then
    FState.MarkDirty;

  RebuildSquadList;
  UpdateSummaryAndRatings;
  pbPitch.Invalidate;
  pbBench.Invalidate;
  NotifyChanged;
end;

procedure TFraTactics.SwapSlots(ASlotA, ASlotB: Integer);
var
  TmpId: Integer;
begin
  if (FClub = nil) or (FClub.Tactics = nil) or (ASlotA = ASlotB) or
     (ASlotA < 1) or (ASlotA > TOTAL_MATCHDAY_SLOTS) or
     (ASlotB < 1) or (ASlotB > TOTAL_MATCHDAY_SLOTS) then
    Exit;

  TmpId := FClub.Tactics.Slots[ASlotA].PlayerId;
  FClub.Tactics.Slots[ASlotA].PlayerId := FClub.Tactics.Slots[ASlotB].PlayerId;
  FClub.Tactics.Slots[ASlotB].PlayerId := TmpId;

  if FState <> nil then
    FState.MarkDirty;

  RebuildSquadList;
  UpdateSummaryAndRatings;
  pbPitch.Invalidate;
  pbBench.Invalidate;
  NotifyChanged;
end;

procedure TFraTactics.AutoPickBestXI;
var
  Used: array of Boolean;
  SlotIdx, PIdx, BestIdx, SquadCnt: Integer;
  BestScore, Score: Double;
  P: TPlayer;
  SlotDef: TFormationSlotDef;
begin
  if (FClub = nil) or (FClub.Tactics = nil) then
    Exit;

  SquadCnt := FClub.Squad.Count;
  SetLength(Used, SquadCnt);
  if SquadCnt > 0 then
    FillChar(Used[0], SquadCnt * SizeOf(Boolean), 0);

  for SlotIdx := 1 to TOTAL_MATCHDAY_SLOTS do
    FClub.Tactics.Slots[SlotIdx].PlayerId := 0;

  // 1. Fill Starting XI (Slots 1..11) by exact positional suitability
  for SlotIdx := 1 to STARTER_COUNT do
  begin
    SlotDef   := FORMATIONS[FPresetIndex].Slots[SlotIdx];
    BestIdx   := -1;
    BestScore := -1e5;

    for PIdx := 0 to SquadCnt - 1 do
    begin
      if Used[PIdx] then
        Continue;
      P := FClub.Squad[PIdx];
      Score := CalcPlayerSlotFitness(P, SlotDef);
      if Score > BestScore then
      begin
        BestScore := Score;
        BestIdx   := PIdx;
      end;
    end;

    if BestIdx >= 0 then
    begin
      Used[BestIdx] := True;
      FClub.Tactics.Slots[SlotIdx].PlayerId := FClub.Squad[BestIdx].Id;
    end;
  end;

  // 2. Fill Bench (Slot 12 prefers backup GK, Slots 13..18 best available outfielders)
  for SlotIdx := STARTER_COUNT + 1 to TOTAL_MATCHDAY_SLOTS do
  begin
    BestIdx   := -1;
    BestScore := -1e5;

    for PIdx := 0 to SquadCnt - 1 do
    begin
      if Used[PIdx] then
        Continue;
      P := FClub.Squad[PIdx];
      if (P = nil) or P.IsRetired or P.IsInjured or (P.SuspensionMatches > 0) then
        Continue;

      Score := (P.GetOverallRating * 1.25) + (P.Condition * 0.35);
      if (SlotIdx = STARTER_COUNT + 1) and (P.Position = posGK) then
        Score := Score + 45.0
      else if (SlotIdx > STARTER_COUNT + 1) and (P.Position = posGK) then
        Score := Score - 30.0;

      if Score > BestScore then
      begin
        BestScore := Score;
        BestIdx   := PIdx;
      end;
    end;

    if BestIdx >= 0 then
    begin
      Used[BestIdx] := True;
      FClub.Tactics.Slots[SlotIdx].PlayerId := FClub.Squad[BestIdx].Id;
    end;
  end;

  if FState <> nil then
    FState.MarkDirty;

  FSelectedSlot := 0;
  RebuildSquadList;
  UpdateSummaryAndRatings;
  pbPitch.Invalidate;
  pbBench.Invalidate;
  NotifyChanged;
end;

procedure TFraTactics.ClearLineup;
var
  I: Integer;
begin
  if (FClub = nil) or (FClub.Tactics = nil) then
    Exit;

  for I := 1 to TOTAL_MATCHDAY_SLOTS do
    FClub.Tactics.Slots[I].PlayerId := 0;

  if FState <> nil then
    FState.MarkDirty;

  FSelectedSlot := 0;
  RebuildSquadList;
  UpdateSummaryAndRatings;
  pbPitch.Invalidate;
  pbBench.Invalidate;
  NotifyChanged;
end;

function TFraTactics.CompareSquadPlayers(A, B: TPlayer): Integer;
var
  SlotA, SlotB, TierA, TierB: Integer;
begin
  SlotA := FindPlayerSlot(A.Id);
  SlotB := FindPlayerSlot(B.Id);

  if (SlotA >= 1) and (SlotA <= STARTER_COUNT) then TierA := 0
  else if SlotA > STARTER_COUNT then TierA := 1
  else TierA := 2;

  if (SlotB >= 1) and (SlotB <= STARTER_COUNT) then TierB := 0
  else if SlotB > STARTER_COUNT then TierB := 1
  else TierB := 2;

  Result := TierA - TierB;
  if Result = 0 then
  begin
    if TierA < 2 then
      Result := SlotA - SlotB
    else
      Result := Ord(A.Position) - Ord(B.Position);
  end;
  if Result = 0 then
    Result := Integer(B.GetOverallRating) - Integer(A.GetOverallRating);
  if Result = 0 then
    Result := A.Id - B.Id;
end;

procedure TFraTactics.QuickSortSquad(ALo, AHi: Integer);
var
  I, J: Integer;
  Pivot, Tmp: TPlayer;
begin
  I := ALo;
  J := AHi;
  Pivot := FSquadVisible[(ALo + AHi) shr 1];

  repeat
    while CompareSquadPlayers(FSquadVisible[I], Pivot) < 0 do Inc(I);
    while CompareSquadPlayers(FSquadVisible[J], Pivot) > 0 do Dec(J);
    if I <= J then
    begin
      if I <> J then
      begin
        Tmp := FSquadVisible[I];
        FSquadVisible[I] := FSquadVisible[J];
        FSquadVisible[J] := Tmp;
      end;
      Inc(I);
      Dec(J);
    end;
  until I > J;

  if ALo < J then QuickSortSquad(ALo, J);
  if I < AHi then QuickSortSquad(I, AHi);
end;

procedure TFraTactics.RebuildSquadList;
var
  I, FilterGrp: Integer;
  Query: string;
  P: TPlayer;
begin
  FSquadCount := 0;
  if FClub <> nil then
  begin
    if Length(FSquadVisible) < FClub.Squad.Count then
      SetLength(FSquadVisible, FClub.Squad.Count);

    FilterGrp := cbPosFilter.ItemIndex - 1; // -1=All, 0=GK, 1=DEF, 2=MID, 3=FWD
    Query     := LowerCase(Trim(edtSearch.Text));

    for I := 0 to FClub.Squad.Count - 1 do
    begin
      P := FClub.Squad[I];
      if (P = nil) or P.IsRetired then
        Continue;
      if (FilterGrp >= 0) and (GetPlayerPosGroup(P.Position) <> Byte(FilterGrp)) then
        Continue;
      if (Query <> '') and (Pos(Query, LowerCase(P.GetFullName)) = 0) and
         (Pos(Query, LowerCase(PosToStr(P.Position))) = 0) then
        Continue;

      FSquadVisible[FSquadCount] := P;
      Inc(FSquadCount);
    end;

    if FSquadCount > 1 then
      QuickSortSquad(0, FSquadCount - 1);
  end;

  lstSquad.Items.BeginUpdate;
  try
    lstSquad.Items.Clear;
    for I := 0 to FSquadCount - 1 do
      lstSquad.Items.Add('');
  finally
    lstSquad.Items.EndUpdate;
  end;
end;

procedure TFraTactics.UpdateSummaryAndRatings;
var
  I, StartersFilled, BenchFilled, UnavailXI: Integer;
  SumOvr, SumCond, EffOvr: Double;
  SumAtk, SumMid, SumDef, SumGK: Double;
  CntAtk, CntMid, CntDef, CntGK: Integer;
  P: TPlayer;
  Def: TFormationSlotDef;
  AvgOvr, AvgCond: Integer;
  WarnStr: string;
  function SectorAvg(ASum: Double; ACnt: Integer): string; inline;
  begin
    if ACnt = 0 then Result := '-'
    else Result := IntToStr(Round(ASum / ACnt));
  end;
begin
  if (FClub = nil) or (FClub.Tactics = nil) then
  begin
    lblSummary.Caption   := 'No club loaded';
    lblAtkRating.Caption := 'Attack: -';
    lblMidRating.Caption := 'Midfield: -';
    lblDefRating.Caption := 'Defense: -';
    lblGkRating.Caption  := 'Goalkeeper: -';
    FBarFamiliarity.SetRangeValue(0, 0, 100);
    Exit;
  end;

  StartersFilled := 0;
  BenchFilled    := 0;
  UnavailXI      := 0;
  SumOvr  := 0.0;
  SumCond := 0.0;
  SumAtk := 0.0; CntAtk := 0;
  SumMid := 0.0; CntMid := 0;
  SumDef := 0.0; CntDef := 0;
  SumGK  := 0.0; CntGK  := 0;

  for I := 1 to STARTER_COUNT do
  begin
    P := GetSlotPlayer(I);
    if P = nil then
      Continue;

    Inc(StartersFilled);
    if P.IsInjured or (P.SuspensionMatches > 0) then
      Inc(UnavailXI);

    Def    := FORMATIONS[FPresetIndex].Slots[I];
    EffOvr := P.GetOverallRating * P.GetPositionSuitability(StrToPos(Def.LabelCode));

    SumOvr  := SumOvr + EffOvr;
    SumCond := SumCond + P.Condition;

    case Def.PosGroup of
      0: begin SumGK  := SumGK  + EffOvr; Inc(CntGK);  end;
      1: begin SumDef := SumDef + EffOvr; Inc(CntDef); end;
      2: begin SumMid := SumMid + EffOvr; Inc(CntMid); end;
      3: begin SumAtk := SumAtk + EffOvr; Inc(CntAtk); end;
    end;
  end;

  for I := STARTER_COUNT + 1 to TOTAL_MATCHDAY_SLOTS do
    if GetSlotPlayer(I) <> nil then
      Inc(BenchFilled);

  if StartersFilled > 0 then
  begin
    AvgOvr  := Round(SumOvr / StartersFilled);
    AvgCond := Round(SumCond / StartersFilled);
  end
  else
  begin
    AvgOvr  := 0;
    AvgCond := 0;
  end;

  if UnavailXI > 0 then
    WarnStr := '  |  UNAVAILABLE: ' + IntToStr(UnavailXI)
  else
    WarnStr := '';

  lblSummary.Caption :=
    FClub.Name + '  |  ' + FORMATIONS[FPresetIndex].Name +
    '  |  XI: ' + IntToStr(StartersFilled) + '/11' +
    '  |  Subs: ' + IntToStr(BenchFilled) + '/7' +
    '  |  Eff OVR: ' + IntToStr(AvgOvr) +
    '  |  Cond: ' + IntToStr(AvgCond) + '%' + WarnStr;

  FBarFamiliarity.SetRangeValue(FClub.Tactics.Familiarity, 0, 100);

  lblAtkRating.Caption := 'Attack: ' + SectorAvg(SumAtk, CntAtk);
  lblMidRating.Caption := 'Midfield: ' + SectorAvg(SumMid, CntMid);
  lblDefRating.Caption := 'Defense: ' + SectorAvg(SumDef, CntDef);
  lblGkRating.Caption  := 'Goalkeeper: ' + SectorAvg(SumGK, CntGK);
end;

procedure TFraTactics.NotifyChanged;
begin
  if Assigned(FOnTacticsChanged) then
    FOnTacticsChanged(Self);
end;

procedure TFraTactics.RefreshTactics(AClub: TClub; AState: TGameState);
begin
  FState := ResolveState(AState);
  if AClub <> nil then
    FClub := AClub
  else if FState <> nil then
    FClub := FState.GetUserClub
  else
    FClub := nil;

  SanitizeLineup;

  FSelectedSlot := 0;
  FUpdatingUI   := True;
  try
    if (FClub <> nil) and (FClub.Tactics <> nil) then
    begin
      SetControlsEnabled(True);
      FPresetIndex          := FindFormationIndex(FClub.Tactics.FormationId);
      cbFormation.ItemIndex := FPresetIndex;
      cbMentality.ItemIndex := ClampInt(Ord(FClub.Tactics.Mentality), 0, cbMentality.Items.Count - 1);
      cbPassing.ItemIndex   := ClampInt(Ord(FClub.Tactics.PassingStyle), 0, cbPassing.Items.Count - 1);
      cbPressing.ItemIndex  := ClampInt(Ord(FClub.Tactics.Pressing), 0, cbPressing.Items.Count - 1);
      cbTempo.ItemIndex     := ClampInt(Ord(FClub.Tactics.Tempo), 0, cbTempo.Items.Count - 1);
    end
    else
      SetControlsEnabled(False);
  finally
    FUpdatingUI := False;
  end;

  RebuildSquadList;
  UpdateSummaryAndRatings;
  pbPitch.Invalidate;
  pbBench.Invalidate;
end;

procedure TFraTactics.EnsurePitchBuffers;
var
  W, H, Pad, TargetW, TargetH, LX, TY: Integer;
begin
  W := pbPitch.Width;
  H := pbPitch.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  if (FPitchCache.Width <> W) or (FPitchCache.Height <> H) then
  begin
    FPitchCache.SetSize(W, H);
    FFrameBuffer.SetSize(W, H);

    Pad := 14;
    TargetH := Max(80, H - (Pad * 2));
    TargetW := Min(W - (Pad * 2), Round(TargetH * 0.72));
    if TargetW < 160 then
      TargetW := Max(80, W - (Pad * 2));

    LX := (W - TargetW) div 2;
    TY := (H - TargetH) div 2;
    FPitchRect := Rect(LX, TY, LX + TargetW, TY + TargetH);

    RebuildPitchCache;
  end;
end;

procedure TFraTactics.RebuildPitchCache;
var
  C: TCanvas;
  R: TRect;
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

  // Mowed grass bands
  for I := 0 to 9 do
  begin
    Y1 := R.Top + ((I * H) div 10);
    Y2 := R.Top + (((I + 1) * H) div 10);
    if (I and 1) = 0 then
      C.Brush.Color := CLR_PITCH_GRASS_A
    else
      C.Brush.Color := CLR_PITCH_GRASS_B;
    C.FillRect(Rect(R.Left, Y1, R.Right, Y2));
  end;

  // Pitch markings
  C.Brush.Style := bsClear;
  C.Pen.Style   := psSolid;
  C.Pen.Color   := CLR_PITCH_LINE;
  C.Rectangle(R);
  C.Line(R.Left, MidY, R.Right, MidY);

  CircR := Max(18, Round(W * 0.16));
  C.Ellipse(MidX - CircR, MidY - CircR, MidX + CircR, MidY + CircR);

  PenW := Round(W * 0.56);
  PenH := Round(H * 0.15);
  SixW := Round(W * 0.26);
  SixH := Round(H * 0.055);

  // Top & Bottom Penalty Boxes
  C.Rectangle(MidX - (PenW div 2), R.Top, MidX + (PenW div 2), R.Top + PenH);
  C.Rectangle(MidX - (SixW div 2), R.Top, MidX + (SixW div 2), R.Top + SixH);
  C.Rectangle(MidX - (PenW div 2), R.Bottom - PenH, MidX + (PenW div 2), R.Bottom);
  C.Rectangle(MidX - (SixW div 2), R.Bottom - SixH, MidX + (SixW div 2), R.Bottom);
end;

procedure TFraTactics.PitchNodeToScreen(AX, AY: Single; out SX, SY: Integer);
begin
  SX := FPitchRect.Left + Round(AX * (FPitchRect.Right - FPitchRect.Left));
  SY := FPitchRect.Top  + Round(AY * (FPitchRect.Bottom - FPitchRect.Top));
end;

function TFraTactics.HitTestPitchSlot(AX, AY: Integer): Integer;
var
  I, SX, SY, DX, DY, RadSq: Integer;
begin
  Result := 0;
  RadSq  := Sqr(NODE_RADIUS + 8);
  for I := 1 to STARTER_COUNT do
  begin
    PitchNodeToScreen(FORMATIONS[FPresetIndex].Slots[I].X,
                      FORMATIONS[FPresetIndex].Slots[I].Y, SX, SY);
    DX := AX - SX;
    DY := AY - SY;
    if ((DX * DX) + (DY * DY)) <= RadSq then
      Exit(I);
  end;
end;

function TFraTactics.HitTestBenchSlot(AX, AY: Integer): Integer;
var
  W, SlotW, Idx: Integer;
begin
  Result := 0;
  W := pbBench.Width;
  if (W <= 0) or (AY < 0) or (AY > pbBench.Height) then
    Exit;

  SlotW := W div BENCH_COUNT;
  if SlotW <= 0 then
    Exit;

  Idx := AX div SlotW;
  if (Idx >= 0) and (Idx < BENCH_COUNT) then
    Result := STARTER_COUNT + 1 + Idx;
end;

procedure TFraTactics.pbPitchPaint(Sender: TObject);
var
  C: TCanvas;
  I, SX, SY, BarW, FillW: Integer;
  Def: TFormationSlotDef;
  P: TPlayer;
  IsSelected, OutOfPos, IsUnavail: Boolean;
  FillClr, BorderClr, TxtClr: TColor;
  NodeR, NameR: TRect;
  MainTxt, SubTxt: string;
  TS: TTextStyle;
begin
  if (pbPitch.Width <= 0) or (pbPitch.Height <= 0) then
    Exit;

  EnsurePitchBuffers;
  C := FFrameBuffer.Canvas;
  C.Draw(0, 0, FPitchCache);

  TS := C.TextStyle;
  TS.Alignment   := taCenter;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  for I := 1 to STARTER_COUNT do
  begin
    Def := FORMATIONS[FPresetIndex].Slots[I];
    PitchNodeToScreen(Def.X, Def.Y, SX, SY);
    P := GetSlotPlayer(I);
    IsSelected := (FSelectedSlot = I);
    IsUnavail  := (P <> nil) and (P.IsInjured or (P.SuspensionMatches > 0));

    if P <> nil then
    begin
      OutOfPos := P.GetPositionSuitability(StrToPos(Def.LabelCode)) < 0.85;
      if IsUnavail then
        FillClr := CLR_STATUS_DANGER
      else if Def.PosGroup = 0 then
        FillClr := CLR_ACCENT_GOLD
      else
        FillClr := CLR_ACCENT_INFO;

      MainTxt := IntToStr(P.ShirtNumber);
      if P.IsInjured then
        SubTxt := '[INJ] ' + P.LastName
      else if P.SuspensionMatches > 0 then
        SubTxt := '[SUSP] ' + P.LastName
      else
        SubTxt := P.LastName + ' (' + IntToStr(P.GetOverallRating) + ')';
    end
    else
    begin
      OutOfPos := False;
      FillClr  := CLR_BG_DARKEST;
      MainTxt  := '+';
      SubTxt   := Def.LabelCode;
    end;

    // Selection Halo
    if IsSelected then
    begin
      C.Brush.Style := bsClear;
      C.Pen.Style   := psSolid;
      C.Pen.Width   := 2;
      C.Pen.Color   := CLR_ACCENT_PRIMARY;
      C.Ellipse(SX - NODE_RADIUS - 4, SY - NODE_RADIUS - 4,
                SX + NODE_RADIUS + 5, SY + NODE_RADIUS + 5);
      C.Pen.Width   := 1;
    end;

    // Node Circle
    if IsUnavail then
      BorderClr := CLR_TEXT_PRIMARY
    else if OutOfPos then
      BorderClr := CLR_STATUS_WARNING
    else if P <> nil then
      BorderClr := CLR_TEXT_PRIMARY
    else
      BorderClr := CLR_BORDER_DEFAULT;

    C.Brush.Style := bsSolid;
    C.Brush.Color := FillClr;
    C.Pen.Style   := psSolid;
    C.Pen.Color   := BorderClr;
    C.Ellipse(SX - NODE_RADIUS, SY - NODE_RADIUS,
              SX + NODE_RADIUS + 1, SY + NODE_RADIUS + 1);

    // Shirt Number or '+'
    TxtClr := TStatusColors.GetContrastText(FillClr);
    C.Brush.Style := bsClear;
    C.Font.Name   := UI_FONT_NAME;
    C.Font.Size   := UI_FONT_SM;
    C.Font.Style  := [fsBold];
    C.Font.Color  := TxtClr;
    NodeR := Rect(SX - NODE_RADIUS, SY - NODE_RADIUS,
                  SX + NODE_RADIUS + 1, SY + NODE_RADIUS + 1);
    C.TextRect(NodeR, NodeR.Left, NodeR.Top, MainTxt, TS);

    // Position Tag Above Node
    C.Font.Size  := 7;
    C.Font.Style := [fsBold];
    C.Font.Color := CLR_TEXT_PRIMARY;
    C.TextRect(
      Rect(SX - 24, SY - NODE_RADIUS - 14, SX + 24, SY - NODE_RADIUS - 1),
      SX - 24, SY - NODE_RADIUS - 14, Def.LabelCode, TS
    );

    // Stamina Micro-Bar
    if P <> nil then
    begin
      BarW  := NODE_RADIUS * 2;
      FillW := Round(BarW * (ClampFloat(P.Condition, 0.0, 100.0) * 0.01));
      C.Brush.Style := bsSolid;
      C.Pen.Style   := psClear;
      C.Brush.Color := CLR_BG_DARKEST;
      C.FillRect(Rect(SX - NODE_RADIUS, SY + NODE_RADIUS + 3,
                      SX - NODE_RADIUS + BarW, SY + NODE_RADIUS + 7));
      if FillW > 0 then
      begin
        C.Brush.Color := TStatusColors.ForCondition(P.Condition);
        C.FillRect(Rect(SX - NODE_RADIUS, SY + NODE_RADIUS + 3,
                        SX - NODE_RADIUS + FillW, SY + NODE_RADIUS + 7));
      end;
    end;

    // Name Tag Pill Below Node
    NameR := Rect(SX - 50, SY + NODE_RADIUS + 9, SX + 50, SY + NODE_RADIUS + 25);
    C.Brush.Style := bsSolid;
    C.Brush.Color := CLR_BG_DARKEST;
    C.Pen.Style   := psClear;
    C.RoundRect(NameR.Left, NameR.Top, NameR.Right, NameR.Bottom, 4, 4);

    C.Brush.Style := bsClear;
    C.Font.Size   := 7;
    C.Font.Style  := [fsBold];
    if IsUnavail then
      C.Font.Color := CLR_STATUS_DANGER
    else if P <> nil then
      C.Font.Color := CLR_TEXT_PRIMARY
    else
      C.Font.Color := CLR_TEXT_MUTED;
    C.TextRect(NameR, NameR.Left, NameR.Top, SubTxt, TS);
  end;

  pbPitch.Canvas.Draw(0, 0, FFrameBuffer);
end;

procedure TFraTactics.pbPitchMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  HitSlot: Integer;
begin
  HitSlot := HitTestPitchSlot(X, Y);

  if Button = mbRight then
  begin
    if (HitSlot > 0) and (FClub <> nil) and (FClub.Tactics <> nil) then
    begin
      FClub.Tactics.Slots[HitSlot].PlayerId := 0;
      if FState <> nil then
        FState.MarkDirty;
      RebuildSquadList;
      UpdateSummaryAndRatings;
      pbPitch.Invalidate;
      NotifyChanged;
    end;
    Exit;
  end;

  if Button <> mbLeft then
    Exit;

  if HitSlot = 0 then
  begin
    FSelectedSlot := 0;
    pbPitch.Invalidate;
    pbBench.Invalidate;
    Exit;
  end;

  if (FSelectedSlot > 0) and (FSelectedSlot <> HitSlot) then
  begin
    SwapSlots(FSelectedSlot, HitSlot);
    FSelectedSlot := 0;
  end
  else if FSelectedSlot = HitSlot then
    FSelectedSlot := 0
  else
    FSelectedSlot := HitSlot;

  pbPitch.Invalidate;
  pbBench.Invalidate;
end;

procedure TFraTactics.pbPitchDblClick(Sender: TObject);
var
  Pt: TPoint;
  HitSlot: Integer;
  P: TPlayer;
begin
  Pt := pbPitch.ScreenToClient(Mouse.CursorPos);
  HitSlot := HitTestPitchSlot(Pt.X, Pt.Y);
  P := GetSlotPlayer(HitSlot);
  if (P <> nil) and TFrmPlayerProfile.Execute(P, FClub, FState, Self) then
  begin
    RefreshTactics(FClub, FState);
    NotifyChanged;
  end;
end;

procedure TFraTactics.pbBenchPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, SlotW, I, SlotNum, X1: Integer;
  CardR, TopR, BotR: TRect;
  P: TPlayer;
  IsSel, IsUnavail: Boolean;
  PosPair: TStatusColorPair;
  BadgeTxt: string;
  TS: TTextStyle;
begin
  W := pbBench.Width;
  H := pbBench.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbBench.Canvas;
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_PANEL;
  C.FillRect(Rect(0, 0, W, H));

  SlotW := W div BENCH_COUNT;
  if SlotW < 36 then
    Exit;

  TS := C.TextStyle;
  TS.Alignment   := taCenter;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  for I := 0 to BENCH_COUNT - 1 do
  begin
    SlotNum   := STARTER_COUNT + 1 + I;
    P         := GetSlotPlayer(SlotNum);
    IsSel     := (FSelectedSlot = SlotNum);
    IsUnavail := (P <> nil) and (P.IsInjured or (P.SuspensionMatches > 0));
    X1        := I * SlotW;
    CardR     := Rect(X1 + 3, 2, X1 + SlotW - 3, H - 4);

    C.Brush.Style := bsSolid;
    if IsSel then
      C.Brush.Color := CLR_BG_SELECTED
    else
      C.Brush.Color := CLR_BG_CARD;

    C.Pen.Style := psSolid;
    if IsSel then
      C.Pen.Color := CLR_ACCENT_PRIMARY
    else if IsUnavail then
      C.Pen.Color := CLR_STATUS_DANGER
    else
      C.Pen.Color := CLR_BORDER_SUBTLE;
    C.RoundRect(CardR.Left, CardR.Top, CardR.Right, CardR.Bottom, 6, 6);

    TopR := Rect(CardR.Left + 4, CardR.Top + 4, CardR.Right - 4, CardR.Top + 22);
    BotR := Rect(CardR.Left + 4, CardR.Top + 24, CardR.Right - 4, CardR.Bottom - 4);

    if P <> nil then
    begin
      PosPair := TStatusColors.ForPosition(P.Position);
      C.Font.Name  := UI_FONT_NAME;
      C.Font.Size  := 7;
      C.Font.Style := [fsBold];
      if IsUnavail then
      begin
        if P.IsInjured then
          BadgeTxt := 'INJ'
        else
          BadgeTxt := 'SUSP';
        TUITheme.DrawBadge(C, TopR, BadgeTxt, CLR_STATUS_DANGER, CLR_TEXT_PRIMARY);
      end
      else
        TUITheme.DrawBadge(C, TopR, PosToStr(P.Position) + ' ' + IntToStr(P.GetOverallRating),
          PosPair.Bg, PosPair.Fg);

      C.Brush.Style := bsClear;
      C.Font.Size   := UI_FONT_XS;
      if IsUnavail then
        C.Font.Color := CLR_STATUS_DANGER
      else
        C.Font.Color := CLR_TEXT_PRIMARY;
      C.TextRect(BotR, BotR.Left, BotR.Top, P.LastName, TS);
    end
    else
    begin
      C.Brush.Style := bsClear;
      C.Font.Name   := UI_FONT_NAME;
      C.Font.Size   := UI_FONT_XS;
      C.Font.Style  := [];
      C.Font.Color  := CLR_TEXT_MUTED;
      C.TextRect(CardR, CardR.Left, CardR.Top, 'SUB ' + IntToStr(I + 1), TS);
    end;
  end;
end;

procedure TFraTactics.pbBenchMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  HitSlot: Integer;
begin
  HitSlot := HitTestBenchSlot(X, Y);

  if Button = mbRight then
  begin
    if (HitSlot > 0) and (FClub <> nil) and (FClub.Tactics <> nil) then
    begin
      FClub.Tactics.Slots[HitSlot].PlayerId := 0;
      if FState <> nil then
        FState.MarkDirty;
      RebuildSquadList;
      UpdateSummaryAndRatings;
      pbBench.Invalidate;
      NotifyChanged;
    end;
    Exit;
  end;

  if (Button <> mbLeft) or (HitSlot = 0) then
    Exit;

  if (FSelectedSlot > 0) and (FSelectedSlot <> HitSlot) then
  begin
    SwapSlots(FSelectedSlot, HitSlot);
    FSelectedSlot := 0;
  end
  else if FSelectedSlot = HitSlot then
    FSelectedSlot := 0
  else
    FSelectedSlot := HitSlot;

  pbPitch.Invalidate;
  pbBench.Invalidate;
end;

procedure TFraTactics.pbBenchDblClick(Sender: TObject);
var
  Pt: TPoint;
  HitSlot: Integer;
  P: TPlayer;
begin
  Pt := pbBench.ScreenToClient(Mouse.CursorPos);
  HitSlot := HitTestBenchSlot(Pt.X, Pt.Y);
  P := GetSlotPlayer(HitSlot);
  if (P <> nil) and TFrmPlayerProfile.Execute(P, FClub, FState, Self) then
  begin
    RefreshTactics(FClub, FState);
    NotifyChanged;
  end;
end;

procedure TFraTactics.cbFormationChange(Sender: TObject);
begin
  if FUpdatingUI or (FClub = nil) or (FClub.Tactics = nil) or (cbFormation.ItemIndex < 0) then
    Exit;

  FPresetIndex := ClampInt(cbFormation.ItemIndex, 0, FORMATION_COUNT - 1);
  if not SameText(FClub.Tactics.FormationId, FORMATIONS[FPresetIndex].Name) then
  begin
    FClub.Tactics.FormationId := FORMATIONS[FPresetIndex].Name;
    // Match TClubTactics.ApplyFormationDefaults familiarity penalty (-8)
    FClub.Tactics.AdjustFamiliarity(-8);
    if FState <> nil then
      FState.MarkDirty;
  end;

  UpdateSummaryAndRatings;
  pbPitch.Invalidate;
  NotifyChanged;
end;

procedure TFraTactics.cbStyleChange(Sender: TObject);
begin
  if FUpdatingUI or (FClub = nil) or (FClub.Tactics = nil) then
    Exit;

  if cbMentality.ItemIndex >= 0 then
    FClub.Tactics.Mentality := TTacticMentality(
      ClampInt(cbMentality.ItemIndex, Ord(Low(TTacticMentality)), Ord(High(TTacticMentality)))
    );
  if cbPassing.ItemIndex >= 0 then
    FClub.Tactics.PassingStyle := TTacticPassing(
      ClampInt(cbPassing.ItemIndex, Ord(Low(TTacticPassing)), Ord(High(TTacticPassing)))
    );
  if cbPressing.ItemIndex >= 0 then
    FClub.Tactics.Pressing := TTacticPressing(
      ClampInt(cbPressing.ItemIndex, Ord(Low(TTacticPressing)), Ord(High(TTacticPressing)))
    );
  if cbTempo.ItemIndex >= 0 then
    FClub.Tactics.Tempo := TTacticTempo(
      ClampInt(cbTempo.ItemIndex, Ord(Low(TTacticTempo)), Ord(High(TTacticTempo)))
    );

  if FState <> nil then
    FState.MarkDirty;
  NotifyChanged;
end;

procedure TFraTactics.btnAutoPickClick(Sender: TObject);
begin
  AutoPickBestXI;
end;

procedure TFraTactics.btnClearXIClick(Sender: TObject);
begin
  if TFrmConfirmDialog.Confirm(
    'Clear Lineup',
    'Remove all players from the Starting XI and Bench?',
    'Clear', Self
  ) then
    ClearLineup;
end;

procedure TFraTactics.cbPosFilterChange(Sender: TObject);
begin
  RebuildSquadList;
end;

procedure TFraTactics.edtSearchChange(Sender: TObject);
begin
  RebuildSquadList;
end;

procedure TFraTactics.lstSquadDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  P: TPlayer;
  SlotNum: Integer;
  BgClr: TColor;
  PosPair: TStatusColorPair;
  SlotR, PosR, NameR, OvrR, CondR: TRect;
  SlotTxt: string;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FSquadCount) then
    Exit;

  P := FSquadVisible[Index];
  if P = nil then
    Exit;

  C := lstSquad.Canvas;
  if odSelected in State then
    BgClr := CLR_BG_SELECTED
  else if (Index and 1) = 1 then
    BgClr := CLR_BG_ROW_ALT
  else
    BgClr := CLR_BG_PANEL;

  C.Brush.Style := bsSolid;
  C.Brush.Color := BgClr;
  C.FillRect(ARect);

  C.Pen.Style := psSolid;
  C.Pen.Color := CLR_BORDER_SUBTLE;
  C.Line(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1);

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  // 1. Assignment Pill (XI / SUB)
  SlotNum := FindPlayerSlot(P.Id);
  SlotR   := Rect(ARect.Left + 6, ARect.Top + 7, ARect.Left + 38, ARect.Bottom - 8);
  C.Font.Name  := UI_FONT_NAME;
  C.Font.Size  := 7;
  C.Font.Style := [fsBold];
  if (SlotNum >= 1) and (SlotNum <= STARTER_COUNT) then
  begin
    SlotTxt := 'XI';
    TUITheme.DrawBadge(C, SlotR, SlotTxt, CLR_ACCENT_PRIMARY, CLR_TEXT_INVERSE);
  end
  else if SlotNum > STARTER_COUNT then
  begin
    SlotTxt := 'SUB';
    TUITheme.DrawBadge(C, SlotR, SlotTxt, CLR_ACCENT_INFO, CLR_TEXT_PRIMARY);
  end;

  // 2. Position Badge
  PosR := Rect(ARect.Left + 44, ARect.Top + 7, ARect.Left + 80, ARect.Bottom - 8);
  PosPair := TStatusColors.ForPosition(P.Position);
  TUITheme.DrawBadge(C, PosR, PosToStr(P.Position), PosPair.Bg, PosPair.Fg);

  // 3. Condition / Availability (Right)
  CondR := Rect(ARect.Right - 46, ARect.Top, ARect.Right - 6, ARect.Bottom);
  C.Brush.Style := bsClear;
  C.Font.Size   := UI_FONT_XS;
  C.Font.Style  := [fsBold];
  TS.Alignment  := taRightJustify;
  if P.IsInjured then
  begin
    C.Font.Color := CLR_STATUS_DANGER;
    C.TextRect(CondR, CondR.Left, CondR.Top, 'INJ', TS);
  end
  else if P.SuspensionMatches > 0 then
  begin
    C.Font.Color := CLR_CARD_RED;
    C.TextRect(CondR, CondR.Left, CondR.Top, 'SUSP', TS);
  end
  else
  begin
    C.Font.Color := TStatusColors.ForCondition(P.Condition);
    C.TextRect(CondR, CondR.Left, CondR.Top, IntToStr(Round(P.Condition)) + '%', TS);
  end;

  // 4. Overall Rating
  OvrR := Rect(CondR.Left - 32, ARect.Top, CondR.Left - 4, ARect.Bottom);
  C.Font.Size  := UI_FONT_SM;
  C.Font.Color := TStatusColors.ForOverall(P.GetOverallRating);
  C.TextRect(OvrR, OvrR.Left, OvrR.Top, IntToStr(P.GetOverallRating), TS);

  // 5. Player Name
  NameR := Rect(PosR.Right + 8, ARect.Top, OvrR.Left - 4, ARect.Bottom);
  C.Font.Size := UI_FONT_SM;
  if P.IsInjured or (P.SuspensionMatches > 0) then
  begin
    C.Font.Style := [];
    C.Font.Color := CLR_TEXT_MUTED;
  end
  else
  begin
    C.Font.Style := [fsBold];
    C.Font.Color := CLR_TEXT_PRIMARY;
  end;
  TS.Alignment := taLeftJustify;
  C.TextRect(NameR, NameR.Left, NameR.Top, P.GetFullName, TS);
end;

procedure TFraTactics.lstSquadClick(Sender: TObject);
var
  Idx: Integer;
begin
  if FSelectedSlot <= 0 then
    Exit;

  Idx := lstSquad.ItemIndex;
  if (Idx >= 0) and (Idx < FSquadCount) then
  begin
    AssignPlayerToSlot(FSelectedSlot, FSquadVisible[Idx]);
    FSelectedSlot := 0;
  end;
end;

procedure TFraTactics.lstSquadDblClick(Sender: TObject);
var
  Idx: Integer;
begin
  Idx := lstSquad.ItemIndex;
  if (Idx >= 0) and (Idx < FSquadCount) then
    if TFrmPlayerProfile.Execute(FSquadVisible[Idx], FClub, FState, Self) then
    begin
      RefreshTactics(FClub, FState);
      NotifyChanged;
    end;
end;

end.
