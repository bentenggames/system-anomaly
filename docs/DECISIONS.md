# System Anomaly — Decision Record

This is the permanent record of the director's approvals, technical decisions and rejected approaches, collected from the development sessions so far (2026-12-01 to 2026-12-02). A new session should read `CLAUDE.md`, `PROJECT_STATUS.md`, then this file, then `DEVLOG.md`.

**Roles.** The user is the **game director**: they give milestone briefs, playtest, and approve or reject. Claude acts as **lead developer**: it makes implementation decisions independently, flags deviations, and never merges or expands scope without approval.

## 1. Director approvals and feedback (chronological)

| Date | Approval or feedback |
|---|---|
| 2026-12-01 | Milestone 1 brief (`START_CODING.md`). Asked for: headless testing in a cloud environment; a browser-playable build; separate branches; "do not merge into main without my approval". |
| 2026-12-01 | Reported the stable URL as "site not found". Pages was then enabled (gh-pages branch, root). |
| 2026-12-01 | Reported "the game gets really laggy". Fixed by sprite batching. Feedback after the fix: "much smoother now". |
| 2026-12-01 | **Approved all four Milestone 1 deviations:** start screen; victory collects remaining XP; player walks through enemies; downloading the Godot editor and Web templates. Merged Milestone 1 (pull request #1). |
| 2026-12-01 | Milestone 2 brief. Do not implement the full map, inventory, permanent progression, equipment or hidden classes. |
| 2026-12-02 | Asked for a balance pass on all upgrades: "preferably by buffing weaker skills instead of nerfing stronger skills", but nerf outliers such as 1 HP per kill. The pass was approved. |
| 2026-12-02 | **Playtested Milestone 2: "fun".** Approved 45–60 s combat rooms and the temporary 20% post-room heal. Ordered the merge of Milestone 2 (pull request #2) after all checks pass. |
| 2026-12-02 | Milestone 3 brief. Lower the post-fight heal from 20% to 10%. Use procedural or CC0 audio, and **ask before downloading third-party asset packs**. Do not implement advanced equipment, permanent skill evolution, hidden classes, bloodlines or unique talents. **Do not merge Milestone 3 until approved.** |
| 2026-12-02 | Standing balance policy: report proposed nerfs or buffs with justification and never apply them automatically. Enjoyable human gameplay beats equal statistical performance. Rare upgrades and clever combinations may feel exceptionally powerful. Preserve the approved Milestone 2 values, `active_damage`, fractional Bloodthirst healing, Split Bolt targeting, data-driven tuning, the evaluation tool, and all regression tests. |
| 2026-12-02 | Asked for the Development Handoff Protocol and the handoff template (now in `CLAUDE.md`). |
| 2026-12-02 | Reported "when upgrading a skill it should show descriptions" (implemented), and "there is no sound" (browser audio fixed). Response: "okay good". |
| 2026-12-02 | **Playtested Milestone 3: "its good".** Approved merging Milestone 3 into `main`. **Accepted D1–D6**: 7 rooms per route; quitting mid-expedition discards the run until Milestone 4; banked XP and gold unused until Milestone 4; elite rewards = rarer offers plus gold; rest = heal 35% or train; procedural audio. |
| 2026-12-02 | Balance after the playtest: **Goblin King health 1,100 → 1,500.** The director asked for 2,200, then 1,800, then settled on 1,500, and said no re-measurement is needed. The other proposals were not applied. Merged by pull request #4 (`0f91b90`) with the director's approval. |

## 2. Permanent technical decisions

| Decision | Reason |
|---|---|
| Godot 4.7.2, typed GDScript, GL Compatibility renderer | Latest stable when the project started; Compatibility is required for WebGL 2 |
| Single-threaded (nothreads) Web export | GitHub Pages cannot send the COOP/COEP headers that threaded builds need |
| Hosting on GitHub Pages from a `gh-pages` branch pushed by CI. `main` → site root; other branches → `branches/<name with / replaced by ->/` | Playtest builds from unmerged branches are needed; the Actions-artifact Pages deploy only serves the default branch |
| Every gameplay number lives in typed Resources (`data/*.tres`); all stat maths goes through `StatSheet`: (base + flat) × (1 + percent), then clamped | Tuning without code changes; no duplicated stat logic |
| Attack speed is a rate multiplier (interval = base ÷ speed); ability cooldowns are separate durations with a 50% reduction floor | Clear separation required by `CLAUDE.md` |
| Placeholder art is rasterized once into cached textures (`PlaceholderArt`) and drawn as `Sprite2D`s; the arena floor is baked into one texture | Immediate-mode drawing cost one draw call per shape and made the browser build lag |
| Nodes are positioned **before** `add_child` (`NodeUtils.add_at`) | Adding then moving a body leaves a one-step "phantom" collision at the origin |
| Gameplay runs in `_physics_process` at a fixed 60 Hz with physics interpolation on | Frame-rate independence; smooth motion on high-refresh screens |
| Player-side contact cooldown of 0.6 s invulnerability after a hit | Crowds cannot deal damage every frame |
| Enemies use explicit state machines (spawn telegraph → move → windup → attack → recovery) and never start attacks within 60 px of the screen edge (110 px for the boss) | No unavoidable or offscreen damage |
| UI is built in code, not in `.tscn` layouts | Reliable layout without the editor. Can move to scenes later |
| The map is a seeded DAG, generator version 1; each floor is linked by a monotone lattice path plus optional non-crossing branches | No crossings, dead ends or unreachable rooms by construction. **Bump `GENERATOR_VERSION` on any generation change** |
| Every map room has its own seed. Fights, offers, events, treasure and merchant stock derive from it | Rewards can never be rerolled; Milestone 4 can restart a fight from its entry checkpoint |
| Settlement is keyed by run ID, applied exactly once, and written together with the save | `CLAUDE.md` settlement contract |
| One versioned JSON save (schema 1) at `user://system_anomaly_save.json`, with temp file, rename and `.bak`. A corrupt save uses the backup, or blocks writes until the player chooses "fresh save" (the old file is kept as `.corrupt`) | `CLAUDE.md` persistence contract |
| The active run is **not** saved in Milestone 3 (`active_run` is always null) | Milestone 3 asked for a minimal save; resume is Milestone 4 scope. Quitting is worse than dying, so it is not exploitable |
| All audio is synthesized in code (`SfxSynth`, `MusicBuilder`) through a global `Audio` service: buses Master, Music and SFX; per-sound voice limits, retrigger intervals and pitch variation | No asset downloads or licences; the director required permission before third-party packs |
| **The Web build uses stream audio playback** (`audio/general/default_playback_type.web=0`) | Godot's default web "sample" playback produced total silence with generated streams and runtime buses (measured output 0) |
| Debug-only command-line flags: `--autostart`, `--room=N`, `--invulnerable` | Soak tests, the bot and the performance probes; never reachable in normal play |
| The cloud dev environment "system-anomaly" has a setup script running `python3 tools/install_godot.py --web-templates` | New sessions get Godot 4.7.2 and the Web templates in about 10 s; verified after a container restart |

## 3. Design decisions made by the developer (accepted, or pending where marked)
- **Milestone 1:**
  - Start screen before combat, later replaced by the town.
  - Victory collects all remaining XP orbs.
  - The player passes through enemies.
  - Enemy speed varies by ±10%.
- **Milestone 2:**
  - Status effects are tinted with `modulate`, which preserves sprite batching.
  - The Goblin King has no invulnerable phases. Every attack ends in a vulnerable recovery (+50% damage taken).
  - The phase 2 roar happens exactly once.
- **Milestone 3** (accepted by the director after the playtest, decisions D1–D6):
  - Routes have 6 floors plus the boss (see deviation D1 in `PROJECT_STATUS.md`).
  - Exits are on floors 4 and 6.
  - Elite rewards are rarer offers (25/45/30) plus 38–50 gold.
  - Rest choice: heal 35%, or train an owned upgrade by one level.
  - Merchant prices: 35/55/85 gold by rarity; draught 30 gold for +30% health.
  - Five mystery events whose health costs never kill.
  - The town is named "Emberwatch", with rank slots F–S.
- **UX:**
  - Every place that grants or improves an upgrade shows its description: reward cards, merchant, treasure, train, events.
  - Number keys choose options on every panel.

## 4. Rejected approaches (and why)

| Rejected approach | Why it was rejected | What we did instead |
|---|---|---|
| Hosting the game as a claude.ai Artifact | The 40 MB engine had to be split and reassembled, and Artifacts may only publish reviewable files; a compiled engine binary cannot be reviewed | GitHub Pages |
| Actions-artifact GitHub Pages deployment | It only deploys from the default branch without editing environment rules; branch playtest builds were needed | CI pushes a single-commit `gh-pages` branch (`tools/publish_pages.sh`) |
| Threaded Web export | Needs COOP/COEP headers that Pages can't send; threads are not needed at this scale | nothreads export |
| Immediate-mode `_draw()` for every entity | One draw call per shape: 581 draw calls late in a fight and a laggy browser build | Cached sprite textures: about 45 draw calls |
| Downloading the full 1.3 GB export-template bundle | Too large and slow | HTTP range requests extract only the Web templates (about 40 MB) |
| Bloodthirst at 1 HP per kill (3 stacks) | Healed 60–70 HP per room, cancelling almost all damage (the director asked for a nerf) | 1 HP per 4 kills per stack (fractional), max 2 stacks |
| Heavy Bolts as pure knockback | Measured worse than no upgrade | +15% damage, +40% knockback |
| Split Bolt with a 12° fan | Missed single targets: 0% faster boss kills | Extra bolts seek the next-nearest enemies; a lone target takes all bolts |
| Nerfing strong upgrades to equalize win rates | The director prefers buffs, and strong combos are allowed to feel powerful | Buffs for weak upgrades; proposals reported, not applied |
| Per-fight random seeds | The same expedition did not replay the same fights, which breaks Milestone 4's restart-from-checkpoint rule | Fights seeded by their map room |
| Free random map edges with a repair pass | Hard to guarantee no crossings or dead ends | Monotone lattice paths |
| Raising `branch_chance` to give more route choices | Measured: forced decisions only fall from 55% to 49% at 1.0, because rooms only link to neighbours | Proposed, but not applied: let rooms link to up to 3 rooms above, with a generator version bump |
| Saving the active run in Milestone 3 | Outside the minimal-save scope; resume should be designed together with Milestone 4 checkpoints | `active_run` reserved and null |
| Downloading CC0 audio packs | Needs director permission, and licence tracking | Procedural audio |
| Web "sample" audio playback (the Godot 4.7 web default) | Total silence in the browser | Stream playback |
| A browser test that only checks the AudioContext state | It passed while the game was silent | The smoke test measures real output (peak ≥ 0.01) through an analyser |
| Keeping the R-key restart in the expedition flow | Conflicts with run settlement; restarting mid-run would dodge death rules | New runs start from town; the pause menu "Abandon" counts as death |
| Switching git branches in the working tree while a bot or performance run is in progress | The running Godot process reads project files from disk, so results mix both branches (it happened once; the run was discarded) | Use a separate worktree, or wait for the run to finish |
| Verifying the live `github.io` URL from the cloud container | The container's network policy blocks `github.io` | Verify by running the smoke test on the exact files in the `gh-pages` branch, and check the build stamp |

## 5. Working conventions
- **Branches:**
  - one development branch per milestone (`claude/milestone-N`); `main` is stable;
  - never merge into `main` without the director's explicit approval, and only after all checks pass;
  - merges happen through a pull request.
- **Every push** to `main` or `claude/**` runs CI and publishes a build.
- **Build stamp:** the version label shows `<commit> · <branch>`. Verify it in the published `index.pck` on the `gh-pages` branch.
- **Commit messages** end with the attribution lines that the session instructions specify. Do not put model identifiers in commits, pull requests or code.
- **Never claim a human playtest.** The bot, screenshots and smoke tests are automated checks. Audio can't be heard in the cloud container: report measured levels only.
- **Ask first** before downloading third-party assets or adding dependencies.
- **Follow the Development Handoff Protocol** in `CLAUDE.md`, and stop after each milestone for the director's approval.
