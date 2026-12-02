# System Anomaly — Project Memory

## Project vision
Build an original single-player, top-down 2D fantasy action RPG with survivors-style combat, branching roguelite expeditions, and a persistent character. The fantasy is becoming an exceptionally powerful adventurer through rare talents, skill evolution, and intelligent build choices. Inspirations: Vampire Survivors (automatic attacks and hordes), Slay the Spire (branching encounter maps), and Daydreaming Prodigy (fantasy progression themes). Shogun Showdown is an earlier explored direction, not the selected combat model. Do not copy protected characters, stories, art, audio, or code. Working title: System Anomaly.

## Decisions and priorities
- Engine: Godot 4.x, typed GDScript, desktop PC, keyboard/mouse, offline single-player. Use the installed Godot version; avoid dependencies and paid assets.
- Presentation: top-down 2D, readable pixel-art-inspired placeholders first. Gameplay before polish.
- Combat: real-time movement, automatic weapons, manual dash and one active ability. Bosses use telegraphed attacks, positioning and vulnerability windows. No separate turn-based mode.
- Progression: permanent adventurer + temporary expedition build. Death matters but never deletes the character or secured gear.
- Scope: build a tiny complete vertical slice before adding content. All numbers below are initial tuning hypotheses, not final balance.

## Core loop
Town → choose dungeon → select a connected encounter on a generated branching map → fight / choose rewards / rest → defeat boss or extract at a designated node → bank rewards in town → equip and upgrade → unlock harder dungeons.

Regular encounters last 45–60 seconds (director-approved after the Milestone 2 playtest); an initial expedition should take about 5–10 minutes. Combat rooms are bounded arenas. Health carries between nodes; each won fight restores 10% of max health (20% in Milestone 2, lowered by the director in Milestone 3 once rest stops existed); rest restores more. Clearing a room pauses combat and offers three distinct temporary upgrades. The player chooses one. Experience orbs earned inside combat may contribute to run XP; avoid adding a second competing upgrade UI in the first prototype.

## Combat contract
- WASD or arrows move; Space dashes; Q uses the equipped active ability; Escape pauses. Normalize diagonal movement. Support input remapping later.
- Default automatic weapon targets nearest valid enemy within range, with stable tie-breaking. Other weapons can use directional, area or orbit targeting.
- Dash grants a short invulnerability window and has a cooldown. Active ability targets the mouse in the prototype; show targeting and cooldown clearly.
- Enemies have explicit move, windup, attack and recovery states where appropriate. Telegraphs must be visible above effects and provide an actionable safe area. Avoid unavoidable damage and offscreen attacks.
- Contact damage uses a cooldown, not every physics frame. Clamp health; death and encounter completion must resolve only once.
- Later builds can include six auto skills, two actives and one ultimate; prototype uses one auto weapon, one active and dash.

## Boss design
A boss is not a large ordinary enemy. It tests positioning while letting strong builds shorten encounters. Do not impose long mandatory invulnerability phases that invalidate DPS.
First boss: Goblin King. Example mechanics: clearly marked frontal charge, radial projectile burst with gaps, short recovery after attacks; at 50% HP add a new pattern or faster cadence. Use distinct telegraphs, consistent timing, and a brief exposed damage-bonus window. No required damage type; all legal builds can win. A strong build can still kill quickly. Boss room is a separate arena; ordinary enemy spawning is disabled unless the boss explicitly summons adds. Winning grants a secured progression reward after settlement.

## Progression and economy
| Layer | Examples | Lifetime |
|---|---|---|
| Profile | discovered talents/classes, settings | across characters |
| Character | level, XP, base stats, secured equipment, unlocked skills, class, talent, gold, dungeon access | across expeditions |
| Expedition | current HP, map, route, temporary upgrades, unbanked XP/gold/items | current run |

Prototype: permanent level, gold, one gear slot, one permanent skill upgrade, one fixed talent. Later: strength/intelligence/vitality/agility, equipment rarities, unique talents, skill fusion, mastery, hidden classes, bloodlines and titles. Avoid implementing these later systems now.

Initial balance: HP 100, auto attack damage 10, interval 0.8 s, movement 200 px/s; dash cooldown 3 s; active cooldown 8 s. Make all values editable in data. Character level grants +5 max HP and +1 base damage; level threshold starts at 100 XP, increasing by 50 per level. Permanent upgrades are modest and dungeon ranks create new challenges. Older dungeons should not silently scale to character level. Prevent infinite farming exploits later via reduced rewards for trivial encounters, not hidden enemy scaling.

Temporary upgrades: +20% auto damage, +15% attack speed, +15% move speed, +1 projectile (only when implemented), +10% area (only when implemented). Offer only implemented upgrades; cap cooldown reduction and movement speed. Temporary upgrades reset after any expedition end. Permanent skill unlocks expand loadout options, not unlimited simultaneous abilities.

### Settlement rules (chosen defaults)
- Successful boss clear: bank 100% of unbanked XP, gold and loot; unlock next dungeon if applicable.
- Voluntary extraction at a designated extraction/rest node: bank 100% of accumulated XP, gold and loot, no boss unlock.
- Death: bank 25% of earned XP (round down); lose all unbanked gold and loot; retain all previously secured progression, equipment and skills. Return to town at full health.
- Never bank temporary blessings. Apply settlement exactly once per run ID, even after crash or reload. All accumulated rewards are pending until settlement.

## Map and content
Generate a seeded directed acyclic graph with forward-only edges, no unreachable nodes, and at least one path from start to boss. Map moves upward visually. First dungeon: Goblin Caverns, F-rank. Start → branching combat rooms → rest or elite/combat → boss. Each route visits 7 rooms: 6 floors, then the boss (approved by the director after the Milestone 3 playtest, replacing the original 4–6 nodes; non-fight rooms are short, so this fits the 5–10 minute target); every path reaches boss unless voluntarily extracted. Only connected next nodes may be selected. Milestone 3 (director request) adds elite fights, treasure, mystery events, merchants, rest stops (heal or train an upgrade) and designated extraction nodes. Later add hidden dungeons and awakening shrines. One map UI, no traversable overworld in prototype; town is a menu.

Prototype enemies: chaser, ranged enemy, charging brute. Boss: Goblin King. Auto weapon: Magic Bolt. Active: targeted area blast. Starting talent: Adventurer's Instinct (e.g. +10% XP, applied once to earned XP). Prototype gear: one weapon upgrade bought in town for gold. Keep content original and easy to extend.

## Architecture
Separate simulation from UI; prefer small scenes and composition over deep inheritance. Suggested layout (adapt to existing project):
- `project.godot`, `scenes/` (town, map, arena, player, enemies, projectiles, reward screen), `scripts/` (combat, run, progression, persistence, UI), `data/` (Resources for weapon/enemy/upgrade/dungeon definitions), `tests/`, `README.md`.
- Game flow controller owns state transitions: town, map, combat, reward, settlement. Run state owns map seed, node, completed nodes, health and temporary stats. Character state owns permanent values. Combat entities do not directly write saves or mutate permanent progression.
- Use signals for events such as death, XP pickup and encounter cleared. Prefer typed custom Resources for static content and plain serializable values for saved state. Use delta-based movement, collision layers and masks. Avoid per-enemy searches of all nodes every frame; optimize only after profiling. Consider object pooling and spatial queries once hordes require them.
- Centralize stat calculation (base + additive bonuses, then multiplicative modifiers); clearly define attack speed versus cooldown. No duplicated stat logic in UI.
- Generate placeholder visuals with Godot primitives or simple local assets. No external asset download is required.

## Persistence contract
Use `user://` not project directory. One versioned JSON save envelope for the prototype is preferable to multiple files because character and run settlement must commit together. Logical sections: profile, character, active_run (nullable), last settlement/run ID, schema_version. Write a temp file then replace using a platform-appropriate checked rename; retain previous valid backup and handle errors. Do not silently overwrite a corrupt save with defaults. Validate loaded types/ranges and provide readable errors. Save after character creation, equipment changes, map generation, each node selection/entry checkpoint, reward selection, and expedition settlement.
- Save run ID, seed, generated graph (or deterministic regeneration with generator version), current node, visited nodes, pending rewards, run stats, upgrade choices where pending, and RNG state or deterministic per-node seed.
- MVP resume policy: resume at the last safe encounter-entry checkpoint or map/reward screen; quitting mid-combat restarts that encounter from its saved entry state. Never retain partial loot from a restarted battle; never reroll an already offered reward. Clearly disclose this behavior to players. Exact mid-combat resume is deferred.
- On death/win/extraction, settle permanent state and clear active run in one saved transaction. Track the settled run ID and prevent double rewards. If saving fails, show error and allow retry instead of silently continuing.

## Delivery milestones
1. **Combat prototype:** one arena, player movement, dash, automatic weapon, active blast, one chaser, timed waves, HP, death/restart, simple win screen. Playable with placeholders.
2. Add ranged enemy, brute, and three temporary upgrade choices; add a separate boss encounter with telegraphs and recovery.
3. Town, branching seeded map, rest/extract, combat-to-map flow, complete dungeon loop.
4. Permanent character XP/gold/equipment, settlement, versioned save/load, restart and resume tests.
5. Playtest and balance; add content only after the loop is fun. Future: talents, evolutions, classes, equipment variety, multiple dungeons, audiovisual polish.

## Acceptance tests for complete vertical slice
- A fresh player can enter town, start a dungeon, choose a legal path, complete combat, select an upgrade, beat boss and return to town.
- Movement, attack intervals, dash and cooldowns behave consistently at different frame rates; no duplicate death/reward signals.
- Map has no dead ends/unreachable nodes; illegal node selection fails; same seed and generator version produce same graph.
- Temporary upgrades disappear on settlement; permanent level/gold/equipment persist after closing and reopening the game.
- Death banks exactly 25% of pending XP and no pending gold/loot; extraction and win bank exactly once.
- Quit/relaunch resumes the documented safe checkpoint with no duplicate loot or reward rerolls. Corrupt primary save uses valid backup or reports a recoverable error.
- Boss telegraphs are readable and all starter builds can win without relying on random luck.

## Working agreement for Claude
Read this file at the start of each coding session, then `PROJECT_STATUS.md`, `docs/DECISIONS.md` (approvals, decisions, rejected approaches) and the latest `DEVLOG.md` entries. Inspect existing repository and git status before modifying anything. Do not overwrite unrelated user work or introduce large dependencies without approval. Follow the next incomplete milestone, not the entire roadmap at once. Keep code readable and typed; do not add speculative systems. Run available headless checks/tests and report exact commands, results, and limitations; never claim playtesting if not performed. If Godot is unavailable, still create valid project files and describe how to run locally. Maintain a short `DEVLOG.md` with decisions, completed features, known bugs, and next steps. Update this memory file only for actual agreed design changes, not unapproved scope expansion. Commit and push completed work to the milestone branch as the handoff protocol requires; never merge into `main` without the director's explicit approval.

## Permanent technical decisions (details and rejected alternatives in `docs/DECISIONS.md`)
- **Roles and branches:**
  - The user is the game director: they approve milestones, playtest, and decide balance changes. Claude is lead developer.
  - One branch per milestone (`claude/milestone-N`). `main` is the stable branch, changed only by an approved merge through a pull request.
- **Builds and verification:**
  - Every push to `main` or `claude/**` runs CI (`.github/workflows/web.yml`) and publishes to the `gh-pages` branch: `main` goes to the site root, other branches to `branches/<branch-with-dashes>/`.
  - The cloud container cannot open `github.io`. Verify a deployment by smoke-testing the files on `gh-pages` and checking the commit stamp in `index.pck`.
- **Web export:** single-threaded (GitHub Pages cannot send COOP/COEP headers), GL Compatibility renderer, **stream audio playback** (`audio/general/default_playback_type.web=0`). Sample playback was silent.
- **Rendering:** placeholder art is rasterized once into cached textures and drawn as `Sprite2D`s; the arena floor is baked into one texture. Do not return to per-entity `_draw()` (it caused severe browser lag). Position nodes before `add_child` (`NodeUtils.add_at`).
- **Data:**
  - All tuning lives in typed Resources under `data/`.
  - All stats go through `StatSheet`: (base + flat) × (1 + percent), then clamped.
  - Cooldown reductions have a 50% floor.
  - Movement speed is capped at 320 px/s.
- **Map:**
  - Seeded DAG built from non-crossing lattice paths, `GENERATOR_VERSION` 1. Bump the version on any generation change.
  - Each room has its own seed, which drives the fight, offers, events, treasure and merchant stock. Rewards are never rerolled.
- **Saves:**
  - One JSON envelope: temp file → rename, `.bak`. `main` uses schema 1; Milestone 4 (`claude/milestone-4`, awaiting approval) uses schema 2 in `system_anomaly_save_v2.json` and migrates schema 1 without modifying it.
  - A corrupt save blocks writes; it is never silently overwritten.
  - Settlement is applied once per run ID.
  - `active_run` is null on `main`. Milestone 4 saves it at every checkpoint (`RunSerializer`, whole map stored).
- **Audio:** procedural only (`SfxSynth`, `MusicBuilder`, autoload `Audio`), with buses Master, Music and SFX. Ask the director before downloading any third-party asset pack.
- **Balance policy:**
  - Report proposed nerfs or buffs with evidence; never apply them automatically. Prefer buffing weak options to nerfing strong ones.
  - Enjoyable human play beats equal statistics. Rare upgrades and clever combinations may feel exceptionally powerful.
  - The Milestone 2 upgrade values are the approved baseline.
- **Honesty:**
  - Bot runs, screenshots and smoke tests are automated checks, not playtests.
  - Audio cannot be heard in the cloud container: report measured output only.

## Development Handoff Protocol
The director shares handoff reports with a separate game design advisor who has no access to the coding session or the repository, so every report must be self-contained.

After every completed milestone or significant development task:
1. Run the relevant tests (normally `tools/run_checks.sh --web`, plus the bot or performance tools when balance or rendering changed).
2. Update `DEVLOG.md`.
3. Update `README.md` if necessary.
4. Commit the completed work and push it to the working branch.
5. Verify the deployment where applicable: CI passed, the published build stamp matches the commit, and the smoke test passes on the deployed files.
6. Generate a comprehensive development handoff report following `HANDOFF_TEMPLATE.md`, and save it as `docs/handoffs/<YYYY-MM-DD>-<topic>.md`.
7. Stop and wait for the director's playtesting and design approval before starting the next milestone.

For minor changes and balance adjustments, write a shorter report covering the changes, numerical values (before and after), test results, known issues and deployment status.

Never omit failed tests, unverified functionality, or deviations from the established design. Always distinguish implemented, tested, deployed and human-playtested functionality.

## Current status
See `PROJECT_STATUS.md` for details.
- Milestones 1, 2 and 3 are human-playtested, approved and merged into `main` (stable build https://bentenggames.github.io/system-anomaly/). Goblin King health 1,500 is merged (#4).
- **Milestone 4 (permanent character, full save and resume) is implemented, tested and deployed on `claude/milestone-4`** (dev build https://bentenggames.github.io/system-anomaly/branches/claude-milestone-4/). It is not human-playtested or merged. Decisions D7–D16 and a progression-speed balance question await the director.
- Save schema 2 lives in `user://system_anomaly_save_v2.json`; the Milestone 3 file is migrated once and never modified.
- Latest handoff reports: `docs/handoffs/2026-12-02-milestone-4.md` (milestone) and `docs/handoffs/2026-12-02-dev-console.md` (developer console: `` ` `` or F2, `/help`, dev builds only).
- Install Godot headless with `python3 tools/install_godot.py --web-templates`; run all checks with `tools/run_checks.sh --web`.
- Working title, balance numbers, engine and settlement rules are recommended defaults; revise after playtesting or explicit director direction.
