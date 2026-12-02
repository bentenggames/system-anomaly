# System Anomaly — Project Status

*Last updated: 2026-12-02.* Read this after `CLAUDE.md`. Then read `docs/DECISIONS.md` (approvals, decisions, rejected approaches) and `DEVLOG.md` (detailed history).

## At a glance

| Item | Value |
|---|---|
| Current milestone | **Milestone 4: permanent character, save and resume.** Implemented, tested and deployed to the dev build. **Not human-playtested. Not merged** |
| Working branch | `claude/milestone-4` (branched from `main` at `0ba817d`). The director chose this branch name over the session's assigned branch |
| Stable branch | `main`: Milestones 1–3 plus Goblin King 1,500 HP |
| Dev build | https://bentenggames.github.io/system-anomaly/branches/claude-milestone-4/ |
| Stable build | https://bentenggames.github.io/system-anomaly/ (Milestone 3) |
| Next step | Director playtest of Milestone 4, decisions D7–D16 and the progression-speed question (see "Decisions pending") |
| Tests | 160 headless tests, all passing; `tools/run_checks.sh --web` passes, including a browser reload-and-resume check and the dev console |
| Human playtests | Milestones 1, 2 ("fun") and 3 ("its good"). Milestone 4: none yet |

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

   It runs the import, the test suite, the boot smoke test, the Web export and the browser smoke test (which now reloads the page and resumes the saved fight).
3. Commands for the bot (including `--campaign`), performance probe, screenshots and browser soak are in the README's "Automated checks" section.
4. Verify a deployment: wait for the "Test and publish web build" workflow on the pushed commit. Then:

   ```bash
   git fetch origin gh-pages
   ```

   Extract `branches/<branch>/` from it, check that `strings index.pck` contains the commit hash, and run `node tools/web_smoke_test.cjs <that folder>`. The container cannot open `github.io` directly.
5. Never edit project files or switch branches while a bot run is reading them. Run long bot jobs from a copy of the project (for example in the scratchpad).

## Active systems

| System | Key files | State |
|---|---|---|
| Game flow (town → map → fight → reward → room panels → settlement; checkpoints; resume) | `scripts/game/main.gd` (`GameFlow`), `scripts/game/room_panels.gd` | Working. Room panels moved out; GameFlow is still about 470 lines because resume, town actions and checkpoints were added |
| Permanent character: level, XP, gold, talent, items, weapon slot | `scripts/progression/`, `data/character/`, `data/talents/`, `data/shop/` | New in Milestone 4 |
| Stat calculation | `scripts/combat/stat_sheet.gd`, `scripts/combat/player_stats.gd` | `PlayerStats` is the single builder for the player, the run and the town |
| Combat: player, dash, Magic Bolt, Arcane Burst | `scripts/player/`, `scripts/combat/` | Stable since Milestone 2 |
| Enemies: goblin, archer, brute, Goblin Captain (elite), Goblin King | `scripts/enemies/`, `data/enemies/` | Stable; Goblin King health 1,500 |
| Encounters and spawning (seeded per map room) | `scripts/encounter/`, `data/encounters/` | Stable |
| 15 temporary upgrades and offers | `scripts/run/upgrade_system.gd`, `data/upgrades/` | Approved Milestone 2 balance; unchanged |
| Map generator, map UI | `scripts/map/`, `scripts/ui/map_*.gd` | Generator version 1 (unchanged) |
| Run state, room rules, settlement | `scripts/run/` | Settlement now banks into the character |
| Save (schema 2: settings, character, history, settled IDs, active run) | `scripts/persistence/` | Full save and resume; migration from schema 1 |
| Town hub | `scripts/ui/town_screen.gd` | Character, equipment and shop tabs are real now |
| Audio (procedural SFX and music, buses, volumes) | `scripts/audio/` | Unchanged |
| Tools: tests, bot (with `--campaign`), perf probe, screenshots, browser smoke and perf, CI | `tests/`, `tools/`, `.github/workflows/web.yml` | Working |
| Developer console (` or F2, `/help`; dev builds only) | `scripts/game/dev_commands.gd`, `scripts/ui/dev_console.gd` | New (director request); 19 commands |

## Decisions pending (director)
Details and reasons in `DEVLOG.md` (Milestone 4 entry) and the handoff report.
- **D7:** Level damage (+1 per level) applies to Magic Bolt only, not Arcane Burst.
- **D8:** Shop contents and prices: Emberglass Wand (150 gold, +2 bolt damage), Burst Resonance (200 gold, Burst +25% damage and −1 s cooldown). The starting Apprentice's Wand has no bonus.
- **D9:** The talent's +10% applies once to the expedition's total XP when it ends; a defeat banks 25% of that boosted total.
- **D10:** The character is created automatically on first launch (no creation screen, no name).
- **D11:** Schema 2 uses a new file, `system_anomaly_save_v2.json`. The Milestone 3 file is migrated once and never modified, so the stable build keeps working in the same browser.
- **D12:** The whole generated map is stored in the save (not regenerated from the seed).
- **D13:** A saved expedition that can no longer be read is closed like an abandon (25% XP), with an explanation.
- **D14:** As `CLAUDE.md` specifies, quitting mid-fight restarts the fight from its entry state. **This lets a player avoid a death by closing the game during a fight.** Options are in the handoff report.
- **D15:** Checkpoint save failures show a warning on the map and retry at the next checkpoint; the settlement screen offers "Retry saving".
- **D16:** The town's "Enter" button is disabled while the save is damaged (the Enter key already was).
- **Progression speed (balance question, nothing applied):** the documented curve makes the character level very fast: about 670 XP per victory, so level 4 after one win and level 17 after twelve (bot campaign). Gold has nothing to buy after about three runs. Proposals are in `DEVLOG.md`.

## Outstanding tasks
- [ ] Director playtest of Milestone 4.
- [ ] Decide D7–D16 and the progression-speed proposals.
- [ ] Firefox and Safari check (only Chromium has been tested).
- [ ] Audio levels by ear: music measures quieter than effects.

## Known issues
- **Dev console use is not recorded:** expeditions changed with the console are not marked in the history.
- **Closing a fight to avoid death (D14):** allowed by the documented resume policy.
- **Browser save timing (unmeasured):** Godot copies `user://` to IndexedDB on the frame after a write. Reloading 2 s after a checkpoint is verified to work. Closing the tab within a fraction of a second of a checkpoint may lose that checkpoint (the game would resume at the previous one).
- **Gold sink:** after both shop items are bought, gold has no use.
- **Shutdown warnings:** "ObjectDB instances leaked at exit" (sounds still playing at that moment). Harmless; more tests now finish mid-sound, so the count is 10 instead of 2.
- **Menu frame rate:** about 21–26 FPS for menus in software-rendered Chromium (text shadows). Negligible on a GPU.
- **Fight replays:** spawns and rolls repeat exactly, but enemy positions can differ by about 1 px between replays.
- **Map health display:** health from a Vitality pick is applied when the next fight starts, so the map shows the lower value until then (since Milestone 3).
- **Map legend:** uses words for the elite, treasure and rest shapes.
- **Bot estimates:** the bot's duration is an estimate (fight time + 5 s per map choice + 6 s per panel).

## Technical debt
- `GameFlow` is still about 470 lines. A further split (input routing, screen setup) would help before Milestone 5 adds screens.
- UI and event text live in GDScript (no scenes, no localization).
- The settlement and history text formats are duplicated between the town history tab and the settlement panel.

## Next milestone: Milestone 5, playtest and balance (from `CLAUDE.md`)
Playtest and balance the full loop; add content only after the loop is fun. Future items: talents, evolutions, classes, equipment variety, multiple dungeons, audiovisual polish. **Do not start until the director approves Milestone 4.**

## Milestone history

| # | Scope | Status |
|---|---|---|
| 1 | Combat prototype | Merged (#1, `16a10f8`); human-playtested |
| — | Performance fix (sprite batching) | Merged with Milestone 1; director: "much smoother" |
| 2 | Archer, brute, 15 upgrades, balance pass, 4-room expedition, Goblin King | Merged (#2, `cf6390a`); human-playtested ("fun") |
| 3 | Town, seeded map, rooms, settlement, minimal save, procedural audio | Merged (#3, `7b5f6f5`); human-playtested ("its good") |
| — | Goblin King health 1,100 → 1,500 | Merged (#4, `0f91b90`) |
| 4 | Permanent character, full save and resume | On `claude/milestone-4`; implemented, tested, deployed; awaiting playtest |
| 5 | Playtest, balance, content (talents, evolutions, classes, dungeons, polish) | Not started |

**Roadmap changes (approved):**
- Combat rooms last 45–60 s instead of 60–90 s.
- Elites, treasure, events, merchants, rest and exits all arrived in Milestone 3.
- The post-fight heal is 10%.
- Audio arrived in Milestone 3 instead of Milestone 5.
