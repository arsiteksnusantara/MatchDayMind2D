unit uFrmMain;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, Dialogs, ExtCtrls,
  StdCtrls, LCLType, Menus, ComCtrls, Math, uConfigManager, uDBConnection,
  uAppConstants, uGameTypes, uAudioManager,
  uModelPlayer, uModelClub, uModelLeague, uModelFixture, uModelInbox,
  uGameState, uSaveLoadManager,uCtrlCyberButton,
  uCalendarEngine, uLeagueTableEngine, uBoardEngine,
  uTransferEngine, uInboxGenerator,
  uUITheme, uStatusColors, uFormatHelpers, uAssetManager,
  uCtrlSidebarButton, uCtrlSquadGrid, uCtrlProgressBar, uCtrlFormBadges,
  uFrmConfirmDialog, uFrmPlayerProfile, uFrmStartCareer, uFrmDataEditor,
  uFraInbox, uFraTactics, uFraMatchday, uFraTraining,
  uFraTransfers, uFraFinanceBoard, uFraHistory;

type
  { Top-level navigation views hosted inside TFrmMain }
  TMainNavView = (
    mnvDashboard,
    mnvInbox,
    mnvSquad,
    mnvTactics,
    mnvLeague,
    mnvTraining,
    mnvTransfers,
    mnvFinance,
    mnvHistory,
    mnvMatchday
  );

  { Main Application Shell & Career Orchestrator Form for LCL/Win32.
    Uses lazy frame instantiation, zero-HWND custom sidebar buttons, owner-drawn
    league standings, and a single-pass HUD refresh pipeline. }

  { TFrmMain }

  TFrmMain = class(TForm)
    MainMenu1: TMainMenu;
    MenuItem1: TMenuItem;
    MenuItem2: TMenuItem;
    MenuItem3: TMenuItem;
    mnAbout: TMenuItem;
    mnHelp: TMenuItem;
    mnTerminate: TMenuItem;
    pnlSidebar: TPanel;
    pnlBrand: TPanel;
    lblAppTitle: TLabel;
    lblAppSeason: TLabel;
    pnlNavList: TPanel;
    pnlSideFooter: TPanel;
    btnDataEditor: TButton;
    btnSaveGame: TButton;
    btnCareerMenu: TButton;
    pnlWorkspace: TPanel;
    pnlTopBar: TPanel;
    pbTopClubLogo: TPaintBox;
    lblClubHeader: TLabel;
    lblManagerHeader: TLabel;
    lblDateVal: TLabel;
    lblWindowVal: TLabel;
    lblCashBadge: TLabel;
    btnContinue: TButton;
    pnlContent: TPanel;
    pnlDashboard: TPanel;
    pnlDashTopRow: TPanel;
    pnlNextMatchCard: TPanel;
    pbNextOppLogo: TPaintBox;
    lblNextMatchHdr: TLabel;
    lblNextOpponent: TLabel;
    lblNextVenueDate: TLabel;
    lblNextCountdown: TLabel;
    btnDashPlayMatch: TButton;
    pnlClubPulseCard: TPanel;
    lblPulseHdr: TLabel;
    lblPulseRank: TLabel;
    lblPulseTarget: TLabel;
    lblPulseFormCap: TLabel;
    pnlDashFormHost: TPanel;
    lblPulseConfCap: TLabel;
    pnlDashConfHost: TPanel;
    pnlDashBottomRow: TPanel;
    pnlMiniTableCard: TPanel;
    lblMiniTableHdr: TLabel;
    pbMiniTableHdr: TPaintBox;
    lstMiniTable: TListBox;
    pnlDashFinanceCard: TPanel;
    lblDashFinHdr: TLabel;
    lblDashCash: TLabel;
    lblDashTransfer: TLabel;
    lblDashWage: TLabel;
    lblDashUnread: TLabel;
    btnDashInbox: TButton;
    btnDashTactics: TButton;
    pnlSquadView: TPanel;
    pnlSquadToolbar: TPanel;
    lblSquadTitle: TLabel;
    cbSquadScope: TComboBox;
    cbSquadPos: TComboBox;
    edtSquadSearch: TEdit;
    pnlSquadGridHost: TPanel;
    pnlLeagueView: TPanel;
    pnlLeagueToolbar: TPanel;
    lblLeagueTitle: TLabel;
    cbLeagueSelect: TComboBox;
    pnlLeagueColHdr: TPanel;
    pbLeagueColHdr: TPaintBox;
    lstLeagueTable: TListBox;
    Separator1: TMenuItem;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure btnContinueClick(Sender: TObject);
    procedure btnDataEditorClick(Sender: TObject);
    procedure btnSaveGameClick(Sender: TObject);
    procedure btnCareerMenuClick(Sender: TObject);
    procedure btnDashPlayMatchClick(Sender: TObject);
    procedure btnDashInboxClick(Sender: TObject);
    procedure btnDashTacticsClick(Sender: TObject);
    procedure cbSquadFilterChange(Sender: TObject);
    procedure edtSquadSearchChange(Sender: TObject);
    procedure cbLeagueSelectChange(Sender: TObject);
    procedure pbTopClubLogoPaint(Sender: TObject);
    procedure pbNextOppLogoPaint(Sender: TObject);
    procedure pbMiniTableHdrPaint(Sender: TObject);
    procedure lstMiniTableDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure pbLeagueColHdrPaint(Sender: TObject);
    procedure lstLeagueTableDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
  private
    FState: TGameState;
    FActiveView: TMainNavView;
    FInMatchday: Boolean;
    FStartupChecked: Boolean;
    FUpdatingUI: Boolean;

    // Cached opponent logo metadata for Dashboard paint (zero lookup per frame)
    FNextOppClubId: Integer;
    FNextOppShort: string;

    // Runtime sidebar navigation buttons (zero LFM custom control dependency)
    FNavButtons: array[mnvDashboard..mnvHistory] of TCtrlSidebarButton;

    // Runtime custom controls
    FSquadGrid: TCtrlSquadGrid;
    FDashFormBadges: TCtrlFormBadges;
    FDashConfBar: TCtrlProgressBar;

    // Lazy-instantiated domain frames
    FFraInbox: TFraInbox;
    FFraTactics: TFraTactics;
    FFraMatchday: TFraMatchday;
    FFraTraining: TFraTraining;
    FFraTransfers: TFraTransfers;
    FFraFinanceBoard: TFraFinanceBoard;
    FFraHistory: TFraHistory;

    // Cached league IDs for League Table selector
    FLeagueIds: array of Integer;
    FActiveLeague: TLeague;

    procedure CreateSidebarButtons;
    procedure CreateRuntimeControls;
    procedure ApplyThemeLayout;
    procedure PopulateStaticDropdowns;

    procedure NavButtonClick(Sender: TObject);
    procedure SquadPlayerDblClick(Sender: TObject; APlayer: TPlayer);
    procedure HandleChildDataChanged(Sender: TObject);
    procedure HandleInboxUnreadChanged(Sender: TObject);
    procedure HandleInboxNavigate(Sender: TObject; AActionType: TInboxActionType;
      ARefId: Integer);
    procedure HandleMatchCompleted(Sender: TObject; AFixture: TFixture;
      const ABoardReport: TBoardEvaluationReport);

    procedure SetNavigationLocked(ALocked: Boolean);
    procedure HideAllContentViews;
    procedure SwitchView(AView: TMainNavView);

    procedure RefreshTopHUD;
    procedure RefreshUnreadBadge;
    procedure RefreshDashboard;
    procedure RefreshSquadView;
    procedure RefreshLeagueView;
    procedure RefreshActiveView;
    procedure PopulateLeagueDropdown;

    function GetUnreadInboxCount: Integer;
    function FindUserMatchToday: TFixture;
    procedure LaunchMatchday(AFixture: TFixture);
    procedure OpenCareerWizard(AAllowCancel: Boolean);
    function SaveCurrentCareer(AShowConfirm: Boolean): Boolean;
    procedure DrawStandingsRow(ACanvas: TCanvas; ALeague: TLeague;
      AIndex: Integer; const ARect: TRect; ASelected, ACompact: Boolean);
  public
    destructor Destroy; override;
  end;

var
  FrmMain: TFrmMain;

implementation

{$R *.lfm}

const
  NAV_CAPTIONS: array[mnvDashboard..mnvHistory] of string = (
    'Dashboard',
    'Inbox',
    'Squad',
    'Tactics',
    'League Table',
    'Training',
    'Transfers',
    'Finance & Board',
    'History'
  );

  NAV_GLYPHS: array[mnvDashboard..mnvHistory] of string = (
    'H', 'M', 'S', 'T', 'L', 'W', '$', 'B', 'R'
  );

{ TFrmMain }

destructor TFrmMain.Destroy;
begin
  inherited Destroy;
end;

procedure TFrmMain.FormCreate(Sender: TObject);
begin
  FState          := GameState;
  FActiveView     := mnvDashboard;
  FInMatchday     := False;
  FStartupChecked := False;
  FUpdatingUI     := False;
  FActiveLeague   := nil;
  FNextOppClubId  := 0;
  FNextOppShort   := '';

  FFraInbox        := nil;
  FFraTactics      := nil;
  FFraMatchday     := nil;
  FFraTraining     := nil;
  FFraTransfers    := nil;
  FFraFinanceBoard := nil;
  FFraHistory      := nil;

  CreateSidebarButtons;
  CreateRuntimeControls;
  PopulateStaticDropdowns;
  ApplyThemeLayout;

  SwitchView(mnvDashboard);
end;

procedure TFrmMain.FormShow(Sender: TObject);
begin
  if FStartupChecked then
    Exit;

  FStartupChecked := True;
  if (FState = nil) or (not FState.IsCareerLoaded) then
    OpenCareerWizard(False)
  else
  begin
    RefreshTopHUD;
    RefreshActiveView;
  end;
end;

procedure TFrmMain.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := True;
  if FInMatchday and (FFraMatchday <> nil) and (not FFraMatchday.IsMatchFinished) then
  begin
    CanClose := TFrmConfirmDialog.ConfirmDanger(
      'Match In Progress',
      'A live match is currently in progress. Exit without completing the match?',
      'Exit Anyway', Self
    );
    Exit;
  end;

  if (FState <> nil) and FState.IsCareerLoaded and FState.IsDirty then
  begin
    if TFrmConfirmDialog.Confirm(
      'Unsaved Progress',
      'You have unsaved career changes. Save before exiting?',
      'Save & Exit', Self
    ) then
      SaveCurrentCareer(False);
  end;
end;

procedure TFrmMain.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (Shift = [ssCtrl]) and (Key = VK_S) then
  begin
    Key := 0;
    if not FInMatchday then
      SaveCurrentCareer(True);
    Exit;
  end;

  if (Shift = [ssCtrl]) and (Key = VK_E) then
  begin
    Key := 0;
    if not FInMatchday then
      btnDataEditorClick(Self);
    Exit;
  end;

  if (Shift = []) and (Key = VK_SPACE) and (not FInMatchday) then
  begin
    if (ActiveControl is TCustomEdit) or (ActiveControl is TCustomComboBox) then
      Exit;
    Key := 0;
    btnContinueClick(Self);
  end;
end;

procedure TFrmMain.CreateSidebarButtons;
var
  V: TMainNavView;
  Btn: TCtrlSidebarButton;
  YPos: Integer;
begin
  YPos := 8;
  for V := mnvDashboard to mnvHistory do
  begin
    Btn := TCtrlSidebarButton.Create(Self);
    Btn.Parent      := pnlNavList;
    Btn.Left        := 8;
    Btn.Top         := YPos;
    Btn.Width       := pnlNavList.ClientWidth - 16;
    Btn.Height      := 38;
    Btn.Anchors     := [akTop, akLeft, akRight];
    Btn.Caption     := NAV_CAPTIONS[V];
    Btn.IconGlyph   := NAV_GLYPHS[V];
    Btn.GroupIndex  := 1;
    Btn.Tag         := Ord(V);
    Btn.Active      := V = mnvDashboard;
    Btn.OnClick     := @NavButtonClick;
    FNavButtons[V]  := Btn;
    Inc(YPos, 42);
  end;
end;

procedure TFrmMain.CreateRuntimeControls;
begin
  FSquadGrid := TCtrlSquadGrid.Create(Self);
  FSquadGrid.Parent              := pnlSquadGridHost;
  FSquadGrid.Align               := alClient;
  FSquadGrid.OnPlayerDoubleClick := @SquadPlayerDblClick;

  FDashFormBadges := TCtrlFormBadges.Create(Self);
  FDashFormBadges.Parent         := pnlDashFormHost;
  FDashFormBadges.Align          := alClient;
  FDashFormBadges.MaxBadges      := 5;
  FDashFormBadges.BadgeSize      := 22;
  FDashFormBadges.BadgeSpacing   := 5;
  FDashFormBadges.ShowEmptySlots := True;

  FDashConfBar := TCtrlProgressBar.Create(Self);
  FDashConfBar.Parent       := pnlDashConfHost;
  FDashConfBar.Align        := alClient;
  FDashConfBar.ColorMode    := pbcConfidence;
  FDashConfBar.ShowText     := True;
  FDashConfBar.CornerRadius := 4;
end;

procedure TFrmMain.PopulateStaticDropdowns;
begin
  FUpdatingUI := True;
  try
    cbSquadScope.Items.Clear;
    cbSquadScope.Items.Add('All Squad');
    cbSquadScope.Items.Add('Senior Only');
    cbSquadScope.Items.Add('Academy Only');
    cbSquadScope.ItemIndex := 0;

    cbSquadPos.Items.Clear;
    cbSquadPos.Items.Add('All Positions');
    cbSquadPos.Items.Add('GK');
    cbSquadPos.Items.Add('DEF');
    cbSquadPos.Items.Add('MID');
    cbSquadPos.Items.Add('FWD');
    cbSquadPos.ItemIndex := 0;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFrmMain.ApplyThemeLayout;
  procedure StyleCombo(ACB: TComboBox);
  begin
    ACB.Color      := CLR_BG_DARKEST;
    ACB.Font.Name  := UI_FONT_NAME;
    ACB.Font.Size  := UI_FONT_SM;
    ACB.Font.Color := CLR_TEXT_PRIMARY;
  end;

  procedure StyleList(AList: TListBox; AItemH: Integer);
  begin
    AList.DoubleBuffered := True;
    AList.Color          := CLR_BG_PANEL;
    AList.BorderStyle    := bsNone;
    AList.Style          := lbOwnerDrawFixed;
    AList.ItemHeight     := AItemH;
    AList.Font.Name      := UI_FONT_NAME;
    AList.Font.Size      := UI_FONT_SM;
    AList.Font.Color     := CLR_TEXT_PRIMARY;
  end;
begin
  TUITheme.ApplyFormTheme(Self);

  TUITheme.ApplyPanelTheme(pnlSidebar, False);
  pnlSidebar.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlBrand, False);
  pnlBrand.Color := CLR_BG_DARKEST;
  TUITheme.ApplyPanelTheme(pnlNavList, False);
  pnlNavList.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlSideFooter, False);
  pnlSideFooter.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlWorkspace, False);
  pnlWorkspace.Color := CLR_BG_MAIN;
  TUITheme.ApplyPanelTheme(pnlTopBar, False);
  pnlTopBar.Color := CLR_BG_DARKEST;
  TUITheme.ApplyPanelTheme(pnlContent, False);
  pnlContent.Color := CLR_BG_MAIN;

  // Dashboard
  TUITheme.ApplyPanelTheme(pnlDashboard, False);
  pnlDashboard.Color := CLR_BG_MAIN;
  TUITheme.ApplyPanelTheme(pnlDashTopRow, False);
  pnlDashTopRow.Color := CLR_BG_MAIN;
  TUITheme.ApplyPanelTheme(pnlDashBottomRow, False);
  pnlDashBottomRow.Color := CLR_BG_MAIN;
  TUITheme.ApplyPanelTheme(pnlNextMatchCard, True);
  TUITheme.ApplyPanelTheme(pnlClubPulseCard, True);
  TUITheme.ApplyPanelTheme(pnlDashFormHost, True);
  TUITheme.ApplyPanelTheme(pnlDashConfHost, True);
  TUITheme.ApplyPanelTheme(pnlMiniTableCard, True);
  TUITheme.ApplyPanelTheme(pnlDashFinanceCard, True);

  // Squad & League
  TUITheme.ApplyPanelTheme(pnlSquadView, False);
  pnlSquadView.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlSquadToolbar, False);
  pnlSquadToolbar.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlSquadGridHost, False);
  pnlSquadGridHost.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlLeagueView, False);
  pnlLeagueView.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlLeagueToolbar, False);
  pnlLeagueToolbar.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlLeagueColHdr, False);
  pnlLeagueColHdr.Color := CLR_BG_DARKEST;

  // Labels
  TUITheme.ApplyLabelTheme(lblAppTitle, UI_FONT_LG, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblAppSeason, UI_FONT_XS, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyLabelTheme(lblClubHeader, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblManagerHeader, UI_FONT_XS, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblDateVal, UI_FONT_MD, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblWindowVal, UI_FONT_XS, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblCashBadge, UI_FONT_MD, CLR_STATUS_SUCCESS, True);

  TUITheme.ApplyLabelTheme(lblNextMatchHdr, UI_FONT_XS, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblNextOpponent, UI_FONT_XL, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblNextVenueDate, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblNextCountdown, UI_FONT_SM, CLR_ACCENT_GOLD, True);

  TUITheme.ApplyLabelTheme(lblPulseHdr, UI_FONT_XS, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblPulseRank, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblPulseTarget, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblPulseFormCap, UI_FONT_XS, CLR_TEXT_MUTED, True);
  TUITheme.ApplyLabelTheme(lblPulseConfCap, UI_FONT_XS, CLR_TEXT_MUTED, True);

  TUITheme.ApplyLabelTheme(lblMiniTableHdr, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblDashFinHdr, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblDashCash, UI_FONT_MD, CLR_STATUS_SUCCESS, True);
  TUITheme.ApplyLabelTheme(lblDashTransfer, UI_FONT_SM, CLR_ACCENT_INFO, True);
  TUITheme.ApplyLabelTheme(lblDashWage, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblDashUnread, UI_FONT_SM, CLR_STATUS_WARNING, True);

  TUITheme.ApplyLabelTheme(lblSquadTitle, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblLeagueTitle, UI_FONT_LG, CLR_TEXT_PRIMARY, True);

  StyleCombo(cbSquadScope);
  StyleCombo(cbSquadPos);
  StyleCombo(cbLeagueSelect);
  TUITheme.ApplyEditTheme(edtSquadSearch);

  StyleList(lstMiniTable, 28);
  StyleList(lstLeagueTable, 34);
   TCyberButtonStyler.ApplyTo(Self);
end;

procedure TFrmMain.SetNavigationLocked(ALocked: Boolean);
var
  V: TMainNavView;
begin
  FInMatchday := ALocked;
  for V := mnvDashboard to mnvHistory do
    if FNavButtons[V] <> nil then
      FNavButtons[V].Enabled := not ALocked;

  btnDataEditor.Enabled := not ALocked;
  btnSaveGame.Enabled   := not ALocked;
  btnCareerMenu.Enabled := not ALocked;
  btnContinue.Enabled   := not ALocked;
end;

procedure TFrmMain.HideAllContentViews;
begin
  pnlDashboard.Visible  := False;
  pnlSquadView.Visible  := False;
  pnlLeagueView.Visible := False;

  if FFraInbox <> nil then        FFraInbox.Visible := False;
  if FFraTactics <> nil then      FFraTactics.Visible := False;
  if FFraMatchday <> nil then     FFraMatchday.Visible := False;
  if FFraTraining <> nil then     FFraTraining.Visible := False;
  if FFraTransfers <> nil then    FFraTransfers.Visible := False;
  if FFraFinanceBoard <> nil then FFraFinanceBoard.Visible := False;
  if FFraHistory <> nil then      FFraHistory.Visible := False;
end;

procedure TFrmMain.SwitchView(AView: TMainNavView);
begin
  if FInMatchday and (AView <> mnvMatchday) then
    Exit;

  FActiveView := AView;
  HideAllContentViews;

  if (AView >= mnvDashboard) and (AView <= mnvHistory) and
     (FNavButtons[AView] <> nil) then
    FNavButtons[AView].Active := True;

  case AView of
    mnvDashboard:
      begin
        pnlDashboard.Visible := True;
        pnlDashboard.BringToFront;
        RefreshDashboard;
      end;

    mnvInbox:
      begin
        if FFraInbox = nil then
        begin
          FFraInbox := TFraInbox.Create(Self);
          FFraInbox.Parent               := pnlContent;
          FFraInbox.Align                := alClient;
          FFraInbox.OnUnreadCountChanged := @HandleInboxUnreadChanged;
          FFraInbox.OnNavigateRequest    := @HandleInboxNavigate;
        end;
        FFraInbox.Visible := True;
        FFraInbox.BringToFront;
        FFraInbox.RefreshInbox(FState);
      end;

    mnvSquad:
      begin
        pnlSquadView.Visible := True;
        pnlSquadView.BringToFront;
        RefreshSquadView;
      end;

    mnvTactics:
      begin
        if FFraTactics = nil then
        begin
          FFraTactics := TFraTactics.Create(Self);
          FFraTactics.Parent           := pnlContent;
          FFraTactics.Align            := alClient;
          FFraTactics.OnTacticsChanged := @HandleChildDataChanged;
        end;
        FFraTactics.Visible := True;
        FFraTactics.BringToFront;
        FFraTactics.RefreshTactics(nil, FState);
      end;

    mnvLeague:
      begin
        pnlLeagueView.Visible := True;
        pnlLeagueView.BringToFront;
        RefreshLeagueView;
      end;

    mnvTraining:
      begin
        if FFraTraining = nil then
        begin
          FFraTraining := TFraTraining.Create(Self);
          FFraTraining.Parent            := pnlContent;
          FFraTraining.Align             := alClient;
          FFraTraining.OnTrainingChanged := @HandleChildDataChanged;
        end;
        FFraTraining.Visible := True;
        FFraTraining.BringToFront;
        FFraTraining.RefreshTraining(nil, FState);
      end;

    mnvTransfers:
      begin
        if FFraTransfers = nil then
        begin
          FFraTransfers := TFraTransfers.Create(Self);
          FFraTransfers.Parent             := pnlContent;
          FFraTransfers.Align              := alClient;
          FFraTransfers.OnTransfersChanged := @HandleChildDataChanged;
        end;
        FFraTransfers.Visible := True;
        FFraTransfers.BringToFront;
        FFraTransfers.RefreshTransfers(nil, FState);
      end;

    mnvFinance:
      begin
        if FFraFinanceBoard = nil then
        begin
          FFraFinanceBoard := TFraFinanceBoard.Create(Self);
          FFraFinanceBoard.Parent                := pnlContent;
          FFraFinanceBoard.Align                 := alClient;
          FFraFinanceBoard.OnFinanceBoardChanged := @HandleChildDataChanged;
        end;
        FFraFinanceBoard.Visible := True;
        FFraFinanceBoard.BringToFront;
        FFraFinanceBoard.RefreshFinanceBoard(nil, FState);
      end;

    mnvHistory:
      begin
        if FFraHistory = nil then
        begin
          FFraHistory := TFraHistory.Create(Self);
          FFraHistory.Parent := pnlContent;
          FFraHistory.Align  := alClient;
        end;
        FFraHistory.Visible := True;
        FFraHistory.BringToFront;
        FFraHistory.RefreshHistory(nil, FState);
      end;

    mnvMatchday:
      begin
        if FFraMatchday = nil then
        begin
          FFraMatchday := TFraMatchday.Create(Self);
          FFraMatchday.Parent           := pnlContent;
          FFraMatchday.Align            := alClient;
          FFraMatchday.OnMatchCompleted := @HandleMatchCompleted;
        end;
        FFraMatchday.Visible := True;
        FFraMatchday.BringToFront;
      end;
  end;
end;

function TFrmMain.GetUnreadInboxCount: Integer;
var
  I: Integer;
  M: TInboxMessage;
begin
  Result := 0;
  if (FState = nil) or (FState.UserClubId <= 0) then
    Exit;

  for I := 0 to FState.InboxMessages.Count - 1 do
  begin
    M := FState.InboxMessages[I];
    if (M <> nil) and (M.ClubId = FState.UserClubId) and (not M.IsRead) then
      Inc(Result);
  end;
end;

procedure TFrmMain.RefreshUnreadBadge;
var
  UnreadCnt: Integer;
begin
  UnreadCnt := GetUnreadInboxCount;
  if FNavButtons[mnvInbox] <> nil then
    FNavButtons[mnvInbox].BadgeCount := UnreadCnt;
  lblDashUnread.Caption := 'Unread Messages: ' + IntToStr(UnreadCnt);
end;

function TFrmMain.FindUserMatchToday: TFixture;
var
  NextF: TFixture;
begin
  Result := nil;
  if (FState = nil) or (not FState.IsCareerLoaded) then
    Exit;

  NextF := TCalendarEngine.FindNextUserFixture(FState);
  if (NextF <> nil) and (NextF.MatchDate = FState.GetCurrentDateISO) then
    Result := NextF;
end;

procedure TFrmMain.RefreshTopHUD;
var
  UserClub: TClub;
  L: TLeague;
  Rank: Byte;
  TodayMatch: TFixture;
  WinOpen: Boolean;
begin
  if (FState = nil) or (not FState.IsCareerLoaded) then
  begin
    lblAppSeason.Caption     := 'No Career Active';
    lblClubHeader.Caption    := 'MATCHDAY MIND 2D';
    lblManagerHeader.Caption := '';
    lblDateVal.Caption       := '-';
    lblWindowVal.Caption     := '';
    lblCashBadge.Caption     := '$0';
    btnContinue.Enabled      := False;
    pbTopClubLogo.Invalidate;
    Exit;
  end;

  UserClub := FState.GetUserClub;
  lblAppSeason.Caption := 'Season ' + TFormatHelpers.FormatSeasonSpan(FState.SeasonYear);
  lblDateVal.Caption   := TFormatHelpers.FormatDateWithDay(FState.CurrentDate);

  WinOpen := TTransferEngine.IsTransferWindowOpen(FState.CurrentDate);
  if WinOpen then
  begin
    lblWindowVal.Caption    := TTransferEngine.GetTransferWindowName(FState.CurrentDate) + ' Open';
    lblWindowVal.Font.Color := CLR_STATUS_SUCCESS;
  end
  else
  begin
    lblWindowVal.Caption    := 'Transfer Window Closed';
    lblWindowVal.Font.Color := CLR_TEXT_MUTED;
  end;

  if UserClub <> nil then
  begin
    L := FState.FindLeagueById(UserClub.LeagueId);
    if L <> nil then
    begin
      Rank := TLeagueTableEngine.GetClubRank(L, UserClub.Id);
      lblClubHeader.Caption := UserClub.Name + '  (' +
        TFormatHelpers.FormatOrdinal(Rank) + ' - ' + L.Name + ')';
    end
    else
      lblClubHeader.Caption := UserClub.Name;

    lblManagerHeader.Caption :=
      'Manager: ' + FState.ManagerName + '  |  Board: ' +
      IntToStr(FState.BoardConfidence) + '% (' +
      TBoardEngine.GetBoardStatusText(FState.BoardStatus) + ')';

    lblCashBadge.Caption    := 'Cash: ' + TFormatHelpers.FormatMoneyCompact(UserClub.CashBalance);
    lblCashBadge.Font.Color := TStatusColors.ForCashFlow(UserClub.CashBalance);
  end;

  TodayMatch := FindUserMatchToday;
  btnContinue.Enabled := not FInMatchday;
  if TodayMatch <> nil then
    btnContinue.Caption := 'Play Matchday ->'
  else
    btnContinue.Caption := 'Continue ->';

  pbTopClubLogo.Invalidate;
  RefreshUnreadBadge;
end;

procedure TFrmMain.RefreshDashboard;
var
  UserClub, OppClub: TClub;
  L: TLeague;
  NextF: TFixture;
  Rank: Byte;
  DaysLeft, I: Integer;
  OppName, VenueStr: string;
begin
  if (FState = nil) or (not FState.IsCareerLoaded) then
    Exit;

  UserClub := FState.GetUserClub;
  if UserClub = nil then
    Exit;

  // 1. Next Match Card
  NextF := TCalendarEngine.FindNextUserFixture(FState);
  if NextF <> nil then
  begin
    if NextF.HomeClubId = UserClub.Id then
    begin
      OppClub  := FState.FindClubById(NextF.AwayClubId);
      VenueStr := 'HOME (' + UserClub.StadiumName + ')';
      if OppClub <> nil then OppName := OppClub.Name else OppName := NextF.AwayClubName;
    end
    else
    begin
      OppClub  := FState.FindClubById(NextF.HomeClubId);
      if OppClub <> nil then
      begin
        OppName  := OppClub.Name;
        VenueStr := 'AWAY (' + OppClub.StadiumName + ')';
      end
      else
      begin
        OppName  := NextF.HomeClubName;
        VenueStr := 'AWAY';
      end;
    end;

    if OppClub <> nil then
    begin
      FNextOppClubId := OppClub.Id;
      FNextOppShort  := OppClub.ShortName;
    end
    else
    begin
      FNextOppClubId := 0;
      FNextOppShort  := Copy(OppName, 1, 3);
    end;

    DaysLeft := TCalendarEngine.GetDaysUntilNextUserMatch(FState);
    lblNextOpponent.Caption  := 'vs ' + OppName;
    lblNextVenueDate.Caption := 'MD ' + IntToStr(NextF.Matchday) + '  |  ' +
                                VenueStr + '  |  ' +
                                TFormatHelpers.FormatISODateShort(NextF.MatchDate);
    lblNextCountdown.Caption := TFormatHelpers.FormatDaysUntil(DaysLeft);
    btnDashPlayMatch.Enabled := True;
    if DaysLeft = 0 then
      btnDashPlayMatch.Caption := 'Go To Matchday ->'
    else
      btnDashPlayMatch.Caption := 'Advance to Match';
  end
  else
  begin
    FNextOppClubId           := 0;
    FNextOppShort            := '';
    lblNextOpponent.Caption  := 'Off-Season / No Fixture';
    lblNextVenueDate.Caption := 'Season fixtures completed';
    lblNextCountdown.Caption := 'Advance calendar to Season Rollover';
    btnDashPlayMatch.Caption := 'Continue Calendar';
    btnDashPlayMatch.Enabled := True;
  end;
  pbNextOppLogo.Invalidate;

  // 2. Club Pulse Card
  L := FState.FindLeagueById(UserClub.LeagueId);
  if L <> nil then
  begin
    Rank := TLeagueTableEngine.GetClubRank(L, UserClub.Id);
    lblPulseRank.Caption   := TFormatHelpers.FormatOrdinal(Rank) + ' in ' + L.Name;
    lblPulseTarget.Caption := 'Target: ' + TBoardEngine.GetTargetDescription(L, UserClub.BoardTargetRank);
  end
  else
  begin
    lblPulseRank.Caption   := UserClub.Name;
    lblPulseTarget.Caption := '-';
  end;

  FDashFormBadges.SetFormData(TLeagueTableEngine.GetClubRecentForm(UserClub.Id, 5, FState), 5);
  FDashConfBar.SetRangeValue(FState.BoardConfidence, 0, 100);

  // 3. Mini League Table Card
  FActiveLeague := L;
  lstMiniTable.Items.BeginUpdate;
  try
    lstMiniTable.Items.Clear;
    if L <> nil then
      for I := 0 to Length(L.Standings) - 1 do
        lstMiniTable.Items.Add('');
  finally
    lstMiniTable.Items.EndUpdate;
  end;
  pbMiniTableHdr.Invalidate;

  // 4. Financial Snapshot Card
  lblDashCash.Caption     := 'Cash Balance: ' + TFormatHelpers.FormatMoneyCompact(UserClub.CashBalance);
  lblDashCash.Font.Color  := TStatusColors.ForCashFlow(UserClub.CashBalance);
  lblDashTransfer.Caption := 'Transfer Budget: ' + TFormatHelpers.FormatMoneyCompact(UserClub.TransferBudget);
  lblDashWage.Caption     := 'Weekly Wages: ' +
    TFormatHelpers.FormatWageWeekly(Integer(UserClub.GetTotalWeeklyWages)) + ' / ' +
    TFormatHelpers.FormatWageWeekly(UserClub.WageBudgetWeekly);
  RefreshUnreadBadge;
end;

procedure TFrmMain.RefreshSquadView;
var
  UserClub: TClub;
begin
  if (FState = nil) or (not FState.IsCareerLoaded) then
  begin
    FSquadGrid.ClearPlayers;
    Exit;
  end;

  UserClub := FState.GetUserClub;
  if UserClub <> nil then
  begin
    lblSquadTitle.Caption := UserClub.Name + ' - SQUAD (' +
                             IntToStr(UserClub.Squad.Count) + ')';
    FSquadGrid.LoadFromClub(UserClub, FState.SeasonYear);
  end;
end;

procedure TFrmMain.PopulateLeagueDropdown;
var
  I, SelIdx: Integer;
  UserClub: TClub;
  TargetLeagueId: Integer;
begin
  FUpdatingUI := True;
  try
    cbLeagueSelect.Items.BeginUpdate;
    try
      cbLeagueSelect.Items.Clear;
      if FState = nil then
      begin
        SetLength(FLeagueIds, 0);
        Exit;
      end;

      TargetLeagueId := 0;
      if FActiveLeague <> nil then
        TargetLeagueId := FActiveLeague.Id
      else
      begin
        UserClub := FState.GetUserClub;
        if UserClub <> nil then
          TargetLeagueId := UserClub.LeagueId;
      end;

      SetLength(FLeagueIds, FState.Leagues.Count);
      SelIdx := 0;
      for I := 0 to FState.Leagues.Count - 1 do
      begin
        FLeagueIds[I] := FState.Leagues[I].Id;
        cbLeagueSelect.Items.Add(FState.Leagues[I].Name);
        if FState.Leagues[I].Id = TargetLeagueId then
          SelIdx := I;
      end;

      if cbLeagueSelect.Items.Count > 0 then
        cbLeagueSelect.ItemIndex := SelIdx;
    finally
      cbLeagueSelect.Items.EndUpdate;
    end;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFrmMain.RefreshLeagueView;
var
  Idx, I: Integer;
begin
  PopulateLeagueDropdown;
  FActiveLeague := nil;
  Idx := cbLeagueSelect.ItemIndex;
  if (FState <> nil) and (Idx >= 0) and (Idx < Length(FLeagueIds)) then
    FActiveLeague := FState.FindLeagueById(FLeagueIds[Idx]);

  if FActiveLeague <> nil then
    lblLeagueTitle.Caption := FActiveLeague.Name + ' - STANDINGS'
  else
    lblLeagueTitle.Caption := 'LEAGUE STANDINGS';

  lstLeagueTable.Items.BeginUpdate;
  try
    lstLeagueTable.Items.Clear;
    if FActiveLeague <> nil then
      for I := 0 to Length(FActiveLeague.Standings) - 1 do
        lstLeagueTable.Items.Add('');
  finally
    lstLeagueTable.Items.EndUpdate;
  end;
  pbLeagueColHdr.Invalidate;
end;

procedure TFrmMain.RefreshActiveView;
begin
  case FActiveView of
    mnvDashboard: RefreshDashboard;
    mnvInbox:     if FFraInbox <> nil then FFraInbox.RefreshInbox(FState);
    mnvSquad:     RefreshSquadView;
    mnvTactics:   if FFraTactics <> nil then FFraTactics.RefreshTactics(nil, FState);
    mnvLeague:    RefreshLeagueView;
    mnvTraining:  if FFraTraining <> nil then FFraTraining.RefreshTraining(nil, FState);
    mnvTransfers: if FFraTransfers <> nil then FFraTransfers.RefreshTransfers(nil, FState);
    mnvFinance:   if FFraFinanceBoard <> nil then FFraFinanceBoard.RefreshFinanceBoard(nil, FState);
    mnvHistory:   if FFraHistory <> nil then FFraHistory.RefreshHistory(nil, FState);
  end;
end;

procedure TFrmMain.LaunchMatchday(AFixture: TFixture);
begin
  if AFixture = nil then
    Exit;

  SetNavigationLocked(True);
  SwitchView(mnvMatchday);
  if FFraMatchday <> nil then
    FFraMatchday.StartMatch(AFixture, FState);
end;

procedure TFrmMain.OpenCareerWizard(AAllowCancel: Boolean);
var
  Res: TStartCareerResult;
  ErrMsg, MasterPath, SaveBaseName: string;
  ClubObj: TClub;
begin
  // Pastikan data liga & klub dari master.db sudah dimuat untuk ditampilkan di Career Setup
  if (FState <> nil) and (FState.Leagues.Count = 0) then
  begin
    MasterPath := ConfigManager.ResolvePath(ConfigManager.Settings.MasterDB);
    if not TSaveLoadManager.LoadCareer(MasterPath, ErrMsg, FState) then
    begin
      TFrmConfirmDialog.ShowInfo(
        'Master Database Error',
        'Gagal memuat database master (' + MasterPath + '):' + LineEnding + ErrMsg,
        'OK', Self
      );
      if not AAllowCancel then
        Close;
      Exit;
    end;
    DBConn.Close; // Lepas lock file master_database.db agar bisa di-clone saat New Career
    FState.IsCareerLoaded := False;
  end;

  if not TFrmStartCareer.Execute(Res, FState, '', False, Self) then
  begin
    if not AAllowCancel then
      Close;
    Exit;
  end;

  if Res.Mode = scmLoadCareer then
  begin
    if not TSaveLoadManager.LoadCareer(Res.SaveFilePath, ErrMsg, FState) then
    begin
      TFrmConfirmDialog.ShowInfo('Load Failed', ErrMsg, 'OK', Self);
      if not AAllowCancel then
        OpenCareerWizard(False);
      Exit;
    end;
  end
  else if Res.Mode = scmNewCareer then
  begin
    SaveBaseName := ChangeFileExt(ExtractFileName(Res.SaveFilePath), '');
    if not TSaveLoadManager.CreateAndLoadNewCareer(
      SaveBaseName, Res.ManagerName, Res.SelectedClubId, ErrMsg, FState
    ) then
    begin
      TFrmConfirmDialog.ShowInfo('New Career Failed', ErrMsg, 'OK', Self);
      if not AAllowCancel then
        OpenCareerWizard(False);
      Exit;
    end;

    ClubObj := FState.GetUserClub;
    if ClubObj <> nil then
      TInboxGenerator.SendWelcomeMessage(ClubObj, FState);

    FState.MarkDirty;
    SaveCurrentCareer(False);
  end;

  RefreshTopHUD;
  SwitchView(mnvDashboard);
end;

function TFrmMain.SaveCurrentCareer(AShowConfirm: Boolean): Boolean;
var
  ErrMsg: string;
begin
  Result := False;
  if (FState = nil) or (not FState.IsCareerLoaded) then
    Exit;

  Result := TSaveLoadManager.SaveCareer(ErrMsg, FState);
  if Result then
  begin
    if AShowConfirm then
      TFrmConfirmDialog.ShowInfo('Career Saved', 'Progress saved successfully.', 'OK', Self);
  end
  else
    TFrmConfirmDialog.ShowInfo('Save Failed', ErrMsg, 'OK', Self);
end;

procedure TFrmMain.NavButtonClick(Sender: TObject);
begin
  if Sender is TCtrlSidebarButton then
    SwitchView(TMainNavView(TCtrlSidebarButton(Sender).Tag));

  AudioManager.PlayUIClick;
end;

procedure TFrmMain.SquadPlayerDblClick(Sender: TObject; APlayer: TPlayer);
begin
  if (APlayer <> nil) and (FState <> nil) then
    if TFrmPlayerProfile.Execute(APlayer, FState.GetUserClub, FState, Self) then
    begin
      RefreshTopHUD;
      RefreshSquadView;
    end;
end;

procedure TFrmMain.HandleChildDataChanged(Sender: TObject);
begin
  RefreshTopHUD;
end;

procedure TFrmMain.HandleInboxUnreadChanged(Sender: TObject);
begin
  RefreshUnreadBadge;
end;

procedure TFrmMain.HandleInboxNavigate(Sender: TObject;
  AActionType: TInboxActionType; ARefId: Integer);
begin
  case AActionType of
    iaTransferOffer:
      begin
        SwitchView(mnvTransfers);
        if FFraTransfers <> nil then
          FFraTransfers.OpenOffersTab;
      end;
    iaContract:
      SwitchView(mnvSquad);
    iaBoardMeeting:
      SwitchView(mnvFinance);
  end;
end;

procedure TFrmMain.HandleMatchCompleted(Sender: TObject; AFixture: TFixture;
  const ABoardReport: TBoardEvaluationReport);
begin
  SetNavigationLocked(False);
  RefreshTopHUD;

  if ABoardReport.IsSacked then
  begin
    TFrmConfirmDialog.ShowInfo(
      'Contract Terminated',
      'The Board of Directors has relieved you of your managerial duties.',
      'OK', Self
    );
    OpenCareerWizard(False);
    Exit;
  end;

  SwitchView(mnvDashboard);
end;

procedure TFrmMain.btnContinueClick(Sender: TObject);
var
  TodayMatch: TFixture;
  TickRep: TDayTickReport;
begin
  AudioManager.PlayUIConfirm;
  if FInMatchday or (FState = nil) or (not FState.IsCareerLoaded) then
    Exit;

  TodayMatch := FindUserMatchToday;
  if TodayMatch <> nil then
  begin
    LaunchMatchday(TodayMatch);
    Exit;
  end;

  TickRep := TCalendarEngine.AdvanceUntilNextEvent(14, FState);
  RefreshTopHUD;

  case TickRep.StopReason of
    csManagerSacked:
      begin
        TFrmConfirmDialog.ShowInfo(
          'Contract Terminated',
          'The Board has terminated your contract following the latest review.',
          'OK', Self
        );
        OpenCareerWizard(False);
      end;

    csSeasonRollover:
      begin
        TFrmConfirmDialog.ShowInfo(
          'New Season Begins',
          'Season ' + TFormatHelpers.FormatSeasonSpan(FState.SeasonYear) +
          ' has started. Review your updated fixtures, squad, and budgets.',
          'Continue', Self
        );
        SwitchView(mnvDashboard);
      end;

    csActionRequiredInbox:
      SwitchView(mnvInbox);

    csUserMatchDay:
      begin
        RefreshActiveView;
        if TickRep.UserFixture <> nil then
          LaunchMatchday(TickRep.UserFixture);
      end;
  else
    RefreshActiveView;
  end;
end;

procedure TFrmMain.btnDataEditorClick(Sender: TObject);
begin
  if FInMatchday or (FState = nil) or (not FState.IsCareerLoaded) then
    Exit;

  AudioManager.PlayUIClick;
  if TFrmDataEditor.Execute(FState, False, Self) then
  begin
    RefreshTopHUD;
    RefreshActiveView;
  end;
end;

procedure TFrmMain.btnSaveGameClick(Sender: TObject);
begin
  SaveCurrentCareer(True);
end;

procedure TFrmMain.btnCareerMenuClick(Sender: TObject);
begin
  if FInMatchday then
    Exit;
  OpenCareerWizard(True);
end;

procedure TFrmMain.btnDashPlayMatchClick(Sender: TObject);
begin
  btnContinueClick(Sender);
end;

procedure TFrmMain.btnDashInboxClick(Sender: TObject);
begin
  SwitchView(mnvInbox);
end;

procedure TFrmMain.btnDashTacticsClick(Sender: TObject);
begin
  SwitchView(mnvTactics);
end;

procedure TFrmMain.cbSquadFilterChange(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;
  FSquadGrid.ScopeFilter := TSquadScopeFilter(cbSquadScope.ItemIndex);
  FSquadGrid.PosFilter   := TSquadPosFilter(cbSquadPos.ItemIndex);
end;

procedure TFrmMain.edtSquadSearchChange(Sender: TObject);
begin
  if not FUpdatingUI then
    FSquadGrid.SearchFilter := edtSquadSearch.Text;
end;

procedure TFrmMain.cbLeagueSelectChange(Sender: TObject);
var
  Idx, I: Integer;
begin
  if FUpdatingUI or (FState = nil) then
    Exit;

  Idx := cbLeagueSelect.ItemIndex;
  if (Idx >= 0) and (Idx < Length(FLeagueIds)) then
    FActiveLeague := FState.FindLeagueById(FLeagueIds[Idx])
  else
    FActiveLeague := nil;

  if FActiveLeague <> nil then
    lblLeagueTitle.Caption := FActiveLeague.Name + ' - STANDINGS';

  lstLeagueTable.Items.BeginUpdate;
  try
    lstLeagueTable.Items.Clear;
    if FActiveLeague <> nil then
      for I := 0 to Length(FActiveLeague.Standings) - 1 do
        lstLeagueTable.Items.Add('');
  finally
    lstLeagueTable.Items.EndUpdate;
  end;
end;

procedure TFrmMain.pbTopClubLogoPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
  UserClub: TClub;
begin
  C := pbTopClubLogo.Canvas;
  R := Rect(0, 0, pbTopClubLogo.Width, pbTopClubLogo.Height);
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_DARKEST;
  C.FillRect(R);

  if (FState = nil) or (not FState.IsCareerLoaded) then
    Exit;

  UserClub := FState.GetUserClub;
  if UserClub <> nil then
    AssetManager.DrawClubLogo(C, R, UserClub.Id, UserClub.ShortName, CLR_ACCENT_PRIMARY);
end;

procedure TFrmMain.pbNextOppLogoPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
begin
  C := pbNextOppLogo.Canvas;
  R := Rect(0, 0, pbNextOppLogo.Width, pbNextOppLogo.Height);
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_CARD;
  C.FillRect(R);

  if FNextOppClubId > 0 then
    AssetManager.DrawClubLogo(C, R, FNextOppClubId, FNextOppShort, CLR_STATUS_DANGER);
end;

procedure TFrmMain.DrawStandingsRow(ACanvas: TCanvas; ALeague: TLeague;
  AIndex: Integer; const ARect: TRect; ASelected, ACompact: Boolean);
var
  Row: TLeagueStandingRow;
  Zone: TTableZoneStatus;
  ClubObj: TClub;
  ShortCode: string;
  W, XPts, XGD, XGA, XGF, XL, XD, XW, XP, XForm: Integer;
  BgClr, AccentClr: TColor;
  LogoR: TRect;
  IsUserClub: Boolean;
  TS: TTextStyle;
begin
  if (ALeague = nil) or (AIndex < 0) or (AIndex >= Length(ALeague.Standings)) then
    Exit;

  Row  := ALeague.Standings[AIndex];
  Zone := TLeagueTableEngine.GetTableZoneStatus(ALeague, Byte(AIndex + 1));
  W    := ARect.Right - ARect.Left;
  IsUserClub := (FState <> nil) and (Row.ClubId = FState.UserClubId);

  ClubObj := nil;
  if FState <> nil then
    ClubObj := FState.FindClubById(Row.ClubId);
  if ClubObj <> nil then
    ShortCode := ClubObj.ShortName
  else
    ShortCode := Copy(Row.ClubName, 1, 3);

  if ASelected then
    BgClr := CLR_BG_SELECTED
  else if IsUserClub then
    BgClr := TUITheme.BlendColor(CLR_BG_SELECTED, CLR_BG_CARD, 0.45)
  else
    BgClr := TStatusColors.ForTableZoneBg(Ord(Zone), (AIndex and 1) = 1);

  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := BgClr;
  ACanvas.FillRect(ARect);

  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Color := CLR_BORDER_SUBTLE;
  ACanvas.Line(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1);

  AccentClr := TStatusColors.ForTableZoneAccent(Ord(Zone));
  if Ord(Zone) > 0 then
  begin
    ACanvas.Brush.Color := AccentClr;
    ACanvas.Pen.Style   := psClear;
    ACanvas.FillRect(Rect(ARect.Left, ARect.Top + 1, ARect.Left + 3, ARect.Bottom - 1));
  end;

  TS := ACanvas.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  ACanvas.Brush.Style := bsClear;
  ACanvas.Font.Name   := UI_FONT_NAME;
  if ACompact then
    ACanvas.Font.Size := UI_FONT_XS
  else
    ACanvas.Font.Size := UI_FONT_SM;

  if ACompact then
  begin
    XPts := ARect.Left + W - 44;
    XGD  := XPts - 44;
    XP   := XGD - 38;

    ACanvas.Font.Style := [fsBold];
    ACanvas.Font.Color := CLR_TEXT_MUTED;
    TS.Alignment := taCenter;
    ACanvas.TextRect(Rect(ARect.Left + 6, ARect.Top, ARect.Left + 28, ARect.Bottom),
      ARect.Left + 6, ARect.Top, IntToStr(AIndex + 1), TS);

    LogoR := Rect(ARect.Left + 30, ARect.Top + 5, ARect.Left + 48, ARect.Bottom - 5);
    AssetManager.DrawClubLogo(ACanvas, LogoR, Row.ClubId, ShortCode, CLR_ACCENT_INFO);

    ACanvas.Brush.Style := bsClear;
    ACanvas.Font.Size   := UI_FONT_XS;
    ACanvas.Font.Style  := [fsBold];
    if IsUserClub then ACanvas.Font.Color := CLR_ACCENT_PRIMARY
    else ACanvas.Font.Color := CLR_TEXT_PRIMARY;
    TS.Alignment := taLeftJustify;
    ACanvas.TextRect(Rect(ARect.Left + 52, ARect.Top, XP - 4, ARect.Bottom),
      ARect.Left + 52, ARect.Top, Row.ClubName, TS);

    ACanvas.Font.Style := [];
    ACanvas.Font.Color := CLR_TEXT_SECONDARY;
    TS.Alignment := taCenter;
    ACanvas.TextRect(Rect(XP, ARect.Top, XGD, ARect.Bottom), XP, ARect.Top, IntToStr(Row.Played), TS);
    ACanvas.TextRect(Rect(XGD, ARect.Top, XPts, ARect.Bottom), XGD, ARect.Top,
      TFormatHelpers.FormatGoalDiff(Integer(Row.GoalsFor) - Integer(Row.GoalsAgainst)), TS);

    ACanvas.Font.Style := [fsBold];
    ACanvas.Font.Color := CLR_TEXT_PRIMARY;
    ACanvas.TextRect(Rect(XPts, ARect.Top, ARect.Right - 4, ARect.Bottom),
      XPts, ARect.Top, IntToStr(Row.Points), TS);
  end
  else
  begin
    XForm := ARect.Left + W - 120;
    XPts  := XForm - 52;
    XGD   := XPts - 48;
    XGA   := XGD - 44;
    XGF   := XGA - 44;
    XL    := XGF - 40;
    XD    := XL - 40;
    XW    := XD - 40;
    XP    := XW - 40;

    ACanvas.Font.Style := [fsBold];
    ACanvas.Font.Color := CLR_TEXT_MUTED;
    TS.Alignment := taCenter;
    ACanvas.TextRect(Rect(ARect.Left + 8, ARect.Top, ARect.Left + 36, ARect.Bottom),
      ARect.Left + 8, ARect.Top, IntToStr(AIndex + 1), TS);

    LogoR := Rect(ARect.Left + 40, ARect.Top + 5, ARect.Left + 64, ARect.Bottom - 5);
    AssetManager.DrawClubLogo(ACanvas, LogoR, Row.ClubId, ShortCode, CLR_ACCENT_INFO);

    ACanvas.Brush.Style := bsClear;
    ACanvas.Font.Size   := UI_FONT_SM;
    ACanvas.Font.Style  := [fsBold];
    if IsUserClub then ACanvas.Font.Color := CLR_ACCENT_PRIMARY
    else ACanvas.Font.Color := CLR_TEXT_PRIMARY;
    TS.Alignment := taLeftJustify;
    ACanvas.TextRect(Rect(ARect.Left + 70, ARect.Top, XP - 6, ARect.Bottom),
      ARect.Left + 70, ARect.Top, Row.ClubName, TS);

    ACanvas.Font.Style := [];
    ACanvas.Font.Color := CLR_TEXT_SECONDARY;
    TS.Alignment := taCenter;
    ACanvas.TextRect(Rect(XP,  ARect.Top, XW,  ARect.Bottom), XP,  ARect.Top, IntToStr(Row.Played), TS);
    ACanvas.TextRect(Rect(XW,  ARect.Top, XD,  ARect.Bottom), XW,  ARect.Top, IntToStr(Row.Won), TS);
    ACanvas.TextRect(Rect(XD,  ARect.Top, XL,  ARect.Bottom), XD,  ARect.Top, IntToStr(Row.Drawn), TS);
    ACanvas.TextRect(Rect(XL,  ARect.Top, XGF, ARect.Bottom), XL,  ARect.Top, IntToStr(Row.Lost), TS);
    ACanvas.TextRect(Rect(XGF, ARect.Top, XGA, ARect.Bottom), XGF, ARect.Top, IntToStr(Row.GoalsFor), TS);
    ACanvas.TextRect(Rect(XGA, ARect.Top, XGD, ARect.Bottom), XGA, ARect.Top, IntToStr(Row.GoalsAgainst), TS);
    ACanvas.TextRect(Rect(XGD, ARect.Top, XPts, ARect.Bottom), XGD, ARect.Top,
      TFormatHelpers.FormatGoalDiff(Integer(Row.GoalsFor) - Integer(Row.GoalsAgainst)), TS);

    ACanvas.Font.Style := [fsBold];
    ACanvas.Font.Color := CLR_TEXT_PRIMARY;
    ACanvas.TextRect(Rect(XPts, ARect.Top, XForm, ARect.Bottom), XPts, ARect.Top, IntToStr(Row.Points), TS);

    ACanvas.Font.Size := UI_FONT_XS;
    TCtrlFormBadges.DrawFormBadges(
      ACanvas,
      Rect(XForm + 4, ARect.Top + 4, ARect.Right - 8, ARect.Bottom - 5),
      TLeagueTableEngine.GetClubRecentForm(Row.ClubId, 5, FState),
      5, 18, 2, 3, False, False, taCenter
    );
  end;
end;

procedure TFrmMain.pbMiniTableHdrPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XPts, XGD, XP: Integer;
  TS: TTextStyle;
begin
  W := pbMiniTableHdr.Width;
  H := pbMiniTableHdr.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbMiniTableHdr.Canvas;
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_DARKEST;
  C.FillRect(Rect(0, 0, W, H));
  C.Pen.Style := psSolid;
  C.Pen.Color := CLR_BORDER_DEFAULT;
  C.Line(0, H - 1, W, H - 1);

  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_XS;
  C.Font.Style  := [fsBold];
  C.Font.Color  := CLR_TEXT_SECONDARY;

  TS := C.TextStyle;
  TS.Layout     := tlCenter;
  TS.SingleLine := True;
  TS.Opaque     := False;

  XPts := W - 44;
  XGD  := XPts - 44;
  XP   := XGD - 38;

  TS.Alignment := taCenter;
  C.TextRect(Rect(6, 0, 28, H), 6, 0, '#', TS);
  TS.Alignment := taLeftJustify;
  C.TextRect(Rect(52, 0, XP - 4, H), 52, 0, 'CLUB', TS);
  TS.Alignment := taCenter;
  C.TextRect(Rect(XP, 0, XGD, H), XP, 0, 'P', TS);
  C.TextRect(Rect(XGD, 0, XPts, H), XGD, 0, 'GD', TS);
  C.TextRect(Rect(XPts, 0, W - 4, H), XPts, 0, 'PTS', TS);
end;

procedure TFrmMain.lstMiniTableDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
begin
  DrawStandingsRow(lstMiniTable.Canvas, FActiveLeague, Index, ARect,
    odSelected in State, True);
end;

procedure TFrmMain.pbLeagueColHdrPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XForm, XPts, XGD, XGA, XGF, XL, XD, XW, XP: Integer;
  TS: TTextStyle;
  procedure DrawCol(ALeft, ARight: Integer; const ACap: string; AAlign: TAlignment);
  begin
    TS.Alignment := AAlign;
    C.TextRect(Rect(ALeft, 0, ARight, H), ALeft, 0, ACap, TS);
  end;
begin
  W := pbLeagueColHdr.Width;
  H := pbLeagueColHdr.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbLeagueColHdr.Canvas;
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_DARKEST;
  C.FillRect(Rect(0, 0, W, H));
  C.Pen.Style := psSolid;
  C.Pen.Color := CLR_BORDER_DEFAULT;
  C.Line(0, H - 1, W, H - 1);

  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_XS;
  C.Font.Style  := [fsBold];
  C.Font.Color  := CLR_TEXT_SECONDARY;

  TS := C.TextStyle;
  TS.Layout     := tlCenter;
  TS.SingleLine := True;
  TS.Opaque     := False;

  XForm := W - 120;
  XPts  := XForm - 52;
  XGD   := XPts - 48;
  XGA   := XGD - 44;
  XGF   := XGA - 44;
  XL    := XGF - 40;
  XD    := XL - 40;
  XW    := XD - 40;
  XP    := XW - 40;

  DrawCol(8, 36, '#', taCenter);
  DrawCol(70, XP - 6, 'CLUB', taLeftJustify);
  DrawCol(XP, XW, 'P', taCenter);
  DrawCol(XW, XD, 'W', taCenter);
  DrawCol(XD, XL, 'D', taCenter);
  DrawCol(XL, XGF, 'L', taCenter);
  DrawCol(XGF, XGA, 'GF', taCenter);
  DrawCol(XGA, XGD, 'GA', taCenter);
  DrawCol(XGD, XPts, 'GD', taCenter);
  DrawCol(XPts, XForm, 'PTS', taCenter);
  DrawCol(XForm, W - 8, 'FORM', taCenter);
end;

procedure TFrmMain.lstLeagueTableDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
begin
  DrawStandingsRow(lstLeagueTable.Canvas, FActiveLeague, Index, ARect,
    odSelected in State, False);
end;

end.
