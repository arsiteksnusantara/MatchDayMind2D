unit uCtrlSquadGrid;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, StdCtrls, Grids, Math,
  uGameTypes, uModelPlayer, uModelClub,
  uUITheme, uStatusColors, uFormatHelpers, uCtrlFormBadges;

type
  { Column indices for the virtual owner-drawn Squad Grid }
  TSquadGridCol = (
    sgcNumber,
    sgcPosition,
    sgcName,
    sgcAge,
    sgcStatus,
    sgcOverall,
    sgcCondition,
    sgcMorale,
    sgcForm,
    sgcApps,
    sgcGoals,
    sgcAssists,
    sgcRating,
    sgcWage,
    sgcValue,
    sgcContract
  );

  { Squad scope filter }
  TSquadScopeFilter = (
    ssfAll,
    ssfSeniorOnly,
    ssfAcademyOnly
  );

  { Positional group filter }
  TSquadPosFilter = (
    spfAll,
    spfGK,
    spfDEF,
    spfMID,
    spfFWD
  );

  TSquadPlayerEvent = procedure(Sender: TObject; APlayer: TPlayer) of object;

  { High-efficiency, zero-cell-string virtual Squad Grid for LCL/Win32.
    Renders directly from a compact TPlayer pointer array with O(N log N)
    in-place QuickSort, semantic badges, inline condition bars, and form pills. }
  TCtrlSquadGrid = class(TCustomDrawGrid)
  private
    FSource: array of TPlayer;
    FVisible: array of TPlayer;
    FVisibleCount: Integer;
    FSeasonYear: Integer;
    FSortCol: TSquadGridCol;
    FSortAsc: Boolean;
    FScopeFilter: TSquadScopeFilter;
    FPosFilter: TSquadPosFilter;
    FSearchFilter: string;
    FHoverRow: Integer;
    FSelectedPlayerId: Integer;
    FOnPlayerSelect: TSquadPlayerEvent;
    FOnPlayerDoubleClick: TSquadPlayerEvent;

    procedure SetScopeFilter(AValue: TSquadScopeFilter);
    procedure SetPosFilter(AValue: TSquadPosFilter);
    procedure SetSearchFilter(const AValue: string);
    procedure SetSeasonYear(AValue: Integer);

    procedure InitColumnLayout;
    procedure AdjustNameColumnWidth;
    function MatchesFilters(APlayer: TPlayer; const ALowerQuery: string): Boolean;
    function ComparePlayers(A, B: TPlayer): Integer;
    procedure QuickSortVisible(ALo, AHi: Integer);
    procedure RebuildVisibleList;
    procedure RestoreSelectionById(APlayerId: Integer);

    procedure DrawHeaderCell(ACol: Integer; const ARect: TRect);
    procedure DrawDataCell(ACol, ARow: Integer; const ARect: TRect;
      AState: TGridDrawState);
    procedure DoPlayerSelect(APlayer: TPlayer);
  protected
    procedure DrawCell(aCol, aRow: Integer; aRect: TRect;
      aState: TGridDrawState); override;
    procedure HeaderClick(IsColumn: Boolean; Index: Integer); override;
    function SelectCell(aCol, aRow: Integer): Boolean; override;
    procedure DblClick; override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;

    // Data Binding
    procedure LoadFromClub(AClub: TClub; ASeasonYear: Integer = 2026);
    procedure LoadFromArray(const APlayers: array of TPlayer;
      ASeasonYear: Integer = 2026);
    procedure ClearPlayers;
    procedure RefreshView;

    // Sorting & Selection
    procedure SortByColumn(ACol: TSquadGridCol; AAscending: Boolean);
    function GetPlayerAtRow(ARow: Integer): TPlayer; inline;
    function GetSelectedPlayer: TPlayer; inline;
    function SelectPlayerById(APlayerId: Integer): Boolean;

    property VisiblePlayerCount: Integer read FVisibleCount;
    property SortColumn: TSquadGridCol read FSortCol;
    property SortAscending: Boolean read FSortAsc;
    property SeasonYear: Integer read FSeasonYear write SetSeasonYear;
  published
    property Align;
    property Anchors;
    property Constraints;
    property Enabled;
    property Font;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property Visible;

    property ScopeFilter: TSquadScopeFilter read FScopeFilter write SetScopeFilter default ssfAll;
    property PosFilter: TSquadPosFilter read FPosFilter write SetPosFilter default spfAll;
    property SearchFilter: string read FSearchFilter write SetSearchFilter;

    property OnPlayerSelect: TSquadPlayerEvent read FOnPlayerSelect write FOnPlayerSelect;
    property OnPlayerDoubleClick: TSquadPlayerEvent read FOnPlayerDoubleClick write FOnPlayerDoubleClick;
  end;

implementation

const
  COL_COUNT = Ord(High(TSquadGridCol)) + 1;

  COL_TITLES: array[TSquadGridCol] of string = (
    '#', 'Pos', 'Player', 'Age', 'Status', 'OVR',
    'Cond', 'Mor', 'Form', 'App', 'G', 'A',
    'Rat', 'Wage', 'Value', 'Exp'
  );

  COL_WIDTHS: array[TSquadGridCol] of Integer = (
    34,  // #
    48,  // Pos
    190, // Player (auto-stretches)
    38,  // Age
    72,  // Status
    46,  // OVR
    76,  // Cond
    44,  // Mor
    108, // Form
    40,  // App
    34,  // G
    34,  // A
    44,  // Rat
    74,  // Wage
    74,  // Value
    66   // Exp
  );

  COL_ALIGNS: array[TSquadGridCol] of TAlignment = (
    taCenter,       // #
    taCenter,       // Pos
    taLeftJustify,  // Player
    taCenter,       // Age
    taCenter,       // Status
    taCenter,       // OVR
    taCenter,       // Cond
    taCenter,       // Mor
    taCenter,       // Form
    taCenter,       // App
    taCenter,       // G
    taCenter,       // A
    taCenter,       // Rat
    taRightJustify, // Wage
    taRightJustify, // Value
    taCenter        // Exp
  );

  NAME_COL_MIN_WIDTH = 150;

{ TCtrlSquadGrid }

constructor TCtrlSquadGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  DoubleBuffered   := True;
  BorderStyle      := bsNone;
  Color            := CLR_BG_PANEL;
  FixedColor       := CLR_BG_HEADER;
  AlternateColor   := CLR_BG_ROW_ALT;
  GridLineColor    := CLR_BORDER_SUBTLE;
  SelectedColor    := CLR_BG_SELECTED;
  Flat             := True;
  GridLineWidth    := 1;
  DefaultDrawing   := False;
  ScrollBars       := ssAutoBoth;

  Options := [
    goFixedVertLine,
    goFixedHorzLine,
    goHorzLine,
    goRowSelect,
    goColSizing,
    goSmoothScroll,
    goThumbTracking
  ];

  Font.Name       := UI_FONT_NAME;
  Font.Size       := UI_FONT_SM;
  Font.Color      := CLR_TEXT_PRIMARY;
  TitleFont.Name  := UI_FONT_NAME;
  TitleFont.Size  := UI_FONT_XS;
  TitleFont.Color := CLR_TEXT_SECONDARY;
  TitleFont.Style := [fsBold];

  FSeasonYear       := 2026;
  FSortCol          := sgcPosition;
  FSortAsc          := True;
  FScopeFilter      := ssfAll;
  FPosFilter        := spfAll;
  FSearchFilter     := '';
  FHoverRow         := -1;
  FVisibleCount     := 0;
  FSelectedPlayerId := 0;

  InitColumnLayout;
end;

procedure TCtrlSquadGrid.InitColumnLayout;
var
  C: TSquadGridCol;
begin
  FixedCols        := 0;
  FixedRows        := 1;
  ColCount         := COL_COUNT;
  RowCount         := 1;
  DefaultRowHeight := UI_ROW_HEIGHT + 2;
  RowHeights[0]    := UI_HEADER_HEIGHT;

  for C := Low(TSquadGridCol) to High(TSquadGridCol) do
    ColWidths[Ord(C)] := COL_WIDTHS[C];
end;

procedure TCtrlSquadGrid.AdjustNameColumnWidth;
var
  C: TSquadGridCol;
  OtherW, AvailW: Integer;
begin
  if (ClientWidth <= 0) or (ColCount < COL_COUNT) then
    Exit;

  OtherW := 0;
  for C := Low(TSquadGridCol) to High(TSquadGridCol) do
    if C <> sgcName then
      Inc(OtherW, ColWidths[Ord(C)]);

  AvailW := ClientWidth - OtherW - 2;
  if AvailW < NAME_COL_MIN_WIDTH then
    AvailW := NAME_COL_MIN_WIDTH;

  if ColWidths[Ord(sgcName)] <> AvailW then
    ColWidths[Ord(sgcName)] := AvailW;
end;

procedure TCtrlSquadGrid.SetScopeFilter(AValue: TSquadScopeFilter);
begin
  if FScopeFilter = AValue then
    Exit;
  FScopeFilter := AValue;
  RebuildVisibleList;
end;

procedure TCtrlSquadGrid.SetPosFilter(AValue: TSquadPosFilter);
begin
  if FPosFilter = AValue then
    Exit;
  FPosFilter := AValue;
  RebuildVisibleList;
end;

procedure TCtrlSquadGrid.SetSearchFilter(const AValue: string);
begin
  if FSearchFilter = AValue then
    Exit;
  FSearchFilter := AValue;
  RebuildVisibleList;
end;

procedure TCtrlSquadGrid.SetSeasonYear(AValue: Integer);
begin
  if FSeasonYear = AValue then
    Exit;
  FSeasonYear := AValue;
  Invalidate;
end;

function TCtrlSquadGrid.MatchesFilters(APlayer: TPlayer;
  const ALowerQuery: string): Boolean;
var
  OrdPos: Integer;
begin
  if (APlayer = nil) or APlayer.IsRetired then
    Exit(False);

  case FScopeFilter of
    ssfSeniorOnly:
      if APlayer.IsAcademy then
        Exit(False);
    ssfAcademyOnly:
      if not APlayer.IsAcademy then
        Exit(False);
  end;

  if FPosFilter <> spfAll then
  begin
    OrdPos := Ord(APlayer.Position);
    case FPosFilter of
      spfGK:  if APlayer.Position <> posGK then Exit(False);
      spfDEF: if (APlayer.Position = posGK) or (OrdPos > 4) then Exit(False);
      spfMID: if (OrdPos < 5) or (OrdPos > 9) then Exit(False);
      spfFWD: if OrdPos < 10 then Exit(False);
    end;
  end;

  if ALowerQuery <> '' then
  begin
    if (Pos(ALowerQuery, LowerCase(APlayer.GetFullName)) = 0) and
       (Pos(ALowerQuery, LowerCase(PosToStr(APlayer.Position))) = 0) then
      Exit(False);
  end;

  Result := True;
end;

function TCtrlSquadGrid.ComparePlayers(A, B: TPlayer): Integer;
var
  Diff: Integer;
  FDiff: Single;
  StatA, StatB: Integer;
begin
  if A = B then
    Exit(0);

  Diff := 0;
  case FSortCol of
    sgcNumber:
      Diff := Integer(A.ShirtNumber) - Integer(B.ShirtNumber);
    sgcPosition:
      Diff := Ord(A.Position) - Ord(B.Position);
    sgcName:
      Diff := CompareText(A.LastName, B.LastName);
    sgcAge:
      Diff := Integer(A.Age) - Integer(B.Age);
    sgcStatus:
      begin
        if A.InjuryDays > 0 then StatA := 3
        else if A.SuspensionMatches > 0 then StatA := 2
        else if A.Condition < 65.0 then StatA := 1
        else StatA := 0;

        if B.InjuryDays > 0 then StatB := 3
        else if B.SuspensionMatches > 0 then StatB := 2
        else if B.Condition < 65.0 then StatB := 1
        else StatB := 0;

        Diff := StatA - StatB;
      end;
    sgcOverall:
      Diff := Integer(A.GetOverallRating) - Integer(B.GetOverallRating);
    sgcCondition:
      begin
        FDiff := A.Condition - B.Condition;
        if FDiff < -0.05 then Diff := -1
        else if FDiff > 0.05 then Diff := 1;
      end;
    sgcMorale:
      Diff := Integer(A.Morale) - Integer(B.Morale);
    sgcForm:
      Diff := CompareStr(A.FormLast5, B.FormLast5);
    sgcApps:
      Diff := Integer(A.AppearancesSeason) - Integer(B.AppearancesSeason);
    sgcGoals:
      Diff := Integer(A.GoalsSeason) - Integer(B.GoalsSeason);
    sgcAssists:
      Diff := Integer(A.AssistsSeason) - Integer(B.AssistsSeason);
    sgcRating:
      begin
        FDiff := A.AvgRatingSeason - B.AvgRatingSeason;
        if FDiff < -0.01 then Diff := -1
        else if FDiff > 0.01 then Diff := 1;
      end;
    sgcWage:
      Diff := A.WageWeekly - B.WageWeekly;
    sgcValue:
      Diff := A.MarketValue - B.MarketValue;
    sgcContract:
      Diff := Integer(A.ContractEndYear) - Integer(B.ContractEndYear);
  end;

  if not FSortAsc then
    Diff := -Diff;

  // Deterministic tie-breakers: Position ASC -> OVR DESC -> Id ASC
  if Diff = 0 then
    Diff := Ord(A.Position) - Ord(B.Position);
  if Diff = 0 then
    Diff := Integer(B.GetOverallRating) - Integer(A.GetOverallRating);
  if Diff = 0 then
    Diff := A.Id - B.Id;

  Result := Diff;
end;

procedure TCtrlSquadGrid.QuickSortVisible(ALo, AHi: Integer);
var
  I, J: Integer;
  Pivot, Tmp: TPlayer;
begin
  I := ALo;
  J := AHi;
  Pivot := FVisible[(ALo + AHi) shr 1];

  repeat
    while ComparePlayers(FVisible[I], Pivot) < 0 do
      Inc(I);
    while ComparePlayers(FVisible[J], Pivot) > 0 do
      Dec(J);
    if I <= J then
    begin
      if I <> J then
      begin
        Tmp := FVisible[I];
        FVisible[I] := FVisible[J];
        FVisible[J] := Tmp;
      end;
      Inc(I);
      Dec(J);
    end;
  until I > J;

  if ALo < J then
    QuickSortVisible(ALo, J);
  if I < AHi then
    QuickSortVisible(I, AHi);
end;

procedure TCtrlSquadGrid.RebuildVisibleList;
var
  I, SrcLen, PrevSelId: Integer;
  LowerQuery: string;
begin
  PrevSelId := FSelectedPlayerId;
  SrcLen := Length(FSource);

  if Length(FVisible) < SrcLen then
    SetLength(FVisible, SrcLen);

  LowerQuery := LowerCase(Trim(FSearchFilter));
  FVisibleCount := 0;

  for I := 0 to SrcLen - 1 do
    if MatchesFilters(FSource[I], LowerQuery) then
    begin
      FVisible[FVisibleCount] := FSource[I];
      Inc(FVisibleCount);
    end;

  if FVisibleCount > 1 then
    QuickSortVisible(0, FVisibleCount - 1);

  BeginUpdate;
  try
    RowCount := FVisibleCount + 1;
    RowHeights[0] := UI_HEADER_HEIGHT;
    FHoverRow := -1;
    RestoreSelectionById(PrevSelId);
  finally
    EndUpdate(True);
  end;
end;

procedure TCtrlSquadGrid.RestoreSelectionById(APlayerId: Integer);
var
  I: Integer;
begin
  if FVisibleCount <= 0 then
  begin
    FSelectedPlayerId := 0;
    Exit;
  end;

  if APlayerId > 0 then
  begin
    for I := 0 to FVisibleCount - 1 do
      if FVisible[I].Id = APlayerId then
      begin
        Row := I + 1;
        FSelectedPlayerId := APlayerId;
        Exit;
      end;
  end;

  Row := 1;
  FSelectedPlayerId := FVisible[0].Id;
end;

procedure TCtrlSquadGrid.LoadFromClub(AClub: TClub; ASeasonYear: Integer);
var
  I, Cnt: Integer;
begin
  FSeasonYear := ASeasonYear;
  if AClub = nil then
  begin
    ClearPlayers;
    Exit;
  end;

  Cnt := AClub.Squad.Count;
  SetLength(FSource, Cnt);
  for I := 0 to Cnt - 1 do
    FSource[I] := AClub.Squad[I];

  RebuildVisibleList;
end;

procedure TCtrlSquadGrid.LoadFromArray(const APlayers: array of TPlayer;
  ASeasonYear: Integer);
var
  I, Cnt: Integer;
begin
  FSeasonYear := ASeasonYear;
  Cnt := Length(APlayers);
  SetLength(FSource, Cnt);
  for I := 0 to Cnt - 1 do
    FSource[I] := APlayers[I];

  RebuildVisibleList;
end;

procedure TCtrlSquadGrid.ClearPlayers;
begin
  SetLength(FSource, 0);
  SetLength(FVisible, 0);
  FVisibleCount := 0;
  FSelectedPlayerId := 0;
  FHoverRow := -1;
  RowCount := 1;
  Invalidate;
end;

procedure TCtrlSquadGrid.RefreshView;
begin
  RebuildVisibleList;
end;

procedure TCtrlSquadGrid.SortByColumn(ACol: TSquadGridCol; AAscending: Boolean);
begin
  FSortCol := ACol;
  FSortAsc := AAscending;
  RebuildVisibleList;
end;

function TCtrlSquadGrid.GetPlayerAtRow(ARow: Integer): TPlayer;
var
  Idx: Integer;
begin
  Idx := ARow - 1;
  if (Idx >= 0) and (Idx < FVisibleCount) then
    Result := FVisible[Idx]
  else
    Result := nil;
end;

function TCtrlSquadGrid.GetSelectedPlayer: TPlayer;
begin
  Result := GetPlayerAtRow(Row);
end;

function TCtrlSquadGrid.SelectPlayerById(APlayerId: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  if APlayerId <= 0 then
    Exit;

  for I := 0 to FVisibleCount - 1 do
    if FVisible[I].Id = APlayerId then
    begin
      Row := I + 1;
      FSelectedPlayerId := APlayerId;
      DoPlayerSelect(FVisible[I]);
      Exit(True);
    end;
end;

procedure TCtrlSquadGrid.DoPlayerSelect(APlayer: TPlayer);
begin
  if APlayer <> nil then
    FSelectedPlayerId := APlayer.Id
  else
    FSelectedPlayerId := 0;

  if Assigned(FOnPlayerSelect) then
    FOnPlayerSelect(Self, APlayer);
end;

procedure TCtrlSquadGrid.DrawHeaderCell(ACol: Integer; const ARect: TRect);
var
  ColEnum: TSquadGridCol;
  TitleTxt: string;
  TextR: TRect;
  TS: TTextStyle;
begin
  ColEnum := TSquadGridCol(ACol);

  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := CLR_BG_HEADER;
  Canvas.FillRect(ARect);

  // Subtle bottom border under header
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := CLR_BORDER_DEFAULT;
  Canvas.Line(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1);

  TitleTxt := COL_TITLES[ColEnum];
  if ColEnum = FSortCol then
  begin
    if FSortAsc then
      TitleTxt := TitleTxt + ' ^'
    else
      TitleTxt := TitleTxt + ' v';
  end;

  Canvas.Font.Assign(TitleFont);
  if ColEnum = FSortCol then
    Canvas.Font.Color := CLR_ACCENT_PRIMARY
  else
    Canvas.Font.Color := CLR_TEXT_SECONDARY;
  Canvas.Brush.Style := bsClear;

  TextR := Rect(ARect.Left + 4, ARect.Top, ARect.Right - 4, ARect.Bottom);
  TS := Canvas.TextStyle;
  TS.Alignment   := COL_ALIGNS[ColEnum];
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;
  Canvas.TextRect(TextR, TextR.Left, TextR.Top, TitleTxt, TS);
end;

procedure TCtrlSquadGrid.DrawDataCell(ACol, ARow: Integer; const ARect: TRect;
  AState: TGridDrawState);
var
  P: TPlayer;
  ColEnum: TSquadGridCol;
  BgClr, TxtClr: TColor;
  Pair: TStatusColorPair;
  TextR, BadgeR, BarR: TRect;
  Txt: string;
  Ovr: Byte;
  TS: TTextStyle;
begin
  P := GetPlayerAtRow(ARow);

  // 1. Row Background (Selected > Hover > Alternate > Base)
  if gdSelected in AState then
    BgClr := CLR_BG_SELECTED
  else if ARow = FHoverRow then
    BgClr := CLR_BG_HOVER
  else if (ARow and 1) = 0 then
    BgClr := CLR_BG_ROW_ALT
  else
    BgClr := CLR_BG_PANEL;

  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := BgClr;
  Canvas.FillRect(ARect);

  // Bottom horizontal divider
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := CLR_BORDER_SUBTLE;
  Canvas.Line(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1);

  if P = nil then
    Exit;

  ColEnum := TSquadGridCol(ACol);
  Canvas.Font.Assign(Font);
  Canvas.Brush.Style := bsClear;

  TS := Canvas.TextStyle;
  TS.Alignment   := COL_ALIGNS[ColEnum];
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  TextR := Rect(ARect.Left + 5, ARect.Top, ARect.Right - 5, ARect.Bottom);

  case ColEnum of
    sgcNumber:
      begin
        Canvas.Font.Color := CLR_TEXT_MUTED;
        Canvas.TextRect(TextR, TextR.Left, TextR.Top, IntToStr(P.ShirtNumber), TS);
      end;

    sgcPosition:
      begin
        Pair := TStatusColors.ForPosition(P.Position);
        BadgeR := Rect(ARect.Left + 5, ARect.Top + 4, ARect.Right - 5, ARect.Bottom - 5);
        Canvas.Font.Size  := UI_FONT_XS;
        Canvas.Font.Style := [fsBold];
        TUITheme.DrawBadge(Canvas, BadgeR, PosToStr(P.Position), Pair.Bg, Pair.Fg);
      end;

    sgcName:
      begin
        Txt := P.GetFullName;
        if P.IsTransferListed then
          Txt := Txt + ' [LST]'
        else if P.IsAcademy then
          Txt := Txt + ' [U21]';

        if P.IsInjured or (P.SuspensionMatches > 0) then
          Canvas.Font.Color := CLR_TEXT_SECONDARY
        else
          Canvas.Font.Color := CLR_TEXT_PRIMARY;
        Canvas.Font.Style := [fsBold];
        Canvas.TextRect(TextR, TextR.Left, TextR.Top, Txt, TS);
      end;

    sgcAge:
      begin
        Canvas.Font.Color := CLR_TEXT_SECONDARY;
        Canvas.TextRect(TextR, TextR.Left, TextR.Top, IntToStr(P.Age), TS);
      end;

    sgcStatus:
      begin
        Pair := TStatusColors.ForAvailability(P.InjuryDays, P.SuspensionMatches, P.Condition);
        Txt := TFormatHelpers.FormatPlayerAvailability(P.InjuryDays, P.SuspensionMatches, P.Condition);
        BadgeR := Rect(ARect.Left + 4, ARect.Top + 4, ARect.Right - 4, ARect.Bottom - 5);
        Canvas.Font.Size  := UI_FONT_XS;
        Canvas.Font.Style := [fsBold];
        TUITheme.DrawBadge(Canvas, BadgeR, Txt, Pair.Bg, Pair.Fg);
      end;

    sgcOverall:
      begin
        Ovr := P.GetOverallRating;
        Canvas.Font.Color := TStatusColors.ForOverall(Ovr);
        Canvas.Font.Style := [fsBold];
        Canvas.TextRect(TextR, TextR.Left, TextR.Top, IntToStr(Ovr), TS);
      end;

    sgcCondition:
      begin
        BarR := Rect(ARect.Left + 5, ARect.Top + 6, ARect.Right - 5, ARect.Bottom - 7);
        TxtClr := TStatusColors.ForCondition(P.Condition);
        TUITheme.DrawProgressBar(Canvas, BarR, P.Condition, TxtClr, CLR_BG_DARKEST);

        Canvas.Brush.Style := bsClear;
        Canvas.Font.Size   := UI_FONT_XS;
        Canvas.Font.Style  := [fsBold];
        Canvas.Font.Color  := CLR_TEXT_PRIMARY;
        Canvas.TextRect(BarR, BarR.Left, BarR.Top,
          TFormatHelpers.FormatPercent(P.Condition, 0), TS);
      end;

    sgcMorale:
      begin
        Canvas.Font.Color := TStatusColors.ForMorale(P.Morale);
        Canvas.Font.Style := [fsBold];
        Canvas.TextRect(TextR, TextR.Left, TextR.Top, IntToStr(P.Morale) + '%', TS);
      end;

    sgcForm:
      begin
        Canvas.Font.Size  := UI_FONT_XS;
        Canvas.Font.Style := [fsBold];
        TCtrlFormBadges.DrawFormBadges(
          Canvas,
          Rect(ARect.Left + 4, ARect.Top + 3, ARect.Right - 4, ARect.Bottom - 4),
          P.FormLast5, 5, 17, 2, 3, False, False, taCenter
        );
      end;

    sgcApps:
      begin
        Canvas.Font.Color := CLR_TEXT_SECONDARY;
        Canvas.TextRect(TextR, TextR.Left, TextR.Top, IntToStr(P.AppearancesSeason), TS);
      end;

    sgcGoals:
      begin
        if P.GoalsSeason > 0 then
          Canvas.Font.Color := CLR_TEXT_PRIMARY
        else
          Canvas.Font.Color := CLR_TEXT_MUTED;
        Canvas.TextRect(TextR, TextR.Left, TextR.Top, IntToStr(P.GoalsSeason), TS);
      end;

    sgcAssists:
      begin
        if P.AssistsSeason > 0 then
          Canvas.Font.Color := CLR_TEXT_PRIMARY
        else
          Canvas.Font.Color := CLR_TEXT_MUTED;
        Canvas.TextRect(TextR, TextR.Left, TextR.Top, IntToStr(P.AssistsSeason), TS);
      end;

    sgcRating:
      begin
        Canvas.Font.Color := TStatusColors.ForMatchRating(
          P.AvgRatingSeason, P.AppearancesSeason > 0
        );
        Canvas.Font.Style := [fsBold];
        Canvas.TextRect(TextR, TextR.Left, TextR.Top,
          TFormatHelpers.FormatRating(P.AvgRatingSeason, P.AppearancesSeason > 0), TS);
      end;

    sgcWage:
      begin
        Canvas.Font.Color := CLR_TEXT_SECONDARY;
        Canvas.TextRect(TextR, TextR.Left, TextR.Top,
          TFormatHelpers.FormatWageWeekly(P.WageWeekly), TS);
      end;

    sgcValue:
      begin
        Canvas.Font.Color := CLR_TEXT_PRIMARY;
        Canvas.TextRect(TextR, TextR.Left, TextR.Top,
          TFormatHelpers.FormatMoneyCompact(P.MarketValue), TS);
      end;

    sgcContract:
      begin
        if P.ContractEndYear <= FSeasonYear then
          Canvas.Font.Color := CLR_STATUS_WARNING
        else
          Canvas.Font.Color := CLR_TEXT_SECONDARY;
        Canvas.TextRect(TextR, TextR.Left, TextR.Top,
          TFormatHelpers.FormatContractExpiry(P.ContractEndYear, FSeasonYear), TS);
      end;
  end;
end;

procedure TCtrlSquadGrid.DrawCell(aCol, aRow: Integer; aRect: TRect;
  aState: TGridDrawState);
begin
  if (aCol < 0) or (aCol >= COL_COUNT) then
    Exit;

  if aRow = 0 then
    DrawHeaderCell(aCol, aRect)
  else
    DrawDataCell(aCol, aRow, aRect, aState);
end;

procedure TCtrlSquadGrid.HeaderClick(IsColumn: Boolean; Index: Integer);
var
  ClickedCol: TSquadGridCol;
begin
  inherited HeaderClick(IsColumn, Index);
  if (not IsColumn) or (Index < 0) or (Index >= COL_COUNT) then
    Exit;

  ClickedCol := TSquadGridCol(Index);
  if ClickedCol = FSortCol then
    FSortAsc := not FSortAsc
  else
  begin
    FSortCol := ClickedCol;
    // Default descending for numeric performance/value columns; ascending for identity/pos
    FSortAsc := ClickedCol in [sgcNumber, sgcPosition, sgcName, sgcAge, sgcStatus, sgcContract];
  end;

  RebuildVisibleList;
end;

function TCtrlSquadGrid.SelectCell(aCol, aRow: Integer): Boolean;
begin
  Result := inherited SelectCell(aCol, aRow);
  if Result and (aRow >= FixedRows) then
    DoPlayerSelect(GetPlayerAtRow(aRow));
end;

procedure TCtrlSquadGrid.DblClick;
var
  P: TPlayer;
begin
  inherited DblClick;
  P := GetSelectedPlayer;
  if (P <> nil) and Assigned(FOnPlayerDoubleClick) then
    FOnPlayerDoubleClick(Self, P);
end;

procedure TCtrlSquadGrid.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  ACol, ARow, OldHover: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  MouseToCell(X, Y, ACol, ARow);

  if ARow < FixedRows then
    ARow := -1;

  if ARow <> FHoverRow then
  begin
    OldHover := FHoverRow;
    FHoverRow := ARow;
    if OldHover >= FixedRows then
      InvalidateRow(OldHover);
    if FHoverRow >= FixedRows then
      InvalidateRow(FHoverRow);
  end;
end;

procedure TCtrlSquadGrid.MouseLeave;
var
  OldHover: Integer;
begin
  inherited MouseLeave;
  if FHoverRow >= FixedRows then
  begin
    OldHover := FHoverRow;
    FHoverRow := -1;
    InvalidateRow(OldHover);
  end;
end;

procedure TCtrlSquadGrid.Resize;
begin
  inherited Resize;
  AdjustNameColumnWidth;
end;

end.
