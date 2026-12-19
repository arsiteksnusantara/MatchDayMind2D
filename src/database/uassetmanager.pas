unit uAssetManager;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, IntfGraphics, FPImage, GraphType, Math,
  uUITheme, uStatusColors;

const
  ASSET_LOGO_SIZE         = 128;
  ASSET_PLAYER_PHOTO_SIZE = 160;
  MAX_PLAYER_PHOTO_CACHE  = 160;

type
  TLogoCacheEntry = record
    ClubId: Integer;
    Graphic: TPortableNetworkGraphic;
    IsMissing: Boolean;
  end;

  TPhotoCacheEntry = record
    PlayerId: Integer;
    Graphic: TPortableNetworkGraphic;
    IsMissing: Boolean;
    LastUsedTick: QWord;
  end;

  { Centralized, GDI-handle-safe asset manager for club logos and player photos.
    - Stores standardized PNGs in external assets/logos/ and assets/players/ folders.
    - Negative-caches missing files to avoid disk I/O inside DrawCell/DrawItem loops.
    - Bounds player photo memory with an O(N) LRU cache (zero heap alloc on cache hit). }
  TAssetManager = class
  private
    FBaseDir: string;
    FLogosDir: string;
    FPlayersDir: string;

    FLogoCache: array of TLogoCacheEntry;
    FLogoCount: Integer;

    FPhotoCache: array of TPhotoCacheEntry;
    FPhotoCount: Integer;

    function FindLogoCacheIndex(AClubId: Integer): Integer; inline;
    function FindPhotoCacheIndex(APlayerId: Integer): Integer; inline;
    function EvictOldestPhotoSlot: Integer;

    function LoadPNGSafe(const AFilePath: string): TPortableNetworkGraphic;
    function BilinearSample(AImg: TLazIntfImage; AX, AY: Single): TFPColor; inline;
    function ConvertAndSavePNG(const ASrcFile, ADstFile: string;
      ATargetSize: Integer; ACropCover: Boolean; out AErrMsg: string): Boolean;

    procedure DrawFallbackCrest(ACanvas: TCanvas; const ARect: TRect;
      const AShortName: string; AAccentColor: TColor);
    procedure DrawFallbackPortrait(ACanvas: TCanvas; const ARect: TRect;
      AAccentColor: TColor);
  public
    constructor Create(const ABaseDir: string = '');
    destructor Destroy; override;

    procedure SetBaseDir(const ABaseDir: string);
    procedure EnsureDirectories;

    // Path & Existence Helpers
    function GetClubLogoPath(AClubId: Integer): string; inline;
    function GetPlayerPhotoPath(APlayerId: Integer): string; inline;
    function HasClubLogo(AClubId: Integer): Boolean; inline;
    function HasPlayerPhoto(APlayerId: Integer): Boolean; inline;

    // Cached Asset Accessors (nil when no custom file exists)
    function GetClubLogo(AClubId: Integer): TPortableNetworkGraphic;
    function GetPlayerPhoto(APlayerId: Integer): TPortableNetworkGraphic;

    // Upload (Auto-Resize + PNG Standardization) & Deletion
    function ImportClubLogo(AClubId: Integer; const ASrcFile: string;
      out AErrMsg: string): Boolean;
    function ImportPlayerPhoto(APlayerId: Integer; const ASrcFile: string;
      out AErrMsg: string): Boolean;
    function DeleteClubLogo(AClubId: Integer): Boolean;
    function DeletePlayerPhoto(APlayerId: Integer): Boolean;

    // Cache Invalidation
    procedure InvalidateClubLogo(AClubId: Integer);
    procedure InvalidatePlayerPhoto(APlayerId: Integer);
    procedure ClearAllCaches;

    // Zero-Allocation Owner-Draw Rendering Primitives
    procedure DrawClubLogo(ACanvas: TCanvas; const ARect: TRect;
      AClubId: Integer; const AShortName: string = '';
      AAccentColor: TColor = CLR_ACCENT_INFO);
    procedure DrawPlayerPhoto(ACanvas: TCanvas; const ARect: TRect;
      APlayerId: Integer; AAccentColor: TColor = CLR_BORDER_DEFAULT);

    property BaseDir: string read FBaseDir;
    property LogosDir: string read FLogosDir;
    property PlayersDir: string read FPlayersDir;
  end;

function AssetManager: TAssetManager;

implementation

var
  GAssetManager: TAssetManager = nil;

function AssetManager: TAssetManager;
begin
  if GAssetManager = nil then
    GAssetManager := TAssetManager.Create;
  Result := GAssetManager;
end;

{ TAssetManager }

constructor TAssetManager.Create(const ABaseDir: string);
begin
  inherited Create;
  FLogoCount  := 0;
  FPhotoCount := 0;
  SetLength(FPhotoCache, MAX_PLAYER_PHOTO_CACHE);

  if Trim(ABaseDir) <> '' then
    SetBaseDir(ABaseDir)
  else
    SetBaseDir(IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + 'assets');
end;

destructor TAssetManager.Destroy;
begin
  ClearAllCaches;
  inherited Destroy;
end;

procedure TAssetManager.SetBaseDir(const ABaseDir: string);
begin
  ClearAllCaches;
  FBaseDir    := ExcludeTrailingPathDelimiter(Trim(ABaseDir));
  FLogosDir   := IncludeTrailingPathDelimiter(FBaseDir) + 'logos';
  FPlayersDir := IncludeTrailingPathDelimiter(FBaseDir) + 'players';
  EnsureDirectories;
end;

procedure TAssetManager.EnsureDirectories;
begin
  if not DirectoryExists(FBaseDir) then
    ForceDirectories(FBaseDir);
  if not DirectoryExists(FLogosDir) then
    ForceDirectories(FLogosDir);
  if not DirectoryExists(FPlayersDir) then
    ForceDirectories(FPlayersDir);
end;

function TAssetManager.GetClubLogoPath(AClubId: Integer): string;
begin
  Result := IncludeTrailingPathDelimiter(FLogosDir) + 'club_' + IntToStr(AClubId) + '.png';
end;

function TAssetManager.GetPlayerPhotoPath(APlayerId: Integer): string;
begin
  Result := IncludeTrailingPathDelimiter(FPlayersDir) + 'player_' + IntToStr(APlayerId) + '.png';
end;

function TAssetManager.HasClubLogo(AClubId: Integer): Boolean;
begin
  Result := (AClubId > 0) and FileExists(GetClubLogoPath(AClubId));
end;

function TAssetManager.HasPlayerPhoto(APlayerId: Integer): Boolean;
begin
  Result := (APlayerId > 0) and FileExists(GetPlayerPhotoPath(APlayerId));
end;

function TAssetManager.FindLogoCacheIndex(AClubId: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to FLogoCount - 1 do
    if FLogoCache[I].ClubId = AClubId then
      Exit(I);
  Result := -1;
end;

function TAssetManager.FindPhotoCacheIndex(APlayerId: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to FPhotoCount - 1 do
    if FPhotoCache[I].PlayerId = APlayerId then
      Exit(I);
  Result := -1;
end;

function TAssetManager.EvictOldestPhotoSlot: Integer;
var
  I, BestIdx: Integer;
  OldestTick: QWord;
begin
  BestIdx    := 0;
  OldestTick := High(QWord);

  for I := 0 to FPhotoCount - 1 do
  begin
    if FPhotoCache[I].LastUsedTick < OldestTick then
    begin
      OldestTick := FPhotoCache[I].LastUsedTick;
      BestIdx    := I;
    end;
  end;

  FreeAndNil(FPhotoCache[BestIdx].Graphic);
  FPhotoCache[BestIdx].PlayerId     := 0;
  FPhotoCache[BestIdx].IsMissing    := False;
  FPhotoCache[BestIdx].LastUsedTick := 0;
  Result := BestIdx;
end;

function TAssetManager.LoadPNGSafe(const AFilePath: string): TPortableNetworkGraphic;
begin
  Result := nil;
  if not FileExists(AFilePath) then
    Exit;

  Result := TPortableNetworkGraphic.Create;
  try
    Result.LoadFromFile(AFilePath);
    if (Result.Width <= 0) or (Result.Height <= 0) then
      FreeAndNil(Result);
  except
    FreeAndNil(Result);
  end;
end;

function TAssetManager.GetClubLogo(AClubId: Integer): TPortableNetworkGraphic;
var
  Idx, Cap: Integer;
  Path: string;
begin
  if AClubId <= 0 then
    Exit(nil);

  Idx := FindLogoCacheIndex(AClubId);
  if Idx >= 0 then
    Exit(FLogoCache[Idx].Graphic);

  if FLogoCount >= Length(FLogoCache) then
  begin
    Cap := Max(32, Length(FLogoCache) * 2);
    SetLength(FLogoCache, Cap);
  end;

  Path := GetClubLogoPath(AClubId);
  Result := LoadPNGSafe(Path);

  FLogoCache[FLogoCount].ClubId    := AClubId;
  FLogoCache[FLogoCount].Graphic   := Result;
  FLogoCache[FLogoCount].IsMissing := Result = nil;
  Inc(FLogoCount);
end;

function TAssetManager.GetPlayerPhoto(APlayerId: Integer): TPortableNetworkGraphic;
var
  Idx: Integer;
  Path: string;
  NowTick: QWord;
begin
  if APlayerId <= 0 then
    Exit(nil);

  NowTick := GetTickCount64;
  Idx := FindPhotoCacheIndex(APlayerId);
  if Idx >= 0 then
  begin
    FPhotoCache[Idx].LastUsedTick := NowTick;
    Exit(FPhotoCache[Idx].Graphic);
  end;

  if FPhotoCount < MAX_PLAYER_PHOTO_CACHE then
  begin
    Idx := FPhotoCount;
    Inc(FPhotoCount);
  end
  else
    Idx := EvictOldestPhotoSlot;

  Path := GetPlayerPhotoPath(APlayerId);
  Result := LoadPNGSafe(Path);

  FPhotoCache[Idx].PlayerId     := APlayerId;
  FPhotoCache[Idx].Graphic      := Result;
  FPhotoCache[Idx].IsMissing    := Result = nil;
  FPhotoCache[Idx].LastUsedTick := NowTick;
end;

function TAssetManager.BilinearSample(AImg: TLazIntfImage; AX, AY: Single): TFPColor;
var
  X0, Y0, X1, Y1, MaxX, MaxY: Integer;
  FX, FY, W00, W10, W01, W11: Single;
  C00, C10, C01, C11: TFPColor;
begin
  MaxX := AImg.Width - 1;
  MaxY := AImg.Height - 1;

  if AX < 0.0 then AX := 0.0 else if AX > MaxX then AX := MaxX;
  if AY < 0.0 then AY := 0.0 else if AY > MaxY then AY := MaxY;

  X0 := Trunc(AX);
  Y0 := Trunc(AY);
  X1 := Min(X0 + 1, MaxX);
  Y1 := Min(Y0 + 1, MaxY);

  FX := AX - X0;
  FY := AY - Y0;

  W00 := (1.0 - FX) * (1.0 - FY);
  W10 := FX * (1.0 - FY);
  W01 := (1.0 - FX) * FY;
  W11 := FX * FY;

  C00 := AImg.Colors[X0, Y0];
  C10 := AImg.Colors[X1, Y0];
  C01 := AImg.Colors[X0, Y1];
  C11 := AImg.Colors[X1, Y1];

  Result.red   := Word(EnsureRange(Round(C00.red   * W00 + C10.red   * W10 + C01.red   * W01 + C11.red   * W11), 0, 65535));
  Result.green := Word(EnsureRange(Round(C00.green * W00 + C10.green * W10 + C01.green * W01 + C11.green * W11), 0, 65535));
  Result.blue  := Word(EnsureRange(Round(C00.blue  * W00 + C10.blue  * W10 + C01.blue  * W01 + C11.blue  * W11), 0, 65535));
  Result.alpha := Word(EnsureRange(Round(C00.alpha * W00 + C10.alpha * W10 + C01.alpha * W01 + C11.alpha * W11), 0, 65535));
end;

function TAssetManager.ConvertAndSavePNG(const ASrcFile, ADstFile: string;
  ATargetSize: Integer; ACropCover: Boolean; out AErrMsg: string): Boolean;
var
  Pic: TPicture;
  TmpBmp: TBitmap;
  SrcIntf, DstIntf: TLazIntfImage;
  OutPNG: TPortableNetworkGraphic;
  SrcW, SrcH, X, Y, FitW, FitH, OffX, OffY: Integer;
  CropSize, CropX0, CropY0, SX, SY, Scale: Single;
  ClearCol: TFPColor;
begin
  Result  := False;
  AErrMsg := '';

  if not FileExists(ASrcFile) then
  begin
    AErrMsg := 'Source image file not found.';
    Exit;
  end;

  EnsureDirectories;

  Pic     := TPicture.Create;
  TmpBmp  := nil;
  SrcIntf := nil;
  DstIntf := nil;
  OutPNG  := nil;
  try
    try
      Pic.LoadFromFile(ASrcFile);
      if (Pic.Graphic = nil) or (Pic.Width <= 0) or (Pic.Height <= 0) then
      begin
        AErrMsg := 'Invalid or empty image file.';
        Exit;
      end;

      if Pic.Graphic is TRasterImage then
        SrcIntf := TRasterImage(Pic.Graphic).CreateIntfImage
      else
      begin
        TmpBmp := TBitmap.Create;
        TmpBmp.PixelFormat := pf32bit;
        TmpBmp.SetSize(Pic.Width, Pic.Height);
        TmpBmp.Canvas.Draw(0, 0, Pic.Graphic);
        SrcIntf := TmpBmp.CreateIntfImage;
      end;

      SrcW := SrcIntf.Width;
      SrcH := SrcIntf.Height;
      if (SrcW <= 0) or (SrcH <= 0) then
      begin
        AErrMsg := 'Failed to decode source image dimensions.';
        Exit;
      end;

      DstIntf := TLazIntfImage.Create(ATargetSize, ATargetSize, [riqfRGB, riqfAlpha]);
      DstIntf.CreateData;

      ClearCol.red   := 0;
      ClearCol.green := 0;
      ClearCol.blue  := 0;
      ClearCol.alpha := 0;

      if ACropCover then
      begin
        // Center-crop square biased slightly toward top (25%) for portraits
        CropSize := Min(SrcW, SrcH);
        CropX0   := (SrcW - CropSize) * 0.5;
        CropY0   := (SrcH - CropSize) * 0.25;
        Scale    := CropSize / ATargetSize;

        for Y := 0 to ATargetSize - 1 do
        begin
          SY := CropY0 + ((Y + 0.5) * Scale) - 0.5;
          for X := 0 to ATargetSize - 1 do
          begin
            SX := CropX0 + ((X + 0.5) * Scale) - 0.5;
            DstIntf.Colors[X, Y] := BilinearSample(SrcIntf, SX, SY);
          end;
        end;
      end
      else
      begin
        // Aspect-preserving contain fit with transparent padding for club logos
        for Y := 0 to ATargetSize - 1 do
          for X := 0 to ATargetSize - 1 do
            DstIntf.Colors[X, Y] := ClearCol;

        if SrcW >= SrcH then
        begin
          FitW := ATargetSize;
          FitH := Max(1, Round(ATargetSize * (SrcH / SrcW)));
        end
        else
        begin
          FitH := ATargetSize;
          FitW := Max(1, Round(ATargetSize * (SrcW / SrcH)));
        end;

        OffX := (ATargetSize - FitW) div 2;
        OffY := (ATargetSize - FitH) div 2;

        for Y := 0 to FitH - 1 do
        begin
          SY := ((Y + 0.5) * (SrcH / FitH)) - 0.5;
          for X := 0 to FitW - 1 do
          begin
            SX := ((X + 0.5) * (SrcW / FitW)) - 0.5;
            DstIntf.Colors[OffX + X, OffY + Y] := BilinearSample(SrcIntf, SX, SY);
          end;
        end;
      end;

      OutPNG := TPortableNetworkGraphic.Create;
      OutPNG.LoadFromIntfImage(DstIntf);
      OutPNG.SaveToFile(ADstFile);
      Result := True;
    except
      on E: Exception do
        AErrMsg := 'Image processing failed: ' + E.Message;
    end;
  finally
    FreeAndNil(OutPNG);
    FreeAndNil(DstIntf);
    FreeAndNil(SrcIntf);
    FreeAndNil(TmpBmp);
    FreeAndNil(Pic);
  end;
end;

function TAssetManager.ImportClubLogo(AClubId: Integer; const ASrcFile: string;
  out AErrMsg: string): Boolean;
begin
  Result := False;
  if AClubId <= 0 then
  begin
    AErrMsg := 'Invalid Club ID.';
    Exit;
  end;

  Result := ConvertAndSavePNG(
    ASrcFile, GetClubLogoPath(AClubId), ASSET_LOGO_SIZE, False, AErrMsg
  );
  if Result then
    InvalidateClubLogo(AClubId);
end;

function TAssetManager.ImportPlayerPhoto(APlayerId: Integer;
  const ASrcFile: string; out AErrMsg: string): Boolean;
begin
  Result := False;
  if APlayerId <= 0 then
  begin
    AErrMsg := 'Invalid Player ID.';
    Exit;
  end;

  Result := ConvertAndSavePNG(
    ASrcFile, GetPlayerPhotoPath(APlayerId), ASSET_PLAYER_PHOTO_SIZE, True, AErrMsg
  );
  if Result then
    InvalidatePlayerPhoto(APlayerId);
end;

function TAssetManager.DeleteClubLogo(AClubId: Integer): Boolean;
var
  Path: string;
begin
  Result := False;
  if AClubId <= 0 then
    Exit;

  InvalidateClubLogo(AClubId);
  Path := GetClubLogoPath(AClubId);
  if FileExists(Path) then
    Result := DeleteFile(Path)
  else
    Result := True;
end;

function TAssetManager.DeletePlayerPhoto(APlayerId: Integer): Boolean;
var
  Path: string;
begin
  Result := False;
  if APlayerId <= 0 then
    Exit;

  InvalidatePlayerPhoto(APlayerId);
  Path := GetPlayerPhotoPath(APlayerId);
  if FileExists(Path) then
    Result := DeleteFile(Path)
  else
    Result := True;
end;

procedure TAssetManager.InvalidateClubLogo(AClubId: Integer);
var
  Idx: Integer;
begin
  Idx := FindLogoCacheIndex(AClubId);
  if Idx < 0 then
    Exit;

  FreeAndNil(FLogoCache[Idx].Graphic);
  if Idx < FLogoCount - 1 then
    FLogoCache[Idx] := FLogoCache[FLogoCount - 1];
  FLogoCache[FLogoCount - 1].Graphic := nil;
  Dec(FLogoCount);
end;

procedure TAssetManager.InvalidatePlayerPhoto(APlayerId: Integer);
var
  Idx: Integer;
begin
  Idx := FindPhotoCacheIndex(APlayerId);
  if Idx < 0 then
    Exit;

  FreeAndNil(FPhotoCache[Idx].Graphic);
  if Idx < FPhotoCount - 1 then
    FPhotoCache[Idx] := FPhotoCache[FPhotoCount - 1];
  FPhotoCache[FPhotoCount - 1].Graphic := nil;
  Dec(FPhotoCount);
end;

procedure TAssetManager.ClearAllCaches;
var
  I: Integer;
begin
  for I := 0 to FLogoCount - 1 do
    FreeAndNil(FLogoCache[I].Graphic);
  FLogoCount := 0;
  SetLength(FLogoCache, 0);

  for I := 0 to FPhotoCount - 1 do
    FreeAndNil(FPhotoCache[I].Graphic);
  FPhotoCount := 0;
end;

procedure TAssetManager.DrawFallbackCrest(ACanvas: TCanvas; const ARect: TRect;
  const AShortName: string; AAccentColor: TColor);
var
  W, H, Side, LX, TY: Integer;
  Pts: array[0..4] of TPoint;
  CodeTxt: string;
  TS: TTextStyle;
begin
  W    := ARect.Right - ARect.Left;
  H    := ARect.Bottom - ARect.Top;
  Side := Min(W, H);
  if Side < 10 then
    Exit;

  LX := ARect.Left + ((W - Side) div 2);
  TY := ARect.Top  + ((H - Side) div 2);

  // Classic 5-point heraldic shield polygon (stack allocated)
  Pts[0] := Point(LX + 1, TY + 1);
  Pts[1] := Point(LX + Side - 1, TY + 1);
  Pts[2] := Point(LX + Side - 1, TY + Round(Side * 0.62));
  Pts[3] := Point(LX + (Side div 2), TY + Side - 1);
  Pts[4] := Point(LX + 1, TY + Round(Side * 0.62));

  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := AAccentColor;
  ACanvas.Pen.Style   := psSolid;
  ACanvas.Pen.Width   := 1;
  ACanvas.Pen.Color   := CLR_TEXT_PRIMARY;
  ACanvas.Polygon(Pts);

  if (Side >= 18) and (AShortName <> '') then
  begin
    CodeTxt := UpperCase(Copy(Trim(AShortName), 1, 3));
    ACanvas.Brush.Style := bsClear;
    ACanvas.Font.Name   := UI_FONT_NAME;
    ACanvas.Font.Size   := Max(6, Side div 4);
    ACanvas.Font.Style  := [fsBold];
    ACanvas.Font.Color  := TStatusColors.GetContrastText(AAccentColor);

    TS := ACanvas.TextStyle;
    TS.Alignment  := taCenter;
    TS.Layout     := tlCenter;
    TS.SingleLine := True;
    TS.Opaque     := False;
    ACanvas.TextRect(Rect(LX, TY, LX + Side, TY + Round(Side * 0.85)), LX, TY, CodeTxt, TS);
  end;
end;

procedure TAssetManager.DrawFallbackPortrait(ACanvas: TCanvas;
  const ARect: TRect; AAccentColor: TColor);
var
  W, H, CX, HeadR, HeadY, ShW, ShTop: Integer;
begin
  W := ARect.Right - ARect.Left;
  H := ARect.Bottom - ARect.Top;
  if (W < 14) or (H < 14) then
    Exit;

  // Frame background
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := CLR_BG_DARKEST;
  ACanvas.Pen.Style   := psSolid;
  ACanvas.Pen.Width   := 1;
  ACanvas.Pen.Color   := AAccentColor;
  ACanvas.RoundRect(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom, 6, 6);

  CX    := ARect.Left + (W div 2);
  HeadR := Max(4, Min(W, H) div 5);
  HeadY := ARect.Top + Round(H * 0.36);

  // Silhouette head
  ACanvas.Brush.Color := CLR_BORDER_DEFAULT;
  ACanvas.Pen.Style   := psClear;
  ACanvas.Ellipse(CX - HeadR, HeadY - HeadR, CX + HeadR + 1, HeadY + HeadR + 1);

  // Silhouette shoulders
  ShW   := Round(W * 0.68);
  ShTop := HeadY + HeadR + Max(2, H div 14);
  if ShTop < ARect.Bottom - 2 then
    ACanvas.RoundRect(
      CX - (ShW div 2), ShTop,
      CX + (ShW div 2), ARect.Bottom - 2,
      HeadR * 2, HeadR * 2
    );
end;

procedure TAssetManager.DrawClubLogo(ACanvas: TCanvas; const ARect: TRect;
  AClubId: Integer; const AShortName: string; AAccentColor: TColor);
var
  G: TPortableNetworkGraphic;
  W, H, Side, LX, TY: Integer;
begin
  if (ACanvas = nil) or (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then
    Exit;

  G := GetClubLogo(AClubId);
  if G <> nil then
  begin
    W    := ARect.Right - ARect.Left;
    H    := ARect.Bottom - ARect.Top;
    Side := Min(W, H);
    LX   := ARect.Left + ((W - Side) div 2);
    TY   := ARect.Top  + ((H - Side) div 2);
    ACanvas.StretchDraw(Rect(LX, TY, LX + Side, TY + Side), G);
  end
  else
    DrawFallbackCrest(ACanvas, ARect, AShortName, AAccentColor);
end;

procedure TAssetManager.DrawPlayerPhoto(ACanvas: TCanvas; const ARect: TRect;
  APlayerId: Integer; AAccentColor: TColor);
var
  G: TPortableNetworkGraphic;
  InnerR: TRect;
begin
  if (ACanvas = nil) or (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then
    Exit;

  G := GetPlayerPhoto(APlayerId);
  if G <> nil then
  begin
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := CLR_BG_DARKEST;
    ACanvas.Pen.Style   := psSolid;
    ACanvas.Pen.Width   := 1;
    ACanvas.Pen.Color   := AAccentColor;
    ACanvas.Rectangle(ARect);

    InnerR := Rect(ARect.Left + 1, ARect.Top + 1, ARect.Right - 1, ARect.Bottom - 1);
    if (InnerR.Right > InnerR.Left) and (InnerR.Bottom > InnerR.Top) then
      ACanvas.StretchDraw(InnerR, G);
  end
  else
    DrawFallbackPortrait(ACanvas, ARect, AAccentColor);
end;

finalization
  FreeAndNil(GAssetManager);

end.
