unit uEventBus;

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

type
  { Core application & simulation event types for decoupled UI/Engine communication }
  TGameEventType = (
    geCareerLoaded,
    geDateChanged,
    geNavigationRequested,
    geSquadUpdated,
    geTacticsUpdated,
    geTrainingUpdated,
    geMatchStarting,
    geMatchFinished,
    geFinanceUpdated,
    geTransferCompleted,
    geInboxUpdated,
    geBoardUpdated,
    gePlayerProfileRequested,
    geSeasonEnded
  );

  { Lightweight event payload allocated on the stack (zero heap overhead) }
  TGameEventData = record
    EventType: TGameEventType;
    IntParam: Integer;
    IntParam2: Integer;
    StrParam: string;
    DataPtr: Pointer;
  end;

  TGameEventHandler = procedure(const AEvent: TGameEventData) of object;

  { High-speed, O(1)-lookup Publish/Subscribe Event Bus optimized for Win32.
    Safe against re-entrant Subscribe/Unsubscribe calls during Publish. }
  TEventBus = class
  private
    type
      THandlerArray = array of TGameEventHandler;
  private
    FSubscribers: array[TGameEventType] of THandlerArray;
    FDispatchDepth: Integer;
    FNeedsCompact: Boolean;
    function SameHandler(const A, B: TGameEventHandler): Boolean; inline;
    procedure CompactAll;
  public
    constructor Create;
    destructor Destroy; override;

    procedure Subscribe(AEventType: TGameEventType; AHandler: TGameEventHandler);
    procedure Unsubscribe(AEventType: TGameEventType; AHandler: TGameEventHandler);
    { Removes all event handlers bound to a specific object (call in Form/Frame Destroy) }
    procedure UnsubscribeObject(AInstance: TObject);
    procedure ClearAll;

    procedure Publish(const AEvent: TGameEventData); overload;
    procedure Publish(AEventType: TGameEventType; AIntParam: Integer = 0;
      const AStrParam: string = ''; ADataPtr: Pointer = nil; AIntParam2: Integer = 0); overload;
  end;

var
  // Global singleton EventBus instance
  EventBus: TEventBus;

implementation

{ TEventBus }

constructor TEventBus.Create;
begin
  inherited Create;
  FDispatchDepth := 0;
  FNeedsCompact := False;
end;

destructor TEventBus.Destroy;
begin
  ClearAll;
  inherited Destroy;
end;

function TEventBus.SameHandler(const A, B: TGameEventHandler): Boolean;
begin
  Result := (TMethod(A).Code = TMethod(B).Code) and
            (TMethod(A).Data = TMethod(B).Data);
end;

procedure TEventBus.CompactAll;
var
  ET: TGameEventType;
  I, WriteIdx, Len: Integer;
begin
  for ET := Low(TGameEventType) to High(TGameEventType) do
  begin
    Len := Length(FSubscribers[ET]);
    if Len = 0 then
      Continue;

    WriteIdx := 0;
    for I := 0 to Len - 1 do
    begin
      if Assigned(FSubscribers[ET][I]) then
      begin
        if WriteIdx <> I then
          FSubscribers[ET][WriteIdx] := FSubscribers[ET][I];
        Inc(WriteIdx);
      end;
    end;

    if WriteIdx <> Len then
      SetLength(FSubscribers[ET], WriteIdx);
  end;
  FNeedsCompact := False;
end;

procedure TEventBus.Subscribe(AEventType: TGameEventType; AHandler: TGameEventHandler);
var
  I, Len: Integer;
begin
  if not Assigned(AHandler) then
    Exit;

  Len := Length(FSubscribers[AEventType]);
  // Prevent duplicate registration of the exact same handler
  for I := 0 to Len - 1 do
    if SameHandler(FSubscribers[AEventType][I], AHandler) then
      Exit;

  SetLength(FSubscribers[AEventType], Len + 1);
  FSubscribers[AEventType][Len] := AHandler;
end;

procedure TEventBus.Unsubscribe(AEventType: TGameEventType; AHandler: TGameEventHandler);
var
  I, Len: Integer;
begin
  if not Assigned(AHandler) then
    Exit;

  Len := Length(FSubscribers[AEventType]);
  for I := 0 to Len - 1 do
  begin
    if SameHandler(FSubscribers[AEventType][I], AHandler) then
    begin
      FSubscribers[AEventType][I] := nil;
      FNeedsCompact := True;
      Break;
    end;
  end;

  if (FDispatchDepth = 0) and FNeedsCompact then
    CompactAll;
end;

procedure TEventBus.UnsubscribeObject(AInstance: TObject);
var
  ET: TGameEventType;
  I: Integer;
begin
  if AInstance = nil then
    Exit;

  for ET := Low(TGameEventType) to High(TGameEventType) do
  begin
    for I := 0 to High(FSubscribers[ET]) do
    begin
      if TMethod(FSubscribers[ET][I]).Data = Pointer(AInstance) then
      begin
        FSubscribers[ET][I] := nil;
        FNeedsCompact := True;
      end;
    end;
  end;

  if (FDispatchDepth = 0) and FNeedsCompact then
    CompactAll;
end;

procedure TEventBus.ClearAll;
var
  ET: TGameEventType;
begin
  for ET := Low(TGameEventType) to High(TGameEventType) do
    SetLength(FSubscribers[ET], 0);
  FNeedsCompact := False;
end;

procedure TEventBus.Publish(const AEvent: TGameEventData);
var
  I, Count: Integer;
  Handler: TGameEventHandler;
begin
  // Snapshot initial count so handlers added during Publish are not invoked mid-cycle
  Count := Length(FSubscribers[AEvent.EventType]);
  if Count = 0 then
    Exit;

  Inc(FDispatchDepth);
  try
    for I := 0 to Count - 1 do
    begin
      Handler := FSubscribers[AEvent.EventType][I];
      if Assigned(Handler) then
        Handler(AEvent);
    end;
  finally
    Dec(FDispatchDepth);
    if (FDispatchDepth = 0) and FNeedsCompact then
      CompactAll;
  end;
end;

procedure TEventBus.Publish(AEventType: TGameEventType; AIntParam: Integer;
  const AStrParam: string; ADataPtr: Pointer; AIntParam2: Integer);
var
  Evt: TGameEventData;
begin
  Evt.EventType := AEventType;
  Evt.IntParam := AIntParam;
  Evt.IntParam2 := AIntParam2;
  Evt.StrParam := AStrParam;
  Evt.DataPtr := ADataPtr;
  Publish(Evt);
end;

initialization
  EventBus := TEventBus.Create;

finalization
  FreeAndNil(EventBus);

end.

