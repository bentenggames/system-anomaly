extends TestSuite
## Saving and resuming an expedition (Milestone 4): every checkpoint, relaunching the
## game, no duplicate loot, no rerolled rewards, settlement exactly once, damaged
## saves, schema 1 migration and the run serializer.

const DUNGEON := "res://data/expeditions/goblin_caverns.tres"


func _dungeon() -> ExpeditionData:
	return load(DUNGEON) as ExpeditionData


## The state that must survive a relaunch unchanged.
func _snapshot(run: RunState) -> String:
	var map_parts: PackedStringArray = []
	for n in run.map.nodes:
		map_parts.append("%d:%d:%s:%s:%d" % [n.id, n.type, RunSerializer.encounter_key(n.encounter), n.next, n.node_seed])
	var stack_parts: PackedStringArray = []
	for id: StringName in run.stacks:
		stack_parts.append("%s=%d" % [id, run.stacks[id]])
	stack_parts.sort()
	return "id=%s seed=%d node=%d visited=%s hp=%.3f gold=%d xp=%d kills=%d stacks=%s picks=%s phase=%d level=%d map=%s" % [
		run.run_id, run.seed, run.current_node, run.visited, run.health, run.gold, run.xp, run.kills, ",".join(stack_parts), run.picks,
		run.phase, run.loadout.level, ",".join(map_parts)]


func _resume(main: GameFlow) -> void:
	check_eq(main.node_mode, &"resume", "the game offers to resume")
	main.choose_option(0)
	await physics_frames(1)


func test_every_checkpoint_is_written_to_disk() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, 4242)
	var saved: Variant = FlowDriver.saved_run(main.save_path)
	check(saved is Dictionary and saved["phase"] == RunState.Phase.MAP and saved["current_node"] == -1, "map generated and saved")
	main.select_node(main.run.available_nodes()[0])
	saved = FlowDriver.saved_run(main.save_path)
	check(saved is Dictionary and saved["phase"] == RunState.Phase.FIGHT, "fight entry saved")
	await FlowDriver.advance(main, self)
	saved = FlowDriver.saved_run(main.save_path)
	check(saved is Dictionary and saved["phase"] == RunState.Phase.REWARD and saved["pending_offer"].size() == 3, "won fight and its offer saved")
	main.choose_upgrade(1)
	saved = FlowDriver.saved_run(main.save_path)
	check(saved is Dictionary and saved["phase"] == RunState.Phase.MAP and saved["picks"].size() == 1, "reward choice saved")


func test_resume_on_the_map_restores_everything() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, 4242)
	main.select_node(main.run.available_nodes()[0])
	main.encounter.player.take_damage(30.0)
	await FlowDriver.advance(main, self)
	main.choose_upgrade(0)
	var before := _snapshot(main.run)
	main = await FlowDriver.relaunch(self, main)
	check(main.run != null, "the expedition was restored")
	await _resume(main)
	check_eq(main.screen, GameFlow.Screen.MAP, "back on the map")
	check_eq(_snapshot(main.run), before, "position, health, gold, XP, upgrades and map are identical")
	check(main.select_node(main.run.available_nodes()[0]), "the next room can be chosen")
	check(not main.select_node(main.run.map.boss_id()), "illegal choices are still refused")


func test_quitting_mid_fight_restarts_it_without_partial_loot() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, 2468)
	var first: int = main.run.available_nodes()[0]
	main.select_node(first)
	main.encounter.player.debug_invulnerable = true
	await simulate(4.0)
	var first_attempt := "rng=%d" % main.encounter.spawner.rng.state
	main.encounter.xp = 37  # collected during the unfinished attempt
	main.encounter.player.debug_invulnerable = false
	main.encounter.player.take_damage(40.0)
	main = await FlowDriver.relaunch(self, main)
	await _resume(main)
	check_eq(main.screen, GameFlow.Screen.PLAYING, "the fight starts again")
	check_eq(main.run.current_node, first, "in the same room")
	check(main.encounter.elapsed < 0.1, "from its beginning")
	check_eq(main.encounter.xp, 0, "XP from the unfinished attempt is not kept")
	check_eq(main.run.xp, 0, "nothing was banked into the run")
	check_near(main.encounter.player.health.current, 100.0, 0.01, "health as it was when the fight started")
	check_eq(main.encounter.context.seed, main.run.map.node(first).node_seed, "same seed")
	main.encounter.player.debug_invulnerable = true
	await simulate(4.0)
	check_eq("rng=%d" % main.encounter.spawner.rng.state, first_attempt, "the same fight replays")


func test_reward_offer_is_never_rerolled() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, 909)
	main.select_node(main.run.available_nodes()[0])
	await FlowDriver.advance(main, self)
	check_eq(main.screen, GameFlow.Screen.REWARD, "reward screen")
	var offer := main.run.get_offer().map(func(u: UpgradeData) -> StringName: return u.id)
	var gold := main.run.gold
	var health := main.run.health
	main = await FlowDriver.relaunch(self, main)
	await _resume(main)
	check_eq(main.screen, GameFlow.Screen.REWARD, "back on the reward screen")
	check_eq(main.run.get_offer().map(func(u: UpgradeData) -> StringName: return u.id), offer, "the same three upgrades")
	check_eq(main.run.gold, gold, "fight gold not paid twice")
	check_near(main.run.health, health, 0.001, "post-fight heal not applied twice")
	check_eq(main.reward_overlay.card_count(), 3, "cards shown")
	main.choose_upgrade(2)
	check_eq(main.run.picks, [offer[2]] as Array[StringName], "the chosen upgrade")
	check_eq(main.screen, GameFlow.Screen.MAP, "then the map")


func test_merchant_purchases_survive_a_relaunch() -> void:
	var found := FlowDriver.seed_with(_dungeon(), MapNode.Type.MERCHANT)
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, found.x)
	check(await FlowDriver.walk_to(main, self, found.y), "reached the merchant")
	check_eq(main.node_mode, &"merchant", "merchant panel")
	main.run.gold = 500
	main.show_node(&"merchant")  # redraw with the new gold
	var stock := RunRules.merchant_stock(main.run)
	var bought: UpgradeData = stock[0]["upgrade"]
	main.choose_option(0)
	check_eq(main.run.gold, 500 - int(stock[0]["price"]), "paid")
	main = await FlowDriver.relaunch(self, main)
	await _resume(main)
	check_eq(main.node_mode, &"merchant", "back at the merchant")
	var again := RunRules.merchant_stock(main.run)
	check(again[0]["sold"] and again[0]["upgrade"] == bought, "the purchase is kept and the stock did not change")
	check_eq(main.run.gold, 500 - int(stock[0]["price"]), "gold spent once")
	check_eq(main.run.stacks_of(bought.id), 1, "the upgrade is owned")


func test_resolved_event_cannot_be_retried() -> void:
	var found := FlowDriver.seed_with(_dungeon(), MapNode.Type.EVENT)
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, found.x)
	check(await FlowDriver.walk_to(main, self, found.y), "reached the mystery room")
	main.run.gold = 100
	main = await FlowDriver.relaunch(self, main)
	await _resume(main)
	check_eq(main.node_mode, &"event", "an unresolved event resumes in the event")
	var labels := main.node_option_labels()
	main.choose_option(0)
	check_eq(main.node_mode, &"result", "resolved")
	var gold := main.run.gold
	var health := main.run.current_health()
	main = await FlowDriver.relaunch(self, main)
	await _resume(main)
	check_eq(main.screen, GameFlow.Screen.MAP, "a resolved event resumes on the map")
	check_eq([main.run.gold, main.run.current_health()], [gold, health], "its outcome applied exactly once")
	check(labels.size() >= 2, "event had choices")


func test_opened_treasure_pays_once() -> void:
	var found := FlowDriver.seed_with(_dungeon(), MapNode.Type.TREASURE)
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, found.x)
	check(await FlowDriver.walk_to(main, self, found.y), "reached the treasure")
	main.choose_option(0)
	var gold := main.run.gold
	var picks := main.run.picks.size()
	main = await FlowDriver.relaunch(self, main)
	await _resume(main)
	check_eq(main.screen, GameFlow.Screen.MAP, "resumes on the map")
	check_eq([main.run.gold, main.run.picks.size()], [gold, picks], "no second chest")


func test_settlement_happens_once_across_relaunches() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, 77)
	main.select_node(main.run.available_nodes()[0])
	await simulate(0.2)
	main.encounter.xp = 80
	main.encounter.player.take_damage(1000.0)
	await physics_frames(2)
	check_eq(main.screen, GameFlow.Screen.SETTLEMENT, "defeated")
	var banked := main.save.character.total_xp
	check_eq(banked, floori(floori(80 * 1.1) * 0.25), "25% of the earned 88 XP")
	check(FlowDriver.saved_run(main.save_path) == null, "the active run is cleared on disk with the settlement")
	main = await FlowDriver.relaunch(self, main)
	check_eq(main.screen, GameFlow.Screen.TOWN, "nothing to resume")
	check_eq(main.save.character.total_xp, banked, "banked once")
	check_eq(main.save.history.size(), 1, "one history entry")
	check_eq(main.save.last_settled_run_id, main.save.settled_run_ids[-1], "settled run recorded")


func test_abandon_from_the_resume_prompt_counts_as_defeat() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, 515)
	main.select_node(main.run.available_nodes()[0])
	await FlowDriver.advance(main, self)
	main.choose_upgrade(0)
	main.run.gold = 60
	main.run.xp = 40
	main.checkpoint()
	main = await FlowDriver.relaunch(self, main)
	main.choose_option(1)
	check_eq(main.screen, GameFlow.Screen.SETTLEMENT, "settled")
	check_eq([main.save.character.total_xp, main.save.character.gold], [11, 0], "25% of 44 XP, no gold")
	check_eq(main.save.character.stats["defeats"], 1, "a defeat")


func test_damaged_save_mid_expedition_falls_back_to_the_previous_checkpoint() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, 1357)
	var first: int = main.run.available_nodes()[0]
	main.select_node(first)  # checkpoint A: fight entry (becomes the backup)
	await FlowDriver.advance(main, self)  # checkpoint B: reward
	var path := main.save_path
	main.queue_free()
	await physics_frames(2)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\"schema_version\": 2, \"character\": ")
	file.close()
	main = FlowDriver.make_main(self, path)
	await physics_frames(1)
	check(main.save_message.contains("restored the backup"), "the player is told: %s" % main.save_message)
	check(not main.save_blocked, "the backup is usable")
	check(main.run != null and main.run.phase == RunState.Phase.FIGHT and main.run.current_node == first, "the previous checkpoint (fight entry)")


func test_unrestorable_run_is_closed_like_an_abandon() -> void:
	var path := "user://test_lost_run_%d.json" % randi()
	track_file(path)
	var save := SaveData.new()
	var run := RunState.new(_dungeon(), 99, null, save.character.loadout(load(SaveData.DEFAULT_CONFIG)))
	run.xp = 60
	var data := RunSerializer.to_dict(run)
	data["map"]["nodes"][0]["encounter"] = "room_that_was_removed"
	save.active_run = data
	SaveService.new(path).write(save)
	var main := FlowDriver.make_main(self, path)
	await physics_frames(1)
	check_eq(main.node_mode, &"lost_run", "the player is told")
	check(main.restore_error.contains("room_that_was_removed"), "with the reason: %s" % main.restore_error)
	main.choose_option(0)
	check_eq(main.screen, GameFlow.Screen.TOWN, "back in town")
	check_eq(main.save.character.total_xp, 15, "25% of its 60 XP")
	check(main.save.active_run == null, "closed")
	check(SaveService.new(path).load_save().active_run == null, "and saved")


func test_schema_1_save_is_migrated_without_touching_it() -> void:
	var legacy := "user://test_legacy_%d.json" % randi()
	var path := "user://test_migrated_%d.json" % randi()
	track_file(legacy)
	var v1 := {"schema_version": 1, "profile": {"settings": {"master": 0.5, "music": 0.4, "sfx": 0.3}},
		"character": {"bank": {"xp": 260, "gold": 175}, "stats": {"expeditions": 3, "victories": 1, "extractions": 1, "defeats": 1}},
		"history": [{"result": "victory"}], "settled_run_ids": ["old-run"], "active_run": null}
	var text := JSON.stringify(v1)
	var file := FileAccess.open(legacy, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var main := (load(FlowDriver.MAIN_SCENE) as PackedScene).instantiate() as GameFlow
	main.save_path = path
	main.legacy_save_path = legacy
	track_file(path)
	add_node(main)
	await physics_frames(1)
	var c := main.save.character
	check_eq([c.level, c.xp, c.total_xp, c.gold], [3, 10, 260, 175], "260 banked XP = level 3 + 10; gold kept")
	check_eq(c.stats["victories"], 1, "statistics kept")
	check_near(main.save.settings["music"], 0.4, 0.001, "settings kept")
	check_eq(main.save.settled_run_ids, ["old-run"] as Array[String], "settled ids kept")
	check(main.save_message.contains("carried over"), "the player is told: %s" % main.save_message)
	check(FileAccess.file_exists(path), "the new save is written right away")
	check_eq(FileAccess.get_file_as_string(legacy), text, "the old file is left untouched")
	var reloaded := SaveService.new(path).load_save()
	check(reloaded != null and reloaded.migrated_from == 0 and reloaded.character.level == 3, "the new file is schema 2")


func test_new_character_is_saved_immediately() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	check(FileAccess.file_exists(main.save_path), "character creation writes the save")
	var loaded := SaveService.new(main.save_path).load_save()
	check(loaded != null and loaded.character.level == 1 and loaded.character.talent == &"adventurers_instinct", "a level-1 adventurer with the talent")


func test_save_from_a_newer_version_is_reported_not_overwritten() -> void:
	var path := "user://test_newer_%d.json" % randi()
	track_file(path)
	var newer := SaveData.new().to_dict()
	newer["schema_version"] = 3
	var text := JSON.stringify(newer)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var main := FlowDriver.make_main(self, path)
	await physics_frames(1)
	check(main.save_blocked, "writes blocked")
	check(main.save_message.contains("newer version"), "readable reason: %s" % main.save_message)
	check_eq(FileAccess.get_file_as_string(path), text, "file untouched")


func test_serializer_round_trip_through_json() -> void:
	var config := load(SaveData.DEFAULT_CONFIG) as CharacterConfig
	var character := CharacterState.create(config)
	character.add_xp(500, config)
	var run := RunState.new(_dungeon(), 8080, null, character.loadout(config))
	var first: int = run.available_nodes()[0]
	run.select(first)
	run.health = 63.5
	run.gold = 41
	run.xp = 77
	run.kills = 12
	run.time = 48.25
	run.fights_won = 1
	run.pending_heal = 25.0
	run.gain_upgrade(run.upgrade_by_id(&"split_bolt"))
	run.gain_upgrade(run.upgrade_by_id(&"quickcast"))
	run.gain_upgrade(run.upgrade_by_id(&"quickcast"))
	run.phase = RunState.Phase.REWARD
	run.get_offer()
	run.sold[first] = [0, -1]
	run.merchant_stocks[first] = [&"venom", &"ignite"] as Array[StringName]
	run.log.append({"type": MapNode.Type.COMBAT, "name": "Goblin Warren", "damage_taken": 36.5, "won": true})
	var json := JSON.new()
	check_eq(json.parse(JSON.stringify(RunSerializer.to_dict(run), "", true, true)), OK, "valid JSON")
	var errors := PackedStringArray()
	var dungeons: Array[ExpeditionData] = [_dungeon()]
	var restored := RunSerializer.from_dict(json.data, dungeons, config, errors)
	if not check(restored != null, "restored (%s)" % ", ".join(errors)):
		return
	check_eq(_snapshot(restored), _snapshot(run), "identical state")
	check_eq(restored.pending_offer, run.pending_offer, "offer")
	check_eq([restored.pending_heal, restored.time, restored.fights_won], [25.0, 48.25, 1], "numbers")
	check_eq(restored.sold, {first: [0, -1]}, "merchant purchases")
	check_eq(restored.merchant_stocks[first], [&"venom", &"ignite"] as Array[StringName], "merchant stock")
	check_eq(restored.log[0]["type"], MapNode.Type.COMBAT, "log")
	check_near(restored.max_health(), run.max_health(), 0.001, "loadout restored (level %d)" % restored.loadout.level)
	check_eq(restored.earned_xp(), run.earned_xp(), "talent restored")


func test_serializer_rejects_inconsistent_data() -> void:
	var config := load(SaveData.DEFAULT_CONFIG) as CharacterConfig
	var dungeons: Array[ExpeditionData] = [_dungeon()]
	var run := RunState.new(_dungeon(), 4444)
	run.select(run.available_nodes()[0])
	var good := RunSerializer.to_dict(run)
	var cases := {
		"route jumps to the boss": func(d: Dictionary) -> void: d["visited"] = [run.map.boss_id()]; d["current_node"] = run.map.boss_id(),
		"health 0": func(d: Dictionary) -> void: d["health"] = 0.0,
		"unknown upgrade": func(d: Dictionary) -> void: d["stacks"] = {"not_an_upgrade": 1},
		"too many stacks": func(d: Dictionary) -> void: d["stacks"] = {"split_bolt": 9},
		"negative gold": func(d: Dictionary) -> void: d["gold"] = -1,
		"unknown dungeon": func(d: Dictionary) -> void: d["expedition"] = "nowhere",
		"edge skips a floor": func(d: Dictionary) -> void: d["map"]["nodes"][0]["next"] = [run.map.boss_id()],
		"phase outside its room": func(d: Dictionary) -> void: d["phase"] = RunState.Phase.ROOM,
		"newer format": func(d: Dictionary) -> void: d["format"] = 2,
		"not an object": null,
	}
	for name: String in cases:
		var data: Variant = "garbage"
		if cases[name] != null:
			data = JSON.parse_string(JSON.stringify(good))
			cases[name].call(data)
		var errors := PackedStringArray()
		check(RunSerializer.from_dict(data, dungeons, config, errors) == null and not errors.is_empty(), "rejected: %s" % name)
	var errors := PackedStringArray()
	check(RunSerializer.from_dict(JSON.parse_string(JSON.stringify(good)), dungeons, config, errors) != null, "the untouched data restores (%s)" % ", ".join(errors))
