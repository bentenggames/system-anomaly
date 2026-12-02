extends TestSuite
## Encounter lifecycle: single win/lose resolution, spawning safety, kills and XP.

const ENCOUNTER_SCENE := "res://scenes/encounter/encounter.tscn"


func make_encounter(duration: float, invulnerable: bool, run_seed: int = 1234) -> Encounter:
	var encounter := (load(ENCOUNTER_SCENE) as PackedScene).instantiate() as Encounter
	var data := encounter.data.duplicate() as EncounterData
	data.duration = duration
	data.random_seed = run_seed
	encounter.data = data
	add_node(encounter)
	encounter.player.debug_invulnerable = invulnerable
	return encounter


func test_victory_when_timer_expires_resolves_once() -> void:
	var encounter := make_encounter(2.0, true)
	var results: Array[int] = []
	encounter.finished.connect(func(r: Encounter.Result) -> void: results.append(r))
	await simulate(1.9)
	check(encounter.is_running(), "still running before the timer ends")
	await simulate(0.6)
	check_eq(results, [Encounter.Result.VICTORY], "one victory")
	check_near(encounter.elapsed, 2.0, 0.0001, "elapsed clamps to duration")
	check(not encounter.player.input_enabled, "player input disabled after the result")
	# Dying after winning must not produce a second result.
	encounter.player.debug_invulnerable = false
	encounter.player.take_damage(1000.0)
	await simulate(0.3)
	check_eq(results, [Encounter.Result.VICTORY], "no defeat after victory")


func test_defeat_resolves_once() -> void:
	var encounter := make_encounter(3.0, false)
	var results: Array[int] = []
	encounter.finished.connect(func(r: Encounter.Result) -> void: results.append(r))
	await simulate(0.5)
	encounter.player.take_damage(1000.0)
	await simulate(3.5)  # run past the timer: must not also win
	check_eq(results, [Encounter.Result.DEFEAT], "one defeat")
	check(encounter.elapsed < 1.0, "timer stops at death")


func test_spawns_keep_distance_from_moving_player() -> void:
	var encounter := make_encounter(12.0, true, 77)
	var too_close := [0]
	var spawned := [0]
	var min_distance := encounter.data.min_spawn_distance
	encounter.enemy_spawned.connect(func(e: Enemy) -> void:
		spawned[0] += 1
		if e.global_position.distance_to(encounter.player.global_position) < min_distance:
			too_close[0] += 1)
	for action: StringName in [&"move_right", &"move_up", &"move_left", &"move_down"]:
		Input.action_press(action)
		await simulate(3.0)
		Input.action_release(action)
	check(spawned[0] >= 10, "enemies spawned over 12 s (%d)" % spawned[0])
	check_eq(too_close[0], 0, "no spawn closer than %d px" % min_distance)


func test_full_encounter_caps_alive_and_counts_xp() -> void:
	var encounter := make_encounter(60.0, true, 2024)
	var cap := encounter.data.max_alive_end
	var over_cap := [0]
	var peak := [0]
	var spawned := [0]
	encounter.enemy_spawned.connect(func(_e: Enemy) -> void:
		spawned[0] += 1
		peak[0] = maxi(peak[0], encounter.alive_enemies)
		if encounter.alive_enemies > cap:
			over_cap[0] += 1)
	await simulate(61.0)
	check_eq(encounter.result, Encounter.Result.VICTORY, "standing still while invulnerable wins")
	check_eq(over_cap[0], 0, "alive enemies never exceed %d (peak %d)" % [cap, peak[0]])
	check(spawned[0] > 40, "pressure ramps: %d spawned" % spawned[0])
	check(encounter.kills > 15, "auto weapon kills enemies: %d" % encounter.kills)
	check_eq(encounter.xp, encounter.kills * 2, "all XP from kills is banked on victory")


func test_kill_drops_xp_that_is_collected() -> void:
	var encounter := make_encounter(30.0, true)
	await simulate(0.1)
	var chaser := encounter.data.spawn_table[0].enemy
	var enemy := encounter.spawn_enemy(chaser, encounter.player.global_position + Vector2(60, 0))
	enemy.activate_now()
	var kills_before := encounter.kills
	enemy.take_hit(999.0)
	check_eq(encounter.kills, kills_before + 1, "kill counted")
	var xp_before := encounter.xp
	await simulate(0.8)
	check(encounter.xp >= xp_before + chaser.xp_value, "orb flew to the player and XP was added")
