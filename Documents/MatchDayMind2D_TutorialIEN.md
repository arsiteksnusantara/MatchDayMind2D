# MatchDay Mind 2D Player's Guide

---

## Table of Contents

- [Introduction](#introduction)
- [Chapter 1: Starting a Career & Main Interface](#chapter-1-starting-a-career--main-interface)
- [Chapter 2: Squad Management & Player Profiles](#chapter-2-squad-management--player-profiles)
- [Chapter 3: Crafting Tactics & Formations](#chapter-3-crafting-tactics--formations)
- [Chapter 4: Matchday (Live 2D Matchday)](#chapter-4-matchday-live-2d-matchday)
- [Chapter 5: Transfer Market & Scouting](#chapter-5-transfer-market--scouting)
- [Chapter 6: Training, Finances & Board Confidence](#chapter-6-training-finances--board-confidence)
- [Chapter 7: Using the Database & Asset Editor](#chapter-7-using-the-database--asset-editor)
- [Appendices](#appendices)
  - [Appendix A: Keyboard Shortcuts & Quick Interactions](#appendix-a-keyboard-shortcuts--quick-interactions)
  - [Appendix B: Glossary of Terms & Abbreviations](#appendix-b-glossary-of-terms--abbreviations)
  - [Appendix C: Image Asset Specifications & Directory Structure](#appendix-c-image-asset-specifications--directory-structure)
  - [Appendix D: Troubleshooting Guide](#appendix-d-troubleshooting-guide)

---

## Introduction

**MatchDay Mind 2D** is a 2D football club management simulation game where you take full control as club manager—commanding on-pitch tactics, building your squad, negotiating transfers, managing club finances, and maintaining the trust of the Board of Directors season after season.

Unlike action-oriented football games where you directly control a single player, victory in **MatchDay Mind 2D** is decided by your analytical sharpness and managerial decisions. Every choice—from selecting formations, setting training intensity, and monitoring player fitness to adjusting touchline tactics during a live match—directly impacts match outcomes and the fate of your career.

### What Can You Do in MatchDay Mind 2D?

* **Manage a Full Multi-Season Career:** Start your career across multiple leagues and clubs, progress through daily competition calendars into annual Season Rollovers, and build your club's historical legacy.
* **Craft Tactics & Squads:** Assemble your Starting XI and substitutes bench, configure formations, mentality, pressing, and tempo, and monitor each player's condition, match sharpness, and morale.
* **Interactive 2D Match Simulation:** Watch matches unfold live on a 2D pitch at 1x, 2x, or 4x speed, adjust tactics from the touchline, make up to 5 substitutions, or use Instant Result for quick simulation.
* **Scouting (Fog-of-War) & Transfer Market:** External players' exact ratings remain hidden until scouted. Submit transfer bids, sign Free Agents, and track live budget affordability.
* **Finances, Facilities & the Board:** Balance club cash reserves, operational reserves, transfer budgets, and weekly wage ceilings, upgrade club facilities, and meet league targets to avoid ultimatums and sacking.
* **Database & Asset Editor:** Edit club and player profiles and upload custom club crests and player portraits directly inside the application.

### Core Gameplay Loop

The core rhythm of **MatchDay Mind 2D** revolves around a straightforward cycle:
**Preparation** (check Inbox, manage squad, training, and tactics) → **Advance Calendar** (`Continue ->` button or `Space` key) → **Matchday** (manage the live 2D match until Full Time) → **Evaluation** (review league standings, financial reports, and Board Confidence).

---

## Chapter 1: Starting a Career & Main Interface

When you first launch **MatchDay Mind 2D**, the application automatically opens the **Career Setup** window loaded with leagues and clubs from the master database. From here, you can start a new managerial career or continue a previously saved career.

### 1.1 Creating a New Career

Make sure the **New Career** tab is active in the top-right corner, then follow these steps:

1. **Enter Manager Name:** Type your manager name (minimum 2 characters).
2. **Set Save Slot Name:** This field auto-fills based on your manager name and chosen club code, though you can customize it manually. If a `.db` file with the same name already exists, the game will prompt for confirmation before overwriting it.
3. **Select Starting League:** Choose your desired league from the dropdown list (displaying each league's name and Tier).
4. **Select a Club:** Click any club in the left-hand list. Clubs are sorted by reputation and show their logo, club name, reputation (`REP`), transfer budget (`BUDGET`), and board target (`TARGET`).
5. **Review the Club Dossier:** The right panel displays full details of the selected club—including its crest, reputation (0–99 scale), stadium name and capacity, league target, cash balance, transfer budget, weekly wage budget, squad size, and average squad OVR.
6. **Optional — Edit Data Before Starting:** Click **Data & Assets** at the bottom if you wish to edit club/player records or upload custom logos and portraits before starting your career.
7. **Start Career:** Click **Start Career** (or double-click the club row / press `Enter`) to enter the main screen.

### 1.2 Loading & Managing Saved Careers

To continue a previous session, click the **Load Career** tab in the top-right corner of **Career Setup**:

* The application scans `.db` and `.sqlite` files inside `asset\data\saves\` and sorts them by most recently modified.
* The list displays each career's name, file size (KB/MB), and last saved date/time.
* Click **Load Career** (or double-click a save row) to load that career.
* Use **Refresh** to rescan the saves folder, or **Delete Save** to permanently delete a save file (with a confirmation dialog).

### 1.3 Understanding the Main Interface

Once a career is loaded, the **MatchDay Mind 2D** main screen is divided into three main workspaces: the **Top Bar**, the **Sidebar**, and the central **Content Area**.

#### Top Bar (HUD)
The top bar remains visible across all screens so you can monitor club status at all times:

* **Club & Manager Identity (Left):** Displays your club crest, club name with current league rank and league name, manager name, and Board Confidence percentage and status.
* **Cash Badge:** Shows the club's current cash balance color-coded by financial health.
* **Date & Transfer Window:** Displays the current in-game date and transfer window status (*Open* in green or *Closed* in gray).
* **Primary Action Button (`Continue ->`):** Advances the calendar to the next key event (matchday, action-required Inbox message, or season rollover). On matchday, this button changes to **`Play Matchday ->`**. You can also press **`Space`** on your keyboard (disabled while typing in search boxes or dropdowns).

#### Sidebar Navigation
The top of the sidebar displays the game title and current season (e.g., *Season 2026/27*), followed by 9 main navigation tabs:

| Menu | Primary Function |
| :--- | :--- |
| **Dashboard** | Overview of the next fixture, club form, mini league table, and financial summary. |
| **Inbox** | Message hub for Board updates, staff reports, match summaries, and transfer offers (includes an unread badge counter). |
| **Squad** | Full club roster with scope filters (*Senior/Academy*), position filters, search, and column sorting. |
| **Tactics** | Formation setup, Starting XI, bench selection, and team tactical instructions. |
| **League Table** | Full standings for all leagues with goal statistics and 5-match form trends. |
| **Training** | Weekly training focus, intensity settings, and club facility upgrades. |
| **Transfers** | Player market, shortlist, scouting, and incoming/outgoing offer management. |
| **Finance & Board** | Financial breakdown, transfer/wage budget reallocation, and Boardroom requests. |
| **History** | Archive of past season standings and champions (*Hall of Champions*). |

At the bottom of the sidebar are three quick utility buttons:

* **Data & Assets (`Ctrl+E`):** Opens the CRUD editor for clubs/players and image asset uploads.
* **Save Career (`Ctrl+S`):** Saves your current career progress to the database file.
* **New / Load Career:** Reopens the **Career Setup** dialog to start or load another career.

### 1.4 Understanding the Dashboard

The **Dashboard** is your landing screen whenever you load a career, organized into four information cards:

* **Next Fixture:** Displays your next opponent's crest and name, matchday number (`MD`), home/away status and stadium, match date, and day countdown. Click **Advance to Match** (or **Go To Matchday ->**) to proceed directly to the match.
* **Club Pulse & Board Status:** Shows your current league rank, Board objective, 5 recent match form badges, and the Board Confidence progress bar.
* **League Standings (Mini):** Compact standings for your division showing club crests, matches played (`P`), goal difference (`GD`), and points (`PTS`). Your club row is highlighted, and the left edge indicates league zones.
* **Club Overview & Quick Actions:** Summarizes cash balance, transfer budget, weekly wages vs. budget cap, unread Inbox count, and quick shortcuts (**Open Inbox** and **Manage Tactics**).

### 1.5 Saving Progress & Exiting the Game

* Press **`Ctrl+S`** or click **Save Career** anytime (outside of a live match) to save manually.
* If you close the application with unsaved changes, an **Unsaved Progress** dialog will prompt you with a **Save & Exit** option.
* During a **Live Matchday**, all sidebar navigation, saving, and editor buttons are temporarily locked until the match concludes.

---

## Chapter 2: Squad Management & Player Profiles

The **Squad** screen is your hub for managing every player under contract at your club—both first-team (*Senior*) and youth (*Academy*) players. Squads are capped at a maximum of **32 players** (with a safe minimum floor of **15 players** when selling or releasing players) to maintain squad depth without inflating payroll.

### 2.1 Navigation & Filters on the Squad Screen

The top toolbar on the **Squad** screen provides three filtering tools:

* **Squad Scope Filter:** Switch between **All Squad**, **Senior Only**, or **Academy Only**.
* **Position Filter:** Filter by playing sector: **All Positions**, **GK** (goalkeepers), **DEF** (defenders), **MID** (midfielders), or **FWD** (forwards).
* **Search Box (*Search player...*):** Type a player's name to filter the list in real time.
* **Sorting & Detail View:** Click column headers to sort players, and **double-click** any player row to open the **Player Profile** modal.

### 2.2 Reading the Player Profile Window

The **Player Profile** window consolidates a player's technical, physical, contractual, and seasonal statistics in one view.

#### 1. Header & Core Ratings
* **Player Photo & Position Badge:** Displays the player's portrait (with a border colored by position group) and primary position code.
* **Identity Summary:** Full name, shirt number (`#`), nationality code, age, current club (or *Free Agent*), and special status tags (*Youth Academy* or *Transfer Listed*).
* **OVR & POT:** Displays current Overall rating (**OVR**) and maximum Potential ceiling (**POT**, 1–99 scale).

#### 2. Status Strip (Condition, Sharpness, Morale & Recent Form)
* **Condition:** Current fitness/stamina from 0–100%. Above 75% is normal; below 65% physical performance drops; below 55% muscle injury risk spikes sharply; below 45% is critical (technical/mental penalties and elevated error rates).
* **Sharpness:** Match readiness driven by playing time and training sessions.
* **Morale:** Player confidence (0–100), which affects performance consistency during matches.
* **Recent Form:** Five badges displaying the player's latest match results.

#### 3. Attributes Panel
Player abilities are grouped into three categories (each of the 13 core attributes uses a 1–20 scale):

| Category | Attributes |
| :--- | :--- |
| **TECHNICAL** | Finishing, Dribbling, Passing, Vision, Tackling, Positioning, Reflexes |
| **PHYSICAL** | Pace, Stamina, Strength |
| **MENTAL** | Composure, Teamwork, Determination |

#### 4. Contract, Availability & Season Stats Cards
* **Contract & Status:** Displays club crest, club name, Market Value, Weekly Wage, contract expiry year, and availability status (*FIT*, injured with injury type/days remaining, or suspended). For discipline, accumulating **5 yellow cards** or **2 yellow cards in one match** triggers a **1-match suspension**, while a **straight red card** triggers a **2-match suspension**.
* **Season Stats & Scouting:** Summarizes Appearances, Goals & Assists, Average Match Rating (*Avg Rating*, 3.0–10.0 scale), yellow/red cards, and the Chief Scout's summary verdict.

### 2.3 Understanding the Fog-of-War System

**MatchDay Mind 2D** uses a Fog-of-War system for realistic player scouting:

* **Own Club Players:** Exact **OVR**, **POT**, and all 13 attributes are always fully visible.
* **External Players & Free Agents:** Before being scouted, ratings and attributes appear as estimated ranges with consistent spread widths and neutral coloring (so elite attributes cannot be guessed from narrow edge ranges). Use **Scout Player** (express fee of **$2,500**) or rely on weekly scouting assignments to reveal exact numbers and the player's **Fit Score**.

### 2.4 Quick Actions on the Player Profile

The bottom action bar adapts automatically depending on whether the player belongs to your club:

#### Own Club Players
* **Transfer List / Remove from List:** Place a player on the transfer list to attract AI club bids during open windows, or remove them (listing a player reduces their morale).
* **Renew Contract (Senior Players):** Extend a player's contract. Players refuse wage offers below **90%** of their current wage or fair market wage, and any wage increase must fit within your remaining *Wage Budget*. A morale boost (**+5**) is only granted if the contract length or weekly wage actually improves.
* **Promote to Senior (Academy Players):** Promote a youth prospect to the senior squad with a senior wage adjustment (requires sufficient *Wage Budget* headroom).
* **Release Free:** Terminate the player's contract immediately to Free Agency with no fee (blocked if doing so would drop your squad below **15 players**).

#### External Players / Free Agents
* **Make Offer / Sign Free Agent:** Submit a transfer bid to the owning club or negotiate a direct contract with a Free Agent.
* **Add Shortlist / Unshortlist:** Add or remove the player from your recruitment **Shortlist**.
* **Scout Player:** Dispatch an express scouting trip for **$2,500** from club cash to immediately reveal full attributes (hidden once fully scouted).

### 2.5 Aging Cycle & Youth Academy

* **Academy Intake (Ages 15–17):** Youth prospects enter through annual intake (**4–6 prospects** per season, capped by the 32-player squad limit) and automatically graduate to the senior squad at age 20 if not promoted earlier.
* **Prime Years (Ages 23–28):** Peak performance and attribute stability period.
* **Retirement Age:** Outfield players begin considering retirement from age **33**, while goalkeepers (**GK**) typically play longer, starting around age **36**.

Press **`Esc`** or click **Close** at any time to close the **Player Profile** window.

---

## Chapter 3: Crafting Tactics & Formations

The **Tactics** screen is your tactical board for setting up your team before kickoff. Here you choose your formation, assign 11 starters (*Starting XI*) and 7 substitutes (*Bench*), and configure your team's playing style.

### 3.1 Choosing a Base Formation

**MatchDay Mind 2D** includes **7 built-in formations** synchronized 1:1 with the 18-zone match simulation engine:

| Formation | Key Characteristics | Best Used When |
| :--- | :--- | :--- |
| **4-3-3** | Three forwards (`LW`, `RW`, `ST`) supported by a `DM`, `CM`, and `AM`. | Relying on wing attacks and varied midfield creativity. |
| **4-4-2** | Balanced across all lines with a classic twin-striker partnership (`ST`). | Wanting solid structure and a two-striker frontline. |
| **4-2-3-1** | Double defensive midfield pivot (`DM`) behind three attacking midfielders/wingers (`LW`, `AM`, `RW`). | Controlling midfield while shielding the back four. |
| **3-5-2** | Three center-backs (`CB`) with a five-man midfield and two strikers. | Dominating midfield possession with two central strikers. |
| **4-4-2-diamond** | Four-man midfield diamond (`DM`, two `CM`s, one `AM`) behind two strikers. | Controlling central channels and vertical through-balls. |
| **5-3-2** | Five-man defense (including two wing-backs) paired with two strikers. | Facing stronger opposition or protecting a lead. |
| **4-1-4-1** | Single holding anchor (`DM`) ahead of four defenders and a flat four-man midfield. | Absorbing central pressure and launching counter-attacks. |

The more consistently your team trains and plays in a formation, the higher your **Tactical Familiarity** grows (up to 100, granting up to a **+8%** performance bonus). Switching formations mid-season incurs a **-8%** *Tactical Familiarity* penalty.

### 3.2 Managing the Starting XI & Substitutes Bench

Each matchday squad consists of **18 slots**: **11 starters** on the pitch and **7 substitutes** on the bench. Each player node on the 2D tactical pitch displays:

* **Position Code (Above Node):** The tactical slot's role (`GK`, `LB`, `CB`, `DM`, `CM`, `AM`, `LW`, `RW`, or `ST`).
* **Node Circle & Shirt Number:** Shows the player's shirt number (gold for GK, blue for outfielders). Empty slots appear dark with a **`+`** symbol.
* **Unavailability Alert (`[INJ]` / `[SUSP]`):** Injured or suspended players are highlighted in red on both the pitch and bench cards, accompanied by an `UNAVAILABLE` warning in the top summary bar.
* **Out-of-Position Warning Border:** Playing someone outside their natural role highlights the node border in warning color. Out-of-position penalties are significant (up to **-30%**), and the **Eff OVR** and sector ratings (*Attack, Midfield, Defense, Goalkeeper*) immediately reflect positional suitability.
* **Stamina Micro-Bar:** A thin bar beneath each node showing current player condition.
* **Name & OVR Tag:** Displays the player's last name and **OVR** rating below the node.

### 3.3 Pitch Interactions & Auto-Pick

1. **Click-to-Swap:** Click a player node (a highlight halo appears), then click another pitch node, bench slot, or squad list player to assign or swap them.
2. **Clear Slot (Right-Click):** Right-click any pitch node or bench card to remove that player from the slot.
3. **Quick Profile (Double-Click):** Double-click any player node to open their **Player Profile** without leaving the Tactics screen.

Click **Auto-Pick Best XI** to automatically assemble your strongest lineup based on exact positional suitability, fitness, and OVR (automatically skipping injured and suspended players).

### 3.4 Team Playing Style Instructions

| Parameter | Available Options | On-Pitch Effect |
| :--- | :--- | :--- |
| **Mentality** | *Very Defensive*, *Defensive*, *Balanced*, *Attacking*, *All-Out Attack* | Balances risk vs. reward: attacking mentalities boost chance creation but increase vulnerability to counter-attacks. |
| **Passing** | *Short Passing*, *Mixed*, *Direct* | Controls ball progression from patient short passing to direct balls forward. |
| **Pressing** | *Low Block*, *Balanced*, *High Press* | Determines how aggressively players press out of possession. *High Press* increases turnovers won but accelerates stamina drain and leaves space behind for long balls. |
| **Tempo** | *Slow*, *Normal*, *Fast* | Controls passing speed and transitions. Fast tempo accelerates attacks but lowers pass accuracy and drains stamina faster. |

### 3.5 Pre-Match Practical Tips

* **Check Fitness & Availability:** Avoid starting players below **65%** condition (and especially below **55%** due to elevated muscle injury risk). Clear any `[INJ]` or `[SUSP]` markers from your Starting XI.
* **Manage Aggressive Tactics Carefully:** Combining *All-Out Attack* + *High Press* + *Fast Tempo* for 90 minutes will heavily exhaust your players in the final 20 minutes (`70'+`) and expose you to counter-attacks.
* **Build a Balanced Bench:** Stock your 7 bench slots with at least 1 backup goalkeeper, 2 defenders, 2 midfielders, and 2 forwards to handle fatigue, injuries, or tactical shifts.

---

## Chapter 4: Matchday (Live 2D Matchday)

When the calendar reaches your club's scheduled fixture, the primary action button switches to **`Play Matchday ->`** (or **`Go To Matchday ->`** on the Dashboard). While a match is in progress, all sidebar menus, saving, and the Data Editor remain locked until Full Time.

### 4.1 Matchday Screen Layout

* **Scoreboard:** Displays the home club crest and name on the left, live score and match clock in the center, away club crest and name on the right, plus matchday (`MD`), stadium, and date below.
* **Simulation Controls Bar:** Located directly under the scoreboard to control match playback, speed, Instant Result, and finishing the match.
* **2D Pitch Canvas & Live Stats Bar:** Shows horizontal 2D player movement with player names, stamina bars, and pass vectors. Below the pitch are live statistics: *Possession*, *Shots*, *On Target*, and *Fouls*.
* **Touchline Management Panel (Right):** Contains three interactive cards: **Touchline Tactics**, **Substitutions**, and **Live Commentary**.

### 4.2 Simulation Controls & Match Speed

Before kickoff, every match begins in a paused state.

| Button | Function |
| :--- | :--- |
| **Kick Off / Pause / Resume** | Starts the match, pauses simulation at any moment, or resumes play. At Half-Time, this button changes to **Start 2nd Half**. |
| **1x / 2x / 4x** | Adjusts match simulation speed from standard pace up to 4x faster while preserving 2D animations. |
| **Instant Result** | Immediately simulates the remainder of the match through to Full Time. |
| **Finish Match ->** | Appears and activates only after Full Time to return you to the Dashboard. |

> **Interactive Tip:** Click any player icon directly on the 2D pitch to open their **Player Profile**. Simulation pauses automatically while the profile is open and resumes once you close it.

### 4.3 Live Tactics & Substitutions

#### 1. Touchline Tactics
You can adjust **Mentality**, **Pressing**, and **Tempo** live from the right panel, and changes take effect on the very next simulation tick. Keep an eye on stamina—condition drains both per minute and during high-intensity actions (sprints, dribbles, duels, tackles, and shots), with accelerated late-game fatigue from the 70th minute onward for high-intensity setups.

#### 2. Substitutions
Each team may make up to **5 substitutions** per match (remaining allowance is displayed in the `SUBSTITUTIONS (X LEFT)` header). Beyond bringing on fresh legs, substitutions also help dampen opponent momentum surges (**25%**):

1. Select an active on-pitch player from the first dropdown (showing position, last name, and current stamina percentage).
2. Select an unused substitute from the second dropdown (showing position, last name, and **OVR**).
3. Click **Make Substitution** to bring the player onto the pitch immediately and log the change in Live Commentary.

### 4.4 Live Commentary, Half-Time & Post-Match Settlement

* **Live Commentary:** The newest events always appear at the top with the match minute, description, and color-coded accent strip (goals, cards, saves, fouls, substitutions), paired with stadium ambience and whistle audio cues.
* **Automatic Half-Time Pause (45'):** Simulation pauses automatically at Half-Time so you can review first-half stats, tweak tactics, or make substitutions before clicking **Start 2nd Half**.
* **Full-Time & Settlement:** After 90 minutes (+ added time), the engine calculates deterministic, objective match ratings (substitutes entering at minute 80 or later remain unrated unless they record a goal, assist, or red card), updates league standings, records gate receipts, sends a post-match Inbox report, and runs Board evaluation. Click **Finish Match ->** to return to the Dashboard.

---

## Chapter 5: Transfer Market & Scouting

The **Transfers** (*Transfer Hub & Scouting*) screen is your command center for player recruitment, talent scouting, and contract negotiations. The top bar displays your remaining **Transfer Budget**, available weekly wage headroom (**Avail. Wage**), transfer window status (**OPEN** or **CLOSED**), and three tabs: **Market**, **Shortlist**, and **Offers**.

### 5.1 Browsing & Scouting Players (Market & Shortlist)

The **Market** tab lists available players across the game world, while **Shortlist** tracks players you have bookmarked. Use the top filter bar to narrow results by **Position**, **Market Status** (All, *Transfer Listed*, *Free Agent*), **Age**, **Sort Mode**, and **Search Box** (player name, position, or club). Click **Reset** to clear all filters.

Quick action buttons along the bottom bar:
* **Player Profile:** Opens the selected player's full profile (also accessible via double-click).
* **Scout Player:** Immediately lifts Fog-of-War for an express fee of **$2,500** from club cash, revealing exact OVR, POT, 13 attributes, and Fit Score. *(Automated weekly scouting assignments remain free within your scout's weekly capacity of 2–6 players.)*
* **Add Shortlist / Unshortlist:** Adds or removes the player from the **Shortlist** tab.
* **Make Offer:** Opens the **Transfer Offer** negotiation modal.

### 5.2 Submitting Transfer Offers & Signing Free Agents

* **Contracted Players:** Offers can only be submitted while a **transfer window is open** (July–August & January) and require both a transfer fee and weekly wage agreement.
* **Free Agents:** Can be signed **at any time**, even when the transfer window is closed, for a `$0` transfer fee by agreeing on weekly wages and contract length. Elite Free Agents whose OVR far exceeds your club's reputation (OVR > Reputation + 22) will only join if offered a premium wage (at least **1.35×** their standard demand).
* **Squad Cap & Negotiation Cooldown:** Signings are blocked if your squad is full (**32 players**). After a club or player rejects your offer, a **7-day cooldown** applies—you cannot resubmit the same or lower offer during that window unless you improve the fee or wage by at least **+5%**.

The **Transfer Offer** modal consists of four sections:
1. **Header & Budget Strip:** Player photo, position badge, player info, selling club crest (hidden for Free Agents), remaining budgets, and window status.
2. **Transfer Fee Offer *(contracted players)*:** Estimated club valuation, fee input field, and quick **`-10%`**, **`Match`**, **`+10%`** buttons.
3. **Weekly Wage & Contract:** Estimated wage demand, weekly wage input (minimum **`$250/wk`**), quick **`-10%`**, **`Match`**, **`+10%`** buttons, and contract duration (**1 Year** to **5 Years**).
4. **Negotiation Preview (Live Feedback):**
   * **Financial Check:** Ensures the fee does not exceed *Transfer Budget* or *Cash Balance*, and the wage fits within remaining *Wage Budget*.
   * **Club Reaction:** **105%+** is very likely to be accepted, **92%–104%** is competitive/negotiable, and below **92%** is likely to be rejected.
   * **Player Reaction:** **100%+** is satisfied, **90%–99%** is hesitant, and below **90%** is unlikely to accept.

Press **`Enter`** to submit a valid offer, or **`Esc`** to cancel.

### 5.3 Managing Incoming & Outgoing Offers (Offers Tab)

To sell players from your squad, open their profile and click **Transfer List** to attract AI club bids during open windows. Incoming bids generate an **Inbox** notification and can be managed in the **Offers** tab. Unanswered pending offers automatically expire after **10 days** or when the transfer window closes.

| Button | Function |
| :--- | :--- |
| **Player Profile** | Review the profile of the player involved in the offer. |
| **Accept Bid** | Accept an incoming offer while the window is open (blocked if squad size would fall below **15 players**). |
| **Reject Bid** | Decline an incoming offer and keep the player. |
| **Withdraw Bid** | Cancel an outgoing offer you previously submitted. |

### 5.4 Practical Transfer Tips

> * **Prioritize Scouting on Key Targets:** Because manual express scouting deducts **$2,500** per player, filter candidates first before scouting them individually.
> * **Protect Wage Headroom:** Even with a large transfer budget, deals will be blocked if you lack weekly wage budget headroom.
> * **Use Free Agents Outside Windows:** Sign Free Agents to cover injury crises when the main transfer window is closed.

---

## Chapter 6: Training, Finances & Board Confidence

Long-term club success is managed through two sidebar screens: **Training** and **Finance & Board**.

### 6.1 Managing the Training Schedule (Training Menu)

Training sessions are processed every Monday:

* **Training Focus & Intensity:** Choose your weekly focus (*Physical*, *Attacking*, *Defending*, *Tactics*, or *Rest & Recovery*) and intensity (*Light*, *Medium*, or *High*). When **Rest & Recovery** is selected, intensity is automatically locked to **Light** (minimal injury risk, optimal condition recovery, and attribute growth scaled to 25%).
* **Potential Ceiling (Potential Cap):** Young players continue developing while below their potential. Established players (age **23 and older**) whose OVR has reached their **POT** ceiling no longer gain weekly attribute increases (their *Growth* column displays `0.00`).
* **Facility Upgrades:**

| Facility | Long-Term Club Impact |
| :--- | :--- |
| **Training Facility** | Accelerates player attribute growth from weekly training sessions. |
| **Medical Facility** | Reduces training/match injury risk and speeds up injury rehabilitation. |
| **Youth Facility** | Improves the quality and potential of annual youth academy graduates. |

> **Upkeep Note:** Each facility level (Levels 1 to 5) increases weekly maintenance costs (*Facility Upkeep*), so ensure your club's recurring income can sustain higher tiers.

### 6.2 Managing Club Finances (Finance & Board Menu)

Your club operates across three financial pockets:
* **Cash Balance:** Total cash on hand (increased by weekly sponsorship, home matchday gate receipts, league prize money, TV payouts, and player sales; reduced by weekly wages, facility upkeep, transfer fees, express scouting, and facility upgrades).
* **Transfer Budget:** Dedicated allowance for paying transfer fees.
* **Wage Budget:** Maximum weekly payroll limit across all players and staff compared against actual *Weekly Wages*.

**Operational Reserve & Deficit Rules:**
* **15% Operational Reserve:** The Board retains **15%** of your cash balance as an operational safety buffer. Shifting funds from *Wage Budget* to *Transfer Budget* cannot exceed spendable cash (**85% of Cash Balance**) and cannot reduce *Wage Budget* below your active weekly payroll.
* **Deficit Penalties:** Dropping below `$0` cash immediately incurs a **-4%** Board Confidence penalty, followed by ongoing weekly penalties if debt worsens (**-1%/week** below **-$100,000**, and **-2%/week** below **-$500,000**).

### 6.3 Board Relations (Confidence, Requests & Ultimatums)

* **Monthly Board Review:** On the 1st of every month, the Board evaluates your league standing against your target, recent form, and financial health, sending a summary to your **Inbox**.
* **Board Status Thresholds:**
  * **Secure:** Confidence $\ge 50\%$.
  * **Under Pressure (Warning):** Confidence below **50%**.
  * **Ultimatum:** Confidence drops to **35%** or lower—you must earn a target points total over the next 5 league matches to keep your job.
  * **Sacked (Contract Terminated):** Occurs if you fail an active Ultimatum, drop to **18%** confidence or lower instantaneously, or finish the season at **22%** confidence or below (or suffer relegation well below expectations).
* **Boardroom Requests:**
  * **Extra Transfer / Wage Budget:** Requires at least **78%** Board Confidence (preventing day-one requests before proving results), enforces a **90-day cooldown**, and is disabled during an **Ultimatum**.
  * **More Time:** Available only during an active **Ultimatum** (requires Manager Reputation $\ge 55$), limited to **1 request** per 60 days to add 2 matches to the ultimatum window at the cost of **-2%** confidence.

### 6.4 Season Rollover

Once all fixtures in a season are completed, advance the calendar to **July 1** to trigger **Season Rollover**, which automatically processes:
* Archiving final standings to **History** and the **Hall of Champions**, plus paying out league prize money and TV rights revenue.
* Promotion and relegation across league tiers—**promoted** clubs receive a **+25%** squad wage adjustment, while **relegated** clubs undergo a **-35%** squad wage reduction.
* Annual youth academy intake (**4–6 prospects** per club within squad caps), player aging, contract expiries, and senior retirements.
* Recalculating club budgets and Board targets, and generating a freshly shuffled fixture schedule for the new season.

---

## Chapter 7: Using the Database & Asset Editor

**MatchDay Mind 2D** includes a built-in **Database & Asset Editor** (*Data & Assets*) to edit club/player records and upload custom club crests and player portraits directly inside the game.

### 7.1 Opening the Data & Assets Editor

1. **Before Starting a Career (Career Setup):** On the **New Career** tab, click **Data & Assets** in the bottom bar. Changes immediately refresh the club list and Club Dossier.
2. **During an Active Career (Main Screen):** Click **Data & Assets (`Ctrl+E`)** at the bottom of the sidebar or press **`Ctrl+E`** on your keyboard.

> **Note:** The button and **`Ctrl+E`** shortcut are temporarily locked during a **Live 2D Matchday**.

### 7.2 Managing Club Data & Crests

* **Club CRUD:** Edit full names, 3-letter Short Names, stadiums, capacities, reputations, Board targets, and budgets, or add/delete clubs.
* **Upload & Overwrite Crests:** Select any **PNG** or **JPG** image from your computer. The editor converts and saves it as a PNG into `asset\graphics\crests\` and refreshes the image cache immediately.
* **Delete Custom Crest:** Removing a custom crest restores the default club-initials badge based on the club's Short Name.

### 7.3 Managing Player Data & Portraits

* **Player CRUD:** Edit biographical details, shirt numbers, positions, contracts, market values, wages, and all 13 core attributes, or add/delete players.
* **Upload & Delete Portraits:** Upload **PNG** or **JPG** portraits, automatically stored in `asset\graphics\players\` and displayed immediately without restarting the game.

### 7.4 Where Custom Logos & Portraits Appear

| Asset Type | In-Game Display Locations |
| :--- | :--- |
| **Club Crest** | Top Bar (your club), Dashboard *Next Fixture* card (upcoming opponent), Mini & Full League Tables, Career Setup club list & Club Dossier, Player Profile contract card, Transfer Offer header, and Live 2D Matchday scoreboard. |
| **Player Portrait** | Player Profile header (with position-colored border) and Transfer Offer negotiation header. |

### 7.5 Best Practices

* **Save Your Career (`Ctrl+S`):** Remember to press **`Ctrl+S`** after editing data during an active career so changes persist in your `.db` file.
* **Use Square Images (1:1):** Recommended resolution is 128×128 to 256×256 pixels (transparent PNG for club crests).
* **Back Up Databases:** Create a backup copy of your database file before performing bulk edits.

---

## Appendices

### Appendix A: Keyboard Shortcuts & Quick Interactions

#### Keyboard Shortcuts

| Shortcut | Active Context | Function |
| :--- | :--- | :--- |
| **`Space`** | Main Screen | Triggers **Continue ->** / **Play Matchday ->** *(disabled while typing in search boxes/dropdowns or during live matches)*. |
| **`Ctrl + S`** | Main Screen | Saves current career progress (**Save Career**) *(locked during Matchday)*. |
| **`Ctrl + E`** | Main Screen | Opens **Data & Assets Editor** *(locked during Matchday)*. |
| **`Enter`** | *Career Setup*, *Transfer Offer* | Executes the primary action (**Start Career**, **Load Career**, or **Submit Offer**) when inputs are valid. |
| **`Esc`** | Modal Dialogs (*Career Setup*, *Player Profile*, *Transfer Offer*) | Closes or cancels the currently open dialog. |

#### Handy Mouse Interactions
* **Double-Click Player Row:** Opens **Player Profile** from Squad, Tactics, or Transfers.
* **Double-Click Club / Save Row:** Immediately starts or loads a career in Career Setup.
* **Right-Click Tactical Node / Bench Card:** Clears that player from the pitch slot or bench.
* **Click Player Icon on 2D Pitch (Live Matchday):** Opens **Player Profile** and automatically pauses the match.

---

### Appendix B: Glossary of Terms & Abbreviations

| Term / Abbreviation | Definition |
| :--- | :--- |
| **OVR** (*Overall*) | Player's current overall ability rating (1–99 scale). |
| **Eff OVR** (*Effective OVR*) | Player's effective rating after applying positional suitability for their assigned tactical slot. |
| **POT** (*Potential*) | Maximum future ability ceiling a player can develop toward (1–99 scale). |
| **GK / DEF / MID / FWD** | The four main playing sectors: Goalkeeper, Defender, Midfielder, and Forward. |
| **Condition** | Player fitness/stamina (0–100%). Below 65% physical output drops; below 55% injury risk spikes; below 45% is critical. |
| **Sharpness** | Match readiness built through match minutes and training sessions. |
| **Morale** | Player confidence (0–100), influencing match performance consistency. |
| **Fog-of-War** | System that masks exact attributes of external players until they are scouted. |
| **Fit Score** | Recruitment suitability score calculated in a full scout report. |
| **Free Agent** | Unattached player who can be signed anytime for a `$0` transfer fee, even outside transfer windows. |
| **Transfer Listed** | Status marking a player as available for sale to attract AI club bids. |
| **Operational Reserve** | The **15%** cash buffer held back by the Board to protect club solvency. |
| **REP** (*Reputation*) | Club reputation rating (0–99 scale), influencing transfer appeal and stadium attendance. |
| **MD** (*Matchday*) | Matchweek number in the league calendar. |
| **P / W / D / L** | League table columns: Played, Won, Drawn, Lost. |
| **GF / GA / GD / PTS** | Goals For, Goals Against, Goal Difference, and Points. |
| **Board Confidence** | Percentage rating (0–100%) reflecting the Board's trust in your management. |
| **Season Rollover** | Annual July 1 transition handling promotion/relegation, wage adjustments, academy intake, history archiving, and new shuffled schedules. |

---

### Appendix C: Image Asset Specifications & Directory Structure

#### Key Directories
* **Club Crests:** `asset\graphics\crests\`
* **Player Portraits:** `asset\graphics\players\`
* **Career Save Files:** `asset\data\saves\` (supports `.db` and `.sqlite`)

#### Image Format & Size Guidelines
* **Input Formats:** **PNG** or **JPG** via **Data & Assets (`Ctrl+E`)**; automatically converted and saved as PNG.
* **Recommended Aspect Ratio & Size:** Square (**1:1**), **128×128** to **256×256 pixels** (transparent PNG recommended for club crests).
* **In-Game Render Sizes:**
  * *Club Crests:* `18×18` px (Mini Table), `24×24` px (Full Table & Club Lists), `44×44` px (Top Bar & Player Profile), `48×48` px (Transfer Offer), `52×52` px (Career Setup & Matchday Scoreboard), and `84×84` px (Dashboard Next Fixture).
  * *Player Portraits:* `56×56` px (Transfer Offer) and `60×60` px (Player Profile).
* **Fallback Graphics:** If an image file is missing or deleted, the game automatically draws a club-initials badge (from Short Name) or default portrait frame.

---

### Appendix D: Troubleshooting Guide

| Issue Encountered | Possible Cause & Solution |
| :--- | :--- |
| ***Master Database Error* on startup** | The master database file is missing from the configured path or locked by an external tool (such as DB Browser for SQLite). Close external database tools and verify the master file exists. |
| ***Submit Offer* is disabled or immediately rejected** | Check five items: (1) the transfer window is closed—only Free Agents can be signed, (2) your squad is full (**32 players**), (3) a previous offer was rejected within the last **7 days**—raise the offer by at least **+5%** or wait out the cooldown, (4) weekly wage is below the **`$250/wk`** minimum, or (5) the fee/wage exceeds Transfer Budget, Cash Balance, or Wage Budget headroom. |
| ***Scout Player* fails to reveal attributes** | Manual express scouting costs **$2,500** from club cash. Ensure your Cash Balance is sufficient or wait for weekly automated scouting assignments. |
| **Shift-to-Transfer-Budget buttons are disabled** | Increasing Transfer Budget is capped by the **15%** Operational Reserve and requires keeping Wage Budget above your active weekly payroll. |
| **Board Request is declined or disabled** | Budget requests require at least **78%** Board Confidence, have a **90-day cooldown**, and are disabled during an **Ultimatum**. *More Time* can only be requested once per 60 days during an Ultimatum. |
| **Training Intensity dropdown is locked to *Light*** | Expected behavior when Training Focus is set to **Rest & Recovery**. Change the focus first to select *Medium* or *High* intensity. |
| **`Space` key does not advance the calendar** | Make sure focus is not inside a search box (*Edit*) or dropdown (*ComboBox*), and that you are not currently in a Live Matchday. |
| **Sidebar, Save, and Data & Assets buttons are disabled** | Normal behavior during an active Live 2D Matchday. Finish the match to Full Time and click **Finish Match ->** to unlock navigation. |
| **Save file does not appear in *Load Career*** | Verify the file is inside the active saves folder with a `.db` or `.sqlite` extension, then click **Refresh**. |
| **Club crest or player photo did not update** | Upload changes through **Data & Assets (`Ctrl+E`)** so the asset cache refreshes automatically, and confirm the source file is a valid PNG/JPG. |
| **Some UI elements appear cramped or clipped** | The application is designed for a minimum window size of **`1120 × 680`** pixels; resize the window or maximize it. |
