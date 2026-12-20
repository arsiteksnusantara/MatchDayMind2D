unit uFraInbox;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, ExtCtrls, StdCtrls,
  LCLType, Math,
  uAppConstants, uGameTypes,uCtrlCyberButton,
  uModelInbox, uModelTransfer, uGameState,
  uTransferEngine, uInboxGenerator,
  uUITheme, uStatusColors, uFormatHelpers, uFrmConfirmDialog;

type
  TInboxNavigateEvent = procedure(Sender: TObject; AActionType: TInboxActionType;
    ARefId: Integer) of object;

  { High-efficiency Inbox & Notifications Frame for LCL/Win32.
    Uses an owner-drawn TListBox backed by a compact TInboxMessage pointer array
    to avoid string duplication and provide instant category/unread filtering. }
  TFraInbox = class(TFrame)
    pnlTopBar: TPanel;
    lblTitle: TLabel;
    lblSummary: TLabel;
    cbCategory: TComboBox;
    chkUnreadOnly: TCheckBox;
    btnMarkAllRead: TButton;
    btnPrune: TButton;
    pnlBody: TPanel;
    pnlListPane: TPanel;
    lstMessages: TListBox;
    pnlDetailPane: TPanel;
    pnlMsgHeader: TPanel;
    pnlCatBadge: TPanel;
    lblCatBadge: TLabel;
    lblSubject: TLabel;
    lblMeta: TLabel;
    lblActionBadge: TLabel;
    pnlMsgBody: TPanel;
    memBody: TMemo;
    pnlActionBar: TPanel;
    btnActionPrimary: TButton;
    btnActionSecondary: TButton;
    btnToggleRead: TButton;
    btnDeleteMsg: TButton;
    procedure cbCategoryChange(Sender: TObject);
    procedure chkUnreadOnlyChange(Sender: TObject);
    procedure btnMarkAllReadClick(Sender: TObject);
    procedure btnPruneClick(Sender: TObject);
    procedure lstMessagesDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure lstMessagesSelectionChange(Sender: TObject; User: Boolean);
    procedure btnActionPrimaryClick(Sender: TObject);
    procedure btnActionSecondaryClick(Sender: TObject);
    procedure btnToggleReadClick(Sender: TObject);
    procedure btnDeleteMsgClick(Sender: TObject);
  private
    FState: TGameState;
    FVisible: array of TInboxMessage;
    FVisibleCount: Integer;
    FSelectedMsg: TInboxMessage;
    FUpdatingList: Boolean;
    FOnUnreadCountChanged: TNotifyEvent;
    FOnNavigateRequest: TInboxNavigateEvent;

    function ResolveState(AState: TGameState): TGameState; inline;
    procedure ApplyThemeLayout;
    procedure PopulateCategoryFilter;
    function MatchesFilter(AMsg: TInboxMessage): Boolean; inline;
    function FindPendingOffer(AOfferId: Integer): TTransferOffer;
    procedure RebuildVisibleList(APreserveMsg: TInboxMessage = nil);
    procedure UpdateSummaryLabel;
    procedure DisplayMessage(AMsg: TInboxMessage; AMarkAsRead: Boolean);
    procedure NotifyUnreadChanged; inline;
  public
    constructor Create(AOwner: TComponent); override;

    procedure RefreshInbox(AState: TGameState = nil);
    function GetUnreadCount: Integer;
    function GetSelectedMessage: TInboxMessage; inline;

    property OnUnreadCountChanged: TNotifyEvent read FOnUnreadCountChanged write FOnUnreadCountChanged;
    property OnNavigateRequest: TInboxNavigateEvent read FOnNavigateRequest write FOnNavigateRequest;
  end;

implementation

{$R *.lfm}

{ TFraInbox }

constructor TFraInbox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FState        := nil;
  FVisibleCount := 0;
  FSelectedMsg  := nil;
  FUpdatingList := False;

  PopulateCategoryFilter;
  ApplyThemeLayout;
  DisplayMessage(nil, False);
end;

function TFraInbox.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else if FState <> nil then
    Result := FState
  else
    Result := GameState;
end;

procedure TFraInbox.PopulateCategoryFilter;
begin
  cbCategory.Items.BeginUpdate;
  try
    cbCategory.Items.Clear;
    cbCategory.Items.Add('All Categories');
    cbCategory.Items.Add('General');
    cbCategory.Items.Add('Match');
    cbCategory.Items.Add('Transfer');
    cbCategory.Items.Add('Medical');
    cbCategory.Items.Add('Board');
    cbCategory.Items.Add('Academy');
    cbCategory.ItemIndex := 0;
  finally
    cbCategory.Items.EndUpdate;
  end;
end;

procedure TFraInbox.ApplyThemeLayout;
begin
  Color := CLR_BG_MAIN;
  DoubleBuffered := True;

  TUITheme.ApplyPanelTheme(pnlTopBar, False);
  pnlTopBar.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlListPane, False);
  pnlListPane.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlDetailPane, True);
  TUITheme.ApplyPanelTheme(pnlMsgHeader, False);
  pnlMsgHeader.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlCatBadge, False);
  TUITheme.ApplyPanelTheme(pnlMsgBody, True);

  TUITheme.ApplyPanelTheme(pnlActionBar, False);
  pnlActionBar.Color := CLR_BG_DARKEST;

  TUITheme.ApplyLabelTheme(lblTitle, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSummary, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyLabelTheme(lblCatBadge, UI_FONT_XS, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSubject, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblMeta, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblActionBadge, UI_FONT_XS, CLR_STATUS_WARNING, True);

  cbCategory.Color      := CLR_BG_DARKEST;
  cbCategory.Font.Name  := UI_FONT_NAME;
  cbCategory.Font.Size  := UI_FONT_SM;
  cbCategory.Font.Color := CLR_TEXT_PRIMARY;

  chkUnreadOnly.Font.Name  := UI_FONT_NAME;
  chkUnreadOnly.Font.Size  := UI_FONT_SM;
  chkUnreadOnly.Font.Color := CLR_TEXT_SECONDARY;

  lstMessages.DoubleBuffered := True;
  lstMessages.Color          := CLR_BG_PANEL;
  lstMessages.BorderStyle    := bsNone;
  lstMessages.Style          := lbOwnerDrawFixed;
  lstMessages.ItemHeight     := 58;
  lstMessages.Font.Name      := UI_FONT_NAME;
  lstMessages.Font.Size      := UI_FONT_SM;
  lstMessages.Font.Color     := CLR_TEXT_PRIMARY;

  memBody.Color       := CLR_BG_CARD;
  memBody.BorderStyle := bsNone;
  memBody.ReadOnly    := True;
  memBody.WordWrap    := True;
  memBody.Font.Name   := UI_FONT_NAME;
  memBody.Font.Size   := UI_FONT_MD;
  memBody.Font.Color  := CLR_TEXT_PRIMARY;
  TCyberButtonStyler.ApplyTo(Self);
end;

function TFraInbox.MatchesFilter(AMsg: TInboxMessage): Boolean;
begin
  if (AMsg = nil) or (FState = nil) then
    Exit(False);

  if (FState.UserClubId > 0) and (AMsg.ClubId <> FState.UserClubId) then
    Exit(False);

  if chkUnreadOnly.Checked and AMsg.IsRead then
    Exit(False);

  if cbCategory.ItemIndex > 0 then
    if Ord(AMsg.Category) <> (cbCategory.ItemIndex - 1) then
      Exit(False);

  Result := True;
end;

function TFraInbox.FindPendingOffer(AOfferId: Integer): TTransferOffer;
var
  I: Integer;
  O: TTransferOffer;
begin
  Result := nil;
  if (FState = nil) or (AOfferId = 0) then
    Exit;

  for I := 0 to FState.TransferOffers.Count - 1 do
  begin
    O := FState.TransferOffers[I];
    if (O <> nil) and (O.Id = AOfferId) and (O.Status = tosPending) then
      Exit(O);
  end;
end;

procedure TFraInbox.UpdateSummaryLabel;
var
  I, TotalCnt, UnreadCnt, ActionCnt: Integer;
  M: TInboxMessage;
begin
  TotalCnt  := 0;
  UnreadCnt := 0;
  ActionCnt := 0;

  if FState <> nil then
  begin
    for I := 0 to FState.InboxMessages.Count - 1 do
    begin
      M := FState.InboxMessages[I];
      if (M = nil) or ((FState.UserClubId > 0) and (M.ClubId <> FState.UserClubId)) then
        Continue;
      Inc(TotalCnt);
      if not M.IsRead then
        Inc(UnreadCnt);
      if M.RequiresAction then
        Inc(ActionCnt);
    end;
  end;

  if ActionCnt > 0 then
    lblSummary.Caption := IntToStr(UnreadCnt) + ' Unread  |  ' +
                          IntToStr(ActionCnt) + ' Action Required  |  ' +
                          IntToStr(TotalCnt) + ' Total'
  else
    lblSummary.Caption := IntToStr(UnreadCnt) + ' Unread  |  ' +
                          IntToStr(TotalCnt) + ' Total';
end;

procedure TFraInbox.RebuildVisibleList(APreserveMsg: TInboxMessage);
var
  I, TotalCnt, SelIdx: Integer;
  M: TInboxMessage;
begin
  FUpdatingList := True;
  try
    FVisibleCount := 0;
    SelIdx := -1;

    if FState <> nil then
    begin
      TotalCnt := FState.InboxMessages.Count;
      if Length(FVisible) < TotalCnt then
        SetLength(FVisible, TotalCnt);

      // Iterate newest-first (assuming append order; fallback preserves recency)
      for I := TotalCnt - 1 downto 0 do
      begin
        M := FState.InboxMessages[I];
        if MatchesFilter(M) then
        begin
          if M = APreserveMsg then
            SelIdx := FVisibleCount;
          FVisible[FVisibleCount] := M;
          Inc(FVisibleCount);
        end;
      end;
    end;

    lstMessages.Items.BeginUpdate;
    try
      lstMessages.Items.Clear;
      for I := 0 to FVisibleCount - 1 do
        lstMessages.Items.Add('');
    finally
      lstMessages.Items.EndUpdate;
    end;

    if FVisibleCount > 0 then
    begin
      if SelIdx < 0 then
        SelIdx := 0;
      lstMessages.ItemIndex := SelIdx;
      DisplayMessage(FVisible[SelIdx], False);
    end
    else
    begin
      lstMessages.ItemIndex := -1;
      DisplayMessage(nil, False);
    end;

    UpdateSummaryLabel;
  finally
    FUpdatingList := False;
  end;
end;

procedure TFraInbox.DisplayMessage(AMsg: TInboxMessage; AMarkAsRead: Boolean);
var
  Pair: TStatusColorPair;
  PendingOffer: TTransferOffer;
  HasAction: Boolean;
begin
  FSelectedMsg := AMsg;

  if AMsg = nil then
  begin
    pnlCatBadge.Visible        := False;
    lblSubject.Caption         := 'No message selected';
    lblMeta.Caption            := '';
    lblActionBadge.Visible     := False;
    memBody.Text               := '';
    btnActionPrimary.Visible   := False;
    btnActionSecondary.Visible := False;
    btnToggleRead.Enabled      := False;
    btnDeleteMsg.Enabled       := False;
    Exit;
  end;

  if AMarkAsRead and (not AMsg.IsRead) then
  begin
    AMsg.IsRead := True;
    if FState <> nil then
      FState.MarkDirty;
    UpdateSummaryLabel;
    NotifyUnreadChanged;
    lstMessages.Invalidate;
  end;

  // Category Badge
  Pair := TStatusColors.ForInboxCategory(AMsg.Category);
  pnlCatBadge.Visible    := True;
  pnlCatBadge.Color      := Pair.Bg;
  lblCatBadge.Caption    := UpperCase(TFormatHelpers.FormatInboxCategory(AMsg.Category));
  lblCatBadge.Font.Color := Pair.Fg;

  lblSubject.Caption := AMsg.Subject;
  lblMeta.Caption    := 'From: ' + AMsg.Sender + '   |   ' +
                        TFormatHelpers.FormatISODateShort(AMsg.MsgDate);

  memBody.Text := AMsg.Body;

  btnToggleRead.Enabled := True;
  btnDeleteMsg.Enabled  := True;
  if AMsg.IsRead then
    btnToggleRead.Caption := 'Mark Unread'
  else
    btnToggleRead.Caption := 'Mark Read';

  // Contextual Action Buttons
  btnActionPrimary.Visible   := False;
  btnActionSecondary.Visible := False;
  HasAction := AMsg.RequiresAction;

  case AMsg.ActionType of
    iaTransferOffer:
      begin
        PendingOffer := FindPendingOffer(AMsg.ActionRefId);
        if PendingOffer <> nil then
        begin
          btnActionPrimary.Caption   := 'Accept Offer';
          btnActionPrimary.Visible   := True;
          btnActionSecondary.Caption := 'Reject Offer';
          btnActionSecondary.Visible := True;
          HasAction := True;
        end
        else
        begin
          AMsg.RequiresAction := False;
          HasAction := False;
        end;
      end;

    iaContract:
      begin
        btnActionPrimary.Caption := 'Review Contracts';
        btnActionPrimary.Visible := True;
      end;

    iaBoardMeeting:
      begin
        btnActionPrimary.Caption := 'View Board Status';
        btnActionPrimary.Visible := True;
      end;
  end;

  lblActionBadge.Visible := HasAction;
end;

procedure TFraInbox.NotifyUnreadChanged;
begin
  if Assigned(FOnUnreadCountChanged) then
    FOnUnreadCountChanged(Self);
end;

procedure TFraInbox.RefreshInbox(AState: TGameState);
begin
  FState := ResolveState(AState);
  RebuildVisibleList(FSelectedMsg);
end;

function TFraInbox.GetUnreadCount: Integer;
var
  I: Integer;
  M: TInboxMessage;
begin
  Result := 0;
  if FState = nil then
    FState := ResolveState(nil);
  if FState = nil then
    Exit;

  for I := 0 to FState.InboxMessages.Count - 1 do
  begin
    M := FState.InboxMessages[I];
    if (M <> nil) and (not M.IsRead) and
       ((FState.UserClubId <= 0) or (M.ClubId = FState.UserClubId)) then
      Inc(Result);
  end;
end;

function TFraInbox.GetSelectedMessage: TInboxMessage;
begin
  Result := FSelectedMsg;
end;

procedure TFraInbox.cbCategoryChange(Sender: TObject);
begin
  RebuildVisibleList(FSelectedMsg);
end;

procedure TFraInbox.chkUnreadOnlyChange(Sender: TObject);
begin
  RebuildVisibleList(FSelectedMsg);
end;

procedure TFraInbox.btnMarkAllReadClick(Sender: TObject);
var
  I: Integer;
  HasChanged: Boolean;
  M: TInboxMessage;
begin
  if FState = nil then
    Exit;

  HasChanged := False;
  for I := 0 to FState.InboxMessages.Count - 1 do
  begin
    M := FState.InboxMessages[I];
    if (M <> nil) and (not M.IsRead) and
       ((FState.UserClubId <= 0) or (M.ClubId = FState.UserClubId)) then
    begin
      M.IsRead := True;
      HasChanged := True;
    end;
  end;

  if HasChanged then
  begin
    FState.MarkDirty;
    RebuildVisibleList(FSelectedMsg);
    NotifyUnreadChanged;
  end;
end;

procedure TFraInbox.btnPruneClick(Sender: TObject);
var
  Removed: Integer;
begin
  if (FState = nil) or (FState.UserClubId <= 0) then
    Exit;

  Removed := TInboxGenerator.PruneOldMessages(FState.UserClubId, 40, FState);
  if Removed > 0 then
  begin
    RebuildVisibleList(nil);
    NotifyUnreadChanged;
    TFrmConfirmDialog.ShowInfo(
      'Inbox Cleaned',
      'Removed ' + IntToStr(Removed) + ' old read messages.',
      'OK', Self
    );
  end
  else
    TFrmConfirmDialog.ShowInfo(
      'Inbox Clean',
      'No excess read messages to archive.',
      'OK', Self
    );
end;

procedure TFraInbox.lstMessagesDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  M: TInboxMessage;
  BgClr: TColor;
  CatPair: TStatusColorPair;
  TopR, SubjR, DateR: TRect;
  DateStr: string;
  TS: TTextStyle;
  LeftX: Integer;
begin
  if (Index < 0) or (Index >= FVisibleCount) then
    Exit;

  M := FVisible[Index];
  if M = nil then
    Exit;

  C := lstMessages.Canvas;

  // 1. Row Background
  if odSelected in State then
    BgClr := CLR_BG_SELECTED
  else if not M.IsRead then
    BgClr := CLR_BG_CARD
  else if (Index and 1) = 1 then
    BgClr := CLR_BG_ROW_ALT
  else
    BgClr := CLR_BG_PANEL;

  C.Brush.Style := bsSolid;
  C.Brush.Color := BgClr;
  C.FillRect(ARect);

  // Bottom separator line
  C.Pen.Style := psSolid;
  C.Pen.Color := CLR_BORDER_SUBTLE;
  C.Line(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1);

  // 2. Left Category Accent Bar
  CatPair := TStatusColors.ForInboxCategory(M.Category);
  C.Brush.Color := CatPair.Bg;
  C.Pen.Style   := psClear;
  C.FillRect(Rect(ARect.Left, ARect.Top + 1, ARect.Left + 4, ARect.Bottom - 1));

  LeftX := ARect.Left + 12;

  // 3. Unread Indicator Dot
  if not M.IsRead then
  begin
    C.Brush.Color := CLR_ACCENT_PRIMARY;
    C.Ellipse(LeftX, ARect.Top + 13, LeftX + 7, ARect.Top + 20);
    Inc(LeftX, 12);
  end;

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  // 4. Date (Top-Right)
  DateStr := TFormatHelpers.FormatISODateShort(M.MsgDate);
  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_XS;
  C.Font.Style  := [];
  C.Font.Color  := CLR_TEXT_MUTED;
  DateR := Rect(ARect.Right - 84, ARect.Top + 6, ARect.Right - 10, ARect.Top + 24);
  TS.Alignment := taRightJustify;
  C.TextRect(DateR, DateR.Left, DateR.Top, DateStr, TS);

  // 5. Sender & Action Marker (Top-Left)
  TopR := Rect(LeftX, ARect.Top + 6, DateR.Left - 6, ARect.Top + 24);
  if M.RequiresAction then
    C.Font.Color := CLR_STATUS_WARNING
  else
    C.Font.Color := CLR_TEXT_SECONDARY;
  C.Font.Style := [fsBold];
  TS.Alignment := taLeftJustify;
  if M.RequiresAction then
    C.TextRect(TopR, TopR.Left, TopR.Top, '[ACTION] ' + M.Sender, TS)
  else
    C.TextRect(TopR, TopR.Left, TopR.Top, M.Sender, TS);

  // 6. Subject Line (Bottom)
  SubjR := Rect(ARect.Left + 12, ARect.Top + 26, ARect.Right - 10, ARect.Bottom - 6);
  C.Font.Size := UI_FONT_SM;
  if not M.IsRead then
  begin
    C.Font.Style := [fsBold];
    C.Font.Color := CLR_TEXT_PRIMARY;
  end
  else
  begin
    C.Font.Style := [];
    C.Font.Color := CLR_TEXT_SECONDARY;
  end;
  C.TextRect(SubjR, SubjR.Left, SubjR.Top, M.Subject, TS);
end;

procedure TFraInbox.lstMessagesSelectionChange(Sender: TObject; User: Boolean);
var
  Idx: Integer;
begin
  if FUpdatingList then
    Exit;

  Idx := lstMessages.ItemIndex;
  if (Idx >= 0) and (Idx < FVisibleCount) then
    DisplayMessage(FVisible[Idx], True)
  else
    DisplayMessage(nil, False);
end;

procedure TFraInbox.btnActionPrimaryClick(Sender: TObject);
var
  NegRes: TTransferNegotiationResult;
begin
  if (FSelectedMsg = nil) or (FState = nil) then
    Exit;

  case FSelectedMsg.ActionType of
    iaTransferOffer:
      begin
        if TFrmConfirmDialog.Confirm(
          'Accept Transfer Offer',
          'Accept this incoming transfer bid and authorize personal terms?',
          'Accept Offer', Self
        ) then
        begin
          NegRes := TTransferEngine.AcceptIncomingOffer(FSelectedMsg.ActionRefId, FState);
          FSelectedMsg.RequiresAction := False;
          FSelectedMsg.IsRead         := True;
          FState.MarkDirty;
          TFrmConfirmDialog.ShowInfo('Transfer Offer', NegRes.Message, 'OK', Self);
          RebuildVisibleList(FSelectedMsg);
          NotifyUnreadChanged;
        end;
      end;

    iaContract, iaBoardMeeting:
      begin
        FSelectedMsg.RequiresAction := False;
        FSelectedMsg.IsRead         := True;
        FState.MarkDirty;
        UpdateSummaryLabel;
        NotifyUnreadChanged;
        if Assigned(FOnNavigateRequest) then
          FOnNavigateRequest(Self, FSelectedMsg.ActionType, FSelectedMsg.ActionRefId);
      end;
  end;
end;

procedure TFraInbox.btnActionSecondaryClick(Sender: TObject);
begin
  if (FSelectedMsg = nil) or (FState = nil) then
    Exit;

  if FSelectedMsg.ActionType = iaTransferOffer then
  begin
    if TTransferEngine.RejectIncomingOffer(FSelectedMsg.ActionRefId, FState) then
    begin
      FSelectedMsg.RequiresAction := False;
      FSelectedMsg.IsRead         := True;
      FState.MarkDirty;
      TFrmConfirmDialog.ShowInfo('Offer Rejected', 'The incoming transfer offer has been declined.', 'OK', Self);
      RebuildVisibleList(FSelectedMsg);
      NotifyUnreadChanged;
    end;
  end;
end;

procedure TFraInbox.btnToggleReadClick(Sender: TObject);
begin
  if (FSelectedMsg = nil) or (FState = nil) then
    Exit;

  FSelectedMsg.IsRead := not FSelectedMsg.IsRead;
  FState.MarkDirty;
  DisplayMessage(FSelectedMsg, False);
  UpdateSummaryLabel;
  lstMessages.Invalidate;
  NotifyUnreadChanged;
end;

procedure TFraInbox.btnDeleteMsgClick(Sender: TObject);
var
  Idx, NextIdx: Integer;
  NextMsg: TInboxMessage;
begin
  if (FSelectedMsg = nil) or (FState = nil) then
    Exit;

  NextMsg := nil;
  NextIdx := lstMessages.ItemIndex;
  if (NextIdx + 1) < FVisibleCount then
    NextMsg := FVisible[NextIdx + 1]
  else if NextIdx > 0 then
    NextMsg := FVisible[NextIdx - 1];

  Idx := FState.InboxMessages.IndexOf(FSelectedMsg);
  if Idx >= 0 then
  begin
    FState.InboxMessages.Delete(Idx);
    FSelectedMsg := nil;
    FState.MarkDirty;
    RebuildVisibleList(NextMsg);
    NotifyUnreadChanged;
  end;
end;

end.
