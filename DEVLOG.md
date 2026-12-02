# System Anomaly — Devlog

Newest entries first. Records decisions, completed work, what was and was not
tested, known issues and next steps.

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
