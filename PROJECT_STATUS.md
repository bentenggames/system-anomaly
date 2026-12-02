# System Anomaly — Project Status

*Last updated: 2026-12-02.* Read this after `CLAUDE.md`. Then read `docs/DECISIONS.md` (approvals, decisions, rejected approaches) and `DEVLOG.md` (detailed history).

## At a glance

| Item | Value |
|---|---|
| Current milestone | **Milestone 3: town, branching map, extraction, audio.** Implemented, tested and deployed. **Awaiting the director's playtest and approval. Not merged.** |
| Working branch | `claude/milestone-3` (based on `main` at `cf6390a`) |
| Stable branch | `main`: Milestones 1 and 2 (merge commit `cf6390a`, pull request #2) |
| Dev build | https://bentenggames.github.io/system-anomaly/branches/claude-milestone-3/ |
| Stable build | https://bentenggames.github.io/system-anomaly/ (Milestone 2, no audio) |
| Next milestone | **Milestone 4: permanent character.** Do **not** start until the director approves Milestone 3 |
| Tests | 123 headless tests, all passing; `tools/run_checks.sh --web` passes |
| Human playtests | Milestones 1 and 2 (director: "fun"). Milestone 3: none yet (the director has tried the audio and upgrade-description fixes) |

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
| Enemies: goblin, archer, brute, Goblin Captain (elite), Goblin King | `scripts/enemies/`, `data/enemies/` | Stable; the Captain is new in Milestone 3 |
| Encounters and spawning (seeded per map room) | `scripts/encounter/`, `data/encounters/` | Stable |
| 15 temporary upgrades and offers | `scripts/run/upgrade_system.gd`, `data/upgrades/` | Approved Milestone 2 balance; unchanged |
| Map generator, map UI | `scripts/map/`, `scripts/ui/map_*.gd`, `MapConfig` in `data/expeditions/goblin_caverns.tres` | Generator version 1 |
| Run state, room rules, settlement | `scripts/run/` | Working |
| Save (schema 1: settings, bank, stats, history, settled IDs) | `scripts/persistence/` | Working; no active-run save |
| Town hub | `scripts/ui/town_screen.gd` | Character and inventory are placeholders |
| Audio (procedural SFX and music, buses, volumes) | `scripts/audio/` | Working on desktop and web (stream playback); levels never judged by ear |
| Tools: tests, bot playtester, perf probe, screenshots, browser smoke and perf, CI | `tests/`, `tools/`, `.github/workflows/web.yml` | Working |

## Decisions waiting for the director
- **D1. Route length.** Routes visit 7 rooms (6 + boss), but `CLAUDE.md` says "aim for 4–6 selected nodes". This was chosen to reach the 5–10 minute target with real route choices. `CLAUDE.md` is deliberately unchanged until the director decides.
- **D2. Quitting mid-expedition.** It discards the run until Milestone 4 adds resume.
- **D3. Banked XP and gold.** They have no use yet; Milestone 4 adds levels and the shop.
- **D4. Elite rewards.** Rarer offers plus gold (no item loot yet).
- **D5. Rest stop.** Heal 35%, or train one upgrade.
- **D6. Audio.** Procedural audio as the baseline. CC0 packs only with the director's permission.
- **Balance proposals (none applied; see the Milestone 3 handoff report, section 7.4):**
  1. no upgrade changes;
  2. Goblin King health 1,100 → 1,250 only if he feels too easy;
  3. a lower Goblin Warren enemy cap only if new players die in the first fight;
  4. up to 3 links per room if routes feel like rails (generator change);
  5. a 7th floor if runs feel short.

## Outstanding tasks for Milestone 3
- [ ] Director playtest. Collect feedback on routes, pacing, elites, rest, merchant, extraction, the boss, and **audio levels** (music measures quieter than effects).
- [ ] Director decisions D1–D6 and balance proposals 1–5. Apply any approved changes, rerun the checks and bot, and send a short handoff report.
- [ ] Firefox and Safari check of the dev build (only Chromium has been tested).
- [ ] After approval: open a pull request from `claude/milestone-3` to `main`, merge once CI passes, and verify that the stable build stamp and smoke test pass on the deployed root files.
- [ ] Update `CLAUDE.md` for any approved design changes (for example D1).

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

**Risks to address first:** decide D1 and D2 (they shape the checkpoints), split `GameFlow`, plan the save migration, and settle the playtest tuning.

## Milestone history

| # | Scope | Status |
|---|---|---|
| 1 | Combat prototype | Merged (#1, `16a10f8`); human-playtested |
| — | Performance fix (sprite batching) | Merged with Milestone 1; director: "much smoother" |
| 2 | Archer, brute, 15 upgrades, balance pass, 4-room expedition, Goblin King | Merged (#2, `cf6390a`); human-playtested ("fun") |
| 3 | Town, seeded map, rooms, settlement, minimal save, procedural audio | On `claude/milestone-3`; awaiting playtest |
| 4 | Permanent character, full save and resume | Not started |
| 5 | Playtest, balance, content (talents, evolutions, classes, dungeons, polish) | Not started |

**Roadmap changes (approved):**
- Combat rooms last 45–60 s instead of 60–90 s.
- Elites, treasure, events, merchants, rest and exits all arrived in Milestone 3.
- The post-fight heal is 10%.
- Audio arrived in Milestone 3 instead of Milestone 5.
