extends TestSuite
## Expedition flow: room -> reward -> next room -> ... -> boss -> result.

const MAIN_SCENE := "res://scenes/main.tscn"


func make_main() -> GameFlow:
	var main := (load(MAIN_SCENE) as PackedScene).instantiate() as GameFlow
	add_node(main)
	return main


func press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		tree.root.push_input(event)


## Ends the current room as a win on the next physics step.
func win_room(main: GameFlow) -> void:
	main.encounter.player.debug_invulnerable = true
	main.encounter.elapsed = main.encounter.data.duration


func _find(main: GameFlow, id: StringName) -> UpgradeData:
	for upgrade in main.expedition.upgrade_pool:
		if upgrade.id == id:
			return upgrade
	return null


func test_clearing_a_room_offers_three_upgrades() -> void:
	var main := make_main()
	main.begin()
	await simulate(0.2)
	win_room(main)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.REWARD, "reward screen after a cleared room")
	check(tree.paused, "combat paused while choosing")
	check_eq(main.reward_overlay.card_count(), 3, "three cards")
	var offer := main.run.get_offer()
	press_key(KEY_2)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.PLAYING, "choosing starts the next room")
	check_eq(main.run.room_index, 1, "advanced to room 2")
	check_eq(main.encounter.data, main.expedition.encounters[1], "room 2 data loaded")
	check_eq(main.run.stacks_of(offer[1].id), 1, "the second card's upgrade was taken")
	check(main.hud.get_room_text().begins_with("ROOM 2/5"), "HUD shows the room (%s)" % main.hud.get_room_text())


func test_health_carries_over_with_partial_heal() -> void:
	var main := make_main()
	main.begin()
	main.encounter.player.take_damage(50.0)
	await simulate(0.1)
	win_room(main)
	await physics_frames(2)
	check_near(main.run.health, 70.0, 0.01, "50 left + 20% of 100 restored")
	main.choose_upgrade(0)
	await physics_frames(1)
	var expected := minf(70.0 + main.run.stacks_of(&"vitality") * 25.0, main.encounter.player.health.max_health)
	check_near(main.encounter.player.health.current, expected, 0.01, "next room starts with the carried health")


func test_chosen_upgrade_is_active_in_the_next_room() -> void:
	var main := make_main()
	main.begin()
	await simulate(0.1)
	main.run.pending_offer = [_find(main, &"split_bolt"), _find(main, &"ignite"), _find(main, &"quickcast")]
	win_room(main)
	await physics_frames(2)
	main.choose_upgrade(0)
	await physics_frames(1)
	check_eq(main.encounter.player.stats.get_int(StatSheet.PROJECTILE_COUNT), 2, "Split Bolt applied to the new room's player")
	check_eq(main.run.pending_offer.size(), 0, "offer consumed")


func test_boss_victory_completes_the_expedition() -> void:
	var main := make_main()
	main.begin()
	main.jump_to_room(main.run.room_count() - 1)
	await physics_frames(2)
	check(main.encounter.is_boss_room(), "last room is the boss room")
	check(main.hud.is_boss_bar_visible(), "boss bar shown")
	main.encounter.player.debug_invulnerable = true
	main.encounter.boss.activate_now()
	main.encounter.boss.take_hit(100000.0)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.RESULT, "result screen")
	check_eq(main.run_result, Encounter.Result.VICTORY, "run won")
	check_eq(main.overlay.get_title(), "EXPEDITION COMPLETE", "victory title")


func test_defeat_ends_run_and_restart_clears_temporary_upgrades() -> void:
	var main := make_main()
	main.begin()
	await simulate(0.1)
	win_room(main)
	await physics_frames(2)
	main.choose_upgrade(0)
	await physics_frames(1)
	check_eq(main.run.owned().size(), 1, "one upgrade owned")
	main.encounter.player.debug_invulnerable = false
	main.encounter.player.take_damage(1000.0)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.RESULT, "defeat ends the run")
	check_eq(main.overlay.get_title(), "DEFEATED", "defeat title")
	press_key(KEY_R)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.PLAYING, "R starts a new run")
	check_eq(main.run.room_index, 0, "back to room 1")
	check_eq(main.run.owned().size(), 0, "temporary upgrades are gone")
	check_eq(main.encounter.player.stats.get_int(StatSheet.PROJECTILE_COUNT), 1, "player stats back to base")


func test_reward_keys_ignored_during_combat() -> void:
	var main := make_main()
	main.begin()
	await simulate(0.1)
	press_key(KEY_1)
	await physics_frames(2)
	check_eq(main.run.room_index, 0, "number keys do nothing while fighting")
	check_eq(main.run.owned().size(), 0, "no upgrade taken")
