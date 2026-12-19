program MatchdayMind2D;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Interfaces, // LCL widgetset interface (Win32)
  Forms, uFrmMain, uFrmConfirmDialog, uFrmPlayerProfile, uFrmStartCareer,
  uFrmTransferOffer, uFormatHelpers, uStatusColors, uUITheme, uFraFinanceBoard,
  uFraHistory, uFraInbox, uFraMatchday, uFraTactics, uFraTraining,
  uFraTransfers, uCtrlFormBadges, uCtrlMatchPitch2D, uCtrlProgressBar,
  uCtrlSidebarButton, uCtrlSquadGrid, uCtrlTacticalPitch, uModelClub,
  uModelFinance, uModelFixture, uModelInbox, uModelLeague, uModelMatch,
  uModelPlayer, uModelStaff, uModelTactics, uModelTraining, uModelTransfer,
  BASS, uDBConnection, uDBInitializer, uRepoClub, uRepoFinance, uRepoInbox,
  uRepoLeague, uRepoMatch, uRepoPlayer, uSaveLoadManager, uAppConstants,
  uAudioManager, uConfigManager, uEventBus, uGameState, uGameTypes, uMathRNG,
  uAcademyRegenEngine, uEconomyEngine, uInboxGenerator, uLeagueTableEngine,
  uPlayerLifecycleEngine, uScoutingEngine, uTrainingEngine, uTransferEngine,
  uActionResolver, uCommentaryBuilder, uMatchAIEngine, uMatchEngine,
  uMatchRatingEngine, uPitchZone18, uSetPieceResolver;

{$R *.res}

begin
 // Enable modern Lazarus form resource loading and high-DPI scaling
  RequireDerivedFormResource := True;
  Application.Scaled:=True;
  Application.Initialize;

  // Muat seluruh konfigurasi (formations.json, match_balance.json, dll.)
  ConfigManager.LoadAll;

  // Instantiate only the main shell form at startup for fast launch & low memory footprint
  Application.CreateForm(TFrmMain, FrmMain);
  Application.Run;
end.

