# System Anomaly — Project Status

*Last updated: 2026-12-02.* Read this after `CLAUDE.md`. Then read `docs/DECISIONS.md` (approvals, decisions, rejected approaches) and `DEVLOG.md` (detailed history).

## At a glance

| Item | Value |
|---|---|
| Current milestone | **Milestone 3: town, branching map, extraction, audio.** Human-playtested ("its good"), approved and merged into `main`. Milestone 4 not started |
| Working branch | `claude/goblin-king-hp`: Goblin King health 1,500, **not merged**. Milestone 3 was merged into `main` (#3, `7b5f6f5`). Milestone 4 will use `claude/milestone-4` |
| Stable branch | `main`: Milestones 1–3 |
| Dev build | https://bentenggames.github.io/system-anomaly/branches/claude-milestone-3/ |
| Stable build | https://bentenggames.github.io/system-anomaly/ (Milestone 3) |
| Next milestone | **Milestone 4: permanent character.** Do **not** start until the director asks |
| Tests | 123 headless tests, all passing; `tools/run_checks.sh --web` passes |
| Human playtests | Milestones 1, 2 ("fun") and 3 ("its good") |

## Getting started in a fresh session
1. Install Godot. The cloud environment "system-anomaly" does this automatically. Otherwise:

   ```bash
   python3 tools/install_godot.py --web-templates
   ```

   This installs Godot 4.7.2 to `/opt/godot` and links it at `/usr/local/bin/godot`.
2. Import the project and run every check:

   ```bash
   tools/run_checks.sh --web
   ```

   It runs the import, the test suite, the boot smoke test, the Web export and the browser smoke test.
3. Commands for the bot, performance probe, screenshots and browser soak are in the README's "Automated checks" section.
4. Verify a deployment: wait for the "Test and publish web build" workflow on the pushed commit. Then:

   ```bash
   git fetch origin gh-pages
   ```

   Extract `branches/<branch>/` from it, check that `strings index.pck` contains the commit hash, and run `node tools/web_smoke_test.cjs <that folder>`. The container cannot open `github.io` directly.

## Active systems

| System | Key files | State |
|---|---|---|
| Game flow (town → map → fight → reward → room panels → settlement) | `scripts/game/main.gd` (`GameFlow`) | Working. About 460 lines; split before Milestone 4 |
| Combat: player, dash, Magic Bolt, Arcane Burst, stats | `scripts/player/`, `scripts/combat/` | Stable since Milestone 2 |
| Enemies: goblin, archer, brute, Goblin Captain (elite), Goblin King | `scripts/enemies/`, `data/enemies/` | Stable; the Captain is new in Milestone 3; Goblin King health 1,500 on `claude/goblin-king-hp` (1,100 on `main`) |
| Encounters and spawning (seeded per map room) | `scripts/encounter/`, `data/encounters/` | Stable |
| 15 temporary upgrades and offers | `scripts/run/upgrade_system.gd`, `data/upgrades/` | Approved Milestone 2 balance; unchanged |
| Map generator, map UI | `scripts/map/`, `scripts/ui/map_*.gd`, `MapConfig` in `data/expeditions/goblin_caverns.tres` | Generator version 1 |
| Run state, room rules, settlement | `scripts/run/` | Working |
| Save (schema 1: settings, bank, stats, history, settled IDs) | `scripts/persistence/` | Working; no active-run save |
| Town hub | `scripts/ui/town_screen.gd` | Character and inventory are placeholders |
| Audio (procedural SFX and music, buses, volumes) | `scripts/audio/` | Working on desktop and web (stream playback); levels never judged by ear |
| Tools: tests, bot playtester, perf probe, screenshots, browser smoke and perf, CI | `tests/`, `tools/`, `.github/workflows/web.yml` | Working |

## Decisions
- **D1–D6 were accepted by the director on 2026-12-02:**
  - D1: 7 rooms per route (6 floors + boss);
  - D2: quitting mid-expedition discards the run until Milestone 4;
  - D3: banked XP and gold unused until Milestone 4;
  - D4: elite rewards = rarer offers plus gold;
  - D5: rest = heal 35% or train;
  - D6: procedural audio.
- **Balance after the Milestone 3 playtest (director):**
  - Goblin King health 1,100 → **1,500**, on branch `claude/goblin-king-hp`. It needs the director's approval to merge into `main`.
  - The other proposals were not applied: upgrades, first fight, map branching and floor count are unchanged.

## Outstanding tasks
- [ ] Director approval to merge `claude/goblin-king-hp` (Goblin King 1,500 HP) into `main`. It is not re-measured at 1,500; the director said that is not needed.
- [ ] Firefox and Safari check (only Chromium has been tested).
- [ ] Audio levels by ear: music measures quieter than effects.

## Known issues
- **Shutdown warnings:** a few "ObjectDB instances leaked at exit" warnings appear on quit (sounds still playing at that moment). Harmless.
- **Shared browser save:** stable and dev builds share one browser save (same site). This is harmless now, because Milestone 2 never saves. Plan migrations or separate save names.
- **Menu frame rate:** about 21–26 FPS for menus in software-rendered Chromium (text shadows). The stable build behaves the same; negligible on a GPU.
- **Fight replays:** spawns and rolls repeat exactly, but enemy positions can differ by about 1 px between replays.
- **Map legend:** uses words for the elite, treasure and rest shapes.
- **Smoke-test gap:** the "1 started a fight" check is weak (the map animates). Other checks cover it.
- **Bot estimates:** the bot's duration is an estimate (fight time + 5 s per map choice + 6 s per panel).

## Technical debt
- Split `GameFlow` (room panels, settlement and save handling) before Milestone 4 adds screens.
- UI and event text live in GDScript (no scenes, no localization).
- The save needs a migration path from schema 1 once Milestone 4 adds the character and active run.

## Next milestone: Milestone 4, permanent character (from `CLAUDE.md`, not started)
- **Character XP and levels:** each level grants +5 max HP and +1 base damage. The first level needs 100 XP; each later level needs 50 more.
- **Gold:** spent on one weapon upgrade in town (one gear slot), and one permanent skill upgrade.
- **Talent:** the fixed "Adventurer's Instinct" (+10% XP, applied once to earned XP).
- **Saves:** full versioned save and load with an active run. Resume at a safe checkpoint: map or reward screen, or fight entry (a fight restarts from its seed). Never reroll rewards or keep partial loot.
- **Tests:** restart and resume tests; the corrupt-save backup path.
- **Settlement:** applies to the character (levels, gold); temporary upgrades are still never banked.
- **Out of scope:** advanced equipment, skill evolution, hidden classes, bloodlines and unique talents remain excluded.

**Risks to address first:** split `GameFlow`, plan the save migration from schema 1, and settle the open balance proposals.

## Milestone history

| # | Scope | Status |
|---|---|---|
| 1 | Combat prototype | Merged (#1, `16a10f8`); human-playtested |
| — | Performance fix (sprite batching) | Merged with Milestone 1; director: "much smoother" |
| 2 | Archer, brute, 15 upgrades, balance pass, 4-room expedition, Goblin King | Merged (#2, `cf6390a`); human-playtested ("fun") |
| 3 | Town, seeded map, rooms, settlement, minimal save, procedural audio | Merged; human-playtested ("its good") |
| 4 | Permanent character, full save and resume | Not started |
| 5 | Playtest, balance, content (talents, evolutions, classes, dungeons, polish) | Not started |

**Roadmap changes (approved):**
- Combat rooms last 45–60 s instead of 60–90 s.
- Elites, treasure, events, merchants, rest and exits all arrived in Milestone 3.
- The post-fight heal is 10%.
- Audio arrived in Milestone 3 instead of Milestone 5.
