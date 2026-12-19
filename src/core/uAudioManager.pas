unit uAudioManager;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF MSWINDOWS}
  Windows,
  {$ENDIF}
  SysUtils, bass,
  uAppConstants, uConfigManager, uMathRNG;

type
  { Preloaded short sound-effect identifiers for O(1) playback lookup }
  TSFXId = (
    sfxUIClick,
    sfxUIConfirm,
    sfxWhistleKickoff,
    sfxWhistleFoul,
    sfxWhistleFulltime,
    sfxBallKick,
    sfxCrowdGoal
  );

  { Lightweight BASS 2.4 audio manager optimized for Windows 32-bit.
    Preloads short WAV/MP3 effects into memory and streams looping crowd ambience. }
  TAudioManager = class
  private
    FInitialized: Boolean;
    FInitAttempted: Boolean;
    FEnabled: Boolean;
    FMasterVolume: Single;  // 0.0 .. 1.0
    FSFXVolume: Single;     // 0.0 .. 1.0
    FAmbientVolume: Single; // 0.0 .. 1.0

    FSamples: array[TSFXId] of HSAMPLE;
    FAmbientStream: HSTREAM;

    function EnsureInitialized: Boolean; inline;
    function BuildAudioPath(const AFileName: string): UnicodeString; inline;
    procedure PreloadSamples;
    procedure UnloadAll;
    function GetEffectiveSFXVolume: Single; inline;
    function GetEffectiveAmbientVolume: Single; inline;
    procedure UpdateAmbientVolume;
  public
    constructor Create;
    destructor Destroy; override;

    { Initializes BASS audio device; gracefully degrades if no audio device is present }
    function Initialize(AWindowHandle: {$IFDEF MSWINDOWS}HWND{$ELSE}Pointer{$ENDIF} = 0): Boolean;
    procedure Shutdown;

    { Syncs enabled flag and volume levels from ConfigManager.Settings }
    procedure ApplySettings;

    { Plays a preloaded one-shot sound effect }
    procedure PlaySFX(AId: TSFXId; AVolumeScale: Single = 1.0);
    procedure PlayUIClick; inline;
    procedure PlayUIConfirm; inline;

    { Matchday crowd ambience stream controls }
    procedure StartCrowdAmbient;
    procedure StopCrowdAmbient;
    procedure PauseCrowdAmbient(APaused: Boolean);

    procedure SetEnabled(AValue: Boolean);
    procedure SetMasterVolume(APercent: Integer);
    procedure SetSFXVolume(APercent: Integer);
    procedure SetAmbientVolume(APercent: Integer);

    property IsInitialized: Boolean read FInitialized;
    property Enabled: Boolean read FEnabled write SetEnabled;
  end;

var
  // Global singleton AudioManager instance
  AudioManager: TAudioManager;

implementation

const
  SFX_FILENAMES: array[TSFXId] of string = (
    SFX_UI_CLICK,
    SFX_UI_CONFIRM,
    SFX_WHISTLE_KICKOFF,
    SFX_WHISTLE_FOUL,
    SFX_WHISTLE_FULLTIME,
    SFX_BALL_KICK,
    SFX_CROWD_GOAL
  );

{ TAudioManager }

constructor TAudioManager.Create;
var
  Id: TSFXId;
begin
  inherited Create;
  FInitialized   := False;
  FInitAttempted := False;
  FEnabled       := True;
  FMasterVolume  := 0.80;
  FSFXVolume     := 0.85;
  FAmbientVolume := 0.60;
  FAmbientStream := 0;

  for Id := Low(TSFXId) to High(TSFXId) do
    FSamples[Id] := 0;
end;

destructor TAudioManager.Destroy;
begin
  Shutdown;
  inherited Destroy;
end;

function TAudioManager.EnsureInitialized: Boolean;
begin
  if FInitialized then
    Exit(True);
  if FInitAttempted then
    Exit(False);
  Result := Initialize(0);
end;

function TAudioManager.BuildAudioPath(const AFileName: string): UnicodeString;
begin
  Result := UnicodeString(
    ConfigManager.ResolvePath(IncludeTrailingPathDelimiter(DIR_AUDIO) + AFileName)
  );
end;

function TAudioManager.GetEffectiveSFXVolume: Single;
begin
  Result := ClampSingle(FMasterVolume * FSFXVolume, 0.0, 1.0);
end;

function TAudioManager.GetEffectiveAmbientVolume: Single;
begin
  Result := ClampSingle(FMasterVolume * FAmbientVolume, 0.0, 1.0);
end;

procedure TAudioManager.UpdateAmbientVolume;
begin
  if FInitialized and (FAmbientStream <> 0) then
    BASS_ChannelSetAttribute(FAmbientStream, BASS_ATTRIB_VOL, GetEffectiveAmbientVolume);
end;

function TAudioManager.Initialize(AWindowHandle: {$IFDEF MSWINDOWS}HWND{$ELSE}Pointer{$ENDIF}): Boolean;
var
  SampleRate: DWORD;
begin
  if FInitialized then
    Exit(True);

  FInitAttempted := True;
  ApplySettings;

  if ConfigManager.Settings.SampleRate > 0 then
    SampleRate := DWORD(ConfigManager.Settings.SampleRate)
  else
    SampleRate := 44100;

  // Device -1 selects the default Windows audio output device
  if not BASS_Init(-1, SampleRate, 0, AWindowHandle, nil) then
  begin
    FInitialized := False;
    Exit(False);
  end;

  FInitialized := True;
  PreloadSamples;
  Result := True;
end;

procedure TAudioManager.Shutdown;
begin
  if not FInitialized then
    Exit;

  UnloadAll;
  BASS_Free;
  FInitialized   := False;
  FInitAttempted := False;
end;

procedure TAudioManager.PreloadSamples;
var
  Id: TSFXId;
  FullPath: UnicodeString;
begin
  if not FInitialized then
    Exit;

  for Id := Low(TSFXId) to High(TSFXId) do
  begin
    if FSamples[Id] <> 0 then
    begin
      BASS_SampleFree(FSamples[Id]);
      FSamples[Id] := 0;
    end;

    FullPath := BuildAudioPath(SFX_FILENAMES[Id]);
    if FileExists(string(FullPath)) then
    begin
      // Allow up to 6 concurrent playbacks per sample; recycle oldest if exceeded
      FSamples[Id] := BASS_SampleLoad(
        False,
        PWideChar(FullPath),
        0,
        0,
        6,
        BASS_UNICODE or BASS_SAMPLE_OVER_POS
      );
    end;
  end;
end;

procedure TAudioManager.UnloadAll;
var
  Id: TSFXId;
begin
  StopCrowdAmbient;

  for Id := Low(TSFXId) to High(TSFXId) do
  begin
    if FSamples[Id] <> 0 then
    begin
      BASS_SampleFree(FSamples[Id]);
      FSamples[Id] := 0;
    end;
  end;
end;

procedure TAudioManager.ApplySettings;
begin
  FEnabled       := ConfigManager.Settings.AudioEnabled;
  FMasterVolume  := ClampInt(ConfigManager.Settings.MasterVolume, 0, 100) / 100.0;
  FSFXVolume     := ClampInt(ConfigManager.Settings.SFXVolume, 0, 100) / 100.0;
  FAmbientVolume := ClampInt(ConfigManager.Settings.AmbientVolume, 0, 100) / 100.0;

  if not FEnabled then
    StopCrowdAmbient
  else
    UpdateAmbientVolume;
end;

procedure TAudioManager.PlaySFX(AId: TSFXId; AVolumeScale: Single);
var
  Ch: HCHANNEL;
  Vol: Single;
begin
  if (not FEnabled) or (not EnsureInitialized) then
    Exit;

  if FSamples[AId] = 0 then
    Exit;

  Ch := BASS_SampleGetChannel(FSamples[AId], False);
  if Ch <> 0 then
  begin
    Vol := ClampSingle(GetEffectiveSFXVolume * AVolumeScale, 0.0, 1.0);
    BASS_ChannelSetAttribute(Ch, BASS_ATTRIB_VOL, Vol);
    BASS_ChannelPlay(Ch, False);
  end;
end;

procedure TAudioManager.PlayUIClick;
begin
  PlaySFX(sfxUIClick, 0.85);
end;

procedure TAudioManager.PlayUIConfirm;
begin
  PlaySFX(sfxUIConfirm, 0.95);
end;

procedure TAudioManager.StartCrowdAmbient;
var
  FullPath: UnicodeString;
begin
  if (not FEnabled) or (not EnsureInitialized) then
    Exit;

  // Resume if stream is already created
  if FAmbientStream <> 0 then
  begin
    UpdateAmbientVolume;
    if BASS_ChannelIsActive(FAmbientStream) <> BASS_ACTIVE_PLAYING then
      BASS_ChannelPlay(FAmbientStream, False);
    Exit;
  end;

  FullPath := BuildAudioPath(SFX_CROWD_AMBIENT);
  if not FileExists(string(FullPath)) then
    Exit;

  FAmbientStream := BASS_StreamCreateFile(
    False,
    PWideChar(FullPath),
    0,
    0,
    BASS_UNICODE or BASS_SAMPLE_LOOP
  );

  if FAmbientStream <> 0 then
  begin
    UpdateAmbientVolume;
    BASS_ChannelPlay(FAmbientStream, True);
  end;
end;

procedure TAudioManager.StopCrowdAmbient;
begin
  if FAmbientStream <> 0 then
  begin
    BASS_ChannelStop(FAmbientStream);
    BASS_StreamFree(FAmbientStream);
    FAmbientStream := 0;
  end;
end;

procedure TAudioManager.PauseCrowdAmbient(APaused: Boolean);
begin
  if (not FInitialized) or (FAmbientStream = 0) then
    Exit;

  if APaused then
  begin
    if BASS_ChannelIsActive(FAmbientStream) = BASS_ACTIVE_PLAYING then
      BASS_ChannelPause(FAmbientStream);
  end
  else if FEnabled then
  begin
    if BASS_ChannelIsActive(FAmbientStream) = BASS_ACTIVE_PAUSED then
      BASS_ChannelPlay(FAmbientStream, False);
  end;
end;

procedure TAudioManager.SetEnabled(AValue: Boolean);
begin
  FEnabled := AValue;
  if not FEnabled then
    StopCrowdAmbient;
end;

procedure TAudioManager.SetMasterVolume(APercent: Integer);
begin
  FMasterVolume := ClampInt(APercent, 0, 100) / 100.0;
  UpdateAmbientVolume;
end;

procedure TAudioManager.SetSFXVolume(APercent: Integer);
begin
  FSFXVolume := ClampInt(APercent, 0, 100) / 100.0;
end;

procedure TAudioManager.SetAmbientVolume(APercent: Integer);
begin
  FAmbientVolume := ClampInt(APercent, 0, 100) / 100.0;
  UpdateAmbientVolume;
end;

initialization
  AudioManager := TAudioManager.Create;

finalization
  FreeAndNil(AudioManager);

end.
