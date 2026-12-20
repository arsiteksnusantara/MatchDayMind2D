unit uFrmConfirmDialog;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, ExtCtrls, StdCtrls,
  LCLType, uCtrlCyberButton,
  uUITheme;

type
  { Semantic visual mode for the confirmation dialog }
  TConfirmDialogMode = (
    cdmConfirm,
    cdmWarning,
    cdmDanger,
    cdmInfo
  );

  { Lightweight, themed modal confirmation & alert dialog for LCL/Win32 }
  TFrmConfirmDialog = class(TForm)
    pnlFrame: TPanel;
    pnlAccent: TPanel;
    pnlHeader: TPanel;
    lblTitle: TLabel;
    pnlBody: TPanel;
    lblMessage: TLabel;
    pnlFooter: TPanel;
    btnConfirm: TButton;
    btnCancel: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure btnConfirmClick(Sender: TObject);
    procedure btnCancelClick(Sender: TObject);
  private
    procedure ApplyThemeLayout;
    function GetAccentColorForMode(AMode: TConfirmDialogMode): TColor; inline;
  public
    procedure Configure(const ATitle, AMessage: string;
      AMode: TConfirmDialogMode = cdmConfirm;
      const AConfirmText: string = 'Confirm';
      const ACancelText: string = 'Cancel');

    class function Execute(const ATitle, AMessage: string;
      AMode: TConfirmDialogMode = cdmConfirm;
      const AConfirmText: string = 'Confirm';
      const ACancelText: string = 'Cancel';
      AOwner: TComponent = nil): Boolean;

    class function Confirm(const ATitle, AMessage: string;
      const AConfirmText: string = 'Confirm';
      AOwner: TComponent = nil): Boolean; inline;

    class function ConfirmDanger(const ATitle, AMessage: string;
      const AConfirmText: string = 'Confirm';
      AOwner: TComponent = nil): Boolean; inline;

    class procedure ShowInfo(const ATitle, AMessage: string;
      const AOkText: string = 'OK';
      AOwner: TComponent = nil); inline;
  end;

implementation

{$R *.lfm}

{ TFrmConfirmDialog }

procedure TFrmConfirmDialog.FormCreate(Sender: TObject);
begin
  ApplyThemeLayout;
end;

procedure TFrmConfirmDialog.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Shift <> [] then
    Exit;

  if Key = VK_ESCAPE then
  begin
    Key := 0;
    ModalResult := mrCancel;
  end
  else if Key = VK_RETURN then
  begin
    Key := 0;
    ModalResult := mrYes;
  end;
end;

procedure TFrmConfirmDialog.btnConfirmClick(Sender: TObject);
begin
  ModalResult := mrYes;
end;

procedure TFrmConfirmDialog.btnCancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

procedure TFrmConfirmDialog.ApplyThemeLayout;
begin
  TUITheme.ApplyFormTheme(Self);
  Color := CLR_BORDER_DEFAULT;

  TUITheme.ApplyPanelTheme(pnlFrame, False);
  pnlFrame.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlAccent, False);
  pnlAccent.Color := CLR_ACCENT_PRIMARY;

  TUITheme.ApplyPanelTheme(pnlHeader, False);
  pnlHeader.Color := CLR_BG_HEADER;

  TUITheme.ApplyPanelTheme(pnlBody, False);
  pnlBody.Color := CLR_BG_PANEL;

  TUITheme.ApplyPanelTheme(pnlFooter, False);
  pnlFooter.Color := CLR_BG_DARKEST;

  TUITheme.ApplyLabelTheme(lblTitle, UI_FONT_LG, CLR_TEXT_PRIMARY, True);
  TUITheme.ApplyLabelTheme(lblMessage, UI_FONT_MD, CLR_TEXT_SECONDARY, False);

  btnConfirm.Font.Name  := UI_FONT_NAME;
  btnConfirm.Font.Size  := UI_FONT_SM;
  btnConfirm.Font.Style := [fsBold];

  btnCancel.Font.Name   := UI_FONT_NAME;
  btnCancel.Font.Size   := UI_FONT_SM;
  btnCancel.Font.Style  := [];
  TCyberButtonStyler.ApplyTo(Self);
end;

function TFrmConfirmDialog.GetAccentColorForMode(
  AMode: TConfirmDialogMode): TColor;
begin
  case AMode of
    cdmWarning: Result := CLR_STATUS_WARNING;
    cdmDanger:  Result := CLR_STATUS_DANGER;
    cdmInfo:    Result := CLR_ACCENT_INFO;
  else
    Result := CLR_ACCENT_PRIMARY;
  end;
end;

procedure TFrmConfirmDialog.Configure(const ATitle, AMessage: string;
  AMode: TConfirmDialogMode; const AConfirmText, ACancelText: string);
begin
  Caption            := ATitle;
  lblTitle.Caption   := ATitle;
  lblMessage.Caption := AMessage;
  pnlAccent.Color    := GetAccentColorForMode(AMode);

  btnConfirm.Caption := AConfirmText;
  btnCancel.Caption  := ACancelText;

  if AMode = cdmInfo then
  begin
    btnCancel.Visible := False;
    btnConfirm.Left   := pnlFooter.ClientWidth - btnConfirm.Width - UI_PAD_LG;
  end
  else
  begin
    btnCancel.Visible := True;
    btnConfirm.Left   := pnlFooter.ClientWidth - btnConfirm.Width - UI_PAD_LG;
    btnCancel.Left    := btnConfirm.Left - btnCancel.Width - UI_PAD_SM;
  end;

  if AMode = cdmDanger then
    ActiveControl := btnCancel
  else
    ActiveControl := btnConfirm;
end;

class function TFrmConfirmDialog.Execute(const ATitle, AMessage: string;
  AMode: TConfirmDialogMode; const AConfirmText, ACancelText: string;
  AOwner: TComponent): Boolean;
var
  Dlg: TFrmConfirmDialog;
begin
  Dlg := TFrmConfirmDialog.Create(AOwner);
  try
    Dlg.Configure(ATitle, AMessage, AMode, AConfirmText, ACancelText);
    Result := Dlg.ShowModal = mrYes;
  finally
    Dlg.Free;
  end;
end;

class function TFrmConfirmDialog.Confirm(const ATitle, AMessage: string;
  const AConfirmText: string; AOwner: TComponent): Boolean;
begin
  Result := Execute(ATitle, AMessage, cdmConfirm, AConfirmText, 'Cancel', AOwner);
end;

class function TFrmConfirmDialog.ConfirmDanger(const ATitle, AMessage: string;
  const AConfirmText: string; AOwner: TComponent): Boolean;
begin
  Result := Execute(ATitle, AMessage, cdmDanger, AConfirmText, 'Cancel', AOwner);
end;

class procedure TFrmConfirmDialog.ShowInfo(const ATitle, AMessage: string;
  const AOkText: string; AOwner: TComponent);
begin
  Execute(ATitle, AMessage, cdmInfo, AOkText, '', AOwner);
end;

end.

