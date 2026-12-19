-- Football Manager 2D - SQLite3 Database Schema (MVP)
PRAGMA foreign_keys = ON;

-- 1. Global Career State
CREATE TABLE IF NOT EXISTS game_state (
    id                  INTEGER PRIMARY KEY CHECK (id = 1),
    save_name           TEXT NOT NULL DEFAULT 'New Career',
    current_date        TEXT NOT NULL, -- ISO-8601: YYYY-MM-DD
    season_year         INTEGER NOT NULL DEFAULT 2026,
    user_club_id        INTEGER,
    manager_name        TEXT NOT NULL DEFAULT 'K. Harlan',
    manager_reputation  INTEGER NOT NULL DEFAULT 40,
    board_confidence    INTEGER NOT NULL DEFAULT 75,
    board_status        TEXT NOT NULL DEFAULT 'SECURE', -- SECURE, WARNING, ULTIMATUM
    ultimatum_matches   INTEGER NOT NULL DEFAULT 0,
    ultimatum_points    INTEGER NOT NULL DEFAULT 0
);

-- 2. Leagues / Divisions
CREATE TABLE IF NOT EXISTS leagues (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    tier                INTEGER NOT NULL UNIQUE,
    name                TEXT NOT NULL,
    short_name          TEXT NOT NULL,
    reputation          INTEGER NOT NULL DEFAULT 50,
    promotion_spots     INTEGER NOT NULL DEFAULT 0,
    relegation_spots    INTEGER NOT NULL DEFAULT 0,
    tv_revenue_annual   INTEGER NOT NULL DEFAULT 1000000,
    base_ticket_price   INTEGER NOT NULL DEFAULT 18
);

-- 3. Clubs
CREATE TABLE IF NOT EXISTS clubs (
    id                      INTEGER PRIMARY KEY AUTOINCREMENT,
    league_id               INTEGER NOT NULL REFERENCES leagues(id),
    name                    TEXT NOT NULL UNIQUE,
    short_name              TEXT NOT NULL,
    primary_color           TEXT NOT NULL DEFAULT '#22406E',
    secondary_color         TEXT NOT NULL DEFAULT '#E8A838',
    reputation              INTEGER NOT NULL DEFAULT 50,
    stadium_name            TEXT NOT NULL DEFAULT 'City Ground',
    stadium_capacity        INTEGER NOT NULL DEFAULT 15000,
    cash_balance            INTEGER NOT NULL DEFAULT 2000000,
    transfer_budget         INTEGER NOT NULL DEFAULT 500000,
    wage_budget_weekly      INTEGER NOT NULL DEFAULT 35000,
    training_facility_lvl   INTEGER NOT NULL DEFAULT 2, -- 1..5
    academy_facility_lvl    INTEGER NOT NULL DEFAULT 2, -- 1..5
    medical_facility_lvl    INTEGER NOT NULL DEFAULT 2, -- 1..5
    ai_archetype            TEXT NOT NULL DEFAULT 'BALANCED', -- PRAGMATIC, POSSESSION, HIGH_PRESS, YOUTH
    board_target_rank       INTEGER NOT NULL DEFAULT 8,
    is_user_club            INTEGER NOT NULL DEFAULT 0
);

-- 4. Club Core Staff (4 Roles: ASSISTANT, MEDICAL, SCOUT, ACADEMY)
CREATE TABLE IF NOT EXISTS staff (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    club_id             INTEGER NOT NULL REFERENCES clubs(id) ON DELETE CASCADE,
    first_name          TEXT NOT NULL,
    last_name           TEXT NOT NULL,
    role                TEXT NOT NULL, -- ASSISTANT, MEDICAL, SCOUT, ACADEMY
    rating              INTEGER NOT NULL DEFAULT 50, -- 1..100
    wage_weekly         INTEGER NOT NULL DEFAULT 800,
    contract_end_year   INTEGER NOT NULL DEFAULT 2028
);

-- 5. Players (13 Core Attributes + Dynamic Status)
CREATE TABLE IF NOT EXISTS players (
    id                      INTEGER PRIMARY KEY AUTOINCREMENT,
    club_id                 INTEGER REFERENCES clubs(id) ON DELETE SET NULL,
    first_name              TEXT NOT NULL,
    last_name               TEXT NOT NULL,
    nationality             TEXT NOT NULL DEFAULT 'ENG',
    age                     INTEGER NOT NULL DEFAULT 22,
    position                TEXT NOT NULL, -- GK, LB, CB, RB, DM, CM, LM, RM, AM, LW, RW, ST
    secondary_position      TEXT DEFAULT '',
    shirt_number            INTEGER NOT NULL DEFAULT 0,
    squad_role              TEXT NOT NULL DEFAULT 'ROTATION', -- STAR, FIRST_TEAM, ROTATION, BACKUP
    wage_weekly             INTEGER NOT NULL DEFAULT 1500,
    contract_end_year       INTEGER NOT NULL DEFAULT 2028,
    market_value            INTEGER NOT NULL DEFAULT 250000,
    potential               INTEGER NOT NULL DEFAULT 65, -- 1..99
    -- Technical Attributes (1..20)
    attr_finishing          INTEGER NOT NULL DEFAULT 10,
    attr_passing            INTEGER NOT NULL DEFAULT 10,
    attr_dribbling          INTEGER NOT NULL DEFAULT 10,
    attr_tackling           INTEGER NOT NULL DEFAULT 10,
    attr_reflexes           INTEGER NOT NULL DEFAULT 5,
    -- Mental Attributes (1..20)
    attr_vision             INTEGER NOT NULL DEFAULT 10,
    attr_positioning        INTEGER NOT NULL DEFAULT 10,
    attr_composure          INTEGER NOT NULL DEFAULT 10,
    attr_teamwork           INTEGER NOT NULL DEFAULT 10,
    attr_determination      INTEGER NOT NULL DEFAULT 10,
    -- Physical Attributes (1..20)
    attr_pace               INTEGER NOT NULL DEFAULT 10,
    attr_stamina            INTEGER NOT NULL DEFAULT 10,
    attr_strength           INTEGER NOT NULL DEFAULT 10,
    -- Dynamic Status
    condition               REAL NOT NULL DEFAULT 95.0, -- 0.0..100.0
    morale                  INTEGER NOT NULL DEFAULT 70, -- 0..100
    match_sharpness         INTEGER NOT NULL DEFAULT 75, -- 0..100
    form_last5              TEXT NOT NULL DEFAULT '-----', -- e.g. WWDLW
    avg_rating_season       REAL NOT NULL DEFAULT 0.0,
    appearances_season      INTEGER NOT NULL DEFAULT 0,
    goals_season            INTEGER NOT NULL DEFAULT 0,
    assists_season          INTEGER NOT NULL DEFAULT 0,
    yellow_cards_season     INTEGER NOT NULL DEFAULT 0,
    red_cards_season        INTEGER NOT NULL DEFAULT 0,
    suspension_matches      INTEGER NOT NULL DEFAULT 0,
    injury_days             INTEGER NOT NULL DEFAULT 0,
    injury_type             TEXT NOT NULL DEFAULT '',
    is_transfer_listed      INTEGER NOT NULL DEFAULT 0,
    is_academy              INTEGER NOT NULL DEFAULT 0,
    is_retired              INTEGER NOT NULL DEFAULT 0,
    scouted_level           INTEGER NOT NULL DEFAULT 0 -- 0=Fog, 1=Scouted
);

-- 6. Club Tactics & Weekly Training Settings
CREATE TABLE IF NOT EXISTS club_tactics (
    club_id             INTEGER PRIMARY KEY REFERENCES clubs(id) ON DELETE CASCADE,
    formation_id        TEXT NOT NULL DEFAULT '4-3-3',
    familiarity         INTEGER NOT NULL DEFAULT 75, -- 0..100
    mentality           TEXT NOT NULL DEFAULT 'BALANCED', -- DEFENSIVE, BALANCED, ATTACKING, VERY_ATTACKING
    tempo               TEXT NOT NULL DEFAULT 'NORMAL', -- SLOW, NORMAL, FAST, VERY_FAST
    pressing            TEXT NOT NULL DEFAULT 'MID_BLOCK', -- LOW, MID_BLOCK, HIGH_PRESS, OVERLOAD
    passing_style       TEXT NOT NULL DEFAULT 'MIXED', -- SHORT, MIXED, LONG
    width               TEXT NOT NULL DEFAULT 'STANDARD', -- NARROW, STANDARD, WIDE
    offside_trap        INTEGER NOT NULL DEFAULT 0,
    counter_press       INTEGER NOT NULL DEFAULT 1,
    defense_line        TEXT NOT NULL DEFAULT 'STANDARD', -- LOW, STANDARD, HIGH
    training_focus      TEXT NOT NULL DEFAULT 'TACTICS', -- PHYSICAL, ATTACKING, DEFENDING, TACTICS, RECOVERY
    training_intensity  TEXT NOT NULL DEFAULT 'MEDIUM' -- LIGHT, MEDIUM, HIGH
);

-- 7. Starting XI & Bench Slot Assignments (1..11 = XI, 12..18 = Bench)
CREATE TABLE IF NOT EXISTS tactic_slots (
    club_id             INTEGER NOT NULL REFERENCES clubs(id) ON DELETE CASCADE,
    slot_index          INTEGER NOT NULL, -- 1..18
    player_id           INTEGER REFERENCES players(id) ON DELETE SET NULL,
    role_name           TEXT NOT NULL DEFAULT '',
    PRIMARY KEY (club_id, slot_index)
);

-- 8. Season Fixtures & Results
CREATE TABLE IF NOT EXISTS fixtures (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    season_year         INTEGER NOT NULL,
    league_id           INTEGER NOT NULL REFERENCES leagues(id),
    matchday            INTEGER NOT NULL,
    match_date          TEXT NOT NULL, -- YYYY-MM-DD
    home_club_id        INTEGER NOT NULL REFERENCES clubs(id),
    away_club_id        INTEGER NOT NULL REFERENCES clubs(id),
    home_goals          INTEGER NOT NULL DEFAULT 0,
    away_goals          INTEGER NOT NULL DEFAULT 0,
    is_played           INTEGER NOT NULL DEFAULT 0,
    attendance          INTEGER NOT NULL DEFAULT 0
);

-- 9. Match Player Statistics & Ratings
CREATE TABLE IF NOT EXISTS match_player_stats (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    fixture_id          INTEGER NOT NULL REFERENCES fixtures(id) ON DELETE CASCADE,
    player_id           INTEGER NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    club_id             INTEGER NOT NULL REFERENCES clubs(id),
    minutes_played      INTEGER NOT NULL DEFAULT 0,
    goals               INTEGER NOT NULL DEFAULT 0,
    assists             INTEGER NOT NULL DEFAULT 0,
    shots               INTEGER NOT NULL DEFAULT 0,
    shots_on_target     INTEGER NOT NULL DEFAULT 0,
    key_passes          INTEGER NOT NULL DEFAULT 0,
    tackles_won         INTEGER NOT NULL DEFAULT 0,
    saves               INTEGER NOT NULL DEFAULT 0,
    yellow_cards        INTEGER NOT NULL DEFAULT 0,
    red_cards           INTEGER NOT NULL DEFAULT 0,
    rating              REAL NOT NULL DEFAULT 6.0
);

-- 10. League Standings (Cached per Season/League)
CREATE TABLE IF NOT EXISTS league_standings (
    season_year         INTEGER NOT NULL,
    league_id           INTEGER NOT NULL REFERENCES leagues(id),
    club_id             INTEGER NOT NULL REFERENCES clubs(id),
    played              INTEGER NOT NULL DEFAULT 0,
    won                 INTEGER NOT NULL DEFAULT 0,
    drawn               INTEGER NOT NULL DEFAULT 0,
    lost                INTEGER NOT NULL DEFAULT 0,
    goals_for           INTEGER NOT NULL DEFAULT 0,
    goals_against       INTEGER NOT NULL DEFAULT 0,
    points              INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (season_year, league_id, club_id)
);

-- 11. Financial Ledger
CREATE TABLE IF NOT EXISTS finance_transactions (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    club_id             INTEGER NOT NULL REFERENCES clubs(id) ON DELETE CASCADE,
    trans_date          TEXT NOT NULL,
    category            TEXT NOT NULL, -- TICKETS, TV, SPONSOR, PRIZE, TRANSFER_IN, TRANSFER_OUT, WAGES, UPKEEP, TAX
    description         TEXT NOT NULL,
    amount              INTEGER NOT NULL -- Positive = Income, Negative = Expense
);

-- 12. Transfer Offers
CREATE TABLE IF NOT EXISTS transfer_offers (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    player_id           INTEGER NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    from_club_id        INTEGER NOT NULL REFERENCES clubs(id),
    to_club_id          INTEGER NOT NULL REFERENCES clubs(id),
    offer_fee           INTEGER NOT NULL DEFAULT 0,
    offer_wage_weekly   INTEGER NOT NULL DEFAULT 0,
    status              TEXT NOT NULL DEFAULT 'PENDING', -- PENDING, ACCEPTED, REJECTED, COMPLETED
    created_date        TEXT NOT NULL
);

-- 13. Scouting Shortlist
CREATE TABLE IF NOT EXISTS shortlist (
    club_id             INTEGER NOT NULL REFERENCES clubs(id) ON DELETE CASCADE,
    player_id           INTEGER NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    added_date          TEXT NOT NULL,
    PRIMARY KEY (club_id, player_id)
);

-- 14. Inbox Messages
CREATE TABLE IF NOT EXISTS inbox_messages (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    club_id             INTEGER NOT NULL REFERENCES clubs(id) ON DELETE CASCADE,
    msg_date            TEXT NOT NULL,
    category            TEXT NOT NULL DEFAULT 'GENERAL', -- MATCH, TRANSFER, MEDICAL, BOARD, ACADEMY, GENERAL
    sender              TEXT NOT NULL,
    subject             TEXT NOT NULL,
    body                TEXT NOT NULL,
    is_read             INTEGER NOT NULL DEFAULT 0,
    requires_action     INTEGER NOT NULL DEFAULT 0,
    action_type         TEXT NOT NULL DEFAULT '', -- NONE, TRANSFER_OFFER, CONTRACT, BOARD_MEETING
    action_ref_id       INTEGER NOT NULL DEFAULT 0
);

-- 15. Historical Season Records
CREATE TABLE IF NOT EXISTS season_history (
    id                      INTEGER PRIMARY KEY AUTOINCREMENT,
    season_year             INTEGER NOT NULL,
    league_id               INTEGER NOT NULL REFERENCES leagues(id),
    champion_club_id        INTEGER NOT NULL REFERENCES clubs(id),
    runner_up_club_id       INTEGER REFERENCES clubs(id),
    top_scorer_player_id    INTEGER REFERENCES players(id),
    top_scorer_goals        INTEGER NOT NULL DEFAULT 0
);

-- Performance Indexes
CREATE INDEX IF NOT EXISTS idx_clubs_league          ON clubs(league_id);
CREATE INDEX IF NOT EXISTS idx_players_club          ON players(club_id);
CREATE INDEX IF NOT EXISTS idx_players_pos_age       ON players(position, age);
CREATE INDEX IF NOT EXISTS idx_players_transfer      ON players(is_transfer_listed, market_value);
CREATE INDEX IF NOT EXISTS idx_fixtures_season_date  ON fixtures(season_year, match_date, is_played);
CREATE INDEX IF NOT EXISTS idx_fixtures_league_md    ON fixtures(league_id, matchday);
CREATE INDEX IF NOT EXISTS idx_match_stats_fixture   ON match_player_stats(fixture_id);
CREATE INDEX IF NOT EXISTS idx_match_stats_player    ON match_player_stats(player_id);
CREATE INDEX IF NOT EXISTS idx_finance_club_date     ON finance_transactions(club_id, trans_date);
CREATE INDEX IF NOT EXISTS idx_inbox_club_read       ON inbox_messages(club_id, is_read, msg_date);

