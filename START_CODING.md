# First coding prompt for Claude Code

Read `CLAUDE.md` in the project root before doing anything. Treat it as the project design and constraints. We are building System Anomaly, a persistent fantasy RPG with Vampire Survivors-style combat and branching roguelite dungeon expeditions. Use Godot 4.x and typed GDScript.

Your immediate goal is to deliver Milestone 1: a genuinely playable combat prototype, not a design document or a full RPG. Inspect the current directory, existing code, git status, and whether Godot is installed. If the directory is empty apart from the project instructions, initialize a minimal Godot project. Preserve any unrelated existing files. Use only local placeholder visuals and built-in engine features.

Implement:
1. A top-down bounded arena, camera and readable player/enemy visuals.
2. WASD/arrow movement, normalized diagonals; Space dash with cooldown and brief invulnerability; Q targeted area blast aimed at the mouse with cooldown.
3. Automatic Magic Bolt targeting nearest valid enemy within range. Projectiles, damage, enemy deaths and XP pickups.
4. One chaser enemy with timed spawning and contact damage cooldown. Ramp up enemy count during a 60-second encounter without spawning on top of the player.
5. HUD with health, elapsed/remaining time, kills, collected XP and ability cooldowns. Pause and restart controls. Win when the timer expires alive; lose at zero HP. No duplicate win/death events.
6. Use separate player, enemy, projectile and arena scenes or equivalent clean components. Centralize tunable numbers. Add straightforward comments for non-obvious logic.
7. Provide a README with launch instructions and controls, and DEVLOG.md with implemented features, limitations and next milestone. Add lightweight automated tests or headless smoke checks where practical.

Acceptance criteria: the game launches into a playable arena; movement and dash feel responsive; automatic attacks kill enemies; active blast works; the player can take damage and die; surviving the timer wins; restarting fully resets the encounter; no obvious engine errors in the available checks. Validate input mappings and scene references. Run Godot headless import and smoke checks if installed, and report what was actually executed. Do not claim manual playtesting unless you really did it.

Do not implement the branching map, permanent saves, shops, skill fusion, equipment system, multiplayer, or boss yet. These are later milestones documented in CLAUDE.md. The prototype XP counter does not need to persist. Prioritize a working game over elaborate architecture. Make reasonable decisions without repeatedly asking for permission, but flag any deviation from the design. Do not install system packages or fetch assets without permission.

Work directly in the repository and create the actual game files. At the end, provide a concise summary of files created, exact launch command, controls, validation results, remaining issues, and the next recommended milestone. Stop at Milestone 1.
