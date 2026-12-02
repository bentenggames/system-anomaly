extends SceneTree
## Plays full branching expeditions (map routes, rooms, upgrade picks, Goblin King)
## with a heuristic bot through the real game flow and input actions, and reports
## balance metrics: win rates by route and upgrade, damage per encounter type, health
## before the boss, elite risk/reward, rest/merchant/extraction effectiveness, duration.
##
##   godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --runs=40
##   options: --mode=kite|idle  --seed=N  --route=random|greedy|safe
##            --room=N (fight room N directly; one past the combat pool = boss)
##   Room decisions: merchant buys healing when hurt, else the best affordable upgrade;
##   rest heals below 60% health, else trains; exits are taken below 35% health;
##   events pick a random option; upgrade rewards are picked at random.
##   Reports upgrade pairs (combinations) owned together in 4+ runs, best and worst.
##   Every run starts with a fresh level-1 character (no items), unless --campaign.
##
## Campaign (Milestone 4 progression): one persistent character plays --runs expeditions
## in a row, banking XP and gold, and buys town shop items as soon as it can afford
## them (shop order). Reports level, gold and items per expedition:
##   godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --campaign --runs=10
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
const PAIR_MIN_RUNS := 4

var _runs := 10
var _mode := "kite"
var _seed := 1000
var _start_room := 0
var _route := "random"
var _eval := false
var _eval_seeds := 4
var _eval_max := false
var _campaign := false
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
		elif arg.begins_with("--route="):
			_route = arg.trim_prefix("--route=")
		elif arg == "--eval-upgrades":
			_eval = true
		elif arg.begins_with("--seeds="):
			_eval_seeds = int(arg.trim_prefix("--seeds="))
		elif arg == "--max":
			_eval_max = true
		elif arg == "--campaign":
			_campaign = true
	if _eval:
		_eval_upgrades.call_deferred()
	else:
		_run_all.call_deferred()


func _eval_upgrades() -> void:
	var expedition := load("res://data/expeditions/goblin_caverns.tres") as ExpeditionData
	var crowd_room := expedition.combat_pool[3]
	var boss_room := expedition.boss_encounter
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


const MAP_SECONDS_PER_CHOICE := 5.0
const PANEL_SECONDS := 6.0


func _run_all() -> void:
	var runs: Array[Dictionary] = []
	print("mode=%s route=%s runs=%d%s%s" % [_mode, _route, _runs, "  room=%d" % _start_room if _start_room > 0 else "", "  CAMPAIGN" if _campaign else ""])
	var campaign_path := "user://bot_campaign_%d.json" % _seed
	for i in _runs:
		var r := await _play(_seed + i, campaign_path if _campaign else "")
		runs.append(r)
		print("seed %d  %-9s floor %d/%d  %3.0fs  hp_before_boss %s  elites %d  rests %d  exit_hp %s  xp %d->%d banked %d  level %d->%d  gold+%d=%d  items %s  upgrades: %s" % [
			_seed + i, r["outcome"], r["floor"], r["floors"], r["duration"],
			"%.0f/%.0f" % [r["hp_before_boss"], r["max_hp_before_boss"]] if r["hp_before_boss"] >= 0.0 else "-",
			r["elites"], r["rests"], "%.0f" % r["exit_hp"] if r["exit_hp"] >= 0.0 else "-",
			r["xp"], r["earned_xp"], r["xp_banked"], r["level_before"], r["level_after"], r["gold_banked"], r["gold_total"], r["items"], r["upgrades"]])
	_report(runs)
	if _campaign:
		_remove_save(campaign_path)
	quit(0)


func _remove_save(path: String) -> void:
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))


## Plays one expedition. With `save_path` the character persists between calls
## (campaign) and buys affordable town items first; otherwise it starts fresh.
func _play(run_seed: int, save_path: String = "") -> Dictionary:
	_rng.seed = run_seed
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameFlow
	var keep_save := save_path != ""
	main.save_path = save_path if keep_save else "user://bot_save_%d.json" % run_seed
	root.add_child(main)
	await process_frame
	if keep_save:
		for item in main.character_config.shop_items:
			main.buy_item(item.id)
	var level_before := main.save.character.level
	main.enter_dungeon(0, run_seed)
	if _start_room > 0:
		main.debug_fight(_start_room)
	var r := {"hp_before_boss": -1.0, "max_hp_before_boss": -1.0, "exit_hp": -1.0, "elites": 0, "rests": 0, "rest_heal": 0.0,
		"trains": 0, "merchant_spent": 0, "merchant_heals": 0, "events": 0, "treasures": 0, "choices": 0, "panels": 0, "boss_time": -1.0}
	var guard := 0.0
	while main.screen != GameFlow.Screen.SETTLEMENT and guard < MAX_RUN_SECONDS:
		await physics_frame
		guard += 1.0 / Engine.physics_ticks_per_second
		match main.screen:
			GameFlow.Screen.MAP:
				_release()
				var choice := _pick_node(main.run)
				r["choices"] += 1
				var n := main.run.map.node(choice)
				if n.type == MapNode.Type.BOSS:
					r["hp_before_boss"] = main.run.current_health()
					r["max_hp_before_boss"] = main.run.max_health()
				elif n.type == MapNode.Type.ELITE:
					r["elites"] += 1
				main.select_node(choice)
			GameFlow.Screen.REWARD:
				_release()
				r["panels"] += 1
				main.choose_upgrade(_rng.randi_range(0, main.run.get_offer().size() - 1))
			GameFlow.Screen.NODE:
				_release()
				r["panels"] += 1
				_resolve_node(main, r)
			GameFlow.Screen.PLAYING:
				var encounter := main.encounter
				if _mode == "kite" and encounter.is_running():
					_steer(encounter, encounter.player)
	_release()
	var run := main.run
	if run.is_boss_node():
		r["boss_time"] = main.encounter.elapsed if main.encounter != null else -1.0
	r["outcome"] = ["in_progress", "victory", "extracted", "defeat"][run.outcome]
	r["floor"] = run.visited.size()
	r["floors"] = run.floor_count()
	r["duration"] = run.time + r["choices"] * MAP_SECONDS_PER_CHOICE + r["panels"] * PANEL_SECONDS
	r["fight_log"] = run.log.duplicate()
	r["stacks"] = run.stacks.duplicate()
	r["gold"] = run.gold
	r["xp"] = run.xp
	var summary := main.last_summary
	r["banked_gold"] = summary.get("gold_banked", 0)
	r["gold_banked"] = summary.get("gold_banked", 0)
	r["xp_banked"] = summary.get("xp_banked", 0)
	r["earned_xp"] = run.earned_xp()
	r["level_before"] = level_before
	r["level_after"] = main.save.character.level
	r["gold_total"] = main.save.character.gold
	r["items"] = ",".join(main.save.character.items.filter(func(id: StringName) -> bool: return id != &"apprentice_wand"))
	var names: PackedStringArray = []
	for id: StringName in run.stacks:
		names.append("%s%s" % [id, "x%d" % run.stacks[id] if run.stacks[id] > 1 else ""])
	r["upgrades"] = ",".join(names)
	var used_path := main.save_path
	main.queue_free()
	await process_frame
	paused = false
	if not keep_save:
		_remove_save(used_path)
	return r


## Route policy: random, greedy (elites, treasure, events first) or safe (avoid elites,
## take rests and merchants when hurt).
func _pick_node(run: RunState) -> int:
	var options := Array(run.available_nodes())
	if _route == "random":
		return options[_rng.randi_range(0, options.size() - 1)]
	var hurt := run.current_health() < run.max_health() * 0.5
	var best: int = options[0]
	var best_score := -INF
	for id: int in options:
		var t := run.map.node(id).type
		var score := _rng.randf() * 0.5
		if _route == "greedy":
			score += {MapNode.Type.ELITE: 5.0, MapNode.Type.TREASURE: 4.0, MapNode.Type.EVENT: 3.0, MapNode.Type.MERCHANT: 2.5,
				MapNode.Type.COMBAT: 2.0, MapNode.Type.REST: 1.0 if not hurt else 6.0}.get(t, 0.0)
		else:
			score += {MapNode.Type.REST: 5.0 if hurt else 2.0, MapNode.Type.MERCHANT: 4.0 if hurt else 2.0, MapNode.Type.TREASURE: 3.0,
				MapNode.Type.EVENT: 2.0, MapNode.Type.COMBAT: 1.5, MapNode.Type.ELITE: -5.0}.get(t, 0.0)
		if score > best_score:
			best_score = score
			best = id
	return best


func _resolve_node(main: GameFlow, r: Dictionary) -> void:
	var run := main.run
	var labels := main.node_option_labels()
	match main.node_mode:
		&"treasure":
			r["treasures"] += 1
			main.choose_option(0)
		&"event":
			r["events"] += 1
			var enabled: Array[int] = []
			for i in labels.size():
				if main.choice_panel.is_option_enabled(i):
					enabled.append(i)
			main.choose_option(enabled[_rng.randi_range(0, enabled.size() - 1)])
		&"merchant":
			var stock := RunRules.merchant_stock(run)
			var heal_index := stock.size() - 1
			var pick := labels.size() - 1  # Leave
			if run.current_health() < run.max_health() * 0.5 and main.choice_panel.is_option_enabled(heal_index):
				pick = heal_index
				r["merchant_heals"] += 1
			else:
				var best_price := -1
				for i in stock.size() - 1:
					if main.choice_panel.is_option_enabled(i) and int(stock[i]["price"]) > best_price:
						best_price = stock[i]["price"]
						pick = i
			if pick != labels.size() - 1:
				r["merchant_spent"] += int(stock[pick]["price"])
			main.choose_option(pick)
		&"rest":
			r["rests"] += 1
			if run.current_health() < run.max_health() * 0.6:
				var before := run.current_health()
				main.choose_option(0)
				r["rest_heal"] += run.current_health() - before
			else:
				r["trains"] += 1
				main.choose_option(1)
		&"train":
			main.choose_option(_rng.randi_range(0, labels.size() - 1))
		&"extraction":
			r["exit_hp"] = run.current_health()
			main.choose_option(0 if run.current_health() < run.max_health() * 0.35 else 1)
		_:
			main.choose_option(0)


func _report(runs: Array[Dictionary]) -> void:
	var n := float(runs.size())
	var count := {"victory": 0, "extracted": 0, "defeat": 0}
	var reached_boss := 0
	var boss_wins := 0
	var duration := 0.0
	var hp_before_boss: Array[float] = []
	var boss_times: Array[float] = []
	var stacks_at_boss: Array[float] = []
	var dmg := {MapNode.Type.COMBAT: [], MapNode.Type.ELITE: [], MapNode.Type.BOSS: []}
	var by_elites := {}
	var by_upgrade := {}
	var by_pair := {}
	var rest_count := 0
	var rest_heal := 0.0
	var trains := 0
	var extracted_gold := []
	var victory_gold := []
	for r in runs:
		count[r["outcome"]] = count.get(r["outcome"], 0) + 1
		duration += r["duration"] / n
		if r["hp_before_boss"] >= 0.0:
			reached_boss += 1
			hp_before_boss.append(r["hp_before_boss"])
			var total_stacks := 0
			for id: StringName in r["stacks"]:
				total_stacks += r["stacks"][id]
			stacks_at_boss.append(total_stacks)
			if r["outcome"] == "victory":
				boss_wins += 1
				boss_times.append(r["boss_time"])
		for entry: Dictionary in r["fight_log"]:
			if dmg.has(entry["type"]):
				dmg[entry["type"]].append(entry["damage_taken"])
		var e := mini(r["elites"], 2)
		if not by_elites.has(e):
			by_elites[e] = [0, 0, 0]
		by_elites[e][0] += 1
		by_elites[e][1] += 1 if r["outcome"] == "victory" else 0
		by_elites[e][2] += 1 if r["outcome"] == "defeat" else 0
		for id: StringName in r["stacks"]:
			if not by_upgrade.has(id):
				by_upgrade[id] = [0, 0, 0]
			by_upgrade[id][0] += 1
			by_upgrade[id][1] += r["stacks"][id]
			by_upgrade[id][2] += 1 if r["outcome"] == "victory" else 0
		var owned: Array = r["stacks"].keys()
		owned.sort()
		for i in owned.size():
			for j in range(i + 1, owned.size()):
				var key := "%s + %s" % [owned[i], owned[j]]
				if not by_pair.has(key):
					by_pair[key] = [0, 0]
				by_pair[key][0] += 1
				by_pair[key][1] += 1 if r["outcome"] == "victory" else 0
		rest_count += r["rests"] - r["trains"]
		rest_heal += r["rest_heal"]
		trains += r["trains"]
		if r["outcome"] == "extracted":
			extracted_gold.append(r["banked_gold"])
		elif r["outcome"] == "victory":
			victory_gold.append(r["banked_gold"])
	var avg := func(values: Array) -> float:
		var total := 0.0
		for v in values:
			total += float(v)
		return total / maxf(values.size(), 1.0)
	print("")
	print("== OUTCOMES: victory %d  extracted %d  defeat %d  (of %d)" % [count["victory"], count["extracted"], count["defeat"], runs.size()])
	print("   boss reached %d, boss completion %d/%d   avg expedition %.1f min (fights + %.0fs per map choice + %.0fs per panel)" % [
		reached_boss, boss_wins, reached_boss, duration / 60.0, MAP_SECONDS_PER_CHOICE, PANEL_SECONDS])
	print("   avg health before boss %.0f   avg upgrade levels at the boss %.1f   avg boss fight %.0f s (won fights)" % [
		avg.call(hp_before_boss), avg.call(stacks_at_boss), avg.call(boss_times)])
	var xp_by := {"victory": [], "extracted": [], "defeat": []}
	var banked_by := {"victory": [], "extracted": [], "defeat": []}
	for r in runs:
		xp_by[r["outcome"]].append(r["earned_xp"])
		banked_by[r["outcome"]].append(r["xp_banked"])
	print("== XP (talent included) earned / banked per expedition: victory %.0f / %.0f   extracted %.0f / %.0f   defeat %.0f / %.0f" % [
		avg.call(xp_by["victory"]), avg.call(banked_by["victory"]), avg.call(xp_by["extracted"]), avg.call(banked_by["extracted"]),
		avg.call(xp_by["defeat"]), avg.call(banked_by["defeat"])])
	print("== DAMAGE PER ENCOUNTER: fight %.1f  elite %.1f  boss %.1f" % [avg.call(dmg[MapNode.Type.COMBAT]), avg.call(dmg[MapNode.Type.ELITE]), avg.call(dmg[MapNode.Type.BOSS])])
	print("== ROUTES BY ELITES TAKEN (runs / victories / deaths):")
	for e in by_elites.keys():
		print("   %s elite%s: %d / %d / %d" % [str(e) + ("+" if e == 2 else ""), "s" if e != 1 else "", by_elites[e][0], by_elites[e][1], by_elites[e][2]])
	print("== REST / MERCHANT / EXIT: rested %d times (avg +%.0f HP), trained %d times; extracted runs banked avg %.0f gold vs %.0f on victory" % [
		rest_count, rest_heal / maxf(rest_count, 1.0), trains, avg.call(extracted_gold), avg.call(victory_gold)])
	print("== UPGRADES (runs owning / total stacks / victories when owned; overall victory rate %.0f%%):" % (100.0 * count["victory"] / n))
	var ids := by_upgrade.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return by_upgrade[a][0] > by_upgrade[b][0])
	for id: StringName in ids:
		var row: Array = by_upgrade[id]
		print("   %-16s %3d  %3d  %3.0f%%" % [id, row[0], row[1], 100.0 * row[2] / maxf(row[0], 1.0)])
	# Combinations: pairs owned together in at least PAIR_MIN_RUNS runs, best and worst.
	var pairs: Array = by_pair.keys().filter(func(k: String) -> bool: return by_pair[k][0] >= PAIR_MIN_RUNS)
	pairs.sort_custom(func(a: String, b: String) -> bool:
		var ra: float = float(by_pair[a][1]) / by_pair[a][0]
		var rb: float = float(by_pair[b][1]) / by_pair[b][0]
		return ra > rb if ra != rb else by_pair[a][0] > by_pair[b][0])
	print("== UPGRADE PAIRS owned together in %d+ runs (runs / victory rate), best and worst:" % PAIR_MIN_RUNS)
	var shown: Array = pairs.slice(0, 6)
	for key: String in pairs.slice(maxi(pairs.size() - 6, 6)):
		shown.append(key)
	for key: String in shown:
		print("   %-34s %3d  %3.0f%%" % [key, by_pair[key][0], 100.0 * by_pair[key][1] / by_pair[key][0]])
	if pairs.is_empty():
		print("   (no pair reached %d runs; play more runs)" % PAIR_MIN_RUNS)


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
