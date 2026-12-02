extends TestSuite
## Developer console (playtesting tool): toggling, pausing, /help, and every command's
## effect through the real game flow and save.


func _main() -> GameFlow:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	return main


func _run(main: GameFlow, line: String) -> String:
	return "\n".join(main.dev_commands.execute(line))


func test_help_lists_every_command() -> void:
	var main := await _main()
	var help := _run(main, "/help")
	for entry: Array in DevCommands.COMMANDS:
		check(help.contains("/" + entry[0]), "/help lists /%s" % entry[0])
		check(main.dev_commands.has_method("_cmd_" + entry[0]), "/%s is implemented" % entry[0])
	check_eq(_run(main, "help"), help, "the slash is optional")
	check(_run(main, "/fly").contains("/help"), "unknown commands point to /help")


func test_toggle_key_opens_the_console_and_pauses_the_fight() -> void:
	var main := await _main()
	main.enter_dungeon(0, 12)
	main.select_node(main.run.available_nodes()[0])
	await physics_frames(2)
	FlowDriver.press_key(tree, KEY_QUOTELEFT)
	await physics_frames(1)
	check(main.dev_console.is_open(), "` opens the console")
	check(tree.paused, "the fight is paused while it is open")
	var elapsed := main.encounter.elapsed
	await simulate(0.3)
	check_eq(main.encounter.elapsed, elapsed, "the fight does not run")
	main.dev_console.submit("/status")
	check(main.dev_console.log_text().contains("floor 1 / 7"), "commands print into the console")
	FlowDriver.press_key(tree, KEY_ESCAPE)
	await physics_frames(1)
	check(not main.dev_console.is_open(), "Esc closes it")
	check_eq(main.screen, GameFlow.Screen.PLAYING, "Esc did not also pause the game")
	check(not tree.paused, "the fight runs again")
	FlowDriver.press_key(tree, KEY_F2)
	await physics_frames(1)
	check(main.dev_console.is_open(), "F2 also opens it")


func test_console_is_disabled_in_the_stable_build() -> void:
	check(not DevCommands.is_dev_build("0ba817d · main · 2026-12-02"), "main: disabled")
	check(DevCommands.is_dev_build("054bc5e · claude/milestone-4 · 2026-12-02"), "branch builds: enabled")
	check(DevCommands.is_dev_build(""), "local builds: enabled")
	var main := await _main()
	main.dev_console.enabled = false
	FlowDriver.press_key(tree, KEY_QUOTELEFT)
	await physics_frames(1)
	check(not main.dev_console.is_open(), "the key does nothing when disabled")


func test_character_commands_change_and_save_the_character() -> void:
	var main := await _main()
	_run(main, "/gold 500")
	check_eq(main.save.character.gold, 500, "/gold adds banked gold")
	_run(main, "/gold -700")
	check_eq(main.save.character.gold, 0, "never below zero")
	check(_run(main, "/xp 250").contains("level 3"), "/xp banks XP and levels up")
	_run(main, "/level 6")
	check_eq([main.save.character.level, main.save.character.xp, main.save.character.total_xp], [6, 0, 1000], "/level sets the level")
	check(_run(main, "/item emberglass_wand").contains("equipped"), "/item gives an item")
	check_eq(main.save.character.weapon, &"emberglass_wand", "weapon equipped")
	check(_run(main, "/item nothing").contains("/items"), "unknown items are refused")
	check(_run(main, "/level 0").begins_with("Usage"), "bad arguments show the usage")
	main = await FlowDriver.relaunch(self, main)
	check_eq([main.save.character.level, main.save.character.weapon], [6, &"emberglass_wand"], "changes are saved")


func test_floor_and_boss_jump_keep_the_save_valid() -> void:
	var main := await _main()
	check(_run(main, "/floor 3").contains("only works on the map"), "needs an expedition")
	_run(main, "/start 4242")
	check(main.run != null and main.run.seed == 4242, "/start uses the seed")
	_run(main, "/floor 4")
	check_eq(main.run.map.node(main.run.available_nodes()[0]).row, 3, "the next choice is on floor 4")
	_run(main, "/boss")
	check_eq(main.run.available_nodes(), PackedInt32Array([main.run.map.boss_id()]), "the next choice is the Goblin King")
	main = await FlowDriver.relaunch(self, main)
	check(main.run != null and main.restore_error == "", "the jumped expedition restores (%s)" % main.restore_error)
	main.choose_option(0)
	check(main.select_node(main.run.map.boss_id()), "the boss can be entered")
	check(main.encounter.is_boss_room(), "boss fight")


func test_win_die_and_god_in_fights() -> void:
	var main := await _main()
	_run(main, "/start 77")
	check(_run(main, "/god").contains("on"), "god mode on")
	main.select_node(main.run.available_nodes()[0])  # floor 1 is always a fight
	await physics_frames(1)
	check(main.encounter.player.debug_invulnerable, "fights started in god mode are invulnerable")
	check_eq(main.encounter.player.take_damage(50.0), 0.0, "no damage taken")
	main.dev_console.open()
	main.dev_console.submit("/win")
	check(not main.dev_console.is_open(), "/win closes the console")
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.REWARD, "fight won")
	main.choose_upgrade(0)
	_run(main, "/floor 1")  # back to the entrance row, which is all fights
	main.select_node(main.run.available_nodes()[0])
	await physics_frames(1)
	check(main.encounter != null, "in a fight again")
	_run(main, "/die")
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.SETTLEMENT, "/die loses the fight even in god mode")
	check_eq(main.run.outcome, RunState.Outcome.DEFEAT, "a defeat")


func test_win_kills_the_boss() -> void:
	var main := await _main()
	_run(main, "/start 31")
	_run(main, "/boss")
	main.select_node(main.run.map.boss_id())
	await physics_frames(1)
	_run(main, "/win")
	await physics_frames(2)
	check_eq(main.run.outcome, RunState.Outcome.VICTORY, "boss defeated")


func test_expedition_commands_save_at_the_current_checkpoint() -> void:
	var main := await _main()
	check(_run(main, "/heal").contains("during an expedition"), "needs an expedition")
	_run(main, "/start 99")
	main.run.health = 30.0
	_run(main, "/heal")
	check_near(main.run.current_health(), 100.0, 0.01, "/heal restores full health")
	_run(main, "/rungold 120")
	check_eq(main.run.gold, 120, "/rungold adds carried gold")
	check(_run(main, "/upgrade split_bolt 5").contains("2 / 2"), "/upgrade stops at the max level")
	check(_run(main, "/upgrades").contains("split_bolt"), "/upgrades lists ids")
	check(_run(main, "/upgrade nope").contains("/upgrades"), "unknown upgrades are refused")
	var saved: Variant = FlowDriver.saved_run(main.save_path)
	check(saved is Dictionary and saved["gold"] == 120 and saved["stacks"].get("split_bolt") == 2, "saved at the map checkpoint")


func test_reset_needs_confirmation() -> void:
	var main := await _main()
	_run(main, "/gold 300")
	_run(main, "/start 5")
	check(_run(main, "/reset").contains("/reset confirm"), "asks for confirmation")
	check_eq(main.save.character.gold, 300, "nothing changed yet")
	main.save.settings["music"] = 0.2
	_run(main, "/reset confirm")
	check_eq([main.save.character.level, main.save.character.gold], [1, 0], "a fresh character")
	check(main.run == null and main.screen == GameFlow.Screen.TOWN, "back in town with no expedition")
	check_near(main.save.settings["music"], 0.2, 0.001, "settings kept")
	main = await FlowDriver.relaunch(self, main)
	check(main.run == null and main.save.character.gold == 0, "the reset is saved")
