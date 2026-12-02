# System Anomaly — Devlog

Newest entries first. Records decisions, completed work, what was and was not
tested, known issues and next steps.

## 2026-12-02 — Developer console for playtesting (director request)

**Branch:** `claude/milestone-4` (part of Milestone 4, not merged).

**Director request:** asked whether I can playtest. I can't (automated checks are not playtests), so I offered a dev menu to make testing faster. The director asked for "a dev console hidden behind a key, and /help should tell me all the commands".

**Implemented**
- **Opening and closing:** `` ` `` (backquote, physical key left of 1) or F2. Esc also closes it.
- **While open:** the game pauses, and keys typed into the console never reach the game.
- **Input:** Up/Down recall earlier lines; the `/` is optional.
- **Availability:** development builds only. CI stamps each build with its branch; on `main` the key does nothing. Local builds count as development builds.
- **19 commands** (`/help` lists them all):
  - `/status`, `/gold`, `/xp`, `/level`, `/items`, `/item`;
  - `/start [seed]`, `/floor <n>`, `/boss`;
  - `/win`, `/die`, `/god`;
  - `/heal`, `/rungold`, `/upgrades`, `/upgrade`;
  - `/reset confirm`, `/clear`.
- **Commands use the game's own rules and save like the game:**
  - character changes are written immediately and apply from the next expedition (the current one keeps its loadout snapshot);
  - expedition changes are saved at the current checkpoint, but never during a fight, so the fight's entry checkpoint stays intact;
  - `/floor` builds a legal route from the entrance, so a jumped expedition still resumes after a relaunch.
- **Console printing:** the game prints `Dev console: <command> -> <first result line>` to the console output, which the browser test uses.
- **Files:** `scripts/game/dev_commands.gd` (commands, testable without the UI), `scripts/ui/dev_console.gd` (the overlay); input action `toggle_dev_console`.

**Checks**
- **160 tests pass** (151 + 9 new): `/help` lists every command and every listed command exists; the toggle pauses the fight and Esc closes it without pausing the game; it is disabled on `main`; character commands save and survive a relaunch; `/floor` and `/boss` keep the save valid and the boss can be entered after a relaunch; `/win` (fight and boss), `/die` (even in god mode), `/god`; expedition commands save at the map checkpoint; `/reset` needs `confirm`.
- **Input map test** now includes the console key.
- **`tools/run_checks.sh --web` passes.** The browser smoke test now opens the console with `` ` ``, types `/win` and checks the fight ends ("Dev console: /win -> Fight won.").
- **Visual check:** `/help` screenshot (`capture_screenshots.gd`).
- **Fixed during development:** a test entered the second room assuming it was a fight; on that seed it was not, and the test stopped early but still counted as passed. Restructured so every step runs in a known fight room.

**Note:** cheated expeditions are not marked in the history. The console is meant for testing, so playtest feedback should say whether it was used.

## 2026-12-02 — Milestone 4: permanent character, save and resume (awaiting playtest)

**Branch:** `claude/milestone-4`, from `main` at `0ba817d` (not merged). **Dev build:** https://bentenggames.github.io/system-anomaly/branches/claude-milestone-4/

**Session start:** the prompt said "continue development according to the following milestone requirements" but contained no requirements. I asked. The director chose "Milestone 4 as documented" (`CLAUDE.md`, `PROJECT_STATUS.md`) and the branch name `claude/milestone-4`.

**Completed**
- **Permanent character** (`scripts/progression/`, `data/character/character_config.tres`):
  - level, XP toward the next level, total XP, spendable gold, talent, owned items, one weapon slot, statistics;
  - level curve exactly as `CLAUDE.md` says: 100 XP for level 2, then 50 more per level (100, 150, 200, ...);
  - each level above 1: **+5 max health and +1 Magic Bolt base damage**, added to the base value, so percentage upgrades multiply it;
  - created automatically on first launch and saved straight away.
- **Talent: Adventurer's Instinct**, +10% XP. It is applied once, to the expedition's total collected XP, when the expedition ends (rounded down). A defeat banks 25% of that total.
- **Town:**
  - Character tab: level, XP bar, live stats (from the same calculation the game uses), talent, statistics.
  - Equipment tab: the weapon slot, swapping between owned wands, learned skills.
  - Shop tab:
    - Emberglass Wand: 150 gold, +2 Magic Bolt damage, a weapon;
    - Burst Resonance: 200 gold, Arcane Burst +25% damage and −1 s cooldown (8 → 7 s), a permanent skill upgrade.

    The starting Apprentice's Wand has no bonus.
  - Purchases and equipment changes save immediately.
- **Settlement** now banks into the character. The summary shows "XP collected + talent = earned → banked", gold, and "LEVEL UP! 2 → 4: +10 max health, +2 Magic Bolt damage", or progress to the next level. It clears the active run in the same save write. It is applied once per run ID; a saved run whose ID was already settled is dropped on load.
- **Full save and resume** (schema 2):
  - **Checkpoints:** expedition start (map generated), every room entry, fight won (with the exact upgrade offer), reward chosen, every room resolution, every merchant purchase.
  - **On launch** with a saved expedition: "EXPEDITION IN PROGRESS", with Resume or Abandon (counts as a defeat).
  - **Resuming a fight** restarts it from its entry state and seed. Nothing collected in the unfinished attempt is kept.
  - **No rerolls:** reward offers, merchant stock and event outcomes are fixed.
  - **Disclosure:** the resume prompt and the pause menu explain this to the player; the map says the expedition is saved at every room.
  - **The whole map is stored** in the save and validated on restore: ids, rows, forward-only edges, the route, phase against room type, upgrade ids and stack limits, numbers. A saved run that fails validation is closed like an abandon (25% XP) with the reason shown.
- **Migration:** schema 2 is written to a new file, `user://system_anomaly_save_v2.json`. The Milestone 3 file is read once (banked XP becomes levels, gold is kept, statistics, settings and history are kept) and never modified, so the stable build (same browser storage) keeps working. A save from a newer version is reported ("written by a newer version") and never overwritten.
- **Save failures:** a failed checkpoint shows a warning on the map and is retried at the next checkpoint. A failed settlement write offers "Retry saving".
- **Refactor:** room, settlement and resume panels moved out of `GameFlow` into `RoomPanels`; the save file state into `SaveSession`. `PlayerStats` is now the single stat builder for the player, the run's max health and the town. `GameFlow` is still about 470 lines, because resume, town actions and checkpoints were added.
- **Bug fix (since Milestone 3):** merchant stock was re-rolled from the player's current upgrades on every redraw, so buying an upgrade's last level changed the remaining stock. Stock is now rolled once per room and saved.
- **Debug sessions** (`--autostart`, `--room=N`) no longer read or write the save.
- **Version** 0.4.0-m4.

**Decisions for your review (D7–D16)**
1. **D7:** level damage applies to Magic Bolt only, not Arcane Burst (+1 on 40 would be negligible).
2. **D8:** shop items and prices (above). A bought weapon is equipped at once; you can swap back.
3. **D9:** talent applied once to the total at the end; defeat keeps 25% of the boosted total.
4. **D10:** no character creation screen or name. The adventurer is created automatically.
5. **D11:** new save file name for schema 2 (the old file is left as it was).
6. **D12:** the full map is stored in the save, not regenerated from the seed.
7. **D13:** an unreadable saved run is closed like an abandon, with an explanation, instead of blocking the whole save.
8. **D14:** as `CLAUDE.md` specifies, closing the game mid-fight restarts that fight from its entry state. **A player who is about to die can close the game and retry the fight.** Options:
   - keep it (simple, forgiving; crashes never cost a run);
   - count an interrupted fight as a defeat on relaunch (strict, but a crash or power cut would cost the run);
   - allow one free restart per fight, then count it as a defeat.
9. **D15:** checkpoint failures warn and retry; settlement offers a retry.
10. **D16:** the town's Enter button is disabled while the save is damaged (the Enter key already was).

**Tests**
- **151 headless tests pass** (123 before; 28 new):
  - level curve; +5 health and +1 damage per level;
  - level bonus is base, so (10 + 2 levels + 2 wand) × 1.25 = 17.5;
  - player and run agree on max health;
  - talent rounding and "once";
  - settlement level-ups;
  - shop: gold, ownership, equip, the skill and the 50% cooldown floor;
  - town purchases persist across a relaunch;
  - new expeditions keep the level but not the upgrades;
  - entering a dungeon is refused during an expedition;
  - item data validity;
  - every checkpoint written to disk;
  - resume on the map: identical state;
  - mid-fight quit: the fight restarts with entry health and no partial XP, and replays the same seed;
  - reward offer never rerolled and gold or heal not paid twice;
  - merchant purchase kept and stock unchanged;
  - resolved event cannot be retried; opened treasure pays once;
  - settlement once across relaunches;
  - abandon from the resume prompt;
  - damaged save mid-expedition falls back to the previous checkpoint;
  - unrestorable run closed;
  - schema 1 migration (old file untouched);
  - new character saved immediately;
  - newer-version save not overwritten;
  - serializer JSON round trip and 10 kinds of tampered data rejected.
- **`tools/run_checks.sh --web` passes.** The browser smoke test now also reloads the page and checks that the fight-entry checkpoint survived in browser storage ("Save: expedition restored at checkpoint FIGHT"), that the resume prompt appears, and that pressing 1 resumes the fight.
- **Visual check** (`capture_screenshots.gd`, viewed by me): character, shop and equipment tabs, resume prompt, settlement with a level-up line.

**Balance evaluation** (bot; not a playtest)
- **Fresh level-1 character, 40 random routes, seed 6000:**
  - 29 victories, 4 extractions, 7 defeats (72%; Milestone 3: 67% over 60 runs);
  - boss completion 29/29;
  - **boss fights average 89 s.** These are the first full-expedition numbers at 1,500 HP (63 s at 1,100);
  - health before the boss 80;
  - estimated 5.2 min per expedition.
- **XP per expedition** (talent included): victory **584**, extraction 482, defeat 149 (37 banked).
- **Campaign, one persistent character, 12 expeditions (seed 8000), buying shop items as soon as affordable:** 12/12 victories.

  | After expedition | 1 | 2 | 3 | 5 | 8 | 12 |
  |---|---|---|---|---|---|---|
  | Level | 4 | 6 | 8 | 10 | 14 | 17 |
  | Max health | 115 | 125 | 135 | 145 | 165 | 180 |
  | Magic Bolt base damage (with wand from run 2) | 13 | 17 | 19 | 21 | 25 | 28 |
  | Unspent gold | 185 | 289 | 347 | 645 | 1,221 | 1,860 |

  - Health before the boss rose from 81/125 to 170/170.
  - Boss fights shortened to about 48 s on average.
- **Reading:**
  - With the documented curve and the existing enemy XP values (set in Milestone 1 as an in-fight counter), the character grows very fast: about +3 levels from the first victory. Bolt base damage more than doubles within 5 victories (10 → 21, wand included), and the only dungeon becomes easy after about 3–5 runs.
  - Gold has nothing left to buy after 2–3 victories.

**Proposals. None are applied; your call:**
1. **Slower level curve (data only):** first level 400 XP, then +200 per level (4× the documented thresholds). At about 584 XP per victory this gives level 2 after 1 victory, 3 after 2, 4 after about 3 and 5 after 5.
2. **Or keep the curve and lower per-level growth** (for example +3 health and +0.5 bolt damage). This changes the documented values.
3. **Gold sink:** more shop items in Milestone 5 (for example wand tiers or a second skill), or raise the prices (for example 250 and 350).
4. **D14:** choose a policy for fights interrupted by closing the game.

**Not done or not verified**
- **No human playtest.**
- **Browser coverage:** Chromium only; Firefox and Safari untested.
- **Browser save timing:** the save survives a reload 2 s after a checkpoint (tested). Closing the tab within a fraction of a second of a checkpoint was not tested; Godot copies files to IndexedDB on the next frame.
- **Desktop:** resume was tested headless with real files in `user://`, not by hand.
- **Performance:** not re-measured (combat and rendering code are unchanged apart from stat building).

## 2026-12-02 — Goblin King health 1,100 → 1,500 (director request)

**Branch:** `claude/goblin-king-hp`. **Merged into `main`** with the director's approval (#4, merge commit `0f91b90`).

**What the director decided after the Milestone 3 playtest:**
- Of the five balance proposals, only the boss health changes. Upgrades, the first fight, map branching and floor count stay as they are.
- The director first asked for double health (2,200), then 1,800, then settled on **1,500 (+36%)**.

**Measurements** (bot, starting build with no upgrades, boss only, 8 seeded fights):

| Goblin King health | Wins | Fight length |
|---|---|---|
| 1,100 | 8/8 | 67–104 s (average about 82 s) |
| 1,800 | 8/8 | 121–164 s (average about 141 s) |
| 1,500 | not measured | — |

- The director said there was no need to re-measure at 1,500. By proportion it should be about 110 s for a starting build, and about 85 s for a typical mid-run build (that build took 63 s at 1,100).
- The full-expedition bot run at 1,800 was cancelled. No full-expedition numbers exist for the new health.
- **Phase 2** still starts at 50% (now 750 HP). Boss timing and patterns are unchanged.

**Checks:** 123 tests pass. CI publishes the branch build to `/branches/claude-goblin-king-hp/`.

**Process note:** a bot run was contaminated when I switched branches while it was reading the project files. It was discarded and rerun. Never switch branches in the working tree while a bot or performance run is in progress.

## 2026-12-02 — Milestone 3 merged into `main`

- Merged by pull request #3, merge commit `7b5f6f5`, after CI passed.
- **Stable deployment verified:**
  - the `gh-pages` root carries the stamp `7b5f6f5 · main`;
  - the smoke test passed on the deployed files, with audio output peak 0.173.

## 2026-12-02 — Milestone 3 approved and merged

- **Director playtest of Milestone 3: "its good".**
- **Approved:** merging into `main`, and decisions D1–D6 as implemented. `CLAUDE.md` now says 7 rooms per route instead of 4–6.
- **Balance proposals:** the director chose "apply some" but has not said which. **None are applied.** The Goblin King is still 1,100 HP. To be done on a new branch once the director names them.
- **Merge:** pull request from `claude/milestone-3` into `main`, after CI passes. The stable deployment is verified below this entry's commit.

## 2026-12-02 — Session-continuity documentation (no gameplay changes)

The director asked that the repository alone be enough for a fresh session to continue.

**Added:**
- `PROJECT_STATUS.md`: current state, active systems, pending decisions D1–D6, outstanding tasks, known issues, technical debt, the next milestone, and how to verify a deployment.
- `docs/DECISIONS.md`: every director approval and piece of feedback so far, permanent technical decisions, accepted developer decisions, rejected approaches with reasons, and working conventions.

**Updated:**
- `CLAUDE.md`: reading order for new sessions; a "Permanent technical decisions" section; working agreement aligned with the handoff protocol (commit and push to the milestone branch; never merge without approval); current status.
- `HANDOFF_TEMPLATE.md`: update `PROJECT_STATUS.md` and `docs/DECISIONS.md` before each report; list rejected approaches, the exact commands run, and the build stamp checked.
- `README.md`: links to the project documents.

**Report:** comprehensive handoff report at `docs/handoffs/2026-12-02-milestone-3-session-handoff.md`. It supersedes the earlier Milestone 3 report by including the audio fix and the Train descriptions.

**Recorded here for the first time:**
- **Cloud environment:** the "system-anomaly" environment's setup script (`tools/install_godot.py --web-templates`) was verified working after a container restart. The Milestone 1 entry said it had not yet run as a real session setup.
- **Live URL:** the container cannot reach `github.io` (proxy refusal), so the live URL is never opened. Deployments are verified on the `gh-pages` files instead.

**No game code changed.** The deployed game is still `6a87a9a`; later commits are documentation only.

## 2026-12-02 — Fix: no sound in the browser; upgrade descriptions when training

**Director report: "there is no sound".**
- **Confirmed and fixed.** The browser build triggered sounds (24 playbacks started in a test) but output exactly 0. In Godot 4.7, web builds default to "sample" playback, where the browser plays each sound itself. Our procedurally generated sounds and runtime-created audio buses produced silence in that mode.
- **Fix:** `audio/general/default_playback_type.web=0` (Stream). Godot now mixes audio itself, exactly as on desktop.
- **Measured output peak in headless Chromium:**

  | Build | Town music | Fight | Arcane Burst |
  |---|---|---|---|
  | Before | 0 | 0 | 0 |
  | After | 0.057 | 0.083 | 0.36 |

- **No frame-rate cost:** War Camp 37 → 34 FPS (36 → 33 before).
- **Why the tests missed it:** the browser smoke test only checked that the audio context was "running". It now routes output through an analyser and fails if the peak is below 0.01. Verified that the new check fails on the old build and passes on the fixed one.
- **Desktop was not affected,** because it always mixes in stream mode.
- **Still not verified:** I still can't listen to the sound. Levels are measured, not judged by ear.

**Upgrade descriptions** (director request):
- The rest stop's Train panel now lists what each level of each upgrade adds.
- The result after training repeats it.
- A random upgrade from Train, the Goblin Shrine or the Wandering Tinker now shows its description.
- Reward cards, the merchant and treasure already showed descriptions.

**Checks:** `tools/run_checks.sh --web` passes (123 tests; browser output peak 0.184). The Train panel was checked in a screenshot.

## 2026-12-02 — Development handoff protocol; Milestone 3 handoff report

- The director asked for a self-contained handoff report after every milestone or significant task, to share with a game design advisor who has no access to the session or the repository.
- Added:
  - a permanent **Development Handoff Protocol** section in `CLAUDE.md`: test → DEVLOG → README → commit → verify deployment → report → stop and wait for approval;
  - `HANDOFF_TEMPLATE.md`: the full 10-section format, plus a short format for minor changes;
  - the first report, `docs/handoffs/2026-12-02-milestone-3.md`.
- **State at handoff:**
  - The game code is unchanged since `05fe94e`. That commit is deployed: CI passed, the dev build stamp `05fe94e · claude/milestone-3` was verified, and the browser smoke test passed on the deployed files.
  - The stable root still serves `cf6390a · main`.
  - Milestone 3 has not been human-playtested.
- **Stopped here as instructed.** Milestone 4 will not start until the director's playtest results and design approval arrive.

## 2026-12-02 — Milestone 3: town, branching map, extraction, audio (playable, awaiting playtest)

Branch `claude/milestone-3` (not merged). Dev build:
https://bentenggames.github.io/system-anomaly/branches/claude-milestone-3/

Before starting, Milestone 2 was merged into `main` (pull request #2, `cf6390a`) after
the full check suite passed. The stable build was verified on the exact files Pages
serves (stamp `cf6390a · main`). The Milestone 2 balance values, `active_damage`,
fractional Bloodthirst healing, Split Bolt targeting, the data-driven tuning and the
evaluation tool are unchanged and are the baseline.

**Completed**
- **Seeded branching map** (`scripts/map/`, rules in `MapConfig` inside `data/expeditions/goblin_caverns.tres`):
  - 6 rows of 2–4 rooms, then the Goblin King. Edges only go up and never cross.
  - Every room is reachable and every room leads to the boss. Every route has at least 3 fights.
  - Same seed and generator version give the same map. Failed attempts retry deterministically.
  - Floor 1 is always a fight. Floor 4 has one exit tunnel. Floor 6 is rest stops plus one exit.
  - Other rooms are weighted: fight 50, elite 14, mystery 16, treasure 9, merchant 9. Elites start on floor 3, merchants on floor 3 (at most 2), treasure on floor 2.
  - Fights get harder with depth: each floor draws from the matching tier of the 4 Milestone 2 rooms.
- **Map screen:** current position, visited path, available rooms (pulsing), and a preview on hover with duration, enemies and rewards. Rooms are picked by click or 1–4 (left to right). Illegal choices are refused.
- **Rooms:**
  - Fight: 45–60 s. Reward: 1 of 3 upgrades and 14–22 gold. Heals 10% (was 20%).
  - Elite: Goblin Captain's Guard (new 220 HP captain) or Brute Pack. Rarer offers (25/45/30 instead of 60/30/12) and 38–50 gold.
  - Treasure: 25–40 gold and a random upgrade.
  - Mystery: 5 events (Goblin Shrine, Abandoned Pack, Glowing Mushrooms, Wandering Tinker, Goblin Dice) with gold costs, chances, health costs and upgrades. A health cost never kills: it stops at 1 HP.
  - Merchant: 3 upgrades priced by rarity (35/55/85), plus a healing draught (30 gold, +30%).
  - Rest: heal 35%, or train (+1 level to an owned upgrade, or a random new one if you have none).
  - Exit: leave with everything, or press on.
  - Boss: the Milestone 2 Goblin King, unchanged.
  - All room outcomes are seeded per room, so they are never rerolled.
- **Settlement** (`scripts/run/settlement.gd`), run exactly once per run ID:
  - Boss victory or extraction: bank 100% of XP and gold.
  - Death or abandoning: bank 25% of XP (rounded down) and 0 gold.
  - Upgrades never carry over.
  - A summary screen lists what was earned and what was banked, then returns to town.
- **Town hub "Emberwatch":**
  - Dungeon selection with rank slots F–S. Only F (Goblin Caverns) is open; the others are sealed placeholders.
  - Character tab: banked XP and gold, statistics. Placeholder text for Milestone 4.
  - Inventory tab: placeholder.
  - Expedition history: last 30 runs.
  - Settings: master, music and SFX volume. Enter starts the dungeon.
- **Minimal save** (`scripts/persistence/`): one versioned JSON envelope.
  - Contents: settings, banked XP and gold, statistics, history, settled run IDs. `active_run` is reserved for Milestone 4.
  - Written to a temp file, then renamed, keeping a `.bak`.
  - Loaded values are validated (types, ranges, versions).
  - A corrupt file falls back to the backup. With no valid backup, writes are blocked and the town offers "start a fresh save", which keeps the damaged file as `.corrupt`. It is never silently overwritten.
  - Saved when an expedition settles and when settings change.
- **Audio** (`scripts/audio/`, autoload `Audio`):
  - Master, Music and SFX buses with saved volumes.
  - 20 sound effects, all synthesized in code at start-up (no files): Magic Bolt, Arcane Burst, enemy hit and death, player hurt, dash, XP pickup, upgrade pick, enemy telegraph, boss charge/volley/slam/summon/roar (phase change), treasure, coins, healing, victory, defeat, menu click.
  - Per-sound voice limits, retrigger intervals, pitch variation and volume mix.
  - An 8-bar procedural music loop, built a few milliseconds per frame so it never hitches.
  - In the browser, sound starts after the first click or key press (autoplay rules).
- **Tools:** `bot_playtest.gd` now plays whole branching expeditions through the real flow, with `random`, `greedy` and `safe` route policies, and reports the metrics below. `web_smoke_test.cjs` now drives town → map → fight → pause → resume and checks that Web Audio is running. `web_perf.cjs` takes `ROOM=`.
- **Fights are seeded by their map room** (new): spawns, enemy variation and boss pattern rolls use the room's seed. The same expedition seed replays the same fights, which the Milestone 4 "restart the encounter from its entry checkpoint" rule needs.

**Decisions for your review**
1. **7 floors per route (6 rooms + boss)**, not the 4–6 nodes in `CLAUDE.md`. Non-fight rooms take about 10 s, so a run is about 5 minutes (bot estimate), at the low end of your 5–10 minute target. Fewer floors would mean fewer route choices. I left `CLAUDE.md` unchanged pending your call.
2. **Closing the game mid-expedition discards that expedition** (nothing banked, not in history). Full resume is Milestone 4 work in `CLAUDE.md`. This cannot be exploited: quitting is always worse than dying, because death still banks 25% of XP.
3. **Banked XP and gold have no use yet.** They are shown in town and will feed levels and the shop in Milestone 4.
4. **Elite reward** is rarer upgrade offers plus more gold. There is no separate loot until equipment exists.
5. **Rest stop choices** are heal 35% or train one upgrade. These are the "meaningful choice" you asked for, without new systems.
6. **All sounds and music are generated in code**, so there are no asset licences to track and nothing was downloaded.
7. **Merchant panel lists what each upgrade does** and the level it would reach, so buying is not a guess.

**Tests**
- 123 headless tests pass (95 at the end of Milestone 2). They cover:
  - map validity over many seeds: reachability, no dead ends, forward-only, 3+ fights per route, exits;
  - same seed → same map; variety across seeds; illegal selection refused;
  - gold ranges; elite offers leaning rarer; treasure; every event option; event health floor; merchant buying; rest and train; the 10% heal;
  - every settlement rule, and settling exactly once;
  - save round trip, missing save, corrupt save → backup, corrupt without backup → reported and not overwritten, invalid values and versions rejected, game blocking writes until the player decides;
  - every sound generated, buses and volume settings, slider → volume → save, voice limits and retrigger intervals, the music loop;
  - town → map → fight → reward → map flow, Enter and number keys, pause, death and abandon settlement, a full expedition to a boss victory, extraction banking once, health carried with the 10% heal, upgrades reset between expeditions, seeded fights.
- `tools/run_checks.sh --web` passes: import, tests, 30 s boot smoke test, Web export, headless Chromium smoke test (town → map → fight → dash → burst → pause holds → resume; Web Audio context "running"; no console errors).
- Browser save check (scratch script, not in CI): changed the music volume in the exported build, reloaded the page, and the setting persisted.
- Visual check (`capture_screenshots.gd`, viewed by me): town, settings, map, merchant, rest, exit, event, reward, archer and brute telegraphs, every Goblin King attack warning in both phases, victory settlement, history. Boss warnings are still readable: the volley gap is marked green, phase-2 slams leave escape lanes, and the charge lane locks before the charge.

**Balance evaluation** (`tools/bot_playtest.gd`). The bot plays whole expeditions through the real game. It reads every telegraph perfectly and picks upgrades at random, so it shows whether content is survivable and how systems compare. It says nothing about fun. Final samples use seeded fights, so they are reproducible: 60 random routes (seed 6000), 24 greedy and 24 safe routes (seed 7000). An earlier unseeded set of 88 runs gave the same picture.

| Metric | Random routes (60) | Greedy (24) | Safe (24) |
|---|---|---|---|
| Victory / extracted / died | 40 / 6 / 14 | 16 / 2 / 6 | 16 / 3 / 5 |
| Boss completion (won ÷ reached) | 40/40 | 16/16 | 16/16 |
| Average expedition (estimate) | 4.8 min (median 5.4) | 5.0 min | 5.0 min |
| Health before the boss | 80 | 85 | 84 |
| Upgrade levels at the boss | 4.7 | 4.9 | 4.9 |
| Boss fight length (wins) | 63 s | 64 s | 63 s |
| Damage taken: fight / elite / boss | 24.7 / 30.6 / 7.5 | 24.3 / 31.5 / 12.0 | 25.8 / 34.2 / 10.1 |
| Rest: heals (average) / trains | 16 (+39 HP) / 10 | 8 (+39) / 4 | 8 (+42) / 4 |
| Gold banked: extraction vs victory | 91 vs 190 | 107 vs 196 | 101 vs 188 |

- **Where runs end:** of 25 deaths, 12 were on floor 5 (the hardest fight tier, just after the floor-4 exit), 7 on floor 1 (the first fight, with no upgrades) and 6 on floors 2–3. No bot died at the boss. Extractions mostly happen at the floor-6 exit with low health.
- **Elite risk/reward (all 108 runs):**

  | Elites taken | Runs | Won | Died |
  |---|---|---|---|
  | 0 | 60 | 72% | 23% |
  | 1 | 38 | 55% | 26% |
  | 2+ | 10 | 80% | 10% |

  An elite costs about 6–9 more health than a normal fight. It pays about 2.5× the gold and rarer upgrade offers. Taking elites is moderately risky and well rewarded. Runs that die early never reach an elite, so the 2+ row flatters elites.
- **Upgrades:** win rate when owned varies more between samples than between upgrades. For example, Sharpened Focus was 58% in one sample and 82% in another, and Volatile Bolts 100% and 40%, with 7–28 runs each. No upgrade is consistently weak or dominant.
  - Vitality is consistently high (82–92%). It is defensive, and the bot dies to attrition.
  - Split Bolt is rare, so it showed up in only about 3 runs per sample. There is not enough data.
  - Pairs that repeatedly won 86–100%: Vitality + Quickcast, Fleet Footed + Swift Step, Fleet Footed + Quickcast, Heavy Bolts + Vitality.
  - Lowest pairs: Sharpened Focus with Ignite or Venom (40–50%, 4–5 runs). That is too few runs to mean anything.
- **Routes:** on 300 generated maps there are about 25 distinct routes per map, but 55% of individual decisions have a single option. This includes the final step into the boss, which is always forced. Raising `branch_chance` barely changes this (49% forced at 1.0), because rooms only link to their neighbours above.

**Proposed changes. None are applied; your call after you play:**
1. **Upgrades: no changes.** The data does not support any nerf or buff, and strong pairs like Fleet Footed + Swift Step are the kind of combination you want to feel powerful.
2. **Goblin King: no change for now.** The bot never loses to him, but it reads telegraphs perfectly. Boss fights last about as long as in Milestone 2 (63 s vs 59 s) even though players arrive with about one more upgrade. If he feels too easy in your playtest, raise health from 1,100 to 1,250 (data only).
3. **First fight:** 6% of bot runs die in floor 1 with no upgrades. The Milestone 2 bot also lost runs in that room. If new players die there too, lower Goblin Warren's late spawn cap (data only).
4. **Route variety:** if routes feel like rails, let rooms connect up to 3 rooms above. This is a generator change, so the generator version would be bumped and the map tests reused.
5. **Length:** runs are at the low end of 5–10 minutes. Setting `MapConfig.rows` from 6 to 7 adds one floor (about +50 s). Data only.

**Performance** (no regressions)

| Scenario | Milestone 2 | Milestone 3 |
|---|---|---|
| Native, software GL, War Camp, last 10 s (35 enemies) | 9.9 ms, 60 draw calls | 8.1 ms, 65 draw calls |
| Native, boss | 8.4 ms, 47 draw calls | 7.5 ms, 48 draw calls |
| Native, stress (130 enemies, effect-heavy build) | 13.9 ms, 154 draw calls | 12.3 ms, 167 draw calls |
| Headless CPU only, stress | 2.3 ms | 1.8 ms |
| Chromium (SwiftShader), War Camp, 60 s | — | 36 → 33 FPS, 0 errors |
| Chromium (SwiftShader), boss, 60 s | — | 34 → 36 FPS, 0 errors |
| Chromium (SwiftShader), first fight, stable `main` vs this build, same machine | 36 FPS in fight, 21 FPS on reward screen | 37 FPS in fight, 21 FPS on reward screen |

The town and map screens run at about 25 FPS in software-rendered Chromium, and the reward screen at 21 FPS. This is the cost of text with shadows under SwiftShader. The stable build shows the same number on its reward screen, so it is not a regression, and it is negligible on a real GPU. Numbers come from a different session than Milestone 2's, so compare trends, not decimals.

**Not done or not verified**
- No human playtest of Milestone 3. Balance and pacing are hypotheses.
- **I cannot listen to audio in this environment.** I checked that every sound is generated, routed, limited and volume-controlled, and that the browser's audio context runs. I have not judged how anything sounds. Please report harsh, loud or repetitive sounds.
- Only Chromium was tested. Firefox and Safari were not.
- Expedition duration is the bot's estimate: fight time, plus 5 s per map choice and 6 s per panel.

**Known issues**
- Up to a few "ObjectDB instances leaked at exit" warnings when quitting: sounds still playing at shutdown. Harmless.
- The stable and dev builds share one browser save, because they are on the same site. Milestone 2 never writes a save, so this is not a problem yet. Later schema changes need a migration.
- Map icons for elite, treasure and rest are shapes (horns, chest, tent). The legend names them in words.
- Fight positions can differ by a pixel between replays (physics ordering). Spawns and rolls are identical.

**Next steps:** your playtest of Milestone 3, decisions 1–7 and proposals 1–5 above, then Milestone 4 (permanent character XP and levels, gold use, equipment, full save and resume).

## 2026-12-02 — Milestone 2 approved

The director playtested Milestone 2 ("fun") and approved:
- the upgrade balance pass and mechanics above, which are the new baseline;
- 45–60 s combat rooms;
- the temporary 20% post-room heal. Milestone 3 lowers it to 10% now that rest stops exist.

## 2026-12-02 — Upgrade balance pass (Milestone 2)

Director's request: balance all upgrades, preferring buffs to weak ones; nerf outliers
such as 1 HP per kill. Measured with
`bot_playtest.gd -- --eval-upgrades [--max]`. Each upgrade is played alone against
a baseline with the same seeds, in War Camp (60 s, crowd) and against the Goblin King
(time to kill). The bot gets 400 max HP so damage and healing are fully measured.
Boss time to kill is exactly repeatable; crowd numbers vary by about ±3 kills, so only
large differences count.

**Findings:**
- Bloodthirst healed about 60–70 HP per room, cancelling almost all damage.
- Heavy Bolts was worse than no upgrade, because it only added knockback.
- Split Bolt's 12° fan missed single targets: 0% faster boss at 2 stacks.
- Sharpened Focus barely helped against 20 HP goblins (still two hits).
- Arc Chain, Volatile Bolts and Shockwave Dash were weak for rares.
- Arcane Mastery, Swift Step, Piercing Bolts, Fleet Footed and Vitality were modest.

**Changes** (buffs unless marked):

| Upgrade | Before | After |
|---|---|---|
| Sharpened Focus | +20% damage | +25% damage |
| Fleet Footed | +12% move speed | +15% move speed |
| Heavy Bolts | +60% knockback | +15% damage, +40% knockback |
| Vitality | +20 max HP, heal 20 | +25 max HP, heal 25 |
| Piercing Bolts | +1 pierce | +1 pierce, +10% damage |
| Swift Step | −20% dash cooldown | −25% dash cooldown (2 stacks reach the 50% floor) |
| Arcane Mastery | −15% Burst cooldown | −20% Burst cooldown, +15% Burst damage (new `active_damage` stat) |
| Split Bolt | 12° fan | extra bolts seek the next-nearest enemies; a lone target takes all bolts (4° spread) |
| Arc Chain | 60% damage, 150 px range | 80% damage, 180 px range |
| Volatile Bolts | 14 damage, 60 px | 20 damage, 70 px |
| Shockwave Dash | 25 damage, 80 px | 40 damage, 100 px |
| **Bloodthirst (nerf)** | 1 HP per kill, max 3 stacks | 1 HP per 4 kills per stack (fractional healing paid in whole points), max 2 stacks |

Unchanged: Quickcast, Ignite, Venom. Venom stays the single-target specialist: −30%
boss time at 1 stack, but no crowd value.

**Results** (boss time to kill, baseline 80.6 s at 1 stack):

| Upgrade, 1 stack | Before | After |
|---|---|---|
| Sharpened Focus | −10% | −20% |
| Heavy Bolts | +4% | −7% |
| Piercing Bolts | 0% | −9% |
| Arcane Mastery | −3% | −12% |
| Split Bolt | −12% | −39% |

- At max stacks, Split Bolt ×2 gives −59% boss time and the most crowd kills (93 vs 63 baseline).
- Bloodthirst healing dropped to about a quarter in real rooms.
- Full expedition (8 bot runs, same seeds): 7/8 wins before and after. The average boss fight is now 59 s (68 s before), ranging 32–95 s. Health entering the boss is lower without Bloodthirst refills.
- 95 tests pass. Web export and browser smoke test pass.

**Watch in playtest:**
- Split Bolt is now the strongest rare. Trim it if it dominates.
- The bot uses Arcane Burst conservatively, so the Arcane Mastery buff is understated.

## 2026-12-01 — Milestone 2: enemy variety, upgrades, expedition, Goblin King (in progress, playable)

Branch `claude/milestone-2` (not merged). Dev build:
https://bentenggames.github.io/system-anomaly/branches/claude-milestone-2/

**Completed**
- **Enemy archetypes**, each a controller with explicit windup/attack/recovery states built from data (`EnemyBehaviorData`):
  - Goblin: chases you; answer with kiting and Arcane Burst.
  - Goblin Archer: keeps 220–360 px away, shows an aim line that locks 0.35 s before release, and fires a slow arrow. Sidestep or dash, then close in.
  - Goblin Brute: telegraphs a charge lane that locks before the charge, deals 26 damage, then is dazed for 1.5 s (2.4 s after hitting a wall). While dazed it is harmless and takes +50% damage. Sidestep, then punish.
  - Enemies only start attacks when 60 px or more inside the screen, so no attacks come from offscreen.
- **Upgrades:** 15 data files (`data/upgrades/`), 5 common, 6 uncommon and 4 rare, with stack caps of 2–5. Each upgrade is a set of stat modifiers, and combat code turns those stats into mechanics: split bolt, pierce, chain lightning, burn (refreshes), poison (stacks up to 5), kill explosions (no chain reactions), heal on kill, shockwave dash, dash and burst cooldown cuts (floored at 50%), knockback, move speed, damage, attack speed, and Vitality.
- **Reward offers:** three distinct choices weighted by rarity (60/30/12). Offers are deterministic per run and room and are never rerolled.
- **Expedition:** four rooms (Goblin Warren 45 s, Archer Nest 50 s, Brute Den 55 s, War Camp 60 s), then the boss room. Health carries over between rooms, with 20% restored after each clear. Upgrades are temporary and reset on a new run. There is a reward screen (click or press 1/2/3), room and upgrade HUD, and a result screen.
- **Goblin King:** 1,100 HP, separate 1300×850 arena, no ordinary spawns.
  - Royal Charge: lane locks before he charges.
  - Radial Volley: 20 orbs with a 4-orb safe gap that is marked green.
  - Ground Slam: 3 zones (5 in phase 2), always leaving an escape lane.
  - Summon: goblins (archers too in phase 2), capped at 8 adds.
  - Every attack ends in a vulnerable recovery: +50% damage, and he is harmless to touch.
  - Phase 2 at 50% health after a one-time roar: 0.8× tempo, double charge, double volley.
  - There are no invulnerable phases, and he only attacks from 110 px or more inside the screen.
- Arcane Burst destroys enemy projectiles. Effect nodes are capped per kind. HUD layout changed: cooldown slots moved to the bottom-left, and boss rooms show the boss bar instead of the big timer.
- Milestone 1 merged into `main` (pull request #1), with the four decisions approved. `main` publishes to the site root and branches publish to `branches/<name>/`. Verified by running the browser smoke test on the exact files Pages serves (stamp `16a10f8 · main`).

**Design decisions:** heal 20% after each room instead of rest nodes (the map comes later). Rooms last 45–60 s instead of 60–90 s to keep the 5-room run to about 5 minutes. Status effects are tinted with `modulate`, so the optimized sprite rendering is preserved.

**Tests:** 94 headless tests pass (43 new): archer distance, telegraph-before-shot, sidestep and dash dodges, no offscreen attacks, brute charge, daze and wall stun, offer rules and caps, every upgrade mechanic, room → reward → next-room transitions, carried health, restart clearing upgrades, boss telegraphs, the volley gap, slam escape (200 patterns), charge sidestep, vulnerability window, single phase-2 roar, summon cap, and a single victory.

**Bot playtest** (`tools/bot_playtest.gd`; reads telegraphs perfectly, so it is easier than a human):

| Scenario | Result |
|---|---|
| Full expedition, random picks | 7/8 wins; one death in room 1; run about 4.5–5 min; boss fight 55–91 s (average 68 s) |
| Boss only, starter build | 8/8 wins; average 92 s |
| Standing still | 0/4; dies in room 1 |

**Performance** (`tools/perf_probe.gd`, native software GL, 45 s, late averages):

| Scenario | Enemies | Frame cost | Draw calls | CPU only (headless) |
|---|---|---|---|---|
| War Camp | 35 | 9.9 ms | 60 | — |
| Boss | — | 8.4 ms | 47 | — |
| Stress: 150 cap, effect-heavy build | 131 | 13.9 ms | 154 | 2.3 ms |

No growth in cost beyond enemy count.

**Not done or not verified**
- No human playtest of Milestone 2 yet. Balance is a hypothesis.
- The browser soak (`tools/web_perf.cjs`) was not rerun on the Milestone 2 build.
- Screenshots were checked by eye before the final HUD and attack-margin fix, but not re-captured after it.
- No sound.

**Known issues and next steps**
- Archer silhouettes are small; tell them apart by the bow and hood.
- Possible tuning after your playtest: boss HP, room lengths, upgrade numbers.
- Next: playtest feedback, then Milestone 3 (town, seeded branching map, rest and extraction).

## 2026-12-01 — Milestone 1 approved and merged

- The director approved all four Milestone 1 deviations (start screen, victory
  collects remaining XP, walking through enemies, downloading the Godot engine and
  Web templates).
- Publishing changed so builds no longer overwrite each other: `main` deploys to the
  site root, and each other branch deploys to `branches/<branch-name>/`. Tested
  against a local git remote: root and branch builds coexist and gh-pages stays a
  single commit.

## 2026-12-01 — Performance fix: Web build got laggy as enemies piled up

**Report (director):** the browser build "gets really laggy".

**Cause (measured, not guessed):** every entity redrew itself each frame with
immediate-mode shapes (circles, polygons, arcs), and each shape became its own draw
call. Floor decorations cost ~200 draw calls; each goblin added ~9. WebGL draw calls
are expensive, so the frame rate fell as the horde grew. Scripts and physics were
cheap (~1 ms per frame natively late in a fight). There was no node or memory leak:
the node count plateaus.

**Fix:**
- `PlaceholderArt` rasterizes each placeholder sprite once on the CPU (cached
  textures); the player, enemies, XP orbs and bolts are now `Sprite2D`s, which the
  renderer batches. Hit flash, blink and dash glow use texture swaps and `modulate`.
- The arena floor, decorations and walls are baked into one cached texture (1 draw
  call). Decorations now use a fixed layout instead of changing every run.
- Enemy HP bars are a separate node on their own z layer, redrawn only on damage.
- HUD timer colour is assigned only when it changes.
- Added an **F3 performance overlay** (FPS, frame time, draw calls, enemies, nodes)
  and a debug-only `--invulnerable` command-line flag for soak tests.

**Measurements (same scripted 60 s encounter, before → after):**

| Measure | Before | After |
|---|---|---|
| Draw calls, early / late (≈37 enemies) | 257 / 581 | 44 / 45 |
| Primitives per frame, late | ~23,000 | ~1,000 |
| Native frame cost late, software GL (`tools/perf_probe.gd`) | 21.2 ms | 9.6 ms |
| Chromium Web build FPS, first 10 s → last 10 s (`tools/web_perf.cjs`, SwiftShader) | 20 → 12 | 30 → 26.5 |
| Worst frame hitch in the browser | up to 150 ms | ~50 ms |

The browser numbers come from software rendering (no GPU in the cloud container),
so absolute FPS is far below a real machine; the before/after trend is the point.
One-time texture baking costs ~27 ms natively at startup (behind the start screen)
and is cached for restarts. The bot playtest gives identical results before and after
(8/12 wins, same kills), so gameplay is unchanged. All 51 tests pass.

**Not verified:** frame rate on the director's own machine and GPU. Press F3 in game
to read it. Rendering at 2× pixel density (Retina) costs 4× the pixels: trivial on a
GPU, but if F3 still shows low FPS there, capping render resolution is the next lever.

## 2026-12-01 — Milestone 1: Core Combat Prototype

Branch: `claude/dreamy-galileo-vpg1sa` (not merged to `main`).

### Completed

- Godot 4.7.2 project (GL Compatibility renderer, 1280×720 canvas-items stretch,
  2D physics interpolation, nearest-neighbour filtering) with a Web export preset.
- **Arena:** 1600×1000 bounded arena with wall colliders, a following camera with
  limits and light screen shake, and placeholder cavern floor art.
- **Player:** WASD/arrows with normalized diagonals and fast acceleration/deceleration;
  Space dash (900 px/s × 0.14 s ≈ 126 px, 0.25 s invulnerability, 3 s cooldown,
  0.12 s input buffer, afterimages); 0.6 s post-hit invulnerability as the
  contact-damage cooldown; clamped health; death resolves once.
- **Magic Bolt (auto weapon):** targets the nearest targetable enemy within 420 px.
  Exact distance ties go to the lower spawn index. The weapon leads moving targets,
  and the fire rate is exact at any physics tick rate (the leftover charge is kept).
- **Arcane Burst (active, Q):** instant 90 px area blast at the mouse, clamped to
  320 px cast range, with knockback. A world-space reticle shows the target and the
  cooldown refill. 8 s cooldown.
- **Chaser enemy (Cave Goblin):** explicit SPAWNING → ACTIVE → DEAD states. A 0.7 s
  red spawn telegraph is drawn above effects; during it the enemy cannot hurt or be
  hurt. Enemies separate from each other, take knockback, flash and show HP bars.
- **Spawning:** seeded `EnemySpawner` with a linear ramp over 60 s (interval
  1.5→0.6 s, batch 1→3, alive cap 8→40). Spawns are never within 380 px of the player.
- **Pickups and score:** XP orbs with magnet radius; kills and XP counters.
- **HUD:** health bar, remaining and elapsed time with progress bar, kills, XP, dash
  and burst cooldown slots, controls hint.
- **Flow:** start screen → playing ↔ paused (Esc/P; auto-pause on focus loss) →
  victory/defeat summary → restart (R or button). Restart frees and rebuilds the
  whole encounter.
- **Data-driven tuning:** all numbers are in `data/*.tres` (typed Resources), and
  stats go through one `StatSheet`.
- **Tooling:** headless test runner, `tools/run_checks.sh`, Godot and Web-template
  installer, bot playtest, Xvfb screenshot capture, Playwright Web smoke test, and a
  GitHub Actions workflow that tests, exports and publishes to `gh-pages`. The first
  CI run on GitHub passed (51/51 tests) and created the `gh-pages` branch.
- **Cloud dev environment:** a personal Claude Code environment, `system-anomaly`,
  whose setup script runs `tools/install_godot.py --web-templates`. New sessions get
  Godot 4.7.2 and the Web templates in about 10 s. The script was run by hand in this
  session but has not yet run as a real session setup.

### Technical decisions

- **Godot 4.7.2**, the latest stable release, because no Godot was installed. The
  editor and only the Web templates are downloaded by `tools/install_godot.py`, which
  reads the 1.3 GB template bundle with HTTP range requests and fetches about 40 MB.
- **Single-threaded Web export**, so any static host works (GitHub Pages cannot send
  the COOP/COEP headers that threaded builds need).
- **GitHub Pages via a `gh-pages` branch** pushed by CI rather than the
  Actions-artifact Pages deployment. The latter only deploys from the default branch
  unless environment rules are edited, and builds from `claude/**` branches are
  needed for playtesting before merge.
- **Physics interpolation on** for smooth motion on high-refresh displays. All
  gameplay runs in `_physics_process` (fixed 60 Hz). Purely visual nodes animated in
  `_process` opt out of interpolation.
- **Spawn objects positioned before `add_child`** (`NodeUtils.add_at`). Adding a
  kinematic body and then moving it leaves a one-step "phantom" body at the parent's
  origin that can be hit. Found by a test, fixed, and covered by a regression test.
- **Player-side contact cooldown:** after any hit the player has 0.6 s of
  invulnerability, so crowds cannot deal damage every physics frame.
- **Enemy speed variance ±10%** so crowds do not move in lockstep.
- **Not hosted as a claude.ai Artifact.** I tried it: the 40 MB engine had to be split
  under the 15 MB per-file cap and reassembled in the page, which worked locally. I
  dropped it because Artifacts may only publish files that can be reviewed, and the
  compiled engine binary cannot be. GitHub Pages is the playtest route.
- **UI is built in code** (`Hud`, `MenuOverlay`) instead of hand-written `.tscn`
  layouts. This made reliable layout possible without the editor. It can be moved
  into scenes when someone iterates on layout in the editor.

### Deviations from the design docs (approved by the director on 2026-12-01)

1. **Start screen:** the game opens on a "click or press any key" prompt over the
   arena instead of dropping straight into combat. Browsers need a click for
   keyboard focus, and it keeps the timer from starting while the page loads.
2. **Victory vacuums XP:** surviving collects all XP orbs still on the floor. Defeat
   does not.
3. **Player passes through enemies** (no body-blocking). Enemies block each other.
4. **Downloads:** `START_CODING.md` says not to fetch assets or install packages
   without permission. I downloaded the official Godot editor and Web export
   templates (engine tooling, not game assets) because the director asked for
   headless testing and a Web build. No game assets were downloaded.
5. Added a **heuristic bot playtest** tool and a **screenshot tool**. These are
   test tools, not game features.

### Verification: what was actually executed

Environment: Claude Code cloud container (Linux x86_64), Godot 4.7.2 official build,
Chromium via Playwright 1.63.

| Check | Command | Result |
|---|---|---|
| Import / script parse | `godot --headless --path . --import` | no errors |
| Test suite (51 tests) | `godot --headless --path . --fixed-fps 60 -s res://tests/test_runner.gd` | 51 passed, 0 failed |
| Boot smoke test (30 simulated s) | `godot --headless --path . --fixed-fps 60 --quit-after 1800 -- --autostart` | no errors |
| Web export | `godot --headless --path . --export-release "Web" build/web/index.html` | ok (pck 95 KB, wasm 39.5 MB) |
| Browser smoke test | `node tools/web_smoke_test.cjs` | boots in Chromium (WebGL 2 via SwiftShader); click-to-start, WASD, Space, Q with mouse aim, Esc pause and R restart all worked; game canvas visible and frames changing; no console errors |
| CI on GitHub (ubuntu-24.04) | `.github/workflows/web.yml` | passed: 51/51 tests, export, published to `gh-pages` |
| All of the above | `tools/run_checks.sh --web` | passed |
| Screenshots (OpenGL under Xvfb) | `tools/capture_screenshots.gd` | ready, combat, burst, dash, pause, defeat and victory screens inspected by eye |
| Bot playtest, kiting | `bot_playtest.gd -- --runs=12 --mode=kite` | 8/12 wins; losses at 45–57 s; avg 64 kills, 5.8 hits taken |
| Bot playtest, standing still | `bot_playtest.gd -- --runs=12 --mode=idle` | 0/12 wins; avg death at 22.8 s |

Test coverage includes: input map bindings and key→action matching; every scene
instantiates; data validation (positive values, enemies slower than the player,
arena large enough for safe spawns); StatSheet formula and caps; cooldown and
movement tick-rate independence; targeting nearest/range/stable ties; spawner ramp,
alive cap, same seed → same spawns, 2000 placements never near the player; real
keyboard-action movement speed and diagonal normalization; movement, dash distance
and fire rate identical at 30/60/120 Hz physics; dash invulnerability, cooldown and
input buffer; contact damage once per cooldown; spawning enemies harmless; dash
through enemies; death once with clamped HP; Magic Bolt kills, ignores out-of-range
and spawning enemies, picks the nearest, stops at the first enemy; Arcane Burst
radius, edge overlap, cooldown and range clamp; XP orb pickup once; victory and
defeat each resolve exactly once (including die-after-win and timer-after-death);
spawns keep distance from a moving player; full 60 s encounter respects the alive
cap and banks XP = kills × 2; Esc/P pause, R restart, restart fully resets state and
frees the old encounter; result screen; HUD timer and health text.

### Not tested

- **No human playtesting has been done.** Feel and balance numbers are hypotheses.
- Not run on a real GPU, a high-refresh monitor or a real desktop OS window.
  Physics-interpolation smoothness and camera feel have not been judged by eye in
  motion.
- Web build only tested in headless Chromium, not Firefox or Safari, and not on the
  live GitHub Pages URL. The cloud container cannot reach `github.io`, and Pages must
  first be enabled in the repository settings (see README).
- Sound: none exists.

### Known issues and limitations

- Large crowds can hide the player sprite. The player draws above enemies, but a
  ring of goblins still covers most of it.
- XP orbs only fly to you within 110 px, so kills far away leave XP on the floor
  until you walk over or win. This is intended survivors-style behaviour, but worth
  playtest feedback.
- Effects and damage numbers are separate nodes, freed when done (no pooling). This
  is fine at about 40 enemies; profile before hordes grow.
- The first Web load is about 40 MB.

### Next steps (Milestone 2, after the director's playtest)

1. Apply playtest feedback to Milestone 1 tuning (`data/*.tres`).
2. Ranged enemy and charging brute with windup/attack/recovery states and readable telegraphs.
3. Room-clear reward screen offering three distinct temporary upgrades (+20% auto
   damage, +15% attack speed, +15% move speed), applied through `StatSheet`.
4. Separate Goblin King boss arena: frontal charge, radial burst with gaps, recovery
   windows, faster pattern below 50% HP, no ordinary spawns.
