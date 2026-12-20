unit uFraHistory;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, ExtCtrls, StdCtrls,
  LCLType, Math,
  uAppConstants, uGameTypes, uCtrlCyberButton,
  uModelPlayer, uModelClub, uModelLeague, uModelFixture,
  uGameState,
  uUITheme, uStatusColors, uFormatHelpers,
  uFrmPlayerProfile;

type
  { Active sub-view inside the History & Records frame }
  THistoryTab = (
    htArchive,
    htLeaders,
    htResults
  );

  { Stack-allocated club honors tally aggregated from SeasonHistory }
  TClubHonorEntry = record
    ClubId: Integer;
    ClubName: string;
    Titles: Word;
    LastTitleYear: SmallInt;
  end;

  { High-efficiency Season Archive, Honors, League Leaders & Club Match Log Frame.
    Uses compact pointer/record arrays with in-place QuickSort and owner-drawn
    list boxes for zero-flicker, allocation-lean rendering on LCL/Win32. }
  TFraHistory = class(TFrame)
    pnlTopBar: TPanel;
    lblTitle: TLabel;
    lblSummary: TLabel;
    cbLeague: TComboBox;
    btnTabArchive: TButton;
    btnTabLeaders: TButton;
    btnTabResults: TButton;
    pnlBody: TPanel;
    pnlArchiveView: TPanel;
    pnlArchiveLeft: TPanel;
    pnlArchiveHeaderBar: TPanel;
    lblArchiveHeader: TLabel;
    pnlArchiveColHdr: TPanel;
    pbArchiveColHdr: TPaintBox;
    lstArchive: TListBox;
    pnlHonorsRight: TPanel;
    pnlHonorsHeaderBar: TPanel;
    lblHonorsHeader: TLabel;
    pnlHonorsColHdr: TPanel;
    pbHonorsColHdr: TPaintBox;
    lstHonors: TListBox;
    pnlLeadersView: TPanel;
    pnlLeadersToolbar: TPanel;
    lblLeadersHeader: TLabel;
    cbLeaderMetric: TComboBox;
    pnlLeadersColHdr: TPanel;
    pbLeadersColHdr: TPaintBox;
    lstLeaders: TListBox;
    pnlResultsView: TPanel;
    pnlResultsToolbar: TPanel;
    lblResultsHeader: TLabel;
    lblRecordSummary: TLabel;
    pnlResultsColHdr: TPanel;
    pbResultsColHdr: TPaintBox;
    lstResults: TListBox;
    procedure cbLeagueChange(Sender: TObject);
    procedure btnTabArchiveClick(Sender: TObject);
    procedure btnTabLeadersClick(Sender: TObject);
    procedure btnTabResultsClick(Sender: TObject);
    procedure pbArchiveColHdrPaint(Sender: TObject);
    procedure lstArchiveDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure pbHonorsColHdrPaint(Sender: TObject);
    procedure lstHonorsDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure cbLeaderMetricChange(Sender: TObject);
    procedure pbLeadersColHdrPaint(Sender: TObject);
    procedure lstLeadersDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure lstLeadersDblClick(Sender: TObject);
    procedure pbResultsColHdrPaint(Sender: TObject);
    procedure lstResultsDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
  private
    FState: TGameState;
    FClub: TClub;
    FActiveTab: THistoryTab;
    FUpdatingUI: Boolean;

    FLeagueIds: array of Integer;

    FArchiveList: array of TSeasonHistory;
    FArchiveCount: Integer;

    FHonorsList: array of TClubHonorEntry;
    FHonorsCount: Integer;

    FLeadersList: array of TPlayer;
    FLeadersCount: Integer;

    FResultsList: array of TFixture;
    FResultsCount: Integer;

    function ResolveState(AState: TGameState): TGameState; inline;
    function GetSelectedLeagueId: Integer; inline;
    procedure ApplyThemeLayout;
    procedure PopulateStaticDropdowns;
    procedure PopulateLeagueFilter;
    procedure SwitchTab(ATab: THistoryTab);

    procedure UpdateTopSummary;
    procedure RebuildArchiveAndHonors;
    procedure QuickSortHonors(ALo, AHi: Integer);
    procedure RebuildLeadersList;
    function CompareLeaders(A, B: TPlayer): Integer;
    procedure QuickSortLeaders(ALo, AHi: Integer);
    procedure RebuildResultsList;
  public
    constructor Create(AOwner: TComponent); override;

    procedure RefreshHistory(AClub: TClub = nil; AState: TGameState = nil);

    property ActiveTab: THistoryTab read FActiveTab;
  end;

implementation

{$R *.lfm}

const
  MAX_LEADER_ROWS = 60;

{ TFraHistory }

constructor TFraHistory.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FState        := nil;
  FClub         := nil;
  FActiveTab    := htArchive;
  FUpdatingUI   := False;
  FArchiveCount := 0;
  FHonorsCount  := 0;
  FLeadersCount := 0;
  FResultsCount := 0;

  PopulateStaticDropdowns;
  ApplyThemeLayout;
  SwitchTab(htArchive);
end;

function TFraHistory.ResolveState(AState: TGameState): TGameState;
begin
  if AState <> nil then
    Result := AState
  else if FState <> nil then
    Result := FState
  else
    Result := GameState;
end;

function TFraHistory.GetSelectedLeagueId: Integer;
var
  Idx: Integer;
begin
  Idx := cbLeague.ItemIndex;
  if (Idx > 0) and (Idx <= Length(FLeagueIds)) then
    Result := FLeagueIds[Idx - 1]
  else
    Result := 0;
end;

procedure TFraHistory.PopulateStaticDropdowns;
begin
  FUpdatingUI := True;
  try
    cbLeaderMetric.Items.Clear;
    cbLeaderMetric.Items.Add('Top Scorers (Goals)');
    cbLeaderMetric.Items.Add('Top Playmakers (Assists)');
    cbLeaderMetric.Items.Add('Highest Avg Rating');
    cbLeaderMetric.Items.Add('Most Appearances');
    cbLeaderMetric.ItemIndex := 0;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFraHistory.PopulateLeagueFilter;
var
  PrevId, I, SelIdx: Integer;
  L: TLeague;
begin
  PrevId := GetSelectedLeagueId;
  FUpdatingUI := True;
  try
    cbLeague.Items.BeginUpdate;
    try
      cbLeague.Items.Clear;
      cbLeague.Items.Add('All Leagues');
      SelIdx := 0;

      if FState <> nil then
      begin
        SetLength(FLeagueIds, FState.Leagues.Count);
        for I := 0 to FState.Leagues.Count - 1 do
        begin
          L := FState.Leagues[I];
          FLeagueIds[I] := L.Id;
          cbLeague.Items.Add(L.Name);
          if L.Id = PrevId then
            SelIdx := I + 1;
        end;
      end
      else
        SetLength(FLeagueIds, 0);

      cbLeague.ItemIndex := SelIdx;
    finally
      cbLeague.Items.EndUpdate;
    end;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFraHistory.ApplyThemeLayout;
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
  Color := CLR_BG_MAIN;
  DoubleBuffered := True;

  TUITheme.ApplyPanelTheme(pnlTopBar, False);
  pnlTopBar.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlArchiveView, False);
  pnlArchiveView.Color := CLR_BG_MAIN;
  TUITheme.ApplyPanelTheme(pnlArchiveLeft, False);
  pnlArchiveLeft.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlArchiveHeaderBar, False);
  pnlArchiveHeaderBar.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlArchiveColHdr, False);
  pnlArchiveColHdr.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlHonorsRight, False);
  pnlHonorsRight.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlHonorsHeaderBar, False);
  pnlHonorsHeaderBar.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlHonorsColHdr, False);
  pnlHonorsColHdr.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlLeadersView, False);
  pnlLeadersView.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlLeadersToolbar, False);
  pnlLeadersToolbar.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlLeadersColHdr, False);
  pnlLeadersColHdr.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlResultsView, False);
  pnlResultsView.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlResultsToolbar, False);
  pnlResultsToolbar.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlResultsColHdr, False);
  pnlResultsColHdr.Color := CLR_BG_DARKEST;

  TUITheme.ApplyLabelTheme(lblTitle, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSummary, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblArchiveHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblHonorsHeader, UI_FONT_SM, CLR_ACCENT_GOLD, True);
  TUITheme.ApplyLabelTheme(lblLeadersHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblResultsHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblRecordSummary, UI_FONT_SM, CLR_TEXT_SECONDARY, True);

  StyleCombo(cbLeague);
  StyleCombo(cbLeaderMetric);

  StyleList(lstArchive, 36);
  StyleList(lstHonors, 34);
  StyleList(lstLeaders, 34);
  StyleList(lstResults, 36);
  TCyberButtonStyler.ApplyTo(Self);
end;

procedure TFraHistory.SwitchTab(ATab: THistoryTab);
  procedure MarkTab(ABtn: TButton; AActive: Boolean);
  begin
    if AActive then
      ABtn.Font.Style := [fsBold]
    else
      ABtn.Font.Style := [];
  end;
begin
  FActiveTab := ATab;

  MarkTab(btnTabArchive, ATab = htArchive);
  MarkTab(btnTabLeaders, ATab = htLeaders);
  MarkTab(btnTabResults, ATab = htResults);

  pnlArchiveView.Visible := ATab = htArchive;
  pnlLeadersView.Visible := ATab = htLeaders;
  pnlResultsView.Visible := ATab = htResults;

  cbLeague.Visible := (ATab = htArchive) or (ATab = htLeaders);

  case ATab of
    htArchive:
      begin
        RebuildArchiveAndHonors;
        pbArchiveColHdr.Invalidate;
        pbHonorsColHdr.Invalidate;
      end;
    htLeaders:
      begin
        RebuildLeadersList;
        pbLeadersColHdr.Invalidate;
      end;
    htResults:
      begin
        RebuildResultsList;
        pbResultsColHdr.Invalidate;
      end;
  end;
end;

procedure TFraHistory.UpdateTopSummary;
var
  I, UserTitles: Integer;
begin
  if FState = nil then
  begin
    lblSummary.Caption := 'No career loaded';
    Exit;
  end;

  UserTitles := 0;
  if FClub <> nil then
    for I := 0 to FState.SeasonHistory.Count - 1 do
      if FState.SeasonHistory[I].ChampionClubId = FClub.Id then
        Inc(UserTitles);

  lblSummary.Caption :=
    'Season ' + TFormatHelpers.FormatSeasonSpan(FState.SeasonYear) +
    '  |  Archived Seasons: ' + IntToStr(FState.SeasonHistory.Count) +
    '  |  Club Titles: ' + IntToStr(UserTitles) +
    '  |  Manager Rep: ' + IntToStr(FState.ManagerReputation);
end;

procedure TFraHistory.QuickSortHonors(ALo, AHi: Integer);
var
  I, J: Integer;
  Pivot, Tmp: TClubHonorEntry;
  function Cmp(const A, B: TClubHonorEntry): Integer; inline;
  begin
    Result := Integer(B.Titles) - Integer(A.Titles);
    if Result = 0 then
      Result := Integer(B.LastTitleYear) - Integer(A.LastTitleYear);
    if Result = 0 then
      Result := CompareText(A.ClubName, B.ClubName);
  end;
begin
  I := ALo;
  J := AHi;
  Pivot := FHonorsList[(ALo + AHi) shr 1];

  repeat
    while Cmp(FHonorsList[I], Pivot) < 0 do Inc(I);
    while Cmp(FHonorsList[J], Pivot) > 0 do Dec(J);
    if I <= J then
    begin
      if I <> J then
      begin
        Tmp := FHonorsList[I];
        FHonorsList[I] := FHonorsList[J];
        FHonorsList[J] := Tmp;
      end;
      Inc(I);
      Dec(J);
    end;
  until I > J;

  if ALo < J then QuickSortHonors(ALo, J);
  if I < AHi then QuickSortHonors(I, AHi);
end;

procedure TFraHistory.RebuildArchiveAndHonors;
var
  I, J, TotalH, LeagueFilter, FoundIdx: Integer;
  H: TSeasonHistory;
begin
  FArchiveCount := 0;
  FHonorsCount  := 0;

  if FState <> nil then
  begin
    LeagueFilter := GetSelectedLeagueId;
    TotalH := FState.SeasonHistory.Count;
    if Length(FArchiveList) < TotalH then
      SetLength(FArchiveList, TotalH);
    if Length(FHonorsList) < TotalH then
      SetLength(FHonorsList, TotalH);

    // Most recent archived seasons first
    for I := TotalH - 1 downto 0 do
    begin
      H := FState.SeasonHistory[I];
      if H = nil then
        Continue;
      if (LeagueFilter > 0) and (H.LeagueId <> LeagueFilter) then
        Continue;

      FArchiveList[FArchiveCount] := H;
      Inc(FArchiveCount);

      // Aggregate champion tally
      FoundIdx := -1;
      for J := 0 to FHonorsCount - 1 do
        if (FHonorsList[J].ClubId = H.ChampionClubId) and
           (FHonorsList[J].ClubName = H.ChampionName) then
        begin
          FoundIdx := J;
          Break;
        end;

      if FoundIdx >= 0 then
      begin
        Inc(FHonorsList[FoundIdx].Titles);
        if H.SeasonYear > FHonorsList[FoundIdx].LastTitleYear then
          FHonorsList[FoundIdx].LastTitleYear := H.SeasonYear;
      end
      else
      begin
        FHonorsList[FHonorsCount].ClubId        := H.ChampionClubId;
        FHonorsList[FHonorsCount].ClubName      := H.ChampionName;
        FHonorsList[FHonorsCount].Titles        := 1;
        FHonorsList[FHonorsCount].LastTitleYear := H.SeasonYear;
        Inc(FHonorsCount);
      end;
    end;

    if FHonorsCount > 1 then
      QuickSortHonors(0, FHonorsCount - 1);
  end;

  lstArchive.Items.BeginUpdate;
  try
    lstArchive.Items.Clear;
    for I := 0 to FArchiveCount - 1 do
      lstArchive.Items.Add('');
  finally
    lstArchive.Items.EndUpdate;
  end;

  lstHonors.Items.BeginUpdate;
  try
    lstHonors.Items.Clear;
    for I := 0 to FHonorsCount - 1 do
      lstHonors.Items.Add('');
  finally
    lstHonors.Items.EndUpdate;
  end;

  lblArchiveHeader.Caption := 'PAST SEASONS ARCHIVE (' + IntToStr(FArchiveCount) + ')';
  lblHonorsHeader.Caption  := 'HALL OF CHAMPIONS (' + IntToStr(FHonorsCount) + ')';
end;

function TFraHistory.CompareLeaders(A, B: TPlayer): Integer;
var
  Diff: Single;
begin
  if A = B then
    Exit(0);

  Result := 0;
  case cbLeaderMetric.ItemIndex of
    0: // Goals DESC
      Result := Integer(B.GoalsSeason) - Integer(A.GoalsSeason);
    1: // Assists DESC
      Result := Integer(B.AssistsSeason) - Integer(A.AssistsSeason);
    2: // Avg Rating DESC
      begin
        Diff := B.AvgRatingSeason - A.AvgRatingSeason;
        if Diff > 0.005 then Result := 1
        else if Diff < -0.005 then Result := -1;
      end;
    3: // Appearances DESC
      Result := Integer(B.AppearancesSeason) - Integer(A.AppearancesSeason);
  end;

  if Result = 0 then
    Result := Integer(B.GoalsSeason) - Integer(A.GoalsSeason);
  if Result = 0 then
    Result := Integer(B.AssistsSeason) - Integer(A.AssistsSeason);
  if Result = 0 then
    Result := Integer(B.GetOverallRating) - Integer(A.GetOverallRating);
  if Result = 0 then
    Result := A.Id - B.Id;
end;

procedure TFraHistory.QuickSortLeaders(ALo, AHi: Integer);
var
  I, J: Integer;
  Pivot, Tmp: TPlayer;
begin
  I := ALo;
  J := AHi;
  Pivot := FLeadersList[(ALo + AHi) shr 1];

  repeat
    while CompareLeaders(FLeadersList[I], Pivot) < 0 do Inc(I);
    while CompareLeaders(FLeadersList[J], Pivot) > 0 do Dec(J);
    if I <= J then
    begin
      if I <> J then
      begin
        Tmp := FLeadersList[I];
        FLeadersList[I] := FLeadersList[J];
        FLeadersList[J] := Tmp;
      end;
      Inc(I);
      Dec(J);
    end;
  until I > J;

  if ALo < J then QuickSortLeaders(ALo, J);
  if I < AHi then QuickSortLeaders(I, AHi);
end;

procedure TFraHistory.RebuildLeadersList;
var
  I, TotalP, LeagueFilter: Integer;
  P: TPlayer;
  C: TClub;
begin
  FLeadersCount := 0;
  if FState <> nil then
  begin
    LeagueFilter := GetSelectedLeagueId;
    TotalP := FState.Players.Count;
    if Length(FLeadersList) < TotalP then
      SetLength(FLeadersList, TotalP);

    for I := 0 to TotalP - 1 do
    begin
      P := FState.Players[I];
      if (P = nil) or P.IsRetired or (P.AppearancesSeason = 0) then
        Continue;

      if LeagueFilter > 0 then
      begin
        if P.ClubId <= 0 then
          Continue;
        C := FState.FindClubById(P.ClubId);
        if (C = nil) or (C.LeagueId <> LeagueFilter) then
          Continue;
      end;

      FLeadersList[FLeadersCount] := P;
      Inc(FLeadersCount);
    end;

    if FLeadersCount > 1 then
      QuickSortLeaders(0, FLeadersCount - 1);

    if FLeadersCount > MAX_LEADER_ROWS then
      FLeadersCount := MAX_LEADER_ROWS;
  end;

  lstLeaders.Items.BeginUpdate;
  try
    lstLeaders.Items.Clear;
    for I := 0 to FLeadersCount - 1 do
      lstLeaders.Items.Add('');
  finally
    lstLeaders.Items.EndUpdate;
  end;

  lblLeadersHeader.Caption :=
    'SEASON LEADERS - ' + UpperCase(cbLeaderMetric.Text) +
    ' (' + IntToStr(FLeadersCount) + ')';
end;

procedure TFraHistory.RebuildResultsList;
var
  I, TotalF, W, D, L, GF, GA: Integer;
  F: TFixture;
  UGF, UGA: Byte;
begin
  FResultsCount := 0;
  W := 0; D := 0; L := 0; GF := 0; GA := 0;

  if (FState <> nil) and (FClub <> nil) then
  begin
    TotalF := FState.Fixtures.Count;
    if Length(FResultsList) < TotalF then
      SetLength(FResultsList, TotalF);

    // Most recent played matches first
    for I := TotalF - 1 downto 0 do
    begin
      F := FState.Fixtures[I];
      if (F = nil) or (not F.IsPlayed) or (F.SeasonYear <> FState.SeasonYear) then
        Continue;
      if not F.InvolvesClub(FClub.Id) then
        Continue;

      FResultsList[FResultsCount] := F;
      Inc(FResultsCount);

      if F.HomeClubId = FClub.Id then
      begin
        UGF := F.HomeGoals;
        UGA := F.AwayGoals;
      end
      else
      begin
        UGF := F.AwayGoals;
        UGA := F.HomeGoals;
      end;

      Inc(GF, UGF);
      Inc(GA, UGA);
      if UGF > UGA then Inc(W)
      else if UGF = UGA then Inc(D)
      else Inc(L);
    end;
  end;

  lstResults.Items.BeginUpdate;
  try
    lstResults.Items.Clear;
    for I := 0 to FResultsCount - 1 do
      lstResults.Items.Add('');
  finally
    lstResults.Items.EndUpdate;
  end;

  lblResultsHeader.Caption := 'SEASON MATCH LOG (' + IntToStr(FResultsCount) + ' PLAYED)';
  lblRecordSummary.Caption :=
    'W ' + IntToStr(W) + '  |  D ' + IntToStr(D) + '  |  L ' + IntToStr(L) +
    '  |  GF ' + IntToStr(GF) + '  |  GA ' + IntToStr(GA) +
    '  |  GD ' + TFormatHelpers.FormatGoalDiff(GF - GA);
end;

procedure TFraHistory.RefreshHistory(AClub: TClub; AState: TGameState);
begin
  FState := ResolveState(AState);
  if AClub <> nil then
    FClub := AClub
  else if FState <> nil then
    FClub := FState.GetUserClub
  else
    FClub := nil;

  PopulateLeagueFilter;
  UpdateTopSummary;

  case FActiveTab of
    htArchive: RebuildArchiveAndHonors;
    htLeaders: RebuildLeadersList;
    htResults: RebuildResultsList;
  end;
end;

procedure TFraHistory.cbLeagueChange(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;

  if FActiveTab = htArchive then
    RebuildArchiveAndHonors
  else if FActiveTab = htLeaders then
    RebuildLeadersList;
end;

procedure TFraHistory.btnTabArchiveClick(Sender: TObject);
begin
  SwitchTab(htArchive);
end;

procedure TFraHistory.btnTabLeadersClick(Sender: TObject);
begin
  SwitchTab(htLeaders);
end;

procedure TFraHistory.btnTabResultsClick(Sender: TObject);
begin
  SwitchTab(htResults);
end;

procedure TFraHistory.pbArchiveColHdrPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XGoals, XScorer, XChamp, XLeague: Integer;
  TS: TTextStyle;
  procedure DrawCol(ALeft, ARight: Integer; const ACap: string; AAlign: TAlignment);
  begin
    TS.Alignment := AAlign;
    C.TextRect(Rect(ALeft, 0, ARight, H), ALeft, 0, ACap, TS);
  end;
begin
  W := pbArchiveColHdr.Width;
  H := pbArchiveColHdr.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbArchiveColHdr.Canvas;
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
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  XGoals  := W - 64;
  XScorer := XGoals - 160;
  XChamp  := XScorer - 170;
  XLeague := 78;

  DrawCol(8, XLeague - 4, 'SEASON', taCenter);
  DrawCol(XLeague, XChamp - 4, 'LEAGUE', taLeftJustify);
  DrawCol(XChamp, XScorer - 4, 'CHAMPIONS', taLeftJustify);
  DrawCol(XScorer, XGoals - 4, 'GOLDEN BOOT', taLeftJustify);
  DrawCol(XGoals, W - 8, 'GOALS', taCenter);
end;

procedure TFraHistory.lstArchiveDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  H: TSeasonHistory;
  L: TLeague;
  W, XGoals, XScorer, XChamp, XLeague: Integer;
  BgClr: TColor;
  LeagueName: string;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FArchiveCount) then
    Exit;

  H := FArchiveList[Index];
  if H = nil then
    Exit;

  C := lstArchive.Canvas;
  W := ARect.Right - ARect.Left;

  if odSelected in State then
    BgClr := CLR_BG_SELECTED
  else if (FClub <> nil) and (H.ChampionClubId = FClub.Id) then
    BgClr := CLR_ZONE_CHAMPION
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

  XGoals  := ARect.Left + W - 64;
  XScorer := XGoals - 160;
  XChamp  := XScorer - 170;
  XLeague := ARect.Left + 78;

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_SM;

  // Season
  C.Font.Style := [fsBold];
  C.Font.Color := CLR_TEXT_SECONDARY;
  TS.Alignment := taCenter;
  C.TextRect(Rect(ARect.Left + 8, ARect.Top, XLeague - 4, ARect.Bottom),
    ARect.Left + 8, ARect.Top, TFormatHelpers.FormatSeasonSpan(H.SeasonYear), TS);

  // League
  L := nil;
  if FState <> nil then
    L := FState.FindLeagueById(H.LeagueId);
  if L <> nil then
    LeagueName := L.Name
  else
    LeagueName := 'League #' + IntToStr(H.LeagueId);

  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_SECONDARY;
  TS.Alignment := taLeftJustify;
  C.TextRect(Rect(XLeague, ARect.Top, XChamp - 4, ARect.Bottom),
    XLeague, ARect.Top, LeagueName, TS);

  // Champions
  C.Font.Style := [fsBold];
  C.Font.Color := CLR_ACCENT_GOLD;
  C.TextRect(Rect(XChamp, ARect.Top, XScorer - 4, ARect.Bottom),
    XChamp, ARect.Top, H.ChampionName, TS);

  // Top Scorer
  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_PRIMARY;
  C.TextRect(Rect(XScorer, ARect.Top, XGoals - 4, ARect.Bottom),
    XScorer, ARect.Top, H.TopScorerName, TS);

  // Goals
  C.Font.Style := [fsBold];
  C.Font.Color := CLR_ACCENT_PRIMARY;
  TS.Alignment := taCenter;
  C.TextRect(Rect(XGoals, ARect.Top, ARect.Right - 8, ARect.Bottom),
    XGoals, ARect.Top, IntToStr(H.TopScorerGoals), TS);
end;

procedure TFraHistory.pbHonorsColHdrPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XLast, XTitles: Integer;
  TS: TTextStyle;
begin
  W := pbHonorsColHdr.Width;
  H := pbHonorsColHdr.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbHonorsColHdr.Canvas;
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
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  XLast   := W - 64;
  XTitles := XLast - 56;

  TS.Alignment := taCenter;
  C.TextRect(Rect(6, 0, 34, H), 6, 0, '#', TS);
  TS.Alignment := taLeftJustify;
  C.TextRect(Rect(38, 0, XTitles - 4, H), 38, 0, 'CLUB', TS);
  TS.Alignment := taCenter;
  C.TextRect(Rect(XTitles, 0, XLast, H), XTitles, 0, 'TITLES', TS);
  C.TextRect(Rect(XLast, 0, W - 6, H), XLast, 0, 'LAST', TS);
end;

procedure TFraHistory.lstHonorsDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  E: TClubHonorEntry;
  W, XLast, XTitles: Integer;
  BgClr: TColor;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FHonorsCount) then
    Exit;

  E := FHonorsList[Index];
  C := lstHonors.Canvas;
  W := ARect.Right - ARect.Left;

  if odSelected in State then
    BgClr := CLR_BG_SELECTED
  else if (FClub <> nil) and (E.ClubId = FClub.Id) then
    BgClr := CLR_ZONE_CHAMPION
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

  XLast   := ARect.Left + W - 64;
  XTitles := XLast - 56;

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_SM;

  // Rank
  C.Font.Style := [fsBold];
  C.Font.Color := CLR_TEXT_MUTED;
  TS.Alignment := taCenter;
  C.TextRect(Rect(ARect.Left + 6, ARect.Top, ARect.Left + 34, ARect.Bottom),
    ARect.Left + 6, ARect.Top, IntToStr(Index + 1), TS);

  // Club Name
  C.Font.Color := CLR_TEXT_PRIMARY;
  TS.Alignment := taLeftJustify;
  C.TextRect(Rect(ARect.Left + 38, ARect.Top, XTitles - 4, ARect.Bottom),
    ARect.Left + 38, ARect.Top, E.ClubName, TS);

  // Titles Count
  C.Font.Color := CLR_ACCENT_GOLD;
  TS.Alignment := taCenter;
  C.TextRect(Rect(XTitles, ARect.Top, XLast, ARect.Bottom),
    XTitles, ARect.Top, IntToStr(E.Titles), TS);

  // Last Title Year
  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_SECONDARY;
  C.TextRect(Rect(XLast, ARect.Top, ARect.Right - 6, ARect.Bottom),
    XLast, ARect.Top, IntToStr(E.LastTitleYear), TS);
end;

procedure TFraHistory.cbLeaderMetricChange(Sender: TObject);
begin
  if not FUpdatingUI then
    RebuildLeadersList;
end;

procedure TFraHistory.pbLeadersColHdrPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XRat, XAst, XGoals, XApps, XClub, XPos: Integer;
  TS: TTextStyle;
  procedure DrawCol(ALeft, ARight: Integer; const ACap: string; AAlign: TAlignment);
  begin
    TS.Alignment := AAlign;
    C.TextRect(Rect(ALeft, 0, ARight, H), ALeft, 0, ACap, TS);
  end;
begin
  W := pbLeadersColHdr.Width;
  H := pbLeadersColHdr.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbLeadersColHdr.Canvas;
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
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  XRat   := W - 72;
  XAst   := XRat - 68;
  XGoals := XAst - 68;
  XApps  := XGoals - 68;
  XClub  := XApps - 200;
  XPos   := 44;

  DrawCol(8, XPos - 2, '#', taCenter);
  DrawCol(XPos, XPos + 48, 'POS', taCenter);
  DrawCol(XPos + 54, XClub - 4, 'PLAYER', taLeftJustify);
  DrawCol(XClub, XApps - 4, 'CLUB', taLeftJustify);
  DrawCol(XApps, XGoals, 'APPS', taCenter);
  DrawCol(XGoals, XAst, 'GOALS', taCenter);
  DrawCol(XAst, XRat, 'ASSISTS', taCenter);
  DrawCol(XRat, W - 8, 'RATING', taCenter);
end;

procedure TFraHistory.lstLeadersDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  P: TPlayer;
  ClubObj: TClub;
  W, XRat, XAst, XGoals, XApps, XClub, XPos: Integer;
  BgClr: TColor;
  PosPair: TStatusColorPair;
  ClubName: string;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FLeadersCount) then
    Exit;

  P := FLeadersList[Index];
  if P = nil then
    Exit;

  C := lstLeaders.Canvas;
  W := ARect.Right - ARect.Left;

  if odSelected in State then
    BgClr := CLR_BG_SELECTED
  else if (FClub <> nil) and (P.ClubId = FClub.Id) then
    BgClr := CLR_ZONE_PROMOTION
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

  XRat   := ARect.Left + W - 72;
  XAst   := XRat - 68;
  XGoals := XAst - 68;
  XApps  := XGoals - 68;
  XClub  := XApps - 200;
  XPos   := ARect.Left + 44;

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  // Rank
  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_SM;
  C.Font.Style  := [fsBold];
  if Index = 0 then
    C.Font.Color := CLR_ACCENT_GOLD
  else
    C.Font.Color := CLR_TEXT_MUTED;
  TS.Alignment := taCenter;
  C.TextRect(Rect(ARect.Left + 8, ARect.Top, XPos - 2, ARect.Bottom),
    ARect.Left + 8, ARect.Top, IntToStr(Index + 1), TS);

  // Position Badge
  PosPair := TStatusColors.ForPosition(P.Position);
  C.Font.Size := UI_FONT_XS;
  TUITheme.DrawBadge(
    C, Rect(XPos + 2, ARect.Top + 6, XPos + 46, ARect.Bottom - 7),
    PosToStr(P.Position), PosPair.Bg, PosPair.Fg
  );

  // Player Name
  C.Brush.Style := bsClear;
  C.Font.Size   := UI_FONT_SM;
  C.Font.Style  := [fsBold];
  C.Font.Color  := CLR_TEXT_PRIMARY;
  TS.Alignment  := taLeftJustify;
  C.TextRect(Rect(XPos + 54, ARect.Top, XClub - 4, ARect.Bottom),
    XPos + 54, ARect.Top, P.GetFullName, TS);

  // Club
  ClubObj := nil;
  if (FState <> nil) and (P.ClubId > 0) then
    ClubObj := FState.FindClubById(P.ClubId);
  if ClubObj <> nil then
    ClubName := ClubObj.Name
  else
    ClubName := 'Free Agent';

  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_SECONDARY;
  C.TextRect(Rect(XClub, ARect.Top, XApps - 4, ARect.Bottom),
    XClub, ARect.Top, ClubName, TS);

  // Apps
  TS.Alignment := taCenter;
  if cbLeaderMetric.ItemIndex = 3 then
  begin
    C.Font.Style := [fsBold];
    C.Font.Color := CLR_ACCENT_PRIMARY;
  end
  else
  begin
    C.Font.Style := [];
    C.Font.Color := CLR_TEXT_SECONDARY;
  end;
  C.TextRect(Rect(XApps, ARect.Top, XGoals, ARect.Bottom),
    XApps, ARect.Top, IntToStr(P.AppearancesSeason), TS);

  // Goals
  if cbLeaderMetric.ItemIndex = 0 then
  begin
    C.Font.Style := [fsBold];
    C.Font.Color := CLR_ACCENT_GOLD;
  end
  else
  begin
    C.Font.Style := [fsBold];
    C.Font.Color := CLR_TEXT_PRIMARY;
  end;
  C.TextRect(Rect(XGoals, ARect.Top, XAst, ARect.Bottom),
    XGoals, ARect.Top, IntToStr(P.GoalsSeason), TS);

  // Assists
  if cbLeaderMetric.ItemIndex = 1 then
  begin
    C.Font.Style := [fsBold];
    C.Font.Color := CLR_ACCENT_INFO;
  end
  else
  begin
    C.Font.Style := [];
    C.Font.Color := CLR_TEXT_PRIMARY;
  end;
  C.TextRect(Rect(XAst, ARect.Top, XRat, ARect.Bottom),
    XAst, ARect.Top, IntToStr(P.AssistsSeason), TS);

  // Avg Rating
  C.Font.Style := [fsBold];
  C.Font.Color := TStatusColors.ForMatchRating(P.AvgRatingSeason, P.AppearancesSeason > 0);
  C.TextRect(Rect(XRat, ARect.Top, ARect.Right - 8, ARect.Bottom),
    XRat, ARect.Top, TFormatHelpers.FormatRating(P.AvgRatingSeason, P.AppearancesSeason > 0), TS);
end;

procedure TFraHistory.lstLeadersDblClick(Sender: TObject);
var
  Idx: Integer;
begin
  Idx := lstLeaders.ItemIndex;
  if (Idx >= 0) and (Idx < FLeadersCount) then
    TFrmPlayerProfile.Execute(FLeadersList[Idx], FClub, FState, Self);
end;

procedure TFraHistory.pbResultsColHdrPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XAtt, XRes, XScore, XVenue, XDate: Integer;
  TS: TTextStyle;
  procedure DrawCol(ALeft, ARight: Integer; const ACap: string; AAlign: TAlignment);
  begin
    TS.Alignment := AAlign;
    C.TextRect(Rect(ALeft, 0, ARight, H), ALeft, 0, ACap, TS);
  end;
begin
  W := pbResultsColHdr.Width;
  H := pbResultsColHdr.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbResultsColHdr.Canvas;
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
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  XAtt   := W - 104;
  XRes   := XAtt - 56;
  XScore := XRes - 88;
  XVenue := 162;
  XDate  := 56;

  DrawCol(8, XDate - 4, 'MD', taCenter);
  DrawCol(XDate, XVenue - 4, 'DATE', taCenter);
  DrawCol(XVenue, XVenue + 48, 'H/A', taCenter);
  DrawCol(XVenue + 54, XScore - 4, 'OPPONENT', taLeftJustify);
  DrawCol(XScore, XRes, 'SCORE', taCenter);
  DrawCol(XRes, XAtt, 'RES', taCenter);
  DrawCol(XAtt, W - 8, 'ATTENDANCE', taRightJustify);
end;

procedure TFraHistory.lstResultsDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  F: TFixture;
  OppClub: TClub;
  W, XAtt, XRes, XScore, XVenue, XDate: Integer;
  BgClr: TColor;
  IsHome: Boolean;
  UGF, UGA: Byte;
  ResChar: Char;
  ResPair: TStatusColorPair;
  OppName, VenueStr: string;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FResultsCount) or (FClub = nil) then
    Exit;

  F := FResultsList[Index];
  if F = nil then
    Exit;

  C := lstResults.Canvas;
  W := ARect.Right - ARect.Left;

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

  XAtt   := ARect.Left + W - 104;
  XRes   := XAtt - 56;
  XScore := XRes - 88;
  XVenue := ARect.Left + 162;
  XDate  := ARect.Left + 56;

  IsHome := F.HomeClubId = FClub.Id;
  if IsHome then
  begin
    UGF := F.HomeGoals;
    UGA := F.AwayGoals;
    VenueStr := 'H';
    OppClub := nil;
    if FState <> nil then OppClub := FState.FindClubById(F.AwayClubId);
    if OppClub <> nil then OppName := OppClub.Name else OppName := F.AwayClubName;
  end
  else
  begin
    UGF := F.AwayGoals;
    UGA := F.HomeGoals;
    VenueStr := 'A';
    OppClub := nil;
    if FState <> nil then OppClub := FState.FindClubById(F.HomeClubId);
    if OppClub <> nil then OppName := OppClub.Name else OppName := F.HomeClubName;
  end;

  if UGF > UGA then ResChar := 'W'
  else if UGF = UGA then ResChar := 'D'
  else ResChar := 'L';

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_SM;

  // MD
  C.Font.Style := [fsBold];
  C.Font.Color := CLR_TEXT_MUTED;
  TS.Alignment := taCenter;
  C.TextRect(Rect(ARect.Left + 8, ARect.Top, XDate - 4, ARect.Bottom),
    ARect.Left + 8, ARect.Top, IntToStr(F.Matchday), TS);

  // Date
  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_SECONDARY;
  C.TextRect(Rect(XDate, ARect.Top, XVenue - 4, ARect.Bottom),
    XDate, ARect.Top, TFormatHelpers.FormatISODateShort(F.MatchDate), TS);

  // Venue H/A
  C.Font.Style := [fsBold];
  if IsHome then C.Font.Color := CLR_ACCENT_INFO
  else C.Font.Color := CLR_TEXT_SECONDARY;
  C.TextRect(Rect(XVenue, ARect.Top, XVenue + 48, ARect.Bottom),
    XVenue, ARect.Top, VenueStr, TS);

  // Opponent
  C.Font.Color := CLR_TEXT_PRIMARY;
  TS.Alignment := taLeftJustify;
  C.TextRect(Rect(XVenue + 54, ARect.Top, XScore - 4, ARect.Bottom),
    XVenue + 54, ARect.Top, OppName, TS);

  // Scoreline (User-perspective score: UGF - UGA)
  TS.Alignment := taCenter;
  C.TextRect(Rect(XScore, ARect.Top, XRes, ARect.Bottom),
    XScore, ARect.Top, TFormatHelpers.FormatScoreline(UGF, UGA, True), TS);

  // W / D / L Badge
  ResPair := TStatusColors.ForFormChar(ResChar);
  C.Font.Size := UI_FONT_XS;
  TUITheme.DrawBadge(
    C, Rect(XRes + 12, ARect.Top + 7, XAtt - 12, ARect.Bottom - 8),
    ResChar, ResPair.Bg, ResPair.Fg
  );

  // Attendance
  C.Brush.Style := bsClear;
  C.Font.Size   := UI_FONT_SM;
  C.Font.Style  := [];
  C.Font.Color  := CLR_TEXT_SECONDARY;
  TS.Alignment  := taRightJustify;
  C.TextRect(Rect(XAtt, ARect.Top, ARect.Right - 8, ARect.Bottom),
    XAtt, ARect.Top, TFormatHelpers.FormatAttendance(F.Attendance), TS);
end;

end.

