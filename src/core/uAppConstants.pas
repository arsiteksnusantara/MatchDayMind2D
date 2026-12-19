unit uAppConstants;

{$mode objfpc}{$H+}

interface

const
  // ===========================================================================
  // Application Metadata
  // ===========================================================================
  APP_TITLE               = 'MATCHDAY MIND 2D';
  APP_VERSION             = '1.0.0-MVP';
  DEFAULT_CURRENCY_SYMBOL = '£';
  DEFAULT_DATE_FORMAT     = 'ddd, dd mmm yyyy';

  // ===========================================================================
  // Asset Directory Paths (Relative to Executable in /bin)
  // ===========================================================================
  DIR_ASSET               = 'asset\';
  DIR_DATA                = 'asset\data\';
  DIR_SAVES               = 'asset\data\saves\';
  DIR_AUDIO               = 'asset\audio\';
  DIR_CONFIG              = 'asset\config\';
  DIR_GRAPHICS            = 'asset\graphics\';
  DIR_CRESTS              = 'asset\graphics\crests\';
  DIR_LOGOS               = DIR_CRESTS;
  DIR_PLAYERS             = 'asset\graphics\players\';
  DIR_ICONS               = 'asset\graphics\icons\';

  // ===========================================================================
  // Club Logo & Player Photo Asset Constants
  // ===========================================================================
  ASSET_LOGO_SIZE         = 128;
  ASSET_PLAYER_PHOTO_SIZE = 160;
  ASSET_MAX_PHOTO_CACHE   = 160;
  ASSET_LOGO_PREFIX       = 'club_';
  ASSET_PLAYER_PREFIX     = 'player_';
  ASSET_IMAGE_EXT         = '.png';
  ASSET_IMAGE_FILTER      = 'Image Files (*.png;*.jpg;*.jpeg;*.bmp)|*.png;*.jpg;*.jpeg;*.bmp|All Files (*.*)|*.*';

  // ===========================================================================
  // Configuration & Database Files
  // ===========================================================================
  FILE_SETTINGS_INI       = 'asset\config\app_settings.ini';
  FILE_THEME_JSON         = 'asset\config\ui_theme.json';
  FILE_FORMATIONS_JSON    = 'asset\config\formations.json';
  FILE_MATCH_BALANCE_JSON = 'asset\config\match_balance.json';
  FILE_LEAGUE_RULES_JSON  = 'asset\config\league_rules.json';
  FILE_REGEN_NAMES_JSON   = 'asset\config\regen_names.json';
  FILE_SCHEMA_SQL         = 'asset\data\schema.sql';
  FILE_MASTER_DB          = 'asset\data\master_database.db';
  DLL_SQLITE3             = 'sqlite3.dll';
  DLL_BASS                = 'bass.dll';

  // ===========================================================================
  // Audio Asset Filenames (MP3)
  // ===========================================================================
  SFX_UI_CLICK            = 'ui_click.mp3';
  SFX_UI_CONFIRM          = 'ui_confirm.mp3';
  SFX_WHISTLE_KICKOFF     = 'whistle_kickoff.mp3';
  SFX_WHISTLE_FOUL        = 'whistle_foul.mp3';
  SFX_WHISTLE_FULLTIME    = 'whistle_fulltime.mp3';
  SFX_BALL_KICK           = 'ball_kick.mp3';
  SFX_CROWD_AMBIENT       = 'crowd_ambient.mp3';
  SFX_CROWD_GOAL          = 'crowd_goal.mp3';

  // ===========================================================================
  // 2D Pitch & Match Simulation Constants
  // ===========================================================================
  PITCH_ZONE_COUNT        = 18;
  PITCH_ZONE_COLS         = 3;
  PITCH_ZONE_ROWS         = 6;
  ZONE_ATTACK_BOX         = 2;
  ZONE_ATTACK_EDGE        = 5;
  ZONE_DEFENSE_EDGE       = 14;
  ZONE_DEFENSE_BOX        = 17;

  MATCH_DURATION_MINUTES  = 90;
  MATCH_HALFTIME_MINUTE   = 45;
  MATCH_TICKS_PER_MINUTE  = 4;
  MATCH_SPEED_MIN         = 1;
  MATCH_SPEED_MAX         = 4;

  STARTING_XI_COUNT       = 11;
  BENCH_SLOTS_COUNT       = 7;
  TOTAL_MATCHDAY_SLOTS    = 18;
  MAX_SUBSTITUTIONS       = 5;

  // Stamina & Rating Thresholds
  STAMINA_NORMAL_MIN      = 75.0;
  STAMINA_DROP_THRESHOLD  = 65.0;
  STAMINA_INJURY_RISK     = 55.0;
  STAMINA_CRITICAL_MIN    = 45.0;

  RATING_BASE             = 6.0;
  RATING_MIN              = 1.0;
  RATING_MAX              = 10.0;
  RATING_UNRATED_SUB_MIN  = 80;

  // ===========================================================================
  // Player Attributes & Lifecycle Limits
  // ===========================================================================
  ATTR_MIN                = 1;
  ATTR_MAX                = 20;
  POTENTIAL_MIN           = 1;
  POTENTIAL_MAX           = 99;
  MORALE_MIN              = 0;
  MORALE_MAX              = 100;
  FAMILIARITY_MAX         = 100;

  AGE_ACADEMY_MIN         = 15;
  AGE_ACADEMY_MAX         = 17;
  AGE_PRIME_START         = 23;
  AGE_PRIME_END           = 28;
  AGE_RETIRE_OUTFIELD     = 33;
  AGE_RETIRE_GK           = 36;

  // ===========================================================================
  // League, Squad, Economy & Board Constants
  // ===========================================================================
  MIN_SQUAD_SIZE          = 18;
  MAX_SQUAD_SIZE          = 32;
  POINTS_WIN              = 3;
  POINTS_DRAW             = 1;
  POINTS_LOSS             = 0;

  YELLOW_CARDS_FOR_BAN    = 5;
  RED_CARD_BAN_MATCHES    = 2;

  FACILITY_MIN_LEVEL      = 1;
  FACILITY_MAX_LEVEL      = 5;

  FFP_WAGE_WARNING_RATIO  = 0.65;
  FFP_WAGE_LIMIT_RATIO    = 0.70;
  BOARD_RESERVE_RATIO     = 0.15;

  BOARD_CONFIDENCE_MIN    = 0;
  BOARD_CONFIDENCE_MAX    = 100;
  BOARD_REQUEST_UNLOCK    = 70;
  BOARD_WARNING_LIMIT     = 49;
  BOARD_ULTIMATUM_LIMIT   = 35;
  BOARD_SACK_LIMIT        = 20;

  // ===========================================================================
  // UI Navigation Indexes (Sidebar Menu Order)
  // ===========================================================================
  NAV_INBOX               = 0;
  NAV_TACTICS             = 1;
  NAV_MATCHDAY            = 2;
  NAV_TRAINING            = 3;
  NAV_TRANSFERS           = 4;
  NAV_FINANCE             = 5;
  NAV_HISTORY             = 6;
  NAV_COUNT               = 7;

implementation

end.
