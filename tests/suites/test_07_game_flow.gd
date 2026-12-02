extends TestSuite
## Screens and transitions: town, map, fight, pause, reward, settlement, HUD.


func _enter(main: GameFlow, run_seed: int = 123) -> void:
	main.enter_dungeon(0, run_seed)
	await physics_frames(1)


func test_starts_in_town() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.TOWN, "the game opens in town")
	check(main.town.visible and not main.map_screen.visible, "town shown, map hidden")
	check(tree.paused, "no combat simulation in town")
	check(main.run == null, "no expedition yet")


func test_enter_key_starts_an_expedition_on_the_map() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	FlowDriver.press_key(tree, KEY_ENTER)
	await physics_frames(1)
	check_eq(main.screen, GameFlow.Screen.MAP, "Enter goes to the map")
	check(main.run != null and main.run.current_node == -1, "a fresh expedition at the entrance")


func test_illegal_map_choice_is_refused() -> void:
	var main := FlowDriver.make_main(self)
	await _enter(main)
	var boss := main.run.map.boss_id()
	check(not main.select_node(boss), "cannot jump to the boss")
	check_eq(main.screen, GameFlow.Screen.MAP, "still on the map")
	check(main.select_node(main.run.available_nodes()[0]), "an entrance room can be chosen")


func test_number_keys_pick_map_rooms_left_to_right() -> void:
	var main := FlowDriver.make_main(self)
	await _enter(main)
	var leftmost := main._sorted_by_x(main.run.available_nodes())[0]
	FlowDriver.press_key(tree, KEY_1)
	await physics_frames(1)
	check_eq(main.run.current_node, leftmost, "1 picks the leftmost available room")
	check_eq(main.screen, GameFlow.Screen.PLAYING, "entrance rooms are fights")


func test_pause_and_resume_in_a_fight() -> void:
	var main := FlowDriver.make_main(self)
	await _enter(main)
	main.select_node(main.run.available_nodes()[0])
	await simulate(0.3)
	FlowDriver.press_key(tree, KEY_ESCAPE)
	await physics_frames(1)
	check_eq(main.screen, GameFlow.Screen.PAUSED, "Esc pauses")
	var elapsed := main.encounter.elapsed
	await simulate(0.3)
	check_eq(main.encounter.elapsed, elapsed, "timer frozen")
	FlowDriver.press_key(tree, KEY_P)
	await physics_frames(1)
	check_eq(main.screen, GameFlow.Screen.PLAYING, "P resumes")


func test_won_fight_gives_gold_reward_then_map() -> void:
	var main := FlowDriver.make_main(self)
	await _enter(main)
	var node := main.run.available_nodes()[0]
	main.select_node(node)
	await FlowDriver.advance(main, self)
	check_eq(main.screen, GameFlow.Screen.REWARD, "reward screen after a win")
	var gold := main.run.gold
	check(gold >= main.run.expedition.combat_gold.x and gold <= main.run.expedition.combat_gold.y, "fight gold in range (%d)" % gold)
	FlowDriver.press_key(tree, KEY_1)
	await physics_frames(1)
	check_eq(main.screen, GameFlow.Screen.MAP, "back to the map")
	check_eq(main.run.picks.size(), 1, "upgrade taken")
	check_eq(main.run.available_nodes(), main.run.map.node(node).next, "next choices follow the map edges")


func test_death_settles_and_returns_to_town() -> void:
	var main := FlowDriver.make_main(self)
	await _enter(main)
	main.select_node(main.run.available_nodes()[0])
	await simulate(0.2)
	main.run.xp = 0
	main.encounter.xp = 41
	main.encounter.player.take_damage(1000.0)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.SETTLEMENT, "settlement after death")
	# Adventurer's Instinct: 41 XP + 10% = 45 earned (rounded down once); 25% of 45 = 11.
	check_eq(main.run.earned_xp(), 45, "talent adds 10% once")
	check_eq(main.save.character.total_xp, 11, "25% of the earned 45 XP, rounded down")
	check_eq(main.save.character.gold, 0, "no gold banked on death")
	check_eq(main.save.history.size(), 1, "history entry written")
	check(FileAccess.file_exists(main.save_path), "save file written")
	main.choose_option(0)
	await physics_frames(1)
	check_eq(main.screen, GameFlow.Screen.TOWN, "return to town")
	check(main.run == null, "temporary expedition state discarded")


func test_abandon_counts_as_defeat() -> void:
	var main := FlowDriver.make_main(self)
	await _enter(main)
	main.select_node(main.run.available_nodes()[0])
	await simulate(0.2)
	main.set_paused(true)
	main.abandon_run()
	await physics_frames(1)
	check_eq(main.screen, GameFlow.Screen.SETTLEMENT, "abandoning settles")
	check_eq(main.save.character.stats["defeats"], 1, "counted as a defeat")


func test_hud_reflects_state() -> void:
	var main := FlowDriver.make_main(self)
	await _enter(main)
	main.select_node(main.run.available_nodes()[0])
	await simulate(1.5)
	var expected := Hud.format_time(ceilf(main.encounter.data.duration - 1.5))
	check_eq(main.hud.get_timer_text(), expected, "remaining time shown rounded up")
	check(main.hud.get_room_text().begins_with("FLOOR 1/7"), "floor label (%s)" % main.hud.get_room_text())
	main.encounter.player.take_damage(10.0)
	await physics_frames(1)
	check_eq(main.hud._hp_bar.text, "90 / 100", "health bar text")
