# System Anomaly — Short Handoff Report: Developer console for playtesting

**Date:** 2026-12-02 · **Branch:** `claude/milestone-4` (part of Milestone 4, not merged) · **Game code commit:** `29489d2`
**Dev build:** https://bentenggames.github.io/system-anomaly/branches/claude-milestone-4/

**Context for the advisor:** *System Anomaly* is a top-down action roguelite built in Godot. Milestone 4 (permanent character, save and resume) is waiting for the director's playtest; see `2026-12-02-milestone-4.md`.
- The director asked whether the lead developer can playtest. It cannot: bot runs and scripted browser checks are automated checks, not playtests.
- The director then asked for **"a dev console hidden behind a key, and /help should tell me all the commands"**, to make testing faster: give gold or XP, jump to the boss, and so on.

## 1. What changed
- **A developer console in development builds:**
  - **Opening and closing:** `` ` `` (backquote, the key left of 1) or **F2**. Esc also closes it.
  - **While open:** the game pauses, and typing never reaches the game.
  - **Input:** Up/Down recall earlier lines; the `/` before a command is optional.
  - **Availability:** in development builds (every `claude/**` branch and local builds) but **not in the stable build** (`main`). The build stamp written by CI decides.
- **`/help` lists all 19 commands:**

  | Command | Effect |
  |---|---|
  | `/status` | Character and expedition summary |
  | `/gold <amount>` | Add banked gold (negative removes) |
  | `/xp <amount>`, `/level <n>` | Bank XP (levels up) or set the level |
  | `/items`, `/item <id>` | List shop items; give one free (weapons are equipped) |
  | `/start [seed]` | In town: start an expedition, optionally with a fixed map seed |
  | `/floor <n>`, `/boss` | On the map: jump so the next room is on floor n (7 = the Goblin King) |
  | `/win`, `/die` | In a fight: win or lose it now |
  | `/god` | Toggle invulnerability in fights |
  | `/heal`, `/rungold <amount>` | During an expedition: full health; add carried gold |
  | `/upgrades`, `/upgrade <id> [levels]` | List expedition upgrades; gain one (up to its max level) |
  | `/reset confirm` | Delete the character and any expedition; settings are kept |
  | `/clear`, `/help` | Clear the console; list commands |

- **Commands use the game's own rules and save like the game does:**
  - Character changes are saved immediately and apply from the next expedition; an expedition in progress keeps the stats it started with.
  - Expedition changes are saved at the current checkpoint, but never mid-fight, so the fight's restart point stays intact.
  - `/floor` and `/boss` move the player along a legal route, so the expedition still resumes correctly after closing the game. Skipped rooms give nothing.

## 2. Numerical values, before and after
**No gameplay or balance values changed.** The console only edits the save or the expedition when the tester asks it to.

## 3. Test results
- **`tools/run_checks.sh --web`: passed.**
  - Import, **160 headless tests** (151 before; 9 new), the 30 s boot test, the Web export, and the headless-Chromium smoke test.
  - The smoke test now also opens the console with the backquote key, types `/win`, and checks that the fight ends ("Dev console: /win -> Fight won.").
- **New tests:**
  - `/help` lists every command, and each listed command exists;
  - the key opens the console and pauses a fight; Esc closes it without pausing the game;
  - the console is off in the stable build;
  - gold, XP, level and item commands are saved and survive a relaunch;
  - `/floor` and `/boss` keep the save valid, and the boss can be entered after a relaunch;
  - `/win` in a fight and against the boss; `/die` even in god mode; `/god`;
  - expedition commands save at the map checkpoint;
  - `/reset` needs "confirm" and keeps settings.
- **Visual check:** a screenshot of `/help` (all 19 commands visible).
- **Found and fixed during development:** one of my new tests stopped early but still counted as passed (it assumed the second room was a fight). Rewritten; the log is now free of script errors.

## 4. Known issues
- **Console use is not recorded:** expeditions changed with the console are not marked in the history. Mention console use in playtest feedback.
- **Non-US keyboards:** on some layouts the backquote key is awkward; use F2. F2 is covered by the headless game tests but was not tried in a browser (backquote was).
- **Commands change the real dev-build save:** `/reset confirm` starts over. The stable build's save is a separate file and is never touched.

## 5. Deployment status
- **Verified:**
  - CI ("Test and publish web build") passed on `29489d2` (the game code) and on `1994975` (this report, documentation only).
  - The `gh-pages` folder `branches/claude-milestone-4/` holds `index.pck` stamped `1994975`.
  - The browser smoke test passed on exactly those files: town, map, fight, pause, reload and resume, and the console `/win` ("Dev console: /win -> Fight won.").
  - The container cannot open `github.io` itself, so verification uses the files GitHub Pages serves.
- **Later commits** that only record this are documentation only; the game code is identical to `29489d2`.
- **Human-playtested:** no.
