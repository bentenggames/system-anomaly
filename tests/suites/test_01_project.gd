extends TestSuite
## Project configuration, input map, scene references and data validation.


func test_input_actions_are_mapped() -> void:
	var expected := {
		&"move_left": [KEY_A, KEY_LEFT], &"move_right": [KEY_D, KEY_RIGHT],
		&"move_up": [KEY_W, KEY_UP], &"move_down": [KEY_S, KEY_DOWN],
		&"dash": [KEY_SPACE], &"ability_active": [KEY_Q],
		&"pause": [KEY_ESCAPE, KEY_P], &"restart": [KEY_R],
		&"toggle_debug_overlay": [KEY_F3], &"toggle_dev_console": [KEY_QUOTELEFT, KEY_F2],
		&"choose_1": [KEY_1], &"choose_2": [KEY_2], &"choose_3": [KEY_3],
	}
	for action: StringName in expected:
		if not check(InputMap.has_action(action), "missing input action %s" % action):
			continue
		var keys: Array[int] = []
		for event in InputMap.action_get_events(action):
			var key_event := event as InputEventKey
			if key_event != null:
				keys.append(key_event.physical_keycode)
		for key: int in expected[action]:
			check(key in keys, "%s should be bound to %s" % [action, OS.get_keycode_string(key)])


func test_key_events_trigger_actions() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_D
	event.pressed = true
	check(event.is_action_pressed(&"move_right"), "pressing D should trigger move_right")
	event.physical_keycode = KEY_SPACE
	check(event.is_action_pressed(&"dash"), "pressing Space should trigger dash")
	event.physical_keycode = KEY_ESCAPE
	check(event.is_action_pressed(&"pause"), "pressing Escape should trigger pause")


func test_main_scene_loads() -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	check_eq(path, "res://scenes/main.tscn", "main scene path")
	check(load(path) is PackedScene, "main scene should load as a PackedScene")


func test_every_scene_instantiates() -> void:
	var scenes := _find_files("res://scenes", ".tscn")
	check(scenes.size() >= 7, "expected at least 7 scenes, found %d" % scenes.size())
	for path in scenes:
		var packed := load(path) as PackedScene
		if not check(packed != null, "failed to load %s" % path):
			continue
		var instance := packed.instantiate()
		check(instance != null, "failed to instantiate %s" % path)
		if instance != null:
			instance.free()


func test_scene_exports_are_assigned() -> void:
	var encounter := (load("res://scenes/encounter/encounter.tscn") as PackedScene).instantiate() as Encounter
	check(encounter.data != null, "encounter data assigned")
	check(encounter.player_scene != null, "encounter player_scene assigned")
	check(encounter.xp_orb_scene != null, "encounter xp_orb_scene assigned")
	encounter.free()
	var player := (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	check(player.data != null and player.weapon_data != null and player.ability_data != null, "player data assigned")
	player.free()
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	check(main.get("encounter_scene") != null, "main encounter_scene assigned")
	main.free()


func test_data_resources_are_valid() -> void:
	var player := load("res://data/player/player_default.tres") as PlayerData
	if check(player != null, "player data loads"):
		check(player.max_health > 0.0, "player max_health > 0")
		check(player.move_speed > 0.0 and player.move_speed <= player.max_move_speed, "move speed within cap")
		check(player.dash_cooldown > 0.0 and player.dash_duration > 0.0, "dash timings positive")
		check(player.dash_invulnerability >= player.dash_duration, "dash i-frames cover the whole dash")
		check(player.hurt_invulnerability > 0.0, "contact damage needs a cooldown")

	var weapon := load("res://data/weapons/magic_bolt.tres") as WeaponData
	if check(weapon != null, "weapon data loads"):
		check(weapon.damage > 0.0 and weapon.base_attack_interval > 0.0, "weapon damage/interval positive")
		check(weapon.attack_range > 0.0 and weapon.projectile_speed > 0.0, "weapon range/speed positive")
		var projectile := weapon.projectile_scene.instantiate()
		check(projectile is Projectile, "weapon projectile_scene must be a Projectile")
		projectile.free()

	var ability := load("res://data/abilities/arcane_burst.tres") as ActiveAbilityData
	if check(ability != null, "ability data loads"):
		check(ability.cooldown > 0.0 and ability.radius > 0.0 and ability.damage > 0.0, "ability values positive")

	var expedition := load("res://data/expeditions/goblin_caverns.tres") as ExpeditionData
	if not check(expedition != null, "expedition loads"):
		return
	check(expedition.combat_pool.size() >= 3, "several fights in the combat pool")
	check(not expedition.elite_pool.is_empty(), "elite fights exist")
	check(expedition.boss_encounter != null and expedition.boss_encounter.boss != null, "a boss encounter")
	check(expedition.map_config != null and expedition.map_config.rows >= 4, "map rules")
	check(expedition.offer_count == 3, "three upgrade choices")
	check(expedition.rarity_weights.size() == 3 and expedition.elite_rarity_weights.size() == 3, "one weight per rarity")
	check_near(expedition.heal_on_clear_fraction, 0.1, 0.0001, "post-fight heal is 10% in Milestone 3")
	check(expedition.merchant_prices.size() == 3, "one price per rarity")
	check(expedition.events.size() >= 3, "mystery events")
	for event in expedition.events:
		check(event.title != "" and event.options.size() >= 2, "%s has a title and choices" % event.id)
		for option in event.options:
			check(option.label != "" and option.chance > 0.0 and option.chance <= 1.0, "%s option valid" % event.id)
	var all_encounters: Array[EncounterData] = []
	all_encounters.append_array(expedition.combat_pool)
	all_encounters.append_array(expedition.elite_pool)
	all_encounters.append(expedition.boss_encounter)
	for encounter in all_encounters:
		var label := encounter.display_name
		if encounter.boss == null:
			check(encounter.duration > 0.0, "%s duration positive" % label)
			check(not encounter.spawn_table.is_empty(), "%s has a spawn table" % label)
			check(encounter.spawn_interval_start > 0.0 and encounter.spawn_interval_end > 0.0, "%s spawn intervals positive" % label)
			check(encounter.max_alive_end >= encounter.max_alive_start, "%s max alive ramps up" % label)
		else:
			check(encounter.spawn_table.is_empty(), "%s: no ordinary spawns in the boss room" % label)
			check(encounter.boss.is_boss and encounter.boss.behavior is KingBehaviorData, "%s boss is the Goblin King" % label)
		# Spawner fallback (farthest corner) is only safe if this holds.
		var area := Rect2(Vector2.ZERO, encounter.arena_size).grow(-encounter.spawn_margin)
		check(area.size.length() * 0.5 > encounter.min_spawn_distance, "%s too small for min_spawn_distance" % label)
		for entry in encounter.spawn_table:
			check(entry.enemy != null and entry.weight > 0.0, "%s spawn entries valid" % label)

	for path in _find_files("res://data/enemies", ".tres"):
		var enemy_data := load(path) as EnemyData
		if not check(enemy_data != null, "%s loads as EnemyData" % path):
			continue
		check(enemy_data.max_health > 0.0 and enemy_data.move_speed > 0.0, "%s stats positive" % enemy_data.id)
		check(enemy_data.move_speed * (1.0 + enemy_data.move_speed_variance) < player.move_speed, "%s must be slower than the player" % enemy_data.id)
		var enemy: Node = enemy_data.scene.instantiate()
		check(enemy is Enemy, "%s scene must be an Enemy" % enemy_data.id)
		enemy.free()

	var ids := {}
	for upgrade in expedition.upgrade_pool:
		check(not ids.has(upgrade.id), "duplicate upgrade id %s" % upgrade.id)
		ids[upgrade.id] = true
		check(upgrade.display_name != "" and upgrade.description != "", "%s has text" % upgrade.id)
		check(upgrade.max_stacks >= 1, "%s max_stacks >= 1" % upgrade.id)
		check(not upgrade.modifiers.is_empty(), "%s changes something" % upgrade.id)
		for modifier in upgrade.modifiers:
			check(modifier.stat in StatSheet.ALL_STATS, "%s uses unknown stat %s" % [upgrade.id, modifier.stat])
	check(expedition.upgrade_pool.size() >= 12 and expedition.upgrade_pool.size() <= 15, "12-15 upgrades (%d)" % expedition.upgrade_pool.size())
	var rarities := {}
	for upgrade in expedition.upgrade_pool:
		rarities[upgrade.rarity] = true
	check(rarities.size() == 3, "upgrades span all three rarities")


func _find_files(dir_path: String, extension: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(dir_path):
		if file.ends_with(extension):
			found.append(dir_path.path_join(file))
	for sub in DirAccess.get_directories_at(dir_path):
		found.append_array(_find_files(dir_path.path_join(sub), extension))
	return found
