unit uFrmStartCareer;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, Dialogs, ExtCtrls,
  StdCtrls, LCLType, Math,
  uAppConstants, uGameTypes,
  uModelPlayer, uModelClub, uModelLeague, uGameState,
  uBoardEngine, uCtrlCyberButton,
  uUITheme, uStatusColors, uFormatHelpers, uAssetManager,
  uCtrlProgressBar, uFrmConfirmDialog, uFrmDataEditor;

type
  { Selected start-up workflow mode }
  TStartCareerMode = (
    scmNone,
    scmNewCareer,
    scmLoadCareer
  );

  { Stack-allocated metadata for an existing save file }
  TSaveSlotInfo = record
    FileName: string;
    FullPath: string;
    DisplayName: string;
    FileSizeBytes: Int64;
    ModifiedTime: TDateTime;
  end;

  { Stack-allocated output contract returned to the application controller }
  TStartCareerResult = record
    Mode: TStartCareerMode;
    ManagerName: string;
    SaveFilePath: string;
    SelectedLeagueId: Integer;
    SelectedClubId: Integer;

    procedure Clear; inline;
  end;

  { High-efficiency New Career Wizard & Load Save Dialog for LCL/Win32.
    Uses pointer/record arrays with in-place QuickSort and owner-drawn lists
    for zero-flicker club browsing and save-slot management. }
  TFrmStartCareer = class(TForm)
    pnlFrame: TPanel;
    pnlAccent: TPanel;
    pnlHeader: TPanel;
    lblTitle: TLabel;
    lblSubtitle: TLabel;
    btnTabNew: TButton;
    btnTabLoad: TButton;
    pnlBody: TPanel;
    pnlNewCareer: TPanel;
    pnlManagerBar: TPanel;
    lblManagerCap: TLabel;
    edtManagerName: TEdit;
    lblSaveNameCap: TLabel;
    edtSaveName: TEdit;
    lblLeagueCap: TLabel;
    cbLeague: TComboBox;
    pnlClubSplit: TPanel;
    pnlClubListHost: TPanel;
    pnlClubColHdr: TPanel;
    pbClubColHdr: TPaintBox;
    lstClubs: TListBox;
    pnlClubPreview: TPanel;
    pbClubLogo: TPaintBox;
    lblPreviewHeader: TLabel;
    lblClubName: TLabel;
    lblClubLeague: TLabel;
    lblRepCap: TLabel;
    pnlRepBarHost: TPanel;
    lblStadiumVal: TLabel;
    lblTargetVal: TLabel;
    lblCashVal: TLabel;
    lblTransferVal: TLabel;
    lblWageVal: TLabel;
    lblSquadVal: TLabel;
    lblAvgOvrVal: TLabel;
    pnlLoadCareer: TPanel;
    pnlLoadHdr: TPanel;
    lblLoadHeader: TLabel;
    lblSaveDirInfo: TLabel;
    btnRefreshSaves: TButton;
    pnlSaveColHdr: TPanel;
    pbSaveColHdr: TPaintBox;
    lstSaves: TListBox;
    pnlFooter: TPanel;
    lblStatusHint: TLabel;
    btnDataEditor: TButton;
    btnDeleteSave: TButton;
    btnPrimary: TButton;
    btnCancel: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure btnTabNewClick(Sender: TObject);
    procedure btnTabLoadClick(Sender: TObject);
    procedure edtManagerNameChange(Sender: TObject);
    procedure edtSaveNameChange(Sender: TObject);
    procedure cbLeagueChange(Sender: TObject);
    procedure pbClubColHdrPaint(Sender: TObject);
    procedure pbClubLogoPaint(Sender: TObject);
    procedure lstClubsDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure lstClubsSelectionChange(Sender: TObject; User: Boolean);
    procedure lstClubsDblClick(Sender: TObject);
    procedure btnRefreshSavesClick(Sender: TObject);
    procedure pbSaveColHdrPaint(Sender: TObject);
    procedure lstSavesDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure lstSavesSelectionChange(Sender: TObject; User: Boolean);
    procedure lstSavesDblClick(Sender: TObject);
    procedure btnDataEditorClick(Sender: TObject);
    procedure btnDeleteSaveClick(Sender: TObject);
    procedure btnPrimaryClick(Sender: TObject);
    procedure btnCancelClick(Sender: TObject);
  private
    FState: TGameState;
    FSavesDir: string;
    FActiveMode: TStartCareerMode;
    FCustomSaveNameEdited: Boolean;
    FUpdatingUI: Boolean;

    FLeagueIds: array of Integer;
    FVisibleClubs: array of TClub;
    FClubCount: Integer;

    FSaveSlots: array of TSaveSlotInfo;
    FSaveCount: Integer;

    FBarClubRep: TCtrlProgressBar;
    FResultData: TStartCareerResult;

    procedure CreateRuntimeControls;
    procedure ApplyThemeLayout;
    procedure SwitchMode(AMode: TStartCareerMode);

    function GetSelectedLeague: TLeague;
    function GetSelectedClub: TClub; inline;
    function SanitizeFileName(const ARaw: string): string;
    procedure AutoSuggestSaveName;

    procedure PopulateLeagues;
    procedure RebuildClubsList;
    procedure QuickSortClubs(ALo, AHi: Integer);
    procedure UpdateClubPreview;

    procedure ScanSaveFiles;
    procedure QuickSortSaves(ALo, AHi: Integer);
    procedure UpdateActionState;
  public
    procedure InitializeDialog(AState: TGameState; const ASavesDir: string = '';
      AStartOnLoadTab: Boolean = False);

    class function Execute(out AResult: TStartCareerResult;
      AState: TGameState = nil; const ASavesDir: string = '';
      AStartOnLoadTab: Boolean = False; AOwner: TComponent = nil): Boolean;

    property ResultData: TStartCareerResult read FResultData;
  end;

implementation

{$R *.lfm}

{ TStartCareerResult }

procedure TStartCareerResult.Clear;
begin
  Mode             := scmNone;
  ManagerName      := '';
  SaveFilePath     := '';
  SelectedLeagueId := 0;
  SelectedClubId   := 0;
end;

{ TFrmStartCareer }

procedure TFrmStartCareer.FormCreate(Sender: TObject);
begin
  FState                := nil;
  FSavesDir             := '';
  FActiveMode           := scmNewCareer;
  FCustomSaveNameEdited := False;
  FUpdatingUI           := False;
  FClubCount            := 0;
  FSaveCount            := 0;
  FResultData.Clear;

  CreateRuntimeControls;
  ApplyThemeLayout;
end;

procedure TFrmStartCareer.CreateRuntimeControls;
begin
  FBarClubRep := TCtrlProgressBar.Create(Self);
  FBarClubRep.Parent       := pnlRepBarHost;
  FBarClubRep.Align        := alClient;
  FBarClubRep.ColorMode    := pbcCustom;
  FBarClubRep.BarColor     := CLR_ACCENT_GOLD;
  FBarClubRep.ShowText     := True;
  FBarClubRep.CornerRadius := 4;
  FBarClubRep.TextSuffix   := ' / 99';
end;

procedure TFrmStartCareer.ApplyThemeLayout;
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
  Color := CLR_BORDER_DEFAULT;

  TUITheme.ApplyPanelTheme(pnlFrame, False);
  pnlFrame.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlAccent, False);
  pnlAccent.Color := CLR_ACCENT_PRIMARY;

  TUITheme.ApplyPanelTheme(pnlHeader, False);
  pnlHeader.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlNewCareer, False);
  pnlNewCareer.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlManagerBar, True);
  TUITheme.ApplyPanelTheme(pnlClubSplit, False);
  pnlClubSplit.Color := CLR_BG_MAIN;

  TUITheme.ApplyPanelTheme(pnlClubListHost, False);
  pnlClubListHost.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlClubColHdr, False);
  pnlClubColHdr.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlClubPreview, True);
  TUITheme.ApplyPanelTheme(pnlRepBarHost, True);

  TUITheme.ApplyPanelTheme(pnlLoadCareer, False);
  pnlLoadCareer.Color := CLR_BG_PANEL;
  TUITheme.ApplyPanelTheme(pnlLoadHdr, False);
  pnlLoadHdr.Color := CLR_BG_HEADER;
  TUITheme.ApplyPanelTheme(pnlSaveColHdr, False);
  pnlSaveColHdr.Color := CLR_BG_DARKEST;

  TUITheme.ApplyPanelTheme(pnlFooter, False);
  pnlFooter.Color := CLR_BG_DARKEST;

  TUITheme.ApplyLabelTheme(lblTitle, UI_FONT_XL, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSubtitle, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyLabelTheme(lblManagerCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblSaveNameCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblLeagueCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);

  TUITheme.ApplyLabelTheme(lblPreviewHeader, UI_FONT_XS, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblClubName, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblClubLeague, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblRepCap, UI_FONT_XS, CLR_TEXT_SECONDARY, True);
  TUITheme.ApplyLabelTheme(lblStadiumVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblTargetVal, UI_FONT_SM, CLR_ACCENT_GOLD, True);
  TUITheme.ApplyLabelTheme(lblCashVal, UI_FONT_SM, CLR_STATUS_SUCCESS, True);
  TUITheme.ApplyLabelTheme(lblTransferVal, UI_FONT_SM, CLR_ACCENT_INFO, True);
  TUITheme.ApplyLabelTheme(lblWageVal, UI_FONT_SM, CLR_TEXT_PRIMARY, False);
  TUITheme.ApplyLabelTheme(lblSquadVal, UI_FONT_SM, CLR_TEXT_SECONDARY, False);
  TUITheme.ApplyLabelTheme(lblAvgOvrVal, UI_FONT_SM, CLR_TEXT_PRIMARY, True);

  TUITheme.ApplyLabelTheme(lblLoadHeader, UI_FONT_SM, CLR_ACCENT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblSaveDirInfo, UI_FONT_XS, CLR_TEXT_MUTED, False);
  TUITheme.ApplyLabelTheme(lblStatusHint, UI_FONT_SM, CLR_TEXT_SECONDARY, False);

  TUITheme.ApplyEditTheme(edtManagerName);
  TUITheme.ApplyEditTheme(edtSaveName);

  cbLeague.Color      := CLR_BG_DARKEST;
  cbLeague.Font.Name  := UI_FONT_NAME;
  cbLeague.Font.Size  := UI_FONT_SM;
  cbLeague.Font.Color := CLR_TEXT_PRIMARY;

  StyleList(lstClubs, 36);
  StyleList(lstSaves, 40);
  TCyberButtonStyler.ApplyTo(Self);
end;

procedure TFrmStartCareer.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Shift <> [] then
    Exit;

  if Key = VK_ESCAPE then
  begin
    Key := 0;
    ModalResult := mrCancel;
  end
  else if (Key = VK_RETURN) and btnPrimary.Enabled then
  begin
    Key := 0;
    btnPrimaryClick(Self);
  end;
end;

procedure TFrmStartCareer.SwitchMode(AMode: TStartCareerMode);
begin
  FActiveMode := AMode;

  if AMode = scmNewCareer then
  begin
    btnTabNew.Font.Style  := [fsBold];
    btnTabLoad.Font.Style := [];
    pnlNewCareer.Visible  := True;
    pnlLoadCareer.Visible := False;
    btnDataEditor.Visible := True;
    btnDeleteSave.Visible := False;
    btnPrimary.Caption    := 'Start Career';
    pbClubColHdr.Invalidate;
    pbClubLogo.Invalidate;
  end
  else
  begin
    btnTabNew.Font.Style  := [];
    btnTabLoad.Font.Style := [fsBold];
    pnlNewCareer.Visible  := False;
    pnlLoadCareer.Visible := True;
    btnDataEditor.Visible := False;
    btnDeleteSave.Visible := True;
    btnPrimary.Caption    := 'Load Career';
    ScanSaveFiles;
    pbSaveColHdr.Invalidate;
  end;

  UpdateActionState;
end;

function TFrmStartCareer.GetSelectedLeague: TLeague;
var
  Idx: Integer;
begin
  Result := nil;
  if FState = nil then
    Exit;

  Idx := cbLeague.ItemIndex;
  if (Idx >= 0) and (Idx < Length(FLeagueIds)) then
    Result := FState.FindLeagueById(FLeagueIds[Idx]);
end;

function TFrmStartCareer.GetSelectedClub: TClub;
var
  Idx: Integer;
begin
  Idx := lstClubs.ItemIndex;
  if (Idx >= 0) and (Idx < FClubCount) then
    Result := FVisibleClubs[Idx]
  else
    Result := nil;
end;

function TFrmStartCareer.SanitizeFileName(const ARaw: string): string;
var
  I, N: Integer;
  Ch: Char;
begin
  SetLength(Result, Length(ARaw));
  N := 0;
  for I := 1 to Length(ARaw) do
  begin
    Ch := ARaw[I];
    if ((Ch >= 'A') and (Ch <= 'Z')) or ((Ch >= 'a') and (Ch <= 'z')) or
       ((Ch >= '0') and (Ch <= '9')) or (Ch = '_') or (Ch = '-') then
    begin
      Inc(N);
      Result[N] := Ch;
    end
    else if Ch = ' ' then
    begin
      Inc(N);
      Result[N] := '_';
    end;
  end;
  SetLength(Result, N);
  if Result = '' then
    Result := 'career_save';
end;

procedure TFrmStartCareer.AutoSuggestSaveName;
var
  C: TClub;
  Base: string;
begin
  if FCustomSaveNameEdited then
    Exit;

  C := GetSelectedClub;
  if C <> nil then
    Base := Trim(edtManagerName.Text) + '_' + C.ShortName
  else
    Base := Trim(edtManagerName.Text) + '_career';

  FUpdatingUI := True;
  try
    edtSaveName.Text := LowerCase(SanitizeFileName(Base));
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFrmStartCareer.PopulateLeagues;
var
  I: Integer;
  L: TLeague;
begin
  FUpdatingUI := True;
  try
    cbLeague.Items.BeginUpdate;
    try
      cbLeague.Items.Clear;
      if FState <> nil then
      begin
        SetLength(FLeagueIds, FState.Leagues.Count);
        for I := 0 to FState.Leagues.Count - 1 do
        begin
          L := FState.Leagues[I];
          FLeagueIds[I] := L.Id;
          cbLeague.Items.Add(L.Name + ' (Tier ' + IntToStr(L.Tier) + ')');
        end;
      end
      else
        SetLength(FLeagueIds, 0);

      if cbLeague.Items.Count > 0 then
        cbLeague.ItemIndex := 0;
    finally
      cbLeague.Items.EndUpdate;
    end;
  finally
    FUpdatingUI := False;
  end;
end;

procedure TFrmStartCareer.QuickSortClubs(ALo, AHi: Integer);
var
  I, J: Integer;
  Pivot, Tmp: TClub;
  function Cmp(A, B: TClub): Integer; inline;
  begin
    Result := Integer(B.Reputation) - Integer(A.Reputation);
    if Result = 0 then
      Result := CompareText(A.Name, B.Name);
  end;
begin
  I := ALo;
  J := AHi;
  Pivot := FVisibleClubs[(ALo + AHi) shr 1];

  repeat
    while Cmp(FVisibleClubs[I], Pivot) < 0 do Inc(I);
    while Cmp(FVisibleClubs[J], Pivot) > 0 do Dec(J);
    if I <= J then
    begin
      if I <> J then
      begin
        Tmp := FVisibleClubs[I];
        FVisibleClubs[I] := FVisibleClubs[J];
        FVisibleClubs[J] := Tmp;
      end;
      Inc(I);
      Dec(J);
    end;
  until I > J;

  if ALo < J then QuickSortClubs(ALo, J);
  if I < AHi then QuickSortClubs(I, AHi);
end;

procedure TFrmStartCareer.RebuildClubsList;
var
  L: TLeague;
  I: Integer;
begin
  FClubCount := 0;
  L := GetSelectedLeague;

  if L <> nil then
  begin
    if Length(FVisibleClubs) < L.Clubs.Count then
      SetLength(FVisibleClubs, L.Clubs.Count);

    for I := 0 to L.Clubs.Count - 1 do
      if L.Clubs[I] <> nil then
      begin
        FVisibleClubs[FClubCount] := L.Clubs[I];
        Inc(FClubCount);
      end;

    if FClubCount > 1 then
      QuickSortClubs(0, FClubCount - 1);
  end;

  lstClubs.Items.BeginUpdate;
  try
    lstClubs.Items.Clear;
    for I := 0 to FClubCount - 1 do
      lstClubs.Items.Add('');
  finally
    lstClubs.Items.EndUpdate;
  end;

  if FClubCount > 0 then
    lstClubs.ItemIndex := 0
  else
    lstClubs.ItemIndex := -1;

  UpdateClubPreview;
  AutoSuggestSaveName;
  UpdateActionState;
end;

procedure TFrmStartCareer.UpdateClubPreview;
var
  C: TClub;
  L: TLeague;
  I, ValidCnt, SumOvr: Integer;
  P: TPlayer;
begin
  C := GetSelectedClub;
  L := GetSelectedLeague;

  if C = nil then
  begin
    lblClubName.Caption    := 'Select a Club';
    lblClubLeague.Caption  := '-';
    FBarClubRep.SetRangeValue(0, 0, 99);
    lblStadiumVal.Caption  := 'Stadium: -';
    lblTargetVal.Caption   := 'Board Target: -';
    lblCashVal.Caption     := 'Cash Balance: -';
    lblTransferVal.Caption := 'Transfer Budget: -';
    lblWageVal.Caption     := 'Weekly Wage Budget: -';
    lblSquadVal.Caption    := 'Squad Size: -';
    lblAvgOvrVal.Caption   := 'Squad Avg OVR: -';
    pbClubLogo.Invalidate;
    Exit;
  end;

  lblClubName.Caption := C.Name + ' (' + C.ShortName + ')';
  if L <> nil then
    lblClubLeague.Caption := L.Name + '  |  Tier ' + IntToStr(L.Tier)
  else
    lblClubLeague.Caption := '-';

  FBarClubRep.SetRangeValue(C.Reputation, 0, 99);

  lblStadiumVal.Caption :=
    'Stadium: ' + C.StadiumName + ' (' +
    TFormatHelpers.FormatIntGrouped(C.StadiumCapacity) + ')';

  lblTargetVal.Caption := 'Board Target: ' +
    TBoardEngine.GetTargetDescription(L, C.BoardTargetRank);

  lblCashVal.Caption     := 'Cash Balance: ' + TFormatHelpers.FormatMoneyCompact(C.CashBalance);
  lblTransferVal.Caption := 'Transfer Budget: ' + TFormatHelpers.FormatMoneyCompact(C.TransferBudget);
  lblWageVal.Caption     := 'Wage Budget: ' + TFormatHelpers.FormatWageWeekly(C.WageBudgetWeekly);

  ValidCnt := 0;
  SumOvr   := 0;
  for I := 0 to C.Squad.Count - 1 do
  begin
    P := C.Squad[I];
    if (P <> nil) and (not P.IsRetired) then
    begin
      Inc(ValidCnt);
      Inc(SumOvr, P.GetOverallRating);
    end;
  end;

  lblSquadVal.Caption := 'Squad Size: ' + IntToStr(ValidCnt) + ' players';
  if ValidCnt > 0 then
    lblAvgOvrVal.Caption := 'Squad Avg OVR: ' + IntToStr(Round(SumOvr / ValidCnt))
  else
    lblAvgOvrVal.Caption := 'Squad Avg OVR: -';

  pbClubLogo.Invalidate;
end;

procedure TFrmStartCareer.QuickSortSaves(ALo, AHi: Integer);
var
  I, J: Integer;
  Pivot, Tmp: TSaveSlotInfo;
begin
  I := ALo;
  J := AHi;
  Pivot := FSaveSlots[(ALo + AHi) shr 1];

  repeat
    while FSaveSlots[I].ModifiedTime > Pivot.ModifiedTime do Inc(I);
    while FSaveSlots[J].ModifiedTime < Pivot.ModifiedTime do Dec(J);
    if I <= J then
    begin
      if I <> J then
      begin
        Tmp := FSaveSlots[I];
        FSaveSlots[I] := FSaveSlots[J];
        FSaveSlots[J] := Tmp;
      end;
      Inc(I);
      Dec(J);
    end;
  until I > J;

  if ALo < J then QuickSortSaves(ALo, J);
  if I < AHi then QuickSortSaves(I, AHi);
end;

procedure TFrmStartCareer.ScanSaveFiles;
  procedure CollectPattern(const APattern: string);
  var
    SR: TSearchRec;
    Cap: Integer;
  begin
    if FindFirst(IncludeTrailingPathDelimiter(FSavesDir) + APattern, faAnyFile and not faDirectory, SR) = 0 then
    begin
      try
        repeat
          if FSaveCount >= Length(FSaveSlots) then
          begin
            Cap := Max(16, Length(FSaveSlots) * 2);
            SetLength(FSaveSlots, Cap);
          end;
          FSaveSlots[FSaveCount].FileName      := SR.Name;
          FSaveSlots[FSaveCount].FullPath      := IncludeTrailingPathDelimiter(FSavesDir) + SR.Name;
          FSaveSlots[FSaveCount].DisplayName   := ChangeFileExt(SR.Name, '');
          FSaveSlots[FSaveCount].FileSizeBytes := SR.Size;
          FSaveSlots[FSaveCount].ModifiedTime  := FileDateToDateTime(SR.Time);
          Inc(FSaveCount);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    end;
  end;
var
  I: Integer;
begin
  FSaveCount := 0;
  lblSaveDirInfo.Caption := 'Folder: ' + FSavesDir;

  if DirectoryExists(FSavesDir) then
  begin
    CollectPattern('*.db');
    CollectPattern('*.sqlite');
    if FSaveCount > 1 then
      QuickSortSaves(0, FSaveCount - 1);
  end;

  lstSaves.Items.BeginUpdate;
  try
    lstSaves.Items.Clear;
    for I := 0 to FSaveCount - 1 do
      lstSaves.Items.Add('');
  finally
    lstSaves.Items.EndUpdate;
  end;

  if FSaveCount > 0 then
    lstSaves.ItemIndex := 0
  else
    lstSaves.ItemIndex := -1;

  lblLoadHeader.Caption := 'SAVED CAREERS (' + IntToStr(FSaveCount) + ')';
  UpdateActionState;
end;

procedure TFrmStartCareer.UpdateActionState;
var
  MgrOk, ClubOk, SaveOk: Boolean;
  Idx: Integer;
begin
  if FActiveMode = scmNewCareer then
  begin
    MgrOk  := Length(Trim(edtManagerName.Text)) >= 2;
    ClubOk := GetSelectedClub <> nil;
    SaveOk := Length(Trim(edtSaveName.Text)) >= 1;

    btnDataEditor.Enabled := FState <> nil;
    btnPrimary.Enabled    := MgrOk and ClubOk and SaveOk;
    if not MgrOk then
      lblStatusHint.Caption := 'Enter a manager name (at least 2 characters).'
    else if not ClubOk then
      lblStatusHint.Caption := 'Select a club to manage.'
    else if not SaveOk then
      lblStatusHint.Caption := 'Enter a save slot filename.'
    else
      lblStatusHint.Caption := 'Ready to launch new career as ' + Trim(edtManagerName.Text) +
                               ' at ' + GetSelectedClub.Name + '.';
  end
  else
  begin
    Idx := lstSaves.ItemIndex;
    SaveOk := (Idx >= 0) and (Idx < FSaveCount);
    btnPrimary.Enabled    := SaveOk;
    btnDeleteSave.Enabled := SaveOk;

    if SaveOk then
      lblStatusHint.Caption := 'Selected save: ' + FSaveSlots[Idx].FileName
    else
      lblStatusHint.Caption := 'No saved career selected.';
  end;
end;

procedure TFrmStartCareer.InitializeDialog(AState: TGameState;
  const ASavesDir: string; AStartOnLoadTab: Boolean);
begin
  FResultData.Clear;
  if AState <> nil then
    FState := AState
  else
    FState := GameState;

  if Trim(ASavesDir) <> '' then
    FSavesDir := ExcludeTrailingPathDelimiter(Trim(ASavesDir))
  else
    FSavesDir := ExcludeTrailingPathDelimiter(
      IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + DIR_SAVES
    );

  FCustomSaveNameEdited := False;
  FUpdatingUI := True;
  try
    if Trim(edtManagerName.Text) = '' then
      edtManagerName.Text := 'Manager';
  finally
    FUpdatingUI := False;
  end;

  PopulateLeagues;
  RebuildClubsList;
  ScanSaveFiles;

  if AStartOnLoadTab and (FSaveCount > 0) then
    SwitchMode(scmLoadCareer)
  else
    SwitchMode(scmNewCareer);
end;

procedure TFrmStartCareer.btnTabNewClick(Sender: TObject);
begin
  SwitchMode(scmNewCareer);
end;

procedure TFrmStartCareer.btnTabLoadClick(Sender: TObject);
begin
  SwitchMode(scmLoadCareer);
end;

procedure TFrmStartCareer.edtManagerNameChange(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;
  AutoSuggestSaveName;
  UpdateActionState;
end;

procedure TFrmStartCareer.edtSaveNameChange(Sender: TObject);
begin
  if FUpdatingUI then
    Exit;
  FCustomSaveNameEdited := True;
  UpdateActionState;
end;

procedure TFrmStartCareer.cbLeagueChange(Sender: TObject);
begin
  if not FUpdatingUI then
    RebuildClubsList;
end;

procedure TFrmStartCareer.pbClubColHdrPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XTarget, XBudget, XRep: Integer;
  TS: TTextStyle;
begin
  W := pbClubColHdr.Width;
  H := pbClubColHdr.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbClubColHdr.Canvas;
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

  XTarget := W - 70;
  XBudget := XTarget - 86;
  XRep    := XBudget - 52;

  TS.Alignment := taLeftJustify;
  C.TextRect(Rect(40, 0, XRep - 4, H), 40, 0, 'CLUB', TS);
  TS.Alignment := taCenter;
  C.TextRect(Rect(XRep, 0, XBudget, H), XRep, 0, 'REP', TS);
  TS.Alignment := taRightJustify;
  C.TextRect(Rect(XBudget, 0, XTarget - 6, H), XBudget, 0, 'BUDGET', TS);
  TS.Alignment := taCenter;
  C.TextRect(Rect(XTarget, 0, W - 6, H), XTarget, 0, 'TARGET', TS);
end;

procedure TFrmStartCareer.pbClubLogoPaint(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
  Club: TClub;
begin
  C := pbClubLogo.Canvas;
  R := Rect(0, 0, pbClubLogo.Width, pbClubLogo.Height);
  C.Brush.Style := bsSolid;
  C.Brush.Color := CLR_BG_CARD;
  C.FillRect(R);

  Club := GetSelectedClub;
  if Club <> nil then
    AssetManager.DrawClubLogo(C, R, Club.Id, Club.ShortName, CLR_ACCENT_INFO);
end;

procedure TFrmStartCareer.lstClubsDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  Club: TClub;
  W, XTarget, XBudget, XRep: Integer;
  BgClr: TColor;
  LogoR: TRect;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FClubCount) then
    Exit;

  Club := FVisibleClubs[Index];
  if Club = nil then
    Exit;

  C := lstClubs.Canvas;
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

  XTarget := ARect.Left + W - 70;
  XBudget := XTarget - 86;
  XRep    := XBudget - 52;

  // Club Logo
  LogoR := Rect(ARect.Left + 8, ARect.Top + 6, ARect.Left + 32, ARect.Bottom - 6);
  AssetManager.DrawClubLogo(C, LogoR, Club.Id, Club.ShortName, CLR_ACCENT_INFO);

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_SM;

  // Club Name
  C.Font.Style := [fsBold];
  C.Font.Color := CLR_TEXT_PRIMARY;
  TS.Alignment := taLeftJustify;
  C.TextRect(Rect(ARect.Left + 40, ARect.Top, XRep - 4, ARect.Bottom),
    ARect.Left + 40, ARect.Top, Club.Name, TS);

  // Reputation
  C.Font.Color := TStatusColors.ForOverall(Club.Reputation);
  TS.Alignment := taCenter;
  C.TextRect(Rect(XRep, ARect.Top, XBudget, ARect.Bottom),
    XRep, ARect.Top, IntToStr(Club.Reputation), TS);

  // Transfer Budget
  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_SECONDARY;
  TS.Alignment := taRightJustify;
  C.TextRect(Rect(XBudget, ARect.Top, XTarget - 6, ARect.Bottom),
    XBudget, ARect.Top, TFormatHelpers.FormatMoneyCompact(Club.TransferBudget), TS);

  // Target Rank
  C.Font.Style := [fsBold];
  C.Font.Color := CLR_ACCENT_GOLD;
  TS.Alignment := taCenter;
  C.TextRect(Rect(XTarget, ARect.Top, ARect.Right - 6, ARect.Bottom),
    XTarget, ARect.Top, 'Top ' + IntToStr(Club.BoardTargetRank), TS);
end;

procedure TFrmStartCareer.lstClubsSelectionChange(Sender: TObject; User: Boolean);
begin
  UpdateClubPreview;
  AutoSuggestSaveName;
  UpdateActionState;
end;

procedure TFrmStartCareer.lstClubsDblClick(Sender: TObject);
begin
  if btnPrimary.Enabled then
    btnPrimaryClick(Sender);
end;

procedure TFrmStartCareer.btnRefreshSavesClick(Sender: TObject);
begin
  ScanSaveFiles;
end;

procedure TFrmStartCareer.pbSaveColHdrPaint(Sender: TObject);
var
  C: TCanvas;
  W, H, XDate, XSize: Integer;
  TS: TTextStyle;
begin
  W := pbSaveColHdr.Width;
  H := pbSaveColHdr.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  C := pbSaveColHdr.Canvas;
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

  XDate := W - 154;
  XSize := XDate - 92;

  TS.Alignment := taLeftJustify;
  C.TextRect(Rect(12, 0, XSize - 6, H), 12, 0, 'CAREER SAVE', TS);
  TS.Alignment := taRightJustify;
  C.TextRect(Rect(XSize, 0, XDate - 8, H), XSize, 0, 'SIZE', TS);
  TS.Alignment := taRightJustify;
  C.TextRect(Rect(XDate, 0, W - 12, H), XDate, 0, 'LAST MODIFIED', TS);
end;

procedure TFrmStartCareer.lstSavesDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  C: TCanvas;
  Slot: TSaveSlotInfo;
  W, XDate, XSize: Integer;
  BgClr: TColor;
  SizeStr, TimeStr: string;
  TS: TTextStyle;
begin
  if (Index < 0) or (Index >= FSaveCount) then
    Exit;

  Slot := FSaveSlots[Index];
  C := lstSaves.Canvas;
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

  XDate := ARect.Left + W - 154;
  XSize := XDate - 92;

  TS := C.TextStyle;
  TS.Layout      := tlCenter;
  TS.SingleLine  := True;
  TS.Opaque      := False;
  TS.EndEllipsis := True;

  C.Brush.Style := bsClear;
  C.Font.Name   := UI_FONT_NAME;
  C.Font.Size   := UI_FONT_SM;

  // Save Name
  C.Font.Style := [fsBold];
  C.Font.Color := CLR_TEXT_PRIMARY;
  TS.Alignment := taLeftJustify;
  C.TextRect(Rect(ARect.Left + 12, ARect.Top, XSize - 6, ARect.Bottom),
    ARect.Left + 12, ARect.Top, Slot.DisplayName, TS);

  // File Size
  if Slot.FileSizeBytes >= 1048576 then
    SizeStr := FloatToStrF(Slot.FileSizeBytes / 1048576.0, ffFixed, 6, 2) + ' MB'
  else
    SizeStr := IntToStr(Max(1, Round(Slot.FileSizeBytes / 1024.0))) + ' KB';

  C.Font.Style := [];
  C.Font.Color := CLR_TEXT_SECONDARY;
  TS.Alignment := taRightJustify;
  C.TextRect(Rect(XSize, ARect.Top, XDate - 8, ARect.Bottom),
    XSize, ARect.Top, SizeStr, TS);

  // Modified Timestamp
  TimeStr := FormatDateTime('dd mmm yyyy hh:nn', Slot.ModifiedTime);
  C.TextRect(Rect(XDate, ARect.Top, ARect.Right - 12, ARect.Bottom),
    XDate, ARect.Top, TimeStr, TS);
end;

procedure TFrmStartCareer.lstSavesSelectionChange(Sender: TObject; User: Boolean);
begin
  UpdateActionState;
end;

procedure TFrmStartCareer.lstSavesDblClick(Sender: TObject);
begin
  if btnPrimary.Enabled then
    btnPrimaryClick(Sender);
end;

procedure TFrmStartCareer.btnDataEditorClick(Sender: TObject);
var
  PrevLeagueIdx: Integer;
begin
  if FState = nil then
    Exit;

  PrevLeagueIdx := cbLeague.ItemIndex;
  if TFrmDataEditor.Execute(FState, False, Self) then
  begin
    PopulateLeagues;
    if (PrevLeagueIdx >= 0) and (PrevLeagueIdx < cbLeague.Items.Count) then
      cbLeague.ItemIndex := PrevLeagueIdx;
    RebuildClubsList;
    lstClubs.Invalidate;
    pbClubLogo.Invalidate;
  end;
end;

procedure TFrmStartCareer.btnDeleteSaveClick(Sender: TObject);
var
  Idx: Integer;
  PathToDel, NameToDel: string;
begin
  Idx := lstSaves.ItemIndex;
  if (Idx < 0) or (Idx >= FSaveCount) then
    Exit;

  PathToDel := FSaveSlots[Idx].FullPath;
  NameToDel := FSaveSlots[Idx].DisplayName;

  if TFrmConfirmDialog.ConfirmDanger(
    'Delete Saved Career',
    'Permanently delete "' + NameToDel + '"? This action cannot be undone.',
    'Delete', Self
  ) then
  begin
    if DeleteFile(PathToDel) then
      ScanSaveFiles
    else
      TFrmConfirmDialog.ShowInfo(
        'Delete Failed',
        'Could not delete file: ' + PathToDel,
        'OK', Self
      );
  end;
end;

procedure TFrmStartCareer.btnPrimaryClick(Sender: TObject);
var
  C: TClub;
  L: TLeague;
  SavePath, BaseName: string;
  Idx: Integer;
begin
  if FActiveMode = scmNewCareer then
  begin
    C := GetSelectedClub;
    L := GetSelectedLeague;
    if (C = nil) or (L = nil) then
      Exit;

    BaseName := SanitizeFileName(Trim(edtSaveName.Text));
    SavePath := IncludeTrailingPathDelimiter(FSavesDir) + BaseName + '.db';

    if FileExists(SavePath) then
      if not TFrmConfirmDialog.ConfirmDanger(
        'Overwrite Existing Save',
        'A save file named "' + BaseName + '.db" already exists. Overwrite it?',
        'Overwrite', Self
      ) then
        Exit;

    FResultData.Mode             := scmNewCareer;
    FResultData.ManagerName      := Trim(edtManagerName.Text);
    FResultData.SaveFilePath     := SavePath;
    FResultData.SelectedLeagueId := L.Id;
    FResultData.SelectedClubId   := C.Id;
    ModalResult := mrOk;
  end
  else
  begin
    Idx := lstSaves.ItemIndex;
    if (Idx < 0) or (Idx >= FSaveCount) then
      Exit;

    FResultData.Clear;
    FResultData.Mode         := scmLoadCareer;
    FResultData.SaveFilePath := FSaveSlots[Idx].FullPath;
    ModalResult := mrOk;
  end;
end;

procedure TFrmStartCareer.btnCancelClick(Sender: TObject);
begin
  FResultData.Clear;
  ModalResult := mrCancel;
end;

class function TFrmStartCareer.Execute(out AResult: TStartCareerResult;
  AState: TGameState; const ASavesDir: string; AStartOnLoadTab: Boolean;
  AOwner: TComponent): Boolean;
var
  Frm: TFrmStartCareer;
begin
  AResult.Clear;
  Frm := TFrmStartCareer.Create(AOwner);
  try
    Frm.InitializeDialog(AState, ASavesDir, AStartOnLoadTab);
    Result := Frm.ShowModal = mrOk;
    if Result then
      AResult := Frm.ResultData;
  finally
    Frm.Free;
  end;
end;

end.
