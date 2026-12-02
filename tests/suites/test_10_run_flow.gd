extends TestSuite
## Whole expeditions through the real flow: routes, rooms, extraction, boss, saves.


func _play_route(main: GameFlow, target: int = -1, extract: bool = false, max_steps: int = 200) -> void:
	for step in max_steps:
		if main.screen == GameFlow.Screen.SETTLEMENT:
			return
		var next := -1
		if main.screen == GameFlow.Screen.MAP and target >= 0:
			var path := FlowDriver.path_to(main.run, target)
			next = path[0] if not path.is_empty() else -1
		await FlowDriver.advance(main, self, next, extract)
		await physics_frames(1)


func test_full_expedition_to_boss_victory() -> void:
	var main := FlowDriver.make_main(self)
	main.enter_dungeon(0, 777)
	var path_ok := true
	var previous := -1
	await _play_route(main)
	check_eq(main.screen, GameFlow.Screen.SETTLEMENT, "expedition ended")
	check_eq(main.run.outcome, RunState.Outcome.VICTORY, "beat the Goblin King")
	for id in main.run.visited:
		if previous >= 0 and not id in main.run.map.node(previous).next:
			path_ok = false
		previous = id
	check(path_ok, "every step followed a map edge")
	check_eq(main.run.visited.size(), main.run.floor_count(), "one room per floor")
	check_eq(main.save.character.gold, main.run.gold, "victory banks 100% of gold")
	check_eq(main.save.character.total_xp, main.run.earned_xp(), "victory banks 100% of XP (talent included)")
	check_eq(main.save.character.stats["victories"], 1, "victory counted")
	check(main.save.active_run == null, "the active run is cleared by settlement")
	main.choose_option(0)
	await physics_frames(1)
	var reloaded := SaveService.new(main.save_path).load_save()
	check(reloaded != null and reloaded.character.gold == main.save.character.gold, "banked rewards persist on disk")
	check(reloaded != null and reloaded.character.level == main.save.character.level and reloaded.character.total_xp == main.save.character.total_xp, "level and XP persist on disk")
	check(reloaded != null and reloaded.active_run == null, "no expedition left to resume")
	check_eq(reloaded.history.size(), 1, "history persisted")


func test_extraction_banks_everything_once() -> void:
	var main := FlowDriver.make_main(self)
	main.enter_dungeon(0, 31337)
	var exit_id := -1
	for n in main.run.map.nodes:
		if n.type == MapNode.Type.EXTRACTION:
			exit_id = n.id
			break
	await _play_route(main, exit_id, true)
	check_eq(main.run.outcome, RunState.Outcome.EXTRACTED, "left through the exit")
	check(main.run.gold > 0, "carried gold (%d)" % main.run.gold)
	check_eq(main.save.character.gold, main.run.gold, "100% of gold banked")
	check_eq(main.save.character.total_xp, main.run.earned_xp(), "100% of XP banked")
	check(Settlement.settle(main.save, main.run, main.character_config).is_empty(), "settling again does nothing")
	check_eq(main.save.character.gold, main.run.gold, "no double reward")


func test_health_carries_between_fights_with_10_percent_heal() -> void:
	var main := FlowDriver.make_main(self)
	main.enter_dungeon(0, 99)
	main.select_node(main.run.available_nodes()[0])
	await physics_frames(1)
	main.encounter.player.take_damage(50.0)
	await FlowDriver.advance(main, self)
	check_near(main.run.health, 60.0, 0.01, "50 left + 10% of 100")


func test_upgrades_carry_to_the_next_fight_and_reset_after() -> void:
	var main := FlowDriver.make_main(self)
	main.enter_dungeon(0, 4242)
	main.select_node(main.run.available_nodes()[0])
	await physics_frames(1)
	var split: UpgradeData
	for upgrade in main.run.expedition.upgrade_pool:
		if upgrade.id == &"split_bolt":
			split = upgrade
	main.run.pending_offer = [split]
	await FlowDriver.advance(main, self)
	main.choose_upgrade(0)
	await physics_frames(1)
	# Walk until the next fight starts.
	for i in 20:
		if main.screen == GameFlow.Screen.PLAYING:
			break
		await FlowDriver.advance(main, self)
		await physics_frames(1)
	if check_eq(main.screen, GameFlow.Screen.PLAYING, "reached another fight"):
		check(main.encounter.player.stats.get_int(StatSheet.PROJECTILE_COUNT) >= 2, "Split Bolt active in the next fight")
	main.set_paused(true)
	main.abandon_run()
	main.choose_option(0)
	main.enter_dungeon(0, 5)
	check_eq(main.run.owned().size(), 0, "a new expedition starts without upgrades")


func test_reward_keys_ignored_during_combat() -> void:
	var main := FlowDriver.make_main(self)
	main.enter_dungeon(0, 8)
	main.select_node(main.run.available_nodes()[0])
	await simulate(0.1)
	FlowDriver.press_key(tree, KEY_1)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.PLAYING, "number keys do nothing while fighting")
	check_eq(main.run.picks.size(), 0, "no upgrade taken")


## Spawns, enemy variation and boss rolls come from the map node's seed, so the same
## expedition seed replays the same fight (needed to restart an encounter from its
## entry checkpoint later, and makes bot measurements repeatable).
func test_fights_are_seeded_by_their_map_node() -> void:
	var snapshots: Array[String] = []
	for attempt in 2:
		var main := FlowDriver.make_main(self)
		main.enter_dungeon(0, 2468)
		var first: int = main.run.available_nodes()[0]
		main.select_node(first)
		check_eq(main.encounter.context.seed, main.run.map.node(first).node_seed, "fight seeded by node %d" % first)
		main.encounter.player.debug_invulnerable = true
		await simulate(6.0)
		var positions: PackedStringArray = []
		for node in tree.get_nodes_in_group(&"enemies"):
			var enemy := node as Enemy
			if main.encounter.is_ancestor_of(enemy):
				positions.append("%s#%d" % [enemy.data.id, enemy.spawn_index])
		positions.sort()
		# Exact positions can differ by a pixel (physics ordering), so compare what the
		# seed decides: which enemies spawned, in what order, and the spawner's RNG state.
		snapshots.append("rng=%d spawned=%s" % [main.encounter.spawner.rng.state, ",".join(positions)])
		main.queue_free()
		await physics_frames(2)
	check(snapshots[0].length() > 20, "fight produced enemies")
	check_eq(snapshots[1], snapshots[0], "same seed, same fight")
