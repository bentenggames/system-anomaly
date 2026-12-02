extends SceneTree
## Plays full expeditions (all rooms, upgrade picks, Goblin King) with a heuristic bot
## through the real game flow and input actions, to get a rough difficulty signal.
##
##   godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --runs=10
##   options: --mode=kite|idle  --seed=N  --room=N (start at room N, e.g. 5 = boss only)
##
## Upgrade balance report (each upgrade alone vs. a no-upgrade baseline, same seeds):
##   godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --eval-upgrades [--seeds=4] [--max]
##   Crowd = War Camp room (60 s); Boss = Goblin King. The bot gets 400 max HP here so
##   damage taken and healing are measured over the whole fight. --max uses max stacks.
##
## The bot reads enemy danger zones (telegraphs) and projectile paths and steps out of
## them, dashes when a hit is imminent, bursts clusters or the vulnerable boss, and
## picks random upgrades. It is an automated proxy, NOT a human playtest: a bot that
## wins says the content is survivable and fair to react to; it says nothing about fun.

const THREAT_RADIUS := 230.0
const WALL_MARGIN := 170.0
const MAX_RUN_SECONDS := 900.0

var _runs := 10
var _mode := "kite"
var _seed := 1000
var _start_room := 1
var _eval := false
var _eval_seeds := 4
var _eval_max := false
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--runs="):
			_runs = int(arg.trim_prefix("--runs="))
		elif arg.begins_with("--mode="):
			_mode = arg.trim_prefix("--mode=")
		elif arg.begins_with("--seed="):
			_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--room="):
			_start_room = int(arg.trim_prefix("--room="))
		elif arg == "--eval-upgrades":
			_eval = true
		elif arg.begins_with("--seeds="):
			_eval_seeds = int(arg.trim_prefix("--seeds="))
		elif arg == "--max":
			_eval_max = true
	if _eval:
		_eval_upgrades.call_deferred()
	else:
		_run_all.call_deferred()


func _eval_upgrades() -> void:
	var expedition := load("res://data/expeditions/goblin_caverns.tres") as ExpeditionData
	var crowd_room := expedition.encounters[3]
	var boss_room := expedition.encounters[expedition.encounters.size() - 1]
	var configs: Array[Dictionary] = [{"name": "baseline", "stacks": {}}]
	for upgrade in expedition.upgrade_pool:
		configs.append({"name": "%s x%d" % [upgrade.id, upgrade.max_stacks if _eval_max else 1],
			"stacks": {upgrade.id: upgrade.max_stacks if _eval_max else 1}})
	print("seeds=%d stacks=%s   crowd = %s 60 s, boss = %s" % [_eval_seeds, "max" if _eval_max else "1", crowd_room.display_name, boss_room.display_name])
	print("%-22s | crowd: kills  taken  healed | boss: ttk_s  taken  healed" % "upgrade")
	for config in configs:
		var c := {"kills": 0.0, "taken": 0.0, "healed": 0.0}
		var b := {"time": 0.0, "taken": 0.0, "healed": 0.0}
		for i in _eval_seeds:
			var seed_value := 5000 + i
			var cr := await _play_room(expedition, crowd_room, config["stacks"], seed_value, 60.0)
			var br := await _play_room(expedition, boss_room, config["stacks"], seed_value, 300.0)
			for key: String in c:
				c[key] += cr[key] / _eval_seeds
			b["time"] += br["time"] / _eval_seeds
			b["taken"] += br["taken"] / _eval_seeds
			b["healed"] += br["healed"] / _eval_seeds
		print("%-22s |       %5.1f  %5.1f  %6.1f |      %5.1f  %5.1f  %6.1f" % [config["name"], c["kills"], c["taken"], c["healed"], b["time"], b["taken"], b["healed"]])
	quit(0)


## Plays one room with fixed upgrades and seed; returns kills, damage taken, healing, time.
func _play_room(expedition: ExpeditionData, data: EncounterData, stacks: Dictionary, seed_value: int, limit: float) -> Dictionary:
	var encounter := (load("res://scenes/encounter/encounter.tscn") as PackedScene).instantiate() as Encounter
	var room := data.duplicate() as EncounterData
	room.random_seed = seed_value
	if room.boss == null:
		room.duration = limit
	encounter.data = room
	var player_data := (load("res://data/player/player_default.tres") as PlayerData).duplicate() as PlayerData
	player_data.max_health = 400.0
	encounter.player_data_override = player_data
	var run := RunState.new(expedition, seed_value)
	for id: StringName in stacks:
		run.stacks[id] = stacks[id]
	encounter.run_state = run
	root.add_child(encounter)
	var totals := {"taken": 0.0, "healed": 0.0}
	encounter.player.damaged.connect(func(amount: float) -> void: totals["taken"] += amount)
	encounter.player.healed.connect(func(amount: float) -> void: totals["healed"] += amount)
	var elapsed := 0.0
	while encounter.is_running() and elapsed < limit + 1.0:
		await physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
		if encounter.is_running():
			_steer(encounter, encounter.player)
	_release()
	var result := {"kills": float(encounter.kills), "taken": totals["taken"], "healed": totals["healed"], "time": encounter.elapsed}
	encounter.queue_free()
	await process_frame
	return result


func _run_all() -> void:
	var wins := 0
	var boss_reached := 0
	var boss_times: Array[float] = []
	var deaths_by_room := {}
	print("mode=%s runs=%d start_room=%d" % [_mode, _runs, _start_room])
	for i in _runs:
		var r := await _play(_seed + i)
		if r["won"]:
			wins += 1
		else:
			deaths_by_room[r["room"]] = deaths_by_room.get(r["room"], 0) + 1
		if r["boss_time"] >= 0.0:
			boss_reached += 1
			if r["won"]:
				boss_times.append(r["boss_time"])
		print("seed %d  %s  room %d/%d  run %.0fs  boss %s  hp_at_boss %s  min_hp %.0f  kills %d  upgrades: %s" % [
			_seed + i, "WIN " if r["won"] else "LOSS", r["room"], r["rooms"], r["time"],
			"%.0fs" % r["boss_time"] if r["boss_time"] >= 0.0 else "-",
			"%.0f" % r["hp_at_boss"] if r["hp_at_boss"] >= 0.0 else "-", r["min_hp"], r["kills"], r["upgrades"]])
	var avg_boss := 0.0
	for t in boss_times:
		avg_boss += t / boss_times.size()
	print("SUMMARY mode=%s win_rate=%d/%d boss_reached=%d avg_boss_fight=%.0fs deaths_by_room=%s" % [
		_mode, wins, _runs, boss_reached, avg_boss, deaths_by_room])
	quit(0)


func _play(run_seed: int) -> Dictionary:
	_rng.seed = run_seed
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameFlow
	root.add_child(main)
	await process_frame
	main.start_run(run_seed)
	if _start_room > 1:
		main.jump_to_room(_start_room - 1)
	main.begin()
	var stats := {"min_hp": 100.0, "boss_time": -1.0, "hp_at_boss": -1.0}
	var elapsed := 0.0
	while main.screen != GameFlow.Screen.RESULT and elapsed < MAX_RUN_SECONDS:
		await physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second
		match main.screen:
			GameFlow.Screen.REWARD:
				_release()
				main.choose_upgrade(_rng.randi_range(0, main.run.get_offer().size() - 1))
			GameFlow.Screen.PLAYING:
				var encounter := main.encounter
				if encounter.is_boss_room() and stats["hp_at_boss"] < 0.0:
					stats["hp_at_boss"] = encounter.player.health.current
				stats["min_hp"] = minf(stats["min_hp"], encounter.player.health.current)
				if _mode == "kite" and encounter.is_running():
					_steer(encounter, encounter.player)
	_release()
	var won := main.run_result == Encounter.Result.VICTORY
	if main.encounter.is_boss_room():
		stats["boss_time"] = main.encounter.elapsed
	var upgrades: PackedStringArray = []
	for entry in main.run.owned():
		upgrades.append("%s%s" % [entry["upgrade"].id, "x%d" % entry["stacks"] if entry["stacks"] > 1 else ""])
	var result := {
		"won": won, "room": main.run.room_index + 1, "rooms": main.run.room_count(), "time": main.run.time,
		"kills": main.run.kills, "min_hp": stats["min_hp"], "boss_time": stats["boss_time"],
		"hp_at_boss": stats["hp_at_boss"], "upgrades": ",".join(upgrades),
	}
	main.queue_free()
	await process_frame
	paused = false
	return result


func _steer(encounter: Encounter, player: Player) -> void:
	var pos := player.global_position
	var away := Vector2.ZERO
	var active: Array[Enemy] = []
	var nearest := INF
	var in_danger := false
	for node in get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		var offset := pos - enemy.global_position
		var d := maxf(offset.length(), 1.0)
		if enemy.state == Enemy.State.ACTIVE:
			active.append(enemy)
			nearest = minf(nearest, d - enemy.get_body_radius())
			for zone in enemy.controller.get_danger_zones():
				var push := _zone_push(zone, pos)
				if push != Vector2.ZERO:
					away += push * 3.0
					in_danger = true
		# A dazed or recovering enemy is safe to approach; everything else is a threat.
		var weight := 0.4 if enemy.state == Enemy.State.SPAWNING else (0.15 if enemy.is_vulnerable() else 1.0)
		var radius := THREAT_RADIUS + enemy.get_body_radius()
		if d < radius:
			away += offset / d * (1.0 - d / radius) * weight

	# Projectiles on a collision course: step sideways out of their path.
	for node in get_nodes_in_group(&"enemy_projectiles"):
		var projectile := node as EnemyProjectile
		var to_player := pos - projectile.global_position
		if to_player.length() > 260.0 or projectile.direction.dot(to_player) <= 0.0:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(pos, projectile.global_position, projectile.global_position + projectile.direction * 260.0)
		var miss := pos - closest
		if miss.length() < projectile.radius + Player.BODY_RADIUS + 10.0:
			var side := miss.normalized() if miss.length() > 0.5 else projectile.direction.orthogonal()
			away += side * 2.5
			if to_player.length() < 70.0:
				in_danger = true

	var rect := encounter.arena.get_play_rect()
	away.x += maxf(0.0, WALL_MARGIN - (pos.x - rect.position.x)) / WALL_MARGIN * 1.5
	away.x -= maxf(0.0, WALL_MARGIN - (rect.end.x - pos.x)) / WALL_MARGIN * 1.5
	away.y += maxf(0.0, WALL_MARGIN - (pos.y - rect.position.y)) / WALL_MARGIN * 1.5
	away.y -= maxf(0.0, WALL_MARGIN - (rect.end.y - pos.y)) / WALL_MARGIN * 1.5

	var dir := Vector2.ZERO
	if away.length() > 0.08:
		dir = (away.normalized() + away.normalized().orthogonal() * 0.35).normalized()  # circle, don't just flee
	else:
		var orb := _nearest_orb(encounter, pos)
		dir = pos.direction_to(orb) if orb != Vector2.INF else pos.direction_to(rect.get_center()) * 0.4
	_apply_direction(dir)

	if (nearest < 18.0 or in_danger) and player.dash_cooldown.is_ready():
		player.request_dash()
	if player.active_ability.cooldown.is_ready():
		var target := _burst_target(encounter, active, pos, player.active_ability.data)
		if target != Vector2.INF:
			player.active_ability.try_activate(target)


## Push away from a danger zone if the player is inside (or about to be).
func _zone_push(zone: Dictionary, pos: Vector2) -> Vector2:
	var margin := Player.BODY_RADIUS + 12.0
	if not EnemyController.zone_contains(zone, pos, margin):
		return Vector2.ZERO
	var from: Vector2
	if zone["shape"] == "circle":
		from = zone["center"]
	else:
		from = Geometry2D.get_closest_point_to_segment(pos, zone["a"], zone["b"])
	var out := pos - from
	if out.length() < 0.5:
		out = (zone["b"] - zone["a"]).orthogonal() if zone["shape"] == "segment" else Vector2.RIGHT
	return out.normalized()


func _burst_target(encounter: Encounter, active: Array[Enemy], pos: Vector2, data: ActiveAbilityData) -> Vector2:
	if is_instance_valid(encounter.boss) and encounter.boss.is_vulnerable() and pos.distance_to(encounter.boss.global_position) <= data.cast_range:
		return encounter.boss.global_position
	var best := Vector2.INF
	var best_count := 2  # at least 3 enemies, or 1 enemy very close
	for a in active:
		if pos.distance_to(a.global_position) > data.cast_range:
			continue
		var count := 0
		for b in active:
			if a.global_position.distance_to(b.global_position) <= data.radius * 0.8:
				count += 1
		if count > best_count or (pos.distance_to(a.global_position) < 50.0 and best == Vector2.INF):
			best_count = maxi(count, best_count)
			best = a.global_position
	return best


func _nearest_orb(encounter: Encounter, pos: Vector2) -> Vector2:
	var best := Vector2.INF
	for orb in encounter.pickups_layer.get_children():
		var p: Vector2 = (orb as Node2D).global_position
		if pos.distance_to(p) < 350.0 and (best == Vector2.INF or pos.distance_to(p) < pos.distance_to(best)):
			best = p
	return best


func _apply_direction(dir: Vector2) -> void:
	_set_strength(&"move_right", maxf(dir.x, 0.0))
	_set_strength(&"move_left", maxf(-dir.x, 0.0))
	_set_strength(&"move_down", maxf(dir.y, 0.0))
	_set_strength(&"move_up", maxf(-dir.y, 0.0))


func _set_strength(action: StringName, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _release() -> void:
	for action: StringName in [&"move_right", &"move_left", &"move_up", &"move_down"]:
		Input.action_release(action)
