# System Anomaly

An original single-player, top-down 2D fantasy action RPG with survivors-style combat,
branching roguelite expeditions and a persistent adventurer. Built with **Godot 4.7.2**
and typed GDScript.

Project documents:
- Design source of truth: [`CLAUDE.md`](CLAUDE.md)
- Current status and next steps: [`PROJECT_STATUS.md`](PROJECT_STATUS.md)
- Approvals, decisions and rejected approaches: [`docs/DECISIONS.md`](docs/DECISIONS.md)
- History: [`DEVLOG.md`](DEVLOG.md)
- Handoff reports: [`docs/handoffs/`](docs/handoffs/) (format: [`HANDOFF_TEMPLATE.md`](HANDOFF_TEMPLATE.md))

**Current status: Milestone 3 complete and merged into `main` (playtested and approved).**
Start in the town of Emberwatch, enter Goblin Caverns (rank F) and climb a seeded,
branching map: fights, elite fights, treasure, mystery events, a merchant, rest stops
and exit tunnels, then the two-phase Goblin King. Rewards are banked in town when an
expedition ends (win, extraction or death). Procedural sound effects and music.
`main` holds Milestones 1–3. See [`PROJECT_STATUS.md`](PROJECT_STATUS.md).

## Play in your browser

**Stable build (`main`):** https://bentenggames.github.io/system-anomaly/

**Development builds:** every `claude/**` branch is published at
`https://bentenggames.github.io/system-anomaly/branches/<branch-name>/`, with `/` in
the branch name replaced by `-`. For example, `claude/milestone-3` is at
https://bentenggames.github.io/system-anomaly/branches/claude-milestone-3/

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
recommended). Click the game once so it has keyboard focus. Browsers only allow sound
after a click or key press, so audio starts then. The first load downloads the ~40 MB
engine; later loads come from the browser cache. The game pauses itself when the tab
loses focus during a fight.

## Controls

| Action | Keys |
|---|---|
| Move | WASD or arrow keys (diagonals are normalized) |
| Dash (short invulnerability, 3 s cooldown) | Space |
| Arcane Burst (area blast at the mouse, 8 s cooldown) | Q, aim with the mouse |
| Pause / resume a fight | Esc or P (use P if Esc exits browser fullscreen) |
| Town: enter Goblin Caverns | Enter, or click the button |
| Map: pick a highlighted room | 1–4 (left to right) or click it; hover for a preview |
| Room choices, reward cards, result screens | 1–5 or click |
| Performance overlay (FPS, draw calls) | F3 |

Magic Bolt fires automatically at the nearest enemy within range. WASD uses physical
key positions, so it also works on AZERTY and similar layouts. The pause menu can
abandon the expedition (this counts as a defeat).

## How to play

1. **Town (Emberwatch).** Enter a dungeon. Other tabs: character (banked XP and gold),
   inventory (placeholder), expedition history and settings (master, music and sound
   volume). Ranks E–S are sealed placeholders for later dungeons.
2. **Map.** Each route climbs 6 floors, then the Goblin King. Only rooms connected to
   your current room can be chosen. Every route reaches the boss and contains at least
   3 fights. Hover a room to preview it.

   | Room | What happens |
   |---|---|
   | Fight (X) | 45–60 s survival fight, then pick 1 of 3 upgrades. +14–22 gold, heals 10% |
   | Elite (horned) | Harder fight with a Goblin Captain or a brute pack. Rarer upgrade choices, +38–50 gold |
   | Treasure (chest) | +25–40 gold and a random upgrade |
   | Mystery (?) | A short event with a choice: gamble, pay, pray or walk away |
   | Merchant ($) | Buy upgrades (35/55/85 gold by rarity) or a healing draught (30 gold, +30%) |
   | Rest (tent) | Heal 35%, or train: improve one upgrade by a level |
   | Exit (^) | Leave with everything, or press on |
   | Boss (crown) | The Goblin King: telegraphed charge, volley, slam and summons; enraged at 50% |

3. **Ending an expedition.** Beating the boss or leaving through an exit banks 100% of
   the XP and gold you carry. Dying banks 25% of the XP and none of the gold. Upgrades
   always reset. Banked XP and gold do nothing yet: levels, equipment and the town shop
   arrive in Milestone 4.

**Saves.** The game saves banked XP and gold, expedition history, statistics and
settings when an expedition ends or a setting changes (desktop: Godot's
`user://system_anomaly_save.json`, with a `.bak` backup; browser: the same file in the
site's IndexedDB storage, which clearing site data erases). The stable and development
builds share one browser save because they are on the same site. An
expedition in progress is **not** saved yet: closing the game mid-expedition discards
that expedition and banks nothing. Resuming expeditions is planned for Milestone 4.
If the save file is damaged the game loads the backup, or says so and waits for you to
choose a fresh save; it never silently overwrites it.

Playtest feedback that helps most:

- **Routes:** do the choices feel meaningful? Are elites, rests, merchants and exits worth it?
- **Pacing:** how long did an expedition take? Too short, too long?
- **Difficulty:** where did you first feel pressure? Was the boss fair?
- **Sound:** too loud, too repetitive, annoying? Any sound you missed?
- **Readability:** can you always tell what's coming, where you are, and what's on cooldown?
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

Expedition metrics from a heuristic bot that plays whole expeditions through the real game flow (outcomes, boss completion, duration estimate, health before the boss, damage per encounter type, elite risk/reward, rest/merchant/exit use, upgrade and upgrade-pair win rates). It is not a substitute for human playtesting. Route policies: `random`, `greedy` (elites, treasure, events first) and `safe` (avoid elites, rest when hurt):

```bash
godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --runs=40 --route=random
```

Upgrade balance report (each upgrade alone vs. a baseline, same seeds; add `--max` for max stacks):

```bash
godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --eval-upgrades --seeds=4
```

Boss only, with the starter build (`--room=5`, one past the 4 regular fights); `--mode=idle` stands still:

```bash
godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --runs=8 --room=5
```

Performance profile of a full encounter (draw calls need a display, so use Xvfb on Linux):

```bash
xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720 -s res://tools/perf_probe.gd -- --room=4
```

Add `--stress` for 150 mixed enemies and an effect-heavy build.

Frame rate of the exported Web build in headless Chromium over a full encounter (software rendering, so compare builds rather than reading absolute FPS). `ROOM=4` (default) is War Camp, `ROOM=5` the boss:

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
| `data/enemies/*.tres` | goblin (chaser), archer, brute, Goblin Captain (elite), Goblin King: health, speed, damage, behaviour timings |
| `data/encounters/*.tres` | 4 fights, 2 elite fights, the boss room: duration, arena size, spawn ramp and tables |
| `data/upgrades/*.tres` | 15 temporary upgrades: rarity, stack cap, stat modifiers |
| `data/events/*.tres` | 5 mystery events: options, costs, chances, outcomes |
| `data/expeditions/goblin_caverns.tres` | map shape and room weights (`MapConfig`), fight pools by floor, rarity weights, gold ranges, 10% post-fight heal, 35% rest heal, merchant prices |

All stat maths goes through `StatSheet`: `(base + flat) × (1 + percent)`, then clamped.
Attack speed is a rate multiplier (interval = base interval ÷ attack speed). Ability
cooldowns are separate durations.

## Project layout

```
project.godot, export_presets.cfg   Godot project and Web export preset
scenes/        main, encounter, arena, player, enemies, projectiles, pickups
scripts/
  game/        GameFlow: town / map / fight / reward / room / settlement screens and input
  map/         MapNode, DungeonMap, MapGenerator (seeded, versioned)
  run/         RunState (one expedition), RunRules (rooms, events, merchant, rest),
               Settlement (banks rewards once per run), UpgradeSystem
  persistence/ SaveData (versioned, validated), SaveService (temp file + backup)
  audio/       AudioManager (autoload "Audio": buses, voice limits), SfxSynth, MusicBuilder
  encounter/   Encounter (timer, score, single win/lose), EnemySpawner (pure, seeded)
  player/      Player (movement, dash, damage intake), ShakeCamera
  combat/      StatSheet, Cooldown, HealthComponent, Targeting, AutoWeapon,
               Projectile, AreaBlastAbility, TargetingReticle
  enemies/     Enemy state machine, controllers (chaser, archer, brute, Goblin King),
               telegraphs, status effects
  pickups/     XpOrb
  effects/     Fx helpers, RingEffect, LineEffect, FloatingText (damage numbers)
  arena/       Arena walls and baked floor texture
  art/         PlaceholderArt: sprites rasterized once and cached (keeps draw calls low)
  ui/          TownScreen, MapScreen/MapView, ChoicePanel, RewardOverlay, Hud,
               MenuOverlay, MeterBar, CooldownSlot, PerfOverlay (F3)
  data/        Resource classes (player, weapon, ability, enemy, encounter, upgrade,
               event, expedition, map config)
  core/        NodeUtils
data/          .tres tuning files
tests/         headless test runner, suites, flow driver, combat sandbox
tools/         run_checks.sh, Godot installer, bot playtest, perf probe, web perf soak,
               screenshot capture, web smoke test
.github/workflows/web.yml   CI: test, export, publish to gh-pages
```

## Web build limitations

- Single-threaded Web build, so it works on any static host (including GitHub Pages)
  without special headers. Threads are not needed at the current scale.
- Large first download (~40 MB of engine WebAssembly). It is cached afterwards.
- Sound starts after the first click or key press (browser autoplay rules).
- Keyboard and mouse only. Touch and mobile browsers are not supported.
- Requires WebGL 2. Safari has not been tested.
- Browser shortcuts can take precedence: Esc leaves fullscreen first, so use P to pause in fullscreen.

## Credits and licences

All code, placeholder visuals, sound effects and music are original to this project.
Visuals are drawn with Godot primitives. Every sound effect (`scripts/audio/sfx_synth.gd`)
and the music loop (`scripts/audio/music_builder.gd`) is synthesized in code when the
game starts; there are no audio files and no third-party assets. The only third-party
software is the Godot Engine (MIT licence), which is downloaded by
`tools/install_godot.py` and not stored in this repository.
