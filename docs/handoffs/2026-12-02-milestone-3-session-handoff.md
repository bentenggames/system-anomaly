# System Anomaly — Development Handoff Report: Milestone 3 (session handoff)

**Date:** 2026-12-02
**Author:** Claude Code (lead developer)
**Audience:** the game director and their game design advisor, who has no access to the repository

This report supersedes `2026-12-02-milestone-3.md`. It adds:
- the browser audio fix;
- upgrade descriptions in the Train panel;
- the session-continuity documents (`PROJECT_STATUS.md`, `docs/DECISIONS.md`).

No gameplay features were added after the audio fix.

## About the game (context for the advisor)

*System Anomaly* (working title) is an original single-player, top-down 2D fantasy action RPG for desktop browsers and PC, built in Godot 4.7.2 with typed GDScript. The player controls a mage who:
- moves with WASD;
- dashes with Space;
- fires **Magic Bolt** automatically at the nearest enemy;
- casts **Arcane Burst**, an aimed area blast, with Q.

Combat is survivors-style: real-time hordes, automatic attacks, and fights won by surviving a timer. Between fights the player picks temporary upgrades. Expeditions follow a branching, Slay-the-Spire-style map and end at a boss. The long-term design adds a persistent character that grows across expeditions.

All art is placeholder shapes, and all audio is generated in code.

**Status words used in this report:**

| Word | Meaning |
|---|---|
| Implemented | The code exists in the stated commit |
| Tested | An automated test or scripted check exercised it, and it passed |
| Deployed | It is in the published browser build, and the build stamp was verified |
| Human-playtested | The director played it and reported back |

**Nothing in Milestone 3 has been human-playtested yet.**

---

## 1. Project Status

| Item | Value |
|---|---|
| Current milestone | **Milestone 3: town, branching dungeon map, risk/reward and extraction, audio.** Implemented, tested and deployed. **Not human-playtested. Not merged.** |
| Current Git branch | `claude/milestone-3` (branched from `main` at `cf6390a`) |
| Stable branch | `main`, which holds Milestones 1 and 2 |
| Latest playable development build | https://bentenggames.github.io/system-anomaly/branches/claude-milestone-3/ |
| Stable production build | https://bentenggames.github.io/system-anomaly/ |

**Milestone 3 commits on `claude/milestone-3` (oldest first):**

| Commit | Description |
|---|---|
| `b3d1bc4` | Milestone 3 core: branching map, town, rooms, extraction, saves, audio |
| `b6562bf` | Expedition bot metrics, tools for the map flow, map polish |
| `202589b` | Fights seeded by their map room, merchant shows upgrade descriptions, browser tests for the town flow, README and CLAUDE.md updates |
| `05fe94e` | DEVLOG: Milestone 3 entry, balance evaluation and proposals |
| `581ae85`, `cd023b3` | Documentation only: first Milestone 3 handoff report, `HANDOFF_TEMPLATE.md`, the handoff protocol in `CLAUDE.md` |
| `6a87a9a` | **Fix: silent audio in the browser build** (switched the web build to stream playback); the smoke test now measures real audio output; the Train panel and random upgrade results show descriptions. **This is the latest game code** |
| `b69782c` | Documentation only: short handoff report for the audio fix |
| (this report's commit) | Documentation only: `PROJECT_STATUS.md`, `docs/DECISIONS.md`, `CLAUDE.md` permanent decisions, template update, DEVLOG entry, this report |

In total, Milestone 3 changes 83 files (+4,021 / −556 lines) relative to `main`, before this report.

**Pull requests and merges:**

| Pull request | Content | Status |
|---|---|---|
| #1 | Milestone 1 | Merged into `main` (merge commit `16a10f8`) |
| #2 | Milestone 2 | Merged into `main` (merge commit `cf6390a`) after the full check suite passed. Done at the start of this milestone, on the director's instruction |
| — | Milestone 3 | **No pull request yet.** The director said not to merge Milestone 3 until they approve it |

---

## 2. Implemented Features

All features below are implemented, covered by automated tests, and deployed in the dev build (stamp `6a87a9a`), unless a row says otherwise. None have been human-playtested.

### 2.1 Town hub: "Emberwatch" (new)
- **Player view:** the game now opens in a town menu, which replaces Milestone 1's "click to start" screen. It has five tabs:

  | Tab | Contents |
  |---|---|
  | Enter a dungeon | Rank F, Goblin Caverns, can be entered with the button or the Enter key. Ranks E, D, C, B, A and S are listed as "Sealed — not yet discovered" (placeholders for future dungeons) |
  | Character | Banked XP and gold, plus statistics (expeditions, victories, extractions, defeats). States that levels and the talent arrive in Milestone 4 |
  | Inventory | Placeholder ("Your satchel is empty…"), showing banked gold |
  | Expedition history | The last 30 expeditions: outcome, floor reached, rewards earned and banked |
  | Settings | Master, music and sound-effect volume sliders, saved immediately |
- **Technical:** the town is a code-built UI (`TownScreen`). It shows "Start a fresh save" only when the save file is damaged and has no valid backup.

### 2.2 Seeded branching dungeon map (new)
- **Player view:**
  - The map has 6 floors of 2–4 rooms each, then the boss. The map climbs upward.
  - Lines show which rooms connect. Only rooms connected to your current room can be chosen; they pulse.
  - Visited rooms and your current position are marked.
  - Hovering a room shows a preview, for example "FIGHT — Goblin Warren, 45 s · Goblins, Reward: choose 1 of 3 upgrades, 14–22 gold".
  - Choose by clicking or with keys 1–4 (counted left to right).
  - A side panel shows health, gold, XP and current upgrades.
- **Rules (every generated map):**
  - Edges only go upward and never cross. Every room is reachable from the start, and every room leads to the boss: no dead ends.
  - Every route contains at least 3 fights.
  - Floor 1 is always fights.
  - Floor 4 contains exactly one exit tunnel.
  - Floor 6 (the last before the boss) is rest stops plus one exit tunnel.
  - Other rooms are drawn by weight: fight 50, elite 14, mystery 16, treasure 9, merchant 9. Elites and merchants can appear from floor 3 (at most 2 merchants per map); treasure from floor 2.
  - Fights get harder with depth: floor 1 uses Goblin Warren; deeper floors draw from Archer Nest, Brute Den and War Camp.
- **Technical:**
  - The map is a seeded directed acyclic graph. Each floor is linked to the next by a "monotone lattice path" plus optional non-crossing extra branches (branch chance 0.55).
  - The same seed and generator version (currently 1) always give the same map. Generation retries with a deterministic derived seed if a rule check fails.
  - Every room gets its own seed, so fight spawns, offers, events, treasure and merchant stock are fixed per room. Rewards can never be rerolled by revisiting a screen.
  - All rules are data (`MapConfig`).
  - **Measured on 300 generated maps:** about 25 distinct routes per map, 1.66 options per decision on average, and 55% of decisions with only one option. The 55% includes the final step into the boss, which is always forced.

### 2.3 Room types (new, except fights)

| Room | Player view | Values |
|---|---|---|
| **Fight** (X) | Survive a timed horde fight, then choose 1 of 3 upgrades | 45–60 s; 14–22 gold; heals 10% of max health after the win (was 20% in Milestone 2) |
| **Elite** (horned) | A harder fight: *Captain's Guard* (goblins, archers, brutes and a new **Goblin Captain**) or *Brute Pack* (goblins, up to 5 brutes, archers) | 45 s; 38–50 gold; rarer offers: common/uncommon/rare weights 25/45/30 instead of 60/30/12 |
| **Treasure** (chest) | Open it | 25–40 gold, plus a random upgrade (none if every upgrade is maxed) |
| **Mystery** (?) | A short event with 2–3 choices (see 3.4) | Gold, health and upgrade outcomes; a health cost never kills (stops at 1 HP) |
| **Merchant** ($) | Buy up to 3 offered upgrades, or a healing draught. Shows each upgrade's description and the level it would reach | Upgrades: 35 (common), 55 (uncommon), 85 (rare) gold. Draught: 30 gold for +30% health |
| **Rest** (tent) | Choose one: **Rest** heals 35% of max health, or **Train** improves an upgrade you own by one level (a random new upgrade if you own none). The Train panel lists what each level of each upgrade adds | — |
| **Exit** (^) | Leave the dungeon with everything, or press on | Banks 100% of carried XP and gold |
| **Boss** (crown) | The Goblin King, unchanged from Milestone 2 | 100 gold on victory |

### 2.4 Ending an expedition: settlement (new)
- **Player view:** a summary screen shows fights won, enemies slain, time, XP and gold earned and banked, and the upgrades left behind. Then you return to town.

  | Outcome | XP banked | Gold banked | Upgrades |
  |---|---|---|---|
  | Boss victory | 100% | 100% | Lost |
  | Extraction at an exit | 100% | 100% | Lost |
  | Death | 25%, rounded down | 0% | Lost |
  | Abandon (from the pause menu) | Treated as death | Treated as death | Lost |

  Upgrades always reset when an expedition ends.
- **Technical:** each expedition has a unique run ID. Settlement records the ID and refuses to settle the same run twice, so rewards cannot be doubled. Settlement and the save write happen together.
- **Not yet used:** banked XP and gold have no use until Milestone 4 adds levels and the shop.

### 2.5 Minimal save system (new)
- **Player view:** banked XP and gold, statistics, history and volume settings persist after closing and reopening, on desktop and in the browser.
- **What is saved:** one versioned JSON file (schema version 1), `user://system_anomaly_save.json`. It is written when an expedition settles and when a setting changes. In the browser it lives in the site's IndexedDB storage.
- **Safety:**
  - Writes go to a temp file first, then replace the save. The previous valid save is kept as `.bak`.
  - Loaded values are type-, range- and version-checked.
  - A corrupt save falls back to the backup.
  - If there is no valid backup, the game refuses to write, tells the player, and offers "Start a fresh save", which keeps the damaged file as `.corrupt`. The game never silently overwrites a damaged save.
- **Deferred:** an expedition in progress is **not saved**. Closing the game mid-expedition discards it: nothing is banked and it is not added to history. `CLAUDE.md` schedules resume for Milestone 4. A field (`active_run`) is reserved for it.

### 2.6 Audio (new)
- **Player view:** sound effects for:
  - player actions: Magic Bolt, Arcane Burst, dash, player hurt, XP pickup, upgrade pick;
  - enemies: hit, death, enemy attack telegraph;
  - the boss: charge, volley, slam, summon, and phase-change roar;
  - rooms and outcomes: treasure, coins, healing, victory, defeat;
  - menu clicks.

  An 8-bar background music loop plays (A minor, 112 BPM). Volumes are adjustable in town settings: defaults are master 80%, music 60%, SFX 80%. In browsers, sound starts after the first click or key press, because browsers block autoplay.
- **Technical:**
  - A global audio manager with Master, Music and SFX buses.
  - All 20 sounds and the music are synthesized in code at startup. There are no audio files, no downloads and no third-party assets.
  - Each sound has a voice limit, a minimum retrigger interval, random pitch variation and a mix volume, so hordes don't produce a wall of noise.
  - Music is generated a few milliseconds per frame, so it never causes a hitch.
  - **Web builds use Godot's stream playback mode**, where Godot mixes all audio as on desktop.
    - **Problem:** the director reported "there is no sound". Godot 4.7's web default, sample playback, triggered every sound but produced total silence: measured output peak 0.
    - **After the fix:** measured peaks are about 0.06 for town music, 0.08 in fights and 0.36 for Arcane Burst (0–1 scale).
    - **Frame rate:** no measurable cost (War Camp 37 → 34 FPS vs 36 → 33 before).

### 2.7 Changes to existing functionality
- Post-fight healing went from 20% to **10%**, as the director instructed for Milestone 3.
- The fixed 4-room expedition from Milestone 2 is **replaced** by the map. The four Milestone 2 rooms are reused as the fight pool.
- The **R key restart is removed**. A new run starts from town. The pause menu offers "Abandon expedition", which counts as a defeat.
- The Milestone 2 result screen is replaced by the settlement screen.
- The HUD shows "FLOOR n/7 · room name", or "BOSS · name", plus carried gold.
- The reward screen title is "FIGHT WON" or "ELITE DEFEATED", and it shows gold gained.
- Fights are now **seeded by their map room**: the same expedition seed replays the same spawns and boss pattern rolls. Before this change, each fight used a fresh random seed.
- Number keys 1–5 now choose options on every menu panel.
- **Upgrade descriptions everywhere an upgrade is granted or improved** (director request): reward cards (already), merchant, treasure, the Train panel and its result, and random upgrades from Train, the Goblin Shrine and the Wandering Tinker.

### 2.8 Deferred (by design, not yet implemented)
- Saving and resuming an expedition in progress (Milestone 4).
- Character levels, the "Adventurer's Instinct" talent, equipment, the town shop, and any use of banked XP or gold (Milestone 4).
- Dungeon ranks E–S (placeholders only).
- Input remapping and other settings beyond volume.

Advanced equipment, skill evolution, hidden classes, bloodlines and unique talents are intentionally **not** implemented, as instructed.

---

## 3. Gameplay and Balance

### 3.1 New mechanics
Route choice on a map, elites with better rewards, treasure, mystery events, the merchant economy, rest-or-train choices, voluntary extraction, and settlement with banked rewards.

### 3.2 Player and abilities (unchanged since Milestone 1)
- **Player:** 100 HP; 200 px/s movement.
- **Dash:** 0.25 s of invulnerability; 3 s cooldown.
- **Magic Bolt:** 10 damage, one shot every 0.8 s, 420 px range.
- **Arcane Burst:** 40 damage, 90 px radius, 8 s cooldown, 320 px cast range.

### 3.3 Enemies

| Enemy | HP | Speed | Contact damage | XP | Notes |
|---|---|---|---|---|---|
| Goblin (chaser) | 20 | 95 | 10 | 2 | Unchanged |
| Goblin Archer | 18 | 85 | 6 | 3 | Keeps distance; aim line locks 0.35 s before firing. Unchanged |
| Goblin Brute | 90 | 62 | 15 (charge 26) | 8 | Telegraphed charge lane; dazed 1.5 s after (2.4 s after hitting a wall), taking +50% damage. Unchanged |
| **Goblin Captain** (new, elite only) | 220 | 70 | 18 | 20 | Uses the brute's charge behaviour with captain stats; at most 1 alive |
| Goblin King (boss) | 1,100 | 80 | 15 | 50 | Unchanged |

The Goblin King has 4 telegraphed attacks:
- **Royal Charge:** a lane that locks before he charges.
- **Radial Volley:** 20 projectiles with a green-marked safe gap.
- **Ground Slam:** 3 zones, 5 in phase 2, always leaving an escape lane.
- **Summon:** adds, capped at 8.

Every attack is followed by a vulnerable recovery (+50% damage taken). Phase 2 starts at 50% health with a one-time roar: attacks speed up (0.8× timings), and he gains a double charge and a double volley. He has no invulnerable phases.

### 3.4 Encounters

| Encounter | Duration | Enemy cap (start → end) | Spawn interval (start → end) | Spawn mix |
|---|---|---|---|---|
| Goblin Warren | 45 s | 8 → 30 | 1.4 → 0.7 s | Goblins |
| Archer Nest | 50 s | 10 → 32 | 1.4 → 0.65 s | Goblins, up to 5 archers |
| Brute Den | 55 s | 10 → 34 | 1.4 → 0.65 s | Goblins, up to 3 brutes, up to 3 archers |
| War Camp | 60 s | 12 → 40 | 1.3 → 0.55 s | Goblins, up to 5 archers, up to 3 brutes |
| **Elite: Captain's Guard** (new) | 45 s | 12 → 36 | 1.2 → 0.55 s | Goblins, up to 7 archers, 1 Captain, up to 2 brutes |
| **Elite: Brute Pack** (new) | 45 s | 12 → 34 | 1.2 → 0.55 s | Goblins, up to 5 brutes, up to 3 archers |
| Throne of the Goblin King | Until a kill or death | No ordinary spawns | — | Arena 1300×850 |

### 3.5 Upgrades (15). All values carry over unchanged from the approved Milestone 2 balance pass

| Upgrade | Rarity | Max stacks | Effect per stack |
|---|---|---|---|
| Sharpened Focus | Common | 5 | +25% bolt damage |
| Quickcast | Common | 5 | +15% attack speed |
| Fleet Footed | Common | 3 | +15% movement speed (capped at 320 px/s) |
| Heavy Bolts | Common | 3 | +15% bolt damage, +40% knockback |
| Vitality | Common | 3 | +25 max HP and heal 25 |
| Piercing Bolts | Uncommon | 3 | +1 pierce, +10% damage |
| Swift Step | Uncommon | 2 | −25% dash cooldown (floor 50%) |
| Arcane Mastery | Uncommon | 3 | −20% Burst cooldown (floor 50%), +15% Burst damage |
| Ignite | Uncommon | 3 | Burn: 4 damage/s for 3 s; refreshes |
| Venom | Uncommon | 3 | Poison stacks (max 5): 1.5 damage/s each for 4 s |
| Bloodthirst | Uncommon | 2 | Heal 1 HP per 4 kills (fractional healing accumulates) |
| Split Bolt | Rare | 2 | +1 bolt that seeks the next-nearest enemy; a lone target takes every bolt |
| Arc Chain | Rare | 2 | Hits arc to 1 more enemy for 80% damage, 180 px |
| Volatile Bolts | Rare | 2 | Kills explode for 20 damage, 70 px; no chain reactions |
| Shockwave Dash | Rare | 2 | Dash releases 40 damage plus knockback, 100 px |

Offers come in sets of 3 distinct upgrades, weighted 60/30/12 (common/uncommon/rare); elites use 25/45/30. Maxed upgrades are never offered.

### 3.6 Mystery events (new)

| Event | Options |
|---|---|
| Goblin Shrine | Pray: −15 health, gain an upgrade leaning rare. Pocket the trinkets: +30 gold. Leave it alone |
| Abandoned Pack | Search thoroughly: 60% chance of +45 gold, otherwise −12 health. Take what's on top: +15 gold |
| Glowing Mushrooms | Eat one: 65% chance to heal 30%, otherwise −10 health. Leave them |
| Wandering Tinker | Pay 30 gold: a random upgrade. Decline |
| Goblin Dice | Bet 20 gold: 50% chance to win 50 gold. Walk away |

### 3.7 Previous vs updated values

| Value | Milestone 2 | Milestone 3 | Reason |
|---|---|---|---|
| Heal after a won fight | 20% | **10%** | Director instruction; rest stops now provide healing |
| Expedition structure | 4 fixed rooms, then the boss | 6 floors on a branching map, then the boss (3–6 fights per route) | Milestone 3 scope |
| Rewards | Upgrade only | Upgrade plus gold; elites, treasure, merchant, events | Milestone 3 scope (risk/reward) |
| Run end | Result screen; nothing kept | Settlement: banking rules in 2.4 | `CLAUDE.md` settlement rules |
| Fight randomness | New random seed per fight | Seed from the map room | Reproducibility, and needed by Milestone 4 resume |
| Upgrades, enemies, boss, player | — | Unchanged | Approved Milestone 2 baseline preserved |

### 3.8 Reasons for significant balance decisions
- **Elites reward more:** rarer offers and about 2.5× the gold make choosing an elite a real gamble. The bot shows elites cost about 6–9 more health than a normal fight (see 5.3).
- **Rest heals 35%:** enough to recover from a bad fight (about +40 HP on average for the bot), but it competes with training.
- **Merchant prices (35/55/85; draught 30):** a typical run carries about 100–190 gold, so 1–3 purchases per visit.
- **Exits on floors 4 and 6:** floor 5 is the hardest regular fight tier. An exit right before it makes extraction a meaningful decision. The bot confirms floor 5 is where most deaths happen.
- **No upgrade values were changed.** The director asked that strong combinations be allowed to feel powerful, and that changes be proposed, not applied.

---

## 4. Technical Architecture

### 4.1 New systems
- **Map:** room data, map graph, and the seeded, versioned generator.
- **Run:** one expedition's state (route, health, upgrades, gold, XP, log); rules for every non-fight room; settlement.
- **Persistence:** versioned save data with validation; a save service with the temp-file, rename and backup scheme.
- **Audio:** the audio manager (global service), the sound synthesizer, the music builder, and a one-line helper that game code calls.
- **UI:** town screen, map screen and map view, and a generic choice panel used by all rooms and the settlement screen.
- **Data:**
  - new data types: map configuration, mystery event, event option;
  - new data files: the Goblin Captain, 2 elite encounters, 5 events;
  - the Goblin Caverns expedition file now holds every economy and map number.

### 4.2 Significant modifications
- **Game flow controller:** rewritten as a screen state machine (town → map → fight → reward → room panel → settlement), owning save handling and input routing.
- **Encounter:** accepts a seed from the map room.
- **Enemies, abilities and player:** now trigger sound effects.
- **Bot playtester:** plays whole expeditions with route policies and reports the metrics in 5.3.
- **Browser smoke test and browser performance tool:** updated for the town flow.

### 4.3 Dependencies and tools
- **Engine and runtime dependencies:** Godot 4.7.2 only, with the GL Compatibility renderer and a single-threaded Web export. No other runtime dependencies, plugins or paid assets.
- **Development tools (all in the repository):**
  - Godot installer script;
  - headless test runner;
  - bot playtester;
  - native performance probe;
  - screenshot capture;
  - browser smoke test and browser performance soak (Node + Playwright + headless Chromium; development only);
  - CI workflow that tests, exports and publishes to GitHub Pages.

### 4.4 Decisions that affect future development
- **Map generator version 1:** any change to generation must bump the version, or saved maps (Milestone 4) will no longer match.
- **Per-room seeds:** fights, offers and room outcomes derive from the map room's seed. This supports Milestone 4's "restart the fight from its entry checkpoint" rule, and reward rerolls are already impossible.
- **Fight determinism:** spawns, enemy speed variation and boss rolls replay exactly, but enemy positions can drift by about a pixel between replays (physics ordering). Exact mid-combat replay is not guaranteed. `CLAUDE.md` already defers exact mid-combat resume.
- **UI built in code:** every screen and panel text lives in GDScript, not scene files, and there is no localization.
- **Game flow controller size:** about 460 lines, including all room panel logic. It is a candidate to split before Milestone 4 adds more screens.

### 4.5 Save data and format changes
- **Format:** new save file, schema version 1, a single JSON envelope.
- **Contents:**
  - `schema_version`;
  - `settings` (master, music, sfx);
  - `bank` (xp, gold);
  - `stats` (expeditions, victories, extractions, defeats, and related counters);
  - `history` (up to 30 summaries);
  - `settled_run_ids`;
  - `active_run`, always empty for now.
- **Earlier milestones:** Milestones 1 and 2 had no save, so no migration was needed.

---

## 5. Testing and Performance

### 5.1 Automated tests
**123 passed, 0 failed** with the headless test suite on the final code. Milestone 2 ended with 95. The full check script also passed:
- project import;
- tests;
- a 30-second boot smoke test;
- the Web export;
- the headless Chromium smoke test.

During development, one test failed intermittently: an audio retrigger test that depended on sounds played moments earlier by other tests. It was fixed to reset audio state first. It passed in 2 consecutive full runs and in the final full check.

### 5.2 New regression tests (Milestone 3)
- **Map:**
  - validity over many seeds (reachability, no dead ends, forward-only edges, at least 3 fights per route, exit placement);
  - same seed gives the same map; variety across seeds;
  - illegal room selection is refused.
- **Rooms and economy:**
  - fight gold in range and deterministic; elite offers lean rarer;
  - treasure; every event option resolves; event health costs never kill;
  - merchant purchases; rest and train; the 10% post-fight heal;
  - every settlement rule, and settling exactly once.
- **Saves:**
  - round trip; missing save starts fresh;
  - a corrupt save uses the backup; a corrupt save without a backup is reported and not overwritten;
  - invalid values and unknown versions are rejected;
  - the game blocks writes until the player decides.
- **Audio:**
  - every sound is generated; buses and volumes;
  - in the browser smoke test, real output must reach a peak of at least 0.01 (added after the silent-audio bug; confirmed to fail on the old build);
  - a slider change reaches the volume and the save;
  - voice limits and retrigger intervals; the music loop builds.
- **Game flow:**
  - starts in town; Enter opens the map; number keys choose rooms left to right;
  - pause and resume; fight → reward → map;
  - death and abandon settle and return to town;
  - a full expedition to a boss victory, with banking persisted to disk;
  - extraction banks exactly once;
  - health carries between fights with the 10% heal;
  - upgrades carry to the next fight and reset after the expedition;
  - fights are seeded by their map room.

### 5.3 Automated playtesting (heuristic bot, 108 full expeditions on the final code)
**What the bot is, and its limits:** a script that plays through the real game flow. It reads every attack telegraph perfectly, dodges, uses Burst on clusters, and picks upgrades and event options at random. It rests below 60% health and extracts below 35% health. It shows whether content is survivable and fair to react to. **It says nothing about fun, and it is better at dodging than a human.**

Each route policy is a column:
- **Random:** picks any connected room.
- **Greedy:** prefers elites, treasure and events.
- **Safe:** avoids elites; rests and shops when hurt.

| Metric | Random (60 runs) | Greedy (24) | Safe (24) |
|---|---|---|---|
| Victory / extracted / died | 40 / 6 / 14 (67% win) | 16 / 2 / 6 (67%) | 16 / 3 / 5 (67%) |
| **Boss completion** (won ÷ reached) | **40/40** | **16/16** | **16/16** |
| Average expedition length (estimate) | 4.8 min (median 5.4, max 6.9) | 5.0 min | 5.0 min |
| Average health before the boss | 80 | 85 | 84 |
| Average upgrade levels at the boss | 4.7 | 4.9 | 4.9 |
| Average boss fight (wins) | 63 s | 64 s | 63 s |
| Average damage taken: fight / elite / boss | 24.7 / 30.6 / 7.5 | 24.3 / 31.5 / 12.0 | 25.8 / 34.2 / 10.1 |
| Rest: heals (average) / trains | 16 (+39 HP) / 10 | 8 (+39) / 4 | 8 (+42) / 4 |
| Average gold banked: extraction vs victory (death banks 0) | 91 vs 190 | 107 vs 196 | 101 vs 188 |

- **Expedition length** is fight time plus an assumed 5 s per map choice and 6 s per menu panel. Real players will likely take longer.
- **Deaths by floor (all 25):**

  | Floor | Deaths | Notes |
  |---|---|---|
  | 1 | 7 | First fight, no upgrades: 6.5% of all runs |
  | 2 | 3 | |
  | 3 | 3 | |
  | 4 | 0 | |
  | 5 | 12 | Hardest fight tier |
  | Boss | 0 | |

- **Elite risk vs reward (all 108 runs):**

  | Elites taken | Runs | Won | Died |
  |---|---|---|---|
  | 0 | 60 | 72% | 23% |
  | 1 | 38 | 55% | 26% |
  | 2+ | 10 | 80% | 10% |

  Runs that die early never reach an elite, so the 2+ row is flattered.
- **Upgrades:**
  - Win rates when owned vary more between samples than between upgrades. For example, Sharpened Focus was 58% in one sample and 82% in another, and Volatile Bolts 100% and 40%, with 7–28 runs per upgrade.
  - No upgrade is consistently weak or dominant.
  - Vitality is consistently high (82–92%); it is defensive, and the bot dies to attrition.
  - Split Bolt (rare) appeared in only about 3 runs per sample: not enough data.
- **Upgrade pairs:**
  - Repeatedly at 86–100% wins: Vitality + Quickcast, Fleet Footed + Swift Step, Fleet Footed + Quickcast, Heavy Bolts + Vitality.
  - Lowest: Sharpened Focus with Ignite or Venom (40–50%, 4–5 runs, not meaningful).
- **Policies:** greedy and safe gave identical results on 16 of 24 seeds. They only diverge when an elite, rest or merchant is actually reachable, which also shows how constrained route choice is (see 2.2).
- **Determinism:** an earlier set of 88 runs, before fights were seeded, gave the same overall picture.

### 5.4 Performance
Native numbers are measured with software OpenGL under a virtual display: slower than a real GPU, so compare rows rather than absolute values.

| Scenario | Milestone 2 | Milestone 3 |
|---|---|---|
| War Camp, last 10 s (about 35 enemies) | 9.9 ms/frame, 60 draw calls | 8.1 ms, 65 draw calls |
| Boss fight | 8.4 ms, 47 draw calls | 7.5 ms, 48 draw calls |
| Stress (about 130 enemies, effect-heavy build) | 13.9 ms, 154 draw calls | 12.3 ms, 167 draw calls |
| Stress, CPU only (no rendering) | 2.3 ms | 1.8 ms |

**Browser:** headless Chromium with software WebGL (SwiftShader); absolute FPS is far below a real machine.

| Screen or scenario | Frame rate |
|---|---|
| War Camp, 60 s | 36 → 33 FPS, 0 errors |
| Boss, 60 s | 34 → 36 FPS, 0 errors |
| First fight | 37 FPS (stable build on the same machine: 36) |
| Reward screen | 21 FPS (stable build: also 21) |
| Town and map screens | About 25 FPS |

The menu screens are slower than fights under software rendering because of text with drop shadows. The stable build measures the same on its reward screen, so this is not a regression, and it is negligible on a real GPU.

**Compatibility:** only Chromium has been tested.
- Verified: real audio output after a click (analyser peak about 0.06–0.18 in the smoke test).
- Verified: a settings change persisted across a page reload (browser save works).
- Not verified: Firefox and Safari.

### 5.5 Not tested
- **No human playtest of Milestone 3.** Route choice, pacing, economy, event appeal and difficulty are unvalidated.
- **Audio has never been listened to on the development side.** The cloud environment has no audio output. Output levels are measured, and the director confirmed sound now plays, but loudness balance, harshness and repetitiveness have not been judged. Music measures noticeably quieter than effects.
- Firefox, Safari, real GPUs, HiDPI screens, and low-end machines.
- The live GitHub Pages URL over HTTP. The development container cannot reach `github.io`, so the deployment was verified by running the smoke test on the exact files Pages serves, from the `gh-pages` branch.
- The treasure room panel was not captured in the visual screenshot pass; it is covered by automated tests only.
- Gamepad, touch and mobile (not supported).

---

## 6. Bugs and Known Issues

### 6.1 Discovered and fixed during Milestone 3
- **Silent browser audio** (reported by the director after deployment). The web build's default sample playback output nothing. Fixed by switching to stream playback.
  - This was a **testing gap**: the smoke test only checked that the audio context was "running". It now measures real output.
- **Missing upgrade descriptions** (reported by the director): the Train panel and random upgrade results did not say what upgrades do. Fixed.
- **Fight seeding:** fights ignored the map room's seed (fresh random seed each time), so the same expedition did not replay the same fights. Fixed and tested.
- **Merchant panel:** it listed upgrade names without effects, so buying was a guess. It now shows each description and the level it would reach.
- **Map header:** the header wrapped awkwardly. Fixed.
- **Flaky audio test:** the order-dependent audio test is fixed.
- **Shutdown warnings:** audio players left playing at shutdown caused leak warnings. Mostly fixed by stopping players on exit (see 6.2).
- **Test harness:** synthetic key presses lacked a key code, so Enter was not recognized in tests. This affected tests only, not players.
- **Browser tests:** they were still written for the Milestone 2 "click to start" flow. Updated.

### 6.2 Remaining issues
- **Shutdown warnings:** up to a few "instances leaked at exit" warnings when quitting, from sounds still playing at that moment. Harmless; there is no player-visible effect.
- **Shared browser save:** the stable and development builds share one browser save, because they are on the same website. This is harmless today, since the stable build (Milestone 2) never saves. A future schema change will need a migration, or separate save names per build.
- **Mid-expedition quit:** closing the game mid-expedition discards the run. This is by design until Milestone 4, and documented in the README.
- **Map icons:** elite, treasure and rest icons are simple shapes (horns, chest, tent). The legend explains them in words.
- **Menu FPS in software rendering:** about 21–26 FPS (see 5.4).
- **Weak smoke-test check:** one browser smoke-test check ("pressing 1 started a fight") is weak, because the map animates. The other checks and screenshots cover it.

### 6.3 Technical debt and future risks
- **Game flow controller:** large (about 460 lines) and owns all room panels; it should be split before Milestone 4.
- **Generator changes:** any change must bump the generator version (important once maps are saved).
- **Bot policy:** the bot's route and room policy is simple; its duration figure is an estimate.
- **Merchant panel height:** with three long rare-upgrade descriptions, the panel grows tall. It fits at 1280×720, but very small windows were not checked.

### 6.4 Temporary workarounds
- **Deployment verification:** done via the `gh-pages` branch files instead of the live URL, as in Milestones 1 and 2.
- **Run XP:** expedition XP is simply the XP orbs collected. It is banked but unused until Milestone 4.

---

## 7. Design Decisions

### 7.1 Made independently (within the director's brief)
- Map shape: 6 floors plus the boss, 2–4 rooms per floor, the room weights above, exits on floors 4 and 6, at least 3 fights per route.
- All room numbers in section 3. Elite reward = rarer offers plus gold, since equipment does not exist yet.
- Rest stop choice = heal 35% **or** train an upgrade (the director asked for "meaningful choices such as healing or improving a temporary ability").
- Town name "Emberwatch", and rank placeholders F–S.
- Audio is fully procedural, so nothing was downloaded. The director asked to be consulted before downloading asset packs; no download was needed.
- Fights are seeded per map room.

### 7.2 Deviations from CLAUDE.md or instructions

| # | Deviation | Reason | Status |
|---|---|---|---|
| 1 | **Routes visit 7 rooms (6 + boss)**; `CLAUDE.md` says "aim for 4–6 selected nodes per run" | Non-fight rooms take about 10 s. With 4–6 nodes, an expedition would be about 3–4 minutes, below the 5–10 minute target, and would offer fewer route choices. | **Needs approval.** `CLAUDE.md` left unchanged |
| 2 | Encounters last 45–60 s, where `CLAUDE.md` originally said 60–90 s | Approved after the Milestone 2 playtest | Approved; `CLAUDE.md` updated |
| 3 | Merchant, treasure and events added now (originally "later") | Director's Milestone 3 request | Approved by instruction; `CLAUDE.md` updated |
| 4 | Mid-expedition progress is not saved | `CLAUDE.md` places resume in Milestone 4, and the director asked for a minimal save in Milestone 3. Quitting is strictly worse than dying (death banks 25% XP), so it cannot be exploited. | Needs confirmation |

### 7.3 Decisions requiring the director's approval
1. 7 rooms per route (deviation 1).
2. Discarding the expedition on quit until Milestone 4 (deviation 4).
3. Banked XP and gold have no use yet.
4. Elite rewards (rarer offers plus gold).
5. Rest choice: heal 35% or train.
6. Procedural audio as the baseline.
7. Merchant panel showing descriptions.

### 7.4 Proposed balance changes (none applied; data-only unless noted)

| # | Proposal | Evidence |
|---|---|---|
| 1 | **No upgrade changes** | No consistent outliers. Strong pairs are intended to feel powerful |
| 2 | Goblin King health 1,100 → 1,250 **only if** the director finds him too easy | The bot never loses to him, but it dodges perfectly. Boss fight length is about the same as in Milestone 2 (63 s vs 59 s), despite about one more upgrade level on arrival |
| 3 | Lower Goblin Warren's late enemy cap **only if** new players die in the first fight | 6.5% of bot runs die there with no upgrades |
| 4 | Let rooms link to up to 3 rooms above, if routes feel like rails | 55% of decisions are forced; raising the branch chance alone barely helps (49% at maximum). Generator change, so the version would be bumped |
| 5 | Add a 7th floor (`rows` 6 → 7, about +50 s) if expeditions feel short | Estimated length is about 5 min, the low end of the 5–10 min target |

### 7.5 Rejected approaches during Milestone 3

The full project list is in `docs/DECISIONS.md`.
- **Per-fight random seeds:** fights could not be replayed. Replaced by seeds per map room.
- **Raising `branch_chance` to add route choice:** measured to barely help.
- **Web sample audio playback:** it was silent.
- **A test that only checked the AudioContext state:** it missed the silence.
- **The R-key restart inside expeditions:** it conflicts with settlement rules. Abandoning is treated as death instead.
- **Saving the active run in Milestone 3:** deferred to Milestone 4.
- **CC0 audio downloads:** would need permission; the audio is procedural instead.

### 7.6 Alternatives considered
- **Map generation:** free random edges with a repair pass were considered. The lattice-path approach was chosen because it guarantees no crossings, no dead ends and full reachability by construction.
- **Saving the active run in Milestone 3:** deferred to keep the minimal-save scope and to design resume together with checkpoints in Milestone 4.
- **CC0 audio packs:** not needed. Procedural audio avoids licensing and downloads, at the cost of a simpler sound.

---

## 8. Documentation and Version Control

**Documentation updated:**
- `README.md`: status, how to play, room table, controls, saves, audio, tools, tuning files, credits and licences.
- `DEVLOG.md`: Milestone 3 entry with features, decisions, tests, bot metrics, proposals, performance and issues; plus a handoff-protocol entry.
- `CLAUDE.md`: approved design changes; **Development Handoff Protocol**; **Permanent technical decisions**; reading order for new sessions; current status.
- `PROJECT_STATUS.md` (new): current state, active systems, pending decisions D1–D6, outstanding tasks, known issues, technical debt, the next milestone, and how to verify deployments.
- `docs/DECISIONS.md` (new): director approvals and feedback, permanent technical decisions, rejected approaches with reasons, working conventions.
- `HANDOFF_TEMPLATE.md`: requires updating the status and decision files, rejected approaches, exact commands and the build stamp.
- Reports: `docs/handoffs/2026-12-02-milestone-3.md` (first), `2026-12-02-audio-fix-and-upgrade-descriptions.md` (short), and this one.

**Version control:**
- All work is committed and pushed to `claude/milestone-3`.
- Milestone 3 is **not merged** and has no pull request, as instructed.
- `main` is untouched since the Milestone 2 merge (`cf6390a`).

**Deployment:**

| Commit | CI | Pages deployment |
|---|---|---|
| `6a87a9a` (latest game code) | Passed | Published at the dev URL. The deployed package carries the stamp `6a87a9a · claude/milestone-3`. The browser smoke test passed on those exact deployed files: town → map → fight → dash → burst → pause holds → resume, **real audio output peak 0.063**, no console errors |
| Stable root | — | Still serves `cf6390a · main` (Milestone 2) |

**Does the dev build match the latest code?** Yes for all game code (`6a87a9a`). Later commits change documentation only. CI republishes the same game with a newer stamp; that stamp is checked after the push, and the result is reported alongside this report.

---

## 9. Recommended Next Steps

### 9.1 What to playtest (dev URL)
1. Play 3 or more full expeditions: try a safe route, an elite-heavy route, and one where you extract early.
2. Visit at least one of each room: merchant, rest (both choices), treasure, and two or more mystery events.
3. Use an exit at least once; die at least once. Check the settlement numbers and the town history.
4. Close and reopen the browser tab. Confirm that banked gold, XP, history and volume settings persist.
5. Adjust the music and SFX volumes. Listen for harsh, loud or repetitive sounds, especially in big hordes and during boss attacks. Is the music too quiet relative to the effects? Hard-refresh (Ctrl+Shift+R) if the browser cached an older silent build.
6. Fight the Goblin King with a weak build and a strong build. Note the fight length and whether the warnings are readable.

### 9.2 Questions to consider
- Do route choices feel meaningful, or like rails? Do you plan the whole route up front?
- Are elites worth the risk? Is the 10% post-fight heal too stingy with the current rest frequency?
- Is the rest choice (heal or train) interesting, or is one option always right?
- Are merchant prices sensible? Does gold feel meaningful when it has no permanent use yet?
- Is about 5–7 minutes per expedition right? Should there be more floors?
- Is extraction tempting, or never worth it?
- Is the boss still fun with a stronger arrival build? Too easy?
- Does the procedural audio fit, or should we plan for licensed CC0 sounds later (which would require your approval)?

### 9.3 Outstanding tasks for Milestone 3
- Director playtest and feedback; decisions in 7.3; accept or reject the proposals in 7.4.
- Apply any requested tuning, re-run checks and the bot, then send a short handoff report.
- Firefox and Safari checks: someone with those browsers needs to open the dev URL.
- Merge to `main` only after approval.

### 9.4 Recommended next milestone: Milestone 4 (per CLAUDE.md)
Permanent character progression:
- XP and levels: +5 max HP and +1 base damage per level; thresholds start at 100 XP and rise by 50 per level.
- Gold spent on one weapon upgrade in town.
- One gear slot.
- One permanent skill upgrade.
- The "Adventurer's Instinct" talent: +10% XP.
- Full versioned save with expedition resume at safe checkpoints.
- Restart and resume tests.

### 9.5 Dependencies and risks before Milestone 4
- Decide deviation 1 (route length) and the active-run policy, because they shape the resume checkpoints.
- Split the game flow controller before adding more screens.
- Plan save migration from schema 1, plus separate save names for dev and stable builds, because they share browser storage.
- Settle playtest-driven tuning first, so progression numbers are tuned on a stable base.
- Remember that any map generator change must bump its version once maps are saved.

---

## 10. Cumulative Project Status

| Milestone | Scope | Status |
|---|---|---|
| 1. Combat prototype | Arena, movement, dash, Magic Bolt, Arcane Burst, chaser, timed waves, death and win | Complete; human-playtested; merged (#1) |
| Performance fix | Sprite batching and baked floor after the director reported lag | Complete; director confirmed "much smoother" |
| 2. Enemy variety, upgrades, boss | Archer, brute, 15 upgrades with a balance pass, 4-room expedition, two-phase Goblin King | Complete; human-playtested ("fun"); merged (#2, `cf6390a`) |
| **3. Town, map, extraction, audio** | This report | **Implemented, tested, deployed; awaiting human playtest and approval; not merged** |
| 4. Permanent character | XP and levels, gold, equipment, settlement integration, full save and resume | Not started; waiting for approval |
| 5. Playtest and balance, then content | Talents, evolutions, classes, more dungeons, audiovisual polish | Not started |

**Roadmap changes so far, all approved:**
- Encounters last 45–60 s instead of 60–90 s.
- Merchant, treasure and mystery events moved into Milestone 3 instead of "later".
- Post-fight heal of 10% (20% in Milestone 2).
- Audio was added in Milestone 3, at the director's request. The original roadmap listed audiovisual polish under Milestone 5.

**Pending:**
- 7 rooms per route vs 4–6 (deviation 1).
