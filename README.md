# System Anomaly

An original single-player, top-down 2D fantasy action RPG with survivors-style combat,
branching roguelite expeditions and a persistent adventurer. Built with **Godot 4.7.2**
and typed GDScript. Design source of truth: [`CLAUDE.md`](CLAUDE.md).

**Current status: Milestone 2 in progress on `claude/milestone-2` (playable).**
A short expedition with four rooms (goblins, archers, brutes, mixed), a choice of
3 temporary upgrades after each room (15 upgrades), and the two-phase Goblin King boss.
`main` holds Milestone 1. Progress is not saved yet (by design). See [`DEVLOG.md`](DEVLOG.md).

## Play in your browser

**Stable build (`main`):** https://bentenggames.github.io/system-anomaly/

**Development builds:** every `claude/**` branch is published at
`https://bentenggames.github.io/system-anomaly/branches/<branch-name>/`, with `/` in
the branch name replaced by `-`. For example, `claude/milestone-2` is at
https://bentenggames.github.io/system-anomaly/branches/claude-milestone-2/

Every push to `main` or a `claude/**` branch runs the *Test and publish web build*
workflow. It runs the test suite, exports the Web build and publishes it to the
`gh-pages` branch (`tools/publish_pages.sh`) without disturbing the other builds.
The version line at the bottom of the start and pause menus shows the commit and
branch you are playing.

**One-time setup (repository owner):**

1. Open the repository's **Actions** tab and wait for the first *Test and publish web
   build* run to finish (about 2–4 minutes). It creates the `gh-pages` branch.
2. Go to **Settings → Pages → Build and deployment**. Set **Source** to *Deploy from a
   branch*, **Branch** to `gh-pages`, folder `/ (root)`, then **Save**.
3. After about a minute, open the URL above.

**Browser notes:** use a desktop browser with WebGL 2 (Chrome, Edge or Firefox
recommended). Click the game once so it has keyboard focus. The first load downloads
the ~40 MB engine; later loads come from the browser cache. The game pauses itself
when the tab loses focus.

## Controls

| Action | Keys |
|---|---|
| Move | WASD or arrow keys (diagonals are normalized) |
| Dash (short invulnerability, 3 s cooldown) | Space |
| Arcane Burst (area blast at the mouse, 8 s cooldown) | Q, aim with the mouse |
| Pause / resume | Esc or P (use P if Esc exits browser fullscreen) |
| Restart | R (from the pause or result screen) |
| Start | Click or any key on the start screen |
| Choose an upgrade (reward screen) | 1, 2, 3 or click a card |
| Performance overlay (FPS, draw calls) | F3 |

Magic Bolt fires automatically at the nearest enemy within range. WASD uses physical
key positions, so it also works on AZERTY and similar layouts.

## How to play and what to look for

Survive for 60 seconds. Cave goblins spawn behind a red warning ring (harmless while
it is shown), chase you and hurt on contact. Kill them with Magic Bolt and Arcane
Burst, then walk over the gold XP diamonds. Surviving the timer wins; reaching 0 HP
loses. Either way you get a summary and can restart instantly.

Playtest feedback that helps most:

- **Movement and dash:** responsive or floaty? Is the dash distance and cooldown right?
- **Combat:** does Magic Bolt feel satisfying? Is Arcane Burst's radius, damage and cooldown worth aiming?
- **Difficulty curve:** when did you first feel pressure? Too easy, too hard, too flat?
- **Readability:** can you always tell where enemies will appear, where you are in a crowd, and what is on cooldown?
- **Anything confusing or broken.**

## Run locally (optional)

1. Install [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/) (the standard build, not .NET).
2. In the Project Manager, choose **Import**, select `project.godot`, then press **F5** to run.

Or from a terminal with Godot on your `PATH`:

```bash
godot --path .
```

## Automated checks

All checks (import, test suite, 30-second boot smoke test):

```bash
tools/run_checks.sh
```

Add the Web export and a headless-Chromium smoke test of the exported build:

```bash
tools/run_checks.sh --web
```

Run only the test suite, or one test by name:

```bash
godot --headless --path . --fixed-fps 60 -s res://tests/test_runner.gd
```

```bash
godot --headless --path . --fixed-fps 60 -s res://tests/test_runner.gd -- --filter=dash
```

Rough difficulty estimate from a heuristic bot that plays full encounters (not a substitute for human playtesting):

```bash
godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --runs=8
```

Upgrade balance report (each upgrade alone vs. a baseline, same seeds; add `--max` for max stacks):

```bash
godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --eval-upgrades --seeds=4
```

Boss only, with the starter build (`--room=5`); `--mode=idle` stands still:

```bash
godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --runs=8 --room=5
```

Performance profile of a full encounter (draw calls need a display, so use Xvfb on Linux):

```bash
xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720 -s res://tools/perf_probe.gd -- --room=4
```

Add `--stress` for 150 mixed enemies and an effect-heavy build.

Frame rate of the exported Web build in headless Chromium over a full encounter (software rendering, so compare builds rather than reading absolute FPS):

```bash
node tools/web_perf.cjs build/web 60
```

Screenshots of the real game (needs a display; on Linux use Xvfb):

```bash
xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720 -s res://tools/capture_screenshots.gd
```

To install Godot and only the Web export templates on Linux (used by CI and the cloud dev environment):

```bash
python3 tools/install_godot.py --version 4.7.2 --web-templates
```

## Tuning

Every gameplay number lives in a typed Resource under `data/`. Open it in the Godot
inspector or edit the `.tres` text directly. No code changes are needed.

| File | Contents |
|---|---|
| `data/player/player_default.tres` | HP 100, speed 200 px/s, acceleration, dash (900 px/s for 0.14 s, 0.25 s i-frames, 3 s cooldown), 0.6 s post-hit invulnerability, pickup radius |
| `data/weapons/magic_bolt.tres` | damage 10, 0.8 s interval, 420 px range, projectile speed, pierce, knockback |
| `data/abilities/arcane_burst.tres` | damage 40, radius 90, 8 s cooldown, 320 px cast range |
| `data/enemies/chaser.tres` | HP 20, speed 95 (±10%), contact damage 10, 0.7 s spawn telegraph, XP 2 |
| `data/encounters/trial_arena.tres` | 60 s, 1600×1000 arena, spawn ramp (interval 1.5→0.6 s, batch 1→3, max alive 8→40), min spawn distance 380 px, seed |

All stat maths goes through `StatSheet`: `(base + flat) × (1 + percent)`, then clamped.
Attack speed is a rate multiplier (interval = base interval ÷ attack speed). Ability
cooldowns are separate durations.

## Project layout

```
project.godot, export_presets.cfg   Godot project and Web export preset
scenes/        main, encounter, arena, player, enemies, projectiles, pickups
scripts/
  game/        GameFlow: ready / playing / paused / result screens, restart
  encounter/   Encounter (timer, score, single win/lose), EnemySpawner (pure, seeded)
  player/      Player (movement, dash, damage intake), ShakeCamera
  combat/      StatSheet, Cooldown, HealthComponent, Targeting, AutoWeapon,
               Projectile, AreaBlastAbility, TargetingReticle
  enemies/     Enemy state machine (spawning, active, dead), SpawnTelegraph
  pickups/     XpOrb
  effects/     Fx helpers, RingEffect, FloatingText (damage numbers)
  arena/       Arena walls and baked floor texture
  art/         PlaceholderArt: sprites rasterized once and cached (keeps draw calls low)
  ui/          Hud, MenuOverlay, MeterBar, CooldownSlot, PerfOverlay (F3)
  data/        Resource classes: PlayerData, WeaponData, ActiveAbilityData, EnemyData, EncounterData
  core/        NodeUtils
data/          .tres tuning files
tests/         headless test runner, suites, combat sandbox
tools/         run_checks.sh, Godot installer, bot playtest, perf probe, web perf soak,
               screenshot capture, web smoke test
.github/workflows/web.yml   CI: test, export, publish to gh-pages
```

## Web build limitations

- Single-threaded Web build, so it works on any static host (including GitHub Pages)
  without special headers. Threads are not needed at the current scale.
- Large first download (~40 MB of engine WebAssembly). It is cached afterwards.
- No audio yet; none is implemented.
- Keyboard and mouse only. Touch and mobile browsers are not supported.
- Requires WebGL 2. Safari has not been tested.
- Browser shortcuts can take precedence: Esc leaves fullscreen first, so use P to pause in fullscreen.

All code and placeholder visuals are original and drawn with Godot primitives; no
external assets are used.
