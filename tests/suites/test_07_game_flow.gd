extends TestSuite
## Main scene flow: ready screen, pause, restart, result screen, HUD.

const MAIN_SCENE := "res://scenes/main.tscn"


func make_main() -> GameFlow:
	var main := (load(MAIN_SCENE) as PackedScene).instantiate() as GameFlow
	add_node(main)
	return main


func press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	tree.root.push_input(event)
	var release := InputEventKey.new()
	release.physical_keycode = key
	release.pressed = false
	tree.root.push_input(release)


func test_starts_on_ready_screen_paused() -> void:
	var main := make_main()
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.READY, "ready screen first")
	check(tree.paused, "simulation paused until the player starts")
	var elapsed := main.encounter.elapsed
	await simulate(0.5)
	check_eq(main.encounter.elapsed, elapsed, "timer does not run on the ready screen")
	press_key(KEY_ENTER)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.PLAYING, "any key starts")
	check(not tree.paused, "unpaused")


func test_escape_toggles_pause() -> void:
	var main := make_main()
	main.begin()
	await simulate(0.5)
	press_key(KEY_ESCAPE)
	await physics_frames(1)
	check_eq(main.screen, GameFlow.Screen.PAUSED, "escape pauses")
	check(tree.paused, "tree paused")
	var elapsed := main.encounter.elapsed
	await simulate(0.5)
	check_eq(main.encounter.elapsed, elapsed, "timer frozen while paused")
	press_key(KEY_P)
	await physics_frames(1)
	check_eq(main.screen, GameFlow.Screen.PLAYING, "P resumes")


func test_restart_fully_resets_encounter() -> void:
	var main := make_main()
	main.begin()
	await simulate(2.0)
	var old := main.encounter
	old.player.take_damage(30.0)
	old.kills = 5
	press_key(KEY_ESCAPE)
	press_key(KEY_R)
	await physics_frames(2)
	check(main.encounter != old, "a new encounter instance was created")
	check(not is_instance_valid(old), "old encounter freed")
	check_eq(main.screen, GameFlow.Screen.PLAYING, "playing after restart")
	check(not tree.paused, "unpaused after restart")
	var fresh := main.encounter
	check(fresh.elapsed < 0.1, "timer reset")
	check_eq(fresh.kills, 0, "kills reset")
	check_eq(fresh.xp, 0, "xp reset")
	check_near(fresh.player.health.current, 100.0, 0.001, "health reset")
	for node in tree.get_nodes_in_group(&"enemies"):
		check(fresh.is_ancestor_of(node), "only the new encounter's enemies remain")
	check_eq(main.encounters_started, 2, "two encounters started")


func test_death_shows_result_and_r_restarts() -> void:
	var main := make_main()
	main.begin()
	await simulate(0.3)
	main.encounter.player.take_damage(1000.0)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.RESULT, "result screen after death")
	check(tree.paused, "paused on result")
	check_eq(main.overlay.get_title(), "DEFEATED", "defeat title")
	press_key(KEY_R)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.PLAYING, "R restarts")
	check(not main.encounter.player.is_dead(), "fresh player")


func test_hud_reflects_state() -> void:
	var main := make_main()
	main.begin()
	await simulate(1.5)
	var expected := Hud.format_time(ceilf(main.encounter.data.duration - 1.5))
	check_eq(main.hud.get_timer_text(), expected, "remaining time shown rounded up")
	main.encounter.player.debug_invulnerable = false
	main.encounter.player.take_damage(10.0)
	await physics_frames(1)
	check_eq(main.hud._hp_bar.text, "90 / 100", "health bar text")
