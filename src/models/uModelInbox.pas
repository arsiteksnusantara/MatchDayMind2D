unit uModelInbox;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  Classes, SysUtils, fgl,
  uGameTypes;

type
  { Core Inbox Message Entity aligned with SQLite `inbox_messages` table }
  TInboxMessage = class
  public
    Id: Integer;
    ClubId: Integer;
    MsgDate: string;                  // ISO-8601: YYYY-MM-DD
    Category: TInboxCategory;
    Sender: string;
    Subject: string;
    Body: string;
    IsRead: Boolean;
    RequiresAction: Boolean;
    ActionType: TInboxActionType;
    ActionRefId: Integer;

    constructor Create;
    constructor CreateMessage(AClubId: Integer; const ADate: string;
      ACategory: TInboxCategory; const ASender, ASubject, ABody: string;
      ARequiresAction: Boolean = False; AActionType: TInboxActionType = iaNone;
      AActionRefId: Integer = 0);

    // State Mutators
    procedure MarkAsRead; inline;
    procedure MarkActionResolved; inline;

    // Query & UI Display Helpers
    function HasPendingAction: Boolean; inline;
    function GetCategoryDisplayName: string;
    function GetActionButtonCaption: string;
    function GetPreviewText(AMaxLen: Integer = 90): string;
  end;

  { Owning container for inbox message instances }
  TInboxMessageList = specialize TFPGObjectList<TInboxMessage>;

  { Lightweight non-owning slice for filtered UI lists }
  TInboxMessageArray = array of TInboxMessage;

  { Filter criteria for the Inbox Master-Detail view }
  TInboxFilter = record
    UseCategoryFilter: Boolean;
    Category: TInboxCategory;
    OnlyUnread: Boolean;
    OnlyActionRequired: Boolean;
    SearchText: string;

    procedure Reset;
    function Matches(AMsg: TInboxMessage): Boolean;
  end;

  { Stack-allocated badge & counter snapshot for Sidebar and Inbox Header }
  TInboxStats = record
    TotalCount: Integer;
    UnreadCount: Integer;
    PendingActionCount: Integer;
    CountByCategory: array[TInboxCategory] of Integer;

    procedure Clear;
    procedure ComputeFromList(AList: TInboxMessageList; AClubId: Integer = 0);
  end;

implementation

{ TInboxMessage }

constructor TInboxMessage.Create;
begin
  inherited Create;
  Id := 0;
  ClubId := 0;
  MsgDate := '';
  Category := icGeneral;
  Sender := '';
  Subject := '';
  Body := '';
  IsRead := False;
  RequiresAction := False;
  ActionType := iaNone;
  ActionRefId := 0;
end;

constructor TInboxMessage.CreateMessage(AClubId: Integer; const ADate: string;
  ACategory: TInboxCategory; const ASender, ASubject, ABody: string;
  ARequiresAction: Boolean; AActionType: TInboxActionType; AActionRefId: Integer);
begin
  inherited Create;
  Id := 0;
  ClubId := AClubId;
  MsgDate := ADate;
  Category := ACategory;
  Sender := ASender;
  Subject := ASubject;
  Body := ABody;
  IsRead := False;
  RequiresAction := ARequiresAction;
  ActionType := AActionType;
  ActionRefId := AActionRefId;
end;

procedure TInboxMessage.MarkAsRead;
begin
  IsRead := True;
end;

procedure TInboxMessage.MarkActionResolved;
begin
  RequiresAction := False;
  IsRead := True;
end;

function TInboxMessage.HasPendingAction: Boolean;
begin
  Result := RequiresAction and (ActionType <> iaNone);
end;

function TInboxMessage.GetCategoryDisplayName: string;
begin
  case Category of
    icGeneral:  Result := 'General';
    icMatch:    Result := 'Matchday';
    icTransfer: Result := 'Transfer';
    icMedical:  Result := 'Medical';
    icBoard:    Result := 'Board';
    icAcademy:  Result := 'Academy';
  else
    Result := 'General';
  end;
end;

function TInboxMessage.GetActionButtonCaption: string;
begin
  case ActionType of
    iaTransferOffer: Result := 'Review Offer';
    iaContract:      Result := 'Negotiate Contract';
    iaBoardMeeting:  Result := 'Respond to Board';
  else
    Result := '';
  end;
end;

function TInboxMessage.GetPreviewText(AMaxLen: Integer): string;
var
  Clean: string;
  I: Integer;
begin
  Clean := Trim(Body);
  if Clean = '' then
    Exit('');

  // Collapse line breaks into single spaces for one-line inbox list preview
  for I := 1 to Length(Clean) do
    if (Clean[I] = #13) or (Clean[I] = #10) or (Clean[I] = #9) then
      Clean[I] := ' ';

  if (AMaxLen > 3) and (Length(Clean) > AMaxLen) then
    Result := Copy(Clean, 1, AMaxLen - 3) + '...'
  else
    Result := Clean;
end;

{ TInboxFilter }

procedure TInboxFilter.Reset;
begin
  UseCategoryFilter := False;
  Category := icGeneral;
  OnlyUnread := False;
  OnlyActionRequired := False;
  SearchText := '';
end;

function TInboxFilter.Matches(AMsg: TInboxMessage): Boolean;
var
  Q: string;
begin
  if AMsg = nil then
    Exit(False);

  if UseCategoryFilter and (AMsg.Category <> Category) then
    Exit(False);

  if OnlyUnread and AMsg.IsRead then
    Exit(False);

  if OnlyActionRequired and (not AMsg.HasPendingAction) then
    Exit(False);

  if SearchText <> '' then
  begin
    Q := UpperCase(Trim(SearchText));
    if (Q <> '') and
       (Pos(Q, UpperCase(AMsg.Subject)) = 0) and
       (Pos(Q, UpperCase(AMsg.Sender)) = 0) and
       (Pos(Q, UpperCase(AMsg.Body)) = 0) then
      Exit(False);
  end;

  Result := True;
end;

{ TInboxStats }

procedure TInboxStats.Clear;
begin
  FillChar(Self, SizeOf(Self), 0);
end;

procedure TInboxStats.ComputeFromList(AList: TInboxMessageList; AClubId: Integer);
var
  I: Integer;
  Msg: TInboxMessage;
begin
  Clear;
  if AList = nil then
    Exit;

  for I := 0 to AList.Count - 1 do
  begin
    Msg := AList[I];
    if (AClubId > 0) and (Msg.ClubId <> AClubId) then
      Continue;

    Inc(TotalCount);
    Inc(CountByCategory[Msg.Category]);

    if not Msg.IsRead then
      Inc(UnreadCount);

    if Msg.HasPendingAction then
      Inc(PendingActionCount);
  end;
end;

end.

