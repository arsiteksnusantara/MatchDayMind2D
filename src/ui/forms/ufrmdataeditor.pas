unit uFrmDataEditor;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, Dialogs, ExtCtrls,
  StdCtrls, ExtDlgs, LCLType, Math, uMathRNG,uCtrlCyberButton,
  uAppConstants, uGameTypes,
  uModelPlayer, uModelClub, uModelLeague, uModelFixture, uGameState,
  uUITheme, uStatusColors, uFormatHelpers, uAssetManager, uFrmConfirmDialog;

type
  TDataEditorTab = (
    detClubs,
    detPlayers
  );

  { Full CRUD & Asset Upload Editor for Clubs (with Logos) and Players (with Photos).
    Uses compact pointer arrays, owner-drawn lists, and TAssetManager for instant
    PNG standardization and cache invalidation. }

  { TFrmDataEditor }

  TFrmDataEditor = class(TForm)
    Label1: TLabel;
    pnlFrame: TPanel;
    pnlAccent: TPanel;
    pnlHeader: TPanel;
    lblTitle: TLabel;
    lblSubtitle: TLabel;
    btnTabClubs: TButton;
    btnTabPlayers: TButton;
    pnlBody: TPanel;

    { --- TAB 1: CLUBS & LOGOS --- }
    pnlClubsView: TPanel;
    pnlClubLeft: TPanel;
    pnlClubFilter: TPanel;
    cbClubLeagueFilter: TComboBox;
    edtClubSearch: TEdit;
    lstClubs: TListBox;
    pnlClubRight: TPanel;
    pnlClubMedia: TPanel;
    pbClubLogo: TPaintBox;
    lblClubMediaTitle: TLabel;
    lblClubLogoStatus: TLabel;
    btnUploadLogo: TButton;
    btnDeleteLogo: TButton;
    pnlClubForm: TPanel;
    lblClubName: TLabel;
    edtClubName: TEdit;
    lblClubShort: TLabel;
    edtClubShort: TEdit;
    lblClubLeague: TLabel;
    cbClubLeague: TComboBox;
    lblClubStadium: TLabel;
    edtClubStadium: TEdit;
    lblClubCap: TLabel;
    edtClubCap: TEdit;
    lblClubRep: TLabel;
    edtClubRep: TEdit;
    lblClubCash: TLabel;
    edtClubCash: TEdit;
    lblClubTransfer: TLabel;
    edtClubTransfer: TEdit;
    lblClubWage: TLabel;
    edtClubWage: TEdit;
    pnlClubActions: TPanel;
    btnClubNew: TButton;
    btnClubSave: TButton;
    btnClubDelete: TButton;

    { --- TAB 2: PLAYERS & PHOTOS --- }
    pnlPlayersView: TPanel;
    pnlPlayerLeft: TPanel;
    pnlPlayerFilter: TPanel;
    cbPlayerClubFilter: TComboBox;
    cbPlayerPosFilter: TComboBox;
    edtPlayerSearch: TEdit;
    lstPlayers: TListBox;
    pnlPlayerRight: TPanel;
    pnlPlayerMedia: TPanel;
    pbPlayerPhoto: TPaintBox;
    lblPlayerMediaTitle: TLabel;
    lblPlayerPhotoStatus: TLabel;
    btnUploadPhoto: TButton;
    btnDeletePhoto: TButton;
    pnlPlayerForm: TPanel;
    lblFirstName: TLabel;
    edtFirstName: TEdit;
    lblLastName: TLabel;
    edtLastName: TEdit;
    lblNationality: TLabel;
    edtNationality: TEdit;
    lblPlayerPos: TLabel;
    cbPlayerPos: TComboBox;
    lblPlayerClub: TLabel;
    cbPlayerClub: TComboBox;
    lblPlayerAge: TLabel;
    edtPlayerAge: TEdit;
    lblPlayerShirt: TLabel;
    edtPlayerShirt: TEdit;
    lblPlayerPot: TLabel;
    edtPlayerPot: TEdit;
    lblPlayerValue: TLabel;
    edtPlayerValue: TEdit;
    lblPlayerWage: TLabel;
    edtPlayerWage: TEdit;
    lblPlayerContract: TLabel;
    edtPlayerContract: TEdit;
    chkIsAcademy: TCheckBox;
    lblAttrsTitle: TLabel;
    lblAttrPace: TLabel;
    edtAttrPace: TEdit;
    lblAttrStamina: TLabel;
    edtAttrStamina: TEdit;
    lblAttrStrength: TLabel;
    edtAttrStrength: TEdit;
    lblAttrFinishing: TLabel;
    edtAttrFinishing: TEdit;
    lblAttrDribbling: TLabel;
    edtAttrDribbling: TEdit;
    lblAttrPassing: TLabel;
    edtAttrPassing: TEdit;
    lblAttrVision: TLabel;
    edtAttrVision: TEdit;
    lblAttrTackling: TLabel;
    edtAttrTackling: TEdit;
    lblAttrPositioning: TLabel;
    edtAttrPositioning: TEdit;
    lblAttrReflexes: TLabel;
    edtAttrReflexes: TEdit;
    lblAttrComposure: TLabel;
    edtAttrComposure: TEdit;
    lblAttrTeamwork: TLabel;
    edtAttrTeamwork: TEdit;
    lblAttrDetermination: TLabel;
    edtAttrDetermination: TEdit;
    pnlPlayerActions: TPanel;
    btnPlayerNew: TButton;
    btnPlayerSave: TButton;
    btnPlayerDelete: TButton;

    { --- FOOTER --- }
    pnlFooter: TPanel;
    lblStatus: TLabel;
    btnClose: TButton;
    dlgOpenImage: TOpenPictureDialog;

    procedure FormCreate(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure btnTabClubsClick(Sender: TObject);
    procedure btnTabPlayersClick(Sender: TObject);
    procedure btnCloseClick(Sender: TObject);

    // Clubs events
    procedure ClubFilterChange(Sender: TObject);
    procedure lstClubsDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure lstClubsSelectionChange(Sender: TObject; User: Boolean);
    procedure pbClubLogoPaint(Sender: TObject);
    procedure btnUploadLogoClick(Sender: TObject);
    procedure btnDeleteLogoClick(Sender: TObject);
    procedure btnClubNewClick(Sender: TObject);
    procedure btnClubSaveClick(Sender: TObject);
    procedure btnClubDeleteClick(Sender: TObject);

    // Players events
    procedure PlayerFilterChange(Sender: TObject);
    procedure lstPlayersDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure lstPlayersSelectionChange(Sender: TObject; User: Boolean);
    procedure pbPlayerPhotoPaint(Sender: TObject);
    procedure btnUploadPhotoClick(Sender: TObject);
    procedure btnDeletePhotoClick(Sender: TObject);
    procedure btnPlayerNewClick(Sender: TObject);
    procedure btnPlayerSaveClick(Sender: TObject);
    procedure btnPlayerDeleteClick(Sender: TObject);
  private
    FState: TGameState;
    FActiveTab: TDataEditorTab;
    FDataChanged: Boolean;
    FUpdatingUI: Boolean;

    // Clubs state
    FLeagueIds: array of Integer;
    FVisibleClubs: array of TClub;
    FVisibleClubCount: Integer;
    FSelectedClub: TClub;
    FClubIsNew: Boolean;

    // Players state
    FClubIds: array of Integer;
    FVisiblePlayers: array of TPlayer;
    FVisiblePlayerCount: Integer;
    FSelectedPlayer: TPlayer;
    FPlayerIsNew: Boolean;

    procedure ApplyThemeLayout;
    procedure PopulateStaticCombos;
    procedure PopulateLeagueCombos;
    procedure PopulateClubCombos;
    procedure SwitchTab(ATab: TDataEditorTab);
    procedure SetStatus(const AMsg: string; AColor: TColor = CLR_TEXT_SECONDARY); inline;

    function ParseIntRange(const AStr: string; AMin, AMax, ADefault: Integer): Integer; inline;
    function ParseInt64Min(const AStr: string; AMin, ADefault: Int64): Int64; inline;
    function NextClubId: Integer;
    function NextPlayerId: Integer;
    function ClubHasFixtures(AClubId: Integer): Boolean;

    // Clubs helpers
    procedure RebuildClubList(APreserveClubId: Integer = 0);
    procedure LoadClubIntoForm(AClub: TClub);
    procedure ClearClubFormForNew;

    // Players helpers
    procedure RebuildPlayerList(APreservePlayerId: Integer = 0);
    procedure LoadPlayerIntoForm(APlayer: TPlayer);
    procedure ClearPlayerFormForNew;
    procedure MovePlayerClubMembership(APlayer: TPlayer; AOldClubId, ANewClubId: Integer);
  public
    procedure InitializeEditor(AState: TGameState; AStartOnPlayers: Boolean = False);

    class function Execute(AState: TGameState = nil; AStartOnPlayers: Boolean = False;
      AOwner: TComponent = nil): Boolean;

    property DataChanged: Boolean read FDataChanged;
  end;

implementation

{$R *.lfm}

const
  MAX_EDITOR_PLAYER_ROWS = 500;

{ TFrmDataEditor }

procedure TFrmDataEditor.FormCreate(Sender: TObject);
begin
  FState              := nil;
  FActiveTab          := detClubs;
  FDataChanged        := False;
  FUpdatingUI         := False;
  FVisibleClubCount   := 0;
  FSelectedClub       := nil;
  FClubIsNew          := False;
  FVisiblePlayerCount := 0;
  FSelectedPlayer     := nil;
  FPlayerIsNew        := False;

  dlgOpenImage.Title  := 'Select Image';
  dlgOpenImage.Filter := 'Image Files (*.png;*.jpg;*.jpeg;*.bmp)|*.png;*.jpg;*.jpeg;*.bmp|All Files (*.*)|*.*';

  PopulateStaticCombos;
  ApplyThemeLayout;
end;

procedure TFrmDataEditor.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (Shift = []) and (Key = VK_ESCAPE) then
  begin
    Key := 0;
    ModalResult := mrClose;
  end;
end;

procedure TFrmDataEditor.PopulateStaticCombos;
var
  PosEnum: TPlayerPosition;
begin
  FUpdatingUI := True;
  try
    cbPlayerPosFilter.Items.Clear;
    cbPlayerPosFilter.Items.Add('All Pos');
    cbPlayerPosFilter.Items.Add('GK');
    cbPlayerPosFilter.Items.Add('DEF');
    cbPlayerPosFilter.Items.Add('MID');
    cbPlayerPosFilter.Items.Add('FWD');
    cbPlayerPosFilter.ItemIndex := 0;

    cbPlayerPos.Items.Clear;
    for PosEnum := Low(TPlayerPosition) to High(TPlayerPosition) do
      cbPlayerPos.Items.Add(PosToStr(PosEnum));
    if cbPlayerPos.Items.Count > 0 then
      cbPlayerPos.ItemIndex := 0;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFrmDataEditor.ApplyThemeLayout;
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

  procedure StyleEditsIn(AContainer: TWinControl);
  var
    I: Integer;
    C: TControl;
  begin
    for I := 0 to AContainer.ControlCount - 1 do
    begin
      C := AContainer.Controls[I];
      if C is TEdit then
        TUITheme.ApplyEditTheme(TEdit(C))
      else if C is TLabel then
        TUITheme.ApplyLabelTheme(TLabel(C), UI_FONT_XS, CLR_TEXT_SECONDARY, True)
      else if C is TComboBox then
        StyleCombo(TComboBox(C))
      else if C is TCheckBox then
      begin
        TCheckBox(C).Font.Name  := UI_FONT_NAME;
        TCheckBox(C).Font.Size  := UI_FONT_SM;
        TCheckBox(C).Font.Color := CLR_TEXT_PRIMARY;
      end;
    end;
  end;
begin
  TUITheme.ApplyFormTheme(Self);
  Color := CLR_BORDER_DEFAULT;

  TUITheme.ApplyPanelTheme(pnlFrame, False);
  pnlFrame.Color := CLR_BG_MAIN;
  TUITheme.ApplyPanelTheme(pnlAccent, False);
  pnlAccent.Color := CLR_ACCENT_PRIMARY;
  TUITheme.ApplyPanelTheme(pnlHeader, False);
  pnlHeader.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;
  TUITheme.ApplyPanelTheme(pnlFooter, False);
  pnlFooter.Color := CLR_BG_DARKEST;

  // Clubs containers
  TUITheme.ApplyPanelTheme(pnlClubsView, False);
  pnlClubsView.Color := CLR_BG_MAIN;
  TUITheme.ApplyPanelTheme(pnlClubLeft, False);
  pnlClubLeft.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlClubFilter, False);
  pnlClubFilter.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlClubRight, True);
  TUITheme.ApplyPanelTheme(pnlClubMedia, False);
  pnlClubMedia.Color := CLR_BG_DARKEST;
  TUITheme.ApplyPanelTheme(pnlClubForm, True);
  TUITheme.ApplyPanelTheme(pnlClubActions, False);
  pnlClubActions.Color := CLR_BG_DARKEST;

  // Players containers
  TUITheme.ApplyPanelTheme(pnlPlayersView, False);
  pnlPlayersView.Color := CLR_BG_MAIN;
  TUITheme.ApplyPanelTheme(pnlPlayerLeft, False);
  pnlPlayerLeft.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlPlayerFilter, False);
  pnlPlayerFilter.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlPlayerRight, True);
  TUITheme.ApplyPanelTheme(pnlPlayerMedia, False);
  pnlPlayerMedia.Color := CLR_BG_DARKEST;
  TUITheme.ApplyPanelTheme(pnlPlayerForm, True);
  TUITheme.ApplyPanelTheme(pnlPlayerActions, False);
  pnlPlayerActions.Color := CLR_BG_DARKEST;

  StyleEditsIn(pnlClubFilter);
  StyleEditsIn(pnlClubForm);
  StyleEditsIn(pnlPlayerFilter);
  StyleEditsIn(pnlPlayerForm);

  TUITheme.ApplyLabelTheme(lblTitle, UI_FONT_XL, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSubtitle, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblClubMediaTitle, UI_FONT_MD, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblClubLogoStatus, UI_FONT_XS, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblPlayerMediaTitle, UI_FONT_MD, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblPlayerPhotoStatus, UI_FONT_XS, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblAttrsTitle, UI_FONT_XS, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblStatus, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  StyleList(lstClubs, 38);
  StyleList(lstPlayers, 36);
  TCyberButtonStyler.ApplyTo(Self)
end;

procedure TFrmDataEditor.PopulateLeagueCombos;
var
  I: Integer;
  L: TLeague;
begin
  FUpdatingUI := True;
  try
    cbClubLeagueFilter.Items.BeginUpdate;
    cbClubLeague.Items.BeginUpdate;
    try
      cbClubLeagueFilter.Items.Clear;
      cbClubLeague.Items.Clear;
      cbClubLeagueFilter.Items.Add('All Leagues');

      if FState <> nil then
      begin
        SetLength(FLeagueIds, FState.Leagues.Count);
        for I := 0 to FState.Leagues.Count - 1 do
        begin
          L := FState.Leagues[I];
          FLeagueIds[I] := L.Id;
          cbClubLeagueFilter.Items.Add(L.Name);
          cbClubLeague.Items.Add(L.Name);
        end;
      end
      else
        SetLength(FLeagueIds, 0);

      cbClubLeagueFilter.ItemIndex := 0;
      if cbClubLeague.Items.Count > 0 then
        cbClubLeague.ItemIndex := 0;
    finally
      cbClubLeague.Items.EndUpdate;
      cbClubLeagueFilter.Items.EndUpdate;
    end;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFrmDataEditor.PopulateClubCombos;
var
  I: Integer;
  C: TClub;
begin
  FUpdatingUI := True;
  try
    cbPlayerClubFilter.Items.BeginUpdate;
    cbPlayerClub.Items.BeginUpdate;
    try
      cbPlayerClubFilter.Items.Clear;
      cbPlayerClub.Items.Clear;

      cbPlayerClubFilter.Items.Add('All Clubs');
      cbPlayerClubFilter.Items.Add('Free Agents');
      cbPlayerClub.Items.Add('Free Agent');

      if FState <> nil then
      begin
        SetLength(FClubIds, FState.Clubs.Count);
        for I := 0 to FState.Clubs.Count - 1 do
        begin
          C := FState.Clubs[I];
          FClubIds[I] := C.Id;
          cbPlayerClubFilter.Items.Add(C.Name);
          cbPlayerClub.Items.Add(C.Name);
        end;
      end
      else
        SetLength(FClubIds, 0);

      cbPlayerClubFilter.ItemIndex := 0;
      cbPlayerClub.ItemIndex       := 0;
    finally
      cbPlayerClub.Items.EndUpdate;
      cbPlayerClubFilter.Items.EndUpdate;
    end;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFrmDataEditor.SwitchTab(ATab: TDataEditorTab);
begin
  FActiveTab := ATab;

  if ATab = detClubs then
  begin
    btnTabClubs.Font.Style   := [fsBold];
    btnTabPlayers.Font.Style := [];
    pnlClubsView.Visible     := True;
    pnlPlayersView.Visible   := False;
    RebuildClubList;
  end
  else
  begin
    btnTabClubs.Font.Style   := [];
    btnTabPlayers.Font.Style := [fsBold];
    pnlClubsView.Visible     := False;
    pnlPlayersView.Visible   := True;
    PopulateClubCombos;
    RebuildPlayerList;
  end;
end;

procedure TFrmDataEditor.SetStatus(const AMsg: string; AColor: TColor);
begin
  lblStatus.Caption    := AMsg;
  lblStatus.Font.Color := AColor;
end;

function TFrmDataEditor.ParseIntRange(const AStr: string; AMin, AMax,
  ADefault: Integer): Integer;
var
  V: Integer;
begin
  if TryStrToInt(Trim(AStr), V) then
    Result := ClampInt(V, AMin, AMax)
  else
    Result := ADefault;
end;

function TFrmDataEditor.ParseInt64Min(const AStr: string; AMin,
  ADefault: Int64): Int64;
var
  V: Int64;
begin
  if TryStrToInt64(Trim(AStr), V) then
  begin
    if V < AMin then Result := AMin else Result := V;
  end
  else
    Result := ADefault;
end;

function TFrmDataEditor.NextClubId: Integer;
var
  I: Integer;
begin
  Result := 1;
  if FState = nil then
    Exit;
  for I := 0 to FState.Clubs.Count - 1 do
    if FState.Clubs[I].Id >= Result then
      Result := FState.Clubs[I].Id + 1;
end;

function TFrmDataEditor.NextPlayerId: Integer;
var
  I: Integer;
begin
  Result := 1;
  if FState = nil then
    Exit;
  for I := 0 to FState.Players.Count - 1 do
    if FState.Players[I].Id >= Result then
      Result := FState.Players[I].Id + 1;
end;

function TFrmDataEditor.ClubHasFixtures(AClubId: Integer): Boolean;
var
  I: Integer;
  F: TFixture;
begin
  Result := False;
  if (FState = nil) or (AClubId <= 0) then
    Exit;
  for I := 0 to FState.Fixtures.Count - 1 do
  begin
    F := FState.Fixtures[I];
    if (F <> nil) and F.InvolvesClub(AClubId) then
      Exit(True);
  end;
end;

procedure TFrmDataEditor.InitializeEditor(AState: TGameState;
  AStartOnPlayers: Boolean);
begin
  FDataChanged := False;
  if AState <> nil then
    FState := AState
  else
    FState := GameState;

  AssetManager.EnsureDirectories;
  PopulateLeagueCombos;
  PopulateClubCombos;

  if AStartOnPlayers then
    SwitchTab(detPlayers)
  else
    SwitchTab(detClubs);
end;

{ ======================== CLUBS & LOGOS ======================== }

procedure TFrmDataEditor.RebuildClubList(APreserveClubId: Integer);
var
  I, TotalC, LeagueFilterId, SelIdx: Integer;
  Query: string;
  C: TClub;
begin
  FVisibleClubCount := 0;
  SelIdx := -1;

  if FState <> nil then
  begin
    TotalC := FState.Clubs.Count;
    if Length(FVisibleClubs) < TotalC then
      SetLength(FVisibleClubs, TotalC);

    LeagueFilterId := 0;
    if (cbClubLeagueFilter.ItemIndex > 0) and
       (cbClubLeagueFilter.ItemIndex <= Length(FLeagueIds)) then
      LeagueFilterId := FLeagueIds[cbClubLeagueFilter.ItemIndex - 1];

    Query := LowerCase(Trim(edtClubSearch.Text));

    for I := 0 to TotalC - 1 do
    begin
      C := FState.Clubs[I];
      if C = nil then
        Continue;
      if (LeagueFilterId > 0) and (C.LeagueId <> LeagueFilterId) then
        Continue;
      if (Query <> '') and (Pos(Query, LowerCase(C.Name)) = 0) and
         (Pos(Query, LowerCase(C.ShortName)) = 0) then
        Continue;

      if (APreserveClubId > 0) and (C.Id = APreserveClubId) then
        SelIdx := FVisibleClubCount;
      FVisibleClubs[FVisibleClubCount] := C;
      Inc(FVisibleClubCount);
    end;
  end;

  FUpdatingUI := True;
  try
    lstClubs.Items.BeginUpdate;
    try
      lstClubs.Items.Clear;
      for I := 0 to FVisibleClubCount - 1 do
        lstClubs.Items.Add('');
    finally
      lstClubs.Items.EndUpdate;
    end;

    if FVisibleClubCount > 0 then
    begin
      if SelIdx < 0 then
        SelIdx := 0;
      lstClubs.ItemIndex := SelIdx;
      LoadClubIntoForm(FVisibleClubs[SelIdx]);
    end
    else
    begin
      lstClubs.ItemIndex := -1;
      ClearClubFormForNew;
    end;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFrmDataEditor.LoadClubIntoForm(AClub: TClub);
var
  I: Integer;
  HasLogo: Boolean;
begin
  FSelectedClub := AClub;
  FClubIsNew    := AClub = nil;

  if AClub = nil then
  begin
    ClearClubFormForNew;
    Exit;
  end;

  edtClubName.Text     := AClub.Name;
  edtClubShort.Text    := AClub.ShortName;
  edtClubStadium.Text  := AClub.StadiumName;
  edtClubCap.Text      := IntToStr(AClub.StadiumCapacity);
  edtClubRep.Text      := IntToStr(AClub.Reputation);
  edtClubCash.Text     := IntToStr(AClub.CashBalance);
  edtClubTransfer.Text := IntToStr(AClub.TransferBudget);
  edtClubWage.Text     := IntToStr(AClub.WageBudgetWeekly);

  cbClubLeague.ItemIndex := 0;
  for I := 0 to Length(FLeagueIds) - 1 do
    if FLeagueIds[I] = AClub.LeagueId then
    begin
      cbClubLeague.ItemIndex := I;
      Break;
    end;

  HasLogo := AssetManager.HasClubLogo(AClub.Id);
  lblClubMediaTitle.Caption := AClub.Name + ' (ID #' + IntToStr(AClub.Id) + ')';
  if HasLogo then
    lblClubLogoStatus.Caption := 'Custom Logo: club_' + IntToStr(AClub.Id) + '.png (128x128)'
  else
    lblClubLogoStatus.Caption := 'Using default crest (upload PNG/JPG to customize)';

  btnUploadLogo.Enabled := True;
  btnDeleteLogo.Enabled := HasLogo;
  btnClubDelete.Enabled := (FState = nil) or (AClub.Id <> FState.UserClubId);
  btnClubSave.Caption   := 'Save Club Changes';

  pbClubLogo.Invalidate;
end;

procedure TFrmDataEditor.ClearClubFormForNew;
begin
  FSelectedClub        := nil;
  FClubIsNew           := True;
  edtClubName.Text     := '';
  edtClubShort.Text    := '';
  edtClubStadium.Text  := 'Municipal Stadium';
  edtClubCap.Text      := '25000';
  edtClubRep.Text      := '60';
  edtClubCash.Text     := '5000000';
  edtClubTransfer.Text := '2000000';
  edtClubWage.Text     := '45000';

  if cbClubLeague.Items.Count > 0 then
    cbClubLeague.ItemIndex := 0;

  lblClubMediaTitle.Caption := 'New Club Profile';
  lblClubLogoStatus.Caption := 'Save club first to enable logo upload';
  btnUploadLogo.Enabled     := False;
  btnDeleteLogo.Enabled     := False;
  btnClubDelete.Enabled     := False;
  btnClubSave.Caption       := 'Create Club';

  pbClubLogo.Invalidate;
end;

procedure TFrmDataEditor.ClubFilterChange(Sender: TObject);
begin
  if not FUpdatingUI then
    RebuildClubList;
end;

procedure TFrmDataEditor.lstClubsDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  Club: TClub;
  BgClr: TColor;
  LogoR, NameR, RepR: TRect;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FVisibleClubCount) then
    Exit;

  Club := FVisibleClubs[Index];
  if Club = nil then
    Exit;

  C := lstClubs.Canvas;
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

  LogoR := Rect(ARect.Left + 8, ARect.Top + 5, ARect.Left + 36, ARect.Bottom - 5);
  AssetManager.DrawClubLogo(C, LogoR, Club.Id, Club.ShortName, CLR_ACCENT_INFO);

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  RepR := Rect(ARect.Right - 44, ARect.Top, ARect.Right - 8, ARect.Bottom);
  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_XS;
  C.Font.Style  := [fsBold];
  C.Font.Color  := TStatusColors.ForOverall(Club.Reputation);
  TS.Alignment  := taRightJustify;
  C.TextRect(RepR, RepR.Left, RepR.Top, 'R ' + IntToStr(Club.Reputation), TS);

  NameR := Rect(LogoR.Right + 8, ARect.Top, RepR.Left - 6, ARect.Bottom);
  C.Font.Size  := UI_FONT_SM;
  C.Font.Color := CLR_TEXT_PRIMARY;
  TS.Alignment := taLeftJustify;
  C.TextRect(NameR, NameR.Left, NameR.Top, Club.Name + ' (' + Club.ShortName + ')', TS);
end;

procedure TFrmDataEditor.lstClubsSelectionChange(Sender: TObject; User: Boolean);
var
  Idx: Integer;
begin
  if FUpdatingUI then
    Exit;
  Idx := lstClubs.ItemIndex;
  if (Idx >= 0) and (Idx < FVisibleClubCount) then
    LoadClubIntoForm(FVisibleClubs[Idx]);
end;

procedure TFrmDataEditor.pbClubLogoPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
begin
  C := pbClubLogo.Canvas;
  R := Rect(0, 0, pbClubLogo.Width, pbClubLogo.Height);
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_PANEL;
  C.FillRect(R);

  C.Pen.Style := psSolid;
  C.Pen.Color := CLR_BORDER_DEFAULT;
  C.Rectangle(R);

  InflateRect(R, -6, -6);
  if FSelectedClub <> nil then
    AssetManager.DrawClubLogo(C, R, FSelectedClub.Id, FSelectedClub.ShortName, CLR_ACCENT_INFO)
  else
    AssetManager.DrawClubLogo(C, R, 0, 'NEW', CLR_BORDER_DEFAULT);
end;

procedure TFrmDataEditor.btnUploadLogoClick(Sender: TObject);
var
  ErrMsg: string;
begin
  if FSelectedClub = nil then
    Exit;

  if not dlgOpenImage.Execute then
    Exit;

  if AssetManager.ImportClubLogo(FSelectedClub.Id, dlgOpenImage.FileName, ErrMsg) then
  begin
    FDataChanged := True;
    LoadClubIntoForm(FSelectedClub);
    lstClubs.Invalidate;
    SetStatus('Logo uploaded and standardized to 128x128 PNG.', CLR_STATUS_SUCCESS);
  end
  else
    TFrmConfirmDialog.ShowInfo('Upload Failed', ErrMsg, 'OK', Self);
end;

procedure TFrmDataEditor.btnDeleteLogoClick(Sender: TObject);
begin
  if FSelectedClub = nil then
    Exit;

  if TFrmConfirmDialog.ConfirmDanger(
    'Remove Club Logo',
    'Delete custom logo file for ' + FSelectedClub.Name + '?',
    'Remove', Self
  ) then
  begin
    AssetManager.DeleteClubLogo(FSelectedClub.Id);
    FDataChanged := True;
    LoadClubIntoForm(FSelectedClub);
    lstClubs.Invalidate;
    SetStatus('Custom club logo removed.', CLR_STATUS_WARNING);
  end;
end;

procedure TFrmDataEditor.btnClubNewClick(Sender: TObject);
begin
  lstClubs.ItemIndex := -1;
  ClearClubFormForNew;
  edtClubName.SetFocus;
  SetStatus('Creating new club profile...', CLR_ACCENT_INFO);
end;

procedure TFrmDataEditor.btnClubSaveClick(Sender: TObject);
var
  C: TClub;
  OldLeague, NewLeague: TLeague;
  NewLeagueId, OldLeagueId: Integer;
  CName, CShort: string;
begin
  if FState = nil then
    Exit;

  CName  := Trim(edtClubName.Text);
  CShort := UpperCase(Copy(Trim(edtClubShort.Text), 1, 5));
  if Length(CName) < 2 then
  begin
    SetStatus('Club name must be at least 2 characters.', CLR_STATUS_DANGER);
    edtClubName.SetFocus;
    Exit;
  end;
  if CShort = '' then
    CShort := UpperCase(Copy(CName, 1, 3));

  NewLeagueId := 0;
  if (cbClubLeague.ItemIndex >= 0) and (cbClubLeague.ItemIndex < Length(FLeagueIds)) then
    NewLeagueId := FLeagueIds[cbClubLeague.ItemIndex];

  if FClubIsNew or (FSelectedClub = nil) then
  begin
    C := TClub.Create;
    C.Id              := NextClubId;
    C.LeagueId        := NewLeagueId;
    C.BoardTargetRank := 10;
    FState.Clubs.Add(C);

    NewLeague := FState.FindLeagueById(NewLeagueId);
    if NewLeague <> nil then
      NewLeague.Clubs.Add(C);

    FSelectedClub := C;
    FClubIsNew    := False;
  end
  else
  begin
    C := FSelectedClub;
    OldLeagueId := C.LeagueId;
    if (OldLeagueId <> NewLeagueId) and (not ClubHasFixtures(C.Id)) then
    begin
      OldLeague := FState.FindLeagueById(OldLeagueId);
      if OldLeague <> nil then
        OldLeague.Clubs.Remove(C);
      NewLeague := FState.FindLeagueById(NewLeagueId);
      if NewLeague <> nil then
        NewLeague.Clubs.Add(C);
      C.LeagueId := NewLeagueId;
    end;
  end;

  C.Name             := CName;
  C.ShortName        := CShort;
  C.StadiumName      := Trim(edtClubStadium.Text);
  C.StadiumCapacity  := ParseIntRange(edtClubCap.Text, 1000, 150000, 25000);
  C.Reputation       := Byte(ParseIntRange(edtClubRep.Text, 1, 99, 60));
  C.CashBalance      := ParseInt64Min(edtClubCash.Text, -100000000, 5000000);
  C.TransferBudget   := ParseInt64Min(edtClubTransfer.Text, 0, 2000000);
  C.WageBudgetWeekly := ParseIntRange(edtClubWage.Text, 1000, 50000000, 45000);

  FState.MarkDirty;
  FDataChanged := True;
  RebuildClubList(C.Id);
  SetStatus('Club "' + C.Name + '" saved.', CLR_STATUS_SUCCESS);
end;

procedure TFrmDataEditor.btnClubDeleteClick(Sender: TObject);
var
  C: TClub;
  L: TLeague;
  I: Integer;
begin
  if (FState = nil) or (FSelectedClub = nil) then
    Exit;

  C := FSelectedClub;
  if C.Id = FState.UserClubId then
  begin
    TFrmConfirmDialog.ShowInfo('Protected Club', 'Cannot delete the currently managed club.', 'OK', Self);
    Exit;
  end;

  if ClubHasFixtures(C.Id) then
  begin
    TFrmConfirmDialog.ShowInfo(
      'Active Fixtures Detected',
      'Cannot delete "' + C.Name + '" while it has scheduled/played fixtures in this career.',
      'OK', Self
    );
    Exit;
  end;

  if not TFrmConfirmDialog.ConfirmDanger(
    'Delete Club',
    'Delete "' + C.Name + '" and move its players to Free Agency?',
    'Delete Club', Self
  ) then
    Exit;

  for I := 0 to FState.Players.Count - 1 do
    if FState.Players[I].ClubId = C.Id then
      FState.Players[I].ClubId := 0;

  L := FState.FindLeagueById(C.LeagueId);
  if L <> nil then
    L.Clubs.Remove(C);

  AssetManager.DeleteClubLogo(C.Id);
  FState.Clubs.Remove(C);
  FSelectedClub := nil;
  FState.MarkDirty;
  FDataChanged := True;

  RebuildClubList;
  SetStatus('Club deleted.', CLR_STATUS_WARNING);
end;

{ ======================== PLAYERS & PHOTOS ======================== }

procedure TFrmDataEditor.RebuildPlayerList(APreservePlayerId: Integer);
var
  I, TotalP, ClubFilterMode, ClubFilterId, PosFilterIdx, SelIdx, OrdPos: Integer;
  Query: string;
  P: TPlayer;
begin
  FVisiblePlayerCount := 0;
  SelIdx := -1;

  if FState <> nil then
  begin
    TotalP := FState.Players.Count;
    if Length(FVisiblePlayers) < TotalP then
      SetLength(FVisiblePlayers, TotalP);

    ClubFilterMode := cbPlayerClubFilter.ItemIndex; // 0=All, 1=Free Agents, 2+=Club
    ClubFilterId   := 0;
    if (ClubFilterMode >= 2) and ((ClubFilterMode - 2) < Length(FClubIds)) then
      ClubFilterId := FClubIds[ClubFilterMode - 2];

    PosFilterIdx := cbPlayerPosFilter.ItemIndex;
    Query        := LowerCase(Trim(edtPlayerSearch.Text));

    for I := 0 to TotalP - 1 do
    begin
      P := FState.Players[I];
      if (P = nil) or P.IsRetired then
        Continue;

      if ClubFilterMode = 1 then
      begin
        if P.ClubId > 0 then Continue;
      end
      else if ClubFilterMode >= 2 then
      begin
        if P.ClubId <> ClubFilterId then Continue;
      end;

      if PosFilterIdx > 0 then
      begin
        OrdPos := Ord(P.Position);
        case PosFilterIdx of
          1: if P.Position <> posGK then Continue;
          2: if (P.Position = posGK) or (OrdPos > 4) then Continue;
          3: if (OrdPos < 5) or (OrdPos > 9) then Continue;
          4: if OrdPos < 10 then Continue;
        end;
      end;

      if (Query <> '') and (Pos(Query, LowerCase(P.GetFullName)) = 0) and
         (Pos(Query, LowerCase(PosToStr(P.Position))) = 0) then
        Continue;

      if (APreservePlayerId > 0) and (P.Id = APreservePlayerId) then
        SelIdx := FVisiblePlayerCount;
      FVisiblePlayers[FVisiblePlayerCount] := P;
      Inc(FVisiblePlayerCount);

      if FVisiblePlayerCount >= MAX_EDITOR_PLAYER_ROWS then
        Break;
    end;
  end;

  FUpdatingUI := True;
  try
    lstPlayers.Items.BeginUpdate;
    try
      lstPlayers.Items.Clear;
      for I := 0 to FVisiblePlayerCount - 1 do
        lstPlayers.Items.Add('');
    finally
      lstPlayers.Items.EndUpdate;
    end;

    if FVisiblePlayerCount > 0 then
    begin
      if SelIdx < 0 then
        SelIdx := 0;
      lstPlayers.ItemIndex := SelIdx;
      LoadPlayerIntoForm(FVisiblePlayers[SelIdx]);
    end
    else
    begin
      lstPlayers.ItemIndex := -1;
      ClearPlayerFormForNew;
    end;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFrmDataEditor.LoadPlayerIntoForm(APlayer: TPlayer);
var
  I: Integer;
  HasPhoto: Boolean;
begin
  FSelectedPlayer := APlayer;
  FPlayerIsNew    := APlayer = nil;

  if APlayer = nil then
  begin
    ClearPlayerFormForNew;
    Exit;
  end;

  edtFirstName.Text      := APlayer.FirstName;
  edtLastName.Text       := APlayer.LastName;
  edtNationality.Text    := APlayer.Nationality;
  cbPlayerPos.ItemIndex  := ClampInt(Ord(APlayer.Position), 0, cbPlayerPos.Items.Count - 1);
  edtPlayerAge.Text      := IntToStr(APlayer.Age);
  edtPlayerShirt.Text    := IntToStr(APlayer.ShirtNumber);
  edtPlayerPot.Text      := IntToStr(APlayer.Potential);
  edtPlayerValue.Text    := IntToStr(APlayer.MarketValue);
  edtPlayerWage.Text     := IntToStr(APlayer.WageWeekly);
  edtPlayerContract.Text := IntToStr(APlayer.ContractEndYear);
  chkIsAcademy.Checked   := APlayer.IsAcademy;

  cbPlayerClub.ItemIndex := 0;
  if APlayer.ClubId > 0 then
    for I := 0 to Length(FClubIds) - 1 do
      if FClubIds[I] = APlayer.ClubId then
      begin
        cbPlayerClub.ItemIndex := I + 1;
        Break;
      end;

  edtAttrPace.Text          := IntToStr(APlayer.Attr.Pace);
  edtAttrStamina.Text       := IntToStr(APlayer.Attr.Stamina);
  edtAttrStrength.Text      := IntToStr(APlayer.Attr.Strength);
  edtAttrFinishing.Text     := IntToStr(APlayer.Attr.Finishing);
  edtAttrDribbling.Text     := IntToStr(APlayer.Attr.Dribbling);
  edtAttrPassing.Text       := IntToStr(APlayer.Attr.Passing);
  edtAttrVision.Text        := IntToStr(APlayer.Attr.Vision);
  edtAttrTackling.Text      := IntToStr(APlayer.Attr.Tackling);
  edtAttrPositioning.Text   := IntToStr(APlayer.Attr.Positioning);
  edtAttrReflexes.Text      := IntToStr(APlayer.Attr.Reflexes);
  edtAttrComposure.Text     := IntToStr(APlayer.Attr.Composure);
  edtAttrTeamwork.Text      := IntToStr(APlayer.Attr.Teamwork);
  edtAttrDetermination.Text := IntToStr(APlayer.Attr.Determination);

  HasPhoto := AssetManager.HasPlayerPhoto(APlayer.Id);
  lblPlayerMediaTitle.Caption :=
    APlayer.GetFullName + ' (ID #' + IntToStr(APlayer.Id) +
    ', OVR ' + IntToStr(APlayer.GetOverallRating) + ')';
  if HasPhoto then
    lblPlayerPhotoStatus.Caption := 'Custom Photo: player_' + IntToStr(APlayer.Id) + '.png (160x160)'
  else
    lblPlayerPhotoStatus.Caption := 'Using default portrait (upload PNG/JPG to customize)';

  btnUploadPhoto.Enabled  := True;
  btnDeletePhoto.Enabled  := HasPhoto;
  btnPlayerDelete.Enabled := True;
  btnPlayerSave.Caption   := 'Save Player Changes';

  pbPlayerPhoto.Invalidate;
end;

procedure TFrmDataEditor.ClearPlayerFormForNew;
var
  DefYear: Integer;
begin
  FSelectedPlayer := nil;
  FPlayerIsNew    := True;

  if FState <> nil then DefYear := FState.SeasonYear + 3 else DefYear := 2029;

  edtFirstName.Text      := '';
  edtLastName.Text       := '';
  edtNationality.Text    := 'IDN';
  cbPlayerPos.ItemIndex  := 0;
  cbPlayerClub.ItemIndex := 0;
  edtPlayerAge.Text      := '20';
  edtPlayerShirt.Text    := '19';
  edtPlayerPot.Text      := '78';
  edtPlayerValue.Text    := '500000';
  edtPlayerWage.Text     := '2500';
  edtPlayerContract.Text := IntToStr(DefYear);
  chkIsAcademy.Checked   := False;

  edtAttrPace.Text          := '65';
  edtAttrStamina.Text       := '65';
  edtAttrStrength.Text      := '62';
  edtAttrFinishing.Text     := '60';
  edtAttrDribbling.Text     := '62';
  edtAttrPassing.Text       := '64';
  edtAttrVision.Text        := '62';
  edtAttrTackling.Text      := '60';
  edtAttrPositioning.Text   := '63';
  edtAttrReflexes.Text      := '45';
  edtAttrComposure.Text     := '62';
  edtAttrTeamwork.Text      := '65';
  edtAttrDetermination.Text := '68';

  lblPlayerMediaTitle.Caption  := 'New Player Profile';
  lblPlayerPhotoStatus.Caption := 'Save player first to enable photo upload';
  btnUploadPhoto.Enabled       := False;
  btnDeletePhoto.Enabled       := False;
  btnPlayerDelete.Enabled      := False;
  btnPlayerSave.Caption        := 'Create Player';

  pbPlayerPhoto.Invalidate;
end;

procedure TFrmDataEditor.MovePlayerClubMembership(APlayer: TPlayer;
  AOldClubId, ANewClubId: Integer);
var
  OldClub, NewClub: TClub;
begin
  if (FState = nil) or (APlayer = nil) or (AOldClubId = ANewClubId) then
    Exit;

  if AOldClubId > 0 then
  begin
    OldClub := FState.FindClubById(AOldClubId);
    if OldClub <> nil then
      OldClub.Squad.Remove(APlayer);
  end;

  if ANewClubId > 0 then
  begin
    NewClub := FState.FindClubById(ANewClubId);
    if (NewClub <> nil) and (NewClub.Squad.IndexOf(APlayer) < 0) then
      NewClub.Squad.Add(APlayer);
  end;

  APlayer.ClubId := ANewClubId;
end;

procedure TFrmDataEditor.PlayerFilterChange(Sender: TObject);
begin
  if not FUpdatingUI then
    RebuildPlayerList;
end;

procedure TFrmDataEditor.lstPlayersDrawItem(Control: TWinControl;
  Index: Integer; ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  P: TPlayer;
  BgClr: TColor;
  PosPair: TStatusColorPair;
  PosR, NameR, OvrR: TRect;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FVisiblePlayerCount) then
    Exit;

  P := FVisiblePlayers[Index];
  if P = nil then
    Exit;

  C := lstPlayers.Canvas;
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

  PosR := Rect(ARect.Left + 8, ARect.Top + 6, ARect.Left + 46, ARect.Bottom - 7);
  PosPair := TStatusColors.ForPosition(P.Position);
  C.Font.Name  := UI_FONT_NAME;
  C.Font.Size  := UI_FONT_XS;
  C.Font.Style := [fsBold];
  TUITheme.DrawBadge(C, PosR, PosToStr(P.Position), PosPair.Bg, PosPair.Fg);

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  OvrR := Rect(ARect.Right - 42, ARect.Top, ARect.Right - 8, ARect.Bottom);
  C.Brush.Style := bsClear;
  C.Font.Size   := UI_FONT_SM;
  C.Font.Color  := TStatusColors.ForOverall(P.GetOverallRating);
  TS.Alignment  := taRightJustify;
  C.TextRect(OvrR, OvrR.Left, OvrR.Top, IntToStr(P.GetOverallRating), TS);

  NameR := Rect(PosR.Right + 8, ARect.Top, OvrR.Left - 6, ARect.Bottom);
  C.Font.Color := CLR_TEXT_PRIMARY;
  TS.Alignment := taLeftJustify;
  C.TextRect(NameR, NameR.Left, NameR.Top, P.GetFullName, TS);
end;

procedure TFrmDataEditor.lstPlayersSelectionChange(Sender: TObject;
  User: Boolean);
var
  Idx: Integer;
begin
  if FUpdatingUI then
    Exit;
  Idx := lstPlayers.ItemIndex;
  if (Idx >= 0) and (Idx < FVisiblePlayerCount) then
    LoadPlayerIntoForm(FVisiblePlayers[Idx]);
end;

procedure TFrmDataEditor.pbPlayerPhotoPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
begin
  C := pbPlayerPhoto.Canvas;
  R := Rect(0, 0, pbPlayerPhoto.Width, pbPlayerPhoto.Height);
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_PANEL;
  C.FillRect(R);

  if FSelectedPlayer <> nil then
    AssetManager.DrawPlayerPhoto(C, R, FSelectedPlayer.Id, CLR_BORDER_DEFAULT)
  else
    AssetManager.DrawPlayerPhoto(C, R, 0, CLR_BORDER_DEFAULT);
end;

procedure TFrmDataEditor.btnUploadPhotoClick(Sender: TObject);
var
  ErrMsg: string;
begin
  if FSelectedPlayer = nil then
    Exit;

  if not dlgOpenImage.Execute then
    Exit;

  if AssetManager.ImportPlayerPhoto(FSelectedPlayer.Id, dlgOpenImage.FileName, ErrMsg) then
  begin
    FDataChanged := True;
    LoadPlayerIntoForm(FSelectedPlayer);
    SetStatus('Player photo uploaded and cropped to 160x160 PNG.', CLR_STATUS_SUCCESS);
  end
  else
    TFrmConfirmDialog.ShowInfo('Upload Failed', ErrMsg, 'OK', Self);
end;

procedure TFrmDataEditor.btnDeletePhotoClick(Sender: TObject);
begin
  if FSelectedPlayer = nil then
    Exit;

  if TFrmConfirmDialog.ConfirmDanger(
    'Remove Player Photo',
    'Delete custom photo file for ' + FSelectedPlayer.GetFullName + '?',
    'Remove', Self
  ) then
  begin
    AssetManager.DeletePlayerPhoto(FSelectedPlayer.Id);
    FDataChanged := True;
    LoadPlayerIntoForm(FSelectedPlayer);
    SetStatus('Custom player photo removed.', CLR_STATUS_WARNING);
  end;
end;

procedure TFrmDataEditor.btnPlayerNewClick(Sender: TObject);
begin
  lstPlayers.ItemIndex := -1;
  ClearPlayerFormForNew;
  edtFirstName.SetFocus;
  SetStatus('Creating new player profile...', CLR_ACCENT_INFO);
end;

procedure TFrmDataEditor.btnPlayerSaveClick(Sender: TObject);
var
  P: TPlayer;
  FName, LName, Nat: string;
  OldClubId, NewClubId, SeasonYr: Integer;
begin
  if FState = nil then
    Exit;

  FName := Trim(edtFirstName.Text);
  LName := Trim(edtLastName.Text);
  Nat   := UpperCase(Copy(Trim(edtNationality.Text), 1, 3));
  if (FName = '') or (LName = '') then
  begin
    SetStatus('First Name and Last Name are required.', CLR_STATUS_DANGER);
    edtFirstName.SetFocus;
    Exit;
  end;
  if Nat = '' then
    Nat := 'INT';

  NewClubId := 0;
  if (cbPlayerClub.ItemIndex > 0) and ((cbPlayerClub.ItemIndex - 1) < Length(FClubIds)) then
    NewClubId := FClubIds[cbPlayerClub.ItemIndex - 1];

  SeasonYr := FState.SeasonYear;

  if FPlayerIsNew or (FSelectedPlayer = nil) then
  begin
    P := TPlayer.Create;
    P.Id             := NextPlayerId;
    P.Condition      := 100.0;
    P.MatchSharpness := 75;
    P.Morale         := 75;
    P.ClubId         := 0;
    FState.Players.Add(P);
    OldClubId        := 0;
    FSelectedPlayer  := P;
    FPlayerIsNew     := False;
  end
  else
  begin
    P         := FSelectedPlayer;
    OldClubId := P.ClubId;
  end;

  P.FirstName       := FName;
  P.LastName        := LName;
  P.Nationality     := Nat;
  P.Position        := TPlayerPosition(ClampInt(cbPlayerPos.ItemIndex, 0, Ord(High(TPlayerPosition))));
  P.Age             := Byte(ParseIntRange(edtPlayerAge.Text, 15, 45, 22));
  P.ShirtNumber     := Byte(ParseIntRange(edtPlayerShirt.Text, 1, 99, 19));
  P.Potential       := Byte(ParseIntRange(edtPlayerPot.Text, 1, 99, 75));
  P.MarketValue     := ParseInt64Min(edtPlayerValue.Text, 0, 250000);
  P.WageWeekly      := ParseIntRange(edtPlayerWage.Text, 250, 2000000, 1500);
  P.ContractEndYear := SmallInt(ParseIntRange(edtPlayerContract.Text, SeasonYr, SeasonYr + 10, SeasonYr + 2));
  P.IsAcademy       := chkIsAcademy.Checked;

  P.Attr.Pace          := Byte(ParseIntRange(edtAttrPace.Text, 1, 99, 60));
  P.Attr.Stamina       := Byte(ParseIntRange(edtAttrStamina.Text, 1, 99, 60));
  P.Attr.Strength      := Byte(ParseIntRange(edtAttrStrength.Text, 1, 99, 60));
  P.Attr.Finishing     := Byte(ParseIntRange(edtAttrFinishing.Text, 1, 99, 60));
  P.Attr.Dribbling     := Byte(ParseIntRange(edtAttrDribbling.Text, 1, 99, 60));
  P.Attr.Passing       := Byte(ParseIntRange(edtAttrPassing.Text, 1, 99, 60));
  P.Attr.Vision        := Byte(ParseIntRange(edtAttrVision.Text, 1, 99, 60));
  P.Attr.Tackling      := Byte(ParseIntRange(edtAttrTackling.Text, 1, 99, 60));
  P.Attr.Positioning   := Byte(ParseIntRange(edtAttrPositioning.Text, 1, 99, 60));
  P.Attr.Reflexes      := Byte(ParseIntRange(edtAttrReflexes.Text, 1, 99, 50));
  P.Attr.Composure     := Byte(ParseIntRange(edtAttrComposure.Text, 1, 99, 60));
  P.Attr.Teamwork      := Byte(ParseIntRange(edtAttrTeamwork.Text, 1, 99, 60));
  P.Attr.Determination := Byte(ParseIntRange(edtAttrDetermination.Text, 1, 99, 60));

  MovePlayerClubMembership(P, OldClubId, NewClubId);

  FState.MarkDirty;
  FDataChanged := True;
  RebuildPlayerList(P.Id);
  SetStatus('Player "' + P.GetFullName + '" saved.', CLR_STATUS_SUCCESS);
end;

procedure TFrmDataEditor.btnPlayerDeleteClick(Sender: TObject);
var
  P: TPlayer;
begin
  if (FState = nil) or (FSelectedPlayer = nil) then
    Exit;

  P := FSelectedPlayer;
  if not TFrmConfirmDialog.ConfirmDanger(
    'Remove Player',
    'Remove "' + P.GetFullName + '" from active play and delete custom photo?',
    'Remove Player', Self
  ) then
    Exit;

  MovePlayerClubMembership(P, P.ClubId, 0);
  AssetManager.DeletePlayerPhoto(P.Id);

  // Soft-retire if player has season stats to preserve historical references; hard-delete otherwise
  if P.AppearancesSeason > 0 then
    P.IsRetired := True
  else
    FState.Players.Remove(P);

  FSelectedPlayer := nil;
  FState.MarkDirty;
  FDataChanged := True;

  RebuildPlayerList;
  SetStatus('Player removed.', CLR_STATUS_WARNING);
end;

procedure TFrmDataEditor.btnTabClubsClick(Sender: TObject);
begin
  SwitchTab(detClubs);
end;

procedure TFrmDataEditor.btnTabPlayersClick(Sender: TObject);
begin
  SwitchTab(detPlayers);
end;

procedure TFrmDataEditor.btnCloseClick(Sender: TObject);
begin
  ModalResult := mrClose;
end;

class function TFrmDataEditor.Execute(AState: TGameState;
  AStartOnPlayers: Boolean; AOwner: TComponent): Boolean;
var
  Frm: TFrmDataEditor;
begin
  Frm := TFrmDataEditor.Create(AOwner);
  try
    Frm.InitializeEditor(AState, AStartOnPlayers);
    Frm.ShowModal;
    Result := Frm.DataChanged;
  finally
    Frm.Free;
  end;
end;

end.
